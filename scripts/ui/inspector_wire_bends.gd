class_name InspectorWireBends
extends RefCounted
## The list of bends of the selected wire: X, Y and Z of each one in mm, with buttons to add and remove them.

## The user changed the bends. `bends_mm` is the whole new list.
signal edited(bends_mm: PackedVector3Array)
signal edit_finished

const FIELD_WIDTH_PX: float = 76.0

var add_button: Button
var clear_button: Button
var list: VBoxContainer
## The list with its column titles, hidden while there are no bends.
var table: Control

var _make_field: Callable
var _bends_mm := PackedVector3Array()
var _wire: WireInstance = null
var _locked: bool = false
var _updating: bool = false
## One [x, y, z] per bend.
var _fields: Array[Array] = []


## `make_field` builds a SpinBox from its name and its lowest and highest value.
func _init(
	add: Button, clear: Button, bend_table: Control, rows: VBoxContainer, make_field: Callable
) -> void:
	add_button = add
	clear_button = clear
	table = bend_table
	list = rows
	_make_field = make_field
	add_button.pressed.connect(_on_add_pressed)
	clear_button.pressed.connect(func() -> void: _commit(PackedVector3Array(), true))


func refresh(wire: WireInstance) -> void:
	_wire = wire
	_bends_mm = wire.wire_data.bends_mm.duplicate()
	if _fields.size() != _bends_mm.size():
		_rebuild_rows()
	table.visible = not _bends_mm.is_empty()
	_updating = true
	for i: int in range(_bends_mm.size()):
		for axis: int in range(3):
			(_fields[i][axis] as SpinBox).set_value_no_signal(_bends_mm[i][axis])
	_updating = false
	set_locked(_locked)


func set_locked(locked: bool) -> void:
	_locked = locked
	add_button.disabled = locked or _bends_mm.size() >= WireData.MAX_BENDS
	clear_button.disabled = locked or _bends_mm.is_empty()
	for i: int in range(_fields.size()):
		for field: SpinBox in _fields[i]:
			field.editable = not locked
		get_remove_button(i).disabled = locked


func get_field(bend: int, axis: int) -> SpinBox:
	return _fields[bend][axis]


func get_remove_button(bend: int) -> Button:
	return list.get_child(bend).get_node("RemoveBendButton") as Button


func _rebuild_rows() -> void:
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	_fields.clear()
	for i: int in range(_bends_mm.size()):
		var row := HBoxContainer.new()
		row.name = "WireBend_%d" % i
		row.add_theme_constant_override("separation", 4)
		list.add_child(row)
		var fields: Array = []
		for axis: int in range(3):
			var field: SpinBox = _make_field.call(
				"Bend%s" % "XYZ"[axis], WireData.BEND_MIN_MM[axis], WireData.BEND_MAX_MM[axis]
			)
			field.custom_minimum_size.x = FIELD_WIDTH_PX
			field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			field.tooltip_text = tr("%s of bend %d in mm") % ["XYZ"[axis], i + 1]
			field.value_changed.connect(_on_field_changed.bind(i, axis))
			row.add_child(field)
			fields.append(field)
		_fields.append(fields)
		var remove := Button.new()
		remove.name = "RemoveBendButton"
		remove.text = "×"
		remove.tooltip_text = tr("Remove this bend")
		remove.focus_mode = Control.FOCUS_NONE
		ThemeBuilder.apply_compact_button(remove, 6, 2, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
		remove.pressed.connect(_on_remove_pressed.bind(i))
		row.add_child(remove)


func _on_field_changed(value: float, bend: int, axis: int) -> void:
	if _updating or bend >= _bends_mm.size():
		return
	var changed: PackedVector3Array = _bends_mm.duplicate()
	var bend_mm: Vector3 = changed[bend]
	bend_mm[axis] = value
	changed[bend] = bend_mm
	_commit(changed, false)


func _on_add_pressed() -> void:
	if is_instance_valid(_wire):
		_commit(_wire.get_bends_with_new_one(), true)


func _on_remove_pressed(bend: int) -> void:
	var changed: PackedVector3Array = _bends_mm.duplicate()
	changed.remove_at(bend)
	_commit(changed, true)


func _commit(bends_mm: PackedVector3Array, is_complete: bool) -> void:
	if _locked:
		return
	if is_complete:
		edit_finished.emit()
	edited.emit(bends_mm)
	if is_complete:
		edit_finished.emit()
