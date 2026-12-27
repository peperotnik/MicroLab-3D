class_name CsgMeshSanitizer
extends RefCounted
## Turns what a CSG node bakes into a closed solid for a 3D printer: triangles in mm on a grid of whole µm, counter-clockwise
## seen from outside, like those of EnclosureMeshBuilder.
##
## Rounding to the grid can press a thin triangle flat. Without it, a corner of one neighbor lies in the middle of an edge of
## another one: a T-junction. It looks closed, but the edges do not match, and a slicer sees a gap. The same happens in meshes
## that were already cut that way. So this repeats two steps until nothing changes:
## 1. Take out triangles without an area, and pairs that lie on each other and look in opposite directions.
## 2. Split every triangle that has an open edge with corners of other triangles on it, at those corners.
##
## Edges that already match are not split, so bodies that only come close to each other are not joined.

const UM_PER_MM: float = 1000.0
## Twice the area of the largest triangle that counts as flat, in µm²: the limit of EnclosureMeshValidator.
const MAX_FLAT_DOUBLE_AREA_UM2: float = 2.0
## How far a corner may be from an edge that it lies on, in µm. Rounding moves each of the three points by up to 0.87 µm. The
## nearest corners are used up first, so a farther one is only taken when nothing else closes the edge.
const TOLERANCES_UM: PackedFloat32Array = [0.05, 1.0, 2.0]
const MAX_PASSES: int = 60
## Among triangles of a few µm, taking out one can flatten the next in a circle. After this many passes, the two ends of an edge up
## to this long are made one point instead.
const MERGE_AFTER_PASSES: int = 8
const MAX_MERGE_UM: float = 5.0
## Packs two point numbers into one key.
const KEY_BASE: int = 1 << 32

var _points: Array[Vector3i] = []
## Three point numbers per triangle.
var _corners: PackedInt64Array = []
var _flat_removed: int = 0
var _doubles_removed: int = 0
var _splits: int = 0


## The triangles of a mesh whose units are mm, counter-clockwise seen from outside. Godot has them clockwise.
static func read_mesh(mesh: Mesh) -> PackedVector3Array:
	var triangles_mm: PackedVector3Array = []
	if mesh == null:
		return triangles_mm
	for surface: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array and not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			var corners: PackedVector3Array = []
			for index: int in arrays[Mesh.ARRAY_INDEX]:
				corners.append(points[index])
			points = corners
		triangles_mm.append_array(flip(points))
	return triangles_mm


## The same triangles seen from the other side: clockwise ones become counter-clockwise.
static func flip(triangles: PackedVector3Array) -> PackedVector3Array:
	var flipped: PackedVector3Array = triangles.duplicate()
	for i: int in range(0, triangles.size() - 2, 3):
		flipped[i + 1] = triangles[i + 2]
		flipped[i + 2] = triangles[i + 1]
	return flipped


## Returns:
## - `triangles_mm`: the cleaned triangles. Empty when nothing is left.
## - `report`: what EnclosureMeshValidator says about them.
## - `t_junctions`: number of corners at which an edge was split.
## - `flat_removed`, `doubles_removed`: triangles that were taken out.
static func sanitize(triangles_mm: PackedVector3Array) -> Dictionary:
	var sanitizer := CsgMeshSanitizer.new()
	sanitizer._read(triangles_mm)
	sanitizer._close()
	var cleaned: PackedVector3Array = sanitizer._write()
	return {
		"triangles_mm": cleaned, "report": EnclosureMeshValidator.validate(cleaned), "t_junctions": sanitizer._splits,
		"flat_removed": sanitizer._flat_removed, "doubles_removed": sanitizer._doubles_removed,
	}


## Rounds all corners to whole µm. Those at the same place become one.
func _read(triangles_mm: PackedVector3Array) -> void:
	var ids: Dictionary = {}
	@warning_ignore("integer_division")
	var count: int = triangles_mm.size() / 3 * 3
	for i: int in count:
		var point := Vector3i((triangles_mm[i] * UM_PER_MM).round())
		if not ids.has(point):
			ids[point] = _points.size()
			_points.append(point)
		_corners.append(ids[point])


func _write() -> PackedVector3Array:
	var triangles_mm: PackedVector3Array = []
	for id: int in _corners:
		triangles_mm.append(Vector3(_points[id]) / UM_PER_MM)
	return triangles_mm


func _close() -> void:
	for i: int in MAX_PASSES:
		if i >= MERGE_AFTER_PASSES:
			_merge_short_edges()
		_remove_flat()
		_remove_doubles()
		var open: Dictionary = _find_open_edges()
		if open.is_empty() or not _split_edges(open):
			return


func _remove_flat() -> void:
	var kept: PackedInt64Array = []
	for i: int in range(0, _corners.size(), 3):
		if _get_double_area(_corners[i], _corners[i + 1], _corners[i + 2]) > MAX_FLAT_DOUBLE_AREA_UM2:
			kept.append_array(_corners.slice(i, i + 3))
		else:
			_flat_removed += 1
	_corners = kept


## Joins the ends of the shortest edge of every flat triangle where that moves a point by less than MAX_MERGE_UM. All triangles that
## use the point follow it, so edges that match still do.
func _merge_short_edges() -> void:
	var merged: Dictionary = {}
	for i: int in range(0, _corners.size(), 3):
		if _get_double_area(_corners[i], _corners[i + 1], _corners[i + 2]) > MAX_FLAT_DOUBLE_AREA_UM2:
			continue
		var shortest: float = MAX_MERGE_UM
		var edge: Array[int] = []
		for corner: int in range(i, i + 3):
			var from: int = _corners[corner]
			var to: int = _corners[_get_next(corner)]
			var length: float = Vector3(_points[to] - _points[from]).length()
			if from != to and length <= shortest:
				shortest = length
				edge = [mini(from, to), maxi(from, to)]
		# Each point only moves once per pass
		if not edge.is_empty() and not merged.has(edge[0]) and not merged.has(edge[1]):
			merged[edge[0]] = edge[0]
			merged[edge[1]] = edge[0]
	for i: int in _corners.size():
		_corners[i] = merged.get(_corners[i], _corners[i])


func _get_double_area(a: int, b: int, c: int) -> float:
	if a == b or b == c or c == a:
		return 0.0
	var ab: Vector3i = _points[b] - _points[a]
	var ac: Vector3i = _points[c] - _points[a]
	# Whole numbers with 64 bits. Vector3i.cross() has 32, which overflow at 46 mm
	var x: float = ab.y * ac.z - ab.z * ac.y
	var y: float = ab.z * ac.x - ab.x * ac.z
	var z: float = ab.x * ac.y - ab.y * ac.x
	return sqrt(x * x + y * y + z * z)


## Of triangles with the same three corners, those that look in opposite directions cancel each other out, and one of those that
## look in the same direction is enough.
func _remove_doubles() -> void:
	# Corners in ascending order -> [triangles that run that way, triangles that run the other way]
	var same: Dictionary = {}
	for i: int in range(0, _corners.size(), 3):
		var a: int = _corners[i]
		var b: int = _corners[i + 1]
		var c: int = _corners[i + 2]
		var lowest: int = mini(a, mini(b, c))
		while a != lowest:
			var first: int = a
			a = b
			b = c
			c = first
		var key := Vector3i(a, mini(b, c), maxi(b, c))
		if not same.has(key):
			same[key] = [[], []]
		same[key][0 if b < c else 1].append(i)
	if same.size() * 3 == _corners.size():
		return
	var kept: PackedInt64Array = []
	for key: Vector3i in same:
		var ways: Array = same[key]
		if ways[0].size() != ways[1].size():
			var i: int = ways[0 if ways[0].size() > ways[1].size() else 1][0]
			kept.append_array(_corners.slice(i, i + 3))
	@warning_ignore("integer_division")
	_doubles_removed += (_corners.size() - kept.size()) / 3
	_corners = kept


## Edges without a partner that runs the other way: key of from and to -> first corner of the triangle, as an index of
## _corners.
func _find_open_edges() -> Dictionary:
	var directed: Dictionary = {}
	for i: int in _corners.size():
		var key: int = _corners[i] * KEY_BASE + _corners[_get_next(i)]
		directed[key] = int(directed.get(key, 0)) + 1
	var open: Dictionary = {}
	for i: int in _corners.size():
		var from: int = _corners[i]
		var to: int = _corners[_get_next(i)]
		var key: int = from * KEY_BASE + to
		if directed[key] > int(directed.get(to * KEY_BASE + from, 0)):
			open[key] = i
	return open


## The next corner of the same triangle.
static func _get_next(corner: int) -> int:
	return corner - 2 if corner % 3 == 2 else corner + 1


## Splits triangles at the corners that lie on their open edges, one edge per triangle. False when there is nothing to split.
func _split_edges(open: Dictionary) -> bool:
	var ends: Dictionary = {}
	for key: int in open:
		ends[_corners[open[key]]] = true
	# The corners in question, sorted along each axis, so that few have to be measured for each edge
	var sorted_ids: Array[Array] = []
	var sorted_at: Array[PackedInt64Array] = []
	for axis: int in 3:
		var ids: Array = ends.keys()
		ids.sort_custom(func(a: int, b: int) -> bool:
			return _points[a][axis] < _points[b][axis] or _points[a][axis] == _points[b][axis] and a < b
		)
		sorted_ids.append(ids)
		sorted_at.append(PackedInt64Array(ids.map(func(id: int) -> int: return _points[id][axis])))

	for tolerance_um: float in TOLERANCES_UM:
		var splits: Dictionary = {}
		for key: int in open:
			var corner: int = open[key]
			@warning_ignore("integer_division")
			var triangle: int = corner / 3
			if splits.has(triangle):
				continue
			var on_edge: Array[int] = _find_on_edge(corner, tolerance_um, sorted_ids, sorted_at)
			if not on_edge.is_empty():
				splits[triangle] = { "corner": corner, "on_edge": on_edge }
		if not splits.is_empty():
			_apply_splits(splits)
			return true
	return false


## The corners on the edge that starts at `corner`, in their order along it.
func _find_on_edge(
	corner: int, tolerance_um: float, sorted_ids: Array[Array], sorted_at: Array[PackedInt64Array]
) -> Array[int]:
	var from_id: int = _corners[corner]
	var to_id: int = _corners[_get_next(corner)]
	var tip_id: int = _corners[_get_next(_get_next(corner))]
	var from: Vector3i = _points[from_id]
	var to: Vector3i = _points[to_id]
	var room: int = ceili(tolerance_um)
	var first: int = 0
	var last: int = 0
	var best: int = -1
	for axis: int in 3:
		var start: int = sorted_at[axis].bsearch(mini(from[axis], to[axis]) - room)
		var end: int = sorted_at[axis].bsearch(maxi(from[axis], to[axis]) + room, false)
		if best < 0 or end - start < last - first:
			best = axis
			first = start
			last = end

	# With double precision. Lengths are far below 2^53 µm²
	var along: Vector3i = to - from
	var length_sq: float = float(along.x * along.x + along.y * along.y + along.z * along.z)
	var found: Dictionary = {}
	for i: int in range(first, last):
		var id: int = sorted_ids[best][i]
		if id == from_id or id == to_id or id == tip_id:
			continue
		var off: Vector3i = _points[id] - from
		var dot: float = float(off.x * along.x + off.y * along.y + off.z * along.z)
		if dot <= 0.0 or dot >= length_sq:
			continue
		var share: float = dot / length_sq
		var x: float = off.x - along.x * share
		var y: float = off.y - along.y * share
		var z: float = off.z - along.z * share
		if x * x + y * y + z * z <= tolerance_um * tolerance_um:
			found[id] = share
	var on_edge: Array[int] = []
	on_edge.assign(found.keys())
	on_edge.sort_custom(func(a: int, b: int) -> bool: return found[a] < found[b] or found[a] == found[b] and a < b)
	return on_edge


## Cuts triangles from the points on one of their edges to the corner on the other side.
func _apply_splits(splits: Dictionary) -> void:
	var result: PackedInt64Array = []
	for i: int in range(0, _corners.size(), 3):
		@warning_ignore("integer_division")
		var split: Dictionary = splits.get(i / 3, {})
		if split.is_empty():
			result.append_array(_corners.slice(i, i + 3))
			continue
		var to: int = _get_next(split["corner"])
		var tip: int = _corners[_get_next(to)]
		var last: int = _corners[split["corner"]]
		for id: int in split["on_edge"] + [_corners[to]]:
			result.append_array([last, id, tip])
			last = id
		_splits += split["on_edge"].size()
	_corners = result
