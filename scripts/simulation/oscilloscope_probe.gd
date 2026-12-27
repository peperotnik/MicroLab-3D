class_name OscilloscopeProbe
extends Node3D
## Procedural 3D clip of the oscilloscope: matte metal hook, dark grip with a sleeve in the color of its channel, and the first
## piece of the lead. It is much shorter than a MultimeterProbe and leans further to the side, so both fit on one pin.
## The origin is the tip. All dimensions are in mm and converted via Units. It has no colliders, so pins under it stay clickable.

const TIP_LENGTH_MM: float = 5.0
const TIP_END_RADIUS_MM: float = 0.16
const TIP_BASE_RADIUS_MM: float = 0.55
const NOSE_LENGTH_MM: float = 4.0
const NOSE_RADIUS_MM: float = 1.0
const SLEEVE_LENGTH_MM: float = 8.0
const GRIP_RADIUS_MM: float = 2.3
const RIM_LENGTH_MM: float = 1.2
const RIM_RADIUS_MM: float = 3.2
const GRIP_LENGTH_MM: float = 9.0
const RELIEF_LENGTH_MM: float = 4.0
const RELIEF_RADIUS_MM: float = 1.4
const RADIAL_SEGMENTS: int = 24

const LEAN_SIDE_DEG: float = 34.0
const LEAN_OUT_DEG: float = 24.0

const LEAD_RADIUS_MM: float = 0.8
const LEAD_SAMPLE_MM: float = 2.0
## How far the lead goes on along the grip, then outward and down. It ends in the air, like a cut drawing.
const LEAD_EXIT_MM: float = 14.0
const LEAD_REACH_MM: float = 20.0
const LEAD_DROP_MM: float = 9.0

const METAL_COLOR := Color(0.55, 0.56, 0.58)
const METAL_METALLIC: float = 0.6
const METAL_ROUGHNESS: float = 0.62
const PLASTIC_ROUGHNESS: float = 0.8
const GRIP_COLOR := Color(0.11, 0.11, 0.12)

var _side: float = 0.0
var _axis: Vector3 = Vector3.UP
var _body: Node3D
var _lead: MeshInstance3D
var _tip_mm: Vector3 = Vector3.INF


## `side` is how far it leans to +X (1) or -X (-1).
static func create(probe_name: String, color: Color, side: float) -> OscilloscopeProbe:
	var probe := OscilloscopeProbe.new()
	probe.name = probe_name
	probe._side = side
	probe._build(color)
	probe.visible = false
	return probe


func _build(color: Color) -> void:
	var metal: StandardMaterial3D = _make_material(METAL_COLOR, METAL_ROUGHNESS)
	metal.metallic = METAL_METALLIC
	var sleeve: StandardMaterial3D = _make_material(color, PLASTIC_ROUGHNESS)
	var grip: StandardMaterial3D = _make_material(GRIP_COLOR, PLASTIC_ROUGHNESS)

	_body = Node3D.new()
	_body.name = "ProbeBody"
	add_child(_body)
	var y_mm: float = 0.0
	# Name, length, radius at its lower and upper end, material
	for part: Array in [
		["Tip", TIP_LENGTH_MM, TIP_END_RADIUS_MM, TIP_BASE_RADIUS_MM, metal],
		["Nose", NOSE_LENGTH_MM, NOSE_RADIUS_MM, GRIP_RADIUS_MM, sleeve],
		["Sleeve", SLEEVE_LENGTH_MM, GRIP_RADIUS_MM, GRIP_RADIUS_MM, sleeve],
		["Rim", RIM_LENGTH_MM, RIM_RADIUS_MM, RIM_RADIUS_MM, sleeve],
		["Grip", GRIP_LENGTH_MM, GRIP_RADIUS_MM, GRIP_RADIUS_MM, grip],
		["Relief", RELIEF_LENGTH_MM, RELIEF_RADIUS_MM, LEAD_RADIUS_MM, grip],
	]:
		var length_mm: float = part[1]
		var mesh := CylinderMesh.new()
		mesh.height = Units.mm(length_mm)
		mesh.bottom_radius = Units.mm(part[2])
		mesh.top_radius = Units.mm(part[3])
		mesh.radial_segments = RADIAL_SEGMENTS
		mesh.rings = 1
		mesh.material = part[4]
		var inst := MeshInstance3D.new()
		inst.name = part[0]
		inst.mesh = mesh
		inst.position = Units.mm_v3(0.0, y_mm + length_mm * 0.5, 0.0)
		_body.add_child(inst)
		y_mm += length_mm

	_lead = MeshInstance3D.new()
	_lead.name = "Lead"
	_lead.material_override = grip
	add_child(_lead)


static func _make_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.emission_enabled = false
	return material


static func get_body_length_mm() -> float:
	return TIP_LENGTH_MM + NOSE_LENGTH_MM + SLEEVE_LENGTH_MM + RIM_LENGTH_MM + GRIP_LENGTH_MM + RELIEF_LENGTH_MM


## Unit vector from the tip toward the grip.
func get_axis() -> Vector3:
	return _axis


func get_tip_position_mm() -> Vector3:
	return _tip_mm


## Puts the tip exactly on a world point in mm. The clip leans along `outward` (from the middle of the component to the pin), so that
## it does not pass through the part.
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
	_lead.mesh = WireInstance.build_tube_mesh(_compute_lead_path_mm(), LEAD_RADIUS_MM)


## Relative to the tip, in mm: out of the grip, then bending down under its own weight.
func _compute_lead_path_mm() -> PackedVector3Array:
	var start: Vector3 = _axis * get_body_length_mm()
	var away: Vector3 = Vector3(_axis.x, 0.0, _axis.z).normalized()
	var curve := Curve3D.new()
	curve.add_point(start, Vector3.ZERO, _axis * LEAD_EXIT_MM)
	curve.add_point(
		start + away * LEAD_REACH_MM + Vector3.DOWN * LEAD_DROP_MM, Vector3.UP * LEAD_EXIT_MM * 0.8, Vector3.ZERO
	)
	return curve.tessellate_even_length(5, LEAD_SAMPLE_MM)
