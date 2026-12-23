class_name InspectorPanel
extends Control
## Collapsible dark-themed right-side Inspector panel for MicroLab 3D.
## Displays the selected component's name, category, mm dimensions, position (mm),
## rotation (deg), and a scrollable list of pins (or a compact summary for perfboards and
## breadboards). Shows a clean empty state when nothing is selected.

signal collapsed_changed(is_collapsed: bool)
signal wire_color_changed(wire: WireInstance, color: Color)
signal wire_delete_requested(wire: WireInstance)
signal component_transform_changed(component: ComponentInstance, x_mm: float, z_mm: float, rot_y_deg: float)
signal component_rotate_90_requested(component: ComponentInstance)
signal component_duplicate_requested(component: ComponentInstance)
signal component_delete_requested(component: ComponentInstance)
signal wiper_position_changed(component: ComponentInstance, wiper_position: float)
signal temperature_changed(component: ComponentInstance, temperature_c: float)
signal distance_changed(component: ComponentInstance, distance_cm: float)
signal board_flip_requested(component: ComponentInstance)
signal solder_clear_requested(component: ComponentInstance)
signal code_edit_requested(component: ComponentInstance)
## Emitted when an edit run ends (SpinBox focus lost / Enter, color popup closed) so Undo coalescing is sealed.
signal edit_session_finished

const PANEL_WIDTH_PX: float = 312.0
const TOP_OFFSET_PX: float = 56.0
const BOTTOM_OFFSET_PX: float = 48.0
const RIGHT_MARGIN_PX: float = 16.0
const TEMPERATURE_STEP_C: float = 0.1
const DISTANCE_STEP_CM: float = 0.1
const SECTION_PAD_Y_PX: int = 8
const ROW_SPACING_PX: int = 4
const PIN_ACTIVE_BAR_PX: int = 3

var _selected: ComponentInstance = null
var _is_collapsed: bool = false
var _highlighted_pin_id: String = ""
var _editing_locked: bool = false

var _panel: PanelContainer
var _reopen_button: Button
var _collapse_button: Button

var _empty_state: Control
var _selected_content: VBoxContainer

var _color_swatch: ColorRect
var _name_label: Label
var _category_label: Label
var _dimensions_label: Label
var _elevation_label: Label
var _pos_x_spin: SpinBox
var _pos_z_spin: SpinBox
var _rot_y_spin: SpinBox
var _rotate_button: Button
var _duplicate_button: Button
var _delete_button: Button
var _wiper_row: VBoxContainer
var _wiper_slider: HSlider
var _wiper_value_label: Label
var _temperature_row: VBoxContainer
var _temperature_slider: HSlider
var _temperature_value_label: Label
var _distance_row: VBoxContainer
var _distance_slider: HSlider
var _distance_value_label: Label
var _servo_section: VBoxContainer
var _servo_angle_label: Label
var _servo_power_label: Label
var _updating_component_ui: bool = false
var _perfboard_section: VBoxContainer
var _perfboard_grid_label: Label
var _perfboard_side_label: Label
var _solder_pads_label: Label
var _solder_bridges_label: Label
var _breadboard_section: VBoxContainer
var _breadboard_holes_label: Label
var _breadboard_strips_label: Label
var _breadboard_rails_label: Label
var _flip_button: Button
var _clear_solder_button: Button
var _edit_code_button: Button
var _pins_section: VBoxContainer
var _pins_header: HBoxContainer
var _pin_scroll: ScrollContainer
var _pin_count_label: Label
var _pin_list_container: VBoxContainer
var _pin_rows: Dictionary = {}

var _selected_wire: WireInstance = null
var _wire_content: VBoxContainer
var _wire_swatch: ColorRect
var _wire_title_label: Label
var _wire_from_label: Label
var _wire_to_label: Label
var _wire_type_label: Label
var _wire_length_label: Label
var _wire_radius_label: Label
var _wire_color_picker: ColorPickerButton
var _wire_delete_button: Button
var _updating_wire_ui: bool = false

var _pin_row_normal_style: StyleBoxFlat
var _pin_row_highlight_style: StyleBoxFlat


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -(RIGHT_MARGIN_PX + PANEL_WIDTH_PX)
	offset_top = TOP_OFFSET_PX
	offset_right = -RIGHT_MARGIN_PX
	offset_bottom = -BOTTOM_OFFSET_PX
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_pin_row_normal_style = ThemeBuilder.make_row_box(
		Color(ThemeBuilder.SURFACE_HOVER, 0.0), ThemeBuilder.ACCENT, 0, ThemeBuilder.PANEL_PAD_X_PX, 3
	)
	_pin_row_highlight_style = ThemeBuilder.make_row_box(
		ThemeBuilder.SURFACE_ACTIVE, ThemeBuilder.ACCENT, PIN_ACTIVE_BAR_PX, ThemeBuilder.PANEL_PAD_X_PX, 3
	)

	_build_ui()
	_apply_editing_lock()
	_refresh_all()


func is_collapsed() -> bool:
	return _is_collapsed


func is_editing_locked() -> bool:
	return _editing_locked


func set_editing_locked(locked: bool) -> void:
	_editing_locked = locked
	_apply_editing_lock()


## Locks every editing control except the Wiper, Temperature and Distance sliders, which tune live
## circuits, and Flip Board, which only changes the view. A flipped perfboard also locks its own pose.
func _apply_editing_lock() -> void:
	var pose_locked: bool = _is_pose_locked()
	for spin: SpinBox in [_pos_x_spin, _pos_z_spin, _rot_y_spin]:
		if spin != null:
			spin.editable = not pose_locked
			var le: LineEdit = spin.get_line_edit()
			if le != null and pose_locked and le.has_focus():
				le.release_focus()
	if _rotate_button != null:
		_rotate_button.disabled = pose_locked
	if _duplicate_button != null:
		_duplicate_button.disabled = _editing_locked
	if _delete_button != null:
		_delete_button.disabled = _editing_locked
	if _clear_solder_button != null:
		var sel: ComponentInstance = get_selected_component()
		_clear_solder_button.disabled = (
			_editing_locked or sel == null or not sel.is_perfboard() or sel.get_solder().is_empty()
		)
	if _wire_color_picker != null:
		_wire_color_picker.disabled = _editing_locked
	if _wire_delete_button != null:
		_wire_delete_button.disabled = _editing_locked


func _is_pose_locked() -> bool:
	var sel: ComponentInstance = get_selected_component()
	return _editing_locked or (sel != null and sel.is_board_flipped())


func set_collapsed(collapsed: bool) -> void:
	_is_collapsed = collapsed
	if _panel != null:
		_panel.visible = not _is_collapsed
	if _reopen_button != null:
		_reopen_button.visible = _is_collapsed
	collapsed_changed.emit(_is_collapsed)


func toggle_collapsed() -> void:
	set_collapsed(not _is_collapsed)


func set_selected_component(instance: ComponentInstance) -> void:
	if instance != null and (not is_instance_valid(instance) or instance.is_ghost):
		instance = null
	_selected = instance
	_highlighted_pin_id = ""
	_refresh_all()


func set_selected_wire(wire: WireInstance) -> void:
	if wire != null and not is_instance_valid(wire):
		wire = null
	_selected_wire = wire
	_refresh_all()


func get_selected_wire() -> WireInstance:
	if _selected_wire != null and not is_instance_valid(_selected_wire):
		_selected_wire = null
	return _selected_wire


func is_wire_view_visible() -> bool:
	return _wire_content != null and _wire_content.visible


func get_wire_color_picker() -> ColorPickerButton:
	return _wire_color_picker


func get_wire_delete_button() -> Button:
	return _wire_delete_button


func get_selected_component() -> ComponentInstance:
	if _selected != null and not is_instance_valid(_selected):
		_selected = null
	return _selected


func get_pos_x_spinbox() -> SpinBox:
	return _pos_x_spin


func get_pos_z_spinbox() -> SpinBox:
	return _pos_z_spin


func get_rot_y_spinbox() -> SpinBox:
	return _rot_y_spin


func get_rotate_button() -> Button:
	return _rotate_button


func get_duplicate_button() -> Button:
	return _duplicate_button


func get_delete_button() -> Button:
	return _delete_button


func get_wiper_slider() -> HSlider:
	return _wiper_slider


func is_wiper_control_visible() -> bool:
	return _selected_content != null and _selected_content.visible and _wiper_row.visible


func _refresh_wiper(sel: ComponentInstance) -> void:
	if _wiper_row == null:
		return
	_wiper_row.visible = sel.is_potentiometer()
	if not _wiper_row.visible:
		return
	var percent: float = sel.get_wiper_position() * 100.0
	_wiper_slider.set_value_no_signal(percent)
	_wiper_value_label.text = "%d%%" % roundi(percent)


func get_temperature_slider() -> HSlider:
	return _temperature_slider


func get_temperature_text() -> String:
	return _temperature_value_label.text


func is_temperature_control_visible() -> bool:
	return _selected_content != null and _selected_content.visible and _temperature_row.visible


func _refresh_temperature(sel: ComponentInstance) -> void:
	if _temperature_row == null:
		return
	_temperature_row.visible = sel.is_temperature_sensor()
	if not _temperature_row.visible:
		return
	# New limits can move the slider, which must not count as an edit
	var limits: Vector2 = sel.get_temperature_range_c()
	_updating_component_ui = true
	_temperature_slider.min_value = limits.x
	_temperature_slider.max_value = limits.y
	_temperature_slider.set_value_no_signal(sel.get_temperature_c())
	_updating_component_ui = false
	_temperature_value_label.text = "%.1f °C" % sel.get_temperature_c()


func get_distance_slider() -> HSlider:
	return _distance_slider


func get_distance_text() -> String:
	return _distance_value_label.text


func is_distance_control_visible() -> bool:
	return _selected_content != null and _selected_content.visible and _distance_row.visible


func _refresh_distance(sel: ComponentInstance) -> void:
	if _distance_row == null:
		return
	_distance_row.visible = sel.is_distance_sensor()
	if not _distance_row.visible:
		return
	# New limits can move the slider, which must not count as an edit
	var limits: Vector2 = sel.get_distance_range_cm()
	_updating_component_ui = true
	_distance_slider.min_value = limits.x
	_distance_slider.max_value = limits.y
	_distance_slider.set_value_no_signal(sel.get_distance_cm())
	_updating_component_ui = false
	_distance_value_label.text = "%.1f cm" % sel.get_distance_cm()


func is_servo_status_visible() -> bool:
	return _selected_content != null and _selected_content.visible and _servo_section.visible


func get_servo_angle_text() -> String:
	return _servo_angle_label.text


func get_servo_power_text() -> String:
	return _servo_power_label.text


## Shows the live horn angle and supply of a selected servo. Cheap enough to call every frame.
func refresh_servo() -> void:
	var sel: ComponentInstance = get_selected_component()
	if _servo_section == null or sel == null:
		return
	_servo_section.visible = sel.is_servo()
	if not _servo_section.visible:
		return
	_servo_angle_label.text = "%d°" % roundi(sel.get_servo_angle_deg())
	_servo_power_label.text = (
		"Powered (%.1f V)" % sel.get_servo_vcc_v() if sel.is_servo_powered() else "Not powered"
	)


func is_perfboard_summary_visible() -> bool:
	return _selected_content != null and _selected_content.visible and _perfboard_section.visible


func get_perfboard_grid_text() -> String:
	return _perfboard_grid_label.text


func get_perfboard_side_text() -> String:
	return _perfboard_side_label.text


func get_flip_button() -> Button:
	return _flip_button


func get_soldered_pads_text() -> String:
	return _solder_pads_label.text


func get_solder_bridges_text() -> String:
	return _solder_bridges_label.text


func get_clear_solder_button() -> Button:
	return _clear_solder_button


func get_edit_code_button() -> Button:
	return _edit_code_button


## Shows a summary of the pads or holes instead of the pin list when a perfboard or breadboard is
## selected.
func _refresh_perfboard(sel: ComponentInstance) -> void:
	if _perfboard_section == null:
		return
	_perfboard_section.visible = sel.is_perfboard()
	_breadboard_section.visible = sel.is_breadboard()
	_pins_section.visible = not sel.has_pin_grid()
	_pins_header.visible = not sel.has_pin_grid()
	_pin_scroll.visible = not sel.has_pin_grid()
	if sel.is_breadboard():
		var holes: Dictionary = sel.component_data.breadboard_grid
		_breadboard_holes_label.text = "%d · %.2f mm" % [
			sel.component_data.pins.size(), holes["pitch_mm"]
		]
		_breadboard_strips_label.text = "%d × %d holes" % [
			int(holes["cols"]) * (holes["strips"] as Array).size(),
			(holes["strips"][0]["rows"] as String).length(),
		]
		_breadboard_rails_label.text = "%d × %d holes" % [
			(holes["rails"] as Array).size(), int(holes["rail_groups"]) * int(holes["rail_group_holes"])
		]
	_apply_editing_lock()
	if not _perfboard_section.visible:
		return
	var grid: Dictionary = sel.component_data.perfboard_grid
	_perfboard_grid_label.text = "%d × %d · %d pads · %.2f mm" % [
		grid["cols"], grid["rows"], sel.component_data.pins.size(), grid["pitch_mm"]
	]
	_perfboard_side_label.text = (
		"Bottom (Solder Side)" if sel.is_board_flipped() else "Top (Component Side)"
	)
	_solder_pads_label.text = str(sel.get_solder().soldered_pads.size())
	_solder_bridges_label.text = str(sel.get_solder().solder_bridges.size())


func refresh_transform() -> void:
	var sel_wire: WireInstance = get_selected_wire()
	if sel_wire != null:
		_refresh_wire_view(sel_wire)
		return
	var sel: ComponentInstance = get_selected_component()
	if sel == null or sel.component_data == null:
		_refresh_all()
		return
	# Before the SpinBoxes are filled in: locking them ends any half-typed edit
	_refresh_perfboard(sel)
	var pos_mm: Vector3 = sel.get_position_mm()
	_updating_component_ui = true
	if _pos_x_spin != null:
		_pos_x_spin.set_value_no_signal(pos_mm.x)
	if _pos_z_spin != null:
		_pos_z_spin.set_value_no_signal(pos_mm.z)
	if _rot_y_spin != null:
		_rot_y_spin.set_value_no_signal(sel.get_rotation_deg())
	_updating_component_ui = false
	_refresh_wiper(sel)
	_refresh_temperature(sel)
	_refresh_distance(sel)
	refresh_servo()
	if _elevation_label != null:
		var surface_tag: String = "ESD Mat" if WorkbenchBuilder.is_on_esd_mat(pos_mm.x, pos_mm.z) else "Tabletop"
		_elevation_label.text = "%.1f mm (%s)" % [pos_mm.y, surface_tag]


func set_highlighted_pin(pin_id: String) -> void:
	if _highlighted_pin_id == pin_id:
		return
	_highlighted_pin_id = pin_id
	_update_pin_row_highlights()


func get_displayed_pin_ids() -> PackedStringArray:
	var ids: PackedStringArray = []
	for key: Variant in _pin_rows.keys():
		ids.append(String(key))
	return ids


func is_empty_state_visible() -> bool:
	return _empty_state != null and _empty_state.visible


func _build_ui() -> void:
	# Compact reopen button anchored top-right when panel is collapsed
	_reopen_button = Button.new()
	_reopen_button.name = "ExpandInspectorButton"
	_reopen_button.text = "« Inspector"
	_reopen_button.tooltip_text = "Expand Inspector"
	_reopen_button.focus_mode = Control.FOCUS_NONE
	_reopen_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_reopen_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_reopen_button.custom_minimum_size = Vector2(132.0, 38.0)
	_reopen_button.visible = false
	_reopen_button.pressed.connect(func() -> void: set_collapsed(false))
	add_child(_reopen_button)

	# Main collapsible panel
	_panel = PanelContainer.new()
	_panel.name = "InspectorPanelContainer"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", ThemeBuilder.make_panel_frame())
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.name = "InspectorVBox"
	vbox.add_theme_constant_override("separation", 0)
	_panel.add_child(vbox)

	var header: HBoxContainer = ThemeBuilder.add_panel_header(
		vbox, "InspectorHeader", "InspectorTitle", "Inspector"
	)
	(header.get_node("InspectorTitle") as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_collapse_button = Button.new()
	_collapse_button.name = "CollapseInspectorButton"
	_collapse_button.text = "»"
	_collapse_button.tooltip_text = "Collapse Inspector"
	_collapse_button.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_header_button(_collapse_button)
	_collapse_button.pressed.connect(func() -> void: set_collapsed(true))
	header.add_child(_collapse_button)

	# Empty-state view (shown when nothing is selected)
	var empty_center := CenterContainer.new()
	empty_center.name = "EmptyStateContainer"
	empty_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	empty_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(empty_center)
	_empty_state = empty_center

	var empty_box := VBoxContainer.new()
	empty_box.name = "EmptyStateBox"
	empty_box.custom_minimum_size = Vector2(PANEL_WIDTH_PX - 44.0, 0.0)
	empty_box.add_theme_constant_override("separation", 8)
	empty_center.add_child(empty_box)

	var empty_title := Label.new()
	empty_title.name = "EmptyTitleLabel"
	empty_title.text = "No selection"
	empty_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_title.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_NAME_FONT_SIZE)
	empty_box.add_child(empty_title)

	var empty_hint := Label.new()
	empty_hint.name = "EmptyHintLabel"
	empty_hint.text = "Click a part or wire"
	empty_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty_hint.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	empty_hint.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	empty_box.add_child(empty_hint)

	# Selected component content
	_selected_content = VBoxContainer.new()
	_selected_content.name = "SelectedContent"
	_selected_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_selected_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selected_content.add_theme_constant_override("separation", 0)
	_selected_content.visible = false
	vbox.add_child(_selected_content)

	# Component identity row (color swatch + name + category)
	var id_row := HBoxContainer.new()
	id_row.name = "ComponentIdentityRow"
	id_row.add_theme_constant_override("separation", 10)
	_section_body(_add_section(_selected_content, "IdentitySection", false)).add_child(id_row)

	_color_swatch = ColorRect.new()
	_color_swatch.name = "ComponentColorSwatch"
	_color_swatch.custom_minimum_size = Vector2(3.0, 34.0)
	_color_swatch.color = ThemeBuilder.ACCENT
	id_row.add_child(_color_swatch)

	var id_col := VBoxContainer.new()
	id_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_col.add_theme_constant_override("separation", 0)
	id_row.add_child(id_col)

	_name_label = Label.new()
	_name_label.name = "ComponentNameLabel"
	_name_label.text = ""
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ThemeBuilder.apply_title_font(_name_label)
	id_col.add_child(_name_label)

	_category_label = Label.new()
	_category_label.name = "ComponentCategoryLabel"
	_category_label.text = ""
	_category_label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	_category_label.add_theme_color_override("font_color", ThemeBuilder.ACCENT)
	id_col.add_child(_category_label)

	# Properties (dimensions, surface elevation, live editable X/Z/Rotation Y)
	var props: VBoxContainer = _section_body(_add_section(_selected_content, "PropertiesPanel"))
	props.name = "PropertiesGrid"
	_dimensions_label = _add_property_row(props, "Dimensions", "DimensionsValueLabel")
	_elevation_label = _add_property_row(props, "Surface (Y)", "ElevationValueLabel")
	_pos_x_spin = _add_spinbox_row(
		props,
		"X (mm)",
		"PosXSpinBox",
		-WorkbenchBuilder.BENCH_WIDTH_MM * 0.5,
		WorkbenchBuilder.BENCH_WIDTH_MM * 0.5,
		0.01,
		1.0,
		" mm"
	)
	_pos_z_spin = _add_spinbox_row(
		props,
		"Z (mm)",
		"PosZSpinBox",
		-WorkbenchBuilder.BENCH_DEPTH_MM * 0.5,
		WorkbenchBuilder.BENCH_DEPTH_MM * 0.5,
		0.01,
		1.0,
		" mm"
	)
	_rot_y_spin = _add_spinbox_row(
		props,
		"Rotation Y",
		"RotYSpinBox",
		-360.0,
		360.0,
		1.0,
		15.0,
		"°"
	)

	_build_wiper_row()
	_build_temperature_row()
	_build_distance_row()
	_build_servo_status()
	_build_perfboard_summary()
	_build_breadboard_summary()

	# Opening the editor changes nothing on the bench, so this stays enabled while simulating
	var actions: VBoxContainer = _section_body(_add_section(_selected_content, "ActionsSection"))
	_edit_code_button = _make_action_button(
		"EditCodeButton", "Edit Code [K]", "Open this board's sketch in the code editor (K)"
	)
	_edit_code_button.visible = false
	_edit_code_button.pressed.connect(_on_edit_code_button_pressed)
	actions.add_child(_edit_code_button)

	# Quick action buttons for the selected component
	var actions_row := HBoxContainer.new()
	actions_row.name = "ComponentActionsRow"
	actions_row.add_theme_constant_override("separation", 6)
	actions.add_child(actions_row)

	_rotate_button = _make_action_button(
		"RotateComponentButton",
		"Rotate 90°",
		"Rotate selected component 90° around Y (R)"
	)
	_rotate_button.pressed.connect(_on_rotate_button_pressed)
	actions_row.add_child(_rotate_button)

	_duplicate_button = _make_action_button(
		"DuplicateComponentButton",
		"Duplicate",
		"Duplicate selected component (Ctrl+D)"
	)
	_duplicate_button.pressed.connect(_on_duplicate_button_pressed)
	actions_row.add_child(_duplicate_button)

	_delete_button = _make_action_button(
		"DeleteComponentButton",
		"Delete",
		"Delete selected component (Del)",
		true
	)
	_delete_button.pressed.connect(_on_delete_button_pressed)
	actions_row.add_child(_delete_button)

	# Pins: the list runs over the whole panel width, so that the marked row does too
	_pins_section = _add_section(_selected_content, "PinsSection")
	_pins_section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var pins_header := HBoxContainer.new()
	_pins_header = pins_header
	pins_header.name = "PinsHeader"
	pins_header.add_theme_constant_override("separation", 6)
	_section_body(_pins_section).add_child(pins_header)

	var pins_title := Label.new()
	pins_title.name = "PinsSectionTitle"
	pins_title.text = "Pins"
	pins_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeBuilder.apply_title_font(pins_title)
	pins_title.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_NAME_FONT_SIZE)
	pins_header.add_child(pins_title)

	_pin_count_label = Label.new()
	_pin_count_label.name = "PinCountLabel"
	_pin_count_label.text = "0"
	_style_readout(_pin_count_label)
	_pin_count_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	pins_header.add_child(_pin_count_label)

	# Scrollable pin list
	var scroll := ScrollContainer.new()
	_pin_scroll = scroll
	scroll.name = "PinListScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_pins_section.add_child(scroll)

	_pin_list_container = VBoxContainer.new()
	_pin_list_container.name = "PinList"
	_pin_list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pin_list_container.add_theme_constant_override("separation", 0)
	scroll.add_child(_pin_list_container)

	_build_wire_ui(vbox)


func _build_wiper_row() -> void:
	_wiper_row = _add_slider_row("WiperRow", "Wiper Position", "WiperValueLabel", "WiperSlider")
	_wiper_value_label = _wiper_row.find_child("WiperValueLabel", true, false) as Label
	_wiper_slider = _wiper_row.find_child("WiperSlider", true, false) as HSlider
	_wiper_slider.max_value = 100.0
	_wiper_slider.step = 1.0
	_wiper_slider.tooltip_text = "0% = wiper at PIN_1, 100% = wiper at PIN_3 (adjustable while simulating)"
	_wiper_slider.value_changed.connect(_on_wiper_slider_changed)


## Its limits come from the selected sensor, see _refresh_temperature().
func _build_temperature_row() -> void:
	_temperature_row = _add_slider_row(
		"TemperatureRow", "Temperature (°C)", "TemperatureValueLabel", "TemperatureSlider"
	)
	_temperature_value_label = _temperature_row.find_child("TemperatureValueLabel", true, false) as Label
	_temperature_slider = _temperature_row.find_child("TemperatureSlider", true, false) as HSlider
	_temperature_slider.step = TEMPERATURE_STEP_C
	_temperature_slider.tooltip_text = "Temperature at the sensor (adjustable while simulating)"
	_temperature_slider.value_changed.connect(_on_temperature_slider_changed)


## Its limits come from the selected sensor, see _refresh_distance().
func _build_distance_row() -> void:
	_distance_row = _add_slider_row("DistanceRow", "Distance (cm)", "DistanceValueLabel", "DistanceSlider")
	_distance_value_label = _distance_row.find_child("DistanceValueLabel", true, false) as Label
	_distance_slider = _distance_row.find_child("DistanceSlider", true, false) as HSlider
	_distance_slider.step = DISTANCE_STEP_CM
	_distance_slider.tooltip_text = "Distance to the target in front of the sensor (adjustable while simulating)"
	_distance_slider.value_changed.connect(_on_distance_slider_changed)


## Adds a flat block of the property sheet: a 1 px line over the whole width, then a padded body.
## Rows go into _section_body(). Hiding the section hides its line too.
static func _add_section(parent: Control, section_name: String, with_line: bool = true) -> VBoxContainer:
	var section := VBoxContainer.new()
	section.name = section_name
	section.add_theme_constant_override("separation", 0)
	parent.add_child(section)
	if with_line:
		section.add_child(ThemeBuilder.make_hairline())

	var margin := MarginContainer.new()
	margin.name = "SectionMargin"
	for side: String in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, ThemeBuilder.PANEL_PAD_X_PX)
	for side: String in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, SECTION_PAD_Y_PX)
	section.add_child(margin)

	var body := VBoxContainer.new()
	body.name = "SectionBody"
	body.add_theme_constant_override("separation", ROW_SPACING_PX)
	margin.add_child(body)
	return section


static func _section_body(section: VBoxContainer) -> VBoxContainer:
	return section.get_node("SectionMargin").get_child(0) as VBoxContainer


## Monospace text for numbers, pins and other values.
static func _style_readout(control: Control) -> void:
	control.add_theme_font_override("font", ThemeBuilder.build_monospace_font())
	control.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)


## A title and value above a slider. It is hidden until a part that needs it is selected.
func _add_slider_row(
	row_name: String, title_text: String, value_name: String, slider_name: String
) -> VBoxContainer:
	var row: VBoxContainer = _add_section(_selected_content, row_name)
	row.visible = false

	var header := HBoxContainer.new()
	_section_body(row).add_child(header)

	var title := Label.new()
	title.text = title_text
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	title.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	header.add_child(title)

	var value_label := Label.new()
	value_label.name = value_name
	_style_readout(value_label)
	header.add_child(value_label)

	var slider := HSlider.new()
	slider.name = slider_name
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.drag_ended.connect(func(_changed: bool) -> void: edit_session_finished.emit())
	_section_body(row).add_child(slider)
	return row


func _build_servo_status() -> void:
	_servo_section = _add_section(_selected_content, "ServoStatus")
	_servo_section.visible = false
	var body: VBoxContainer = _section_body(_servo_section)
	_servo_angle_label = _add_property_row(body, "Horn Angle", "ServoAngleLabel")
	_servo_power_label = _add_property_row(body, "Servo Power", "ServoPowerLabel")


func _build_breadboard_summary() -> void:
	_breadboard_section = _add_section(_selected_content, "BreadboardSummary")
	_breadboard_section.visible = false
	var body: VBoxContainer = _section_body(_breadboard_section)
	_breadboard_holes_label = _add_property_row(body, "Tie Points", "BreadboardHolesLabel")
	_breadboard_strips_label = _add_property_row(body, "Columns", "BreadboardStripsLabel")
	_breadboard_rails_label = _add_property_row(body, "Power Rails", "BreadboardRailsLabel")


func _build_perfboard_summary() -> void:
	_perfboard_section = _add_section(_selected_content, "PerfboardSummary")
	_perfboard_section.visible = false
	var body: VBoxContainer = _section_body(_perfboard_section)
	_perfboard_grid_label = _add_property_row(body, "Pad Grid", "PerfboardGridLabel")
	_perfboard_side_label = _add_property_row(body, "Side Up", "PerfboardSideLabel")
	_solder_pads_label = _add_property_row(body, "Soldered Pads", "SolderedPadsLabel")
	_solder_bridges_label = _add_property_row(body, "Solder Bridges", "SolderBridgesLabel")

	_flip_button = _make_action_button(
		"FlipBoardButton",
		"Flip Board [F]",
		"Lift the board and turn it over to reach the other side (F). Move and Rotate are locked while the solder side is up."
	)
	_flip_button.pressed.connect(_on_flip_button_pressed)
	body.add_child(_flip_button)

	_clear_solder_button = _make_action_button(
		"ClearSolderButton",
		"Clear All Solder",
		"Remove every solder joint and bridge from this board (Ctrl+Z restores them)",
		true
	)
	_clear_solder_button.pressed.connect(_on_clear_solder_button_pressed)
	body.add_child(_clear_solder_button)


func _on_flip_button_pressed() -> void:
	var sel: ComponentInstance = get_selected_component()
	if sel != null and sel.is_perfboard():
		board_flip_requested.emit(sel)


func _on_clear_solder_button_pressed() -> void:
	var sel: ComponentInstance = get_selected_component()
	if sel != null and sel.is_perfboard() and not _editing_locked:
		solder_clear_requested.emit(sel)


func _on_edit_code_button_pressed() -> void:
	var sel: ComponentInstance = get_selected_component()
	if sel != null and sel.is_mcu_board():
		code_edit_requested.emit(sel)


func _on_wiper_slider_changed(percent: float) -> void:
	var sel: ComponentInstance = get_selected_component()
	if sel != null and sel.is_potentiometer():
		wiper_position_changed.emit(sel, percent / 100.0)


func _on_temperature_slider_changed(temperature_c: float) -> void:
	if _updating_component_ui:
		return
	var sel: ComponentInstance = get_selected_component()
	if sel != null and sel.is_temperature_sensor():
		temperature_changed.emit(sel, snappedf(temperature_c, TEMPERATURE_STEP_C))


func _on_distance_slider_changed(distance_cm: float) -> void:
	if _updating_component_ui:
		return
	var sel: ComponentInstance = get_selected_component()
	if sel != null and sel.is_distance_sensor():
		distance_changed.emit(sel, snappedf(distance_cm, DISTANCE_STEP_CM))


func _build_wire_ui(vbox: VBoxContainer) -> void:
	_wire_content = VBoxContainer.new()
	_wire_content.name = "WireContent"
	_wire_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wire_content.add_theme_constant_override("separation", 0)
	_wire_content.visible = false
	vbox.add_child(_wire_content)

	var id_row := HBoxContainer.new()
	id_row.add_theme_constant_override("separation", 10)
	_section_body(_add_section(_wire_content, "WireIdentitySection", false)).add_child(id_row)

	_wire_swatch = ColorRect.new()
	_wire_swatch.name = "WireColorSwatch"
	_wire_swatch.custom_minimum_size = Vector2(3.0, 34.0)
	id_row.add_child(_wire_swatch)

	var id_col := VBoxContainer.new()
	id_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_col.add_theme_constant_override("separation", 0)
	id_row.add_child(id_col)

	_wire_title_label = Label.new()
	_wire_title_label.name = "WireTitleLabel"
	ThemeBuilder.apply_title_font(_wire_title_label)
	id_col.add_child(_wire_title_label)

	var sub := Label.new()
	sub.name = "WireSubtitleLabel"
	sub.text = "Jumper Wire"
	sub.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	sub.add_theme_color_override("font_color", ThemeBuilder.ACCENT)
	id_col.add_child(sub)

	var props: VBoxContainer = _section_body(_add_section(_wire_content, "WirePropertiesPanel"))
	_wire_from_label = _add_property_row(props, "From (A)", "WireFromValueLabel")
	_wire_to_label = _add_property_row(props, "To (B)", "WireToValueLabel")
	# The pin comes last, so a long part name must wrap instead of cutting it off
	for label: Label in [_wire_from_label, _wire_to_label]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_wire_type_label = _add_property_row(props, "Signal", "WireTypeValueLabel")
	_wire_length_label = _add_property_row(props, "Length", "WireLengthValueLabel")
	_wire_radius_label = _add_property_row(props, "Radius", "WireRadiusValueLabel")

	var edits: VBoxContainer = _section_body(_add_section(_wire_content, "WireEditSection"))
	var color_row := HBoxContainer.new()
	color_row.name = "WireColorRow"
	color_row.add_theme_constant_override("separation", 10)
	edits.add_child(color_row)

	var color_lbl := Label.new()
	color_lbl.text = "Color"
	color_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	color_lbl.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	color_lbl.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	color_row.add_child(color_lbl)

	_wire_color_picker = ColorPickerButton.new()
	_wire_color_picker.name = "WireColorPicker"
	_wire_color_picker.custom_minimum_size = Vector2(120.0, 26.0)
	_wire_color_picker.edit_alpha = false
	_wire_color_picker.focus_mode = Control.FOCUS_NONE
	_wire_color_picker.color_changed.connect(_on_wire_color_picked)
	_wire_color_picker.popup_closed.connect(func() -> void: edit_session_finished.emit())
	color_row.add_child(_wire_color_picker)

	_wire_delete_button = _make_action_button(
		"DeleteWireButton", "Delete Wire (Del)", "Delete selected wire (Del)", true
	)
	_wire_delete_button.pressed.connect(_on_wire_delete_pressed)
	edits.add_child(_wire_delete_button)


func _on_wire_color_picked(color: Color) -> void:
	if _updating_wire_ui or _editing_locked:
		return
	var wire: WireInstance = get_selected_wire()
	if wire == null:
		return
	if _wire_swatch != null:
		_wire_swatch.color = color
	wire_color_changed.emit(wire, color)


func _on_wire_delete_pressed() -> void:
	if _editing_locked:
		return
	var wire: WireInstance = get_selected_wire()
	if wire != null:
		wire_delete_requested.emit(wire)


func _on_transform_spin_changed(_val: float) -> void:
	if _updating_component_ui or _is_pose_locked():
		return
	var sel: ComponentInstance = get_selected_component()
	if sel == null or _pos_x_spin == null or _pos_z_spin == null or _rot_y_spin == null:
		return
	component_transform_changed.emit(sel, _pos_x_spin.value, _pos_z_spin.value, _rot_y_spin.value)


func _on_rotate_button_pressed() -> void:
	if _is_pose_locked():
		return
	var sel: ComponentInstance = get_selected_component()
	if sel != null:
		component_rotate_90_requested.emit(sel)


func _on_duplicate_button_pressed() -> void:
	if _editing_locked:
		return
	var sel: ComponentInstance = get_selected_component()
	if sel != null:
		component_duplicate_requested.emit(sel)


func _on_delete_button_pressed() -> void:
	if _editing_locked:
		return
	var sel: ComponentInstance = get_selected_component()
	if sel != null:
		component_delete_requested.emit(sel)


func _add_spinbox_row(
	parent: VBoxContainer,
	key_text: String,
	spin_name: String,
	min_val: float,
	max_val: float,
	step_val: float,
	arrow_step: float,
	unit_suffix: String
) -> SpinBox:
	var row: HBoxContainer = _add_labeled_row(parent, key_text)
	(row.get_child(0) as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var spin := SpinBox.new()
	spin.name = spin_name
	spin.min_value = min_val
	spin.max_value = max_val
	spin.step = step_val
	spin.custom_arrow_step = arrow_step
	spin.allow_greater = true
	spin.allow_lesser = true
	spin.suffix = unit_suffix
	spin.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	spin.custom_minimum_size = Vector2(160.0, 26.0)

	var line_edit: LineEdit = spin.get_line_edit()
	if line_edit != null:
		_style_readout(line_edit)
		line_edit.add_theme_stylebox_override(
			"normal", ThemeBuilder._make_box(ThemeBuilder.BG_DARK, ThemeBuilder.BORDER, 1, 6, 2)
		)
		line_edit.add_theme_stylebox_override(
			"focus", ThemeBuilder._make_box(ThemeBuilder.SURFACE, ThemeBuilder.ACCENT, 1, 6, 2)
		)
		line_edit.add_theme_stylebox_override(
			"read_only",
			ThemeBuilder._make_box(ThemeBuilder.SURFACE_DISABLED, ThemeBuilder.BORDER.darkened(0.3), 1, 6, 2)
		)
		line_edit.focus_exited.connect(func() -> void: edit_session_finished.emit())
		line_edit.text_submitted.connect(func(_t: String) -> void: edit_session_finished.emit())

	spin.value_changed.connect(_on_transform_spin_changed)
	row.add_child(spin)
	return spin


func _make_action_button(
	btn_name: String,
	text: String,
	tip: String,
	is_danger: bool = false
) -> Button:
	var btn := Button.new()
	btn.name = btn_name
	btn.text = text
	btn.tooltip_text = tip
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, 28.0)
	ThemeBuilder.apply_compact_button(btn, 8, 4, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	if is_danger:
		btn.add_theme_stylebox_override(
			"hover", ThemeBuilder._make_box(ThemeBuilder.SURFACE_HOVER, ThemeBuilder.DANGER, 1, 8, 4)
		)
		btn.add_theme_stylebox_override(
			"pressed", ThemeBuilder._make_box(ThemeBuilder.SURFACE_PRESSED, ThemeBuilder.DANGER, 1, 8, 4)
		)
		btn.add_theme_color_override("font_pressed_color", ThemeBuilder.DANGER)
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.65, 0.65))
	return btn


func _refresh_wire_view(wire: WireInstance) -> void:
	var data: WireData = wire.wire_data
	_updating_wire_ui = true
	_wire_swatch.color = data.color
	_wire_color_picker.color = data.color
	_updating_wire_ui = false
	_wire_title_label.text = data.wire_id
	_wire_from_label.text = wire.get_description_a()
	_wire_from_label.tooltip_text = _wire_from_label.text
	_wire_to_label.text = wire.get_description_b()
	_wire_to_label.tooltip_text = _wire_to_label.text
	_wire_type_label.text = data.get_wire_type()
	_wire_length_label.text = "%.1f mm" % wire.get_length_mm()
	_wire_radius_label.text = "%.2f mm" % data.radius_mm


## A row that starts with a muted label; the caller adds the value.
static func _add_labeled_row(parent: VBoxContainer, key_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var key_lbl := Label.new()
	key_lbl.text = key_text
	key_lbl.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	key_lbl.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	row.add_child(key_lbl)
	return row


func _add_property_row(parent: VBoxContainer, key_text: String, value_node_name: String) -> Label:
	var row: HBoxContainer = _add_labeled_row(parent, key_text)

	var val_lbl := Label.new()
	val_lbl.name = value_node_name
	val_lbl.text = "-"
	val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_style_readout(val_lbl)
	row.add_child(val_lbl)
	return val_lbl


func _refresh_all() -> void:
	if _empty_state == null or _selected_content == null:
		return

	var sel_wire: WireInstance = get_selected_wire()
	if sel_wire != null and _wire_content != null:
		_empty_state.visible = false
		_selected_content.visible = false
		_wire_content.visible = true
		_refresh_wire_view(sel_wire)
		return
	if _wire_content != null:
		_wire_content.visible = false

	var sel: ComponentInstance = get_selected_component()
	if sel == null or sel.component_data == null:
		_empty_state.visible = true
		_selected_content.visible = false
		_clear_pin_list()
		return

	var data: ComponentData = sel.component_data
	_empty_state.visible = false
	_selected_content.visible = true

	if _color_swatch != null:
		_color_swatch.color = ComponentLibrary.get_category_color(data.category)
	if _name_label != null:
		_name_label.text = data.name
		_name_label.tooltip_text = data.description
	if _category_label != null:
		_category_label.text = data.category
	if _dimensions_label != null:
		_dimensions_label.text = data.get_dimensions_text()

	_edit_code_button.visible = sel.is_mcu_board()

	refresh_transform()
	_rebuild_pin_list(data)


func _clear_pin_list() -> void:
	if _pin_list_container != null:
		for child: Node in _pin_list_container.get_children():
			child.queue_free()
	_pin_rows.clear()
	if _pin_count_label != null:
		_pin_count_label.text = "0"


func _rebuild_pin_list(data: ComponentData) -> void:
	_clear_pin_list()
	if _pin_list_container == null or data == null or data.has_pin_grid():
		return

	if _pin_count_label != null:
		_pin_count_label.text = "%d" % data.pins.size()

	for pin: Dictionary in data.pins:
		var pin_id: String = String(pin.get("id", "PIN"))
		var pin_type: String = String(pin.get("type", "gpio"))
		var pos_mm: Vector3 = pin.get("pos_mm", Vector3.ZERO) as Vector3
		var row: PanelContainer = _create_pin_row(pin_id, pin_type, pos_mm)
		_pin_list_container.add_child(row)
		_pin_rows[pin_id] = row

	_update_pin_row_highlights()


func _create_pin_row(pin_id: String, pin_type: String, pos_mm: Vector3) -> PanelContainer:
	var row_panel := PanelContainer.new()
	row_panel.name = "PinRow_%s" % pin_id
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_panel.tooltip_text = "%s [%s]\nLocal: %.2f, %.2f, %.2f mm" % [
		pin_id, pin_type, pos_mm.x, pos_mm.y, pos_mm.z
	]
	row_panel.add_theme_stylebox_override("panel", _pin_row_normal_style)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	row_panel.add_child(hbox)

	var dot := ColorRect.new()
	dot.name = "PinTypeDot"
	dot.custom_minimum_size = Vector2(8.0, 8.0)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.color = ComponentFactory.PIN_TYPE_COLORS.get(pin_type, Color(0.85, 0.72, 0.25)) as Color
	hbox.add_child(dot)

	var id_lbl := Label.new()
	id_lbl.name = "PinIdLabel"
	id_lbl.text = pin_id
	id_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_style_readout(id_lbl)
	hbox.add_child(id_lbl)

	var type_lbl := Label.new()
	type_lbl.name = "PinTypeLabel"
	type_lbl.text = "[%s]" % pin_type
	_style_readout(type_lbl)
	type_lbl.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_META_FONT_SIZE)
	type_lbl.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	hbox.add_child(type_lbl)

	return row_panel


func _update_pin_row_highlights() -> void:
	for pid_var: Variant in _pin_rows.keys():
		var pid: String = String(pid_var)
		var row: PanelContainer = _pin_rows[pid] as PanelContainer
		if row == null or not is_instance_valid(row):
			continue
		var is_hi: bool = (not _highlighted_pin_id.is_empty() and pid == _highlighted_pin_id)
		row.add_theme_stylebox_override(
			"panel",
			_pin_row_highlight_style if is_hi else _pin_row_normal_style
		)
