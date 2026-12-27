class_name StudioProxy
extends Node3D
## One shape of the Enclosure Studio, drawn as it is, without cutting: a body and lines along its edges. Ready within a
## fraction of what the closed solids take, so it stands in for them while something is dragged. A hole always shows itself
## this way, since nothing of it is in the solids.
##
## Only meshes, no colliders. StudioRay finds the shape.

## A hole can be seen through what it cuts.
const HOLE_FILL := Color(0.80, 0.40, 0.08, 0.10)
const HOLE_LINES := Color(0.80, 0.42, 0.08, 0.75)
## Lines of the selected shape.
const SELECTED_SOLID := Color(0.78, 0.60, 0.24, 0.90)
const SELECTED_HOLE := Color(0.80, 0.58, 0.40, 0.95)
## Lines of round shapes that only help to see how they are curved.
const UPRIGHTS: int = 4
const DOME_RINGS: Array[float] = [30.0, 60.0]

var _body := MeshInstance3D.new()
var _lines := MeshInstance3D.new()
## What the meshes were made from.
var _made_from: Array = []


func _init() -> void:
	_body.name = "Body"
	_lines.name = "Lines"
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_body)
	add_child(_lines)


## Puts the proxy where the shape is, `lift_mm` higher. The meshes are only made again when the shape itself has changed, so
## moving and turning cost nothing.
func show_shape(shape: StudioShape, lift_mm: float = 0.0) -> void:
	transform = Transform3D(shape.get_basis(), Units.mm_vec(shape.pos_mm + Vector3(0.0, lift_mm, 0.0)))
	var form: Array = [
		shape.primitive, shape.size_mm, shape.corner_radius_mm, shape.wall_thickness_mm, shape.segments,
	]
	if form == _made_from:
		return
	_made_from = form
	var upright: StudioShape = shape.duplicate_shape()
	upright.pos_mm = Vector3.ZERO
	upright.rot_deg = Vector3.ZERO
	_body.mesh = EnclosureMeshBuilder.to_array_mesh(CsgEnclosureBuilder.make_triangles(upright))
	_lines.mesh = _make_line_mesh(make_lines(shape))


func set_look(body: Material, lines: Material, casts_shadow: bool) -> void:
	_body.visible = body != null
	_body.material_override = body
	_body.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	_lines.visible = lines != null
	_lines.material_override = lines


func get_body() -> MeshInstance3D:
	return _body


func get_lines() -> MeshInstance3D:
	return _lines


## Lines that are seen through everything.
static func make_overlay_line_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = EnclosurePreview.make_line_material(color)
	material.no_depth_test = true
	return material


# ---------------------------------------------------------------------------
# Lines, as pairs of points in mm around the middle of the shape
# ---------------------------------------------------------------------------
static func make_lines(shape: StudioShape) -> PackedVector3Array:
	var half: Vector3 = shape.size_mm * 0.5
	var lines: PackedVector3Array = []
	match shape.primitive:
		StudioShape.BOX:
			_add_box(lines, half)
		StudioShape.ROUNDED_BOX:
			_add_rounded_box(lines, half, shape.corner_radius_mm)
		StudioShape.CYLINDER:
			_add_round(lines, half, Vector2(half.x, half.z), shape.segments)
		StudioShape.TUBE:
			_add_round(lines, half, Vector2(half.x, half.z), shape.segments)
			_add_round(lines, half, Vector2(half.x, half.z) - Vector2.ONE * shape.wall_thickness_mm, shape.segments)
		StudioShape.WEDGE:
			for x: float in [-half.x, half.x]:
				_add_path(lines, [
					Vector3(x, -half.y, -half.z), Vector3(x, half.y, -half.z), Vector3(x, -half.y, half.z), Vector3(x, -half.y, -half.z),
				])
			for at: Vector2 in [Vector2(-half.y, -half.z), Vector2(half.y, -half.z), Vector2(-half.y, half.z)]:
				_add_path(lines, [Vector3(-half.x, at.x, at.y), Vector3(half.x, at.x, at.y)])
		StudioShape.DOME:
			var tall := Vector3(half.x, half.y * 2.0, half.z)
			var foot := Vector3(0.0, -half.y, 0.0)
			_add_arc(lines, foot, Vector3(tall.x, 0.0, 0.0), Vector3(0.0, 0.0, tall.z), TAU, shape.segments)
			for deg: float in DOME_RINGS:
				var share: float = cos(deg_to_rad(deg))
				var ring := foot + Vector3(0.0, tall.y * sin(deg_to_rad(deg)), 0.0)
				_add_arc(lines, ring, Vector3(tall.x * share, 0.0, 0.0), Vector3(0.0, 0.0, tall.z * share), TAU, shape.segments)
			for side: Vector3 in [Vector3(tall.x, 0.0, 0.0), Vector3(0.0, 0.0, tall.z)]:
				_add_arc(lines, foot, side, Vector3(0.0, tall.y, 0.0), PI, shape.segments)
	return lines


static func _add_path(lines: PackedVector3Array, path: PackedVector3Array) -> void:
	for i: int in range(1, path.size()):
		lines.append(path[i - 1])
		lines.append(path[i])


## Part of an ellipse from `u` toward `v`.
static func _add_arc(lines: PackedVector3Array, middle: Vector3, u: Vector3, v: Vector3, angle: float, steps: int) -> void:
	var path: PackedVector3Array = []
	for i: int in steps + 1:
		path.append(middle + u * cos(angle * i / steps) + v * sin(angle * i / steps))
	_add_path(lines, path)


static func _add_box(lines: PackedVector3Array, half: Vector3) -> void:
	for axis: int in 3:
		var along := Vector3.ZERO
		along[axis] = half[axis]
		for corner: int in 4:
			var side := Vector3.ZERO
			side[(axis + 1) % 3] = half[(axis + 1) % 3] * (1.0 if corner & 1 else -1.0)
			side[(axis + 2) % 3] = half[(axis + 2) % 3] * (1.0 if corner & 2 else -1.0)
			_add_path(lines, [side - along, side + along])


## The outlines of the six flat faces, and around each corner the arcs between them.
static func _add_rounded_box(lines: PackedVector3Array, half: Vector3, radius: float) -> void:
	var core: Vector3 = half - Vector3.ONE * radius
	for axis: int in 3:
		var u: int = (axis + 1) % 3
		var v: int = (axis + 2) % 3
		for corner: int in 4:
			var middle := Vector3.ZERO
			middle[u] = core[u] * (1.0 if corner & 1 else -1.0)
			middle[v] = core[v] * (1.0 if corner & 2 else -1.0)
			var out_u := Vector3.ZERO
			var out_v := Vector3.ZERO
			out_u[u] = radius * signf(middle[u])
			out_v[v] = radius * signf(middle[v])
			var along := Vector3.ZERO
			along[axis] = core[axis]
			for out: Vector3 in [out_u, out_v]:
				_add_path(lines, [middle + out - along, middle + out + along])
			for end: Vector3 in [-along, along]:
				_add_arc(lines, middle + end, out_u, out_v, PI * 0.5, 6)


static func _add_round(lines: PackedVector3Array, half: Vector3, radii: Vector2, steps: int) -> void:
	for y: float in [-half.y, half.y]:
		_add_arc(lines, Vector3(0.0, y, 0.0), Vector3(radii.x, 0.0, 0.0), Vector3(0.0, 0.0, radii.y), TAU, steps)
	for i: int in UPRIGHTS:
		var at: Vector2 = Vector2.from_angle(TAU * (i + 0.5) / UPRIGHTS) * radii
		_add_path(lines, [Vector3(at.x, -half.y, at.y), Vector3(at.x, half.y, at.y)])


static func _make_line_mesh(lines_mm: PackedVector3Array) -> ArrayMesh:
	var points: PackedVector3Array = []
	for point: Vector3 in lines_mm:
		points.append(Units.mm_vec(point))
	return EnclosureGhost.make_mesh(Mesh.PRIMITIVE_LINES, points)
