class_name ServoBehavior
extends ComponentBehavior
## A hobby servo (SG90) that follows the servo pulses on its PWM pin.

const STATE: StringName = &"servo"

## SG90 case, measured up from the bench. The horn sits on top and reaches up to dimensions_mm.y.
const BODY_LENGTH_MM: float = 22.8
const BODY_HEIGHT_MM: float = 22.2
## A little less than the ears, which gives the printing on its sides room.
const BODY_DEPTH_MM: float = 11.6
const TAB_BOTTOM_MM: float = 15.9
const TAB_HEIGHT_MM: float = 2.5
const TAB_HOLE_X_MM: float = 13.9
const TAB_HOLE_RADIUS_MM: float = 1.1
const TAB_SLOT_MM: float = 1.2
## The case is screwed together from three pieces: heights of the two seams.
const SEAMS_MM: Array[float] = [4.6, 19.1]
const SEAM_GAP_MM: float = 0.25
const CASE_ALPHA: float = 0.8
## 3-pin header on the left tab, out of reach of the horn.
const HEADER_HEIGHT_MM: float = 2.5
const BOSS_HEIGHT_MM: float = 4.4
const SHAFT_X_MM: float = 5.5
const SHAFT_RADIUS_MM: float = 2.4
const HORN_HUB_RADIUS_MM: float = 3.4
const HORN_HUB_HEIGHT_MM: float = 3.2
const HORN_ARM_LENGTH_MM: float = 15.0
const HORN_ARM_WIDTH_MM: float = 4.0
const HORN_ARM_HEIGHT_MM: float = 1.4
const HORN_SCREW_HEIGHT_MM: float = 0.4

## Where the horn points. Runtime state: never saved, and back at the default angle after Stop.
var angle_deg: float = ComponentData.SERVO_DEFAULT_ANGLE_DEG
var is_powered: bool = false
var vcc_v: float = 0.0
var horn_pivot: Node3D = null


func get_required_pins() -> PackedStringArray:
	return ["VCC", "GND", "PWM"]


## Checks the resting angle.
func parse_simulation(
	sim_raw: Dictionary, sim_clean: Dictionary, errors: PackedStringArray
) -> bool:
	var angle: Variant = sim_raw.get("default_angle_deg", ComponentData.SERVO_DEFAULT_ANGLE_DEG)
	if (
		not is_finite_number(angle)
		or float(angle) < ComponentData.SERVO_MIN_ANGLE_DEG
		or float(angle) > ComponentData.SERVO_MAX_ANGLE_DEG
	):
		errors.append("'simulation.default_angle_deg' must be a number from %d to %d." % [
			ComponentData.SERVO_MIN_ANGLE_DEG, ComponentData.SERVO_MAX_ANGLE_DEG
		])
		return false
	sim_clean["default_angle_deg"] = float(angle)
	sim_clean["min_v"] = sim_clean.get("min_v", ComponentData.SERVO_MIN_V)
	return true


func has_top_label() -> bool:
	return false


## Clear blue case around the motor and the gears, and a one-armed horn on a pivot at the output shaft. The
## arm turns above everything else on the part, so no angle can reach the case or the mat.
func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	PartMesh.add_piece(parent, data, "ServoCase", _draw_case)

	# Everything below turns about the shaft. At 90 degrees the arm points to the rear.
	horn_pivot = Node3D.new()
	horn_pivot.name = "ServoHornPivot"
	horn_pivot.position = Units.mm_v3(SHAFT_X_MM, data.dimensions_mm.y - HORN_SCREW_HEIGHT_MM, 0.0)
	parent.add_child(horn_pivot)
	PartMesh.add_piece(horn_pivot, data, "ServoHorn", _draw_horn)
	var tip := Marker3D.new()
	tip.name = "ServoHornTip"
	tip.position = Units.mm_v3(0.0, -HORN_ARM_HEIGHT_MM * 0.5, HORN_ARM_WIDTH_MM * 0.5 - HORN_ARM_LENGTH_MM)
	horn_pivot.add_child(tip)


func build_pin_visuals(parent: Node3D) -> void:
	PartMesh.add_piece(parent, data, "PinMarkers", _draw_pins)


func _draw_pins(pins: PartMesh) -> void:
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.pin(
			pins, PartMaterials.gold(), pos_mm.x, pos_mm.z, TAB_BOTTOM_MM + TAB_HEIGHT_MM, pos_mm.y + 0.4
		)


## What is inside of the case and what is printed or mounted on it.
func _draw(body: PartMesh, silk: PartMesh) -> void:
	var steel: Material = PartMaterials.steel()
	var gear: Material = PartMaterials.white_plastic()
	var dark: Material = PartMaterials.black_plastic()
	var ink: Material = PartMaterials.silk()
	# Controller board, motor, feedback potentiometer and gears
	body.box(PartMaterials.solder_mask(Color(0.02, 0.16, 0.07), 0.6), Vector3(20.0, 1.0, 9.0), Vector3(0.0, 2.6, 0.0))
	BoardDetails.chip(body, Vector3(5.0, 1.0, 3.6), 5.0, 0.0, 3.1, 4)
	body.rounded(steel, Vector2(10.0, 9.0), 3.0, 13.4, Vector3(-5.2, 4.9, 0.0), 0.4)
	body.cylinder(dark, 4.2, 9.0, Vector3(SHAFT_X_MM, 10.0, 0.0))
	body.cylinder(steel, 1.2, 8.0, Vector3(SHAFT_X_MM, 18.0, 0.0))
	body.cylinder(steel, 0.6, 5.0, Vector3(-5.2, 20.0, 0.0), 0.0, 12)
	body.prism(gear, PartMesh.ribbed(1.7, 1.2, 10), 1.8, Vector3(-5.2, 19.6, 0.0))
	body.prism(gear, PartMesh.ribbed(4.6, 4.0, 26), 1.2, Vector3(SHAFT_X_MM, 20.0, 0.0))
	body.prism(gear, PartMesh.ribbed(4.4, 3.8, 26), 1.2, Vector3(SHAFT_X_MM, 23.6, 0.0))
	body.prism(gear, PartMesh.circle(3.6, Vector2.ZERO, 24), 1.2, Vector3(-1.6, 20.0, 0.0))

	# A dark rib closes each seam from the inside
	for seam: float in SEAMS_MM:
		body.rounded(
			PartMaterials.make(Color(0.008, 0.035, 0.11), 0.7), Vector2(BODY_LENGTH_MM - 0.4, BODY_DEPTH_MM - 0.4), 0.8,
			SEAM_GAP_MM + 0.4, Vector3(0.0, seam - 0.2, 0.0), 0.0, 0.7
		)
	# The four case screws are at the corners below
	for x: float in [-9.8, 9.8]:
		for z: float in [-4.3, 4.3]:
			body.cylinder(steel, 0.7, 14.0, Vector3(x, 8.0, z), 0.0, 10)

	body.at = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-TAB_HOLE_X_MM, TAB_BOTTOM_MM + TAB_HEIGHT_MM, 0.0))
	BoardDetails.header_strip(body, -BoardDetails.PITCH_MM, data.pins.size(), 0.0, 0.0, HEADER_HEIGHT_MM)
	body.at = Transform3D.IDENTITY
	for pin: Dictionary in data.pins:
		silk.text(ink, pin["id"], 1.2, Vector3(-9.2, BODY_HEIGHT_MM, (pin["pos_mm"] as Vector3).z))
	var front: float = BODY_DEPTH_MM * 0.5
	silk.text(ink, "SG90", 3.6, Vector3(0.0, 12.3, front), INF, true)
	silk.text(ink, "MICRO SERVO 9g", 1.5, Vector3(0.0, 8.2, front), INF, true)

	# The collar around the shaft
	body.ring(
		PartMaterials.make(data.blockout_color, 0.6), SHAFT_RADIUS_MM + 0.7, SHAFT_RADIUS_MM + 0.1, 0.25,
		Vector3(SHAFT_X_MM, BODY_HEIGHT_MM + BOSS_HEIGHT_MM, 0.0), 32
	)


## The outside of the case. The gear boss is one outline: the large gear below the shaft, the small one
## beside it.
func _draw_case(shell: PartMesh) -> void:
	var blue: Material = PartMaterials.translucent(Color(data.blockout_color.darkened(0.2), CASE_ALPHA), 0.5)
	var outline := Vector2(BODY_LENGTH_MM, BODY_DEPTH_MM)
	var from: float = 0.0
	for to: float in [SEAMS_MM[0], SEAMS_MM[1], BODY_HEIGHT_MM]:
		shell.rounded(blue, outline, 0.9, to - from, Vector3(0.0, from, 0.0), 0.12)
		from = to + SEAM_GAP_MM
	for side: float in [-1.0, 1.0]:
		shell.prism(blue, _get_ear_outline(side), TAB_HEIGHT_MM, Vector3(0.0, TAB_BOTTOM_MM, 0.0), 0.2)
	var large: PackedVector2Array = PartMesh.circle(BODY_DEPTH_MM * 0.5, Vector2(SHAFT_X_MM, 0.0), 48)
	var small: PackedVector2Array = PartMesh.circle(2.6, Vector2(SHAFT_X_MM - BODY_DEPTH_MM * 0.5, 0.0), 32)
	shell.prism(
		blue, Geometry2D.merge_polygons(large, small)[0], BOSS_HEIGHT_MM, Vector3(0.0, BODY_HEIGHT_MM, 0.0), 0.35
	)


## An ear with a screw hole that is open toward its outer edge.
func _get_ear_outline(side: float) -> PackedVector2Array:
	var inner: float = BODY_LENGTH_MM * 0.5
	var outer: float = data.dimensions_mm.x * 0.5
	var half: float = data.dimensions_mm.z * 0.5
	var slot: float = TAB_SLOT_MM * 0.5
	var slot_deg: float = rad_to_deg(asin(slot / TAB_HOLE_RADIUS_MM))
	var points := PackedVector2Array([Vector2(inner, -half), Vector2(outer, -half), Vector2(outer, -slot)])
	points.append_array(PartMesh.arc(
		TAB_HOLE_RADIUS_MM, -slot_deg, slot_deg - 360.0, 20, Vector2(TAB_HOLE_X_MM, 0.0)
	))
	points.append_array([Vector2(outer, slot), Vector2(outer, half), Vector2(inner, half)])
	for i: int in points.size():
		points[i].x *= side
	return points


## Splined shaft, hub and an arm that gets narrower toward its round tip, downward from the pivot. The
## screw on top is the highest point of the part.
func _draw_horn(horn: PartMesh) -> void:
	const HOLES: int = 4
	const HOLE_STEP_MM: float = 2.3
	var white: Material = PartMaterials.white_plastic()
	var dark: Material = PartMaterials.make(Color(0.05, 0.05, 0.055), 0.9)
	var steel: Material = PartMaterials.chrome()
	var boss_top: float = BODY_HEIGHT_MM + BOSS_HEIGHT_MM - (data.dimensions_mm.y - HORN_SCREW_HEIGHT_MM)
	var tip_radius: float = HORN_ARM_WIDTH_MM * 0.5
	var tip_z: float = tip_radius - HORN_ARM_LENGTH_MM
	horn.prism(
		white, PartMesh.ribbed(SHAFT_RADIUS_MM, SHAFT_RADIUS_MM - 0.22, 21),
		-HORN_HUB_HEIGHT_MM - boss_top + 0.1, Vector3(0.0, boss_top + 0.05, 0.0)
	)
	horn.prism(
		white, PartMesh.ribbed(HORN_HUB_RADIUS_MM, HORN_HUB_RADIUS_MM - 0.18, 24), HORN_HUB_HEIGHT_MM - HORN_ARM_HEIGHT_MM,
		Vector3(0.0, -HORN_HUB_HEIGHT_MM, 0.0)
	)
	# The arm runs along the tangents of its two round ends
	var root_radius: float = HORN_HUB_RADIUS_MM + 0.1
	var lean_deg: float = rad_to_deg(asin((root_radius - tip_radius) / -tip_z))
	var outline: PackedVector2Array = PartMesh.arc(root_radius, -lean_deg, 180.0 + lean_deg, 28)
	outline.append_array(PartMesh.arc(tip_radius, 180.0 + lean_deg, 360.0 - lean_deg, 18, Vector2(0.0, tip_z)))
	horn.prism(white, outline, HORN_ARM_HEIGHT_MM, Vector3(0.0, -HORN_ARM_HEIGHT_MM, 0.0), 0.15)
	for i: int in HOLES:
		horn.disc(dark, 0.5, 0.0, Vector3(0.0, 0.0, tip_z + HOLE_STEP_MM * i), 16)
	horn.disc(dark, 1.75, 0.0, Vector3.ZERO, 24)
	var head: float = HORN_SCREW_HEIGHT_MM - PartMesh.MARK_OFFSET_MM
	horn.cylinder(steel, 1.45, head, Vector3(0.0, head * 0.5, 0.0), 0.12, 24)
	for size_mm: Vector2 in [Vector2(1.7, 0.32), Vector2(0.32, 1.7)]:
		horn.mark(dark, size_mm, Vector3(0.0, head, 0.0))


func get_default_angle_deg() -> float:
	return data.get_sim_float("default_angle_deg", ComponentData.SERVO_DEFAULT_ANGLE_DEG)


## Turns the horn, limited to 0-180 degrees.
func set_angle_deg(degrees: float) -> void:
	if not is_finite(degrees):
		return
	angle_deg = clampf(
		degrees, ComponentData.SERVO_MIN_ANGLE_DEG, ComponentData.SERVO_MAX_ANGLE_DEG
	)
	if horn_pivot != null:
		# The arm is modeled at 90 degrees, pointing to the rear (-Z). Larger angles turn it
		# counter-clockwise seen from above: 0 = right (+X), 180 = left (-X).
		horn_pivot.rotation = Vector3(
			0.0, deg_to_rad(angle_deg - ComponentData.SERVO_DEFAULT_ANGLE_DEG), 0.0
		)


## Supply as the simulation sees it. The horn stays where it is when power is lost.
func set_power(powered: bool, supply_v: float = 0.0) -> void:
	is_powered = powered
	vcc_v = supply_v if powered else 0.0


func reset_visuals() -> void:
	set_power(false)
	set_angle_deg(get_default_angle_deg())


func is_live_selectable() -> bool:
	return true


func get_readouts() -> Dictionary:
	return {
		"ServoAngleLabel": "%d°" % roundi(angle_deg),
		"ServoPowerLabel": tr("Powered (%.1f V)") % vcc_v if is_powered else tr("Not powered"),
	}


## Node of the PWM pin.
func link(topology: CircuitTopology) -> Variant:
	return topology.find_pin(component.instance_id, "PWM")


## A servo draws no current in this model. Without power or without servo pulses the horn stays where
## it is.
func evaluate(solution: CircuitSolution) -> void:
	var powered: bool = solution.is_module_powered(component)
	var root: String = solution.topology.links[component.instance_id]
	var driven: bool = powered and solution.servo_angles_deg.has(root)
	if driven:
		set_angle_deg(solution.servo_angles_deg[root])
	_report(solution, powered, solution.get_pin_voltage(component, "VCC"), driven)


func cut_power(solution: CircuitSolution) -> void:
	_report(solution, false, 0.0, false)


func _report(solution: CircuitSolution, powered: bool, supply_v: float, driven: bool) -> void:
	set_power(powered, supply_v)
	solution.report(STATE, component, {
		"powered": powered, "vcc_v": supply_v, "driven": driven, "angle_deg": angle_deg,
	})
