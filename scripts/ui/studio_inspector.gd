class_name StudioInspector
extends PanelContainer
## Right panel of the Enclosure Studio: every value of the selected shape in mm and degrees, what can be done with it, and the color
## of the filament. It reads the shape and hands every change to the StudioEditor.

## A run of changes to a number ended.
signal edit_finished

const PANEL_WIDTH_PX: float = 312.0
const FIELD_STEP: float = 0.001
const MOVE_ARROW_STEP_MM: float = 1.0
const ROTATE_ARROW_STEP_DEG: float = 15.0
const AXIS_NAMES: PackedStringArray = ["X", "Y", "Z"]
## Like the handles, but light enough for text on the dark panel.
const AXIS_COLORS: Array[Color] = [Color("#ec7a72"), Color("#8cc25f"), Color("#82abea")]
## [value of StudioShape, node name, label, tooltip, lowest, highest, step of the arrows]
const VECTORS: Array[Array] = [
	[
		"pos_mm", "Position", "Position (mm)", "Middle of the shape. Y is up, and 0 is the print bed",
		-StudioShape.MAX_OFFSET_MM, StudioShape.MAX_OFFSET_MM, MOVE_ARROW_STEP_MM,
	],
	["rot_deg", "Rotation", "Rotation (°)", "Turned around Y first, then X, then Z", -180.0, 180.0, ROTATE_ARROW_STEP_DEG],
	[
		"size_mm", "Size", "Size (mm)", "Size along the axes of the shape itself",
		StudioShape.MIN_SIZE_MM, StudioShape.MAX_SIZE_MM, MOVE_ARROW_STEP_MM,
	],
]
## [value, node name, label, tooltip, primitives that have it, lowest, highest, step, step of the arrows, unit]
const EXTRAS: Array[Array] = [
	[
		"corner_radius_mm", "CornerRadiusSpinBox", "Corner Radius", "Radius of all twelve edges", [StudioShape.ROUNDED_BOX],
		StudioShape.MIN_RADIUS_MM, StudioShape.MAX_SIZE_MM * 0.5, FIELD_STEP, 0.5, "mm",
	],
	[
		"wall_thickness_mm", "WallThicknessSpinBox", "Wall Thickness", "Thickness of the wall of the tube", [StudioShape.TUBE],
		StudioShape.MIN_WALL_MM, StudioShape.MAX_SIZE_MM * 0.5, FIELD_STEP, 0.4, "mm",
	],
	[
		"segments", "SegmentsSpinBox", "Segments", "Number of sides of round parts: 24, 28, 32 or 36",
		[StudioShape.ROUNDED_BOX, StudioShape.CYLINDER, StudioShape.TUBE, StudioShape.DOME],
		StudioShape.MIN_SEGMENTS, StudioShape.MAX_SEGMENTS, StudioShape.SEGMENT_STEP, StudioShape.SEGMENT_STEP, "",
	],
]
const OPERATIONS: Array[Array] = [
	[StudioShape.SOLID, "SolidButton", "Solid", "Adds material"],
	[StudioShape.HOLE, "HoleButton", "Hole", "Takes material away from the shapes above it in the list"],
]
const LAYERS: Array[Array] = [
	[StudioShape.BASE, "BaseLayerButton", "Base", "Part of the box"],
	[StudioShape.LID, "LidLayerButton", "Lid", "Part of the lid"],
]

var _controller: EnclosureStudioController
var _editor: StudioEditor
## The shape in the fields. It changes only after what was typed for the last one is stored.
var _shape_id: String = ""
var _is_updating: bool = false
var _empty_note: Label
## The parts of the panel around _empty_note and the fields that only some shapes have.
var _empty_section: Control
var _extras_section: Control
var _lock_note: Label
var _content: VBoxContainer
var _scroll: ScrollContainer
var _name_field: LineEdit
## Value -> { choice: Button }.
var _choices: Dictionary = { "operation": {}, "layer": {} }
## Value -> three SpinBoxes, or one.
var _vector_spins: Dictionary = {}
var _extra_spins: Dictionary = {}
var _action_buttons: Dictionary = {}
var _swatches: Dictionary = {}
var _loc_bindings: Array[Array] = []


func _init() -> void:
	name = "StudioInspector"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	add_theme_stylebox_override("panel", ThemeBuilder.make_panel_frame())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	var header: HBoxContainer = ThemeBuilder.add_panel_header(column, "StudioInspectorHeader", "StudioInspectorTitle", tr("Shape"))
	_bind_loc(header.get_node("StudioInspectorTitle") as Label, "Shape")
	_scroll = ScrollContainer.new()
	_scroll.name = "StudioInspectorScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	var scrolled := VBoxContainer.new()
	scrolled.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scrolled.add_theme_constant_override("separation", 0)
	_scroll.add_child(scrolled)
	_empty_note = _make_note("StudioEmptyNote", tr("Select a shape to change its place, turn and size, or add one on the left."))
	_bind_loc(_empty_note, "Select a shape to change its place, turn and size, or add one on the left.")
	var empty_rows: VBoxContainer = EnclosurePanel._add_section(scrolled)
	empty_rows.add_child(_empty_note)
	_empty_section = empty_rows.get_parent()
	_content = VBoxContainer.new()
	_content.name = "StudioInspectorContent"
	_content.add_theme_constant_override("separation", 0)
	scrolled.add_child(_content)
	_build_general(EnclosurePanel._add_section(_content))
	for spec: Array in VECTORS:
		_content.add_child(ThemeBuilder.make_hairline())
		_build_vector(EnclosurePanel._add_section(_content), spec)
	_extras_section = VBoxContainer.new()
	_extras_section.add_theme_constant_override("separation", 0)
	_content.add_child(_extras_section)
	_extras_section.add_child(ThemeBuilder.make_hairline())
	var extras: VBoxContainer = EnclosurePanel._add_section(_extras_section)
	for spec: Array in EXTRAS:
		_build_extra(extras, spec)
	_content.add_child(ThemeBuilder.make_hairline())
	_build_actions(EnclosurePanel._add_section(_content))
	# The color belongs to the whole box, so it is always there
	column.add_child(ThemeBuilder.make_hairline())
	_build_swatches(EnclosurePanel._add_section(column))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _content != null:
		retranslate()


func retranslate() -> void:
	for entry: Array in _loc_bindings:
		var ctrl := entry[0] as Control
		if is_instance_valid(ctrl):
			ctrl.set(entry[2], tr(String(entry[1])))


func _bind_loc(ctrl: Control, key: String, prop: String = "text") -> void:
	if not key.is_empty():
		_loc_bindings.append([ctrl, key, prop])


func setup(controller: EnclosureStudioController, editor: StudioEditor) -> void:
	_controller = controller
	_editor = editor
	_controller.selection_changed.connect(func(_id: String) -> void: refresh())
	_editor.about_to_edit.connect(_store_typed_text)
	refresh()


func get_name_field() -> LineEdit:
	return _name_field


## `key` is "operation" or "layer".
func get_choice_button(key: String, value: String) -> Button:
	return _choices[key][value]


## `key` is "pos_mm", "rot_deg" or "size_mm", `axis` 0 to 2.
func get_axis_spinbox(key: String, axis: int) -> SpinBox:
	return _vector_spins[key][axis]


## `key` is "corner_radius_mm", "wall_thickness_mm" or "segments".
func get_extra_spinbox(key: String) -> SpinBox:
	return _extra_spins[key]


func get_spinboxes() -> Array[SpinBox]:
	var spins: Array[SpinBox] = []
	for group: Array in _vector_spins.values() + [_extra_spins.values()]:
		spins.append_array(group)
	return spins


## "Duplicate", "MirrorX", "MirrorZ" or "Delete".
func get_action_button(action: String) -> Button:
	return _action_buttons[action]


func get_swatch(preset: String) -> Button:
	return _swatches[preset]


func get_scroll() -> ScrollContainer:
	return _scroll


# ---------------------------------------------------------------------------
# Showing
# ---------------------------------------------------------------------------
## Call it after every change of the document.
func refresh() -> void:
	var shape: StudioShape = _controller.get_selected_shape()
	var shape_id: String = shape.id if shape != null else ""
	if shape_id != _shape_id:
		_store_typed_text()
		_shape_id = shape_id
		# Storing may have changed the document, but never this shape
		shape = _controller.get_selected_shape()
	_is_updating = true
	_empty_section.visible = shape == null
	_content.visible = shape != null
	for preset: String in _swatches:
		(_swatches[preset] as Button).set_pressed_no_signal(preset == _controller.get_document().color_preset)
	if shape != null:
		_show_shape(shape)
	_is_updating = false


func _show_shape(shape: StudioShape) -> void:
	if not _name_field.has_focus():
		_name_field.text = shape.name
	_name_field.editable = not shape.locked
	_lock_note.visible = shape.locked
	for key: String in _choices:
		for value: String in _choices[key]:
			var button: Button = _choices[key][value]
			button.set_pressed_no_signal(shape.get(key) == value)
			button.disabled = shape.locked
	for key: String in _vector_spins:
		for axis: int in 3:
			var spin: SpinBox = _vector_spins[key][axis]
			spin.value = (shape.get(key) as Vector3)[axis]
			spin.editable = not shape.locked
	_extras_section.visible = EXTRAS.any(func(spec: Array) -> bool: return (spec[4] as Array).has(shape.primitive))
	for spec: Array in EXTRAS:
		var spin: SpinBox = _extra_spins[spec[0]]
		(spin.get_parent() as Control).visible = (spec[4] as Array).has(shape.primitive)
		spin.value = shape.get(spec[0])
		spin.editable = not shape.locked
	for action: String in ["MirrorX", "MirrorZ", "Delete"]:
		(_action_buttons[action] as Button).disabled = shape.locked


## A field stores its text when it loses the focus. That has to happen while it still belongs to the old shape.
func _store_typed_text() -> void:
	var focused: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()


## Puts back what the shape has, before Esc leaves the field.
func discard_typed_text() -> void:
	var shape: StudioShape = _controller.get_document().find_shape(_shape_id)
	if _name_field.has_focus() and shape != null:
		_name_field.text = shape.name
	for spin: SpinBox in get_spinboxes():
		if spin.get_line_edit().has_focus():
			spin.get_line_edit().text = String.num(spin.value, 3)


# ---------------------------------------------------------------------------
# Changes
# ---------------------------------------------------------------------------
func _store_name() -> void:
	if _is_updating or _shape_id.is_empty():
		return
	var shape: StudioShape = _controller.get_document().find_shape(_shape_id)
	if shape == null or shape.locked:
		return
	var new_name: String = _name_field.text.strip_edges()
	if new_name.is_empty():
		_name_field.text = shape.name
	else:
		_editor.set_value(_shape_id, "name", new_name)


func _on_axis_changed(value: float, key: String, axis: int) -> void:
	if not _is_updating:
		_editor.set_axis_value(_shape_id, key, axis, value)
		# The shape may have limited the value. Then nothing is different, and the field has to go back
		refresh()


func _on_extra_changed(value: float, key: String) -> void:
	if not _is_updating:
		_editor.set_value(_shape_id, key, roundi(value) if key == "segments" else value, true)
		refresh()


# ---------------------------------------------------------------------------
# Controls
# ---------------------------------------------------------------------------
func _build_general(rows: VBoxContainer) -> void:
	_name_field = LineEdit.new()
	_name_field.name = "ShapeNameField"
	_name_field.tooltip_text = tr("Name of the shape in the list")
	_bind_loc(_name_field, "Name of the shape in the list", "tooltip_text")
	_name_field.max_length = 40
	_name_field.custom_minimum_size = Vector2(200.0, 26.0)
	ThemeBuilder.apply_compact_line_edit(_name_field)
	_name_field.text_submitted.connect(func(_text: String) -> void: _name_field.release_focus())
	_name_field.focus_exited.connect(_store_name)
	var name_row: HBoxContainer = EnclosurePanel.add_row(rows, tr("Name"))
	_bind_loc(name_row.get_child(0) as Label, "Name")
	name_row.add_child(_name_field)
	_build_choice(rows, "operation", "Kind", OPERATIONS)
	_build_choice(rows, "layer", "Part of", LAYERS)
	_lock_note = _make_note("StudioLockNote", tr("This shape is locked. Unlock it in the list to change it."))
	_bind_loc(_lock_note, "This shape is locked. Unlock it in the list to change it.")
	rows.add_child(_lock_note)


func _build_choice(rows: VBoxContainer, key: String, label: String, specs: Array[Array]) -> void:
	var row: HBoxContainer = EnclosurePanel.add_row(rows, tr(label))
	_bind_loc(row.get_child(0) as Label, label)
	row.add_theme_constant_override("separation", 4)
	for spec: Array in specs:
		var button: Button = StudioShapePanel._make_button(spec[1], tr(spec[2]), tr(spec[3]))
		_bind_loc(button, spec[2])
		_bind_loc(button, spec[3], "tooltip_text")
		button.toggle_mode = true
		button.custom_minimum_size.x = 98.0
		button.pressed.connect(func() -> void:
			_editor.set_value(_shape_id, key, spec[0])
			refresh()
		)
		row.add_child(button)
		_choices[key][spec[0]] = button


func _build_vector(rows: VBoxContainer, spec: Array) -> void:
	var title: Label = EnclosurePanel.make_label(tr(spec[2]), ThemeBuilder.TEXT_MUTED)
	title.tooltip_text = tr(spec[3])
	_bind_loc(title, spec[2])
	_bind_loc(title, spec[3], "tooltip_text")
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	rows.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	rows.add_child(row)
	var spins: Array[SpinBox] = []
	for axis: int in 3:
		row.add_child(EnclosurePanel.make_label(AXIS_NAMES[axis], AXIS_COLORS[axis]))
		var spin: SpinBox = _make_spinbox("%s%sSpinBox" % [spec[1], AXIS_NAMES[axis]], tr(spec[3]), spec[4], spec[5], FIELD_STEP, spec[6], "")
		_bind_loc(spin, spec[3], "tooltip_text")
		spin.custom_minimum_size.x = 0.0
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin.value_changed.connect(_on_axis_changed.bind(spec[0], axis))
		row.add_child(spin)
		spins.append(spin)
	_vector_spins[spec[0]] = spins


func _build_extra(rows: VBoxContainer, spec: Array) -> void:
	var spin: SpinBox = _make_spinbox(spec[1], tr(spec[3]), spec[5], spec[6], spec[7], spec[8], spec[9])
	_bind_loc(spin, spec[3], "tooltip_text")
	spin.value_changed.connect(_on_extra_changed.bind(spec[0]))
	var row: HBoxContainer = EnclosurePanel.add_row(rows, tr(spec[2]))
	_bind_loc(row.get_child(0) as Label, spec[2])
	row.add_child(spin)
	_extra_spins[spec[0]] = spin


## While it has the focus, EnclosureStudioStage.is_text_input_focused() is true, so digits and letters are no shortcuts.
func _make_spinbox(
	node_name: String, tooltip: String, lowest: float, highest: float, step: float, arrow_step: float, unit: String
) -> SpinBox:
	var spin: SpinBox = EnclosurePanel.make_mm_spinbox(node_name, tooltip, lowest, highest, arrow_step)
	spin.step = step
	spin.suffix = unit
	var field: LineEdit = spin.get_line_edit()
	field.add_theme_constant_override("minimum_character_width", 3)
	for state: String in ["normal", "focus", "read_only"]:
		var box: StyleBoxFlat = field.get_theme_stylebox(state).duplicate()
		box.content_margin_left = 3.0
		box.content_margin_right = 3.0
		field.add_theme_stylebox_override(state, box)
	field.focus_exited.connect(func() -> void:
		# By itself the field stores its text only later, when another shape may be selected
		spin.apply()
		edit_finished.emit()
	)
	field.text_submitted.connect(func(_text: String) -> void: edit_finished.emit())
	return spin


func _build_actions(rows: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	for side: String in ["h_separation", "v_separation"]:
		grid.add_theme_constant_override(side, 4)
	rows.add_child(grid)
	var actions: Dictionary = {
		"Duplicate": [
			"Duplicate (Ctrl+D)", "Add a copy 5 mm beside it", func() -> void: _editor.duplicate_shape(_shape_id),
		],
		"Delete": ["Delete (Del)", "Delete the shape", func() -> void: _editor.delete_shape(_shape_id)],
		"MirrorX": [
			"Mirror X", "Move the shape to the other side, left to right. For a symmetric pair press Ctrl+D first",
			func() -> void: _editor.mirror_shape(_shape_id, "x"),
		],
		"MirrorZ": [
			"Mirror Z", "Move the shape to the other side, front to back. For a symmetric pair press Ctrl+D first",
			func() -> void: _editor.mirror_shape(_shape_id, "z"),
		],
	}
	for action: String in actions:
		var button: Button = StudioShapePanel._make_button(action + "ShapeButton", tr(actions[action][0]), tr(actions[action][1]))
		_bind_loc(button, actions[action][0])
		_bind_loc(button, actions[action][1], "tooltip_text")
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(actions[action][2])
		grid.add_child(button)
		_action_buttons[action] = button


func _build_swatches(rows: VBoxContainer) -> void:
	var row: HBoxContainer = EnclosurePanel.add_row(rows, tr("Filament"))
	_bind_loc(row.get_child(0) as Label, "Filament")
	row.add_theme_constant_override("separation", 6)
	for preset: String in EnclosurePreview.COLOR_PRESETS:
		var button := Button.new()
		button.name = preset.to_pascal_case() + "Swatch"
		button.tooltip_text = tr(EnclosurePreview.COLOR_PRESETS[preset][0])
		_bind_loc(button, EnclosurePreview.COLOR_PRESETS[preset][0], "tooltip_text")
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(38.0, 24.0)
		var color: Color = EnclosurePreview.COLOR_PRESETS[preset][1]
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var is_marked: bool = state != "normal"
			button.add_theme_stylebox_override(state, ThemeBuilder._make_box(
				color, ThemeBuilder.ACCENT if is_marked else ThemeBuilder.BORDER, 2 if state.contains("pressed") else 1, 0, 0
			))
		button.pressed.connect(func() -> void:
			_editor.set_color_preset(preset)
			refresh()
		)
		row.add_child(button)
		_swatches[preset] = button


static func _make_note(note_name: String, text: String) -> Label:
	var note: Label = EnclosurePanel.make_label(text, ThemeBuilder.TEXT_MUTED)
	note.name = note_name
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = PANEL_WIDTH_PX - ThemeBuilder.PANEL_PAD_X_PX * 2.0 - 14.0
	return note
