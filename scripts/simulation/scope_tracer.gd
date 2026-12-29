class_name ScopeTracer
extends RefCounted
## Turns the samples of the oscilloscope, one per ms, into the lines on its screen. Where a sketch sends pulses that the time/div can
## show, it draws what the pin really does between two samples: exact edges of PWM, tone() and servo pulses, the ripple behind
## a filter, and the TRIG and ECHO pulses of an HC-SR04. All of it is worked out when somebody looks, from the SignalState of each
## sample, and kept until that state is gone.
##
## A line without any capacitor around jumps with its pins. One with a capacitor follows the real course of its voltage for the first
## periods after every change, see ScopeNetwork.Transient. After that it is the recorded average plus the ripple of a steady period.

const STEP_SEC: float = CircuitNetwork.STEP_SEC
## A pulse train is drawn as such while one period is at least this many divisions wide. Below that only its average is left.
const LEAST_PERIOD_DIV: float = 0.15
## Up to this time/div every line is drawn step by step. Slower ones just join their samples, unless there are pulses.
const MAX_FINE_SEC_PER_DIV: float = 0.0050001
## Points of a ripple that are closer than this are left out, in divisions.
const LEAST_GAP_DIV: float = 0.015
## Points per division when several pulse trains with different periods meet at a capacitor.
const MIXED_POINTS_PER_DIV: int = 64
## An average that moves less than this in a run of samples stands still.
const STEADY_V: float = 0.0001
## Most periods that are worked out anew for one picture. The next picture goes on with them.
const MAX_NEW_PERIODS: int = 6
## What it takes to find a steady one.
const STEADY_PERIODS: int = 3
## The first periods after a change are followed for this long.
const TRANSIENT_SEC: float = 0.024
const LEAST_TRANSIENT_PERIODS: int = 12
const MOST_TRANSIENT_PERIODS: int = 32
const MAX_KEPT_CROSSINGS: int = 16

enum Kind { HOLD, RAMP, EDGES, WAVE }


## Points of a line, in the order of time. An edge is two points at the same time.
class Line:
	extends RefCounted
	var times_sec := PackedFloat64Array()
	var volts := PackedFloat64Array()
	## True for plain samples, one per ms.
	var is_sampled: bool = false
	## Where the left end of the picture is among these times.
	var origin_sec: float = 0.0

	func add(time_sec: float, value: float) -> void:
		times_sec.append(time_sec)
		volts.append(value)

	## Volts at this time, those after the edge if there is one. NAN outside.
	func get_volts(time_sec: float) -> float:
		var next: int = times_sec.bsearch(time_sec, false)
		if next == 0 or times_sec.is_empty():
			return NAN
		if next == times_sec.size():
			return volts[-1] if times_sec[-1] == time_sec else NAN
		return lerpf(volts[next - 1], volts[next], inverse_lerp(times_sec[next - 1], times_sec[next], time_sec))


## The ripple of one pulse train on one line, around 0 V.
class Ripple:
	extends RefCounted
	var period_sec: float = 0.0
	var start_sec: float = 0.0
	var line := Line.new()


## How one line behaves in one SignalState.
class Plan:
	extends RefCounted
	var kind: Kind = Kind.HOLD
	var node: int = -1
	var ref_node: int = -1
	## Places of the pulse trains that are drawn, and of those that only count with their average.
	var pulsing := PackedInt32Array()
	var averaged := PackedInt32Array()
	## For EDGES: which of `pulsing` are HIGH, as bits -> volts.
	var volts_by_mask: Dictionary = {}
	## For WAVE, one per period and start. Empty until they are worked out.
	var ripples: Array[Ripple] = []
	## For WAVE: what is in the Transient so far, and how many of its points were looked at.
	var transient_line := Line.new()
	var transient_points: int = 0
	## Trigger level and average -> PeriodCrossings.
	var crossings: Dictionary = {}

	func is_pulsing() -> bool:
		return kind == Kind.EDGES or kind == Kind.WAVE


## New periods that this object may still work out. Set it to MAX_NEW_PERIODS before every picture.
var periods_left: int = MAX_NEW_PERIODS
## False when a line had to do without its ripple because of that.
var is_complete: bool = true


# ---------------------------------------------------------------------------
# Lines
# ---------------------------------------------------------------------------
## Draws one channel from `start_sec` to `end_sec`. `trace` needs the samples from one step before that.
func build_line(
	trace: ScopeBuffer.Trace, channel: int, key: String, ref_key: String, start_sec: float, end_sec: float, sec_per_div: float
) -> Line:
	var line := Line.new()
	if trace.times_sec.is_empty() or key.is_empty():
		return line
	var times_sec: PackedFloat64Array = trace.times_sec
	var is_fine: bool = sec_per_div <= MAX_FINE_SEC_PER_DIV or _has_pulses(trace, key, ref_key, sec_per_div)
	if not is_fine or trace.states.is_empty():
		line.times_sec = times_sec
		line.volts = trace.volts[channel]
		line.is_sampled = true
		line.origin_sec = start_sec
	else:
		var count: int = times_sec.size()
		var from: int = maxi(times_sec.bsearch(start_sec - STEP_SEC, false) - 1, 0)
		while from < count and times_sec[from] < end_sec:
			var state: SignalState = trace.states[from]
			var to: int = from + 1
			while to < count and times_sec[to] < end_sec and trace.states[to] == state:
				to += 1
			var before_v: float = NAN
			if from > 0 and trace.states[from - 1] == state and times_sec[from] - times_sec[from - 1] < STEP_SEC * 1.5:
				before_v = trace.volts[channel][from - 1]
			_add_run(line, times_sec, trace.volts[channel], from, to, before_v, state, key, ref_key, sec_per_div)
			from = to
	for pulse: SignalState.Pulse in trace.pulses:
		if pulse.end_sec > start_sec and pulse.start_sec < end_sec:
			_add_pulse(line, pulse, key, ref_key)
	return line if line.is_sampled else _cut(line, start_sec, end_sec)


## The line of a single sample, in simulated time. `before_v` is the sample before it, or NAN when that belongs to another state.
func build_step(
	time_sec: float, volts: float, before_v: float, state: SignalState, pulses: Array[SignalState.Pulse], key: String,
	ref_key: String, sec_per_div: float
) -> Line:
	var line := Line.new()
	_add_run(line, [time_sec], [volts], 0, 1, before_v, state, key, ref_key, sec_per_div)
	for pulse: SignalState.Pulse in pulses:
		if pulse.end_sec > time_sec and pulse.start_sec < time_sec + STEP_SEC:
			_add_pulse(line, pulse, key, ref_key)
	return line


## False when all pulses of this state are too fast for the time/div, whatever line they are on.
static func can_show_pulses(state: SignalState, sec_per_div: float) -> bool:
	return state != null and state.longest_period_sec > 0.0 and state.longest_period_sec >= sec_per_div * LEAST_PERIOD_DIV


func _has_pulses(trace: ScopeBuffer.Trace, key: String, ref_key: String, sec_per_div: float) -> bool:
	for state: SignalState in trace.get_distinct_states():
		if can_show_pulses(state, sec_per_div) and get_plan(state, key, ref_key, sec_per_div).is_pulsing():
			return true
	return false


func _add_run(
	line: Line, times_sec: PackedFloat64Array, volts: PackedFloat64Array, from: int, to: int, before_v: float,
	state: SignalState, key: String, ref_key: String, sec_per_div: float
) -> void:
	if state == null:
		for i: int in range(from, to):
			line.add(times_sec[i], volts[i])
		return
	var plan: Plan = get_plan(state, key, ref_key, sec_per_div)
	var start_sec: float = times_sec[from]
	var end_sec: float = times_sec[to - 1] + STEP_SEC
	if plan.kind == Kind.EDGES and not is_nan(volts[from]):
		_add_edges(line, state, plan, start_sec, end_sec)
		return
	if plan.kind == Kind.HOLD or plan.kind == Kind.EDGES or is_nan(volts[from]):
		var last_v: float = volts[from]
		line.add(start_sec, last_v)
		for i: int in range(from + 1, to):
			if volts[i] != last_v:
				line.add(times_sec[i], last_v)
				last_v = volts[i]
				line.add(times_sec[i], last_v)
		line.add(end_sec, last_v)
		return
	# Around a capacitor a sample is the voltage at the end of its step
	var average := PackedFloat64Array([before_v if not is_nan(before_v) else _get_first_volts(state, plan)])
	average.append_array(volts.slice(from, to))
	var from_sec: float = start_sec
	var is_settled: bool = true
	if plan.kind == Kind.WAVE and _has_transient(state, plan, start_sec):
		var transient: ScopeNetwork.Transient = _follow_transient(state, plan, end_sec, sec_per_div * LEAST_GAP_DIV)
		if transient.end_sec > start_sec:
			from_sec = minf(transient.end_sec, end_sec)
			_add_part(line, plan.transient_line, start_sec, from_sec)
		if from_sec >= end_sec:
			return
		is_settled = transient.is_steady or not _has_transient(state, plan, transient.end_sec)
	if plan.kind == Kind.RAMP or not is_settled or not _find_ripples(state, plan, sec_per_div):
		var first: int = ceili((from_sec - start_sec) / STEP_SEC - 0.0001)
		for i: int in range(first, average.size()):
			line.add(start_sec + i * STEP_SEC, average[i])
	elif plan.ripples.size() == 1:
		_add_ripple(line, plan.ripples[0], average, start_sec, from_sec, end_sec)
	else:
		_add_mixed(line, plan.ripples, average, start_sec, end_sec, sec_per_div / MIXED_POINTS_PER_DIV)


static func _add_edges(line: Line, state: SignalState, plan: Plan, start_sec: float, end_sec: float) -> void:
	var edges_sec := PackedFloat64Array()
	for i: int in plan.pulsing:
		var source: CircuitSource = state.sources.all[i]
		var rise_sec: float = source.start_sec + floorf((start_sec - source.start_sec) / source.period_sec) * source.period_sec
		while rise_sec < end_sec:
			if rise_sec > start_sec:
				edges_sec.append(rise_sec)
			if rise_sec + source.high_sec > start_sec and rise_sec + source.high_sec < end_sec:
				edges_sec.append(rise_sec + source.high_sec)
			rise_sec += source.period_sec
	if plan.pulsing.size() > 1:
		edges_sec.sort()
	edges_sec.append(end_sec)
	var at_sec: float = start_sec
	var last_v: float = NAN
	for edge_sec: float in edges_sec:
		var volts: float = _get_edge_volts(state, plan, (at_sec + edge_sec) * 0.5)
		if volts != last_v:
			if at_sec > start_sec:
				line.add(at_sec, last_v)
			line.add(at_sec, volts)
			last_v = volts
		at_sec = edge_sec
	line.add(end_sec, last_v)


static func _get_edge_volts(state: SignalState, plan: Plan, time_sec: float) -> float:
	var sources: Array[CircuitSource] = state.sources.all
	var mask: int = 0
	for bit: int in range(plan.pulsing.size()):
		var source: CircuitSource = sources[plan.pulsing[bit]]
		if fposmod(time_sec - source.start_sec, source.period_sec) < source.high_sec:
			mask |= 1 << bit
	if not plan.volts_by_mask.has(mask):
		var levels := PackedFloat64Array()
		for source: CircuitSource in sources:
			levels.append(source.volts)
		for bit: int in range(plan.pulsing.size()):
			levels[plan.pulsing[bit]] = sources[plan.pulsing[bit]].high_v if mask & (1 << bit) else 0.0
		plan.volts_by_mask[mask] = _solve_average(state, plan, levels, plan.averaged)
	return plan.volts_by_mask[mask]


## Right after the state began, before any capacitor moved. The average, if there are pulses.
static func _get_first_volts(state: SignalState, plan: Plan) -> float:
	var levels := PackedFloat64Array()
	for source: CircuitSource in state.sources.all:
		levels.append(source.volts)
	return _solve_average(state, plan, levels, plan.pulsing + plan.averaged)


## Volts of the line at one moment, on average over the pulses of the sources at the places `averaged`.
static func _solve_average(state: SignalState, plan: Plan, levels: PackedFloat64Array, averaged: PackedInt32Array) -> float:
	var network: ScopeNetwork = ScopeNetwork.of_state(state)
	var sources: Array[CircuitSource] = []
	for i: int in averaged:
		sources.append(state.sources.all[i])
	var average_v: float = 0.0
	for span: Dictionary in CircuitNetwork.split_pwm_period(sources):
		for i: int in averaged:
			levels[i] = state.sources.all[i].get_level(span["start"])
		var volts: PackedFloat64Array = network.solve_moment(state, levels)
		average_v += float(span["weight"]) * _get_difference(volts, plan)
	return average_v


static func _get_difference(volts: PackedFloat64Array, plan: Plan) -> float:
	return (
		(volts[plan.node] if plan.node >= 0 else 0.0) - (volts[plan.ref_node] if plan.ref_node >= 0 else 0.0)
	)


## True while the periods at this time are still followed one by one. Only a single pulse train can be.
static func _has_transient(state: SignalState, plan: Plan, time_sec: float) -> bool:
	var first: CircuitSource = state.sources.all[plan.pulsing[0]]
	var kept_sec: float = first.period_sec * clampi(
		ceili(TRANSIENT_SEC / first.period_sec), LEAST_TRANSIENT_PERIODS, MOST_TRANSIENT_PERIODS
	)
	if not state.is_start_known or time_sec >= state.start_sec + kept_sec:
		return false
	for i: int in plan.pulsing:
		var source: CircuitSource = state.sources.all[i]
		if source.period_sec != first.period_sec or source.start_sec != first.start_sec:
			return false
	return true


## Works out the periods up to `end_sec`, or as many as this picture may still have, and what this line sees of them.
func _follow_transient(state: SignalState, plan: Plan, end_sec: float, gap_sec: float) -> ScopeNetwork.Transient:
	var transient: ScopeNetwork.Transient = state.transients.get(plan.pulsing)
	if transient == null:
		var source: CircuitSource = state.sources.all[plan.pulsing[0]]
		transient = ScopeNetwork.Transient.new()
		transient.end_sec = state.start_sec
		transient.period_start_sec = source.start_sec + (
			floorf((state.start_sec - source.start_sec) / source.period_sec + 0.000001) * source.period_sec
		)
		transient.last_v = _get_start_v(state)
		state.transients[plan.pulsing] = transient
	while not transient.is_steady and transient.end_sec < end_sec and _has_transient(state, plan, transient.end_sec):
		if periods_left <= 0:
			is_complete = false
			break
		periods_left -= 1
		ScopeNetwork.of_state(state).extend_transient(state, plan.pulsing, transient)
	var line: Line = plan.transient_line
	var times_sec: PackedFloat64Array = transient.times_sec
	var count: int = times_sec.size()
	for i: int in range(plan.transient_points, count):
		var is_edge: bool = i == 0 or i == count - 1 or times_sec[i] == times_sec[i - 1] or times_sec[i] == times_sec[i + 1]
		if is_edge or times_sec[i] - line.times_sec[-1] >= gap_sec:
			line.add(times_sec[i], _get_difference(transient.volts[i], plan))
	plan.transient_points = count
	return transient


## Volts of the capacitors when a state began. The simulation only has their average, but the state before this one may have ended
## anywhere on its ripple.
static func _get_start_v(state: SignalState) -> PackedFloat64Array:
	var before: SignalState = state.previous
	if before == null or before.topology != state.topology or before.capacitor_v.size() != state.capacitor_v.size():
		return state.capacitor_v.duplicate()
	for transient: ScopeNetwork.Transient in before.transients.values():
		if transient.end_sec >= state.start_sec:
			return transient.get_capacitor_v(state.start_sec)
	for pulsing: PackedInt32Array in before.waves:
		var source: CircuitSource = before.sources.all[pulsing[0]]
		var wave: ScopeNetwork.Wave = before.waves[pulsing]
		var volts: PackedFloat64Array = wave.get_capacitor_v(fposmod(state.start_sec - source.start_sec, source.period_sec))
		for i: int in range(volts.size()):
			var area: float = 0.0
			for k: int in range(1, wave.times_sec.size()):
				area += (wave.capacitor_v[k][i] + wave.capacitor_v[k - 1][i]) * 0.5 * (wave.times_sec[k] - wave.times_sec[k - 1])
			volts[i] += state.capacitor_v[i] - area / source.period_sec
		return volts
	return state.capacitor_v.duplicate()


## Copies what a line has between two times.
static func _add_part(line: Line, from: Line, start_sec: float, end_sec: float) -> void:
	var part: Line = _cut(from, start_sec, end_sec)
	line.times_sec.append_array(part.times_sec)
	line.volts.append_array(part.volts)


## `average` has the average at every step from `start_sec` on. The ripple begins at `from_sec`.
static func _add_ripple(
	line: Line, ripple: Ripple, average: PackedFloat64Array, start_sec: float, from_sec: float, end_sec: float
) -> void:
	var is_steady: bool = true
	for volts: float in average:
		is_steady = is_steady and absf(volts - average[-1]) < STEADY_V
	var base_v: float = average[-1]
	var last_step: int = average.size() - 2
	var period_sec: float = ripple.period_sec
	var times_sec: PackedFloat64Array = ripple.line.times_sec
	var ripple_v: PackedFloat64Array = ripple.line.volts
	var count: int = times_sec.size()
	var base_sec: float = ripple.start_sec + floorf((from_sec - ripple.start_sec) / period_sec) * period_sec
	var first: int = clampi(int((from_sec - start_sec) / STEP_SEC), 0, last_step)
	line.add(from_sec, lerpf(average[first], average[first + 1], (from_sec - start_sec) / STEP_SEC - first) + _get_ripple(ripple, from_sec))
	var i: int = times_sec.bsearch(from_sec - base_sec, false)
	while true:
		if i == count:
			i = 0
			base_sec += period_sec
		var at_sec: float = base_sec + times_sec[i]
		if at_sec >= end_sec:
			break
		if not is_steady:
			var step: int = clampi(int((at_sec - start_sec) / STEP_SEC), 0, last_step)
			base_v = lerpf(average[step], average[step + 1], (at_sec - start_sec) / STEP_SEC - step)
		line.times_sec.append(at_sec)
		line.volts.append(base_v + ripple_v[i])
		i += 1
	line.add(end_sec, average[-1] + _get_ripple(ripple, end_sec - 0.000000001))


static func _add_mixed(
	line: Line, ripples: Array[Ripple], average: PackedFloat64Array, start_sec: float, end_sec: float, gap_sec: float
) -> void:
	var count: int = ceili((end_sec - start_sec) / gap_sec)
	for i: int in range(count + 1):
		var part: float = float(i) / count
		var step: float = part * (average.size() - 1)
		var low: int = mini(int(step), average.size() - 2)
		var volts: float = lerpf(average[low], average[low + 1], step - low)
		var at_sec: float = lerpf(start_sec, end_sec, part)
		for ripple: Ripple in ripples:
			volts += _get_ripple(ripple, at_sec)
		line.add(at_sec, volts)


static func _get_ripple(ripple: Ripple, time_sec: float) -> float:
	return ripple.line.get_volts(fposmod(time_sec - ripple.start_sec, ripple.period_sec))


## Puts a pulse on a line that is LOW there, or replaces the level when `pulse.is_absolute` is set.
static func _add_pulse(line: Line, pulse: SignalState.Pulse, key: String, ref_key: String) -> void:
	if line.times_sec.is_empty():
		return
	var start_sec: float = maxf(pulse.start_sec, line.times_sec[0])
	var end_sec: float = minf(pulse.end_sec, line.times_sec[-1])
	if end_sec <= start_sec:
		return
	var target_v: float
	if pulse.is_absolute:
		var has_key: bool = pulse.has_pin(key)
		var has_ref: bool = not ref_key.is_empty() and pulse.has_pin(ref_key)
		if not has_key and not has_ref:
			return
		var key_v: float = pulse.get_volts(key) if has_key else line.get_volts(start_sec)
		if is_nan(key_v):
			key_v = 0.0
		var ref_v: float = pulse.get_volts(ref_key) if has_ref else 0.0
		target_v = key_v - ref_v
	else:
		var high_v: float = pulse.get_volts(key) - (pulse.get_volts(ref_key) if not ref_key.is_empty() else 0.0)
		if high_v == 0.0:
			return
		var base_v: float = line.get_volts(start_sec)
		if is_nan(base_v):
			base_v = 0.0
		target_v = base_v + high_v
	var from: int = line.times_sec.bsearch(start_sec, false)
	var to: int = line.times_sec.bsearch(end_sec)
	var before_v: float = line.get_volts(start_sec)
	if is_nan(before_v):
		before_v = 0.0
	var after_v: float = line.get_volts(end_sec)
	if is_nan(after_v):
		after_v = before_v
	var times_sec: PackedFloat64Array = line.times_sec.slice(0, from)
	var volts: PackedFloat64Array = line.volts.slice(0, from)
	times_sec.append_array([start_sec, start_sec, end_sec, end_sec])
	volts.append_array([before_v, target_v, target_v, after_v])
	times_sec.append_array(line.times_sec.slice(to))
	volts.append_array(line.volts.slice(to))
	line.times_sec = times_sec
	line.volts = volts
	line.is_sampled = false


## The part of the line between two times.
static func _cut(line: Line, start_sec: float, end_sec: float) -> Line:
	var part := Line.new()
	part.origin_sec = start_sec
	var from: int = line.times_sec.bsearch(start_sec)
	var to: int = line.times_sec.bsearch(end_sec, false)
	if from > 0 and from < line.times_sec.size() and line.times_sec[from] > start_sec:
		part.add(start_sec, line.get_volts(start_sec))
	part.times_sec.append_array(line.times_sec.slice(from, to))
	part.volts.append_array(line.volts.slice(from, to))
	if to > 0 and to < line.times_sec.size() and line.times_sec[to - 1] < end_sec:
		part.add(end_sec, line.get_volts(end_sec))
	return part


# ---------------------------------------------------------------------------
# Plans
# ---------------------------------------------------------------------------
static func get_plan(state: SignalState, key: String, ref_key: String, sec_per_div: float) -> Plan:
	var plans: Dictionary = state.plans.get_or_add(sec_per_div, {})
	var name: String = key if ref_key.is_empty() else key + " " + ref_key
	if plans.has(name):
		return plans[name]
	var plan := Plan.new()
	plans[name] = plan
	if not state.is_traceable():
		return plan
	var network: ScopeNetwork = ScopeNetwork.of_state(state)
	plan.node = network.find_node(state.topology, key)
	plan.ref_node = network.find_node(state.topology, ref_key) if not ref_key.is_empty() else -1
	var has_storage: bool = false
	for node: int in [plan.node, plan.ref_node]:
		if node < 0:
			continue
		var influence: ScopeNetwork.Influence = network.get_influence(node)
		has_storage = has_storage or influence.has_storage
		for i: int in influence.sources:
			var source: CircuitSource = state.sources.all[i]
			if not source.has_pulses() or plan.pulsing.has(i) or plan.averaged.has(i):
				continue
			if source.is_pulsing() and source.period_sec >= sec_per_div * LEAST_PERIOD_DIV:
				plan.pulsing.append(i)
			else:
				plan.averaged.append(i)
	if plan.pulsing.is_empty():
		plan.kind = Kind.RAMP if has_storage else Kind.HOLD
	else:
		plan.kind = Kind.WAVE if has_storage else Kind.EDGES
	return plan


## Works out the ripples of a plan. Returns false when that has to wait for the next picture.
func _find_ripples(state: SignalState, plan: Plan, sec_per_div: float) -> bool:
	if not plan.ripples.is_empty():
		return true
	# Pulse trains in step with each other are one wave
	var trains: Dictionary = {}
	for i: int in plan.pulsing:
		var source: CircuitSource = state.sources.all[i]
		var train: Array = [source.period_sec, source.start_sec]
		trains[train] = trains.get(train, PackedInt32Array()) + PackedInt32Array([i])
	for train: Array in trains:
		if state.waves.has(trains[train]):
			continue
		if periods_left <= 0:
			is_complete = false
			return false
		periods_left -= STEADY_PERIODS
		state.waves[trains[train]] = ScopeNetwork.of_state(state).trace_period(state, trains[train])
	for train: Array in trains:
		var ripple: Ripple = _make_ripple(state.waves[trains[train]], plan, sec_per_div * LEAST_GAP_DIV)
		ripple.period_sec = train[0]
		ripple.start_sec = train[1]
		plan.ripples.append(ripple)
	return true


static func _make_ripple(wave: ScopeNetwork.Wave, plan: Plan, gap_sec: float) -> Ripple:
	var ripple := Ripple.new()
	var times_sec: PackedFloat64Array = wave.times_sec
	var volts := PackedFloat64Array()
	for node_v: PackedFloat64Array in wave.volts:
		volts.append(_get_difference(node_v, plan))
	var area: float = 0.0
	for i: int in range(1, times_sec.size()):
		area += (volts[i] + volts[i - 1]) * 0.5 * (times_sec[i] - times_sec[i - 1])
	var mean_v: float = area / times_sec[-1]
	var last_sec: float = -INF
	for i: int in range(times_sec.size()):
		var is_edge: bool = (
			i == 0 or i == times_sec.size() - 1 or times_sec[i] == times_sec[i - 1] or times_sec[i] == times_sec[i + 1]
		)
		if is_edge or times_sec[i] - last_sec >= gap_sec:
			ripple.line.add(times_sec[i], volts[i] - mean_v)
			last_sec = times_sec[i]
	return ripple


# ---------------------------------------------------------------------------
# Trigger
# ---------------------------------------------------------------------------
## Where a steady pulse train passes the trigger level, from the start of its period.
class PeriodCrossings:
	extends RefCounted
	var period_sec: float = 0.0
	var start_sec: float = 0.0
	var rises_sec := PackedFloat64Array()
	var falls_sec := PackedFloat64Array()

	## Time of the first one from `time_sec` on, or INF.
	func find_next(time_sec: float, is_rising: bool) -> float:
		var phases_sec: PackedFloat64Array = rises_sec if is_rising else falls_sec
		var base_sec: float = start_sec + floorf((time_sec - start_sec) / period_sec) * period_sec
		for turn: int in range(2):
			for phase_sec: float in phases_sec:
				if base_sec + phase_sec >= time_sec:
					return base_sec + phase_sec
			base_sec += period_sec
		return INF


## Null when several pulse trains are mixed, or when their ripple is not worked out yet.
func find_period_crossings(
	state: SignalState, plan: Plan, volts: float, key: String, ref_key: String, sec_per_div: float, level_v: float
) -> PeriodCrossings:
	var first: CircuitSource = state.sources.all[plan.pulsing[0]]
	for i: int in plan.pulsing:
		var source: CircuitSource = state.sources.all[i]
		if source.period_sec != first.period_sec or source.start_sec != first.start_sec:
			return null
	if plan.kind == Kind.WAVE and not _find_ripples(state, plan, sec_per_div):
		return null
	var name := Vector2(level_v, snappedf(volts, STEADY_V))
	if plan.crossings.has(name):
		return plan.crossings[name]
	# The first of three periods only finds out on which side the line is
	var steps: int = ceili(first.period_sec * 3.0 / STEP_SEC)
	var times_sec := PackedFloat64Array()
	var steady_v := PackedFloat64Array()
	for i: int in range(steps):
		times_sec.append(first.start_sec + i * STEP_SEC)
		steady_v.append(volts)
	var line := Line.new()
	_add_run(line, times_sec, steady_v, 0, steps, volts, state, key, ref_key, sec_per_div)
	var found: ScopeMeter.Crossings = ScopeMeter.find_crossings(
		line.times_sec, line.volts, level_v, Oscilloscope.HYSTERESIS_V
	)
	var crossings := PeriodCrossings.new()
	crossings.period_sec = first.period_sec
	crossings.start_sec = first.start_sec
	var from_sec: float = first.start_sec + first.period_sec * 0.999
	crossings.rises_sec = _get_phases(found.rises_sec, from_sec, first)
	crossings.falls_sec = _get_phases(found.falls_sec, from_sec, first)
	if plan.crossings.size() >= MAX_KEPT_CROSSINGS:
		plan.crossings.clear()
	plan.crossings[name] = crossings
	return crossings


## Those of the times that are in the period from `from_sec` on, counted from its start.
static func _get_phases(times_sec: PackedFloat64Array, from_sec: float, source: CircuitSource) -> PackedFloat64Array:
	var phases_sec := PackedFloat64Array()
	for time_sec: float in times_sec:
		if time_sec >= from_sec and time_sec < from_sec + source.period_sec:
			phases_sec.append(maxf(time_sec - source.start_sec - source.period_sec, 0.0))
	return phases_sec
