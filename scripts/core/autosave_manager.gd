class_name AutosaveManager
extends Node
## Saves the project some time after its last change. It knows when, not what: `save_fn` writes the file, `is_busy_fn` says that
## something is being dragged, and nothing is ever written during that.
##
## Only a project that has a file is saved, see bind_project(). A workshop that was opened without one, as in tests, stays as
## it is until it is saved by hand.

## One of the STATE_ constants.
signal autosave_state_changed(state: String)

## Nothing has changed since the project was opened, or it has no file.
const STATE_IDLE: String = "idle"
const STATE_DIRTY: String = "dirty"
const STATE_SAVING: String = "saving"
const STATE_SAVED: String = "saved"
## Still not saved. It is tried again after RETRY_SEC, and after every change.
const STATE_ERROR: String = "error"

const DELAY_SEC: float = 2.0
const RETRY_SEC: float = 10.0

## Writes the project and returns { "ok": bool, "error": String }.
var save_fn: Callable
## Returns true while the user is dragging something.
var is_busy_fn: Callable

var _path: String = ""
var _state: String = STATE_IDLE
var _is_dirty: bool = false
var _wait_sec: float = 0.0
var _error: String = ""


func _init() -> void:
	name = "AutosaveManager"
	set_process(false)


func _process(delta: float) -> void:
	_wait_sec -= delta
	if _wait_sec <= 0.0 and not is_busy():
		flush()


## The file that the project belongs to from now on, or "" for none. The project has to be the same as the file.
func bind_project(path: String) -> void:
	_path = path
	_settle(STATE_IDLE)


## The project goes on in another file, for example in the copy of an example. For `save_fn`.
func move_project(path: String) -> void:
	_path = path


func is_bound() -> bool:
	return not _path.is_empty()


## A built-in example is bound to its own file, which is only read. The first change makes a copy of it.
func get_project_path() -> String:
	return _path


func get_state() -> String:
	return _state


## Why the last save did not work, or "".
func get_error() -> String:
	return _error


func has_unsaved_changes() -> bool:
	return _is_dirty


func is_busy() -> bool:
	return is_busy_fn.is_valid() and is_busy_fn.call()


## Something was changed. Each change starts the waiting time again.
func mark_dirty() -> void:
	if not is_bound():
		return
	_is_dirty = true
	_wait_sec = DELAY_SEC
	set_process(true)
	_set_state(STATE_DIRTY)


## Saves as soon as nothing is being dragged, also without a change.
func save_soon() -> void:
	mark_dirty()
	_wait_sec = 0.0


## Saves now if anything has changed. True when everything is in the file afterwards. It does not look at is_busy().
func flush() -> bool:
	return save_now() if _is_dirty else true


## The same without a change.
func save_now() -> bool:
	if not is_bound():
		return false
	_set_state(STATE_SAVING)
	var result: Dictionary = save_fn.call()
	if result["ok"]:
		_settle(STATE_SAVED)
		return true
	_error = result["error"]
	_is_dirty = true
	_wait_sec = RETRY_SEC
	set_process(true)
	_set_state(STATE_ERROR)
	return false


func _settle(state: String) -> void:
	_is_dirty = false
	_error = ""
	set_process(false)
	_set_state(state)


func _set_state(state: String) -> void:
	if state != _state:
		_state = state
		autosave_state_changed.emit(state)
