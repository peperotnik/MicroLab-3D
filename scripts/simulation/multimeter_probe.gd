class_name MultimeterProbe
extends Node3D
## One procedural 3D test probe: metal needle, handle and flexible lead.
## The probe origin is the needle tip. All dimensions are in mm and converted via Units.
## Probes are visual only and never have physics colliders, so they cannot block pin picking.

const NEEDLE_LENGTH_MM: float = 14.0
const NEEDLE_TIP_RADIUS_MM: float = 0.08
const NEEDLE_BASE_RADIUS_MM: float = 0.65
const GUARD_LENGTH_MM: float = 2.0
const GUARD_RADIUS_MM: float = 4.2
const HANDLE_LENGTH_MM: float = 46.0
const HANDLE_FRONT_RADIUS_MM: float = 2.1
const HANDLE_BACK_RADIUS_MM: float = 3.0
const RELIEF_LENGTH_MM: float = 8.0
const RELIEF_RADIUS_MM: float = 1.7

const LEAN_SIDE_DEG: float = 16.0
const LEAN_OUT_DEG: float = 26.0

const CABLE_RADIUS_MM: float = 1.1
const CABLE_SAMPLE_MM: float = 4.0
const CABLE_EXIT_MM: float = 45.0
const CABLE_SETTLE_MM: float = 90.0
const CABLE_SPREAD_MM: float = 30.0
const CABLE_OVERHANG_MM: float = 25.0

var _side: float = 1.0
var _axis: Vector3 = Vector3.UP
var _body: Node3D
var _cable: MeshInstance3D
var _tip_mm: Vector3 = Vector3.INF


## `side` is +1 to lean toward +X and -1 to lean toward -X, so two probes never overlap.
static func create(probe_name: String, color: Color, side: float) -> MultimeterProbe:
	var probe := MultimeterProbe.new()
	probe.name = probe_name
	probe._side = signf(side)
	probe._build(color)
	probe.visible = false
	return probe


func _build(color: Color) -> void:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.82, 0.84, 0.87)
	metal.metallic = 0.85
	metal.roughness = 0.28
	var plastic := StandardMaterial3D.new()
	plastic.albedo_color = color
	plastic.roughness = 0.5

	_body = Node3D.new()
	_body.name = "ProbeBody"
	add_child(_body)

	var y_mm: float = 0.0
	for part: Array in [
		["Needle", NEEDLE_LENGTH_MM, NEEDLE_TIP_RADIUS_MM, NEEDLE_BASE_RADIUS_MM, metal],
		["Guard", GUARD_LENGTH_MM, GUARD_RADIUS_MM, GUARD_RADIUS_MM, plastic],
		["Handle", HANDLE_LENGTH_MM, HANDLE_FRONT_RADIUS_MM, HANDLE_BACK_RADIUS_MM, plastic],
		["Relief", RELIEF_LENGTH_MM, RELIEF_RADIUS_MM, CABLE_RADIUS_MM, plastic],
	]:
		var length_mm: float = part[1]
		var mesh := CylinderMesh.new()
		mesh.height = Units.mm(length_mm)
		mesh.bottom_radius = Units.mm(part[2])
		mesh.top_radius = Units.mm(part[3])
		mesh.radial_segments = 24
		mesh.rings = 1
		mesh.material = part[4]
		var inst := MeshInstance3D.new()
		inst.name = part[0]
		inst.mesh = mesh
		inst.position = Units.mm_v3(0.0, y_mm + length_mm * 0.5, 0.0)
		_body.add_child(inst)
		y_mm += length_mm

	_cable = MeshInstance3D.new()
	_cable.name = "Cable"
	_cable.material_override = plastic
	add_child(_cable)


## Unit vector from the needle tip toward the handle.
func get_axis() -> Vector3:
	return _axis


func get_tip_position_mm() -> Vector3:
	return _tip_mm


## Puts the needle tip exactly on a world point in mm and re-routes the lead. The probe leans along
## `outward` (from the component's center to the pin) so the needle does not pass through the part.
func set_tip_position_mm(tip_mm: Vector3, outward: Vector3 = Vector3.ZERO) -> void:
	var lean: Vector3 = Vector3(outward.x, 0.0, outward.z).normalized()
	var axis: Vector3 = (
		Vector3.UP
		+ lean * tan(deg_to_rad(LEAN_OUT_DEG))
		+ Vector3.RIGHT * tan(deg_to_rad(LEAN_SIDE_DEG)) * _side
	).normalized()
	if tip_mm.is_equal_approx(_tip_mm) and axis.is_equal_approx(_axis):
		return
	_tip_mm = tip_mm
	_axis = axis
	_body.basis = Basis(Quaternion(Vector3.UP, axis))
	position = Units.mm_vec(tip_mm)
	_cable.mesh = WireInstance.build_tube_mesh(_compute_cable_path_mm(), CABLE_RADIUS_MM)


## Lead path relative to the tip, in mm: out of the handle, along the bench, over its rear edge.
func _compute_cable_path_mm() -> PackedVector3Array:
	var start: Vector3 = _axis * (
		NEEDLE_LENGTH_MM + GUARD_LENGTH_MM + HANDLE_LENGTH_MM + RELIEF_LENGTH_MM
	)
	var rear_z_mm: float = -WorkbenchBuilder.BENCH_DEPTH_MM * 0.5
	var rest := Vector3(
		_tip_mm.x + (absf(start.x) + CABLE_SPREAD_MM) * _side,
		WorkbenchBuilder.ESD_MAT_TOP_Y_MM + CABLE_RADIUS_MM,
		rear_z_mm
	) - _tip_mm
	var settle_mm: float = clampf((start.z - rest.z) * 0.5, 0.0, CABLE_SETTLE_MM)
	var curve := Curve3D.new()
	curve.add_point(start, Vector3.ZERO, _axis * CABLE_EXIT_MM)
	curve.add_point(
		rest, Vector3(0.0, 0.0, settle_mm), Vector3(0.0, 0.0, -CABLE_OVERHANG_MM * 0.5)
	)
	curve.add_point(
		rest + Vector3(0.0, -CABLE_OVERHANG_MM, -CABLE_OVERHANG_MM * 0.5),
		Vector3(0.0, CABLE_OVERHANG_MM * 0.5, 0.0)
	)
	return curve.tessellate_even_length(5, CABLE_SAMPLE_MM)
