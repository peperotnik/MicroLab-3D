class_name StlExporter
extends RefCounted
## Writes the printed box of an EnclosureLayout, or the shapes of the Enclosure Studio, as binary .stl files: 1 unit is 1 mm,
## and Z points up from the print bed.
##
## It takes the counter-clockwise triangles of EnclosureMeshBuilder or CsgEnclosureBuilder, never those of a Godot mesh, which run the
## other way. Y up becomes Z up by a rotation, (x, y, z) -> (x, -z, y). Swapping two axes instead would be a
## mirror, and turn every solid inside out.
##
## The base stands on its floor. The lid lies on its flat outer side with the lip up, so neither needs supports.
## Nothing is written unless EnclosureMeshValidator accepts the solid.

enum Target { BASE, LID, PLATE }

## Added to the name of the project.
const FILE_SUFFIXES: Dictionary = { Target.BASE: "_base.stl", Target.LID: "_lid.stl", Target.PLATE: "_plate.stl" }
## A file that starts with "solid " would be read as a text .stl.
const HEADER_TEXT: String = "MicroLab 3D enclosure, binary STL, units mm, Z up"
const HEADER_BYTES: int = 80
const TRIANGLES_AT: int = HEADER_BYTES + 4
const TRIANGLE_BYTES: int = 50
const VECTOR_BYTES: int = 12
## Between base and lid on the print plate.
const PLATE_GAP_MM: float = 10.0
const UM_PER_MM: float = 1000.0

var _layout: EnclosureLayout
## The solids of the Studio, or null for the classic box.
var _studio_solid: CsgEnclosureBuilder
var _base_mm: PackedVector3Array = []
var _lid_mm: PackedVector3Array = []


## With `studio_solid`, that is exported and `layout` is not used.
func _init(layout: EnclosureLayout, studio_solid: CsgEnclosureBuilder = null) -> void:
	_layout = layout
	_studio_solid = studio_solid
	if studio_solid != null:
		_base_mm = studio_solid.base_triangles_mm
		_lid_mm = studio_solid.lid_triangles_mm
	else:
		var solid: EnclosureMeshBuilder = EnclosureMeshBuilder.build(layout)
		_base_mm = solid.base_triangles_mm
		_lid_mm = solid.lid_triangles_mm


## All export functions return { "ok", "error": translated String, "path", "triangles": int, "bytes": int }.
func export_base_stl(path: String) -> Dictionary:
	return export_stl(Target.BASE, path)


func export_lid_stl(path: String) -> Dictionary:
	return export_stl(Target.LID, path)


## Base and lid side by side.
func export_plate_stl(path: String) -> Dictionary:
	return export_stl(Target.PLATE, path)


func export_stl(target: Target, path: String) -> Dictionary:
	if _studio_solid != null:
		var reason: String = _get_studio_problem(target)
		if not reason.is_empty():
			return _make_result(path, reason)
	elif not _layout.eligible:
		return _make_result(path, Loc.t("There is no enclosure to export for this project."))
	var triangles_mm: PackedVector3Array = get_triangles_mm(target)
	if not is_printable(target, triangles_mm):
		return _make_result(path, Loc.t("The enclosure is not a closed solid, so nothing was exported."))
	return write_file(path, triangles_mm)


## Why the shapes of the Studio cannot be printed, or "".
func _get_studio_problem(target: Target) -> String:
	for layer: String in StudioShape.LAYERS:
		if target == (Target.LID if layer == StudioShape.BASE else Target.BASE):
			continue
		for warning: Dictionary in _studio_solid.warnings:
			if warning["layer"] == layer and not _studio_solid.is_printable(layer):
				return warning["message"]
	return ""


## The solid as it goes into the file: counter-clockwise seen from outside, Z up, lowest point at Z = 0.
func get_triangles_mm(target: Target) -> PackedVector3Array:
	match target:
		Target.BASE:
			return _drop_to_bed(_center(to_z_up(_base_mm)))
		Target.LID:
			return _drop_to_bed(_center(turn_over(to_z_up(_lid_mm))))
	var base: AABB = get_bounds_mm(Target.BASE)
	var lid: AABB = get_bounds_mm(Target.LID)
	return (
		_move(get_triangles_mm(Target.BASE), Vector3(_get_plate_base_x_mm(base, lid), 0.0, 0.0))
		+ _move(get_triangles_mm(Target.LID), Vector3(_get_plate_lid_x_mm(base, lid), 0.0, 0.0))
	)


## Where the solid should be in the file, worked out from the layout, or from the solids of the Studio as they were checked.
func get_bounds_mm(target: Target) -> AABB:
	var base_size: Vector3
	var lid_size: Vector3
	if _studio_solid != null:
		base_size = (_studio_solid.reports[StudioShape.BASE]["bounds_mm"] as AABB).size
		lid_size = (_studio_solid.reports[StudioShape.LID]["bounds_mm"] as AABB).size
	else:
		base_size = EnclosureMeshValidator.get_base_bounds_mm(_layout).size
		lid_size = EnclosureMeshValidator.get_lid_bounds_mm(_layout).size
	var base := AABB(Vector3(base_size.x * -0.5, base_size.z * -0.5, 0.0), Vector3(base_size.x, base_size.z, base_size.y))
	var lid := AABB(Vector3(lid_size.x * -0.5, lid_size.z * -0.5, 0.0), Vector3(lid_size.x, lid_size.z, lid_size.y))
	match target:
		Target.BASE:
			return base
		Target.LID:
			return lid
	var base_shift := Vector3(_get_plate_base_x_mm(base, lid), 0.0, 0.0)
	var lid_shift := Vector3(_get_plate_lid_x_mm(base, lid), 0.0, 0.0)
	return AABB(base.position + base_shift, base.size).merge(AABB(lid.position + lid_shift, lid.size))


## A closed solid of the right size. Only the classic box is always one body: the user may put several side by side.
func is_printable(target: Target, triangles_mm: PackedVector3Array) -> bool:
	var stats: Dictionary = EnclosureMeshValidator.validate(triangles_mm, get_bounds_mm(target))
	return bool(stats["watertight"]) and (
		_studio_solid != null or int(stats["shells"]) == (2 if target == Target.PLATE else 1)
	)


## Where the middles of base and lid are on the plate: PLATE_GAP_MM between the two, and both together in the middle.
static func _get_plate_base_x_mm(_base: AABB, lid: AABB) -> float:
	return (lid.size.x + PLATE_GAP_MM) * -0.5


static func _get_plate_lid_x_mm(base: AABB, _lid: AABB) -> float:
	return (base.size.x + PLATE_GAP_MM) * 0.5


# ---------------------------------------------------------------------------
# Rotations. Both have the determinant +1, so the order of the corners stays right
# ---------------------------------------------------------------------------
## Y up -> Z up: a quarter turn around X.
static func to_z_up(triangles_mm: PackedVector3Array) -> PackedVector3Array:
	return Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3.ZERO) * triangles_mm


## Half a turn around X, which puts the top of a lid down.
static func turn_over(triangles_mm: PackedVector3Array) -> PackedVector3Array:
	return Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, -1)), Vector3.ZERO) * triangles_mm


static func _drop_to_bed(triangles_mm: PackedVector3Array) -> PackedVector3Array:
	var lowest_mm: float = INF
	for corner_mm: Vector3 in triangles_mm:
		lowest_mm = minf(lowest_mm, corner_mm.z)
	return _move(triangles_mm, Vector3(0.0, 0.0, -lowest_mm))


## Shapes of the Studio can be anywhere on the bed. The classic box is in the middle already.
static func _center(triangles_mm: PackedVector3Array) -> PackedVector3Array:
	if triangles_mm.is_empty():
		return triangles_mm
	var bounds := AABB(triangles_mm[0], Vector3.ZERO)
	for corner_mm: Vector3 in triangles_mm:
		bounds = bounds.expand(corner_mm)
	var middle: Vector3 = bounds.get_center()
	# Whole µm, so that no two corners are rounded in different directions
	var offset := Vector3(StudioShape.round_number(-middle.x), StudioShape.round_number(-middle.y), 0.0)
	return triangles_mm if offset.is_zero_approx() else _move(triangles_mm, offset)


## Ends on whole µm again, so that corners which were the same still are.
static func _move(triangles_mm: PackedVector3Array, offset_mm: Vector3) -> PackedVector3Array:
	var moved: PackedVector3Array = triangles_mm.duplicate()
	for i: int in moved.size():
		moved[i] = Vector3(Vector3i(((moved[i] + offset_mm) * UM_PER_MM).round())) / UM_PER_MM
	return moved


# ---------------------------------------------------------------------------
# Files
# ---------------------------------------------------------------------------
## To the outside of a counter-clockwise triangle, with the length 1.
static func get_normal(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	return (b - a).cross(c - a).normalized()


## Header, number of triangles, and 50 bytes for each: normal, three corners, and two bytes that are 0.
static func encode_binary_stl(triangles_mm: PackedVector3Array) -> PackedByteArray:
	@warning_ignore("integer_division")
	var count: int = triangles_mm.size() / 3
	var bytes: PackedByteArray = HEADER_TEXT.rpad(HEADER_BYTES).to_ascii_buffer()
	bytes.resize(TRIANGLES_AT + count * TRIANGLE_BYTES)
	bytes.encode_u32(HEADER_BYTES, count)
	for i: int in count:
		var at: int = TRIANGLES_AT + i * TRIANGLE_BYTES
		var a: Vector3 = triangles_mm[i * 3]
		var b: Vector3 = triangles_mm[i * 3 + 1]
		var c: Vector3 = triangles_mm[i * 3 + 2]
		for vector: Vector3 in [get_normal(a, b, c), a, b, c]:
			bytes.encode_float(at, vector.x)
			bytes.encode_float(at + 4, vector.y)
			bytes.encode_float(at + 8, vector.z)
			at += VECTOR_BYTES
		bytes.encode_u16(at, 0)
	return bytes


## Reads a binary .stl back: { "ok", "error", "header", "triangles": int, "triangles_mm": three corners each,
## "normals": one each }.
static func parse_binary_stl(bytes: PackedByteArray) -> Dictionary:
	var result: Dictionary = {
		"ok": false, "error": "", "header": "", "triangles": 0, "triangles_mm": PackedVector3Array(),
		"normals": PackedVector3Array(),
	}
	if bytes.size() < TRIANGLES_AT:
		result["error"] = Loc.t("The file is too short for a binary .stl.")
		return result
	result["header"] = bytes.slice(0, HEADER_BYTES).get_string_from_ascii()
	if String(result["header"]).begins_with("solid "):
		result["error"] = Loc.t("This is a text .stl.")
		return result
	var count: int = bytes.decode_u32(HEADER_BYTES)
	if bytes.size() != TRIANGLES_AT + count * TRIANGLE_BYTES:
		result["error"] = Loc.t("The size of the file does not match its number of triangles.")
		return result
	var corners: PackedVector3Array = []
	var normals: PackedVector3Array = []
	corners.resize(count * 3)
	normals.resize(count)
	for i: int in count:
		var at: int = TRIANGLES_AT + i * TRIANGLE_BYTES
		normals[i] = _decode_vector(bytes, at)
		for j: int in 3:
			corners[i * 3 + j] = _decode_vector(bytes, at + VECTOR_BYTES * (j + 1))
	result.merge({ "ok": true, "triangles": count, "triangles_mm": corners, "normals": normals }, true)
	return result


static func _decode_vector(bytes: PackedByteArray, at: int) -> Vector3:
	return Vector3(bytes.decode_float(at), bytes.decode_float(at + 4), bytes.decode_float(at + 8))


static func write_file(path: String, triangles_mm: PackedVector3Array) -> Dictionary:
	var bytes: PackedByteArray = encode_binary_stl(triangles_mm)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return _make_result(path, Loc.t("Could not write the file (%s).") % error_string(FileAccess.get_open_error()))
	var written: bool = file.store_buffer(bytes)
	var write_error: Error = file.get_error()
	file.close()
	if not written or write_error != OK:
		return _make_result(path, Loc.t("Could not write the file (%s).") % error_string(write_error))
	var result: Dictionary = _make_result(path, "")
	@warning_ignore("integer_division")
	result["triangles"] = triangles_mm.size() / 3
	result["bytes"] = bytes.size()
	return result


static func _make_result(path: String, error: String) -> Dictionary:
	return { "ok": error.is_empty(), "error": error, "path": path, "triangles": 0, "bytes": 0 }
