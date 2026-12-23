class_name WorkshopHUD
extends CanvasLayer
## Workshop overlay HUD: top info bar, collapsible Component Library, collapsible InspectorPanel,
## compact pin hover readout, multimeter readout, collapsible code editor, dynamic context hints, and pause overlay.
## Above the pause overlay: the Save Project, Settings and Controls windows. All of them count as modal.

signal resume_requested
signal main_menu_requested
signal pause_requested
signal camera_toggle_requested
signal component_placement_requested(component_id: String)
signal component_drag_requested(component_id: String)
signal tool_requested(tool_id: String)
signal grid_snap_toggled(enabled: bool)
signal grid_snap_step_selected(step_mm: float)
signal component_transform_requested(component: ComponentInstance, x_mm: float, z_mm: float, rot_y_deg: float)
signal component_rotate_90_requested(component: ComponentInstance)
signal component_duplicate_requested(component: ComponentInstance)
signal component_delete_requested(component: ComponentInstance)
signal wiper_position_requested(component: ComponentInstance, wiper_position: float)
signal temperature_requested(component: ComponentInstance, temperature_c: float)
signal distance_requested(component: ComponentInstance, distance_cm: float)
signal board_flip_requested(component: ComponentInstance)
signal solder_clear_requested(component: ComponentInstance)
signal wire_color_requested(wire: WireInstance, color: Color)
signal wire_delete_requested(wire: WireInstance)
## The Save Project, Settings or Controls window opened / closed. The pause overlay may be open below.
signal modal_opened
signal modal_closed
signal save_project_requested(project_name: String)
signal undo_requested
signal redo_requested
signal simulation_toggle_requested
signal multimeter_toggle_requested
signal multimeter_mode_requested(mode: Multimeter.MeterMode)
signal multimeter_clear_requested
## Emitted when an Inspector edit run ends (SpinBox focus lost / Enter / color popup closed).
signal edit_session_finished

const DEFAULT_TOAST_DURATION_SEC: float = 3.2
const APP_TITLE: String = "MicroLab 3D"
const TOP_BAR_PAD_X_PX: int = 10
const TOP_BAR_PAD_Y_PX: int = 11
const TOP_BAR_FONT_SIZE: int = 14
## Space above and below the lines between the groups of the top bar.
const TOP_BAR_DIVIDER_INSET_PX: int = 9
## Controls for the active tool, at most three. The interaction code sends the other ones.
const ORBIT_HINT: String = "LMB Select · Drag Move · R Rotate"
const FIRST_PERSON_HINT: String = "WASD Move · Shift Sprint · Tab Orbit"
## Bottom-left strip (status bar, then the control hint). It stays below the side panels, and its
## right margin keeps the hint clear of the code editor handle.
const BOTTOM_STRIP_MARGIN_PX: int = 11
const BOTTOM_STRIP_RIGHT_MARGIN_PX: int = 156
const BOTTOM_STRIP_FONT_SIZE: int = 12
const TITLE_MAX_WIDTH_PX: float = 200.0
const MULTIMETER_BOTTOM_OFFSET_PX: float = 52.0
const MULTIMETER_CODE_EDITOR_GAP_PX: float = 10.0

var _title_label: Label
var _camera_mode_label: Label
var _camera_toggle_button: Button
var _save_project_button: Button
var _select_tool_button: Button
var _wire_tool_button: Button
var _solder_tool_button: Button
var _snap_toggle_button: Button
var _snap_step_selector: OptionButton
var _undo_button: Button
var _redo_button: Button
var _simulate_button: Button
var _multimeter_button: Button
var _multimeter_panel: MultimeterPanel
var _code_editor_panel: CodeEditorPanel
var _simulate_idle_style: StyleBoxFlat
var _simulate_active_style: StyleBoxFlat
var _play_icon: Texture2D
var _stop_icon: Texture2D
var _camera_orbit_icon: Texture2D
var _camera_first_person_icon: Texture2D
var _simulation_running: bool = false
var _updating_snap_ui: bool = false
var _hint_label: Label
var _pause_overlay: ColorRect
var _save_modal: ColorRect
var _save_name_input: LineEdit
var _save_path_preview_label: Label
var _save_error_label: Label
var _save_confirm_button: Button
var _save_cancel_button: Button
var _settings_panel: SettingsPanel
var _controls_panel: ControlsPanel
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_normal_style: StyleBoxFlat
var _toast_error_style: StyleBoxFlat
var _toast_timer_sec: float = 0.0
var _toast_is_error: bool = false
var _current_project_name: String = ""
var _projects_dir_hint: String = ProjectSerializer.PROJECTS_DIR
var _component_library: ComponentLibrary
var _inspector_panel: InspectorPanel
var _pin_hover_panel: PanelContainer
var _pin_hover_dot: ColorRect
var _pin_hover_label: Label
var _circuit_status_panel: PanelContainer
var _circuit_status_dot: ColorRect
var _circuit_status_label: Label
var _circuit_status_normal_style: StyleBoxFlat
var _circuit_status_warning_style: StyleBoxFlat
var _short_circuit_banner: PanelContainer
var _short_circuit_label: Label
var _overcurrent_banner: PanelContainer
var _overcurrent_label: Label
var _simulating_badge: PanelContainer
var _simulating_badge_label: Label

var _current_camera_mode_text: String = "Orbit"
var _interaction_hint_override: String = ""


func _ready() -> void:
	_build_ui()
	SoundEffects.connect_buttons(_pause_overlay)


func _process(delta: float) -> void:
	if _toast_panel != null and _toast_panel.visible and _toast_timer_sec > 0.0:
		_toast_timer_sec -= delta
		if _toast_timer_sec <= 0.0:
			hide_toast()


func _input(event: InputEvent) -> void:
	if is_save_modal_open() and event.is_action_pressed("menu_back"):
		close_save_modal()
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func get_component_library() -> ComponentLibrary:
	return _component_library


func get_inspector_panel() -> InspectorPanel:
	return _inspector_panel


func set_component_registry(registry: ComponentRegistry) -> void:
	if _component_library != null:
		_component_library.set_registry(registry)


func set_active_placement_id(component_id: String) -> void:
	if _component_library != null:
		_component_library.set_active_placement_id(component_id)


## Reflects the active tool ("select", "wire" or "solder") on the toolbar toggle buttons.
func set_tool_mode(tool_id: String) -> void:
	if _select_tool_button != null:
		_select_tool_button.set_pressed_no_signal(tool_id == "select")
	if _wire_tool_button != null:
		_wire_tool_button.set_pressed_no_signal(tool_id == "wire")
	if _solder_tool_button != null:
		_solder_tool_button.set_pressed_no_signal(tool_id == "solder")


func get_active_tool_id() -> String:
	if _wire_tool_button != null and _wire_tool_button.button_pressed:
		return "wire"
	if _solder_tool_button != null and _solder_tool_button.button_pressed:
		return "solder"
	return "select"


## Reflects the active grid snap state and step pitch (mm) on the top bar controls.
func set_grid_snap_state(enabled: bool, step_mm: float) -> void:
	_updating_snap_ui = true
	if _snap_toggle_button != null:
		_snap_toggle_button.set_pressed_no_signal(enabled)
	if _snap_step_selector != null:
		var matched_idx: int = -1
		for i: int in _snap_step_selector.item_count:
			var item_step: float = float(_snap_step_selector.get_item_metadata(i))
			if is_equal_approx(item_step, step_mm):
				matched_idx = i
				break
		if matched_idx >= 0 and _snap_step_selector.selected != matched_idx:
			_snap_step_selector.select(matched_idx)
	_updating_snap_ui = false


func is_grid_snap_button_pressed() -> bool:
	return _snap_toggle_button != null and _snap_toggle_button.button_pressed


func get_selected_grid_step_mm() -> float:
	if _snap_step_selector == null or _snap_step_selector.selected < 0:
		return WorkbenchInteraction.DEFAULT_GRID_SNAP_STEP_MM
	return float(_snap_step_selector.get_item_metadata(_snap_step_selector.selected))


func get_snap_toggle_button() -> Button:
	return _snap_toggle_button


func get_snap_step_selector() -> OptionButton:
	return _snap_step_selector


func get_solder_tool_button() -> Button:
	return _solder_tool_button


func get_undo_button() -> Button:
	return _undo_button


func get_redo_button() -> Button:
	return _redo_button


func get_simulate_button() -> Button:
	return _simulate_button


func is_simulation_running() -> bool:
	return _simulation_running


func set_simulation_running(running: bool) -> void:
	_simulation_running = running
	if _simulate_button != null:
		_simulate_button.set_pressed_no_signal(running)
		_simulate_button.icon = _stop_icon if running else _play_icon
		_simulate_button.tooltip_text = (
			"Stop the live circuit simulation (P)" if running else "Start the live DC circuit simulation (P)"
		)
		_simulate_button.add_theme_stylebox_override(
			"normal",
			_simulate_active_style if running else _simulate_idle_style
		)
		_simulate_button.add_theme_stylebox_override(
			"pressed",
			_simulate_active_style if running else _simulate_idle_style
		)
	if _simulating_badge != null:
		_simulating_badge.visible = running
	if not running:
		set_overcurrent_warning(false, "")
	if _select_tool_button != null:
		_select_tool_button.disabled = running
	if _wire_tool_button != null:
		_wire_tool_button.disabled = running
	if _solder_tool_button != null:
		_solder_tool_button.disabled = running
	if _snap_toggle_button != null:
		_snap_toggle_button.disabled = running
	if _snap_step_selector != null:
		_snap_step_selector.disabled = running
	if _undo_button != null and running:
		_undo_button.disabled = true
	if _redo_button != null and running:
		_redo_button.disabled = true
	if _component_library != null:
		_component_library.set_placement_locked(running)
	if _inspector_panel != null:
		_inspector_panel.set_editing_locked(running)


func get_multimeter_button() -> Button:
	return _multimeter_button


func get_multimeter_panel() -> MultimeterPanel:
	return _multimeter_panel


## Shows the meter's state on the Meter button and the readout panel.
func show_multimeter(meter: Multimeter) -> void:
	if _multimeter_button != null:
		_multimeter_button.set_pressed_no_signal(meter.is_active())
	if _multimeter_panel != null:
		_multimeter_panel.show_meter(meter)


func get_code_editor_panel() -> CodeEditorPanel:
	return _code_editor_panel


func is_code_editor_open() -> bool:
	return _code_editor_panel != null and _code_editor_panel.is_open()


func toggle_code_editor() -> void:
	if _code_editor_panel != null:
		_code_editor_panel.set_open(not _code_editor_panel.is_open())


func close_code_editor() -> void:
	if _code_editor_panel != null:
		_code_editor_panel.set_open(false)


## Keeps the multimeter readable above the code editor while both are open.
func _on_code_editor_open_changed(is_open: bool) -> void:
	var offset: float = MULTIMETER_BOTTOM_OFFSET_PX
	if is_open:
		offset = CodeEditorPanel.get_occupied_height_px() + MULTIMETER_CODE_EDITOR_GAP_PX
	_multimeter_panel.offset_top = -offset
	_multimeter_panel.offset_bottom = -offset


func is_simulating_badge_visible() -> bool:
	return _simulating_badge != null and _simulating_badge.visible


func set_overcurrent_warning(is_visible: bool, warning_text: String = "") -> void:
	if _overcurrent_banner != null:
		_overcurrent_banner.visible = is_visible
	if _overcurrent_label != null:
		if not is_visible:
			_overcurrent_label.text = ""
		elif not warning_text.is_empty():
			_overcurrent_label.text = warning_text
		else:
			_overcurrent_label.text = CircuitSimulator.OVERCURRENT_WARNING_TEXT


func is_overcurrent_banner_visible() -> bool:
	return _overcurrent_banner != null and _overcurrent_banner.visible


func get_overcurrent_banner_text() -> String:
	return _overcurrent_label.text if _overcurrent_label != null else ""


## Enables/disables the Undo / Redo buttons and shows the next action name in their tooltips.
func set_history_state(can_undo: bool, can_redo: bool, undo_label: String, redo_label: String) -> void:
	if _undo_button != null:
		_undo_button.disabled = _simulation_running or not can_undo
		_undo_button.tooltip_text = (
			"Undo: %s (Ctrl+Z)" % undo_label if can_undo else "Nothing to undo (Ctrl+Z)"
		)
	if _redo_button != null:
		_redo_button.disabled = _simulation_running or not can_redo
		_redo_button.tooltip_text = (
			"Redo: %s (Ctrl+Y / Ctrl+Shift+Z)" % redo_label if can_redo else "Nothing to redo (Ctrl+Y)"
		)


func set_selected_wire(wire: WireInstance) -> void:
	if _inspector_panel != null:
		_inspector_panel.set_selected_wire(wire)


func set_selected_component(instance: ComponentInstance) -> void:
	if _inspector_panel != null:
		_inspector_panel.set_selected_component(instance)
	if _code_editor_panel != null and instance != null and instance.is_mcu_board():
		_code_editor_panel.select_board(instance.instance_id)


func refresh_inspector_servo() -> void:
	if _inspector_panel != null:
		_inspector_panel.refresh_servo()


func refresh_inspector_transform() -> void:
	if _inspector_panel != null:
		_inspector_panel.refresh_transform()


func set_hovered_pin(pin_info: Dictionary) -> void:
	if pin_info.is_empty():
		if _pin_hover_panel != null:
			_pin_hover_panel.visible = false
		if _pin_hover_label != null:
			_pin_hover_label.text = ""
		if _inspector_panel != null:
			_inspector_panel.set_highlighted_pin("")
		return

	var comp_name: String = String(pin_info.get("component_name", ""))
	var pin_id: String = String(pin_info.get("pin_id", ""))
	var pin_type: String = String(pin_info.get("pin_type", ""))
	var readout: String = String(pin_info.get("readout", ""))
	if readout.is_empty():
		readout = WorkbenchInteraction.format_pin_readout(comp_name, pin_id, pin_type)

	if _pin_hover_dot != null:
		_pin_hover_dot.color = ComponentFactory.PIN_TYPE_COLORS.get(
			pin_type, Color(0.85, 0.72, 0.25)
		) as Color
	if _pin_hover_label != null:
		_pin_hover_label.text = readout
	if _pin_hover_panel != null:
		_pin_hover_panel.visible = true

	if _inspector_panel != null:
		var hovered_comp: Variant = pin_info.get("component_instance", null)
		if hovered_comp == _inspector_panel.get_selected_component():
			_inspector_panel.set_highlighted_pin(pin_id)
		else:
			_inspector_panel.set_highlighted_pin("")


func get_pin_hover_readout_text() -> String:
	return _pin_hover_label.text if _pin_hover_label != null else ""


func is_pin_hover_visible() -> bool:
	return _pin_hover_panel != null and _pin_hover_panel.visible


## Updates the compact live circuit status readout and prominent red short-circuit warning banner.
func set_circuit_status(
	component_count: int,
	wire_count: int,
	net_count: int,
	warning_count: int,
	short_circuit_count: int = -1,
	warning_text: String = ""
) -> void:
	var shorts: int = warning_count if short_circuit_count < 0 else short_circuit_count
	if _circuit_status_label != null:
		_circuit_status_label.text = (
			"Components: %d  |  Wires: %d  |  Nets: %d  |  Warnings: %d"
			% [component_count, wire_count, net_count, warning_count]
		)
	var has_warn: bool = warning_count > 0 or shorts > 0
	if _circuit_status_dot != null:
		_circuit_status_dot.color = ThemeBuilder.DANGER if has_warn else ThemeBuilder.SUCCESS
	if _circuit_status_panel != null:
		_circuit_status_panel.add_theme_stylebox_override(
			"panel",
			_circuit_status_warning_style if has_warn else _circuit_status_normal_style
		)
	if _short_circuit_banner != null:
		_short_circuit_banner.visible = shorts > 0
	if _short_circuit_label != null:
		if shorts <= 0:
			_short_circuit_label.text = ""
		elif not warning_text.is_empty():
			_short_circuit_label.text = warning_text
		elif shorts == 1:
			_short_circuit_label.text = CircuitGraph.SHORT_CIRCUIT_WARNING_TEXT
		else:
			_short_circuit_label.text = "%s (%d nets)" % [CircuitGraph.SHORT_CIRCUIT_WARNING_TEXT, shorts]


func update_circuit_graph(graph: CircuitGraph) -> void:
	if graph == null:
		set_circuit_status(0, 0, 0, 0, 0)
		return
	set_circuit_status(
		graph.get_component_count(),
		graph.get_wire_count(),
		graph.get_net_count(),
		graph.get_warning_count(),
		graph.get_short_circuit_nets().size()
	)


func get_circuit_status_text() -> String:
	return _circuit_status_label.text if _circuit_status_label != null else ""


func is_short_circuit_banner_visible() -> bool:
	return _short_circuit_banner != null and _short_circuit_banner.visible


func get_short_circuit_banner_text() -> String:
	return _short_circuit_label.text if _short_circuit_label != null else ""


func set_interaction_hint(hint_text: String) -> void:
	_interaction_hint_override = hint_text
	_refresh_hint_label()


func is_pause_open() -> bool:
	return _pause_overlay != null and _pause_overlay.visible


func open_pause() -> void:
	if _pause_overlay != null:
		_set_focus_scope(_pause_overlay)
		_pause_overlay.visible = true


func get_settings_panel() -> SettingsPanel:
	return _settings_panel


func is_settings_open() -> bool:
	return _settings_panel != null and _settings_panel.visible


func open_settings() -> void:
	_set_focus_scope(_settings_panel)
	_settings_panel.open()
	modal_opened.emit()


func close_settings() -> void:
	_settings_panel.close()


func get_controls_panel() -> ControlsPanel:
	return _controls_panel


func is_controls_open() -> bool:
	return _controls_panel != null and _controls_panel.visible


func open_controls() -> void:
	_set_focus_scope(_controls_panel)
	_controls_panel.open()
	modal_opened.emit()


func close_controls() -> void:
	_controls_panel.close()


func _on_window_closed() -> void:
	_set_focus_scope(_pause_overlay if is_pause_open() else null)
	modal_closed.emit()


## Keeps the keyboard focus inside `top`. Otherwise Tab would reach the panels behind it, where a
## text field takes Esc and F1 for itself. null makes everything reachable again.
func _set_focus_scope(top: Control) -> void:
	for child: Node in _pause_overlay.get_parent().get_children():
		(child as Control).focus_behavior_recursive = (
			Control.FOCUS_BEHAVIOR_INHERITED if top == null or child == top
			else Control.FOCUS_BEHAVIOR_DISABLED
		)


## True while the workbench must not react: paused, or a window is open above it.
func is_modal_open() -> bool:
	return is_pause_open() or is_save_modal_open() or is_settings_open() or is_controls_open()


func close_pause() -> void:
	if _pause_overlay != null:
		_pause_overlay.visible = false
		_set_focus_scope(null)


func toggle_pause() -> void:
	if is_pause_open():
		close_pause()
	else:
		open_pause()


func set_current_project_name(project_name: String) -> void:
	_current_project_name = project_name.strip_edges()
	if _title_label != null:
		if _current_project_name.is_empty():
			_title_label.text = APP_TITLE
		else:
			_title_label.text = _current_project_name
		_fit_title_label()


## Long project names are cut with an ellipsis so they cannot push buttons off the top bar.
func _fit_title_label() -> void:
	_title_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_title_label.custom_minimum_size.x = 0.0
	var full_width: float = _title_label.get_minimum_size().x
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_label.custom_minimum_size.x = minf(full_width, TITLE_MAX_WIDTH_PX)


func get_current_project_name() -> String:
	return _current_project_name


func set_projects_dir_hint(dir_path: String) -> void:
	_projects_dir_hint = dir_path.strip_edges()
	if _projects_dir_hint.is_empty():
		_projects_dir_hint = ProjectSerializer.PROJECTS_DIR
	_refresh_save_path_preview()


func is_save_modal_open() -> bool:
	return _save_modal != null and _save_modal.visible


func open_save_modal(default_name: String = "") -> void:
	if _save_modal == null:
		return
	var initial_name: String = default_name.strip_edges()
	if initial_name.is_empty():
		initial_name = _current_project_name
	set_save_modal_error("")
	if _save_name_input != null:
		_save_name_input.text = initial_name
	_refresh_save_path_preview()
	_set_focus_scope(_save_modal)
	_save_modal.visible = true
	if _save_name_input != null and is_inside_tree():
		_save_name_input.grab_focus()
		_save_name_input.select_all()
	modal_opened.emit()


func close_save_modal() -> void:
	if _save_modal == null or not _save_modal.visible:
		return
	_save_modal.visible = false
	set_save_modal_error("")
	_on_window_closed()


func set_save_name_text(project_name: String) -> void:
	if _save_name_input != null:
		_save_name_input.text = project_name
	set_save_modal_error("")
	_refresh_save_path_preview()


func get_save_name_text() -> String:
	return _save_name_input.text if _save_name_input != null else ""


func set_save_modal_error(err_text: String) -> void:
	if _save_error_label == null:
		return
	_save_error_label.text = err_text
	_save_error_label.visible = not err_text.is_empty()


func get_save_modal_error() -> String:
	return _save_error_label.text if _save_error_label != null else ""


func submit_save_modal() -> void:
	var raw_name: String = get_save_name_text()
	save_project_requested.emit(raw_name)


func show_toast(
	message: String,
	is_error: bool = false,
	duration_sec: float = DEFAULT_TOAST_DURATION_SEC
) -> void:
	if _toast_panel == null or _toast_label == null:
		return
	_toast_is_error = is_error
	_toast_label.text = message
	_toast_panel.add_theme_stylebox_override(
		"panel",
		_toast_error_style if is_error else _toast_normal_style
	)
	_toast_label.add_theme_color_override(
		"font_color",
		Color(1.0, 0.90, 0.90) if is_error else ThemeBuilder.TEXT_PRIMARY
	)
	_toast_panel.visible = not message.is_empty()
	_toast_timer_sec = duration_sec


func hide_toast() -> void:
	if _toast_panel != null:
		_toast_panel.visible = false
	if _toast_label != null:
		_toast_label.text = ""
	_toast_timer_sec = 0.0


func is_toast_visible() -> bool:
	return _toast_panel != null and _toast_panel.visible


func get_toast_text() -> String:
	return _toast_label.text if _toast_label != null else ""


func is_toast_error() -> bool:
	return _toast_is_error


func _on_save_name_changed(_new_text: String) -> void:
	set_save_modal_error("")
	_refresh_save_path_preview()


func _refresh_save_path_preview() -> void:
	if _save_path_preview_label == null:
		return
	var clean_name: String = ProjectSerializer.sanitize_project_name(get_save_name_text())
	if clean_name.is_empty():
		_save_path_preview_label.text = "Saves to %s/<name>%s" % [
			_projects_dir_hint,
			ProjectSerializer.FILE_EXTENSION,
		]
	else:
		_save_path_preview_label.text = "File: %s" % ProjectSerializer.make_project_path(
			clean_name,
			_projects_dir_hint
		)


func set_camera_mode(mode_text: String) -> void:
	_current_camera_mode_text = mode_text
	if _camera_mode_label != null:
		_camera_mode_label.text = "Camera: %s" % mode_text
	if _camera_toggle_button != null:
		# The button shows the mode it switches to
		var to_orbit: bool = mode_text == "First-Person"
		_camera_toggle_button.icon = _camera_orbit_icon if to_orbit else _camera_first_person_icon
		_camera_toggle_button.tooltip_text = (
			"Switch to the %s camera (Tab)" % ("Orbit" if to_orbit else "First-Person")
		)
	_refresh_hint_label()


func _refresh_hint_label() -> void:
	if _hint_label == null:
		return
	if not _interaction_hint_override.is_empty():
		_hint_label.text = _interaction_hint_override
		return
	if _current_camera_mode_text == "First-Person":
		_hint_label.text = FIRST_PERSON_HINT
	else:
		_hint_label.text = ORBIT_HINT


func _on_snap_toggle_button_toggled(pressed: bool) -> void:
	if _updating_snap_ui:
		return
	grid_snap_toggled.emit(pressed)


func _on_snap_step_item_selected(index: int) -> void:
	if _updating_snap_ui or _snap_step_selector == null:
		return
	var step_mm: float = float(_snap_step_selector.get_item_metadata(index))
	grid_snap_step_selected.emit(step_mm)


func _make_tool_button(
	btn_name: String, icon_id: String, tip: String, group: ButtonGroup
) -> Button:
	var btn := Button.new()
	btn.name = btn_name
	btn.icon = IconFactory.make_icon(icon_id)
	btn.tooltip_text = tip
	btn.toggle_mode = true
	btn.button_group = group
	btn.focus_mode = Control.FOCUS_NONE
	_flatten(btn)
	return btn


static func _flatten(btn: Button) -> void:
	ThemeBuilder.apply_flat_button(btn, TOP_BAR_PAD_X_PX, TOP_BAR_PAD_Y_PX, TOP_BAR_FONT_SIZE)


## 1 px line between two groups of the top bar.
static func _add_divider(bar: HBoxContainer, space_px: int = 5) -> void:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, space_px)
	for side: String in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, TOP_BAR_DIVIDER_INSET_PX)
	var line := VSeparator.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 1)
	margin.add_child(line)
	bar.add_child(margin)


func _build_ui() -> void:
	var root := Control.new()
	root.name = "HUDRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = ThemeBuilder.build_dark_theme()
	add_child(root)

	# Top bar: one flat strip over the full width, title on the left and tools on the right
	var strip := PanelContainer.new()
	strip.name = "TopBarStrip"
	strip.set_anchors_preset(Control.PRESET_TOP_WIDE)
	strip.mouse_filter = Control.MOUSE_FILTER_STOP
	var strip_box: StyleBoxFlat = ThemeBuilder._make_box(
		Color(ThemeBuilder.PANEL_BG, 1.0), ThemeBuilder.BORDER, 0, 0, 0
	)
	strip_box.border_width_bottom = 1
	strip.add_theme_stylebox_override("panel", strip_box)
	root.add_child(strip)

	var top_margin := MarginContainer.new()
	top_margin.name = "TopBarMargin"
	top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin.add_theme_constant_override("margin_left", 16)
	top_margin.add_theme_constant_override("margin_right", 6)
	top_margin.add_theme_constant_override("margin_bottom", 1)
	strip.add_child(top_margin)

	var top_bar := HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_theme_constant_override("separation", 0)
	top_margin.add_child(top_bar)

	_title_label = Label.new()
	_title_label.name = "TitleLabel"
	_title_label.text = APP_TITLE
	_title_label.add_theme_font_size_override("font_size", 15)
	top_bar.add_child(_title_label)
	_fit_title_label()
	_add_divider(top_bar, 12)

	_camera_mode_label = Label.new()
	_camera_mode_label.name = "CameraModeLabel"
	_camera_mode_label.text = "Camera: Orbit"
	_camera_mode_label.add_theme_font_size_override("font_size", 13)
	_camera_mode_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	top_bar.add_child(_camera_mode_label)

	# Fills the free space and pushes the tools to the right, also while it shows nothing
	top_bar.add_child(MusicStrip.new())

	_play_icon = IconFactory.make_icon(IconFactory.PLAY)
	_stop_icon = IconFactory.make_icon(IconFactory.STOP)
	_camera_orbit_icon = IconFactory.make_icon(IconFactory.CAMERA_ORBIT)
	_camera_first_person_icon = IconFactory.make_icon(IconFactory.CAMERA_FIRST_PERSON)

	_simulate_idle_style = ThemeBuilder.make_flat_box(false, TOP_BAR_PAD_X_PX, TOP_BAR_PAD_Y_PX)
	_simulate_active_style = ThemeBuilder.make_flat_box(true, TOP_BAR_PAD_X_PX, TOP_BAR_PAD_Y_PX)

	_simulate_button = Button.new()
	_simulate_button.name = "SimulateButton"
	_simulate_button.icon = _play_icon
	_simulate_button.tooltip_text = "Start the live DC circuit simulation (P)"
	_simulate_button.toggle_mode = true
	_simulate_button.button_pressed = false
	_simulate_button.focus_mode = Control.FOCUS_NONE
	_flatten(_simulate_button)
	_simulate_button.add_theme_stylebox_override("normal", _simulate_idle_style)
	_simulate_button.add_theme_stylebox_override("pressed", _simulate_active_style)
	_simulate_button.pressed.connect(func() -> void: simulation_toggle_requested.emit())
	top_bar.add_child(_simulate_button)

	_multimeter_button = Button.new()
	_multimeter_button.name = "MultimeterButton"
	_multimeter_button.icon = IconFactory.make_icon(IconFactory.MULTIMETER)
	_multimeter_button.tooltip_text = "Measure voltage, resistance and continuity with two probes (M)"
	_multimeter_button.toggle_mode = true
	_multimeter_button.focus_mode = Control.FOCUS_NONE
	_flatten(_multimeter_button)
	_multimeter_button.pressed.connect(func() -> void: multimeter_toggle_requested.emit())
	top_bar.add_child(_multimeter_button)
	_add_divider(top_bar)

	_undo_button = Button.new()
	_undo_button.name = "UndoButton"
	_undo_button.icon = IconFactory.make_icon(IconFactory.UNDO)
	_undo_button.tooltip_text = "Nothing to undo (Ctrl+Z)"
	_undo_button.disabled = true
	_undo_button.focus_mode = Control.FOCUS_NONE
	_undo_button.pressed.connect(func() -> void: undo_requested.emit())
	_flatten(_undo_button)
	top_bar.add_child(_undo_button)

	_redo_button = Button.new()
	_redo_button.name = "RedoButton"
	_redo_button.icon = IconFactory.make_icon(IconFactory.REDO)
	_redo_button.tooltip_text = "Nothing to redo (Ctrl+Y)"
	_redo_button.disabled = true
	_redo_button.focus_mode = Control.FOCUS_NONE
	_redo_button.pressed.connect(func() -> void: redo_requested.emit())
	_flatten(_redo_button)
	top_bar.add_child(_redo_button)
	_add_divider(top_bar)

	var tool_group := ButtonGroup.new()
	_select_tool_button = _make_tool_button("SelectToolButton", IconFactory.SELECT, "Select tool: select, move and delete parts and wires (1)", tool_group)
	_select_tool_button.button_pressed = true
	_select_tool_button.pressed.connect(func() -> void: tool_requested.emit("select"))
	top_bar.add_child(_select_tool_button)
	_wire_tool_button = _make_tool_button("WireToolButton", IconFactory.WIRE, "Wire tool: draw jumper wires between pins (2 / C toggles)", tool_group)
	_wire_tool_button.pressed.connect(func() -> void: tool_requested.emit("wire"))
	top_bar.add_child(_wire_tool_button)
	_solder_tool_button = _make_tool_button("SolderToolButton", IconFactory.SOLDER, "Solder tool: solder perfboard pads, or drag along a row or column to join them (3)", tool_group)
	_solder_tool_button.pressed.connect(func() -> void: tool_requested.emit("solder"))
	top_bar.add_child(_solder_tool_button)
	_add_divider(top_bar)

	_snap_toggle_button = Button.new()
	_snap_toggle_button.name = "SnapToggleButton"
	_snap_toggle_button.icon = IconFactory.make_icon(IconFactory.GRID)
	_snap_toggle_button.tooltip_text = "Grid snap: keep parts on the selected pitch (X)"
	_snap_toggle_button.toggle_mode = true
	_snap_toggle_button.button_pressed = true
	_snap_toggle_button.focus_mode = Control.FOCUS_NONE
	_snap_toggle_button.toggled.connect(_on_snap_toggle_button_toggled)
	_flatten(_snap_toggle_button)
	top_bar.add_child(_snap_toggle_button)

	_snap_step_selector = OptionButton.new()
	_snap_step_selector.name = "SnapStepSelector"
	_snap_step_selector.tooltip_text = "Select grid snapping pitch (mm)"
	_snap_step_selector.focus_mode = Control.FOCUS_NONE
	_snap_step_selector.custom_minimum_size = Vector2(90.0, 0.0)
	for i: int in WorkbenchInteraction.GRID_SNAP_STEPS_MM.size():
		var step_val: float = WorkbenchInteraction.GRID_SNAP_STEPS_MM[i]
		var label_str: String = (
			"%.2f mm" % step_val if not is_equal_approx(step_val, round(step_val)) else "%.1f mm" % step_val
		)
		_snap_step_selector.add_item(label_str, i)
		_snap_step_selector.set_item_metadata(i, step_val)
	_snap_step_selector.select(0)
	_snap_step_selector.item_selected.connect(_on_snap_step_item_selected)
	_flatten(_snap_step_selector)
	top_bar.add_child(_snap_step_selector)
	_add_divider(top_bar)

	_camera_toggle_button = Button.new()
	_camera_toggle_button.name = "CameraToggleButton"
	_camera_toggle_button.icon = _camera_first_person_icon
	_camera_toggle_button.tooltip_text = "Switch to the First-Person camera (Tab)"
	_camera_toggle_button.focus_mode = Control.FOCUS_NONE
	_camera_toggle_button.pressed.connect(func() -> void: camera_toggle_requested.emit())
	_flatten(_camera_toggle_button)
	top_bar.add_child(_camera_toggle_button)
	_add_divider(top_bar)

	_save_project_button = Button.new()
	_save_project_button.name = "SaveProjectButton"
	_save_project_button.icon = IconFactory.make_icon(IconFactory.SAVE)
	_save_project_button.tooltip_text = "Save the project"
	_save_project_button.focus_mode = Control.FOCUS_NONE
	_save_project_button.pressed.connect(func() -> void: open_save_modal())
	_flatten(_save_project_button)
	top_bar.add_child(_save_project_button)

	var main_menu_btn := Button.new()
	main_menu_btn.name = "MainMenuButton"
	main_menu_btn.icon = IconFactory.make_icon(IconFactory.MENU)
	main_menu_btn.tooltip_text = "Pause Menu (Esc)"
	main_menu_btn.focus_mode = Control.FOCUS_NONE
	main_menu_btn.pressed.connect(func() -> void: pause_requested.emit())
	_flatten(main_menu_btn)
	top_bar.add_child(main_menu_btn)

	# Left collapsible Component Library panel (below top bar, above bottom hint)
	_component_library = ComponentLibrary.new()
	_component_library.name = "ComponentLibrary"
	_component_library.component_selected_for_placement.connect(
		func(cid: String) -> void: component_placement_requested.emit(cid)
	)
	_component_library.component_drag_started.connect(
		func(cid: String) -> void: component_drag_requested.emit(cid)
	)
	root.add_child(_component_library)

	# Right collapsible Inspector panel (below top bar, above bottom hint)
	_inspector_panel = InspectorPanel.new()
	_inspector_panel.name = "InspectorPanel"
	_inspector_panel.component_transform_changed.connect(
		func(c: ComponentInstance, x_mm: float, z_mm: float, rot_y_deg: float) -> void:
			component_transform_requested.emit(c, x_mm, z_mm, rot_y_deg)
	)
	_inspector_panel.component_rotate_90_requested.connect(
		func(c: ComponentInstance) -> void: component_rotate_90_requested.emit(c)
	)
	_inspector_panel.component_duplicate_requested.connect(
		func(c: ComponentInstance) -> void: component_duplicate_requested.emit(c)
	)
	_inspector_panel.component_delete_requested.connect(
		func(c: ComponentInstance) -> void: component_delete_requested.emit(c)
	)
	_inspector_panel.wiper_position_changed.connect(
		func(c: ComponentInstance, pos: float) -> void: wiper_position_requested.emit(c, pos)
	)
	_inspector_panel.temperature_changed.connect(
		func(c: ComponentInstance, temp_c: float) -> void: temperature_requested.emit(c, temp_c)
	)
	_inspector_panel.distance_changed.connect(
		func(c: ComponentInstance, cm: float) -> void: distance_requested.emit(c, cm)
	)
	_inspector_panel.board_flip_requested.connect(
		func(c: ComponentInstance) -> void: board_flip_requested.emit(c)
	)
	_inspector_panel.solder_clear_requested.connect(
		func(c: ComponentInstance) -> void: solder_clear_requested.emit(c)
	)
	_inspector_panel.code_edit_requested.connect(
		func(c: ComponentInstance) -> void: _code_editor_panel.edit_board(c.instance_id)
	)
	_inspector_panel.wire_color_changed.connect(
		func(w: WireInstance, c: Color) -> void: wire_color_requested.emit(w, c)
	)
	_inspector_panel.wire_delete_requested.connect(
		func(w: WireInstance) -> void: wire_delete_requested.emit(w)
	)
	_inspector_panel.edit_session_finished.connect(
		func() -> void: edit_session_finished.emit()
	)
	root.add_child(_inspector_panel)

	# Top-center overlay stack: simulation badge, warning banners, pin hover readout, toast
	var top_center_holder := CenterContainer.new()
	top_center_holder.name = "TopCenterOverlayHolder"
	top_center_holder.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_center_holder.offset_top = ComponentLibrary.TOP_OFFSET_PX
	top_center_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_center_holder)

	var top_center_stack := VBoxContainer.new()
	top_center_stack.name = "TopCenterStack"
	top_center_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_center_stack.add_theme_constant_override("separation", 6)
	top_center_holder.add_child(top_center_stack)

	# 0. Active simulation mode badge (visible only while simulating)
	var sim_badge_center := CenterContainer.new()
	sim_badge_center.name = "SimulatingBadgeHolder"
	sim_badge_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_center_stack.add_child(sim_badge_center)

	_simulating_badge = PanelContainer.new()
	_simulating_badge.name = "SimulatingBadge"
	_simulating_badge.visible = false
	_simulating_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_simulating_badge.add_theme_stylebox_override(
		"panel",
		ThemeBuilder._make_box(ThemeBuilder.SURFACE_ACTIVE, ThemeBuilder.ACCENT, 1, 16, 6)
	)
	sim_badge_center.add_child(_simulating_badge)

	_simulating_badge_label = Label.new()
	_simulating_badge_label.name = "SimulatingBadgeLabel"
	_simulating_badge_label.text = "● SIMULATING"
	_simulating_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_simulating_badge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_simulating_badge_label.add_theme_font_size_override("font_size", 14)
	_simulating_badge_label.add_theme_color_override("font_color", ThemeBuilder.ACCENT.lightened(0.45))
	_simulating_badge.add_child(_simulating_badge_label)

	# 2. Prominent red short-circuit warning banner (hidden automatically when zero shorts remain)
	var banner_center := CenterContainer.new()
	banner_center.name = "ShortCircuitBannerHolder"
	banner_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_center_stack.add_child(banner_center)

	_short_circuit_banner = PanelContainer.new()
	_short_circuit_banner.name = "ShortCircuitBanner"
	_short_circuit_banner.visible = false
	_short_circuit_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_short_circuit_banner.add_theme_stylebox_override(
		"panel",
		ThemeBuilder._make_box(Color(0.58, 0.08, 0.10, 0.96), ThemeBuilder.DANGER, 2, 18, 9)
	)
	banner_center.add_child(_short_circuit_banner)

	_short_circuit_label = Label.new()
	_short_circuit_label.name = "ShortCircuitLabel"
	_short_circuit_label.text = ""
	_short_circuit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_short_circuit_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_short_circuit_label.add_theme_font_size_override("font_size", 15)
	_short_circuit_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.94))
	_short_circuit_banner.add_child(_short_circuit_label)

	# 2b. Amber LED overcurrent warning banner (shown during simulation if an LED lacks a resistor)
	var oc_center := CenterContainer.new()
	oc_center.name = "OvercurrentBannerHolder"
	oc_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_center_stack.add_child(oc_center)

	_overcurrent_banner = PanelContainer.new()
	_overcurrent_banner.name = "OvercurrentBanner"
	_overcurrent_banner.visible = false
	_overcurrent_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overcurrent_banner.add_theme_stylebox_override(
		"panel",
		ThemeBuilder._make_box(Color(0.42, 0.22, 0.04, 0.96), ThemeBuilder.ACCENT, 2, 18, 9)
	)
	oc_center.add_child(_overcurrent_banner)

	_overcurrent_label = Label.new()
	_overcurrent_label.name = "OvercurrentLabel"
	_overcurrent_label.text = ""
	_overcurrent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overcurrent_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overcurrent_label.add_theme_font_size_override("font_size", 14)
	_overcurrent_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.84))
	_overcurrent_banner.add_child(_overcurrent_label)

	# 3. Compact top-center pin hover readout (hidden when no pin is hovered)
	var pin_hover_holder := CenterContainer.new()
	pin_hover_holder.name = "PinHoverHolder"
	pin_hover_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_center_stack.add_child(pin_hover_holder)

	_pin_hover_panel = PanelContainer.new()
	_pin_hover_panel.name = "PinHoverReadout"
	_pin_hover_panel.visible = false
	_pin_hover_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin_hover_panel.add_theme_stylebox_override(
		"panel",
		ThemeBuilder._make_box(ThemeBuilder.PANEL_BG, ThemeBuilder.ACCENT, 1, 14, 7)
	)
	pin_hover_holder.add_child(_pin_hover_panel)

	var pin_hover_row := HBoxContainer.new()
	pin_hover_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pin_hover_row.add_theme_constant_override("separation", 8)
	_pin_hover_panel.add_child(pin_hover_row)

	_pin_hover_dot = ColorRect.new()
	_pin_hover_dot.name = "PinHoverDot"
	_pin_hover_dot.custom_minimum_size = Vector2(10.0, 10.0)
	_pin_hover_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pin_hover_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin_hover_dot.color = ThemeBuilder.ACCENT
	pin_hover_row.add_child(_pin_hover_dot)

	_pin_hover_label = Label.new()
	_pin_hover_label.name = "PinHoverLabel"
	_pin_hover_label.text = ""
	_pin_hover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin_hover_label.add_theme_font_size_override("font_size", 14)
	pin_hover_row.add_child(_pin_hover_label)

	# 4. Non-blocking feedback toast (Save/Load notifications)
	var toast_holder := CenterContainer.new()
	toast_holder.name = "ToastHolder"
	toast_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_center_stack.add_child(toast_holder)

	_toast_normal_style = ThemeBuilder._make_box(
		ThemeBuilder.PANEL_BG, ThemeBuilder.ACCENT, 1, 16, 8
	)
	_toast_error_style = ThemeBuilder._make_box(
		ThemeBuilder.DANGER_BG, ThemeBuilder.DANGER, 1, 16, 8
	)

	_toast_panel = PanelContainer.new()
	_toast_panel.name = "ToastPanel"
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override("panel", _toast_normal_style)
	toast_holder.add_child(_toast_panel)

	_toast_label = Label.new()
	_toast_label.name = "ToastLabel"
	_toast_label.text = ""
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.add_theme_font_size_override("font_size", 14)
	_toast_panel.add_child(_toast_label)

	_build_bottom_strip(root)

	# Bottom-center multimeter readout (visible only while the multimeter is active)
	_multimeter_panel = MultimeterPanel.new()
	_multimeter_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_multimeter_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_multimeter_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_multimeter_panel.offset_top = -MULTIMETER_BOTTOM_OFFSET_PX
	_multimeter_panel.offset_bottom = -MULTIMETER_BOTTOM_OFFSET_PX
	_multimeter_panel.mode_selected.connect(
		func(mode: Multimeter.MeterMode) -> void: multimeter_mode_requested.emit(mode)
	)
	_multimeter_panel.clear_requested.connect(
		func() -> void: multimeter_clear_requested.emit()
	)
	root.add_child(_multimeter_panel)

	# Bottom code editor and serial monitor (collapsed to a small handle by default)
	_code_editor_panel = CodeEditorPanel.new()
	_code_editor_panel.name = "CodeEditorPanel"
	_code_editor_panel.open_changed.connect(_on_code_editor_open_changed)
	root.add_child(_code_editor_panel)

	# Pause overlay (hidden by default)
	_pause_overlay = ColorRect.new()
	_pause_overlay.name = "PauseOverlay"
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.color = Color(0.04, 0.05, 0.07, 0.68)
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_overlay.visible = false
	root.add_child(_pause_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.add_child(center)

	var pause_panel := PanelContainer.new()
	pause_panel.name = "PausePanel"
	pause_panel.custom_minimum_size = Vector2(300.0, 0.0)
	center.add_child(pause_panel)

	var pause_margin := MarginContainer.new()
	pause_margin.add_theme_constant_override("margin_left", 24)
	pause_margin.add_theme_constant_override("margin_top", 24)
	pause_margin.add_theme_constant_override("margin_right", 24)
	pause_margin.add_theme_constant_override("margin_bottom", 24)
	pause_panel.add_child(pause_margin)

	var pause_vbox := VBoxContainer.new()
	pause_vbox.add_theme_constant_override("separation", 14)
	pause_margin.add_child(pause_vbox)

	var pause_title := Label.new()
	pause_title.name = "PauseTitle"
	pause_title.text = "Paused"
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_title.add_theme_font_size_override("font_size", 24)
	pause_vbox.add_child(pause_title)

	var pause_sep := HSeparator.new()
	pause_vbox.add_child(pause_sep)

	_add_pause_button(pause_vbox, "ResumeButton", "Resume", func() -> void: resume_requested.emit())
	_add_pause_button(
		pause_vbox, "PauseSaveProjectButton", "Save Project", func() -> void: open_save_modal()
	)
	_add_pause_button(pause_vbox, "PauseSettingsButton", "Settings", open_settings)
	_add_pause_button(pause_vbox, "PauseControlsButton", "Controls", open_controls)
	_add_pause_button(
		pause_vbox, "PauseMainMenuButton", "Main Menu", func() -> void: main_menu_requested.emit()
	)

	# Windows above both the HUD and the PauseOverlay
	_build_save_modal(root)
	_settings_panel = SettingsPanel.new()
	_settings_panel.name = "SettingsPanel"
	_settings_panel.closed.connect(_on_window_closed)
	root.add_child(_settings_panel)
	_controls_panel = ControlsPanel.new()
	_controls_panel.closed.connect(_on_window_closed)
	root.add_child(_controls_panel)


static func _add_pause_button(
	parent: Control, button_name: String, label: String, action: Callable
) -> void:
	var button := Button.new()
	button.name = button_name
	button.text = label
	button.custom_minimum_size = Vector2(0.0, 40.0)
	button.pressed.connect(action)
	parent.add_child(button)


## Bottom-left strip: the compact live circuit status bar and the context hint next to it.
func _build_bottom_strip(root: Control) -> void:
	var bottom_margin := MarginContainer.new()
	bottom_margin.name = "BottomHintMargin"
	bottom_margin.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_margin.add_theme_constant_override("margin_left", 16)
	bottom_margin.add_theme_constant_override("margin_right", BOTTOM_STRIP_RIGHT_MARGIN_PX)
	bottom_margin.add_theme_constant_override("margin_bottom", BOTTOM_STRIP_MARGIN_PX)
	root.add_child(bottom_margin)

	var strip := HBoxContainer.new()
	strip.name = "BottomStrip"
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_constant_override("separation", 6)
	bottom_margin.add_child(strip)

	_circuit_status_normal_style = ThemeBuilder._make_box(
		ThemeBuilder.PANEL_BG, ThemeBuilder.BORDER, 1, 10, 4
	)
	_circuit_status_warning_style = ThemeBuilder._make_box(
		ThemeBuilder.DANGER_BG, ThemeBuilder.DANGER, 1, 10, 4
	)

	_circuit_status_panel = PanelContainer.new()
	_circuit_status_panel.name = "CircuitStatusPanel"
	_circuit_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_circuit_status_panel.add_theme_stylebox_override("panel", _circuit_status_normal_style)
	strip.add_child(_circuit_status_panel)

	var status_row := HBoxContainer.new()
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_theme_constant_override("separation", 8)
	_circuit_status_panel.add_child(status_row)

	_circuit_status_dot = ColorRect.new()
	_circuit_status_dot.name = "CircuitStatusDot"
	_circuit_status_dot.custom_minimum_size = Vector2(7.0, 7.0)
	_circuit_status_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_circuit_status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_circuit_status_dot.color = ThemeBuilder.SUCCESS
	status_row.add_child(_circuit_status_dot)

	_circuit_status_label = Label.new()
	_circuit_status_label.name = "CircuitStatusLabel"
	_circuit_status_label.text = "Components: 0  |  Wires: 0  |  Nets: 0  |  Warnings: 0"
	_circuit_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_circuit_status_label.add_theme_font_size_override("font_size", BOTTOM_STRIP_FONT_SIZE)
	status_row.add_child(_circuit_status_label)

	_hint_label = Label.new()
	_hint_label.name = "HintLabel"
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.add_theme_font_size_override("font_size", BOTTOM_STRIP_FONT_SIZE)
	_hint_label.add_theme_stylebox_override("normal", _circuit_status_normal_style)
	strip.add_child(_hint_label)
	_refresh_hint_label()

	var help_button := Button.new()
	help_button.name = "ControlsHelpButton"
	help_button.text = "?"
	help_button.tooltip_text = "Controls & Shortcuts (F1)"
	help_button.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_compact_button(help_button, 9, 4, BOTTOM_STRIP_FONT_SIZE)
	help_button.pressed.connect(open_controls)
	strip.add_child(help_button)


func _build_save_modal(root: Control) -> void:
	_save_modal = ColorRect.new()
	_save_modal.name = "SaveProjectModal"
	_save_modal.color = Color(0.03, 0.04, 0.06, 0.72)
	_save_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_save_modal.visible = false
	root.add_child(_save_modal)
	_save_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.name = "SaveModalCenter"
	_save_modal.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.name = "SaveModalPanel"
	panel.custom_minimum_size = Vector2(440.0, 0.0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.name = "SaveModalContent"
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.name = "SaveModalTitle"
	title.text = "Save Project"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var prompt_lbl := Label.new()
	prompt_lbl.text = "Project Name"
	prompt_lbl.add_theme_font_size_override("font_size", 14)
	vbox.add_child(prompt_lbl)

	_save_name_input = LineEdit.new()
	_save_name_input.name = "SaveNameInput"
	_save_name_input.placeholder_text = "e.g. esp32_oled_demo"
	_save_name_input.max_length = ProjectSerializer.MAX_NAME_LENGTH
	_save_name_input.text_changed.connect(_on_save_name_changed)
	_save_name_input.text_submitted.connect(func(_t: String) -> void: submit_save_modal())
	vbox.add_child(_save_name_input)

	_save_path_preview_label = Label.new()
	_save_path_preview_label.name = "SavePathPreviewLabel"
	_save_path_preview_label.add_theme_font_size_override("font_size", 12)
	_save_path_preview_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	vbox.add_child(_save_path_preview_label)
	_refresh_save_path_preview()

	_save_error_label = Label.new()
	_save_error_label.name = "SaveErrorLabel"
	_save_error_label.visible = false
	_save_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_save_error_label.add_theme_font_size_override("font_size", 13)
	_save_error_label.add_theme_color_override("font_color", Color(1.0, 0.34, 0.32))
	vbox.add_child(_save_error_label)

	vbox.add_child(HSeparator.new())

	var btn_row := HBoxContainer.new()
	btn_row.name = "SaveModalActions"
	btn_row.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_row)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.add_child(spacer)

	_save_cancel_button = Button.new()
	_save_cancel_button.name = "SaveCancelButton"
	_save_cancel_button.text = "Cancel"
	_save_cancel_button.pressed.connect(close_save_modal)
	btn_row.add_child(_save_cancel_button)

	_save_confirm_button = Button.new()
	_save_confirm_button.name = "SaveConfirmButton"
	_save_confirm_button.text = "Save"
	_save_confirm_button.pressed.connect(submit_save_modal)
	btn_row.add_child(_save_confirm_button)
