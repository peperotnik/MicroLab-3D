class_name WireInstance
extends Node3D
## Runtime 3D jumper wire: an arched Bezier (Curve3D), or a path along the bends that the user set, extruded
## into a tubular ArrayMesh,
## with a trimesh StaticBody3D on WIRE_COLLISION_LAYER (4) for picking.
## The wire follows its two pins live when components are moved or rotated.
## Each end carries a DuPont connector, which is visual only and never changes color: a socket slid over a
## male pin, or a plug whose tip sits in a hole or on a pad. ComponentInstance.get_pin_plug() says which.

const ARCH_MIN_MM: float = 6.0
const ARCH_MAX_MM: float = 45.0
const ARCH_RATIO: float = 0.3
const SEGMENT_LENGTH_MM: float = 1.5
## An arch has at most 2 to the power of this many segments. One less shows corners on long wires.
const ARCH_STAGES: int = 6
const TUBE_SIDES: int = 8
const PICK_RADIUS_MM: float = 1.5
const SELECT_EMISSION_ENERGY: float = 0.9
const SHORT_CIRCUIT_COLOR: Color = Color(1.0, 0.08, 0.08)
const SHORT_CIRCUIT_EMISSION_COLOR: Color = Color(1.0, 0.12, 0.10)
const SHORT_CIRCUIT_EMISSION_ENERGY: float = 3.2
const ENDPOINT_EPSILON_MM: float = 0.001

## DuPont housing: 2.0 mm wide, so neighbors on a 2.54 mm pitch keep a gap of 0.54 mm.
const SLEEVE_SIZE_MM := Vector3(2.0, 7.0, 2.0)
## The square metal tip of a plug, below its housing.
const PLUG_TIP_SIZE_MM := Vector3(0.6, 1.2, 0.6)
## The window in the side of a socket that shows its metal contact, and the middle of it above the mouth.
const SOCKET_WINDOW_SIZE_MM := Vector3(0.8, 1.6, 2.04)
const SOCKET_WINDOW_Y_MM: float = 4.6
## The wire runs straight inside the housing before it starts to arch.
const LEAD_MM: float = SLEEVE_SIZE_MM.y

## A bent wire leaves its sleeves this far upward before it turns, and its corners have this radius.
const BEND_RADIUS_MM: float = 3.0
const BEND_CORNER_STEPS: int = 6
const BEND_MARKER_RADIUS_MM: float = 1.3
## A connector on a horizontal pin leads the wire this much further out, so its corner stays off the housing.
const SIDE_RUN_MM: float = 0.5
## A wire to a part on the lid or a wall of an enclosure keeps a low arch, so that it stays in the box.
const PANEL_ARCH_MM: float = ARCH_MIN_MM
## A wire that leaves a connector downward, under a turned-over board, stays this far above the mat.
const MAT_CLEARANCE_MM: float = 1.5

## A wire on a part whose body is above its pins, like an LED, turns sideways this far above its sleeve.
const EXIT_RISE_MM: float = 1.6
## Directions that find_exit_mm() tries.
const EXIT_DIRECTIONS: int = 32
## Distance between the middle of such a wire and the other pins of the part, or the wire's other end.
const EXIT_PIN_GAP_MM: float = 1.5
const EXIT_END_GAP_MM: float = 2.6

## A wire that was just plugged in by hand swings this long, this many times, and at first by this share of its arch.
const SETTLE_SEC: float = 0.18
const SETTLE_SWINGS: float = 1.5
const SETTLE_RATIO: float = 0.16

## Where one end of a wire is, and how its connector sits there.
class End:
	## The pin that the wire is on. The path starts here.
	var pin_mm: Vector3
	## Where the housing of the connector begins: the foot of a male pin, or the surface around a hole.
	var mouth_mm: Vector3
	## Turn of the connector. Y points from its mouth to where the wire comes out.
	var basis := Basis.IDENTITY
	var is_socket: bool = false
	## The part is fixed to an enclosure, and the connector points into the box.
	var on_panel: bool = false
	## See find_exit_mm().
	var exit_mm := Vector3.INF

	func get_back_mm() -> Vector3:
		return mouth_mm + basis.y * LEAD_MM

	func is_at(other: End) -> bool:
		return (
			other != null
			and pin_mm.distance_to(other.pin_mm) < ENDPOINT_EPSILON_MM
			and mouth_mm.distance_to(other.mouth_mm) < ENDPOINT_EPSILON_MM
			and basis.is_equal_approx(other.basis)
		)


## One mesh for all plugs and one for all sockets, so many wires stay cheap to draw.
static var _plug_mesh: ArrayMesh
static var _socket_mesh: ArrayMesh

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
## The tube along _path_mm, which is what the wire shows when it is not swinging.
var _rest_mesh: ArrayMesh
var _settle_tween: Tween = null
var _end_a: End
var _end_b: End
## Dots on the bends, shown while the wire is selected.
var _bend_markers: Node3D
var _sleeve_a: MeshInstance3D
var _sleeve_b: MeshInstance3D


## Arch height in mm for a wire spanning distance_mm.
static func compute_arch_height_mm(distance_mm: float) -> float:
	return clampf(distance_mm * ARCH_RATIO, ARCH_MIN_MM, ARCH_MAX_MM)


## The path between two upright connectors whose housings start at a_mm and b_mm.
static func compute_path_mm(
	a_mm: Vector3, b_mm: Vector3, bends_mm: PackedVector3Array = PackedVector3Array(),
	exit_a_mm: Vector3 = Vector3.INF, exit_b_mm: Vector3 = Vector3.INF
) -> PackedVector3Array:
	var a: End = _make_free_end(a_mm)
	var b: End = _make_free_end(b_mm)
	a.exit_mm = exit_a_mm
	b.exit_mm = exit_b_mm
	return compute_path_between_mm(a, b, bends_mm)


## Straight leads out of both connectors joined by an upward-arched cubic Bezier, or by straight runs with
## round corners when there are bends (all values in mm). The wire first leaves its connector the way that
## the connector points, and an exit, see find_exit_mm(), leads it sideways.
static func compute_path_between_mm(a: End, b: End, bends_mm: PackedVector3Array) -> PackedVector3Array:
	var from_a: PackedVector3Array = _get_way_out_mm(a)
	var to_b: PackedVector3Array = _get_way_out_mm(b)
	to_b.reverse()
	var pts := PackedVector3Array([a.pin_mm])
	if not bends_mm.is_empty():
		pts.append_array(_round_corners(from_a + bends_mm + to_b))
		pts.append(b.pin_mm)
		return pts
	# A way out without a turn is part of the arch, which starts right at the sleeve
	var a_turns: bool = from_a.size() > 2
	var b_turns: bool = to_b.size() > 2
	var start_mm: Vector3 = from_a[-1] if a_turns else from_a[0]
	var end_mm: Vector3 = to_b[0] if b_turns else to_b[-1]
	var arch_mm: float = compute_arch_height_mm(a.pin_mm.distance_to(b.pin_mm))
	if a.on_panel or b.on_panel:
		arch_mm = minf(arch_mm, PANEL_ARCH_MM)
	var curve := Curve3D.new()
	curve.add_point(start_mm, Vector3.ZERO, _get_arch_handle_mm(from_a[-2], from_a[-1], start_mm, arch_mm))
	curve.add_point(end_mm, _get_arch_handle_mm(to_b[1], to_b[0], end_mm, arch_mm), Vector3.ZERO)
	if a_turns:
		pts.append_array(_round_corners(from_a).slice(0, -1))
	pts.append_array(curve.tessellate_even_length(ARCH_STAGES, SEGMENT_LENGTH_MM))
	if b_turns:
		pts.append_array(_round_corners(to_b).slice(1))
	pts.append(b.pin_mm)
	return pts


## Bezier handle that carries on along the last run of a way out. One that points down is short enough to
## keep the arch above the mat: a cubic Bezier with equal handles reaches 3/4 of their length.
static func _get_arch_handle_mm(before_mm: Vector3, last_mm: Vector3, start_mm: Vector3, arch_mm: float) -> Vector3:
	var direction: Vector3 = before_mm.direction_to(last_mm)
	if direction.y < 0.0:
		arch_mm = minf(arch_mm, maxf(0.0, start_mm.y - MAT_CLEARANCE_MM) * 4.0 / 3.0)
	return direction * arch_mm


## From the back of the connector to where the wire is free to go anywhere.
static func _get_way_out_mm(end: End) -> PackedVector3Array:
	var along: Vector3 = end.basis.y
	var way := PackedVector3Array([end.get_back_mm()])
	if end.exit_mm.is_finite():
		way.append(way[0] + along * EXIT_RISE_MM)
		way.append(Vector3(end.exit_mm.x, way[1].y, end.exit_mm.z))
	elif absf(along.y) < 0.5 and not end.on_panel:
		way.append(way[0] + along * (BEND_RADIUS_MM + SIDE_RUN_MM))
		along = Vector3.UP
	way.append(way[-1] + along * BEND_RADIUS_MM)
	return way


static func _make_free_end(at_mm: Vector3) -> End:
	var end := End.new()
	end.pin_mm = at_mm
	end.mouth_mm = at_mm
	return end


static func _make_end(comp: ComponentInstance, pin_id: String) -> End:
	var plug: Dictionary = comp.get_pin_plug(pin_id)
	var end := End.new()
	end.pin_mm = comp.get_pin_collider_world_position_mm(pin_id)
	end.mouth_mm = plug["mouth_mm"]
	end.basis = plug["basis"]
	end.is_socket = plug["is_socket"]
	end.on_panel = comp.is_on_panel()
	return end


## Both ends of a wire, with their exits. Without comp_b the wire ends in the air at b_mm.
static func make_ends(
	comp_a: ComponentInstance, pin_a: String, comp_b: ComponentInstance, pin_b: String, b_mm: Vector3,
	bends_mm: PackedVector3Array = PackedVector3Array()
) -> Array[End]:
	var exits: PackedVector3Array = find_exits_mm(comp_a, pin_a, comp_b, pin_b, b_mm, bends_mm)
	var ends: Array[End] = [
		_make_end(comp_a, pin_a), _make_free_end(b_mm) if comp_b == null else _make_end(comp_b, pin_b)
	]
	ends[0].exit_mm = exits[0]
	ends[1].exit_mm = exits[1]
	return ends


## Where a wire on this pin comes out from under the body of its part on the way to target_mm, or
## Vector3.INF for a wire that can go straight up. The way out keeps clear of the other pins, and the way on
## to the target clear of the body.
static func find_exit_mm(comp: ComponentInstance, pin_id: String, target_mm: Vector3) -> Vector3:
	var radius_mm: float = comp.get_behavior().get_wire_exit_radius_mm()
	# While its board is being turned over there is no level way out. In a wall or lid the back of the part is free
	if radius_mm <= 0.0 or comp.is_on_panel() or absf(comp.global_basis.y.y) < 0.99:
		return Vector3.INF
	var pin_mm: Vector3 = comp.get_pin_collider_world_position_mm(pin_id)
	var pin := Vector2(pin_mm.x, pin_mm.z)
	var target := Vector2(target_mm.x, target_mm.z)
	var origin_mm: Vector3 = Units.to_mm_v3(comp.global_position)
	var middle := Vector2(origin_mm.x, origin_mm.z)
	var others := PackedVector2Array()
	for other: Dictionary in comp.component_data.pins:
		if other["id"] != pin_id:
			var other_mm: Vector3 = comp.get_pin_collider_world_position_mm(other["id"])
			others.append(Vector2(other_mm.x, other_mm.z))
	var target_is_outside: bool = target.distance_to(middle) > radius_mm
	var best := Vector2.INF
	var best_cost: float = INF
	for i: int in EXIT_DIRECTIONS:
		var out: Vector2 = middle + Vector2.from_angle(TAU * i / EXIT_DIRECTIONS) * radius_mm
		var cost: float = pin.distance_to(out) + out.distance_to(target)
		# Too little room costs far more than any detour
		for other: Vector2 in others:
			cost += 1000.0 * maxf(0.0, EXIT_PIN_GAP_MM - _get_distance_to_run(other, pin, out))
		if target_is_outside:
			cost += 1000.0 * maxf(0.0, radius_mm * 0.85 - _get_distance_to_run(middle, out, target))
			cost += 1000.0 * maxf(0.0, EXIT_END_GAP_MM - out.distance_to(target))
		if cost < best_cost - ENDPOINT_EPSILON_MM:
			best_cost = cost
			best = out
	return Vector3(best.x, pin_mm.y, best.y)


static func _get_distance_to_run(point: Vector2, from: Vector2, to: Vector2) -> float:
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point, from, to))


## The exits of a wire at both ends, each on the way to the next bend or to the other end.
static func find_exits_mm(
	comp_a: ComponentInstance, pin_a: String, comp_b: ComponentInstance, pin_b: String, b_mm: Vector3,
	bends_mm: PackedVector3Array = PackedVector3Array()
) -> PackedVector3Array:
	var exit_a: Vector3 = find_exit_mm(comp_a, pin_a, b_mm if bends_mm.is_empty() else bends_mm[0])
	if comp_b == null:
		return PackedVector3Array([exit_a, Vector3.INF])
	var target: Vector3 = exit_a if exit_a.is_finite() else comp_a.get_pin_collider_world_position_mm(pin_a)
	return PackedVector3Array([
		exit_a, find_exit_mm(comp_b, pin_b, target if bends_mm.is_empty() else bends_mm[-1])
	])


## The route with a round corner at every point between its ends.
static func _round_corners(route: PackedVector3Array) -> PackedVector3Array:
	var corners := PackedVector3Array([route[0]])
	for corner_mm: Vector3 in route.slice(1):
		if corner_mm.distance_to(corners[-1]) > ENDPOINT_EPSILON_MM:
			corners.append(corner_mm)

	var pts := PackedVector3Array([corners[0]])
	for i: int in range(1, corners.size() - 1):
		var corner_mm: Vector3 = corners[i]
		var before: Vector3 = corners[i - 1] - corner_mm
		var after: Vector3 = corners[i + 1] - corner_mm
		# Neighboring corners share the run between them
		var radius_mm: float = minf(BEND_RADIUS_MM, minf(before.length(), after.length()) * 0.5)
		var from_mm: Vector3 = corner_mm + before.normalized() * radius_mm
		var to_mm: Vector3 = corner_mm + after.normalized() * radius_mm
		for step: int in range(BEND_CORNER_STEPS + 1):
			var t: float = float(step) / BEND_CORNER_STEPS
			var point_mm: Vector3 = from_mm.lerp(corner_mm, t).lerp(corner_mm.lerp(to_mm, t), t)
			if point_mm.distance_to(pts[-1]) > ENDPOINT_EPSILON_MM:
				pts.append(point_mm)
	if pts[-1].distance_to(corners[-1]) > ENDPOINT_EPSILON_MM:
		pts.append(corners[-1])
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


## Housing (surface 0) and metal of a plug or socket as one mesh. Its origin is the mouth of the housing,
## which extends along +Y. The tip of a plug is below it.
static func get_sleeve_mesh(is_socket: bool = false) -> ArrayMesh:
	if is_socket:
		if _socket_mesh == null:
			_socket_mesh = _build_sleeve_mesh(SOCKET_WINDOW_SIZE_MM, SOCKET_WINDOW_Y_MM)
		return _socket_mesh
	if _plug_mesh == null:
		_plug_mesh = _build_sleeve_mesh(PLUG_TIP_SIZE_MM, -PLUG_TIP_SIZE_MM.y * 0.5)
	return _plug_mesh


static func _build_sleeve_mesh(metal_size_mm: Vector3, metal_y_mm: float) -> ArrayMesh:
	var plastic := StandardMaterial3D.new()
	plastic.albedo_color = Color(0.022, 0.022, 0.025)
	plastic.roughness = 0.85
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.72, 0.70, 0.66)
	metal.metallic = 0.8
	metal.roughness = 0.4

	var mesh := ArrayMesh.new()
	for part: Array in [
		[SLEEVE_SIZE_MM, SLEEVE_SIZE_MM.y * 0.5, plastic], [metal_size_mm, metal_y_mm, metal],
	]:
		var box := BoxMesh.new()
		box.size = Units.mm_vec(part[0])
		var tool := SurfaceTool.new()
		tool.append_from(box, 0, Transform3D(Basis.IDENTITY, Units.mm_v3(0.0, part[1], 0.0)))
		tool.set_material(part[2])
		tool.commit(mesh)
	return mesh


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
	_bend_markers = Node3D.new()
	_bend_markers.name = "BendMarkers"
	_bend_markers.visible = false
	add_child(_bend_markers)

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
	if (
		not force
		and _make_end(component_a, wire_data.pin_a_id).is_at(_end_a)
		and _make_end(component_b, wire_data.pin_b_id).is_at(_end_b)
	):
		return false
	var lift := Vector3(0.0, _get_seat_lift_mm(), 0.0)
	var bends_mm: PackedVector3Array = Transform3D(Basis.IDENTITY, lift) * wire_data.bends_mm
	_bend_markers.position = Units.mm_vec(lift)
	var ends: Array[End] = make_ends(
		component_a, wire_data.pin_a_id, component_b, wire_data.pin_b_id, get_endpoint_b_mm(), bends_mm
	)
	_end_a = ends[0]
	_end_b = ends[1]
	_path_mm = compute_path_between_mm(_end_a, _end_b, bends_mm)
	var mesh: ArrayMesh = build_tube_mesh(_path_mm, wire_data.radius_mm)
	_rest_mesh = mesh
	_mesh_instance.mesh = mesh
	if mesh.get_surface_count() > 0:
		_collision_shape.shape = mesh.create_trimesh_shape()
	_update_sleeves()
	return true


## How much higher the bends are drawn than they are saved: as much as both ends while they sit in an enclosure. An end
## on its lid or a wall has no height of its own.
func _get_seat_lift_mm() -> float:
	if component_a.is_on_panel():
		return component_b.get_seat_lift_mm()
	if component_b.is_on_panel():
		return component_a.get_seat_lift_mm()
	return minf(component_a.get_seat_lift_mm(), component_b.get_seat_lift_mm())


## Routes the wire along these points. An empty list brings the free arch back.
func set_bends_mm(bends_mm: PackedVector3Array) -> void:
	wire_data.bends_mm = WireData.clean_bends_mm(bends_mm)
	for marker: Node in _bend_markers.get_children():
		_bend_markers.remove_child(marker)
		marker.queue_free()
	for bend_mm: Vector3 in wire_data.bends_mm:
		var dot := SphereMesh.new()
		dot.radius = Units.mm(BEND_MARKER_RADIUS_MM)
		dot.height = Units.mm(BEND_MARKER_RADIUS_MM * 2.0)
		var marker := MeshInstance3D.new()
		marker.mesh = dot
		marker.material_override = _material
		marker.position = Units.mm_vec(bend_mm)
		_bend_markers.add_child(marker)
	refresh_geometry(true)


## The bends plus one in the middle of the longest straight run between the two sleeves.
func get_bends_with_new_one() -> PackedVector3Array:
	var lift := Vector3(0.0, _get_seat_lift_mm(), 0.0)
	var route := PackedVector3Array([_get_way_out_mm(_end_a)[-1] - lift])
	route.append_array(wire_data.bends_mm)
	route.append(_get_way_out_mm(_end_b)[-1] - lift)
	var longest: int = 0
	for i: int in range(route.size() - 1):
		if route[i].distance_to(route[i + 1]) > route[longest].distance_to(route[longest + 1]):
			longest = i
	var bends_mm: PackedVector3Array = wire_data.bends_mm.duplicate()
	bends_mm.insert(longest, ((route[longest] + route[longest + 1]) * 0.5).snappedf(0.1))
	return bends_mm


## Seats each connector on its pin, turned with the component so that sleeves in one pin row stay parallel.
## Wires without length have no sleeves.
func _update_sleeves() -> void:
	var has_length: bool = _end_a.pin_mm.distance_to(_end_b.pin_mm) >= ENDPOINT_EPSILON_MM
	_place_sleeve(_sleeve_a, _end_a, has_length)
	_place_sleeve(_sleeve_b, _end_b, has_length)


static func _place_sleeve(sleeve: MeshInstance3D, end: End, has_length: bool) -> void:
	sleeve.visible = has_length
	sleeve.mesh = get_sleeve_mesh(end.is_socket)
	sleeve.transform = Transform3D(end.basis, Units.mm_vec(end.mouth_mm))


## Lets the wire swing for a moment, like a jumper that was just let go. Only its tube moves: the connectors, the collider
## and the path stay as they are.
func play_settle_animation() -> void:
	if not endpoints_valid() or not component_a.can_animate():
		return
	_stop_settling()
	_settle_tween = create_tween()
	_settle_tween.tween_method(_set_settle_progress, 0.0, 1.0, SETTLE_SEC)
	_settle_tween.tween_callback(_stop_settling)


func is_settling() -> bool:
	return _settle_tween != null and _settle_tween.is_running()


func _exit_tree() -> void:
	_stop_settling()


func _stop_settling() -> void:
	if _settle_tween != null:
		_settle_tween.kill()
		_settle_tween = null
	if _mesh_instance != null:
		_mesh_instance.mesh = _rest_mesh


func _set_settle_progress(progress: float) -> void:
	_mesh_instance.mesh = build_tube_mesh(
		_get_swung_path_mm(sin(progress * TAU * SETTLE_SWINGS) * pow(1.0 - progress, 2.0)), wire_data.radius_mm
	)


## The path with its middle moved up by swing (-1..1). The ends stay, and nothing goes below the lowest point.
func _get_swung_path_mm(swing: float) -> PackedVector3Array:
	var length_mm: float = get_length_mm()
	if length_mm < ENDPOINT_EPSILON_MM:
		return _path_mm
	var lowest_mm: float = INF
	for point_mm: Vector3 in _path_mm:
		lowest_mm = minf(lowest_mm, point_mm.y)
	var swung: PackedVector3Array = _path_mm.duplicate()
	var reach_mm: float = swing * SETTLE_RATIO * compute_arch_height_mm(_path_mm[0].distance_to(_path_mm[-1]))
	var along_mm: float = 0.0
	for i: int in range(1, swung.size()):
		along_mm += _path_mm[i - 1].distance_to(_path_mm[i])
		var share: float = sin(PI * along_mm / length_mm)
		swung[i].y = maxf(_path_mm[i].y + reach_mm * share * share, lowest_mm)
	return swung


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
	_bend_markers.visible = is_selected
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
		comp_name = comp.component_data.get_localized_name()
	return "%s · %s [%s]" % [comp_name, pin_id, pin_type]
