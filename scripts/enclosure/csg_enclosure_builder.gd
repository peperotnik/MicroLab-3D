class_name CsgEnclosureBuilder
extends RefCounted
## Turns a StudioDocument into two closed solids for a 3D printer, the base and the lid, with the CSG nodes of Godot.
## Coordinates are those of the document, in mm, and triangles run counter-clockwise seen from outside, as in
## EnclosureMeshBuilder. EnclosureMeshBuilder.to_array_mesh() draws them.
##
## One layer after the other: the shapes in their order, then the standoffs of the circuit, then its openings. Each one is
## a closed mesh in a CSGMesh3D below one CSGCombiner3D. The nodes never enter the scene tree, have no colliders, and are
## freed before build() returns. CsgMeshSanitizer then closes what rounding has opened.
##
## A hole that ends just before the plane of a solid would leave a skin that is too thin to print. So one that ends in such a
## plane, or nearly, is made a little longer there. If a solid is still not closed, for example because two shapes only touch along
## an edge, all shapes are made larger by a few hundredths of a mm at most and it is built again.

## Codes of `warnings`.
const LAYER_EMPTY: StringName = &"layer_empty"
const LAYER_ONLY_HOLES: StringName = &"layer_only_holes"
const LAYER_CUT_AWAY: StringName = &"layer_cut_away"
const LAYER_NOT_CLOSED: StringName = &"layer_not_closed"

const UM_PER_MM: float = 1000.0
## A side of a hole within this distance of a side of a solid is meant to be in its plane.
const COPLANAR_MM: float = 0.05
const PARALLEL_COS: float = 0.999999
## How much larger the shapes are made on every side at the last try, at most. The golden ratio gives each shape of a layer its own
## share of that, so that two of them do not touch in the same way again.
const MAX_GROW_MM: float = 0.04
const GOLDEN_SHARE: float = 0.618034
const MAX_TRIES: int = 5
## The slope of a ramp, as a side in the same way as the directions of the other sides.
const SLOPE: Vector3 = Vector3(0.0, 1.0, 1.0)

## Three corners per triangle. Empty when there is nothing to print; `warnings` says why.
var base_triangles_mm: PackedVector3Array = []
var lid_triangles_mm: PackedVector3Array = []
## Layer -> the result of EnclosureMeshValidator.
var reports: Dictionary = {}
## { "code": StringName, "message": translated String, "layer": String }.
var warnings: Array[Dictionary] = []
## Layer -> what CsgMeshSanitizer did: { "t_junctions", "flat_removed", "doubles_removed", "tries" }.
var repairs: Dictionary = {}


## `layout` is the box of the circuit, for the standoffs and openings. Without one, or when it has no box, there are only the
## shapes of the document.
static func build(document: StudioDocument, layout: EnclosureLayout = null) -> CsgEnclosureBuilder:
	var builder := CsgEnclosureBuilder.new()
	var circuit: EnclosureLayout = layout if layout != null and layout.eligible else null
	builder.base_triangles_mm = builder._build_layer(document, StudioShape.BASE, circuit)
	builder.lid_triangles_mm = builder._build_layer(document, StudioShape.LID, circuit)
	return builder


func has_warning(code: StringName, layer: String = "") -> bool:
	return warnings.any(func(warning: Dictionary) -> bool:
		return warning["code"] == code and (layer.is_empty() or warning["layer"] == layer)
	)


func get_triangles_mm(layer: String) -> PackedVector3Array:
	return lid_triangles_mm if layer == StudioShape.LID else base_triangles_mm


## True when a layer is a closed solid.
func is_printable(layer: String) -> bool:
	return reports[layer]["watertight"]


func _warn(code: StringName, message: String, layer: String) -> void:
	warnings.append({ "code": code, "message": message, "layer": layer })


# ---------------------------------------------------------------------------
# Layers
# ---------------------------------------------------------------------------
func _build_layer(document: StudioDocument, layer: String, circuit: EnclosureLayout) -> PackedVector3Array:
	var is_lid: bool = layer == StudioShape.LID
	reports[layer] = EnclosureMeshValidator.validate([])
	repairs[layer] = { "t_junctions": 0, "flat_removed": 0, "doubles_removed": 0, "tries": 0 }
	var shapes: Array[StudioShape] = document.get_layer_shapes(layer).filter(
		func(shape: StudioShape) -> bool: return shape.visible
	)
	if shapes.is_empty():
		_warn(LAYER_EMPTY, Loc.t("The lid has no shapes yet.") if is_lid else Loc.t("The base has no shapes yet."), layer)
		return []
	if shapes.all(func(shape: StudioShape) -> bool: return shape.is_hole()):
		_warn(
			LAYER_ONLY_HOLES,
			Loc.t("The lid only has holes. Add a solid shape for them to cut.") if is_lid
			else Loc.t("The base only has holes. Add a solid shape for them to cut."), layer
		)
		return []
	var circuit_bodies: Array[Dictionary] = []
	if circuit != null and document.include_auto_standoffs and not is_lid:
		circuit_bodies.append_array(_make_standoffs(circuit))
	if circuit != null and document.include_auto_cutouts:
		circuit_bodies.append_array(_make_cutouts(circuit, layer))

	var result: Dictionary = {}
	for i: int in MAX_TRIES:
		var bodies: Array[Dictionary] = _make_bodies(shapes, i)
		bodies.append_array(circuit_bodies)
		result = CsgMeshSanitizer.sanitize(_combine(bodies))
		repairs[layer] = {
			"t_junctions": result["t_junctions"], "flat_removed": result["flat_removed"],
			"doubles_removed": result["doubles_removed"], "tries": i + 1,
		}
		if (result["triangles_mm"] as PackedVector3Array).is_empty() or result["report"]["watertight"]:
			break
	reports[layer] = result["report"]
	if (result["triangles_mm"] as PackedVector3Array).is_empty():
		_warn(
			LAYER_CUT_AWAY,
			Loc.t("The holes remove the whole lid. Make them smaller or move them.") if is_lid
			else Loc.t("The holes remove the whole base. Make them smaller or move them."), layer
		)
	elif not result["report"]["watertight"]:
		_warn(
			LAYER_NOT_CLOSED,
			Loc.t("The shapes of the lid do not make a closed body. Move or resize those that only just touch.") if is_lid
			else Loc.t("The shapes of the base do not make a closed body. Move or resize those that only just touch."), layer
		)
	return result["triangles_mm"]


## { "triangles_mm", "is_hole" } for every shape. A hole before the first solid has nothing to cut and is left out. `attempt`
## counts from 0, see MAX_GROW_MM.
func _make_bodies(shapes: Array[StudioShape], attempt: int) -> Array[Dictionary]:
	var bodies: Array[Dictionary] = []
	var sides: Array[Dictionary] = []
	for i: int in shapes.size():
		var shape: StudioShape = shapes[i]
		if shape.is_hole() and bodies.is_empty():
			continue
		var extend_mm: Dictionary = {}
		if shape.is_hole():
			extend_mm = _get_overshoot(shape, sides)
		else:
			sides.append_array(get_flat_sides(shape))
		var grow_mm: float = MAX_GROW_MM * attempt / (MAX_TRIES - 1) * fposmod((i + 1) * GOLDEN_SHARE, 1.0)
		bodies.append({ "triangles_mm": make_triangles(shape, extend_mm, grow_mm), "is_hole": shape.is_hole() })
	return bodies


## Runs the CSG nodes. The result is made of triangles that are counter-clockwise from outside, but not cleaned yet.
##
## _update_shape() does at once what Godot would otherwise do at the end of the frame, also without a scene tree. Before it, a
## CSG node has nothing to bake.
static func _combine(bodies: Array[Dictionary]) -> PackedVector3Array:
	var root := CSGCombiner3D.new()
	root.use_collision = false
	root.calculate_tangents = false
	for body: Dictionary in bodies:
		var node := CSGMesh3D.new()
		node.operation = CSGShape3D.OPERATION_SUBTRACTION if body["is_hole"] else CSGShape3D.OPERATION_UNION
		node.mesh = _to_csg_mesh(body["triangles_mm"])
		root.add_child(node)
	root._update_shape()
	var triangles_mm: PackedVector3Array = CsgMeshSanitizer.read_mesh(root.bake_static_mesh())
	root.free()
	return triangles_mm


## In mm, not in Godot units: it is only calculated with and never drawn.
static func _to_csg_mesh(triangles_mm: PackedVector3Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = CsgMeshSanitizer.flip(triangles_mm)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# ---------------------------------------------------------------------------
# Standoffs and openings of the circuit
# ---------------------------------------------------------------------------
## The same standoffs as in EnclosureMeshBuilder. They start inside of the floor, so that they are one body with it.
static func _make_standoffs(layout: EnclosureLayout) -> Array[Dictionary]:
	var bodies: Array[Dictionary] = []
	var top_mm: float = layout.get_board_y_mm()
	var hole_mm: float = minf(EnclosureMeshBuilder.MIN_SCREW_FLOOR_MM, layout.get_floor_y_mm())
	for is_hole: bool in [false, true]:
		var from_mm: float = hole_mm if is_hole else layout.get_floor_y_mm() - StudioDocument.OVERSHOOT_MM
		var to_mm: float = top_mm + StudioDocument.OVERSHOOT_MM if is_hole else top_mm
		var diameter_mm: float = layout.params.standoff_hole_d_mm if is_hole else layout.params.standoff_outer_d_mm
		for at_mm: Vector2 in layout.standoffs_mm:
			var ring: Array[Vector2i] = EnclosureMeshBuilder.make_circle(at_mm, diameter_mm * 0.5)
			bodies.append({ "triangles_mm": _make_prism("top", ring, from_mm, to_mm), "is_hole": is_hole })
	return bodies


## What cuts the openings of a layer: the same areas as in EnclosureMeshBuilder, through the whole wall and past it on both
## sides. Hidden openings are not in the layout. The openings for the floor are left out there too.
static func _make_cutouts(layout: EnclosureLayout, layer: String) -> Array[Dictionary]:
	var bodies: Array[Dictionary] = []
	for face: String in PanelMount.FACES:
		if (face == "top") != (layer == StudioShape.LID):
			continue
		var out: Vector3 = PanelMount.NORMALS[face]
		var axis: int = out.abs().max_axis_index()
		var outside_mm: float = layout.to_outer_surface(face, Vector2.ZERO)[axis]
		var thickness_mm: float = layout.params.lid_thickness_mm if face == "top" else layout.params.wall_thickness_mm
		var inside_mm: float = outside_mm - out[axis] * thickness_mm
		var rings: Array[Array] = EnclosureMeshBuilder.get_opening_rings(layout, face)
		if face == "top":
			for slot: Rect2 in EnclosureMeshBuilder.get_vent_slots_mm(layout):
				rings.append(_make_ring(slot))
		for ring: Array[Vector2i] in rings:
			bodies.append({
				"triangles_mm": _make_prism(
					face, ring, minf(inside_mm, outside_mm) - StudioDocument.OVERSHOOT_MM,
					maxf(inside_mm, outside_mm) + StudioDocument.OVERSHOOT_MM
				), "is_hole": true,
			})
	return bodies


static func _make_ring(area_mm: Rect2) -> Array[Vector2i]:
	var from := Vector2i((area_mm.position * UM_PER_MM).round())
	var to := Vector2i((area_mm.end * UM_PER_MM).round())
	return [from, Vector2i(to.x, from.y), to, Vector2i(from.x, to.y)]


## A ring of EnclosureMeshBuilder on a face, in µm, as a body across that face.
static func _make_prism(face: String, ring: Array[Vector2i], from_mm: float, to_mm: float) -> PackedVector3Array:
	var axis: int = (PanelMount.NORMALS[face] as Vector3).abs().max_axis_index()
	var rings: Array[PackedVector3Array] = []
	for at_mm: float in [from_mm, to_mm]:
		var points: PackedVector3Array = []
		for point: Vector2i in ring:
			var at: Vector2 = Vector2(point) / UM_PER_MM
			points.append([Vector3(at_mm, at.y, at.x), Vector3(at.x, at_mm, at.y), Vector3(at.x, at.y, at_mm)][axis])
		# Seen along its axis, a ring on the left, the right or the lid runs the other way
		if axis != Vector3.AXIS_Z:
			points.reverse()
		rings.append(points)
	return _loft(rings, Transform3D.IDENTITY)


# ---------------------------------------------------------------------------
# Holes that end in the plane of a solid
# ---------------------------------------------------------------------------
## The flat sides of a shape: { "side": direction along its own axes, or SLOPE, "normal", "at_mm": distance of its plane from the
## origin along the normal, "area": AABB around it }.
static func get_flat_sides(shape: StudioShape) -> Array[Dictionary]:
	var half: Vector3 = shape.size_mm * 0.5
	var pose: Transform3D = shape.get_transform_mm()
	var directions: Array[Vector3] = [Vector3.DOWN]
	match shape.primitive:
		StudioShape.BOX, StudioShape.ROUNDED_BOX:
			directions.append_array([Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK])
		StudioShape.CYLINDER, StudioShape.TUBE:
			directions.append(Vector3.UP)
		StudioShape.WEDGE:
			directions.append_array([Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD])
	var sides: Array[Dictionary] = []
	for side: Vector3 in directions:
		var flat: Vector3 = half
		if shape.primitive == StudioShape.ROUNDED_BOX:
			flat -= Vector3.ONE * shape.corner_radius_mm
		flat *= Vector3.ONE - side.abs()
		var normal: Vector3 = pose.basis * side
		sides.append({
			"side": side, "normal": normal, "at_mm": normal.dot(pose * (side * half)),
			"area": pose * AABB(side * half - flat, flat * 2.0),
		})
	if shape.primitive == StudioShape.WEDGE:
		var normal: Vector3 = pose.basis * Vector3(0.0, half.z, half.y).normalized()
		sides.append({
			"side": SLOPE, "normal": normal, "at_mm": normal.dot(pose.origin), "area": pose * AABB(-half, half * 2.0),
		})
	return sides


## Side of a hole -> how far it is moved out: OVERSHOOT_MM where it is in the plane of a side of a solid that looks the same
## way, and both are at the same place. A hole that touches a solid from outside stays as it is.
static func _get_overshoot(hole: StudioShape, solid_sides: Array[Dictionary]) -> Dictionary:
	var extend_mm: Dictionary = {}
	for side: Dictionary in get_flat_sides(hole):
		for other: Dictionary in solid_sides:
			if (
				(side["normal"] as Vector3).dot(other["normal"]) > PARALLEL_COS
				and absf(side["at_mm"] - other["at_mm"]) <= COPLANAR_MM
				and (side["area"] as AABB).grow(COPLANAR_MM).intersects((other["area"] as AABB).grow(COPLANAR_MM))
			):
				extend_mm[side["side"]] = StudioDocument.OVERSHOOT_MM
				break
	return extend_mm


# ---------------------------------------------------------------------------
# Closed meshes of the shapes
# ---------------------------------------------------------------------------
## A shape at its place as a closed mesh. `extend_mm` moves some of its flat sides out, see _get_overshoot(), and `grow_mm` all
## of them.
static func make_triangles(shape: StudioShape, extend_mm: Dictionary = {}, grow_mm: float = 0.0) -> PackedVector3Array:
	var half: Vector3 = shape.size_mm * 0.5 + Vector3.ONE * grow_mm
	var from: Vector3 = -half - Vector3(
		extend_mm.get(Vector3.LEFT, 0.0), extend_mm.get(Vector3.DOWN, 0.0), extend_mm.get(Vector3.FORWARD, 0.0)
	)
	var to: Vector3 = half + Vector3(
		extend_mm.get(Vector3.RIGHT, 0.0), extend_mm.get(Vector3.UP, 0.0), extend_mm.get(Vector3.BACK, 0.0)
	)
	var round_half := Vector2(half.x, half.z)
	var rings: Array[PackedVector3Array] = []
	match shape.primitive:
		StudioShape.BOX:
			rings = [_make_rect(from, to, from.y), _make_rect(from, to, to.y)]
		StudioShape.ROUNDED_BOX:
			rings = _make_rounded_rings(from, to, shape.corner_radius_mm, shape.segments)
		StudioShape.CYLINDER:
			rings = [_make_ellipse(round_half, from.y, shape.segments), _make_ellipse(round_half, to.y, shape.segments)]
		StudioShape.WEDGE:
			rings = _make_ramp_rings(from, to, half, extend_mm.get(SLOPE, 0.0))
		StudioShape.TUBE:
			var bore: Vector2 = round_half - Vector2.ONE * (shape.wall_thickness_mm + grow_mm * 2.0)
			rings = [
				_make_ellipse(round_half, from.y, shape.segments), _make_ellipse(round_half, to.y, shape.segments),
				_make_ellipse(bore, to.y, shape.segments), _make_ellipse(bore, from.y, shape.segments),
			]
		StudioShape.DOME:
			rings = _make_dome_rings(half, from.y, shape.segments)
	return _loft(rings, shape.get_transform_mm(), shape.primitive == StudioShape.TUBE)


## Joins rings with the same number of points from the bottom to the top. Each one runs counter-clockwise seen from above. The
## first and the last one are closed with flat, convex faces, or joined to each other in a loop. Points of a ring may be at the
## same place, for a tip or an edge.
static func _loft(rings: Array[PackedVector3Array], pose: Transform3D, is_loop: bool = false) -> PackedVector3Array:
	# In whole µm, so that points which belong together are exactly the same
	var grid: Array[Array] = []
	for ring: PackedVector3Array in rings:
		var points: Array[Vector3i] = []
		for point: Vector3 in ring:
			points.append(Vector3i((pose * point * UM_PER_MM).round()))
		grid.append(points)
	var triangles: Array[Vector3i] = []
	for i: int in range(0 if is_loop else 1, grid.size()):
		var lower: Array[Vector3i] = grid[i - 1]
		var upper: Array[Vector3i] = grid[i]
		for j: int in lower.size():
			_add_triangle(triangles, lower[j - 1], lower[j], upper[j])
			_add_triangle(triangles, lower[j - 1], upper[j], upper[j - 1])
	if not is_loop:
		for i: int in range(2, rings[0].size()):
			_add_triangle(triangles, grid[0][0], grid[0][i], grid[0][i - 1])
			_add_triangle(triangles, grid[-1][0], grid[-1][i - 1], grid[-1][i])
	var triangles_mm: PackedVector3Array = []
	for point: Vector3i in triangles:
		triangles_mm.append(Vector3(point) / UM_PER_MM)
	return triangles_mm


static func _add_triangle(triangles: Array[Vector3i], a: Vector3i, b: Vector3i, c: Vector3i) -> void:
	if a != b and b != c and c != a:
		triangles.append_array([a, b, c])


static func _make_rect(from: Vector3, to: Vector3, y: float) -> PackedVector3Array:
	return [Vector3(from.x, y, to.z), Vector3(to.x, y, to.z), Vector3(to.x, y, from.z), Vector3(from.x, y, from.z)]


static func _make_ellipse(half: Vector2, y: float, segments: int) -> PackedVector3Array:
	var ring: PackedVector3Array = []
	for i: int in segments:
		var angle: float = TAU * i / segments
		ring.append(Vector3(cos(angle) * half.x, y, -sin(angle) * half.y))
	return ring


## From the flat underside up to the tip. An underside that is moved out goes straight down.
static func _make_dome_rings(half: Vector3, from_y: float, segments: int) -> Array[PackedVector3Array]:
	var rings: Array[PackedVector3Array] = []
	if from_y < -half.y:
		rings.append(_make_ellipse(Vector2(half.x, half.z), from_y, segments))
	@warning_ignore("integer_division")
	var steps: int = segments / 4
	for i: int in steps + 1:
		var angle: float = PI * 0.5 * i / steps
		rings.append(_make_ellipse(Vector2(half.x, half.z) * cos(angle), -half.y + half.y * 2.0 * sin(angle), segments))
	return rings


## The slope stays in its plane when back or underside are moved out, and gets longer.
static func _make_ramp_rings(from: Vector3, to: Vector3, half: Vector3, slope_out: float) -> Array[PackedVector3Array]:
	var size := Vector2(half.z, half.y) * 2.0
	# See StudioDocument._hollow_ramp()
	var reach: float = (
		size.x * size.y + slope_out * size.length() + (-half.z - from.z) * size.y + (-half.y - from.y) * size.x
	)
	var tip_z: float = from.z + reach / size.y
	var tip_y: float = from.y + reach / size.x
	var under: PackedVector3Array = _make_rect(from, Vector3(to.x, 0.0, tip_z), from.y)
	return [under, _make_rect(from, Vector3(to.x, 0.0, from.z), tip_y)]


## Slices of a box whose edges and corners are all rounded.
static func _make_rounded_rings(from: Vector3, to: Vector3, radius: float, segments: int) -> Array[PackedVector3Array]:
	@warning_ignore("integer_division")
	var steps: int = segments / 4
	var rings: Array[PackedVector3Array] = []
	for half: int in 2:
		for i: int in steps + 1:
			var angle: float = PI * 0.5 * (i - (steps if half == 0 else 0)) / steps
			var middle_y: float = from.y + radius if half == 0 else to.y - radius
			rings.append(_make_rounded_rect(from, to, radius, radius * cos(angle), middle_y + radius * sin(angle), steps))
	return rings


## A rectangle with corners of `corner_r` around middles that are `inset` away from the sides.
static func _make_rounded_rect(
	from: Vector3, to: Vector3, inset: float, corner_r: float, y: float, steps: int
) -> PackedVector3Array:
	var ring: PackedVector3Array = []
	var middles: Array[Vector2] = [
		Vector2(to.x - inset, from.z + inset), Vector2(from.x + inset, from.z + inset),
		Vector2(from.x + inset, to.z - inset), Vector2(to.x - inset, to.z - inset),
	]
	for corner: int in 4:
		for i: int in steps + 1:
			var angle: float = PI * 0.5 * (corner + float(i) / steps)
			ring.append(Vector3(middles[corner].x + cos(angle) * corner_r, y, middles[corner].y - sin(angle) * corner_r))
	return ring
