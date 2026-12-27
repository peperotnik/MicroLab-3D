class_name StudioEditor
extends RefCounted
## Everything that the user can do to the shapes of the Enclosure Studio, apart from choosing one: the buttons, fields and keys
## all end here. Each change is reported once, with the document as it was before, so that Undo and the project file never miss one.
##
## A locked shape can be hidden, sorted, copied and unlocked, but not changed or deleted.

## Something is different now. `before` is StudioDocument.to_dict(), `before_id` the shape that was selected. Changes with the
## same `merge_key` in quick succession are one step for the user.
signal edited(label: String, before: Dictionary, before_id: String, merge_key: String)
signal notice_requested(message: String, is_error: bool)
signal active_layer_changed(layer: String)
## Something is about to change. A field that is being typed in has to store its text now, so that it becomes a step of its own.
signal about_to_edit

## Value of StudioShape -> name of the Undo step.
const LABELS: Dictionary = {
	"name": "Rename Shape", "operation": "Change Solid / Hole", "layer": "Change Layer", "pos_mm": "Move Shape",
	"rot_deg": "Rotate Shape", "size_mm": "Resize Shape", "corner_radius_mm": "Edit Shape", "wall_thickness_mm": "Edit Shape",
	"segments": "Edit Shape", "visible": "Show / Hide Shape", "locked": "Lock / Unlock Shape",
}
## What can be changed on a locked shape.
const FREE_KEYS: PackedStringArray = ["visible", "locked"]
const DRAG_LABELS: Dictionary = {
	StudioGizmo.Mode.MOVE: "Move Shape", StudioGizmo.Mode.ROTATE: "Rotate Shape", StudioGizmo.Mode.SCALE: "Resize Shape",
}

## Where new shapes go: StudioShape.BASE or LID.
var active_layer: String = StudioShape.BASE:
	set(value):
		if StudioShape.LAYERS.has(value) and value != active_layer:
			active_layer = value
			active_layer_changed.emit(value)

var _controller: EnclosureStudioController


func _init(controller: EnclosureStudioController) -> void:
	_controller = controller
	_controller.transform_drag_committed.connect(_on_drag_committed)


func get_document() -> StudioDocument:
	return _controller.get_document()


# ---------------------------------------------------------------------------
# Shapes
# ---------------------------------------------------------------------------
## A new solid that lies on the middle of the bed, in the active layer. It is selected.
func add_primitive(primitive: String) -> StudioShape:
	var shape: StudioShape = StudioShape.create(primitive, StudioShape.SOLID, active_layer)
	shape.name = _make_name(shape.name)
	_show_layer(active_layer)
	_edit(tr("Add Shape"), func() -> String: return get_document().add_shape(shape).id)
	return shape


func delete_shape(shape_id: String) -> bool:
	return _is_free(shape_id) and _edit(tr("Delete Shape"), func() -> void: get_document().remove_shape(shape_id))


## The copy is selected.
func duplicate_shape(shape_id: String) -> bool:
	return get_document().find_shape(shape_id) != null and _edit(
		tr("Duplicate Shape"), func() -> String: return get_document().duplicate_shape(shape_id).id
	)


## Moves the shape itself to the other side of the bed: `axis` is "x" or "z".
func mirror_shape(shape_id: String, axis: String) -> bool:
	return _is_free(shape_id) and _edit(
		tr("Mirror Shape"), func() -> void: get_document().mirror_shape(shape_id, axis)
	)


## Up (-1) or down (+1) in the order of its layer. A hole only cuts what comes before it.
func reorder_shape(shape_id: String, step: int) -> bool:
	return _edit(tr("Reorder Shapes"), func() -> void: get_document().reorder_shape(shape_id, step))


## Makes a solid hollow, with walls as thick as those of the classic box. The new hole is selected.
func hollow_shape(shape_id: String) -> bool:
	about_to_edit.emit()
	var shape: StudioShape = get_document().find_shape(shape_id)
	if shape == null or shape.is_hole():
		notice_requested.emit(tr("Select a solid shape to make it hollow."), true)
		return false
	var hole: StudioShape = StudioDocument.create_hollow_hole(shape, get_wall_thickness_mm())
	if hole == null:
		notice_requested.emit(
			tr("%s is too small for walls of %.1f mm.") % [shape.name, get_wall_thickness_mm()], true
		)
		return false
	return _edit(tr("Hollow Shape"), func() -> String:
		return get_document().add_shape(hole, get_document().find_index(shape_id) + 1).id
	)


func get_wall_thickness_mm() -> float:
	var layout: EnclosureLayout = _controller.get_layout()
	return layout.params.wall_thickness_mm if layout != null else EnclosureParams.new().wall_thickness_mm


## Puts the plain box of the circuit in place of all shapes.
func start_from_auto_box() -> bool:
	var layout: EnclosureLayout = _controller.get_layout()
	if layout == null:
		notice_requested.emit(tr("There is no box for this circuit. It needs a perfboard and no breadboard."), true)
		return false
	var box: StudioDocument = StudioDocument.create_from_auto_box(layout)
	var has_changed: bool = _edit(tr("Start from Auto-Box"), func() -> void:
		var document: StudioDocument = get_document()
		document.shapes = box.shapes
		document.lid_split_y_mm = box.lid_split_y_mm
		document.board_pos_mm = box.board_pos_mm
	)
	if not has_changed:
		notice_requested.emit(tr("The shapes are those of the auto box already."), false)
	return has_changed


# ---------------------------------------------------------------------------
# Values
# ---------------------------------------------------------------------------
## Sets one property of a shape. With `is_running`, it is one of many quick changes, for example from the arrows of a field.
func set_value(shape_id: String, key: String, value: Variant, is_running: bool = false) -> bool:
	var shape: StudioShape = get_document().find_shape(shape_id)
	if shape == null or not FREE_KEYS.has(key) and not _is_free(shape_id):
		return false
	if key == "layer":
		_show_layer(value)
	return _edit(
		tr(LABELS[key]), func() -> void: shape.set(key, value), "studio:%s:%s" % [shape_id, key] if is_running else ""
	)


## The same for X, Y or Z (0 to 2) of a place, turn or size.
func set_axis_value(shape_id: String, key: String, axis: int, value: float) -> bool:
	var shape: StudioShape = get_document().find_shape(shape_id)
	if shape == null or not _is_free(shape_id):
		return false
	var values: Vector3 = shape.get(key)
	values[axis] = value
	return _edit(tr(LABELS[key]), func() -> void: shape.set(key, values), "studio:%s:%s:%d" % [shape_id, key, axis])


func set_auto_standoffs(is_on: bool) -> bool:
	return _edit(tr("Auto-Standoffs"), func() -> void: get_document().include_auto_standoffs = is_on)


func set_auto_cutouts(is_on: bool) -> bool:
	return _edit(tr("Auto-Cutouts"), func() -> void: get_document().include_auto_cutouts = is_on)


## A key of EnclosurePreview.COLOR_PRESETS.
func set_color_preset(preset: String) -> bool:
	return _edit(tr("Change Enclosure Color"), func() -> void: get_document().color_preset = preset)


# ---------------------------------------------------------------------------
# Reporting
# ---------------------------------------------------------------------------
## `change` returns the ID of the shape to select, or nothing. False when nothing is different afterwards.
func _edit(label: String, change: Callable, merge_key: String = "") -> bool:
	_controller.cancel_drag()
	if merge_key.is_empty():
		about_to_edit.emit()
	var before: Dictionary = get_document().to_dict()
	var before_id: String = _controller.get_selected_id()
	var selected: Variant = change.call()
	if get_document().to_dict() == before:
		return false
	_controller.document_changed(merge_key.is_empty())
	if selected is String:
		_controller.select_shape(selected)
	edited.emit(label, before, before_id, merge_key)
	return true


## Scaling moves a shape as well, so the whole shape as it was goes into the document from before.
func _on_drag_committed(shape_id: String, before_shape: Dictionary, after_shape: Dictionary) -> void:
	var before: Dictionary = get_document().to_dict()
	before["shapes"][get_document().find_index(shape_id)] = before_shape
	# An arrow resizes the shape while Ctrl is held
	var is_resized: bool = after_shape["size_mm"] != before_shape["size_mm"]
	var mode: StudioGizmo.Mode = StudioGizmo.Mode.SCALE if is_resized else _controller.get_gizmo().get_mode()
	edited.emit(tr(DRAG_LABELS[mode]), before, shape_id, "")


func _is_free(shape_id: String) -> bool:
	var shape: StudioShape = get_document().find_shape(shape_id)
	if shape != null and shape.locked:
		notice_requested.emit(tr("%s is locked. Unlock it first.") % shape.name, true)
	return shape != null and not shape.locked


## What the user adds should not be out of sight.
func _show_layer(layer: String) -> void:
	if not _controller.is_layer_shown(layer):
		_controller.set_display_mode(EnclosureStudioController.MODE_BOTH)


## "Box", "Box 2", "Box 3".
func _make_name(primitive_name: String) -> String:
	var taken: Array = get_document().shapes.map(func(shape: StudioShape) -> String: return shape.name)
	var unique: String = primitive_name
	var number: int = 2
	while taken.has(unique):
		unique = "%s %d" % [primitive_name, number]
		number += 1
	return unique
