class_name EnclosureMeshBuilder
extends RefCounted
## Turns an EnclosureLayout into two closed solids for a 3D printer: the base with its standoffs, and the lid with
## its lip. Coordinates are those of the layout, in mm.
##
## Triangles run counter-clockwise seen from outside, as in an .stl file. Godot wants them the other way round, so
## to_array_mesh() turns them, and nothing else does.
##
## A solid is built from flat faces with holes, and from bands that join the edge of one face to that of another.
## Both use the same rings of corners in whole µm, so all edges meet exactly and nothing overlaps.
##
## Only the four upright corners can be chamfered or rounded. The underside of the base and the top of the lid stay flat with
## square edges, so both still print without supports.
##
## The openings of the layout for the floor are left out: the underside is solid and prints flat on the bed.

const UM_PER_MM: float = 1000.0
const CIRCLE_SEGMENTS: int = 32
## Flat strips around a corner of the box: one for a chamfer, more for a fillet. A radius below the second value would give
## strips that are hardly longer than 0.001 mm, so it gets one, and below the third the corner is sharp.
const FILLET_SEGMENTS: int = 8
## Faces that meet at less than 15 degrees belong to something round.
const ROUND_EDGE_COS: float = 0.966
const MIN_FILLET_R_MM: float = 0.1
const MIN_CORNER_R_MM: float = 0.01
## Solid floor below the screw holes of the standoffs. The holes go into the floor as far as it is thicker.
const MIN_SCREW_FLOOR_MM: float = 1.2
## Openings may reach the inner floor and the lip of the lid. They end this far before, because the solid would
## have an edge without thickness there. It is too thin to be printed.
const EDGE_GAP_MM: float = 0.1
## Twice the area of the smallest triangle that EnclosureMeshValidator accepts, in µm², with some room.
const MIN_DOUBLE_AREA_UM2: int = 4
## Vent slots in the lid.
const SLOT_SIZE_MM := Vector2(14.0, 2.0)
const SLOT_GAP_MM := Vector2(4.0, 3.0)
const MAX_SLOTS := Vector2i(4, 8)
## Material between a slot and any other opening.
const SLOT_WEB_MM: float = 1.6
## Neighboring faces with a larger angle between them than about 30 degrees meet in a sharp edge.
const SHARP_EDGE_COS: float = 0.87

## Three corners per triangle. Both are empty when the layout is not eligible.
var base_triangles_mm: PackedVector3Array = []
var lid_triangles_mm: PackedVector3Array = []

## The solid that _add_face() and _add_band() add to.
var _corners: PackedVector3Array = []


static func build(layout: EnclosureLayout) -> EnclosureMeshBuilder:
	var builder := EnclosureMeshBuilder.new()
	if layout.eligible:
		builder._build_base(layout)
		builder._build_lid(layout)
	return builder


## Mesh in Godot units, for drawing only. It has flat shading, but the strips of upright round corners and of round holes in
## the lid look round.
static func to_array_mesh(triangles_mm: PackedVector3Array) -> ArrayMesh:
	var points: PackedVector3Array = []
	var normals: PackedVector3Array = []
	points.resize(triangles_mm.size())
	normals.resize(triangles_mm.size())
	for i: int in range(0, triangles_mm.size(), 3):
		var a: Vector3 = triangles_mm[i]
		var b: Vector3 = triangles_mm[i + 1]
		var c: Vector3 = triangles_mm[i + 2]
		var normal: Vector3 = (b - a).cross(c - a).normalized()
		points[i] = Units.mm_vec(a)
		points[i + 1] = Units.mm_vec(c)
		points[i + 2] = Units.mm_vec(b)
		for j: int in 3:
			normals[i + j] = normal
	_round_normals(triangles_mm, points, normals)
	var mesh := ArrayMesh.new()
	if points.is_empty():
		return mesh
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Turns the normals of narrow upright strips toward their neighbors. A strip beside a straight wall takes the normal of the
## wall there, so the wall itself stays flat.
static func _round_normals(triangles_mm: PackedVector3Array, points: PackedVector3Array, normals: PackedVector3Array) -> void:
	# Place as X / Z -> normals of the upright faces that meet there
	var meeting: Dictionary = {}
	for i: int in triangles_mm.size():
		if absf(normals[i].y) < 0.0001:
			var at := Vector2(points[i].x, points[i].z)
			var known: Array = meeting.get_or_add(at, [])
			if not known.has(normals[i]):
				known.append(normals[i])
	for i: int in triangles_mm.size():
		var normal: Vector3 = normals[i]
		if absf(normal.y) >= 0.0001 or _is_straight(normal):
			continue
		var sum := Vector3.ZERO
		for other: Vector3 in meeting[Vector2(points[i].x, points[i].z)]:
			if normal.dot(other) < ROUND_EDGE_COS:
				continue
			if _is_straight(other):
				sum = other
				break
			sum += other
		normals[i] = sum.normalized()


static func _is_straight(normal: Vector3) -> bool:
	return maxf(absf(normal.x), absf(normal.z)) > 0.99999


## Lines along the sharp edges of a solid, in Godot units. The facets of round holes are not outlined.
static func to_edge_mesh(triangles_mm: PackedVector3Array) -> ArrayMesh:
	var first_normals: Dictionary = {}
	var lines: PackedVector3Array = []
	for i: int in range(0, triangles_mm.size(), 3):
		var a: Vector3 = triangles_mm[i]
		var normal: Vector3 = (triangles_mm[i + 1] - a).cross(triangles_mm[i + 2] - a).normalized()
		for j: int in 3:
			var from: Vector3 = triangles_mm[i + j]
			var to: Vector3 = triangles_mm[i + (j + 1) % 3]
			var twin: Array = [to, from]
			if not first_normals.has(twin):
				first_normals[[from, to]] = normal
			elif normal.dot(first_normals[twin]) < SHARP_EDGE_COS:
				lines.append(Units.mm_vec(from))
				lines.append(Units.mm_vec(to))
	var mesh := ArrayMesh.new()
	if lines.is_empty():
		return mesh
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = lines
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return mesh


## X / Z areas of the vent slots: a field in the middle of the lid, without those that would come too close to an
## opening. Empty when they are turned off.
static func get_vent_slots_mm(layout: EnclosureLayout) -> Array[Rect2]:
	var slots: Array[Rect2] = []
	if not layout.eligible or not layout.params.vent_slots:
		return slots
	var pitch: Vector2 = SLOT_SIZE_MM + SLOT_GAP_MM
	var safe: Rect2 = layout.get_safe_area("top").grow(-EDGE_GAP_MM)
	var count: Vector2i = Vector2i((safe.size + SLOT_GAP_MM) / pitch).clamp(Vector2i.ZERO, MAX_SLOTS)
	var first: Vector2 = safe.get_center() - (Vector2(count) * pitch - SLOT_GAP_MM) * 0.5
	var openings: Array[Rect2] = []
	var areas: Array[Rect2] = layout.get_safe_areas("top")
	for cutout: Dictionary in layout.cutouts:
		if cutout["face"] == "top":
			var size_mm: Vector2 = cutout.get("size_mm", Vector2.ONE * float(cutout.get("diameter_mm", 0.0)))
			openings.append(Rect2(Vector2(cutout["pos_mm"].x, cutout["pos_mm"].z) - size_mm * 0.5, size_mm).grow(SLOT_WEB_MM))
	for row: int in count.y:
		for column: int in count.x:
			var slot := Rect2(first + Vector2(column, row) * pitch, SLOT_SIZE_MM)
			var is_free: bool = areas.any(func(area: Rect2) -> bool: return area.grow(EnclosureLayout.TOLERANCE_MM).encloses(slot))
			if is_free and not openings.any(slot.intersects):
				slots.append(slot)
	return slots


static func _um(value_mm: float) -> int:
	return roundi(value_mm * UM_PER_MM)


# ---------------------------------------------------------------------------
# Solids
# ---------------------------------------------------------------------------
func _build_base(layout: EnclosureLayout) -> void:
	_corners = []
	var outer := Vector2(layout.outer_size_mm.x, layout.outer_size_mm.z) * 0.5
	var inner := Vector2(layout.cavity_size_mm.x, layout.cavity_size_mm.z) * 0.5
	var floor_um: int = _um(layout.get_floor_y_mm())
	var rim_um: int = _um(layout.get_rim_y_mm())
	var style: String = layout.params.corner_style
	var outline: Array[Vector2i] = make_outline(outer, layout.corner_r_mm, style)
	var cavity: Array[Vector2i] = make_outline(inner, layout.get_inner_corner_r_mm(), style)
	# How much of each side of the rectangle the corners take
	var outer_cut_um: int = get_corner_offsets_um(layout.corner_r_mm, style)[-1]
	var inner_cut_um: int = get_corner_offsets_um(layout.get_inner_corner_r_mm(), style)[-1]

	_add_face(Vector3.AXIS_Y, 0, -1, outline)
	_add_face(Vector3.AXIS_Y, rim_um, 1, outline, [cavity])
	for face: String in EnclosureLayout.SIDES:
		var out: Vector2 = EnclosureLayout.SIDES[face]
		var is_x: bool = absf(out.x) > 0.5
		var axis: Vector3.Axis = Vector3.AXIS_X if is_x else Vector3.AXIS_Z
		var side: int = roundi(out.x + out.y)
		var half_outer_um: int = _um(outer.y if is_x else outer.x) - outer_cut_um
		var half_inner_um: int = _um(inner.y if is_x else inner.x) - inner_cut_um
		var outer_um: int = side * _um(outer.x if is_x else outer.y)
		var inner_um: int = side * _um(inner.x if is_x else inner.y)
		var openings: Array[Array] = get_opening_rings(layout, face)
		_add_face(axis, outer_um, side, _make_rect_um(Vector2i(-half_outer_um, 0), Vector2i(half_outer_um, rim_um)), openings)
		_add_face(
			axis, inner_um, -side, _make_rect_um(Vector2i(-half_inner_um, floor_um), Vector2i(half_inner_um, rim_um)), openings
		)
		for opening: Array[Vector2i] in openings:
			_add_band(axis, outer_um, inner_um, side, opening)
	_add_corners(0, rim_um, outline)
	_add_corners(rim_um, floor_um, cavity)

	# The standoffs grow out of round holes in the inner floor, so they are one body with it
	var top_um: int = _um(layout.get_board_y_mm())
	var hole_um: int = _um(minf(MIN_SCREW_FLOOR_MM, layout.get_floor_y_mm()))
	var feet: Array[Array] = []
	for at_mm: Vector2 in layout.standoffs_mm:
		var foot: Array[Vector2i] = make_circle(at_mm, layout.params.standoff_outer_d_mm * 0.5)
		var hole: Array[Vector2i] = make_circle(at_mm, layout.params.standoff_hole_d_mm * 0.5)
		feet.append(foot)
		_add_band(Vector3.AXIS_Y, floor_um, top_um, 1, foot)
		_add_foot_top(top_um, foot, hole)
		_add_band(Vector3.AXIS_Y, top_um, hole_um, 1, hole)
		_add_face(Vector3.AXIS_Y, hole_um, 1, hole)
	_add_face(Vector3.AXIS_Y, floor_um, 1, cavity, feet)
	base_triangles_mm = _corners


func _build_lid(layout: EnclosureLayout) -> void:
	_corners = []
	var outer := Vector2(layout.outer_size_mm.x, layout.outer_size_mm.z) * 0.5
	var style: String = layout.params.corner_style
	var outline: Array[Vector2i] = make_outline(outer, layout.corner_r_mm, style)
	var top_um: int = _um(layout.outer_size_mm.y)
	var under_um: int = _um(layout.get_rim_y_mm())
	var openings: Array[Array] = get_opening_rings(layout, "top")
	for slot: Rect2 in get_vent_slots_mm(layout):
		openings.append(_make_rect(slot.position, slot.end))

	_add_face(Vector3.AXIS_Y, top_um, 1, outline, openings)
	_add_band(Vector3.AXIS_Y, top_um, under_um, -1, outline)
	for opening: Array[Vector2i] in openings:
		_add_band(Vector3.AXIS_Y, top_um, under_um, 1, opening)
	if layout.params.has_lid_lip():
		var lip := Vector2(layout.cavity_size_mm.x, layout.cavity_size_mm.z) * 0.5 - Vector2.ONE * layout.params.clearance_mm
		var lip_inside: Vector2 = lip - Vector2.ONE * EnclosureParams.LID_LIP_THICKNESS_MM
		var lip_outer: Array[Vector2i] = make_outline(lip, layout.get_lip_corner_r_mm(), style)
		var lip_inner: Array[Vector2i] = make_outline(lip_inside, layout.get_lip_inner_corner_r_mm(), style)
		var lip_um: int = _um(layout.get_rim_y_mm() - layout.params.lid_lip_height_mm)
		_add_face(Vector3.AXIS_Y, under_um, -1, outline, [lip_outer])
		_add_band(Vector3.AXIS_Y, under_um, lip_um, -1, lip_outer)
		_add_face(Vector3.AXIS_Y, lip_um, -1, lip_outer, [lip_inner])
		_add_band(Vector3.AXIS_Y, lip_um, under_um, -1, lip_inner)
		_add_face(Vector3.AXIS_Y, under_um, -1, lip_inner, openings)
	else:
		_add_face(Vector3.AXIS_Y, under_um, -1, outline, openings)
	lid_triangles_mm = _corners


## Rings of the openings in one face, all counter-clockwise, in µm: X by Y, Z by Y on the left and right, X by Z on the lid.
static func get_opening_rings(layout: EnclosureLayout, face: String) -> Array[Array]:
	var rings: Array[Array] = []
	for cutout: Dictionary in layout.cutouts:
		if cutout["face"] != face:
			continue
		var at_mm: Vector3 = cutout["pos_mm"]
		var middle := Vector2(at_mm.x, at_mm.z)
		if face == "front" or face == "back":
			middle = Vector2(at_mm.x, at_mm.y)
		elif face != "top":
			middle = Vector2(at_mm.z, at_mm.y)
		var size_mm: Vector2 = cutout.get("size_mm", Vector2.ONE * float(cutout.get("diameter_mm", 0.0)))
		# With the gap around it, so that of two areas that hold an opening the one with room for it is taken
		var needed: Rect2 = Rect2(middle - size_mm * 0.5, size_mm).grow(EDGE_GAP_MM)
		var safe: Rect2 = layout.get_safe_area_for(face, needed).grow(-EDGE_GAP_MM)
		if cutout["shape"] == "circle":
			var room: Vector2 = (middle - safe.position).min(safe.end - middle)
			rings.append(make_circle(middle, minf(float(cutout["diameter_mm"]) * 0.5, minf(room.x, room.y))))
		else:
			var half: Vector2 = size_mm * 0.5
			rings.append(_make_rect((middle - half).max(safe.position), (middle + half).min(safe.end)))
	return rings


# ---------------------------------------------------------------------------
# Rings, faces and bands
# ---------------------------------------------------------------------------
static func _make_rect(from_mm: Vector2, to_mm: Vector2) -> Array[Vector2i]:
	return _make_rect_um(Vector2i(_um(from_mm.x), _um(from_mm.y)), Vector2i(_um(to_mm.x), _um(to_mm.y)))


static func _make_rect_um(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	return [from, Vector2i(to.x, from.y), to, Vector2i(from.x, to.y)]


## The corners of a rectangle around the origin, seen from above, with its own corners cut off or rounded. Each of them has
## the same number of points, so that the sides of the box can be found again.
static func make_outline(half_mm: Vector2, corner_r_mm: float, corner_style: String) -> Array[Vector2i]:
	var half := Vector2i(_um(half_mm.x), _um(half_mm.y))
	var offsets: PackedInt32Array = get_corner_offsets_um(corner_r_mm, corner_style)
	var ring: Array[Vector2i] = []
	var rect: Array[Vector2i] = _make_rect_um(-half, half)
	for i: int in 4:
		var back: Vector2i = (rect[i - 1] - rect[i]).sign()
		var on: Vector2i = (rect[(i + 1) % 4] - rect[i]).sign()
		for j: int in offsets.size():
			ring.append(rect[i] + back * offsets[-1 - j] + on * offsets[j])
	return ring


## How far the points of a corner are from the side before it, from 0 to the length that the corner takes from that side.
## Backwards it is the same for the side after it. [0] for a sharp corner.
##
## The strips of the corner touch the arc with this radius from outside. So two corners around the same middle are exactly
## as far apart as their radii, for one strip (a chamfer) as well as for many.
static func get_corner_offsets_um(corner_r_mm: float, corner_style: String) -> PackedInt32Array:
	if corner_style == EnclosureParams.CORNER_SHARP or corner_r_mm < MIN_CORNER_R_MM:
		return [0]
	var strips: int = 1
	if corner_style == EnclosureParams.CORNER_FILLET and corner_r_mm >= MIN_FILLET_R_MM:
		strips = FILLET_SEGMENTS
	var half_step: float = PI / 4.0 / (strips + 1)
	var offsets: PackedInt32Array = []
	for i: int in strips + 1:
		offsets.append(_um(corner_r_mm * (1.0 - cos(half_step * (2 * i + 1)) / cos(half_step))))
	return offsets


static func make_circle(middle_mm: Vector2, radius_mm: float) -> Array[Vector2i]:
	var ring: Array[Vector2i] = []
	for i: int in CIRCLE_SEGMENTS:
		var angle: float = TAU * i / CIRCLE_SEGMENTS
		ring.append(Vector2i(_um(middle_mm.x + cos(angle) * radius_mm), _um(middle_mm.y + sin(angle) * radius_mm)))
	return ring


## Corner of a ring on a plane across `axis`: X / Y in front and back, Z / Y on the left and right, X / Z on floor
## and lid.
static func _to_mm(axis: Vector3.Axis, at_um: int, point: Vector2i) -> Vector3:
	match axis:
		Vector3.AXIS_X:
			return Vector3(at_um / UM_PER_MM, point.y / UM_PER_MM, point.x / UM_PER_MM)
		Vector3.AXIS_Y:
			return Vector3(point.x / UM_PER_MM, at_um / UM_PER_MM, point.y / UM_PER_MM)
	return Vector3(point.x / UM_PER_MM, point.y / UM_PER_MM, at_um / UM_PER_MM)


## A counter-clockwise ring looks clockwise from the positive side of X and Y, because of the order of its axes.
static func _is_mirrored(axis: Vector3.Axis, side: int) -> bool:
	return (side > 0) != (axis == Vector3.AXIS_Z)


func _add_triangle(a: Vector3, b: Vector3, c: Vector3, mirrored: bool) -> void:
	_corners.append(a)
	_corners.append(c if mirrored else b)
	_corners.append(b if mirrored else c)


## A flat face across `axis` with the outside of the solid on its positive (1) or negative (-1) side.
func _add_face(
	axis: Vector3.Axis, at_um: int, side: int, outline: Array[Vector2i], holes: Array[Array] = []
) -> void:
	var points: Array[Vector2i] = PolygonTriangulator.triangulate(outline, holes)
	if points.is_empty():
		push_error("EnclosureMeshBuilder: a face with %d holes cannot be triangulated" % holes.size())
	var mirrored: bool = _is_mirrored(axis, side)
	for i: int in range(0, points.size(), 3):
		_add_triangle(
			_to_mm(axis, at_um, points[i]), _to_mm(axis, at_um, points[i + 1]), _to_mm(axis, at_um, points[i + 2]), mirrored
		)


## The top of a standoff. For a few pairs of diameters three of its corners are on one line within a fraction of 0.001 mm, and
## PolygonTriangulator then leaves triangles without an area. Strips between the two circles have none.
func _add_foot_top(at_um: int, foot: Array[Vector2i], hole: Array[Vector2i]) -> void:
	var points: Array[Vector2i] = PolygonTriangulator.triangulate(foot, [hole])
	var is_sound: bool = not points.is_empty()
	for i: int in range(0, points.size(), 3):
		is_sound = is_sound and PolygonTriangulator.get_double_area(points.slice(i, i + 3)) > MIN_DOUBLE_AREA_UM2
	if is_sound:
		_add_face(Vector3.AXIS_Y, at_um, 1, foot, [hole])
		return
	for i: int in foot.size():
		_add_face(Vector3.AXIS_Y, at_um, 1, [foot[i - 1], foot[i], hole[i], hole[i - 1]] as Array[Vector2i])


## The wall that follows a ring from one plane to another. `side` is that of the face at `from_um` which has the
## ring as a hole; where the ring is the outline of that face, it is the opposite.
func _add_band(axis: Vector3.Axis, from_um: int, to_um: int, side: int, ring: Array[Vector2i]) -> void:
	var mirrored: bool = _is_mirrored(axis, side)
	for i: int in ring.size():
		_add_strip(axis, from_um, to_um, ring[i - 1], ring[i], mirrored)


## The upright strips in the four corners of an outline from make_outline(). They look outward when it goes up, and inward
## when it goes down.
func _add_corners(from_um: int, to_um: int, ring: Array[Vector2i]) -> void:
	@warning_ignore("integer_division")
	var points: int = ring.size() / 4
	for i: int in ring.size():
		if i % points != 0:
			_add_strip(Vector3.AXIS_Y, from_um, to_um, ring[i - 1], ring[i], _is_mirrored(Vector3.AXIS_Y, 1))


func _add_strip(axis: Vector3.Axis, from_um: int, to_um: int, from: Vector2i, to: Vector2i, mirrored: bool) -> void:
	var a: Vector3 = _to_mm(axis, from_um, from)
	var b: Vector3 = _to_mm(axis, from_um, to)
	var c: Vector3 = _to_mm(axis, to_um, to)
	var d: Vector3 = _to_mm(axis, to_um, from)
	_add_triangle(a, b, c, mirrored)
	_add_triangle(a, c, d, mirrored)
