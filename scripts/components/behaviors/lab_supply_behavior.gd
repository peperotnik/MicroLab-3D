class_name LabSupplyBehavior
extends ComponentBehavior
## The adjustable bench power supply. Between POS and NEG it holds its set voltage (CV) as long as the circuit takes no more than the
## current limit, and delivers exactly the limit (CC) when the circuit wants more, down to a dead short. It stands on no ground.
##
## The solver does the work, see MnaSolver.add_limited_source(). This class has what the user sets, the readings, and the look: a
## sloped front with the display, two knobs and the OUT button, and a step in front of it with the binding posts.

const SIM_TYPE: String = ComponentData.BENCH_SUPPLY_SIM_TYPE

const VOLTAGE: StringName = &"psu_voltage_v"
const CURRENT_LIMIT: StringName = &"psu_current_limit_a"
const OUTPUT: StringName = &"psu_output_enabled"
const VOLTAGE_RANGE_V := Vector2(0.0, 30.0)
const CURRENT_RANGE_A := Vector2(0.01, 3.0)
const DEFAULT_VOLTAGE_V: float = 5.0
const DEFAULT_CURRENT_LIMIT_A: float = 0.5
const VOLTAGE_STEP_V: float = 0.01
const CURRENT_STEP_A: float = 0.001
const VOLTAGE_PRESETS_V: Array[float] = [3.3, 5.0, 9.0, 12.0]
const CURRENT_PRESETS_A: Array[float] = [0.02, 0.1, 0.5, 1.0, 2.0]
const DEFAULT_INTERNAL_OHM: float = 0.02

const MODE_OFF: String = "OFF"
const MODE_CV: String = "CV"
const MODE_CC: String = "CC"

const BACK_FED: String = "supply_back_fed"
const REVERSED: String = "supply_reversed"
## The circuit has to be this much above the set voltage, or below 0 V, before it is worth a warning.
const FOREIGN_V: float = 0.5

const FOOT_MM: float = 2.0
const STEP_TOP_MM: float = 12.0
const HOUSING_FRONT_MM: float = 31.6
const EDGE_MM: float = 1.4
## The front plate leans back by this much. Its frame has X to the right, Y out of the plate and Z down along it.
const FACE_TILT_DEG: float = 14.0
const FACE_CENTER_MM := Vector3(0.0, 32.0, 14.0)
const PLATE_SIZE_MM := Vector2(88.0, 38.0)
const PLATE_MM: float = 0.8
const BEZEL_SIZE_MM := Vector2(52.0, 26.0)
const BEZEL_MM: float = 0.9
const SCREEN_AT_MM := Vector2(-16.0, -5.0)
const SCREEN_GAP_MM: float = 0.06
const KNOB_AT_MM: Dictionary = { VOLTAGE: Vector2(19.5, -3.0), CURRENT_LIMIT: Vector2(35.5, -3.0) }
const KNOB_RADIUS_MM: float = 5.4
const KNOB_HEIGHT_MM: float = 7.5
const KNOB_SWEEP_DEG: float = 270.0
const BUTTON_AT_MM := Vector2(-36.0, 13.4)
const BUTTON_SIZE_MM := Vector3(9.0, 4.6, 5.6)
## How far the button sticks out of the plate while the output is off and on.
const BUTTON_OUT_MM: float = 3.4
const BUTTON_IN_MM: float = 1.5
## Room around the button that still counts as a hit.
const BUTTON_REACH_MM: float = 1.2

const HOUSING_COLOR := Color(0.070, 0.077, 0.088)
const PLATE_COLOR := Color(0.125, 0.134, 0.148)
const POST_COLORS: Dictionary = { "POS": Color(0.62, 0.050, 0.040), "NEG": Color(0.030, 0.031, 0.035) }
const BUTTON_ON_COLOR := Color(0.10, 0.50, 0.24)
const BUTTON_OFF_COLOR := Color(0.42, 0.10, 0.08)

var voltage_v: float = DEFAULT_VOLTAGE_V
var current_limit_a: float = DEFAULT_CURRENT_LIMIT_A
var output_enabled: bool = true

## What the simulation measures at the output. OFF and 0 while it does not run.
var actual_voltage_v: float = 0.0
var actual_current_a: float = 0.0
var actual_power_w: float = 0.0
var regulation_mode: String = MODE_OFF

var screen: PsuScreen = null

var _is_running: bool = false
var _knobs: Dictionary = {}
var _button: MeshInstance3D = null


func get_required_pins() -> PackedStringArray:
	return ["POS", "NEG"]


# ---------------------------------------------------------------------------
# Look
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


## The frame of the front plate in mm.
static func get_face_mm() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0 - FACE_TILT_DEG)), FACE_CENTER_MM)


## Pose in Godot units of something that stands on the plate `up_mm` above it.
static func _get_face_pose(at_mm: Vector2, up_mm: float) -> Transform3D:
	var face: Transform3D = get_face_mm()
	return Transform3D(face.basis, Units.mm_vec(face * Vector3(at_mm.x, PLATE_MM + up_mm, at_mm.y)))


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	for key: StringName in KNOB_AT_MM:
		var knob: MeshInstance3D = PartMesh.add_piece(
			parent, data, "VoltageKnob" if key == VOLTAGE else "CurrentLimitKnob", _draw_knob
		)
		knob.transform = _get_face_pose(KNOB_AT_MM[key], 0.0)
		_knobs[key] = knob
	_button = PartMesh.add_piece(parent, data, "OutputButton", _draw_button, PartMaterials.make(BUTTON_ON_COLOR, 0.6))
	_update_controls()


## Part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func attach_nodes(instance: ComponentInstance) -> void:
	screen = PsuScreen.new()
	screen.transform = _get_face_pose(SCREEN_AT_MM, BEZEL_MM + SCREEN_GAP_MM)
	instance.add_child(screen)


func _draw(body: PartMesh, silk: PartMesh) -> void:
	_draw_housing(body)
	_draw_vents(body)
	_draw_back(body)
	_draw_plate(body, silk)
	for pin: Dictionary in data.pins:
		_draw_post(body, silk, pin)


## The side view, pushed out to the left and right from the middle, with an edge around each side.
func _draw_housing(body: PartMesh) -> void:
	var half: Vector3 = data.dimensions_mm * 0.5
	var top: float = data.dimensions_mm.y
	var back: float = _get_back_mm()
	var slope: float = tan(deg_to_rad(FACE_TILT_DEG))
	var face_low: float = FACE_CENTER_MM.z + (FACE_CENTER_MM.y - STEP_TOP_MM) * slope
	var face_high: float = FACE_CENTER_MM.z - (top - FACE_CENTER_MM.y) * slope
	# (Z, Y)
	var profile := PackedVector2Array([
		Vector2(back + EDGE_MM, FOOT_MM), Vector2(HOUSING_FRONT_MM - EDGE_MM, FOOT_MM),
		Vector2(HOUSING_FRONT_MM, FOOT_MM + EDGE_MM), Vector2(HOUSING_FRONT_MM, STEP_TOP_MM - EDGE_MM),
		Vector2(HOUSING_FRONT_MM - EDGE_MM, STEP_TOP_MM), Vector2(face_low, STEP_TOP_MM),
		Vector2(face_high + EDGE_MM * slope, top - EDGE_MM), Vector2(face_high - EDGE_MM, top),
		Vector2(back + EDGE_MM, top), Vector2(back, top - EDGE_MM), Vector2(back, FOOT_MM + EDGE_MM),
	])
	var paint: Material = PartMaterials.make(HOUSING_COLOR, 0.78)
	for side: float in [1.0, -1.0]:
		var outline := PackedVector2Array()
		for point: Vector2 in profile:
			outline.append(Vector2(point.x, point.y * side))
		body.at = Transform3D(Basis(Vector3.BACK, Vector3(side, 0.0, 0.0), Vector3(0.0, side, 0.0)), Vector3.ZERO)
		body.prism(paint, outline, half.x, Vector3.ZERO, EDGE_MM)
	body.at = Transform3D.IDENTITY
	var rubber: Material = PartMaterials.make(Color(0.014, 0.014, 0.016), 0.95)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			body.cylinder(rubber, 4.0, FOOT_MM + 0.2, Vector3(x * 37.0, (FOOT_MM + 0.2) * 0.5, z * 24.0), 0.0, 24)


## The rear wall, with room for the two layers of marks on it.
func _get_back_mm() -> float:
	return -data.dimensions_mm.z * 0.5 + PartMesh.MARK_OFFSET_MM * 2.0


## Slots in the top and in both sides.
func _draw_vents(body: PartMesh) -> void:
	var dark: Material = PartMaterials.cavity()
	for i: int in 13:
		body.mark(dark, Vector2(1.7, 21.0), Vector3((i - 6) * 5.2, data.dimensions_mm.y, -14.0))
	for side: float in [-1.0, 1.0]:
		body.at = Transform3D(
			Basis(Vector3(0.0, 0.0, -side), Vector3(side, 0.0, 0.0), Vector3.DOWN),
			Vector3(side * data.dimensions_mm.x * 0.5, 30.0, -12.0)
		)
		for i: int in 7:
			body.mark(dark, Vector2(1.7, 18.0), Vector3((i - 3) * 4.4, 0.0, 0.0))
	body.at = Transform3D.IDENTITY


## Mains inlet and fan, seen from behind.
func _draw_back(body: PartMesh) -> void:
	var dark: Material = PartMaterials.cavity()
	var plastic: Material = PartMaterials.black_plastic()
	body.at = Transform3D(Basis(Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN), Vector3(0.0, 27.0, _get_back_mm()))
	body.mark(plastic, Vector2(26.0, 19.0), Vector3(-26.0, 0.0, 5.0))
	body.mark(dark, Vector2(20.0, 13.0), Vector3(-26.0, PartMesh.MARK_OFFSET_MM, 5.0))
	body.disc(plastic, 18.0, 0.0, Vector3(18.0, 0.0, 0.0), 48)
	for i: int in 4:
		body.disc(dark, 16.5 - i * 4.0, 14.5 - i * 4.0, Vector3(18.0, PartMesh.MARK_OFFSET_MM, 0.0), 48)
	body.at = Transform3D.IDENTITY


func _draw_plate(body: PartMesh, silk: PartMesh) -> void:
	var ink: Material = PartMaterials.silk()
	body.at = get_face_mm()
	silk.at = body.at
	body.rounded(PartMaterials.make(PLATE_COLOR, 0.72), PLATE_SIZE_MM, 2.2, PLATE_MM, Vector3.ZERO, 0.3)
	body.rounded(
		PartMaterials.make(Color(0.010, 0.011, 0.014), 0.6), BEZEL_SIZE_MM, 1.6, BEZEL_MM,
		Vector3(SCREEN_AT_MM.x, PLATE_MM, SCREEN_AT_MM.y), 0.35
	)
	for key: StringName in KNOB_AT_MM:
		var at := Vector3(KNOB_AT_MM[key].x, PLATE_MM, KNOB_AT_MM[key].y)
		silk.text(ink, "V-SET" if key == VOLTAGE else "I-LIM", 2.1, at + Vector3(0.0, 0.0, -11.6))
		for i: int in 11:
			var angle: float = deg_to_rad(-90.0 + (i / 10.0 - 0.5) * KNOB_SWEEP_DEG)
			silk.disc(ink, 0.32, 0.0, at + Vector3(cos(angle), 0.0, sin(angle)) * 7.0, 10)
	# The frame that the button moves in
	var button_at := Vector3(BUTTON_AT_MM.x, PLATE_MM, BUTTON_AT_MM.y)
	body.rounded(
		PartMaterials.black_plastic(), Vector2(BUTTON_SIZE_MM.x + 1.8, BUTTON_SIZE_MM.z + 1.8), 1.2, 0.8, button_at, 0.2, 0.75
	)
	silk.text(ink, "OUT", 2.3, button_at + Vector3(9.8, 0.0, 0.0))
	silk.text(ink, "MicroLab", 2.4, Vector3(0.0, PLATE_MM, 11.8))
	silk.text(ink, "DC 0-30V  3A", 1.6, Vector3(0.0, PLATE_MM, 15.6))
	body.at = Transform3D.IDENTITY
	silk.at = Transform3D.IDENTITY


## A binding post on the step: insulator, metal stem, and a knurled cap with the socket for the wire, whose rim is the pin.
func _draw_post(body: PartMesh, silk: PartMesh, pin: Dictionary) -> void:
	var pos_mm: Vector3 = pin["pos_mm"]
	var foot := Vector3(pos_mm.x, STEP_TOP_MM, pos_mm.z)
	var color: Color = POST_COLORS[pin["id"]]
	var height: float = pos_mm.y - STEP_TOP_MM
	body.cylinder(PartMaterials.make(color, 0.65), 4.9, 1.2, foot + Vector3(0.0, 0.6, 0.0), 0.3, 32)
	body.cylinder(PartMaterials.chrome(), 2.4, 1.4, foot + Vector3(0.0, 1.8, 0.0), 0.0, 24)
	var cap: Material = PartMaterials.make(color, 0.6, 0.35)
	body.prism(cap, PartMesh.ribbed(4.1, 3.75, 20), height - 3.0, foot + Vector3(0.0, 2.3, 0.0))
	body.cylinder(cap, 3.6, 0.6, foot + Vector3(0.0, height - 0.5, 0.0), 0.2, 32)
	body.ring(PartMaterials.chrome(), 2.3, 1.35, 0.25, foot + Vector3(0.0, height - 0.25, 0.0), 28)
	body.disc(PartMaterials.cavity(), 1.4, 0.0, foot + Vector3(0.0, height - 0.2, 0.0), 24)
	silk.text(
		PartMaterials.silk(), "+" if pin["id"] == "POS" else "\u2212", 3.6, Vector3(pos_mm.x - 7.2, STEP_TOP_MM, pos_mm.z)
	)


## Upward from the plate. The pointer is at local -Z, which is up on the plate.
func _draw_knob(piece: PartMesh) -> void:
	var metal: Material = PartMaterials.make(Color(0.24, 0.25, 0.27), 0.66, 0.4)
	piece.cylinder(PartMaterials.black_plastic(), KNOB_RADIUS_MM + 0.7, 1.0, Vector3(0.0, 0.5, 0.0), 0.25, 40)
	piece.prism(
		metal, PartMesh.ribbed(KNOB_RADIUS_MM, KNOB_RADIUS_MM - 0.3, 30), KNOB_HEIGHT_MM - 1.7, Vector3(0.0, 1.0, 0.0)
	)
	piece.cylinder(metal, KNOB_RADIUS_MM - 0.2, 0.7, Vector3(0.0, KNOB_HEIGHT_MM - 0.35, 0.0), 0.35, 40)
	var paint: Material = PartMaterials.white_plastic()
	piece.box(paint, Vector3(0.9, 0.3, 3.8), Vector3(0.0, KNOB_HEIGHT_MM, -3.1))
	piece.box(paint, Vector3(0.9, KNOB_HEIGHT_MM - 1.4, 0.4), Vector3(0.0, (KNOB_HEIGHT_MM + 1.1) * 0.5, -KNOB_RADIUS_MM))


## Around the middle of its outer face.
func _draw_button(piece: PartMesh) -> void:
	piece.box(PartMaterials.black_plastic(), BUTTON_SIZE_MM, Vector3(0.0, -BUTTON_SIZE_MM.y * 0.5, 0.0), 0.5)


func _update_controls() -> void:
	if _button == null:
		return
	var face: Basis = get_face_mm().basis
	for key: StringName in _knobs:
		(_knobs[key] as Node3D).basis = face * Basis(Vector3.UP, -deg_to_rad(get_knob_angle_deg(key)))
	_button.transform = _get_face_pose(BUTTON_AT_MM, BUTTON_IN_MM if output_enabled else BUTTON_OUT_MM)
	_button.material_override = PartMaterials.make(BUTTON_ON_COLOR if output_enabled else BUTTON_OFF_COLOR, 0.6)


## -135 deg at the lowest value, +135 deg at the highest, clockwise from the front.
func get_knob_angle_deg(key: StringName) -> float:
	var limits: Vector2 = _get_range(key)
	return (inverse_lerp(limits.x, limits.y, get_value(key)) - 0.5) * KNOB_SWEEP_DEG


func reset_visuals() -> void:
	_is_running = false
	_set_readings(0.0, 0.0, MODE_OFF)


# ---------------------------------------------------------------------------
# State that the user sets
# ---------------------------------------------------------------------------
static func _get_range(key: StringName) -> Vector2:
	return VOLTAGE_RANGE_V if key == VOLTAGE else CURRENT_RANGE_A


func get_value_spec(key: StringName) -> Dictionary:
	match key:
		VOLTAGE:
			return { "undo_label": "Set Supply Voltage", "range": VOLTAGE_RANGE_V, "changes_circuit": true }
		CURRENT_LIMIT:
			return { "undo_label": "Set Current Limit", "range": CURRENT_RANGE_A, "changes_circuit": true }
		OUTPUT:
			return {
				"undo_label": "Switch Supply Output", "range": Vector2(0.0, 1.0), "changes_circuit": true, "is_toggle": true,
			}
	return {}


func get_value(key: StringName) -> float:
	match key:
		VOLTAGE:
			return voltage_v
		CURRENT_LIMIT:
			return current_limit_a
	return float(output_enabled)


func set_value(key: StringName, value: float) -> void:
	if not is_finite(value):
		return
	match key:
		VOLTAGE:
			voltage_v = snappedf(clampf(value, VOLTAGE_RANGE_V.x, VOLTAGE_RANGE_V.y), VOLTAGE_STEP_V)
		CURRENT_LIMIT:
			current_limit_a = snappedf(clampf(value, CURRENT_RANGE_A.x, CURRENT_RANGE_A.y), CURRENT_STEP_A)
		OUTPUT:
			output_enabled = value >= 0.5
	_update_controls()
	_update_screen()


func format_value(key: StringName) -> String:
	match key:
		VOLTAGE:
			return format_setting(voltage_v) + " V"
		CURRENT_LIMIT:
			return "%d mA" % roundi(current_limit_a * 1000.0)
	return tr("ON") if output_enabled else tr("OFF")


## With one digit after the point where that is all there is, or else with two.
static func format_setting(volts: float) -> String:
	return ("%.1f" if is_equal_approx(volts, snappedf(volts, 0.1)) else "%.2f") % volts


func is_live_selectable() -> bool:
	return true


func get_onboard_controls() -> Array[Dictionary]:
	var face: Transform3D = get_face_mm()
	var out_mm: float = BUTTON_IN_MM if output_enabled else BUTTON_OUT_MM
	var reach := Vector3.ONE * BUTTON_REACH_MM
	var box: AABB = face * AABB(
		Vector3(BUTTON_AT_MM.x - BUTTON_SIZE_MM.x * 0.5, PLATE_MM, BUTTON_AT_MM.y - BUTTON_SIZE_MM.z * 0.5) - reach,
		Vector3(BUTTON_SIZE_MM.x, out_mm, BUTTON_SIZE_MM.z) + reach * 2.0
	)
	return [{
		"id": OUTPUT, "is_toggle": true, "center_mm": box.get_center(), "size_mm": box.size, "facing": face.basis.y,
		"hint": tr("OUT is on: click to switch the output off") if output_enabled
			else tr("OUT is off: click to switch the output on"),
	}]


func get_snapshot() -> Dictionary:
	return { VOLTAGE: voltage_v, CURRENT_LIMIT: current_limit_a, OUTPUT: output_enabled }


func apply_snapshot(snapshot: Dictionary) -> void:
	for key: StringName in [VOLTAGE, CURRENT_LIMIT, OUTPUT]:
		set_value(key, float(snapshot[key]))


func write_entry(entry: Dictionary) -> void:
	entry["psu_voltage_v"] = voltage_v
	entry["psu_current_limit_a"] = current_limit_a
	entry["psu_output_enabled"] = output_enabled


func read_entry(entry: Dictionary) -> void:
	set_value(VOLTAGE, float(entry.get("psu_voltage_v", DEFAULT_VOLTAGE_V)))
	set_value(CURRENT_LIMIT, float(entry.get("psu_current_limit_a", DEFAULT_CURRENT_LIMIT_A)))
	set_value(OUTPUT, float(entry.get("psu_output_enabled", true)))


static func validate_entry(entry: Dictionary, part: ComponentData) -> String:
	for key: String in [VOLTAGE, CURRENT_LIMIT, OUTPUT]:
		if not entry.has(key):
			continue
		if key == String(OUTPUT):
			if not (entry[key] is bool):
				return Loc.t("has a '%s' that is not true or false.") % key
		elif not is_finite_number(entry[key]):
			return Loc.t("has a '%s' that is not a number.") % key
		if part != null and part.get_sim_type() != SIM_TYPE:
			return Loc.t("has '%s' but is not a bench power supply.") % key
	return ""


# ---------------------------------------------------------------------------
# Circuit
# ---------------------------------------------------------------------------
func get_supply() -> Dictionary:
	if not output_enabled:
		return {}
	return {
		"pos": "POS", "neg": "NEG", "volts": voltage_v, "ohm": data.specs.get("r_internal_ohm", DEFAULT_INTERNAL_OHM),
		"max_a": CURRENT_RANGE_A.y, "limit_a": current_limit_a,
	}


## While the output is off, the voltmeter still shows what the circuit puts on the posts.
func evaluate(solution: CircuitSolution) -> void:
	_is_running = true
	var volts: float = CircuitSolution.get_difference_v(
		solution.get_pin_state(component.instance_id, "POS"), solution.get_pin_state(component.instance_id, "NEG")
	)
	if not is_finite(volts):
		volts = 0.0
	if not output_enabled:
		_set_readings(volts, 0.0, MODE_OFF)
		return
	var state: Dictionary = solution.supplies.get(component.instance_id, {})
	_set_readings(volts, state.get("current_a", 0.0), MODE_CC if state.get("is_limiting", false) else MODE_CV)
	if volts < -FOREIGN_V:
		solution.add_hint(REVERSED, component, "POS", volts, tr(
			"%s: another source holds its output at %.1f V, the wrong way round. Check POS and NEG."
		) % [data.name, volts])
	elif state.get("is_blocked", false) and volts > voltage_v + FOREIGN_V:
		solution.add_hint(BACK_FED, component, "POS", volts, tr(
			"%s: the circuit holds its output at %.1f V, above the %s V that it is set to. It delivers nothing and takes nothing back."
		) % [data.name, volts, format_setting(voltage_v)])


func cut_power(_solution: CircuitSolution) -> void:
	_is_running = true
	_set_readings(0.0, 0.0, MODE_OFF)


func _set_readings(volts: float, amperes: float, mode: String) -> void:
	actual_voltage_v = volts
	actual_current_a = amperes
	actual_power_w = volts * amperes
	regulation_mode = mode
	_update_screen()


## Exactly what the display shows: { "is_on": false while the simulation does not run and the display is dark, "voltage", "current",
## "power", "setpoint": texts, "mode": "OFF", "CV" or "CC" }.
func get_psu_display_state() -> Dictionary:
	return {
		"is_on": _is_running, "voltage": _format(actual_voltage_v, 2) + " V", "current": _format(actual_current_a, 3) + " A",
		"power": _format(actual_power_w, 2) + " W", "mode": regulation_mode,
		"setpoint": "SET %sV / %sA" % [
			format_setting(voltage_v), ("%.2f" if is_equal_approx(current_limit_a, snappedf(current_limit_a, 0.01)) else "%.3f")
			% current_limit_a,
		],
	}


## Only while the simulation runs.
func get_readouts() -> Dictionary:
	var state: Dictionary = get_psu_display_state()
	return {
		"SupplyModeLabel": state["mode"], "SupplyVoltageLabel": state["voltage"], "SupplyCurrentLabel": state["current"],
		"SupplyPowerLabel": state["power"],
	} if _is_running else {}


## Never "-0.00".
static func _format(value: float, digits: int) -> String:
	var rounded: float = snappedf(value, pow(10.0, -digits))
	return ("%." + str(digits) + "f") % (0.0 if is_zero_approx(rounded) else rounded)


func _update_screen() -> void:
	if screen != null:
		screen.show_state(get_psu_display_state())
