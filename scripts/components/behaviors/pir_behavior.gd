class_name PirBehavior
extends ComponentBehavior
## An HC-SR501 motion sensor. OUT is HIGH while something moves in front of it: for a few seconds after trigger_motion(), or as long as
## motion is held. Neither is user data, so nothing of it is saved or undone, and Stop ends both.

const STATE: StringName = &"pir"
const TRIGGER: StringName = &"motion_trigger"
const HOLD: StringName = &"motion_hold"
const DEFAULT_MIN_V: float = 4.5
const DEFAULT_OUTPUT_V: float = 3.3
const DEFAULT_OUTPUT_OHM: float = 1000.0
const DEFAULT_HOLD_SEC: float = 3.0
## Rounding errors of all steps of a pulse together stay below this.
const TIME_TOLERANCE_SEC: float = 0.000001

const PCB_BOTTOM_MM: float = 1.2
const PCB_TOP_MM: float = 2.6
const DOME_X_MM: float = 4.0
const FLANGE_MM: float = 23.0
const FLANGE_TOP_MM: float = 5.4
const DOME_RADIUS_MM: float = 11.2
## From here on the lens is a half ball.
const DOME_BASE_MM: float = 13.8
const DOME_SIDES: int = 18
const WIRE_EXIT_RADIUS_MM: float = 18.0
const TRIMMER_POS_MM := Vector2(-10.2, 8.2)
const LED_POS_MM := Vector2(-10.2, 0.0)
const LED_OFF_COLOR := Color(0.30, 0.055, 0.045)
const LED_ON_COLOR := Color(1.0, 0.03, 0.015)
const LED_ENERGY: float = 4.5

var is_held: bool = false
var is_powered: bool = false
var led_material: StandardMaterial3D = null

var _pulse_sec: float = 0.0


func get_required_pins() -> PackedStringArray:
	return ["VCC", "OUT", "GND"]


func parse_simulation(sim_raw: Dictionary, sim_clean: Dictionary, errors: PackedStringArray) -> bool:
	var defaults: Dictionary = {
		"output_v": DEFAULT_OUTPUT_V, "output_ohm": DEFAULT_OUTPUT_OHM, "hold_time_sec": DEFAULT_HOLD_SEC,
	}
	for key: String in defaults:
		var value: Variant = sim_raw.get(key, defaults[key])
		if not is_finite_number(value) or float(value) <= 0.0:
			errors.append(Loc.t("'simulation.%s' must be a number > 0.") % key)
			return false
		sim_clean[key] = float(value)
	sim_clean["min_v"] = sim_clean.get("min_v", DEFAULT_MIN_V)
	return true


# ---------------------------------------------------------------------------
# Look
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


## Wires go around the lens, not through it.
func get_wire_exit_radius_mm() -> float:
	return WIRE_EXIT_RADIUS_MM


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	PartMesh.add_piece(parent, data, "FresnelDome", _draw_dome)
	led_material = StandardMaterial3D.new()
	led_material.roughness = 0.5
	PartMesh.add_piece(parent, data, "PirStatusLed", _draw_led, led_material)
	_show_led()


func build_pin_visuals(parent: Node3D) -> void:
	PartMesh.add_piece(parent, data, "PinMarkers", _draw_pins)


func _draw_pins(pins: PartMesh) -> void:
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.pin(pins, PartMaterials.gold(), pos_mm.x, pos_mm.z, PCB_TOP_MM, pos_mm.y)


## Green board with the pin header at one end, two trimmers for distance and time beside the LED, and the driver on its back.
func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var white: Material = PartMaterials.silk()
	var black: Material = PartMaterials.black_plastic()
	body.circuit_board(
		PartMaterials.solder_mask(Color(0.012, 0.16, 0.065), 0.55), PartMaterials.board_edge(),
		Vector3(dims.x, PCB_TOP_MM - PCB_BOTTOM_MM, dims.z), PCB_BOTTOM_MM
	)
	for side: float in [-1.0, 1.0]:
		var at := Vector3(TRIMMER_POS_MM.x, PCB_TOP_MM, TRIMMER_POS_MM.y * side)
		body.box(PartMaterials.make(Color(0.72, 0.25, 0.035), 0.7), Vector3(5.0, 3.0, 5.0), at + Vector3(0.0, 1.5, 0.0), 0.25)
		body.cylinder(PartMaterials.white_plastic(), 1.7, 0.6, at + Vector3(0.0, 3.3, 0.0), 0.15, 24)
		for size: Vector2 in [Vector2(2.4, 0.45), Vector2(0.45, 2.4)]:
			silk.mark(PartMaterials.cavity(), size, at + Vector3(0.0, 3.6, 0.0))
	BoardDetails.led_base(body, LED_POS_MM.x, LED_POS_MM.y, PCB_TOP_MM)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.header_strip(body, pos_mm.x, 1, pos_mm.z, 0.0, PCB_BOTTOM_MM)
		BoardDetails.header_strip(
			body, pos_mm.x, 1, pos_mm.z, PCB_TOP_MM, pos_mm.y - float(pin["male_pin"]["length_mm"]) - PCB_TOP_MM
		)
	silk.text(white, "VCC", 1.0, Vector3(-14.4, PCB_TOP_MM, -4.7), 2.2)
	silk.text(white, "GND", 1.0, Vector3(-14.4, PCB_TOP_MM, 4.7), 2.2)
	silk.text(white, "Sx", 1.0, Vector3(-10.2, PCB_TOP_MM, -4.7))
	silk.text(white, "Tx", 1.0, Vector3(-10.2, PCB_TOP_MM, 4.7))

	body.at = Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0.0, PCB_BOTTOM_MM, 0.0))
	BoardDetails.chip(body, Vector3(9.8, 1.0, 3.8), 2.0, 0.0, 0.0, 8)
	for spec: Array in [[-6.4, 3.0, true], [-6.4, -3.0, true], [10.0, 2.0, false], [10.0, -2.0, false], [2.0, 6.4, false]]:
		BoardDetails.passive(body, spec[0], spec[1], 0.0, spec[2])
	for corner: Vector2 in [Vector2(-7.5, -10.0), Vector2(14.5, -10.0), Vector2(14.5, 10.0), Vector2(-7.5, 10.0)]:
		body.box(black, Vector3(1.4, PCB_BOTTOM_MM, 1.4), Vector3(corner.x, PCB_BOTTOM_MM * 0.5, corner.y))
	body.at = Transform3D.IDENTITY


## The lens is one piece of matte plastic: a square foot, a short tube and a half ball of flat facets.
func _draw_dome(piece: PartMesh) -> void:
	const RINGS: int = 6
	var plastic: Material = PartMaterials.white_plastic()
	piece.rounded(
		plastic, Vector2.ONE * FLANGE_MM, 2.0, FLANGE_TOP_MM - PCB_TOP_MM, Vector3(DOME_X_MM, PCB_TOP_MM, 0.0), 0.3
	)
	var profile := PackedVector2Array([Vector2(DOME_RADIUS_MM, FLANGE_TOP_MM - 0.1)])
	for ring: int in RINGS + 1:
		var angle: float = PI * 0.5 * ring / RINGS
		profile.append(Vector2(
			DOME_RADIUS_MM * cos(angle) if ring < RINGS else 0.0,
			DOME_BASE_MM + (data.dimensions_mm.y - DOME_BASE_MM) * sin(angle)
		))
	piece.lathe(plastic, profile, Vector3(DOME_X_MM, 0.0, 0.0), DOME_SIDES, true)


func _draw_led(piece: PartMesh) -> void:
	piece.box(
		PartMaterials.white_plastic(), Vector3(1.1, 0.45, 0.9), Vector3(LED_POS_MM.x, PCB_TOP_MM + 0.52, LED_POS_MM.y), 0.12
	)


func _show_led() -> void:
	if led_material == null:
		return
	var is_lit: bool = is_powered and is_motion_active()
	led_material.albedo_color = LED_ON_COLOR if is_lit else LED_OFF_COLOR
	led_material.emission_enabled = is_lit
	led_material.emission = LED_ON_COLOR if is_lit else Color.BLACK
	led_material.emission_energy_multiplier = LED_ENERGY if is_lit else 0.0


# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------
## Something moves once. During a pulse the time starts again.
func trigger_motion() -> void:
	if not component.is_ghost:
		_pulse_sec = data.get_sim_float("hold_time_sec", DEFAULT_HOLD_SEC)
		_show_led()


func set_motion_hold(held: bool) -> void:
	is_held = held and not component.is_ghost
	_show_led()


func is_motion_active() -> bool:
	return is_held or _pulse_sec > 0.0


func reset_visuals() -> void:
	is_held = false
	is_powered = false
	_pulse_sec = 0.0
	_show_led()


func get_live_input(key: StringName) -> float:
	return float(is_held) if key == HOLD else float(_pulse_sec > 0.0)


func set_live_inputs(values: Dictionary) -> bool:
	if values.has(HOLD):
		set_motion_hold(float(values[HOLD]) >= 0.5)
	if float(values.get(TRIGGER, 0.0)) >= 0.5:
		trigger_motion()
	return true


func get_readouts() -> Dictionary:
	return { "PirStatusLabel": tr("MOTION DETECTED") if is_powered and is_motion_active() else tr("IDLE") }


func is_live_selectable() -> bool:
	return true


## The lens. A click on it is something that moves.
func get_onboard_controls() -> Array[Dictionary]:
	var height: float = data.dimensions_mm.y - PCB_TOP_MM
	return [{
		"id": TRIGGER, "is_trigger": true, "hint": tr("Click the lens to trigger motion"),
		"center_mm": Vector3(DOME_X_MM, PCB_TOP_MM + height * 0.5, 0.0), "size_mm": Vector3(FLANGE_MM, height, FLANGE_MM),
	}]


# ---------------------------------------------------------------------------
# Circuit
# ---------------------------------------------------------------------------
func get_signal_output() -> Dictionary:
	return {
		"pin": "OUT", "volts": data.get_sim_float("output_v", DEFAULT_OUTPUT_V),
		"ohm": data.get_sim_float("output_ohm", DEFAULT_OUTPUT_OHM),
	}


func is_signal_high() -> bool:
	return is_motion_active()


func get_sec_to_change() -> float:
	return _pulse_sec if _pulse_sec > 0.0 else INF


func advance_time(sec: float) -> bool:
	if _pulse_sec <= 0.0:
		return false
	_pulse_sec -= sec
	if _pulse_sec > TIME_TOLERANCE_SEC:
		return false
	_pulse_sec = 0.0
	return true


func evaluate(solution: CircuitSolution) -> void:
	_report(solution, solution.is_module_powered(component))


func cut_power(solution: CircuitSolution) -> void:
	_report(solution, false)


func _report(solution: CircuitSolution, powered: bool) -> void:
	is_powered = powered
	_show_led()
	solution.report(STATE, component, {
		"powered": powered, "vcc_v": solution.get_pin_voltage(component, "VCC"), "motion": is_motion_active(),
	})
