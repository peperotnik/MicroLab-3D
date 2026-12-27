class_name ScopeColumns
extends RefCounted
## The samples of a slow time/div, reduced to what one column of pixels can show: the first, the lowest, the highest and the last one,
## so no spike gets lost. A screen of 1 s/div has 10,000 samples per line. While it scrolls, only the new ones are looked at.

## Columns of a screen. Each is one pixel wide.
const COUNT: int = 320
const TOLERANCE_SEC: float = 0.0000001


## Points of a line, ready to be scaled to the screen.
class Drawn:
	extends RefCounted
	## x = seconds after `base_sec`, y = volts. A gap is a point with NAN.
	var points := PackedVector2Array()
	var base_sec: float = 0.0


var _column_sec: float = 0.0
var _epoch: int = -1
var _base_sec: float = 0.0
## Number of the first sample that is in no finished column yet.
var _next: int = 0
## Finished columns of each channel, and of CH1 - CH2.
var _points: Array[PackedVector2Array] = []


static func reduce(times_sec: PackedFloat64Array, volts: PackedFloat64Array, column_sec: float, base_sec: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	# Indices of the samples that are left of this column. Up to 10,000 samples go through here, so the loop does only what it must.
	var first: int = -1
	var lowest: int = 0
	var highest: int = 0
	var low_v: float = 0.0
	var high_v: float = 0.0
	var column_end_sec: float = 0.0
	var is_gap: bool = false
	var count: int = times_sec.size()
	for i: int in range(count + 1):
		var value: float = volts[i] if i < count else NAN
		if first >= 0 and i < count and times_sec[i] < column_end_sec:
			if value < low_v:
				low_v = value
				lowest = i
				continue
			if value > high_v:
				high_v = value
				highest = i
				continue
			if value == value:
				continue
		# A new column, a gap or the end
		if first >= 0:
			var previous: int = -1
			for index: int in [first, mini(lowest, highest), maxi(lowest, highest), i - 1]:
				if index != previous:
					previous = index
					points.append(Vector2(times_sec[index] - base_sec, volts[index]))
		if i == count:
			break
		if value != value:
			first = -1
			if not is_gap:
				is_gap = true
				points.append(Vector2(times_sec[i] - base_sec, NAN))
			continue
		is_gap = false
		first = i
		lowest = i
		highest = i
		low_v = value
		high_v = value
		column_end_sec = (floorf((times_sec[i] + TOLERANCE_SEC) / column_sec) + 1.0) * column_sec - TOLERANCE_SEC
	return points


## All points, for lines that have few.
static func copy(times_sec: PackedFloat64Array, volts: PackedFloat64Array, base_sec: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	points.resize(times_sec.size())
	for i: int in range(points.size()):
		points[i] = Vector2(times_sec[i] - base_sec, volts[i])
	return points


## The newest samples of all channels from `start_sec` on, and of the first minus the second one. One more on the left, so that the
## lines reach the edge.
func scroll(buffer: ScopeBuffer, start_sec: float, column_sec: float) -> Array[Drawn]:
	var channel_count: int = buffer.get_channel_count()
	if _epoch != buffer.get_epoch() or column_sec != _column_sec or _next < buffer.get_first_number():
		_epoch = buffer.get_epoch()
		_column_sec = column_sec
		_next = buffer.find_number(start_sec - column_sec)
		_base_sec = start_sec
		_points.clear()
		for i: int in range(channel_count + 1):
			_points.append(PackedVector2Array())
	var fresh: ScopeBuffer.Trace = buffer.copy_from(_next)
	var math_v: PackedFloat64Array = fresh.volts[0].duplicate()
	for i: int in range(math_v.size()):
		math_v[i] -= fresh.volts[1][i]
	fresh.volts.append(math_v)
	# The last column still grows
	var open_sec: float = floorf((buffer.get_last_sec() + TOLERANCE_SEC) / column_sec) * column_sec - TOLERANCE_SEC
	var done: int = fresh.times_sec.bsearch(open_sec)
	_next += done
	var result: Array[Drawn] = []
	for i: int in range(channel_count + 1):
		if done > 0:
			_append(_points[i], reduce(fresh.times_sec.slice(0, done), fresh.volts[i].slice(0, done), column_sec, _base_sec))
		var drawn := Drawn.new()
		drawn.base_sec = _base_sec
		var from: int = maxi(_points[i].bsearch(Vector2(start_sec - _base_sec, -INF)) - 1, 0)
		drawn.points = _points[i].slice(from)
		_append(drawn.points, reduce(fresh.times_sec.slice(done), fresh.volts[i].slice(done), column_sec, _base_sec))
		result.append(drawn)
	if start_sec - _base_sec > maxf(_column_sec * COUNT, 1.0):
		_drop_before(start_sec)
	return result


## A gap that goes on stays one point.
static func _append(points: PackedVector2Array, more: PackedVector2Array) -> void:
	if points.size() > 0 and more.size() > 0 and is_nan(points[-1].y) and is_nan(more[0].y):
		more.remove_at(0)
	points.append_array(more)


## Also keeps the numbers small, for a Vector2 has only 32 bits for each.
func _drop_before(start_sec: float) -> void:
	var shift := Transform2D(0.0, Vector2(_base_sec - start_sec, 0.0))
	for i: int in range(_points.size()):
		var from: int = maxi(_points[i].bsearch(Vector2(start_sec - _base_sec, -INF)) - 1, 0)
		_points[i] = shift * _points[i].slice(from)
	_base_sec = start_sec
