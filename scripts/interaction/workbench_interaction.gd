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
## Emitted while Simulation is ON when a button on a board, such as RESET, is pressed and when it is let go.
signal onboard_button_changed(instance: ComponentInstance, control_id: StringName, pressed: bool)
## A click while simulating on a control with "is_trigger", see ComponentBehavior.get_onboard_controls().
signal onboard_trigger_clicked(instance: ComponentInstance, control_id: StringName)
## Transient 3D live input during simulation (e.g. clicking the 3D rotary encoder knob). No Undo, never marks dirty.
signal live_inputs_requested(instance: ComponentInstance, values: Dictionary)
## Emitted after a value that the circuit depends on, such as a potentiometer's wiper, was changed with
## set_component_value() or undo/redo. Sensors report theirs themselves.
signal circuit_value_changed(instance: ComponentInstance)
## Emitted after a perfboard was flipped to its solder side or put back (its pads have moved).
signal board_flip_changed(instance: ComponentInstance, flipped: bool)
## Emitted on every step of a flip, after the wires followed the pads.
signal board_pose_changed(instance: ComponentInstance)
## Emitted after solder on a perfboard changed (tool, Inspector, undo/redo).
signal solder_changed(instance: ComponentInstance)
## Emitted after a part was plugged into a board, pulled out or moved to other holes.
signal mounts_changed
## A part was fixed to the lid or a wall of the enclosure, moved there, or taken off.
signal panel_mount_changed(instance: ComponentInstance)
## Emitted for every step while a part is dragged along the lid or a wall. panel_mount_changed follows at the end.
signal panel_mount_dragged(instance: ComponentInstance)
## Emitted once when a part was moved or turned on the lid or a wall, for Undo. Both states are PanelMount states.
signal panel_mount_transform_committed(instance_id: String, before_state: Dictionary, after_state: Dictionary)
## Stamp Mode began or ended, see start_stamping().
signal stamping_changed(is_active: bool)
## The user wants an opening here. `cutout` is one of EnclosureCutouts without an ID.
signal cutout_stamped(cutout: Dictionary)
## All parts and wires were removed, for example before a project is loaded.
signal workbench_cleared
## Short non-blocking message for the user, shown as a HUD toast.
signal notice_requested(message: String, is_error: bool)
## Emitted when the multimeter is switched on or off.
signal multimeter_toggled(active: bool)
## Emitted when the oscilloscope becomes the tool in use, or no longer is. Its window has a state of its own.
signal oscilloscope_toggled(active: bool)

enum Mode {
	IDLE,
	PLACING,
	MOVING,
	## A wall or the lid of the enclosure is dragged by its handle, see EnclosureGizmo.
	RESIZING,
	## A part is dragged along the lid or a wall of the enclosure, see PanelDrag.
	PANEL_MOVING,
	## Clicks add openings to the enclosure, see CutoutStamp.
	STAMPING,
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
## Gap between a board and the free copy of a part mounted on it.
const DUPLICATE_GAP_MM: float = 5.0
## Inspector steps shorter than this are rounding, not a wish to move a mounted part to the next hole.
const MOUNT_NUDGE_MIN_MM: float = 0.5
const MAX_DUPLICATE_SPOTS: int = 21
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
var _move_origin_mount: Dictionary = {}
var _move_origin_panel: Dictionary = {}
## How much higher the held part is drawn away from boards: more than 0.0 on the floor of an enclosure.
var _held_lift_mm: float = 0.0

## Seat under the part being placed or moved, see _find_placement(). Empty before the first update.
var _placement: Dictionary = {}
## Where the cursor last held that part, and the rotation it has away from boards. Over a board it turns
## to the nearest quarter turn of the board.
var _held_mm: Vector3 = Vector3.ZERO
var _held_rot_deg: float = 0.0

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
var _oscilloscope: Oscilloscope = null
## The oscilloscope is the tool in use, see is_oscilloscope_active().
var _is_scope_active: bool = false
var _sounds: SoundEffects = null

## Solder tool: the pad where the current stroke (LMB held) started, and the bridge under the cursor
var _solder_board: ComponentInstance = null
var _solder_start_pad: String = ""
var _hovered_bridge: PackedStringArray = []
var _solder_preview_board: ComponentInstance = null

## Button on a board that is held with LMB, as [ComponentInstance, control ID], or [].
var _held_button: Array = []
## See setup_example_check().
var _is_example_open := Callable()
## Hint of the button or jumper under the cursor, or "".
var _control_hint: String = ""
## The perfboard of the enclosure that parts are drawn on, see set_panel_poses(), or "".
var _panel_board_id: String = ""
## The enclosure around the circuit and the handles on it. Optional.
var _enclosure: EnclosurePreview = null
var _gizmo: EnclosureGizmo = null
var _panel_drag: PanelDrag = null
var _panel_drag_via_mouse: bool = false
var _stamp: CutoutStamp = null
## Where the cursor was last over the workbench, or Vector2.INF.
var _cursor_px: Vector2 = Vector2.INF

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


func setup_oscilloscope(scope: Oscilloscope) -> void:
	_oscilloscope = scope


## `check` returns true while a built-in example is open, which values with "keeps_examples" must not change for good. Optional.
func setup_example_check(check: Callable) -> void:
	_is_example_open = check


## Sounds for hands-on actions. Optional.
func setup_sounds(sounds: SoundEffects) -> void:
	_sounds = sounds


## The enclosure whose parts can be dragged along its faces, and the handles that move its walls.
func setup_enclosure(preview: EnclosurePreview, gizmo: EnclosureGizmo) -> void:
	_enclosure = preview
	_gizmo = gizmo
	mode_changed.connect(func(_new_mode: Mode, _component_id: String) -> void: _refresh_handles())
	_refresh_handles()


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
		set_oscilloscope_active(false)
	_multimeter.set_active(active)
	_refresh_handles()
	multimeter_toggled.emit(active)
	_emit_context_hint()


## When both instruments are in use, it first takes the tool over from the oscilloscope.
func toggle_multimeter() -> void:
	_play_sound(SoundEffects.Sound.CLICK)
	if is_multimeter_active() and is_oscilloscope_active():
		set_oscilloscope_active(false)
		return
	set_multimeter_active(not is_multimeter_active())


## Right-click / Esc: removes placed probes first, then leaves multimeter mode.
## Returns false when the multimeter was already off.
func cancel_multimeter_step() -> bool:
	if not is_multimeter_active():
		return false
	if not _multimeter.clear_probes():
		set_multimeter_active(false)
	return true


## True while the oscilloscope is the tool in use. Its window and probes stay when it no longer is, and the multimeter can be on at
## the same time: clicks on pins belong to the oscilloscope while is_clipping_probe(), and to the multimeter otherwise.
func is_oscilloscope_active() -> bool:
	return _is_scope_active


## The next click on a pin clips a probe of the oscilloscope to it.
func is_clipping_probe() -> bool:
	return _is_scope_active and _oscilloscope.get_target() != Oscilloscope.NO_PROBE


## Opens the oscilloscope and offers its first free probe, or puts the tool away. Allowed while simulating because it never edits the
## workbench.
func set_oscilloscope_active(active: bool) -> void:
	if _oscilloscope == null or _is_scope_active == active:
		return
	if active:
		_cancel_all_active_operations()
		exit_solder_tool()
		_pending_drag_component = null
		_empty_press_active = false
		_oscilloscope.set_open(true)
	_is_scope_active = active
	_oscilloscope.set_target(_oscilloscope.get_next_free_probe() if active else Oscilloscope.NO_PROBE)
	_refresh_handles()
	oscilloscope_toggled.emit(active)
	_emit_context_hint()


## Takes the oscilloscope up, or closes it when it already is the tool in use.
func toggle_oscilloscope() -> void:
	_play_sound(SoundEffects.Sound.CLICK)
	if _is_scope_active:
		close_oscilloscope()
	else:
		set_oscilloscope_active(true)


## Also hides its window and its probes. They stay clipped to their pins.
func close_oscilloscope() -> void:
	set_oscilloscope_active(false)
	if _oscilloscope != null:
		_oscilloscope.set_open(false)


## The next click on a pin clips this one of Oscilloscope.Probe, also when it already is on a pin.
func start_clipping(probe: int) -> void:
	set_oscilloscope_active(true)
	if _is_scope_active:
		_oscilloscope.set_target(probe)
		_refresh_handles()
		_emit_context_hint()


## Right-click / Esc: puts the tool away. The window stays open, and all probes stay where they are.
func cancel_oscilloscope_step() -> bool:
	if not _is_scope_active:
		return false
	set_oscilloscope_active(false)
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
	var stamp: Dictionary = _get_stamp_template()
	_cancel_all_active_operations()
	var label: String = _history.get_undo_label()
	if not _history.undo():
		return false
	_after_history_applied(label, true)
	start_stamping(stamp)
	return true


## Re-applies the last undone action. Cancels any active placement / move / wire preview first.
func redo() -> bool:
	if _simulation_mode or not _history.can_redo():
		return false
	var stamp: Dictionary = _get_stamp_template()
	_cancel_all_active_operations()
	var label: String = _history.get_redo_label()
	if not _history.redo():
		return false
	_after_history_applied(label, false)
	start_stamping(stamp)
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
	_release_onboard_button()
	if enabled:
		_cancel_all_active_operations()
		_pending_drag_component = null
		_empty_press_active = false
	_control_hint = ""
	_refresh_handles()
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
	if tool != _tool or is_multimeter_active() or is_oscilloscope_active():
		_play_sound(SoundEffects.Sound.CLICK)
	set_multimeter_active(false)
	set_oscilloscope_active(false)
	stop_stamping()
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
	_refresh_handles()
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
			tr("Cannot join %s and %s: drag straight along one row or column of the same board")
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
		hint_changed.emit(tr("Cannot connect: %s") % _wire_manager.get_last_error())
		return null
	_play_sound(SoundEffects.Sound.PLUG)
	wire.play_settle_animation()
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


## Routes a wire along these points in mm, or as a free arch when there are none. Moving a bend several times
## in a row is one Undo step; adding and removing bends are steps of their own.
func set_wire_bends_mm(wire: WireInstance, bends_mm: PackedVector3Array) -> bool:
	if _simulation_mode or _wire_manager == null or not is_instance_valid(wire) or wire.wire_data == null:
		return false
	var before: PackedVector3Array = wire.wire_data.bends_mm.duplicate()
	_wire_manager.set_wire_bends_mm(wire, bends_mm)
	var after: PackedVector3Array = wire.wire_data.bends_mm.duplicate()
	if before == after:
		return false
	var wid: String = wire.wire_data.wire_id
	_history.push(CommandHistory.make_command(
		"Bend Wire",
		_apply_wire_bends.bind(wid, before),
		_apply_wire_bends.bind(wid, after),
		"wire_bends:%s" % wid if before.size() == after.size() else "",
		Array(before),
		Array(after)
	))
	return true


func _apply_wire_bends(wire_id: String, bends_mm: PackedVector3Array) -> void:
	if _wire_manager != null:
		_wire_manager.set_wire_bends_mm(_wire_manager.find_wire(wire_id), bends_mm)


func _snapshot_wire(wire: WireInstance) -> Dictionary:
	var d: WireData = wire.wire_data
	return {
		"wire_id": d.wire_id,
		"from_instance_id": d.component_a_id,
		"from_pin_id": d.pin_a_id,
		"to_instance_id": d.component_b_id,
		"to_pin_id": d.pin_b_id,
		"color": d.color,
		"bends_mm": d.bends_mm.duplicate(),
	}


func _restore_wire(snap: Dictionary) -> WireInstance:
	if _wire_manager == null:
		return null
	var comp_a: ComponentInstance = find_placed_component(String(snap["from_instance_id"]))
	var comp_b: ComponentInstance = find_placed_component(String(snap["to_instance_id"]))
	if comp_a == null or comp_b == null:
		return null
	var wire: WireInstance = _wire_manager.add_wire(
		comp_a, String(snap["from_pin_id"]), comp_b, String(snap["to_pin_id"]),
		snap["color"] as Color, String(snap["wire_id"])
	)
	if wire != null:
		wire.set_bends_mm(snap["bends_mm"])
	return wire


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
		cancel_resize()
		cancel_panel_move()
		stop_stamping()
		_set_handle_hover("")
		_release_onboard_button()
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
		_hovered_pin_component.component_data.get_localized_name()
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
	set_oscilloscope_active(false)
	# Cancel any previous active operation cleanly
	stop_stamping()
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
	_held_rot_deg = 0.0
	_held_lift_mm = 0.0
	_components_root.add_child(_ghost)

	# Initialize ghost at current cursor projection or ESD mat center
	var placed_initial: bool = false
	var vp: Viewport = get_viewport()
	if vp != null:
		var hit: Dictionary = _raycast_held_part_from_screen(vp.get_mouse_position())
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

	var seat: Dictionary = _placement
	var placed: ComponentInstance = place_component_at_mm(data.id, pos_mm.x, pos_mm.z, rot_step)
	cancel_placement()
	if placed != null:
		if bool(seat.get("over", false)):
			placed.mount_on(seat["host"], seat["holes"])
			mounts_changed.emit()
		_record_component_added("Place Component", placed)
		select_component(placed)
		_show_placed(placed)
	return placed


## Feedback for a part the user put on the bench. Loading, undo and redo do not come through here.
func _show_placed(comp: ComponentInstance) -> void:
	comp.play_place_animation()
	PlacementRing.spawn(comp, ComponentInstance.PLACE_SEC * ComponentInstance.PLACE_TOUCH)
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
	cancel_resize()
	cancel_panel_move()
	stop_stamping()

	clear_pin_hover()
	_release_onboard_button()
	_set_control_hint("")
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
	workbench_cleared.emit()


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
	if sel != null and sel.is_on_panel():
		return _start_panel_move(sel, via_drag)
	if sel == null or sel.is_pose_locked():
		return false
	set_multimeter_active(false)
	if is_clipping_probe():
		set_oscilloscope_active(false)
	_settle_host(sel)
	cancel_wire()
	cancel_solder_bridge()
	if _mode == Mode.PLACING:
		cancel_placement()

	clear_pin_hover()
	_mode = Mode.MOVING
	_moving_via_drag = via_drag
	_move_origin_pos_mm = sel.get_position_mm()
	_move_origin_rot_deg = sel.get_rotation_deg()
	_move_origin_mount = sel.get_mount()
	_move_origin_panel = sel.get_panel_mount()
	_held_lift_mm = 0.0 if sel.is_mounted() else sel.get_seat_lift_mm()
	_placement = {}
	_held_mm = _move_origin_pos_mm
	_held_rot_deg = _move_origin_rot_deg
	mode_changed.emit(_mode, sel.component_data.id if sel.component_data != null else "")
	_emit_context_hint()
	return true


## Updates the selected component's position during an active move operation (snapped when Snap ON,
## clamped to workbench bounds, preserving 753 mm ESD mat / 750 mm tabletop height) and immediately
## rebuilds all attached wires so they track the live move preview. Over a board, a through-hole part
## snaps into its holes instead, or turns red where it does not fit.
func move_selected_to_mm(raw_mm: Vector3) -> bool:
	if _simulation_mode or _mode != Mode.MOVING:
		return false
	var sel: ComponentInstance = get_selected_component()
	if sel == null:
		return false
	_held_mm = raw_mm
	_hold_part(sel)
	_refresh_part_and_children(sel)
	selected_transform_changed.emit(sel)
	return true


## Where the held part goes for the current cursor position and rotation.
func _find_placement(comp: ComponentInstance) -> Dictionary:
	return PinMounting.find_seat(comp, _held_mm, _held_rot_deg, get_placed_components())


## Shows the held part at the cursor: in its holes, red above a board where it does not fit, or on the
## bench. Nothing is plugged in before the move or placement is confirmed.
func _hold_part(comp: ComponentInstance) -> void:
	_placement = _find_placement(comp)
	if bool(_placement["over"]):
		comp.set_rotation_deg(_placement["rot_deg"])
		comp.set_position_mm(_placement["pos_mm"])
	else:
		if not is_equal_approx(comp.get_rotation_deg(), fposmod(_held_rot_deg, 360.0)):
			comp.set_rotation_deg(_held_rot_deg)
		var target_xz: Vector2 = snap_xz_mm(_held_mm.x, _held_mm.z)
		comp.set_position_mm(WorkbenchBuilder.clamp_to_workbench_mm(
			target_xz.x, target_xz.y, comp.get_footprint_mm()
		))
	if comp.component_data.is_mountable():
		# As high as the board that it is held over, which may be drawn inside of an enclosure
		comp.set_seat_lift_mm(
			(_placement["host"] as ComponentInstance).get_seat_lift_mm() if bool(_placement["over"]) else _held_lift_mm
		)
	comp.set_ghost_valid(is_placement_valid())
	if bool(_placement["over"]) and bool(_placement["ok"]):
		comp.show_leads(_placement["host"], _placement["holes"])
	else:
		comp.hide_leads()


## False while the part being placed or moved is over a board where it does not fit.
func is_placement_valid() -> bool:
	return not bool(_placement.get("over", false)) or bool(_placement["ok"])


func _notify_invalid_placement() -> void:
	notice_requested.emit(_placement["reason"], true)


## Ends a flip animation at once, so that a mounted part is edited in its resting pose.
func _settle_host(comp: ComponentInstance) -> void:
	var host: ComponentInstance = comp.get_mount_host()
	if host != null and host.is_flip_animating():
		host.set_board_flipped(host.is_board_flipped(), true)


## Plugs a part in, or unplugs it when `mount` is {}. The pose of an unplugged part stays as it is.
func _set_mount(comp: ComponentInstance, mount: Dictionary) -> void:
	var before: Dictionary = comp.get_mount()
	var host: ComponentInstance = find_placed_component(mount.get("host_id", ""))
	if host == null or not comp.mount_on(host, mount["holes"]):
		if not before.is_empty():
			comp.unmount()
	if comp.get_mount() != before:
		mounts_changed.emit()


## Moves everything that hangs on a part: the parts mounted on it, and the wires of all of them.
func _refresh_part_and_children(comp: ComponentInstance) -> void:
	for part: ComponentInstance in comp.get_mounted_parts():
		part.follow_host(comp)
		_refresh_wires_for(part)
	_refresh_wires_for(comp)


## Drops the part being moved. Where it does not fit it goes back to where it came from.
func confirm_move() -> void:
	if _mode != Mode.MOVING:
		return
	if not is_placement_valid():
		_notify_invalid_placement()
		cancel_move()
		return
	_moving_via_drag = false
	_mode = Mode.IDLE
	mode_changed.emit(_mode, "")
	var sel: ComponentInstance = get_selected_component()
	if sel != null:
		if not _placement.is_empty():
			_set_mount(sel, _placement_to_mount(_placement))
		_refresh_part_and_children(sel)
		selected_transform_changed.emit(sel)
		# One history entry per confirmed move (start pose -> final pose); live drag never records.
		_record_pose_change(
			"Move Component", sel.instance_id,
			[_move_origin_pos_mm, _move_origin_rot_deg, _move_origin_mount, _move_origin_panel], _get_pose_state(sel)
		)
	_emit_context_hint()


func cancel_move() -> void:
	if _mode != Mode.MOVING:
		return
	var sel: ComponentInstance = get_selected_component()
	if sel != null:
		sel.set_ghost_valid(true)
		sel.hide_leads()
		sel.set_rotation_deg(_move_origin_rot_deg)
		sel.set_position_mm(_move_origin_pos_mm)
		if sel.component_data.is_mountable() and _move_origin_mount.is_empty():
			sel.set_seat_lift_mm(_held_lift_mm)
		_set_mount(sel, _move_origin_mount)
		_refresh_part_and_children(sel)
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
	if sel == null or sel.is_pose_locked():
		return false
	_settle_host(sel)
	var before: Array = _get_pose_state(sel)
	var seat: Dictionary = _find_edited_seat(sel, Vector3(x_mm, before[0].y, z_mm), rot_y_deg)
	if bool(seat["over"]) and not bool(seat["ok"]) and sel.is_mounted():
		notice_requested.emit(seat["reason"], true)
		# Puts the old values back into the Inspector
		selected_transform_changed.emit(sel)
		return false
	if bool(seat["over"]) and bool(seat["ok"]):
		_set_mount(sel, _placement_to_mount(seat))
	else:
		_set_mount(sel, {})
		sel.set_rotation_deg(rot_y_deg)
		var clamped_mm: Vector3 = WorkbenchBuilder.clamp_to_workbench_mm(
			x_mm, z_mm, sel.get_footprint_mm()
		)
		sel.set_position_mm(clamped_mm)
	_refresh_part_and_children(sel)
	if _mode == Mode.IDLE:
		_record_pose_change(
			"Edit Transform", sel.instance_id, before, _get_pose_state(sel),
			"transform:%s" % sel.instance_id
		)
	selected_transform_changed.emit(sel)
	_emit_context_hint()
	return true


## The seat for a pose typed into the Inspector. A step that is too short to leave the holes of a mounted
## part, such as a click on a SpinBox arrow, moves it on by one hole.
func _find_edited_seat(comp: ComponentInstance, pos_mm: Vector3, rot_deg: float) -> Dictionary:
	var components: Array[ComponentInstance] = get_placed_components()
	var seat: Dictionary = PinMounting.find_seat(comp, pos_mm, rot_deg, components)
	if not comp.is_mounted() or seat.get("holes", {}) != comp.get_mount()["holes"]:
		return seat
	var step_mm: Vector3 = pos_mm - comp.get_position_mm()
	for axis: int in [Vector3.AXIS_X, Vector3.AXIS_Z]:
		if absf(step_mm[axis]) >= MOUNT_NUDGE_MIN_MM:
			pos_mm[axis] = comp.get_position_mm()[axis] + signf(step_mm[axis]) * ComponentData.MOUNT_PITCH_MM
	return PinMounting.find_seat(comp, pos_mm, rot_deg, components)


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
## The copy is never mounted: that of a mounted part lies on the bench beside the board, and that of a
## board has its solder but none of its mounted parts.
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
	_settle_host(sel)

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
	if sel.is_mounted():
		clamped_mm = _find_spot_beside_board(sel)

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
	copy.get_behavior().apply_snapshot(sel.get_behavior().get_snapshot())
	_record_component_added("Duplicate Component", copy)
	select_component(copy)
	_show_placed(copy)
	return copy


## A free place on the bench next to the board that a part is mounted on: in front of it, else behind or
## beside it. Repeated copies line up instead of piling up.
func _find_spot_beside_board(part: ComponentInstance) -> Vector3:
	var host: ComponentInstance = part.get_mount_host()
	var size_mm: Vector2 = part.get_footprint_mm()
	var host_mm: Vector3 = host.get_position_mm()
	var gap_mm: Vector2 = (
		(host.get_footprint_mm() + size_mm) * 0.5 + Vector2.ONE * (DUPLICATE_GAP_MM + _grid_snap_step_mm)
	)
	var origin_mm: Vector3 = part.get_position_mm()
	var fallback_mm: Vector3 = Vector3.INF
	for side: Vector2 in [Vector2.DOWN, Vector2.UP, Vector2.RIGHT, Vector2.LEFT]:
		for i: int in range(MAX_DUPLICATE_SPOTS):
			# 0, 1, -1, 2, -2 ... steps along the edge
			@warning_ignore("integer_division")
			var step: float = float((i + 1) / 2) * (1.0 if i % 2 == 1 else -1.0)
			var target := Vector2(origin_mm.x, origin_mm.z)
			if side.x == 0.0:
				target.x += step * (size_mm.x + DUPLICATE_GAP_MM)
				target.y = host_mm.z + side.y * gap_mm.y
			else:
				target.x = host_mm.x + side.x * gap_mm.x
				target.y += step * (size_mm.y + DUPLICATE_GAP_MM)
			target = snap_xz_mm(target.x, target.y)
			var spot_mm: Vector3 = WorkbenchBuilder.clamp_to_workbench_mm(target.x, target.y, size_mm)
			if _is_spot_free(spot_mm, size_mm):
				return spot_mm
			if fallback_mm == Vector3.INF:
				fallback_mm = spot_mm
	return fallback_mm


func _is_spot_free(spot_mm: Vector3, size_mm: Vector2) -> bool:
	var area := Rect2(Vector2(spot_mm.x, spot_mm.z) - size_mm * 0.5, size_mm)
	for comp: ComponentInstance in get_placed_components():
		var other_mm: Vector2 = comp.get_footprint_mm()
		var center_mm := Vector2(comp.get_position_mm().x, comp.get_position_mm().z)
		if area.intersects(Rect2(center_mm - other_mm * 0.5, other_mm)):
			return false
	return true


## Rotates the active ghost (in PLACING mode) or selected component (in IDLE / MOVING mode) by 90 deg around Y.
func rotate_active_90(steps: int = 1) -> bool:
	if _simulation_mode:
		return false
	if _mode == Mode.PLACING and _ghost != null:
		if _rotate_held_part(_ghost, steps):
			_ghost_valid = is_placement_valid()
			return true
		_ghost.rotate_90(steps)
		var pos_mm: Vector3 = _ghost.get_position_mm()
		var clamped: Vector3 = WorkbenchBuilder.clamp_to_workbench_mm(
			pos_mm.x, pos_mm.z, _ghost.get_footprint_mm()
		)
		_ghost.set_position_mm(clamped)
		return true

	var sel: ComponentInstance = get_selected_component()
	if _mode == Mode.PANEL_MOVING:
		if _panel_drag.turn(steps):
			panel_mount_dragged.emit(_panel_drag.part)
		return true
	if sel != null and sel.is_on_panel():
		return rotate_panel_part(sel, steps)
	if sel != null and not sel.is_pose_locked():
		if _mode == Mode.MOVING and _rotate_held_part(sel, steps):
			_refresh_part_and_children(sel)
			selected_transform_changed.emit(sel)
			return true
		if _mode == Mode.IDLE and sel.is_mounted():
			return _rotate_mounted_part(sel, steps)
		var before: Array = _get_pose_state(sel)
		sel.rotate_90(steps)
		var pos_mm: Vector3 = sel.get_position_mm()
		var clamped: Vector3 = WorkbenchBuilder.clamp_to_workbench_mm(
			pos_mm.x, pos_mm.z, sel.get_footprint_mm()
		)
		sel.set_position_mm(clamped)
		_refresh_part_and_children(sel)
		if _mode == Mode.IDLE:
			_record_pose_change("Rotate Component", sel.instance_id, before, _get_pose_state(sel))
		selected_transform_changed.emit(sel)
		_emit_context_hint()
		return true

	return false


## Turns the part being placed or moved. Returns false when it is not over a board before or after: then
## it turns in place like any other part.
func _rotate_held_part(comp: ComponentInstance, steps: int) -> bool:
	var was_over: bool = bool(_placement.get("over", false))
	_held_rot_deg = fposmod(_held_rot_deg + 90.0 * steps, 360.0)
	if not was_over and not bool(_find_placement(comp)["over"]):
		return false
	_hold_part(comp)
	return true


## Turns a mounted part and plugs it into the holes it is over then, or leaves it when it does not fit.
func _rotate_mounted_part(comp: ComponentInstance, steps: int) -> bool:
	_settle_host(comp)
	var before: Array = _get_pose_state(comp)
	var seat: Dictionary = PinMounting.find_seat(
		comp, before[0], before[1] + 90.0 * steps, get_placed_components()
	)
	if not bool(seat["over"]) or not bool(seat["ok"]):
		notice_requested.emit(seat.get("reason", tr("The part does not fit here")), true)
		return false
	_set_mount(comp, _placement_to_mount(seat))
	_refresh_part_and_children(comp)
	_record_pose_change("Rotate Component", comp.instance_id, before, _get_pose_state(comp))
	selected_transform_changed.emit(comp)
	_emit_context_hint()
	return true


## Turns a perfboard solder side up, or puts it back. Its wires and mounted parts follow the turning board. This is a view
## change, not an edit: it is allowed while simulating or measuring and adds no Undo entry.
## With `instant` the board does not animate. A board that is drawn inside of an enclosure cannot be turned over.
func set_board_flipped(comp: ComponentInstance, flipped: bool, instant: bool = false) -> bool:
	if comp == null or not is_instance_valid(comp) or _mode != Mode.IDLE:
		return false
	if flipped and comp.is_perfboard() and comp.get_seat_lift_mm() > 0.0:
		notice_requested.emit(tr("The board is in the enclosure. Turn off Seat Circuit in Box to flip it."), true)
		return false
	if flipped and not _panel_board_id.is_empty() and comp.instance_id == _panel_board_id:
		notice_requested.emit(
			tr("Parts are fixed to the enclosure of this board. Take them off or turn off its preview to flip the board."), true
		)
		return false
	if not comp.set_board_flipped(flipped, instant):
		return false
	# Locks the mounted parts now, before the first step of the animation
	_refresh_part_and_children(comp)
	_pending_drag_component = null
	clear_pin_hover()
	board_flip_changed.emit(comp, flipped)
	_emit_context_hint()
	return true


## Draws parts higher than they rest, so that the circuit sits inside of its enclosure: instance ID -> mm. All
## others go back to the bench. A view like the flip of a board: allowed while simulating, without an Undo entry,
## and never part of get_position_mm(). Flipped boards are turned back first. Wires and pin colliders follow at
## once. Returns true when something moved. Callers that own probes refresh them.
func set_seat_lifts_mm(lifts_mm: Dictionary) -> bool:
	var held: ComponentInstance = get_selected_component() if _mode == Mode.MOVING else null
	var changed: Array[ComponentInstance] = []
	for comp: ComponentInstance in get_placed_components():
		var lift_mm: float = lifts_mm.get(comp.instance_id, 0.0)
		# A held part that can be mounted follows the board below it, see _hold_part()
		if lift_mm == comp.get_seat_lift_mm() or comp == held and comp.component_data.is_mountable():
			continue
		if lift_mm > 0.0 and (comp.is_board_flipped() or comp.is_flip_animating()):
			comp.set_board_flipped(false, true)
			board_flip_changed.emit(comp, false)
		comp.set_seat_lift_mm(lift_mm)
		changed.append(comp)
	for comp: ComponentInstance in changed:
		_refresh_wires_for(comp)
	if changed.is_empty():
		return false
	clear_pin_hover()
	_emit_context_hint()
	return true


## Fixes a part to the inside of the lid or a wall of the enclosure, or moves or turns one that is there already.
## PanelMount says what the numbers mean. The part keeps its place on the bench and is drawn at the box while that is
## shown. Where this is not possible a notice says why, and nothing changes. One Undo entry.
func attach_to_panel(comp: ComponentInstance, face: String, u_mm: float, v_mm: float, rot_deg: float = 0.0) -> bool:
	if _simulation_mode or _mode != Mode.IDLE or comp == null or not is_instance_valid(comp) or comp.is_ghost:
		return false
	var reason: String = comp.check_panel_mount(face)
	if not reason.is_empty():
		notice_requested.emit(reason, true)
		return false
	var before: Dictionary = comp.get_panel_mount()
	if not comp.set_panel_mount(face, u_mm, v_mm, rot_deg):
		return false
	_pending_drag_component = null
	_record_panel_mount(tr("Mount to Enclosure Face"), comp, before)
	panel_mount_changed.emit(comp)
	return true


## Takes a part off the enclosure. It is back on the bench exactly where it was. One Undo entry.
func detach_from_panel(comp: ComponentInstance) -> bool:
	if _simulation_mode or _mode != Mode.IDLE or comp == null or not is_instance_valid(comp) or not comp.is_panel_mounted():
		return false
	var before: Dictionary = comp.get_panel_mount()
	_set_panel_mount(comp, PanelMount.NONE)
	_record_panel_mount(tr("Detach from Enclosure"), comp, before)
	return true


## Puts a part on the enclosure, or back on the bench where it was.
func _set_panel_mount(comp: ComponentInstance, state: Dictionary) -> void:
	if comp.get_panel_mount() == state:
		return
	if state["enabled"]:
		comp.set_panel_mount(state["face"], state["u_mm"], state["v_mm"], state["rot_deg"])
	else:
		comp.clear_panel_mount()
		if comp.is_on_panel():
			comp.clear_panel_pose()
			_refresh_wires_for(comp)
			clear_pin_hover()
	panel_mount_changed.emit(comp)
	_emit_context_hint()


## Nothing is recorded when the part is still where it was.
func _record_panel_mount(label: String, comp: ComponentInstance, before: Dictionary) -> void:
	var after: Dictionary = comp.get_panel_mount()
	if after != before:
		_history.push(CommandHistory.make_command(
			label, _apply_panel_mount.bind(comp.instance_id, before), _apply_panel_mount.bind(comp.instance_id, after),
			"", before, after
		))


func _apply_panel_mount(instance_id: String, state: Dictionary) -> void:
	var comp: ComponentInstance = find_placed_component(instance_id)
	if comp != null:
		_set_panel_mount(comp, state)
		select_component(comp)
		selected_transform_changed.emit(comp)


## Draws parts on the lid and the walls of the enclosure around a perfboard: instance ID -> pose in the world. All others
## go back to where they rest. A view like set_seat_lifts_mm(), and wires and pin colliders follow at once too. The board
## is turned back first when it is flipped. Returns true when something moved.
func set_panel_poses(poses: Dictionary, board_id: String) -> bool:
	_panel_board_id = board_id if not poses.is_empty() else ""
	var board: ComponentInstance = find_placed_component(_panel_board_id)
	if board != null and (board.is_board_flipped() or board.is_flip_animating()):
		board.set_board_flipped(false, true)
		board_flip_changed.emit(board, false)
	var held: ComponentInstance = get_selected_component() if _mode == Mode.MOVING else null
	var changed: Array[ComponentInstance] = []
	for comp: ComponentInstance in get_placed_components():
		var before: Transform3D = comp.transform
		var was_on_panel: bool = comp.is_on_panel()
		if not poses.has(comp.instance_id):
			comp.clear_panel_pose()
		elif comp != held:
			comp.set_panel_pose(poses[comp.instance_id])
		if comp.is_on_panel() != was_on_panel or was_on_panel and comp.transform != before:
			changed.append(comp)
	for comp: ComponentInstance in changed:
		_refresh_wires_for(comp)
	if changed.is_empty():
		return false
	clear_pin_hover()
	_emit_context_hint()
	return true


func _on_board_pose_changed(comp: ComponentInstance) -> void:
	_refresh_part_and_children(comp)
	board_pose_changed.emit(comp)


## Flip Board [F]: toggles the selected perfboard, the one that the selected part is mounted on, or the
## one under the cursor while soldering.
## Returns false when there is no such perfboard.
func toggle_selected_board_flip() -> bool:
	var sel: ComponentInstance = get_selected_component()
	if sel == null and _tool == Tool.SOLDER and is_instance_valid(_hovered_pin_component):
		sel = _hovered_pin_component
	if sel != null and sel.is_mounted():
		sel = sel.get_mount_host()
	return sel != null and set_board_flipped(sel, not sel.is_board_flipped())


## Deletes the currently selected component from the workbench, cleanly removing all attached wires
## and resetting selection/Inspector state. Parts mounted on a deleted board drop onto the bench and
## keep their own wires; Undo plugs them back in.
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
	cancel_panel_move()

	if _hovered_pin_component == sel:
		clear_pin_hover()

	# Snapshot the component AND all attached wires BEFORE removal so undo can rebuild them exactly.
	var comp_snap: Dictionary = _snapshot_component(sel)
	var wire_snaps: Array = []
	if _wire_manager != null:
		for wire: WireInstance in _wire_manager.get_wires_for_component(sel.instance_id):
			wire_snaps.append(_snapshot_wire(wire))

	var part_count: int = sel.get_mounted_parts().size()
	_remove_component_internal(sel)
	if part_count > 0:
		notice_requested.emit(tr("Board deleted. Its mounted parts are on the bench: %d") % part_count, false)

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
	_drop_mounted_parts(comp)

	if comp.get_parent() != null:
		comp.get_parent().remove_child(comp)
	comp.queue_free()

	if was_selected:
		selection_changed.emit(null)
	component_removed.emit(removed_id)
	_emit_context_hint()


## Puts the parts of a board that is going away onto the bench right below them.
func _drop_mounted_parts(host: ComponentInstance) -> void:
	for part: ComponentInstance in host.get_mounted_parts():
		part.unmount()
		var pos_mm: Vector3 = part.get_position_mm()
		part.set_position_mm(
			WorkbenchBuilder.clamp_to_workbench_mm(pos_mm.x, pos_mm.z, part.get_footprint_mm())
		)
		_refresh_wires_for(part)


## Undo / redo removal. The snapshot first takes over what changed outside this history, such as a
## board's sketch: bringing the board back must not revert what was typed in the meantime.
func _remove_snapshotted_component(snap: Dictionary) -> void:
	var comp: ComponentInstance = find_placed_component(String(snap["instance_id"]))
	if comp != null:
		comp.get_behavior().update_snapshot(snap["state"] as Dictionary)
		_remove_component_internal(comp)


## Snapshot of a placed component in mm / degrees (exact instance_id, pos_mm, rot_y_deg) with the state
## of its behavior, the holes it is plugged into, and the pose states of the parts plugged into it.
func _snapshot_component(comp: ComponentInstance) -> Dictionary:
	var mounted_parts: Dictionary = {}
	for part: ComponentInstance in comp.get_mounted_parts():
		mounted_parts[part.instance_id] = _get_pose_state(part)
	return {
		"component_id": comp.component_data.id if comp.component_data != null else "",
		"instance_id": comp.instance_id,
		"pos_mm": comp.get_position_mm(),
		"rot_y_deg": comp.get_rotation_deg(),
		"state": comp.get_behavior().get_snapshot(),
		"mount": comp.get_mount(),
		"mounted_parts": mounted_parts,
		"panel_mount": comp.get_panel_mount(),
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
	inst.get_behavior().apply_snapshot(snap["state"] as Dictionary)
	_set_mount(inst, snap["mount"])
	_set_panel_mount(inst, snap["panel_mount"])
	for part_id: String in snap["mounted_parts"]:
		var part: ComponentInstance = find_placed_component(part_id)
		if part != null:
			_set_pose_state(part, snap["mounted_parts"][part_id])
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


## Everything that a move changes, as comparable values for the history: [pos_mm, rot_deg, mount, panel mount].
func _get_pose_state(comp: ComponentInstance) -> Array:
	return [comp.get_position_mm(), comp.get_rotation_deg(), comp.get_mount(), comp.get_panel_mount()]


func _set_pose_state(comp: ComponentInstance, state: Array) -> void:
	# Pulled out first, or the pose would be that of a part riding on a flipped board
	_set_mount(comp, {})
	comp.set_rotation_deg(state[1])
	comp.set_position_mm(state[0])
	_set_mount(comp, state[2])
	_set_panel_mount(comp, state[3])
	_refresh_part_and_children(comp)


func _placement_to_mount(seat: Dictionary) -> Dictionary:
	if not bool(seat["over"]):
		return {}
	return { "host_id": (seat["host"] as ComponentInstance).instance_id, "holes": seat["holes"] }


func _apply_pose(instance_id: String, state: Array) -> void:
	var comp: ComponentInstance = find_placed_component(instance_id)
	if comp == null:
		return
	_set_pose_state(comp, state)
	select_component(comp)
	selected_transform_changed.emit(comp)


## Changes a value that the part's behavior offers, see ComponentBehavior.get_value_spec(). Allowed while
## simulating, unlike most other edits. Rapid changes coalesce into one Undo entry.
func set_component_value(comp: ComponentInstance, key: StringName, value: float) -> bool:
	if comp == null or not is_instance_valid(comp) or comp.is_ghost:
		return false
	var behavior: ComponentBehavior = comp.get_behavior()
	var spec: Dictionary = behavior.get_value_spec(key)
	if spec.is_empty():
		return false
	var before: float = behavior.get_value(key)
	behavior.set_value(key, value)
	var after: float = behavior.get_value(key)
	if CommandHistory.is_same_number(before, after):
		return false
	var is_passing: bool = (
		_simulation_mode and spec.get("keeps_examples", false) and _is_example_open.is_valid() and _is_example_open.call()
	)
	if not is_passing:
		_history.push(CommandHistory.make_command(
			spec["undo_label"],
			_apply_component_value.bind(comp.instance_id, key, before),
			_apply_component_value.bind(comp.instance_id, key, after),
			"" if spec.get("is_toggle", false) else "%s:%s" % [key, comp.instance_id],
			before,
			after
		))
	if spec["changes_circuit"]:
		circuit_value_changed.emit(comp)
	return true


## Sets every byte in the EEPROM of a board back to 255. Not while its sketch runs.
func clear_eeprom(board: ComponentInstance) -> bool:
	if _simulation_mode or board == null or not is_instance_valid(board) or board.is_ghost:
		return false
	var before: Dictionary = board.get_eeprom()
	if before.is_empty():
		return false
	board.set_eeprom({})
	_history.push(CommandHistory.make_command(
		tr("Clear EEPROM"), _apply_eeprom.bind(board.instance_id, before), _apply_eeprom.bind(board.instance_id, {})
	))
	return true


func _apply_eeprom(instance_id: String, bytes: Dictionary) -> void:
	var board: ComponentInstance = find_placed_component(instance_id)
	if board == null:
		return
	board.set_eeprom(bytes)
	select_component(board)


func _apply_component_value(instance_id: String, key: StringName, value: float) -> void:
	var comp: ComponentInstance = find_placed_component(instance_id)
	if comp == null:
		return
	comp.get_behavior().set_value(key, value)
	select_component(comp)
	if comp.get_behavior().get_value_spec(key)["changes_circuit"]:
		circuit_value_changed.emit(comp)


## Flips the on / off value that a click on the part changes, such as the position of a toggle switch.
func toggle_clicked_component(comp: ComponentInstance) -> bool:
	var key: StringName = comp.get_behavior().get_click_toggle()
	return not key.is_empty() and set_component_value(comp, key, 1.0 - comp.get_behavior().get_value(key))


## Turns a potentiometer (0.0-1.0).
func set_wiper_position(comp: ComponentInstance, wiper_position: float) -> bool:
	return set_component_value(comp, PotentiometerBehavior.WIPER, wiper_position)


## Sets what a temperature sensor measures. ComponentInstance.temperature_changed reports it.
func set_temperature_c(comp: ComponentInstance, temperature_c: float) -> bool:
	return set_component_value(comp, TemperatureSensorBehavior.TEMPERATURE, temperature_c)


## Sets how far away the target of a distance sensor is. ComponentInstance.distance_changed reports it.
func set_distance_cm(comp: ComponentInstance, distance_cm: float) -> bool:
	return set_component_value(comp, DistanceSensorBehavior.DISTANCE, distance_cm)


func _record_pose_change(
	label: String,
	instance_id: String,
	before: Array,
	after: Array,
	merge_key: String = ""
) -> void:
	_history.push(CommandHistory.make_command(
		label,
		_apply_pose.bind(instance_id, before),
		_apply_pose.bind(instance_id, after),
		merge_key,
		before,
		after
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
	return cancel_resize() or cancel_panel_move() or stop_stamping()


# ---------------------------------------------------------------------------
# Enclosure: walls by their handles, and parts along its faces
# ---------------------------------------------------------------------------
## Both work only with the Select tool while nothing is measured or simulated.
func can_edit_enclosure() -> bool:
	return (
		_enclosure != null and _gizmo != null and _tool == Tool.SELECT and not _simulation_mode
			and not is_multimeter_active() and not is_clipping_probe()
	)


## The handles are out of the way while something else is dragged.
func _refresh_handles() -> void:
	if _gizmo != null:
		_gizmo.set_active(can_edit_enclosure() and (_mode == Mode.IDLE or _mode == Mode.RESIZING))


## The face whose handle a ray hits, or "". The box, parts and wires in front of a handle win.
func raycast_handle_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> String:
	if not can_edit_enclosure():
		return ""
	var dir: Vector3 = ray_dir.normalized()
	var hit: Dictionary = _gizmo.pick_ray(ray_origin_units, dir)
	var distance_mm: float = hit["distance_mm"]
	if String(hit["face"]).is_empty() or _enclosure.get_blocking_distance_mm(ray_origin_units, dir) < distance_mm:
		return ""
	var part: ComponentInstance = raycast_component_ray(ray_origin_units, dir)
	if part != null:
		var at: Variant = part.get_world_aabb().intersects_ray(ray_origin_units, dir)
		if at != null and Units.to_mm(ray_origin_units.distance_to(at)) < distance_mm:
			return ""
	var wire: WireInstance = raycast_wire_ray(ray_origin_units, dir)
	if wire != null:
		var wire_distance: float = wire.ray_pick_distance(ray_origin_units, dir)
		if wire_distance >= 0.0 and Units.to_mm(wire_distance) < distance_mm:
			return ""
	return hit["face"]


func _raycast_handle_from_screen(screen_pos: Vector2) -> String:
	var ray: Array[Vector3] = _get_screen_ray(screen_pos)
	return raycast_handle_ray(ray[0], ray[1]) if not ray.is_empty() else ""


## [origin, direction] in the world, or [] without a camera.
func _get_screen_ray(screen_pos: Vector2) -> Array[Vector3]:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return []
	var cam: Camera3D = _camera_rig.get_camera()
	return [cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos)]


func _set_handle_hover(face: String) -> void:
	if _gizmo != null and _gizmo.get_hovered_face() != face:
		_gizmo.set_hovered_face(face)
		_emit_context_hint()


## Grabs a handle with a ray of the world.
func start_resize(face: String, ray_origin_units: Vector3, ray_dir: Vector3) -> bool:
	if not can_edit_enclosure() or _mode != Mode.IDLE or not _gizmo.begin_drag(face, ray_origin_units, ray_dir):
		return false
	_pending_drag_component = null
	_empty_press_active = false
	clear_pin_hover()
	_set_enclosure_mode(Mode.RESIZING)
	return true


func resize_to_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> void:
	if _mode == Mode.RESIZING:
		_gizmo.drag_to_ray(ray_origin_units, ray_dir)


func confirm_resize() -> void:
	if _mode == Mode.RESIZING:
		_gizmo.commit_drag()
		_set_enclosure_mode(Mode.IDLE)


## Puts the face back to where it was. Returns false when none is dragged.
func cancel_resize() -> bool:
	if _mode != Mode.RESIZING:
		return false
	_gizmo.cancel_drag()
	_set_enclosure_mode(Mode.IDLE)
	return true


func _set_enclosure_mode(mode: Mode) -> void:
	_mode = mode
	mode_changed.emit(_mode, "")
	_emit_context_hint()


## With the mouse, a part is held where it was pressed. With G it comes to the cursor.
func _start_panel_move(part: ComponentInstance, via_drag: bool) -> bool:
	if not can_edit_enclosure() or _mode != Mode.IDLE or _enclosure.get_layout() == null:
		return false
	clear_pin_hover()
	_panel_drag = PanelDrag.new(part, _enclosure)
	_panel_drag_via_mouse = via_drag
	if via_drag:
		var ray: Array[Vector3] = _get_screen_ray(_pending_drag_start_px)
		if not ray.is_empty():
			_panel_drag.grab(ray[0], ray[1])
	else:
		_panel_drag.grab_middle()
	_set_enclosure_mode(Mode.PANEL_MOVING)
	return true


## Moves the held part to where a ray of the world meets its face.
func move_panel_part_to_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> void:
	if _mode == Mode.PANEL_MOVING and _panel_drag.move_to_ray(ray_origin_units, ray_dir):
		panel_mount_dragged.emit(_panel_drag.part)


func confirm_panel_move() -> void:
	if _mode != Mode.PANEL_MOVING:
		return
	var drag: PanelDrag = _panel_drag
	_end_panel_move()
	var after: Dictionary = drag.part.get_panel_mount()
	if after != drag.before:
		_record_panel_mount(tr("Move on Enclosure"), drag.part, drag.before)
		panel_mount_transform_committed.emit(drag.part.instance_id, drag.before, after)


## Puts the part back to where it was. Returns false when none is dragged.
func cancel_panel_move() -> bool:
	if _mode != Mode.PANEL_MOVING:
		return false
	_panel_drag.restore()
	_end_panel_move()
	return true


func _end_panel_move() -> void:
	var part: ComponentInstance = _panel_drag.part
	_panel_drag = null
	_set_enclosure_mode(Mode.IDLE)
	panel_mount_changed.emit(part)


## Turns a part on the lid or a wall by quarter turns, counter-clockwise from outside. Its opening turns with it.
func rotate_panel_part(part: ComponentInstance, steps: int = 1) -> bool:
	if not can_edit_enclosure() or _mode != Mode.IDLE or part == null or not part.is_on_panel():
		return false
	var before: Dictionary = part.get_panel_mount()
	part.set_panel_mount(before["face"], before["u_mm"], before["v_mm"], before["rot_deg"] + 90.0 * steps)
	panel_mount_changed.emit(part)
	var after: Dictionary = part.get_panel_mount()
	if after != before:
		_record_panel_mount(tr("Rotate on Enclosure"), part, before)
		panel_mount_transform_committed.emit(part.instance_id, before, after)
	return true


# ---------------------------------------------------------------------------
# Enclosure: Stamp Mode
# ---------------------------------------------------------------------------
## Lets the user click openings into the box. `template` is a cutout of EnclosureCutouts without ID, face and place. While
## stamping, another template only changes the shape. Switches to the Select tool. False when there is no box to click on.
func start_stamping(template: Dictionary) -> bool:
	if template.is_empty() or _simulation_mode or not _input_enabled or _enclosure == null:
		return false
	if _enclosure.get_mode() == EnclosurePreview.Mode.OFF or _enclosure.get_layout() == null:
		return false
	if _mode != Mode.STAMPING:
		_cancel_all_active_operations()
		set_tool(Tool.SELECT)
		deselect_component()
		deselect_wire()
		clear_pin_hover()
		_set_handle_hover("")
		_set_control_hint("")
		_pending_drag_component = null
		_empty_press_active = false
		_stamp = CutoutStamp.new(_enclosure)
		_enclosure.add_child(_stamp)
		_set_enclosure_mode(Mode.STAMPING)
		stamping_changed.emit(true)
	_stamp.set_template(template)
	return true


## Returns false when Stamp Mode was not active.
func stop_stamping() -> bool:
	if _mode != Mode.STAMPING:
		return false
	_enclosure.remove_child(_stamp)
	_stamp.queue_free()
	_stamp = null
	_set_enclosure_mode(Mode.IDLE)
	stamping_changed.emit(false)
	return true


func is_stamping() -> bool:
	return _mode == Mode.STAMPING


## The opening under the cursor while stamping, else null.
func get_stamp() -> CutoutStamp:
	return _stamp


func _get_stamp_template() -> Dictionary:
	return _stamp.get_template() if _stamp != null else {}


## The box changed. Without one there is nothing to stamp on.
func refresh_stamp() -> void:
	if _mode != Mode.STAMPING:
		return
	if _enclosure.get_mode() == EnclosurePreview.Mode.OFF or _enclosure.get_layout() == null:
		stop_stamping()
	else:
		_stamp.refresh()


func move_stamp_to_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> void:
	if _mode == Mode.STAMPING:
		_stamp.move_to_ray(ray_origin_units, ray_dir)


## Adds the opening that is shown. Where it does not fit a notice says why. False when nothing was added.
func confirm_stamp() -> bool:
	if _mode != Mode.STAMPING or not _stamp.is_on_face():
		return false
	if not _stamp.is_valid():
		notice_requested.emit(_stamp.get_reason(), true)
		return false
	_play_sound(SoundEffects.Sound.CLICK)
	cutout_stamped.emit(_stamp.get_cutout())
	return true


## Beside the box the mouse still turns the camera. Clicks on it are for the stamp.
func _handle_stamping_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var ray: Array[Vector3] = _get_screen_ray((event as InputEventMouseMotion).position)
		if not ray.is_empty():
			move_stamp_to_ray(ray[0], ray[1])
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			stop_stamping()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT and not mb.shift_pressed:
			var ray: Array[Vector3] = _get_screen_ray(mb.position)
			if not ray.is_empty():
				move_stamp_to_ray(ray[0], ray[1])
			if _stamp.is_on_face():
				confirm_stamp()
				get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if key.pressed and not key.echo and _handle_tool_key(key):
			get_viewport().set_input_as_handled()


## The part on the lid or a wall that is under the cursor, or null.
func _get_hovered_panel_part() -> ComponentInstance:
	if _cursor_px == Vector2.INF:
		return null
	var part: ComponentInstance = raycast_interactive_from_screen(_cursor_px).get("component_instance", null)
	return part if part != null and part.is_on_panel() else null


## Everything but the wheel belongs to the drag, so the camera does not turn meanwhile.
func _handle_enclosure_drag_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var ray: Array[Vector3] = _get_screen_ray((event as InputEventMouseMotion).position)
		if not ray.is_empty():
			resize_to_ray(ray[0], ray[1])
			move_panel_part_to_ray(ray[0], ray[1])
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] or not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			cancel_active_operation()
		elif mb.button_index == MOUSE_BUTTON_LEFT and not _panel_drag_via_mouse:
			confirm_panel_move()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		var is_plain: bool = not key.ctrl_pressed and not key.alt_pressed and not key.meta_pressed
		if key.pressed and not key.echo and is_plain and (key.physical_keycode == KEY_R or key.keycode == KEY_R):
			if _mode == Mode.PANEL_MOVING:
				rotate_active_90(1)
			get_viewport().set_input_as_handled()


## Projects a screen point through the active camera onto the workbench/ESD mat surface.
func raycast_workbench_from_screen(screen_pos: Vector2) -> Dictionary:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return { "hit": false, "pos_mm": Vector3.ZERO, "on_esd_mat": false }
	var cam: Camera3D = _camera_rig.get_camera()
	var origin: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	return raycast_workbench_ray(origin, dir)


## Like raycast_workbench_from_screen(), but a through-hole part being placed or moved is held over the
## top face of a board under the cursor. Otherwise it would sit beside the holes the user points at.
func _raycast_held_part_from_screen(screen_pos: Vector2) -> Dictionary:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return raycast_workbench_from_screen(screen_pos)
	var cam: Camera3D = _camera_rig.get_camera()
	return raycast_held_part_ray(cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos))


func raycast_held_part_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	var held: ComponentInstance = _ghost if _mode == Mode.PLACING else get_selected_component()
	if held != null and held.component_data.is_mountable():
		var best_distance: float = INF
		var best_mm: Vector3 = Vector3.ZERO
		for board: ComponentInstance in get_placed_components():
			if not board.has_pin_grid():
				continue
			var face: Dictionary = (board.get_behavior() as PinGridBehavior).intersect_face(
				ray_origin_units, ray_dir
			)
			if not bool(face["hit"]) or float(face["distance"]) >= best_distance:
				continue
			var board_mm: Vector3 = face["board_mm"]
			var half_mm: Vector3 = board.component_data.dimensions_mm * 0.5
			if absf(board_mm.x) <= half_mm.x and absf(board_mm.z) <= half_mm.z:
				best_distance = face["distance"]
				best_mm = Units.to_mm_v3(ray_origin_units + ray_dir.normalized() * best_distance)
		if best_distance < INF:
			return {
				"hit": true, "pos_mm": best_mm,
				"on_esd_mat": WorkbenchBuilder.is_on_esd_mat(best_mm.x, best_mm.z),
			}
	return raycast_workbench_ray(ray_origin_units, ray_dir)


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
		if not _hangs_below(pin_hit["component_instance"], pad_hit["component_instance"]):
			return pin_hit
	return pad_hit


func _raycast_perfboard_pads(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	return _raycast_grid_boards(ray_origin_units, ray_dir, &"pick_perfboard_pad")


## True for a part mounted on this board while the board is flipped. It is below the solder side then, so
## neither its body nor its pins may ever cover a pad.
static func _hangs_below(part: ComponentInstance, board: ComponentInstance) -> bool:
	return part != board and board.is_board_flipped() and part.get_mount_host() == board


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
		var board: ComponentInstance = best["component_instance"]
		if front != null and front != board and not _hangs_below(front, board):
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


## Priority raycast along a 3D ray: Layer 3 (pins) takes precedence over Layer 2 (components). Only a part on the lid or a
## wall of the enclosure covers the pins of the circuit behind it.
func raycast_interactive_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	var pin_hit: Dictionary = raycast_pin_ray(ray_origin_units, ray_dir)
	if bool(pin_hit.get("hit", false)):
		var front: ComponentInstance = _raycast_panel_part_before(ray_origin_units, ray_dir, pin_hit["distance"])
		if front != null and front != pin_hit["component_instance"]:
			return { "hit_type": "component", "component_instance": front, "pin_id": "", "pin_type": "" }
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


## The part on the lid or a wall that a ray hits before `distance`, in Godot units, or null.
func _raycast_panel_part_before(ray_origin_units: Vector3, ray_dir: Vector3, distance: float) -> ComponentInstance:
	var part: ComponentInstance = raycast_component_ray(ray_origin_units, ray_dir)
	if part == null or not part.is_on_panel():
		return null
	var at: Variant = part.get_world_aabb().intersects_ray(ray_origin_units, ray_dir)
	return part if at != null and ray_origin_units.distance_to(at) < distance else null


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
			_set_control_hint("")
			_set_handle_hover("")
		elif _mode == Mode.IDLE:
			var vp: Viewport = get_viewport()
			if vp != null and vp.gui_get_hovered_control() != null:
				clear_pin_hover()
				_set_control_hint("")
				_set_handle_hover("")
				_cursor_px = Vector2.INF
		elif _mode == Mode.STAMPING and get_viewport().gui_get_hovered_control() != null:
			_stamp.leave()

	# Ensure drag states always release cleanly even if mouse is released over HUD controls.
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			_release_onboard_button()
			if _mode == Mode.PLACING and _placing_from_drag:
				_placing_from_drag = false
				if _ghost_valid:
					confirm_placement()
					get_viewport().set_input_as_handled()
				else:
					if not is_placement_valid():
						_notify_invalid_placement()
					cancel_placement()
			elif _mode == Mode.MOVING and _moving_via_drag:
				confirm_move()
			elif _mode == Mode.RESIZING:
				confirm_resize()
			elif _mode == Mode.PANEL_MOVING and _panel_drag_via_mouse:
				confirm_panel_move()
			else:
				if _empty_press_active:
					_empty_press_active = false
					if mb.position.distance_to(_empty_press_start_px) < DRAG_THRESHOLD_PX:
						deselect_component()
						deselect_wire()
				_pending_drag_component = null


func _notification(what: int) -> void:
	# The release of a mouse button is lost when the window loses the focus
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_onboard_button()
		confirm_resize()
		if _panel_drag_via_mouse:
			confirm_panel_move()
	elif what == NOTIFICATION_TRANSLATION_CHANGED and is_inside_tree():
		_emit_context_hint()


## The button or jumper under a world-space ray that can be used now, as ComponentInstance.
## pick_onboard_control() returns it plus "component_instance", or { "hit": false }. Pins, parts and, while
## editing, wires in front of it win. Buttons work only while simulating, jumpers always.
func raycast_onboard_control_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	var best: Dictionary = { "hit": false, "distance": INF }
	for comp: ComponentInstance in get_placed_components():
		var hit: Dictionary = comp.pick_onboard_control(ray_origin_units, ray_dir)
		if bool(hit["hit"]) and float(hit["distance"]) < float(best["distance"]):
			best = hit
			best["component_instance"] = comp
	if not bool(best["hit"]) or not (_simulation_mode or bool(best.get("is_toggle", false))):
		return { "hit": false }
	var front: ComponentInstance = raycast_component_ray(ray_origin_units, ray_dir)
	if front != null and front != best["component_instance"]:
		return { "hit": false }
	var pin: Dictionary = raycast_pin_ray(ray_origin_units, ray_dir)
	if bool(pin["hit"]) and float(pin["distance"]) < float(best["distance"]):
		return { "hit": false }
	if not _simulation_mode:
		var wire: WireInstance = raycast_wire_ray(ray_origin_units, ray_dir)
		if wire != null and wire.ray_pick_distance(ray_origin_units, ray_dir) < float(best["distance"]):
			return { "hit": false }
	return best


func raycast_onboard_control_from_screen(screen_pos: Vector2) -> Dictionary:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return { "hit": false }
	var cam: Camera3D = _camera_rig.get_camera()
	return raycast_onboard_control_ray(cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos))


## Slides the jumper or presses the button under the cursor. Returns false when there is none.
func _click_onboard_control(screen_pos: Vector2) -> bool:
	var control: Dictionary = raycast_onboard_control_from_screen(screen_pos)
	if not bool(control["hit"]):
		return false
	var comp: ComponentInstance = control["component_instance"]
	if bool(control.get("is_toggle", false)):
		select_component(comp)
		_play_sound(SoundEffects.Sound.CLICK)
		set_component_value(comp, control["id"], 1.0 - comp.get_behavior().get_value(control["id"]))
		_update_control_hint(screen_pos)
	elif bool(control.get("is_trigger", false)):
		select_component(comp)
		_play_sound(SoundEffects.Sound.CLICK)
		onboard_trigger_clicked.emit(comp, control["id"])
	else:
		_held_button = [comp, control["id"]]
		_play_sound(SoundEffects.Sound.CLICK)
		onboard_button_changed.emit(comp, control["id"], true)
	return true


func _release_onboard_button() -> void:
	if _held_button.is_empty():
		return
	var held: Array = _held_button
	_held_button = []
	if is_instance_valid(held[0]):
		onboard_button_changed.emit(held[0], held[1], false)


func _update_control_hint(screen_pos: Vector2) -> void:
	_set_control_hint(raycast_onboard_control_from_screen(screen_pos).get("hint", ""))


func _set_control_hint(hint: String) -> void:
	if hint != _control_hint:
		_control_hint = hint
		_emit_context_hint()


func _unhandled_input(event: InputEvent) -> void:
	if not _input_enabled:
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		# Clicking on the 3D viewport releases focus from Inspector SpinBox / LineEdit cleanly.
		if _is_text_input_focused(true):
			get_viewport().gui_release_focus()
	elif _is_text_input_focused() and not (_mode == Mode.STAMPING and event is InputEventMouseMotion):
		return

	# Handle Esc to cancel active placement or move before Workshop opens pause
	if event.is_action_pressed("menu_back"):
		if cancel_active_operation() or cancel_oscilloscope_step() or cancel_multimeter_step() or exit_solder_tool():
			get_viewport().set_input_as_handled()
		return

	# The instruments work with the simulation on or off, so they are handled before the edit lock.
	if is_clipping_probe():
		if _handle_clipping_input(event):
			get_viewport().set_input_as_handled()
			return
	elif is_multimeter_active() and _handle_multimeter_input(event):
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
		Mode.RESIZING, Mode.PANEL_MOVING:
			_handle_enclosure_drag_input(event)
		Mode.STAMPING:
			_handle_stamping_input(event)
		Mode.IDLE:
			_handle_idle_input(event)


func _handle_placing_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		var hit: Dictionary = _raycast_held_part_from_screen(motion.position)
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
				var hit: Dictionary = _raycast_held_part_from_screen(mb.position)
				if bool(hit.get("hit", false)):
					_update_ghost_to_mm(hit.get("pos_mm", Vector3.ZERO) as Vector3, true)
				if _ghost_valid:
					confirm_placement()
				elif not is_placement_valid():
					_notify_invalid_placement()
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
		var hit: Dictionary = _raycast_held_part_from_screen(motion.position)
		if bool(hit.get("hit", false)):
			move_selected_to_mm(hit.get("pos_mm", Vector3.ZERO) as Vector3)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT and not _moving_via_drag:
				if is_placement_valid():
					confirm_move()
				else:
					_notify_invalid_placement()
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
	if finish_solder_stroke(board, target["pad_id"]) and not board.is_board_flipped() and board.get_seat_lift_mm() <= 0.0:
		notice_requested.emit(tr(SOLDER_FLIP_TIP), false)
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
		if _held_button.is_empty():
			_update_control_hint(motion.position)
		# Intentionally do NOT consume motion so Orbit camera drag/pan works seamlessly.
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if _handle_potentiometer_input(mb) or _handle_rotary_encoder_input(mb):
			get_viewport().set_input_as_handled()
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not mb.shift_pressed:
			if _click_onboard_control(mb.position):
				get_viewport().set_input_as_handled()
				return
			# Selecting changes nothing on the bench, but brings up the live Inspector controls. This comes
			# before the buttons, whose pins can be hit through the part in front of them.
			var live_comp: ComponentInstance = pick_live_component_from_screen(mb.position)
			if live_comp != null:
				select_component(live_comp)
				if not live_comp.get_behavior().get_click_toggle().is_empty():
					interactive_component_clicked.emit(live_comp)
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


## LMB on a pin clips the chosen probe of the oscilloscope, RMB puts the tool away. Everything else falls through, as with the
## multimeter.
func _handle_clipping_input(event: InputEvent) -> bool:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.shift_pressed:
		return false
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		return cancel_oscilloscope_step()
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return false
	var pin_hit: Dictionary = raycast_pin_from_screen(mb.position)
	if not bool(pin_hit.get("hit", false)):
		return false
	var was_placed: bool = _oscilloscope.place_probe(
		pin_hit.get("component_instance", null) as ComponentInstance, String(pin_hit.get("pin_id", ""))
	)
	_refresh_handles()
	_emit_context_hint()
	return was_placed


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


## LMB / RMB on a rotary encoder steps CW (+1) / CCW (-1) and Shift+Scroll steps ±1 while simulating.
## Plain mouse wheel is NEVER consumed so Orbit camera zoom stays untouched.
func _handle_rotary_encoder_input(mb: InputEventMouseButton) -> bool:
	if not mb.pressed:
		return false
	var step: int = 0
	if mb.shift_pressed:
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_RIGHT:
				step = 1
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT:
				step = -1
	else:
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				step = 1
			MOUSE_BUTTON_RIGHT:
				step = -1
	if step == 0:
		return false
	var enc: ComponentInstance = pick_rotary_encoder_from_screen(mb.position)
	if enc == null:
		return false
	select_component(enc)
	_play_sound(SoundEffects.Sound.CLICK)
	live_inputs_requested.emit(enc, { RotaryEncoderBehavior.STEP_INPUT: float(step) })
	return true


func pick_rotary_encoder_from_screen(screen_pos: Vector2) -> ComponentInstance:
	if _camera_rig == null or _camera_rig.get_camera() == null:
		return null
	var cam: Camera3D = _camera_rig.get_camera()
	var comp: ComponentInstance = _pick_component_or_pin_ray(
		cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos)
	)
	return comp if comp != null and comp.is_rotary_encoder() else null


## The part with live controls or readings under a screen point that can be selected while simulating, or null.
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
	return not comp.is_ghost and comp.get_behavior().is_live_selectable()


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
	if is_multimeter_active() or is_clipping_probe():
		# Measuring never selects, drags or edits parts. Tool keys leave the instrument.
		if event is InputEventMouseMotion:
			update_pin_hover_from_screen((event as InputEventMouseMotion).position)
		elif event is InputEventKey:
			var tool_key: InputEventKey = event as InputEventKey
			if tool_key.pressed and not tool_key.echo and _handle_tool_key(tool_key):
				get_viewport().set_input_as_handled()
		return
	# With all its probes in place, the oscilloscope leaves the bench to the Select tool
	if _tool != Tool.SELECT and not _is_scope_active and (event is InputEventMouseButton or event is InputEventMouseMotion):
		if _tool == Tool.WIRE:
			_handle_wire_tool_input(event)
		else:
			_handle_solder_tool_input(event)
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not mb.shift_pressed:
			var face: String = _raycast_handle_from_screen(mb.position)
			if not face.is_empty():
				var ray: Array[Vector3] = _get_screen_ray(mb.position)
				start_resize(face, ray[0], ray[1])
				get_viewport().set_input_as_handled()
				return
			if _click_onboard_control(mb.position):
				get_viewport().set_input_as_handled()
				return
			var hit: Dictionary = raycast_interactive_from_screen(mb.position)
			if String(hit.get("hit_type", "none")) != "pin":
				var wire_hit: WireInstance = raycast_wire_from_screen(mb.position)
				if wire_hit != null:
					var ray: Array[Vector3] = _get_screen_ray(mb.position)
					if _raycast_panel_part_before(ray[0], ray[1], wire_hit.ray_pick_distance(ray[0], ray[1])) != null:
						wire_hit = null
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
				if start_move_selected(true) and _mode == Mode.PANEL_MOVING:
					_handle_enclosure_drag_input(motion)
				get_viewport().set_input_as_handled()
		else:
			_cursor_px = motion.position
			# A held button turns the camera
			var is_free: bool = motion.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT) == 0
			_set_handle_hover(_raycast_handle_from_screen(motion.position) if is_free else "")
			if _gizmo != null and not _gizmo.get_hovered_face().is_empty():
				clear_pin_hover()
				_set_control_hint("")
				return
			update_pin_hover_from_screen(motion.position)
			_update_control_hint(motion.position)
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
			if code == KEY_R and rotate_panel_part(_get_hovered_panel_part()):
				get_viewport().set_input_as_handled()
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
	_held_mm = raw_mm
	_hold_part(_ghost)
	_ghost_valid = valid and is_placement_valid()
	_ghost.set_ghost_valid(_ghost_valid)


func _clear_ghost() -> void:
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null
	_placement = {}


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
	if is_clipping_probe():
		return tr("LMB Clip %s · RMB Done · O Close") % Oscilloscope.PROBE_NAMES[_oscilloscope.get_target()]
	if is_multimeter_active():
		return tr("LMB Probe · RMB Clear · M Exit")
	if not _control_hint.is_empty() and _mode == Mode.IDLE and (_simulation_mode or _tool == Tool.SELECT):
		return _control_hint
	if _simulation_mode:
		return tr("Click Parts · P Stop")
	if _mode == Mode.PLACING and _ghost != null and _ghost.component_data != null:
		return tr("LMB Place · R Rotate · RMB Cancel")
	if _mode == Mode.MOVING:
		return tr("Release Drop · R Rotate · RMB Cancel")
	if _mode == Mode.RESIZING:
		return tr("Release Set · RMB Cancel")
	if _mode == Mode.PANEL_MOVING:
		return tr("Release Drop · R Rotate · RMB Cancel") if _panel_drag_via_mouse else tr("LMB Drop · R Rotate · RMB Cancel")
	if _mode == Mode.STAMPING:
		return tr("LMB Stamp Opening · RMB Exit")
	if _tool == Tool.WIRE and not _is_scope_active:
		if is_wire_in_progress():
			return tr("From %s · LMB Connect · RMB Cancel") % _wire_manager.get_preview_pin_id()
		return tr("LMB Connect · RMB Cancel")
	if _tool == Tool.SOLDER:
		return _get_solder_hint()
	if _gizmo != null and not _gizmo.get_hovered_face().is_empty():
		return tr("Drag Resize Enclosure")
	if get_selected_wire() != null:
		return tr("Del Delete · 2 Wire Tool")
	var sel: ComponentInstance = get_selected_component()
	if sel == null:
		return ""
	if sel.is_on_panel():
		return tr("Drag Move · R Rotate · Del Delete")
	if sel.is_pose_locked():
		return tr("F Flip Back · 3 Solder · Del Delete")
	if sel.is_perfboard() and sel.get_seat_lift_mm() <= 0.0:
		return tr("Drag Move · R Rotate · F Flip")
	return tr("Drag Move · R Rotate · Del Delete")


func _get_solder_hint() -> String:
	if is_solder_bridge_in_progress():
		return tr("From %s · Release Solder/Bus · RMB Cancel") % _solder_start_pad
	if not _hovered_bridge.is_empty():
		return tr("RMB Remove Bridge · Shift+RMB Remove Bus")
	if (
		is_instance_valid(_hovered_pin_component) and _hovered_pin_component.is_perfboard()
		and _hovered_pin_component.get_solder().is_pad_soldered(_hovered_pin_id)
	):
		return tr("Drag Bus · RMB Remove · Shift+RMB Remove Bus")
	return tr("LMB Solder/Bus · RMB Remove · F Flip")
