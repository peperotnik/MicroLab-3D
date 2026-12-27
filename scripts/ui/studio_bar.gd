class_name StudioBar
extends PanelContainer
## Strip below the top bar while the Enclosure Studio is open: the way back to the bench, the handles, Undo, what is shown, the size
## and state of the solids, and the .stl files. It only shows what it is told and reports clicks.

signal back_requested
signal mode_requested(mode: StudioGizmo.Mode)
signal display_mode_requested(mode: String)
signal circuit_toggled(is_on: bool)
signal undo_requested
signal redo_requested
signal export_requested(target: StlExporter.Target)

const MARGIN_PX: float = 16.0
const HEIGHT_PX: float = 38.0
const STATUS_WIDTH_PX: float = 104.0
const STATUS_TINT_ALPHA: float = 0.16
const SIZE_WIDTH_PX: float = 172.0
const PAD_X_PX: int = 8
## [mode, node name, label, tooltip]
const MODES: Array[Array] = [
	[StudioGizmo.Mode.MOVE, "StudioMoveButton", "Move", "Drag an arrow to move the shape by 1 mm steps, with Shift by 0.25 mm. Hold Ctrl to stretch it instead (G)"],
	[StudioGizmo.Mode.ROTATE, "StudioRotateButton", "Rotate", "Drag a ring to turn the shape by 15° steps, with Shift by 1° (R)"],
	[StudioGizmo.Mode.SCALE, "StudioScaleButton", "Scale", "Drag a cube to move one side by 1 mm steps, with Shift by 0.25 mm. Hold Ctrl to move both sides (S)"],
]
const DISPLAY_MODES: Array[Array] = [
	[EnclosureStudioController.MODE_BOTH, "StudioShowBothButton", "Both", "Show base and lid as printed"],
	[EnclosureStudioController.MODE_BASE_ONLY, "StudioShowBaseButton", "Base Only", "Show only the base"],
	[EnclosureStudioController.MODE_LID_ONLY, "StudioShowLidButton", "Lid Only", "Show only the lid"],
	[EnclosureStudioController.MODE_EXPLODED_LID, "StudioShowExplodedButton", "Exploded Lid", "Lift the lid off the base"],
	[EnclosureStudioController.MODE_TRANSLUCENT, "StudioShowTranslucentButton", "Translucent", "See through base and lid"],
]
## [target, node name, label, tooltip]
const EXPORTS: Array[Array] = [
	[StlExporter.Target.BASE, "StudioExportBaseButton", "Export Base .stl", "Export the base for a 3D printer"],
	[StlExporter.Target.LID, "StudioExportLidButton", "Export Lid .stl", "Export the lid, turned over so that it lies flat"],
	[StlExporter.Target.PLATE, "StudioExportPlateButton", "Print Plate .stl", "Export base and lid side by side in one file, ready to print"],
]

var _mode_buttons: Dictionary = {}
var _display_buttons: Dictionary = {}
var _export_buttons: Dictionary = {}
var _back_button: Button
var _undo_button: Button
var _redo_button: Button
var _circuit_button: Button
var _size_label: Label
## A matte pill, tinted in the color of the state.
var _status: PanelContainer
var _status_badge: StateBadge
var _status_label: Label
var _last_undo_label: String = ""
var _last_redo_label: String = ""


func _init() -> void:
	name = "StudioBar"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_left = MARGIN_PX
	offset_right = -MARGIN_PX
	offset_top = HudLayout.PANEL_TOP_PX
	custom_minimum_size.y = HEIGHT_PX
	add_theme_stylebox_override("panel", ThemeBuilder.make_card_box(8, 4))
	var row := HBoxContainer.new()
	row.name = "StudioBarRow"
	row.add_theme_constant_override("separation", 4)
	add_child(row)
	_back_button = _add_button(row, "StudioBackButton", tr("Back to Workbench"), tr("Close the Studio. The bench is as you left it"))
	_back_button.pressed.connect(func() -> void: back_requested.emit())
	_add_divider(row)
	for spec: Array in MODES:
		var button: Button = _add_toggle(row, spec)
		button.pressed.connect(func() -> void: mode_requested.emit(spec[0]))
		_mode_buttons[spec[0]] = button
	_add_divider(row)
	_undo_button = _add_button(row, "StudioUndoButton", "", "")
	_undo_button.icon = IconFactory.make_icon(IconFactory.UNDO, 16)
	_undo_button.pressed.connect(func() -> void: undo_requested.emit())
	_redo_button = _add_button(row, "StudioRedoButton", "", "")
	_redo_button.icon = IconFactory.make_icon(IconFactory.REDO, 16)
	_redo_button.pressed.connect(func() -> void: redo_requested.emit())
	_add_divider(row)
	for spec: Array in DISPLAY_MODES:
		var button: Button = _add_toggle(row, spec)
		button.pressed.connect(func() -> void: display_mode_requested.emit(spec[0]))
		_display_buttons[spec[0]] = button
	_circuit_button = _add_toggle(row, ["", "StudioCircuitButton", "Circuit", "Show your circuit inside of the box, see-through"])
	_circuit_button.toggled.connect(func(is_on: bool) -> void: circuit_toggled.emit(is_on))
	_add_divider(row)

	_size_label = _make_label("StudioSizeLabel", tr("Outer size: width × height × depth with the lid on"))
	_size_label.add_theme_font_override("font", ThemeBuilder.build_monospace_font())
	_size_label.custom_minimum_size.x = SIZE_WIDTH_PX
	row.add_child(_size_label)
	_status = PanelContainer.new()
	_status.name = "StudioStatus"
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status.mouse_filter = Control.MOUSE_FILTER_STOP
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_status)
	var status_row := HBoxContainer.new()
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_theme_constant_override("separation", 6)
	_status.add_child(status_row)
	_status_badge = StateBadge.new(IconFactory.SHIELD_CHECK)
	_status_badge.name = "StudioStatusBadge"
	status_row.add_child(_status_badge)
	_status_label = _make_label("StudioStatusLabel", "")
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.custom_minimum_size.x = STATUS_WIDTH_PX
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(_status_label)
	_add_divider(row)
	for spec: Array in EXPORTS:
		var button: Button = _add_button(row, spec[1], tr(spec[2]), tr(spec[3]))
		button.pressed.connect(func() -> void: export_requested.emit(spec[0]))
		_export_buttons[spec[0]] = button
	set_history_state("", "")
	_set_status("", IconFactory.RING, ThemeBuilder.TEXT_MUTED, "")


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _back_button != null:
		retranslate()


func retranslate() -> void:
	if _back_button != null:
		_back_button.text = tr("Back to Workbench")
		_back_button.tooltip_text = tr("Close the Studio. The bench is as you left it")
	for spec: Array in MODES:
		var btn := _mode_buttons.get(spec[0]) as Button
		if btn != null:
			btn.text = tr(spec[2])
			btn.tooltip_text = tr(spec[3])
	for spec: Array in DISPLAY_MODES:
		var btn := _display_buttons.get(spec[0]) as Button
		if btn != null:
			btn.text = tr(spec[2])
			btn.tooltip_text = tr(spec[3])
	if _circuit_button != null:
		_circuit_button.text = tr("Circuit")
		_circuit_button.tooltip_text = tr("Show your circuit inside of the box, see-through")
	if _size_label != null:
		_size_label.tooltip_text = tr("Outer size: width × height × depth with the lid on")
	for spec: Array in EXPORTS:
		var btn := _export_buttons.get(spec[0]) as Button
		if btn != null:
			btn.text = tr(spec[2])
			btn.tooltip_text = tr(spec[3])
	set_history_state(_last_undo_label, _last_redo_label)


func get_back_button() -> Button:
	return _back_button


func get_mode_button(mode: StudioGizmo.Mode) -> Button:
	return _mode_buttons[mode]


func get_display_button(mode: String) -> Button:
	return _display_buttons[mode]


func get_circuit_button() -> Button:
	return _circuit_button


func get_undo_button() -> Button:
	return _undo_button


func get_redo_button() -> Button:
	return _redo_button


func get_export_button(target: StlExporter.Target) -> Button:
	return _export_buttons[target]


func get_size_text() -> String:
	return _size_label.text


func get_status_text() -> String:
	return _status_label.text


func get_status_badge() -> StateBadge:
	return _status_badge


func get_status_pill() -> PanelContainer:
	return _status


func set_mode(mode: StudioGizmo.Mode) -> void:
	_press_one(_mode_buttons, mode)


func set_display_mode(mode: String) -> void:
	_press_one(_display_buttons, mode)


func set_circuit_shown(is_shown: bool) -> void:
	_circuit_button.set_pressed_no_signal(is_shown)


## Names of the next steps, "" when there is none that belongs to the enclosure.
func set_history_state(undo_label: String, redo_label: String) -> void:
	_last_undo_label = undo_label
	_last_redo_label = redo_label
	_undo_button.disabled = undo_label.is_empty()
	_redo_button.disabled = redo_label.is_empty()
	_undo_button.tooltip_text = (
		tr("Nothing to undo in the Studio (Ctrl+Z)") if undo_label.is_empty() else tr("Undo: %s (Ctrl+Z)") % tr(undo_label)
	)
	_redo_button.tooltip_text = (
		tr("Nothing to redo in the Studio (Ctrl+Y)") if redo_label.is_empty() else tr("Redo: %s (Ctrl+Y / Ctrl+Shift+Z)") % tr(redo_label)
	)


func show_size(size_mm: Vector3) -> void:
	_size_label.text = EnclosurePanel.format_size_mm(size_mm) if size_mm != Vector3.ZERO else "–"


## State of the solids. null while they are out of date.
func show_solid(solid: CsgEnclosureBuilder) -> void:
	if solid == null:
		_set_status(tr("Updating…"), IconFactory.RING, ThemeBuilder.TEXT_MUTED, tr("The solids are calculated when you let go"))
		return
	var is_base_ok: bool = solid.is_printable(StudioShape.BASE)
	var is_lid_ok: bool = solid.is_printable(StudioShape.LID)
	(_export_buttons[StlExporter.Target.BASE] as Button).disabled = not is_base_ok
	(_export_buttons[StlExporter.Target.LID] as Button).disabled = not is_lid_ok
	(_export_buttons[StlExporter.Target.PLATE] as Button).disabled = not (is_base_ok and is_lid_ok)
	if solid.warnings.is_empty():
		var count: int = 0
		for layer: String in StudioShape.LAYERS:
			count += int(solid.reports[layer]["triangles"])
		_set_status(tr("Watertight"), IconFactory.SHIELD_CHECK, ThemeBuilder.SUCCESS, tr("Base and lid are closed solids with %d triangles together") % count)
		return
	var texts: PackedStringArray = []
	for warning: Dictionary in solid.warnings:
		texts.append(warning["message"])
	var is_broken: bool = solid.has_warning(CsgEnclosureBuilder.LAYER_NOT_CLOSED) or solid.has_warning(CsgEnclosureBuilder.LAYER_CUT_AWAY)
	_set_status(texts[0], IconFactory.ALERT, ThemeBuilder.DANGER_TEXT if is_broken else ThemeBuilder.ACCENT_TEXT, "\n".join(texts))


func _set_status(text: String, icon_id: String, color: Color, tooltip: String) -> void:
	_status_label.text = text
	var shown: Color = StudioTheme.to_dark(color)
	_status_badge.show_state(icon_id, shown)
	_status.add_theme_stylebox_override("panel", ThemeBuilder._make_box(Color(shown, STATUS_TINT_ALPHA), shown, 0, 8, 2, 9))
	_status.tooltip_text = tooltip


static func _press_one(buttons: Dictionary, pressed_key: Variant) -> void:
	# Without a signal, a group would not let go of the other ones
	for key: Variant in buttons:
		(buttons[key] as Button).set_pressed_no_signal(key == pressed_key)


static func _make_label(label_name: String, tooltip: String) -> Label:
	var label := Label.new()
	label.name = label_name
	label.tooltip_text = tooltip
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	return label


static func _add_divider(row: HBoxContainer) -> void:
	row.add_child(ThemeBuilder.make_hairline(true))


func _add_toggle(row: HBoxContainer, spec: Array) -> Button:
	var button: Button = _add_button(row, spec[1], tr(spec[2]), tr(spec[3]))
	button.toggle_mode = true
	return button


static func _add_button(row: HBoxContainer, button_name: String, text: String, tooltip: String) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.tooltip_text = tooltip
	button.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_compact_button(button, PAD_X_PX, 4, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	row.add_child(button)
	return button
