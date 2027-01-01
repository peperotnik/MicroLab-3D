class_name InspectorPanel
extends Control
## Inspector: a paper card at the right edge that slides in while a component or wire is selected and leaves again afterwards.
## A small tab stays at the edge while it is hidden, and the pin keeps it open without a selection.
## Displays the selected component's name, category, mm dimensions, position (mm),
## rotation (deg), and a scrollable list of pins (or a compact summary for perfboards and
## breadboards). Shows a clean empty state when nothing is selected.

signal collapsed_changed(is_collapsed: bool)
## The panel appeared or left. The rest of the HUD uses its place in between.
signal shown_changed(is_shown: bool)
signal wire_color_changed(wire: WireInstance, color: Color)
signal wire_bends_changed(wire: WireInstance, bends_mm: PackedVector3Array)
signal wire_delete_requested(wire: WireInstance)
signal component_transform_changed(component: ComponentInstance, x_mm: float, z_mm: float, rot_y_deg: float)
signal component_rotate_90_requested(component: ComponentInstance)
## The user chose a side of the enclosure for the part, or "" for the bench.
signal component_face_requested(component: ComponentInstance, face: String)
signal component_duplicate_requested(component: ComponentInstance)
signal component_delete_requested(component: ComponentInstance)
## The user changed a value that the part's behavior offers.
signal component_value_changed(component: ComponentInstance, key: StringName, value: float)
## The user moves something on the part while it is simulated, see ComponentBehavior.set_live_inputs().
signal live_inputs_changed(component: ComponentInstance, values: Dictionary)
signal board_flip_requested(component: ComponentInstance)
signal eeprom_clear_requested(component: ComponentInstance)
signal solder_clear_requested(component: ComponentInstance)
signal code_edit_requested(component: ComponentInstance)
## Emitted when an edit run ends (SpinBox focus lost / Enter, color popup closed) so Undo coalescing is sealed.
signal edit_session_finished

const PANEL_WIDTH_PX: float = HudLayout.SIDE_PANEL_WIDTH_PX
const RIGHT_MARGIN_PX: float = HudLayout.MARGIN_PX
const TAB_TOP_PX: float = 40.0
const TEMPERATURE_STEP_C: float = 0.1
const DISTANCE_STEP_CM: float = 0.1
## Kept for the pins where the window is too low for everything.
const MIN_PIN_LIST_PX: float = 96.0
const SECTION_PAD_Y_PX: int = 8
const ROW_SPACING_PX: int = 4
const PIN_ACTIVE_BAR_PX: int = 3
const MAX_LISTED_HOLES: int = 4
## Room for four bends; more are scrolled.
const BEND_LIST_HEIGHT_PX: float = 120.0

var _selected: ComponentInstance = null
## The user closed the panel, so a selection does not open it.
var _is_collapsed: bool = false
## The user wants the panel also without a selection.
var _is_pinned: bool = false
var _is_shown: bool = false
var _highlighted_pin_id: String = ""
var _editing_locked: bool = false

var _panel: PanelContainer
var _reopen_button: Button
var _collapse_button: Button
var _pin_button: Button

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
var _wiper: InspectorValueSection
var _temperature: InspectorValueSection
var _distance: InspectorValueSection
var _light: InspectorValueSection
var _joystick_section: VBoxContainer
var _joystick_pad: JoystickPad
var _joystick_center_button: Button
var _joystick_press_button: Button
var _pir_section: VBoxContainer
var _pir_trigger_button: Button
var _pir_hold_button: Button
var _rotary_section: VBoxContainer
var _rotary_step_buttons: Dictionary = {}
var _rotary_sw_button: Button
var _keypad_section: VBoxContainer
var _keypad_buttons: Dictionary = {}
var _keypad_down_handled: Dictionary = {}
var _dht22_section: VBoxContainer
var _dht22_temp_slider: HSlider
var _dht22_temp_label: Label
var _dht22_hum_slider: HSlider
var _dht22_hum_label: Label
var _dht22_preset_buttons: Dictionary = {}
var _mpu6050_section: VBoxContainer
var _mpu6050_sliders: Dictionary = {}
var _mpu6050_value_labels: Dictionary = {}
var _mpu6050_level_button: Button
var _mpu6050_shake_button: Button
## Lazily mounted per-component sections: key -> VBoxContainer. Freed on deselect / selection change / collapse.
var _lazy_sections: Dictionary = {}
var _resistance: InspectorResistanceSection
var _capacitance: InspectorCapacitanceSection
var _capacitor_section: VBoxContainer
var _transistor_section: VBoxContainer
var _relay_section: VBoxContainer
var _motor_section: VBoxContainer
var _driver_section: VBoxContainer
var _uln2003_section: VBoxContainer
var _stepper_section: VBoxContainer
var _thermal_section: VBoxContainer
var _thermal_label: Label
## See set_thermal_source().
var _thermal_source := Callable()
var _supply_output: InspectorToggleSection
var _supply_voltage: InspectorSettingSection
var _supply_current: InspectorSettingSection
var _supply_section: VBoxContainer
var _supply_mode_badge: Label
var _switch: InspectorToggleSection
var _i2c_address: InspectorOptionSection
var _usb_power: InspectorToggleSection
var _boot_jumpers: Array[InspectorToggleSection] = []
var _edit_sections: Array[InspectorEditSection] = []
## Section -> { label name -> Label }, filled in from ComponentBehavior.get_readouts().
var _readout_sections: Dictionary = {}
var _servo_section: VBoxContainer
var _power_section: VBoxContainer
var _updating_component_ui: bool = false
var _perfboard_section: VBoxContainer
var _breadboard_section: VBoxContainer
var _flip_button: Button
var _clear_solder_button: Button
var _edit_code_button: Button
var _mount_section: VBoxContainer
var _panel_mount: InspectorPanelMount
var _mount_host_label: Label
var _mount_holes_label: Label
var _mount_solder_label: Label
var _pins_section: VBoxContainer
var _pins_header: HBoxContainer
var _pin_scroll: ScrollContainer
var _specs_section: VBoxContainer
## Scrolls by itself where the window is too low for all of the card.
var _specs_scroll: ScrollContainer
var _specs_card: InspectorSpecsCard
## The board whose signals the card follows.
var _specs_board: ComponentInstance = null
## What CompatibilityChecker says about all parts.
var _compatibility_warnings: Array[Dictionary] = []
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
var _wire_bends: InspectorWireBends
var _wire_delete_button: Button
var _updating_wire_ui: bool = false

var _pin_row_normal_style: StyleBoxFlat
var _pin_row_highlight_style: StyleBoxFlat
## Pairs of [Control, source_key, property_name] refreshed on locale changes.
var _loc_bindings: Array[Array] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -(RIGHT_MARGIN_PX + PANEL_WIDTH_PX)
	offset_top = HudLayout.PANEL_TOP_PX
	offset_right = -RIGHT_MARGIN_PX
	offset_bottom = -HudLayout.MARGIN_PX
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
	get_viewport().size_changed.connect(_fit_height)
	_fit_height()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _panel != null:
		retranslate()


func retranslate() -> void:
	for entry: Array in _loc_bindings:
		var ctrl := entry[0] as Control
		if is_instance_valid(ctrl):
			ctrl.set(entry[2], tr(String(entry[1])))
	if _panel_mount != null:
		_panel_mount.retranslate()
	if _resistance != null:
		_resistance.retranslate()
	if _capacitance != null:
		_capacitance.retranslate()
	if _i2c_address != null:
		_i2c_address.retranslate()
		var lbl := _i2c_address.row.find_child("I2cAddressLabel", true, false) as Label
		if lbl != null:
			lbl.text = tr("I2C Address")
		_i2c_address.selector.tooltip_text = tr("7-bit I2C address of the backpack (0x27 default, 0x3F alternate)")
	_retranslate_lazy_sections()
	if _specs_card != null:
		_specs_card.retranslate()
	_refresh_all()


func _bind_loc(ctrl: Control, source_key: String, prop: String = "text") -> void:
	if not source_key.is_empty():
		_loc_bindings.append([ctrl, source_key, prop])


func is_collapsed() -> bool:
	return _is_collapsed


func is_editing_locked() -> bool:
	return _editing_locked


func set_editing_locked(locked: bool) -> void:
	_editing_locked = locked
	_apply_editing_lock()


## Locks every editing control except the values of a part, such as Wiper and USB Power, which tune live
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
		_rotate_button.disabled = _is_rotation_locked()
	if _duplicate_button != null:
		_duplicate_button.disabled = _editing_locked
	if _delete_button != null:
		_delete_button.disabled = _editing_locked
	if _clear_solder_button != null:
		var sel: ComponentInstance = get_selected_component()
		_clear_solder_button.disabled = (
			_editing_locked or sel == null or not sel.is_perfboard() or sel.get_solder().is_empty()
		)
	_refresh_live_controls()
	if _wire_color_picker != null:
		_wire_color_picker.disabled = _editing_locked
	if _wire_bends != null:
		_wire_bends.set_locked(_editing_locked)
	if _panel_mount != null:
		_panel_mount.set_locked(_editing_locked)
	if _specs_card != null:
		_specs_card.set_locked(_editing_locked)
	if _wire_delete_button != null:
		_wire_delete_button.disabled = _editing_locked


func _is_pose_locked() -> bool:
	var sel: ComponentInstance = get_selected_component()
	return _editing_locked or (sel != null and sel.is_pose_locked())


## A part on the enclosure has no pose on the bench to edit, but it can be turned where it is.
func _is_rotation_locked() -> bool:
	var sel: ComponentInstance = get_selected_component()
	return _is_pose_locked() and (_editing_locked or sel == null or not sel.is_on_panel())


## Closes the panel until the user opens it again, or lets a selection open it.
func set_collapsed(collapsed: bool) -> void:
	_is_collapsed = collapsed
	if collapsed:
		_set_pinned(false)
		_unmount_all_lazy_sections()
	elif get_selected_component() != null:
		_refresh_part_sections(get_selected_component())
	_update_shown()
	collapsed_changed.emit(_is_collapsed)


func is_pinned() -> bool:
	return _is_pinned


## Keeps the panel open, or lets it leave when nothing is selected.
func set_pinned(pinned: bool) -> void:
	_set_pinned(pinned)
	if pinned:
		_is_collapsed = false
	_update_shown()


## True as soon as the panel starts to slide in, until it starts to leave.
func is_shown() -> bool:
	return _is_shown


func get_panel() -> PanelContainer:
	return _panel


func get_edge_tab() -> Button:
	return _reopen_button


func get_pin_button() -> Button:
	return _pin_button


func _has_selection() -> bool:
	return get_selected_component() != null or get_selected_wire() != null


func _set_pinned(pinned: bool) -> void:
	_is_pinned = pinned
	_pin_button.set_pressed_no_signal(pinned)


func _update_shown() -> void:
	var shown: bool = not _is_collapsed and (_is_pinned or _has_selection())
	if shown == _is_shown:
		return
	_is_shown = shown
	UiSpring.slide_panel(_panel, shown, SIDE_RIGHT)
	_reopen_button.visible = not shown
	shown_changed.emit(shown)


## The tab at the edge: with a selection it shows that, without one the panel stays until it is closed.
func _on_edge_tab_pressed() -> void:
	if _has_selection():
		set_collapsed(false)
	else:
		set_pinned(true)


func _on_close_pressed() -> void:
	if _has_selection():
		set_collapsed(true)
	else:
		set_pinned(false)


## As high as its content, up to the free space. What does not fit is in the pin list, which scrolls.
func _fit_height() -> void:
	var fixed_px: float = (
		_panel.get_combined_minimum_size().y - _pin_scroll.get_combined_minimum_size().y - _specs_scroll.custom_minimum_size.y
	)
	var free_px: float = get_viewport_rect().size.y - offset_top + offset_bottom
	var room_px: float = maxf(floorf(free_px - fixed_px), 0.0)
	var pins_px: float = _pin_list_container.get_combined_minimum_size().y if _pin_scroll.visible else 0.0
	# The data sheet comes first, but some pins always stay in sight
	_specs_scroll.custom_minimum_size.y = clampf(
		_specs_card.get_combined_minimum_size().y, 0.0,
		maxf(room_px - minf(pins_px, MIN_PIN_LIST_PX), 0.0)
	)
	_pin_scroll.custom_minimum_size.y = clampf(pins_px, 0.0, room_px - _specs_scroll.custom_minimum_size.y)
	_panel.offset_bottom = 0.0


func toggle_collapsed() -> void:
	set_collapsed(not _is_collapsed)


func set_selected_component(instance: ComponentInstance) -> void:
	if instance != null and (not is_instance_valid(instance) or instance.is_ghost):
		instance = null
	_selected = instance
	_highlighted_pin_id = ""
	_refresh_all()
	_update_shown()


func set_selected_wire(wire: WireInstance) -> void:
	if wire != null and not is_instance_valid(wire):
		wire = null
	_selected_wire = wire
	_refresh_all()
	_update_shown()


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
	return _wiper.slider


func is_wiper_control_visible() -> bool:
	return _is_section_visible(_wiper.row)


func get_temperature_slider() -> HSlider:
	return _temperature.slider


func get_temperature_text() -> String:
	return _temperature.value_label.text


func is_temperature_control_visible() -> bool:
	return _is_section_visible(_temperature.row)


func get_distance_slider() -> HSlider:
	return _distance.slider


func get_distance_text() -> String:
	return _distance.value_label.text


func is_distance_control_visible() -> bool:
	return _is_section_visible(_distance.row)


func get_light_slider() -> HSlider:
	return _light.slider


func get_light_text() -> String:
	return _light.value_label.text


func is_light_control_visible() -> bool:
	return _is_section_visible(_light.row)


func get_joystick_pad() -> JoystickPad:
	return _joystick_pad


func get_joystick_center_button() -> Button:
	return _joystick_center_button


func get_joystick_press_button() -> Button:
	return _joystick_press_button


func is_joystick_control_visible() -> bool:
	return _is_section_visible(_joystick_section)


func get_motion_trigger_button() -> Button:
	return _pir_trigger_button if _pir_trigger_button != null and is_instance_valid(_pir_trigger_button) else null


func get_motion_hold_button() -> Button:
	return _pir_hold_button if _pir_hold_button != null and is_instance_valid(_pir_hold_button) else null


func is_motion_control_visible() -> bool:
	return _pir_section != null and is_instance_valid(_pir_section) and _is_section_visible(_pir_section)


## Programmatic / headless helpers for lazy-mounted sections and new interactive parts.
func get_active_lazy_section_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	for key: StringName in _lazy_sections:
		if is_instance_valid(_lazy_sections[key]):
			keys.append(key)
	return keys


func get_node_count() -> int:
	return find_children("*", "", true, false).size()


func is_rotary_encoder_control_visible() -> bool:
	return _rotary_section != null and is_instance_valid(_rotary_section) and _is_section_visible(_rotary_section)


func get_rotary_step_button(delta: int) -> Button:
	var btn: Variant = _rotary_step_buttons.get(delta, null)
	return btn as Button if btn != null and is_instance_valid(btn) else null


func get_rotary_sw_button() -> Button:
	return _rotary_sw_button if _rotary_sw_button != null and is_instance_valid(_rotary_sw_button) else null


func trigger_rotary_step(steps: int) -> bool:
	var sel: ComponentInstance = get_selected_component()
	if sel == null or not sel.is_rotary_encoder() or not _editing_locked or steps == 0:
		return false
	_send_live_inputs({ RotaryEncoderBehavior.STEP_INPUT: float(steps) })
	return true


func trigger_rotary_sw(pressed: bool) -> bool:
	var sel: ComponentInstance = get_selected_component()
	if sel == null or not sel.is_rotary_encoder() or not _editing_locked:
		return false
	_send_live_inputs({ RotaryEncoderBehavior.SW_INPUT: float(pressed) })
	return true


func is_keypad_control_visible() -> bool:
	return _keypad_section != null and is_instance_valid(_keypad_section) and _is_section_visible(_keypad_section)


func get_keypad_button(key_label: String) -> Button:
	var btn: Variant = _keypad_buttons.get(key_label.strip_edges().to_upper(), null)
	return btn as Button if btn != null and is_instance_valid(btn) else null


func trigger_keypad_press(key_label: String) -> bool:
	var sel: ComponentInstance = get_selected_component()
	if sel == null or not sel.is_keypad_4x4() or not _editing_locked:
		return false
	if Keypad4x4Behavior.key_index(key_label) < 0:
		return false
	_send_live_inputs({ Keypad4x4Behavior.PRESS_KEY_INPUT: key_label })
	return true


func trigger_keypad_release(key_label: String = "") -> bool:
	var sel: ComponentInstance = get_selected_component()
	if sel == null or not sel.is_keypad_4x4() or not _editing_locked:
		return false
	_send_live_inputs({ Keypad4x4Behavior.RELEASE_KEY_INPUT: key_label })
	return true


func is_dht22_control_visible() -> bool:
	return _dht22_section != null and is_instance_valid(_dht22_section) and _is_section_visible(_dht22_section)


func get_dht22_temperature_slider() -> HSlider:
	return _dht22_temp_slider if _dht22_temp_slider != null and is_instance_valid(_dht22_temp_slider) else null


func get_dht22_humidity_slider() -> HSlider:
	return _dht22_hum_slider if _dht22_hum_slider != null and is_instance_valid(_dht22_hum_slider) else null


func get_dht22_temperature_text() -> String:
	return _dht22_temp_label.text if _dht22_temp_label != null and is_instance_valid(_dht22_temp_label) else ""


func get_dht22_humidity_text() -> String:
	return _dht22_hum_label.text if _dht22_hum_label != null and is_instance_valid(_dht22_hum_label) else ""


func get_dht22_preset_button(preset_name: String) -> Button:
	var btn: Variant = _dht22_preset_buttons.get(preset_name, null)
	return btn as Button if btn != null and is_instance_valid(btn) else null


func is_mpu6050_control_visible() -> bool:
	return _mpu6050_section != null and is_instance_valid(_mpu6050_section) and _is_section_visible(_mpu6050_section)


func get_mpu6050_slider(axis: String) -> HSlider:
	var slider: Variant = _mpu6050_sliders.get(axis, null)
	return slider as HSlider if slider != null and is_instance_valid(slider) else null


func get_mpu6050_level_button() -> Button:
	return _mpu6050_level_button if _mpu6050_level_button != null and is_instance_valid(_mpu6050_level_button) else null


func get_mpu6050_shake_button() -> Button:
	return _mpu6050_shake_button if _mpu6050_shake_button != null and is_instance_valid(_mpu6050_shake_button) else null


func trigger_mpu6050_orientation(pitch_deg: float, roll_deg: float) -> bool:
	var sel: ComponentInstance = get_selected_component()
	if sel == null or not sel.is_mpu6050() or not _editing_locked:
		return false
	_send_live_inputs({
		Mpu6050Behavior.PITCH_INPUT: pitch_deg,
		Mpu6050Behavior.ROLL_INPUT: roll_deg,
	})
	return true


func trigger_mpu6050_gyro(gx: float, gy: float, gz: float) -> bool:
	var sel: ComponentInstance = get_selected_component()
	if sel == null or not sel.is_mpu6050() or not _editing_locked:
		return false
	_send_live_inputs({
		Mpu6050Behavior.GYRO_X_INPUT: gx,
		Mpu6050Behavior.GYRO_Y_INPUT: gy,
		Mpu6050Behavior.GYRO_Z_INPUT: gz,
	})
	return true


func trigger_mpu6050_shake() -> bool:
	var sel: ComponentInstance = get_selected_component()
	if sel == null or not sel.is_mpu6050() or not _editing_locked:
		return false
	_send_live_inputs({ Mpu6050Behavior.SHAKE_INPUT: 1.0 })
	return true


func is_servo_status_visible() -> bool:
	return _is_section_visible(_servo_section)


func get_servo_angle_text() -> String:
	return _get_readout_text(_servo_section, "ServoAngleLabel")


func get_servo_power_text() -> String:
	return _get_readout_text(_servo_section, "ServoPowerLabel")


func get_resistance_section() -> InspectorResistanceSection:
	return _resistance


func get_capacitance_section() -> InspectorCapacitanceSection:
	return _capacitance


## Live voltage of a selected capacitor, or "" while it is not shown.
func get_capacitor_voltage_text() -> String:
	return _get_readout_text(_capacitor_section, "CapacitorVoltageLabel") if _capacitor_section.visible else ""


## What the Inspector says about a selected transistor, relay, motor, joystick, motion sensor, rotary encoder,
## keypad or bench power supply, by the names of get_readouts(). "" while it is not shown.
func get_live_readout_text(label_name: String) -> String:
	for section: VBoxContainer in [
		_transistor_section, _relay_section, _motor_section, _driver_section, _uln2003_section, _stepper_section,
		_supply_section, _joystick_section, _pir_section, _rotary_section, _keypad_section,
		_dht22_section, _mpu6050_section,
	]:
		if section != null and is_instance_valid(section) and section.visible and _readout_sections.has(section):
			if (_readout_sections[section] as Dictionary).has(label_name):
				return _get_readout_text(section, label_name)
	return ""


func is_l298n_driver_status_visible() -> bool:
	return _driver_section != null and is_instance_valid(_driver_section) and _is_section_visible(_driver_section)


func is_uln2003_driver_status_visible() -> bool:
	return _uln2003_section != null and is_instance_valid(_uln2003_section) and _is_section_visible(_uln2003_section)


func is_stepper_status_visible() -> bool:
	return _stepper_section != null and is_instance_valid(_stepper_section) and _is_section_visible(_stepper_section)


## Temperature and state of the selected part, or "" while nothing is simulated.
func get_thermal_text() -> String:
	return _thermal_label.text if _is_section_visible(_thermal_section) else ""


## `source` gets an instance_id and returns ThermalModel.get_state(). An empty Callable hides the temperature.
func set_thermal_source(source: Callable) -> void:
	_thermal_source = source
	refresh_temperature()


## Cheap enough to call every frame.
func refresh_temperature() -> void:
	var sel: ComponentInstance = get_selected_component()
	if _thermal_section == null or sel == null:
		return
	var is_shown: bool = _thermal_source.is_valid() and not sel.component_data.specs.is_empty()
	if is_shown:
		var state: Dictionary = _thermal_source.call(sel.instance_id)
		var texts: Dictionary = {
			ThermalModel.Stage.NORMAL: tr("Heating up") if state["overheat_ratio"] > 1.0 else tr("Normal"),
			ThermalModel.Stage.OVERHEATING: tr("Overheating"),
			ThermalModel.Stage.BURNED_OUT: tr("Burned out"),
		}
		var text: String = "%.0f °C · %s" % [state["temperature_c"], texts[state["stage"]]]
		if text != _thermal_label.text:
			_thermal_label.text = text
			_thermal_label.add_theme_color_override(
				"font_color", ThemeBuilder.TEXT_PRIMARY if text.ends_with(tr("Normal")) else ThemeBuilder.TERRACOTTA
			)
	_thermal_section.visible = is_shown


## The output switch of a selected bench power supply.
func get_supply_output_button() -> CheckButton:
	return _supply_output.button


func get_supply_voltage_section() -> InspectorSettingSection:
	return _supply_voltage


func get_supply_current_section() -> InspectorSettingSection:
	return _supply_current


func is_supply_control_visible() -> bool:
	return _is_section_visible(_supply_voltage.row)


func get_switch_button() -> CheckButton:
	return _switch.button


func is_switch_control_visible() -> bool:
	return _is_section_visible(_switch.row)


func get_i2c_address_selector() -> OptionButton:
	return _i2c_address.selector if _i2c_address != null else null


func is_i2c_address_control_visible() -> bool:
	return _i2c_address != null and _is_section_visible(_i2c_address.row)


func get_usb_power_button() -> CheckButton:
	return _usb_power.button


func is_usb_power_control_visible() -> bool:
	return _is_section_visible(_usb_power.row)


## The switch for BOOT0 (0) or BOOT1 (1).
func get_boot_jumper_button(index: int) -> CheckButton:
	return _boot_jumpers[index].button


func is_boot_jumper_control_visible() -> bool:
	return _is_section_visible(_boot_jumpers[0].row)


## How the selected board is powered right now.
func get_board_power_text() -> String:
	return _get_readout_text(_power_section, "BoardPowerLabel")


func get_wire_bends() -> InspectorWireBends:
	return _wire_bends


## Shows the live state of the selected part, such as the horn angle of a servo or the voltage of a capacitor. Cheap enough to call
## every frame.
func refresh_live_readouts() -> void:
	var sel: ComponentInstance = get_selected_component()
	if _servo_section == null or sel == null:
		return
	refresh_temperature()
	if sel.is_servo():
		_refresh_readouts(sel, _servo_section)
	elif sel.get_behavior() is TransistorBehavior and _transistor_section != null:
		_refresh_readouts(sel, _transistor_section)
	elif sel.get_behavior() is RelayBehavior and _relay_section != null:
		_refresh_readouts(sel, _relay_section)
	elif sel.is_dc_motor() and _motor_section != null:
		_refresh_readouts(sel, _motor_section)
	elif sel.is_l298n_driver() and _driver_section != null:
		_refresh_readouts(sel, _driver_section)
	elif sel.is_uln2003_driver() and _uln2003_section != null:
		_refresh_readouts(sel, _uln2003_section)
	elif sel.is_stepper_28byj48() and _stepper_section != null:
		_refresh_readouts(sel, _stepper_section)
	elif sel.get_behavior() is CapacitorBehavior:
		_refresh_readouts(sel, _capacitor_section)
	elif sel.is_lab_supply():
		_refresh_readouts(sel, _supply_section)
		_refresh_supply_badge()
	elif sel.is_joystick():
		_refresh_readouts(sel, _joystick_section)
		_refresh_live_controls()
	elif sel.is_pir() and _pir_section != null:
		_refresh_readouts(sel, _pir_section)
		_refresh_live_controls()
	elif sel.is_rotary_encoder() and _rotary_section != null:
		_refresh_readouts(sel, _rotary_section)
		_refresh_live_controls()
	elif sel.is_keypad_4x4() and _keypad_section != null:
		_refresh_readouts(sel, _keypad_section)
		_refresh_live_controls()
	elif sel.is_dht22() and _dht22_section != null:
		_refresh_readouts(sel, _dht22_section)
		_refresh_dht22_controls(sel)
	elif sel.is_mpu6050() and _mpu6050_section != null:
		_refresh_readouts(sel, _mpu6050_section)
		_refresh_live_controls()
	elif sel.is_mcu_board():
		_refresh_readouts(sel, _power_section)


## Shows on the card of the selected part what the simulation has found wrong with it.
func set_compatibility_warnings(warnings: Array[Dictionary]) -> void:
	_compatibility_warnings = warnings
	_refresh_specs_warnings()


func _refresh_specs_warnings() -> void:
	var sel: ComponentInstance = get_selected_component()
	if sel == null:
		return
	_specs_card.show_warnings(_compatibility_warnings.filter(
		func(warning: Dictionary) -> bool: return warning["instance_id"] == sel.instance_id
	))


func get_specs_card() -> InspectorSpecsCard:
	return _specs_card


func is_specs_card_visible() -> bool:
	return _is_section_visible(_specs_section)


## The card with the data sheet, right below the name of the part.
func _build_specs_section() -> void:
	_specs_section = _add_section(_selected_content, "SpecsSection")
	_specs_section.visible = false
	_specs_scroll = ScrollContainer.new()
	_specs_scroll.name = "SpecsScroll"
	_specs_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_section_body(_specs_section).add_child(_specs_scroll)
	_specs_card = InspectorSpecsCard.new()
	_specs_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_specs_scroll.add_child(_specs_card)
	_specs_card.minimum_size_changed.connect(_fit_height, CONNECT_DEFERRED)
	_specs_card.eeprom_clear_requested.connect(
		func(board: ComponentInstance) -> void: eeprom_clear_requested.emit(board)
	)


func _refresh_specs(sel: ComponentInstance) -> void:
	if is_instance_valid(_specs_board) and _specs_board != sel:
		_specs_board.eeprom_changed.disconnect(_specs_card.refresh_eeprom)
		_specs_board.memory_usage_changed.disconnect(_on_memory_usage_changed)
	if _specs_board != sel:
		_specs_scroll.scroll_vertical = 0
		_specs_board = sel
		sel.eeprom_changed.connect(_specs_card.refresh_eeprom)
		sel.memory_usage_changed.connect(_on_memory_usage_changed)
	_specs_section.visible = _specs_card.show_part(sel)
	_specs_card.show_memory(sel.get_memory_usage())
	_refresh_specs_warnings()


func _on_memory_usage_changed() -> void:
	_specs_card.show_memory(_specs_board.get_memory_usage())


func is_perfboard_summary_visible() -> bool:
	return _is_section_visible(_perfboard_section)


func get_perfboard_grid_text() -> String:
	return _get_readout_text(_perfboard_section, "PerfboardGridLabel")


func get_perfboard_side_text() -> String:
	return _get_readout_text(_perfboard_section, "PerfboardSideLabel")


func get_flip_button() -> Button:
	return _flip_button


func get_soldered_pads_text() -> String:
	return _get_readout_text(_perfboard_section, "SolderedPadsLabel")


func get_solder_bridges_text() -> String:
	return _get_readout_text(_perfboard_section, "SolderBridgesLabel")


func get_clear_solder_button() -> Button:
	return _clear_solder_button


func get_edit_code_button() -> Button:
	return _edit_code_button


func _is_section_visible(section: VBoxContainer) -> bool:
	return _selected_content != null and _selected_content.visible and section.visible


func _get_readout_text(section: VBoxContainer, label_name: String) -> String:
	return ((_readout_sections[section] as Dictionary)[label_name] as Label).text


## Fills in the labels that the part's behavior has a text for. A section without any is hidden.
func _refresh_readouts(sel: ComponentInstance, section: VBoxContainer) -> void:
	var texts: Dictionary = sel.get_behavior().get_readouts()
	var labels: Dictionary = _readout_sections[section]
	var has_text: bool = false
	for label_name: String in labels:
		if texts.has(label_name):
			has_text = true
			(labels[label_name] as Label).text = texts[label_name]
	section.visible = has_text


## Everything that depends on the kind of part. Boards with a pad or hole grid show a summary of it
## instead of the pin list.
func _refresh_part_sections(sel: ComponentInstance) -> void:
	if _pins_section == null:
		return
	_sync_lazy_sections(sel)
	for section: VBoxContainer in _readout_sections:
		if is_instance_valid(section):
			_refresh_readouts(sel, section)
	_refresh_supply_badge()
	refresh_temperature()
	for edit_section: InspectorEditSection in _edit_sections:
		edit_section.refresh(sel.get_behavior())
	for part: Control in [_pins_section, _pins_header, _pin_scroll]:
		part.visible = not sel.has_pin_grid()
	_refresh_mount_section(sel)
	_panel_mount.refresh(sel)
	_refresh_specs(sel)
	_apply_editing_lock()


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
	_refresh_part_sections(sel)
	var pos_mm: Vector3 = sel.get_position_mm()
	_updating_component_ui = true
	if _pos_x_spin != null:
		_pos_x_spin.set_value_no_signal(pos_mm.x)
	if _pos_z_spin != null:
		_pos_z_spin.set_value_no_signal(pos_mm.z)
	if _rot_y_spin != null:
		_rot_y_spin.set_value_no_signal(sel.get_rotation_deg())
	_updating_component_ui = false
	if _elevation_label != null:
		var surface_tag: String = tr("ESD Mat") if WorkbenchBuilder.is_on_esd_mat(pos_mm.x, pos_mm.z) else tr("Tabletop")
		if sel.is_mounted():
			surface_tag = tr("On Board")
		_elevation_label.text = tr("%.1f mm (%s)") % [pos_mm.y, surface_tag]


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
	# Tab at the right edge of the window while the panel is hidden
	_reopen_button = Button.new()
	_reopen_button.name = "ExpandInspectorButton"
	_reopen_button.icon = IconFactory.make_icon(IconFactory.PREVIOUS, 14)
	_reopen_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reopen_button.tooltip_text = tr("Inspector: opens by itself when you select a part or wire")
	_bind_loc(_reopen_button, "Inspector: opens by itself when you select a part or wire", "tooltip_text")
	_reopen_button.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_edge_tab(_reopen_button)
	_reopen_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_reopen_button.offset_right = RIGHT_MARGIN_PX
	_reopen_button.offset_left = RIGHT_MARGIN_PX - HudLayout.EDGE_TAB_PX.x
	_reopen_button.offset_top = TAB_TOP_PX
	_reopen_button.offset_bottom = TAB_TOP_PX + HudLayout.EDGE_TAB_PX.y
	_reopen_button.pressed.connect(_on_edge_tab_pressed)
	add_child(_reopen_button)

	# The panel itself
	_panel = PanelContainer.new()
	_panel.name = "InspectorPanelContainer"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.mouse_force_pass_scroll_events = false
	_panel.visible = false
	_panel.add_theme_stylebox_override("panel", ThemeBuilder.make_panel_frame())
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.name = "InspectorVBox"
	vbox.add_theme_constant_override("separation", 0)
	_panel.add_child(vbox)
	vbox.minimum_size_changed.connect(_fit_height, CONNECT_DEFERRED)

	var header: HBoxContainer = ThemeBuilder.add_panel_header(
		vbox, "InspectorHeader", "InspectorTitle", tr("Inspector")
	)
	var inspector_title := header.get_node("InspectorTitle") as Label
	inspector_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bind_loc(inspector_title, "Inspector")

	_pin_button = Button.new()
	_pin_button.name = "PinInspectorButton"
	_pin_button.icon = IconFactory.make_icon(IconFactory.PIN, 13)
	_pin_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pin_button.toggle_mode = true
	_pin_button.tooltip_text = tr("Keep the Inspector open when nothing is selected")
	_bind_loc(_pin_button, "Keep the Inspector open when nothing is selected", "tooltip_text")
	_pin_button.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_header_button(_pin_button)
	_pin_button.toggled.connect(set_pinned)
	header.add_child(_pin_button)
	_collapse_button = Button.new()
	_collapse_button.name = "CollapseInspectorButton"
	_collapse_button.text = "»"
	_collapse_button.tooltip_text = tr("Close the Inspector")
	_bind_loc(_collapse_button, "Close the Inspector", "tooltip_text")
	_collapse_button.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_header_button(_collapse_button)
	_collapse_button.pressed.connect(_on_close_pressed)
	header.add_child(_collapse_button)

	# Empty-state view (shown when nothing is selected)
	var empty_center := CenterContainer.new()
	empty_center.name = "EmptyStateContainer"
	empty_center.custom_minimum_size.y = 120.0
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
	empty_title.text = tr("No selection")
	_bind_loc(empty_title, "No selection")
	empty_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_title.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_NAME_FONT_SIZE)
	empty_box.add_child(empty_title)

	var empty_hint := Label.new()
	empty_hint.name = "EmptyHintLabel"
	empty_hint.text = tr("Click a part or wire")
	_bind_loc(empty_hint, "Click a part or wire")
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
	_color_swatch.custom_minimum_size = Vector2(4.0, 34.0)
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
	_category_label.add_theme_color_override("font_color", ThemeBuilder.ACCENT_TEXT)
	id_col.add_child(_category_label)

	_build_specs_section()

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

	_thermal_section = _add_section(_selected_content, "ThermalStatus")
	_thermal_section.visible = false
	_thermal_label = _add_property_row(_section_body(_thermal_section), "Temperature", "ThermalLabel")

	_build_supply_sections()
	_wiper = _add_value_section(
		PotentiometerBehavior.WIPER, "Wiper", "Wiper Position",
		"0% = wiper at PIN_1, 100% = wiper at PIN_3 (adjustable while simulating)", 1.0, 100.0
	)
	_temperature = _add_value_section(
		TemperatureSensorBehavior.TEMPERATURE, "Temperature", "Temperature (°C)",
		"Temperature at the sensor (adjustable while simulating)", TEMPERATURE_STEP_C
	)
	_distance = _add_value_section(
		DistanceSensorBehavior.DISTANCE, "Distance", "Distance (cm)",
		"Distance to the target in front of the sensor (adjustable while simulating)", DISTANCE_STEP_CM
	)
	_light = _add_value_section(
		LdrBehavior.LIGHT, "Light", "Light Level",
		"0% = dark, 50% = room light, 100% = bright (adjustable while simulating)", 1.0, 100.0
	)
	_build_joystick_section()
	_resistance = InspectorResistanceSection.new.callv(
		_make_quantity_section(ResistorBehavior.RESISTANCE, "Resistance", "Resistance", "1 Ω to 10 MΩ (adjustable while simulating)")
	)
	_register_edit_section(_resistance)
	_capacitance = InspectorCapacitanceSection.new.callv(_make_quantity_section(
		CapacitorBehavior.CAPACITANCE, "Capacitance", "Capacitance",
		"Electrolytic: 1 µF to 10,000 µF. Ceramic: 10 pF to 10 µF (adjustable while simulating)"
	))
	_register_edit_section(_capacitance)
	_capacitor_section = _add_readout_section("CapacitorStatus", { "CapacitorVoltageLabel": "Voltage (V_c)" })
	_switch = _add_toggle_section(
		ToggleSwitchBehavior.SWITCH_ON, _add_section(_selected_content, "SwitchState"), "SwitchButton",
		"Switch", "Turn the switch on or off. Clicking it while simulating does the same."
	)
	_power_section = _add_readout_section("BoardPower", { "BoardPowerLabel": "Powered By" })
	_usb_power = _add_toggle_section(
		McuBoardBehavior.USB_POWER, _power_section, "UsbPowerButton", "USB Power",
		"Power the board from USB. When off, only a board with a VIN input can run, from a supply on VIN and GND."
	)
	var jumpers: VBoxContainer = _add_section(_selected_content, "BootJumpers")
	for i: int in BluePillBehavior.JUMPERS.size():
		var tip: String = tr("Position of the BOOT%d jumper. The board reads it when it starts or is reset.") % i
		_boot_jumpers.append(_add_toggle_section(
			BluePillBehavior.JUMPERS[i], jumpers, "Boot%dButton" % i, "BOOT%d = 1" % i, tip, false
		))
	_servo_section = _add_readout_section("ServoStatus", {
		"ServoAngleLabel": "Horn Angle", "ServoPowerLabel": "Servo Power",
	})
	_build_perfboard_summary()
	_breadboard_section = _add_readout_section("BreadboardSummary", {
		"BreadboardHolesLabel": "Tie Points",
		"BreadboardStripsLabel": "Columns",
		"BreadboardRailsLabel": "Power Rails",
		"BreadboardPartsLabel": "Mounted Parts",
	})
	_build_mount_section()
	_build_panel_mount_section()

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
	pins_title.text = tr("Pins")
	_bind_loc(pins_title, "Pins")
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
	_pin_list_container.minimum_size_changed.connect(_fit_height, CONNECT_DEFERRED)

	_build_wire_ui(vbox)


## The pad with the readouts and buttons beside it, so that it takes little height.
func _build_joystick_section() -> void:
	_joystick_section = _add_readout_section("JoystickControl", {
		"JoystickXLabel": tr("X"), "JoystickYLabel": tr("Y"), "JoystickSwitchLabel": tr("SW"),
	})
	var body: VBoxContainer = _section_body(_joystick_section)
	var rows: Array[Node] = body.get_children()
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	body.add_child(columns)
	_joystick_pad = JoystickPad.new()
	_joystick_pad.moved.connect(func(stick: Vector2) -> void:
		_send_live_inputs({ JoystickBehavior.AXIS_X: stick.x, JoystickBehavior.AXIS_Y: stick.y }))
	columns.add_child(_joystick_pad)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", ROW_SPACING_PX)
	columns.add_child(column)
	for row: Node in rows:
		row.reparent(column, false)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	column.add_child(buttons)
	_joystick_center_button = _make_action_button("JoystickCenterButton", "Center", "")
	_joystick_center_button.pressed.connect(func() -> void:
		_send_live_inputs({ JoystickBehavior.AXIS_X: JoystickBehavior.CENTER, JoystickBehavior.AXIS_Y: JoystickBehavior.CENTER }))
	buttons.add_child(_joystick_center_button)
	_joystick_press_button = _make_action_button("JoystickPressButton", "Press SW", "")
	_joystick_press_button.toggle_mode = true
	_joystick_press_button.toggled.connect(func(is_on: bool) -> void:
		_send_live_inputs({ JoystickBehavior.PRESSED: float(is_on) }))
	buttons.add_child(_joystick_press_button)


func _build_pir_section() -> VBoxContainer:
	_pir_section = _add_lazy_readout_section("MotionControl", { "PirStatusLabel": "Motion" })
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	_section_body(_pir_section).add_child(buttons)
	_pir_trigger_button = _make_action_button("MotionTriggerButton", "Trigger Motion", "", false, false)
	_pir_trigger_button.text = tr("Trigger Motion")
	_pir_trigger_button.pressed.connect(func() -> void: _send_live_inputs({ PirBehavior.TRIGGER: 1.0 }))
	buttons.add_child(_pir_trigger_button)
	_pir_hold_button = _make_action_button("MotionHoldButton", "Hold Motion", "", false, false)
	_pir_hold_button.text = tr("Hold Motion")
	_pir_hold_button.toggle_mode = true
	_pir_hold_button.toggled.connect(func(is_on: bool) -> void: _send_live_inputs({ PirBehavior.HOLD: float(is_on) }))
	buttons.add_child(_pir_hold_button)
	return _pir_section


func _build_rotary_section() -> VBoxContainer:
	_rotary_section = _add_lazy_readout_section("RotaryEncoderControl", {
		"RotaryDetentLabel": "Detent",
		"RotaryPhaseLabel": "Phase",
	})
	var body: VBoxContainer = _section_body(_rotary_section)
	var step_row := HBoxContainer.new()
	step_row.name = "RotaryStepRow"
	step_row.add_theme_constant_override("separation", 4)
	body.add_child(step_row)
	_rotary_step_buttons.clear()
	var step_specs: Array[Array] = [
		[-5, "RotaryStepM5Button", "-5"],
		[-1, "RotaryStepM1Button", "-1"],
		[1, "RotaryStepP1Button", "+1"],
		[5, "RotaryStepP5Button", "+5"],
	]
	for spec: Array in step_specs:
		var delta: int = int(spec[0])
		var btn: Button = _make_action_button(String(spec[1]), String(spec[2]), "", false, false)
		ThemeBuilder.apply_compact_button(btn, 4, 2, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
		btn.pressed.connect(func() -> void: _send_live_inputs({ RotaryEncoderBehavior.STEP_INPUT: float(delta) }))
		step_row.add_child(btn)
		_rotary_step_buttons[delta] = btn
	_rotary_sw_button = _make_action_button("RotarySwButton", "Press SW", "", false, false)
	_rotary_sw_button.text = tr("Press SW")
	_rotary_sw_button.toggle_mode = true
	_rotary_sw_button.toggled.connect(func(is_on: bool) -> void:
		_send_live_inputs({ RotaryEncoderBehavior.SW_INPUT: float(is_on) }))
	body.add_child(_rotary_sw_button)
	return _rotary_section


func _build_keypad_section() -> VBoxContainer:
	_keypad_section = _add_lazy_readout_section("KeypadControl", {
		"KeypadActiveLabel": "Active Keys",
	})
	var grid := GridContainer.new()
	grid.name = "KeypadGrid"
	grid.columns = Keypad4x4Behavior.COLS
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_section_body(_keypad_section).add_child(grid)
	_keypad_buttons.clear()
	_keypad_down_handled.clear()
	for i: int in Keypad4x4Behavior.KEY_COUNT:
		var key_label: String = Keypad4x4Behavior.KEY_LABELS[i]
		var btn: Button = _make_action_button("KeypadKeyButton_%d" % i, key_label, "", false, false)
		btn.custom_minimum_size = Vector2(0.0, 26.0)
		ThemeBuilder.apply_compact_button(btn, 4, 2, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
		btn.button_down.connect(func() -> void:
			_keypad_down_handled[key_label] = true
			_send_live_inputs({ Keypad4x4Behavior.PRESS_KEY_INPUT: key_label }))
		btn.button_up.connect(func() -> void:
			_send_live_inputs({ Keypad4x4Behavior.RELEASE_SOFT_INPUT: key_label }))
		btn.pressed.connect(func() -> void:
			if bool(_keypad_down_handled.get(key_label, false)):
				_keypad_down_handled.erase(key_label)
				return
			_send_live_inputs({ Keypad4x4Behavior.TAP_KEY_INPUT: key_label }))
		grid.add_child(btn)
		_keypad_buttons[key_label] = btn
	return _keypad_section


func _build_dht22_section() -> VBoxContainer:
	_dht22_section = _add_lazy_readout_section("Dht22Control", {
		"Dht22StatusLabel": "Sensor State",
	})
	var body: VBoxContainer = _section_body(_dht22_section)
	var key_labels: Dictionary = _dht22_section.get_meta(&"lazy_key_labels", {}) as Dictionary

	# Temperature slider (-40.0 to +80.0 C)
	var temp_hdr := HBoxContainer.new()
	body.add_child(temp_hdr)
	var temp_title := Label.new()
	temp_title.text = tr("Temperature (°C)")
	temp_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	temp_title.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	temp_title.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	temp_hdr.add_child(temp_title)
	key_labels[temp_title] = "Temperature (°C)"
	_dht22_temp_label = Label.new()
	_dht22_temp_label.name = "Dht22TemperatureValueLabel"
	_style_readout(_dht22_temp_label)
	temp_hdr.add_child(_dht22_temp_label)

	_dht22_temp_slider = HSlider.new()
	_dht22_temp_slider.name = "Dht22TemperatureSlider"
	_dht22_temp_slider.min_value = Dht22Behavior.MIN_TEMP_C
	_dht22_temp_slider.max_value = Dht22Behavior.MAX_TEMP_C
	_dht22_temp_slider.step = TEMPERATURE_STEP_C
	_dht22_temp_slider.focus_mode = Control.FOCUS_NONE
	_dht22_temp_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dht22_temp_slider.tooltip_text = tr("Ambient temperature at the DHT22 sensor (-40 to +80 °C)")
	_dht22_temp_slider.value_changed.connect(func(v: float) -> void:
		var sel: ComponentInstance = get_selected_component()
		if sel != null and sel.is_dht22():
			component_value_changed.emit(sel, Dht22Behavior.DHT_TEMPERATURE, snappedf(v, TEMPERATURE_STEP_C))
			_refresh_dht22_controls(sel))
	_dht22_temp_slider.drag_ended.connect(func(_changed: bool) -> void: edit_session_finished.emit())
	body.add_child(_dht22_temp_slider)

	# Humidity slider (0.0 to 100.0 % RH)
	var hum_hdr := HBoxContainer.new()
	body.add_child(hum_hdr)
	var hum_title := Label.new()
	hum_title.text = tr("Humidity (%)")
	hum_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hum_title.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	hum_title.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	hum_hdr.add_child(hum_title)
	key_labels[hum_title] = "Humidity (%)"
	_dht22_hum_label = Label.new()
	_dht22_hum_label.name = "Dht22HumidityValueLabel"
	_style_readout(_dht22_hum_label)
	hum_hdr.add_child(_dht22_hum_label)

	_dht22_hum_slider = HSlider.new()
	_dht22_hum_slider.name = "Dht22HumiditySlider"
	_dht22_hum_slider.min_value = Dht22Behavior.MIN_HUMIDITY_PCT
	_dht22_hum_slider.max_value = Dht22Behavior.MAX_HUMIDITY_PCT
	_dht22_hum_slider.step = 0.5
	_dht22_hum_slider.focus_mode = Control.FOCUS_NONE
	_dht22_hum_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dht22_hum_slider.tooltip_text = tr("Relative humidity at the DHT22 sensor (0 to 100 % RH)")
	_dht22_hum_slider.value_changed.connect(func(v: float) -> void:
		var sel: ComponentInstance = get_selected_component()
		if sel != null and sel.is_dht22():
			component_value_changed.emit(sel, Dht22Behavior.DHT_HUMIDITY, snappedf(v, 0.5))
			_refresh_dht22_controls(sel))
	_dht22_hum_slider.drag_ended.connect(func(_changed: bool) -> void: edit_session_finished.emit())
	body.add_child(_dht22_hum_slider)

	# Quick weather-station presets (Cold / Room / Tropical)
	var preset_row := HBoxContainer.new()
	preset_row.name = "Dht22PresetRow"
	preset_row.add_theme_constant_override("separation", 4)
	body.add_child(preset_row)
	_dht22_preset_buttons.clear()
	var presets: Array[Array] = [
		["Cold", "Dht22PresetColdButton", Dht22Behavior.PRESET_COLD],
		["Room", "Dht22PresetRoomButton", Dht22Behavior.PRESET_ROOM],
		["Tropical", "Dht22PresetTropicalButton", Dht22Behavior.PRESET_TROPICAL],
	]
	for spec: Array in presets:
		var preset_key: String = String(spec[0])
		var target_env: Vector2 = spec[2] as Vector2
		var btn: Button = _make_action_button(String(spec[1]), tr(preset_key), "", false, false)
		ThemeBuilder.apply_compact_button(btn, 4, 2, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
		btn.tooltip_text = "%.1f °C · %.0f %%" % [target_env.x, target_env.y]
		btn.pressed.connect(func() -> void:
			var sel: ComponentInstance = get_selected_component()
			if sel != null and sel.is_dht22():
				component_value_changed.emit(sel, Dht22Behavior.DHT_TEMPERATURE, target_env.x)
				component_value_changed.emit(sel, Dht22Behavior.DHT_HUMIDITY, target_env.y)
				edit_session_finished.emit()
				_refresh_dht22_controls(sel))
		preset_row.add_child(btn)
		_dht22_preset_buttons[preset_key] = btn

	_dht22_section.set_meta(&"lazy_key_labels", key_labels)
	return _dht22_section


func _refresh_dht22_controls(sel: ComponentInstance) -> void:
	if _dht22_section == null or not is_instance_valid(_dht22_section) or sel == null or not sel.is_dht22():
		return
	var dht := sel.get_behavior() as Dht22Behavior
	if _dht22_temp_slider != null and is_instance_valid(_dht22_temp_slider):
		var trng: Vector2 = dht.get_temp_range()
		_dht22_temp_slider.min_value = trng.x
		_dht22_temp_slider.max_value = trng.y
		_dht22_temp_slider.set_value_no_signal(dht.get_temperature_c())
	if _dht22_temp_label != null and is_instance_valid(_dht22_temp_label):
		_dht22_temp_label.text = dht.format_value(Dht22Behavior.DHT_TEMPERATURE)
	if _dht22_hum_slider != null and is_instance_valid(_dht22_hum_slider):
		var hrng: Vector2 = dht.get_humidity_range()
		_dht22_hum_slider.min_value = hrng.x
		_dht22_hum_slider.max_value = hrng.y
		_dht22_hum_slider.set_value_no_signal(dht.get_humidity_pct())
	if _dht22_hum_label != null and is_instance_valid(_dht22_hum_label):
		_dht22_hum_label.text = dht.format_value(Dht22Behavior.DHT_HUMIDITY)


func _build_mpu6050_section() -> VBoxContainer:
	_mpu6050_section = _add_lazy_readout_section("Mpu6050Control", {
		"MpuAddressLabel": "I2C Address",
		"MpuStateLabel": "Sensor State",
		"MpuAccelLabel": "Accel (g)",
	})
	var body: VBoxContainer = _section_body(_mpu6050_section)
	var key_labels: Dictionary = _mpu6050_section.get_meta(&"lazy_key_labels", {}) as Dictionary
	_mpu6050_sliders.clear()
	_mpu6050_value_labels.clear()

	var slider_specs: Array[Array] = [
		["pitch", "Pitch", Mpu6050Behavior.PITCH_INPUT, -90.0, 90.0, 1.0, "°"],
		["roll", "Roll", Mpu6050Behavior.ROLL_INPUT, -90.0, 90.0, 1.0, "°"],
		["gyro_x", "Gyro X", Mpu6050Behavior.GYRO_X_INPUT, -250.0, 250.0, 1.0, " °/s"],
		["gyro_y", "Gyro Y", Mpu6050Behavior.GYRO_Y_INPUT, -250.0, 250.0, 1.0, " °/s"],
		["gyro_z", "Gyro Z", Mpu6050Behavior.GYRO_Z_INPUT, -250.0, 250.0, 1.0, " °/s"],
	]
	for spec: Array in slider_specs:
		var axis_key: String = String(spec[0])
		var title_key: String = String(spec[1])
		var input_key: StringName = spec[2] as StringName
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		body.add_child(row)
		var lbl := Label.new()
		lbl.text = tr(title_key)
		lbl.custom_minimum_size.x = 46.0
		lbl.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
		lbl.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
		row.add_child(lbl)
		key_labels[lbl] = title_key

		var slider := HSlider.new()
		slider.name = "Mpu_%s_Slider" % axis_key
		slider.min_value = float(spec[3])
		slider.max_value = float(spec[4])
		slider.step = float(spec[5])
		slider.focus_mode = Control.FOCUS_NONE
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(func(v: float) -> void:
			_send_live_inputs({ input_key: v }))
		row.add_child(slider)
		_mpu6050_sliders[axis_key] = slider

		var val_lbl := Label.new()
		val_lbl.name = "Mpu_%s_ValueLabel" % axis_key
		val_lbl.custom_minimum_size.x = 58.0
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_style_readout(val_lbl)
		row.add_child(val_lbl)
		_mpu6050_value_labels[axis_key] = val_lbl

	var btn_row := HBoxContainer.new()
	btn_row.name = "MpuActionRow"
	btn_row.add_theme_constant_override("separation", 6)
	body.add_child(btn_row)
	_mpu6050_level_button = _make_action_button("MpuLevelButton", tr("Level (0°)"), "", false, false)
	_mpu6050_level_button.pressed.connect(func() -> void:
		_send_live_inputs({ Mpu6050Behavior.LEVEL_INPUT: 1.0 }))
	btn_row.add_child(_mpu6050_level_button)

	_mpu6050_shake_button = _make_action_button("MpuShakeButton", tr("Shake"), "", false, false)
	_mpu6050_shake_button.pressed.connect(func() -> void:
		_send_live_inputs({ Mpu6050Behavior.SHAKE_INPUT: 1.0 }))
	btn_row.add_child(_mpu6050_shake_button)

	_mpu6050_section.set_meta(&"lazy_key_labels", key_labels)
	return _mpu6050_section


func _add_lazy_readout_section(section_name: String, titles: Dictionary) -> VBoxContainer:
	var section: VBoxContainer = _add_section(_selected_content, section_name)
	section.visible = false
	var labels: Dictionary = {}
	var key_labels: Dictionary = {}
	for label_name: String in titles:
		var key_text: String = String(titles[label_name])
		var row: HBoxContainer = _add_labeled_row(_section_body(section), tr(key_text))
		var val_lbl := Label.new()
		val_lbl.name = label_name
		val_lbl.text = "-"
		val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_style_readout(val_lbl)
		row.add_child(val_lbl)
		labels[label_name] = val_lbl
		key_labels[row.get_child(0)] = key_text
	section.set_meta(&"lazy_key_labels", key_labels)
	_readout_sections[section] = labels
	return section


func _send_live_inputs(values: Dictionary) -> void:
	var sel: ComponentInstance = get_selected_component()
	if sel != null and _editing_locked:
		live_inputs_changed.emit(sel, values)
		if sel.is_mpu6050() and _mpu6050_section != null and is_instance_valid(_mpu6050_section):
			_refresh_readouts(sel, _mpu6050_section)
	_refresh_live_controls()


## The controls that only do something while simulating, which is when editing is locked.
func _refresh_live_controls() -> void:
	var sel: ComponentInstance = get_selected_component()
	if sel == null:
		return
	var hint: String = "" if _editing_locked else tr("Start the simulation (P) to use this")
	if sel.is_joystick():
		var joy_tips: Dictionary = {
			_joystick_center_button: tr("Let go of the stick"),
			_joystick_press_button: tr("Press the stick down, and click again to release it"),
		}
		for button: Button in joy_tips:
			button.disabled = not _editing_locked
			button.tooltip_text = joy_tips[button] if hint.is_empty() else hint
		_joystick_pad.set_locked(not _editing_locked)
		_joystick_pad.tooltip_text = tr("Drag to tilt the stick") if hint.is_empty() else hint
		var inputs: ComponentBehavior = sel.get_behavior()
		_joystick_pad.set_stick(Vector2(inputs.get_live_input(JoystickBehavior.AXIS_X), inputs.get_live_input(JoystickBehavior.AXIS_Y)))
		_joystick_press_button.set_pressed_no_signal(inputs.get_live_input(JoystickBehavior.PRESSED) >= 0.5)
	elif sel.is_pir() and _pir_section != null and is_instance_valid(_pir_section):
		var pir_tips: Dictionary = {
			_pir_trigger_button: tr("Something moves once. Clicking the lens does the same."),
			_pir_hold_button: tr("Something goes on moving until you switch this off"),
		}
		for button: Button in pir_tips:
			button.disabled = not _editing_locked
			button.tooltip_text = pir_tips[button] if hint.is_empty() else hint
		_pir_hold_button.set_pressed_no_signal(sel.get_behavior().get_live_input(PirBehavior.HOLD) >= 0.5)
	elif sel.is_rotary_encoder() and _rotary_section != null and is_instance_valid(_rotary_section):
		var step_tips: Dictionary = {
			-5: tr("Step 5 detents counter-clockwise (CCW)"),
			-1: tr("Step 1 detent counter-clockwise (CCW)"),
			1: tr("Step 1 detent clockwise (CW)"),
			5: tr("Step 5 detents clockwise (CW)"),
		}
		for delta: int in _rotary_step_buttons:
			var btn := _rotary_step_buttons[delta] as Button
			btn.disabled = not _editing_locked
			btn.tooltip_text = step_tips[delta] if hint.is_empty() else hint
		_rotary_sw_button.disabled = not _editing_locked
		_rotary_sw_button.tooltip_text = (
			tr("Press or release the encoder push button (SW to GND)") if hint.is_empty() else hint
		)
		_rotary_sw_button.set_pressed_no_signal(
			sel.get_behavior().get_live_input(RotaryEncoderBehavior.SW_INPUT) >= 0.5
		)
	elif sel.is_keypad_4x4() and _keypad_section != null and is_instance_valid(_keypad_section):
		for key_label: String in _keypad_buttons:
			var btn := _keypad_buttons[key_label] as Button
			btn.disabled = not _editing_locked
			btn.tooltip_text = (tr("Press key '%s'") % key_label) if hint.is_empty() else hint
	elif sel.is_dht22() and _dht22_section != null and is_instance_valid(_dht22_section):
		_refresh_dht22_controls(sel)
	elif sel.is_mpu6050() and _mpu6050_section != null and is_instance_valid(_mpu6050_section):
		var mpu := sel.get_behavior() as Mpu6050Behavior
		var axis_vals: Dictionary = {
			"pitch": [mpu.pitch_deg, "%+.0f°" % mpu.pitch_deg, tr("Tilt pitch angle (-90° to +90°)")],
			"roll": [mpu.roll_deg, "%+.0f°" % mpu.roll_deg, tr("Tilt roll angle (-90° to +90°)")],
			"gyro_x": [mpu.gyro_dps.x, "%+.0f °/s" % mpu.gyro_dps.x, tr("Gyroscope X angular rate (-250 to +250 °/s)")],
			"gyro_y": [mpu.gyro_dps.y, "%+.0f °/s" % mpu.gyro_dps.y, tr("Gyroscope Y angular rate (-250 to +250 °/s)")],
			"gyro_z": [mpu.gyro_dps.z, "%+.0f °/s" % mpu.gyro_dps.z, tr("Gyroscope Z angular rate (-250 to +250 °/s)")],
		}
		for axis_key: String in _mpu6050_sliders:
			var slider := _mpu6050_sliders[axis_key] as HSlider
			var info: Array = axis_vals[axis_key]
			slider.editable = _editing_locked
			slider.set_value_no_signal(float(info[0]))
			slider.tooltip_text = String(info[2]) if hint.is_empty() else hint
			var val_lbl := _mpu6050_value_labels[axis_key] as Label
			val_lbl.text = String(info[1])
		_mpu6050_level_button.disabled = not _editing_locked
		_mpu6050_level_button.tooltip_text = (
			tr("Reset pitch, roll, and angular rates to level (0°)") if hint.is_empty() else hint
		)
		_mpu6050_shake_button.disabled = not _editing_locked
		_mpu6050_shake_button.tooltip_text = (
			tr("Apply a brief linear acceleration shake impulse") if hint.is_empty() else hint
		)


func _build_supply_sections() -> void:
	_supply_output = _add_toggle_section(
		LabSupplyBehavior.OUTPUT, _add_section(_selected_content, "SupplyOutput"), "SupplyOutputButton", "Output",
		"Switch the output on or off. The OUT button on the power supply does the same while simulating."
	)
	_supply_section = _add_readout_section("SupplyStatus", {
		"SupplyModeLabel": "Mode", "SupplyVoltageLabel": "Voltage (V_out)", "SupplyCurrentLabel": "Current (I_out)",
		"SupplyPowerLabel": "Power",
	})
	_supply_mode_badge = _readout_sections[_supply_section]["SupplyModeLabel"]
	# As wide as its text, at the end of the row
	_supply_mode_badge.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	_supply_mode_badge.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_supply_mode_badge.tooltip_text = tr("CV: holds the set voltage. CC: holds the current limit, and the voltage drops.")
	_bind_loc(_supply_mode_badge, "CV: holds the set voltage. CC: holds the current limit, and the voltage drops.", "tooltip_text")
	_supply_mode_badge.mouse_filter = Control.MOUSE_FILTER_PASS
	_supply_voltage = _add_setting_section(
		LabSupplyBehavior.VOLTAGE, "SupplyVoltage", "Set Voltage", "0 to 30 V (adjustable while simulating)", "V",
		LabSupplyBehavior.VOLTAGE_STEP_V, 0.1, LabSupplyBehavior.VOLTAGE_PRESETS_V, true
	)
	_supply_current = _add_setting_section(
		LabSupplyBehavior.CURRENT_LIMIT, "SupplyCurrent", "Current Limit",
		"0.01 to 3 A (adjustable while simulating). The supply never gives more than this.", "A",
		LabSupplyBehavior.CURRENT_STEP_A, 0.01, LabSupplyBehavior.CURRENT_PRESETS_A, false
	)


## The color of the mode, the same as on the display of the supply.
func _refresh_supply_badge() -> void:
	var colors: Dictionary = {
		LabSupplyBehavior.MODE_CV: ThemeBuilder.SUCCESS, LabSupplyBehavior.MODE_CC: ThemeBuilder.TERRACOTTA,
	}
	var color: Color = colors.get(_supply_mode_badge.text, ThemeBuilder.TEXT_MUTED)
	if _supply_mode_badge.has_meta(&"color") and _supply_mode_badge.get_meta(&"color") == color:
		return
	_supply_mode_badge.set_meta(&"color", color)
	_supply_mode_badge.add_theme_color_override("font_color", Color.WHITE)
	_supply_mode_badge.add_theme_stylebox_override("normal", ThemeBuilder._make_box(color, color, 0, 8, 1))


## Adds the controls of an InspectorSettingSection. `node_prefix` names its nodes: SupplyVoltageSection, SupplyVoltageSpinBox,
## SupplyVoltageSlider, SupplyVoltagePresets.
func _add_setting_section(
	key: StringName, node_prefix: String, title: String, tooltip: String, unit: String, step: float, arrow_step: float,
	presets: Array[float], is_even: bool
) -> InspectorSettingSection:
	var section: VBoxContainer = _add_section(_selected_content, node_prefix + "Section")
	section.visible = false
	var body: VBoxContainer = _section_body(section)
	var row: HBoxContainer = _add_labeled_row(body, tr(title))
	var row_lbl := row.get_child(0) as Label
	row_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bind_loc(row_lbl, title)
	var spin: SpinBox = _make_spinbox(node_prefix + "SpinBox", 0.0, 1.0, step, arrow_step)
	spin.suffix = unit
	spin.custom_minimum_size.x = 130.0
	spin.tooltip_text = tr(tooltip)
	_bind_loc(spin, tooltip, "tooltip_text")
	row.add_child(spin)
	var slider := HSlider.new()
	slider.name = node_prefix + "Slider"
	slider.step = step
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.tooltip_text = tr(tooltip)
	_bind_loc(slider, tooltip, "tooltip_text")
	slider.drag_ended.connect(func(_changed: bool) -> void: edit_session_finished.emit())
	body.add_child(slider)
	var preset_row := HBoxContainer.new()
	preset_row.name = node_prefix + "Presets"
	preset_row.add_theme_constant_override("separation", 4)
	body.add_child(preset_row)
	var buttons: Dictionary = {}
	for value: float in presets:
		var text: String = "%.1f %s" % [value, unit] if value >= 1.0 else "%d m%s" % [roundi(value * 1000.0), unit]
		var button: Button = _make_action_button("%s%d" % [node_prefix, buttons.size()], text, "", false, false)
		button.tooltip_text = tr("Set to %s") % text
		button.custom_minimum_size.y = 24.0
		ThemeBuilder.apply_compact_button(button, 2, 2, ThemeBuilder.PANEL_META_FONT_SIZE)
		preset_row.add_child(button)
		buttons[button] = value
	var setting := InspectorSettingSection.new(key, section, slider, spin, buttons, is_even)
	_register_edit_section(setting)
	return setting


## Adds the slider of one value. `node_prefix` names its nodes: WiperRow, WiperValueLabel, WiperSlider.
func _add_value_section(
	key: StringName, node_prefix: String, title: String, tooltip: String, step: float, scale: float = 1.0
) -> InspectorValueSection:
	var row: VBoxContainer = _add_slider_row(
		node_prefix + "Row", title, node_prefix + "ValueLabel", node_prefix + "Slider"
	)
	var slider := row.find_child(node_prefix + "Slider", true, false) as HSlider
	slider.tooltip_text = tr(tooltip)
	_bind_loc(slider, tooltip, "tooltip_text")
	var section := InspectorValueSection.new(
		key, row, slider, row.find_child(node_prefix + "ValueLabel", true, false) as Label, step, scale
	)
	_register_edit_section(section)
	return section


func _register_edit_section(section: InspectorEditSection) -> void:
	section.edited.connect(_on_value_edited.bind(section))
	section.edit_finished.connect(func() -> void: edit_session_finished.emit())
	_edit_sections.append(section)


## Adds an on / off switch for one value to a section.
func _add_toggle_section(
	key: StringName, section: VBoxContainer, button_name: String, title: String, tooltip: String,
	translate_tip: bool = true
) -> InspectorToggleSection:
	section.visible = false
	var button := CheckButton.new()
	button.name = button_name
	button.text = tr(title)
	button.tooltip_text = tr(tooltip) if translate_tip else tooltip
	_bind_loc(button, title)
	if translate_tip:
		_bind_loc(button, tooltip, "tooltip_text")
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	_section_body(section).add_child(button)
	var toggle := InspectorToggleSection.new(key, section, button)
	_register_edit_section(toggle)
	return toggle


## Generalized lazy-mounting manager: mounts component-specific sections only while a matching
## component is selected and frees them immediately otherwise so idle InspectorPanel stays well
## below its 500-node budget with zero orphan leaks.
func _sync_lazy_sections(sel: ComponentInstance) -> void:
	if sel == null or _is_collapsed:
		_unmount_all_lazy_sections()
		return
	var behavior: ComponentBehavior = sel.get_behavior()
	var needed: Dictionary = {
		&"pir": sel.is_pir(),
		&"rotary_encoder": sel.is_rotary_encoder(),
		&"keypad_4x4": sel.is_keypad_4x4(),
		&"dht22": sel.is_dht22(),
		&"mpu6050": sel.is_mpu6050(),
		&"transistor": behavior is TransistorBehavior,
		&"relay": behavior is RelayBehavior,
		&"motor": sel.is_dc_motor(),
		&"l298n_driver": sel.is_l298n_driver(),
		&"uln2003_driver": sel.is_uln2003_driver(),
		&"stepper_28byj48": sel.is_stepper_28byj48(),
		&"i2c_address": not behavior.get_value_spec(Lcd16x2Behavior.I2C_ADDRESS).is_empty(),
	}
	for key: StringName in _lazy_sections.keys():
		if not bool(needed.get(key, false)):
			_unmount_lazy_section(key)
	if bool(needed[&"pir"]):
		_mount_lazy_section(&"pir", _joystick_section, _build_pir_section)
	if bool(needed[&"rotary_encoder"]):
		_mount_lazy_section(&"rotary_encoder", _joystick_section, _build_rotary_section)
	if bool(needed[&"keypad_4x4"]):
		_mount_lazy_section(&"keypad_4x4", _joystick_section, _build_keypad_section)
	if bool(needed[&"dht22"]):
		_mount_lazy_section(&"dht22", _joystick_section, _build_dht22_section)
		_refresh_dht22_controls(sel)
	if bool(needed[&"mpu6050"]):
		_mount_lazy_section(&"mpu6050", _joystick_section, _build_mpu6050_section)
	if bool(needed[&"transistor"]):
		_transistor_section = _mount_lazy_section(&"transistor", _capacitor_section, func() -> VBoxContainer:
			return _add_lazy_readout_section("TransistorStatus", {
				"TransistorStateLabel": "State",
				"TransistorCurrentLabel": "Load Current",
				"TransistorDropLabel": "Voltage Drop",
			}))
	if bool(needed[&"relay"]):
		_relay_section = _mount_lazy_section(&"relay", _capacitor_section, func() -> VBoxContainer:
			return _add_lazy_readout_section("RelayStatus", {
				"RelayContactLabel": "Contact",
				"RelayCoilLabel": "Coil",
			}))
	if bool(needed[&"motor"]):
		_motor_section = _mount_lazy_section(&"motor", _capacitor_section, func() -> VBoxContainer:
			return _add_lazy_readout_section("MotorStatus", {
				"MotorSpeedLabel": "Speed",
				"MotorDirectionLabel": "Direction",
				"MotorCurrentLabel": "Current",
			}))
	if bool(needed[&"l298n_driver"]):
		_driver_section = _mount_lazy_section(&"l298n_driver", _capacitor_section, func() -> VBoxContainer:
			return _add_lazy_readout_section("L298nDriverStatus", {
				"DriverVmsLabel": "Motor Supply (VMS)",
				"DriverChALabel": "Channel A",
				"DriverChBLabel": "Channel B",
			}))
	if bool(needed[&"uln2003_driver"]):
		_uln2003_section = _mount_lazy_section(&"uln2003_driver", _capacitor_section, func() -> VBoxContainer:
			return _add_lazy_readout_section("Uln2003DriverStatus", {
				"UlnPowerLabel": "Supply (VCC)",
				"UlnPhasesLabel": "Phases (A–D)",
			}))
	if bool(needed[&"stepper_28byj48"]):
		_stepper_section = _mount_lazy_section(&"stepper_28byj48", _capacitor_section, func() -> VBoxContainer:
			return _add_lazy_readout_section("StepperStatus", {
				"StepperAngleLabel": "Angle",
				"StepperStepsLabel": "Steps",
				"StepperRpmLabel": "Speed",
				"StepperCoilsLabel": "Active Coils",
			}))
	if bool(needed[&"i2c_address"]):
		_mount_lazy_section(&"i2c_address", _switch.row, _build_i2c_address_section)
		if _i2c_address != null:
			_i2c_address.refresh(behavior)


func _mount_lazy_section(key: StringName, anchor: Control, builder: Callable) -> VBoxContainer:
	if _lazy_sections.has(key) and is_instance_valid(_lazy_sections[key]):
		return _lazy_sections[key] as VBoxContainer
	var section: VBoxContainer = builder.call() as VBoxContainer
	if section != null and anchor != null and is_instance_valid(anchor) and section.get_parent() == _selected_content:
		_selected_content.move_child(section, anchor.get_index() + 1)
	_lazy_sections[key] = section
	return section


func _unmount_lazy_section(key: StringName) -> void:
	if not _lazy_sections.has(key):
		return
	var section: Variant = _lazy_sections[key]
	_lazy_sections.erase(key)
	if section != null and is_instance_valid(section):
		_readout_sections.erase(section)
		var node := section as Node
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.free()
	match key:
		&"i2c_address":
			_i2c_address = null
		&"pir":
			_pir_section = null
			_pir_trigger_button = null
			_pir_hold_button = null
		&"rotary_encoder":
			_rotary_section = null
			_rotary_step_buttons.clear()
			_rotary_sw_button = null
		&"keypad_4x4":
			_keypad_section = null
			_keypad_buttons.clear()
			_keypad_down_handled.clear()
		&"dht22":
			_dht22_section = null
			_dht22_temp_slider = null
			_dht22_temp_label = null
			_dht22_hum_slider = null
			_dht22_hum_label = null
			_dht22_preset_buttons.clear()
		&"mpu6050":
			_mpu6050_section = null
			_mpu6050_sliders.clear()
			_mpu6050_value_labels.clear()
			_mpu6050_level_button = null
			_mpu6050_shake_button = null
		&"transistor":
			_transistor_section = null
		&"relay":
			_relay_section = null
		&"motor":
			_motor_section = null
		&"l298n_driver":
			_driver_section = null
		&"uln2003_driver":
			_uln2003_section = null
		&"stepper_28byj48":
			_stepper_section = null


func _unmount_all_lazy_sections() -> void:
	for key: StringName in _lazy_sections.keys():
		_unmount_lazy_section(key)


func _retranslate_lazy_sections() -> void:
	for key: StringName in _lazy_sections:
		var section := _lazy_sections[key] as VBoxContainer
		if section == null or not is_instance_valid(section):
			continue
		if section.has_meta(&"lazy_key_labels"):
			var key_labels: Dictionary = section.get_meta(&"lazy_key_labels") as Dictionary
			for lbl_var: Variant in key_labels:
				var lbl := lbl_var as Label
				if lbl != null and is_instance_valid(lbl):
					lbl.text = tr(String(key_labels[lbl_var]))
	if _pir_trigger_button != null and is_instance_valid(_pir_trigger_button):
		_pir_trigger_button.text = tr("Trigger Motion")
	if _pir_hold_button != null and is_instance_valid(_pir_hold_button):
		_pir_hold_button.text = tr("Hold Motion")
	if _rotary_sw_button != null and is_instance_valid(_rotary_sw_button):
		_rotary_sw_button.text = tr("Press SW")
	for preset_key: String in _dht22_preset_buttons:
		var btn := _dht22_preset_buttons[preset_key] as Button
		if btn != null and is_instance_valid(btn):
			btn.text = tr(preset_key)
	if _dht22_temp_slider != null and is_instance_valid(_dht22_temp_slider):
		_dht22_temp_slider.tooltip_text = tr("Ambient temperature at the DHT22 sensor (-40 to +80 °C)")
	if _dht22_hum_slider != null and is_instance_valid(_dht22_hum_slider):
		_dht22_hum_slider.tooltip_text = tr("Relative humidity at the DHT22 sensor (0 to 100 % RH)")
	if _mpu6050_level_button != null and is_instance_valid(_mpu6050_level_button):
		_mpu6050_level_button.text = tr("Level (0°)")
	if _mpu6050_shake_button != null and is_instance_valid(_mpu6050_shake_button):
		_mpu6050_shake_button.text = tr("Shake")


func _build_i2c_address_section() -> VBoxContainer:
	var section: VBoxContainer = _add_section(_selected_content, "I2cAddressSection")
	var row: HBoxContainer = _add_labeled_row(_section_body(section), tr("I2C Address"))
	var lbl := row.get_child(0) as Label
	lbl.name = "I2cAddressLabel"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var selector := OptionButton.new()
	selector.name = "I2cAddressSelector"
	selector.focus_mode = Control.FOCUS_NONE
	selector.tooltip_text = tr("7-bit I2C address of the backpack (0x27 default, 0x3F alternate)")
	selector.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	row.add_child(selector)
	_i2c_address = InspectorOptionSection.new(
		Lcd16x2Behavior.I2C_ADDRESS, section, selector,
		[float(Lcd16x2Behavior.DEFAULT_I2C_ADDRESS), float(Lcd16x2Behavior.ALT_I2C_ADDRESS)],
		PackedStringArray(["0x27 (Default)", "0x3F"])
	)
	_i2c_address.edited.connect(_on_value_edited.bind(_i2c_address))
	_i2c_address.edit_finished.connect(func() -> void: edit_session_finished.emit())
	return section


## Adds the controls of an InspectorQuantitySection and returns the arguments for it. `node_prefix` names its nodes:
## ResistanceSection, ResistanceValueLabel, ResistanceSpinBox, ResistanceUnitSelector, ResistancePresetSelector.
func _make_quantity_section(key: StringName, node_prefix: String, title: String, tooltip: String) -> Array:
	var section: VBoxContainer = _add_section(_selected_content, node_prefix + "Section")
	section.visible = false
	var body: VBoxContainer = _section_body(section)
	var value_label: Label = _add_property_row(body, title, node_prefix + "ValueLabel")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	body.add_child(row)
	var spin: SpinBox = _make_spinbox(node_prefix + "SpinBox", 0.0, 10000.0, 0.001, 1.0)
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.tooltip_text = tr(tooltip)
	_bind_loc(spin, tooltip, "tooltip_text")
	row.add_child(spin)
	var units := OptionButton.new()
	units.name = node_prefix + "UnitSelector"
	units.tooltip_text = tr("Unit of the number")
	_bind_loc(units, "Unit of the number", "tooltip_text")
	row.add_child(units)
	var presets := OptionButton.new()
	presets.name = node_prefix + "PresetSelector"
	presets.tooltip_text = tr("Pick a standard value")
	_bind_loc(presets, "Pick a standard value", "tooltip_text")
	body.add_child(presets)
	for selector: OptionButton in [units, presets]:
		selector.focus_mode = Control.FOCUS_NONE
		selector.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	return [key, section, value_label, spin, units, presets]


## Adds a hidden section with one row per label. `titles` maps the names of the labels, which are the
## keys of ComponentBehavior.get_readouts(), to the texts in front of them.
func _add_readout_section(section_name: String, titles: Dictionary) -> VBoxContainer:
	var section: VBoxContainer = _add_section(_selected_content, section_name)
	section.visible = false
	var labels: Dictionary = {}
	for label_name: String in titles:
		labels[label_name] = _add_property_row(_section_body(section), titles[label_name], label_name)
	_readout_sections[section] = labels
	return section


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
	title.text = tr(title_text)
	_bind_loc(title, title_text)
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


func _build_perfboard_summary() -> void:
	_perfboard_section = _add_readout_section("PerfboardSummary", {
		"PerfboardGridLabel": "Pad Grid",
		"PerfboardSideLabel": "Side Up",
		"SolderedPadsLabel": "Soldered Pads",
		"SolderBridgesLabel": "Solder Bridges",
		"PerfboardPartsLabel": "Mounted Parts",
	})
	var body: VBoxContainer = _section_body(_perfboard_section)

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


func _build_mount_section() -> void:
	_mount_section = _add_section(_selected_content, "MountStatus")
	_mount_section.visible = false
	var body: VBoxContainer = _section_body(_mount_section)
	_mount_host_label = _add_property_row(body, "Mounted On", "MountHostLabel")
	_mount_holes_label = _add_property_row(body, "Holes", "MountHolesLabel")
	_mount_solder_label = _add_property_row(body, "Soldered Pins", "MountSolderLabel")


func _build_panel_mount_section() -> void:
	var section: VBoxContainer = _add_section(_selected_content, "PanelMountSection")
	var body: VBoxContainer = _section_body(section)
	var title := Label.new()
	title.name = "PanelMountTitle"
	title.text = tr("Mount to Enclosure Face")
	_bind_loc(title, "Mount to Enclosure Face")
	title.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	title.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	body.add_child(title)
	var selector := OptionButton.new()
	selector.name = "PanelFaceSelector"
	selector.tooltip_text = tr("Fixes the part to the inside of the lid or a wall, with its own opening")
	_bind_loc(selector, "Fixes the part to the inside of the lid or a wall, with its own opening", "tooltip_text")
	selector.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_compact_button(selector, 8, 4, ThemeBuilder.PANEL_NAME_FONT_SIZE)
	body.add_child(selector)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	body.add_child(row)
	var turn: Button = _make_action_button(
		"PanelRotateButton", "Rotate 90°", "Turn the part and its opening on this face (R)"
	)
	turn.icon = IconFactory.make_icon(IconFactory.ROTATE, 14)
	row.add_child(turn)
	var detach: Button = _make_action_button(
		"PanelDetachButton", "Detach", "Put the part back on the bench where it was"
	)
	detach.icon = IconFactory.make_icon(IconFactory.DETACH, 14)
	row.add_child(detach)
	_panel_mount = InspectorPanelMount.new(section, selector, turn, detach)
	_panel_mount.face_requested.connect(_on_panel_face_requested)
	_panel_mount.rotate_requested.connect(_on_rotate_button_pressed)


func get_panel_mount_section() -> InspectorPanelMount:
	return _panel_mount


func _on_panel_face_requested(face: String) -> void:
	var sel: ComponentInstance = get_selected_component()
	if sel != null and not _editing_locked:
		component_face_requested.emit(sel, face)


## Which board a mounted part sits on, in which holes, and on a perfboard how many pins are soldered.
func _refresh_mount_section(sel: ComponentInstance) -> void:
	var host: ComponentInstance = sel.get_mount_host()
	_mount_section.visible = host != null
	if host == null:
		return
	var holes: Array = (sel.get_mount()["holes"] as Dictionary).values()
	_mount_host_label.text = tr(host.component_data.name)
	_mount_host_label.tooltip_text = host.instance_id
	_mount_holes_label.text = (
		", ".join(holes) if holes.size() <= MAX_LISTED_HOLES else tr("%d pins") % holes.size()
	)
	_mount_holes_label.tooltip_text = ", ".join(holes)
	(_mount_solder_label.get_parent() as Control).visible = host.is_perfboard()
	_mount_solder_label.text = "%d / %d" % [
		holes.filter(host.has_pin_contact).size(), holes.size(),
	]


func is_mount_status_visible() -> bool:
	return _is_section_visible(_mount_section)


func get_mount_host_text() -> String:
	return _mount_host_label.text


func get_mount_holes_text() -> String:
	return _mount_holes_label.text


func get_mount_solder_text() -> String:
	return _mount_solder_label.text


func get_mounted_parts_text() -> String:
	var sel: ComponentInstance = get_selected_component()
	if sel != null and sel.is_breadboard():
		return _get_readout_text(_breadboard_section, "BreadboardPartsLabel")
	return _get_readout_text(_perfboard_section, "PerfboardPartsLabel")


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


func _on_value_edited(key: StringName, value: float, section: InspectorEditSection) -> void:
	var sel: ComponentInstance = get_selected_component()
	if sel == null:
		return
	component_value_changed.emit(sel, key, value)
	# The part may have limited or refused the value
	section.refresh(sel.get_behavior())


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
	_wire_swatch.custom_minimum_size = Vector2(4.0, 34.0)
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
	sub.text = tr("Jumper Wire")
	_bind_loc(sub, "Jumper Wire")
	sub.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	sub.add_theme_color_override("font_color", ThemeBuilder.ACCENT_TEXT)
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
	color_lbl.text = tr("Color")
	_bind_loc(color_lbl, "Color")
	color_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	color_lbl.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	color_lbl.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	color_row.add_child(color_lbl)

	_wire_color_picker = ColorPickerButton.new()
	_wire_color_picker.name = "WireColorPicker"
	_wire_color_picker.custom_minimum_size = Vector2(120.0, 26.0)
	ThemeBuilder.apply_compact_button(_wire_color_picker, 5, 4, 12)
	_wire_color_picker.edit_alpha = false
	_wire_color_picker.focus_mode = Control.FOCUS_NONE
	_wire_color_picker.color_changed.connect(_on_wire_color_picked)
	_wire_color_picker.popup_closed.connect(func() -> void: edit_session_finished.emit())
	color_row.add_child(_wire_color_picker)

	var bend_buttons := HBoxContainer.new()
	bend_buttons.name = "WireBendButtons"
	bend_buttons.add_theme_constant_override("separation", 6)
	var bends: VBoxContainer = _section_body(_add_section(_wire_content, "WireBendsSection"))
	bends.add_child(bend_buttons)
	var add_bend: Button = _make_action_button(
		"AddBendButton", "Add Bend", "Route the wire over another point, given as X, Y and Z in mm"
	)
	bend_buttons.add_child(add_bend)
	var clear_bends: Button = _make_action_button(
		"ClearBendsButton", "Clear Bends", "Remove all bends, so that the wire arches freely again"
	)
	bend_buttons.add_child(clear_bends)
	var bend_scroll := ScrollContainer.new()
	bend_scroll.name = "WireBendScroll"
	bend_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bend_scroll.custom_minimum_size = Vector2(0.0, BEND_LIST_HEIGHT_PX)
	var bend_table := VBoxContainer.new()
	bend_table.name = "WireBendTable"
	bends.add_child(bend_table)
	var titles := HBoxContainer.new()
	bend_table.add_child(titles)
	for title: String in ["X (mm)", "Y (mm)", "Z (mm)"]:
		var title_label := Label.new()
		title_label.text = tr(title)
		_bind_loc(title_label, title)
		title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
		title_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
		titles.add_child(title_label)
	bend_table.add_child(bend_scroll)
	var bend_list := VBoxContainer.new()
	bend_list.name = "WireBendList"
	bend_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bend_list.add_theme_constant_override("separation", ROW_SPACING_PX)
	bend_scroll.add_child(bend_list)
	_wire_bends = InspectorWireBends.new(
		add_bend, clear_bends, bend_table, bend_list,
		func(field_name: String, min_mm: float, max_mm: float) -> SpinBox:
			return _make_spinbox(field_name, min_mm, max_mm, 0.1, 1.0)
	)
	_wire_bends.edited.connect(_on_wire_bends_edited)
	_wire_bends.edit_finished.connect(func() -> void: edit_session_finished.emit())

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


func _on_wire_bends_edited(bends_mm: PackedVector3Array) -> void:
	var wire: WireInstance = get_selected_wire()
	if wire == null or _editing_locked:
		return
	wire_bends_changed.emit(wire, bends_mm)
	_refresh_wire_view(wire)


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
	if _is_rotation_locked():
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
	var row: HBoxContainer = _add_labeled_row(parent, tr(key_text))
	var key_lbl := row.get_child(0) as Label
	key_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bind_loc(key_lbl, key_text)

	var spin: SpinBox = _make_spinbox(spin_name, min_val, max_val, step_val, arrow_step)
	spin.allow_greater = true
	spin.allow_lesser = true
	spin.suffix = unit_suffix
	spin.custom_minimum_size.x = 160.0
	spin.value_changed.connect(_on_transform_spin_changed)
	row.add_child(spin)
	return spin


## A number field. Leaving it or pressing Enter ends the edit for Undo.
func _make_spinbox(
	spin_name: String, min_val: float, max_val: float, step_val: float, arrow_step: float
) -> SpinBox:
	var spin := SpinBox.new()
	spin.name = spin_name
	spin.min_value = min_val
	spin.max_value = max_val
	spin.step = step_val
	spin.custom_arrow_step = arrow_step
	spin.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	spin.custom_minimum_size = Vector2(0.0, 26.0)

	var line_edit: LineEdit = spin.get_line_edit()
	if line_edit != null:
		_style_readout(line_edit)
		line_edit.add_theme_stylebox_override(
			"normal", ThemeBuilder.make_field_box(false, 6, 2)
		)
		line_edit.add_theme_stylebox_override(
			"focus", ThemeBuilder.make_field_box(true, 6, 2)
		)
		line_edit.add_theme_stylebox_override(
			"read_only",
			ThemeBuilder._make_box(ThemeBuilder.SURFACE_DISABLED, ThemeBuilder.BORDER_DISABLED, 1, 6, 2)
		)
		line_edit.focus_exited.connect(func() -> void: edit_session_finished.emit())
		line_edit.text_submitted.connect(func(_t: String) -> void: edit_session_finished.emit())
	return spin


func _make_action_button(
	btn_name: String,
	text: String,
	tip: String,
	is_danger: bool = false,
	translate_args: bool = true
) -> Button:
	var btn := Button.new()
	btn.name = btn_name
	btn.text = tr(text) if translate_args else text
	btn.tooltip_text = tr(tip) if translate_args else tip
	if translate_args:
		_bind_loc(btn, text)
		_bind_loc(btn, tip, "tooltip_text")
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, 28.0)
	if is_danger:
		ThemeBuilder.apply_danger_button(btn, 8, 4, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	else:
		ThemeBuilder.apply_compact_button(btn, 8, 4, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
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
	_wire_bends.refresh(wire)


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
	var row: HBoxContainer = _add_labeled_row(parent, tr(key_text))
	_bind_loc(row.get_child(0) as Label, key_text)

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
		_unmount_all_lazy_sections()
		_empty_state.visible = false
		_selected_content.visible = false
		_wire_content.visible = true
		_refresh_wire_view(sel_wire)
		return
	if _wire_content != null:
		_wire_content.visible = false

	var sel: ComponentInstance = get_selected_component()
	if sel == null or sel.component_data == null:
		_unmount_all_lazy_sections()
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
		_name_label.text = tr(data.name)
		_name_label.tooltip_text = tr(data.description)
	if _category_label != null:
		_category_label.text = tr(data.category)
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
	row_panel.tooltip_text = tr("%s [%s]\nLocal: %.2f, %.2f, %.2f mm") % [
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
