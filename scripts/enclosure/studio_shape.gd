class_name StudioShape
extends RefCounted
## One shape of an Enclosure Studio document: a body that adds material, or a hole that takes it away. Only numbers in mm
## and degrees: no nodes, no meshes, no UI.
##
## The origin is the middle of the print bed at Y = 0, the same as in EnclosureLayout. `pos_mm` is the geometric center
## of the shape, that is the middle of `size_mm` before turning, so a shape always turns around its own middle. One that
## lies flat on the bed has pos_mm.y = size_mm.y * 0.5.
##
## Every value is limited to its range when it is set, and lengths are rounded to 0.001 mm, so a shape is exactly the same
## after saving and loading.

const BOX: String = "box"
## All twelve edges are rounded.
const ROUNDED_BOX: String = "rounded_box"
## Upright along Y.
const CYLINDER: String = "cylinder"
## A ramp: as high as `size_mm.y` at the back (-Z), down to nothing at the front (+Z).
const WEDGE: String = "wedge"
## A cylinder that is open at both ends.
const TUBE: String = "tube"
## The upper half of a sphere on a flat underside. It is a true half sphere when the height is half of the width.
const DOME: String = "dome"
const PRIMITIVES: PackedStringArray = [BOX, ROUNDED_BOX, CYLINDER, WEDGE, TUBE, DOME]

const SOLID: String = "solid"
const HOLE: String = "hole"
const OPERATIONS: PackedStringArray = [SOLID, HOLE]

const BASE: String = "base"
const LID: String = "lid"
const LAYERS: PackedStringArray = [BASE, LID]

const UM_PER_MM: float = 1000.0
const MIN_SIZE_MM: float = 0.5
const MAX_SIZE_MM: float = 400.0
const MAX_OFFSET_MM: float = 500.0
const MIN_RADIUS_MM: float = 0.2
const MIN_WALL_MM: float = 0.2
## Largest corner radius and tube wall as a share of the smallest side. A little below 0.45, so that something flat is left
## of every face and the bore of a tube stays open.
const MAX_ROUND_SHARE: float = 0.449
## Number of sides of something round. Only every fourth number is used: with those, the shape is exactly as wide as
## `size_mm` along both axes.
const MIN_SEGMENTS: int = 24
const MAX_SEGMENTS: int = 36
const SEGMENT_STEP: int = 4

const DEFAULT_SIZE_MM := Vector3(20.0, 20.0, 20.0)
const DEFAULT_DOME_SIZE_MM := Vector3(20.0, 10.0, 20.0)

## Unique in its document.
var id: String = ""
var name: String = ""
## One of PRIMITIVES. Another value is ignored, as in the next two.
var primitive: String = BOX:
	set(value):
		if PRIMITIVES.has(value):
			primitive = value
var operation: String = SOLID:
	set(value):
		if OPERATIONS.has(value):
			operation = value
## Base and lid are separate bodies. A shape only touches those of its own layer.
var layer: String = BASE:
	set(value):
		if LAYERS.has(value):
			layer = value
var pos_mm: Vector3 = Vector3.ZERO:
	set(value):
		if value.is_finite():
			pos_mm = round_vector(value.clampf(-MAX_OFFSET_MM, MAX_OFFSET_MM))
## Turns around X, Y and Z in Godot's order (Y first, then X, then Z), above -180 and up to 180 degrees.
var rot_deg: Vector3 = Vector3.ZERO:
	set(value):
		if value.is_finite():
			rot_deg = Vector3(_wrap_deg(value.x), _wrap_deg(value.y), _wrap_deg(value.z))
var size_mm: Vector3 = DEFAULT_SIZE_MM:
	set(value):
		if value.is_finite():
			size_mm = round_vector(value.clampf(MIN_SIZE_MM, MAX_SIZE_MM))
			corner_radius_mm = corner_radius_mm
			wall_thickness_mm = wall_thickness_mm
## Only for a rounded box.
var corner_radius_mm: float = 3.0:
	set(value):
		if is_finite(value):
			corner_radius_mm = _limit(value, MIN_RADIUS_MM, minf(size_mm.x, minf(size_mm.y, size_mm.z)) * MAX_ROUND_SHARE)
## Only for a tube.
var wall_thickness_mm: float = 2.4:
	set(value):
		if is_finite(value):
			wall_thickness_mm = _limit(value, MIN_WALL_MM, minf(size_mm.x, size_mm.z) * MAX_ROUND_SHARE)
## For everything round.
var segments: int = 32:
	set(value): segments = roundi(clampi(value, MIN_SEGMENTS, MAX_SEGMENTS) / float(SEGMENT_STEP)) * SEGMENT_STEP
## A hidden shape is not part of the printed body.
var visible: bool = true
## The Studio does not let the user move or change a locked shape. It is built like any other.
var locked: bool = false


## A new shape that lies on the middle of the print bed. The document gives it an ID.
static func create(new_primitive: String, new_operation: String = SOLID, new_layer: String = BASE) -> StudioShape:
	var shape := StudioShape.new()
	shape.primitive = new_primitive
	shape.operation = new_operation
	shape.layer = new_layer
	shape.size_mm = DEFAULT_DOME_SIZE_MM if shape.primitive == DOME else DEFAULT_SIZE_MM
	shape.name = get_primitive_name(shape.primitive)
	shape.rest_on_bed()
	return shape


static func get_primitive_name(of_primitive: String) -> String:
	match of_primitive:
		ROUNDED_BOX:
			return Loc.t("Rounded Box")
		CYLINDER:
			return Loc.t("Cylinder")
		WEDGE:
			return Loc.t("Wedge")
		TUBE:
			return Loc.t("Tube")
		DOME:
			return Loc.t("Dome")
	return Loc.t("Box")


func is_hole() -> bool:
	return operation == HOLE


## Lifts or lowers the shape until the lowest point of the box around it is on the print bed.
func rest_on_bed() -> void:
	pos_mm -= Vector3(0.0, get_bounds_mm().position.y, 0.0)


## Whole quarter turns are exact.
func get_basis() -> Basis:
	var basis := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	for axis: int in 3:
		for i: int in 3:
			var whole: float = roundf(basis[axis][i])
			if absf(basis[axis][i] - whole) < 0.000001:
				basis[axis][i] = whole
	return basis


## From the shape, with its middle at the origin, to its place in the document. In mm.
func get_transform_mm() -> Transform3D:
	return Transform3D(get_basis(), pos_mm)


## The box around the turned shape. For something round that is not turned by quarter turns it is a little too large.
func get_bounds_mm() -> AABB:
	return get_transform_mm() * AABB(size_mm * -0.5, size_mm)


func duplicate_shape() -> StudioShape:
	return from_dict(to_dict())


## Only values that JSON has. The same shape always gives the same text.
func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "primitive": primitive, "operation": operation, "layer": layer,
		"pos_mm": to_list(pos_mm), "rot_deg": to_list(rot_deg), "size_mm": to_list(size_mm),
		"corner_radius_mm": corner_radius_mm, "wall_thickness_mm": wall_thickness_mm, "segments": segments,
		"visible": visible, "locked": locked,
	}


## Takes anything. Missing values and values of a wrong type become the default, others are limited to their range. A shape
## of an unknown kind is null, because a box in its place would not be what the user made.
static func from_dict(raw: Variant) -> StudioShape:
	if not raw is Dictionary or not raw.get("primitive") is String or not PRIMITIVES.has(raw["primitive"]):
		return null
	var shape := StudioShape.new()
	for key: String in ["id", "name", "primitive", "operation", "layer"]:
		if raw.get(key) is String:
			shape.set(key, raw[key])
	# The size comes first, because it limits the radius and the wall
	for key: String in ["size_mm", "pos_mm", "rot_deg"]:
		shape.set(key, from_list(raw.get(key), shape.get(key)))
	for key: String in ["corner_radius_mm", "wall_thickness_mm"]:
		if raw.get(key) is float or raw.get(key) is int:
			shape.set(key, float(raw[key]))
	if raw.get("segments") is float and is_finite(raw["segments"]) or raw.get("segments") is int:
		shape.segments = int(clampf(raw["segments"], MIN_SEGMENTS, MAX_SEGMENTS))
	for key: String in ["visible", "locked"]:
		if raw.get(key) is bool:
			shape.set(key, raw[key])
	return shape


## To 0.001 mm. Vector3.snapped() calculates with single precision, and makes 400.0 a little larger.
static func round_number(value: float) -> float:
	return roundf(value * UM_PER_MM) / UM_PER_MM


static func round_vector(value: Vector3) -> Vector3:
	return Vector3(round_number(value.x), round_number(value.y), round_number(value.z))


## A Vector3 has single precision, which would show in a file as 0.10000000149.
static func to_list(value: Vector3) -> Array:
	return [round_number(value.x), round_number(value.y), round_number(value.z)]


## `default` unless it is a list of three finite numbers.
static func from_list(raw: Variant, default: Vector3) -> Vector3:
	if not raw is Array or raw.size() != 3:
		return default
	for value: Variant in raw:
		if not (value is float or value is int) or not is_finite(value):
			return default
	return Vector3(raw[0], raw[1], raw[2])


static func _wrap_deg(deg: float) -> float:
	var wrapped: float = round_number(wrapf(deg, -180.0, 180.0))
	return 180.0 if wrapped <= -180.0 else wrapped


## The upper limit wins, and rounding never goes above it.
static func _limit(value: float, lowest: float, highest: float) -> float:
	return minf(round_number(maxf(value, lowest)), floorf(highest * UM_PER_MM) / UM_PER_MM)
