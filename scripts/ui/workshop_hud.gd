class_name WorkshopHUD
extends CanvasLayer
## Workshop overlay HUD, which leaves most of the window to the bench: the TactileDock at the bottom, three pills at the top, and
## what they open: the Parts drawer, the multimeter, the oscilloscope, the code editor, the enclosure panel and small popovers. The Inspector comes
## with a selection.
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
## `face` is a side of the enclosure, or "" for the bench.
signal component_face_requested(component: ComponentInstance, face: String)
signal component_duplicate_requested(component: ComponentInstance)
signal component_delete_requested(component: ComponentInstance)
signal component_value_requested(component: ComponentInstance, key: StringName, value: float)
signal live_inputs_requested(component: ComponentInstance, values: Dictionary)
signal board_flip_requested(component: ComponentInstance)
signal solder_clear_requested(component: ComponentInstance)
signal eeprom_clear_requested(component: ComponentInstance)
signal wire_color_requested(wire: WireInstance, color: Color)
signal wire_bends_requested(wire: WireInstance, bends_mm: PackedVector3Array)
signal wire_delete_requested(wire: WireInstance)
## The Save Project, Settings or Controls window opened / closed. The pause overlay may be open below.
signal modal_opened
signal modal_closed
signal save_project_requested(project_name: String)
## Save into the file that the project has already.
signal save_requested
signal undo_requested
signal redo_requested
signal simulation_toggle_requested
signal multimeter_toggle_requested
signal multimeter_mode_requested(mode: Multimeter.MeterMode)
signal multimeter_clear_requested
signal oscilloscope_toggle_requested
## The next click on a pin is for this Oscilloscope.Probe.
signal oscilloscope_clip_requested(probe: int)
signal oscilloscope_close_requested
## Emitted when an Inspector edit run ends (SpinBox focus lost / Enter / color popup closed).
signal edit_session_finished
## Color for new wires, or null for the colors of their pins.
signal wire_default_color_requested(color: Variant)
signal lighting_mode_requested(mode: LightingBuilder.Mode)

## The others are in the Serial Monitor.
const MAX_BANNER_WARNINGS: int = 3
const DEFAULT_TOAST_DURATION_SEC: float = 3.2
const APP_TITLE: String = "MicroLab 3D"
const TOP_BAR_PAD_X_PX: int = 9
const TOP_BAR_PAD_Y_PX: int = 8
const TOP_BAR_FONT_SIZE: int = 13
## Space above and below the lines between the groups of a pill.
const TOP_BAR_DIVIDER_INSET_PX: int = 6
const PILL_PAD_X_PX: int = 7
const PILL_PAD_Y_PX: int = 4
const PILL_RADIUS_PX: int = 16
const SWATCH_PX := Vector2(34.0, 32.0)
## Controls for the active tool, at most three. The interaction code sends the other ones.
const ORBIT_HINT: String = "LMB Select · Drag Move · R Rotate"
const STUDIO_HINT: String = "LMB Select · Drag Orbit · Shift+Drag Pan · Wheel Zoom"
const FIRST_PERSON_HINT: String = "WASD Move · Shift Sprint · Tab Orbit"
const BOTTOM_STRIP_FONT_SIZE: int = 12
const TITLE_MAX_WIDTH_PX: float = 180.0
## The save state springs back from this size when everything is in the file.
const SAVED_BOUNCE_SCALE: float = 1.35
## Kept free above the multimeter for the badge of the running simulation.
const NOTICE_SPACE_PX: float = 38.0

var _title_label: Label
var _camera_mode_label: Label
var _camera_toggle_button: Button
var _save_project_button: Button
var _dock: TactileDock
var _select_tool_button: DockTile
var _wire_tool_button: DockTile
var _solder_tool_button: DockTile
var _snap_toggle_button: Button
var _snap_step_selector: OptionButton
var _undo_button: Button
var _redo_button: Button
var _simulate_button: DockTile
var _multimeter_button: DockTile
var _code_button: DockTile
var _multimeter_panel: MultimeterPanel
var _scope_button: DockTile
var _oscilloscope_panel: OscilloscopePanel
var _tools_flyout: ToolsFlyout
var _active_tool_id: String = "select"
var _is_laying_out: bool = false
var _code_editor_panel: CodeEditorPanel
var _enclosure_button: DockTile
var _wire_popover: Popover
var _quick_settings: Popover
var _quick_settings_button: Button
## LightingBuilder.Mode -> Button
var _lighting_buttons: Dictionary = {}
var _enclosure_panel: EnclosurePanel
var _play_icon: Texture2D
var _stop_icon: Texture2D
var _camera_orbit_icon: Texture2D
var _camera_first_person_icon: Texture2D
var _simulation_running: bool = false
var _updating_snap_ui: bool = false
var _hint_label: Label
var _autosave_chip: HBoxContainer
var _autosave_badge: StateBadge
var _autosave_label: Label
var _autosave_state: String = ""
var _autosave_path: String = ""
var _autosave_error: String = ""
## Whether the project has a file. Without one, saving has to ask for a name.
var _has_project_file: bool = false
var _pause_overlay: ColorRect
var _pause_title_label: Label
var _pause_buttons: Array[Array] = []
var _save_modal: ColorRect
var _save_title_label: Label
var _save_title_is_as: bool = false
var _save_prompt_label: Label
var _save_name_input: LineEdit
var _save_path_preview_label: Label
var _save_error_label: Label
var _save_confirm_button: Button
var _save_cancel_button: Button
var _help_button: Button
var _main_menu_button: Button
var _wire_popover_title: Label
var _wire_auto_swatch: Button
var _wire_swatches: Dictionary = {}
var _lighting_popover_title: Label
var _all_settings_button: Button
var _last_history_state: Array = [false, false, "", ""]
var _last_circuit_status: Array = [0, 0, 0, 0, 0, ""]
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
var _enclosure_readout_panel: PanelContainer
var _enclosure_readout_label: Label
var _pin_hover_panel: PanelContainer
var _pin_hover_dot: StateBadge
var _pin_hover_label: Label
var _circuit_status_panel: PanelContainer
var _circuit_status_dot: StateBadge
var _circuit_status_label: Label
var _circuit_status_normal_style: StyleBoxFlat
var _circuit_status_warning_style: StyleBoxFlat
var _short_circuit_banner: PanelContainer
var _short_circuit_label: Label
var _overcurrent_banner: PanelContainer
var _overcurrent_label: Label
var _compatibility_banner: PanelContainer
var _compatibility_label: Label
var _ground_banner: PanelContainer
var _ground_label: Label
var _damage_banner: PanelContainer
var _damage_label: Label
## The banners that name what the running simulation has found: banner -> its warnings, the most urgent first.
var _live_warnings: Dictionary = {}
var _simulating_badge: PanelContainer
var _simulating_badge_label: Label
var _simulating_mark: StateBadge

var _current_camera_mode_text: String = "Orbit"
var _interaction_hint_override: String = ""

var _top_bar: HBoxContainer
var _center_pill: PanelContainer
## What the pill in the middle shows only for the bench. The Enclosure Studio has its own Undo.
var _bench_pill_controls: Array[Control] = []
var _studio_ui: EnclosureStudioUI
var _top_center_holder: CenterContainer
var _is_studio_active: bool = false
## Controls of the bench that were visible when the Enclosure Studio was opened.
var _hidden_for_studio: Array[Control] = []


func _ready() -> void:
	_build_ui()
	SoundEffects.connect_buttons(_pause_overlay)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _top_bar != null:
		retranslate()


func retranslate() -> void:
	if _snap_toggle_button != null:
		_snap_toggle_button.text = tr("Snap")
		_snap_toggle_button.tooltip_text = tr("Grid snap: keep parts on the selected pitch (X)")
	if _snap_step_selector != null:
		_snap_step_selector.tooltip_text = tr("Select grid snapping pitch (mm)")
	if _save_project_button != null:
		_save_project_button.tooltip_text = tr("Save the project (Ctrl+S)")
	if _help_button != null:
		_help_button.tooltip_text = tr("Controls & Shortcuts (F1)")
	if _quick_settings_button != null:
		_quick_settings_button.tooltip_text = tr("Lighting, camera and settings")
	if _main_menu_button != null:
		_main_menu_button.tooltip_text = tr("Menu: save as, settings, main menu (Esc)")
	if _simulating_badge_label != null:
		_simulating_badge_label.text = tr("SIMULATING")
	if _simulate_button != null:
		_simulate_button.text = tr("Running") if _simulation_running else tr("Simulate")
		_simulate_button.tooltip_text = (
			tr("Stop the live circuit simulation (P)") if _simulation_running else tr("Start the live DC circuit simulation (P)")
		)
	if _is_studio_active:
		_camera_mode_label.text = tr("Enclosure Studio")
	else:
		set_camera_mode(_current_camera_mode_text)
	set_history_state(_last_history_state[0], _last_history_state[1], _last_history_state[2], _last_history_state[3])
	set_circuit_status(
		_last_circuit_status[0], _last_circuit_status[1], _last_circuit_status[2],
		_last_circuit_status[3], _last_circuit_status[4], _last_circuit_status[5]
	)
	if _overcurrent_banner != null and _overcurrent_banner.visible:
		set_overcurrent_warning(true)
	if _has_project_file:
		set_autosave_state(_autosave_state, _autosave_path, _autosave_error)
	if _wire_popover_title != null:
		_wire_popover_title.text = tr("Color of new wires")
	if _wire_auto_swatch != null:
		_wire_auto_swatch.text = tr("Auto")
		_wire_auto_swatch.tooltip_text = tr("By the pins: red for power, black for ground, blue for I2C and so on")
	for color_name: String in _wire_swatches:
		(_wire_swatches[color_name] as Button).tooltip_text = tr(color_name)
	if _lighting_popover_title != null:
		_lighting_popover_title.text = tr("Workshop lighting")
	var day_btn := _lighting_buttons.get(LightingBuilder.Mode.DAYLIGHT) as Button
	if day_btn != null:
		day_btn.text = tr("Daylight Studio")
		day_btn.tooltip_text = tr("Bright, even light")
	var lamp_btn := _lighting_buttons.get(LightingBuilder.Mode.DESK_LAMP) as Button
	if lamp_btn != null:
		lamp_btn.text = tr("Warm Desk Lamp")
		lamp_btn.tooltip_text = tr("An evening at the bench: the lamp and little else")
	if _all_settings_button != null:
		_all_settings_button.text = tr("All settings…")
	if _pause_title_label != null:
		_pause_title_label.text = tr("Paused")
	for pair: Array in _pause_buttons:
		(pair[0] as Button).text = tr(String(pair[1]))
	if _save_title_label != null:
		_save_title_label.text = tr("Save As") if _save_title_is_as else tr("Save Project")
	if _save_prompt_label != null:
		_save_prompt_label.text = tr("Project Name")
	if _save_name_input != null:
		_save_name_input.placeholder_text = tr("e.g. esp32_oled_demo")
	if _save_cancel_button != null:
		_save_cancel_button.text = tr("Cancel")
	if _save_confirm_button != null:
		_save_confirm_button.text = tr("Save")
	_refresh_save_path_preview()
	_refresh_hint_label()


func _process(delta: float) -> void:
	if _toast_panel != null and _toast_panel.visible and _toast_timer_sec > 0.0:
		_toast_timer_sec -= delta
		if _toast_timer_sec <= 0.0:
			hide_toast()
	_keep_notices_clear()


## With a high code editor the multimeter reaches up to the notices, and the oscilloscope can be anywhere. A notice that would lie on
## one of them moves to its side. Only the picture moves, so the stack below the middle pill keeps its layout.
func _keep_notices_clear() -> void:
	if _multimeter_panel == null or _toast_panel == null:
		return
	var in_the_way: Array[Rect2] = []
	for panel: Control in [_multimeter_panel, _oscilloscope_panel]:
		if panel.visible:
			in_the_way.append(panel.get_global_rect())
	for notice: PanelContainer in [
		_short_circuit_banner, _overcurrent_banner, _damage_banner, _ground_banner, _compatibility_banner, _pin_hover_panel,
		_enclosure_readout_panel, _toast_panel,
	]:
		var shift_px: float = _find_notice_shift_px(notice.get_global_rect(), in_the_way) if notice.visible else 0.0
		notice.offset_transform_enabled = shift_px != 0.0
		notice.offset_transform_position = Vector2(shift_px, 0.0)


## The shortest way to the left or right to where nothing is in the way. If there is none, as far left as it goes.
func _find_notice_shift_px(notice: Rect2, in_the_way: Array[Rect2]) -> float:
	var is_free: Callable = func(shift_px: float) -> bool:
		var moved := Rect2(notice.position + Vector2(shift_px, 0.0), notice.size)
		return not in_the_way.any(func(panel: Rect2) -> bool: return moved.intersects(panel))
	if is_free.call(0.0):
		return 0.0
	var width_px: float = _dock.get_viewport_rect().size.x
	if _inspector_panel.is_shown():
		width_px -= HudLayout.SIDE_PANEL_WIDTH_PX + HudLayout.GAP_PX
	var best_px: float = INF
	var farthest_px: float = 0.0
	for panel: Rect2 in in_the_way:
		var left_px: float = maxf(panel.position.x - HudLayout.GAP_PX - notice.end.x, HudLayout.MARGIN_PX - notice.position.x)
		farthest_px = minf(farthest_px, left_px)
		for shift_px: float in [left_px, panel.end.x + HudLayout.GAP_PX - notice.position.x]:
			if (
				absf(shift_px) < absf(best_px) and notice.end.x + shift_px <= width_px - HudLayout.MARGIN_PX
				and is_free.call(shift_px)
			):
				best_px = shift_px
	return best_px if is_finite(best_px) else farthest_px


func _input(event: InputEvent) -> void:
	if is_save_modal_open() and event.is_action_pressed("menu_back"):
		close_save_modal()
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		return
	if not is_popover_open():
		return
	if event.is_action_pressed("menu_back"):
		close_popovers()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_close_popovers_beside((event as InputEventMouseButton).position)


## [panel, button that it belongs to, function that closes it] of every popover that is open.
func _get_open_popovers() -> Array[Array]:
	var open: Array[Array] = []
	if not _component_library.is_collapsed():
		open.append([_component_library.get_panel(), _dock.parts_tile, _component_library.set_collapsed.bind(true)])
	for popover: Popover in [_wire_popover, _tools_flyout, _quick_settings]:
		if popover.is_open():
			open.append([popover, popover.get_anchor_control(), popover.set_open.bind(false)])
	return open


## The Parts drawer, the wire colors, the tools or the quick settings are open.
func is_popover_open() -> bool:
	return not _get_open_popovers().is_empty()


func close_popovers() -> void:
	for entry: Array in _get_open_popovers():
		(entry[2] as Callable).call()


## A click elsewhere closes a popover and still does what it does there. The button of the popover closes it by itself.
func _close_popovers_beside(point_px: Vector2) -> void:
	for entry: Array in _get_open_popovers():
		var is_inside: bool = [entry[0], entry[1]].any(
			func(control: Control) -> bool: return control.get_global_rect().has_point(point_px)
		)
		if not is_inside:
			(entry[2] as Callable).call()


func _on_parts_tile_toggled(is_on: bool) -> void:
	if is_on:
		close_popovers()
	_component_library.set_collapsed(not is_on)


func open_parts() -> void:
	_on_parts_tile_toggled(true)


func _on_wire_tile_pressed() -> void:
	var was_open: bool = _wire_popover.is_open()
	close_popovers()
	tool_requested.emit("wire")
	_wire_popover.set_open(not was_open)


## Another menu that is open does not go away by itself, only with a click. A held button drags something across the dock.
func _on_tools_tile_hovered() -> void:
	if not is_popover_open() and Input.get_mouse_button_mask() == 0:
		_tools_flyout.open_by_hover()


func _on_tools_tile_pressed() -> void:
	_dock.show_tool(_active_tool_id)
	if not _tools_flyout.is_open():
		close_popovers()
	_tools_flyout.click()


func _on_solder_tile_pressed() -> void:
	_tools_flyout.set_open(false)
	tool_requested.emit("select" if _active_tool_id == "solder" else "solder")


func _on_quick_settings_pressed() -> void:
	# The Studio has its own lights and camera
	if _is_studio_active:
		open_settings()
		return
	var was_open: bool = _quick_settings.is_open()
	close_popovers()
	_quick_settings.set_open(not was_open)


func _pick_wire_color(color: Variant) -> void:
	_dock.set_wire_swatch(color)
	_wire_popover.set_open(false)
	wire_default_color_requested.emit(color)


func set_lighting_mode(mode: LightingBuilder.Mode) -> void:
	for key: LightingBuilder.Mode in _lighting_buttons:
		(_lighting_buttons[key] as Button).set_pressed_no_signal(key == mode)


func get_lighting_button(mode: LightingBuilder.Mode) -> Button:
	return _lighting_buttons[mode]


func get_dock() -> TactileDock:
	return _dock


func get_center_pill() -> PanelContainer:
	return _center_pill


func get_wire_popover() -> Popover:
	return _wire_popover


func get_quick_settings() -> Popover:
	return _quick_settings


func get_quick_settings_button() -> Button:
	return _quick_settings_button


func get_autosave_badge() -> StateBadge:
	return _autosave_badge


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


## Reflects the active tool ("select", "wire", "solder", "meter" or "scope") on the dock.
func set_tool_mode(tool_id: String) -> void:
	_active_tool_id = tool_id
	if _select_tool_button != null:
		_select_tool_button.set_on(tool_id == "select")
	if _wire_tool_button != null:
		_wire_tool_button.set_on(tool_id == "wire")
	if _solder_tool_button != null:
		_solder_tool_button.set_on(tool_id == "solder")
	if _dock != null:
		_dock.show_tool(tool_id)


func get_active_tool_id() -> String:
	return _active_tool_id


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


func get_tools_flyout() -> ToolsFlyout:
	return _tools_flyout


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
		_simulate_button.set_on(running)
		_simulate_button.text = tr("Running") if running else tr("Simulate")
		_simulate_button.icon = _stop_icon if running else _play_icon
		_simulate_button.get_icon_view().set_running(running)
		_simulate_button.tooltip_text = (
			tr("Stop the live circuit simulation (P)") if running else tr("Start the live DC circuit simulation (P)")
		)
	if _simulating_badge != null:
		_simulating_badge.visible = running
		UiSpring.finish(_simulating_mark)
		if running:
			UiSpring.breathe(_simulating_mark)
	if not running:
		set_overcurrent_warning(false, "")
		clear_live_warnings()
	if _select_tool_button != null:
		_select_tool_button.disabled = running
	if _wire_tool_button != null:
		_wire_tool_button.disabled = running
	if running:
		_wire_popover.set_open(false)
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
		_multimeter_button.set_on(meter.is_active())
	if _multimeter_panel != null:
		_multimeter_panel.show_meter(meter)


func get_oscilloscope_button() -> Button:
	return _scope_button


func get_oscilloscope_panel() -> OscilloscopePanel:
	return _oscilloscope_panel


## Shows the oscilloscope on its tile and in its window.
func show_oscilloscope(scope: Oscilloscope) -> void:
	if _scope_button != null:
		_scope_button.set_on(scope.is_open())
	if _oscilloscope_panel != null:
		_oscilloscope_panel.show_scope(scope)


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


func get_code_button() -> Button:
	return _code_button


func get_enclosure_button() -> Button:
	return _enclosure_button


func get_enclosure_panel() -> EnclosurePanel:
	return _enclosure_panel


func _on_code_editor_open_changed(is_open: bool) -> void:
	_code_button.set_on(is_open)
	_layout_panels()


## The multimeter is above the code editor, or above the dock while that is closed. The enclosure panel is beside the Inspector or in
## its place. It ends above whatever is below it.
func _layout_panels(is_smooth: bool = true) -> void:
	if _is_laying_out:
		return
	_is_laying_out = true
	var is_code_open: bool = _code_editor_panel.is_open()
	var is_beside: bool = _inspector_panel.is_shown()
	# The code editor cannot grow into what is above it
	var above_px: float = 0.0
	if _multimeter_panel.visible:
		above_px = NOTICE_SPACE_PX + _multimeter_panel.get_combined_minimum_size().y + HudLayout.GAP_PX
	if is_beside and _enclosure_panel.visible:
		above_px = maxf(above_px, _enclosure_panel.get_lowest_height_px() + HudLayout.GAP_PX)
	if _oscilloscope_panel.visible:
		above_px = maxf(above_px, _oscilloscope_panel.get_full_height_px() + HudLayout.GAP_PX)
	_code_editor_panel.set_space_above_px(above_px)
	var bottom_px: float = HudLayout.DOCK_SPACE_PX
	if is_code_open:
		bottom_px += _code_editor_panel.get_height_px() + HudLayout.GAP_PX
	var old_top_px: float = _multimeter_panel.offset_bottom
	_multimeter_panel.offset_top = -bottom_px
	_multimeter_panel.offset_bottom = -bottom_px
	if not is_smooth:
		UiSpring.finish(_multimeter_panel)
	elif not is_zero_approx(old_top_px + bottom_px):
		UiSpring.glide(_multimeter_panel, Vector2(0.0, old_top_px + bottom_px))
	# Folded away, the Inspector leaves its tab at the edge
	var scope_right_px: float = HudLayout.EDGE_TAB_PX.x + HudLayout.GAP_PX
	if is_beside:
		scope_right_px = HudLayout.MARGIN_PX + HudLayout.SIDE_PANEL_WIDTH_PX + HudLayout.GAP_PX
	if _enclosure_panel.visible:
		scope_right_px += EnclosurePanel.PANEL_WIDTH_PX + HudLayout.GAP_PX
	_oscilloscope_panel.set_free_space(scope_right_px, bottom_px)
	_enclosure_panel.set_beside_inspector(is_beside)
	if not is_beside:
		# In the place of the Inspector it is beside the code editor
		bottom_px = minf(bottom_px, CodeEditorPanel.get_occupied_height_px() + HudLayout.GAP_PX) if is_code_open else HudLayout.MARGIN_PX
	_enclosure_panel.set_bottom_offset_px(bottom_px)
	_is_laying_out = false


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
			_overcurrent_label.text = tr(CircuitSimulator.OVERCURRENT_WARNING_TEXT)


## Shows what CompatibilityChecker found. The simulation goes on.
func set_compatibility_warnings(warnings: Array[Dictionary]) -> void:
	_show_live_warnings(_compatibility_banner, _compatibility_label, warnings)


## Shows which circuits touch without a common GND, see GroundChecker.
func set_ground_warnings(warnings: Array[Dictionary]) -> void:
	_show_live_warnings(_ground_banner, _ground_label, warnings)


## Shows what overheats or is burned out, see CircuitSimulator.get_damage_warnings().
func set_damage_warnings(warnings: Array[Dictionary]) -> void:
	_show_live_warnings(_damage_banner, _damage_label, warnings)


func clear_live_warnings() -> void:
	set_damage_warnings([])
	set_ground_warnings([])
	set_compatibility_warnings([])


## A few of the warnings below the top bar, those of the selected part in the Inspector and all of them in the Serial Monitor.
func _show_live_warnings(banner: PanelContainer, label: Label, warnings: Array[Dictionary]) -> void:
	_live_warnings[banner] = warnings
	var messages: PackedStringArray = _get_messages(warnings)
	var text: String = "\n".join(messages.slice(0, MAX_BANNER_WARNINGS))
	if messages.size() > MAX_BANNER_WARNINGS:
		text += "\n" + tr("%d more in the Serial Monitor") % (messages.size() - MAX_BANNER_WARNINGS)
	if label.text != text:
		label.text = text
	banner.visible = not messages.is_empty()
	var all: Array[Dictionary] = []
	for shown: PanelContainer in [_damage_banner, _ground_banner, _compatibility_banner]:
		all.append_array(_live_warnings.get(shown, []))
	_inspector_panel.set_compatibility_warnings(all)
	_code_editor_panel.show_live_warnings(_get_messages(all))


static func _get_messages(warnings: Array[Dictionary]) -> PackedStringArray:
	var messages: PackedStringArray = []
	for warning: Dictionary in warnings:
		if not messages.has(warning["message"]):
			messages.append(warning["message"])
	return messages


func is_ground_banner_visible() -> bool:
	return _ground_banner.visible


func get_ground_banner_text() -> String:
	return _ground_label.text


func is_damage_banner_visible() -> bool:
	return _damage_banner.visible


func get_damage_banner_text() -> String:
	return _damage_label.text


func is_compatibility_banner_visible() -> bool:
	return _compatibility_banner.visible


func get_compatibility_banner_text() -> String:
	return _compatibility_label.text


func is_overcurrent_banner_visible() -> bool:
	return _overcurrent_banner != null and _overcurrent_banner.visible


func get_overcurrent_banner_text() -> String:
	return _overcurrent_label.text if _overcurrent_label != null else ""


## Enables/disables the Undo / Redo buttons and shows the next action name in their tooltips.
func set_history_state(can_undo: bool, can_redo: bool, undo_label: String, redo_label: String) -> void:
	_last_history_state = [can_undo, can_redo, undo_label, redo_label]
	if _undo_button != null:
		_undo_button.disabled = _simulation_running or not can_undo
		_undo_button.tooltip_text = (
			tr("Undo: %s (Ctrl+Z)") % tr(undo_label) if can_undo else tr("Nothing to undo (Ctrl+Z)")
		)
	if _redo_button != null:
		_redo_button.disabled = _simulation_running or not can_redo
		_redo_button.tooltip_text = (
			tr("Redo: %s (Ctrl+Y / Ctrl+Shift+Z)") % tr(redo_label) if can_redo else tr("Nothing to redo (Ctrl+Y)")
		)


func set_selected_wire(wire: WireInstance) -> void:
	if _inspector_panel != null:
		_inspector_panel.set_selected_wire(wire)


func set_selected_component(instance: ComponentInstance) -> void:
	if _inspector_panel != null:
		_inspector_panel.set_selected_component(instance)
	if _code_editor_panel != null and instance != null and instance.is_mcu_board():
		_code_editor_panel.select_board(instance.instance_id)


## Where the Inspector asks how hot the selected part is while simulating, see InspectorPanel.set_thermal_source().
func set_thermal_source(source: Callable) -> void:
	_inspector_panel.set_thermal_source(source)


func refresh_inspector_temperature() -> void:
	_inspector_panel.refresh_temperature()


func refresh_inspector_readouts() -> void:
	if _inspector_panel != null:
		_inspector_panel.refresh_live_readouts()


func refresh_inspector_transform() -> void:
	if _inspector_panel != null:
		_inspector_panel.refresh_transform()


## True while an enclosure is shown that parts can be fixed to.
func set_enclosure_active(is_active: bool) -> void:
	_inspector_panel.get_panel_mount_section().set_enclosure_active(is_active)


func get_studio_ui() -> EnclosureStudioUI:
	return _studio_ui


func get_studio_bar() -> StudioBar:
	return _studio_ui.get_bar()


func is_studio_active() -> bool:
	return _is_studio_active


## In the Enclosure Studio only the project, the music, the save state and the windows stay, and the EnclosureStudioUI takes the place
## of all that is for the bench. Afterwards, what was open is open again.
func set_studio_active(is_active: bool) -> void:
	if is_active == _is_studio_active:
		return
	_is_studio_active = is_active
	close_popovers()
	_studio_ui.set_active(is_active)
	_top_center_holder.offset_top = EnclosureStudioUI.PANELS_TOP_PX if is_active else HudLayout.PANEL_TOP_PX
	if is_active:
		var for_bench: Array[Control] = [
			_dock, _component_library, _inspector_panel, _enclosure_panel, _multimeter_panel, _oscilloscope_panel, _code_editor_panel,
			_circuit_status_panel,
			_simulating_badge, _short_circuit_banner, _overcurrent_banner, _damage_banner, _ground_banner, _compatibility_banner,
			_pin_hover_panel,
		]
		for_bench.append_array(_bench_pill_controls)
		for control: Control in for_bench:
			UiSpring.finish(control)
			if control.visible:
				_hidden_for_studio.append(control)
				control.visible = false
		_camera_mode_label.text = tr("Enclosure Studio")
	else:
		for control: Control in _hidden_for_studio:
			control.visible = true
		_hidden_for_studio.clear()
		set_camera_mode(_current_camera_mode_text)
	_refresh_center_pill()
	_refresh_hint_label()
	for part: Control in [_top_bar, _top_center_holder, _hint_label]:
		part.theme = _studio_ui.theme if is_active else null
		StudioTheme.apply(part, is_active)


## Call it for a part of the upper edge that got new colors, because these are for the bench.
func _keep_look(part: Control) -> void:
	if _is_studio_active:
		StudioTheme.apply(part, true)


## In the Studio the save state is all that is left of the pill.
func _refresh_center_pill() -> void:
	# See-through and not hidden: the bar needs it to keep both sides equal
	var is_empty: bool = _is_studio_active and not _autosave_chip.visible
	_center_pill.modulate.a = 0.0 if is_empty else 1.0
	_center_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE if is_empty else Control.MOUSE_FILTER_STOP


## Size of the enclosure while one of its faces is dragged, or of a shape in the Enclosure Studio. "" hides it.
func set_enclosure_readout(text: String) -> void:
	_enclosure_readout_label.text = text
	_enclosure_readout_panel.visible = not text.is_empty()


func get_enclosure_readout_text() -> String:
	return _enclosure_readout_label.text if _enclosure_readout_panel.visible else ""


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
	_last_circuit_status = [component_count, wire_count, net_count, warning_count, short_circuit_count, warning_text]
	var shorts: int = warning_count if short_circuit_count < 0 else short_circuit_count
	if _circuit_status_label != null:
		_circuit_status_label.text = (
			tr("Components: %d  |  Wires: %d  |  Nets: %d  |  Warnings: %d")
			% [component_count, wire_count, net_count, warning_count]
		)
	var has_warn: bool = warning_count > 0 or shorts > 0
	if _circuit_status_dot != null:
		if has_warn:
			_circuit_status_dot.show_state(IconFactory.ALERT, ThemeBuilder.DANGER)
		else:
			_circuit_status_dot.show_state(IconFactory.DOT, ThemeBuilder.SUCCESS)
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
			_short_circuit_label.text = tr(CircuitGraph.SHORT_CIRCUIT_WARNING_TEXT)
		else:
			_short_circuit_label.text = tr("%s (%d nets)") % [tr(CircuitGraph.SHORT_CIRCUIT_WARNING_TEXT), shorts]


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
		close_popovers()
		_set_focus_scope(_pause_overlay)
		_pause_overlay.visible = true


func get_settings_panel() -> SettingsPanel:
	return _settings_panel


func is_settings_open() -> bool:
	return _settings_panel != null and _settings_panel.visible


func open_settings() -> void:
	close_popovers()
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
	close_popovers()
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
	return (
		is_pause_open() or is_save_modal_open() or is_settings_open() or is_controls_open() or is_export_dialog_open()
	)


## The file dialog of the enclosure panel.
func is_export_dialog_open() -> bool:
	return _enclosure_panel != null and _enclosure_panel.is_export_dialog_open()


func _on_export_dialog_changed(is_open: bool) -> void:
	if is_open:
		modal_opened.emit()
	else:
		_on_window_closed()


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
	_enclosure_panel.set_project_name(_current_project_name)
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


## The Save buttons and Ctrl+S.
func request_save() -> void:
	if _has_project_file:
		save_requested.emit()
	else:
		open_save_modal()


## Asks for the name of a copy. The project goes on in that copy.
func open_save_as_modal() -> void:
	open_save_modal(
		ProjectSerializer.make_unique_name(_current_project_name, _projects_dir_hint) if _has_project_file else ""
	)
	_save_title_is_as = true
	_save_title_label.text = tr("Save As")


## Flat icon and text in the pill at the top that say whether everything is in the file. `state` is one of AutosaveManager's. It is hidden
## while the project has no file.
func set_autosave_state(state: String, project_path: String, error: String = "") -> void:
	_autosave_path = project_path
	_autosave_error = error
	_has_project_file = not project_path.is_empty()
	_autosave_label.visible = _has_project_file
	_autosave_chip.visible = _has_project_file
	_refresh_center_pill()
	var icon_id: String = IconFactory.CHECK_CIRCLE
	var badge_color: Color = ThemeBuilder.SUCCESS
	var text: String = tr("Saved")
	var tip: String = tr("Every change is saved by itself to %s") % project_path
	var color: Color = ThemeBuilder.TEXT_MUTED
	if ProjectSerializer.is_example_path(project_path):
		text = tr("Example")
		tip = tr("Your first change makes a copy of this example in your projects")
		icon_id = IconFactory.RING
		badge_color = ThemeBuilder.TEXT_MUTED
	match state:
		AutosaveManager.STATE_DIRTY:
			text = tr("Unsaved…")
			icon_id = IconFactory.RING_DOT
			badge_color = ThemeBuilder.ACCENT
		AutosaveManager.STATE_SAVING:
			text = tr("Saving…")
			icon_id = IconFactory.RING
			badge_color = ThemeBuilder.ACCENT
		AutosaveManager.STATE_ERROR:
			text = tr("Not saved")
			tip = error
			color = ThemeBuilder.DANGER_TEXT
			icon_id = IconFactory.ALERT
			badge_color = ThemeBuilder.DANGER
	_autosave_badge.show_state(icon_id, badge_color)
	if state == AutosaveManager.STATE_SAVED and _autosave_state in [AutosaveManager.STATE_DIRTY, AutosaveManager.STATE_SAVING]:
		UiSpring.pulse_wink(_autosave_badge, SAVED_BOUNCE_SCALE)
	_autosave_state = state
	_autosave_label.text = text
	_autosave_label.tooltip_text = tip
	_autosave_label.add_theme_color_override("font_color", color)
	_keep_look(_autosave_chip)


## "" while it is hidden.
func get_autosave_text() -> String:
	return _autosave_label.text if _autosave_label.visible else ""


func open_save_modal(default_name: String = "") -> void:
	if _save_modal == null:
		return
	close_popovers()
	_save_title_is_as = false
	_save_title_label.text = tr("Save Project")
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
		ThemeBuilder.DANGER_TEXT if is_error else ThemeBuilder.TEXT_PRIMARY
	)
	_keep_look(_toast_panel)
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
		_save_path_preview_label.text = tr("Saves to %s/<name>%s") % [
			_projects_dir_hint,
			ProjectSerializer.FILE_EXTENSION,
		]
	else:
		_save_path_preview_label.text = tr("File: %s") % ProjectSerializer.make_project_path(
			clean_name,
			_projects_dir_hint
		)


func set_camera_mode(mode_text: String) -> void:
	_current_camera_mode_text = mode_text
	if _camera_mode_label != null:
		_camera_mode_label.text = tr("Camera: %s") % tr(mode_text)
	if _camera_toggle_button != null:
		# The button shows the mode it switches to
		var to_orbit: bool = mode_text == "First-Person"
		_camera_toggle_button.icon = _camera_orbit_icon if to_orbit else _camera_first_person_icon
		_camera_toggle_button.text = tr("Orbit camera") if to_orbit else tr("First-Person camera")
		_camera_toggle_button.tooltip_text = (
			tr("Switch to the %s camera (Tab)") % tr("Orbit" if to_orbit else "First-Person")
		)
	_refresh_hint_label()


func _refresh_hint_label() -> void:
	if _hint_label == null:
		return
	if _is_studio_active:
		_hint_label.text = tr(STUDIO_HINT)
		return
	if not _interaction_hint_override.is_empty():
		_hint_label.text = _interaction_hint_override
		return
	if _current_camera_mode_text == "First-Person":
		_hint_label.text = tr(FIRST_PERSON_HINT)
	else:
		_hint_label.text = tr(ORBIT_HINT)


func _on_snap_toggle_button_toggled(pressed: bool) -> void:
	if _updating_snap_ui:
		return
	grid_snap_toggled.emit(pressed)


func _on_snap_step_item_selected(index: int) -> void:
	if _updating_snap_ui or _snap_step_selector == null:
		return
	var step_mm: float = float(_snap_step_selector.get_item_metadata(index))
	grid_snap_step_selected.emit(step_mm)


func _make_flat_button(btn_name: String, icon_id: String, tip: String) -> Button:
	var btn := Button.new()
	btn.name = btn_name
	if not icon_id.is_empty():
		btn.icon = IconFactory.make_icon(icon_id)
	btn.tooltip_text = tip
	btn.focus_mode = Control.FOCUS_NONE
	_flatten(btn)
	return btn


static func _flatten(btn: Button) -> void:
	ThemeBuilder.apply_flat_button(btn, TOP_BAR_PAD_X_PX, TOP_BAR_PAD_Y_PX, TOP_BAR_FONT_SIZE)


## Thin line between two groups of a pill.
static func _add_divider(bar: HBoxContainer, space_px: int = 5) -> Control:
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
	return margin


func _build_ui() -> void:
	var root := Control.new()
	root.name = "HUDRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = ThemeBuilder.build_tactile_theme()
	add_child(root)

	_build_top_bar(root)
	_build_side_panels(root)
	_build_notices(root)
	_build_bottom_left(root)
	_build_dock(root)
	_build_bottom_panels(root)
	# A warning must not be behind a panel
	root.move_child(_top_center_holder, -1)
	_build_popovers(root)
	# So that everything comes out from behind the dock
	root.move_child(_dock, -1)
	_build_pause_overlay(root)
	# Windows above both the HUD and the PauseOverlay
	_build_save_modal(root)
	_settings_panel = SettingsPanel.new()
	_settings_panel.name = "SettingsPanel"
	_settings_panel.closed.connect(_on_window_closed)
	root.add_child(_settings_panel)
	_controls_panel = ControlsPanel.new()
	_controls_panel.closed.connect(_on_window_closed)
	root.add_child(_controls_panel)
	_layout_panels()


## Three paper pills over the bench: the project on the left, Undo, snapping and the save state in the middle, and the windows on
## the right. Between them the mouse reaches the bench.
func _build_top_bar(root: Control) -> void:
	var top_margin := MarginContainer.new()
	top_margin.name = "TopBarMargin"
	top_margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["margin_left", "margin_right"]:
		top_margin.add_theme_constant_override(side, int(HudLayout.MARGIN_PX))
	top_margin.add_theme_constant_override("margin_top", int(HudLayout.TOP_BAR_TOP_PX))
	root.add_child(top_margin)

	_top_bar = HBoxContainer.new()
	_top_bar.name = "TopBar"
	_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_theme_constant_override("separation", int(HudLayout.GAP_PX))
	top_margin.add_child(_top_bar)
	# Both sides get the same width, which keeps the pill in the middle of the window
	_build_project_pill(_add_top_slot("LeftSlot", BoxContainer.ALIGNMENT_BEGIN))
	_build_center_pill(_top_bar)
	_build_window_pill(_add_top_slot("RightSlot", BoxContainer.ALIGNMENT_END))


func _add_top_slot(slot_name: String, slot_alignment: BoxContainer.AlignmentMode) -> HBoxContainer:
	var slot := HBoxContainer.new()
	slot.name = slot_name
	slot.alignment = slot_alignment
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_child(slot)
	return slot


static func _add_pill(parent: Control, pill_name: String) -> HBoxContainer:
	var pill := PanelContainer.new()
	pill.name = pill_name
	pill.mouse_filter = Control.MOUSE_FILTER_STOP
	pill.add_theme_stylebox_override("panel", ThemeBuilder.make_card_box(PILL_PAD_X_PX, PILL_PAD_Y_PX, PILL_RADIUS_PX))
	parent.add_child(pill)
	var row := HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 2)
	pill.add_child(row)
	return row


func _build_project_pill(slot: HBoxContainer) -> void:
	var row: HBoxContainer = _add_pill(slot, "ProjectPill")
	var gap := Control.new()
	gap.custom_minimum_size.x = 6.0
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	_title_label = Label.new()
	_title_label.name = "TitleLabel"
	_title_label.text = APP_TITLE
	ThemeBuilder.apply_title_font(_title_label)
	_title_label.add_theme_font_size_override("font_size", 15)
	row.add_child(_title_label)
	_fit_title_label()
	_add_divider(row, 10)

	_camera_mode_label = Label.new()
	_camera_mode_label.name = "CameraModeLabel"
	_camera_mode_label.text = tr("Camera: %s") % tr("Orbit")
	_camera_mode_label.add_theme_font_size_override("font_size", 13)
	_camera_mode_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	row.add_child(_camera_mode_label)
	var end_gap: Control = gap.duplicate()
	row.add_child(end_gap)
	slot.add_child(MusicStrip.new())


func _build_center_pill(bar: HBoxContainer) -> void:
	var row: HBoxContainer = _add_pill(bar, "CenterPill")
	_center_pill = row.get_parent()
	_undo_button = _make_flat_button("UndoButton", IconFactory.UNDO, tr("Nothing to undo (Ctrl+Z)"))
	_undo_button.disabled = true
	_undo_button.pressed.connect(func() -> void: undo_requested.emit())
	row.add_child(_undo_button)
	_redo_button = _make_flat_button("RedoButton", IconFactory.REDO, tr("Nothing to redo (Ctrl+Y)"))
	_redo_button.disabled = true
	_redo_button.pressed.connect(func() -> void: redo_requested.emit())
	row.add_child(_redo_button)
	var history_line: Control = _add_divider(row)

	_snap_toggle_button = _make_flat_button("SnapToggleButton", IconFactory.GRID, tr("Grid snap: keep parts on the selected pitch (X)"))
	_snap_toggle_button.text = tr("Snap")
	_snap_toggle_button.toggle_mode = true
	_snap_toggle_button.button_pressed = true
	_snap_toggle_button.toggled.connect(_on_snap_toggle_button_toggled)
	row.add_child(_snap_toggle_button)

	_snap_step_selector = OptionButton.new()
	_snap_step_selector.name = "SnapStepSelector"
	_snap_step_selector.tooltip_text = tr("Select grid snapping pitch (mm)")
	_snap_step_selector.focus_mode = Control.FOCUS_NONE
	_snap_step_selector.custom_minimum_size = Vector2(94.0, 0.0)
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
	row.add_child(_snap_step_selector)

	_autosave_chip = HBoxContainer.new()
	_autosave_chip.name = "AutosaveChip"
	_autosave_chip.visible = false
	_autosave_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_autosave_chip.add_theme_constant_override("separation", 7)
	row.add_child(_autosave_chip)
	var chip_line: Control = _add_divider(_autosave_chip, 4)
	_autosave_badge = StateBadge.new(IconFactory.CHECK_CIRCLE)
	_autosave_badge.name = "AutosaveBadge"
	_autosave_chip.add_child(_autosave_badge)
	_autosave_label = Label.new()
	_autosave_label.name = "AutosaveLabel"
	_autosave_label.visible = false
	# As wide as its longest text, so that the pill keeps its size
	_autosave_label.custom_minimum_size.x = 66.0
	_autosave_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_autosave_label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_NAME_FONT_SIZE)
	_autosave_chip.add_child(_autosave_label)
	_bench_pill_controls = [_undo_button, _redo_button, history_line, _snap_toggle_button, _snap_step_selector, chip_line]


func _build_window_pill(slot: HBoxContainer) -> void:
	var row: HBoxContainer = _add_pill(slot, "WindowPill")
	_save_project_button = _make_flat_button("SaveProjectButton", IconFactory.SAVE, tr("Save the project (Ctrl+S)"))
	_save_project_button.pressed.connect(request_save)
	row.add_child(_save_project_button)
	_add_divider(row)

	var help_button: Button = _make_flat_button("ControlsHelpButton", "", tr("Controls & Shortcuts (F1)"))
	help_button.text = "?"
	help_button.custom_minimum_size.x = 36.0
	help_button.add_theme_font_override("font", ThemeBuilder.build_title_font())
	help_button.add_theme_font_size_override("font_size", 16)
	help_button.pressed.connect(open_controls)
	_help_button = help_button
	row.add_child(help_button)

	_quick_settings_button = _make_flat_button("QuickSettingsButton", IconFactory.SETTINGS, tr("Lighting, camera and settings"))
	_quick_settings_button.pressed.connect(_on_quick_settings_pressed)
	row.add_child(_quick_settings_button)

	var main_menu_btn: Button = _make_flat_button("MainMenuButton", IconFactory.MENU, tr("Menu: save as, settings, main menu (Esc)"))
	main_menu_btn.pressed.connect(func() -> void: pause_requested.emit())
	_main_menu_button = main_menu_btn
	row.add_child(main_menu_btn)


func _build_side_panels(root: Control) -> void:
	_inspector_panel = InspectorPanel.new()
	_inspector_panel.name = "InspectorPanel"
	_inspector_panel.component_transform_changed.connect(
		func(c: ComponentInstance, x_mm: float, z_mm: float, rot_y_deg: float) -> void:
			component_transform_requested.emit(c, x_mm, z_mm, rot_y_deg)
	)
	_inspector_panel.component_rotate_90_requested.connect(
		func(c: ComponentInstance) -> void: component_rotate_90_requested.emit(c)
	)
	_inspector_panel.component_face_requested.connect(
		func(c: ComponentInstance, face: String) -> void: component_face_requested.emit(c, face)
	)
	_inspector_panel.component_duplicate_requested.connect(
		func(c: ComponentInstance) -> void: component_duplicate_requested.emit(c)
	)
	_inspector_panel.component_delete_requested.connect(
		func(c: ComponentInstance) -> void: component_delete_requested.emit(c)
	)
	_inspector_panel.component_value_changed.connect(
		func(c: ComponentInstance, key: StringName, value: float) -> void:
			component_value_requested.emit(c, key, value)
	)
	_inspector_panel.live_inputs_changed.connect(
		func(c: ComponentInstance, values: Dictionary) -> void: live_inputs_requested.emit(c, values)
	)
	_inspector_panel.board_flip_requested.connect(
		func(c: ComponentInstance) -> void: board_flip_requested.emit(c)
	)
	_inspector_panel.solder_clear_requested.connect(
		func(c: ComponentInstance) -> void: solder_clear_requested.emit(c)
	)
	_inspector_panel.eeprom_clear_requested.connect(
		func(c: ComponentInstance) -> void: eeprom_clear_requested.emit(c)
	)
	_inspector_panel.code_edit_requested.connect(
		func(c: ComponentInstance) -> void: _code_editor_panel.edit_board(c.instance_id)
	)
	_inspector_panel.wire_color_changed.connect(
		func(w: WireInstance, c: Color) -> void: wire_color_requested.emit(w, c)
	)
	_inspector_panel.wire_bends_changed.connect(
		func(w: WireInstance, bends_mm: PackedVector3Array) -> void: wire_bends_requested.emit(w, bends_mm)
	)
	_inspector_panel.wire_delete_requested.connect(
		func(w: WireInstance) -> void: wire_delete_requested.emit(w)
	)
	_inspector_panel.edit_session_finished.connect(
		func() -> void: edit_session_finished.emit()
	)
	root.add_child(_inspector_panel)
	_inspector_panel.shown_changed.connect(func(_is_shown: bool) -> void: _layout_panels())

	# Enclosure panel beside the Inspector (hidden by default)
	_enclosure_panel = EnclosurePanel.new()
	_enclosure_panel.edit_finished.connect(func() -> void: edit_session_finished.emit())
	_enclosure_panel.export_dialog_changed.connect(_on_export_dialog_changed)
	root.add_child(_enclosure_panel)

	_studio_ui = EnclosureStudioUI.new()
	root.add_child(_studio_ui)
	_studio_ui.get_inspector().edit_finished.connect(func() -> void: edit_session_finished.emit())


## Stack below the pill in the middle: simulation badge, warning banners, pin readout and toast.
func _build_notices(root: Control) -> void:
	_top_center_holder = CenterContainer.new()
	_top_center_holder.name = "TopCenterOverlayHolder"
	_top_center_holder.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_center_holder.offset_top = HudLayout.PANEL_TOP_PX
	_top_center_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_top_center_holder)

	var stack := VBoxContainer.new()
	stack.name = "TopCenterStack"
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 6)
	_top_center_holder.add_child(stack)

	_simulating_badge_label = _add_notice(stack, "SimulatingBadge", "SimulatingBadgeLabel", ThemeBuilder.make_card_box(14, 5, 12), 13)
	_simulating_badge_label.text = tr("SIMULATING")
	_simulating_badge_label.add_theme_font_override("font", ThemeBuilder.build_title_font())
	_simulating_badge_label.add_theme_color_override("font_color", ThemeBuilder.SUCCESS)
	_simulating_badge = _get_notice_panel(_simulating_badge_label)
	_simulating_mark = StateBadge.new(IconFactory.DOT, 12)
	_simulating_mark.name = "SimulatingMark"
	_simulating_mark.color = ThemeBuilder.SUCCESS
	_add_notice_mark(_simulating_badge_label, _simulating_mark)

	# Bakelite red and copper plates with white text: these two must not be overlooked
	_short_circuit_label = _add_notice(
		stack, "ShortCircuitBanner", "ShortCircuitLabel", ThemeBuilder.make_plate_box(ThemeBuilder.DANGER, 18, 8), 15
	)
	_short_circuit_label.add_theme_color_override("font_color", Color.WHITE)
	_short_circuit_banner = _get_notice_panel(_short_circuit_label)
	_overcurrent_label = _add_notice(
		stack, "OvercurrentBanner", "OvercurrentLabel", ThemeBuilder.make_plate_box(ThemeBuilder.ACCENT_TEXT, 18, 8), 14
	)
	_overcurrent_label.add_theme_color_override("font_color", Color.WHITE)
	_overcurrent_banner = _get_notice_panel(_overcurrent_label)

	_damage_label = _add_notice(stack, "DamageBanner", "DamageLabel", ThemeBuilder.make_plate_box(ThemeBuilder.TERRACOTTA, 16, 7), 13)
	_damage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_damage_label.add_theme_color_override("font_color", Color.WHITE)
	_damage_banner = _get_notice_panel(_damage_label)
	var flame := StateBadge.new(IconFactory.ALERT, 16)
	flame.color = Color.WHITE
	_add_notice_mark(_damage_label, flame)

	# Circuits without a common GND, and parts that do not go together. Paper instead of a plate, because the simulation goes on
	var amber_box: StyleBoxFlat = ThemeBuilder.make_card_box(14, 6, 12)
	amber_box.bg_color = ThemeBuilder.AMBER_BG
	amber_box.border_color = ThemeBuilder.AMBER
	_ground_label = _add_notice(stack, "GroundBanner", "GroundLabel", amber_box, 13)
	_ground_banner = _get_notice_panel(_ground_label)
	_compatibility_label = _add_notice(stack, "CompatibilityBanner", "CompatibilityLabel", amber_box, 13)
	_compatibility_banner = _get_notice_panel(_compatibility_label)
	for label: Label in [_ground_label, _compatibility_label]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.add_theme_color_override("font_color", ThemeBuilder.AMBER_TEXT)
		var alert := StateBadge.new(IconFactory.ALERT, 16)
		alert.color = ThemeBuilder.AMBER_TEXT
		_add_notice_mark(label, alert)

	_pin_hover_label = _add_notice(stack, "PinHoverReadout", "PinHoverLabel", ThemeBuilder.make_card_box(14, 5, 12), 14)
	_pin_hover_panel = _get_notice_panel(_pin_hover_label)
	_pin_hover_dot = StateBadge.new()
	_pin_hover_dot.name = "PinHoverDot"
	_add_notice_mark(_pin_hover_label, _pin_hover_dot)

	# Size of the enclosure while a face is dragged
	_enclosure_readout_label = _add_notice(stack, "EnclosureReadout", "EnclosureReadoutLabel", ThemeBuilder.make_card_box(14, 5, 12), 14)
	_enclosure_readout_panel = _get_notice_panel(_enclosure_readout_label)

	_toast_normal_style = ThemeBuilder.make_card_box(16, 7, 12)
	_toast_error_style = ThemeBuilder.make_card_box(16, 7, 12)
	_toast_error_style.bg_color = ThemeBuilder.DANGER_BG
	_toast_error_style.border_color = ThemeBuilder.DANGER
	_toast_label = _add_notice(stack, "ToastPanel", "ToastLabel", _toast_normal_style, 14)
	_toast_panel = _get_notice_panel(_toast_label)


## Adds a hidden line to the stack and returns its label.
static func _add_notice(stack: VBoxContainer, panel_name: String, label_name: String, box: StyleBox, font_size: int) -> Label:
	var holder := CenterContainer.new()
	holder.name = panel_name + "Holder"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(holder)
	var panel := PanelContainer.new()
	panel.name = panel_name
	panel.visible = false
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", box)
	holder.add_child(panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var label := Label.new()
	label.name = label_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	row.add_child(label)
	return label


static func _get_notice_panel(label: Label) -> PanelContainer:
	return label.get_parent().get_parent() as PanelContainer


static func _add_notice_mark(label: Label, mark: Control) -> void:
	label.add_sibling(mark)
	label.get_parent().move_child(mark, 0)


## The control hint and the live circuit status, one above the other in the corner beside the dock.
func _build_bottom_left(root: Control) -> void:
	var strip := VBoxContainer.new()
	strip.name = "BottomStrip"
	strip.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	strip.offset_left = HudLayout.MARGIN_PX
	strip.offset_bottom = -HudLayout.DOCK_BOTTOM_PX
	strip.offset_top = strip.offset_bottom
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_constant_override("separation", 6)
	root.add_child(strip)

	_circuit_status_normal_style = ThemeBuilder.make_card_box(10, 3, 9)
	_circuit_status_warning_style = ThemeBuilder.make_card_box(10, 3, 9)
	_circuit_status_warning_style.bg_color = ThemeBuilder.DANGER_BG
	_circuit_status_warning_style.border_color = ThemeBuilder.DANGER

	_hint_label = Label.new()
	_hint_label.name = "HintLabel"
	_hint_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.add_theme_font_size_override("font_size", BOTTOM_STRIP_FONT_SIZE)
	_hint_label.add_theme_stylebox_override("normal", _circuit_status_normal_style)
	strip.add_child(_hint_label)
	_refresh_hint_label()

	_circuit_status_panel = PanelContainer.new()
	_circuit_status_panel.name = "CircuitStatusPanel"
	_circuit_status_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_circuit_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_circuit_status_panel.add_theme_stylebox_override("panel", _circuit_status_normal_style)
	strip.add_child(_circuit_status_panel)
	var status_row := HBoxContainer.new()
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_row.add_theme_constant_override("separation", 8)
	_circuit_status_panel.add_child(status_row)
	_circuit_status_dot = StateBadge.new(IconFactory.DOT, 12)
	_circuit_status_dot.name = "CircuitStatusDot"
	_circuit_status_dot.color = ThemeBuilder.SUCCESS
	status_row.add_child(_circuit_status_dot)
	_circuit_status_label = Label.new()
	_circuit_status_label.name = "CircuitStatusLabel"
	_circuit_status_label.text = tr("Components: %d  |  Wires: %d  |  Nets: %d  |  Warnings: %d") % [0, 0, 0, 0]
	_circuit_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_circuit_status_label.add_theme_font_size_override("font_size", BOTTOM_STRIP_FONT_SIZE)
	status_row.add_child(_circuit_status_label)


func _build_dock(root: Control) -> void:
	_dock = TactileDock.new()
	_dock.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_dock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_dock.offset_top = -HudLayout.DOCK_BOTTOM_PX
	_dock.offset_bottom = -HudLayout.DOCK_BOTTOM_PX
	root.add_child(_dock)

	_play_icon = _dock.simulate_tile.icon
	_stop_icon = IconFactory.make_icon(IconFactory.STOP, 24)
	_simulate_button = _dock.simulate_tile
	_simulate_button.tooltip_text = tr("Start the live DC circuit simulation (P)")
	_simulate_button.pressed.connect(func() -> void: simulation_toggle_requested.emit())
	_code_button = _dock.code_tile
	_code_button.toggled.connect(func(is_on: bool) -> void: _code_editor_panel.set_open(is_on))
	_enclosure_button = _dock.enclosure_tile
	_enclosure_button.toggled.connect(func(is_on: bool) -> void: _enclosure_panel.set_open(is_on))
	_enclosure_panel.open_changed.connect(_dock.enclosure_tile.set_on)
	_select_tool_button = _dock.select_tile
	_select_tool_button.pressed.connect(func() -> void: tool_requested.emit("select"))
	_wire_tool_button = _dock.wire_tile
	_wire_tool_button.pressed.connect(_on_wire_tile_pressed)


## What opens above the dock and stays open.
func _build_bottom_panels(root: Control) -> void:
	# Multimeter readout (visible only while the multimeter is active)
	_multimeter_panel = MultimeterPanel.new()
	_multimeter_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_multimeter_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_multimeter_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_multimeter_panel.mode_selected.connect(
		func(mode: Multimeter.MeterMode) -> void: multimeter_mode_requested.emit(mode)
	)
	_multimeter_panel.clear_requested.connect(
		func() -> void: multimeter_clear_requested.emit()
	)
	root.add_child(_multimeter_panel)

	_oscilloscope_panel = OscilloscopePanel.new()
	_oscilloscope_panel.clip_requested.connect(func(probe: int) -> void: oscilloscope_clip_requested.emit(probe))
	_oscilloscope_panel.close_requested.connect(func() -> void: oscilloscope_close_requested.emit())
	root.add_child(_oscilloscope_panel)

	# Code editor and serial monitor
	_code_editor_panel = CodeEditorPanel.new()
	_code_editor_panel.name = "CodeEditorPanel"
	_code_editor_panel.open_changed.connect(_on_code_editor_open_changed)
	root.add_child(_code_editor_panel)
	_code_editor_panel.height_changed.connect(_layout_panels.bind(false))
	_oscilloscope_panel.height_changed.connect(_layout_panels.bind(false))
	for panel: Control in [_multimeter_panel, _enclosure_panel, _oscilloscope_panel]:
		panel.visibility_changed.connect(_layout_panels.bind(false))


## What pops up from a button and closes with the next click elsewhere.
func _build_popovers(root: Control) -> void:
	_component_library = ComponentLibrary.new()
	_component_library.name = "ComponentLibrary"
	_component_library.component_selected_for_placement.connect(
		func(cid: String) -> void: component_placement_requested.emit(cid)
	)
	_component_library.component_drag_started.connect(
		func(cid: String) -> void: component_drag_requested.emit(cid)
	)
	root.add_child(_component_library)
	_dock.parts_tile.toggled.connect(_on_parts_tile_toggled)
	_component_library.collapsed_changed.connect(
		func(is_collapsed: bool) -> void: _dock.parts_tile.set_on(not is_collapsed)
	)

	_wire_popover = Popover.new("WireColorPopover", _dock.wire_tile, SIDE_TOP)
	root.add_child(_wire_popover)
	_build_wire_swatches(_wire_popover.get_rows())

	_tools_flyout = ToolsFlyout.new(_dock.tools_tile)
	root.add_child(_tools_flyout)
	_dock.set_flyout(_tools_flyout)
	_dock.tools_tile.mouse_entered.connect(_on_tools_tile_hovered)
	_dock.tools_tile.pressed.connect(_on_tools_tile_pressed)
	_solder_tool_button = _dock.solder_tile
	_solder_tool_button.pressed.connect(_on_solder_tile_pressed)
	_multimeter_button = _dock.meter_tile
	_multimeter_button.pressed.connect(func() -> void:
		_tools_flyout.set_open(false)
		multimeter_toggle_requested.emit()
	)
	_scope_button = _dock.scope_tile
	_scope_button.pressed.connect(func() -> void:
		_tools_flyout.set_open(false)
		oscilloscope_toggle_requested.emit()
	)

	_quick_settings = Popover.new("QuickSettings", _quick_settings_button, SIDE_BOTTOM)
	root.add_child(_quick_settings)
	_build_quick_settings(_quick_settings.get_rows())


func _build_wire_swatches(rows: VBoxContainer) -> void:
	_wire_popover_title = _make_popover_title(tr("Color of new wires"))
	rows.add_child(_wire_popover_title)
	var swatches := HBoxContainer.new()
	swatches.name = "Swatches"
	swatches.set_meta("cascade", true)
	swatches.add_theme_constant_override("separation", 6)
	rows.add_child(swatches)
	var group := ButtonGroup.new()
	var auto := Button.new()
	auto.name = "AutoSwatch"
	auto.text = tr("Auto")
	auto.tooltip_text = tr("By the pins: red for power, black for ground, blue for I2C and so on")
	auto.toggle_mode = true
	auto.button_pressed = true
	auto.button_group = group
	auto.focus_mode = Control.FOCUS_NONE
	auto.custom_minimum_size = SWATCH_PX
	ThemeBuilder.apply_compact_button(auto, 9, 3, ThemeBuilder.PANEL_NAME_FONT_SIZE)
	auto.pressed.connect(_pick_wire_color.bind(null))
	_wire_auto_swatch = auto
	swatches.add_child(auto)
	for color_name: String in WireData.SWATCH_COLORS:
		var color: Color = WireData.SWATCH_COLORS[color_name]
		var swatch := Button.new()
		swatch.name = color_name + "Swatch"
		swatch.tooltip_text = tr(color_name)
		swatch.toggle_mode = true
		swatch.button_group = group
		swatch.focus_mode = Control.FOCUS_NONE
		swatch.custom_minimum_size = SWATCH_PX
		ThemeBuilder.apply_swatch_button(swatch, color)
		swatch.pressed.connect(_pick_wire_color.bind(color))
		_wire_swatches[color_name] = swatch
		swatches.add_child(swatch)


func _build_quick_settings(rows: VBoxContainer) -> void:
	_lighting_popover_title = _make_popover_title(tr("Workshop lighting"))
	rows.add_child(_lighting_popover_title)
	var modes := HBoxContainer.new()
	modes.name = "LightingRow"
	modes.add_theme_constant_override("separation", 6)
	rows.add_child(modes)
	var group := ButtonGroup.new()
	for spec: Array in [
		[LightingBuilder.Mode.DAYLIGHT, "DaylightButton", IconFactory.DAYLIGHT, tr("Daylight Studio"), tr("Bright, even light")],
		[LightingBuilder.Mode.DESK_LAMP, "DeskLampButton", IconFactory.DESK_LAMP, tr("Warm Desk Lamp"), tr("An evening at the bench: the lamp and little else")],
	]:
		var button := Button.new()
		button.name = spec[1]
		button.icon = IconFactory.make_icon(spec[2], 16)
		button.text = spec[3]
		button.tooltip_text = spec[4]
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		ThemeBuilder.apply_compact_button(button, 10, 6, ThemeBuilder.PANEL_NAME_FONT_SIZE)
		button.pressed.connect(func() -> void: lighting_mode_requested.emit(spec[0]))
		modes.add_child(button)
		_lighting_buttons[spec[0]] = button
	set_lighting_mode(LightingBuilder.Mode.DAYLIGHT)
	rows.add_child(ThemeBuilder.make_hairline())

	_camera_orbit_icon = IconFactory.make_icon(IconFactory.CAMERA_ORBIT, 16)
	_camera_first_person_icon = IconFactory.make_icon(IconFactory.CAMERA_FIRST_PERSON, 16)
	_camera_toggle_button = _add_popover_button(rows, "CameraToggleButton", "")
	_camera_toggle_button.pressed.connect(func() -> void:
		close_popovers()
		camera_toggle_requested.emit()
	)
	set_camera_mode(_current_camera_mode_text)
	var all_settings: Button = _add_popover_button(rows, "AllSettingsButton", tr("All settings…"))
	all_settings.icon = IconFactory.make_icon(IconFactory.SETTINGS, 16)
	all_settings.pressed.connect(open_settings)
	_all_settings_button = all_settings


static func _make_popover_title(text: String) -> Label:
	var title := Label.new()
	title.text = text
	title.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	title.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	return title


static func _add_popover_button(rows: VBoxContainer, button_name: String, text: String) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_compact_button(button, 10, 6, ThemeBuilder.PANEL_NAME_FONT_SIZE)
	rows.add_child(button)
	return button


## Pause overlay (hidden by default).
func _build_pause_overlay(root: Control) -> void:
	_pause_overlay = ColorRect.new()
	_pause_overlay.name = "PauseOverlay"
	_pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_overlay.color = Color(ThemeBuilder.TEXT_PRIMARY, 0.45)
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
	pause_title.text = tr("Paused")
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_title.add_theme_font_size_override("font_size", 24)
	_pause_title_label = pause_title
	pause_vbox.add_child(pause_title)

	var pause_sep := HSeparator.new()
	pause_vbox.add_child(pause_sep)

	_pause_buttons.clear()
	_add_pause_item(pause_vbox, "ResumeButton", "Resume", func() -> void: resume_requested.emit())
	_add_pause_item(pause_vbox, "PauseSaveProjectButton", "Save Project", request_save)
	_add_pause_item(pause_vbox, "PauseSaveAsButton", "Save As…", open_save_as_modal)
	_add_pause_item(pause_vbox, "PauseSettingsButton", "Settings", open_settings)
	_add_pause_item(pause_vbox, "PauseControlsButton", "Controls", open_controls)
	_add_pause_item(
		pause_vbox, "PauseMainMenuButton", "Main Menu", func() -> void: main_menu_requested.emit()
	)


func _add_pause_item(
	parent: Control, button_name: String, key: String, action: Callable
) -> void:
	var button := Button.new()
	button.name = button_name
	button.text = tr(key)
	button.custom_minimum_size = Vector2(0.0, 40.0)
	button.pressed.connect(action)
	parent.add_child(button)
	_pause_buttons.append([button, key])



func _build_save_modal(root: Control) -> void:
	_save_modal = ColorRect.new()
	_save_modal.name = "SaveProjectModal"
	_save_modal.color = Color(ThemeBuilder.TEXT_PRIMARY, 0.45)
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
	_save_title_label = title
	title.name = "SaveModalTitle"
	title.text = tr("Save Project")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var prompt_lbl := Label.new()
	prompt_lbl.text = tr("Project Name")
	prompt_lbl.add_theme_font_size_override("font_size", 14)
	_save_prompt_label = prompt_lbl
	vbox.add_child(prompt_lbl)

	_save_name_input = LineEdit.new()
	_save_name_input.name = "SaveNameInput"
	_save_name_input.placeholder_text = tr("e.g. esp32_oled_demo")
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
	_save_error_label.add_theme_color_override("font_color", ThemeBuilder.DANGER_TEXT)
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
	_save_cancel_button.text = tr("Cancel")
	_save_cancel_button.pressed.connect(close_save_modal)
	btn_row.add_child(_save_cancel_button)

	_save_confirm_button = Button.new()
	_save_confirm_button.name = "SaveConfirmButton"
	_save_confirm_button.text = tr("Save")
	_save_confirm_button.pressed.connect(submit_save_modal)
	btn_row.add_child(_save_confirm_button)
