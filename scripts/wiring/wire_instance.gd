class_name WireInstance
extends Node3D
## Runtime 3D jumper wire: an arched Bezier (Curve3D) extruded into a tubular ArrayMesh,
## with a trimesh StaticBody3D on WIRE_COLLISION_LAYER (4) for picking.
## The wire follows its two pins live when components are moved or rotated.
## Each end carries a DuPont connector sleeve, which is visual only and never changes color.

const ARCH_MIN_MM: float = 6.0
const ARCH_MAX_MM: float = 45.0
const ARCH_RATIO: float = 0.3
const SEGMENT_LENGTH_MM: float = 1.5
const TUBE_SIDES: int = 8
const PICK_RADIUS_MM: float = 1.5
const SELECT_EMISSION_ENERGY: float = 0.9
const SHORT_CIRCUIT_COLOR: Color = Color(1.0, 0.08, 0.08)
const SHORT_CIRCUIT_EMISSION_COLOR: Color = Color(1.0, 0.12, 0.10)
const SHORT_CIRCUIT_EMISSION_ENERGY: float = 3.2
const ENDPOINT_EPSILON_MM: float = 0.001

## DuPont housing: 2.0 mm wide, so neighbors on a 2.54 mm pitch keep a gap of 0.54 mm.
const SLEEVE_SIZE_MM := Vector3(2.0, 7.0, 2.0)
## Free space between the pin tip and the housing, where the metal crimp collar shows.
const SLEEVE_OFFSET_MM: float = 0.5
const COLLAR_SIZE_MM := Vector3(1.5, 0.4, 1.5)
## The wire runs straight up inside the housing before it starts to arch.
const LEAD_MM: float = SLEEVE_OFFSET_MM + SLEEVE_SIZE_MM.y

## One mesh for all sleeves, so many wires stay cheap to draw.
static var _sleeve_mesh: ArrayMesh

var wire_data: WireData
var component_a: ComponentInstance
var component_b: ComponentInstance
var is_selected: bool = false
var is_short_circuit: bool = false

var _mesh_instance: MeshInstance3D
var _material: StandardMaterial3D
var _body: StaticBody3D
var _collision_shape: CollisionShape3D
var _path_mm: PackedVector3Array = PackedVector3Array()
var _end_a_mm: Vector3 = Vector3.INF
var _end_b_mm: Vector3 = Vector3.INF
var _yaw_a_deg: float = 0.0
var _yaw_b_deg: float = 0.0
var _sleeve_a: MeshInstance3D
var _sleeve_b: MeshInstance3D


## Arch height in mm for a wire spanning distance_mm.
static func compute_arch_height_mm(distance_mm: float) -> float:
	return clampf(distance_mm * ARCH_RATIO, ARCH_MIN_MM, ARCH_MAX_MM)


## Straight leads out of both pins joined by an upward-arched cubic Bezier (all values in mm).
static func compute_path_mm(a_mm: Vector3, b_mm: Vector3) -> PackedVector3Array:
	var arch_mm: float = compute_arch_height_mm(a_mm.distance_to(b_mm))
	var lead := Vector3(0.0, LEAD_MM, 0.0)
	var curve := Curve3D.new()
	curve.add_point(a_mm + lead, Vector3.ZERO, Vector3(0.0, arch_mm, 0.0))
	curve.add_point(b_mm + lead, Vector3(0.0, arch_mm, 0.0), Vector3.ZERO)
	var pts := PackedVector3Array([a_mm])
	pts.append_array(curve.tessellate_even_length(5, SEGMENT_LENGTH_MM))
	pts.append(b_mm)
	return pts


static func compute_length_mm(path_mm: PackedVector3Array) -> float:
	var total: float = 0.0
	for i: int in range(1, path_mm.size()):
		total += path_mm[i - 1].distance_to(path_mm[i])
	return total


## Pin keys of the ends that make electrical contact. An end in an unsoldered perfboard pad is open,
## so only a wire with two keys conducts.
func get_contact_keys() -> PackedStringArray:
	var keys := PackedStringArray()
	if component_a.has_pin_contact(wire_data.pin_a_id):
		keys.append(CircuitGraph.make_pin_key(wire_data.component_a_id, wire_data.pin_a_id))
	if component_b.has_pin_contact(wire_data.pin_b_id):
		keys.append(CircuitGraph.make_pin_key(wire_data.component_b_id, wire_data.pin_b_id))
	return keys


## Extrudes a circular cross-section along path_mm (parallel-transport frames).
## Input path and radius are in mm; the resulting mesh is in Godot units.
static func build_tube_mesh(
	path_mm: PackedVector3Array, radius_mm: float, sides: int = TUBE_SIDES
) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var count: int = path_mm.size()
	if count < 2 or sides < 3:
		return mesh

	var radius: float = Units.mm(radius_mm)
	var pts := PackedVector3Array()
	for p: Vector3 in path_mm:
		pts.append(Units.mm_vec(p))

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var prev_n: Vector3 = Vector3.ZERO

	for i: int in count:
		var t: Vector3
		if i == 0:
			t = pts[1] - pts[0]
		elif i == count - 1:
			t = pts[count - 1] - pts[count - 2]
		else:
			t = pts[i + 1] - pts[i - 1]
		t = t.normalized() if t.length_squared() > 0.0000001 else Vector3.UP

		var n: Vector3
		if i == 0:
			var helper: Vector3 = Vector3.RIGHT if absf(t.dot(Vector3.UP)) > 0.9 else Vector3.UP
			n = t.cross(helper).normalized()
		else:
			n = prev_n - t * prev_n.dot(t)
			if n.length_squared() < 0.0000001:
				n = t.cross(Vector3.RIGHT if absf(t.dot(Vector3.RIGHT)) < 0.9 else Vector3.UP)
			n = n.normalized()
		prev_n = n
		var b: Vector3 = t.cross(n)

		for j: int in sides:
			var ang: float = TAU * float(j) / float(sides)
			var dir: Vector3 = n * cos(ang) + b * sin(ang)
			verts.append(pts[i] + dir * radius)
			normals.append(dir)

	for i: int in count - 1:
		for j: int in sides:
			var j2: int = (j + 1) % sides
			var a: int = i * sides + j
			var b2: int = i * sides + j2
			var c: int = (i + 1) * sides + j
			var d: int = (i + 1) * sides + j2
			indices.append_array(PackedInt32Array([a, c, b2, b2, c, d]))

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Housing and crimp collar as one mesh. Its origin is the pin tip and it extends along +Y.
static func get_sleeve_mesh() -> ArrayMesh:
	if _sleeve_mesh != null:
		return _sleeve_mesh
	var plastic := StandardMaterial3D.new()
	plastic.albedo_color = Color(0.022, 0.022, 0.025)
	plastic.roughness = 0.85
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.72, 0.70, 0.66)
	metal.metallic = 0.8
	metal.roughness = 0.4

	_sleeve_mesh = ArrayMesh.new()
	for part: Array in [
		[SLEEVE_SIZE_MM, SLEEVE_OFFSET_MM + SLEEVE_SIZE_MM.y * 0.5, plastic],
		[COLLAR_SIZE_MM, SLEEVE_OFFSET_MM - COLLAR_SIZE_MM.y * 0.5, metal],
	]:
		var box := BoxMesh.new()
		box.size = Units.mm_vec(part[0])
		var tool := SurfaceTool.new()
		tool.append_from(box, 0, Transform3D(Basis.IDENTITY, Units.mm_v3(0.0, part[1], 0.0)))
		tool.set_material(part[2])
		tool.commit(_sleeve_mesh)
	return _sleeve_mesh


func setup(data: WireData, comp_a: ComponentInstance, comp_b: ComponentInstance) -> void:
	wire_data = data
	component_a = comp_a
	component_b = comp_b
	name = data.wire_id

	_material = StandardMaterial3D.new()
	_material.albedo_color = data.color
	_material.roughness = 0.55
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "WireMesh"
	_mesh_instance.material_override = _material
	add_child(_mesh_instance)

	_sleeve_a = _add_sleeve("SleeveA")
	_sleeve_b = _add_sleeve("SleeveB")

	_body = StaticBody3D.new()
	_body.name = "WireBody"
	_body.collision_layer = 0
	_body.set_collision_layer_value(ComponentFactory.WIRE_COLLISION_LAYER, true)
	_body.collision_mask = 0
	_body.set_meta("wire_instance", self)
	add_child(_body)

	_collision_shape = CollisionShape3D.new()
	_collision_shape.name = "WireShape"
	_body.add_child(_collision_shape)

	refresh_geometry(true)


func _add_sleeve(sleeve_name: String) -> MeshInstance3D:
	var sleeve := MeshInstance3D.new()
	sleeve.name = sleeve_name
	sleeve.mesh = get_sleeve_mesh()
	add_child(sleeve)
	return sleeve


func _process(_delta: float) -> void:
	if endpoints_valid():
		refresh_geometry(false)


func endpoints_valid() -> bool:
	return (
		component_a != null
		and component_b != null
		and is_instance_valid(component_a)
		and is_instance_valid(component_b)
		and not component_a.is_queued_for_deletion()
		and not component_b.is_queued_for_deletion()
	)


func get_endpoint_a_mm() -> Vector3:
	return component_a.get_pin_collider_world_position_mm(wire_data.pin_a_id)


func get_endpoint_b_mm() -> Vector3:
	return component_b.get_pin_collider_world_position_mm(wire_data.pin_b_id)


## Rebuilds mesh, collider and sleeves when an endpoint moved or turned (or when force is true).
func refresh_geometry(force: bool = false) -> bool:
	if wire_data == null or not endpoints_valid():
		return false
	var a_mm: Vector3 = get_endpoint_a_mm()
	var b_mm: Vector3 = get_endpoint_b_mm()
	var yaw_a_deg: float = component_a.get_rotation_deg()
	var yaw_b_deg: float = component_b.get_rotation_deg()
	if (
		not force
		and a_mm.distance_to(_end_a_mm) < ENDPOINT_EPSILON_MM
		and b_mm.distance_to(_end_b_mm) < ENDPOINT_EPSILON_MM
		and is_equal_approx(yaw_a_deg, _yaw_a_deg)
		and is_equal_approx(yaw_b_deg, _yaw_b_deg)
	):
		return false
	_end_a_mm = a_mm
	_end_b_mm = b_mm
	_yaw_a_deg = yaw_a_deg
	_yaw_b_deg = yaw_b_deg
	_path_mm = compute_path_mm(a_mm, b_mm)
	var mesh: ArrayMesh = build_tube_mesh(_path_mm, wire_data.radius_mm)
	_mesh_instance.mesh = mesh
	if mesh.get_surface_count() > 0:
		_collision_shape.shape = mesh.create_trimesh_shape()
	_update_sleeves()
	return true


## Puts each sleeve on its pin along the first (last) wire segment, turned with the component so that
## sleeves in one pin row stay parallel. Wires without length have no sleeves.
func _update_sleeves() -> void:
	var has_length: bool = _end_a_mm.distance_to(_end_b_mm) >= ENDPOINT_EPSILON_MM
	_sleeve_a.visible = has_length
	_sleeve_b.visible = has_length
	if not has_length:
		return
	var last: int = _path_mm.size() - 1
	_place_sleeve(_sleeve_a, _path_mm[0], _path_mm[1], _yaw_a_deg)
	_place_sleeve(_sleeve_b, _path_mm[last], _path_mm[last - 1], _yaw_b_deg)


static func _place_sleeve(
	sleeve: MeshInstance3D, tip_mm: Vector3, next_mm: Vector3, yaw_deg: float
) -> void:
	var along := Quaternion(Vector3.UP, tip_mm.direction_to(next_mm))
	var turn := Quaternion(Vector3.UP, deg_to_rad(yaw_deg))
	sleeve.transform = Transform3D(Basis(along * turn), Units.mm_vec(tip_mm))


## Connector sleeves at pin A and pin B.
func get_sleeves() -> Array[MeshInstance3D]:
	return [_sleeve_a, _sleeve_b]


func get_path_mm() -> PackedVector3Array:
	return _path_mm


func get_length_mm() -> float:
	return compute_length_mm(_path_mm)


func get_max_height_mm() -> float:
	var h: float = -INF
	for p: Vector3 in _path_mm:
		h = maxf(h, p.y)
	return h


func get_mesh_instance() -> MeshInstance3D:
	return _mesh_instance


func get_body() -> StaticBody3D:
	return _body


func get_material() -> StandardMaterial3D:
	return _material


func set_color(color: Color) -> void:
	wire_data.color = color
	_update_visual_state()


func set_selected(selected: bool) -> void:
	is_selected = selected
	_update_visual_state()


func set_short_circuit(shorted: bool) -> void:
	if is_short_circuit == shorted:
		return
	is_short_circuit = shorted
	_update_visual_state()


func _update_visual_state() -> void:
	if _material == null or wire_data == null:
		return
	if is_short_circuit:
		_material.albedo_color = SHORT_CIRCUIT_COLOR
		_material.emission_enabled = true
		_material.emission = SHORT_CIRCUIT_EMISSION_COLOR
		_material.emission_energy_multiplier = (
			SHORT_CIRCUIT_EMISSION_ENERGY * 1.25 if is_selected else SHORT_CIRCUIT_EMISSION_ENERGY
		)
	elif is_selected:
		_material.albedo_color = wire_data.color
		_material.emission_enabled = true
		_material.emission = wire_data.color.lightened(0.35)
		_material.emission_energy_multiplier = SELECT_EMISSION_ENERGY
	else:
		_material.albedo_color = wire_data.color
		_material.emission_enabled = false
		_material.emission_energy_multiplier = 1.0


func get_description_a() -> String:
	return _describe(component_a, wire_data.pin_a_id, wire_data.pin_a_type)


func get_description_b() -> String:
	return _describe(component_b, wire_data.pin_b_id, wire_data.pin_b_type)


## Geometric ray pick (fallback when the physics server has not registered the body yet).
## Returns the distance along the ray in Godot units, or -1.0 on miss.
func ray_pick_distance(ray_origin_units: Vector3, ray_dir: Vector3) -> float:
	var dir: Vector3 = ray_dir.normalized()
	var pick_radius: float = Units.mm(maxf(PICK_RADIUS_MM, wire_data.radius_mm))
	var best: float = -1.0
	for i: int in range(1, _path_mm.size()):
		var a: Vector3 = Units.mm_vec(_path_mm[i - 1])
		var b: Vector3 = Units.mm_vec(_path_mm[i])
		var res: Vector2 = _ray_segment_closest(ray_origin_units, dir, a, b)
		if res.x <= pick_radius and (best < 0.0 or res.y < best):
			best = res.y
	return best


## Returns Vector2(min_distance, distance_along_ray) between a ray and a segment.
static func _ray_segment_closest(o: Vector3, d: Vector3, a: Vector3, b: Vector3) -> Vector2:
	var v: Vector3 = b - a
	var w: Vector3 = o - a
	var bb: float = d.dot(v)
	var c: float = v.dot(v)
	var dd: float = d.dot(w)
	var e: float = v.dot(w)
	var denom: float = c - bb * bb
	var t: float = 0.0
	if denom > 0.0000001:
		t = clampf((e - bb * dd) / denom, 0.0, 1.0)
	elif c > 0.0000001:
		t = clampf(e / c, 0.0, 1.0)
	var s: float = maxf(0.0, bb * t - dd)
	var p: Vector3 = o + d * s
	var q: Vector3 = a + v * t
	return Vector2(p.distance_to(q), s)


static func _describe(comp: ComponentInstance, pin_id: String, pin_type: String) -> String:
	var comp_name: String = "?"
	if comp != null and is_instance_valid(comp) and comp.component_data != null:
		comp_name = comp.component_data.name
	return "%s · %s [%s]" % [comp_name, pin_id, pin_type]
