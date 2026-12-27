class_name InspectorQuantitySection
extends InspectorEditSection
## A value that spans many decades: a number with a unit, and a list of standard values. Subclasses say which units.

var spin: SpinBox
var unit_selector: OptionButton
var preset_selector: OptionButton
var value_label: Label

## [symbol, size in the unit of the value], the smallest first.
var _units: Array[Array] = []
var _presets: Array[float] = []


func _init(
	value_key: StringName, section: VBoxContainer, label: Label, spin_box: SpinBox,
	units: OptionButton, presets: OptionButton
) -> void:
	key = value_key
	row = section
	value_label = label
	spin = spin_box
	unit_selector = units
	preset_selector = presets
	_units = _get_units()
	for unit: Array in _units:
		unit_selector.add_item(unit[0])
	spin.value_changed.connect(func(_number: float) -> void: _edit(_get_entered()))
	unit_selector.item_selected.connect(_on_unit_selected)
	preset_selector.item_selected.connect(_on_preset_selected)


func _get_units() -> Array[Array]:
	return []


## The standard values of a part, given its ComponentBehavior.get_value_spec().
func _get_presets(_spec: Dictionary) -> Array[float]:
	return []


func _format(_value: float) -> String:
	return ""


## The entry of _get_units() that a value is written in.
func _get_unit(_value: float) -> Array:
	return _units[0]


func _show_value(behavior: ComponentBehavior, spec: Dictionary) -> void:
	var value: float = behavior.get_value(key)
	value_label.text = behavior.format_value(key)
	_show_presets(_get_presets(spec))
	preset_selector.select(_presets.find_custom(CommandHistory.is_same_number.bind(value)) + 1)
	# A number that already says the same stays as it was typed: 1000 Ω does not turn into 1 kΩ
	if CommandHistory.is_same_number(_get_entered(), value):
		return
	var unit: Array = _get_unit(value)
	unit_selector.select(_units.find(unit))
	spin.set_value_no_signal(value / float(unit[1]))


func retranslate() -> void:
	if preset_selector != null and preset_selector.item_count > 0:
		preset_selector.set_item_text(0, tr("Standard values"))


func _show_presets(presets: Array[float]) -> void:
	if presets == _presets and preset_selector.item_count > 0:
		return
	_presets = presets
	preset_selector.clear()
	preset_selector.add_item(tr("Standard values"))
	for value: float in presets:
		preset_selector.add_item(_format(value))


func _get_entered() -> float:
	return spin.value * float(_units[unit_selector.selected][1])


## The number stays and the unit changes: 4.7 kΩ becomes 4.7 MΩ.
func _on_unit_selected(_index: int) -> void:
	edit_finished.emit()
	_edit(_get_entered())
	edit_finished.emit()


func _on_preset_selected(index: int) -> void:
	if index == 0:
		return
	edit_finished.emit()
	_edit(_presets[index - 1])
	edit_finished.emit()
