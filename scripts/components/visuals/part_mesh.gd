class_name PartMesh
extends RefCounted
## Builds the detailed models of parts out of simple solids. Everything added with the same material ends
## up in one surface of one ArrayMesh, so a board with hundreds of details is still one node.
## All sizes and positions are in mm and are converted once, in commit(). No colliders, no UVs.

## Flat markings float this far above the face they are printed on, so that they never z-fight.
const MARK_OFFSET_MM: float = 0.04
const TEXT_FONT_SIZE: int = 32
## Curves of letters in font pixels per step. The letters are at most a few mm high.
const TEXT_CURVE_STEP: float = 1.0
## Small text needs heavier strokes, like real silkscreen. Each letter is drawn twice, this share of its
## height apart, because TextMesh cannot triangulate an emboldened font without errors.
const TEXT_STROKE_SHARE: float = 0.05
const SMOOTH_CORNER_DEG: float = 35.0

class Surface:
	extends RefCounted
	var vertices_mm := PackedVector3Array()
	var normals := PackedVector3Array()


## Finished models by part, shared by all its instances and ghosts.
static var _models: Dictionary = {}

## Applied to everything that is added, in mm. Set it to place or turn a group.
var at: Transform3D = Transform3D.IDENTITY

## Material -> Surface.
var _surfaces: Dictionary = {}


## Adds the model of a part to `parent`: "BodyMesh", and "Silkscreen" without shadows. `draw` gets both as
## empty PartMesh objects and runs only for the first part of its kind. A mesh that stays empty gets no node.
static func add_model(parent: Node3D, data: ComponentData, draw: Callable, body_name: String = "BodyMesh") -> void:
	var key: int = [data.id, data.dimensions_mm, data.pins].hash()
	if not _models.has(key):
		var body := PartMesh.new()
		var silk := PartMesh.new()
		draw.call(body, silk)
		_models[key] = [body.commit(), silk.commit()]
	var meshes: Array = _models[key]
	if (meshes[0] as ArrayMesh).get_surface_count() > 0:
		add_node(parent, body_name, meshes[0])
	if (meshes[1] as ArrayMesh).get_surface_count() > 0:
		add_node(parent, "Silkscreen", meshes[1]).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Adds a piece of a part that needs a node of its own, because it moves or changes its material. `draw`
## gets an empty PartMesh and runs only for the first part of its kind; all copies share the mesh.
static func add_piece(
	parent: Node3D, data: ComponentData, node_name: String, draw: Callable, material: Material = null
) -> MeshInstance3D:
	var key: int = [data.id, data.dimensions_mm, data.pins, node_name].hash()
	if not _models.has(key):
		var piece := PartMesh.new()
		draw.call(piece)
		_models[key] = piece.commit()
	var node: MeshInstance3D = add_node(parent, node_name, _models[key])
	node.material_override = material
	return node


static func add_node(parent: Node3D, node_name: String, mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	parent.add_child(node)
	return node


func commit() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for material: Material in _surfaces:
		var vertices := PackedVector3Array()
		for vertex_mm: Vector3 in (_surfaces[material] as Surface).vertices_mm:
			vertices.append(Units.mm_vec(vertex_mm))
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = (_surfaces[material] as Surface).normals
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return mesh


# ---------------------------------------------------------------------------
# Solids
# ---------------------------------------------------------------------------
## For `at`: turns what is built upright so that it points along +X from `origin_mm`. Local X becomes the height.
static func along_x(origin_mm: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK), origin_mm)


## A box with optional 45 degree edges.
func box(material: Material, size_mm: Vector3, center_mm: Vector3, bevel_mm: float = 0.0) -> void:
	var half: Vector3 = size_mm * 0.5
	var flat: Vector3 = half - Vector3.ONE * bevel_mm
	for i: int in 3:
		var j: int = (i + 1) % 3
		var k: int = (i + 2) % 3
		for si: float in [-1.0, 1.0]:
			var face: Array[Vector3] = []
			for signs: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				face.append(center_mm + _on_axes(i, si * half[i], j, signs.x * flat[j], k, signs.y * flat[k]))
			_quad(material, face, _on_axes(i, si, j, 0.0, k, 0.0))
			if bevel_mm <= 0.0:
				continue
			for sj: float in [-1.0, 1.0]:
				_quad(material, [
					center_mm + _on_axes(i, si * half[i], j, sj * flat[j], k, -flat[k]),
					center_mm + _on_axes(i, si * half[i], j, sj * flat[j], k, flat[k]),
					center_mm + _on_axes(i, si * flat[i], j, sj * half[j], k, flat[k]),
					center_mm + _on_axes(i, si * flat[i], j, sj * half[j], k, -flat[k]),
				], _on_axes(i, si, j, sj, k, 0.0).normalized())
	if bevel_mm <= 0.0:
		return
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var out := Vector3(sx, sy, sz)
				var normal: Vector3 = out.normalized()
				_triangle(
					material,
					center_mm + out * Vector3(half.x, flat.y, flat.z),
					center_mm + out * Vector3(flat.x, half.y, flat.z),
					center_mm + out * Vector3(flat.x, flat.y, half.z),
					normal, normal, normal
				)


## An upright cylinder with an optional 45 degree upper edge.
func cylinder(
	material: Material, radius_mm: float, height_mm: float, center_mm: Vector3,
	bevel_mm: float = 0.0, sides: int = 24
) -> void:
	var profile := PackedVector2Array([Vector2.ZERO, Vector2(radius_mm, 0.0)])
	if bevel_mm > 0.0:
		profile.append(Vector2(radius_mm, height_mm - bevel_mm))
	profile.append(Vector2(radius_mm - bevel_mm, height_mm))
	profile.append(Vector2(0.0, height_mm))
	lathe(material, profile, center_mm - Vector3(0.0, height_mm * 0.5, 0.0), sides)


## A pipe or a flat ring.
func ring(
	material: Material, outer_mm: float, inner_mm: float, height_mm: float, base_mm: Vector3, sides: int = 24
) -> void:
	lathe(material, PackedVector2Array([
		Vector2(inner_mm, 0.0), Vector2(outer_mm, 0.0), Vector2(outer_mm, height_mm),
		Vector2(inner_mm, height_mm), Vector2(inner_mm, 0.0),
	]), base_mm, sides)


## Turns a profile of (radius, height) points around the vertical through `base_mm`. The outside is on the
## right of the path, so go from the bottom outward, up, and back in. `faceted` keeps the sides flat.
func lathe(
	material: Material, profile_mm: PackedVector2Array, base_mm: Vector3, sides: int = 24, faceted: bool = false
) -> void:
	for step: int in sides:
		var angle_a: float = TAU * step / sides
		var angle_b: float = TAU * (step + 1) / sides
		var dir_a := Vector3(cos(angle_a), 0.0, sin(angle_a))
		var dir_b := Vector3(cos(angle_b), 0.0, sin(angle_b))
		var normal_dir_a: Vector3 = (dir_a + dir_b).normalized() if faceted else dir_a
		var normal_dir_b: Vector3 = normal_dir_a if faceted else dir_b
		for i: int in profile_mm.size() - 1:
			var low: Vector2 = profile_mm[i]
			var high: Vector2 = profile_mm[i + 1]
			var slope: Vector2 = (high - low).normalized()
			var normal_a: Vector3 = (normal_dir_a * slope.y + Vector3.DOWN * slope.x).normalized()
			var normal_b: Vector3 = (normal_dir_b * slope.y + Vector3.DOWN * slope.x).normalized()
			var low_a: Vector3 = base_mm + dir_a * low.x + Vector3.UP * low.y
			var low_b: Vector3 = base_mm + dir_b * low.x + Vector3.UP * low.y
			var high_a: Vector3 = base_mm + dir_a * high.x + Vector3.UP * high.y
			var high_b: Vector3 = base_mm + dir_b * high.x + Vector3.UP * high.y
			if low.x > 0.0:
				_triangle(material, low_a, low_b, high_b if high.x > 0.0 else high_a, normal_a, normal_b, normal_b)
			if high.x > 0.0:
				_triangle(material, low_a, high_b, high_a, normal_a, normal_b, normal_a)


## A smooth half ball on top of `base_mm`.
func dome(material: Material, radius_mm: float, base_mm: Vector3, sides: int = 24, rings: int = 6) -> void:
	var point := func(ring_index: int, side: int) -> Vector3:
		var rise: float = PI * 0.5 * ring_index / rings
		var turn: float = TAU * side / sides
		return Vector3(cos(turn) * cos(rise), sin(rise), sin(turn) * cos(rise))
	for i: int in rings:
		for side: int in sides:
			var a: Vector3 = point.call(i, side)
			var b: Vector3 = point.call(i, side + 1)
			var c: Vector3 = point.call(i + 1, side + 1)
			var d: Vector3 = point.call(i + 1, side)
			_triangle(material, base_mm + a * radius_mm, base_mm + b * radius_mm, base_mm + c * radius_mm, a, b, c)
			if i < rings - 1:
				_triangle(material, base_mm + a * radius_mm, base_mm + c * radius_mm, base_mm + d * radius_mm, a, c, d)


## An upright block with a rounded rectangle as its outline (X, Z), smooth around the corners. The bevel is
## on both ends. With `wall_mm` it is a pipe that is open at both ends.
func rounded(
	material: Material, size_mm: Vector2, radius_mm: float, height_mm: float, base_mm: Vector3,
	bevel_mm: float = 0.0, wall_mm: float = 0.0
) -> void:
	var outline: Array = _rounded_outline(size_mm, radius_mm)
	var points: PackedVector2Array = outline[0]
	var normals: PackedVector2Array = outline[1]
	for i: int in points.size():
		var j: int = (i + 1) % points.size()
		var out_a := Vector3(normals[i].x, 0.0, normals[i].y)
		var out_b := Vector3(normals[j].x, 0.0, normals[j].y)
		var a: Vector3 = base_mm + Vector3(points[i].x, 0.0, points[i].y)
		var b: Vector3 = base_mm + Vector3(points[j].x, 0.0, points[j].y)
		var low := Vector3(0.0, bevel_mm, 0.0)
		var high := Vector3(0.0, height_mm - bevel_mm, 0.0)
		curved_quad(material, a + low, b + low, b + high, a + high, out_a, out_b)
		for end: float in [0.0, 1.0]:
			var up: Vector3 = Vector3.UP if end > 0.0 else Vector3.DOWN
			var rim := Vector3(0.0, height_mm * end, 0.0)
			var inset_mm: float = maxf(bevel_mm, wall_mm)
			var in_a: Vector3 = a - out_a * inset_mm + rim
			var in_b: Vector3 = b - out_b * inset_mm + rim
			if bevel_mm > 0.0:
				var edge: Vector3 = high if end > 0.0 else low
				curved_quad(
					material, a + edge, b + edge, in_b, in_a, (out_a + up).normalized(), (out_b + up).normalized()
				)
			elif wall_mm > 0.0:
				curved_quad(material, a + rim, b + rim, in_b, in_a, up, up)
			if wall_mm <= 0.0:
				_triangle(material, base_mm + rim, in_a, in_b, up, up, up)
		if wall_mm > 0.0:
			var floor_a: Vector3 = a - out_a * wall_mm
			var floor_b: Vector3 = b - out_b * wall_mm
			var top := Vector3(0.0, height_mm, 0.0)
			curved_quad(material, floor_a, floor_b, floor_b + top, floor_a + top, -out_a, -out_b)


## An upright block with any outline (X, Z), without holes in it. Corners flatter than SMOOTH_CORNER_DEG are
## shaded round, so an arc of short steps looks smooth next to a sharp edge. The bevel is on the upper end.
func prism(
	material: Material, outline_mm: PackedVector2Array, height_mm: float, base_mm: Vector3, bevel_mm: float = 0.0
) -> void:
	var points: PackedVector2Array = outline_mm.duplicate()
	if Geometry2D.is_polygon_clockwise(points):
		points.reverse()
	var count: int = points.size()
	var out := PackedVector2Array()
	for i: int in count:
		out.append((points[(i + 1) % count] - points[i]).orthogonal().normalized())
	# Of each edge: the normals at its two ends, and the inset corner at its start
	var starts := PackedVector2Array()
	var ends := PackedVector2Array()
	var inner := PackedVector2Array()
	starts.resize(count)
	ends.resize(count)
	inner.resize(count)
	for i: int in count:
		var before: int = posmod(i - 1, count)
		var middle: Vector2 = (out[before] + out[i]).normalized()
		var is_smooth: bool = out[before].dot(out[i]) > cos(deg_to_rad(SMOOTH_CORNER_DEG))
		starts[i] = middle if is_smooth else out[i]
		ends[before] = middle if is_smooth else out[before]
		inner[i] = points[i] - middle * (bevel_mm / maxf(middle.dot(out[i]), 0.3))
	var side := Vector3(0.0, height_mm - bevel_mm, 0.0)
	var top := Vector3(0.0, height_mm, 0.0)
	for i: int in count:
		var j: int = (i + 1) % count
		var a: Vector3 = base_mm + Vector3(points[i].x, 0.0, points[i].y)
		var b: Vector3 = base_mm + Vector3(points[j].x, 0.0, points[j].y)
		var normal_a := Vector3(starts[i].x, 0.0, starts[i].y)
		var normal_b := Vector3(ends[i].x, 0.0, ends[i].y)
		curved_quad(material, a, b, b + side, a + side, normal_a, normal_b)
		if bevel_mm > 0.0:
			curved_quad(
				material, a + side, b + side, base_mm + top + Vector3(inner[j].x, 0.0, inner[j].y),
				base_mm + top + Vector3(inner[i].x, 0.0, inner[i].y),
				(normal_a + Vector3.UP).normalized(), (normal_b + Vector3.UP).normalized()
			)
	for face: Array in [[points, Vector3.ZERO, Vector3.DOWN], [inner, top, Vector3.UP]]:
		var corners: PackedVector2Array = face[0]
		var indices: PackedInt32Array = Geometry2D.triangulate_polygon(corners)
		if indices.is_empty():
			push_error("The outline of a prism crosses itself, or its bevel is too wide.")
		for i: int in range(0, indices.size(), 3):
			var flat: Array[Vector3] = []
			for j: int in 3:
				var corner: Vector2 = corners[indices[i + j]]
				flat.append(base_mm + (face[1] as Vector3) + Vector3(corner.x, 0.0, corner.y))
			_triangle(material, flat[0], flat[1], flat[2], face[2], face[2], face[2])


## A round wire along a path, with flat ends.
func tube(material: Material, path_mm: PackedVector3Array, radius_mm: float, sides: int = 10) -> void:
	var last: int = path_mm.size() - 1
	var along: Vector3 = path_mm[0].direction_to(path_mm[1])
	var across: Vector3 = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var rings: Array[PackedVector3Array] = []
	for i: int in last + 1:
		var next: Vector3 = along if i == last else path_mm[i].direction_to(path_mm[i + 1])
		var tangent: Vector3 = (along + next).normalized()
		across = (across - tangent * across.dot(tangent)).normalized()
		var up: Vector3 = tangent.cross(across)
		var ring_normals := PackedVector3Array()
		for step: int in sides + 1:
			var angle: float = TAU * step / sides
			ring_normals.append(across * cos(angle) + up * sin(angle))
		rings.append(ring_normals)
		along = next
	for i: int in last:
		for step: int in sides:
			var corners: Array[Vector3] = []
			var normals: Array[Vector3] = []
			for corner: Vector2i in [Vector2i(i, step), Vector2i(i, step + 1), Vector2i(i + 1, step + 1), Vector2i(i + 1, step)]:
				normals.append(rings[corner.x][corner.y])
				corners.append(path_mm[corner.x] + normals[-1] * radius_mm)
			_triangle(material, corners[0], corners[1], corners[2], normals[0], normals[1], normals[2])
			_triangle(material, corners[0], corners[2], corners[3], normals[0], normals[2], normals[3])
	for end: Array in [[0, path_mm[1].direction_to(path_mm[0])], [last, path_mm[last - 1].direction_to(path_mm[last])]]:
		var center: Vector3 = path_mm[end[0]]
		for step: int in sides:
			_triangle(
				material, center, center + rings[end[0]][step] * radius_mm,
				center + rings[end[0]][step + 1] * radius_mm, end[1], end[1], end[1]
			)


## A circuit board with four real holes at (+- hole.x, +- hole.y), or none when `hole_radius_mm` is 0. Its
## cut edges show the raw board material.
func circuit_board(
	mask: Material, edge: Material, size_mm: Vector3, bottom_mm: float,
	hole_mm: Vector2 = Vector2.ZERO, hole_radius_mm: float = 0.0
) -> void:
	var half := Vector2(size_mm.x, size_mm.z) * 0.5
	var top_mm: float = bottom_mm + size_mm.y
	var x_cuts: Array[float] = [-half.x, half.x]
	var z_cuts: Array[float] = [-half.y, half.y]
	var cell_mm: float = hole_radius_mm + 0.2
	if hole_radius_mm > 0.0:
		x_cuts = [-half.x, -hole_mm.x - cell_mm, -hole_mm.x + cell_mm, hole_mm.x - cell_mm, hole_mm.x + cell_mm, half.x]
		z_cuts = [-half.y, -hole_mm.y - cell_mm, -hole_mm.y + cell_mm, hole_mm.y - cell_mm, hole_mm.y + cell_mm, half.y]
	for i: int in x_cuts.size() - 1:
		for j: int in z_cuts.size() - 1:
			var low := Vector2(x_cuts[i], z_cuts[j])
			var high := Vector2(x_cuts[i + 1], z_cuts[j + 1])
			if hole_radius_mm > 0.0 and i % 2 == 1 and j % 2 == 1 and i != 2 and j != 2:
				_holed_cell(mask, edge, (low + high) * 0.5, cell_mm, hole_radius_mm, bottom_mm, top_mm)
				continue
			for face: Array in [[top_mm, Vector3.UP], [bottom_mm, Vector3.DOWN]]:
				_quad(mask, [
					Vector3(low.x, face[0], low.y), Vector3(high.x, face[0], low.y),
					Vector3(high.x, face[0], high.y), Vector3(low.x, face[0], high.y),
				], face[1])
	for side: float in [-1.0, 1.0]:
		_quad(edge, [
			Vector3(-half.x, bottom_mm, side * half.y), Vector3(half.x, bottom_mm, side * half.y),
			Vector3(half.x, top_mm, side * half.y), Vector3(-half.x, top_mm, side * half.y),
		], Vector3(0.0, 0.0, side))
		_quad(edge, [
			Vector3(side * half.x, bottom_mm, -half.y), Vector3(side * half.x, bottom_mm, half.y),
			Vector3(side * half.x, top_mm, half.y), Vector3(side * half.x, top_mm, -half.y),
		], Vector3(side, 0.0, 0.0))


## A circuit board with any outline (X, Z) and round holes of one size anywhere in it.
func drilled_board(
	mask: Material, edge: Material, outline_mm: PackedVector2Array, thickness_mm: float, bottom_mm: float,
	holes_mm: PackedVector2Array, hole_radius_mm: float
) -> void:
	const HOLE_SIDES: int = 24
	const FAR_MM: float = 1000.0
	var points: PackedVector2Array = outline_mm.duplicate()
	if Geometry2D.is_polygon_clockwise(points):
		points.reverse()
	var low := Vector3(0.0, bottom_mm, 0.0)
	var high := Vector3(0.0, bottom_mm + thickness_mm, 0.0)
	# Cut through the middle of every hole, the board falls into pieces without a hole inside
	var cuts: Array[float] = [-FAR_MM, FAR_MM]
	for hole: Vector2 in holes_mm:
		if not cuts.has(hole.x):
			cuts.append(hole.x)
	cuts.sort()
	for i: int in cuts.size() - 1:
		var strip := PackedVector2Array([
			Vector2(cuts[i], -FAR_MM), Vector2(cuts[i + 1], -FAR_MM), Vector2(cuts[i + 1], FAR_MM), Vector2(cuts[i], FAR_MM),
		])
		var pieces: Array[PackedVector2Array] = Geometry2D.intersect_polygons(points, strip)
		for hole: Vector2 in holes_mm:
			var rest: Array[PackedVector2Array] = []
			for piece: PackedVector2Array in pieces:
				rest.append_array(Geometry2D.clip_polygons(piece, circle(hole_radius_mm, hole, HOLE_SIDES)))
			pieces = rest
		for piece: PackedVector2Array in pieces:
			var indices: PackedInt32Array = Geometry2D.triangulate_polygon(piece)
			if indices.is_empty():
				push_error("A piece of a circuit board cannot be drawn.")
			for face: Array in [[low, Vector3.DOWN], [high, Vector3.UP]]:
				for k: int in range(0, indices.size(), 3):
					var flat: Array[Vector3] = []
					for j: int in 3:
						flat.append((face[0] as Vector3) + Vector3(piece[indices[k + j]].x, 0.0, piece[indices[k + j]].y))
					_triangle(mask, flat[0], flat[1], flat[2], face[1], face[1], face[1])
	for i: int in points.size():
		var a := Vector3(points[i].x, 0.0, points[i].y)
		var b := Vector3(points[(i + 1) % points.size()].x, 0.0, points[(i + 1) % points.size()].y)
		_quad(edge, [a + low, b + low, b + high, a + high], Vector3.UP.cross(b - a).normalized())
	for hole: Vector2 in holes_mm:
		for step: int in HOLE_SIDES:
			var dir_a := Vector2.from_angle(TAU * step / HOLE_SIDES)
			var dir_b := Vector2.from_angle(TAU * (step + 1) / HOLE_SIDES)
			var a := Vector3(hole.x + dir_a.x * hole_radius_mm, 0.0, hole.y + dir_a.y * hole_radius_mm)
			var b := Vector3(hole.x + dir_b.x * hole_radius_mm, 0.0, hole.y + dir_b.y * hole_radius_mm)
			curved_quad(
				edge, a + low, b + low, b + high, a + high,
				Vector3(-dir_a.x, 0.0, -dir_a.y), Vector3(-dir_b.x, 0.0, -dir_b.y)
			)


# ---------------------------------------------------------------------------
# Flat markings, facing up
# ---------------------------------------------------------------------------
## A printed or plated rectangle on the face at height `center_mm.y`.
func mark(material: Material, size_mm: Vector2, center_mm: Vector3) -> void:
	var x := Vector3(size_mm.x * 0.5, 0.0, 0.0)
	var z := Vector3(0.0, 0.0, size_mm.y * 0.5)
	var center: Vector3 = center_mm + Vector3(0.0, MARK_OFFSET_MM, 0.0)
	_quad(material, [center - x - z, center + x - z, center + x + z, center - x + z], Vector3.UP)


## The outline of a rectangle.
func frame(material: Material, size_mm: Vector2, center_mm: Vector3, line_mm: float = 0.15) -> void:
	for side: float in [-0.5, 0.5]:
		mark(material, Vector2(size_mm.x + line_mm, line_mm), center_mm + Vector3(0.0, 0.0, side * size_mm.y))
		mark(material, Vector2(line_mm, size_mm.y - line_mm), center_mm + Vector3(side * size_mm.x, 0.0, 0.0))


## A flat disc or ring.
func disc(
	material: Material, outer_mm: float, inner_mm: float, center_mm: Vector3, sides: int = 24
) -> void:
	lathe(
		material, PackedVector2Array([Vector2(outer_mm, MARK_OFFSET_MM), Vector2(inner_mm, MARK_OFFSET_MM)]),
		center_mm, sides
	)


## Text centered on `center_mm`. Its capitals are `height_mm` high. Letters are narrowed when the text would
## be wider than `max_width_mm`, so that a row of labels keeps one size. It lies on its back and reads from
## +Z; with `upright` it stands and faces +Z.
func text(
	material: Material, content: String, height_mm: float, center_mm: Vector3,
	max_width_mm: float = INF, upright: bool = false
) -> void:
	var letters := TextMesh.new()
	letters.font = ThemeDB.fallback_font
	letters.font_size = TEXT_FONT_SIZE
	letters.pixel_size = 1.0
	letters.curve_step = TEXT_CURVE_STEP
	letters.depth = 0.0
	letters.text = "H"
	var capital: float = letters.get_aabb().size.y
	letters.text = content
	var bounds: AABB = letters.get_aabb()
	var scale: float = height_mm / capital
	var stretch := Vector3(minf(scale, max_width_mm / bounds.size.x), scale, scale)
	# On the height of the capitals, so that a row of labels shares one baseline
	var middle := Vector3(bounds.get_center().x, 0.0, 0.0)
	if bounds.size.y <= capital * 1.1:
		middle.y = bounds.get_center().y
	var facing: Basis = Basis.IDENTITY if upright else Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)
	var offset: Vector3 = facing.z * MARK_OFFSET_MM
	var arrays: Array = letters.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for side: float in [-0.5, 0.5]:
		var shifted: Vector3 = center_mm + offset + Vector3(side * TEXT_STROKE_SHARE * capital * scale, 0.0, 0.0)
		for i: int in range(0, indices.size(), 3):
			var corners: Array[Vector3] = []
			for j: int in 3:
				corners.append(shifted + facing * ((points[indices[i + j]] - middle) * stretch))
			_triangle(material, corners[0], corners[1], corners[2], facing.z, facing.z, facing.z)


# ---------------------------------------------------------------------------
# Outlines for prism()
# ---------------------------------------------------------------------------
## Points on an arc, both ends included. Angles go from +X toward +Z.
static func arc(
	radius_mm: float, from_deg: float, to_deg: float, steps: int, center_mm: Vector2 = Vector2.ZERO
) -> PackedVector2Array:
	var points := PackedVector2Array()
	for step: int in steps + 1:
		points.append(center_mm + Vector2.from_angle(deg_to_rad(lerpf(from_deg, to_deg, float(step) / steps))) * radius_mm)
	return points


static func circle(radius_mm: float, center_mm: Vector2 = Vector2.ZERO, sides: int = 32) -> PackedVector2Array:
	return arc(radius_mm, 0.0, 360.0 * (sides - 1) / sides, sides - 1, center_mm)


## A round outline with `count` ribs, for knurls and splines.
static func ribbed(outer_mm: float, inner_mm: float, count: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i: int in count:
		for spec: Vector2 in [Vector2(-0.30, inner_mm), Vector2(-0.16, outer_mm), Vector2(0.16, outer_mm), Vector2(0.30, inner_mm)]:
			points.append(Vector2.from_angle(TAU * (i + spec.x) / count) * spec.y)
	return points


# ---------------------------------------------------------------------------
# Triangles
# ---------------------------------------------------------------------------
static func _on_axes(i: int, on_i: float, j: int, on_j: float, k: int, on_k: float) -> Vector3:
	var vector := Vector3.ZERO
	vector[i] = on_i
	vector[j] = on_j
	vector[k] = on_k
	return vector


## [points, normals] of a rounded rectangle.
static func _rounded_outline(size_mm: Vector2, radius_mm: float) -> Array:
	const STEPS: int = 6
	var points := PackedVector2Array()
	var normals := PackedVector2Array()
	var inner: Vector2 = size_mm * 0.5 - Vector2.ONE * radius_mm
	var corners: Array[Vector2] = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for i: int in 4:
		for step: int in STEPS + 1:
			var normal := Vector2.from_angle((i + float(step) / STEPS) * PI * 0.5)
			points.append(corners[i] * inner + normal * radius_mm)
			normals.append(normal)
	return [points, normals]


## A square piece of a circuit board around one hole.
func _holed_cell(
	mask: Material, edge: Material, center_mm: Vector2, half_mm: float, radius_mm: float,
	bottom_mm: float, top_mm: float
) -> void:
	const STEPS: int = 6
	for i: int in 4:
		# Sectors run from one side to the next, with a corner of the square in the middle
		var corner: Vector2 = center_mm + Vector2.from_angle((i + 0.5) * PI * 0.5) * half_mm * sqrt(2.0)
		var next: Vector2 = center_mm + Vector2.from_angle((i + 1.5) * PI * 0.5) * half_mm * sqrt(2.0)
		for step: int in STEPS:
			var dir_a := Vector2.from_angle((i + float(step) / STEPS) * PI * 0.5)
			var dir_b := Vector2.from_angle((i + float(step + 1) / STEPS) * PI * 0.5)
			var a: Vector2 = center_mm + dir_a * radius_mm
			var b: Vector2 = center_mm + dir_b * radius_mm
			for face: Array in [[top_mm, Vector3.UP], [bottom_mm, Vector3.DOWN]]:
				var y: float = face[0]
				var up: Vector3 = face[1]
				_triangle(mask, Vector3(corner.x, y, corner.y), Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), up, up, up)
				if step == STEPS - 1:
					_triangle(
						mask, Vector3(corner.x, y, corner.y), Vector3(b.x, y, b.y), Vector3(next.x, y, next.y), up, up, up
					)
			curved_quad(
				edge, Vector3(a.x, bottom_mm, a.y), Vector3(b.x, bottom_mm, b.y), Vector3(b.x, top_mm, b.y),
				Vector3(a.x, top_mm, a.y), Vector3(-dir_a.x, 0.0, -dir_a.y), Vector3(-dir_b.x, 0.0, -dir_b.y)
			)


func _quad(material: Material, corners: Array[Vector3], normal: Vector3) -> void:
	_triangle(material, corners[0], corners[1], corners[2], normal, normal, normal)
	_triangle(material, corners[0], corners[2], corners[3], normal, normal, normal)


## A quad a, b, c, d whose normal is `normal_a` along the edge d-a and `normal_b` along b-c.
func curved_quad(
	material: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal_a: Vector3, normal_b: Vector3
) -> void:
	_triangle(material, a, b, c, normal_a, normal_b, normal_b)
	_triangle(material, a, c, d, normal_a, normal_b, normal_a)


## The corners may come in any order: the front is the side that the normals point to.
func _triangle(
	material: Material, a: Vector3, b: Vector3, c: Vector3, normal_a: Vector3, normal_b: Vector3, normal_c: Vector3
) -> void:
	if not _surfaces.has(material):
		_surfaces[material] = Surface.new()
	var surface: Surface = _surfaces[material]
	# Front faces are clockwise in Godot
	var is_clockwise: bool = (b - a).cross(c - a).dot(normal_a + normal_b + normal_c) < 0.0
	surface.vertices_mm.append(at * a)
	surface.vertices_mm.append(at * (b if is_clockwise else c))
	surface.vertices_mm.append(at * (c if is_clockwise else b))
	surface.normals.append(at.basis * normal_a)
	surface.normals.append(at.basis * (normal_b if is_clockwise else normal_c))
	surface.normals.append(at.basis * (normal_c if is_clockwise else normal_b))
