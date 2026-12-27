class_name ScopeMeter
extends RefCounted
## Reads the numbers of the oscilloscope from a line on its screen.

## Levels closer together than this are no signal with a frequency.
const LEAST_SWING_V: float = 0.01
## A line counts as HIGH or LOW once it is this part of its swing beyond the middle. Anything in between is noise.
const HYSTERESIS_SHARE: float = 0.1
const TOLERANCE_SEC: float = 0.0000001


## Times at which the line passes a level for good.
class Crossings:
	extends RefCounted
	var rises_sec := PackedFloat64Array()
	var falls_sec := PackedFloat64Array()


## { "min_v", "max_v", "vpp_v", "avg_v", "mean_v", "hz", "period_sec", "duty" } of the line between two times, or {} without a voltage
## there. With AC coupling the voltages count from "mean_v", which is always the average of what was measured: of all whole periods, or of
## the whole time without any. The last three are NAN for a steady voltage, and without one whole period.
static func measure(line: ScopeTracer.Line, start_sec: float, end_sec: float, is_ac: bool = false) -> Dictionary:
	var from: int = line.times_sec.bsearch(start_sec - TOLERANCE_SEC)
	var to: int = line.times_sec.bsearch(end_sec + TOLERANCE_SEC, false)
	var volts: PackedFloat64Array = line.volts.slice(from, to)
	var times_sec: PackedFloat64Array = line.times_sec.slice(from, to)
	var min_v: float = INF
	var max_v: float = -INF
	var sum: float = 0.0
	var weight: float = 0.0
	if line.is_sampled:
		# Up to 10,000 samples, so without calls
		for value: float in volts:
			if value != value:
				continue
			if value < min_v:
				min_v = value
			if value > max_v:
				max_v = value
			sum += value
			weight += 1.0
	else:
		var last_v: float = NAN
		var last_sec: float = 0.0
		for i: int in range(volts.size()):
			var value: float = volts[i]
			var time_sec: float = times_sec[i]
			if value == value:
				if value < min_v:
					min_v = value
				if value > max_v:
					max_v = value
				if last_v == last_v:
					sum += (value + last_v) * 0.5 * (time_sec - last_sec)
					weight += time_sec - last_sec
			last_v = value
			last_sec = time_sec
	if min_v > max_v:
		return {}
	var result: Dictionary = { "hz": NAN, "period_sec": NAN, "duty": NAN }
	if max_v - min_v >= LEAST_SWING_V:
		var crossings: Crossings = find_crossings(times_sec, volts, (min_v + max_v) * 0.5, (max_v - min_v) * HYSTERESIS_SHARE)
		var periods: PackedFloat64Array = _measure_periods(crossings, result)
		if not periods.is_empty():
			# Without the parts of a period at both ends
			for part: PackedFloat64Array in [
				_sum_up(times_sec, volts, times_sec[0], periods[0], line.is_sampled),
				_sum_up(times_sec, volts, periods[-1], times_sec[-1] + TOLERANCE_SEC, line.is_sampled),
			]:
				sum -= part[0]
				weight -= part[1]
	var mean_v: float = sum / weight if weight > TOLERANCE_SEC else (min_v + max_v) * 0.5
	var zero_v: float = mean_v if is_ac else 0.0
	result.merge({
		"min_v": min_v - zero_v, "max_v": max_v - zero_v, "vpp_v": max_v - min_v, "avg_v": mean_v - zero_v, "mean_v": mean_v,
	})
	return result


## What measure() adds up between two times: [volts x weight, weight]. A plain sample weighs 1, anything else its length.
static func _sum_up(
	times_sec: PackedFloat64Array, volts: PackedFloat64Array, from_sec: float, to_sec: float, is_sampled: bool
) -> PackedFloat64Array:
	var sum: float = 0.0
	var weight: float = 0.0
	if is_sampled:
		for i: int in range(times_sec.bsearch(from_sec), times_sec.bsearch(to_sec)):
			if not is_nan(volts[i]):
				sum += volts[i]
				weight += 1.0
		return PackedFloat64Array([sum, weight])
	for i: int in range(maxi(times_sec.bsearch(from_sec), 1), times_sec.size()):
		var left_sec: float = times_sec[i - 1]
		if left_sec >= to_sec:
			break
		var length_sec: float = times_sec[i] - left_sec
		if length_sec <= 0.0 or is_nan(volts[i]) or is_nan(volts[i - 1]):
			continue
		var a_sec: float = maxf(from_sec, left_sec)
		var b_sec: float = minf(to_sec, times_sec[i])
		var a_v: float = lerpf(volts[i - 1], volts[i], (a_sec - left_sec) / length_sec)
		var b_v: float = lerpf(volts[i - 1], volts[i], (b_sec - left_sec) / length_sec)
		sum += (a_v + b_v) * 0.5 * (b_sec - a_sec)
		weight += b_sec - a_sec
	return PackedFloat64Array([sum, weight])


static func find_crossings(
	times_sec: PackedFloat64Array, volts: PackedFloat64Array, level_v: float, hysteresis_v: float
) -> Crossings:
	var found := Crossings.new()
	var high_v: float = level_v + hysteresis_v
	var low_v: float = level_v - hysteresis_v
	# 1 = HIGH, -1 = LOW, 0 = not known yet
	var side: int = 0
	var at: int = -1
	var count: int = volts.size()
	for i: int in range(count):
		var value: float = volts[i]
		if value >= high_v:
			if side == -1:
				found.rises_sec.append(_find_passage(times_sec, volts, at, i, level_v))
			side = 1
			at = i
		elif value <= low_v:
			if side == 1:
				found.falls_sec.append(_find_passage(times_sec, volts, at, i, level_v))
			side = -1
			at = i
		elif value != value:
			side = 0
	return found


## Where the line passes the level last between two of its points on different sides.
static func _find_passage(
	times_sec: PackedFloat64Array, volts: PackedFloat64Array, from: int, to: int, level_v: float
) -> float:
	var is_rising: bool = volts[to] > level_v
	for i: int in range(to, from, -1):
		if (volts[i - 1] < level_v) == is_rising:
			return lerpf(times_sec[i - 1], times_sec[i], clampf(inverse_lerp(volts[i - 1], volts[i], level_v), 0.0, 1.0))
	return times_sec[to]


## Returns where the periods begin, with the end of the last one, or nothing without a whole one.
static func _measure_periods(crossings: Crossings, result: Dictionary) -> PackedFloat64Array:
	var starts: PackedFloat64Array = crossings.rises_sec
	var middles: PackedFloat64Array = crossings.falls_sec
	var are_rises: bool = starts.size() >= middles.size()
	if not are_rises:
		starts = crossings.falls_sec
		middles = crossings.rises_sec
	if starts.size() < 2:
		return PackedFloat64Array()
	var span_sec: float = starts[-1] - starts[0]
	if span_sec <= 0.0:
		return PackedFloat64Array()
	# One edge of the other kind lies in each period
	var first_sec: float = 0.0
	var offset: int = 0 if middles[0] > starts[0] else 1
	for i: int in range(starts.size() - 1):
		first_sec += middles[i + offset] - starts[i]
	result["period_sec"] = span_sec / (starts.size() - 1)
	result["hz"] = 1.0 / float(result["period_sec"])
	result["duty"] = first_sec / span_sec if are_rises else 1.0 - first_sec / span_sec
	return starts


## One line minus another, with a point wherever one of them has one. Both are of the same picture.
static func subtract(first: ScopeTracer.Line, second: ScopeTracer.Line) -> ScopeTracer.Line:
	var result := ScopeTracer.Line.new()
	result.origin_sec = first.origin_sec
	result.is_sampled = first.is_sampled and second.is_sampled
	if first.times_sec.is_empty() or second.times_sec.is_empty():
		return result
	if result.is_sampled:
		result.times_sec = first.times_sec
		result.volts = first.volts.duplicate()
		for i: int in range(result.volts.size()):
			result.volts[i] -= second.volts[i]
		return result
	# Both begin at their own origin, which can be different ones for the same picture
	var shift_sec: float = first.origin_sec - second.origin_sec
	var a: int = 0
	var b: int = 0
	var a_count: int = first.times_sec.size()
	var b_count: int = second.times_sec.size()
	while a < a_count and b < b_count:
		var a_sec: float = first.times_sec[a]
		var b_sec: float = second.times_sec[b] + shift_sec
		var time_sec: float = minf(a_sec, b_sec)
		var is_a: bool = a_sec - time_sec < 0.000000001
		var is_b: bool = b_sec - time_sec < 0.000000001
		var a_v: float = first.volts[a] if is_a else _interpolate(first, a, time_sec)
		var b_v: float = second.volts[b] if is_b else _interpolate(second, b, time_sec - shift_sec)
		result.add(time_sec, a_v - b_v)
		if is_a:
			a += 1
			if a < a_count and first.times_sec[a] - time_sec < 0.000000001:
				a_v = first.volts[a]
				a += 1
		if is_b:
			b += 1
			if b < b_count and second.times_sec[b] + shift_sec - time_sec < 0.000000001:
				b_v = second.volts[b]
				b += 1
		if a_v - b_v != result.volts[-1]:
			result.add(time_sec, a_v - b_v)
	return result


static func _interpolate(line: ScopeTracer.Line, next: int, time_sec: float) -> float:
	if next == 0:
		return NAN
	return lerpf(
		line.volts[next - 1], line.volts[next], inverse_lerp(line.times_sec[next - 1], line.times_sec[next], time_sec)
	)
