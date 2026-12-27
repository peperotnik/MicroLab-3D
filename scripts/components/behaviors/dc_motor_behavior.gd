class_name DcMotorBehavior
extends ComponentBehavior
## A small brushed motor with a propeller. For the circuit it is only the resistance of its winding, so a circuit with a running motor
## stays settled. How fast it turns follows from the average voltage across it, with some inertia.

const STATE: StringName = &"dc_motor"
const CLOCKWISE: int = 1
const DEFAULT_ARMATURE_OHM: float = 22.0
const DEFAULT_MIN_V: float = 0.6
const DEFAULT_NOMINAL_V: float = 5.0
const DEFAULT_NOMINAL_RPM: float = 3000.0
## Time constants: how fast it follows a higher speed, and how slowly it runs down.
const SPIN_UP_SEC: float = 0.22
const COAST_SEC: float = 0.45
## A speed this close to the final one has arrived, and below it the motor stands still.
const SETTLED_RPM: float = 0.5
## The propeller is drawn slower than it is, or the frames would only show it flicker.
const SHOWN_SPEED_RATIO: float = 1.0 / 16.0
const SEC_PER_MIN: float = 60.0
const MA_PER_A: float = 1000.0
const OVERVOLTAGE_TOLERANCE_V: float = 0.2

const FOOT_SIZE_MM := Vector3(24.0, 3.0, 24.0)
const FOOT_Z_MM: float = 2.0
const CAN_RADIUS_MM: float = 10.0
## The can is flat on two sides.
const CAN_HALF_DEPTH_MM: float = 7.5
const CAN_HEIGHT_MM: float = 25.0
const CAP_HEIGHT_MM: float = 5.0
const BOSS_RADIUS_MM: float = 3.1
const BOSS_HEIGHT_MM: float = 1.6
const SHAFT_RADIUS_MM: float = 1.0
const HUB_RADIUS_MM: float = 3.2
const HUB_HEIGHT_MM: float = 5.4
const BLADE_COUNT: int = 3
const BLADE_TIP_MM: float = 19.5
const BLADE_THICKNESS_MM: float = 0.9
const BLADE_PITCH_DEG: float = 20.0
## Matte, and dark enough not to glare under the task lamp.
const CAN_COLOR := Color(0.40, 0.42, 0.45)
const BLADE_COLORS: Array[Color] = [Color(0.72, 0.09, 0.05), Color(0.74, 0.44, 0.03), Color(0.04, 0.25, 0.62)]
## Wires turn sideways below the propeller and rise beside it.
const WIRE_EXIT_RADIUS_MM: float = 22.0

var propeller_pivot: Node3D = null
## Above 0.0 it turns clockwise, seen from the end of its shaft.
var rpm: float = 0.0
## Average volts of POS above NEG.
var voltage_v: float = 0.0

## False while nothing is simulated.
var _is_live: bool = false
## Turn of the propeller as it is drawn.
var _angle_rad: float = 0.0


func get_required_pins() -> PackedStringArray:
	return ["POS", "NEG"]


func parse_simulation(sim_raw: Dictionary, sim_clean: Dictionary, errors: PackedStringArray) -> bool:
	var defaults: Dictionary = {
		"armature_ohm": DEFAULT_ARMATURE_OHM, "nominal_v": DEFAULT_NOMINAL_V, "nominal_rpm": DEFAULT_NOMINAL_RPM,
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


func get_wire_exit_radius_mm() -> float:
	return WIRE_EXIT_RADIUS_MM


## The motor stands on a foot with its shaft up, and the propeller turns about a pivot above everything else.
func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	propeller_pivot = Node3D.new()
	propeller_pivot.name = "MotorPropellerPivot"
	propeller_pivot.position = Units.mm_v3(0.0, data.dimensions_mm.y - HUB_HEIGHT_MM, 0.0)
	parent.add_child(propeller_pivot)
	PartMesh.add_piece(propeller_pivot, data, "MotorPropeller", _draw_propeller)


## The terminals are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var black: Material = PartMaterials.black_plastic()
	var ink: Material = PartMaterials.silk()
	var can: Material = PartMaterials.make(CAN_COLOR, 0.72)
	var foot_top: float = FOOT_SIZE_MM.y
	body.rounded(black, Vector2(FOOT_SIZE_MM.x, FOOT_SIZE_MM.z), 2.0, foot_top, Vector3(0.0, 0.0, FOOT_Z_MM), 0.4)
	# The cap with the brushes at the lower end, and the steel can above it
	body.prism(PartMaterials.make(Color(0.10, 0.11, 0.12), 0.8), _get_can_outline(-0.25), CAP_HEIGHT_MM + 0.1, Vector3(0.0, foot_top, 0.0))
	body.prism(can, _get_can_outline(0.0), CAN_HEIGHT_MM - CAP_HEIGHT_MM, Vector3(0.0, foot_top + CAP_HEIGHT_MM, 0.0), 0.8)
	var can_top: float = foot_top + CAN_HEIGHT_MM
	body.cylinder(can, BOSS_RADIUS_MM, BOSS_HEIGHT_MM, Vector3(0.0, can_top + BOSS_HEIGHT_MM * 0.5, 0.0), 0.3)
	body.cylinder(
		PartMaterials.steel(), SHAFT_RADIUS_MM, data.dimensions_mm.y - can_top - 1.0,
		Vector3(0.0, (data.dimensions_mm.y + can_top - 1.0) * 0.5, 0.0), 0.0, 16
	)
	# Vents in the flat sides
	var front: float = CAN_HALF_DEPTH_MM
	for side: float in [-1.0, 1.0]:
		body.box(PartMaterials.cavity(), Vector3(4.6, 1.8, 0.1), Vector3(side * 0.0, can_top - 4.2, side * front))
	silk.text(ink, "DC 3-6V", 2.0, Vector3(0.0, foot_top + 15.5, front), 11.0, true)
	silk.text(ink, "MOTOR 130", 1.3, Vector3(0.0, foot_top + 12.4, front), 11.0, true)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		var is_pos: bool = pin["id"] == "POS"
		BoardDetails.pin(body, PartMaterials.tin(), pos_mm.x, pos_mm.z, foot_top - 0.5, pos_mm.y)
		silk.text(ink, "+" if is_pos else "-", 2.0, Vector3(pos_mm.x * 0.42, foot_top, pos_mm.z))
		# A lead comes out of the foot behind the terminal, where the plug leaves room, and goes to the brush
		var brush := Vector3(signf(pos_mm.x) * 3.6, foot_top + 2.4, CAN_HALF_DEPTH_MM - 0.4)
		body.tube(
			PartMaterials.make(Color(0.52, 0.035, 0.03) if is_pos else Color(0.03, 0.03, 0.035), 0.7), PackedVector3Array([
				Vector3(pos_mm.x, foot_top - 0.4, pos_mm.z - 1.9), Vector3(pos_mm.x, foot_top + 0.6, pos_mm.z - 1.9), brush,
			]), 0.4, 8
		)


func _get_can_outline(grow_mm: float) -> PackedVector2Array:
	var radius: float = CAN_RADIUS_MM + grow_mm
	var flat_deg: float = rad_to_deg(asin((CAN_HALF_DEPTH_MM + grow_mm) / radius))
	var outline: PackedVector2Array = PartMesh.arc(radius, -flat_deg, flat_deg, 20)
	outline.append_array(PartMesh.arc(radius, 180.0 - flat_deg, 180.0 + flat_deg, 20))
	return outline


## Upward from the pivot: the hub, and blades that are wide in the middle and set at an angle.
func _draw_propeller(piece: PartMesh) -> void:
	const HALF_WIDTHS: Array[Vector2] = [
		Vector2(2.4, 1.5), Vector2(6.0, 2.9), Vector2(10.0, 3.9), Vector2(14.0, 3.9), Vector2(17.0, 3.0), Vector2(18.8, 1.5),
	]
	var hub: Material = PartMaterials.make(Color(0.60, 0.61, 0.60), 0.75)
	piece.cylinder(hub, HUB_RADIUS_MM, HUB_HEIGHT_MM, Vector3(0.0, HUB_HEIGHT_MM * 0.5, 0.0), 0.9, 32)
	var outline := PackedVector2Array()
	for point: Vector2 in HALF_WIDTHS:
		outline.append(Vector2(point.x, point.y))
	outline.append(Vector2(BLADE_TIP_MM - 0.4, 0.0))
	for i: int in range(HALF_WIDTHS.size() - 1, -1, -1):
		outline.append(Vector2(HALF_WIDTHS[i].x, -HALF_WIDTHS[i].y))
	for i: int in BLADE_COUNT:
		piece.at = Transform3D(Basis(Vector3.UP, TAU * i / BLADE_COUNT), Vector3(0.0, HUB_HEIGHT_MM * 0.42, 0.0)) * Transform3D(
			Basis(Vector3.RIGHT, deg_to_rad(BLADE_PITCH_DEG)), Vector3.ZERO
		)
		piece.prism(
			PartMaterials.make(BLADE_COLORS[i], 0.75), outline, BLADE_THICKNESS_MM, Vector3(0.0, -BLADE_THICKNESS_MM * 0.5, 0.0), 0.2
		)
	piece.at = Transform3D.IDENTITY


# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------
func reset_visuals() -> void:
	_is_live = false
	voltage_v = 0.0
	rpm = 0.0
	_angle_rad = 0.0
	_show_angle()


func get_armature_ohm() -> float:
	return data.get_sim_float("armature_ohm", DEFAULT_ARMATURE_OHM)


## Where the speed is heading at the present voltage.
func get_target_rpm() -> float:
	if absf(voltage_v) < data.get_sim_float("min_v", DEFAULT_MIN_V):
		return 0.0
	return voltage_v / data.get_sim_float("nominal_v", DEFAULT_NOMINAL_V) * data.get_sim_float("nominal_rpm", DEFAULT_NOMINAL_RPM)


## 1 = clockwise as seen from the end of the shaft, -1 = counter-clockwise, 0 = at rest.
func get_direction() -> int:
	return int(signf(rpm))


## Average amperes through the winding.
func get_current_a() -> float:
	return absf(voltage_v) / get_armature_ohm()


func get_propeller_angle_rad() -> float:
	return _angle_rad


func has_motion() -> bool:
	return true


## The exact curve of a first-order lag, so it makes no difference in how many pieces the time comes.
func advance_motion(sec: float) -> bool:
	var target: float = get_target_rpm()
	if rpm == target and rpm == 0.0:
		return false
	var lag_sec: float = COAST_SEC if target == 0.0 else SPIN_UP_SEC
	var gap: float = rpm - target
	var left: float = gap * exp(-sec / lag_sec)
	var turns: float = (target * sec + (gap - left) * lag_sec) / SEC_PER_MIN
	var is_new: bool = gap != 0.0
	rpm = target if absf(left) < SETTLED_RPM else target + left
	_angle_rad = fposmod(_angle_rad + turns * TAU * SHOWN_SPEED_RATIO, TAU)
	_show_angle()
	return is_new


## Seen from above, clockwise is the negative direction in Godot.
func _show_angle() -> void:
	if is_instance_valid(propeller_pivot):
		propeller_pivot.rotation = Vector3(0.0, -_angle_rad, 0.0)


func is_live_selectable() -> bool:
	return true


func get_readouts() -> Dictionary:
	if not _is_live:
		return {}
	var turns: Dictionary = { 0: tr("STOP"), 1: tr("CW"), -1: tr("CCW") }
	return {
		"MotorSpeedLabel": tr("%d RPM") % roundi(absf(rpm)),
		"MotorDirectionLabel": turns[get_direction()],
		"MotorCurrentLabel": tr("%.0f mA · %.2f V") % [get_current_a() * MA_PER_A, voltage_v],
	}


# ---------------------------------------------------------------------------
# Circuit
# ---------------------------------------------------------------------------
func get_resistor_sections() -> Array[Dictionary]:
	return [{ "a": "POS", "b": "NEG", "ohm": get_armature_ohm() }]


## The solver gives averages over the PWM period, so a motor on a MOSFET slows down with the duty and never stalls because the gate
## voltage was averaged.
func evaluate(solution: CircuitSolution) -> void:
	var volts: float = CircuitSolution.get_difference_v(
		solution.get_pin_state(component.instance_id, "POS"), solution.get_pin_state(component.instance_id, "NEG")
	)
	_report(solution, volts if is_finite(volts) else 0.0)
	var most_v: float = float(data.specs.get("vcc_max_v", INF))
	if absf(voltage_v) > most_v + OVERVOLTAGE_TOLERANCE_V:
		solution.add_hint(
			CompatibilityChecker.OVERVOLTAGE, component, "POS", absf(voltage_v),
			tr("%s needs %s (getting %.1fV): too much, it would be damaged") % [data.name, data.get_supply_range_text(), absf(voltage_v)]
		)


func cut_power(solution: CircuitSolution) -> void:
	_report(solution, 0.0)


func _report(solution: CircuitSolution, volts: float) -> void:
	_is_live = true
	voltage_v = volts
	solution.report(STATE, component, { "voltage_v": voltage_v, "current_a": get_current_a(), "target_rpm": get_target_rpm() })
