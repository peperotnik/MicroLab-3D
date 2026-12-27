class_name SensorBehavior
extends ComponentBehavior
## Shared by the sensors whose reading the user sets with a slider. A sensor draws no current in this
## model. Sketches get the reading straight from McuSimulation while the sensor is readable.

## What the sensor measures. Saved user data, so it survives Stop.
var reading: float = 0.0


## Name of the reading in project files and for get_value().
func get_key() -> StringName:
	return &""


## End of the names of its JSON fields: "temp_c" reads min_temp_c, max_temp_c and default_temp_c.
func get_quantity() -> String:
	return ""


## Key of the sensor's state in CircuitSolution.
func get_state_key() -> StringName:
	return &""


## Lowest, highest and default reading, used where the JSON leaves them out.
func get_rated_range() -> Vector3:
	return Vector3.ZERO


func get_rated_min_v() -> float:
	return 0.0


## Tells the listeners of the part about a new reading.
func _announce_reading() -> void:
	pass


## Checks what the sensor can measure and fills in everything its JSON leaves out.
func parse_simulation(
	sim_raw: Dictionary, sim_clean: Dictionary, errors: PackedStringArray
) -> bool:
	var rated: Vector3 = get_rated_range()
	var min_key: String = "min_" + get_quantity()
	var max_key: String = "max_" + get_quantity()
	var default_key: String = "default_" + get_quantity()
	var values: Dictionary = { min_key: rated.x, max_key: rated.y, default_key: rated.z }
	for key: String in values:
		if not sim_raw.has(key):
			continue
		var value: Variant = sim_raw[key]
		if not is_finite_number(value) or float(value) < rated.x or float(value) > rated.y:
			errors.append("'simulation.%s' must be a number from %d to %d." % [key, rated.x, rated.y])
			return false
		values[key] = float(value)
	if values[min_key] >= values[max_key]:
		errors.append("'simulation.%s' must be below '%s'." % [min_key, max_key])
		return false
	if values[default_key] < values[min_key] or values[default_key] > values[max_key]:
		errors.append("'simulation.%s' must be between '%s' and '%s'." % [default_key, min_key, max_key])
		return false
	sim_clean.merge(values, true)
	sim_clean["min_v"] = sim_clean.get("min_v", get_rated_min_v())
	return true


func setup(instance: ComponentInstance) -> void:
	super(instance)
	reading = get_default_reading()


func get_default_reading() -> float:
	return data.get_sim_float("default_" + get_quantity(), get_rated_range().z)


## x = lowest, y = highest reading the sensor can be set to.
func get_reading_range() -> Vector2:
	var rated: Vector3 = get_rated_range()
	return Vector2(
		data.get_sim_float("min_" + get_quantity(), rated.x),
		data.get_sim_float("max_" + get_quantity(), rated.y)
	)


## Limited to the range of the sensor.
func set_reading(value: float) -> void:
	if not is_finite(value):
		return
	var limits: Vector2 = get_reading_range()
	var limited: float = clampf(value, limits.x, limits.y)
	if limited == reading:
		return
	reading = limited
	_announce_reading()


func get_value(_key: StringName) -> float:
	return reading


func set_value(_key: StringName, value: float) -> void:
	set_reading(value)


func is_live_selectable() -> bool:
	return true


func get_snapshot() -> Dictionary:
	return { get_key(): reading }


func apply_snapshot(snapshot: Dictionary) -> void:
	set_reading(float(snapshot[get_key()]))


func write_entry(entry: Dictionary) -> void:
	entry[String(get_key())] = snappedf(reading, 0.0001)


func read_entry(entry: Dictionary) -> void:
	set_reading(float(entry.get(String(get_key()), get_default_reading())))


## Checks the saved reading. The part's own limits need a known component (`part` not null).
static func validate_reading(
	entry: Dictionary, part: ComponentData, sensor: SensorBehavior, sim_type: String, part_name: String
) -> String:
	var field: String = sensor.get_key()
	if not entry.has(field):
		return ""
	if not is_finite_number(entry[field]):
		return "has non-numeric '%s'." % field
	var limits := Vector2(sensor.get_rated_range().x, sensor.get_rated_range().y)
	if part != null:
		if part.get_sim_type() != sim_type:
			return "has '%s' but is not a %s." % [field, part_name]
		sensor.data = part
		limits = sensor.get_reading_range()
	var value: float = float(entry[field])
	if value < limits.x or value > limits.y:
		return "has a '%s' outside %.1f to %.1f." % [field, limits.x, limits.y]
	return ""


func cut_power(solution: CircuitSolution) -> void:
	_report(solution, false, 0.0, false)


func _report(solution: CircuitSolution, powered: bool, vcc_v: float, readable: bool) -> void:
	solution.report(get_state_key(), component, {
		"powered": powered, "vcc_v": vcc_v, "readable": readable,
	})
