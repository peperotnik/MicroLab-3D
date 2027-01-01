class_name Stepper28byj48Behavior
extends ComponentBehavior
## 28BYJ-48 5 V unipolar geared stepper motor (64:1 reduction, 2048 full steps / 4096 half-steps
## per revolution, up to ~15 RPM) with exact 8.0 mm eccentric double-flat shaft, high-contrast
## snap-on indicator pointer arm, 4x 50 ohm MNA coils, exact 8-phase rotor state machine,
## and anti-double-count sub-frame synchronization for high-speed MCU stepping.

const SIM_TYPE: String = "stepper_28byj48"
const STATE: StringName = &"stepper_28byj48"

const COIL_PINS: PackedStringArray = ["COIL1", "COIL2", "COIL3", "COIL4"]
const DEFAULT_V_MIN_V: float = 4.5
const DEFAULT_V_COIL_ON_V: float = 2.0
const DEFAULT_COIL_OHM: float = 50.0
const DEFAULT_NOMINAL_V: float = 5.0
const DEFAULT_STEPS_PER_REV: int = 2048
const DEFAULT_HALF_STEPS_PER_REV: int = 4096
const DEFAULT_MAX_RPM: float = 15.0
const OVERVOLTAGE_TOLERANCE_V: float = 0.2
const SEC_PER_MIN: float = 60.0
const RPM_IDLE_DECAY_START_SEC: float = 0.25
const RPM_IDLE_ZERO_SEC: float = 0.65
const RPM_SMOOTH_ALPHA: float = 0.35

## 8-phase half-step lookup: 4-bit coil mask (C1<<3 | C2<<2 | C3<<1 | C4) -> phase index 0..7.
## Opposing or invalid patterns (0000, 1010, 0101, 1111, 3-coil patterns) are absent -> hold position.
const PHASE_BY_MASK: Dictionary = {
	0b1000: 0,
	0b1100: 1,
	0b0100: 2,
	0b0110: 3,
	0b0010: 4,
	0b0011: 5,
	0b0001: 6,
	0b1001: 7,
}

## Authentic 28BYJ-48 dimensions in mm (converted via Units inside PartMesh / Nodes).
const CAN_RADIUS_MM: float = 14.0
const CAN_HEIGHT_MM: float = 19.0
const EAR_TOTAL_WIDTH_MM: float = 42.0
const EAR_DEPTH_MM: float = 7.0
const EAR_THICKNESS_MM: float = 1.0
const EAR_HOLE_PITCH_MM: float = 35.0
const EAR_HOLE_RADIUS_MM: float = 2.1
## Exact eccentric shaft offset from cylinder body center (0, 0).
const SHAFT_OFFSET_Z_MM: float = -8.0
const BOSS_RADIUS_MM: float = 4.5
const BOSS_HEIGHT_MM: float = 1.5
const SHAFT_RADIUS_MM: float = 2.5
const SHAFT_FLAT_HALF_MM: float = 1.5
const SHAFT_LENGTH_MM: float = 10.0
const HEADER_TOP_MM: float = 3.6
const POINTER_HUB_RADIUS_MM: float = 3.8
const POINTER_REACH_MM: float = 9.0

## Strictly bloom-safe matte brushed aluminum & shaft materials (roughness >= 0.55, metallic <= 0.65).
const CAN_COLOR := Color(0.58, 0.60, 0.63)
const SHAFT_COLOR := Color(0.64, 0.66, 0.69)
const SHROUD_COLOR := Color(0.08, 0.34, 0.72)
const POINTER_HUB_COLOR := Color(0.10, 0.11, 0.13)
const POINTER_ARM_COLOR := Color(0.86, 0.24, 0.08)

var shaft_pivot: Node3D = null

## Signed rotor position in half-steps (4096 half-steps = 2048 full steps = 360.0 deg).
var half_step_position: int = 0
## Continuous unwrapped shaft angle in degrees (positive = CW seen from above).
var total_angle_deg: float = 0.0
## Wrapped shaft angle in [0.0, 360.0) degrees.
var angle_deg: float = 0.0
## Signed smoothed RPM (+ = CW, - = CCW).
var smoothed_rpm: float = 0.0
var coil_states: Array[bool] = [false, false, false, false]
var max_coil_v: float = 0.0

var _is_live: bool = false
var _last_valid_phase: int = -1
var _last_step_time_sec: float = -1.0
var _sim_time_sec: float = 0.0
## Anti-double-count flag: true whenever the sub-frame MCU hook already advanced/updated
## this stepper during the current tick so the end-of-frame MNA pass validates power/currents
## only and never applies a second phase delta.
var _subframe_driven_tick: bool = false


func get_required_pins() -> PackedStringArray:
	return ["COIL1", "COIL2", "COIL3", "COIL4", "COM"]


func parse_simulation(sim_raw: Dictionary, sim_clean: Dictionary, errors: PackedStringArray) -> bool:
	var defaults: Dictionary = {
		"v_min_v": DEFAULT_V_MIN_V,
		"v_coil_on_v": DEFAULT_V_COIL_ON_V,
		"coil_ohm": DEFAULT_COIL_OHM,
		"nominal_v": DEFAULT_NOMINAL_V,
		"steps_per_rev": float(DEFAULT_STEPS_PER_REV),
		"half_steps_per_rev": float(DEFAULT_HALF_STEPS_PER_REV),
		"max_rpm": DEFAULT_MAX_RPM,
	}
	for key: String in defaults:
		var value: Variant = sim_raw.get(key, defaults[key])
		if not is_finite_number(value) or float(value) <= 0.0:
			errors.append(Loc.t("'simulation.%s' must be a number > 0.") % key)
			return false
		sim_clean[key] = float(value)
	return true


# ---------------------------------------------------------------------------
# 3D Procedural Model (Ø 28 x 19 mm Brushed Aluminum Can, 42 mm Side Mounting
# Ears with Ø 4.2 mm Holes @ 35 mm Pitch, Blue Rear Cable Shroud, Eccentric
# Ø 5 mm Double-Flat Shaft @ Exact 8.0 mm Offset + High-Contrast Pointer Arm)
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	shaft_pivot = Node3D.new()
	shaft_pivot.name = "StepperShaftPivot"
	shaft_pivot.position = Units.mm_v3(0.0, CAN_HEIGHT_MM, SHAFT_OFFSET_Z_MM)
	parent.add_child(shaft_pivot)
	PartMesh.add_piece(shaft_pivot, data, "StepperShaftAndPointer", _draw_shaft_and_pointer)
	_show_angle()


## All 5 male pins on the cable shroud terminal are built directly into the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	# Matte brushed aluminum can & ears (roughness >= 0.55, metallic <= 0.65, emission_enabled = false)
	var can_mat: Material = PartMaterials.make(CAN_COLOR, 0.62, 0.52)
	var ear_mat: Material = PartMaterials.make(CAN_COLOR, 0.64, 0.50)
	var shroud_mat: Material = PartMaterials.make(SHROUD_COLOR, 0.64, 0.0)
	var laser: Material = PartMaterials.laser()
	var white: Material = PartMaterials.silk()
	var tin: Material = PartMaterials.tin()

	# Main Ø 28.0 mm x 19.0 mm aluminum cylinder centered at (0, 0)
	body.cylinder(can_mat, CAN_RADIUS_MM, CAN_HEIGHT_MM, Vector3(0.0, CAN_HEIGHT_MM * 0.5, 0.0), 0.35, 36)
	# Subtle bottom crimp seam and top cap step
	body.cylinder(ear_mat, CAN_RADIUS_MM - 0.5, 0.5, Vector3(0.0, 0.25, 0.0), 0.0, 32)

	# Side mounting ears (42.0 mm total width, 7.0 mm deep, Ø 4.2 mm holes at 35.0 mm pitch)
	var ear_outline: PackedVector2Array = _build_stadium_outline(EAR_TOTAL_WIDTH_MM, EAR_DEPTH_MM)
	var ear_holes := PackedVector2Array([
		Vector2(-EAR_HOLE_PITCH_MM * 0.5, 0.0),
		Vector2(EAR_HOLE_PITCH_MM * 0.5, 0.0),
	])
	body.drilled_board(
		ear_mat, ear_mat, ear_outline, EAR_THICKNESS_MM, CAN_HEIGHT_MM - EAR_THICKNESS_MM, ear_holes, EAR_HOLE_RADIUS_MM
	)

	# Eccentric shaft boss at exact (0.0, 19.0, -8.0) mm
	body.cylinder(
		ear_mat, BOSS_RADIUS_MM, BOSS_HEIGHT_MM,
		Vector3(0.0, CAN_HEIGHT_MM + BOSS_HEIGHT_MM * 0.5, SHAFT_OFFSET_Z_MM), 0.2, 24
	)

	# Top degree tick marks around eccentric boss so single-degree rotation is crisp
	for deg: int in range(0, 360, 45):
		var rad: float = deg_to_rad(float(deg))
		var tick_r: float = BOSS_RADIUS_MM + 1.15
		var tx: float = sin(rad) * tick_r
		var tz: float = SHAFT_OFFSET_Z_MM - cos(rad) * tick_r
		if Vector2(tx, tz).length() <= CAN_RADIUS_MM - 1.2:
			silk.disc(laser, 0.42 if deg == 0 else 0.24, 0.0, Vector3(tx, CAN_HEIGHT_MM, tz), 10)

	# Blue plastic rear cable shroud on +Z side (strictly < 14.93 mm in Z so DuPont sleeves clear it)
	body.box(shroud_mat, Vector3(14.6, 15.0, 4.2), Vector3(0.0, 7.5, 12.4), 0.35)
	# Low terminal header ledge at y = 0..3.6 mm under the 5 vertical pins at z = 16.2 mm
	body.box(shroud_mat, Vector3(13.6, HEADER_TOP_MM, 3.2), Vector3(0.0, HEADER_TOP_MM * 0.5, 16.1), 0.18)

	# 5 color-coded wire-entry collars (blue, pink, yellow, orange, red) on the shroud face
	var wire_colors: Array[Color] = [
		Color(0.12, 0.36, 0.78),
		Color(0.78, 0.38, 0.52),
		Color(0.82, 0.68, 0.12),
		Color(0.84, 0.40, 0.08),
		Color(0.76, 0.14, 0.12),
	]
	for i: int in data.pins.size():
		var pin: Dictionary = data.pins[i]
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.pin(body, tin, pos_mm.x, pos_mm.z, HEADER_TOP_MM, pos_mm.y)
		body.box(
			PartMaterials.make(wire_colors[i], 0.72, 0.0),
			Vector3(1.1, 1.8, 0.7),
			Vector3(pos_mm.x, HEADER_TOP_MM + 0.9, 14.55), 0.08
		)

	# Crisp motor markings on top face & blue shroud
	silk.text(laser, "28BYJ-48", 1.85, Vector3(0.0, CAN_HEIGHT_MM, 5.2), 18.0)
	silk.text(laser, "5V DC", 1.35, Vector3(0.0, CAN_HEIGHT_MM, 8.6), 12.0)
	silk.text(white, "1  2  3  4  +", 0.92, Vector3(0.0, 15.0, 12.4), 12.0)


func _draw_shaft_and_pointer(piece: PartMesh) -> void:
	var shaft_mat: Material = PartMaterials.make(SHAFT_COLOR, 0.58, 0.58)
	var hub_mat: Material = PartMaterials.make(POINTER_HUB_COLOR, 0.64, 0.0)
	var arm_mat: Material = PartMaterials.make(POINTER_ARM_COLOR, 0.65, 0.0)
	var stripe_mat: Material = PartMaterials.silk()

	# Ø 5.0 mm double-flat shaft protruding 10.0 mm above top face (y = 0..10.0 relative to pivot)
	var shaft_outline: PackedVector2Array = _build_double_flat_outline(SHAFT_RADIUS_MM, SHAFT_FLAT_HALF_MM)
	piece.prism(shaft_mat, shaft_outline, SHAFT_LENGTH_MM, Vector3.ZERO, 0.15)

	# High-contrast snap-on indicator pointer arm / dial arrow mounted near top of shaft (y = 6.2..9.3)
	var hub_y: float = 6.2
	var hub_h: float = 3.1
	piece.cylinder(hub_mat, POINTER_HUB_RADIUS_MM, hub_h, Vector3(0.0, hub_y + hub_h * 0.5, 0.0), 0.25, 24)

	# Tapered arrow arm extending along -Z to radius POINTER_REACH_MM = 9.0 mm (fits inside dims.z/2 = 18.0 mm at all 360°)
	var arm_outline := PackedVector2Array([
		Vector2(-1.55, 0.0),
		Vector2(-1.15, -(POINTER_REACH_MM - 2.6)),
		Vector2(-2.15, -(POINTER_REACH_MM - 2.6)),
		Vector2(0.0, -POINTER_REACH_MM),
		Vector2(2.15, -(POINTER_REACH_MM - 2.6)),
		Vector2(1.15, -(POINTER_REACH_MM - 2.6)),
		Vector2(1.55, 0.0),
	])
	piece.prism(arm_mat, arm_outline, 1.9, Vector3(0.0, hub_y + 1.0, 0.0), 0.15)
	# Crisp white centerline indicator stripe along arrow top
	piece.box(stripe_mat, Vector3(0.55, 0.16, POINTER_REACH_MM - 1.6), Vector3(0.0, hub_y + 2.98, -(POINTER_REACH_MM - 1.0) * 0.5))


static func _build_stadium_outline(width_mm: float, depth_mm: float) -> PackedVector2Array:
	var r: float = depth_mm * 0.5
	var straight: float = maxf(width_mm * 0.5 - r, 0.1)
	var outline := PackedVector2Array()
	for pt: Vector2 in PartMesh.arc(r, -90.0, 90.0, 12):
		outline.append(Vector2(pt.x + straight, pt.y))
	for pt: Vector2 in PartMesh.arc(r, 90.0, 270.0, 12):
		outline.append(Vector2(pt.x - straight, pt.y))
	return outline


static func _build_double_flat_outline(radius_mm: float, flat_half_mm: float) -> PackedVector2Array:
	var angle_deg: float = rad_to_deg(asin(clampf(flat_half_mm / radius_mm, 0.0, 1.0)))
	var outline: PackedVector2Array = PartMesh.arc(radius_mm, -angle_deg, angle_deg, 10)
	outline.append_array(PartMesh.arc(radius_mm, 180.0 - angle_deg, 180.0 + angle_deg, 10))
	return outline


# ---------------------------------------------------------------------------
# State, 8-Phase Stepping Engine & Deterministic Headless Getters
# ---------------------------------------------------------------------------
func reset_visuals() -> void:
	_is_live = false
	half_step_position = 0
	total_angle_deg = 0.0
	angle_deg = 0.0
	smoothed_rpm = 0.0
	coil_states = [false, false, false, false]
	max_coil_v = 0.0
	_last_valid_phase = -1
	_last_step_time_sec = -1.0
	_sim_time_sec = 0.0
	_subframe_driven_tick = false
	_show_angle()


func get_coil_ohm() -> float:
	return data.get_sim_float("coil_ohm", DEFAULT_COIL_OHM)


func get_half_steps_per_rev() -> float:
	return data.get_sim_float("half_steps_per_rev", float(DEFAULT_HALF_STEPS_PER_REV))


func get_stepper_angle_deg() -> float:
	return angle_deg


func get_stepper_total_angle_deg() -> float:
	return total_angle_deg


## Signed rotor position in half-steps (4096 half-steps = 2048 full steps = 360.0 deg).
func get_stepper_step_count() -> int:
	return half_step_position


## Non-negative smoothed rotor speed in RPM (use get_stepper_direction() for CW/CCW sign).
func get_stepper_rpm() -> float:
	return absf(smoothed_rpm)


## +1 = CW (seen from above shaft), -1 = CCW, 0 = stopped.
func get_stepper_direction() -> int:
	if absf(smoothed_rpm) < 0.05:
		return 0
	return 1 if smoothed_rpm > 0.0 else -1


func get_stepper_coil_states() -> Array[bool]:
	return coil_states.duplicate()


func get_stepper_state() -> Dictionary:
	return {
		"angle_deg": angle_deg,
		"total_angle_deg": total_angle_deg,
		"half_step_position": half_step_position,
		"rpm": absf(smoothed_rpm),
		"signed_rpm": smoothed_rpm,
		"direction": get_stepper_direction(),
		"coils": coil_states.duplicate(),
		"max_coil_v": max_coil_v,
	}


## Deterministic sub-frame entry point invoked on MCU pin transitions when CircuitSimulator
## confirms driver_uln2003 + stepper_28byj48.COM are powered, wired, and not burned out.
## Marks _subframe_driven_tick = true so end-of-frame MNA evaluation NEVER double-counts.
func apply_subframe_coils(coils: Array[bool], time_sec: float) -> void:
	_is_live = true
	_sim_time_sec = maxf(_sim_time_sec, time_sec)
	_subframe_driven_tick = true
	_apply_coil_pattern(coils, _sim_time_sec)


func _apply_coil_pattern(coils: Array[bool], time_sec: float) -> void:
	coil_states = coils.duplicate()
	var mask: int = (
		(int(coils[0]) << 3)
		| (int(coils[1]) << 2)
		| (int(coils[2]) << 1)
		| int(coils[3])
	)
	if not PHASE_BY_MASK.has(mask):
		# Opposing (1010, 0101), all-OFF (0000), all-ON (1111), or 3-coil patterns hold position.
		return
	var new_phase: int = int(PHASE_BY_MASK[mask])
	if _last_valid_phase < 0:
		# First valid energization locks the rotor to the energized stator poles without phantom drift.
		_last_valid_phase = new_phase
		_last_step_time_sec = time_sec
		return
	var diff: int = posmod(new_phase - _last_valid_phase, 8)
	var d_phase: int = 0
	if diff == 1:
		d_phase = 1
	elif diff == 2:
		d_phase = 2
	elif diff == 6:
		d_phase = -2
	elif diff == 7:
		d_phase = -1
	else:
		# diff == 0 (unchanged) or diff in {3, 4, 5} (ambiguous 180 deg / jump): hold position.
		return
	_last_valid_phase = new_phase
	half_step_position += d_phase
	var deg_per_half_step: float = 360.0 / get_half_steps_per_rev()
	total_angle_deg = float(half_step_position) * deg_per_half_step
	angle_deg = fposmod(total_angle_deg, 360.0)
	if is_equal_approx(angle_deg, 360.0):
		angle_deg = 0.0
	var dt: float = time_sec - _last_step_time_sec
	if _last_step_time_sec >= 0.0 and dt > 0.00005 and dt < 2.0:
		var inst_rpm: float = (float(d_phase) / get_half_steps_per_rev()) / (dt / SEC_PER_MIN)
		if is_zero_approx(smoothed_rpm):
			smoothed_rpm = inst_rpm
		else:
			smoothed_rpm = lerpf(smoothed_rpm, inst_rpm, RPM_SMOOTH_ALPHA)
	_last_step_time_sec = time_sec
	_show_angle()


## Seen from above (+Y), clockwise rotation is negative Y rotation in Godot's right-handed frame.
func _show_angle() -> void:
	if is_instance_valid(shaft_pivot):
		shaft_pivot.rotation = Vector3(0.0, -deg_to_rad(total_angle_deg), 0.0)


func has_motion() -> bool:
	return true


func advance_motion(sec: float) -> bool:
	if sec <= 0.0:
		return false
	_sim_time_sec += sec
	if absf(smoothed_rpm) < 0.05:
		smoothed_rpm = 0.0
		return false
	var idle_sec: float = _sim_time_sec - _last_step_time_sec if _last_step_time_sec >= 0.0 else RPM_IDLE_ZERO_SEC
	if idle_sec >= RPM_IDLE_ZERO_SEC:
		smoothed_rpm = 0.0
		return true
	if idle_sec >= RPM_IDLE_DECAY_START_SEC:
		smoothed_rpm *= exp(-sec / 0.15)
		if absf(smoothed_rpm) < 0.05:
			smoothed_rpm = 0.0
		return true
	return false


func is_live_selectable() -> bool:
	return true


func get_readouts() -> Dictionary:
	if not _is_live:
		return {}
	var active_str := PackedStringArray()
	for i: int in 4:
		active_str.append("C%d:%s" % [i + 1, "1" if coil_states[i] else "0"])
	var dir_tag: String = ""
	var dir: int = get_stepper_direction()
	if dir > 0:
		dir_tag = " · " + tr("CW")
	elif dir < 0:
		dir_tag = " · " + tr("CCW")
	return {
		"StepperAngleLabel": "%.1f°" % angle_deg,
		"StepperStepsLabel": "%d" % half_step_position,
		"StepperRpmLabel": "%.1f RPM%s" % [absf(smoothed_rpm), dir_tag],
		"StepperCoilsLabel": " ".join(active_str),
	}


# ---------------------------------------------------------------------------
# Circuit Hooks (4x 50 ohm Unipolar Coils + MNA Validation / Stepping)
# ---------------------------------------------------------------------------
func get_resistor_sections() -> Array[Dictionary]:
	var ohm: float = get_coil_ohm()
	var sections: Array[Dictionary] = []
	for pid: String in COIL_PINS:
		sections.append({ "a": "COM", "b": pid, "ohm": ohm })
	return sections


func evaluate(solution: CircuitSolution) -> void:
	_is_live = true
	var com_state: Dictionary = solution.get_pin_state(component.instance_id, "COM")
	var v_on: float = data.get_sim_float("v_coil_on_v", DEFAULT_V_COIL_ON_V)
	var mna_coils: Array[bool] = [false, false, false, false]
	var worst_v: float = 0.0
	for i: int in 4:
		var v_diff: float = CircuitSolution.get_difference_v(
			com_state, solution.get_pin_state(component.instance_id, COIL_PINS[i])
		)
		if is_finite(v_diff):
			worst_v = maxf(worst_v, absf(v_diff))
			if v_diff >= v_on:
				mna_coils[i] = true
	max_coil_v = worst_v

	# STRICT ANTI-DOUBLE-COUNT: if the sub-frame MCU hook already advanced the rotor during
	# this tick, only validate MNA coil states/power/overvoltage and NEVER apply a second delta.
	if _subframe_driven_tick:
		_subframe_driven_tick = false
		coil_states = mna_coils
	else:
		_apply_coil_pattern(mna_coils, _sim_time_sec)

	var most_v: float = float(data.specs.get("vcc_max_v", INF))
	if max_coil_v > most_v + OVERVOLTAGE_TOLERANCE_V:
		solution.add_hint(
			CompatibilityChecker.OVERVOLTAGE, component, "COM", max_coil_v,
			tr("%s needs %s (getting %.1fV): too much, it would be damaged") % [
				data.get_localized_name(), data.get_supply_range_text(), max_coil_v,
			]
		)
	solution.report(STATE, component, get_stepper_state())


func cut_power(solution: CircuitSolution) -> void:
	_is_live = true
	_subframe_driven_tick = false
	coil_states = [false, false, false, false]
	max_coil_v = 0.0
	smoothed_rpm = 0.0
	solution.report(STATE, component, get_stepper_state())
