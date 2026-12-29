class_name Oscilloscope
extends Node3D
## Four-channel oscilloscope with a shared reference probe. It owns the 3D probes, records the voltage between each channel and REF
## while the simulation runs, and finds the triggers. OscilloscopePanel draws what get_view() returns.
##
## The simulator calls it once per step of 1 ms, with averages of everything faster. The scope keeps the SignalState of each step
## next to them, and ScopeTracer draws the real edges and ripples from it once the time/div is short enough to show them.
## Probes stay on their pins when the simulation stops, when the window is closed and when another tool is used. Nothing here changes
## the project: to_dict() only goes into a file that is saved for another reason.

## The window, a probe or a setting changed. New samples do not emit it, see get_revision().
signal changed

enum Probe { CH1, CH2, CH3, CH4, REF }
## Two moments and two voltages to measure between.
enum Cursor { T1, T2, V1, V2 }

const CHANNEL_COUNT: int = 4
const PROBE_COUNT: int = 5
## Place of CH1 - CH2 in View.lines, behind the channels.
const MATH: int = CHANNEL_COUNT
## Nothing to clip, see get_target().
const NO_PROBE: int = -1

const DIVISIONS_X: int = 10
const DIVISIONS_Y: int = 8
const VOLTS_PER_DIV: Array[float] = [0.2, 0.5, 1.0, 2.0, 5.0, 10.0]
const DEFAULT_VOLTS_PER_DIV: float = 2.0
const MAX_OFFSET_DIV: float = 3.5
const TIMES_PER_DIV_SEC: Array[float] = [
	0.0001, 0.0002, 0.0005, 0.001, 0.002, 0.005, 0.01, 0.02, 0.05, 0.1, 0.2, 0.5, 1.0,
]
const DEFAULT_TIME_PER_DIV_SEC: float = 0.1
const MAX_TRIGGER_V: float = 50.0
const DEFAULT_TRIGGER_V: float = 1.65
const DC: String = "DC"
const AC: String = "AC"
const RISING: String = "rising"
const FALLING: String = "falling"
const AUTO: String = "auto"
const NORMAL: String = "normal"
const SINGLE: String = "single"
const TRIGGER_MODES: Array[String] = [AUTO, NORMAL, SINGLE]

## A signal must have been this far on the other side of the trigger level before it can cross it again.
const HYSTERESIS_V: float = 0.002
## How long "auto" keeps a triggered picture without another trigger, in screens. A little more than one, so that a signal with one
## edge per screen stands still.
const AUTO_HOLD_SCREENS: float = 1.25
## And at least this long, so that servo pulses and the echoes of an HC-SR04 stand still at a fast time/div too.
const LEAST_AUTO_HOLD_SEC: float = 0.15
## auto_scale() looks at least this far back, so that it sees both levels of a slow blink.
const AUTO_SCALE_SEC: float = 2.0
## Divisions that auto_scale() fills with one trace, when one, two, three or four of them share the screen, and how far the
## centers of two neighbors are apart then.
const AUTO_SCALE_ROOMS_DIV: Array[float] = [6.0, 3.0, 2.0, 1.5]
const AUTO_SCALE_GAPS_DIV: Array[float] = [0.0, 4.0, 2.5, 2.0]
const TIME_TOLERANCE_SEC: float = 0.0000001
## An ECHO is never longer than this, and pulses are kept as long as the samples.
const LONGEST_PULSE_SEC: float = 0.05
const KEPT_PULSES_SEC: float = 17.0
## Maximum synthesized pulses retained in memory so sustained bus traffic stays fast.
const MAX_KEPT_PULSES: int = 1024
## The trigger may have ScopeTracer.MAX_NEW_PERIODS worked out in this much simulated time, about a frame.
const REFILL_SEC: float = 0.016

## The four differ in lightness too, for people who cannot tell their hues apart.
const PROBE_NAMES: Array[String] = ["CH1", "CH2", "CH3", "CH4", "REF"]
const PROBE_COLORS: Array[Color] = [
	Color(0.93, 0.74, 0.08), Color(0.08, 0.60, 0.62), Color(0.84, 0.20, 0.42), Color(0.42, 0.72, 0.16), Color(0.07, 0.07, 0.08),
]
## CH1 and CH3 lean to the left, CH2 and CH4 to the right, and REF stands almost straight between them.
const PROBE_SIDES: Array[float] = [-1.0, 1.0, -0.5, 0.6, 0.15]
## Where the cursors are at first, in divisions from the middle of the screen.
const DEFAULT_CURSORS_DIV: Array[float] = [-2.0, 2.0, 1.0, -1.0]


## Settings of one channel.
class Channel:
	extends RefCounted
	var enabled: bool = true
	var volts_per_div: float = DEFAULT_VOLTS_PER_DIV
	## Where 0 V is, in divisions above the middle of the screen.
	var offset_div: float = 0.0
	## "DC", or "AC" to take the average over the screen away.
	var coupling: String = DC


## The pin that a probe is clipped to.
class Clip:
	extends RefCounted
	## Untyped, because it may already have been freed.
	var component: Variant = null
	var pin_id: String = ""

	func is_attached() -> bool:
		return Multimeter.is_probeable(component, pin_id)

	func get_key() -> String:
		return CircuitGraph.make_pin_key((component as ComponentInstance).instance_id, pin_id) if is_attached() else ""


## What the screen shows.
class View:
	extends RefCounted
	var start_sec: float = 0.0
	var span_sec: float = 0.0
	## NAN while nothing triggered this picture. Otherwise it is in the middle of the screen.
	var trigger_sec: float = NAN
	var trace: ScopeBuffer.Trace = null
	## The line of each channel, and of CH1 - CH2 at MATH. Null for those that are off or on no pin. Use get_line() for MATH.
	var lines: Array[ScopeTracer.Line] = [null, null, null, null, null]
	## What to draw of the lines that are plain samples. Null for the others, which are drawn as they are.
	var drawn: Array[ScopeColumns.Drawn] = [null, null, null, null, null]
	## CH1 and CH2 if CH1 - CH2 is shown, also when they are off themselves.
	var math_lines: Array[ScopeTracer.Line] = []
	## False while a ripple is still being worked out.
	var is_complete: bool = true

	## Line -> result, see measure().
	var _measured: Dictionary = {}

	## CH1 - CH2 is only worked out when somebody needs it.
	func get_line(line: int) -> ScopeTracer.Line:
		if line == MATH and lines[MATH] == null and not math_lines.is_empty():
			lines[MATH] = ScopeMeter.subtract(math_lines[0], math_lines[1])
		return lines[line]

	## ScopeMeter.measure() for one of the lines.
	func measure(line: int, is_ac: bool = false) -> Dictionary:
		if get_line(line) == null:
			return {}
		var key: int = line * 2 + int(is_ac)
		if not _measured.has(key):
			var start: float = lines[line].origin_sec
			_measured[key] = ScopeMeter.measure(lines[line], start, start + span_sec, is_ac)
		return _measured[key]


var channels: Array[Channel] = [Channel.new(), Channel.new(), Channel.new(), Channel.new()]

var _simulator: CircuitSimulator = null
var _sounds: SoundEffects = null
var _clips: Array[Clip] = [Clip.new(), Clip.new(), Clip.new(), Clip.new(), Clip.new()]
var _probes: Array[OscilloscopeProbe] = []
## CircuitGraph.make_pin_key() of each clip, or "".
var _keys := PackedStringArray(["", "", "", "", ""])
var _is_open: bool = false
var _target: int = NO_PROBE

var _time_per_div_sec: float = DEFAULT_TIME_PER_DIV_SEC
var _trigger_source: int = 0
var _trigger_edge: String = RISING
var _trigger_level_v: float = DEFAULT_TRIGGER_V
var _trigger_mode: String = AUTO
## The channel that the V cursors belong to.
var _selected: int = Probe.CH1
var _has_time_cursors: bool = false
var _has_volt_cursors: bool = false
var _cursors_div: Array[float] = DEFAULT_CURSORS_DIV.duplicate()
var _has_math: bool = false
var _bus_decoders: Array[ScopeBusDecoder] = []
var _live_decoder := LiveBusDecoder.new()

var _running: bool = true
## "single" has its picture and stopped by itself.
var _was_stopped_by_trigger: bool = false
var _buffer := ScopeBuffer.new(CHANNEL_COUNT)
## Reused for every sample.
var _sample_v := PackedFloat64Array([NAN, NAN, NAN, NAN])
var _tracer := ScopeTracer.new()
var _columns := ScopeColumns.new()
## The pulses of the last seconds that no sample knows, see SignalState.Pulse.
var _pulses: Array[SignalState.Pulse] = []
var _last_state: SignalState = null
## How the trigger source behaves in the present state, and for which settings that was found out.
var _plan: ScopeTracer.Plan = null
var _plan_state: SignalState = null
var _plan_settings: int = -1
## Volts of the trigger source in the last sample. The trigger itself looks at the points between the samples too.
var _last_source_v: float = NAN
## The keys that the samples were taken with.
var _recorded_keys := PackedStringArray(["", "", "", "", ""])
var _refill_sec: float = 0.0
var _last_trigger_v: float = NAN
var _last_trigger_sec: float = NAN
var _last_time_sec: float = NAN
## The signal was on the far side of the level since the last trigger.
var _is_trigger_ready: bool = false
## A trigger whose second half of the screen is not recorded yet, or NAN.
var _pending_sec: float = NAN
## The trigger of the present picture, or NAN, and a copy of its samples for when the ring has lost them.
var _shown_sec: float = NAN
var _shown_trace: ScopeBuffer.Trace = null
var _revision: int = 0
## The same without the samples.
var _settings_revision: int = 0
var _view: View = null
var _view_revision: int = -1
var _view_settings: int = -1
## What refresh() told last.
var _told: Array = []


func _init() -> void:
	_live_decoder.setup(self)
	for i: int in range(PROBE_COUNT):
		var probe := OscilloscopeProbe.create("%sProbe" % PROBE_NAMES[i], PROBE_COLORS[i], PROBE_SIDES[i])
		_probes.append(probe)
		add_child(probe)


func setup(simulator: CircuitSimulator) -> void:
	_simulator = simulator
	refresh()


func get_simulator() -> CircuitSimulator:
	return _simulator


func get_pin_key(probe: int) -> String:
	return _keys[probe] if probe >= 0 and probe < PROBE_COUNT else ""


## Clicks for placed probes and buttons. Optional.
func setup_sounds(sounds: SoundEffects) -> void:
	_sounds = sounds


# ---------------------------------------------------------------------------
# Window and probes
# ---------------------------------------------------------------------------
## True while its window and its probes are shown.
func is_open() -> bool:
	return _is_open


## Closing it hides the probes, but they stay clipped to their pins.
func set_open(open: bool) -> void:
	if _is_open == open:
		return
	_is_open = open
	if not open:
		_target = NO_PROBE
	elif _running:
		# It does not record while it is closed
		clear_samples()
	refresh()


## The Probe that the next click on a pin clips, or NO_PROBE.
func get_target() -> int:
	return _target


func set_target(probe: int) -> void:
	probe = clampi(probe, NO_PROBE, PROBE_COUNT - 1)
	if _target == probe:
		return
	_target = probe
	changed.emit()


## The first probe that is not on a pin, or NO_PROBE.
func get_next_free_probe() -> int:
	for i: int in range(PROBE_COUNT):
		if not is_attached(i):
			return i
	return NO_PROBE


## Clips the target to a pin. The next free probe is the target after that.
func place_probe(comp: ComponentInstance, pin_id: String) -> bool:
	if not _is_open or _target == NO_PROBE or not attach_probe(_target, comp, pin_id):
		return false
	set_target(get_next_free_probe())
	return true


## Clips a probe to a pin, away from the one where it was.
func attach_probe(probe: int, comp: ComponentInstance, pin_id: String) -> bool:
	if not Multimeter.is_probeable(comp, pin_id):
		return false
	_clips[probe].component = comp
	_clips[probe].pin_id = pin_id
	if _sounds != null:
		_sounds.play(SoundEffects.Sound.PLUG)
	_forget_samples_of(probe)
	refresh()
	return true


## Returns false when the probe was on no pin.
func clear_probe(probe: int) -> bool:
	if _clips[probe].pin_id.is_empty():
		return false
	_clips[probe] = Clip.new()
	_forget_samples_of(probe)
	refresh()
	return true


func clear_probes() -> bool:
	var had_any: bool = false
	for i: int in range(PROBE_COUNT):
		had_any = clear_probe(i) or had_any
	return had_any


func is_attached(probe: int) -> bool:
	return _clips[probe].is_attached()


func get_component(probe: int) -> ComponentInstance:
	return _clips[probe].component as ComponentInstance if is_attached(probe) else null


func get_pin_id(probe: int) -> String:
	return _clips[probe].pin_id if is_attached(probe) else ""


## "<Component>.<Pin>", or "" while the probe is on no pin.
func get_pin_label(probe: int) -> String:
	return "%s.%s" % [get_component(probe).component_data.get_localized_name(), get_pin_id(probe)] if is_attached(probe) else ""


func get_reference_label() -> String:
	return tr("REF: %s") % get_pin_label(Probe.REF) if is_attached(Probe.REF) else tr("REF: Auto GND")


func get_probe_node(probe: int) -> OscilloscopeProbe:
	return _probes[probe]


## Drops the probes of deleted parts and moves the others. Call it after anything in the circuit or layout changed.
func refresh() -> void:
	for i: int in range(PROBE_COUNT):
		if not _clips[i].pin_id.is_empty() and not _clips[i].is_attached():
			_clips[i] = Clip.new()
			_forget_samples_of(i)
		_keys[i] = _clips[i].get_key()
	update_probe_positions()
	if _simulator != null:
		_simulator.set_step_listener(_on_steps if _is_open and _has_channel() else Callable())
	# The workshop calls this for every change in the circuit, also for those that nobody sees here
	var news: Array = [
		_is_open, _keys.duplicate(), _simulator != null and _simulator.is_running(),
		_simulator != null and _simulator.has_short_circuit(),
	]
	if news != _told:
		_told = news
		_touch()


## Keeps the tips on their pins while components move or rotate.
func update_probe_positions() -> void:
	for i: int in range(PROBE_COUNT):
		_probes[i].visible = _is_open and is_attached(i)
		if _probes[i].visible:
			var comp: ComponentInstance = get_component(i)
			var tip_mm: Vector3 = comp.get_pin_collider_world_position_mm(_clips[i].pin_id)
			# The drawn position: a part on a flipped board is not at its resting pose
			_probes[i].set_tip_position_mm(tip_mm, tip_mm - Units.to_mm_v3(comp.position))


# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------
func set_channel_enabled(channel: int, enabled: bool) -> void:
	channels[channel].enabled = enabled
	_touch()


func set_volts_per_div(channel: int, volts: float) -> void:
	channels[channel].volts_per_div = VOLTS_PER_DIV[_find_nearest(VOLTS_PER_DIV, volts)]
	_touch()


## One step up (+1) or down (-1).
func step_volts_per_div(channel: int, direction: int) -> void:
	set_volts_per_div(channel, _get_step(VOLTS_PER_DIV, channels[channel].volts_per_div, direction))


func set_offset_div(channel: int, offset_div: float) -> void:
	channels[channel].offset_div = clampf(offset_div, -MAX_OFFSET_DIV, MAX_OFFSET_DIV)
	_touch()


func set_coupling(channel: int, coupling: String) -> void:
	channels[channel].coupling = AC if coupling == AC else DC
	_touch()


func get_time_per_div_sec() -> float:
	return _time_per_div_sec


func set_time_per_div_sec(sec: float) -> void:
	_time_per_div_sec = TIMES_PER_DIV_SEC[_find_nearest(TIMES_PER_DIV_SEC, sec)]
	if not is_nan(_shown_sec):
		_keep_trace()
	_touch()


func step_time_per_div(direction: int) -> void:
	set_time_per_div_sec(_get_step(TIMES_PER_DIV_SEC, _time_per_div_sec, direction))


func get_span_sec() -> float:
	return _time_per_div_sec * DIVISIONS_X


func get_trigger_source() -> int:
	return _trigger_source


func set_trigger_source(channel: int) -> void:
	_trigger_source = clampi(channel, 0, CHANNEL_COUNT - 1)
	_rearm()


func get_trigger_edge() -> String:
	return _trigger_edge


func set_trigger_edge(edge: String) -> void:
	_trigger_edge = FALLING if edge == FALLING else RISING
	_rearm()


func get_trigger_level_v() -> float:
	return _trigger_level_v


## Counts from REF, also with AC coupling.
func set_trigger_level_v(volts: float) -> void:
	_trigger_level_v = clampf(volts, -MAX_TRIGGER_V, MAX_TRIGGER_V)
	_rearm()


func get_trigger_mode() -> String:
	return _trigger_mode


## "single" is armed at once, also after it stopped.
func set_trigger_mode(mode: String) -> void:
	_trigger_mode = mode if mode in TRIGGER_MODES else AUTO
	if _trigger_mode == SINGLE or _was_stopped_by_trigger:
		set_running(true)
	_rearm()


func is_running() -> bool:
	return _running


## Stop freezes the picture. Run starts a new recording, and arms "single" again.
func set_running(running: bool) -> void:
	if running:
		clear_samples()
	else:
		_running = false
		_touch()


## True after "single" stopped by itself.
func is_stopped_by_trigger() -> bool:
	return _was_stopped_by_trigger


## Empties the screen and starts to record anew. For the start and the end of a simulation. Probes and settings stay.
func clear_samples() -> void:
	_running = true
	_was_stopped_by_trigger = false
	_buffer.clear()
	_last_time_sec = NAN
	_last_state = null
	_last_source_v = NAN
	_plan = null
	_plan_state = null
	_refill_sec = 0.0
	_pulses.clear()
	_shown_sec = NAN
	_shown_trace = null
	_rearm()


## Fits the traces of all channels in use on the screen and puts the trigger level in the middle of its signal. Returns false when
## there was nothing to look at.
func auto_scale() -> bool:
	var used: Array[int] = []
	var ranges: Dictionary = {}
	for i: int in range(CHANNEL_COUNT):
		if not channels[i].enabled or not is_attached(i):
			continue
		var measured: Dictionary = _measure_recent(i)
		if not measured.is_empty():
			used.append(i)
			ranges[i] = measured
	if used.is_empty():
		return false
	var room_div: float = AUTO_SCALE_ROOMS_DIV[used.size() - 1]
	for place: int in range(used.size()):
		var i: int = used[place]
		var channel: Channel = channels[i]
		var low_v: float = minf(ranges[i]["min_v"], 0.0)
		var high_v: float = maxf(ranges[i]["max_v"], 0.0)
		if channel.coupling == AC:
			low_v = ranges[i]["min_v"] - ranges[i]["mean_v"]
			high_v = ranges[i]["max_v"] - ranges[i]["mean_v"]
		var center_div: float = ((used.size() - 1) * 0.5 - place) * AUTO_SCALE_GAPS_DIV[used.size() - 1]
		channel.volts_per_div = DEFAULT_VOLTS_PER_DIV
		if high_v - low_v > HYSTERESIS_V:
			channel.volts_per_div = VOLTS_PER_DIV[-1]
			for volts: float in VOLTS_PER_DIV:
				if (high_v - low_v) / volts <= room_div + 0.001:
					channel.volts_per_div = volts
					break
		channel.offset_div = clampf(
			snappedf(center_div - (low_v + high_v) * 0.5 / channel.volts_per_div, 0.5), -MAX_OFFSET_DIV, MAX_OFFSET_DIV
		)
	if not used.has(_trigger_source):
		_trigger_source = used[0]
	var source: Dictionary = ranges[_trigger_source]
	set_trigger_level_v(snappedf((source["min_v"] + source["max_v"]) * 0.5, 0.01))
	return true


static func _find_nearest(steps: Array[float], value: float) -> int:
	var best: int = 0
	for i: int in range(steps.size()):
		if absf(log(steps[i] / maxf(value, 0.000001))) < absf(log(steps[best] / maxf(value, 0.000001))):
			best = i
	return best


static func _get_step(steps: Array[float], value: float, direction: int) -> float:
	return steps[clampi(_find_nearest(steps, value) + direction, 0, steps.size() - 1)]


# ---------------------------------------------------------------------------
# Cursors, math and decoders
# ---------------------------------------------------------------------------
## The channel whose settings the window shows, and to whose scale the V cursors belong.
func get_selected_channel() -> int:
	return _selected


func set_selected_channel(channel: int) -> void:
	_selected = clampi(channel, 0, CHANNEL_COUNT - 1)
	_touch()


func has_time_cursors() -> bool:
	return _has_time_cursors


func set_time_cursors(shown: bool) -> void:
	_has_time_cursors = shown
	_touch()


func has_volt_cursors() -> bool:
	return _has_volt_cursors


func set_volt_cursors(shown: bool) -> void:
	_has_volt_cursors = shown
	_touch()


## Divisions right of the middle of the screen for T1 and T2, and above it for V1 and V2. They stay there when the scale changes.
func get_cursor_div(cursor: Cursor) -> float:
	return _cursors_div[cursor]


func set_cursor_div(cursor: Cursor, div: float) -> void:
	var most_div: float = (DIVISIONS_X if cursor <= Cursor.T2 else DIVISIONS_Y) * 0.5
	_cursors_div[cursor] = clampf(div, -most_div, most_div)
	_touch()


## Puts T1 or T2 at a time after the middle of the screen, where the trigger is.
func set_cursor_sec(cursor: Cursor, sec: float) -> void:
	set_cursor_div(cursor, sec / _time_per_div_sec)


## Puts V1 or V2 at a voltage of the selected channel.
func set_cursor_v(cursor: Cursor, volts: float) -> void:
	set_cursor_div(cursor, volts / channels[_selected].volts_per_div + channels[_selected].offset_div)


## { "t1_sec", "t2_sec", "dt_sec", "hz", "v1_v", "v2_v", "dv_v" }. The frequency is 1 / ΔT, or NAN while both are at the same time.
func get_cursor_values() -> Dictionary:
	var channel: Channel = channels[_selected]
	var t1_sec: float = _cursors_div[Cursor.T1] * _time_per_div_sec
	var t2_sec: float = _cursors_div[Cursor.T2] * _time_per_div_sec
	var v1_v: float = (_cursors_div[Cursor.V1] - channel.offset_div) * channel.volts_per_div
	var v2_v: float = (_cursors_div[Cursor.V2] - channel.offset_div) * channel.volts_per_div
	return {
		"t1_sec": t1_sec, "t2_sec": t2_sec, "dt_sec": t2_sec - t1_sec,
		"hz": 1.0 / absf(t2_sec - t1_sec) if absf(t2_sec - t1_sec) > 0.000000001 else NAN,
		"v1_v": v1_v, "v2_v": v2_v, "dv_v": v2_v - v1_v,
	}


## CH1 - CH2, drawn with the volts/div of CH1 around the middle of the screen.
func has_math() -> bool:
	return _has_math


func set_math(shown: bool) -> void:
	_has_math = shown
	_touch()


## ScopeMeter.measure() for CH1 - CH2, or {} while it is off or one of the two has no voltage.
func get_math_measurements() -> Dictionary:
	return get_view().measure(MATH) if _has_math else {}


## Gives a decoder a lane below the traces. Without any there are no lanes.
func add_bus_decoder(decoder: ScopeBusDecoder) -> void:
	if not _bus_decoders.has(decoder):
		_bus_decoders.append(decoder)
		_touch()


func remove_bus_decoder(decoder: ScopeBusDecoder) -> void:
	_bus_decoders.erase(decoder)
	_touch()


func get_bus_decoders() -> Array[ScopeBusDecoder]:
	return _bus_decoders


func get_live_bus_decoder() -> LiveBusDecoder:
	return _live_decoder


## Selects the live bus decoder protocol ("OFF", "I2C", "SPI", "UART"). Never marks the project dirty.
func set_bus_decoder_protocol(protocol: String) -> void:
	_live_decoder.set_protocol(protocol)
	if _live_decoder.is_active():
		if not _bus_decoders.has(_live_decoder):
			_bus_decoders.append(_live_decoder)
	else:
		_bus_decoders.erase(_live_decoder)
	_touch()


func get_bus_decoder_protocol() -> String:
	return _live_decoder.get_protocol_mode()


func set_bus_decoder_channel(role: String, channel: int) -> void:
	_live_decoder.set_channel(role, channel)
	_touch()


func get_bus_decoder_channel(role: String) -> int:
	return _live_decoder.get_channel(role)


func set_bus_decoder_baud(baud: int) -> void:
	_live_decoder.set_uart_baud(baud)
	_touch()


func get_bus_decoder_baud() -> int:
	return _live_decoder.get_uart_baud()


## Headless inspection getter for live decoded frames (no GPU readback required).
func get_bus_decoder_state() -> Dictionary:
	return _live_decoder.to_state_dict(get_view())


# ---------------------------------------------------------------------------
# Project file
# ---------------------------------------------------------------------------
## Probes and settings for a project file, or {} while no probe is on a pin.
func to_dict() -> Dictionary:
	var probes: Dictionary = {}
	for i: int in range(PROBE_COUNT):
		if is_attached(i):
			probes[PROBE_NAMES[i]] = { "instance_id": get_component(i).instance_id, "pin_id": get_pin_id(i) }
	if probes.is_empty():
		return {}
	var settings: Dictionary = {}
	for i: int in range(CHANNEL_COUNT):
		settings[PROBE_NAMES[i]] = {
			"enabled": channels[i].enabled, "volts_per_div": channels[i].volts_per_div,
			"offset_div": channels[i].offset_div, "coupling": channels[i].coupling,
		}
	return {
		"probes": probes, "channels": settings, "time_per_div_sec": _time_per_div_sec, "math": _has_math,
		"trigger": {
			"source": PROBE_NAMES[_trigger_source], "edge": _trigger_edge, "level_v": _trigger_level_v, "mode": _trigger_mode,
		},
	}


## Puts the probes back that to_dict() saved. `find_part` turns an instance_id into the ComponentInstance or null. Whatever is missing
## or makes no sense is left out, so any value is fine. Without a block, as in older files, all probes come off.
func apply_dict(block: Variant, find_part: Callable) -> void:
	for i: int in range(PROBE_COUNT):
		_clips[i] = Clip.new()
	_target = NO_PROBE
	var saved: Dictionary = block if block is Dictionary else {}
	var probes: Dictionary = _get_dictionary(saved, "probes")
	for i: int in range(PROBE_COUNT):
		var entry: Dictionary = _get_dictionary(probes, PROBE_NAMES[i])
		var part: ComponentInstance = find_part.call(str(entry.get("instance_id", "")))
		if part != null and Multimeter.is_probeable(part, str(entry.get("pin_id", ""))):
			_clips[i].component = part
			_clips[i].pin_id = str(entry["pin_id"])
	var settings: Dictionary = _get_dictionary(saved, "channels")
	for i: int in range(CHANNEL_COUNT):
		var entry: Dictionary = _get_dictionary(settings, PROBE_NAMES[i])
		var channel: Channel = channels[i]
		if entry.get("enabled") is bool:
			channel.enabled = entry["enabled"]
		channel.volts_per_div = VOLTS_PER_DIV[_find_nearest(VOLTS_PER_DIV, _get_number(entry, "volts_per_div", channel.volts_per_div))]
		channel.offset_div = clampf(_get_number(entry, "offset_div", channel.offset_div), -MAX_OFFSET_DIV, MAX_OFFSET_DIV)
		if str(entry.get("coupling", "")) in [DC, AC]:
			channel.coupling = entry["coupling"]
	_time_per_div_sec = TIMES_PER_DIV_SEC[
		_find_nearest(TIMES_PER_DIV_SEC, _get_number(saved, "time_per_div_sec", _time_per_div_sec))
	]
	if saved.get("math") is bool:
		_has_math = saved["math"]
	var trigger: Dictionary = _get_dictionary(saved, "trigger")
	var source: int = PROBE_NAMES.find(str(trigger.get("source", "")))
	if source >= 0 and source < CHANNEL_COUNT:
		_trigger_source = source
	if str(trigger.get("edge", "")) in [RISING, FALLING]:
		_trigger_edge = trigger["edge"]
	if str(trigger.get("mode", "")) in TRIGGER_MODES:
		_trigger_mode = trigger["mode"]
	_trigger_level_v = clampf(_get_number(trigger, "level_v", _trigger_level_v), -MAX_TRIGGER_V, MAX_TRIGGER_V)
	clear_samples()
	refresh()


static func _get_dictionary(from: Dictionary, key: String) -> Dictionary:
	var value: Variant = from.get(key)
	return value if value is Dictionary else {}


static func _get_number(from: Dictionary, key: String, default_value: float) -> float:
	var value: Variant = from.get(key)
	return float(value) if (value is float or value is int) and is_finite(value) else default_value


# ---------------------------------------------------------------------------
# Recording
# ---------------------------------------------------------------------------
## Voltage between a channel and REF right now, on average over the pulses of a pin. NAN without a simulation or a probe, during a
## short circuit, on a floating pin, and between two separate circuits.
func get_voltage_v(channel: int) -> float:
	if _simulator == null or not _simulator.is_running() or _simulator.has_short_circuit() or _keys[channel].is_empty():
		return NAN
	var ref_key: String = _keys[Probe.REF]
	if _simulator.is_sensor_line(_keys[channel]):
		return 0.0 if ref_key.is_empty() or _simulator.is_sensor_line(ref_key) else -_simulator.get_voltage_by_key(ref_key)
	if not ref_key.is_empty() and _simulator.is_sensor_line(ref_key):
		return _simulator.get_voltage_by_key(_keys[channel])
	var volts: float = _simulator.get_voltage_by_key(_keys[channel], ref_key)
	if is_nan(volts) and _simulator.is_bus_line(_keys[channel]):
		var idle_v: float = _simulator.get_bus_idle_v(_keys[channel])
		var ref_v: float = 0.0
		if not ref_key.is_empty():
			ref_v = _simulator.get_bus_idle_v(ref_key) if _simulator.is_bus_line(ref_key) else _simulator.get_voltage_by_key(ref_key)
			if is_nan(ref_v):
				ref_v = 0.0
		return idle_v - ref_v
	return volts


## Records what the probes measure now. The simulator does this on its own for each of its steps. Returns false while the scope is
## stopped or no channel is clipped to a pin, and for a time that is not after the last sample.
func record_sample(time_sec: float) -> bool:
	if not _can_record() or time_sec <= _last_time_sec:
		return false
	_read_probes()
	_append(time_sec, null)
	return true


func get_sample_count() -> int:
	return _buffer.get_count()


func get_buffer() -> ScopeBuffer:
	return _buffer


## Goes up with every sample and setting, so that the screen is only drawn anew when it has to be.
func get_revision() -> int:
	return _revision


func _has_channel() -> bool:
	for i: int in range(CHANNEL_COUNT):
		if not _keys[i].is_empty():
			return true
	return false


func _can_record() -> bool:
	return _running and _has_channel()


func _on_steps(first_step: int, steps: int) -> void:
	_pulses.append_array(_simulator.take_signal_pulses())
	if not _can_record():
		_pulses.clear()
		return
	# While nothing moves the simulator takes many steps at once. They all have the same voltage, and each one is a sample.
	_read_probes()
	var state: SignalState = _simulator.get_signal_state()
	for i: int in range(steps):
		_append((first_step + i) * CircuitNetwork.STEP_SEC, state)
		if not _running:
			break
	while not _pulses.is_empty() and _pulses[0].end_sec < _last_time_sec - KEPT_PULSES_SEC:
		_pulses.pop_front()
	if _pulses.size() > MAX_KEPT_PULSES:
		_pulses = _pulses.slice(_pulses.size() - MAX_KEPT_PULSES)


func _read_probes() -> void:
	if _recorded_keys != _keys:
		_recorded_keys = _keys.duplicate()
	for i: int in range(CHANNEL_COUNT):
		_sample_v[i] = get_voltage_v(i)


func _append(time_sec: float, state: SignalState) -> void:
	_buffer.append(time_sec, _sample_v, state)
	var volts: float = _sample_v[_trigger_source]
	var lead_sec: float = 0.0
	if not is_nan(_pending_sec) and time_sec < _pending_sec + get_span_sec() * 0.5 - CircuitNetwork.STEP_SEC * 3.0:
		# Until the screen is full another trigger does not matter
		_is_trigger_ready = false
		_last_trigger_v = NAN
	elif state != null and _look_between_samples(time_sec, volts, state):
		# This sample already stands for the whole step after it
		lead_sec = CircuitNetwork.STEP_SEC
	else:
		_look_for_trigger(time_sec, volts)
	_last_time_sec = time_sec
	_last_state = state
	_last_source_v = volts
	_revision += 1
	if not is_nan(_pending_sec) and time_sec + lead_sec >= _pending_sec + get_span_sec() * 0.5 - TIME_TOLERANCE_SEC:
		_shown_sec = _pending_sec
		_pending_sec = NAN
		_keep_trace()
		if _trigger_mode == SINGLE:
			_running = false
			_was_stopped_by_trigger = true


## Looks for the trigger in what ScopeTracer would draw for this step. Returns false when that is just the sample.
func _look_between_samples(time_sec: float, volts: float, state: SignalState) -> bool:
	var key: String = _keys[_trigger_source]
	if key.is_empty():
		return false
	var pulses: Array[SignalState.Pulse] = _get_pulses(time_sec, time_sec + CircuitNetwork.STEP_SEC)
	var is_coarse: bool = _time_per_div_sec > ScopeTracer.MAX_FINE_SEC_PER_DIV and pulses.is_empty()
	if is_coarse and not ScopeTracer.can_show_pulses(state, _time_per_div_sec):
		return false
	if state != _plan_state or _settings_revision != _plan_settings:
		_plan_state = state
		_plan_settings = _settings_revision
		_plan = ScopeTracer.get_plan(state, key, _keys[Probe.REF], _time_per_div_sec)
	var plan: ScopeTracer.Plan = _plan
	if is_coarse and not plan.is_pulsing():
		return false
	if time_sec >= _refill_sec or time_sec < _refill_sec - REFILL_SEC:
		_refill_sec = time_sec + REFILL_SEC
		_tracer.periods_left = ScopeTracer.MAX_NEW_PERIODS
	var is_new: bool = state != _last_state or is_nan(_last_time_sec) or time_sec - _last_time_sec > CircuitNetwork.STEP_SEC * 1.5
	if (
		not is_new and pulses.is_empty() and plan.is_pulsing()
		and absf(volts - _last_source_v) < ScopeTracer.STEADY_V
	):
		# A steady pulse train passes the level at the same places of every period
		var crossings: ScopeTracer.PeriodCrossings = _tracer.find_period_crossings(
			state, plan, volts, key, _keys[Probe.REF], _time_per_div_sec, _trigger_level_v
		)
		if crossings != null:
			_is_trigger_ready = false
			_last_trigger_v = NAN
			if is_nan(_pending_sec):
				_pending_sec = crossings.find_next(time_sec, _trigger_edge == RISING)
				if _pending_sec >= time_sec + CircuitNetwork.STEP_SEC:
					_pending_sec = NAN
			return true
	var line: ScopeTracer.Line = _tracer.build_step(
		time_sec, volts, NAN if is_new else _last_source_v, state, pulses, key, _keys[Probe.REF], _time_per_div_sec
	)
	for i: int in range(line.times_sec.size()):
		_look_for_trigger(line.times_sec[i], line.volts[i])
	return true


func _look_for_trigger(time_sec: float, volts: float) -> void:
	var last_v: float = _last_trigger_v
	var last_sec: float = _last_trigger_sec
	_last_trigger_v = volts
	_last_trigger_sec = time_sec
	if is_nan(volts):
		_is_trigger_ready = false
		return
	var direction: float = 1.0 if _trigger_edge == RISING else -1.0
	var beyond_v: float = (volts - _trigger_level_v) * direction
	if beyond_v < -HYSTERESIS_V:
		_is_trigger_ready = true
	elif beyond_v >= 0.0 and _is_trigger_ready:
		_is_trigger_ready = false
		if is_nan(_pending_sec):
			# Between the two samples, where a straight line crosses the level
			var part: float = clampf((_trigger_level_v - last_v) / (volts - last_v), 0.0, 1.0)
			_pending_sec = lerpf(last_sec, time_sec, part)


## The settings of the trigger changed, or the time starts anew: what was found so far does not count.
func _rearm() -> void:
	_is_trigger_ready = false
	_last_trigger_v = NAN
	_pending_sec = NAN
	_touch()


func _keep_trace() -> void:
	var half_sec: float = get_span_sec() * 0.5
	# After another time/div the ring may have more than the copy, unless it is too long ago
	if _shown_trace == null or _buffer.get_first_sec() <= maxf(_shown_sec - half_sec, _shown_trace.times_sec[0]):
		_shown_trace = _copy_trace(_shown_sec - half_sec, _shown_sec + half_sec)


func _copy_trace(start_sec: float, end_sec: float) -> ScopeBuffer.Trace:
	var trace: ScopeBuffer.Trace = _buffer.copy_range(start_sec - CircuitNetwork.STEP_SEC, end_sec)
	trace.pulses = _get_pulses(start_sec, end_sec)
	return trace


func _get_pulses(start_sec: float, end_sec: float) -> Array[SignalState.Pulse]:
	var found: Array[SignalState.Pulse] = []
	if _pulses.is_empty():
		return found
	for i: int in range(_pulses.size() - 1, -1, -1):
		var pulse: SignalState.Pulse = _pulses[i]
		if pulse.start_sec < start_sec - LONGEST_PULSE_SEC:
			break
		if pulse.end_sec > start_sec and pulse.start_sec < end_sec:
			found.append(pulse)
	found.reverse()
	return found


## What a moved probe measured before does not belong to its new pin. A stopped picture stays as it is.
func _forget_samples_of(probe: int) -> void:
	if not _running:
		return
	for i: int in range(CHANNEL_COUNT):
		if probe == i or probe == Probe.REF:
			_buffer.clear_channel(i)
	_last_state = null
	_shown_sec = NAN
	_shown_trace = null
	_rearm()


func _touch() -> void:
	_revision += 1
	_settings_revision += 1
	changed.emit()


# ---------------------------------------------------------------------------
# Screen
# ---------------------------------------------------------------------------
## The present picture: around the last trigger, or the newest samples while there is none.
func get_view() -> View:
	if _view != null and _view_revision == _revision and _view.is_complete:
		return _view
	var old_view: View = _view
	var has_same_settings: bool = _view_settings == _settings_revision
	_view_revision = _revision
	_view_settings = _settings_revision
	_view = View.new()
	_view.span_sec = get_span_sec()
	var last_sec: float = _buffer.get_last_sec()
	var is_triggered: bool = not is_nan(_shown_sec)
	if is_triggered and _trigger_mode == AUTO and is_nan(_pending_sec):
		is_triggered = last_sec - _shown_sec <= (
			maxf(_view.span_sec * AUTO_HOLD_SCREENS, LEAST_AUTO_HOLD_SEC) + CircuitNetwork.STEP_SEC
		)
	if is_triggered:
		if has_same_settings and old_view != null and old_view.is_complete and old_view.trace == _shown_trace:
			# Only the samples after it are new
			_view = old_view
			return _view
		_view.trigger_sec = _shown_sec
		_view.start_sec = _shown_sec - _view.span_sec * 0.5
		_view.trace = _shown_trace
	elif is_nan(last_sec) or _trigger_mode == NORMAL:
		return _view
	else:
		if _last_state != null and _time_per_div_sec <= ScopeTracer.MAX_FINE_SEC_PER_DIV:
			last_sec += CircuitNetwork.STEP_SEC
		_view.start_sec = last_sec - _view.span_sec
		_view.trace = _copy_trace(_view.start_sec, last_sec)
	_tracer.periods_left = ScopeTracer.MAX_NEW_PERIODS
	_tracer.is_complete = true
	var lines: Array[ScopeTracer.Line] = [null, null, null, null]
	for i: int in range(CHANNEL_COUNT):
		if not _recorded_keys[i].is_empty() and (channels[i].enabled or (_has_math and i <= Probe.CH2)):
			lines[i] = _tracer.build_line(
				_view.trace, i, _recorded_keys[i], _recorded_keys[Probe.REF], _view.start_sec, _view.start_sec + _view.span_sec,
				_time_per_div_sec
			)
			if channels[i].enabled:
				_view.lines[i] = lines[i]
	if _has_math and lines[Probe.CH1] != null and lines[Probe.CH2] != null:
		_view.math_lines = [lines[Probe.CH1], lines[Probe.CH2]]
	_reduce_lines(not is_triggered)
	_view.is_complete = _tracer.is_complete
	return _view


## Finds the points to draw for all lines that are plain samples.
func _reduce_lines(is_scrolling: bool) -> void:
	var column_sec: float = _view.span_sec / ScopeColumns.COUNT
	var scrolled: Array[ScopeColumns.Drawn] = []
	for i: int in range(CHANNEL_COUNT + 1):
		var is_sampled: bool = _view.lines[i] != null and _view.lines[i].is_sampled
		if i == MATH:
			is_sampled = not _view.math_lines.is_empty() and _view.math_lines[0].is_sampled and _view.math_lines[1].is_sampled
		if not is_sampled:
			continue
		if is_scrolling:
			if scrolled.is_empty():
				scrolled = _columns.scroll(_buffer, _view.start_sec, column_sec)
			_view.drawn[i] = scrolled[i]
			continue
		var line: ScopeTracer.Line = _view.get_line(i)
		_view.drawn[i] = ScopeColumns.Drawn.new()
		_view.drawn[i].base_sec = _view.start_sec
		_view.drawn[i].points = ScopeColumns.reduce(line.times_sec, line.volts, column_sec, _view.start_sec)


## What ScopeMeter.measure() reads from the screen for a channel, or {} while it is off, on no pin or without a voltage.
func get_measurements(channel: int) -> Dictionary:
	if not channels[channel].enabled or not is_attached(channel):
		return {}
	return get_view().measure(channel, channels[channel].coupling == AC)


## Short state for the title bar.
func get_status_text() -> String:
	if _was_stopped_by_trigger:
		return tr("STOPPED (TRIG)")
	if not _running:
		return tr("STOPPED")
	if _simulator == null or not _simulator.is_running():
		return tr("IDLE")
	if _simulator.has_short_circuit():
		return tr("SHORT CIRCUIT")
	if not _can_record():
		return tr("NO PROBE")
	if _trigger_mode == SINGLE:
		return tr("ARMED")
	if not is_nan(get_view().trigger_sec):
		return tr("TRIG'D")
	return tr("AUTO") if _trigger_mode == AUTO else tr("WAITING")


## The last seconds, and the edges that only the picture has.
func _measure_recent(channel: int) -> Dictionary:
	var last_sec: float = _buffer.get_last_sec()
	if is_nan(last_sec):
		return {}
	var first_sec: float = last_sec - maxf(get_span_sec(), AUTO_SCALE_SEC)
	var trace: ScopeBuffer.Trace = _buffer.copy_range(first_sec, last_sec)
	var line := ScopeTracer.Line.new()
	line.times_sec = trace.times_sec
	line.volts = trace.volts[channel]
	line.is_sampled = true
	var recent: Dictionary = ScopeMeter.measure(line, first_sec, last_sec)
	var shown: Dictionary = get_view().measure(channel)
	if not recent.is_empty() and not shown.is_empty():
		recent["min_v"] = minf(recent["min_v"], shown["min_v"])
		recent["max_v"] = maxf(recent["max_v"], shown["max_v"])
	return recent
