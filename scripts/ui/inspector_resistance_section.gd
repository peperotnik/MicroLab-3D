class_name InspectorResistanceSection
extends InspectorQuantitySection
## The value of a resistor.

const UNITS: Array[Array] = [["Ω", 1.0], ["kΩ", 1000.0], ["MΩ", 1000000.0]]
const PRESETS_OHM: Array[float] = [
	100.0, 220.0, 330.0, 470.0, 1000.0, 2200.0, 4700.0, 10000.0, 22000.0, 47000.0, 100000.0,
	220000.0, 470000.0, 1000000.0,
]


func _get_units() -> Array[Array]:
	return UNITS


func _get_presets(_spec: Dictionary) -> Array[float]:
	return PRESETS_OHM


func _format(value: float) -> String:
	return ResistorBehavior.format_ohm(value)


func _get_unit(value: float) -> Array:
	return ResistorBehavior.get_unit(value)
