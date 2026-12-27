class_name StudioRay
extends RefCounted
## Where a ray meets shapes and handles of the Enclosure Studio, by calculation alone. The Studio has no colliders, so
## Collision Layers 1-4 know nothing of it. Everything is in mm, in the coordinates of the document, and directions have a
## length of 1.
##
## Distances are along the ray, INF for a miss. The way of a ray through a convex body is a Vector2: where it goes in and where
## it comes out. With this, bodies are cut (_overlap) and joined.

const MISS := Vector2(INF, -INF)
## Below this, a ray runs along a plane or an axis.
const PARALLEL: float = 0.0000001
## Along such a direction, the smallest motion of the mouse would be a long way.
const MIN_AXIS_SIN2: float = 0.004
const TORUS_STEPS: int = 96
const TORUS_TOLERANCE_MM: float = 0.002


# ---------------------------------------------------------------------------
# Shapes
# ---------------------------------------------------------------------------
## How far away a ray meets the outside of a shape. A shape that the ray starts in is not met: someone who looks out of a
## large hole wants what is behind it.
static func hit_shape(shape: StudioShape, origin_mm: Vector3, direction: Vector3) -> float:
	var to_shape: Transform3D = shape.get_transform_mm().affine_inverse()
	var from: Vector3 = to_shape * origin_mm
	var along: Vector3 = to_shape.basis * direction
	var half: Vector3 = shape.size_mm * 0.5
	var around: Vector2 = cross_box(from, along, -half, half)
	if around.x > around.y or around.y < 0.0:
		return INF
	match shape.primitive:
		StudioShape.ROUNDED_BOX:
			return _enter(_cross_rounded_box(from, along, half, shape.corner_radius_mm))
		StudioShape.CYLINDER:
			return _enter(_overlap(around, _cross_round(from, along, Vector2(half.x, half.z))))
		StudioShape.TUBE:
			var body: Vector2 = _overlap(around, _cross_round(from, along, Vector2(half.x, half.z)))
			var bore: Vector2 = _cross_round(from, along, Vector2(half.x, half.z) - Vector2.ONE * shape.wall_thickness_mm)
			return _enter_around(body, bore)
		StudioShape.WEDGE:
			return _enter(_overlap(around, _cross_half_space(from, along, Vector3(0.0, half.z, half.y))))
		StudioShape.DOME:
			# The upper half of a ball that is as high as the shape and stands in its underside
			var middle := Vector3(0.0, -half.y, 0.0)
			return _enter(_overlap(around, _cross_ellipsoid(from, along, middle, Vector3(half.x, half.y * 2.0, half.z))))
	return _enter(around)


static func _enter(way: Vector2) -> float:
	return way.x if way.x <= way.y and way.x >= 0.0 else INF


## Goes into a body with a hole through it. From inside of the hole, it goes in where the hole ends.
static func _enter_around(body: Vector2, bore: Vector2) -> float:
	if body.x > body.y or body.y < 0.0:
		return INF
	var at_mm: float = maxf(body.x, 0.0)
	if bore.x <= at_mm and at_mm <= bore.y:
		return bore.y if bore.y < body.y else INF
	return _enter(body)


static func _overlap(a: Vector2, b: Vector2) -> Vector2:
	var way := Vector2(maxf(a.x, b.x), minf(a.y, b.y))
	return way if way.x <= way.y else MISS


static func cross_box(origin: Vector3, direction: Vector3, from: Vector3, to: Vector3) -> Vector2:
	var way := Vector2(-INF, INF)
	for axis: int in 3:
		if absf(direction[axis]) < PARALLEL:
			if origin[axis] < from[axis] or origin[axis] > to[axis]:
				return MISS
			continue
		var a: float = (from[axis] - origin[axis]) / direction[axis]
		var b: float = (to[axis] - origin[axis]) / direction[axis]
		way = _overlap(way, Vector2(minf(a, b), maxf(a, b)))
	return way


## Where `normal` * point <= 0.
static func _cross_half_space(origin: Vector3, direction: Vector3, normal: Vector3) -> Vector2:
	var height: float = origin.dot(normal)
	var slope: float = direction.dot(normal)
	if absf(slope) < PARALLEL:
		return Vector2(-INF, INF) if height <= 0.0 else MISS
	return Vector2(-height / slope, INF) if slope < 0.0 else Vector2(-INF, -height / slope)


## An endless upright cylinder around Y. Its two radii may differ.
static func _cross_round(origin: Vector3, direction: Vector3, radii: Vector2) -> Vector2:
	var from: Vector2 = Vector2(origin.x, origin.z) / radii
	var along: Vector2 = Vector2(direction.x, direction.z) / radii
	return _solve(along.length_squared(), from.dot(along), from.length_squared() - 1.0)


static func _cross_ellipsoid(origin: Vector3, direction: Vector3, middle: Vector3, radii: Vector3) -> Vector2:
	var from: Vector3 = (origin - middle) / radii
	var along: Vector3 = direction / radii
	return _solve(along.length_squared(), from.dot(along), from.length_squared() - 1.0)


## Where a * t² + 2 * b * t + c <= 0, for a >= 0.
static func _solve(a: float, b: float, c: float) -> Vector2:
	if a < PARALLEL * PARALLEL:
		return Vector2(-INF, INF) if c <= 0.0 else MISS
	var root: float = b * b - a * c
	if root < 0.0:
		return MISS
	root = sqrt(root)
	return Vector2((-b - root) / a, (-b + root) / a)


## A box with twelve rounded edges is three boxes, twelve cylinders and eight balls. It is convex, so the way through all of
## them has no gaps.
static func _cross_rounded_box(origin: Vector3, direction: Vector3, half: Vector3, radius: float) -> Vector2:
	var core: Vector3 = half - Vector3.ONE * radius
	var way: Vector2 = MISS
	for axis: int in 3:
		var grown: Vector3 = core
		grown[axis] += radius
		way = _join(way, cross_box(origin, direction, -grown, grown))
		var u: int = (axis + 1) % 3
		var v: int = (axis + 2) % 3
		var slab: Vector2 = _cross_slab(origin[axis], direction[axis], core[axis])
		if slab.x > slab.y:
			continue
		for corner: int in 4:
			var from := Vector2(
				origin[u] - core[u] * (1.0 if corner & 1 else -1.0), origin[v] - core[v] * (1.0 if corner & 2 else -1.0)
			)
			var along := Vector2(direction[u], direction[v])
			way = _join(way, _overlap(slab, _solve(along.length_squared(), from.dot(along), from.length_squared() - radius * radius)))
	for corner: int in 8:
		var middle := core * Vector3(1.0 if corner & 1 else -1.0, 1.0 if corner & 2 else -1.0, 1.0 if corner & 4 else -1.0)
		way = _join(way, _cross_ellipsoid(origin, direction, middle, Vector3.ONE * radius))
	return way


static func _cross_slab(origin: float, direction: float, half: float) -> Vector2:
	if absf(direction) < PARALLEL:
		return Vector2(-INF, INF) if absf(origin) <= half else MISS
	var middle: float = -origin / direction
	var reach: float = half / absf(direction)
	return Vector2(middle - reach, middle + reach)


static func _join(a: Vector2, b: Vector2) -> Vector2:
	return Vector2(minf(a.x, b.x), maxf(a.y, b.y)) if b.x <= b.y else a


# ---------------------------------------------------------------------------
# Handles. A ray that starts in one of them meets it at once
# ---------------------------------------------------------------------------
## A line from `from` to `to` that is `radius` thick, with round ends.
static func hit_segment(origin: Vector3, direction: Vector3, from: Vector3, to: Vector3, radius: float) -> float:
	var line: Vector3 = to - from
	var length2: float = line.length_squared()
	var between: Vector3 = origin - from
	var slope: float = direction.dot(line)
	var spread: float = length2 - slope * slope
	# The place on the line that is nearest to the ray, then the place on the ray that is nearest to it, and once more
	var share: float = 0.0
	if spread > PARALLEL * length2 and length2 > 0.0:
		share = clampf((between.dot(line) - slope * between.dot(direction)) / spread, 0.0, 1.0)
	var at_mm: float = maxf(direction.dot(from + line * share - origin), 0.0)
	if length2 > 0.0:
		share = clampf((between + direction * at_mm).dot(line) / length2, 0.0, 1.0)
		at_mm = maxf(direction.dot(from + line * share - origin), 0.0)
	var gap: float = (origin + direction * at_mm).distance_to(from + line * share)
	return at_mm if gap <= radius else INF


## A box in any turn. `half` is half of its size.
static func hit_box(origin: Vector3, direction: Vector3, pose: Transform3D, half: Vector3) -> float:
	var to_box: Transform3D = pose.affine_inverse()
	var way: Vector2 = cross_box(to_box * origin, to_box.basis * direction, -half, half)
	return maxf(way.x, 0.0) if way.x <= way.y and way.y >= 0.0 else INF


## A ring around `axis`. The distance from any point to a torus is known exactly, so the ray goes forward by just that, again
## and again, until it touches the ring or has left the ball around it.
static func hit_torus(
	origin: Vector3, direction: Vector3, middle: Vector3, axis: Vector3, ring_radius: float, radius: float
) -> float:
	var from: Vector3 = origin - middle
	var reach: float = ring_radius + radius
	var ball: Vector2 = _solve(1.0, from.dot(direction), from.length_squared() - reach * reach)
	if ball.x > ball.y or ball.y < 0.0:
		return INF
	var at_mm: float = maxf(ball.x, 0.0)
	for i: int in TORUS_STEPS:
		var point: Vector3 = from + direction * at_mm
		var height: float = point.dot(axis)
		var gap: float = Vector2((point - axis * height).length() - ring_radius, height).length() - radius
		if gap < TORUS_TOLERANCE_MM:
			return at_mm
		at_mm += gap
		if at_mm > ball.y:
			return INF
	return INF


# ---------------------------------------------------------------------------
# Dragging
# ---------------------------------------------------------------------------
## The place on an axis that is nearest to a ray, in mm from `from`, or NAN when both run the same way.
static func project_on_axis(origin: Vector3, direction: Vector3, from: Vector3, axis: Vector3) -> float:
	var slope: float = direction.dot(axis)
	var spread: float = 1.0 - slope * slope
	if spread < MIN_AXIS_SIN2:
		return NAN
	var between: Vector3 = origin - from
	return (between.dot(axis) - slope * between.dot(direction)) / spread


## The point where a ray meets a plane, as an angle in radians around `normal`, counted from `zero` (a direction in the plane).
## NAN when it does not meet it.
static func get_angle_on_plane(
	origin: Vector3, direction: Vector3, middle: Vector3, normal: Vector3, zero: Vector3
) -> float:
	var slope: float = direction.dot(normal)
	if absf(slope) < PARALLEL:
		return NAN
	var at_mm: float = (middle - origin).dot(normal) / slope
	if at_mm <= 0.0:
		return NAN
	var arm: Vector3 = origin + direction * at_mm - middle
	if arm.length_squared() < 0.0001:
		return NAN
	return atan2(arm.dot(normal.cross(zero)), arm.dot(zero))
