class_name Multimeter
extends Node3D
## Two-probe multimeter: DC voltage, resistance and continuity between any two component pins.
## Owns the 3D probes and the continuity beep. Readings come from CircuitSimulator; voltage needs
## the simulation running, resistance and continuity work with it on or off.

## Emitted whenever the active state, mode, probes or reading may have changed.
signal reading_changed

enum MeterMode {
	VOLTAGE,
	RESISTANCE,
	CONTINUITY,
}

const CONTINUITY_MAX_OHM: float = 50.0
const TEXT_NO_READING: String = "---"
const TEXT_OPEN: String = "OL"
const RED_COLOR := Color(0.86, 0.10, 0.10)
const BLACK_COLOR := Color(0.045, 0.045, 0.055)

const BEEP_FREQUENCY_HZ: float = 2000.0
const BEEP_DURATION_SEC: float = 0.14
const BEEP_FADE_SEC: float = 0.008
const BEEP_MIX_RATE: int = 22050
const BEEP_VOLUME_DB: float = -16.0

var _simulator: CircuitSimulator
var _wire_manager: WireManager
var _get_components: Callable
var _sounds: SoundEffects = null

var _active: bool = false
var _mode: MeterMode = MeterMode.VOLTAGE
var _red_component: ComponentInstance = null
var _red_pin_id: String = ""
var _black_component: ComponentInstance = null
var _black_pin_id: String = ""

var _value: float = NAN
var _text: String = TEXT_NO_READING
var _detail: String = ""
var _continuity: bool = false

var _red_probe: MultimeterProbe
var _black_probe: MultimeterProbe
var _beeper: AudioStreamPlayer = null


func _init() -> void:
	_red_probe = MultimeterProbe.create("RedProbe", RED_COLOR, 1.0)
	add_child(_red_probe)
	_black_probe = MultimeterProbe.create("BlackProbe", BLACK_COLOR, -1.0)
	add_child(_black_probe)


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_beeper = AudioStreamPlayer.new()
	_beeper.name = "ContinuityBeeper"
	_beeper.stream = _build_beep()
	add_child(_beeper)


## `get_components` returns the placed components as Array[ComponentInstance].
func setup(
	simulator: CircuitSimulator, wire_manager: WireManager, get_components: Callable
) -> void:
	_simulator = simulator
	_wire_manager = wire_manager
	_get_components = get_components
	refresh()


## Clicks for mode changes and placed probes. Optional.
func setup_sounds(sounds: SoundEffects) -> void:
	_sounds = sounds


func is_active() -> bool:
	return _active


## Turning the meter off also removes its probes. The selected mode is kept.
func set_active(active: bool) -> void:
	if _active == active:
		return
	_active = active
	if not active:
		_forget_probes()
	refresh()


func get_mode() -> MeterMode:
	return _mode


func set_mode(mode: MeterMode) -> void:
	if _mode == mode:
		return
	_mode = mode
	_continuity = false
	if _sounds != null:
		_sounds.play(SoundEffects.Sound.CLICK)
	refresh()


## Places the red probe first and the black probe second. With both already placed, a new
## measurement starts with the red probe.
func place_probe(comp: ComponentInstance, pin_id: String) -> bool:
	if not _active or not is_probeable(comp, pin_id):
		return false
	if has_red_probe() and has_black_probe():
		_forget_probes()
	if not has_red_probe():
		_red_component = comp
		_red_pin_id = pin_id
	else:
		_black_component = comp
		_black_pin_id = pin_id
	_continuity = false
	if _sounds != null:
		_sounds.play(SoundEffects.Sound.PLUG)
	refresh()
	return true


## Returns true when there was at least one probe to remove.
func clear_probes() -> bool:
	if not has_red_probe() and not has_black_probe():
		return false
	_forget_probes()
	refresh()
	return true


func has_red_probe() -> bool:
	return not _red_pin_id.is_empty()


func has_black_probe() -> bool:
	return not _black_pin_id.is_empty()


func get_red_label() -> String:
	return describe_pin(_red_component, _red_pin_id)


func get_black_label() -> String:
	return describe_pin(_black_component, _black_pin_id)


func get_red_probe() -> MultimeterProbe:
	return _red_probe


func get_black_probe() -> MultimeterProbe:
	return _black_probe


## Measured volts or ohms. NAN means no reading and INF means an open circuit.
func get_value() -> float:
	return _value


func get_reading_text() -> String:
	return _text


## Short explanation shown under the main reading.
func get_detail_text() -> String:
	return _detail


func has_continuity() -> bool:
	return _continuity


func has_audio() -> bool:
	return _beeper != null


## Loudness of the continuity beep under the current sound settings.
func get_beep_volume_db() -> float:
	return SoundEffects.to_volume_db(BEEP_VOLUME_DB)


## Re-measures and moves the probes. Call after anything in the circuit or layout changed.
func refresh() -> void:
	_drop_missing_probes()
	update_probe_positions()

	var had_continuity: bool = _continuity
	_value = NAN
	_text = TEXT_NO_READING
	_detail = ""
	_continuity = false
	if _active:
		if not has_red_probe():
			_detail = tr("Click a pin to place the Red (+) probe")
		elif not has_black_probe():
			_detail = tr("Click a pin to place the Black (-) probe")
		elif _simulator != null:
			_measure()
	if _continuity and not had_continuity and _beeper != null and SoundEffects.can_play():
		_beeper.volume_db = get_beep_volume_db()
		_beeper.play()
	reading_changed.emit()


## Keeps the needle tips on their pins while components move or rotate.
func update_probe_positions() -> void:
	_place_probe_node(_red_probe, _red_component, _red_pin_id)
	_place_probe_node(_black_probe, _black_component, _black_pin_id)


static func format_voltage(volts: float) -> String:
	# Anything that rounds to zero is shown without a minus sign
	return "%.2f V" % (0.0 if absf(volts) < 0.005 else volts)


static func format_resistance(ohm: float) -> String:
	if not is_finite(ohm):
		return TEXT_OPEN
	if ohm < 999.95:
		return "%.1f Ω" % ohm
	return "%.2f kΩ" % (ohm / 1000.0)


func _measure() -> void:
	if _mode == MeterMode.VOLTAGE:
		_measure_voltage()
		return
	var components: Array[ComponentInstance] = []
	components.assign(_get_components.call())
	_value = _simulator.measure_resistance_ohm(
		_red_component, _red_pin_id, _black_component, _black_pin_id,
		components, _wire_manager.get_wires()
	)
	if _mode == MeterMode.RESISTANCE:
		_text = format_resistance(_value)
		_detail = tr("Resistance between probes") if is_finite(_value) else tr("Open circuit")
		return
	_continuity = _value <= CONTINUITY_MAX_OHM
	_text = "ON" if _continuity else "OFF"
	if is_finite(_value):
		_detail = tr("%s (limit %.0f Ω)") % [format_resistance(_value), CONTINUITY_MAX_OHM]
	else:
		_detail = tr("Open circuit")


func _measure_voltage() -> void:
	if not _simulator.is_running():
		_detail = tr("Start the simulation (P) to measure voltage")
		return
	if _simulator.has_short_circuit():
		_detail = tr("Short circuit: supply is cut off")
		return
	var red: Dictionary = _simulator.get_pin_state(_red_component.instance_id, _red_pin_id)
	var black: Dictionary = _simulator.get_pin_state(_black_component.instance_id, _black_pin_id)
	if String(red["state"]) == "floating":
		_detail = tr("Red probe is on a floating pin")
		return
	if String(black["state"]) == "floating":
		_detail = tr("Black probe is on a floating pin")
		return
	_value = CircuitSolution.get_difference_v(red, black)
	if is_nan(_value):
		_detail = tr("The probes are on two separate circuits: no common GND")
		return
	_text = format_voltage(_value)
	_detail = tr("Red (+) relative to Black (-)")


func _forget_probes() -> void:
	_red_component = null
	_red_pin_id = ""
	_black_component = null
	_black_pin_id = ""
	_continuity = false


## Removes probes whose component was deleted (or replaced by loading a project).
func _drop_missing_probes() -> void:
	if has_red_probe() and not is_probeable(_red_component, _red_pin_id):
		_red_component = null
		_red_pin_id = ""
	if has_black_probe() and not is_probeable(_black_component, _black_pin_id):
		_black_component = null
		_black_pin_id = ""


# `comp` is untyped because it may already have been freed.
static func is_probeable(comp: Variant, pin_id: String) -> bool:
	if not is_instance_valid(comp):
		return false
	var inst: ComponentInstance = comp as ComponentInstance
	return (
		inst != null
		and inst.is_inside_tree()
		and not inst.is_queued_for_deletion()
		and not inst.is_ghost
		and inst.has_pin(pin_id)
	)


static func _place_probe_node(probe: MultimeterProbe, comp: Variant, pin_id: String) -> void:
	probe.visible = not pin_id.is_empty() and is_probeable(comp, pin_id)
	if probe.visible:
		var inst: ComponentInstance = comp as ComponentInstance
		var tip_mm: Vector3 = inst.get_pin_collider_world_position_mm(pin_id)
		# The drawn position: a part on a flipped board is not at its resting pose
		probe.set_tip_position_mm(tip_mm, tip_mm - Units.to_mm_v3(inst.position))


static func describe_pin(comp: Variant, pin_id: String) -> String:
	if pin_id.is_empty() or not is_probeable(comp, pin_id):
		return ""
	return "%s · %s" % [(comp as ComponentInstance).component_data.get_localized_name(), pin_id]


## A short sine tone with soft edges, generated in memory (16-bit mono).
static func _build_beep() -> AudioStreamWAV:
	var count: int = int(BEEP_DURATION_SEC * BEEP_MIX_RATE)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i: int in range(count):
		var t: float = float(i) / BEEP_MIX_RATE
		var fade: float = clampf(minf(t, BEEP_DURATION_SEC - t) / BEEP_FADE_SEC, 0.0, 1.0)
		bytes.encode_s16(i * 2, int(sin(TAU * BEEP_FREQUENCY_HZ * t) * fade * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = BEEP_MIX_RATE
	stream.data = bytes
	return stream
