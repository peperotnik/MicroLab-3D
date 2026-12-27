class_name SettingsPanel
extends Control
## Modal settings overlay bound to the Settings autoload.
## Built in GDScript; UI sizes are in px (screen space).

signal closed

const BACKDROP_COLOR := Color(ThemeBuilder.TEXT_PRIMARY, 0.45)
const PANEL_MIN_WIDTH_PX: float = 520.0
const LABEL_MIN_WIDTH_PX: float = 170.0
const VALUE_MIN_WIDTH_PX: float = 92.0
const TITLE_FONT_PX: int = 26
const ROW_SEPARATION_PX: int = 11

const LANGUAGE_OPTIONS: Array[Array] = [
	["en", "English"],
	["uk", "Українська"],
]

var _heading_label: Label
var _row_labels: Array[Array] = []
var _language_option: OptionButton
var _fullscreen_check: CheckButton
var _vsync_check: CheckButton
var _msaa_option: OptionButton
var _sensitivity_slider: HSlider
var _sensitivity_value_label: Label
var _fov_slider: HSlider
var _fov_value_label: Label
var _speed_slider: HSlider
var _speed_value_label: Label
var _sfx_check: CheckButton
var _sfx_volume_slider: HSlider
var _sfx_volume_value_label: Label
var _ambient_check: CheckButton
var _ambient_volume_slider: HSlider
var _ambient_volume_value_label: Label
var _reset_button: Button
var _close_button: Button
var _syncing_ui: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	SoundEffects.connect_buttons(self)
	_sync_from_settings()
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _heading_label != null:
		retranslate()


func retranslate() -> void:
	if _heading_label != null:
		_heading_label.text = tr("Settings")
	for pair: Array in _row_labels:
		(pair[0] as Label).text = tr(String(pair[1]))
	if _msaa_option != null and _msaa_option.item_count > 0:
		_msaa_option.set_item_text(0, tr("Off"))
	if _reset_button != null:
		_reset_button.text = tr("Reset Defaults")
	if _close_button != null:
		_close_button.text = tr("Close")
	if _speed_slider != null:
		_speed_value_label.text = tr("%d mm/s") % int(round(_speed_slider.value))


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("menu_back"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	_sync_from_settings()
	visible = true
	if is_inside_tree() and _close_button != null:
		_close_button.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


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
	panel.custom_minimum_size = Vector2(PANEL_MIN_WIDTH_PX, 0.0)
	# Same box as in the theme, but opaque, so that the pause overlay does not shine through
	panel.add_theme_stylebox_override(
		"panel", ThemeBuilder.make_card_box(28, 24)
	)
	center.add_child(panel)

	var root_col := VBoxContainer.new()
	root_col.name = "Content"
	root_col.add_theme_constant_override("separation", ROW_SEPARATION_PX)
	panel.add_child(root_col)

	var heading := Label.new()
	heading.name = "Heading"
	heading.text = tr("Settings")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", TITLE_FONT_PX)
	_heading_label = heading
	root_col.add_child(heading)

	root_col.add_child(HSeparator.new())
	root_col.add_child(_build_language_row())
	root_col.add_child(_build_fullscreen_row())
	root_col.add_child(_build_vsync_row())
	root_col.add_child(_build_msaa_row())
	root_col.add_child(_build_sensitivity_row())
	root_col.add_child(_build_fov_row())
	root_col.add_child(_build_speed_row())
	root_col.add_child(_build_sfx_row())
	root_col.add_child(_build_sfx_volume_row())
	root_col.add_child(_build_ambient_row())
	root_col.add_child(HSeparator.new())
	root_col.add_child(_build_action_row())


func _make_row(row_name: String, label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = row_name
	row.add_theme_constant_override("separation", 12)

	var lbl := Label.new()
	lbl.text = tr(label_text)
	lbl.custom_minimum_size = Vector2(LABEL_MIN_WIDTH_PX, 0.0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_row_labels.append([lbl, label_text])
	row.add_child(lbl)
	return row


func _build_language_row() -> HBoxContainer:
	var row: HBoxContainer = _make_row("LanguageRow", "Language")
	_language_option = OptionButton.new()
	_language_option.name = "LanguageOption"
	_language_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i: int in LANGUAGE_OPTIONS.size():
		_language_option.add_item(String(LANGUAGE_OPTIONS[i][1]), i)
		_language_option.set_item_metadata(i, String(LANGUAGE_OPTIONS[i][0]))
	_language_option.item_selected.connect(_on_language_selected)
	row.add_child(_language_option)
	return row


func _build_fullscreen_row() -> HBoxContainer:
	var row: HBoxContainer = _make_row("FullscreenRow", "Fullscreen")
	_fullscreen_check = CheckButton.new()
	_fullscreen_check.name = "FullscreenCheck"
	_fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	row.add_child(_fullscreen_check)
	return row


func _build_vsync_row() -> HBoxContainer:
	var row: HBoxContainer = _make_row("VSyncRow", "VSync")
	_vsync_check = CheckButton.new()
	_vsync_check.name = "VSyncCheck"
	_vsync_check.toggled.connect(_on_vsync_toggled)
	row.add_child(_vsync_check)
	return row


func _build_msaa_row() -> HBoxContainer:
	var row: HBoxContainer = _make_row("MsaaRow", "MSAA 3D")
	_msaa_option = OptionButton.new()
	_msaa_option.name = "MsaaOption"
	_msaa_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_msaa_option.add_item(tr("Off"), 0)
	_msaa_option.add_item("2×", 1)
	_msaa_option.add_item("4×", 2)
	_msaa_option.item_selected.connect(_on_msaa_selected)
	row.add_child(_msaa_option)
	return row


func _build_sensitivity_row() -> HBoxContainer:
	var row: HBoxContainer = _make_row("SensitivityRow", "Mouse Sensitivity")
	_sensitivity_slider = HSlider.new()
	_sensitivity_slider.name = "SensitivitySlider"
	_sensitivity_slider.min_value = 0.05
	_sensitivity_slider.max_value = 1.0
	_sensitivity_slider.step = 0.01
	_sensitivity_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sensitivity_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sensitivity_slider.value_changed.connect(_on_sensitivity_changed)
	row.add_child(_sensitivity_slider)

	_sensitivity_value_label = Label.new()
	_sensitivity_value_label.name = "SensitivityValue"
	_sensitivity_value_label.custom_minimum_size = Vector2(VALUE_MIN_WIDTH_PX, 0.0)
	_sensitivity_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sensitivity_value_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	row.add_child(_sensitivity_value_label)
	return row


func _build_fov_row() -> HBoxContainer:
	var row: HBoxContainer = _make_row("FovRow", "Camera FOV")
	_fov_slider = HSlider.new()
	_fov_slider.name = "FovSlider"
	_fov_slider.min_value = 45.0
	_fov_slider.max_value = 90.0
	_fov_slider.step = 1.0
	_fov_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fov_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fov_slider.value_changed.connect(_on_fov_changed)
	row.add_child(_fov_slider)

	_fov_value_label = Label.new()
	_fov_value_label.name = "FovValue"
	_fov_value_label.custom_minimum_size = Vector2(VALUE_MIN_WIDTH_PX, 0.0)
	_fov_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fov_value_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	row.add_child(_fov_value_label)
	return row


func _build_speed_row() -> HBoxContainer:
	var row: HBoxContainer = _make_row("SpeedRow", "Camera Speed")
	_speed_slider = HSlider.new()
	_speed_slider.name = "SpeedSlider"
	_speed_slider.min_value = 300.0
	_speed_slider.max_value = 3000.0
	_speed_slider.step = 50.0
	_speed_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speed_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_speed_slider.value_changed.connect(_on_speed_changed)
	row.add_child(_speed_slider)

	_speed_value_label = Label.new()
	_speed_value_label.name = "SpeedValue"
	_speed_value_label.custom_minimum_size = Vector2(VALUE_MIN_WIDTH_PX, 0.0)
	_speed_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_value_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	row.add_child(_speed_value_label)
	return row


func _build_sfx_row() -> HBoxContainer:
	var row: HBoxContainer = _make_row("SfxRow", "Sound Effects")
	_sfx_check = CheckButton.new()
	_sfx_check.name = "SfxCheck"
	_sfx_check.toggled.connect(_on_sfx_toggled)
	row.add_child(_sfx_check)
	return row


func _build_sfx_volume_row() -> HBoxContainer:
	var row: HBoxContainer = _make_row("SfxVolumeRow", "Sound Volume")
	_sfx_volume_slider = HSlider.new()
	_sfx_volume_slider.name = "SfxVolumeSlider"
	_sfx_volume_slider.min_value = 0.0
	_sfx_volume_slider.max_value = 1.0
	_sfx_volume_slider.step = 0.01
	_sfx_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sfx_volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sfx_volume_slider.value_changed.connect(_on_sfx_volume_changed)
	row.add_child(_sfx_volume_slider)

	_sfx_volume_value_label = Label.new()
	_sfx_volume_value_label.name = "SfxVolumeValue"
	_sfx_volume_value_label.custom_minimum_size = Vector2(VALUE_MIN_WIDTH_PX, 0.0)
	_sfx_volume_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sfx_volume_value_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	row.add_child(_sfx_volume_value_label)
	return row


## Switch and volume share one row to keep the panel short.
func _build_ambient_row() -> HBoxContainer:
	var row: HBoxContainer = _make_row("AmbientRow", "Ambient Music")
	_ambient_check = CheckButton.new()
	_ambient_check.name = "AmbientCheck"
	_ambient_check.toggled.connect(_on_ambient_toggled)
	row.add_child(_ambient_check)

	_ambient_volume_slider = HSlider.new()
	_ambient_volume_slider.name = "AmbientVolumeSlider"
	_ambient_volume_slider.min_value = 0.0
	_ambient_volume_slider.max_value = 1.0
	_ambient_volume_slider.step = 0.01
	_ambient_volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ambient_volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ambient_volume_slider.value_changed.connect(_on_ambient_volume_changed)
	row.add_child(_ambient_volume_slider)

	_ambient_volume_value_label = Label.new()
	_ambient_volume_value_label.name = "AmbientVolumeValue"
	_ambient_volume_value_label.custom_minimum_size = Vector2(VALUE_MIN_WIDTH_PX, 0.0)
	_ambient_volume_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ambient_volume_value_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	row.add_child(_ambient_volume_value_label)
	return row


func _build_action_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "ActionRow"
	row.add_theme_constant_override("separation", 12)

	_reset_button = Button.new()
	_reset_button.name = "ResetDefaultsButton"
	_reset_button.text = tr("Reset Defaults")
	_reset_button.pressed.connect(_on_reset_pressed)
	row.add_child(_reset_button)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = tr("Close")
	_close_button.pressed.connect(close)
	row.add_child(_close_button)
	return row


func _get_settings() -> Node:
	return get_node_or_null("/root/Settings")


func _sync_from_settings() -> void:
	_syncing_ui = true
	var settings: Node = _get_settings()
	var language_val: String = "en"
	var fullscreen_val: bool = false
	var vsync_val: bool = true
	var msaa_val: int = 1
	var sens_val: float = 0.2
	var fov_val: float = 60.0
	var speed_val: float = 1200.0
	var sfx_val: bool = true
	var sfx_volume_val: float = 0.7
	var ambient_val: bool = true
	var ambient_volume_val: float = 0.35

	if settings != null:
		if "language" in settings:
			language_val = str(settings.get("language"))
		fullscreen_val = bool(settings.get("fullscreen"))
		vsync_val = bool(settings.get("vsync"))
		msaa_val = int(settings.get("msaa_3d"))
		sens_val = float(settings.get("mouse_sensitivity"))
		fov_val = float(settings.get("camera_fov"))
		if "camera_speed" in settings:
			speed_val = float(settings.get("camera_speed"))
		sfx_val = bool(settings.get("sfx_enabled"))
		sfx_volume_val = float(settings.get("sfx_volume"))
		ambient_val = bool(settings.get("ambient_enabled"))
		ambient_volume_val = float(settings.get("ambient_volume"))

	_select_language_code(language_val)
	_fullscreen_check.button_pressed = fullscreen_val
	_vsync_check.button_pressed = vsync_val
	_msaa_option.select(clampi(msaa_val, 0, _msaa_option.item_count - 1))
	_sensitivity_slider.value = sens_val
	_sensitivity_value_label.text = "%.2f" % sens_val
	_fov_slider.value = fov_val
	_fov_value_label.text = "%d°" % int(round(fov_val))
	_speed_slider.value = speed_val
	_speed_value_label.text = tr("%d mm/s") % int(round(speed_val))
	_sfx_check.button_pressed = sfx_val
	_sfx_volume_slider.value = sfx_volume_val
	_sfx_volume_slider.editable = sfx_val
	_sfx_volume_value_label.text = _format_percent(sfx_volume_val)
	_ambient_check.button_pressed = ambient_val
	_ambient_volume_slider.value = ambient_volume_val
	_ambient_volume_slider.editable = ambient_val
	_ambient_volume_value_label.text = _format_percent(ambient_volume_val)
	_syncing_ui = false


func _apply_and_save(property_name: String, value: Variant) -> void:
	var settings: Node = _get_settings()
	if settings == null:
		return
	settings.set(property_name, value)
	settings.call("apply_settings")
	settings.call("save_settings")


func _select_language_code(locale: String) -> void:
	if _language_option == null:
		return
	for i: int in _language_option.item_count:
		if str(_language_option.get_item_metadata(i)) == locale:
			_language_option.select(i)
			return
	_language_option.select(0)


func _on_language_selected(index: int) -> void:
	if _syncing_ui or _language_option == null:
		return
	var locale: String = str(_language_option.get_item_metadata(index))
	_apply_and_save("language", locale)


func _on_fullscreen_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	_apply_and_save("fullscreen", pressed)


func _on_vsync_toggled(pressed: bool) -> void:
	if _syncing_ui:
		return
	_apply_and_save("vsync", pressed)


func _on_msaa_selected(index: int) -> void:
	if _syncing_ui:
		return
	_apply_and_save("msaa_3d", index)


func _on_sensitivity_changed(value: float) -> void:
	_sensitivity_value_label.text = "%.2f" % value
	if _syncing_ui:
		return
	_apply_and_save("mouse_sensitivity", value)


func _on_fov_changed(value: float) -> void:
	_fov_value_label.text = "%d°" % int(round(value))
	if _syncing_ui:
		return
	_apply_and_save("camera_fov", value)


func _on_speed_changed(value: float) -> void:
	_speed_value_label.text = tr("%d mm/s") % int(round(value))
	if _syncing_ui:
		return
	_apply_and_save("camera_speed", value)


func _on_sfx_toggled(pressed: bool) -> void:
	_sfx_volume_slider.editable = pressed
	if _syncing_ui:
		return
	_apply_and_save("sfx_enabled", pressed)


func _on_sfx_volume_changed(value: float) -> void:
	_sfx_volume_value_label.text = _format_percent(value)
	if _syncing_ui:
		return
	_apply_and_save("sfx_volume", value)


func _on_ambient_toggled(pressed: bool) -> void:
	_ambient_volume_slider.editable = pressed
	if _syncing_ui:
		return
	_apply_and_save("ambient_enabled", pressed)


func _on_ambient_volume_changed(value: float) -> void:
	_ambient_volume_value_label.text = _format_percent(value)
	if _syncing_ui:
		return
	_apply_and_save("ambient_volume", value)


static func _format_percent(value: float) -> String:
	return "%d%%" % roundi(value * 100.0)


func _on_reset_pressed() -> void:
	var settings: Node = _get_settings()
	if settings != null:
		settings.call("reset_defaults")
	_sync_from_settings()
