class_name EnclosureCutoutSection
extends VBoxContainer
## The "Cutouts" part of the enclosure panel: buttons that start Stamp Mode with a shape and its size, and the list of all
## openings. Those of parts can be left out with a switch, those of the user are deleted.
##
## It only shows what it is told and reports clicks. EnclosurePanel changes the settings, and WorkbenchInteraction stamps.

## Start stamping, or go on with another shape. `template` is that of EnclosureCutouts.make_template().
signal stamp_requested(template: Dictionary)
signal stamp_canceled
signal cutout_toggled(key: String, is_hidden: bool)
signal delete_requested(cutout_id: String)
signal edit_finished

const LIST_MAX_HEIGHT_PX: float = 132.0
const SIZE_FIELD_WIDTH_PX: float = 92.0
const ARROW_STEP_MM: float = 0.5
## Shape -> [node name, icon, label, tooltip, size at the start]. A circle only uses the first length.
const SHAPES: Dictionary = {
	EnclosureCutouts.CIRCLE: [
		"StampCircleButton", IconFactory.CUTOUT_CIRCLE, "Circle", "Click round holes into the enclosure", Vector2(6.0, 6.0),
	],
	EnclosureCutouts.RECT: [
		"StampRectButton", IconFactory.CUTOUT_RECT, "Rect", "Click rectangular holes into the enclosure", Vector2(12.0, 6.0),
	],
	EnclosureCutouts.VENT_GRID: [
		"StampVentButton", IconFactory.CUTOUT_VENT, "Vent", "Click groups of vent slots into the enclosure", Vector2(22.0, 12.0),
	],
}
const FACE_NAMES: Dictionary = {
	"top": "Lid", "front": "Front", "back": "Back", "left": "Left", "right": "Right", "bottom": "Floor",
}

var _shape: String = EnclosureCutouts.CIRCLE
var _sizes_mm: Dictionary = {}
var _is_updating: bool = false
var _stamp_buttons: Dictionary = {}
var _size_label: Label
## Diameter or width, and height.
var _size_spins: Array[SpinBox] = []
var _cross: Label
var _stamp_hint: Control
var _list_button: Button
var _list_scroll: ScrollContainer
var _list: VBoxContainer
## What the rows were built from.
var _shown: Array = []
## Key -> its switch, and ID of a cutout -> its delete button.
var _checks: Dictionary = {}
var _delete_buttons: Dictionary = {}


func _init() -> void:
	name = "EnclosureCutoutSection"
	add_theme_constant_override("separation", EnclosurePanel.ROW_SPACING_PX)
	for shape: String in SHAPES:
		_sizes_mm[shape] = SHAPES[shape][4]


func _ready() -> void:
	_build_stamp_bar()
	_build_list()
	_show_shape()
	show_cutouts([], [])


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _list_button != null:
		retranslate()


func retranslate() -> void:
	for shape: String in _stamp_buttons:
		var spec: Array = SHAPES[shape]
		var btn := _stamp_buttons[shape] as Button
		btn.text = tr(spec[2])
		btn.tooltip_text = tr(spec[3])
	if _size_spins.size() >= 2:
		_size_spins[0].tooltip_text = tr("Diameter or width of the next cutout")
		_size_spins[1].tooltip_text = tr("Height of the next cutout")
	if _stamp_hint != null:
		(_stamp_hint.get_child(0) as Label).text = tr("Click on the enclosure to cut")
		(_stamp_hint.get_node("CancelStampButton") as Button).text = tr("Cancel (Esc)")
	if _list_button != null:
		_list_button.tooltip_text = tr("Show or hide the list of all openings")
	_show_shape()
	_rebuild_rows()


func get_stamp_button(shape: String) -> Button:
	return _stamp_buttons[shape]


## The fields for the diameter or the width, and for the height.
func get_size_spinboxes() -> Array[SpinBox]:
	return _size_spins


func get_cancel_button() -> Button:
	return _stamp_hint.get_node("CancelStampButton")


func get_list_button() -> Button:
	return _list_button


func is_list_open() -> bool:
	return _list_scroll.visible


## The switch of an opening of a part, or null.
func get_cutout_check(key: String) -> CheckButton:
	return _checks.get(key)


func get_delete_button(cutout_id: String) -> Button:
	return _delete_buttons.get(cutout_id)


## One text per row, without the shortening that a narrow panel needs.
func get_row_texts() -> PackedStringArray:
	var texts: PackedStringArray = []
	for row: Node in _list.get_children():
		if row is HBoxContainer:
			texts.append("%s %s" % [(row.get_child(0) as Label).text, (row.get_child(1) as Label).text])
	return texts


func get_template() -> Dictionary:
	return EnclosureCutouts.make_template(_shape, _sizes_mm[_shape])


## Whether clicks on the enclosure add openings now.
func set_stamping(is_active: bool) -> void:
	for shape: String in _stamp_buttons:
		(_stamp_buttons[shape] as Button).set_pressed_no_signal(is_active and shape == _shape)
	_stamp_hint.visible = is_active


func is_stamping() -> bool:
	return _stamp_hint.visible


## `auto_cutouts` is that of the EnclosureLayout, `manual_cutouts` that of the EnclosureParams.
func show_cutouts(auto_cutouts: Array[Dictionary], manual_cutouts: Array[Dictionary]) -> void:
	var rows: Array = []
	# Openings that look into the box cannot be cut, so there is nothing to switch
	var openings: Array = auto_cutouts.filter(func(entry: Dictionary) -> bool: return entry.has("shape"))
	for cutout: Dictionary in manual_cutouts:
		var size_mm: Vector2 = EnclosureCutouts.get_size_mm(cutout)
		rows.append([
			EnclosureLayout.MANUAL_KEY + String(cutout["id"]), tr(SHAPES[cutout["shape"]][2]),
			_describe(cutout["face"], cutout["shape"], size_mm), cutout["id"],
		])
	for entry: Dictionary in openings:
		rows.append([entry["key"], entry["name"], _describe(entry["face"], entry["shape"], entry["size_mm"])])
	if rows != _shown or _list.get_child_count() == 0:
		_shown = rows
		_rebuild_rows()
	for entry: Dictionary in openings:
		(_checks[entry["key"]] as CheckButton).set_pressed_no_signal(not entry["is_hidden"])


func _describe(face: String, shape: String, size_mm: Vector2) -> String:
	var size: String = "⌀%.1f" % size_mm.x if shape == EnclosureCutouts.CIRCLE else "%.1f×%.1f" % [size_mm.x, size_mm.y]
	return "%s %s" % [tr(FACE_NAMES[face]), size]


func _rebuild_rows() -> void:
	for row: Node in _list.get_children():
		_list.remove_child(row)
		row.queue_free()
	_checks.clear()
	_delete_buttons.clear()
	for row: Array in _shown:
		_add_cutout_row(row)
	if _shown.is_empty():
		_list.add_child(EnclosurePanel.make_label(tr("No cutouts yet"), ThemeBuilder.TEXT_MUTED))
	_list_button.text = _get_list_title()
	_fit_list()


func _add_cutout_row(spec: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.custom_minimum_size.y = 24.0
	_list.add_child(row)
	var title: Label = EnclosurePanel.make_label(spec[1], ThemeBuilder.TEXT_PRIMARY)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.tooltip_text = "%s (%s)" % [spec[1], spec[0]]
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(title)
	var details: Label = EnclosurePanel.make_label(spec[2], ThemeBuilder.TEXT_MUTED, ThemeBuilder.PANEL_META_FONT_SIZE)
	details.add_theme_font_override("font", ThemeBuilder.build_monospace_font())
	row.add_child(details)
	if spec.size() == 3:
		var check: CheckButton = EnclosurePanel.make_check("CutoutCheck", tr("Cut this opening"))
		check.toggled.connect(func(is_on: bool) -> void: cutout_toggled.emit(spec[0], not is_on))
		row.add_child(check)
		_checks[spec[0]] = check
		return
	var remove := Button.new()
	remove.name = "DeleteCutoutButton"
	remove.icon = IconFactory.make_icon(IconFactory.CLOSE, 10)
	remove.tooltip_text = tr("Delete this cutout")
	remove.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_compact_button(remove, 7, 4, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	remove.pressed.connect(func() -> void: delete_requested.emit(spec[3]))
	row.add_child(remove)
	_delete_buttons[spec[3]] = remove


func _get_list_title() -> String:
	return "%s %s (%d)" % ["▾" if is_list_open() else "▸", tr("All Cutouts"), _shown.size()]


func _on_list_button_pressed() -> void:
	_list_scroll.visible = not _list_scroll.visible
	_list_button.text = _get_list_title()


## As high as its rows, up to a limit.
func _fit_list() -> void:
	_list_scroll.custom_minimum_size.y = minf(_list.get_combined_minimum_size().y, LIST_MAX_HEIGHT_PX)


# ---------------------------------------------------------------------------
# Stamp bar
# ---------------------------------------------------------------------------
func _on_shape_pressed(shape: String) -> void:
	if not (_stamp_buttons[shape] as Button).button_pressed:
		stamp_canceled.emit()
		return
	_shape = shape
	_show_shape()
	# Another shape was on until now
	set_stamping(is_stamping())
	stamp_requested.emit(get_template())


func _on_size_changed(_value: float) -> void:
	if _is_updating:
		return
	_sizes_mm[_shape] = Vector2(_size_spins[0].value, _size_spins[1].value)
	if is_stamping():
		stamp_requested.emit(get_template())


func _show_shape() -> void:
	var is_circle: bool = _shape == EnclosureCutouts.CIRCLE
	_size_label.text = tr("Diameter") if is_circle else tr("W × H")
	_cross.visible = not is_circle
	_size_spins[1].visible = not is_circle
	_is_updating = true
	_size_spins[0].value = _sizes_mm[_shape].x
	_size_spins[1].value = _sizes_mm[_shape].y
	_is_updating = false


func _build_stamp_bar() -> void:
	var bar := HBoxContainer.new()
	bar.name = "StampBar"
	bar.add_theme_constant_override("separation", 6)
	add_child(bar)
	for shape: String in SHAPES:
		var spec: Array = SHAPES[shape]
		var button := Button.new()
		button.name = spec[0]
		button.icon = IconFactory.make_icon(spec[1], 14)
		button.text = tr(spec[2])
		button.tooltip_text = tr(spec[3])
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ThemeBuilder.apply_compact_button(button, 6, 4, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
		button.pressed.connect(_on_shape_pressed.bind(shape))
		bar.add_child(button)
		_stamp_buttons[shape] = button

	var sizes: HBoxContainer = EnclosurePanel.add_row(self, "")
	sizes.add_theme_constant_override("separation", 4)
	_size_label = sizes.get_child(0)
	for spec: Array in [["StampWidthSpinBox", "Diameter or width of the next cutout"], ["StampHeightSpinBox", "Height of the next cutout"]]:
		if not _size_spins.is_empty():
			_cross = EnclosurePanel.make_label("×", ThemeBuilder.TEXT_MUTED)
			sizes.add_child(_cross)
		var spin: SpinBox = EnclosurePanel.make_mm_spinbox(
			spec[0], tr(spec[1]), EnclosureCutouts.MIN_SIZE_MM, EnclosureCutouts.MAX_SIZE_MM, ARROW_STEP_MM
		)
		spin.custom_minimum_size.x = SIZE_FIELD_WIDTH_PX
		spin.value_changed.connect(_on_size_changed)
		spin.get_line_edit().focus_exited.connect(func() -> void: edit_finished.emit())
		sizes.add_child(spin)
		_size_spins.append(spin)

	_stamp_hint = HBoxContainer.new()
	_stamp_hint.name = "StampHint"
	_stamp_hint.visible = false
	add_child(_stamp_hint)
	var hint: Label = EnclosurePanel.make_label(tr("Click on the enclosure to cut"), ThemeBuilder.ACCENT_TEXT)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stamp_hint.add_child(hint)
	var cancel := Button.new()
	cancel.name = "CancelStampButton"
	cancel.text = tr("Cancel (Esc)")
	cancel.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_compact_button(cancel, 8, 3, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	cancel.pressed.connect(func() -> void: stamp_canceled.emit())
	_stamp_hint.add_child(cancel)


func _build_list() -> void:
	_list_button = Button.new()
	_list_button.name = "CutoutListButton"
	_list_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_list_button.tooltip_text = tr("Show or hide the list of all openings")
	_list_button.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_flat_button(_list_button, 0, 2, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	_list_button.pressed.connect(_on_list_button_pressed)
	add_child(_list_button)
	_list_scroll = ScrollContainer.new()
	_list_scroll.name = "CutoutListScroll"
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_list_scroll)
	_list = VBoxContainer.new()
	_list.name = "CutoutList"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	_list.minimum_size_changed.connect(_fit_list)
	_list_scroll.add_child(_list)
