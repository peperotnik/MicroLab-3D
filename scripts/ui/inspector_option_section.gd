class_name InspectorOptionSection
extends InspectorEditSection
## A lean Inspector OptionButton selector for discrete component values (e.g. I2C address 0x27 / 0x3F).

var selector: OptionButton
var _values: Array[float] = []
var _label_keys: PackedStringArray = PackedStringArray()


func _init(
	value_key: StringName,
	section: VBoxContainer,
	option_button: OptionButton,
	values: Array[float],
	label_keys: PackedStringArray
) -> void:
	key = value_key
	row = section
	selector = option_button
	_values = values
	_label_keys = label_keys
	_populate()
	selector.item_selected.connect(_on_item_selected)


func _populate() -> void:
	var prev: int = selector.selected
	selector.clear()
	for label_key: String in _label_keys:
		selector.add_item(Loc.t(label_key))
	if prev >= 0 and prev < selector.item_count:
		selector.select(prev)


func retranslate() -> void:
	_populate()


func _show_value(behavior: ComponentBehavior, _spec: Dictionary) -> void:
	var current: float = behavior.get_value(key)
	for i: int in _values.size():
		if is_equal_approx(current, _values[i]):
			selector.select(i)
			return
	if selector.item_count > 0:
		selector.select(0)


func _on_item_selected(index: int) -> void:
	if index >= 0 and index < _values.size():
		_edit(_values[index])
		edit_finished.emit()
