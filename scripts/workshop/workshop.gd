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
## Shown instead of the pin state on a perfboard pad whose wires or mounted pins make no contact yet.
const UNSOLDERED_PAD_LABEL: String = "Floating (Unsoldered)"

var _workbench: Node3D
var _esd_grid: MeshInstance3D
var _camera_rig: CameraRig
var _lighting: Node3D
var _hud: WorkshopHUD
var _registry: ComponentRegistry
var _components_root: Node3D
var _interaction: WorkbenchInteraction
var _wire_manager: WireManager
var _circuit_graph: CircuitGraph
var _simulator: CircuitSimulator
var _mcu: McuSimulation
var _multimeter: Multimeter
var _oscilloscope: Oscilloscope
## Oscilloscope.to_dict() as it is in the project file.
var _saved_scope: Dictionary = {}
var _sounds: SoundEffects
var _enclosure: EnclosurePreview
var _enclosure_gizmo: EnclosureGizmo
var _enclosure_outdated: bool = true
## True while any part is drawn inside of the enclosure.
var _is_circuit_seated: bool = false
var _studio: EnclosureStudioStage
var _studio_editor: StudioEditor
## StudioDocument.to_dict() of the plain box that the Studio was opened with. While its document is still the same, nobody has built
## anything: it follows the circuit and is not saved.
var _studio_seed: Dictionary = {}
## What was visible on the bench when the Studio was opened.
var _hidden_for_studio: Array[Node3D] = []
## Whether a simulation waits until the Studio is closed.
var _is_simulation_paused: bool = false
var _current_project_name: String = ""
var _projects_dir: String = ProjectSerializer.PROJECTS_DIR
var _autosave: AutosaveManager
var _thumbnail: ProjectThumbnail
## True while the workshop is about to go away, so a picture cannot wait for the next frame.
var _is_leaving: bool = false
## After a failed save, the second click on Main Menu leaves anyway.
var _may_leave_unsaved: bool = false
## Whether the user knows already that saving does not work. It is tried again and again.
var _is_failure_shown: bool = false


func _ready() -> void:
	add_child(RoomBuilder.build())
	_workbench = WorkbenchBuilder.build()
	_esd_grid = _workbench.get_node_or_null("ESDMatGrid") as MeshInstance3D
	add_child(_workbench)
	_lighting = LightingBuilder.build()
	add_child(_lighting)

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
	_wire_manager.wire_bends_changed.connect(_on_wire_bends_changed)
	add_child(_wire_manager)

	_circuit_graph = CircuitGraph.new()
	_simulator = CircuitSimulator.new()
	_mcu = McuSimulation.new(_simulator, _evaluate_mcu_pins)

	_sounds = SoundEffects.new()
	add_child(_sounds)
	_simulator.relay_switched.connect(func(_id: String) -> void: _sounds.play(SoundEffects.Sound.RELAY))
	_simulator.burned_out.connect(func(_id: String, _pin_id: String) -> void: _sounds.play(SoundEffects.Sound.POP))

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
	_interaction.setup_example_check(func() -> bool:
		return _autosave != null and _autosave.is_bound() and ProjectSerializer.is_example_path(_autosave.get_project_path()))
	_interaction.onboard_trigger_clicked.connect(func(comp: ComponentInstance, control_id: StringName) -> void:
		_on_live_inputs_requested(comp, { control_id: 1.0 }))
	_interaction.live_inputs_requested.connect(_on_live_inputs_requested)
	_multimeter = Multimeter.new()
	_multimeter.name = "Multimeter"
	_multimeter.setup(_simulator, _wire_manager, _interaction.get_placed_components)
	_multimeter.setup_sounds(_sounds)
	_multimeter.reading_changed.connect(_on_multimeter_reading_changed)
	add_child(_multimeter)
	_interaction.setup_multimeter(_multimeter)
	_interaction.multimeter_toggled.connect(_on_instrument_toggled)
	_oscilloscope = Oscilloscope.new()
	_oscilloscope.name = "Oscilloscope"
	_oscilloscope.setup(_simulator)
	_oscilloscope.setup_sounds(_sounds)
	add_child(_oscilloscope)
	_interaction.setup_oscilloscope(_oscilloscope)
	_interaction.oscilloscope_toggled.connect(_on_instrument_toggled)
	_interaction.tool_changed.connect(_on_interaction_tool_changed)
	_interaction.grid_snap_changed.connect(_on_interaction_grid_snap_changed)
	_interaction.wire_selection_changed.connect(_on_interaction_wire_selection_changed)
	_interaction.component_placed.connect(_on_interaction_component_placed)
	_interaction.component_removed.connect(_on_interaction_component_removed)
	_interaction.history_applied.connect(_on_history_applied)
	_interaction.interactive_component_clicked.connect(_on_interactive_component_clicked)
	_interaction.onboard_button_changed.connect(_on_onboard_button_changed)
	_interaction.circuit_value_changed.connect(_on_interaction_circuit_value_changed)
	_interaction.board_flip_changed.connect(_on_interaction_board_flip_changed)
	_interaction.board_pose_changed.connect(_on_interaction_board_pose_changed)
	_interaction.solder_changed.connect(_on_interaction_solder_changed)
	_interaction.mounts_changed.connect(_on_interaction_mounts_changed)
	_interaction.panel_mount_changed.connect(_on_interaction_panel_mount_changed)
	_interaction.panel_mount_dragged.connect(_on_interaction_panel_mount_dragged)
	_interaction.stamping_changed.connect(_on_interaction_stamping_changed)
	_interaction.cutout_stamped.connect(func(cutout: Dictionary) -> void: _hud.get_enclosure_panel().add_cutout(cutout))
	_interaction.notice_requested.connect(_on_interaction_notice_requested)
	_interaction.workbench_cleared.connect(_on_workbench_cleared)
	_interaction.get_history().history_changed.connect(_on_history_changed)
	_interaction.get_history().history_changed.connect(_on_project_edited)
	add_child(_interaction)

	_enclosure = EnclosurePreview.new()
	add_child(_enclosure)
	_enclosure_gizmo = EnclosureGizmo.new()
	_enclosure_gizmo.resize_drag_started.connect(func(_face: String) -> void: _show_enclosure_readout())
	_enclosure_gizmo.resize_requested.connect(_on_enclosure_resize_requested)
	_enclosure_gizmo.resize_drag_ended.connect(_on_enclosure_resize_ended)
	_enclosure_gizmo.resize_drag_committed.connect(_on_enclosure_resize_committed)
	add_child(_enclosure_gizmo)
	_interaction.setup_enclosure(_enclosure, _enclosure_gizmo)

	_studio = EnclosureStudioStage.new()
	add_child(_studio)
	_studio_editor = StudioEditor.new(_studio.get_controller())
	_studio_editor.edited.connect(_on_studio_edited)
	_studio_editor.notice_requested.connect(func(message: String, is_error: bool) -> void: _hud.show_toast(message, is_error))
	_studio.undo_requested.connect(func() -> void: undo())
	_studio.redo_requested.connect(func() -> void: redo())
	_studio.get_controller().rebuilt.connect(_on_studio_rebuilt)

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
	_hud.component_face_requested.connect(func(comp: ComponentInstance, face: String) -> void: mount_to_face(comp, face))
	_hud.component_duplicate_requested.connect(_on_component_duplicate_requested)
	_hud.component_delete_requested.connect(_on_component_delete_requested)
	_hud.component_value_requested.connect(_on_component_value_requested)
	_hud.live_inputs_requested.connect(_on_live_inputs_requested)
	_hud.board_flip_requested.connect(_on_board_flip_requested)
	_hud.solder_clear_requested.connect(_on_solder_clear_requested)
	_hud.eeprom_clear_requested.connect(_on_eeprom_clear_requested)
	_hud.wire_color_requested.connect(_on_wire_color_requested)
	_hud.wire_bends_requested.connect(_on_wire_bends_requested)
	_hud.wire_delete_requested.connect(_on_wire_delete_requested)
	_hud.wire_default_color_requested.connect(_wire_manager.set_default_color)
	_hud.lighting_mode_requested.connect(set_lighting_mode)
	_hud.modal_opened.connect(_on_modal_opened)
	_hud.modal_closed.connect(_on_modal_closed)
	_hud.save_project_requested.connect(_on_save_project_requested)
	_hud.save_requested.connect(save_current_project)
	_hud.undo_requested.connect(_on_undo_requested)
	_hud.redo_requested.connect(_on_redo_requested)
	_hud.simulation_toggle_requested.connect(_on_simulation_toggle_requested)
	_hud.multimeter_toggle_requested.connect(toggle_multimeter)
	_hud.multimeter_mode_requested.connect(_multimeter.set_mode)
	_hud.multimeter_clear_requested.connect(_multimeter.clear_probes)
	_hud.oscilloscope_toggle_requested.connect(toggle_oscilloscope)
	_hud.oscilloscope_clip_requested.connect(_on_oscilloscope_clip_requested)
	_hud.oscilloscope_close_requested.connect(_interaction.close_oscilloscope)
	_oscilloscope.changed.connect(_hud.show_oscilloscope.bind(_oscilloscope))
	_hud.edit_session_finished.connect(_on_edit_session_finished)
	add_child(_hud)
	var settings: Node = get_node_or_null("/root/Settings")
	if settings != null:
		settings.settings_changed.connect(_on_settings_changed)
		_on_settings_changed()
	_mcu.serial_text.connect(_hud.get_code_editor_panel().append_serial_text)
	_mcu.serial_line.connect(_hud.get_code_editor_panel().append_serial_line)
	_mcu.sketch_measured.connect(_hud.get_code_editor_panel().add_build_summary)
	_mcu.sketch_compiled.connect(_hud.get_code_editor_panel().clear_error)
	_mcu.sketch_failed.connect(_hud.get_code_editor_panel().show_error)
	_hud.get_code_editor_panel().serial_submitted.connect(_on_serial_submitted)

	var enclosure_panel: EnclosurePanel = _hud.get_enclosure_panel()
	enclosure_panel.open_changed.connect(_on_enclosure_panel_open_changed)
	enclosure_panel.stamp_requested.connect(_on_enclosure_stamp_requested)
	enclosure_panel.stamp_canceled.connect(func() -> void: _interaction.stop_stamping())
	enclosure_panel.settings_edited.connect(_on_enclosure_settings_edited)
	enclosure_panel.export_requested.connect(_on_enclosure_export_requested)
	enclosure_panel.studio_requested.connect(request_studio)
	_hud.get_studio_ui().setup(_studio, _studio_editor)
	var studio_bar: StudioBar = _hud.get_studio_bar()
	studio_bar.back_requested.connect(request_bench)
	studio_bar.undo_requested.connect(func() -> void: undo())
	studio_bar.redo_requested.connect(func() -> void: redo())
	studio_bar.export_requested.connect(_on_studio_export_requested)
	_studio.get_controller().readout_changed.connect(_hud.set_enclosure_readout)

	_autosave = AutosaveManager.new()
	_autosave.save_fn = _save_bound_project
	_autosave.is_busy_fn = _is_dragging_anything
	_autosave.autosave_state_changed.connect(_on_autosave_state_changed)
	add_child(_autosave)
	_thumbnail = ProjectThumbnail.new()
	add_child(_thumbnail)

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
		var load_res: Dictionary = open_project(pending_path)
		if _hud != null:
			if bool(load_res.get("ok", false)):
				_hud.show_toast(
					tr("Loaded project '%s'") % String(load_res.get("project_name", "")),
					false
				)
			else:
				_hud.show_toast(
					tr("Load failed: %s") % String(load_res.get("error", tr("Invalid project"))),
					true
				)
	else:
		refresh_circuit_graph()


func _process(delta: float) -> void:
	# The bench waits as it is while the Studio is open
	if is_studio_active():
		return
	if is_simulating():
		_advance_simulation(delta, true)
	if _enclosure_outdated:
		update_enclosure(EnclosurePreview.Update.SOON)


## While the code editor is open, or a field of the Studio has the focus, Esc is taken before they can use it.
func _input(event: InputEvent) -> void:
	if (
		event.is_action_pressed("menu_back")
		and _hud != null
		and (_hud.is_code_editor_open() or is_studio_active() and _studio.is_text_input_focused())
		and not _modal_open()
	):
		handle_escape()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and _handle_save_key(event):
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _autosave != null and _autosave.is_bound():
		flush_autosave()
		if not _modal_open():
			_resume_input()
	elif what == NOTIFICATION_TRANSLATION_CHANGED and _interaction != null:
		_interaction._emit_context_hint()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu_back"):
		handle_escape()
		get_viewport().set_input_as_handled()
	elif is_studio_active():
		# All other keys belong to the bench. Those of the Studio are in EnclosureStudioStage
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
			toggle_controls()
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
			elif code == KEY_O:
				if _interaction != null and _interaction.is_text_input_focused():
					return
				if not _modal_open():
					toggle_oscilloscope()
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


func get_bus_manager() -> BusManager:
	return _simulator.get_bus_manager() if _simulator != null else null


func get_mcu_simulation() -> McuSimulation:
	return _mcu


func get_sounds() -> SoundEffects:
	return _sounds


func get_multimeter() -> Multimeter:
	return _multimeter


func get_oscilloscope() -> Oscilloscope:
	return _oscilloscope


func get_enclosure_preview() -> EnclosurePreview:
	return _enclosure


func get_enclosure_gizmo() -> EnclosureGizmo:
	return _enclosure_gizmo


# ---------------------------------------------------------------------------
# Enclosure Studio
# ---------------------------------------------------------------------------
func get_studio() -> EnclosureStudioStage:
	return _studio


func get_studio_editor() -> StudioEditor:
	return _studio_editor


func is_studio_active() -> bool:
	return _studio != null and _studio.is_active()


## True while a simulation is running but stands still because the Studio is open.
func is_simulation_paused() -> bool:
	return _is_simulation_paused


## What the buttons of the user do: the Studio opens or closes behind a LoadingVignette. Without a screen it does so at once.
func request_studio() -> void:
	if not is_studio_active() and not _modal_open():
		LoadingVignette.play(get_tree(), enter_studio, LoadingVignette.PRINTER_NOZZLE_TRACE)


func request_bench() -> void:
	if is_studio_active():
		LoadingVignette.play(get_tree(), exit_studio)


## Goes from the bench to the Enclosure Studio. Nothing on the bench is changed: it is only hidden, its lights are switched off,
## its camera and its mouse and keys stand still, and a running simulation is paused. False when it cannot be opened now.
##
## Until something is built there, the Studio starts with the plain box of the circuit, if there is one. A look at it is no change.
func enter_studio() -> bool:
	if is_studio_active() or _modal_open():
		return false
	_suspend_workbench()
	get_viewport().gui_release_focus()
	for controls: Node in [_camera_rig, _interaction]:
		controls.process_mode = Node.PROCESS_MODE_DISABLED
	_set_simulation_paused(is_simulating())

	var layout: EnclosureLayout = _solve_enclosure()
	var document: StudioDocument = _studio.get_controller().get_document()
	if (
		_hud.get_enclosure_panel().get_settings().studio == null
		and (document.shapes.is_empty() or document.to_dict() == _studio_seed)
	):
		_seed_studio(layout)
	_studio.show_circuit(layout, _interaction.get_placed_components())

	for light: Node in _get_workbench_lights():
		_hide_for_studio(light)
	for child: Node in get_children():
		if child is Node3D and child != _studio:
			_hide_for_studio(child)
	_hud.set_studio_active(true)
	_studio.set_input_enabled(true)
	_studio.set_active(true)
	return true


## Back to the bench, which is exactly as it was left, but for the box around the circuit when that was changed.
func exit_studio() -> void:
	if not is_studio_active():
		return
	# What was typed counts
	get_viewport().gui_release_focus()
	_interaction.seal_history()
	_studio.set_active(false)
	for node: Node3D in _hidden_for_studio:
		node.visible = true
	_hidden_for_studio.clear()
	_camera_rig.get_camera().make_current()
	for controls: Node in [_camera_rig, _interaction]:
		controls.process_mode = Node.PROCESS_MODE_INHERIT
	_hud.set_enclosure_readout("")
	_hud.set_studio_active(false)
	_set_simulation_paused(false)
	if not _modal_open():
		_resume_input()
	if _enclosure_outdated:
		_apply_enclosure_settings(true)


## Puts the plain box of the circuit into the Studio.
func _seed_studio(layout: EnclosureLayout) -> void:
	var document: StudioDocument = StudioDocument.create_from_auto_box(layout)
	document.color_preset = _hud.get_enclosure_panel().get_settings().color_preset
	_studio_seed = document.to_dict()
	_studio.get_controller().set_document(document)


## Every change in the Studio ends here. The first one turns its document into a part of the project and shows it on the bench
## from then on. `before` is the document as it was, and `before_id` the shape that was selected.
func _on_studio_edited(label: String, before: Dictionary, before_id: String, merge_key: String) -> void:
	var panel: EnclosurePanel = _hud.get_enclosure_panel()
	var settings: EnclosureSettings = panel.get_settings()
	var values: Dictionary = settings.to_dict()
	if settings.studio == null:
		_studio_seed = before
	else:
		values["studio"] = before
		values["color_preset"] = before["color_preset"]
	var controller: EnclosureStudioController = _studio.get_controller()
	settings.studio = controller.get_document()
	settings.color_preset = settings.studio.color_preset
	settings.enclosure_mode = EnclosureSettings.STUDIO
	if settings.preview_mode == EnclosurePreview.Mode.OFF:
		settings.preview_mode = EnclosurePreview.Mode.TRANSLUCENT
	_push_enclosure_change(label, values, settings.to_dict(), merge_key, before_id, controller.get_selected_id())
	panel.set_settings(settings)
	_apply_enclosure_settings(false)


## On the bench, the size and the warnings of the panel are those of the solids.
func _on_studio_rebuilt() -> void:
	if not is_studio_active():
		_hud.get_enclosure_panel().refresh_studio()


## The solids that are exported are those of the document as it is now.
func _on_studio_export_requested(target: StlExporter.Target) -> void:
	get_viewport().gui_release_focus()
	if not _modal_open():
		_hud.get_enclosure_panel().open_export_dialog(target)


## The lights of the room. Those of LEDs are off with their parts.
func _get_workbench_lights() -> Array[Node]:
	return _lighting.find_children("*", "Light3D", true, false)


func _hide_for_studio(node: Node3D) -> void:
	if node.visible:
		_hidden_for_studio.append(node)
		node.visible = false


## The sketches do not go on by themselves, see _process(). Only sound would.
func _set_simulation_paused(is_paused: bool) -> void:
	_is_simulation_paused = is_paused
	for part: ComponentInstance in _interaction.get_placed_components():
		if part.get_buzzer_tone_player() != null:
			part.get_buzzer_tone_player().set_held(is_paused)


## Mouse and keys go to the bench or to the Studio again, after a window above it was closed.
func _resume_input() -> void:
	if is_studio_active():
		_studio.set_input_enabled(true)
		return
	_camera_rig.set_input_enabled(true)
	_interaction.set_input_enabled(true)


## Solves the printed box for the circuit on the bench, shows it in its panel and around the perfboard, and draws
## the circuit inside of it. While nobody looks at either, it only stays marked as outdated. `update` says when the
## solids of a new shape are built; everything else is up to date at once. `active_id` is a part that is being dragged.
##
## In Studio mode the solids are those of the Studio. The layout still says where the circuit and the parts on the lid and the
## walls are, but its walls have no handles and cannot be stamped.
func update_enclosure(
	update: EnclosurePreview.Update = EnclosurePreview.Update.NOW, active_id: String = ""
) -> void:
	var panel: EnclosurePanel = _hud.get_enclosure_panel()
	var studio: EnclosureStudioController = _studio.get_controller() if panel.get_settings().is_studio_mode() else null
	_enclosure.set_studio(studio)
	var is_shown: bool = _enclosure.get_mode() != EnclosurePreview.Mode.OFF
	if not is_shown:
		_seat_circuit(null)
		_place_panel_parts(null)
		_enclosure_gizmo.show_layout(null)
		_interaction.refresh_stamp()
		_hud.set_enclosure_active(false)
		if not panel.is_open():
			return
	_enclosure_outdated = false
	var layout: EnclosureLayout = _solve_enclosure()
	if studio != null:
		_interaction.stop_stamping()
		studio.set_layout(layout if layout.eligible else null)
		if not is_shown:
			studio.flush_rebuild()
	panel.show_layout(layout, studio)
	if not is_shown:
		return
	var board: ComponentInstance = _interaction.find_placed_component(layout.board_id)
	if board != null:
		_enclosure.show_layout(layout, board.get_position_mm(), update, active_id)
	else:
		_enclosure.clear()
	if studio != null:
		_enclosure_gizmo.show_layout(null)
	else:
		_enclosure_gizmo.show_layout(_enclosure.get_layout(), _enclosure.transform, _enclosure.get_lid_lift_mm())
	_seat_circuit(layout if panel.get_settings().board_seated else null)
	_place_panel_parts(layout)
	_interaction.refresh_stamp()
	_hud.set_enclosure_active(layout.eligible)


func _solve_enclosure() -> EnclosureLayout:
	return EnclosureLayout.solve(_get_enclosure_project(), _registry, _copy_enclosure_params())


func _get_enclosure_project() -> Dictionary:
	return ProjectSerializer.serialize_state(
		_current_project_name, _interaction.get_placed_components(), _wire_manager.get_wires()
	)


## A copy, because the preview keeps the layout while the panel changes its values.
func _copy_enclosure_params() -> EnclosureParams:
	return EnclosureParams.from_dict(_hud.get_enclosure_panel().get_params().to_dict())


## Draws the perfboard with everything on it on the standoffs, and the parts beside it on the inner floor. null, or
## a layout without a box, puts all of them back on the bench. Only a view, see ComponentInstance.set_seat_lift_mm().
func _seat_circuit(layout: EnclosureLayout) -> void:
	var lifts_mm: Dictionary = BenchLoader.get_seat_lifts_mm(layout, _interaction)
	if lifts_mm.is_empty() and not _is_circuit_seated:
		return
	if _interaction.set_seat_lifts_mm(lifts_mm):
		_update_probe_positions()
	_is_circuit_seated = _interaction.get_placed_components().any(
		func(part: ComponentInstance) -> bool: return part.get_seat_lift_mm() != 0.0
	)


## Draws the parts that are fixed to the lid or a wall there, whether the circuit is in the box or not. null, or a layout
## without a box, puts them back on the bench. Only a view, see ComponentInstance.set_panel_pose().
func _place_panel_parts(layout: EnclosureLayout) -> void:
	var poses: Dictionary = BenchLoader.get_panel_poses(layout, _enclosure)
	if _interaction.set_panel_poses(poses, layout.board_id if layout != null else ""):
		_update_probe_positions()
		_hud.refresh_inspector_transform()


func _on_interaction_panel_mount_changed(_part: ComponentInstance) -> void:
	_enclosure_outdated = true
	update_enclosure()
	_hud.refresh_inspector_transform()


func _on_interaction_panel_mount_dragged(part: ComponentInstance) -> void:
	update_enclosure(EnclosurePreview.Update.DRAG, part.instance_id)


## Fixes a part to a face of the enclosure where nothing is in its way, or takes it off when `face` is "". A part that is
## there already stays. Says why when there is no room.
func mount_to_face(comp: ComponentInstance, face: String) -> bool:
	if face.is_empty():
		return _interaction.detach_from_panel(comp)
	if comp.get_panel_mount()["face"] == face:
		return true
	var reason: String = comp.check_panel_mount(face)
	if not reason.is_empty():
		_hud.show_toast(reason, true)
		return false
	# The box as it will be: it does not make room for this part any more, and the part has no opening yet
	var project: Dictionary = _get_enclosure_project()
	for entry: Dictionary in project["components"]:
		if entry["instance_id"] == comp.instance_id:
			entry["panel_mount"] = PanelMount.to_entry(PanelMount.make(face, 0.0, 0.0))
	var params: EnclosureParams = _copy_enclosure_params()
	var hidden: PackedStringArray = params.hidden_cutout_keys.duplicate()
	for index: int in comp.component_data.enclosure_cutouts.size():
		hidden.append(EnclosureLayout.make_cutout_key(comp.instance_id, index))
	params.hidden_cutout_keys = hidden
	var layout: EnclosureLayout = EnclosureLayout.solve(project, _registry, params)
	if not layout.eligible:
		_hud.show_toast(layout.warnings[0]["message"], true)
		return false
	var place: Dictionary = {}
	for rot_deg: int in [0, 90]:
		place = layout.find_free_panel_place(comp.instance_id, comp.component_data, face, rot_deg)
		if place["ok"]:
			return _interaction.attach_to_panel(comp, face, place["u_mm"], place["v_mm"], rot_deg)
	var needed: Vector2 = place["needed_mm"]
	_hud.show_toast(
		tr("There is no free place for %s there: it needs %.0f × %.0f mm. Drag a wall or the lid outward to make room.")
		% [comp.component_data.get_localized_name(), needed.y, needed.x], true
	)
	return false


## One step of dragging a wall or the lid.
func _on_enclosure_resize_requested(key: String, value_mm: float) -> void:
	_hud.get_enclosure_panel().get_params().set(key, value_mm)
	update_enclosure(EnclosurePreview.Update.DRAG)
	_show_enclosure_readout()


func _show_enclosure_readout() -> void:
	_hud.set_enclosure_readout(_enclosure_gizmo.get_readout_text())


func _on_enclosure_resize_ended() -> void:
	_enclosure.flush_rebuild()
	_hud.set_enclosure_readout("")


## The whole drag of a wall or the lid is one Undo entry.
func _on_enclosure_resize_committed(before_params: Dictionary, after_params: Dictionary) -> void:
	var before: Dictionary = _hud.get_enclosure_panel().get_settings().to_dict()
	var after: Dictionary = before.duplicate(true)
	before["params"] = before_params
	after["params"] = after_params
	_push_enclosure_change(tr("Resize Enclosure"), before, after)


func _on_enclosure_panel_open_changed(is_open: bool) -> void:
	if not is_open:
		_interaction.stop_stamping()
	_request_enclosure_update()


func _on_enclosure_stamp_requested(template: Dictionary) -> void:
	if _enclosure_outdated:
		update_enclosure()
	if not _interaction.start_stamping(template):
		_hud.get_enclosure_panel().set_stamping(false)
		if is_simulating():
			_hud.show_toast(tr("Stop the simulation to edit the enclosure."), true)
		else:
			_hud.show_toast(tr("Show the enclosure first: choose a Preview other than Off."), true)


func _on_interaction_stamping_changed(is_active: bool) -> void:
	_hud.get_enclosure_panel().set_stamping(is_active)


func _request_enclosure_update() -> void:
	_enclosure_outdated = true


func _on_enclosure_settings_edited(label: String, before: Dictionary, after: Dictionary, merge_key: String) -> void:
	_push_enclosure_change(label, before, after, merge_key)
	# Numbers can change many times a second. Everything else is a single click
	_apply_enclosure_settings(merge_key.is_empty())


## `before_id` and `after_id` are the shapes that are selected in the Studio before and after the change.
func _push_enclosure_change(
	label: String, before: Dictionary, after: Dictionary, merge_key: String = "", before_id: String = "", after_id: String = ""
) -> void:
	var command: CommandHistory.Command = CommandHistory.make_command(
		label, _restore_enclosure_settings.bind(before, before_id), _restore_enclosure_settings.bind(after, after_id), merge_key,
		before, after
	)
	command.scope = CommandHistory.SCOPE_ENCLOSURE
	_interaction.get_history().push(command)


## Undo, Redo and project files. The document of the Studio is always the one in the settings, or the plain box again.
func _restore_enclosure_settings(values: Dictionary, selected_id: String = "") -> void:
	var panel: EnclosurePanel = _hud.get_enclosure_panel()
	var controller: EnclosureStudioController = _studio.get_controller()
	var had_shapes: bool = panel.get_settings().studio != null
	var settings: EnclosureSettings = EnclosureSettings.from_dict(values)
	var is_same_box: bool = settings.params.to_dict() == panel.get_params().to_dict()
	panel.set_settings(settings)
	if settings.studio != null:
		if settings.studio.to_dict() == controller.get_document().to_dict():
			settings.studio = controller.get_document()
		else:
			controller.set_document(settings.studio)
	elif had_shapes:
		controller.set_document(StudioDocument.from_dict(_studio_seed))
	if is_studio_active():
		if not is_same_box:
			var layout: EnclosureLayout = _solve_enclosure()
			if settings.studio == null:
				_seed_studio(layout)
			_studio.show_circuit(layout, _interaction.get_placed_components())
		controller.select_shape(selected_id)
	_apply_enclosure_settings(true)


## Brings the preview in line with the panel. New sizes wait for the next frame, so that dragging a value stays
## smooth. A new color needs neither a layout nor a mesh.
func _apply_enclosure_settings(now: bool) -> void:
	_enclosure_outdated = true
	if is_studio_active():
		# The bench is hidden. exit_studio() comes back to this
		return
	var settings: EnclosureSettings = _hud.get_enclosure_panel().get_settings()
	_enclosure.set_color_preset(settings.color_preset)
	if _enclosure.get_mode() != settings.preview_mode:
		_enclosure.set_mode(settings.preview_mode)
		now = true
	if now:
		update_enclosure()


## A new or another project starts without the box of the last one.
func _on_workbench_cleared() -> void:
	exit_studio()
	_studio_seed = {}
	_studio.get_controller().set_document(StudioDocument.new())
	_studio.get_controller().set_layout(null)
	_studio.reset_view()
	_studio_editor.active_layer = StudioShape.BASE
	_hud.get_enclosure_panel().clear_export_result()
	_restore_enclosure_settings({})


## Writes a .stl file of the box for the circuit as it is now, and says so in the panel. In the Studio, and in Studio mode, it is
## the box that was built there. Returns the result of StlExporter.
func export_enclosure(target: StlExporter.Target, path: String) -> Dictionary:
	var layout: EnclosureLayout = _solve_enclosure()
	var solid: CsgEnclosureBuilder = null
	if is_studio_active() or _hud.get_enclosure_panel().get_settings().is_studio_mode():
		var controller: EnclosureStudioController = _studio.get_controller()
		controller.cancel_drag()
		controller.set_layout(layout if layout.eligible else null)
		controller.flush_rebuild()
		solid = controller.get_solid()
	else:
		_enclosure.flush_rebuild()
	var result: Dictionary = StlExporter.new(layout, solid).export_stl(target, path)
	_hud.get_enclosure_panel().show_export_result(result)
	return result


func _on_enclosure_export_requested(target: StlExporter.Target, path: String) -> void:
	var result: Dictionary = export_enclosure(target, path)
	if result["ok"]:
		_hud.show_toast(tr("Saved %d triangles to %s") % [result["triangles"], result["path"]], false)
	else:
		_hud.show_toast(result["error"], true)


## Meter [M]: usable with the simulation on or off, but not under a modal.
func toggle_multimeter() -> void:
	if _interaction != null and not _modal_open():
		_interaction.toggle_multimeter()


## Scope [O]: the same.
func toggle_oscilloscope() -> void:
	if _interaction != null and not _modal_open():
		_interaction.toggle_oscilloscope()


## Again on the probe that is waiting for a pin: stops waiting.
func _on_oscilloscope_clip_requested(probe: int) -> void:
	if _interaction.is_clipping_probe() and _oscilloscope.get_target() == probe:
		_interaction.cancel_oscilloscope_step()
	else:
		_interaction.start_clipping(probe)


## Code [K]: usable with the simulation or multimeter on, but not under a modal.
func toggle_code_editor() -> void:
	if _hud == null or _modal_open():
		return
	_hud.toggle_code_editor()
	if _hud.is_code_editor_open():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Daylight or the desk lamp. The choice is kept for the next start.
func set_lighting_mode(mode: LightingBuilder.Mode) -> void:
	_apply_lighting_mode(mode)
	var settings: Node = get_node_or_null("/root/Settings")
	if settings != null and settings.workshop_lighting != mode:
		settings.workshop_lighting = mode
		settings.save_settings()


func get_lighting_mode() -> LightingBuilder.Mode:
	return LightingBuilder.get_mode(_lighting)


func _apply_lighting_mode(mode: LightingBuilder.Mode) -> void:
	LightingBuilder.apply_mode(_lighting, mode)
	_hud.set_lighting_mode(mode)


func _on_settings_changed() -> void:
	_apply_lighting_mode(get_node("/root/Settings").workshop_lighting)


## Controls Reference [F1]: also opens above the pause overlay, but not above Save Project or Settings.
func toggle_controls() -> void:
	if _hud == null or _hud.is_save_modal_open() or _hud.is_settings_open() or _hud.is_export_dialog_open():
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
		_oscilloscope.clear_samples()
		if _hud != null:
			_hud.set_simulation_running(true)
			_hud.set_thermal_source(_simulator.get_thermal_state)
			# Also stores the text typed in this frame, so it must come before the sketches start
			_hud.get_code_editor_panel().set_editing_locked(true)
			if comps.any(McuSimulation.has_sketch):
				_hud.get_code_editor_panel().clear_serial()
			_hud.get_code_editor_panel().clear_build_summary()
		# All capacitors are empty when the power comes on, also for setup()
		_simulator.step_circuit(0.0)
		_mcu.start(comps)
		_apply_simulation_feedback()
	else:
		_mcu.stop()
		_simulator.stop(comps)
		_oscilloscope.clear_samples()
		if _interaction != null:
			_interaction.set_simulation_mode(false)
		if _hud != null:
			_hud.set_simulation_running(false)
			_hud.set_thermal_source(Callable())
			_hud.get_code_editor_panel().set_editing_locked(false)
		_on_history_changed()
		refresh_circuit_graph()
		_refresh_hovered_pin_hud()
		if _hud != null:
			_hud.refresh_inspector_readouts()

	return _simulator.is_running()


func _on_serial_submitted(instance_id: String, text: String) -> void:
	if not _mcu.send_serial(instance_id, text):
		_hud.get_code_editor_panel().append_serial_line(
			tr("%s is not running a sketch: nothing was sent") % instance_id
		)


## Runs the sketches and the capacitors for exactly this much virtual time, without the per-frame time limit. For
## tests: turn off processing on this node first, or frames add their own time.
func step_mcu_simulation(delta_sec: float) -> void:
	if is_simulating():
		_advance_simulation(delta_sec, false)


## Where sketches run, they and the circuit move on together in slices of 1 ms.
func _advance_simulation(delta_sec: float, is_limited: bool) -> void:
	var has_changed: bool
	if _mcu.get_board_count() > 0:
		has_changed = _mcu.advance(delta_sec, McuSimulation.FRAME_BUDGET_USEC if is_limited else 0)
	else:
		has_changed = _simulator.step_circuit(delta_sec, CircuitSimulator.FRAME_BUDGET_USEC if is_limited else 0)
	if has_changed:
		_apply_simulation_feedback()
	elif _hud != null:
		# Parts go on warming up or cooling down while nothing else changes
		_hud.refresh_inspector_temperature()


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


# ---------------------------------------------------------------------------
# Project file and autosave
# ---------------------------------------------------------------------------
func get_autosave() -> AutosaveManager:
	return _autosave


## Loads a project and goes on saving it by itself. A built-in example is only read: the first change makes a copy of it.
## load_project() alone leaves the project without a file, so that nothing is ever saved unless asked for.
func open_project(file_path: String) -> Dictionary:
	var result: Dictionary = load_project(file_path)
	if result["ok"]:
		_bind_project(file_path)
	return result


func _bind_project(path: String) -> void:
	_autosave.bind_project(path)
	_after_path_changed()


func _after_path_changed() -> void:
	var path: String = _autosave.get_project_path()
	if not path.is_empty() and not ProjectSerializer.is_example_path(path):
		get_node("/root/Settings").remember_project(path)
	_on_autosave_state_changed(_autosave.get_state())


func _on_autosave_state_changed(state: String) -> void:
	_hud.set_autosave_state(state, _autosave.get_project_path(), _autosave.get_error())
	if state == AutosaveManager.STATE_SAVED or state == AutosaveManager.STATE_IDLE:
		_may_leave_unsaved = false
		_is_failure_shown = false
	elif state == AutosaveManager.STATE_ERROR and not _is_failure_shown:
		_is_failure_shown = true
		_hud.show_toast(_autosave.get_error(), true)


## Everything that is in the project file and can be changed ends here: each step of the history, also Undo and Redo, and
## the sketches, which have an Undo of their own.
func _on_project_edited(_code: String = "") -> void:
	if _autosave == null:
		return
	_autosave.mark_dirty()
	if ProjectSerializer.is_example_path(_autosave.get_project_path()):
		# The change is complete at the end of the frame
		_copy_example.call_deferred()


func _copy_example() -> void:
	if ProjectSerializer.is_example_path(_autosave.get_project_path()) and not _autosave.is_busy():
		_autosave.flush()


func _is_dragging_anything() -> bool:
	return (
		Input.get_mouse_button_mask() != 0 or _studio.get_controller().is_dragging()
		or _interaction.get_mode() in [
			WorkbenchInteraction.Mode.MOVING, WorkbenchInteraction.Mode.RESIZING, WorkbenchInteraction.Mode.PANEL_MOVING,
		]
	)


## For the AutosaveManager. An example goes on in a new file of the user.
func _save_bound_project() -> Dictionary:
	var path: String = _autosave.get_project_path()
	var is_example: bool = ProjectSerializer.is_example_path(path)
	var result: Dictionary = {}
	if is_example:
		result = save_project(
			ProjectSerializer.make_unique_name(_current_project_name + ProjectSerializer.COPY_SUFFIX, _projects_dir)
		)
	else:
		result = ProjectSerializer.save_project_file(
			path, _current_project_name, _interaction.get_placed_components(), _wire_manager.get_wires(),
			_hud.get_enclosure_panel().get_settings(), _oscilloscope.to_dict()
		)
	if not result["ok"]:
		return result
	_saved_scope = _oscilloscope.to_dict()
	if is_example:
		_autosave.move_project(result["path"])
		_after_path_changed()
		_hud.show_toast(tr("Your changes go into a copy of the example: '%s'") % result["project_name"], false)
	_thumbnail.capture(result["path"], _is_leaving)
	return result


## Text that is still being typed into a field or the sketch counts as well.
func _store_typed_values() -> void:
	_hud.get_code_editor_panel().store_code()
	if is_studio_active():
		get_viewport().gui_release_focus()
		return
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused != null and focused.get_parent() is SpinBox:
		(focused.get_parent() as SpinBox).apply()


## Ctrl+S and the Save buttons: saves at once, or when the current drag is over. A project without a file gets a name first.
func save_current_project() -> void:
	if not _autosave.is_bound():
		_hud.open_save_modal()
		return
	if _autosave.is_busy():
		_autosave.save_soon()
		return
	var was_example: bool = ProjectSerializer.is_example_path(_autosave.get_project_path())
	_store_typed_values()
	if not _autosave.save_now():
		_hud.show_toast(_autosave.get_error(), true)
	elif not was_example:
		_hud.show_toast(tr("Saved '%s'") % _autosave.get_project_path().get_file(), false)


## Ctrl+S saves and Ctrl+Shift+S saves a copy, also while typing: neither of them is text. True when it was one of the two.
func _handle_save_key(event: InputEventKey) -> bool:
	var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if code != KEY_S or not event.pressed or not (event.ctrl_pressed or event.meta_pressed) or event.alt_pressed:
		return false
	if event.echo or _modal_open():
		return true
	if not event.shift_pressed:
		save_current_project()
	elif not _autosave.is_busy():
		_store_typed_values()
		_hud.open_save_as_modal()
	return true


## Before the workshop goes away: ends what the user is doing and writes what is not saved yet. False when that failed.
func flush_autosave() -> bool:
	_store_typed_values()
	_suspend_workbench()
	_is_leaving = true
	var is_saved: bool = _flush_with_scope()
	_is_leaving = false
	return is_saved


## Looking at a circuit with the oscilloscope is no change, so it never starts a save by itself. But when the user leaves a project of
## their own, its probes and settings go into the file once. An example stays as it is.
func _flush_with_scope() -> bool:
	var path: String = _autosave.get_project_path()
	if path.is_empty() or ProjectSerializer.is_example_path(path) or _oscilloscope.to_dict() == _saved_scope:
		return _autosave.flush()
	return _autosave.save_now()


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
	var res: Dictionary = ProjectSerializer.save_project(
		project_name, comps, wires, target_dir, _hud.get_enclosure_panel().get_settings(), _oscilloscope.to_dict()
	)
	if bool(res.get("ok", false)):
		_saved_scope = _oscilloscope.to_dict()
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

	# What is loaded now does not belong into the file of the last project
	_flush_with_scope()
	_bind_project("")
	var pdata: Dictionary = loaded.get("data", {}) as Dictionary

	if _interaction != null:
		_interaction.clear_workbench()
	elif _wire_manager != null:
		_wire_manager.clear_all_wires()

	var placed: Dictionary = BenchLoader.place_circuit(pdata, _interaction, _wire_manager)

	_current_project_name = String(loaded.get("project_name", ""))
	if _interaction != null:
		_interaction.get_history().clear()
	if _hud != null:
		_hud.set_current_project_name(_current_project_name)
	_refresh_code_boards()
	refresh_circuit_graph()
	_oscilloscope.apply_dict(pdata.get("oscilloscope"), _interaction.find_placed_component)
	_saved_scope = _oscilloscope.to_dict()
	_restore_enclosure_settings(pdata["enclosure"] if pdata.get("enclosure") is Dictionary else {})

	return {
		"ok": true,
		"error": "",
		"path": String(loaded.get("path", file_path)),
		"project_name": _current_project_name,
		"component_count": placed["component_count"],
		"wire_count": placed["wire_count"],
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
	_refresh_instruments()
	_request_enclosure_update()


func toggle_camera_mode() -> CameraRig.Mode:
	if _camera_rig == null:
		return CameraRig.Mode.ORBIT
	return _camera_rig.toggle_mode()


## Handles Esc (menu_back) per docs/architecture.md:
## 1. Save Project, Controls, Settings or a file dialog open -> close it. The pause overlay below stays open.
##    In the Enclosure Studio, _handle_studio_escape() has the rest.
## 2. Parts drawer or another popover open -> close it.
## 3. Typing in the code editor -> close the code editor.
## 4. Active placement/move mode, wire or solder bridge -> cancel operation first.
## 5. Captured mouse -> release mouse only (do not open pause overlay).
## 6. Pause overlay open -> close pause overlay.
## 7. Code editor open -> close it.
## 8. Oscilloscope in use -> put its probes away. Its window stays.
## 9. Multimeter active -> clear its probes, then exit multimeter mode.
## 10. Solder tool active -> back to the Select tool.
## 11. Otherwise -> open pause overlay.
func handle_escape() -> String:
	if _hud != null and _hud.is_export_dialog_open():
		_hud.get_enclosure_panel().close_export_dialog()
		return "closed_export_dialog"
	if _hud != null and _hud.is_save_modal_open():
		_hud.close_save_modal()
		return "closed_save_modal"
	if _hud != null and _hud.is_controls_open():
		_hud.close_controls()
		return "closed_controls"
	if _hud != null and _hud.is_settings_open():
		_hud.close_settings()
		return "closed_settings"
	if _hud != null and _hud.is_popover_open():
		_hud.close_popovers()
		return "closed_popover"
	if is_studio_active() and not _hud.is_pause_open():
		return _handle_studio_escape()
	if _hud != null and not _hud.is_pause_open() and _hud.get_code_editor_panel().cancel_tab_question():
		return "cancelled_tab_question"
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
		_resume_input()
		return "closed_pause"
	if _hud != null and _hud.is_code_editor_open():
		_hud.close_code_editor()
		return "closed_code_editor"
	if _interaction != null and _interaction.cancel_oscilloscope_step():
		return "cancelled_oscilloscope"
	if _interaction != null and _interaction.cancel_multimeter_step():
		return "cancelled_multimeter"
	if _interaction != null and _interaction.exit_solder_tool():
		return "exited_solder"
	open_pause()
	return "opened_pause"


## Esc in the Enclosure Studio: puts back what is being dragged, then selects nothing, then opens the pause overlay. While
## typing it only leaves the text field, which is as it was before.
func _handle_studio_escape() -> String:
	if _studio.is_text_input_focused():
		_hud.get_studio_ui().get_inspector().discard_typed_text()
		get_viewport().gui_release_focus()
		return "released_focus"
	if _studio.get_controller().cancel_drag():
		return "cancelled_studio_drag"
	if not _studio.get_controller().get_selected_id().is_empty():
		_studio.get_controller().select_shape("")
		return "deselected_shape"
	open_pause()
	return "opened_pause"


## Pause Menu (Esc while idle, or the menu button at the top right).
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
	if is_studio_active():
		_studio.set_input_enabled(false)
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


## An instrument in use comes before the tool below it.
func _on_interaction_tool_changed(tool: WorkbenchInteraction.Tool) -> void:
	if _hud == null:
		return
	if _interaction.is_oscilloscope_active():
		_hud.set_tool_mode("scope")
	elif _interaction.is_multimeter_active():
		_hud.set_tool_mode("meter")
	else:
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


## The Inspector's value controls stay usable during simulation, so only modals block them.
func _on_component_value_requested(comp: ComponentInstance, key: StringName, value: float) -> void:
	if _modal_open():
		return
	if _interaction != null:
		_interaction.set_component_value(comp, key, value)


## What a hand does to a part while it is simulated, see ComponentBehavior.set_live_inputs(). It is no edit: no Undo and nothing to
## save.
func _on_live_inputs_requested(comp: ComponentInstance, values: Dictionary) -> void:
	if not is_simulating() or _modal_open() or comp == null or not is_instance_valid(comp):
		return
	if comp.get_behavior().set_live_inputs(values):
		_evaluate_circuit()
		_mcu.read_circuit()
		_apply_simulation_feedback()


func _on_interaction_circuit_value_changed(comp: ComponentInstance) -> void:
	# A toggle switch joins or splits nets, while other values only change what flows in them
	if not comp.get_behavior().get_click_toggle().is_empty():
		refresh_circuit_graph()
	if is_simulating():
		_evaluate_circuit()
		_mcu.read_circuit()
		_apply_simulation_feedback()
	else:
		_refresh_instruments()
	if _hud != null:
		_hud.refresh_inspector_transform()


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
	_request_enclosure_update()
	_update_probe_positions()


func _on_interaction_board_flip_changed(_comp: ComponentInstance, _flipped: bool) -> void:
	if _hud != null:
		_hud.refresh_inspector_transform()


func _on_solder_clear_requested(comp: ComponentInstance) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null:
		_interaction.clear_solder(comp)


func _on_eeprom_clear_requested(comp: ComponentInstance) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null:
		_interaction.clear_eeprom(comp)


## Soldered pads and bridges conduct, so every solder edit (also through undo/redo) changes the netlist.
func _on_interaction_solder_changed(_comp: ComponentInstance) -> void:
	refresh_circuit_graph()
	if _hud != null:
		_hud.refresh_inspector_transform()


## A part that is plugged in, pulled out or moved to other holes changes the netlist.
func _on_interaction_mounts_changed() -> void:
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
	instance.firmware_code_changed.connect(_on_project_edited)
	instance.firmware_tabs_changed.connect(_on_project_edited)
	instance.eeprom_changed.connect(_on_project_edited)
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


func _on_wire_bends_requested(wire: WireInstance, bends_mm: PackedVector3Array) -> void:
	if is_simulating() or _modal_open():
		return
	if _interaction != null:
		_interaction.set_wire_bends_mm(wire, bends_mm)


func _on_wire_bends_changed(_wire: WireInstance) -> void:
	if _hud != null:
		_hud.refresh_inspector_transform()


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
	if _interaction == null or _modal_open():
		return false
	if is_studio_active():
		return _step_studio_history(false)
	return not is_simulating() and _interaction.undo()


## Redo (HUD button / Ctrl+Y / Ctrl+Shift+Z). Ignored while simulating or while a modal is open.
func redo() -> bool:
	if _interaction == null or _modal_open():
		return false
	if is_studio_active():
		return _step_studio_history(true)
	return not is_simulating() and _interaction.redo()


## Undo and Redo in the Enclosure Studio, also while a simulation is paused there. They stop at the last change of the bench,
## which is out of sight. In the middle of a drag, only that is put back.
func _step_studio_history(is_redo: bool) -> bool:
	get_viewport().gui_release_focus()
	if _studio.get_controller().cancel_drag():
		return true
	var history: CommandHistory = _interaction.get_history()
	if (history.get_redo_scope() if is_redo else history.get_undo_scope()) != CommandHistory.SCOPE_ENCLOSURE:
		return false
	return history.redo() if is_redo else history.undo()


func _on_undo_requested() -> void:
	undo()


func _on_redo_requested() -> void:
	redo()


func _on_simulation_toggle_requested() -> void:
	if is_studio_active() or _modal_open():
		return
	toggle_simulation()


func _on_interactive_component_clicked(comp: ComponentInstance) -> void:
	if not is_simulating() or comp == null:
		return
	if _interaction != null and not comp.get_behavior().get_click_toggle().is_empty():
		_sounds.play(SoundEffects.Sound.CLICK)
		_interaction.toggle_clicked_component(comp)
		return
	if not comp.is_interactive_button():
		return
	var comps: Array[ComponentInstance] = (
		_interaction.get_placed_components() if _interaction != null else []
	)
	var wires: Array[WireInstance] = _wire_manager.get_wires() if _wire_manager != null else []
	_sounds.play(SoundEffects.Sound.CLICK)
	_simulator.toggle_button(comp.instance_id, comps, wires, _circuit_graph)
	_mcu.read_circuit()
	_apply_simulation_feedback()


## RESET restarts the sketch of its board when it goes down. BOOT holds its pin at GND until it is let go.
func _on_onboard_button_changed(comp: ComponentInstance, control_id: StringName, pressed: bool) -> void:
	comp.get_behavior().set_control_held(control_id, pressed)
	if not is_simulating():
		return
	if control_id == McuBoardBehavior.BOOT_BUTTON:
		_evaluate_circuit()
		_mcu.read_circuit()
		_apply_simulation_feedback()
	elif pressed and _mcu.reset_board(comp.instance_id):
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
			_hud.clear_live_warnings()
	else:
		if _wire_manager != null:
			_wire_manager.apply_short_circuit_highlights(PackedStringArray())
		if _hud != null:
			var has_oc: bool = _simulator.has_overcurrent()
			var compatibility: Array[Dictionary] = _simulator.get_compatibility_warnings()
			var damage: Array[Dictionary] = _simulator.get_damage_warnings()
			var grounds: Array[Dictionary] = _simulator.get_ground_warnings()
			var warn_count: int = compatibility.size() + damage.size() + grounds.size() + (1 if has_oc else 0)
			_hud.set_circuit_status(comps.size(), wires.size(), net_count, warn_count, 0)
			_hud.set_overcurrent_warning(has_oc, CircuitSimulator.OVERCURRENT_WARNING_TEXT)
			_hud.set_damage_warnings(damage)
			_hud.set_ground_warnings(grounds)
			_hud.set_compatibility_warnings(compatibility)

	_refresh_hovered_pin_hud()
	_refresh_instruments()
	if _hud != null:
		_hud.refresh_inspector_readouts()


func _refresh_instruments() -> void:
	if _multimeter != null and _multimeter.is_active():
		_multimeter.refresh()
	if _oscilloscope != null:
		_oscilloscope.refresh()


func _update_probe_positions() -> void:
	if _multimeter != null:
		_multimeter.update_probe_positions()
	if _oscilloscope != null:
		_oscilloscope.update_probe_positions()


func _on_multimeter_reading_changed() -> void:
	if _hud != null:
		_hud.show_multimeter(_multimeter)


func _on_instrument_toggled(_is_active: bool) -> void:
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
		if _is_waiting_for_solder(comp, pin_id):
			state_label = tr(UNSOLDERED_PAD_LABEL)
		enriched["readout"] = "%s · %s" % [base_readout, state_label]
		enriched["sim_state_label"] = state_label
	return enriched


## True for a bare perfboard pad that holds a wire or a mounted pin, and for a mounted pin in such a pad
## that nothing else connects.
func _is_waiting_for_solder(comp: ComponentInstance, pin_id: String) -> bool:
	var has_wire: bool = not _wire_manager.get_wires_for_pin(comp, pin_id).is_empty()
	if not comp.has_pin_contact(pin_id):
		return has_wire or PinMounting.get_occupied_holes(comp).has(pin_id)
	var host: ComponentInstance = comp.get_mount_host()
	if host == null or not comp.get_mount()["holes"].has(pin_id):
		return false
	return (
		not host.has_pin_contact(comp.get_mount()["holes"][pin_id])
		and _simulator.get_pin_state(comp.instance_id, pin_id)["state"] == "floating"
	)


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
	_hud.get_studio_bar().set_history_state(
		history.get_undo_label() if history.get_undo_scope() == CommandHistory.SCOPE_ENCLOSURE else "",
		history.get_redo_label() if history.get_redo_scope() == CommandHistory.SCOPE_ENCLOSURE else ""
	)


func _on_interaction_hint_changed(hint_text: String) -> void:
	if _hud != null:
		_hud.set_interaction_hint(hint_text)


func _on_interaction_selection_changed(selected: ComponentInstance) -> void:
	if _hud != null:
		_hud.set_selected_component(selected)


func _on_interaction_selected_transform_changed(_selected: ComponentInstance) -> void:
	_request_enclosure_update()
	_update_probe_positions()
	if _hud != null:
		_hud.refresh_inspector_transform()


func _on_interaction_pin_hovered(pin_info: Dictionary) -> void:
	if _hud != null:
		_hud.set_hovered_pin(_format_live_pin_hover_info(pin_info))


func _on_resume_requested() -> void:
	if _hud != null:
		_hud.close_save_modal()
		_hud.close_pause()
	_resume_input()


func _on_modal_opened() -> void:
	_suspend_workbench()


func _on_modal_closed() -> void:
	if not _modal_open():
		_resume_input()


## Save and Save As with a name. The project goes on in that file.
func _on_save_project_requested(raw_name: String) -> void:
	var path: String = ProjectSerializer.make_project_path(raw_name, _projects_dir)
	var error: String = ProjectSerializer.check_new_name(raw_name, _projects_dir)
	var res: Dictionary = { "ok": false, "error": error }
	if error.is_empty() or path == _autosave.get_project_path() and not path.is_empty():
		# The old file gets what belongs to it. An example stays as it is
		if not ProjectSerializer.is_example_path(_autosave.get_project_path()):
			_autosave.flush()
		res = save_project(raw_name)
	if bool(res.get("ok", false)):
		_bind_project(res["path"])
		_thumbnail.capture(res["path"])
		var saved_name: String = String(res.get("project_name", ""))
		_hud.close_save_modal()
		_hud.show_toast(
			tr("Saved '%s%s'") % [saved_name, ProjectSerializer.FILE_EXTENSION],
			false
		)
	else:
		var err: String = String(res.get("error", tr("Could not save project.")))
		_hud.set_save_modal_error(err)
		_hud.show_toast(err, true)


func _on_main_menu_requested() -> void:
	if is_simulating():
		set_simulation_running(false)
	if _autosave.is_bound() and not flush_autosave() and not _may_leave_unsaved:
		_may_leave_unsaved = true
		_hud.show_toast(
			tr("%s Choose Main Menu again to leave without the last changes.") % _autosave.get_error(), true
		)
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	LoadingVignette.play(get_tree(), get_tree().change_scene_to_file.bind(MAIN_MENU_SCENE))
