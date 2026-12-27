class_name InspectorValueSection
extends InspectorEditSection
## An Inspector slider for one value of a part, such as a potentiometer's wiper. Its limits and text come
## from the part's behavior.

var slider: HSlider
var value_label: Label

## Slider units per unit of the value: 100 shows 0.0-1.0 as percent.
var _scale: float


func _init(
	value_key: StringName, section: VBoxContainer, value_slider: HSlider, label: Label,
	step: float, scale: float = 1.0
) -> void:
	key = value_key
	row = section
	slider = value_slider
	value_label = label
	_scale = scale
	slider.step = step
	slider.value_changed.connect(_on_slider_changed)


func _show_value(behavior: ComponentBehavior, spec: Dictionary) -> void:
	var limits: Vector2 = spec["range"] * _scale
	slider.min_value = limits.x
	slider.max_value = limits.y
	slider.set_value_no_signal(behavior.get_value(key) * _scale)
	value_label.text = behavior.format_value(key)


func _on_slider_changed(slider_value: float) -> void:
	_edit(snappedf(slider_value, slider.step) / _scale)
