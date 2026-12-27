class_name EnclosureMeshValidator
extends RefCounted
## Checks that a list of triangles is a solid that a slicer accepts. It works on the canonical triangles in mm,
## which run counter-clockwise seen from outside.

const UM_PER_MM: float = 1000.0
const MIN_AREA_MM2: float = 0.000001
const BOUNDS_TOLERANCE_MM: float = 0.05
## Packs two point numbers into one key.
const KEY_BASE: int = 1 << 32


## Returns:
## - `watertight`: true when everything below is as it should be.
## - `open_edges`: edges with a triangle on one side only.
## - `non_manifold_edges`: edges with more than two triangles, or with two that run in the same direction.
## - `degenerate_triangles`: triangles without an area.
## - `signed_volume_mm3`: negative when the solid is inside out.
## - `shells`: number of separate bodies. It does not change `watertight`.
## - `bounds_mm` and `bounds_ok`. The bounds are only compared when `expected_mm` has a size.
## - `triangles`, `vertices`.
static func validate(triangles_mm: PackedVector3Array, expected_mm: AABB = AABB()) -> Dictionary:
	var ids: Dictionary = {}
	var points: Array[Vector3i] = []
	var corner_ids: PackedInt64Array = []
	for corner_mm: Vector3 in triangles_mm:
		var point := Vector3i((corner_mm * UM_PER_MM).round())
		if not ids.has(point):
			ids[point] = points.size()
			points.append(point)
		corner_ids.append(ids[point])

	var directed: Dictionary = {}
	var parents: PackedInt64Array = range(points.size())
	var degenerate: int = 0
	var volume: float = 0.0
	for i: int in range(0, corner_ids.size() - 2, 3):
		var a: Vector3i = points[corner_ids[i]]
		var b: Vector3i = points[corner_ids[i + 1]]
		var c: Vector3i = points[corner_ids[i + 2]]
		if _get_area_mm2(a, b, c) <= MIN_AREA_MM2:
			degenerate += 1
		volume += (
			float(a.x) * (b.y * c.z - b.z * c.y) + float(a.y) * (b.z * c.x - b.x * c.z) + float(a.z) * (b.x * c.y - b.y * c.x)
		) / 6.0
		for j: int in 3:
			var from: int = corner_ids[i + j]
			var to: int = corner_ids[i + (j + 1) % 3]
			var key: int = from * KEY_BASE + to
			directed[key] = int(directed.get(key, 0)) + 1
			parents[_find_root(parents, from)] = _find_root(parents, to)

	var open_edges: int = 0
	var non_manifold: int = 0
	for key: int in directed:
		@warning_ignore("integer_division")
		var from: int = key / KEY_BASE
		var to: int = key % KEY_BASE
		var forth: int = directed[key]
		var back: int = directed.get(to * KEY_BASE + from, 0)
		if back > 0 and from > to:
			continue  # Counted from its other end
		if forth + back == 1:
			open_edges += 1
		elif forth != 1 or back != 1:
			non_manifold += 1

	var shells: int = 0
	for i: int in points.size():
		if _find_root(parents, i) == i:
			shells += 1
	var bounds: AABB = _get_bounds_mm(triangles_mm)
	var bounds_ok: bool = (
		not expected_mm.has_surface()
		or _is_near(bounds.position, expected_mm.position) and _is_near(bounds.end, expected_mm.end)
	)
	@warning_ignore("integer_division")
	var count: int = triangles_mm.size() / 3
	var volume_mm3: float = volume / pow(UM_PER_MM, 3.0)
	return {
		"watertight": (
			not triangles_mm.is_empty() and triangles_mm.size() % 3 == 0 and open_edges == 0 and non_manifold == 0
			and degenerate == 0 and volume_mm3 > 0.0 and bounds_ok
		),
		"open_edges": open_edges, "non_manifold_edges": non_manifold, "degenerate_triangles": degenerate,
		"signed_volume_mm3": volume_mm3, "shells": shells, "bounds_mm": bounds, "bounds_ok": bounds_ok,
		"triangles": count, "vertices": points.size(),
	}


## Where the two solids of a layout should be.
static func get_base_bounds_mm(layout: EnclosureLayout) -> AABB:
	var size: Vector3 = layout.outer_size_mm
	return AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), Vector3(size.x, layout.get_rim_y_mm(), size.z))


static func get_lid_bounds_mm(layout: EnclosureLayout) -> AABB:
	var size: Vector3 = layout.outer_size_mm
	var from_mm: float = layout.get_rim_y_mm() - (layout.params.lid_lip_height_mm if layout.params.has_lid_lip() else 0.0)
	return AABB(Vector3(-size.x * 0.5, from_mm, -size.z * 0.5), Vector3(size.x, size.y - from_mm, size.z))


static func _get_area_mm2(a: Vector3i, b: Vector3i, c: Vector3i) -> float:
	var ab: Vector3i = b - a
	var ac: Vector3i = c - a
	var x: float = ab.y * ac.z - ab.z * ac.y
	var y: float = ab.z * ac.x - ab.x * ac.z
	var z: float = ab.x * ac.y - ab.y * ac.x
	return sqrt(x * x + y * y + z * z) * 0.5 / (UM_PER_MM * UM_PER_MM)


static func _find_root(parents: PackedInt64Array, id: int) -> int:
	while parents[id] != id:
		id = parents[id]
	return id


static func _get_bounds_mm(points_mm: PackedVector3Array) -> AABB:
	if points_mm.is_empty():
		return AABB()
	var bounds := AABB(points_mm[0], Vector3.ZERO)
	for point_mm: Vector3 in points_mm:
		bounds = bounds.expand(point_mm)
	return bounds


static func _is_near(a_mm: Vector3, b_mm: Vector3) -> bool:
	var off: Vector3 = (a_mm - b_mm).abs()
	return maxf(off.x, maxf(off.y, off.z)) <= BOUNDS_TOLERANCE_MM
