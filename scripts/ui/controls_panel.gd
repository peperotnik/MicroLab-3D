class_name ControlsPanel
extends Control
## Controls Reference: every mouse and keyboard control of the workshop in two columns.
## Opened with F1, the ? button or the pause overlay. UI measurements are in px (screen space).

signal closed

const BACKDROP_COLOR := Color(ThemeBuilder.TEXT_PRIMARY, 0.45)
## Space kept free above and below the window; more rows than fit are scrolled.
const SCREEN_MARGIN_PX: float = 40.0
const COLUMN_GAP_PX: int = 36
const SECTION_GAP_PX: int = 14
const ROW_GAP_PX: int = 4
const KEYS_WIDTH_PX: float = 216.0
const ACTION_WIDTH_PX: float = 250.0
const FONT_SIZE: int = 13
const KEY_FONT_SIZE: int = 12

## Only mouse / pointer keycap labels are translated; physical keyboard keys (W, A, S, D, Delete, Ctrl+S, ...)
## stay literal so keys like "S" or "Delete" are never replaced by unrelated UI labels.
const TRANSLATABLE_KEY_BADGES: PackedStringArray = [
	"LMB", "RMB", "LMB Click", "LMB Drag", "RMB Drag", "MMB Drag",
	"Shift+Drag", "Shift+RMB", "Shift+Scroll", "Ctrl+LMB Drag", "Hold LMB",
	"Scroll", "Mouse",
]

## Section -> rows of [keys, action]. " / " separates keys that are drawn as badges of their own.
## List a control here only if the workshop really handles it.
const LEFT_COLUMN: Dictionary = {
	"Camera": [
		["LMB Drag / RMB Drag", "Orbit (on empty space)"],
		["MMB Drag / Shift+Drag", "Pan"],
		["Scroll", "Zoom"],
		["Tab", "Orbit ⇄ First-Person"],
		["Mouse", "Look around (First-Person)"],
		["W / A / S / D", "Move (First-Person)"],
		["Q / E", "Down / Up (First-Person)"],
		["Shift", "Sprint (First-Person)"],
	],
	"Tools & Editing": [
		["1", "Select tool"],
		["2", "Wire tool"],
		["3", "Solder tool"],
		["C", "Toggle Select ⇄ Wire"],
		["X", "Toggle grid snap"],
		["G / LMB Drag", "Move part"],
		["R", "Rotate 90° (bench or panel-mount)"],
		["LMB Drag", "Enclosure handle: move wall or lid"],
		["LMB / RMB", "Stamp Mode: cut an opening / exit"],
		["Ctrl+D", "Duplicate"],
		["Delete", "Remove part or wire"],
		["Ctrl+Z", "Undo"],
		["Ctrl+Y / Ctrl+Shift+Z", "Redo"],
	],
}
const RIGHT_COLUMN: Dictionary = {
	"Perfboard & Soldering": [
		["F", "Flip board"],
		["LMB Click", "Solder pad"],
		["LMB Drag", "Bridge / straight bus"],
		["RMB", "Desolder pad or bridge"],
		["Shift+RMB", "Desolder whole bus"],
	],
	"Simulation & Instruments": [
		["P", "Start / stop simulation"],
		["M", "Multimeter (V / Ω / CONT)"],
		["O", "Oscilloscope"],
		["LMB / RMB", "Probes: clip to pin / clear or stop"],
		["K", "Code editor & Serial Monitor"],
		["LMB", "Button, switch, PSU OUT, select part"],
		["LMB / Hold LMB", "RESET / BOOT button on a board"],
		["LMB", "BOOT0 / BOOT1 jumper (also while editing)"],
		["LMB / RMB", "Potentiometer +10% / −10%"],
		["Shift+Scroll", "Potentiometer ±5%"],
	],
	"Enclosure Studio": [
		["G / R / S", "Move / rotate / scale (Solid & Hole)"],
		["LMB", "Select shape; again: the one behind"],
		["LMB Drag", "Drag handle (Shift: small steps)"],
		["Ctrl+LMB Drag", "Stretch / scale both · .stl in bar"],
	],
	"General": [
		["Ctrl+S / Ctrl+Shift+S", "Save / Save As (autosave on)"],
		["F1", "Controls reference"],
		["Esc", "Cancel / pause menu & Settings"],
	],
}

var _scroll: ScrollContainer
var _content: MarginContainer
var _columns: HBoxContainer
var _title_label: Label
var _frame: VBoxContainer
var _close_button: Button


func _ready() -> void:
	name = "ControlsPanel"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	SoundEffects.connect_buttons(self)
	resized.connect(_fit_to_screen)
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _columns != null:
		retranslate()


func retranslate() -> void:
	if _title_label != null:
		_title_label.text = tr("Controls & Shortcuts")
	if _close_button != null:
		_close_button.text = tr("Close")
	if _columns != null:
		_rebuild_columns()
		if visible:
			_fit_to_screen()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("menu_back"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	visible = true
	_scroll.scroll_vertical = 0
	_fit_to_screen()
	if is_inside_tree():
		_close_button.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


## A ScrollContainer has no height of its own: it gets that of its rows, or what the screen leaves.
func _fit_to_screen() -> void:
	var wanted: float = _content.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = 0.0
	var other_rows: float = _frame.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = maxf(minf(wanted, size.y - 2.0 * SCREEN_MARGIN_PX - other_rows), 0.0)


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = BACKDROP_COLOR
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.name = "Center"
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	# Opaque, so that the pause overlay does not shine through
	var frame_box: StyleBoxFlat = ThemeBuilder.make_panel_frame()
	frame_box.bg_color.a = 1.0
	panel.add_theme_stylebox_override("panel", frame_box)
	center.add_child(panel)

	_frame = VBoxContainer.new()
	_frame.name = "Frame"
	_frame.add_theme_constant_override("separation", 0)
	panel.add_child(_frame)
	var header: HBoxContainer = ThemeBuilder.add_panel_header(_frame, "ControlsHeader", "ControlsTitle", tr("Controls & Shortcuts"))
	_title_label = header.get_node("ControlsTitle") as Label

	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_frame.add_child(_scroll)

	_content = _make_margin(24, 20)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_content)
	_columns = HBoxContainer.new()
	_columns.name = "Columns"
	_columns.add_theme_constant_override("separation", COLUMN_GAP_PX)
	_content.add_child(_columns)
	_rebuild_columns()

	_frame.add_child(ThemeBuilder.make_hairline())
	var footer: MarginContainer = _make_margin(24, 10)
	footer.name = "Footer"
	_frame.add_child(footer)
	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = tr("Close")
	_close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	ThemeBuilder.apply_compact_button(_close_button, 18, 6, 14)
	_close_button.pressed.connect(close)
	footer.add_child(_close_button)


func _rebuild_columns() -> void:
	for child: Node in _columns.get_children():
		_columns.remove_child(child)
		child.queue_free()
	var mono: Font = ThemeBuilder.build_monospace_font()
	_columns.add_child(_build_column("LeftColumn", LEFT_COLUMN, mono))
	_columns.add_child(ThemeBuilder.make_hairline(true))
	_columns.add_child(_build_column("RightColumn", RIGHT_COLUMN, mono))


static func _make_margin(x_px: int, y_px: int) -> MarginContainer:
	var margin := MarginContainer.new()
	for side: String in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, x_px)
	for side: String in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, y_px)
	return margin


static func _build_column(column_name: String, sections: Dictionary, mono: Font) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = column_name
	column.add_theme_constant_override("separation", SECTION_GAP_PX)
	for section_title: String in sections:
		var section := VBoxContainer.new()
		section.name = section_title.validate_node_name()
		section.add_theme_constant_override("separation", ROW_GAP_PX)
		column.add_child(section)
		var heading := Label.new()
		heading.text = Loc.t(section_title)
		ThemeBuilder.apply_title_font(heading)
		section.add_child(heading)
		section.add_child(ThemeBuilder.make_hairline())
		for row: Array in sections[section_title]:
			section.add_child(_build_row(row[0], row[1], mono))
	return column


static func _build_row(keys: String, action: String, mono: Font) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var badges := HBoxContainer.new()
	badges.custom_minimum_size = Vector2(KEYS_WIDTH_PX, 0.0)
	badges.add_theme_constant_override("separation", 5)
	row.add_child(badges)
	for key: String in keys.split(" / "):
		badges.add_child(_build_key_badge(key, mono))

	var label := Label.new()
	label.text = Loc.t(action)
	label.custom_minimum_size = Vector2(ACTION_WIDTH_PX, 0.0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_FILL
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	row.add_child(label)
	return row


static func _build_key_badge(key: String, mono: Font) -> Label:
	var badge := Label.new()
	badge.name = "KeyBadge"
	badge.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	badge.text = Loc.t(key) if TRANSLATABLE_KEY_BADGES.has(key) else key
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.custom_minimum_size = Vector2(26.0, 0.0)
	badge.add_theme_stylebox_override(
		"normal", ThemeBuilder.make_keycap_box(ThemeBuilder.SURFACE, ThemeBuilder.BORDER, 7, 1, false, 5, 2)
	)
	badge.add_theme_font_override("font", mono)
	badge.add_theme_font_size_override("font_size", KEY_FONT_SIZE)
	badge.add_theme_color_override("font_color", ThemeBuilder.TEXT_PRIMARY)
	return badge
