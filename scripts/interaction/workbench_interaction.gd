class_name WorkbenchInteraction
extends Node
## Handles electronic component placement, selection, move, rotate, and delete on the workbench.
## Lives below CameraRig in the Workshop scene tree so its _unhandled_input runs first and
## prevents Orbit camera drag from fighting with component placement, selection, or dragging.

signal mode_changed(mode: Mode, active_component_id: String)
signal selection_changed(selected: ComponentInstance)
signal selected_transform_changed(selected: ComponentInstance)
signal component_placed(instance: ComponentInstance)
signal component_removed(instance_id: String)
signal hint_changed(hint_text: String)
signal pin_hovered(pin_info: Dictionary)
signal tool_changed(tool: Tool)
signal wire_selection_changed(wire: WireInstance)
signal wire_committed(wire: WireInstance)
signal grid_snap_changed(enabled: bool, step_mm: float)
## Emitted after every successful undo()/redo() so the Workshop can recompute the netlist and refresh the Inspector.
signal history_applied(label: String, was_undo: bool)
## Emitted when the user clicks an interactive component (e.g., tactile button) while Simulation is ON.
signal interactive_component_clicked(instance: ComponentInstance)
## Emitted after a potentiometer wiper changes (3D click / Shift+Scroll, Inspector slider, undo/redo).
signal wiper_position_changed(instance: ComponentInstance, wiper_position: float)
## Emitted after a perfboard was flipped to its solder side or put back (its pads have moved).
signal board_flip_changed(instance: ComponentInstance, flipped: bool)
## Emitted on every step of a flip, after the wires followed the pads.
signal board_pose_changed(instance: ComponentInstance)
## Emitted after solder on a perfboard changed (tool, Inspector, undo/redo).
signal solder_changed(instance: ComponentInstance)
## Short non-blocking message for the user, shown as a HUD toast.
signal notice_requested(message: String, is_error: bool)
## Emitted when the multimeter is switched on or off.
signal multimeter_toggled(active: bool)

enum Mode {
	IDLE,
	PLACING,
	MOVING,
}

enum Tool {
	SELECT,
	WIRE,
	SOLDER,
}

const DRAG_THRESHOLD_PX: float = 6.0
const RAY_LENGTH_MM: float = 12000.0
const PREVIEW_CURSOR_LIFT_MM: float = 1.0
const DEFAULT_GRID_SNAP_STEP_MM: float = 2.54
const GRID_SNAP_STEPS_MM: Array[float] = [2.54, 1.0, 5.0]
const DUPLICATE_OFFSET_MM := Vector2(20.0, 20.0)
const WIPER_CLICK_STEP: float = 0.10
const WIPER_SCROLL_STEP: float = 0.05
const SOLDER_FLIP_TIP: String = "Tip: Flip board [F] to view & bridge solder side"

var _registry: ComponentRegistry
var _camera_rig: CameraRig
var _components_root: Node3D
var _input_enabled: bool = true
var _simulation_mode: bool = false

var _mode: Mode = Mode.IDLE
var _selected: ComponentInstance = null
var _ghost: ComponentInstance = null
var _placing_component_id: String = ""
var _placing_from_drag: bool = false
var _ghost_valid: bool = false
var _instance_counter: int = 0

## Move state
var _moving_via_drag: bool = false
var _move_origin_pos_mm: Vector3 = Vector3.ZERO
var _move_origin_rot_deg: float = 0.0

## Grid snap state (mm)
var _grid_snap_enabled: bool = true
var _grid_snap_step_mm: float = DEFAULT_GRID_SNAP_STEP_MM

## Idle LMB press tracking (distinguishes click/drag on component vs empty-space orbit drag)
var _pending_drag_component: ComponentInstance = null
var _pending_drag_start_px: Vector2 = Vector2.ZERO
var _empty_press_active: bool = false
var _empty_press_start_px: Vector2 = Vector2.ZERO

## Pin hover state (Layer 3)
var _hovered_pin_component: ComponentInstance = null
var _hovered_pin_id: String = ""
var _hovered_pin_type: String = ""

## Tool mode & wiring state
var _tool: Tool = Tool.SELECT
var _wire_manager: WireManager = null
var _selected_wire: WireInstance = null
var _multimeter: Multimeter = null
var _sounds: SoundEffects = null

## Solder tool: the pad where the current stroke (LMB held) started, and the bridge under the cursor
var _solder_board: ComponentInstance = null
var _solder_start_pad: String = ""
var _hovered_bridge: PackedStringArray = []
var _solder_preview_board: ComponentInstance = null

## Undo / Redo history (snapshots are mm / degrees; commands reference objects by ID only).
var _history: CommandHistory = CommandHistory.new()


func setup(
	registry: ComponentRegistry,
	camera_rig: CameraRig,
	components_root: Node3D
) -> void:
	_registry = registry
	_camera_rig = camera_rig
	_components_root = components_root


## Connects the WireManager used by the Wire tool and wire selection.
func setup_wiring(manager: WireManager) -> void:
	_wire_manager = manager
	if manager != null and not manager.wire_removed.is_connected(_on_wire_removed):
		manager.wire_removed.connect(_on_wire_removed)


func setup_multimeter(meter: Multimeter) -> void:
	_multimeter = meter


## Sounds for hands-on actions. Optional.
func setup_sounds(sounds: SoundEffects) -> void:
	_sounds = sounds


func _play_sound(sound: SoundEffects.Sound) -> void:
	if _sounds != null:
		_sounds.play(sound)


func is_multimeter_active() -> bool:
	return _multimeter != null and _multimeter.is_active()


## Switches the multimeter on or off. Allowed while simulating because it never edits the workbench.
func set_multimeter_active(active: bool) -> void:
	if _multimeter == null or _multimeter.is_active() == active:
		return
	if active:
		_cancel_all_active_operations()
		exit_solder_tool()
		_pending_drag_component = null
		_empty_press_active = false
	_multimeter.set_active(active)
	multimeter_toggled.emit(active)
	_emit_context_hint()


func toggle_multimeter() -> void:
	_play_sound(SoundEffects.Sound.CLICK)
	set_multimeter_active(not is_multimeter_active())


## Right-click / Esc: removes placed probes first, then leaves multimeter mode.
## Returns false when the multimeter was already off.
func cancel_multimeter_step() -> bool:
	if not is_multimeter_active():
		return false
	if not _multimeter.clear_probes():
		set_multimeter_active(false)
	return true


func get_wire_manager() -> WireManager:
	return _wire_manager


func get_history() -> CommandHistory:
	return _history


## Ends the current coalescing run so the next transform / color edit starts a new Undo entry.
func seal_history() -> void:
	_history.seal()


## Undoes the last action. Cancels any active placement / move / wire preview first.
func undo() -> bool:
	if _simulation_mode or not _history.can_undo():
		return false
	_cancel_all_active_operations()
	var label: String = _history.get_undo_label()
	if not _history.undo():
		return false
	_after_history_applied(label, true)
	return true


## Re-applies the last undone action. Cancels any active placement / move / wire preview first.
func redo() -> bool:
	if _simulation_mode or not _history.can_redo():
		return false
	_cancel_all_active_operations()
	var label: String = _history.get_redo_label()
	if not _history.redo():
		return false
	_after_history_applied(label, false)
	return true


func is_simulation_mode() -> bool:
	return _simulation_mode


func set_simulation_mode(enabled: bool) -> void:
	if _simulation_mode == enabled:
		return
	if enabled:
		# Live circuits cannot be soldered. This must happen before set_tool() is locked.
		exit_solder_tool()
	_simulation_mode = enabled
	if enabled:
		_cancel_all_active_operations()
		_pending_drag_component = null
		_empty_press_active = false
	_emit_context_hint()


func _cancel_all_active_operations() -> void:
	while cancel_active_operation():
		pass


func _after_history_applied(label: String, was_undo: bool) -> void:
	clear_pin_hover()
	history_applied.emit(label, was_undo)
	_emit_context_hint()


func get_tool() -> Tool:
	return _tool


func set_tool(tool: Tool) -> void:
	if _simulation_mode:
		return
	if tool != _tool or is_multimeter_active():
		_play_sound(SoundEffects.Sound.CLICK)
	set_multimeter_active(false)
	if tool == _tool:
		return
	cancel_wire()
	cancel_solder_bridge()
	if _mode != Mode.IDLE:
		cancel_active_operation()
	_tool = tool
	if _tool == Tool.WIRE:
		deselect_component()
		deselect_wire()
	elif _tool == Tool.SOLDER:
		# A selected perfboard stays selected so it can be flipped and inspected while soldering
		deselect_wire()
		var sel: ComponentInstance = get_selected_component()
		if sel != null and not sel.is_perfboard():
			deselect_component()
	clear_pin_hover()
	tool_changed.emit(_tool)
	_emit_context_hint()


func toggle_tool() -> void:
	set_tool(Tool.SELECT if _tool == Tool.WIRE else Tool.WIRE)


## Leaves the Solder tool for the Select tool. Returns false when another tool is active.
func exit_solder_tool() -> bool:
	if _tool != Tool.SOLDER:
		return false
	set_tool(Tool.SELECT)
	return true


func is_solder_bridge_in_progress() -> bool:
	return not _solder_start_pad.is_empty() and is_instance_valid(_solder_board)


## Starts a solder stroke on a pad. Nothing changes on the board until finish_solder_stroke().
func begin_solder_stroke(board: ComponentInstance, pad_id: String) -> bool:
	if _simulation_mode or _tool != Tool.SOLDER or _mode != Mode.IDLE:
		return false
	if board == null or not board.is_perfboard() or not board.has_pin(pad_id):
		return false
	_solder_board = board
	_solder_start_pad = pad_id
	_refresh_solder_preview()
	_emit_context_hint()
	return true


## Ends the stroke: on its own start pad it solders that pad, on a pad in the same row or column it
## solders and joins the whole line. Anywhere else nothing changes. Returns true when the solder changed.
func finish_solder_stroke(board: ComponentInstance, pad_id: String) -> bool:
	if not is_solder_bridge_in_progress():
		return false
	var start_board: ComponentInstance = _solder_board
	var start_pad: String = _solder_start_pad
	cancel_solder_bridge()
	if board == null or pad_id.is_empty():
		return false
	if board == start_board and pad_id == start_pad:
		return solder_pad(board, pad_id)
	if board != start_board or board.get_solder().get_line(start_pad, pad_id).is_empty():
		notice_requested.emit(
			"Cannot join %s and %s: drag straight along one row or column of the same board"
			% [start_pad, pad_id],
			true
		)
		return false
	return add_solder_bus(board, start_pad, pad_id)


func cancel_solder_bridge() -> bool:
	if _solder_start_pad.is_empty():
		return false
	_solder_board = null
	_solder_start_pad = ""
	_refresh_solder_preview()
	_emit_context_hint()
	return true


func solder_pad(board: ComponentInstance, pad_id: String) -> bool:
	return _edit_solder(board, "Solder Pad",
		func(solder: SolderData) -> bool: return solder.solder_pad(pad_id),
		PackedStringArray([pad_id]))


## Removes a pad's solder and every bridge attached to it as one action.
func desolder_pad(board: ComponentInstance, pad_id: String) -> bool:
	return _edit_solder(board, "Desolder Pad",
		func(solder: SolderData) -> bool: return solder.desolder_pad(pad_id))


## Joins two orthogonally neighboring pads, soldering both when needed.
func add_solder_bridge(board: ComponentInstance, pad_a: String, pad_b: String) -> bool:
	return _edit_solder(board, "Add Solder Bridge",
		func(solder: SolderData) -> bool: return solder.add_bridge(pad_a, pad_b),
		PackedStringArray([pad_a, pad_b]))


## Solders and joins every pad on a straight row or column line as one action.
func add_solder_bus(board: ComponentInstance, pad_a: String, pad_b: String) -> bool:
	if board != null and board.is_perfboard() and board.get_solder().can_bridge(pad_a, pad_b):
		return add_solder_bridge(board, pad_a, pad_b)
	return _edit_solder(board, "Solder Bus",
		func(solder: SolderData) -> bool: return solder.add_line(pad_a, pad_b),
		board.get_solder().get_line(pad_a, pad_b) if board != null and board.is_perfboard()
		else PackedStringArray())


## Removes all solder connected to a pad through bridges as one action.
func desolder_bus(board: ComponentInstance, pad_id: String) -> bool:
	return _edit_solder(board, "Desolder Bus",
		func(solder: SolderData) -> bool: return solder.desolder_bus(pad_id))


func remove_solder_bridge(board: ComponentInstance, pad_a: String, pad_b: String) -> bool:
	return _edit_solder(board, "Remove Solder Bridge",
		func(solder: SolderData) -> bool: return solder.remove_bridge(pad_a, pad_b))


func clear_solder(board: ComponentInstance) -> bool:
	return _edit_solder(board, "Clear Solder",
		func(solder: SolderData) -> bool: return solder.clear())


## Runs one solder edit and records it. `edit` returns false when it changed nothing.
## `melted_pads` are the pads the iron touched to add solder: they smoke and sizzle.
func _edit_solder(
	board: ComponentInstance,
	label: String,
	edit: Callable,
	melted_pads: PackedStringArray = PackedStringArray()
) -> bool:
	if _simulation_mode or board == null or not is_instance_valid(board) or not board.is_perfboard():
		return false
	var before: Dictionary = board.get_solder_snapshot()
	if not bool(edit.call(board.get_solder())):
		return false
	board.refresh_solder()
	if not melted_pads.is_empty():
		board.show_solder_smoke(melted_pads)
		_play_sound(SoundEffects.Sound.SIZZLE)
	_history.push(CommandHistory.make_command(
		label,
		_apply_solder.bind(board.instance_id, before),
		_apply_solder.bind(board.instance_id, board.get_solder_snapshot())
	))
	solder_changed.emit(board)
	_emit_context_hint()
	return true


func _apply_solder(instance_id: String, snapshot: Dictionary) -> void:
	var board: ComponentInstance = find_placed_component(instance_id)
	if board == null:
		return
	board.apply_solder_snapshot(snapshot)
	select_component(board)
	solder_changed.emit(board)


func is_wire_in_progress() -> bool:
	return _wire_manager != null and _wire_manager.is_previewing()


## Starts a live preview wire from Pin A.
func begin_wire(comp: ComponentInstance, pin_id: String) -> bool:
	if _simulation_mode or _wire_manager == null or _mode != Mode.IDLE:
		return false
	if not _wire_manager.begin_preview(comp, pin_id):
		return false
	_emit_context_hint()
	return true


func cancel_wire() -> bool:
	if not is_wire_in_progress():
		return false
	_wire_manager.cancel_preview()
	_emit_context_hint()
	return true


## Commits the in-progress wire to Pin B. Keeps the preview alive and reports why on failure.
func commit_wire(comp: ComponentInstance, pin_id: String) -> WireInstance:
	if _simulation_mode or not is_wire_in_progress():
		return null
	var wire: WireInstance = _wire_manager.commit_preview(comp, pin_id)
	if wire == null:
		hint_changed.emit("Cannot connect: %s" % _wire_manager.get_last_error())
		return null
	_play_sound(SoundEffects.Sound.PLUG)
	wire_committed.emit(wire)
	_record_wire_added(wire)
	_emit_context_hint()
	return wire


func get_selected_wire() -> WireInstance:
	if _selected_wire != null and not is_instance_valid(_selected_wire):
		_selected_wire = null
	return _selected_wire


func select_wire(wire: WireInstance) -> void:
	if wire == get_selected_wire():
		return
	if wire != null:
		deselect_component()
	if _selected_wire != null and is_instance_valid(_selected_wire):
		_selected_wire.set_selected(false)
	_selected_wire = wire
	if _selected_wire != null:
		_selected_wire.set_selected(true)
	wire_selection_changed.emit(_selected_wire)
	_emit_context_hint()


func deselect_wire() -> void:
	select_wire(null)


func delete_selected_wire() -> bool:
	return delete_wire(get_selected_wire())


## Removes a wire as an undoable "Delete Wire" action.
func delete_wire(wire: WireInstance) -> bool:
	if _simulation_mode or wire == null or _wire_manager == null or not is_instance_valid(wire) or wire.wire_data == null:
		return false
	var snap: Dictionary = _snapshot_wire(wire)
	if not _wire_manager.remove_wire(wire):
		return false
	_history.push(CommandHistory.make_command(
		"Delete Wire",
		_restore_wire.bind(snap),
		_remove_wire_by_id.bind(String(snap["wire_id"]))
	))
	return true


## Recolors a wire as an undoable "Recolor Wire" action (rapid picker changes coalesce into one entry).
func set_wire_color(wire: WireInstance, color: Color) -> bool:
	if _simulation_mode or wire == null or _wire_manager == null or not is_instance_valid(wire) or wire.wire_data == null:
		return false
	var before: Color = wire.wire_data.color
	_wire_manager.set_wire_color(wire, color)
	var wid: String = wire.wire_data.wire_id
	_history.push(CommandHistory.make_command(
		"Recolor Wire",
		_apply_wire_color.bind(wid, before),
		_apply_wire_color.bind(wid, color),
		"wire_color:%s" % wid,
		before,
		color
	))
	return true


func _snapshot_wire(wire: WireInstance) -> Dictionary:
	var d: WireData = wire.wire_data
	return {
		"wire_id": d.wire_id,
		"from_instance_id": d.component_a_id,
		"from_pin_id": d.pin_a_id,
		"to_instance_id": d.component_b_id,
		"to_pin_id": d.pin_b_id,
		"color": d.color,
	}


func _restore_wire(snap: Dictionary) -> WireInstance:
	if _wire_manager == null:
		return null
	var comp_a: ComponentInstance = find_placed_component(String(snap["from_instance_id"]))
	var comp_b: ComponentInstance = find_placed_component(String(snap["to_instance_id"]))
	if comp_a == null or comp_b == null:
		return null
	return _wire_manager.add_wire(
		comp_a, String(snap["from_pin_id"]), comp_b, String(snap["to_pin_id"]),
		snap["color"] as Color, String(snap["wire_id"])
	)


func _remove_wire_by_id(wire_id: String) -> void:
	if _wire_manager == null:
		return
	var wire: WireInstance = _wire_manager.find_wire(wire_id)
	if wire != null:
		_wire_manager.remove_wire(wire)


func _apply_wire_color(wire_id: String, color: Color) -> void:
	if _wire_manager == null:
		return
	var wire: WireInstance = _wire_manager.find_wire(wire_id)
	if wire != null:
		_wire_manager.set_wire_color(wire, color)


func _record_wire_added(wire: WireInstance) -> void:
	var snap: Dictionary = _snapshot_wire(wire)
	_history.push(CommandHistory.make_command(
		"Add Wire",
		_remove_wire_by_id.bind(String(snap["wire_id"])),
		_restore_wire.bind(snap)
	))


func _on_wire_removed(wire_id: String) -> void:
	if _selected_wire == null:
		return
	if not is_instance_valid(_selected_wire) or _selected_wire.wire_data.wire_id == wire_id:
		_selected_wire = null
		wire_selection_changed.emit(null)
		_emit_context_hint()


func set_input_enabled(enabled: bool) -> void:
	_input_enabled = enabled
	if not enabled:
		cancel_wire()
		cancel_solder_bridge()
		_pending_drag_component = null
		_empty_press_active = false
		clear_pin_hover()


func is_input_enabled() -> bool:
	return _input_enabled


func is_grid_snap_enabled() -> bool:
	return _grid_snap_enabled


func set_grid_snap_enabled(enabled: bool) -> void:
	if _grid_snap_enabled == enabled:
		return
	_grid_snap_enabled = enabled
	grid_snap_changed.emit(_grid_snap_enabled, _grid_snap_step_mm)
	_emit_context_hint()


func toggle_grid_snap() -> bool:
	set_grid_snap_enabled(not _grid_snap_enabled)
	return _grid_snap_enabled


func get_grid_snap_step_mm() -> float:
	return _grid_snap_step_mm


func set_grid_snap_step_mm(step_mm: float) -> void:
	if step_mm <= 0.0:
		return
	if is_equal_approx(_grid_snap_step_mm, step_mm):
		return
	_grid_snap_step_mm = step_mm
	grid_snap_changed.emit(_grid_snap_enabled, _grid_snap_step_mm)
	_emit_context_hint()


## Snaps a scalar mm coordinate to the active grid step when grid snap is enabled.
func snap_scalar_mm(value_mm: float) -> float:
	if not _grid_snap_enabled or _grid_snap_step_mm <= 0.0:
		return value_mm
	var snapped_val: float = snappedf(value_mm, _grid_snap_step_mm)
	return 0.0 if is_zero_approx(snapped_val) else snapped_val


## Snaps an (x_mm, z_mm) pair to the active grid step when grid snap is enabled.
func snap_xz_mm(x_mm: float, z_mm: float) -> Vector2:
	return Vector2(snap_scalar_mm(x_mm), snap_scalar_mm(z_mm))


func get_mode() -> Mode:
	return _mode


func get_selected_component() -> ComponentInstance:
	if _selected != null and not is_instance_valid(_selected):
		_selected = null
	return _selected


func get_ghost_component() -> ComponentInstance:
	if _ghost != null and not is_instance_valid(_ghost):
		_ghost = null
	return _ghost


func get_placed_components() -> Array[ComponentInstance]:
	var result: Array[ComponentInstance] = []
	if _components_root == null:
		return result
	for child: Node in _components_root.get_children():
		if child is ComponentInstance and not (child as ComponentInstance).is_ghost:
			if not child.is_queued_for_deletion():
				result.append(child as ComponentInstance)
	return result


static func format_pin_readout(component_name: String, pin_id: String, pin_type: String) -> String:
	return "%s · %s [%s]" % [component_name, pin_id, pin_type]


func get_hovered_pin() -> Dictionary:
	if _hovered_pin_component == null or not is_instance_valid(_hovered_pin_component):
		return {}
	if _hovered_pin_id.is_empty():
		return {}
	var comp_name: String = (
		_hovered_pin_component.component_data.name
		if _hovered_pin_component.component_data != null
		else _hovered_pin_component.name
	)
	return {
		"component_instance": _hovered_pin_component,
		"component_name": comp_name,
		"pin_id": _hovered_pin_id,
		"pin_type": _hovered_pin_type,
		"readout": format_pin_readout(comp_name, _hovered_pin_id, _hovered_pin_type),
	}


func clear_pin_hover() -> void:
	var had_hover: bool = not _hovered_pin_id.is_empty() or _hovered_pin_component != null
	if _hovered_pin_component != null and is_instance_valid(_hovered_pin_component):
		_hovered_pin_component.clear_hovered_pin()
	_hovered_pin_component = null
	_hovered_pin_id = ""
	_hovered_pin_type = ""
	var had_bridge: bool = not _hovered_bridge.is_empty()
	_hovered_bridge = []
	_refresh_solder_preview()
	if had_hover:
		pin_hovered.emit({})
	if _tool == Tool.SOLDER and (had_hover or had_bridge):
		_emit_context_hint()


## Enters Placement Mode for component_id, creating a semi-transparent ghost preview.
func start_placement(component_id: String, from_drag: bool = false) -> bool:
	if _simulation_mode or _registry == null or _components_root == null:
		return false
	var data: ComponentData = _registry.get_component(component_id)
	if data == null:
		return false

	set_multimeter_active(false)
	# Cancel any previous active operation cleanly
	cancel_wire()
	cancel_solder_bridge()
	if _mode == Mode.MOVING:
		cancel_move()
	if _mode == Mode.PLACING:
		_clear_ghost()

	clear_pin_hover()
	deselect_component()

	_ghost = ComponentFactory.create_instance(data, true)
	if _ghost == null:
		return false

	_placing_component_id = component_id
	_placing_from_drag = from_drag
	_mode = Mode.PLACING
	_components_root.add_child(_ghost)

	# Initialize ghost at current cursor projection or ESD mat center
	var placed_initial: bool = false
	var vp: Viewport = get_viewport()
	if vp != null:
		var hit: Dictionary = raycast_workbench_from_screen(vp.get_mouse_position())
		if bool(hit.get("hit", false)):
			_update_ghost_to_mm(hit.get("pos_mm", Vector3.ZERO) as Vector3, true)
			placed_initial = true
	if not placed_initial:
		var default_pos: Vector3 = WorkbenchBuilder.clamp_to_workbench_mm(
			0.0,
			WorkbenchBuilder.ESD_MAT_Z_OFFSET_MM,
			_ghost.get_footprint_mm()
		)
		_update_ghost_to_mm(default_pos, true)

	mode_changed.emit(_mode, _placing_component_id)
	_emit_context_hint()
	return true


func cancel_placement() -> void:
	if _mode != Mode.PLACING:
		return
	_clear_ghost()
	_placing_component_id = ""
	_placing_from_drag = false
	_ghost_valid = false
	_mode = Mode.IDLE
	mode_changed.emit(_mode, "")
	_emit_context_hint()


## Places the active ghost component at its current position and rotation.
func confirm_placement() -> ComponentInstance:
	if _simulation_mode or _mode != Mode.PLACING or _ghost == null or not _ghost_valid:
		return null

	var data: ComponentData = _ghost.component_data
	var pos_mm: Vector3 = _ghost.get_position_mm()
	var rot_step: int = _ghost.rotation_step_90

	var placed: ComponentInstance = place_component_at_mm(data.id, pos_mm.x, pos_mm.z, rot_step)
	cancel_placement()
	if placed != null:
		_record_component_added("Place Component", placed)
		select_component(placed)
		_show_placed(placed)
	return placed


## Feedback for a part the user put on the bench. Loading, undo and redo do not come through here.
func _show_placed(comp: ComponentInstance) -> void:
	comp.play_place_animation()
	_play_sound(SoundEffects.Sound.PLUG)


## Directly instantiates and places a component on the workbench/ESD mat at (x_mm, z_mm).
## Automatically clamps to workbench bounds and snaps Y to 753 mm (ESD mat) or 750 mm (tabletop).
func place_component_at_mm(
	component_id: String,
	x_mm: float,
	z_mm: float,
	rotation_steps_90: int = 0
) -> ComponentInstance:
	if _registry == null or _components_root == null:
		return null
	var data: ComponentData = _registry.get_component(component_id)
	if data == null:
		return null

	_instance_counter += 1
	var inst_name: String = "%s_%d" % [data.id, _instance_counter]
	while find_placed_component(inst_name) != null:
		_instance_counter += 1
		inst_name = "%s_%d" % [data.id, _instance_counter]

	return place_component_with_id_mm(component_id, inst_name, x_mm, z_mm, rotation_steps_90)


## Instantiates and places a component with an explicit unique instance_id (used by ProjectSerializer load).
func place_component_with_id_mm(
	component_id: String,
	explicit_instance_id: String,
	x_mm: float,
	z_mm: float,
	rotation_steps_90: int = 0
) -> ComponentInstance:
	if _registry == null or _components_root == null:
		return null
	var data: ComponentData = _registry.get_component(component_id)
	if data == null:
		return null
	var clean_id: String = explicit_instance_id.strip_edges()
	if clean_id.is_empty() or find_placed_component(clean_id) != null:
		return null

	_bump_counter_from_instance_id(clean_id)

	var instance: ComponentInstance = ComponentFactory.create_instance(data, false, clean_id)
	if instance == null:
		return null

	instance.set_rotation_step_90(rotation_steps_90)
	var snapped_mm: Vector3 = WorkbenchBuilder.clamp_to_workbench_mm(
		x_mm, z_mm, instance.get_footprint_mm()
	)
	instance.set_position_mm(snapped_mm)
	_components_root.add_child(instance)
	instance.board_pose_changed.connect(_on_board_pose_changed.bind(instance))
	component_placed.emit(instance)
	return instance


func find_placed_component(target_instance_id: String) -> ComponentInstance:
	if target_instance_id.is_empty():
		return null
	for comp: ComponentInstance in get_placed_components():
		if comp.instance_id == target_instance_id:
			return comp
	return null


## Clears all active operations, wires, and placed components from the workbench.
func clear_workbench() -> void:
	cancel_wire()
	cancel_solder_bridge()
	if _mode == Mode.PLACING:
		cancel_placement()
	elif _mode == Mode.MOVING:
		cancel_move()

	clear_pin_hover()
	deselect_wire()
	deselect_component()
	_pending_drag_component = null
	_empty_press_active = false

	if _wire_manager != null:
		_wire_manager.clear_all_wires()

	if _components_root != null:
		var existing: Array[ComponentInstance] = get_placed_components()
		for comp: ComponentInstance in existing:
			if is_instance_valid(comp):
				_components_root.remove_child(comp)
				comp.queue_free()

	_instance_counter = 0
	_history.clear()
	_emit_context_hint()


func _bump_counter_from_instance_id(inst_id: String) -> void:
	var sep_idx: int = inst_id.rfind("_")
	if sep_idx >= 0 and sep_idx + 1 < inst_id.length():
		var suffix: String = inst_id.substr(sep_idx + 1)
		if suffix.is_valid_int():
			_instance_counter = maxi(_instance_counter, suffix.to_int())


func select_component(instance: ComponentInstance) -> void:
	if instance != null and instance.is_ghost:
		return
	if instance != null:
		deselect_wire()
	if _selected == instance:
		return
	if _selected != null and is_instance_valid(_selected):
		_selected.set_selected(false)
	_selected = instance
	if _selected != null and is_instance_valid(_selected):
		_selected.set_selected(true)
	selection_changed.emit(_selected)
	_emit_context_hint()


func deselect_component() -> void:
	select_component(null)


func start_move_selected(via_drag: bool = false) -> bool:
	if _simulation_mode:
		return false
	var sel: ComponentInstance = get_selected_component()
	if sel == null or sel.is_board_flipped():
		return false
	set_multimeter_active(false)
	cancel_wire()
	cancel_solder_bridge()
	if _mode == Mode.PLACING:
		cancel_placement()

	clear_pin_hover()
	_mode = Mode.MOVING
	_moving_via_drag = via_drag
	_move_origin_pos_mm = sel.get_position_mm()
	_move_origin_rot_deg = sel.get_rotation_deg()
	mode_changed.emit(_mode, sel.component_data.id if sel.component_data != null else "")
	_emit_context_hint()
	return true


## Updates the selected component's position during an active move operation (snapped when Snap ON,
## clamped to workbench bounds, preserving 753 mm ESD mat / 750 mm tabletop height) and immediately
## rebuilds all attached wires so they track the live move preview.
func move_selected_to_mm(raw_mm: Vector3) -> bool:
	if _simulation_mode or _mode != Mode.MOVING:
		return false
	var sel: ComponentInstance = get_selected_component()
	if sel == null:
		return false
	var target_xz: Vector2 = snap_xz_mm(raw_mm.x, raw_mm.z)
	var clamped_mm: Vector3 = WorkbenchBuilder.clamp_to_workbench_mm(
		target_xz.x, target_xz.y, sel.get_footprint_mm()
	)
	sel.set_position_mm(clamped_mm)
	_refresh_wires_for(sel)
	selected_transform_changed.emit(sel)
	return true


func confirm_move() -> void:
	if _mode != Mode.MOVING:
		return
	_moving_via_drag = false
	_mode = Mode.IDLE
	mode_changed.emit(_mode, "")
	var sel: ComponentInstance = get_selected_component()
	if sel != null:
		_refresh_wires_for(sel)
		selected_transform_changed.emit(sel)
		# One history entry per confirmed move (start pose -> final pose); live drag never records.
		_record_pose_change(
			"Move Component", sel.instance_id,
			_move_origin_pos_mm, _move_origin_rot_deg,
			sel.get_position_mm(), sel.get_rotation_deg()
		)
	_emit_context_hint()


func cancel_move() -> void:
	if _mode != Mode.MOVING:
		return
	var sel: ComponentInstance = get_selected_component()
	if sel != null:
		sel.set_rotation_deg(_move_origin_rot_deg)
		sel.set_position_mm(_move_origin_pos_mm)
		_refresh_wires_for(sel)
		selected_transform_changed.emit(sel)
	_moving_via_drag = false
	_mode = Mode.IDLE
	mode_changed.emit(_mode, "")
	_emit_context_hint()


## Sets the selected component's exact X/Z (mm) and Y rotation (deg) from the Inspector,
## clamping to workbench bounds (preserving 753 mm / 750 mm surface height) and rebuilding wires.
## Recorded as one coalesced "Edit Transform" Undo entry per rapid edit run (see seal_history()).
func set_selected_transform_mm(x_mm: float, z_mm: float, rot_y_deg: float) -> bool:
	if _simulation_mode:
		return false
	var sel: ComponentInstance = get_selected_component()
	if sel == null or sel.is_board_flipped():
		return false
	var before_pos: Vector3 = sel.get_position_mm()
	var before_rot: float = sel.get_rotation_deg()
	sel.set_rotation_deg(rot_y_deg)
	var clamped_mm: Vector3 = WorkbenchBuilder.clamp_to_workbench_mm(
		x_mm, z_mm, sel.get_footprint_mm()
	)
	sel.set_position_mm(clamped_mm)
	_refresh_wires_for(sel)
	if _mode == Mode.IDLE:
		_record_pose_change(
			"Edit Transform", sel.instance_id,
			before_pos, before_rot, sel.get_position_mm(), sel.get_rotation_deg(),
			"transform:%s" % sel.instance_id
		)
	selected_transform_changed.emit(sel)
	_emit_context_hint()
	return true


func set_selected_position_xz_mm(x_mm: float, z_mm: float) -> bool:
	var sel: ComponentInstance = get_selected_component()
	if sel == null:
		return false
	return set_selected_transform_mm(x_mm, z_mm, sel.get_rotation_deg())


func set_selected_rotation_y_deg(rot_y_deg: float) -> bool:
	var sel: ComponentInstance = get_selected_component()
	if sel == null:
		return false
	var pos_mm: Vector3 = sel.get_position_mm()
	return set_selected_transform_mm(pos_mm.x, pos_mm.z, rot_y_deg)


## Clones the selected component with a fresh instance_id, offsets it slightly along X/Z
## (snapped to the active grid step if Snap is ON) inside workbench bounds, and selects the copy.
func duplicate_selected() -> ComponentInstance:
	if _simulation_mode:
		return null
	var sel: ComponentInstance = get_selected_component()
	if sel == null or sel.component_data == null:
		return null
	if _mode == Mode.PLACING:
		cancel_placement()
	elif _mode == Mode.MOVING:
		confirm_move()

	var orig_pos: Vector3 = sel.get_position_mm()
	var orig_rot_deg: float = sel.get_rotation_deg()
	var fp: Vector2 = sel.get_footprint_mm()
	var half_x: float = maxf(
		WorkbenchBuilder.BENCH_WIDTH_MM * 0.5 - fp.x * 0.5 - WorkbenchBuilder.SURFACE_EDGE_MARGIN_MM,
		0.0
	)
	var half_z: float = maxf(
		WorkbenchBuilder.BENCH_DEPTH_MM * 0.5 - fp.y * 0.5 - WorkbenchBuilder.SURFACE_EDGE_MARGIN_MM,
		0.0
	)
	var dir_x: float = 1.0 if (orig_pos.x + DUPLICATE_OFFSET_MM.x) <= half_x else -1.0
	var dir_z: float = 1.0 if (orig_pos.z + DUPLICATE_OFFSET_MM.y) <= half_z else -1.0
	var target_xz: Vector2 = snap_xz_mm(
		orig_pos.x + dir_x * DUPLICATE_OFFSET_MM.x,
		orig_pos.z + dir_z * DUPLICATE_OFFSET_MM.y
	)
	var clamped_mm: Vector3 = WorkbenchBuilder.clamp_to_workbench_mm(
		target_xz.x, target_xz.y, fp
	)

	var copy: ComponentInstance = place_component_at_mm(
		sel.component_data.id, clamped_mm.x, clamped_mm.z, sel.rotation_step_90
	)
	if copy == null:
		return null

	copy.set_rotation_deg(orig_rot_deg)
	var final_mm: Vector3 = WorkbenchBuilder.clamp_to_workbench_mm(
		clamped_mm.x, clamped_mm.z, copy.get_footprint_mm()
	)
	copy.set_position_mm(final_mm)
	copy.set_wiper_position(sel.get_wiper_position())
	copy.set_temperature_c(sel.get_temperature_c())
	copy.set_distance_cm(sel.get_distance_cm())
	copy.apply_solder_snapshot(sel.get_solder_snapshot())
	copy.set_firmware_code(sel.get_firmware_code())
	_record_component_added("Duplicate Component", copy)
	select_component(copy)
	_show_placed(copy)
	return copy


## Rotates the active ghost (in PLACING mode) or selected component (in IDLE / MOVING mode) by 90 deg around Y.
func rotate_active_90(steps: int = 1) -> bool:
	if _simulation_mode:
		return false
	if _mode == Mode.PLACING and _ghost != null:
		_ghost.rotate_90(steps)
		var pos_mm: Vector3 = _ghost.get_position_mm()
		var clamped: Vector3 = WorkbenchBuilder.clamp_to_workbench_mm(
			pos_mm.x, pos_mm.z, _ghost.get_footprint_mm()
		)
		_ghost.set_position_mm(clamped)
		return true

	var sel: ComponentInstance = get_selected_component()
	if sel != null and not sel.is_board_flipped():
		var before_pos: Vector3 = sel.get_position_mm()
		var before_rot: float = sel.get_rotation_deg()
		sel.rotate_90(steps)
		var pos_mm: Vector3 = sel.get_position_mm()
		var clamped: Vector3 = WorkbenchBuilder.clamp_to_workbench_mm(
			pos_mm.x, pos_mm.z, sel.get_footprint_mm()
		)
		sel.set_position_mm(clamped)
		_refresh_wires_for(sel)
		if _mode == Mode.IDLE:
			_record_pose_change(
				"Rotate Component", sel.instance_id,
				before_pos, before_rot, sel.get_position_mm(), sel.get_rotation_deg()
			)
		selected_transform_changed.emit(sel)
		_emit_context_hint()
		return true

	return false


## Turns a perfboard solder side up, or puts it back. Its wires follow the turning board. This is a view
## change, not an edit: it is allowed while simulating or measuring and adds no Undo entry.
## With `instant` the board does not animate.
func set_board_flipped(comp: ComponentInstance, flipped: bool, instant: bool = false) -> bool:
	if comp == null or not is_instance_valid(comp) or _mode != Mode.IDLE:
		return false
	if not comp.set_board_flipped(flipped, instant):
		return false
	_pending_drag_component = null
	clear_pin_hover()
	board_flip_changed.emit(comp, flipped)
	_emit_context_hint()
	return true


func _on_board_pose_changed(comp: ComponentInstance) -> void:
	_refresh_wires_for(comp)
	board_pose_changed.emit(comp)


## Flip Board [F]: toggles the selected perfboard, or the one under the cursor while soldering.
## Returns false when there is no such perfboard.
func toggle_selected_board_flip() -> bool:
	var sel: ComponentInstance = get_selected_component()
	if sel == null and _tool == Tool.SOLDER and is_instance_valid(_hovered_pin_component):
		sel = _hovered_pin_component
	return sel != null and set_board_flipped(sel, not sel.is_board_flipped())


## Deletes the currently selected component from the workbench, cleanly removing all attached wires
## and resetting selection/Inspector state.
func delete_selected() -> bool:
	if _simulation_mode:
		return false
	var sel: ComponentInstance = get_selected_component()
	if sel == null:
		return false
	if _mode == Mode.MOVING:
		_moving_via_drag = false
		_mode = Mode.IDLE
		mode_changed.emit(_mode, "")

	if _hovered_pin_component == sel:
		clear_pin_hover()

	# Snapshot the component AND all attached wires BEFORE removal so undo can rebuild them exactly.
	var comp_snap: Dictionary = _snapshot_component(sel)
	var wire_snaps: Array = []
	if _wire_manager != null:
		for wire: WireInstance in _wire_manager.get_wires_for_component(sel.instance_id):
			wire_snaps.append(_snapshot_wire(wire))

	_remove_component_internal(sel)

	_history.push(CommandHistory.make_command(
		"Delete Component",
		_restore_component.bind(comp_snap, wire_snaps),
		_remove_snapshotted_component.bind(comp_snap)
	))
	return true


## Removes a placed component node, its attached wires and any selection/hover references (no history).
func _remove_component_internal(comp: ComponentInstance) -> void:
	var removed_id: String = comp.instance_id
	if _hovered_pin_component == comp:
		clear_pin_hover()
	if _solder_board == comp:
		cancel_solder_bridge()
	if _pending_drag_component == comp:
		_pending_drag_component = null
	var was_selected: bool = _selected == comp
	if was_selected:
		_selected = null
	comp.set_selected(false)

	if _wire_manager != null:
		_wire_manager.remove_wires_for_component(removed_id)

	if comp.get_parent() != null:
		comp.get_parent().remove_child(comp)
	comp.queue_free()

	if was_selected:
		selection_changed.emit(null)
	component_removed.emit(removed_id)
	_emit_context_hint()


## Undo / redo removal. Sketch edits are not part of this history, so the snapshot first takes over the
## board's current code: bringing the board back must not revert what was typed in the meantime.
func _remove_snapshotted_component(snap: Dictionary) -> void:
	var comp: ComponentInstance = find_placed_component(String(snap["instance_id"]))
	if comp != null:
		snap["firmware_code"] = comp.get_firmware_code()
		_remove_component_internal(comp)


## Snapshot of a placed component in mm / degrees (exact instance_id, pos_mm, rot_y_deg).
func _snapshot_component(comp: ComponentInstance) -> Dictionary:
	return {
		"component_id": comp.component_data.id if comp.component_data != null else "",
		"instance_id": comp.instance_id,
		"pos_mm": comp.get_position_mm(),
		"rot_y_deg": comp.get_rotation_deg(),
		"wiper_position": comp.get_wiper_position(),
		"temperature_c": comp.get_temperature_c(),
		"distance_cm": comp.get_distance_cm(),
		"solder": comp.get_solder_snapshot(),
		"firmware_code": comp.get_firmware_code(),
	}


## Re-creates a component with its exact instance_id / pose (and optionally its attached wires).
func _restore_component(snap: Dictionary, wire_snaps: Array = []) -> ComponentInstance:
	var pos_mm: Vector3 = snap["pos_mm"] as Vector3
	var rot_deg: float = float(snap["rot_y_deg"])
	var inst: ComponentInstance = place_component_with_id_mm(
		String(snap["component_id"]), String(snap["instance_id"]),
		pos_mm.x, pos_mm.z, posmod(int(round(rot_deg / 90.0)), 4)
	)
	if inst == null:
		return null
	inst.set_rotation_deg(rot_deg)
	inst.set_position_mm(pos_mm)
	inst.set_wiper_position(float(snap["wiper_position"]))
	inst.set_temperature_c(float(snap["temperature_c"]))
	inst.set_distance_cm(float(snap["distance_cm"]))
	inst.apply_solder_snapshot(snap["solder"] as Dictionary)
	inst.set_firmware_code(String(snap["firmware_code"]))
	for raw_wire: Variant in wire_snaps:
		_restore_wire(raw_wire as Dictionary)
	select_component(inst)
	selected_transform_changed.emit(inst)
	return inst


func _record_component_added(label: String, comp: ComponentInstance) -> void:
	var snap: Dictionary = _snapshot_component(comp)
	_history.push(CommandHistory.make_command(
		label,
		_remove_snapshotted_component.bind(snap),
		_restore_component.bind(snap, [])
	))


func _apply_pose(instance_id: String, pos_mm: Vector3, rot_deg: float) -> void:
	var comp: ComponentInstance = find_placed_component(instance_id)
	if comp == null:
		return
	comp.set_rotation_deg(rot_deg)
	comp.set_position_mm(pos_mm)
	_refresh_wires_for(comp)
	select_component(comp)
	selected_transform_changed.emit(comp)


## Turns a potentiometer (0.0-1.0). Allowed while simulating, unlike most other edits.
## Rapid changes coalesce into one "Adjust Potentiometer" Undo entry.
func set_wiper_position(comp: ComponentInstance, wiper_position: float) -> bool:
	if comp == null or not is_instance_valid(comp) or not comp.is_potentiometer():
		return false
	var before: float = comp.get_wiper_position()
	comp.set_wiper_position(wiper_position)
	var after: float = comp.get_wiper_position()
	if is_equal_approx(before, after):
		return false
	_history.push(CommandHistory.make_command(
		"Adjust Potentiometer",
		_apply_wiper_position.bind(comp.instance_id, before),
		_apply_wiper_position.bind(comp.instance_id, after),
		"wiper:%s" % comp.instance_id,
		before,
		after
	))
	wiper_position_changed.emit(comp, after)
	return true


func _apply_wiper_position(instance_id: String, wiper_position: float) -> void:
	var comp: ComponentInstance = find_placed_component(instance_id)
	if comp == null:
		return
	comp.set_wiper_position(wiper_position)
	select_component(comp)
	wiper_position_changed.emit(comp, comp.get_wiper_position())


## Sets what a temperature sensor measures. Like the wiper it may change while simulating. Rapid changes
## coalesce into one "Adjust Temperature" Undo entry. ComponentInstance.temperature_changed reports it.
func set_temperature_c(comp: ComponentInstance, temperature_c: float) -> bool:
	if comp == null or not is_instance_valid(comp) or not comp.is_temperature_sensor():
		return false
	var before: float = comp.get_temperature_c()
	comp.set_temperature_c(temperature_c)
	var after: float = comp.get_temperature_c()
	if is_equal_approx(before, after):
		return false
	_history.push(CommandHistory.make_command(
		"Adjust Temperature",
		_apply_temperature.bind(comp.instance_id, before),
		_apply_temperature.bind(comp.instance_id, after),
		"temperature:%s" % comp.instance_id,
		before,
		after
	))
	return true


func _apply_temperature(instance_id: String, temperature_c: float) -> void:
	var comp: ComponentInstance = find_placed_component(instance_id)
	if comp == null:
		return
	comp.set_temperature_c(temperature_c)
	select_component(comp)


## Sets how far away the target of a distance sensor is, with the same rules as set_temperature_c() and
## "Adjust Distance" as its Undo entry. ComponentInstance.distance_changed reports it.
func set_distance_cm(comp: ComponentInstance, distance_cm: float) -> bool:
	if comp == null or not is_instance_valid(comp) or not comp.is_distance_sensor():
		return false
	var before: float = comp.get_distance_cm()
	comp.set_distance_cm(distance_cm)
	var after: float = comp.get_distance_cm()
	if is_equal_approx(before, after):
		return false
	_history.push(CommandHistory.make_command(
		"Adjust Distance",
		_apply_distance.bind(comp.instance_id, before),
		_apply_distance.bind(comp.instance_id, after),
		"distance:%s" % comp.instance_id,
		before,
		after
	))
	return true


func _apply_distance(instance_id: String, distance_cm: float) -> void:
	var comp: ComponentInstance = find_placed_component(instance_id)
	if comp == null:
		return
	comp.set_distance_cm(distance_cm)
	select_component(comp)


func _record_pose_change(
	label: String,
	instance_id: String,
	before_pos_mm: Vector3,
	before_rot_deg: float,
	after_pos_mm: Vector3,
	after_rot_deg: float,
	merge_key: String = ""
) -> void:
	_history.push(CommandHistory.make_command(
		label,
		_apply_pose.bind(instance_id, before_pos_mm, before_rot_deg),
		_apply_pose.bind(instance_id, after_pos_mm, after_rot_deg),
		merge_key,
		[before_pos_mm, before_rot_deg],
		[after_pos_mm, after_rot_deg]
	))


func _refresh_wires_for(comp: ComponentInstance) -> void:
	if _wire_manager != null and comp != null and is_instance_valid(comp):
		_wire_manager.refresh_wires_for_component(comp.instance_id)


## Cancels the active wire, solder bridge, placement or move (used by Esc handling). Returns true if an operation was cancelled.
func cancel_active_operation() -> bool:
	if cancel_wire() or cancel_solder_bridge():
		return true
	if _mode == Mode.PLACING:
		cancel_placement()
		return true
	if _mode == Mode.MOVING:
		cancel_move()
		return true
	return false


## Projects a screen point through the active camera onto the workbench/ESD mat surface.
func raycast_workbench_from_screen(screen_pos: Vector2) -> Dictionary:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return { "hit": false, "pos_mm": Vector3.ZERO, "on_esd_mat": false }
	var cam: Camera3D = _camera_rig.get_camera()
	var origin: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	return raycast_workbench_ray(origin, dir)


## Raycasts onto the ESD mat (Y = 753 mm) and tabletop (Y = 750 mm) in world space.
func raycast_workbench_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	var dir: Vector3 = ray_dir.normalized()
	if dir.y >= -0.0001:
		return { "hit": false, "pos_mm": Vector3.ZERO, "on_esd_mat": false }

	# 1. Check ESD mat top plane (Y = 753 mm) first since it sits 3 mm above tabletop
	var esd_y_units: float = Units.mm(WorkbenchBuilder.ESD_MAT_TOP_Y_MM)
	var t_esd: float = (esd_y_units - ray_origin_units.y) / dir.y
	if t_esd > 0.0 and t_esd <= Units.mm(RAY_LENGTH_MM):
		var hit_esd_mm: Vector3 = Units.to_mm_v3(ray_origin_units + dir * t_esd)
		if WorkbenchBuilder.is_on_esd_mat(hit_esd_mm.x, hit_esd_mm.z):
			return {
				"hit": true,
				"pos_mm": Vector3(hit_esd_mm.x, WorkbenchBuilder.ESD_MAT_TOP_Y_MM, hit_esd_mm.z),
				"on_esd_mat": true,
			}

	# 2. Check workbench tabletop plane (Y = 750 mm)
	var bench_y_units: float = Units.mm(WorkbenchBuilder.BENCH_HEIGHT_MM)
	var t_bench: float = (bench_y_units - ray_origin_units.y) / dir.y
	if t_bench > 0.0 and t_bench <= Units.mm(RAY_LENGTH_MM):
		var hit_bench_mm: Vector3 = Units.to_mm_v3(ray_origin_units + dir * t_bench)
		if WorkbenchBuilder.is_on_workbench(hit_bench_mm.x, hit_bench_mm.z):
			return {
				"hit": true,
				"pos_mm": Vector3(hit_bench_mm.x, WorkbenchBuilder.BENCH_HEIGHT_MM, hit_bench_mm.z),
				"on_esd_mat": false,
			}

	return { "hit": false, "pos_mm": Vector3.ZERO, "on_esd_mat": false }


## Raycasts Layer 3 (pins) from a screen coordinate.
func raycast_pin_from_screen(screen_pos: Vector2) -> Dictionary:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return { "hit": false }
	var cam: Camera3D = _camera_rig.get_camera()
	var origin: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	return raycast_pin_ray(origin, dir)


## Picks the closest pin along a 3D ray: Layer 3 pin colliders, perfboard pads and breadboard holes.
func raycast_pin_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	var pin_hit: Dictionary = _raycast_pin_colliders(ray_origin_units, ray_dir)
	var pad_hit: Dictionary = _raycast_grid_boards(ray_origin_units, ray_dir, &"pick_grid_pin")
	if not bool(pad_hit["hit"]):
		return pin_hit
	if bool(pin_hit["hit"]) and float(pin_hit["distance"]) <= float(pad_hit["distance"]):
		return pin_hit
	return pad_hit


func _raycast_perfboard_pads(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	return _raycast_grid_boards(ray_origin_units, ray_dir, &"pick_perfboard_pad")


## Closest hit of a ComponentInstance pick method over all perfboards and breadboards. A part standing
## in front of the board hides what is behind it: the grid is dense, so without this the part could
## never be clicked.
func _raycast_grid_boards(
	ray_origin_units: Vector3, ray_dir: Vector3, pick_method: StringName
) -> Dictionary:
	var best: Dictionary = { "hit": false, "distance": Units.mm(RAY_LENGTH_MM) }
	for comp: ComponentInstance in get_placed_components():
		var hit: Dictionary = comp.call(pick_method, ray_origin_units, ray_dir)
		if bool(hit["hit"]) and float(hit["distance"]) < float(best["distance"]):
			best = hit
			best["component_instance"] = comp
	if bool(best["hit"]):
		var front: ComponentInstance = raycast_component_ray(ray_origin_units, ray_dir)
		if front != null and front != best["component_instance"]:
			return { "hit": false }
	return best


## Raycasts Layer 3 (pins) along a 3D ray.
## Uses physics raycast on PIN_COLLISION_MASK (Layer 3) first, with geometric sphere fallback.
func _raycast_pin_colliders(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	var dir: Vector3 = ray_dir.normalized()
	var max_dist_units: float = Units.mm(RAY_LENGTH_MM)
	var ray_end: Vector3 = ray_origin_units + dir * max_dist_units

	# Path 1: 3D physics space query strictly on Layer 3 (PIN_COLLISION_MASK)
	if _components_root != null and _components_root.is_inside_tree():
		var world_3d: World3D = _components_root.get_world_3d()
		if world_3d != null and world_3d.direct_space_state != null:
			var query := PhysicsRayQueryParameters3D.create(
				ray_origin_units,
				ray_end,
				ComponentFactory.PIN_COLLISION_MASK
			)
			var result: Dictionary = world_3d.direct_space_state.intersect_ray(query)
			if not result.is_empty():
				var collider: Object = result.get("collider", null)
				if collider is Node:
					var col_node: Node = collider as Node
					if (
						col_node.has_meta("component_instance")
						and col_node.has_meta("pin_id")
						and col_node.has_meta("pin_type")
					):
						var inst: Variant = col_node.get_meta("component_instance")
						if (
							inst is ComponentInstance
							and is_instance_valid(inst)
							and not (inst as ComponentInstance).is_queued_for_deletion()
						):
							var hit_pos: Vector3 = result.get("position", Vector3.ZERO) as Vector3
							return {
								"hit": true,
								"component_instance": inst as ComponentInstance,
								"pin_id": String(col_node.get_meta("pin_id")),
								"pin_type": String(col_node.get_meta("pin_type")),
								"pos_mm": Units.to_mm_v3(hit_pos),
								"distance": ray_origin_units.distance_to(hit_pos),
							}

	# Path 2: deterministic geometric ray-sphere intersection across placed pin colliders
	var radius_units: float = Units.mm(ComponentFactory.PIN_COLLIDER_RADIUS_MM)
	var closest_dist: float = INF
	var best_hit: Dictionary = { "hit": false }

	for comp: ComponentInstance in get_placed_components():
		for pin_body: StaticBody3D in comp.get_pin_colliders():
			var center_units: Vector3 = (
				pin_body.global_position
				if pin_body.is_inside_tree()
				else comp.global_transform * pin_body.position
			)
			var t: float = _ray_intersects_sphere(
				ray_origin_units, dir, center_units, radius_units, max_dist_units
			)
			if t >= 0.0 and t < closest_dist:
				closest_dist = t
				best_hit = {
					"hit": true,
					"component_instance": comp,
					"pin_id": String(pin_body.get_meta("pin_id", "")),
					"pin_type": String(pin_body.get_meta("pin_type", "")),
					"pos_mm": Units.to_mm_v3(ray_origin_units + dir * t),
					"distance": t,
				}

	return best_hit


## Priority raycast from screen: checks Layer 3 (pins) first, then falls back to Layer 2 (components).
func raycast_interactive_from_screen(screen_pos: Vector2) -> Dictionary:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return { "hit_type": "none", "component_instance": null, "pin_id": "", "pin_type": "" }
	var cam: Camera3D = _camera_rig.get_camera()
	var origin: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	return raycast_interactive_ray(origin, dir)


## Priority raycast along a 3D ray: Layer 3 (pins) always takes precedence over Layer 2 (components).
func raycast_interactive_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	var pin_hit: Dictionary = raycast_pin_ray(ray_origin_units, ray_dir)
	if bool(pin_hit.get("hit", false)):
		return {
			"hit_type": "pin",
			"component_instance": pin_hit.get("component_instance", null),
			"pin_id": String(pin_hit.get("pin_id", "")),
			"pin_type": String(pin_hit.get("pin_type", "")),
		}

	var comp_hit: ComponentInstance = raycast_component_ray(ray_origin_units, ray_dir)
	if comp_hit != null:
		return {
			"hit_type": "component",
			"component_instance": comp_hit,
			"pin_id": "",
			"pin_type": "",
		}

	return { "hit_type": "none", "component_instance": null, "pin_id": "", "pin_type": "" }


## Updates active pin hover highlight and HUD readout from a screen coordinate.
func update_pin_hover_from_screen(screen_pos: Vector2) -> Dictionary:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		clear_pin_hover()
		return {}
	var cam: Camera3D = _camera_rig.get_camera()
	var origin: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	return update_pin_hover_from_ray(origin, dir)


## Updates active pin hover highlight and HUD readout along a 3D ray (Layer 3 > Layer 2 priority).
func update_pin_hover_from_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	var hit: Dictionary = raycast_interactive_ray(ray_origin_units, ray_dir)
	if String(hit.get("hit_type", "none")) == "pin":
		var comp: ComponentInstance = hit.get("component_instance", null) as ComponentInstance
		var pin_id: String = String(hit.get("pin_id", ""))
		var pin_type: String = String(hit.get("pin_type", ""))
		if comp != null and not pin_id.is_empty():
			_set_hovered_pin(comp, pin_id, pin_type)
			return get_hovered_pin()
	clear_pin_hover()
	return {}


## Picks the closest placed ComponentInstance under a screen coordinate.
func raycast_component_from_screen(screen_pos: Vector2) -> ComponentInstance:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return null
	var cam: Camera3D = _camera_rig.get_camera()
	var origin: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	return raycast_component_ray(origin, dir)


## Picks the closest placed ComponentInstance intersected by a 3D ray.
## Uses physics raycast on layer 2 first, with geometric AABB ray intersection fallback.
func raycast_component_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> ComponentInstance:
	var dir: Vector3 = ray_dir.normalized()
	var ray_end: Vector3 = ray_origin_units + dir * Units.mm(RAY_LENGTH_MM)

	# Path 1: 3D physics space query on COMPONENT_COLLISION_MASK (Layer 2)
	if _components_root != null and _components_root.is_inside_tree():
		var world_3d: World3D = _components_root.get_world_3d()
		if world_3d != null and world_3d.direct_space_state != null:
			var query := PhysicsRayQueryParameters3D.create(
				ray_origin_units,
				ray_end,
				ComponentFactory.COMPONENT_COLLISION_MASK
			)
			var result: Dictionary = world_3d.direct_space_state.intersect_ray(query)
			if not result.is_empty():
				var collider: Object = result.get("collider", null)
				if collider is Node and (collider as Node).has_meta("component_instance"):
					var inst: Variant = (collider as Node).get_meta("component_instance")
					if inst is ComponentInstance and is_instance_valid(inst):
						return inst as ComponentInstance

	# Path 2: deterministic geometric AABB ray intersection across placed components
	var closest: ComponentInstance = null
	var closest_dist_sq: float = INF
	for comp: ComponentInstance in get_placed_components():
		var aabb: AABB = comp.get_world_aabb()
		var hit_pt: Variant = aabb.intersects_ray(ray_origin_units, dir)
		if hit_pt is Vector3:
			var d_sq: float = ray_origin_units.distance_squared_to(hit_pt as Vector3)
			if d_sq < closest_dist_sq:
				closest_dist_sq = d_sq
				closest = comp
	return closest


func _input(event: InputEvent) -> void:
	# Clear pin hover if pointer enters a UI panel or mouse is captured
	if event is InputEventMouseMotion:
		if not _input_enabled or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			clear_pin_hover()
		elif _mode == Mode.IDLE:
			var vp: Viewport = get_viewport()
			if vp != null and vp.gui_get_hovered_control() != null:
				clear_pin_hover()

	# Ensure drag states always release cleanly even if mouse is released over HUD controls.
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			if _mode == Mode.PLACING and _placing_from_drag:
				_placing_from_drag = false
				if _ghost_valid:
					confirm_placement()
					get_viewport().set_input_as_handled()
				else:
					cancel_placement()
			elif _mode == Mode.MOVING and _moving_via_drag:
				confirm_move()
			else:
				if _empty_press_active:
					_empty_press_active = false
					if mb.position.distance_to(_empty_press_start_px) < DRAG_THRESHOLD_PX:
						deselect_component()
						deselect_wire()
				_pending_drag_component = null


func _unhandled_input(event: InputEvent) -> void:
	if not _input_enabled:
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		# Clicking on the 3D viewport releases focus from Inspector SpinBox / LineEdit cleanly.
		if _is_text_input_focused(true):
			get_viewport().gui_release_focus()
	elif _is_text_input_focused():
		return

	# Handle Esc to cancel active placement or move before Workshop opens pause
	if event.is_action_pressed("menu_back"):
		if cancel_active_operation() or cancel_multimeter_step() or exit_solder_tool():
			get_viewport().set_input_as_handled()
		return

	# The multimeter works with the simulation on or off, so it is handled before the edit lock.
	if is_multimeter_active() and _handle_multimeter_input(event):
		get_viewport().set_input_as_handled()
		return

	# Flipping a perfboard is a view change, so it also stays available while simulating.
	if event is InputEventKey:
		var fkey: InputEventKey = event as InputEventKey
		var fcode: Key = fkey.physical_keycode if fkey.physical_keycode != KEY_NONE else fkey.keycode
		if (
			fcode == KEY_F
			and fkey.pressed
			and not fkey.echo
			and not fkey.ctrl_pressed
			and not fkey.alt_pressed
			and not fkey.meta_pressed
			and toggle_selected_board_flip()
		):
			get_viewport().set_input_as_handled()
			return

	# While Simulation is ON: lock editing/wiring/placement/undo, allow pin hover & interactive buttons.
	if _simulation_mode:
		_handle_simulation_input(event)
		return

	# Ctrl+Z = Undo, Ctrl+Y / Ctrl+Shift+Z = Redo (ignored while typing; input is disabled while modals are open).
	if event is InputEventKey:
		var hkey: InputEventKey = event as InputEventKey
		if hkey.pressed and (hkey.ctrl_pressed or hkey.meta_pressed) and not hkey.alt_pressed:
			var hcode: Key = hkey.physical_keycode if hkey.physical_keycode != KEY_NONE else hkey.keycode
			if hcode == KEY_Z:
				if hkey.shift_pressed:
					redo()
				else:
					undo()
				get_viewport().set_input_as_handled()
				return
			if hcode == KEY_Y:
				redo()
				get_viewport().set_input_as_handled()
				return

	# Global X hotkey toggles Grid Snapping across IDLE / PLACING / MOVING modes.
	if event is InputEventKey:
		var gkey: InputEventKey = event as InputEventKey
		if (
			gkey.pressed
			and not gkey.echo
			and not gkey.ctrl_pressed
			and not gkey.alt_pressed
			and not gkey.meta_pressed
		):
			var gcode: Key = gkey.physical_keycode if gkey.physical_keycode != KEY_NONE else gkey.keycode
			if gcode == KEY_X:
				toggle_grid_snap()
				get_viewport().set_input_as_handled()
				return

	match _mode:
		Mode.PLACING:
			_handle_placing_input(event)
		Mode.MOVING:
			_handle_moving_input(event)
		Mode.IDLE:
			_handle_idle_input(event)


func _handle_placing_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		var hit: Dictionary = raycast_workbench_from_screen(motion.position)
		if bool(hit.get("hit", false)):
			_update_ghost_to_mm(hit.get("pos_mm", Vector3.ZERO) as Vector3, true)
		else:
			_ghost_valid = false
			if _ghost != null:
				_ghost.set_ghost_valid(false)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				var hit: Dictionary = raycast_workbench_from_screen(mb.position)
				if bool(hit.get("hit", false)):
					_update_ghost_to_mm(hit.get("pos_mm", Vector3.ZERO) as Vector3, true)
				if _ghost_valid:
					confirm_placement()
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				cancel_placement()
				get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if (
			key.pressed
			and not key.echo
			and not key.ctrl_pressed
			and not key.alt_pressed
			and not key.meta_pressed
			and (key.physical_keycode == KEY_R or key.keycode == KEY_R)
		):
			rotate_active_90(1)
			get_viewport().set_input_as_handled()


func _handle_moving_input(event: InputEvent) -> void:
	var sel: ComponentInstance = get_selected_component()
	if sel == null:
		cancel_move()
		return

	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		var hit: Dictionary = raycast_workbench_from_screen(motion.position)
		if bool(hit.get("hit", false)):
			move_selected_to_mm(hit.get("pos_mm", Vector3.ZERO) as Vector3)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT and not _moving_via_drag:
				confirm_move()
				get_viewport().set_input_as_handled()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				cancel_move()
				get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if (
			key.pressed
			and not key.echo
			and not key.ctrl_pressed
			and not key.alt_pressed
			and not key.meta_pressed
			and (key.physical_keycode == KEY_R or key.keycode == KEY_R)
		):
			rotate_active_90(1)
			get_viewport().set_input_as_handled()


## Picks the closest wire along a ray: physics query on Layer 4 first, geometric fallback second.
func raycast_wire_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> WireInstance:
	if _wire_manager == null:
		return null
	var dir: Vector3 = ray_dir.normalized()
	var ray_end: Vector3 = ray_origin_units + dir * Units.mm(RAY_LENGTH_MM)
	if _wire_manager.is_inside_tree():
		var world_3d: World3D = _wire_manager.get_world_3d()
		if world_3d != null and world_3d.direct_space_state != null:
			var query := PhysicsRayQueryParameters3D.create(
				ray_origin_units, ray_end, ComponentFactory.WIRE_COLLISION_MASK
			)
			var result: Dictionary = world_3d.direct_space_state.intersect_ray(query)
			if not result.is_empty():
				var collider: Object = result.get("collider", null)
				if collider is Node and (collider as Node).has_meta("wire_instance"):
					var w: Variant = (collider as Node).get_meta("wire_instance")
					if w is WireInstance and is_instance_valid(w):
						return w as WireInstance
	var best: WireInstance = null
	var best_t: float = INF
	for wire: WireInstance in _wire_manager.get_wires():
		var t: float = wire.ray_pick_distance(ray_origin_units, dir)
		if t >= 0.0 and t < best_t:
			best_t = t
			best = wire
	return best


func raycast_wire_from_screen(screen_pos: Vector2) -> WireInstance:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return null
	var cam: Camera3D = _camera_rig.get_camera()
	return raycast_wire_ray(cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos))


func _handle_wire_tool_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		update_pin_hover_from_screen(motion.position)
		if is_wire_in_progress():
			_update_wire_preview_from_screen(motion.position)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.shift_pressed:
			var pin_hit: Dictionary = raycast_pin_from_screen(mb.position)
			if bool(pin_hit.get("hit", false)):
				var comp: ComponentInstance = pin_hit.get("component_instance", null) as ComponentInstance
				var pin_id: String = String(pin_hit.get("pin_id", ""))
				if is_wire_in_progress():
					commit_wire(comp, pin_id)
				else:
					begin_wire(comp, pin_id)
				get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and is_wire_in_progress():
			cancel_wire()
			get_viewport().set_input_as_handled()


## Updates the preview end from a screen point: snaps to a hovered pin, else follows the cursor.
func _update_wire_preview_from_screen(screen_pos: Vector2) -> void:
	if _camera_rig == null or _camera_rig.get_camera() == null or not is_wire_in_progress():
		return
	var cam: Camera3D = _camera_rig.get_camera()
	var origin: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	update_wire_preview_from_ray(origin, dir)


func update_wire_preview_from_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> void:
	if not is_wire_in_progress():
		return
	var pin_hit: Dictionary = raycast_pin_ray(ray_origin_units, ray_dir)
	if bool(pin_hit.get("hit", false)):
		var comp: ComponentInstance = pin_hit.get("component_instance", null) as ComponentInstance
		var pin_id: String = String(pin_hit.get("pin_id", ""))
		if comp != null:
			_wire_manager.update_preview(
				comp.get_pin_collider_world_position_mm(pin_id), comp, pin_id
			)
			return
	var surf: Dictionary = raycast_workbench_ray(ray_origin_units, ray_dir)
	if bool(surf.get("hit", false)):
		var p_mm: Vector3 = surf.get("pos_mm", Vector3.ZERO) as Vector3
		p_mm.y += PREVIEW_CURSOR_LIFT_MM
		_wire_manager.update_preview(p_mm)
		return
	# Off the bench: slide along the horizontal plane at the start pin height.
	var start: ComponentInstance = _wire_manager.get_preview_component()
	if start == null:
		return
	var start_mm: Vector3 = start.get_pin_collider_world_position_mm(_wire_manager.get_preview_pin_id())
	var plane := Plane(Vector3.UP, Units.mm(start_mm.y))
	var hit_pt: Variant = plane.intersects_ray(ray_origin_units, ray_dir.normalized())
	if hit_pt is Vector3:
		_wire_manager.update_preview(Units.to_mm_v3(hit_pt as Vector3))


## What the Solder tool points at: a pad and / or the visible part of a bridge. Pins of parts that
## stand on the board are ignored, because the pads around them are what gets soldered.
## Returns { "hit", "board", "pad_id", "pin_type", "bridge" }.
func raycast_solder_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	var pad: Dictionary = _raycast_perfboard_pads(ray_origin_units, ray_dir)
	var bridge: Dictionary = _raycast_grid_boards(ray_origin_units, ray_dir, &"pick_solder_bridge")
	var target: Dictionary = bridge if bool(bridge["hit"]) else pad
	return {
		"hit": target["hit"],
		"board": target.get("component_instance", null),
		"pad_id": String(pad.get("pin_id", "")),
		"pin_type": String(pad.get("pin_type", "")),
		"bridge": bridge.get("pads", PackedStringArray()) as PackedStringArray,
	}


func raycast_solder_from_screen(screen_pos: Vector2) -> Dictionary:
	var cam: Camera3D = _camera_rig.get_camera()
	return raycast_solder_ray(cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos))


func _update_solder_hover(target: Dictionary) -> void:
	var board: ComponentInstance = target["board"] as ComponentInstance
	var pad_id: String = target["pad_id"]
	var bridge: PackedStringArray = target["bridge"]
	if (
		board == _hovered_pin_component and pad_id == _hovered_pin_id and bridge == _hovered_bridge
	):
		return
	if pad_id.is_empty():
		clear_pin_hover()
	else:
		_set_hovered_pin(board, pad_id, target["pin_type"])
	_hovered_bridge = bridge
	_refresh_solder_preview()
	_emit_context_hint()


## Moves the solder preview to match the stroke in progress and the hovered pad.
func _refresh_solder_preview() -> void:
	var board: ComponentInstance = null
	if is_solder_bridge_in_progress():
		board = _solder_board
	elif _tool == Tool.SOLDER and not _hovered_pin_id.is_empty():
		board = _hovered_pin_component
	if is_instance_valid(_solder_preview_board) and _solder_preview_board != board:
		_solder_preview_board.clear_solder_preview()
	_solder_preview_board = board
	if board != null:
		board.show_solder_preview(
			_solder_start_pad, _hovered_pin_id if _hovered_pin_component == board else ""
		)


## Clicks on pads and bridges are always consumed, so the camera never orbits while soldering.
func _handle_solder_tool_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_update_solder_hover(raycast_solder_from_screen((event as InputEventMouseMotion).position))
		if is_solder_bridge_in_progress():
			get_viewport().set_input_as_handled()
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
		if is_solder_bridge_in_progress():
			_release_solder_stroke(mb.position)
			get_viewport().set_input_as_handled()
		return
	# Shift+LMB pans the camera
	if not mb.pressed or (mb.shift_pressed and mb.button_index != MOUSE_BUTTON_RIGHT):
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT and cancel_solder_bridge():
		get_viewport().set_input_as_handled()
		return
	if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT:
		return
	var target: Dictionary = raycast_solder_from_screen(mb.position)
	if not bool(target["hit"]):
		return
	var board: ComponentInstance = target["board"] as ComponentInstance
	var pad_id: String = target["pad_id"]
	var bridge: PackedStringArray = target["bridge"]
	select_component(board)
	_update_solder_hover(target)
	if mb.button_index == MOUSE_BUTTON_LEFT:
		begin_solder_stroke(board, pad_id)
	elif mb.shift_pressed:
		desolder_bus(board, bridge[0] if not bridge.is_empty() else pad_id)
	elif not bridge.is_empty():
		remove_solder_bridge(board, bridge[0], bridge[1])
	else:
		desolder_pad(board, pad_id)
	# The solder under a resting cursor may be gone now
	_update_solder_hover(raycast_solder_from_screen(mb.position))
	get_viewport().set_input_as_handled()


func _release_solder_stroke(screen_pos: Vector2) -> void:
	var target: Dictionary = raycast_solder_from_screen(screen_pos)
	_update_solder_hover(target)
	var board: ComponentInstance = target["board"] as ComponentInstance
	if finish_solder_stroke(board, target["pad_id"]) and not board.is_board_flipped():
		notice_requested.emit(SOLDER_FLIP_TIP, false)
	_update_solder_hover(raycast_solder_from_screen(screen_pos))


func _handle_tool_key(key: InputEventKey) -> bool:
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
		return false
	var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	match code:
		KEY_1:
			set_tool(Tool.SELECT)
			return true
		KEY_2:
			set_tool(Tool.WIRE)
			return true
		KEY_3:
			set_tool(Tool.SOLDER)
			return true
		KEY_C:
			toggle_tool()
			return true
	return false


func _handle_simulation_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		update_pin_hover_from_screen(motion.position)
		# Intentionally do NOT consume motion so Orbit camera drag/pan works seamlessly.
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if _handle_potentiometer_input(mb):
			get_viewport().set_input_as_handled()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not mb.shift_pressed:
			# Selecting changes nothing on the bench, but brings up the live Inspector controls. This comes
			# before the buttons, whose pins can be hit through the part in front of them.
			var live_comp: ComponentInstance = pick_live_component_from_screen(mb.position)
			if live_comp != null:
				select_component(live_comp)
				get_viewport().set_input_as_handled()
				return
			var btn_comp: ComponentInstance = pick_interactive_button_from_screen(mb.position)
			if btn_comp != null:
				interactive_component_clicked.emit(btn_comp)
				var vp: Viewport = get_viewport()
				if vp != null:
					vp.set_input_as_handled()
				return


## LMB on a pin places a probe and RMB clears the probes / exits. Returns true when the event was
## used; anything else falls through so orbiting, buttons and potentiometers keep working.
func _handle_multimeter_input(event: InputEvent) -> bool:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.shift_pressed:
		return false
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		return cancel_multimeter_step()
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return false
	var pin_hit: Dictionary = raycast_pin_from_screen(mb.position)
	if not bool(pin_hit.get("hit", false)):
		return false
	return _multimeter.place_probe(
		pin_hit.get("component_instance", null) as ComponentInstance,
		String(pin_hit.get("pin_id", ""))
	)


## LMB / RMB on a potentiometer steps its wiper up / down and Shift+Scroll fine-tunes it.
## Returns true when the event was used; plain Scroll is always left to the camera zoom.
func _handle_potentiometer_input(mb: InputEventMouseButton) -> bool:
	if not mb.pressed:
		return false
	var step: float = 0.0
	if mb.shift_pressed:
		# Some platforms report Shift+Scroll as horizontal scrolling.
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_RIGHT:
				step = WIPER_SCROLL_STEP
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT:
				step = -WIPER_SCROLL_STEP
	else:
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				step = WIPER_CLICK_STEP
			MOUSE_BUTTON_RIGHT:
				step = -WIPER_CLICK_STEP
	if step == 0.0:
		return false
	var pot: ComponentInstance = pick_potentiometer_from_screen(mb.position)
	if pot == null:
		return false
	# Selecting it brings up the Inspector's Wiper slider, which stays live while simulating.
	select_component(pot)
	set_wiper_position(pot, snappedf(pot.get_wiper_position() + step, 0.01))
	return true


func pick_potentiometer_from_screen(screen_pos: Vector2) -> ComponentInstance:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return null
	var cam: Camera3D = _camera_rig.get_camera()
	return pick_potentiometer_ray(
		cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos)
	)


func pick_potentiometer_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> ComponentInstance:
	var comp: ComponentInstance = _pick_component_or_pin_ray(ray_origin_units, ray_dir)
	return comp if comp != null and comp.is_potentiometer() else null


## The sensor or servo under a screen point that can be selected while simulating, or null.
func pick_live_component_from_screen(screen_pos: Vector2) -> ComponentInstance:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return null
	var cam: Camera3D = _camera_rig.get_camera()
	var comp: ComponentInstance = _pick_component_or_pin_ray(
		cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos)
	)
	return comp if comp != null and is_live_selectable(comp) else null


## Parts with live Inspector controls or readings that a click selects while simulating. Potentiometers
## are selected too, but their click also turns them, see _handle_potentiometer_input().
static func is_live_selectable(comp: ComponentInstance) -> bool:
	return comp.is_distance_sensor() or comp.is_temperature_sensor() or comp.is_servo()


## Picks a part by its body first, then by its pins (which can protrude past the housing).
func _pick_component_or_pin_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> ComponentInstance:
	var comp_hit: ComponentInstance = raycast_component_ray(ray_origin_units, ray_dir)
	if comp_hit != null:
		return comp_hit
	return raycast_pin_ray(ray_origin_units, ray_dir).get("component_instance", null) as ComponentInstance


## Picks an interactive button component under a screen point (checks both body and pin colliders
## so clicking anywhere on a compact 6mm tactile switch toggles it reliably).
func pick_interactive_button_from_screen(screen_pos: Vector2) -> ComponentInstance:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return null
	var cam: Camera3D = _camera_rig.get_camera()
	var origin: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	return pick_interactive_button_ray(origin, dir)


func pick_interactive_button_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> ComponentInstance:
	var comp_hit: ComponentInstance = raycast_component_ray(ray_origin_units, ray_dir)
	if comp_hit != null and comp_hit.is_interactive_button():
		return comp_hit
	var pin_hit: Dictionary = raycast_pin_ray(ray_origin_units, ray_dir)
	if bool(pin_hit.get("hit", false)):
		var pin_comp: ComponentInstance = pin_hit.get("component_instance", null) as ComponentInstance
		if pin_comp != null and pin_comp.is_interactive_button():
			return pin_comp
	return null


func _handle_idle_input(event: InputEvent) -> void:
	if is_multimeter_active():
		# Measuring never selects, drags or edits parts. Tool keys leave the multimeter.
		if event is InputEventMouseMotion:
			update_pin_hover_from_screen((event as InputEventMouseMotion).position)
		elif event is InputEventKey:
			var tool_key: InputEventKey = event as InputEventKey
			if tool_key.pressed and not tool_key.echo and _handle_tool_key(tool_key):
				get_viewport().set_input_as_handled()
		return
	if _tool != Tool.SELECT and (event is InputEventMouseButton or event is InputEventMouseMotion):
		if _tool == Tool.WIRE:
			_handle_wire_tool_input(event)
		else:
			_handle_solder_tool_input(event)
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not mb.shift_pressed:
			var hit: Dictionary = raycast_interactive_from_screen(mb.position)
			if String(hit.get("hit_type", "none")) != "pin":
				var wire_hit: WireInstance = raycast_wire_from_screen(mb.position)
				if wire_hit != null:
					select_wire(wire_hit)
					_pending_drag_component = null
					_empty_press_active = false
					get_viewport().set_input_as_handled()
					return
			var picked: ComponentInstance = hit.get("component_instance", null) as ComponentInstance
			if picked != null:
				select_component(picked)
				_pending_drag_component = picked
				_pending_drag_start_px = mb.position
				_empty_press_active = false
				get_viewport().set_input_as_handled()
			else:
				_pending_drag_component = null
				_empty_press_active = true
				_empty_press_start_px = mb.position
				# Intentionally do NOT consume so CameraRig can orbit on empty-space drag.
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if _pending_drag_component != null and is_instance_valid(_pending_drag_component):
			if motion.position.distance_to(_pending_drag_start_px) >= DRAG_THRESHOLD_PX:
				_pending_drag_component = null
				start_move_selected(true)
				get_viewport().set_input_as_handled()
		else:
			update_pin_hover_from_screen(motion.position)
	elif event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if not key.pressed or key.echo:
			return
		var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		if (key.ctrl_pressed or key.meta_pressed) and not key.alt_pressed and code == KEY_D:
			if duplicate_selected() != null:
				get_viewport().set_input_as_handled()
			return
		if _handle_tool_key(key):
			get_viewport().set_input_as_handled()
			return
		if key.ctrl_pressed or key.alt_pressed or key.meta_pressed:
			return
		if code == KEY_DELETE and get_selected_wire() != null:
			delete_selected_wire()
			get_viewport().set_input_as_handled()
			return
		var sel: ComponentInstance = get_selected_component()
		if sel == null:
			return
		match code:
			KEY_G:
				start_move_selected(false)
				get_viewport().set_input_as_handled()
			KEY_R:
				rotate_active_90(1)
				get_viewport().set_input_as_handled()
			KEY_DELETE:
				delete_selected()
				get_viewport().set_input_as_handled()


func _set_hovered_pin(comp: ComponentInstance, pin_id: String, pin_type: String) -> void:
	if _hovered_pin_component == comp and _hovered_pin_id == pin_id and _hovered_pin_type == pin_type:
		return
	if (
		_hovered_pin_component != null
		and _hovered_pin_component != comp
		and is_instance_valid(_hovered_pin_component)
	):
		_hovered_pin_component.clear_hovered_pin()

	_hovered_pin_component = comp
	_hovered_pin_id = pin_id
	_hovered_pin_type = pin_type
	comp.set_hovered_pin(pin_id)
	pin_hovered.emit(get_hovered_pin())


static func _ray_intersects_sphere(
	ray_origin: Vector3,
	ray_dir: Vector3,
	center: Vector3,
	radius: float,
	max_dist: float
) -> float:
	var oc: Vector3 = ray_origin - center
	var b: float = oc.dot(ray_dir)
	var c: float = oc.dot(oc) - radius * radius
	var disc: float = b * b - c
	if disc < 0.0:
		return -1.0
	var sqrt_disc: float = sqrt(disc)
	var t: float = -b - sqrt_disc
	if t < 0.0:
		t = -b + sqrt_disc
	if t < 0.0 or t > max_dist:
		return -1.0
	return t


func _update_ghost_to_mm(raw_mm: Vector3, valid: bool) -> void:
	if _ghost == null:
		return
	var target_xz: Vector2 = snap_xz_mm(raw_mm.x, raw_mm.z)
	var clamped: Vector3 = WorkbenchBuilder.clamp_to_workbench_mm(
		target_xz.x, target_xz.y, _ghost.get_footprint_mm()
	)
	_ghost.set_position_mm(clamped)
	_ghost_valid = valid
	_ghost.set_ghost_valid(valid)


func _clear_ghost() -> void:
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null


func is_text_input_focused() -> bool:
	return _is_text_input_focused()


func _is_text_input_focused(include_read_only: bool = false) -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	var focus_owner: Control = vp.gui_get_focus_owner()
	if focus_owner == null:
		return false
	# TextEdit also covers CodeEdit, the sketch editor, which is read-only while simulating
	if focus_owner is TextEdit:
		return include_read_only or (focus_owner as TextEdit).editable
	if focus_owner is LineEdit or focus_owner is SpinBox:
		return true
	return focus_owner.get_parent() is SpinBox


## The two or three controls that matter now. "" leaves the choice to the HUD's default hint.
func _emit_context_hint() -> void:
	hint_changed.emit(_get_context_hint())


func _get_context_hint() -> String:
	if is_multimeter_active():
		return "LMB Probe · RMB Clear · M Exit"
	if _simulation_mode:
		return "Click Parts · P Stop"
	if _mode == Mode.PLACING and _ghost != null and _ghost.component_data != null:
		return "LMB Place · R Rotate · RMB Cancel"
	if _mode == Mode.MOVING:
		return "Release Drop · R Rotate · RMB Cancel"
	if _tool == Tool.WIRE:
		if is_wire_in_progress():
			return "From %s · LMB Connect · RMB Cancel" % _wire_manager.get_preview_pin_id()
		return "LMB Connect · RMB Cancel"
	if _tool == Tool.SOLDER:
		return _get_solder_hint()
	if get_selected_wire() != null:
		return "Del Delete · 2 Wire Tool"
	var sel: ComponentInstance = get_selected_component()
	if sel == null:
		return ""
	if sel.is_board_flipped():
		return "F Flip Back · 3 Solder · Del Delete"
	if sel.is_perfboard():
		return "Drag Move · R Rotate · F Flip"
	return "Drag Move · R Rotate · Del Delete"


func _get_solder_hint() -> String:
	if is_solder_bridge_in_progress():
		return "From %s · Release Solder/Bus · RMB Cancel" % _solder_start_pad
	if not _hovered_bridge.is_empty():
		return "RMB Remove Bridge · Shift+RMB Remove Bus"
	if (
		is_instance_valid(_hovered_pin_component) and _hovered_pin_component.is_perfboard()
		and _hovered_pin_component.get_solder().is_pad_soldered(_hovered_pin_id)
	):
		return "Drag Bus · RMB Remove · Shift+RMB Remove Bus"
	return "LMB Solder/Bus · RMB Remove · F Flip"
