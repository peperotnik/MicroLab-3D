class_name PolygonTriangulator
extends RefCounted
## Cuts a flat polygon with holes into triangles: every hole is joined to the outline by a bridge, then ears are
## clipped. Geometry2D.triangulate_polygon() knows no holes.
##
## Coordinates are whole numbers, so every test is exact and the same input always gives the same triangles. Only
## the given corners are used, and each edge of the outline and of the holes belongs to exactly one triangle. That
## lets EnclosureMeshBuilder join faces along their edges without gaps.


## Corners of the triangles, three each, counter-clockwise (X to the right, Y up). The rings may run either way.
## Holes must be inside of the outline without touching it or each other. Returns [] when there is no solution.
static func triangulate(outline: Array[Vector2i], holes: Array[Array] = []) -> Array[Vector2i]:
	var ring: Array[Vector2i] = _turned(outline, true)
	var waiting: Array[Array] = []
	for hole: Array[Vector2i] in holes:
		waiting.append(_turned(hole, false))
	# From right to left: what the rightmost corner of a hole sees on its right is then part of the ring already
	waiting.sort_custom(func(a: Array[Vector2i], b: Array[Vector2i]) -> bool:
		return a[_get_rightmost(a)] > b[_get_rightmost(b)]
	)
	while not waiting.is_empty():
		if not _join_hole(ring, waiting):
			return []
		waiting.pop_front()
	return _clip_ears(ring)


## Twice the area of a ring, positive when it runs counter-clockwise.
static func get_double_area(ring: Array[Vector2i]) -> int:
	var sum: int = 0
	for i: int in ring.size():
		var a: Vector2i = ring[i - 1]
		var b: Vector2i = ring[i]
		sum += a.x * b.y - b.x * a.y
	return sum


static func _turned(ring: Array[Vector2i], counter_clockwise: bool) -> Array[Vector2i]:
	var result: Array[Vector2i] = ring.duplicate()
	if (get_double_area(ring) > 0) != counter_clockwise:
		result.reverse()
	return result


## Index of the corner with the largest X, and of those the one with the largest Y.
static func _get_rightmost(ring: Array[Vector2i]) -> int:
	var best: int = 0
	for i: int in ring.size():
		if ring[i] > ring[best]:
			best = i
	return best


## Positive when a, b, c turn to the left, 0 when they are on one line.
static func _cross(a: Vector2i, b: Vector2i, c: Vector2i) -> int:
	return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)


## Puts the first waiting hole into the ring, with a bridge to the nearest corner that it can see.
static func _join_hole(ring: Array[Vector2i], waiting: Array[Array]) -> bool:
	var hole: Array[Vector2i] = waiting[0]
	var start: int = _get_rightmost(hole)
	var from: Vector2i = hole[start]
	var last_distance: int = -1
	var last_index: int = -1
	while true:
		# The next corner by distance. Nearly always the first one is visible, so sorting them would cost more
		var at: int = -1
		var distance: int = 0
		for i: int in ring.size():
			var dx: int = ring[i].x - from.x
			var dy: int = ring[i].y - from.y
			var squared: int = dx * dx + dy * dy
			if squared < last_distance or squared == last_distance and i <= last_index:
				continue
			if at < 0 or squared < distance:
				at = i
				distance = squared
		if at < 0:
			return false
		last_distance = distance
		last_index = at
		if not _is_inside_corner(ring, at, from) or _is_blocked(from, ring[at], ring):
			continue
		if waiting.any(func(other: Array[Vector2i]) -> bool: return _is_blocked(from, ring[at], other)):
			continue
		var detour: Array[Vector2i] = []
		for i: int in hole.size() + 1:
			detour.append(hole[(start + i) % hole.size()])
		detour.append(ring[at])
		var rest: Array[Vector2i] = ring.slice(at + 1)
		ring.resize(at + 1)
		ring.append_array(detour)
		ring.append_array(rest)
		return true
	return false


## True when the way from corner `at` to a point starts inside of the polygon. Corners that a bridge ends at are
## in the ring twice, and only one of them has the point on its inner side.
static func _is_inside_corner(ring: Array[Vector2i], at: int, point: Vector2i) -> bool:
	var corner: Vector2i = ring[at]
	var before: Vector2i = ring[at - 1]
	var after: Vector2i = ring[(at + 1) % ring.size()]
	if _cross(before, corner, after) >= 0:
		return _cross(corner, after, point) > 0 and _cross(before, corner, point) > 0
	return _cross(corner, after, point) > 0 or _cross(before, corner, point) > 0


## True when the straight way between two corners crosses an edge of the ring or runs through another corner.
static func _is_blocked(from: Vector2i, to: Vector2i, ring: Array[Vector2i]) -> bool:
	var a: Vector2i = ring[-1]
	var side_a: int = _cross(from, to, a)
	for b: Vector2i in ring:
		var side_b: int = _cross(from, to, b)
		if side_b == 0 and b != from and b != to:
			# On the same line: between the two?
			if (b.x - from.x) * (b.x - to.x) + (b.y - from.y) * (b.y - to.y) < 0:
				return true
		if side_a > 0 and side_b < 0 or side_a < 0 and side_b > 0:
			var side_from: int = _cross(a, b, from)
			var side_to: int = _cross(a, b, to)
			if side_from > 0 and side_to < 0 or side_from < 0 and side_to > 0:
				return true
		a = b
		side_a = side_b
	return false


## Cuts off the best shaped ear until one triangle is left. After each cut only the two corners beside it change.
static func _clip_ears(ring: Array[Vector2i]) -> Array[Vector2i]:
	var count: int = ring.size()
	var triangles: Array[Vector2i] = []
	if count < 3:
		return []
	var before: PackedInt32Array = []
	var after: PackedInt32Array = []
	for i: int in count:
		before.append(posmod(i - 1, count))
		after.append((i + 1) % count)
	var shapes: PackedFloat64Array = []
	for i: int in count:
		shapes.append(_rate_ear(ring, before, after, i))
	var at: int = 0
	while count > 3:
		var best: int = -1
		var best_shape: float = 0.0
		var i: int = at
		for step: int in count:
			if shapes[i] > best_shape:
				best = i
				best_shape = shapes[i]
			i = after[i]
		if best < 0:
			return []
		var left: int = before[best]
		var right: int = after[best]
		triangles.append_array([ring[left], ring[best], ring[right]])
		after[left] = right
		before[right] = left
		at = right
		count -= 1
		shapes[left] = _rate_ear(ring, before, after, left)
		shapes[right] = _rate_ear(ring, before, after, right)
	if _cross(ring[before[at]], ring[at], ring[after[at]]) <= 0:
		return []
	triangles.append_array([ring[before[at]], ring[at], ring[after[at]]])
	return triangles


## How far the triangle at a corner is from a line, or -1.0 when it cannot be cut off.
static func _rate_ear(
	ring: Array[Vector2i], before: PackedInt32Array, after: PackedInt32Array, at: int
) -> float:
	var a: Vector2i = ring[before[at]]
	var b: Vector2i = ring[at]
	var c: Vector2i = ring[after[at]]
	var area: int = _cross(a, b, c)
	if area <= 0:
		return -1.0
	var ab_x: int = b.x - a.x
	var ab_y: int = b.y - a.y
	var bc_x: int = c.x - b.x
	var bc_y: int = c.y - b.y
	var ca_x: int = a.x - c.x
	var ca_y: int = a.y - c.y
	var i: int = after[after[at]]
	var last: int = before[at]
	while i != last:
		var p: Vector2i = ring[i]
		i = after[i]
		# A corner on an edge blocks too: it would end up in the middle of an edge of its neighbor
		if (
			ca_x * (p.y - c.y) - ca_y * (p.x - c.x) >= 0 and ab_x * (p.y - a.y) - ab_y * (p.x - a.x) >= 0
			and bc_x * (p.y - b.y) - bc_y * (p.x - b.x) >= 0 and p != a and p != b and p != c
		):
			return -1.0
	var longest: int = maxi(ab_x * ab_x + ab_y * ab_y, maxi(bc_x * bc_x + bc_y * bc_y, ca_x * ca_x + ca_y * ca_y))
	return float(area) / longest
