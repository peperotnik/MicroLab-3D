class_name InspectorEditSection
extends RefCounted
## A part of the Inspector that edits one value of a part, see ComponentBehavior.get_value_spec(). It hides
## for parts without the value. Subclasses add the control.

## The user changed the value.
signal edited(key: StringName, value: float)
## An edit is complete, so that the next one becomes an Undo step of its own.
signal edit_finished

var key: StringName
var row: VBoxContainer

var _updating: bool = false


## Shows the value of a part. Changing the control here does not count as an edit.
func refresh(behavior: ComponentBehavior) -> void:
	var spec: Dictionary = behavior.get_value_spec(key)
	row.visible = not spec.is_empty()
	if spec.is_empty():
		return
	_updating = true
	_show_value(behavior, spec)
	_updating = false


func _show_value(_behavior: ComponentBehavior, _spec: Dictionary) -> void:
	pass


func _edit(value: float) -> void:
	if not _updating:
		edited.emit(key, value)
