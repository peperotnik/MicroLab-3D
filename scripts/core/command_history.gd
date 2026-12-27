class_name CommandHistory
extends RefCounted
## Undo / Redo stack implementing the Command pattern.
##
## Commands are recorded AFTER the edit was applied (the live edit already happened), so the history
## never re-executes the original action; it only calls `undo()` / `redo()` on the stored command.
## Commands must only reference workbench objects by stable String IDs (never by Node), because
## undo/redo frees and re-creates component and wire nodes.
##
## All spatial data stored in command snapshots is in millimeters (mm) / degrees; this class itself
## is unit-agnostic.
##
## Coalescing: a command with a non-empty `merge_key` is merged into the previous command when it
## has the same key, the previous command is still "open" (no undo/redo/seal/clear since), and the
## previous edit happened within `coalesce_window_msec`. This turns rapid SpinBox / color-picker
## edits into a single undo entry.

signal history_changed

## Numbers that differ by less than this share are the same.
const SAME_SHARE: float = 0.000001
const DEFAULT_MAX_ENTRIES: int = 100
const DEFAULT_COALESCE_WINDOW_MSEC: int = 800
## Everything about the printed box. Only these can be undone inside of the Enclosure Studio, where the bench is out of sight.
const SCOPE_ENCLOSURE: StringName = &"enclosure"

var max_entries: int = DEFAULT_MAX_ENTRIES
var coalesce_window_msec: int = DEFAULT_COALESCE_WINDOW_MSEC
## Time source in milliseconds (overridable so tests can control coalescing deterministically).
var clock: Callable = Callable(Time, "get_ticks_msec")

var _undo_stack: Array[Command] = []
var _redo_stack: Array[Command] = []
var _merge_open: bool = false
var _last_edit_msec: int = 0
var _applying: bool = false


## A single undoable action. `undo_fn` / `redo_fn` are zero-argument Callables.
class Command:
	extends RefCounted

	var label: String = ""
	## What the command belongs to, such as SCOPE_ENCLOSURE, or "".
	var scope: StringName = &""
	var merge_key: String = ""
	## Optional comparable snapshots (floats, Vector3, Color, Array...) used to detect no-op edits.
	var state_before: Variant = null
	var state_after: Variant = null
	var undo_fn: Callable
	var redo_fn: Callable

	func undo() -> void:
		if undo_fn.is_valid():
			undo_fn.call()

	func redo() -> void:
		if redo_fn.is_valid():
			redo_fn.call()

	func can_merge(other: Command) -> bool:
		return not merge_key.is_empty() and merge_key == other.merge_key

	## Absorbs `other` (a later edit with the same key): keeps our undo, adopts its redo/state.
	func merge(other: Command) -> void:
		redo_fn = other.redo_fn
		state_after = other.state_after

	## True when the command has comparable snapshots and nothing actually changed.
	func is_noop() -> bool:
		if state_before == null and state_after == null:
			return false
		return CommandHistory.states_equal(state_before, state_after)


static func make_command(
	label: String,
	undo_fn: Callable,
	redo_fn: Callable,
	merge_key: String = "",
	state_before: Variant = null,
	state_after: Variant = null
) -> Command:
	var cmd := Command.new()
	cmd.label = label
	cmd.undo_fn = undo_fn
	cmd.redo_fn = redo_fn
	cmd.merge_key = merge_key
	cmd.state_before = state_before
	cmd.state_after = state_after
	return cmd


## Like is_equal_approx(), which takes all numbers below 0.00001 for the same. A capacitor of 100 nF is one of them.
static func is_same_number(a: float, b: float) -> bool:
	return absf(a - b) <= SAME_SHARE * maxf(absf(a), absf(b))


## Approximate structural equality for command state snapshots.
static func states_equal(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	match typeof(a):
		TYPE_FLOAT:
			return is_same_number(a as float, b as float)
		TYPE_VECTOR3:
			return (a as Vector3).is_equal_approx(b as Vector3)
		TYPE_COLOR:
			return (a as Color).is_equal_approx(b as Color)
		TYPE_ARRAY:
			var arr_a: Array = a as Array
			var arr_b: Array = b as Array
			if arr_a.size() != arr_b.size():
				return false
			for i: int in arr_a.size():
				if not states_equal(arr_a[i], arr_b[i]):
					return false
			return true
		_:
			return a == b


func can_undo() -> bool:
	return not _undo_stack.is_empty()


func can_redo() -> bool:
	return not _redo_stack.is_empty()


func get_undo_count() -> int:
	return _undo_stack.size()


func get_redo_count() -> int:
	return _redo_stack.size()


## Label of the action `undo()` would revert ("" when empty).
func get_undo_label() -> String:
	return _undo_stack.back().label if not _undo_stack.is_empty() else ""


## Label of the action `redo()` would re-apply ("" when empty).
func get_redo_label() -> String:
	return _redo_stack.back().label if not _redo_stack.is_empty() else ""


## Scope of the action `undo()` would revert.
func get_undo_scope() -> StringName:
	return _undo_stack.back().scope if not _undo_stack.is_empty() else &""


func get_redo_scope() -> StringName:
	return _redo_stack.back().scope if not _redo_stack.is_empty() else &""


## True while an undo/redo callback is running (pushes are ignored in that window).
func is_applying() -> bool:
	return _applying


## Records an already-applied command. Returns false when ignored (no-op or mid-undo/redo).
func push(cmd: Command) -> bool:
	if cmd == null or _applying:
		return false
	if cmd.is_noop():
		return false

	var now: int = int(clock.call())
	if (
		_merge_open
		and not _undo_stack.is_empty()
		and now - _last_edit_msec <= coalesce_window_msec
		and _undo_stack.back().can_merge(cmd)
	):
		var top: Command = _undo_stack.back()
		top.merge(cmd)
		_last_edit_msec = now
		if top.is_noop():
			_undo_stack.pop_back()
			_merge_open = false
		history_changed.emit()
		return true

	_undo_stack.append(cmd)
	_redo_stack.clear()
	while _undo_stack.size() > max_entries:
		_undo_stack.pop_front()
	_merge_open = not cmd.merge_key.is_empty()
	_last_edit_msec = now
	history_changed.emit()
	return true


## Ends the current coalescing run (e.g. SpinBox focus lost / Enter / color popup closed).
func seal() -> void:
	_merge_open = false


func undo() -> bool:
	if _undo_stack.is_empty() or _applying:
		return false
	var cmd: Command = _undo_stack.pop_back()
	_merge_open = false
	_applying = true
	cmd.undo()
	_applying = false
	_redo_stack.append(cmd)
	history_changed.emit()
	return true


func redo() -> bool:
	if _redo_stack.is_empty() or _applying:
		return false
	var cmd: Command = _redo_stack.pop_back()
	_merge_open = false
	_applying = true
	cmd.redo()
	_applying = false
	_undo_stack.append(cmd)
	history_changed.emit()
	return true


func clear() -> void:
	var had_entries: bool = not _undo_stack.is_empty() or not _redo_stack.is_empty()
	_undo_stack.clear()
	_redo_stack.clear()
	_merge_open = false
	if had_entries:
		history_changed.emit()
