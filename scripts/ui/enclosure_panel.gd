class_name EnclosurePanel
extends Control
## Panel for the printed box around a perfboard: whether there can be one and what to look out for, its size, the
## values that can be changed, how it is shown on the bench, and the .stl files. Opened with the button in the top
## bar.
##
## It only holds the EnclosureSettings and reports changes. The workshop records them for Undo, solves the layout
## and calls show_layout(). It also writes the files.

signal open_changed(is_open: bool)
## The user changed something. `before` and `after` are EnclosureSettings.to_dict(), the others are for
## CommandHistory.
signal settings_edited(label: String, before: Dictionary, after: Dictionary, merge_key: String)
## A run of changes to a number ended.
signal edit_finished
signal export_requested(target: StlExporter.Target, path: String)
## See EnclosureCutoutSection.
signal stamp_requested(template: Dictionary)
signal stamp_canceled
## Opens the Enclosure Studio.
signal studio_requested
## While the file dialog is open, the workbench must not react.
signal export_dialog_changed(is_open: bool)

const PANEL_WIDTH_PX: float = 320.0
## Beside the Inspector.
const RIGHT_OFFSET_PX: float = InspectorPanel.RIGHT_MARGIN_PX + InspectorPanel.PANEL_WIDTH_PX + 8.0
## Next to the tab of the Inspector, while that is hidden.
const EDGE_OFFSET_PX: float = HudLayout.EDGE_TAB_PX.x + 8.0
const WARNINGS_MAX_HEIGHT_PX: float = 168.0
const FIELD_WIDTH_PX: float = 112.0
const SECTION_PAD_Y_PX: int = 9
const ROW_SPACING_PX: int = 5
const STEP_MM: float = 0.1
## Value of EnclosureParams -> [label, step of the arrows, tooltip].
const FIELDS: Dictionary = {
	"wall_thickness_mm": ["Wall Thickness", 0.4, "Thickness of the four walls"],
	"padding_mm": ["Padding", 0.5, "Free space between the parts and the walls and lid"],
	"clearance_mm": ["Clearance", 0.1, "Printing tolerance around every opening and around the lip of the lid"],
	"standoff_height_mm": ["Standoff Height", 0.5, "Space below the perfboard for solder joints and leads"],
	"lid_lip_height_mm": ["Lid Lip Height", 0.5, "How far the lid reaches into the box"],
}
const CORNER_KEY: String = "corner_radius_mm"
## [value of EnclosureParams.corner_style, label]
const CORNERS: Array[Array] = [
	[EnclosureParams.CORNER_SHARP, "Classic"],
	[EnclosureParams.CORNER_CHAMFER, "Chamfered"],
	[EnclosureParams.CORNER_FILLET, "Rounded"],
]
const MODES: Array[Array] = [
	[EnclosurePreview.Mode.OFF, "Off"],
	[EnclosurePreview.Mode.TRANSLUCENT, "Translucent Preview"],
	[EnclosurePreview.Mode.BASE_ONLY, "Base Only"],
	[EnclosurePreview.Mode.EXPLODED, "Exploded Lid"],
	[EnclosurePreview.Mode.SOLID, "Solid Closed"],
]
## [target, node name, label, tooltip]
const EXPORTS: Array[Array] = [
	[StlExporter.Target.BASE, "ExportBaseButton", "Export Base .stl", "The box without its lid, standing on its floor"],
	[StlExporter.Target.LID, "ExportLidButton", "Export Lid .stl", "The lid, lying flat with its lip up. It needs no supports"],
	[
		StlExporter.Target.PLATE, "ExportPlateButton", "Export Print Plate .stl",
		"Base and lid side by side in one file, ready to print",
	],
]
## [value of EnclosureSettings.enclosure_mode, node name, label, tooltip]
const BOX_KINDS: Array[Array] = [
	[EnclosureSettings.PARAMETRIC, "ParametricModeButton", "Parametric", "The box that follows the circuit and the sizes below"],
	[EnclosureSettings.STUDIO, "StudioModeButton", "Studio", "The box that you built in the Enclosure Studio"],
]
const DIALOG_SIZE_PX := Vector2i(900, 600)
const SELECTOR_WIDTH_PX: float = 198.0
## Texts leave room for the scroll bar.
const TEXT_WIDTH_PX: float = PANEL_WIDTH_PX - ThemeBuilder.PANEL_PAD_X_PX * 2.0 - 14.0
const MIN_SCROLL_HEIGHT_PX: float = 120.0

var _settings := EnclosureSettings.new()
var _is_updating: bool = false
var _status_badge: StateBadge
var _status_label: Label
var _warning_scroll: ScrollContainer
var _warning_list: VBoxContainer
var _size_label: Label
var _seat_note: Label
var _spins: Dictionary = {}
var _vent_check: CheckButton
var _corner_selector: OptionButton
var _cutouts: EnclosureCutoutSection
## Header, everything that scrolls, and the export buttons.
var _frame: PanelContainer
var _scroll: ScrollContainer
var _content: VBoxContainer
var _bottom_offset_px: float = HudLayout.DOCK_SPACE_PX
var _mode_selector: OptionButton
var _color_selector: OptionButton
var _seat_check: CheckButton
var _export_buttons: Dictionary = {}
var _studio_button: Button
## The switch between the two kinds of box, only there once something was built in the Studio.
var _box_kind_row: Control
## Value of BOX_KINDS -> Button.
var _box_kind_buttons: Dictionary = {}
## What only the parametric box has.
var _parametric_sections: Array[Control] = []
var _layout: EnclosureLayout = null
## Where the box of the Studio comes from while that one is shown.
var _studio: EnclosureStudioController = null
var _export_status: Label
var _export_dialog: FileDialog = null
var _export_dir: String = ""
var _project_name: String = ""
var _loc_bindings: Array[Array] = []


func _init() -> void:
	name = "EnclosurePanel"
	visible = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_right = -EDGE_OFFSET_PX
	offset_left = offset_right - PANEL_WIDTH_PX
	offset_top = HudLayout.PANEL_TOP_PX
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	_show_settings()
	get_viewport().size_changed.connect(_fit_height)
	_fit_height()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _frame != null:
		retranslate()


func retranslate() -> void:
	for entry: Array in _loc_bindings:
		var ctrl := entry[0] as Control
		if is_instance_valid(ctrl):
			ctrl.set(entry[2], tr(String(entry[1])))
	if _mode_selector != null:
		for i: int in mini(MODES.size(), _mode_selector.item_count):
			_mode_selector.set_item_text(i, tr(String(MODES[i][1])))
	if _color_selector != null:
		var presets: Array = EnclosurePreview.COLOR_PRESETS.values()
		for i: int in mini(presets.size(), _color_selector.item_count):
			_color_selector.set_item_text(i, tr(String(presets[i][0])))
	if _corner_selector != null:
		for i: int in mini(CORNERS.size(), _corner_selector.item_count):
			_corner_selector.set_item_text(i, tr(String(CORNERS[i][1])))
	if _cutouts != null:
		_cutouts.retranslate()
	if _layout != null:
		show_layout(_layout, _studio)


func _bind_loc(ctrl: Control, key: String, prop: String = "text") -> void:
	if not key.is_empty():
		_loc_bindings.append([ctrl, key, prop])


func is_open() -> bool:
	return visible and not UiSpring.is_leaving(self)


func set_open(open: bool) -> void:
	if is_open() == open:
		return
	UiSpring.slide_panel(self, open, SIDE_RIGHT)
	open_changed.emit(open)


func get_settings() -> EnclosureSettings:
	return _settings


## Shows other settings, from Undo or a project file, without reporting them as a change.
func set_settings(settings: EnclosureSettings) -> void:
	_settings = settings
	_show_settings()


func get_params() -> EnclosureParams:
	return _settings.params


func get_preview_mode() -> EnclosurePreview.Mode:
	return _settings.preview_mode


func get_color_selector() -> OptionButton:
	return _color_selector


func get_seat_check() -> CheckButton:
	return _seat_check


func get_export_button(target: StlExporter.Target) -> Button:
	return _export_buttons[target]


func get_studio_button() -> Button:
	return _studio_button


## EnclosureSettings.PARAMETRIC or STUDIO.
func get_box_kind_button(kind: String) -> Button:
	return _box_kind_buttons[kind]


func is_box_kind_shown() -> bool:
	return _box_kind_row.visible


func get_parametric_sections() -> Array[Control]:
	return _parametric_sections


func get_export_status_text() -> String:
	return _export_status.text


## The number field of a value of EnclosureParams, or null.
func get_spinbox(key: String) -> SpinBox:
	return _spins.get(key)


func get_spinboxes() -> Array[SpinBox]:
	return Array(_spins.values() + _cutouts.get_size_spinboxes(), TYPE_OBJECT, &"SpinBox", null)


func get_vent_check() -> CheckButton:
	return _vent_check


func get_corner_selector() -> OptionButton:
	return _corner_selector


func get_cutout_section() -> EnclosureCutoutSection:
	return _cutouts


func set_stamping(is_active: bool) -> void:
	_cutouts.set_stamping(is_active)


## What is below the panel, such as the code editor. The panel scrolls instead of covering it.
## Moves beside the Inspector, or into its place while it is hidden.
func set_beside_inspector(is_beside: bool) -> void:
	var right_px: float = -RIGHT_OFFSET_PX if is_beside else -EDGE_OFFSET_PX
	var moved_px: float = offset_right - right_px
	if is_zero_approx(moved_px):
		return
	offset_right = right_px
	offset_left = right_px - PANEL_WIDTH_PX
	UiSpring.glide(self, Vector2(moved_px, 0.0))


func set_bottom_offset_px(offset_px: float) -> void:
	_bottom_offset_px = offset_px
	_fit_height()


## The least height that shows a part of the content.
func get_lowest_height_px() -> float:
	return _frame.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y + MIN_SCROLL_HEIGHT_PX


## As high as its content, up to the free space.
func _fit_height() -> void:
	var fixed_px: float = _frame.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
	var free_px: float = get_viewport_rect().size.y - offset_top - _bottom_offset_px - fixed_px
	_scroll.custom_minimum_size.y = clampf(
		_content.get_combined_minimum_size().y, 0.0, maxf(floorf(free_px), MIN_SCROLL_HEIGHT_PX)
	)


func get_mode_selector() -> OptionButton:
	return _mode_selector


func get_status_text() -> String:
	return _status_label.text


func get_size_text() -> String:
	return _size_label.text


func get_warning_texts() -> PackedStringArray:
	var texts: PackedStringArray = []
	for label: Label in _warning_list.get_children():
		if not label.is_queued_for_deletion():
			texts.append(label.text)
	return texts


## Width × height × depth, seen from the front.
static func format_size_mm(size_mm: Vector3) -> String:
	return "%.1f × %.1f × %.1f mm" % [size_mm.x, size_mm.y, size_mm.z]


## With `studio`, the box is that of the Enclosure Studio, and `layout` is only for the circuit inside of it.
func show_layout(layout: EnclosureLayout, studio: EnclosureStudioController = null) -> void:
	_layout = layout
	_studio = studio
	var texts: PackedStringArray = []
	for warning: Dictionary in layout.warnings:
		if not texts.has(warning["message"]):
			texts.append(warning["message"])
	if studio != null and not studio.is_rebuild_pending():
		for warning: Dictionary in studio.get_solid().warnings:
			if not texts.has(warning["message"]):
				texts.append(warning["message"])
	_status_label.text = tr("No enclosure for this project")
	_status_badge.show_state(IconFactory.ALERT, ThemeBuilder.DANGER)
	if layout.eligible:
		_status_label.text = tr("Ready") if texts.is_empty() else tr("Ready, please check:")
		if texts.is_empty():
			_status_badge.show_state(IconFactory.CHECK_CIRCLE, ThemeBuilder.SUCCESS)
		else:
			_status_badge.show_state(IconFactory.ALERT, ThemeBuilder.ACCENT)
	_size_label.text = format_size_mm(layout.outer_size_mm) if layout.eligible else "–"
	_seat_note.visible = layout.eligible and not _settings.board_seated
	_seat_note.text = tr("The circuit rests on the bench, %.1f mm below its place in the box.") % layout.get_board_y_mm()
	_cutouts.show_cutouts(layout.auto_cutouts, _settings.params.manual_cutouts)
	for button: Button in _export_buttons.values():
		button.disabled = not layout.eligible
	_studio_button.disabled = not layout.eligible and _settings.studio == null
	if studio != null:
		_show_studio_solid()
	if texts != get_warning_texts():
		_show_warnings(texts)


## Call it when the solids of the Studio were built again.
func refresh_studio() -> void:
	if _studio != null:
		show_layout(_layout, _studio)


## The box of the Studio can be printed without a circuit as well.
func _show_studio_solid() -> void:
	var size_mm: Vector3 = _studio.get_outer_bounds_mm().size
	_size_label.text = format_size_mm(size_mm) if size_mm != Vector3.ZERO else "–"
	if _studio.is_rebuild_pending():
		return
	var solid: CsgEnclosureBuilder = _studio.get_solid()
	var is_base_ok: bool = solid.is_printable(StudioShape.BASE)
	var is_lid_ok: bool = solid.is_printable(StudioShape.LID)
	(_export_buttons[StlExporter.Target.BASE] as Button).disabled = not is_base_ok
	(_export_buttons[StlExporter.Target.LID] as Button).disabled = not is_lid_ok
	(_export_buttons[StlExporter.Target.PLATE] as Button).disabled = not (is_base_ok and is_lid_ok)


func _show_warnings(texts: PackedStringArray) -> void:
	for label: Node in _warning_list.get_children():
		_warning_list.remove_child(label)
		label.queue_free()
	for text: String in texts:
		var label: Label = make_label(text, ThemeBuilder.TEXT_PRIMARY)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = TEXT_WIDTH_PX - 10.0
		_warning_list.add_child(label)
	_warning_scroll.visible = not texts.is_empty()
	_fit_warnings()


## The list is as high as its texts, up to a limit.
func _fit_warnings() -> void:
	_warning_scroll.custom_minimum_size.y = minf(_warning_list.get_combined_minimum_size().y, WARNINGS_MAX_HEIGHT_PX)


# ---------------------------------------------------------------------------
# Editing
# ---------------------------------------------------------------------------
func _show_settings() -> void:
	_is_updating = true
	for key: String in _spins:
		(_spins[key] as SpinBox).value = _settings.params.get(key)
	_vent_check.button_pressed = _settings.params.vent_slots
	_show_corner_style()
	_seat_check.button_pressed = _settings.board_seated
	_mode_selector.select(_mode_selector.get_item_index(_settings.preview_mode))
	_color_selector.select(EnclosurePreview.COLOR_PRESETS.keys().find(_settings.color_preset))
	_show_box_kind()
	_is_updating = false


func _show_box_kind() -> void:
	_box_kind_row.visible = _settings.studio != null
	for kind: String in _box_kind_buttons:
		(_box_kind_buttons[kind] as Button).set_pressed_no_signal(kind == _settings.enclosure_mode)
	for section: Control in _parametric_sections:
		section.visible = not _settings.is_studio_mode()


func _on_box_kind_pressed(kind: String) -> void:
	_edit(tr("Switch Enclosure Mode"), _settings, "enclosure_mode", kind)
	_show_box_kind()


## Sets one property of `target`, the settings or their params. Changes with the same `merge_key` in quick
## succession become one Undo entry.
func _edit(label: String, target: RefCounted, key: String, value: Variant, merge_key: String = "") -> void:
	if _is_updating:
		return
	var before: Dictionary = _settings.to_dict()
	target.set(key, value)
	var after: Dictionary = _settings.to_dict()
	if after != before:
		settings_edited.emit(label, before, after, merge_key)


func _on_value_changed(value: float, key: String) -> void:
	_edit(tr("Edit Enclosure"), _settings.params, key, value, "enclosure:%s" % key)


func _show_corner_style() -> void:
	var style: String = _settings.params.corner_style
	_corner_selector.select(EnclosureParams.CORNER_STYLES.find(style))
	((_spins[CORNER_KEY] as SpinBox).get_parent() as Control).visible = style != EnclosureParams.CORNER_SHARP


func _on_corner_selected(index: int) -> void:
	_edit(tr("Change Corner Style"), _settings.params, "corner_style", CORNERS[index][0])
	_show_corner_style()


## Adds an opening of the user. `cutout` is one of EnclosureCutouts without an ID.
func add_cutout(cutout: Dictionary) -> void:
	var cutouts: Array[Dictionary] = _settings.params.manual_cutouts.duplicate()
	var added: Dictionary = cutout.duplicate()
	added["id"] = EnclosureCutouts.make_id(cutouts)
	cutouts.append(added)
	_edit(tr("Stamp Cutout"), _settings.params, "manual_cutouts", cutouts)


func delete_cutout(cutout_id: String) -> void:
	var cutouts: Array[Dictionary] = _settings.params.manual_cutouts.filter(
		func(cutout: Dictionary) -> bool: return cutout["id"] != cutout_id
	)
	_edit(tr("Delete Cutout"), _settings.params, "manual_cutouts", cutouts)


## Leaves out the opening of a part, or cuts it again.
func set_cutout_hidden(key: String, is_hidden: bool) -> void:
	var keys: PackedStringArray = _settings.params.hidden_cutout_keys.duplicate()
	if is_hidden and not keys.has(key):
		keys.append(key)
	elif not is_hidden and keys.has(key):
		keys.remove_at(keys.find(key))
	_edit(tr("Hide Cutout") if is_hidden else tr("Show Cutout"), _settings.params, "hidden_cutout_keys", keys)


func _on_vents_toggled(is_on: bool) -> void:
	_edit(tr("Edit Enclosure"), _settings.params, "vent_slots", is_on)


func _on_mode_selected(index: int) -> void:
	_edit(tr("Change Enclosure Preview"), _settings, "preview_mode", _mode_selector.get_item_id(index))


func _on_color_selected(index: int) -> void:
	_edit(tr("Change Enclosure Color"), _settings, "color_preset", EnclosurePreview.COLOR_PRESETS.keys()[index])


func _on_seat_toggled(is_on: bool) -> void:
	_edit(tr("Seat Circuit in Box"), _settings, "board_seated", is_on)


# ---------------------------------------------------------------------------
# Export
# ---------------------------------------------------------------------------
## The start of the suggested file names.
func set_project_name(project_name: String) -> void:
	_project_name = ProjectSerializer.sanitize_project_name(project_name)


func get_export_file_name(target: StlExporter.Target) -> String:
	return (_project_name if not _project_name.is_empty() else "enclosure") + String(StlExporter.FILE_SUFFIXES[target])


## Asks where to save. The dialog is that of Windows where there is one, else that of Godot, also when headless.
func open_export_dialog(target: StlExporter.Target) -> void:
	close_export_dialog()
	if _export_dir.is_empty():
		_export_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	_export_dialog = FileDialog.new()
	_export_dialog.name = "EnclosureExportDialog"
	_export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_export_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_export_dialog.use_native_dialog = true
	_export_dialog.title = tr("Save .stl File")
	_export_dialog.add_filter("*.stl", tr("3D Print File"))
	_export_dialog.current_dir = _export_dir
	_export_dialog.current_file = get_export_file_name(target)
	_export_dialog.file_selected.connect(_on_export_path_selected.bind(target))
	_export_dialog.canceled.connect(close_export_dialog)
	add_child(_export_dialog)
	export_dialog_changed.emit(true)
	_export_dialog.popup_centered(DIALOG_SIZE_PX)


func close_export_dialog() -> void:
	if _export_dialog == null:
		return
	_export_dialog.queue_free()
	_export_dialog = null
	export_dialog_changed.emit(false)


func is_export_dialog_open() -> bool:
	return _export_dialog != null


func get_export_dialog() -> FileDialog:
	return _export_dialog


func _on_export_path_selected(path: String, target: StlExporter.Target) -> void:
	_export_dir = path.get_base_dir()
	close_export_dialog()
	if path.get_extension().to_lower() != "stl":
		path += ".stl"
	export_requested.emit(target, path)


## `result` is that of StlExporter.
func show_export_result(result: Dictionary) -> void:
	var is_ok: bool = result["ok"]
	_export_status.text = result["error"]
	if is_ok:
		_export_status.text = tr("Saved %d triangles to %s") % [result["triangles"], result["path"]]
	_export_status.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED if is_ok else ThemeBuilder.DANGER_TEXT)
	_export_status.visible = true


func clear_export_result() -> void:
	_export_status.text = ""
	_export_status.visible = false


# ---------------------------------------------------------------------------
# Controls
# ---------------------------------------------------------------------------
func _build_ui() -> void:
	var panel := PanelContainer.new()
	panel.name = "EnclosureFrame"
	panel.custom_minimum_size.x = PANEL_WIDTH_PX
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", ThemeBuilder.make_panel_frame())
	# A container grows with its content, but does not shrink again by itself
	panel.minimum_size_changed.connect(panel.reset_size)
	add_child(panel)
	_frame = panel
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	panel.add_child(column)

	var header: HBoxContainer = ThemeBuilder.add_panel_header(
		column, "EnclosureHeader", "EnclosureTitle", tr("Enclosure")
	)
	var title_lbl := header.get_node("EnclosureTitle") as Label
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bind_loc(title_lbl, "Enclosure")
	var close := Button.new()
	close.name = "CloseEnclosureButton"
	close.text = "»"
	close.tooltip_text = tr("Close the enclosure panel")
	_bind_loc(close, "Close the enclosure panel", "tooltip_text")
	close.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_header_button(close)
	close.pressed.connect(func() -> void: set_open(false))
	header.add_child(close)

	_scroll = ScrollContainer.new()
	_scroll.name = "EnclosureScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.name = "EnclosureContent"
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 0)
	_content.minimum_size_changed.connect(_fit_height)
	_scroll.add_child(_content)
	var content: VBoxContainer = _content

	var status: VBoxContainer = _add_section(content)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	status.add_child(status_row)
	_status_badge = StateBadge.new()
	status_row.add_child(_status_badge)
	_status_label = make_label("", ThemeBuilder.TEXT_PRIMARY, ThemeBuilder.PANEL_NAME_FONT_SIZE)
	_status_label.name = "EnclosureStatus"
	status_row.add_child(_status_label)
	_warning_scroll = ScrollContainer.new()
	_warning_scroll.name = "EnclosureWarningScroll"
	_warning_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_warning_scroll.visible = false
	status.add_child(_warning_scroll)
	_warning_list = VBoxContainer.new()
	_warning_list.name = "EnclosureWarnings"
	_warning_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_warning_list.add_theme_constant_override("separation", 6)
	_warning_list.minimum_size_changed.connect(_fit_warnings)
	_warning_scroll.add_child(_warning_list)

	content.add_child(ThemeBuilder.make_hairline())
	var preview: VBoxContainer = _add_section(content)
	var kinds: HBoxContainer = add_row(preview, tr("Box"))
	_bind_loc(kinds.get_child(0) as Label, "Box")
	kinds.name = "EnclosureBoxKindRow"
	kinds.add_theme_constant_override("separation", 4)
	_box_kind_row = kinds
	for spec: Array in BOX_KINDS:
		var kind_button := Button.new()
		kind_button.name = spec[1]
		kind_button.text = tr(spec[2])
		kind_button.tooltip_text = tr(spec[3])
		_bind_loc(kind_button, spec[2])
		_bind_loc(kind_button, spec[3], "tooltip_text")
		kind_button.toggle_mode = true
		kind_button.focus_mode = Control.FOCUS_NONE
		kind_button.custom_minimum_size.x = (SELECTOR_WIDTH_PX - 4.0) * 0.5
		ThemeBuilder.apply_compact_button(kind_button, 8, 4, ThemeBuilder.PANEL_NAME_FONT_SIZE)
		kind_button.pressed.connect(_on_box_kind_pressed.bind(spec[0]))
		kinds.add_child(kind_button)
		_box_kind_buttons[spec[0]] = kind_button
	_mode_selector = _make_selector("EnclosureModeSelector", tr("How the box is shown on the bench"))
	_bind_loc(_mode_selector, "How the box is shown on the bench", "tooltip_text")
	for mode: Array in MODES:
		_mode_selector.add_item(tr(mode[1]), mode[0])
	_mode_selector.item_selected.connect(_on_mode_selected)
	var mode_row: HBoxContainer = add_row(preview, tr("Preview"))
	_bind_loc(mode_row.get_child(0) as Label, "Preview")
	mode_row.add_child(_mode_selector)
	_color_selector = _make_selector("EnclosureColorSelector", tr("Color of the plastic in the preview. The .stl files have no color"))
	_bind_loc(_color_selector, "Color of the plastic in the preview. The .stl files have no color", "tooltip_text")
	for preset: Array in EnclosurePreview.COLOR_PRESETS.values():
		_color_selector.add_item(tr(preset[0]))
	_color_selector.item_selected.connect(_on_color_selected)
	var color_row: HBoxContainer = add_row(preview, tr("Filament"))
	_bind_loc(color_row.get_child(0) as Label, "Filament")
	color_row.add_child(_color_selector)
	_seat_check = make_check("EnclosureSeatCheck", tr("Show the circuit on the standoffs of the box. It keeps its place on the bench"))
	_bind_loc(_seat_check, "Show the circuit on the standoffs of the box. It keeps its place on the bench", "tooltip_text")
	_seat_check.toggled.connect(_on_seat_toggled)
	var seat_row: HBoxContainer = add_row(preview, tr("Seat Circuit in Box"))
	_bind_loc(seat_row.get_child(0) as Label, "Seat Circuit in Box")
	seat_row.add_child(_seat_check)
	_size_label = make_label("–", ThemeBuilder.TEXT_PRIMARY)
	_size_label.name = "EnclosureSize"
	_size_label.tooltip_text = tr("Width × height × depth with the lid on")
	_bind_loc(_size_label, "Width × height × depth with the lid on", "tooltip_text")
	_size_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_size_label.add_theme_font_override("font", ThemeBuilder.build_monospace_font())
	var size_row: HBoxContainer = add_row(preview, tr("Outer Size"))
	_bind_loc(size_row.get_child(0) as Label, "Outer Size")
	size_row.add_child(_size_label)
	_seat_note = make_label("", ThemeBuilder.TEXT_MUTED, ThemeBuilder.PANEL_META_FONT_SIZE)
	_seat_note.name = "EnclosureSeatNote"
	_seat_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_seat_note.custom_minimum_size.x = TEXT_WIDTH_PX
	_seat_note.visible = false
	preview.add_child(_seat_note)

	content.add_child(ThemeBuilder.make_hairline())
	var first_parametric: int = content.get_child_count() - 1
	var values: VBoxContainer = _add_section(content)
	for key: String in FIELDS:
		_add_spinbox(values, key, FIELDS[key], EnclosureParams.RANGES_MM[key])
	_vent_check = make_check("EnclosureVentCheck", tr("Slots in the lid that let warm air out"))
	_bind_loc(_vent_check, "Slots in the lid that let warm air out", "tooltip_text")
	_vent_check.toggled.connect(_on_vents_toggled)
	var vent_row: HBoxContainer = add_row(values, tr("Vent Slots"))
	_bind_loc(vent_row.get_child(0) as Label, "Vent Slots")
	vent_row.add_child(_vent_check)
	_corner_selector = _make_selector("EnclosureCornerSelector", tr("Shape of the four upright corners"))
	_bind_loc(_corner_selector, "Shape of the four upright corners", "tooltip_text")
	for corner: Array in CORNERS:
		_corner_selector.add_item(tr(corner[1]))
	_corner_selector.item_selected.connect(_on_corner_selected)
	var corner_row: HBoxContainer = add_row(values, tr("Corner Style"))
	_bind_loc(corner_row.get_child(0) as Label, "Corner Style")
	corner_row.add_child(_corner_selector)
	_add_spinbox(
		values, CORNER_KEY, ["Corner Radius", 0.5, "Size of the corners. Parts in a corner can keep it smaller"],
		EnclosureParams.SHAPE_RANGES_MM[CORNER_KEY]
	)

	content.add_child(ThemeBuilder.make_hairline())
	var cutout_rows: VBoxContainer = _add_section(content)
	var cutout_heading: Label = make_label(tr("Add Cutout"), ThemeBuilder.TEXT_MUTED)
	_bind_loc(cutout_heading, "Add Cutout")
	cutout_rows.add_child(cutout_heading)
	_cutouts = EnclosureCutoutSection.new()
	_cutouts.stamp_requested.connect(func(template: Dictionary) -> void: stamp_requested.emit(template))
	_cutouts.stamp_canceled.connect(func() -> void: stamp_canceled.emit())
	_cutouts.cutout_toggled.connect(set_cutout_hidden)
	_cutouts.delete_requested.connect(delete_cutout)
	_cutouts.edit_finished.connect(func() -> void: edit_finished.emit())
	cutout_rows.add_child(_cutouts)
	for index: int in range(first_parametric, content.get_child_count()):
		_parametric_sections.append(content.get_child(index))

	# Always in view, below what scrolls
	column.add_child(ThemeBuilder.make_hairline())
	var export_rows: VBoxContainer = _add_section(column)
	for spec: Array in EXPORTS:
		var button := Button.new()
		button.name = spec[1]
		button.text = tr(spec[2])
		button.tooltip_text = tr(spec[3])
		_bind_loc(button, spec[2])
		_bind_loc(button, spec[3], "tooltip_text")
		button.focus_mode = Control.FOCUS_NONE
		button.disabled = true
		ThemeBuilder.apply_compact_button(button, 8, 4, ThemeBuilder.PANEL_NAME_FONT_SIZE)
		button.pressed.connect(open_export_dialog.bind(spec[0]))
		export_rows.add_child(button)
		_export_buttons[spec[0]] = button
	_studio_button = Button.new()
	_studio_button.name = "OpenStudioButton"
	_studio_button.text = tr("Open Enclosure Studio")
	_studio_button.tooltip_text = tr("Move, turn and resize the shapes of the box one by one around your circuit")
	_bind_loc(_studio_button, "Open Enclosure Studio")
	_bind_loc(_studio_button, "Move, turn and resize the shapes of the box one by one around your circuit", "tooltip_text")
	_studio_button.focus_mode = Control.FOCUS_NONE
	_studio_button.disabled = true
	ThemeBuilder.apply_compact_button(_studio_button, 8, 4, ThemeBuilder.PANEL_NAME_FONT_SIZE)
	_studio_button.pressed.connect(func() -> void: studio_requested.emit())
	export_rows.add_child(_studio_button)
	_export_status = make_label("", ThemeBuilder.TEXT_MUTED, ThemeBuilder.PANEL_META_FONT_SIZE)
	_export_status.name = "EnclosureExportStatus"
	_export_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_export_status.custom_minimum_size.x = _seat_note.custom_minimum_size.x
	_export_status.visible = false
	export_rows.add_child(_export_status)


static func _make_selector(node_name: String, tooltip: String) -> OptionButton:
	var selector := OptionButton.new()
	selector.name = node_name
	selector.tooltip_text = tooltip
	selector.focus_mode = Control.FOCUS_NONE
	selector.custom_minimum_size.x = SELECTOR_WIDTH_PX
	ThemeBuilder.apply_compact_button(selector, 8, 4, ThemeBuilder.PANEL_NAME_FONT_SIZE)
	return selector


static func make_check(node_name: String, tooltip: String) -> CheckButton:
	var check := CheckButton.new()
	check.name = node_name
	check.tooltip_text = tooltip
	check.focus_mode = Control.FOCUS_NONE
	return check


static func _add_section(parent: Control) -> VBoxContainer:
	var margin := MarginContainer.new()
	for side: String in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, ThemeBuilder.PANEL_PAD_X_PX)
	for side: String in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, SECTION_PAD_Y_PX)
	parent.add_child(margin)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", ROW_SPACING_PX)
	margin.add_child(rows)
	return rows


static func add_row(parent: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label: Label = make_label(text, ThemeBuilder.TEXT_MUTED)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row


static func make_label(text: String, color: Color, font_size: int = ThemeBuilder.PANEL_LABEL_FONT_SIZE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


## A row for a value of EnclosureParams. `spec` is like in FIELDS, `limits` like in EnclosureParams.RANGES_MM.
func _add_spinbox(parent: Control, key: String, spec: Array, limits: Array) -> void:
	var spin: SpinBox = make_mm_spinbox(key.to_pascal_case() + "SpinBox", tr(spec[2]), limits[1], limits[2], spec[1])
	_bind_loc(spin, spec[2], "tooltip_text")
	spin.get_line_edit().focus_exited.connect(func() -> void: edit_finished.emit())
	spin.get_line_edit().text_submitted.connect(func(_text: String) -> void: edit_finished.emit())
	spin.value_changed.connect(_on_value_changed.bind(key))
	_spins[key] = spin
	var row: HBoxContainer = add_row(parent, tr(spec[0]))
	_bind_loc(row.get_child(0) as Label, spec[0])
	row.add_child(spin)


## A number field in mm with its lowest and highest value. While it has the focus,
## WorkbenchInteraction.is_text_input_focused() and the one of the camera are true, so digits and letters are no shortcuts.
static func make_mm_spinbox(
	node_name: String, tooltip: String, lowest: float, highest: float, arrow_step: float
) -> SpinBox:
	var spin := SpinBox.new()
	spin.name = node_name
	spin.tooltip_text = tooltip
	spin.min_value = lowest
	spin.max_value = highest
	spin.step = STEP_MM
	spin.custom_arrow_step = arrow_step
	spin.suffix = "mm"
	spin.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	spin.custom_minimum_size = Vector2(FIELD_WIDTH_PX, 26.0)
	var field: LineEdit = spin.get_line_edit()
	ThemeBuilder.apply_compact_line_edit(field)
	field.add_theme_font_override("font", ThemeBuilder.build_monospace_font())
	field.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	return spin
