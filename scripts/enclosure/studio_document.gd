class_name StudioDocument
extends RefCounted
## What the user builds in the Enclosure Studio: a list of shapes for the base and the lid, and whether the standoffs and
## openings of the circuit are added to them. Only numbers in mm: no nodes, no meshes, no UI.
##
## The order of the shapes counts. Every hole cuts what comes before it in its layer, and a solid after it is whole again.
## So a post can be added inside of a box that is already hollow.

## How far a hole reaches past the open side of what it cuts.
const OVERSHOOT_MM: float = 0.2
## So that a copy can be seen beside the shape that it was made from.
const DUPLICATE_OFFSET_MM := Vector3(5.0, 0.0, 5.0)
const AXES: PackedStringArray = ["x", "z"]

var shapes: Array[StudioShape] = []
## Add the standoffs of the perfboard to the base.
var include_auto_standoffs: bool = true
## Cut the openings of the parts, and those that the user stamped, into base and lid.
var include_auto_cutouts: bool = true
## Height at which the lid lies on the base, and the middle of the underside of the perfboard, both from the EnclosureLayout
## that the document was made for. Zero in an empty document.
var lid_split_y_mm: float = 0.0:
	set(value):
		if is_finite(value):
			lid_split_y_mm = StudioShape.round_number(clampf(value, 0.0, StudioShape.MAX_OFFSET_MM))
var board_pos_mm: Vector3 = Vector3.ZERO:
	set(value):
		if value.is_finite():
			board_pos_mm = StudioShape.round_vector(value.clampf(-StudioShape.MAX_OFFSET_MM, StudioShape.MAX_OFFSET_MM))
## A key of EnclosurePreview.COLOR_PRESETS. Another value is ignored.
var color_preset: String = EnclosurePreview.DEFAULT_COLOR_PRESET:
	set(value):
		if EnclosurePreview.COLOR_PRESETS.has(value):
			color_preset = value


# ---------------------------------------------------------------------------
# Shapes
# ---------------------------------------------------------------------------
func find_shape(shape_id: String) -> StudioShape:
	var index: int = find_index(shape_id)
	return shapes[index] if index >= 0 else null


## -1 when there is no such shape.
func find_index(shape_id: String) -> int:
	return shapes.find_custom(func(shape: StudioShape) -> bool: return shape.id == shape_id)


## The shapes of the base or the lid, in their order.
func get_layer_shapes(layer: String) -> Array[StudioShape]:
	return shapes.filter(func(shape: StudioShape) -> bool: return shape.layer == layer)


## Adds a shape at `index`, or at the end. It gets a new ID when it has none or one that is taken.
func add_shape(shape: StudioShape, index: int = -1) -> StudioShape:
	if shape.id.is_empty() or find_index(shape.id) >= 0:
		shape.id = _make_id()
	shapes.insert(index if index >= 0 and index < shapes.size() else shapes.size(), shape)
	return shape


func remove_shape(shape_id: String) -> bool:
	var index: int = find_index(shape_id)
	if index >= 0:
		shapes.remove_at(index)
	return index >= 0


## Swaps a shape with the one before (-1) or after it (+1) in its layer. False at the end of the list.
func reorder_shape(shape_id: String, step: int) -> bool:
	var from: int = find_index(shape_id)
	if from < 0 or step == 0:
		return false
	var to: int = from + signi(step)
	while to >= 0 and to < shapes.size() and shapes[to].layer != shapes[from].layer:
		to += signi(step)
	if to < 0 or to >= shapes.size():
		return false
	var moved: StudioShape = shapes[from]
	shapes[from] = shapes[to]
	shapes[to] = moved
	return true


## Copies a shape to a place right after it, so that the holes which cut the shape also cut its copy. Returns the copy, or null.
func duplicate_shape(shape_id: String, offset_mm: Vector3 = DUPLICATE_OFFSET_MM) -> StudioShape:
	var index: int = find_index(shape_id)
	if index < 0:
		return null
	var copy: StudioShape = shapes[index].duplicate_shape()
	copy.id = ""
	copy.name = Loc.t("%s copy") % copy.name
	copy.locked = false
	copy.pos_mm += offset_mm
	return add_shape(copy, index + 1)


## Moves a shape to the other side of the print bed, as in a mirror that stands on its middle: "x" swaps left and right, "z"
## front and back. For a symmetric pair, duplicate it first. Returns the shape, or null.
func mirror_shape(shape_id: String, axis: String) -> StudioShape:
	var shape: StudioShape = find_shape(shape_id)
	if shape == null or not AXES.has(axis):
		return null
	var flip: Vector3 = Vector3(-1.0, 1.0, 1.0) if axis == "x" else Vector3(1.0, 1.0, -1.0)
	# A mirrored shape is the same shape in another turn, because each one has a side that looks the same in a mirror. For the
	# ramp that is only left and right, for all others front and back too
	var own_flip: Vector3 = Vector3(-1.0, 1.0, 1.0) if shape.primitive == StudioShape.WEDGE else flip
	var turned: Basis = Basis.from_scale(flip) * shape.get_basis() * Basis.from_scale(own_flip)
	var euler: Vector3 = turned.orthonormalized().get_euler()
	shape.rot_deg = Vector3(rad_to_deg(euler.x), rad_to_deg(euler.y), rad_to_deg(euler.z))
	shape.pos_mm *= flip
	return shape


func _make_id() -> String:
	var number: int = shapes.size() + 1
	while find_index("shape_%d" % number) >= 0:
		number += 1
	return "shape_%d" % number


# ---------------------------------------------------------------------------
# Ready-made shapes
# ---------------------------------------------------------------------------
## A document with the plain box of a layout to start from: the base with its cavity, and the lid with its lip. The box has
## sharp corners, whatever the corner style. Without shapes when the layout has no box.
static func create_from_auto_box(layout: EnclosureLayout, params: EnclosureParams = null) -> StudioDocument:
	var document := StudioDocument.new()
	if layout == null or not layout.eligible:
		return document
	var box: EnclosureParams = params if params != null else layout.params
	var inner := Vector2(layout.cavity_size_mm.x, layout.cavity_size_mm.z) * 0.5
	var outer: Vector2 = inner + Vector2.ONE * box.wall_thickness_mm
	var floor_mm: float = box.floor_thickness_mm
	var rim_mm: float = floor_mm + layout.cavity_size_mm.y
	document.lid_split_y_mm = rim_mm
	document.board_pos_mm = layout.board_pos_mm
	document._add_block(Loc.t("Base"), StudioShape.SOLID, StudioShape.BASE, outer, 0.0, rim_mm)
	document._add_block(Loc.t("Base cavity"), StudioShape.HOLE, StudioShape.BASE, inner, floor_mm, rim_mm + OVERSHOOT_MM)
	document._add_block(Loc.t("Lid"), StudioShape.SOLID, StudioShape.LID, outer, rim_mm, rim_mm + box.lid_thickness_mm)
	if box.has_lid_lip():
		var lip: Vector2 = inner - Vector2.ONE * box.clearance_mm
		var lip_mm: float = rim_mm - box.lid_lip_height_mm
		# The lip starts inside of the lid, so the two are one body
		document._add_block(Loc.t("Lid lip"), StudioShape.SOLID, StudioShape.LID, lip, lip_mm, rim_mm + OVERSHOOT_MM)
		document._add_block(
			Loc.t("Lid cavity"), StudioShape.HOLE, StudioShape.LID, lip - Vector2.ONE * EnclosureParams.LID_LIP_THICKNESS_MM,
			lip_mm - OVERSHOOT_MM, rim_mm
		)
	return document


func _add_block(
	block_name: String, operation: String, layer: String, half_mm: Vector2, from_mm: float, to_mm: float
) -> void:
	var shape := StudioShape.new()
	shape.name = block_name
	shape.operation = operation
	shape.layer = layer
	shape.size_mm = Vector3(half_mm.x * 2.0, to_mm - from_mm, half_mm.y * 2.0)
	shape.pos_mm = Vector3(0.0, (from_mm + to_mm) * 0.5, 0.0)
	add_shape(shape)


## The hole that makes a shape hollow, with walls and a floor of `wall_thickness_mm`. A shape of the base is opened upward and
## one of the lid downward, and the hole reaches OVERSHOOT_MM past that side. It has no ID yet: add it right after the shape.
## Null when the shape is too small for such walls.
##
## Of a turned shape, the side that looks up (or down) the most is opened. Something round can only be opened at its ends,
## and a ramp at its slope or its underside.
static func create_hollow_hole(source_shape: StudioShape, wall_thickness_mm: float) -> StudioShape:
	if source_shape == null or not is_finite(wall_thickness_mm) or wall_thickness_mm <= 0.0:
		return null
	var hole: StudioShape = source_shape.duplicate_shape()
	hole.id = ""
	hole.name = Loc.t("%s cavity") % source_shape.name
	hole.operation = StudioShape.HOLE
	hole.locked = false
	var open: Vector3 = _get_open_side(source_shape)
	var size: Vector3 = source_shape.size_mm
	var inner: Vector3
	var offset: Vector3
	if source_shape.primitive == StudioShape.WEDGE:
		var ramp: Dictionary = _hollow_ramp(size, wall_thickness_mm, open.y > 0.0)
		inner = ramp["size_mm"]
		offset = ramp["offset_mm"]
	else:
		# One wall is on the closed side, and the open side is moved out
		inner = size - Vector3.ONE * wall_thickness_mm * 2.0 + open.abs() * (wall_thickness_mm + OVERSHOOT_MM)
		offset = open * (wall_thickness_mm + OVERSHOOT_MM) * 0.5
	if inner[inner.min_axis_index()] < StudioShape.MIN_SIZE_MM:
		return null
	if source_shape.primitive == StudioShape.TUBE:
		hole.primitive = StudioShape.CYLINDER
	hole.size_mm = inner
	hole.pos_mm = source_shape.pos_mm + source_shape.get_basis() * offset
	if source_shape.primitive == StudioShape.ROUNDED_BOX:
		var radius_mm: float = source_shape.corner_radius_mm - wall_thickness_mm
		if radius_mm < StudioShape.MIN_RADIUS_MM:
			hole.primitive = StudioShape.BOX
		else:
			hole.corner_radius_mm = radius_mm
	return hole


## The side of a shape, along its own axes, where create_hollow_hole() opens it.
static func _get_open_side(shape: StudioShape) -> Vector3:
	var wanted: Vector3 = Vector3.DOWN if shape.layer == StudioShape.LID else Vector3.UP
	var sides: Array[Vector3] = [wanted, -wanted]
	if shape.primitive == StudioShape.BOX or shape.primitive == StudioShape.ROUNDED_BOX:
		sides.append_array([Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD])
	var basis: Basis = shape.get_basis()
	var best: Vector3 = wanted
	for side: Vector3 in sides:
		if (basis * side).dot(wanted) > (basis * best).dot(wanted) + 0.001:
			best = side
	return best


## A smaller ramp with the same slope, `wall_mm` away from all sides but the open one: the slope or the underside.
static func _hollow_ramp(size: Vector3, wall_mm: float, opens_slope: bool) -> Dictionary:
	# In the corner of back and underside, with z to the front and y up, the slope is z * height + y * depth = height * depth
	var slope: float = Vector2(size.y, size.z).length()
	var back: float = wall_mm
	var under: float = wall_mm if opens_slope else -OVERSHOOT_MM
	var reach: float = (
		size.y * size.z + (OVERSHOOT_MM if opens_slope else -wall_mm) * slope - back * size.y - under * size.z
	)
	var inner := Vector3(size.x - wall_mm * 2.0, reach / size.z, reach / size.y)
	return {
		"size_mm": inner,
		"offset_mm": Vector3(0.0, under + inner.y * 0.5 - size.y * 0.5, back + inner.z * 0.5 - size.z * 0.5),
	}


# ---------------------------------------------------------------------------
# Saving
# ---------------------------------------------------------------------------
## Only values that JSON has. The same document always gives the same text.
func to_dict() -> Dictionary:
	return {
		"shapes": shapes.map(func(shape: StudioShape) -> Dictionary: return shape.to_dict()),
		"include_auto_standoffs": include_auto_standoffs, "include_auto_cutouts": include_auto_cutouts,
		"lid_split_y_mm": lid_split_y_mm, "board_pos_mm": StudioShape.to_list(board_pos_mm), "color_preset": color_preset,
	}


## Takes anything, also null. Shapes of an unknown kind are left out, and everything else that is missing or makes no sense gets
## its default. Of two shapes with the same ID the second one gets a new one.
static func from_dict(raw: Variant) -> StudioDocument:
	var document := StudioDocument.new()
	if not raw is Dictionary:
		return document
	if raw.get("shapes") is Array:
		for entry: Variant in raw["shapes"]:
			var shape: StudioShape = StudioShape.from_dict(entry)
			if shape != null:
				document.add_shape(shape)
	for key: String in ["include_auto_standoffs", "include_auto_cutouts"]:
		if raw.get(key) is bool:
			document.set(key, raw[key])
	if raw.get("lid_split_y_mm") is float or raw.get("lid_split_y_mm") is int:
		document.lid_split_y_mm = raw["lid_split_y_mm"]
	document.board_pos_mm = StudioShape.from_list(raw.get("board_pos_mm"), Vector3.ZERO)
	if raw.get("color_preset") is String:
		document.color_preset = raw["color_preset"]
	return document
