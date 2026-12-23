extends Node3D
## Root controller for the MicroLab 3D Workshop scene.
## Builds the room, workbench, lighting, hybrid CameraRig, component placement/selection, and WorkshopHUD.

const MAIN_MENU_SCENE: String = "res://scenes/main/main_menu.tscn"
## HUD button IDs of the workbench tools.
const TOOL_IDS: Dictionary = {
	WorkbenchInteraction.Tool.SELECT: "select",
	WorkbenchInteraction.Tool.WIRE: "wire",
	WorkbenchInteraction.Tool.SOLDER: "solder",
}
## Shown instead of the pin state on a perfboard pad whose wires make no contact yet.
const UNSOLDERED_PAD_LABEL: String = "Floating (Unsoldered)"

var _workbench: Node3D
var _esd_grid: MeshInstance3D
var _camera_rig: CameraRig
var _hud: WorkshopHUD
var _registry: ComponentRegistry
var _components_root: Node3D
var _interaction: WorkbenchInteraction
var _wire_manager: WireManager
var _circuit_graph: CircuitGraph
var _simulator: CircuitSimulator
var _mcu: McuSimulation
var _multimeter: Multimeter
var _sounds: SoundEffects
var _current_project_name: String = ""
var _projects_dir: String = ProjectSerializer.PROJECTS_DIR


func _ready() -> void:
	add_child(RoomBuilder.build())
	_workbench = WorkbenchBuilder.build()
	_esd_grid = _workbench.get_node_or_null("ESDMatGrid") as MeshInstance3D
	add_child(_workbench)
	add_child(LightingBuilder.build())

	_registry = ComponentRegistry.new()
	_registry.load_from_directory()

	_camera_rig = CameraRig.new()
	_camera_rig.name = "CameraRig"
	_camera_rig.mode_changed.connect(_on_camera_mode_changed)
	add_child(_camera_rig)

	_components_root = Node3D.new()
	_components_root.name = "PlacedComponents"
	add_child(_components_root)

	_wire_manager = WireManager.new()
	_wire_manager.name = "Wires"
	_wire_manager.wire_added.connect(_on_wire_added)
	_wire_manager.wire_removed.connect(_on_wire_removed)
	add_child(_wire_manager)

	_circuit_graph = CircuitGraph.new()
	_simulator = CircuitSimulator.new()
	_mcu = McuSimulation.new(_simulator, _evaluate_mcu_pins)

	_sounds = SoundEffects.new()
	add_child(_sounds)

	# Added after CameraRig so WorkbenchInteraction._unhandled_input runs before Orbit drag.
	_interaction = WorkbenchInteraction.new()
	_interaction.name = "WorkbenchInteraction"
	_interaction.setup(_registry, _camera_rig, _components_root)
	_interaction.mode_changed.connect(_on_interaction_mode_changed)
	_interaction.selection_changed.connect(_on_interaction_selection_changed)
	_interaction.selected_transform_changed.connect(_on_interaction_selected_transform_changed)
	_interaction.pin_hovered.connect(_on_interaction_pin_hovered)
	_interaction.hint_changed.connect(_on_interaction_hint_changed)
	_interaction.setup_wiring(_wire_manager)
	_interaction.setup_sounds(_sounds)
	_multimeter = Multimeter.new()
	_multimeter.name = "Multimeter"
	_multimeter.setup(_simulator, _wire_manager, _interaction.get_placed_components)
	_multimeter.setup_sounds(_sounds)
	_multimeter.reading_changed.connect(_on_multimeter_reading_changed)
	add_child(_multimeter)
	_interaction.setup_multimeter(_multimeter)
	_interaction.multimeter_toggled.connect(_on_multimeter_toggled)
	_interaction.tool_changed.connect(_on_interaction_tool_changed)
	_interaction.grid_snap_changed.connect(_on_interaction_grid_snap_changed)
	_interaction.wire_selection_changed.connect(_on_interaction_wire_selection_changed)
	_interaction.component_placed.connect(_on_interaction_component_placed)
	_interaction.component_removed.connect(_on_interaction_component_removed)
	_interaction.history_applied.connect(_on_history_applied)
	_interaction.interactive_component_clicked.connect(_on_interactive_component_clicked)
	_interaction.wiper_position_changed.connect(_on_interaction_wiper_position_changed)
	_interaction.board_flip_changed.connect(_on_interaction_board_flip_changed)
	_interaction.board_pose_changed.connect(_on_interaction_board_pose_changed)
	_interaction.solder_changed.connect(_on_interaction_solder_changed)
	_interaction.notice_requested.connect(_on_interaction_notice_requested)
	_interaction.get_history().history_changed.connect(_on_history_changed)
	add_child(_interaction)

	_hud = WorkshopHUD.new()
	_hud.name = "WorkshopHUD"
	_hud.resume_requested.connect(_on_resume_requested)
	_hud.main_menu_requested.connect(_on_main_menu_requested)
	_hud.pause_requested.connect(open_pause)
	_hud.camera_toggle_requested.connect(_on_camera_toggle_requested)
	_hud.component_placement_requested.connect(_on_component_placement_requested)
	_hud.component_drag_requested.connect(_on_component_drag_requested)
	_hud.tool_requested.connect(_on_tool_requested)
	_hud.grid_snap_toggled.connect(_on_grid_snap_toggled)
	_hud.grid_snap_step_selected.connect(_on_grid_snap_step_selected)
	_hud.component_transform_requested.connect(_on_component_transform_requested)
	_hud.component_rotate_90_requested.connect(_on_component_rotate_90_requested)
	_hud.component_duplicate_requested.connect(_on_component_duplicate_requested)
	_hud.component_delete_requested.connect(_on_component_delete_requested)
	_hud.wiper_position_requested.connect(_on_wiper_position_requested)
	_hud.temperature_requested.connect(_on_temperature_requested)
	_hud.distance_requested.connect(_on_distance_requested)
	_hud.board_flip_requested.connect(_on_board_flip_requested)
	_hud.solder_clear_requested.connect(_on_solder_clear_requested)
	_hud.wire_color_requested.connect(_on_wire_color_requested)
	_hud.wire_delete_requested.connect(_on_wire_delete_requested)
	_hud.modal_opened.connect(_on_modal_opened)
	_hud.modal_closed.connect(_on_modal_closed)
	_hud.save_project_requested.connect(_on_save_project_requested)
	_hud.undo_requested.connect(_on_undo_requested)
	_hud.redo_requested.connect(_on_redo_requested)
	_hud.simulation_toggle_requested.connect(_on_simulation_toggle_requested)
	_hud.multimeter_toggle_requested.connect(toggle_multimeter)
	_hud.multimeter_mode_requested.connect(_multimeter.set_mode)
	_hud.multimeter_clear_requested.connect(_multimeter.clear_probes)
	_hud.edit_session_finished.connect(_on_edit_session_finished)
	add_child(_hud)
	_mcu.serial_text.connect(_hud.get_code_editor_panel().append_serial_text)
	_mcu.serial_line.connect(_hud.get_code_editor_panel().append_serial_line)

	_on_history_changed()

	_hud.set_component_registry(_registry)
	_hud.set_projects_dir_hint(_projects_dir)
	_hud.set_camera_mode(_camera_rig.get_mode_label())
	_hud.set_grid_snap_state(
		_interaction.is_grid_snap_enabled(),
		_interaction.get_grid_snap_step_mm()
	)
	WorkbenchBuilder.update_esd_grid_overlay(
		_esd_grid,
		_interaction.is_grid_snap_enabled(),
		_interaction.get_grid_snap_step_mm()
	)

	var pending_path: String = ProjectSerializer.consume_pending_project_path()
	if not pending_path.is_empty():
		var load_res: Dictionary = load_project(pending_path)
		if _hud != null:
			if bool(load_res.get("ok", false)):
				_hud.show_toast(
					"Loaded project '%s'" % String(load_res.get("project_name", "")),
					false
				)
			else:
				_hud.show_toast(
					"Load failed: %s" % String(load_res.get("error", "Invalid project")),
					true
				)
	else:
		refresh_circuit_graph()


func _process(delta: float) -> void:
	if is_simulating():
		_advance_mcu(delta, McuSimulation.FRAME_BUDGET_USEC)


## While the code editor is open, Esc is taken before the editor or the interaction can use it.
func _input(event: InputEvent) -> void:
	if (
		event.is_action_pressed("menu_back")
		and _hud != null
		and _hud.is_code_editor_open()
		and not _modal_open()
	):
		handle_escape()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu_back"):
		handle_escape()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_camera"):
		if _interaction != null and _interaction.is_text_input_focused():
			return
		if not _modal_open():
			toggle_camera_mode()
			get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if (
			key.pressed
			and not key.echo
			and not key.ctrl_pressed
			and not key.alt_pressed
			and not key.meta_pressed
		):
			var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
			if code == KEY_P:
				if _interaction != null and _interaction.is_text_input_focused():
					return
				if not _modal_open():
					toggle_simulation()
					get_viewport().set_input_as_handled()
			elif code == KEY_M:
				if _interaction != null and _interaction.is_text_input_focused():
					return
				if not _modal_open():
					toggle_multimeter()
					get_viewport().set_input_as_handled()
			elif code == KEY_K:
				if is_text_input_focused():
					return
				if not _modal_open():
					toggle_code_editor()
					get_viewport().set_input_as_handled()
			elif code == KEY_F1:
				if is_text_input_focused():
					return
				toggle_controls()
				get_viewport().set_input_as_handled()


func is_text_input_focused() -> bool:
	return _interaction != null and _interaction.is_text_input_focused()


func get_esd_grid() -> MeshInstance3D:
	return _esd_grid


func get_camera_rig() -> CameraRig:
	return _camera_rig


func get_component_registry() -> ComponentRegistry:
	return _registry


func get_interaction() -> WorkbenchInteraction:
	return _interaction


func get_wire_manager() -> WireManager:
	return _wire_manager


func get_circuit_graph() -> CircuitGraph:
	return _circuit_graph


func get_simulator() -> CircuitSimulator:
	return _simulator


func get_mcu_simulation() -> McuSimulation:
	return _mcu


func get_sounds() -> SoundEffects:
	return _sounds


func get_multimeter() -> Multimeter:
	return _multimeter


## Meter [M]: usable with the simulation on or off, but not under a modal.
func toggle_multimeter() -> void:
	if _interaction != null and not _modal_open():
		_interaction.toggle_multimeter()


## Code [K]: usable with the simulation or multimeter on, but not under a modal.
func toggle_code_editor() -> void:
	if _hud == null or _modal_open():
		return
	_hud.toggle_code_editor()
	if _hud.is_code_editor_open():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Controls Reference [F1]: also opens above the pause overlay, but not above Save Project or Settings.
func toggle_controls() -> void:
	if _hud == null or _hud.is_save_modal_open() or _hud.is_settings_open():
		return
	if _hud.is_controls_open():
		_hud.close_controls()
	else:
		_hud.open_controls()


func is_simulating() -> bool:
	return _simulator != null and _simulator.is_running()


func toggle_simulation() -> bool:
	return set_simulation_running(not is_simulating())


func set_simulation_running(running: bool) -> bool:
	if _simulator == null:
		return false
	if _simulator.is_running() == running:
		return running

	var comps: Array[ComponentInstance] = (
		_interaction.get_placed_components() if _interaction != null else []
	)
	var wires: Array[WireInstance] = _wire_manager.get_wires() if _wire_manager != null else []

	if running:
		refresh_circuit_graph()
		if _interaction != null:
			_interaction.set_simulation_mode(true)
		_simulator.start(comps, wires, _circuit_graph)
		if _hud != null:
			_hud.set_simulation_running(true)
			# Also stores the text typed in this frame, so it must come before the sketches start
			_hud.get_code_editor_panel().set_editing_locked(true)
			if comps.any(McuSimulation.has_sketch):
				_hud.get_code_editor_panel().clear_serial()
		_mcu.start(comps)
		_apply_simulation_feedback()
	else:
		_mcu.stop()
		_simulator.stop(comps)
		if _interaction != null:
			_interaction.set_simulation_mode(false)
		if _hud != null:
			_hud.set_simulation_running(false)
			_hud.get_code_editor_panel().set_editing_locked(false)
		_on_history_changed()
		refresh_circuit_graph()
		_refresh_hovered_pin_hud()
		if _hud != null:
			_hud.refresh_inspector_servo()

	return _simulator.is_running()


## Runs the sketches for exactly this much virtual time, without the per-frame time limit. For
## tests: turn off processing on this node first, or frames add their own time.
func step_mcu_simulation(delta_sec: float) -> void:
	if is_simulating():
		_advance_mcu(delta_sec, 0)


func _advance_mcu(delta_sec: float, budget_usec: int) -> void:
	if _mcu.advance(delta_sec, budget_usec):
		_apply_simulation_feedback()


func _evaluate_mcu_pins() -> void:
	if not _simulator.evaluate_mcu_pins():
		_evaluate_circuit()


func _evaluate_circuit() -> void:
	_simulator.evaluate(
		_interaction.get_placed_components(), _wire_manager.get_wires(), _circuit_graph
	)


func get_hud() -> WorkshopHUD:
	return _hud


func get_current_project_name() -> String:
	return _current_project_name


func set_projects_dir(dir_path: String) -> void:
	_projects_dir = dir_path.strip_edges()
	if _projects_dir.is_empty():
		_projects_dir = ProjectSerializer.PROJECTS_DIR
	if _hud != null:
		_hud.set_projects_dir_hint(_projects_dir)


func get_projects_dir() -> String:
	return _projects_dir


## Saves the current workbench state to `<dir_path>/<name>.microlab.json`.
func save_project(
	project_name: String,
	dir_path: String = ""
) -> Dictionary:
	var target_dir: String = _projects_dir if dir_path.strip_edges().is_empty() else dir_path.strip_edges()
	var comps: Array[ComponentInstance] = (
		_interaction.get_placed_components() if _interaction != null else []
	)
	var wires: Array[WireInstance] = _wire_manager.get_wires() if _wire_manager != null else []
	var res: Dictionary = ProjectSerializer.save_project(project_name, comps, wires, target_dir)
	if bool(res.get("ok", false)):
		_current_project_name = String(res.get("project_name", ""))
		if _hud != null:
			_hud.set_current_project_name(_current_project_name)
	return res


## Clears the workbench and loads a `.microlab.json` file, restoring component transforms, IDs,
## perfboard solder, wire endpoints/colors, and electrical netlist state.
func load_project(file_path: String) -> Dictionary:
	if is_simulating():
		set_simulation_running(false)
	var loaded: Dictionary = ProjectSerializer.load_project_file(file_path, _registry)
	if not bool(loaded.get("ok", false)):
		return loaded

	var pdata: Dictionary = loaded.get("data", {}) as Dictionary
	var comp_entries: Array = pdata.get("components", []) as Array
	var wire_entries: Array = pdata.get("wires", []) as Array

	if _interaction != null:
		_interaction.clear_workbench()
	elif _wire_manager != null:
		_wire_manager.clear_all_wires()

	var placed_by_id: Dictionary = {}
	if _interaction != null:
		for raw_entry: Variant in comp_entries:
			var entry: Dictionary = raw_entry as Dictionary
			var inst_id: String = String(entry.get("instance_id", "")).strip_edges()
			var comp_id: String = String(entry.get("component_id", "")).strip_edges()
			var pos_mm: Vector3 = (
				ProjectSerializer.parse_pos_mm(entry.get("pos_mm")).get("pos_mm", Vector3.ZERO)
				as Vector3
			)
			var rot_deg: float = float(entry.get("rot_y_deg", 0.0))
			var rot_step: int = posmod(int(round(rot_deg / 90.0)), 4)
			var placed: ComponentInstance = _interaction.place_component_with_id_mm(
				comp_id, inst_id, pos_mm.x, pos_mm.z, rot_step
			)
			if placed != null:
				if not is_equal_approx(placed.get_rotation_deg(), fposmod(rot_deg, 360.0)):
					placed.set_rotation_deg(rot_deg)
					placed.set_position_mm(
						WorkbenchBuilder.clamp_to_workbench_mm(
							pos_mm.x, pos_mm.z, placed.get_footprint_mm()
						)
					)
				placed.set_wiper_position(
					float(entry.get("wiper_position", placed.get_default_wiper_position()))
				)
				placed.set_temperature_c(
					float(entry.get("temperature_c", placed.get_default_temperature_c()))
				)
				placed.set_distance_cm(
					float(entry.get("distance_cm", placed.get_default_distance_cm()))
				)
				placed.apply_solder_snapshot(ProjectSerializer.parse_solder(entry))
				placed.set_firmware_code(String(entry.get("firmware_code", "")))
				placed_by_id[inst_id] = placed

	var loaded_wire_count: int = 0
	if _wire_manager != null:
		for raw_wire: Variant in wire_entries:
			var wentry: Dictionary = raw_wire as Dictionary
			var from_id: String = String(wentry.get("from_instance_id", "")).strip_edges()
			var from_pin: String = String(wentry.get("from_pin_id", "")).strip_edges()
			var to_id: String = String(wentry.get("to_instance_id", "")).strip_edges()
			var to_pin: String = String(wentry.get("to_pin_id", "")).strip_edges()
			var comp_a: ComponentInstance = placed_by_id.get(from_id, null) as ComponentInstance
			var comp_b: ComponentInstance = placed_by_id.get(to_id, null) as ComponentInstance
			if comp_a == null or comp_b == null:
				continue
			var custom_color: Variant = null
			if wentry.has("color"):
				var cres: Dictionary = ProjectSerializer.parse_wire_color(wentry.get("color"))
				if bool(cres.get("ok", false)):
					custom_color = cres.get("color")
			var wire: WireInstance = _wire_manager.add_wire(
				comp_a, from_pin, comp_b, to_pin, custom_color
			)
			if wire != null:
				loaded_wire_count += 1

	_current_project_name = String(loaded.get("project_name", ""))
	if _interaction != null:
		_interaction.get_history().clear()
	if _hud != null:
		_hud.set_current_project_name(_current_project_name)
	_refresh_code_boards()
	refresh_circuit_graph()

	return {
		"ok": true,
		"error": "",
		"path": String(loaded.get("path", file_path)),
		"project_name": _current_project_name,
		"component_count": placed_by_id.size(),
		"wire_count": loaded_wire_count,
	}


## Recomputes the electrical netlist, updates short-circuit wire highlights, and refreshes the HUD.
func refresh_circuit_graph() -> void:
	if _circuit_graph == null:
		return
	var comps: Array[ComponentInstance] = (
		_interaction.get_placed_components() if _interaction != null else []
	)
	var wires: Array[WireInstance] = _wire_manager.get_wires() if _wire_manager != null else []
	_circuit_graph.rebuild(comps, wires)
	if _wire_manager != null:
		_wire_manager.apply_short_circuit_highlights(_circuit_graph.get_short_circuit_wire_ids())
	if _hud != null:
		_hud.update_circuit_graph(_circuit_graph)
	_refresh_multimeter()


func toggle_camera_mode() -> CameraRig.Mode:
	if _camera_rig == null:
		return CameraRig.Mode.ORBIT
	return _camera_rig.toggle_mode()


## Handles Esc (menu_back) per docs/architecture.md:
## 1. Save Project, Controls or Settings open -> close it. The pause overlay below stays open.
## 2. Typing in the code editor -> close the code editor.
## 3. Active placement/move mode, wire or solder bridge -> cancel operation first.
## 4. Captured mouse -> release mouse only (do not open pause overlay).
## 5. Pause overlay open -> close pause overlay.
## 6. Code editor open -> close it.
## 7. Multimeter active -> clear its probes, then exit multimeter mode.
## 8. Solder tool active -> back to the Select tool.
## 9. Otherwise -> open pause overlay.
func handle_escape() -> String:
	if _hud != null and _hud.is_save_modal_open():
		_hud.close_save_modal()
		return "closed_save_modal"
	if _hud != null and _hud.is_controls_open():
		_hud.close_controls()
		return "closed_controls"
	if _hud != null and _hud.is_settings_open():
		_hud.close_settings()
		return "closed_settings"
	if _hud != null and not _hud.is_pause_open() and _hud.get_code_editor_panel().has_editor_focus():
		_hud.close_code_editor()
		return "closed_code_editor"
	if _interaction != null and _interaction.cancel_active_operation():
		return "cancelled_interaction"
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return "released_mouse"
	if _hud != null and _hud.is_pause_open():
		_hud.close_pause()
		if _camera_rig != null:
			_camera_rig.set_input_enabled(true)
		if _interaction != null:
			_interaction.set_input_enabled(true)
		return "closed_pause"
	if _hud != null and _hud.is_code_editor_open():
		_hud.close_code_editor()
		return "closed_code_editor"
	if _interaction != null and _interaction.cancel_multimeter_step():
		return "cancelled_multimeter"
	if _interaction != null and _interaction.exit_solder_tool():
		return "exited_solder"
	open_pause()
	return "opened_pause"


## Pause Menu (Esc while idle, or the menu button of the top bar).
func open_pause() -> void:
	if _hud == null or _modal_open():
		return
	_suspend_workbench()
	# The menu button takes no focus, so typing would go on in the sketch or an Inspector field
	get_viewport().gui_release_focus()
	_hud.open_pause()


## Ends whatever the user is doing on the bench before something covers it.
func _suspend_workbench() -> void:
	if _interaction != null:
		_interaction.cancel_active_operation()
		_interaction.set_input_enabled(false)
	if _camera_rig != null:
		_camera_rig.set_input_enabled(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_camera_mode_changed(_mode: CameraRig.Mode, mode_label: String) -> void:
	if _hud != null:
		_hud.set_camera_mode(mode_label)


func _on_camera_toggle_requested() -> void:
	if _modal_open():
		return
	toggle_camera_mode()


func _on_component_placement_requested(component_id: String) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null:
		_interaction.start_placement(component_id, false)


func _on_component_drag_requested(component_id: String) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null:
		_interaction.start_placement(component_id, true)


func _on_interaction_mode_changed(mode: WorkbenchInteraction.Mode, active_component_id: String) -> void:
	if _hud != null:
		if mode == WorkbenchInteraction.Mode.PLACING:
			# So that R and Esc reach the part being placed instead of the sketch
			_hud.get_code_editor_panel().release_editor_focus()
		_hud.set_active_placement_id(
			active_component_id if mode == WorkbenchInteraction.Mode.PLACING else ""
		)


func _on_tool_requested(tool_id: String) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null:
		_interaction.set_tool(TOOL_IDS.find_key(tool_id) as WorkbenchInteraction.Tool)


func _on_interaction_tool_changed(tool: WorkbenchInteraction.Tool) -> void:
	if _hud != null:
		_hud.set_tool_mode(TOOL_IDS[tool])


func _on_grid_snap_toggled(enabled: bool) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null:
		_interaction.set_grid_snap_enabled(enabled)


func _on_grid_snap_step_selected(step_mm: float) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null:
		_interaction.set_grid_snap_step_mm(step_mm)


func _on_interaction_grid_snap_changed(enabled: bool, step_mm: float) -> void:
	WorkbenchBuilder.update_esd_grid_overlay(_esd_grid, enabled, step_mm)
	if _hud != null:
		_hud.set_grid_snap_state(enabled, step_mm)


func _on_component_transform_requested(
	comp: ComponentInstance,
	x_mm: float,
	z_mm: float,
	rot_y_deg: float
) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null and comp == _interaction.get_selected_component():
		_interaction.set_selected_transform_mm(x_mm, z_mm, rot_y_deg)


func _on_component_rotate_90_requested(comp: ComponentInstance) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null and comp == _interaction.get_selected_component():
		_interaction.rotate_active_90(1)


func _on_component_duplicate_requested(comp: ComponentInstance) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null and comp == _interaction.get_selected_component():
		_interaction.duplicate_selected()


func _on_component_delete_requested(comp: ComponentInstance) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null and comp == _interaction.get_selected_component():
		_interaction.delete_selected()


## The Inspector's Wiper slider stays usable during simulation, so only modals block it.
func _on_wiper_position_requested(comp: ComponentInstance, wiper_position: float) -> void:
	if _modal_open():
		return
	if _interaction != null:
		_interaction.set_wiper_position(comp, wiper_position)


func _on_interaction_wiper_position_changed(_comp: ComponentInstance, _wiper_position: float) -> void:
	if is_simulating():
		_evaluate_circuit()
		_mcu.read_circuit()
		_apply_simulation_feedback()
	else:
		_refresh_multimeter()
	if _hud != null:
		_hud.refresh_inspector_transform()


## The Temperature slider stays usable during simulation too.
func _on_temperature_requested(comp: ComponentInstance, temperature_c: float) -> void:
	if _modal_open():
		return
	if _interaction != null:
		_interaction.set_temperature_c(comp, temperature_c)


## So does the Distance slider.
func _on_distance_requested(comp: ComponentInstance, distance_cm: float) -> void:
	if _modal_open():
		return
	if _interaction != null:
		_interaction.set_distance_cm(comp, distance_cm)


## A temperature or distance changes no voltage, so the sketches get it without solving the circuit again.
func _on_sensor_value_changed(_value: float) -> void:
	if is_simulating():
		_mcu.read_circuit()
	if _hud != null:
		_hud.refresh_inspector_transform()


## Like the Wiper slider, Flip Board stays usable during simulation, so only modals block it.
func _on_board_flip_requested(comp: ComponentInstance) -> void:
	if _modal_open():
		return
	if _interaction != null and comp != null:
		_interaction.set_board_flipped(comp, not comp.is_board_flipped())


func _on_interaction_board_pose_changed(_comp: ComponentInstance) -> void:
	if _multimeter != null:
		_multimeter.update_probe_positions()


func _on_interaction_board_flip_changed(_comp: ComponentInstance, _flipped: bool) -> void:
	if _hud != null:
		_hud.refresh_inspector_transform()


func _on_solder_clear_requested(comp: ComponentInstance) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null:
		_interaction.clear_solder(comp)


## Soldered pads and bridges conduct, so every solder edit (also through undo/redo) changes the netlist.
func _on_interaction_solder_changed(_comp: ComponentInstance) -> void:
	refresh_circuit_graph()
	if _hud != null:
		_hud.refresh_inspector_transform()


func _on_interaction_notice_requested(message: String, is_error: bool) -> void:
	if _hud != null:
		_hud.show_toast(message, is_error)


func _on_interaction_wire_selection_changed(wire: WireInstance) -> void:
	if _hud != null:
		_hud.set_selected_wire(wire)


func _refresh_code_boards() -> void:
	if _hud != null and _interaction != null:
		_hud.get_code_editor_panel().set_boards(_interaction.get_placed_components())


func _on_interaction_component_placed(instance: ComponentInstance) -> void:
	instance.temperature_changed.connect(_on_sensor_value_changed)
	instance.distance_changed.connect(_on_sensor_value_changed)
	_refresh_code_boards()
	refresh_circuit_graph()


func _on_interaction_component_removed(instance_id: String) -> void:
	if _wire_manager != null:
		_wire_manager.remove_wires_for_component(instance_id)
	_refresh_code_boards()
	refresh_circuit_graph()


func _on_wire_added(_wire: WireInstance) -> void:
	refresh_circuit_graph()


func _on_wire_removed(_wire_id: String) -> void:
	refresh_circuit_graph()


func _on_wire_color_requested(wire: WireInstance, color: Color) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null:
		_interaction.set_wire_color(wire, color)
	elif _wire_manager != null:
		_wire_manager.set_wire_color(wire, color)


func _on_wire_delete_requested(wire: WireInstance) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null:
		_interaction.delete_wire(wire)
	elif _wire_manager != null:
		_wire_manager.remove_wire(wire)


func _modal_open() -> bool:
	return _hud != null and _hud.is_modal_open()


## Undo (HUD button / Ctrl+Z). Ignored while simulating or while a modal is open.
func undo() -> bool:
	if _interaction == null or is_simulating() or _modal_open():
		return false
	return _interaction.undo()


## Redo (HUD button / Ctrl+Y / Ctrl+Shift+Z). Ignored while simulating or while a modal is open.
func redo() -> bool:
	if _interaction == null or is_simulating() or _modal_open():
		return false
	return _interaction.redo()


func _on_undo_requested() -> void:
	undo()


func _on_redo_requested() -> void:
	redo()


func _on_simulation_toggle_requested() -> void:
	if _modal_open():
		return
	toggle_simulation()


func _on_interactive_component_clicked(comp: ComponentInstance) -> void:
	if not is_simulating() or comp == null or not comp.is_interactive_button():
		return
	var comps: Array[ComponentInstance] = (
		_interaction.get_placed_components() if _interaction != null else []
	)
	var wires: Array[WireInstance] = _wire_manager.get_wires() if _wire_manager != null else []
	_sounds.play(SoundEffects.Sound.CLICK)
	_simulator.toggle_button(comp.instance_id, comps, wires, _circuit_graph)
	_mcu.read_circuit()
	_apply_simulation_feedback()


func _apply_simulation_feedback() -> void:
	if _simulator == null or not _simulator.is_running():
		return
	var comps: Array[ComponentInstance] = (
		_interaction.get_placed_components() if _interaction != null else []
	)
	var wires: Array[WireInstance] = _wire_manager.get_wires() if _wire_manager != null else []
	var net_count: int = _circuit_graph.get_net_count() if _circuit_graph != null else 0

	if _simulator.has_short_circuit():
		if _wire_manager != null:
			_wire_manager.apply_short_circuit_highlights(_simulator.get_short_circuit_wire_ids())
		if _hud != null:
			var sc_nets: int = (
				maxi(_circuit_graph.get_short_circuit_nets().size(), 1)
				if _circuit_graph != null
				else 1
			)
			_hud.set_circuit_status(comps.size(), wires.size(), net_count, sc_nets, sc_nets)
			_hud.set_overcurrent_warning(false, "")
	else:
		if _wire_manager != null:
			_wire_manager.apply_short_circuit_highlights(PackedStringArray())
		if _hud != null:
			var has_oc: bool = _simulator.has_overcurrent()
			var warn_count: int = 1 if has_oc else 0
			_hud.set_circuit_status(comps.size(), wires.size(), net_count, warn_count, 0)
			_hud.set_overcurrent_warning(has_oc, CircuitSimulator.OVERCURRENT_WARNING_TEXT)

	_refresh_hovered_pin_hud()
	_refresh_multimeter()
	if _hud != null:
		_hud.refresh_inspector_servo()


func _refresh_multimeter() -> void:
	if _multimeter != null and _multimeter.is_active():
		_multimeter.refresh()


func _on_multimeter_reading_changed() -> void:
	if _hud != null:
		_hud.show_multimeter(_multimeter)


func _on_multimeter_toggled(active: bool) -> void:
	if _hud == null:
		return
	if active:
		_hud.set_tool_mode("")
	else:
		_on_interaction_tool_changed(_interaction.get_tool())


func _format_live_pin_hover_info(pin_info: Dictionary) -> Dictionary:
	if pin_info.is_empty() or not is_simulating():
		return pin_info
	var enriched: Dictionary = pin_info.duplicate()
	var comp: ComponentInstance = pin_info.get("component_instance", null) as ComponentInstance
	var pin_id: String = String(pin_info.get("pin_id", ""))
	if comp != null and not pin_id.is_empty():
		var base_readout: String = String(enriched.get("readout", ""))
		if base_readout.is_empty():
			base_readout = WorkbenchInteraction.format_pin_readout(
				String(enriched.get("component_name", "")),
				pin_id,
				String(enriched.get("pin_type", ""))
			)
		var state_label: String = _simulator.get_pin_state_label(comp.instance_id, pin_id)
		if not comp.has_pin_contact(pin_id) and not _wire_manager.get_wires_for_pin(comp, pin_id).is_empty():
			state_label = UNSOLDERED_PAD_LABEL
		enriched["readout"] = "%s · %s" % [base_readout, state_label]
		enriched["sim_state_label"] = state_label
	return enriched


func _refresh_hovered_pin_hud() -> void:
	if _hud == null or _interaction == null:
		return
	var hovered: Dictionary = _interaction.get_hovered_pin()
	if not hovered.is_empty():
		_hud.set_hovered_pin(_format_live_pin_hover_info(hovered))


func _on_edit_session_finished() -> void:
	if _interaction != null:
		_interaction.seal_history()


## After every undo/redo: recompute the netlist (short highlights, HUD status) and refresh the Inspector.
func _on_history_applied(_label: String, _was_undo: bool) -> void:
	refresh_circuit_graph()
	if _hud != null:
		_hud.refresh_inspector_transform()


func _on_history_changed() -> void:
	if _hud == null or _interaction == null:
		return
	var history: CommandHistory = _interaction.get_history()
	_hud.set_history_state(
		history.can_undo(), history.can_redo(),
		history.get_undo_label(), history.get_redo_label()
	)


func _on_interaction_hint_changed(hint_text: String) -> void:
	if _hud != null:
		_hud.set_interaction_hint(hint_text)


func _on_interaction_selection_changed(selected: ComponentInstance) -> void:
	if _hud != null:
		_hud.set_selected_component(selected)


func _on_interaction_selected_transform_changed(_selected: ComponentInstance) -> void:
	if _multimeter != null:
		_multimeter.update_probe_positions()
	if _hud != null:
		_hud.refresh_inspector_transform()


func _on_interaction_pin_hovered(pin_info: Dictionary) -> void:
	if _hud != null:
		_hud.set_hovered_pin(_format_live_pin_hover_info(pin_info))


func _on_resume_requested() -> void:
	if _hud != null:
		_hud.close_save_modal()
		_hud.close_pause()
	if _camera_rig != null:
		_camera_rig.set_input_enabled(true)
	if _interaction != null:
		_interaction.set_input_enabled(true)


func _on_modal_opened() -> void:
	_suspend_workbench()


func _on_modal_closed() -> void:
	if not _modal_open():
		if _camera_rig != null:
			_camera_rig.set_input_enabled(true)
		if _interaction != null:
			_interaction.set_input_enabled(true)


func _on_save_project_requested(raw_name: String) -> void:
	var res: Dictionary = save_project(raw_name)
	if _hud == null:
		return
	if bool(res.get("ok", false)):
		var saved_name: String = String(res.get("project_name", ""))
		_hud.close_save_modal()
		_hud.show_toast(
			"Saved '%s%s'" % [saved_name, ProjectSerializer.FILE_EXTENSION],
			false
		)
	else:
		var err: String = String(res.get("error", "Could not save project."))
		_hud.set_save_modal_error(err)
		_hud.show_toast(err, true)


func _on_main_menu_requested() -> void:
	if is_simulating():
		set_simulation_running(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)
