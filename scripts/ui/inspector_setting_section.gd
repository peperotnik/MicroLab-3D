class_name InspectorSettingSection
extends InspectorEditSection
## One setting of an instrument, such as the voltage of the bench power supply: a slider for coarse steps, a number field for exact
## ones, and a button for each usual value.

var slider: HSlider
var spin: SpinBox
## In the order of the values that they set.
var preset_buttons: Array[Button] = []


## `is_even` spreads the slider evenly over the whole range. Otherwise every decade gets the same room, for ranges that start above 0.
func _init(
	value_key: StringName, section: VBoxContainer, value_slider: HSlider, spin_box: SpinBox, presets: Dictionary, is_even: bool
) -> void:
	key = value_key
	row = section
	slider = value_slider
	spin = spin_box
	slider.exp_edit = not is_even
	slider.value_changed.connect(_edit)
	spin.value_changed.connect(_edit)
	for button: Button in presets:
		preset_buttons.append(button)
		button.pressed.connect(_on_preset_pressed.bind(presets[button]))


func _show_value(behavior: ComponentBehavior, spec: Dictionary) -> void:
	var limits: Vector2 = spec["range"]
	for control: Range in [slider, spin]:
		control.min_value = limits.x
		control.max_value = limits.y
		control.set_value_no_signal(behavior.get_value(key))


## A step of its own for Undo.
func _on_preset_pressed(value: float) -> void:
	edit_finished.emit()
	_edit(value)
	edit_finished.emit()
