class_name JoystickBehavior
extends ComponentBehavior
## A KY-023 thumb joystick: two potentiometers across the supply with their wipers at VRX and VRY, and a button from SW to GND.
## Where the thumb is, is no user data: nothing of it is saved or undone, and Stop lets the stick go.

const AXIS_X: StringName = &"joy_x"
const AXIS_Y: StringName = &"joy_y"
const PRESSED: StringName = &"joy_sw_pressed"
const CENTER: float = 0.5
const DEFAULT_MAX_OHM: float = 10000.0

const PCB_BOTTOM_MM: float = 1.2
const PCB_TOP_MM: float = 2.8
const HOLE_POS_MM := Vector2(14.6, 10.6)
const HOLE_RADIUS_MM: float = 1.5
## The stick turns around this point.
const PIVOT_MM := Vector3(3.4, 11.7, 0.0)
const TILT_DEG: float = 14.0
const PRESS_TRAVEL_MM: float = 0.8
const FRAME_SIZE_MM: float = 15.0
const FRAME_TOP_MM: float = 10.4
const SHROUD_RADIUS_MM: float = 6.6
## Heights above the pivot.
const SHAFT_BOTTOM_MM: float = 2.0
const CAP_BOTTOM_MM: float = 13.0
const CAP_TOP_MM: float = 18.5
const CAP_RADIUS_MM: float = 8.2
const WIRE_EXIT_RADIUS_MM: float = 18.0
const FOLLOW_SEC: float = 0.07

## 0.0 to 1.0, the part of VCC on VRX and VRY. Up on the stick, away from +Z, is 1.0.
var joy_x: float = CENTER
var joy_y: float = CENTER
var joy_sw_pressed: bool = false
var stick: MeshInstance3D = null

var _shown := Vector3(CENTER, CENTER, 0.0)
var _tween: Tween = null


func get_required_pins() -> PackedStringArray:
	return ["GND", "VCC", "VRX", "VRY", "SW"]


func parse_simulation(sim_raw: Dictionary, _sim_clean: Dictionary, errors: PackedStringArray) -> bool:
	if sim_raw.has("max_resistance_ohm"):
		return true
	errors.append(Loc.t("'simulation.max_resistance_ohm' is required for a joystick."))
	return false


# ---------------------------------------------------------------------------
# Look
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


## Wires go around the stick, which needs its room to tilt.
func get_wire_exit_radius_mm() -> float:
	return WIRE_EXIT_RADIUS_MM


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	stick = PartMesh.add_piece(parent, data, "JoystickCap", _draw_cap, PartMaterials.black_plastic().duplicate())
	PartMesh.add_piece(stick, data, "JoystickShaft", _draw_shaft, PartMaterials.white_plastic().duplicate())
	_pose_stick(_shown)


func build_pin_visuals(parent: Node3D) -> void:
	PartMesh.add_piece(parent, data, "PinMarkers", _draw_pins)


func _draw_pins(pins: PartMesh) -> void:
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.pin(pins, PartMaterials.gold(), pos_mm.x, pos_mm.z, PCB_TOP_MM, pos_mm.y)


## The board, the steel frame with a potentiometer on two of its sides and the button on the third, and the round shroud that the
## stick comes out of.
func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var white: Material = PartMaterials.silk()
	var black: Material = PartMaterials.black_plastic()
	body.circuit_board(
		PartMaterials.solder_mask(Color(0.018, 0.020, 0.026), 0.6), PartMaterials.board_edge(),
		Vector3(dims.x, PCB_TOP_MM - PCB_BOTTOM_MM, dims.z), PCB_BOTTOM_MM, HOLE_POS_MM, HOLE_RADIUS_MM
	)
	for x: float in [-HOLE_POS_MM.x, HOLE_POS_MM.x]:
		for z: float in [-HOLE_POS_MM.y, HOLE_POS_MM.y]:
			silk.disc(PartMaterials.gold(), HOLE_RADIUS_MM + 0.5, HOLE_RADIUS_MM, Vector3(x, PCB_TOP_MM, z))

	var middle: float = PIVOT_MM.x
	var half: float = FRAME_SIZE_MM * 0.5
	var height: float = FRAME_TOP_MM - PCB_TOP_MM
	body.box(
		PartMaterials.steel(), Vector3(FRAME_SIZE_MM, height, FRAME_SIZE_MM),
		Vector3(middle, PCB_TOP_MM + height * 0.5, 0.0), 0.5
	)
	silk.disc(PartMaterials.cavity(), SHROUD_RADIUS_MM + 0.4, 0.0, Vector3(middle, FRAME_TOP_MM, 0.0), 40)
	body.dome(black, SHROUD_RADIUS_MM, Vector3(middle, FRAME_TOP_MM, 0.0), 40, 8)
	# Two potentiometers with their round backs, one per axis
	for turn: float in [0.0, -PI * 0.5]:
		body.at = Transform3D(Basis(Vector3.UP, turn), Vector3(middle, 0.0, 0.0))
		body.box(
			PartMaterials.make(Color(0.05, 0.20, 0.14), 0.7), Vector3(3.6, 7.0, 9.4),
			Vector3(half + 1.8, PCB_TOP_MM + 3.6, 0.0), 0.3
		)
		body.at *= PartMesh.along_x(Vector3(half + 3.6, PCB_TOP_MM + 3.8, 0.0))
		body.cylinder(PartMaterials.brushed(), 2.9, 0.8, Vector3(0.0, 0.4, 0.0), 0.2, 28)
	body.at = Transform3D.IDENTITY
	# The button that the stick goes down on
	body.box(black, Vector3(6.0, 3.6, 4.4), Vector3(middle, PCB_TOP_MM + 1.8, -half - 2.2), 0.25)
	body.box(PartMaterials.tin(), Vector3(4.6, 0.3, 3.0), Vector3(middle, PCB_TOP_MM + 3.75, -half - 2.2), 0.1)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			body.box(black, Vector3(2.0, PCB_BOTTOM_MM, 2.0), Vector3(middle + x * 6.4, PCB_BOTTOM_MM * 0.5, z * 6.4), 0.2)

	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.header_strip(body, pos_mm.x, 1, pos_mm.z, 0.0, PCB_BOTTOM_MM)
		BoardDetails.header_strip(
			body, pos_mm.x, 1, pos_mm.z, PCB_TOP_MM, pos_mm.y - float(pin["male_pin"]["length_mm"]) - PCB_TOP_MM
		)
		silk.text(white, pin["id"], 1.15, Vector3(pos_mm.x + 3.0, PCB_TOP_MM, pos_mm.z), 2.8)
	silk.text(white, "KY-023", 1.4, Vector3(-8.0, PCB_TOP_MM, 10.4))
	BoardDetails.passive(body, -7.6, -9.6, PCB_TOP_MM, false)


## Around the pivot, as the cap. It widens where it goes into the cap.
func _draw_shaft(piece: PartMesh) -> void:
	var plastic: Material = PartMaterials.white_plastic()
	piece.lathe(plastic, PackedVector2Array([
		Vector2(0.0, SHAFT_BOTTOM_MM), Vector2(2.1, SHAFT_BOTTOM_MM), Vector2(2.1, 9.5), Vector2(3.0, CAP_BOTTOM_MM + 0.6),
		Vector2(0.0, CAP_BOTTOM_MM + 0.6),
	]), Vector3.ZERO, 24)


## A round, matte cap with a rounded rim and a hollow for the thumb.
func _draw_cap(piece: PartMesh) -> void:
	const RIM_MM: float = 1.0
	const HOLLOW_MM: float = 1.3
	const STEPS: int = 6
	var profile := PackedVector2Array([
		Vector2(0.0, CAP_BOTTOM_MM), Vector2(3.6, CAP_BOTTOM_MM), Vector2(6.4, CAP_BOTTOM_MM + 1.6),
		Vector2(CAP_RADIUS_MM - 0.3, CAP_BOTTOM_MM + 2.6),
	])
	var rim := Vector2(CAP_RADIUS_MM - RIM_MM, CAP_TOP_MM - RIM_MM)
	for step: int in STEPS + 1:
		profile.append(rim + Vector2.from_angle(PI * 0.5 * step / STEPS) * RIM_MM)
	for step: int in range(1, STEPS + 1):
		var part: float = float(step) / STEPS
		profile.append(Vector2(
			(CAP_RADIUS_MM - RIM_MM) * (1.0 - part), CAP_TOP_MM - HOLLOW_MM * sin(PI * 0.5 * part)
		))
	piece.lathe(PartMaterials.black_plastic(), profile, Vector3.ZERO, 48)
	# Ribs around the hollow, so that a thumb does not slip
	for step: int in 24:
		var out: Vector2 = Vector2.from_angle(TAU * step / 24) * (CAP_RADIUS_MM - 0.12)
		piece.cylinder(PartMaterials.black_plastic(), 0.1, 1.0, Vector3(out.x, CAP_BOTTOM_MM + 3.4, out.y), 0.0, 6)


func _pose_stick(shown: Vector3) -> void:
	_shown = shown
	if stick == null:
		return
	var tilt := Basis(Vector3.BACK, deg_to_rad(-TILT_DEG * (shown.x - CENTER) * 2.0)) * Basis(
		Vector3.RIGHT, deg_to_rad(-TILT_DEG * (shown.y - CENTER) * 2.0)
	)
	stick.transform = Transform3D(tilt, Units.mm_vec(PIVOT_MM - tilt.y * PRESS_TRAVEL_MM * shown.z))


## Lets the stick follow within a few frames. Without a screen it is there at once.
func _show_stick() -> void:
	var target := Vector3(joy_x, joy_y, float(joy_sw_pressed))
	if _tween != null:
		_tween.kill()
		_tween = null
	if component == null or not component.can_animate():
		_pose_stick(target)
	elif target != _shown:
		_tween = component.create_tween()
		_tween.tween_method(_pose_stick, _shown, target, FOLLOW_SEC)


# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------
func set_state(x: float, y: float, pressed: bool) -> void:
	if component.is_ghost or not is_finite(x) or not is_finite(y):
		return
	joy_x = clampf(x, 0.0, 1.0)
	joy_y = clampf(y, 0.0, 1.0)
	joy_sw_pressed = pressed
	_show_stick()


func reset_visuals() -> void:
	set_state(CENTER, CENTER, false)


func get_live_input(key: StringName) -> float:
	match key:
		AXIS_X:
			return joy_x
		AXIS_Y:
			return joy_y
		PRESSED:
			return float(joy_sw_pressed)
	return 0.0


func set_live_inputs(values: Dictionary) -> bool:
	var before := Vector3(joy_x, joy_y, float(joy_sw_pressed))
	set_state(values.get(AXIS_X, joy_x), values.get(AXIS_Y, joy_y), float(values.get(PRESSED, before.z)) >= 0.5)
	return before != Vector3(joy_x, joy_y, float(joy_sw_pressed))


func get_readouts() -> Dictionary:
	return {
		"JoystickXLabel": "%.2f" % joy_x, "JoystickYLabel": "%.2f" % joy_y,
		"JoystickSwitchLabel": tr("Pressed") if joy_sw_pressed else tr("Released"),
	}


func is_live_selectable() -> bool:
	return true


# ---------------------------------------------------------------------------
# Circuit
# ---------------------------------------------------------------------------
func get_resistor_sections() -> Array[Dictionary]:
	var max_ohm: float = data.get_sim_float("max_resistance_ohm", DEFAULT_MAX_OHM)
	return [
		{ "a": "VCC", "b": "VRX", "ohm": max_ohm * (1.0 - joy_x) }, { "a": "VRX", "b": "GND", "ohm": max_ohm * joy_x },
		{ "a": "VCC", "b": "VRY", "ohm": max_ohm * (1.0 - joy_y) }, { "a": "VRY", "b": "GND", "ohm": max_ohm * joy_y },
	]


## The ends of the travel, as in a potentiometer, and the pressed button.
func get_live_pin_groups(_simulator: CircuitSimulator) -> Array[PackedStringArray]:
	var groups: Array[PackedStringArray] = []
	for section: Dictionary in get_resistor_sections():
		if float(section["ohm"]) < PotentiometerBehavior.BRIDGE_OHM:
			groups.append(PackedStringArray([section["a"], section["b"]]))
	if joy_sw_pressed:
		groups.append(PackedStringArray(["SW", "GND"]))
	return groups


func get_switch_pin_groups() -> Array[PackedStringArray]:
	return [PackedStringArray(["SW", "GND"])]
