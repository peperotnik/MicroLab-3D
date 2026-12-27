class_name InspectorToggleSection
extends InspectorEditSection
## An Inspector switch for an on / off value of a part, such as USB Power.

var button: CheckButton


func _init(value_key: StringName, section: VBoxContainer, check_button: CheckButton) -> void:
	key = value_key
	row = section
	button = check_button
	button.toggled.connect(func(is_on: bool) -> void: _edit(float(is_on)))


func _show_value(behavior: ComponentBehavior, _spec: Dictionary) -> void:
	button.set_pressed_no_signal(behavior.get_value(key) >= 0.5)
