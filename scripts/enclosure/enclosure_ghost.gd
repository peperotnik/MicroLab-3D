class_name EnclosureGhost
extends Node3D
## A light stand-in for the box while its size or its openings change: see-through walls, the outlines of the box, the
## standoffs and the lip, and the outline of every opening. It is exact but without cut openings, so it is ready within a
## fraction of a millisecond, where the closed solids of EnclosureMeshBuilder take 10 to 75 ms.
##
## Only drawn by EnclosurePreview until the solids are up to date. Coordinates are those of the layout.

const STANDOFF_SIDES: int = 12
const CIRCLE_SIDES: int = 24
## The outlines of the openings are this far in front of their face, so that they do not flicker.
const OUTLINE_GAP_MM: float = 0.15
## The opening of the part that is being dragged.
const ACTIVE_COLOR := Color(0.90, 0.62, 0.16, 0.95)

var _base := MeshInstance3D.new()
var _lid := MeshInstance3D.new()
var _base_lines := MeshInstance3D.new()
var _lid_lines := MeshInstance3D.new()
## Openings of the part that is being dragged, on the base and on the lid.
var _active_base := MeshInstance3D.new()
var _active_lid := MeshInstance3D.new()

## What is being built: corners and normals of triangles, and ends of lines, in Godot units.
var _points: PackedVector3Array = []
var _normals: PackedVector3Array = []
var _lines: PackedVector3Array = []


func _init() -> void:
	name = "EnclosureGhost"
	add_child(_base)
	add_child(_lid)
	_base.add_child(_base_lines)
	_base.add_child(_active_base)
	_lid.add_child(_lid_lines)
	_lid.add_child(_active_lid)
	for part: MeshInstance3D in [_base, _lid, _base_lines, _lid_lines, _active_base, _active_lid]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for lines: MeshInstance3D in [_base_lines, _lid_lines]:
		lines.material_override = EnclosurePreview.make_line_material(EnclosurePreview.EDGE_COLOR)
	for lines: MeshInstance3D in [_active_base, _active_lid]:
		lines.material_override = EnclosurePreview.make_line_material(ACTIVE_COLOR)


## `lid_lift_mm` is the height of an exploded lid.
func set_look(base_color: Color, lid_color: Color, has_lid: bool, lid_lift_mm: float) -> void:
	_base.material_override = EnclosurePreview.make_material(base_color, true)
	_lid.material_override = EnclosurePreview.make_material(lid_color, true)
	_lid.visible = has_lid
	_lid.position.y = Units.mm(lid_lift_mm)


## Draws a layout. The openings of `active_id`, an instance ID or "", stand out.
func show_layout(layout: EnclosureLayout, active_id: String = "") -> void:
	var style: String = layout.params.corner_style
	var outer := Vector2(layout.outer_size_mm.x, layout.outer_size_mm.z) * 0.5
	var inner := Vector2(layout.cavity_size_mm.x, layout.cavity_size_mm.z) * 0.5
	var outline: PackedVector2Array = _make_ring(outer, layout.corner_r_mm, style)
	var cavity: PackedVector2Array = _make_ring(inner, layout.get_inner_corner_r_mm(), style)
	var floor_y: float = Units.mm(layout.get_floor_y_mm())
	var board_y: float = Units.mm(layout.get_board_y_mm())
	var rim_y: float = Units.mm(layout.get_rim_y_mm())
	var top_y: float = Units.mm(layout.outer_size_mm.y)

	_add_walls(outline, 0.0, rim_y, 1.0)
	_add_walls(cavity, floor_y, rim_y, -1.0)
	_add_lid_face(cavity, floor_y)
	for at_mm: Vector2 in layout.standoffs_mm:
		var foot: PackedVector2Array = _make_circle(Units.mm_vec2(at_mm), Units.mm(layout.params.standoff_outer_d_mm * 0.5), STANDOFF_SIDES)
		_add_walls(foot, floor_y, board_y, 1.0)
		_add_lid_face(foot, board_y)
		_add_loop(foot, board_y)
	for y: float in [0.0, rim_y]:
		_add_loop(outline, y)
	for y: float in [floor_y, rim_y]:
		_add_loop(cavity, y)
	_add_uprights(outline, 0.0, rim_y, style)
	var active: PackedVector3Array = _add_openings(layout, false, active_id)
	_finish(_base, _base_lines, _active_base, active)

	_add_walls(outline, rim_y, top_y, 1.0)
	_add_lid_face(outline, top_y)
	_add_loop(outline, top_y)
	_add_loop(outline, rim_y)
	_add_uprights(outline, rim_y, top_y, style)
	if layout.params.has_lid_lip():
		var lip: PackedVector2Array = _make_ring(inner - Vector2.ONE * layout.params.clearance_mm, layout.get_lip_corner_r_mm(), style)
		_add_loop(lip, rim_y - Units.mm(layout.params.lid_lip_height_mm))
	active = _add_openings(layout, true, active_id)
	_finish(_lid, _lid_lines, _active_lid, active)


# ---------------------------------------------------------------------------
# Rings in Godot units
# ---------------------------------------------------------------------------
static func _make_ring(half_mm: Vector2, corner_r_mm: float, style: String) -> PackedVector2Array:
	var ring: PackedVector2Array = []
	for point: Vector2i in EnclosureMeshBuilder.make_outline(half_mm, corner_r_mm, style):
		ring.append(Units.mm_vec2(Vector2(point) / EnclosureMeshBuilder.UM_PER_MM))
	return ring


static func _make_circle(middle: Vector2, radius: float, sides: int) -> PackedVector2Array:
	var ring: PackedVector2Array = []
	for i: int in sides:
		ring.append(middle + Vector2.from_angle(TAU * i / sides) * radius)
	return ring


# ---------------------------------------------------------------------------
# Building. Triangles are clockwise from the side that is seen, as Godot draws them
# ---------------------------------------------------------------------------
## Upright walls along a ring, seen from outside of it (`side` 1.0) or from inside (-1.0).
func _add_walls(ring: PackedVector2Array, from_y: float, to_y: float, side: float) -> void:
	var a: Vector2 = ring[-1]
	for b: Vector2 in ring:
		var out: Vector2 = (b - a).orthogonal() * -side
		var normal := Vector3(-out.x, 0.0, -out.y).normalized()
		var left: Vector2 = a if side > 0.0 else b
		var right: Vector2 = b if side > 0.0 else a
		_add_triangle(Vector3(left.x, from_y, left.y), Vector3(right.x, from_y, right.y), Vector3(right.x, to_y, right.y), normal)
		_add_triangle(Vector3(left.x, from_y, left.y), Vector3(right.x, to_y, right.y), Vector3(left.x, to_y, left.y), normal)
		a = b


## A level face that is seen from above.
func _add_lid_face(ring: PackedVector2Array, y: float) -> void:
	for i: int in range(2, ring.size()):
		_add_triangle(
			Vector3(ring[0].x, y, ring[0].y), Vector3(ring[i - 1].x, y, ring[i - 1].y), Vector3(ring[i].x, y, ring[i].y), Vector3.UP
		)


func _add_triangle(a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	_points.append(a)
	_points.append(b)
	_points.append(c)
	_normals.append(normal)
	_normals.append(normal)
	_normals.append(normal)


func _add_loop(ring: PackedVector2Array, y: float) -> void:
	var a: Vector2 = ring[-1]
	for b: Vector2 in ring:
		_lines.append(Vector3(a.x, y, a.y))
		_lines.append(Vector3(b.x, y, b.y))
		a = b


## The upright edges of sharp and chamfered corners. A fillet has none.
func _add_uprights(ring: PackedVector2Array, from_y: float, to_y: float, style: String) -> void:
	if style == EnclosureParams.CORNER_FILLET:
		return
	for point: Vector2 in ring:
		_lines.append(Vector3(point.x, from_y, point.y))
		_lines.append(Vector3(point.x, to_y, point.y))


## Adds the outlines of the openings in the lid or the walls, and returns those of the active part.
func _add_openings(layout: EnclosureLayout, is_lid: bool, active_id: String) -> PackedVector3Array:
	var active: PackedVector3Array = []
	for cutout: Dictionary in layout.cutouts:
		var face: String = cutout["face"]
		if (face == "top") != is_lid:
			continue
		var is_active: bool = not active_id.is_empty() and cutout["instance_ids"].has(active_id)
		if is_active:
			active.append_array(make_opening_outline(cutout))
		else:
			_lines.append_array(make_opening_outline(cutout))
	return active


## The outline of an entry of EnclosureLayout.cutouts just in front of its face, as pairs of points in Godot units.
static func make_opening_outline(cutout: Dictionary) -> PackedVector3Array:
	var basis: Basis = PanelMount.get_face_basis(cutout["face"])
	var middle: Vector3 = Units.mm_vec((cutout["pos_mm"] as Vector3) + basis.y * OUTLINE_GAP_MM)
	var ring: PackedVector2Array
	if cutout["shape"] == "circle":
		ring = _make_circle(Vector2.ZERO, Units.mm(float(cutout["diameter_mm"]) * 0.5), CIRCLE_SIDES)
	else:
		var half: Vector2 = Units.mm_vec2(cutout["size_mm"]) * 0.5
		ring = [-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)]
	var lines: PackedVector3Array = []
	var a: Vector2 = ring[-1]
	for b: Vector2 in ring:
		lines.append(middle + basis.x * a.x + basis.z * a.y)
		lines.append(middle + basis.x * b.x + basis.z * b.y)
		a = b
	return lines


func _finish(
	body: MeshInstance3D, outlines: MeshInstance3D, active_outlines: MeshInstance3D, active: PackedVector3Array
) -> void:
	body.mesh = make_mesh(Mesh.PRIMITIVE_TRIANGLES, _points, _normals)
	outlines.mesh = make_mesh(Mesh.PRIMITIVE_LINES, _lines)
	active_outlines.mesh = make_mesh(Mesh.PRIMITIVE_LINES, active)
	_points = []
	_normals = []
	_lines = []


static func make_mesh(primitive: Mesh.PrimitiveType, points: PackedVector3Array, normals: PackedVector3Array = []) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if points.is_empty():
		return mesh
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	if not normals.is_empty():
		arrays[Mesh.ARRAY_NORMAL] = normals
	mesh.add_surface_from_arrays(primitive, arrays)
	return mesh
