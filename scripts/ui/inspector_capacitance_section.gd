class_name InspectorCapacitanceSection
extends InspectorQuantitySection
## The value of a capacitor. Each kind brings its own standard values.


func _get_units() -> Array[Array]:
	return CapacitorBehavior.UNITS


func _get_presets(spec: Dictionary) -> Array[float]:
	return spec["presets"]


func _format(value: float) -> String:
	return CapacitorBehavior.format_farad(value)


func _get_unit(value: float) -> Array:
	return CapacitorBehavior.get_unit(value)
