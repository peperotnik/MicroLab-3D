class_name ScopeBuffer
extends RefCounted
## Ring buffer of the oscilloscope: one time and one voltage per channel for each sample, with the oldest sample making room for the
## newest. All arrays get their full size at the start, so recording never allocates. NAN is a sample without a voltage, such as on
## a floating pin.

## 16 s at one sample per ms: the 10 s of the slowest timebase, and enough after a trigger to center it.
const CAPACITY: int = 16384
## The SignalState of older samples than these is forgotten. No picture that needs them is longer.
const STATES_KEPT: int = 4096
const MOST_STATES_COPIED: int = 1500


## Samples in the order of time, copied out of the ring.
class Trace:
	extends RefCounted
	var times_sec := PackedFloat64Array()
	## One array for each channel.
	var volts: Array[PackedFloat64Array] = []
	## SignalState of each sample or null, unless there are too many samples to need them.
	var states: Array[SignalState] = []
	## The pulses on the wires during this time that no sample knows, in the order of their start.
	var pulses: Array[SignalState.Pulse] = []

	var _distinct_states: Array[SignalState] = []

	## Each SignalState once for every run of samples with it.
	func get_distinct_states() -> Array[SignalState]:
		if _distinct_states.is_empty():
			var last: SignalState = null
			for state: SignalState in states:
				if state != last:
					_distinct_states.append(state)
					last = state
		return _distinct_states


var _times_sec := PackedFloat64Array()
var _volts: Array[PackedFloat64Array] = []
var _states: Array[SignalState] = []
## Where the next sample goes.
var _head: int = 0
var _count: int = 0
## Samples since the start of the program, which gives each one a number of its own.
var _total: int = 0
## Goes up whenever samples are taken away or changed.
var _epoch: int = 0


func _init(channel_count: int) -> void:
	_times_sec.resize(CAPACITY)
	_states.resize(CAPACITY)
	for i: int in range(channel_count):
		var volts := PackedFloat64Array()
		volts.resize(CAPACITY)
		_volts.append(volts)


func clear() -> void:
	var last: SignalState = _states[_to_slot(_count - 1)] if _count > 0 else null
	if last != null:
		last.previous = null
	_head = 0
	_count = 0
	_epoch += 1
	_states.fill(null)


## Takes the voltages of one channel out of all samples.
func clear_channel(channel: int) -> void:
	_volts[channel].fill(NAN)
	_epoch += 1


## `volts` has one value for each channel. Samples must come in the order of time.
func append(time_sec: float, volts: PackedFloat64Array, state: SignalState = null) -> void:
	_times_sec[_head] = time_sec
	for i: int in range(_volts.size()):
		_volts[i][_head] = volts[i]
	_states[_head] = state
	_forget_state((_head + CAPACITY - STATES_KEPT) % CAPACITY)
	_head = (_head + 1) % CAPACITY
	_count = mini(_count + 1, CAPACITY)
	_total += 1


## Each state knows the one before it, so that has to go too.
func _forget_state(slot: int) -> void:
	if _states[slot] == null:
		return
	var next: SignalState = _states[(slot + 1) % CAPACITY]
	if next != null and next != _states[slot]:
		next.previous = null
	_states[slot] = null


func get_count() -> int:
	return _count


func get_channel_count() -> int:
	return _volts.size()


func get_epoch() -> int:
	return _epoch


## Number of the oldest sample. Unlike an index, a number stays with its sample.
func get_first_number() -> int:
	return _total - _count


## Number of the first sample at or after this time.
func find_number(time_sec: float) -> int:
	return get_first_number() + _find(time_sec)


## All samples from the one with this number on, without their states.
func copy_from(number: int) -> Trace:
	var trace := Trace.new()
	var from: int = number - get_first_number()
	trace.times_sec = _copy(_times_sec, from, _count)
	for volts: PackedFloat64Array in _volts:
		trace.volts.append(_copy(volts, from, _count))
	return trace


## 0 is the oldest sample.
func get_time_sec(index: int) -> float:
	return _times_sec[_to_slot(index)]


func get_voltage_v(channel: int, index: int) -> float:
	return _volts[channel][_to_slot(index)]


## NAN while there are no samples.
func get_first_sec() -> float:
	return get_time_sec(0) if _count > 0 else NAN


func get_last_sec() -> float:
	return get_time_sec(_count - 1) if _count > 0 else NAN


## All samples from `start_sec` to `end_sec`, and one more on each side so that a line reaches both ends.
func copy_range(start_sec: float, end_sec: float) -> Trace:
	var trace := Trace.new()
	var from: int = maxi(_find(start_sec) - 1, 0)
	var to: int = mini(_find(end_sec) + 2, _count)
	trace.times_sec = _copy(_times_sec, from, to)
	for volts: PackedFloat64Array in _volts:
		trace.volts.append(_copy(volts, from, to))
	if to > from and to - from <= MOST_STATES_COPIED:
		var first: int = _to_slot(from)
		trace.states = _states.slice(first, first + to - from)
		if first + to - from > CAPACITY:
			trace.states.append_array(_states.slice(0, first + to - from - CAPACITY))
	return trace


func _copy(ring: PackedFloat64Array, from: int, to: int) -> PackedFloat64Array:
	if to <= from:
		return PackedFloat64Array()
	var first: int = _to_slot(from)
	var length: int = to - from
	if first + length <= CAPACITY:
		return ring.slice(first, first + length)
	var part: PackedFloat64Array = ring.slice(first)
	part.append_array(ring.slice(0, first + length - CAPACITY))
	return part


## Index of the first sample at or after this time.
func _find(time_sec: float) -> int:
	var low: int = 0
	var high: int = _count
	while low < high:
		var middle: int = (low + high) >> 1
		if get_time_sec(middle) < time_sec:
			low = middle + 1
		else:
			high = middle
	return low


func _to_slot(index: int) -> int:
	return (_head - _count + index + CAPACITY) % CAPACITY
