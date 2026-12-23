class_name ComponentData
extends RefCounted
## Validated electronic component specification loaded from JSON.
## All dimensions and pin coordinates are stored in millimeters (mm).
## Local origin convention: (0, 0, 0) is bottom-center of the component footprint.

const VALID_CATEGORIES: PackedStringArray = [
	"Boards",
	"Breadboards",
	"Displays",
	"Sensors",
	"Passives",
]

const VALID_PIN_TYPES: PackedStringArray = [
	"power",
	"gnd",
	"gpio",
	"i2c",
	"spi",
	"analog",
]

## Pins a simulated part must declare so CircuitSimulator can address its terminals.
const SIM_REQUIRED_PINS: Dictionary = {
	"potentiometer": ["PIN_1", "WIPER", "PIN_3"],
	"rgb_led": ["R", "G", "B", "GND"],
	"buzzer": ["POS", "NEG"],
	"oled_ssd1306": ["GND", "VCC", "SCL", "SDA"],
	"ds18b20": ["GND", "VCC", "DQ"],
	"servo": ["VCC", "GND", "PWM"],
	"hcsr04": ["VCC", "TRIG", "ECHO", "GND"],
}

## Rated range, room temperature and lowest supply voltage of a DS18B20, used where its JSON leaves them out.
const DS18B20_MIN_TEMP_C: float = -55.0
const DS18B20_MAX_TEMP_C: float = 125.0
const DS18B20_DEFAULT_TEMP_C: float = 25.0
const DS18B20_MIN_V: float = 3.0

## Rated range, starting distance and lowest supply voltage of an HC-SR04, used where its JSON leaves
## them out.
const HCSR04_MIN_DISTANCE_CM: float = 2.0
const HCSR04_MAX_DISTANCE_CM: float = 400.0
const HCSR04_DEFAULT_DISTANCE_CM: float = 25.0
const HCSR04_MIN_V: float = 3.0

## Travel of a servo horn, and the values used where its JSON leaves them out.
const SERVO_MIN_ANGLE_DEG: float = 0.0
const SERVO_MAX_ANGLE_DEG: float = 180.0
const SERVO_DEFAULT_ANGLE_DEG: float = 90.0
const SERVO_MIN_V: float = 3.0

## Perfboard columns are lettered A-Z, so a grid can have at most 26 of them.
const PERFBOARD_MAX_COLS: int = 26
const PERFBOARD_MAX_ROWS: int = 99
## Pads are always neutral signal pins: "power" or "gnd" here would report false short circuits.
const PERFBOARD_PAD_TYPE: String = "analog"
## Holes of a breadboard's terminal strips. Its rails have the type their JSON gives them.
const BREADBOARD_HOLE_TYPE: String = "gpio"

var id: String = ""
var name: String = ""
var category: String = ""
var description: String = ""
var dimensions_mm: Vector3 = Vector3.ZERO
var model_path: String = ""
## Turns the model (degrees about X, Y, Z) before it is fitted to dimensions_mm, for files that are
## not Y-up. Pins and dimensions always describe the turned model.
var model_rotation_deg: Vector3 = Vector3.ZERO
## Size the model is drawn at, at most dimensions_mm. It lets a model whose proportions are slightly
## off be scaled so that its details, such as breadboard holes, sit on their real pitch.
var model_size_mm: Vector3 = Vector3.ZERO
var blockout_color: Color = Color(0.25, 0.30, 0.36)
var blockout_color_hex: String = "#404D5C"
var pins: Array[Dictionary] = []
var internal_nets: Array[PackedStringArray] = []
var simulation: Dictionary = {}
## Optional pad grid: { "cols": int, "rows": int, "pitch_mm": float, "origin_offset_mm": Vector2 },
## where origin_offset_mm moves the grid center from the board center along X and Z.
var perfboard_grid: Dictionary = {}
## Optional hole layout of a solderless breadboard, see _parse_breadboard_grid(). It generates every
## entry of `pins` and `internal_nets`.
var breadboard_grid: Dictionary = {}
var source_path: String = ""

## Pin ID -> index in `pins`, for parts read from JSON.
var _pin_index: Dictionary = {}


## Parses and validates a raw JSON dictionary into a ComponentData object.
## Returns { "ok": bool, "data": ComponentData (or null), "errors": PackedStringArray }.
static func from_dict(raw: Dictionary, src_path: String = "") -> Dictionary:
	var errors: PackedStringArray = []
	var data := ComponentData.new()
	data.source_path = src_path

	# Required string fields
	var id_val: Variant = raw.get("id", null)
	if not (id_val is String) or (id_val as String).strip_edges().is_empty():
		errors.append("Missing or invalid 'id' (non-empty string required).")
	else:
		data.id = (id_val as String).strip_edges()

	var name_val: Variant = raw.get("name", null)
	if not (name_val is String) or (name_val as String).strip_edges().is_empty():
		errors.append("Missing or invalid 'name' (non-empty string required).")
	else:
		data.name = (name_val as String).strip_edges()

	var cat_val: Variant = raw.get("category", null)
	if not (cat_val is String) or not VALID_CATEGORIES.has(cat_val as String):
		errors.append(
			"Invalid 'category' '%s' (expected one of: %s)."
			% [str(cat_val), ", ".join(VALID_CATEGORIES)]
		)
	else:
		data.category = cat_val as String

	var desc_val: Variant = raw.get("description", null)
	if not (desc_val is String) or (desc_val as String).strip_edges().is_empty():
		errors.append("Missing or invalid 'description' (non-empty string required).")
	else:
		data.description = (desc_val as String).strip_edges()

	# dimensions_mm: { "x", "y", "z" } > 0
	var dims_val: Variant = raw.get("dimensions_mm", null)
	if not (dims_val is Dictionary):
		errors.append("Missing or invalid 'dimensions_mm' object.")
	else:
		var dims_dict: Dictionary = dims_val as Dictionary
		var x_ok: bool = _is_number(dims_dict.get("x", null))
		var y_ok: bool = _is_number(dims_dict.get("y", null))
		var z_ok: bool = _is_number(dims_dict.get("z", null))
		if not (x_ok and y_ok and z_ok):
			errors.append("'dimensions_mm' must contain numeric 'x', 'y', and 'z'.")
		else:
			var dx: float = float(dims_dict["x"])
			var dy: float = float(dims_dict["y"])
			var dz: float = float(dims_dict["z"])
			if dx <= 0.0 or dy <= 0.0 or dz <= 0.0:
				errors.append("'dimensions_mm' values must all be > 0 mm.")
			else:
				data.dimensions_mm = Vector3(dx, dy, dz)

	# model_path: optional string (.glb or .gltf when non-empty)
	if raw.has("model_path") and raw["model_path"] != null:
		var mp_val: Variant = raw["model_path"]
		if not (mp_val is String):
			errors.append("'model_path' must be a string when provided.")
		else:
			var mp: String = (mp_val as String).strip_edges()
			if not mp.is_empty():
				var lower_mp: String = mp.to_lower()
				if not (lower_mp.ends_with(".glb") or lower_mp.ends_with(".gltf")):
					errors.append("'model_path' must point to a .glb or .gltf file.")
				else:
					data.model_path = mp

	# model_rotation_deg: optional [x, y, z] in degrees
	if raw.get("model_rotation_deg", null) != null:
		var mr_val: Variant = raw["model_rotation_deg"]
		if mr_val is Array and (mr_val as Array).size() == 3 and (mr_val as Array).all(_is_number):
			data.model_rotation_deg = Vector3(float(mr_val[0]), float(mr_val[1]), float(mr_val[2]))
		else:
			errors.append("'model_rotation_deg' must be a 3-element numeric array.")

	# model_size_mm: optional [x, y, z], no larger than the part
	data.model_size_mm = data.dimensions_mm
	if raw.get("model_size_mm", null) != null:
		var ms_val: Variant = raw["model_size_mm"]
		if not (ms_val is Array and (ms_val as Array).size() == 3 and (ms_val as Array).all(_is_number)):
			errors.append("'model_size_mm' must be a 3-element numeric array.")
		else:
			var size_mm := Vector3(float(ms_val[0]), float(ms_val[1]), float(ms_val[2]))
			if minf(size_mm.x, minf(size_mm.y, size_mm.z)) <= 0.0 or size_mm.max(data.dimensions_mm) != data.dimensions_mm:
				errors.append("'model_size_mm' values must be > 0 mm and fit inside 'dimensions_mm'.")
			else:
				data.model_size_mm = size_mm

	# blockout_color: valid hex string
	var color_val: Variant = raw.get("blockout_color", null)
	if not (color_val is String) or not Color.html_is_valid(color_val as String):
		errors.append("Missing or invalid 'blockout_color' hex color string.")
	else:
		data.blockout_color_hex = (color_val as String).strip_edges()
		data.blockout_color = Color.html(data.blockout_color_hex)

	# perfboard_grid: optional pad grid that generates every entry of `pins`
	var has_grid: bool = raw.get("perfboard_grid", null) != null
	if has_grid:
		_parse_perfboard_grid(raw["perfboard_grid"], data, errors)

	# breadboard_grid: optional hole layout that generates every entry of `pins` and `internal_nets`
	var has_holes: bool = raw.get("breadboard_grid", null) != null
	if has_holes:
		if has_grid:
			errors.append("'breadboard_grid' and 'perfboard_grid' cannot be combined.")
		else:
			_parse_breadboard_grid(raw["breadboard_grid"], data, errors)

	# pins: array of { "id", "pos_mm": [x, y, z], "type" }
	var seen_pin_ids: Dictionary = {}
	var pins_val: Variant = raw.get("pins", null)
	if has_grid or has_holes:
		if pins_val != null and not (pins_val is Array and (pins_val as Array).is_empty()):
			errors.append("'pins' must be omitted when '%s' generates them." % (
				"perfboard_grid" if has_grid else "breadboard_grid"
			))
		data._generate_perfboard_pins()
		if not data._generate_breadboard_pins():
			errors.append("'breadboard_grid' gives several holes the same name.")
		for pad: Dictionary in data.pins:
			seen_pin_ids[pad["id"]] = true
	elif not (pins_val is Array):
		errors.append("Missing or invalid 'pins' array.")
	else:
		var raw_pins: Array = pins_val as Array
		for i: int in range(raw_pins.size()):
			var entry: Variant = raw_pins[i]
			if not (entry is Dictionary):
				errors.append("Pin at index %d must be an object." % i)
				continue
			var pin_dict: Dictionary = entry as Dictionary
			var pid_val: Variant = pin_dict.get("id", null)
			var pos_val: Variant = pin_dict.get("pos_mm", null)
			var ptype_val: Variant = pin_dict.get("type", null)

			if not (pid_val is String) or (pid_val as String).strip_edges().is_empty():
				errors.append("Pin at index %d has missing or invalid 'id'." % i)
				continue
			var pid: String = (pid_val as String).strip_edges()
			if seen_pin_ids.has(pid):
				errors.append("Duplicate pin id '%s'." % pid)
				continue

			if not (ptype_val is String) or not VALID_PIN_TYPES.has(ptype_val as String):
				errors.append(
					"Pin '%s' has invalid type '%s' (expected: %s)."
					% [pid, str(ptype_val), ", ".join(VALID_PIN_TYPES)]
				)
				continue

			if not (pos_val is Array) or (pos_val as Array).size() != 3:
				errors.append("Pin '%s' must have 'pos_mm' as a 3-element numeric array." % pid)
				continue
			var pos_arr: Array = pos_val as Array
			if not (_is_number(pos_arr[0]) and _is_number(pos_arr[1]) and _is_number(pos_arr[2])):
				errors.append("Pin '%s' 'pos_mm' elements must be numbers." % pid)
				continue

			seen_pin_ids[pid] = true
			data.pins.append({
				"id": pid,
				"pos_mm": Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2])),
				"type": ptype_val as String,
			})

	# internal_nets: optional array of arrays of >= 2 unique existing pin IDs shorted internally
	if raw.has("internal_nets") and raw["internal_nets"] != null:
		var nets_val: Variant = raw["internal_nets"]
		if not (nets_val is Array):
			errors.append("'internal_nets' must be an array of pin-ID arrays when provided.")
		else:
			var raw_nets: Array = nets_val as Array
			for i: int in range(raw_nets.size()):
				var net_entry: Variant = raw_nets[i]
				if not (net_entry is Array):
					errors.append("Internal net at index %d must be an array of pin IDs." % i)
					continue
				var raw_group: Array = net_entry as Array
				var group_seen: Dictionary = {}
				var cleaned_group := PackedStringArray()
				var group_ok: bool = true
				for j: int in range(raw_group.size()):
					var entry_pid: Variant = raw_group[j]
					if not (entry_pid is String) or (entry_pid as String).strip_edges().is_empty():
						errors.append(
							"Internal net at index %d has invalid pin id at position %d." % [i, j]
						)
						group_ok = false
						continue
					var pid: String = (entry_pid as String).strip_edges()
					if not seen_pin_ids.has(pid):
						errors.append(
							"Internal net at index %d references unknown pin id '%s'." % [i, pid]
						)
						group_ok = false
						continue
					if group_seen.has(pid):
						errors.append(
							"Internal net at index %d contains duplicate pin id '%s'." % [i, pid]
						)
						group_ok = false
						continue
					group_seen[pid] = true
					cleaned_group.append(pid)
				if cleaned_group.size() < 2:
					errors.append(
						"Internal net at index %d must contain at least 2 unique pin IDs." % i
					)
					group_ok = false
				if group_ok:
					data.internal_nets.append(cleaned_group)

	# simulation: optional metadata dictionary for live DC circuit simulation
	if raw.has("simulation") and raw["simulation"] != null:
		var sim_val: Variant = raw["simulation"]
		if not (sim_val is Dictionary):
			errors.append("'simulation' must be an object when provided.")
		else:
			var sim_raw: Dictionary = sim_val as Dictionary
			var sim_clean: Dictionary = {}
			var sim_ok: bool = true

			if sim_raw.has("type"):
				var st_val: Variant = sim_raw["type"]
				if not (st_val is String) or (st_val as String).strip_edges().is_empty():
					errors.append("'simulation.type' must be a non-empty string.")
					sim_ok = false
				else:
					sim_clean["type"] = (st_val as String).strip_edges().to_lower()

			if sim_raw.has("color"):
				var sc_val: Variant = sim_raw["color"]
				if not (sc_val is String) or not Color.html_is_valid(sc_val as String):
					errors.append("'simulation.color' must be a valid hex color string.")
					sim_ok = false
				else:
					sim_clean["color"] = (sc_val as String).strip_edges()

			for num_key: String in [
				"forward_v", "resistance_ohm", "voltage_v", "max_resistance_ohm",
				"min_v", "frequency_hz",
			]:
				if sim_raw.has(num_key):
					var nv: Variant = sim_raw[num_key]
					if not _is_number(nv) or float(nv) <= 0.0:
						errors.append("'simulation.%s' must be a number > 0." % num_key)
						sim_ok = false
					else:
						sim_clean[num_key] = float(nv)

			if sim_raw.has("default_position"):
				var dp_val: Variant = sim_raw["default_position"]
				if not _is_number(dp_val) or float(dp_val) < 0.0 or float(dp_val) > 1.0:
					errors.append("'simulation.default_position' must be a number from 0.0 to 1.0.")
					sim_ok = false
				else:
					sim_clean["default_position"] = float(dp_val)

			if sim_raw.has("common"):
				var common_val: Variant = sim_raw["common"]
				if not (common_val is String) or (common_val as String).strip_edges().to_lower() != "cathode":
					errors.append("'simulation.common' must be \"cathode\".")
					sim_ok = false
				else:
					sim_clean["common"] = "cathode"

			var sim_type: String = String(sim_clean.get("type", ""))
			if sim_type == "potentiometer" and not sim_raw.has("max_resistance_ohm"):
				errors.append("'simulation.max_resistance_ohm' is required for a potentiometer.")
				sim_ok = false
			if sim_type == "ds18b20" and not _parse_sensor_range(
				sim_raw, sim_clean, errors, "temp_c",
				DS18B20_MIN_TEMP_C, DS18B20_MAX_TEMP_C, DS18B20_DEFAULT_TEMP_C, DS18B20_MIN_V
			):
				sim_ok = false
			if sim_type == "hcsr04" and not _parse_sensor_range(
				sim_raw, sim_clean, errors, "distance_cm",
				HCSR04_MIN_DISTANCE_CM, HCSR04_MAX_DISTANCE_CM, HCSR04_DEFAULT_DISTANCE_CM, HCSR04_MIN_V
			):
				sim_ok = false
			if sim_type == "servo" and not _parse_servo(sim_raw, sim_clean, errors):
				sim_ok = false
			for req_pin: String in SIM_REQUIRED_PINS.get(sim_type, []):
				if not seen_pin_ids.has(req_pin):
					errors.append("Simulation type '%s' requires pin '%s'." % [sim_type, req_pin])
					sim_ok = false

			if sim_raw.has("pin_voltages"):
				var pv_val: Variant = sim_raw["pin_voltages"]
				if not (pv_val is Dictionary):
					errors.append("'simulation.pin_voltages' must be an object mapping pin_id -> voltage.")
					sim_ok = false
				else:
					var pv_clean: Dictionary = {}
					for pv_k: Variant in (pv_val as Dictionary).keys():
						var pid: String = String(pv_k).strip_edges()
						var pv_num: Variant = (pv_val as Dictionary)[pv_k]
						if not seen_pin_ids.has(pid):
							errors.append(
								"'simulation.pin_voltages' references unknown pin id '%s'." % pid
							)
							sim_ok = false
						elif not _is_number(pv_num) or float(pv_num) < 0.0:
							errors.append(
								"'simulation.pin_voltages.%s' must be a number >= 0." % pid
							)
							sim_ok = false
						else:
							pv_clean[pid] = float(pv_num)
					if sim_ok:
						sim_clean["pin_voltages"] = pv_clean

			# Preserve any additional custom metadata keys cleanly
			for extra_k: Variant in sim_raw.keys():
				var ek: String = String(extra_k)
				if not sim_clean.has(ek):
					sim_clean[ek] = sim_raw[extra_k]

			if sim_ok:
				data.simulation = sim_clean

	for i: int in range(data.pins.size()):
		data._pin_index[data.pins[i]["id"]] = i

	var ok: bool = errors.is_empty()
	return {
		"ok": ok,
		"data": data if ok else null,
		"errors": errors,
	}


## Validates what a sensor can measure and fills in everything its JSON leaves out. `quantity` ends the
## names of the fields: "temp_c" reads min_temp_c, max_temp_c and default_temp_c.
static func _parse_sensor_range(
	sim_raw: Dictionary, sim_clean: Dictionary, errors: PackedStringArray,
	quantity: String, lowest: float, highest: float, default_value: float, min_v: float
) -> bool:
	var min_key: String = "min_" + quantity
	var max_key: String = "max_" + quantity
	var default_key: String = "default_" + quantity
	var values: Dictionary = {
		min_key: lowest, max_key: highest, default_key: default_value,
	}
	for key: String in values:
		if not sim_raw.has(key):
			continue
		var value: Variant = sim_raw[key]
		if not _is_number(value) or not (float(value) >= lowest and float(value) <= highest):
			errors.append("'simulation.%s' must be a number from %d to %d." % [key, lowest, highest])
			return false
		values[key] = float(value)
	if values[min_key] >= values[max_key]:
		errors.append("'simulation.%s' must be below '%s'." % [min_key, max_key])
		return false
	if values[default_key] < values[min_key] or values[default_key] > values[max_key]:
		errors.append("'simulation.%s' must be between '%s' and '%s'." % [default_key, min_key, max_key])
		return false
	sim_clean.merge(values, true)
	sim_clean["min_v"] = sim_clean.get("min_v", min_v)
	return true


## Validates the resting angle of a servo and fills in everything its JSON leaves out.
static func _parse_servo(
	sim_raw: Dictionary, sim_clean: Dictionary, errors: PackedStringArray
) -> bool:
	var angle: Variant = sim_raw.get("default_angle_deg", SERVO_DEFAULT_ANGLE_DEG)
	if (
		not _is_number(angle)
		or not (float(angle) >= SERVO_MIN_ANGLE_DEG and float(angle) <= SERVO_MAX_ANGLE_DEG)
	):
		errors.append("'simulation.default_angle_deg' must be a number from %d to %d." % [
			SERVO_MIN_ANGLE_DEG, SERVO_MAX_ANGLE_DEG
		])
		return false
	sim_clean["default_angle_deg"] = float(angle)
	sim_clean["min_v"] = sim_clean.get("min_v", SERVO_MIN_V)
	return true


func get_dimensions_text() -> String:
	return "%s × %s × %s mm" % [
		_format_mm(dimensions_mm.x),
		_format_mm(dimensions_mm.y),
		_format_mm(dimensions_mm.z),
	]


func has_perfboard_grid() -> bool:
	return not perfboard_grid.is_empty()


## True for boards that run a sketch. A power supply is also in "Boards", but it has no signal pins.
func is_mcu_board() -> bool:
	return category == "Boards" and pins.any(
		func(pin: Dictionary) -> bool: return not (pin["type"] in ["power", "gnd"])
	)


## Pad name from zero-based indices: column 0 / row 0 is "A1", column 11 / row 15 is "L16".
static func get_perfboard_pad_id(col: int, row: int) -> String:
	return "%s%d" % [String.chr("A".unicode_at(0) + col), row + 1]


## Zero-based (column, row) of a pad, or (-1, -1) when the board has no such pad.
func get_perfboard_pad_cell(pad_id: String) -> Vector2i:
	if not has_perfboard_grid() or get_pin(pad_id).is_empty():
		return Vector2i(-1, -1)
	return Vector2i(pad_id.unicode_at(0) - "A".unicode_at(0), pad_id.substr(1).to_int() - 1)


## X / Z of pad A1's center in mm, relative to the board center.
func get_perfboard_first_pad_mm() -> Vector2:
	var span := Vector2(int(perfboard_grid["cols"]) - 1, int(perfboard_grid["rows"]) - 1)
	return (
		(perfboard_grid["origin_offset_mm"] as Vector2) - span * float(perfboard_grid["pitch_mm"]) * 0.5
	)


## Name of the pad nearest to an (x, z) point on the board, or "" when the point is more than half
## a pitch away from every pad center.
func find_perfboard_pad_at_mm(x_mm: float, z_mm: float) -> String:
	if not has_perfboard_grid():
		return ""
	var pitch_mm: float = float(perfboard_grid["pitch_mm"])
	var offset_mm: Vector2 = Vector2(x_mm, z_mm) - get_perfboard_first_pad_mm()
	var cell: Vector2 = (offset_mm / pitch_mm).round()
	if (
		cell.x < 0.0 or cell.x >= float(perfboard_grid["cols"])
		or cell.y < 0.0 or cell.y >= float(perfboard_grid["rows"])
		or offset_mm.distance_to(cell * pitch_mm) > pitch_mm * 0.5
	):
		return ""
	return get_perfboard_pad_id(int(cell.x), int(cell.y))


## Fills `pins` with one entry per pad, row by row (A1, B1, ... L16), on the board's top face.
func _generate_perfboard_pins() -> void:
	if not has_perfboard_grid():
		return
	var first_mm: Vector2 = get_perfboard_first_pad_mm()
	var pitch_mm: float = float(perfboard_grid["pitch_mm"])
	for row: int in range(int(perfboard_grid["rows"])):
		for col: int in range(int(perfboard_grid["cols"])):
			pins.append({
				"id": get_perfboard_pad_id(col, row),
				"pos_mm": Vector3(
					first_mm.x + col * pitch_mm, dimensions_mm.y, first_mm.y + row * pitch_mm
				),
				"type": PERFBOARD_PAD_TYPE,
			})


## Validates the raw grid object and stores it on `data` only when it is fully valid.
static func _parse_perfboard_grid(
	raw_grid: Variant, data: ComponentData, errors: PackedStringArray
) -> void:
	if not (raw_grid is Dictionary):
		errors.append("'perfboard_grid' must be an object when provided.")
		return
	var grid: Dictionary = raw_grid as Dictionary
	var error_count: int = errors.size()

	for spec: Array in [["cols", PERFBOARD_MAX_COLS], ["rows", PERFBOARD_MAX_ROWS]]:
		var count: Variant = grid.get(spec[0], null)
		if (
			not _is_number(count) or float(count) != floorf(float(count))
			or float(count) < 1.0 or float(count) > float(spec[1])
		):
			errors.append("'perfboard_grid.%s' must be a whole number from 1 to %d." % spec)

	var pitch: Variant = grid.get("pitch_mm", null)
	if not _is_number(pitch) or float(pitch) <= 0.0:
		errors.append("'perfboard_grid.pitch_mm' must be a number > 0 mm.")

	var offset: Variant = grid.get("origin_offset_mm", [0.0, 0.0])
	if not (
		offset is Array and (offset as Array).size() == 2
		and _is_number(offset[0]) and _is_number(offset[1])
	):
		errors.append("'perfboard_grid.origin_offset_mm' must be a 2-element [x, z] numeric array.")

	if errors.size() > error_count:
		return
	var offset_mm := Vector2(float(offset[0]), float(offset[1]))
	var half_mm: Vector2 = Vector2(float(grid["cols"]), float(grid["rows"])) * float(pitch) * 0.5
	if (
		absf(offset_mm.x) + half_mm.x > data.dimensions_mm.x * 0.5
		or absf(offset_mm.y) + half_mm.y > data.dimensions_mm.z * 0.5
	):
		errors.append("'perfboard_grid' does not fit inside 'dimensions_mm'.")
		return
	data.perfboard_grid = {
		"cols": int(grid["cols"]),
		"rows": int(grid["rows"]),
		"pitch_mm": float(pitch),
		"origin_offset_mm": offset_mm,
	}


func has_breadboard_grid() -> bool:
	return not breadboard_grid.is_empty()


## True for boards whose pins are holes in a grid. They have no pin colliders and are picked
## mathematically, see find_grid_pin_at_mm().
func has_pin_grid() -> bool:
	return has_perfboard_grid() or has_breadboard_grid()


## Name of the pad or hole nearest to an (x, z) point on the board, or "" away from all of them.
func find_grid_pin_at_mm(x_mm: float, z_mm: float) -> String:
	if has_breadboard_grid():
		return find_breadboard_hole_at_mm(x_mm, z_mm)
	return find_perfboard_pad_at_mm(x_mm, z_mm)


## Name of the breadboard hole nearest to an (x, z) point, or "" when the point is more than half a
## pitch away from every hole center.
func find_breadboard_hole_at_mm(x_mm: float, z_mm: float) -> String:
	if not has_breadboard_grid():
		return ""
	var pitch_mm: float = breadboard_grid["pitch_mm"]
	var point := Vector2(x_mm, z_mm)
	var best_id: String = ""
	var best_mm: float = pitch_mm * 0.5

	var first_col_mm: float = breadboard_grid["first_col_x_mm"]
	var col: int = clampi(
		roundi((x_mm - first_col_mm) / pitch_mm), 0, int(breadboard_grid["cols"]) - 1
	)
	for strip: Dictionary in breadboard_grid["strips"]:
		var letters: String = strip["rows"]
		var first_row_mm: float = strip["first_row_z_mm"]
		var row: int = clampi(roundi((z_mm - first_row_mm) / pitch_mm), 0, letters.length() - 1)
		var center := Vector2(first_col_mm + col * pitch_mm, first_row_mm + row * pitch_mm)
		if point.distance_to(center) <= best_mm:
			best_mm = point.distance_to(center)
			best_id = "%s%d" % [letters[row], col + 1]

	# Rail holes come in groups that are one empty position apart
	var group_holes: int = breadboard_grid["rail_group_holes"]
	var rail_first_mm: float = breadboard_grid["rail_first_x_mm"]
	var slot: int = roundi((x_mm - rail_first_mm) / pitch_mm)
	if slot < 0 or slot % (group_holes + 1) == group_holes:
		return best_id
	@warning_ignore("integer_division")
	var group: int = slot / (group_holes + 1)
	if group >= int(breadboard_grid["rail_groups"]):
		return best_id
	for rail: Dictionary in breadboard_grid["rails"]:
		var center := Vector2(rail_first_mm + slot * pitch_mm, rail["z_mm"])
		if point.distance_to(center) <= best_mm:
			best_mm = point.distance_to(center)
			best_id = _get_rail_hole_id(rail["id"], group * group_holes + slot % (group_holes + 1) + 1)
	return best_id


## Rail holes are numbered from 1, left to right. A few have a name of their own instead of a number:
## RAIL_TOP_POS_L, _M and _R are the names that projects saved before the full hole grid use.
func _get_rail_hole_id(rail_id: String, number: int) -> String:
	var names: Dictionary = breadboard_grid["rail_hole_names"]
	return "%s_%s" % [rail_id, names.get(str(number), str(number))]


## Fills `pins` with every hole and `internal_nets` with every 5-hole column and every rail. Returns
## false when a hole name appears twice.
func _generate_breadboard_pins() -> bool:
	if not has_breadboard_grid():
		return true
	var pitch_mm: float = breadboard_grid["pitch_mm"]
	var seen: Dictionary = {}
	for rail: Dictionary in breadboard_grid["rails"]:
		var net := PackedStringArray()
		for i: int in range(int(breadboard_grid["rail_groups"]) * int(breadboard_grid["rail_group_holes"])):
			@warning_ignore("integer_division")
			var slot: int = i + i / int(breadboard_grid["rail_group_holes"])
			net.append(_get_rail_hole_id(rail["id"], i + 1))
			_add_breadboard_hole(
				net[-1], breadboard_grid["rail_first_x_mm"] + slot * pitch_mm, rail["z_mm"],
				rail["type"], seen
			)
		internal_nets.append(net)
	for col: int in range(int(breadboard_grid["cols"])):
		for strip: Dictionary in breadboard_grid["strips"]:
			var letters: String = strip["rows"]
			var net := PackedStringArray()
			for row: int in range(letters.length()):
				net.append("%s%d" % [letters[row], col + 1])
				_add_breadboard_hole(
					net[-1], breadboard_grid["first_col_x_mm"] + col * pitch_mm,
					strip["first_row_z_mm"] + row * pitch_mm, BREADBOARD_HOLE_TYPE, seen
				)
			internal_nets.append(net)
	return seen.size() == pins.size()


func _add_breadboard_hole(
	hole_id: String, x_mm: float, z_mm: float, type: String, seen: Dictionary
) -> void:
	seen[hole_id] = true
	pins.append({ "id": hole_id, "pos_mm": Vector3(x_mm, dimensions_mm.y, z_mm), "type": type })


## Validates the raw hole layout and stores it on `data` only when it is fully valid:
## { "pitch_mm", "cols", "first_col_x_mm",
##   "strips": [{ "rows": one letter per row from rear to front, "first_row_z_mm" }],
##   "rails": [{ "id", "type": "power" or "gnd", "z_mm" }],
##   "rail_first_x_mm", "rail_groups", "rail_group_holes", "rail_hole_names": { "2": "L" } }.
## Positions are hole centers relative to the board center.
static func _parse_breadboard_grid(
	raw_grid: Variant, data: ComponentData, errors: PackedStringArray
) -> void:
	if not (raw_grid is Dictionary):
		errors.append("'breadboard_grid' must be an object when provided.")
		return
	var grid: Dictionary = raw_grid as Dictionary
	var error_count: int = errors.size()
	for key: String in ["cols", "rail_groups", "rail_group_holes"]:
		var count: Variant = grid.get(key, null)
		if not _is_number(count) or float(count) != floorf(float(count)) or float(count) < 1.0 or float(count) > 99.0:
			errors.append("'breadboard_grid.%s' must be a whole number from 1 to 99." % key)
	if not _is_number(grid.get("pitch_mm", null)) or float(grid["pitch_mm"]) <= 0.0:
		errors.append("'breadboard_grid.pitch_mm' must be a number > 0 mm.")
	for key: String in ["first_col_x_mm", "rail_first_x_mm"]:
		if not _is_number(grid.get(key, null)):
			errors.append("'breadboard_grid.%s' must be a number." % key)
	if not (grid.get("rail_hole_names", {}) is Dictionary):
		errors.append("'breadboard_grid.rail_hole_names' must be an object.")

	var strips: Array[Dictionary] = []
	var rails: Array[Dictionary] = []
	for key: String in ["strips", "rails"]:
		if not (grid.get(key, null) is Array) or (grid[key] as Array).is_empty():
			errors.append("'breadboard_grid.%s' must be a non-empty array." % key)
	if errors.size() > error_count:
		return
	for raw_strip: Variant in grid["strips"]:
		if (
			raw_strip is Dictionary and raw_strip.get("rows", null) is String
			and (raw_strip["rows"] as String).length() >= 2 and _is_number(raw_strip.get("first_row_z_mm", null))
		):
			strips.append({
				"rows": raw_strip["rows"], "first_row_z_mm": float(raw_strip["first_row_z_mm"]),
			})
		else:
			errors.append("A 'breadboard_grid.strips' entry needs 'rows' (letters) and 'first_row_z_mm'.")
	for raw_rail: Variant in grid["rails"]:
		if (
			raw_rail is Dictionary and raw_rail.get("id", null) is String
			and not (raw_rail["id"] as String).is_empty()
			and raw_rail.get("type", null) in ["power", "gnd"] and _is_number(raw_rail.get("z_mm", null))
		):
			rails.append({
				"id": raw_rail["id"], "type": raw_rail["type"], "z_mm": float(raw_rail["z_mm"]),
			})
		else:
			errors.append("A 'breadboard_grid.rails' entry needs 'id', 'type' (power or gnd) and 'z_mm'.")
	if errors.size() > error_count:
		return

	data.breadboard_grid = {
		"pitch_mm": float(grid["pitch_mm"]),
		"cols": int(grid["cols"]),
		"first_col_x_mm": float(grid["first_col_x_mm"]),
		"strips": strips,
		"rails": rails,
		"rail_first_x_mm": float(grid["rail_first_x_mm"]),
		"rail_groups": int(grid["rail_groups"]),
		"rail_group_holes": int(grid["rail_group_holes"]),
		"rail_hole_names": grid.get("rail_hole_names", {}),
	}
	if not data._breadboard_fits():
		data.breadboard_grid = {}
		errors.append("'breadboard_grid' does not fit inside 'dimensions_mm'.")


func _breadboard_fits() -> bool:
	var pitch_mm: float = breadboard_grid["pitch_mm"]
	var bounds := Rect2(breadboard_grid["first_col_x_mm"], breadboard_grid["strips"][0]["first_row_z_mm"], 0.0, 0.0)
	for strip: Dictionary in breadboard_grid["strips"]:
		var last_mm := Vector2(
			breadboard_grid["first_col_x_mm"] + (int(breadboard_grid["cols"]) - 1) * pitch_mm,
			strip["first_row_z_mm"] + ((strip["rows"] as String).length() - 1) * pitch_mm
		)
		bounds = bounds.expand(Vector2(last_mm.x, strip["first_row_z_mm"])).expand(last_mm)
	var last_slot: int = int(breadboard_grid["rail_groups"]) * (int(breadboard_grid["rail_group_holes"]) + 1) - 2
	for rail: Dictionary in breadboard_grid["rails"]:
		bounds = bounds.expand(Vector2(breadboard_grid["rail_first_x_mm"], rail["z_mm"]))
		bounds = bounds.expand(Vector2(breadboard_grid["rail_first_x_mm"] + last_slot * pitch_mm, rail["z_mm"]))
	var size_mm := Vector2(dimensions_mm.x, dimensions_mm.z)
	return Rect2(size_mm * -0.5, size_mm).encloses(bounds)


func get_pin(pin_id: String) -> Dictionary:
	if _pin_index.has(pin_id):
		return pins[_pin_index[pin_id]]
	if has_pin_grid():
		return {}
	# `pins` can also be filled in by hand, without from_dict()
	for pin: Dictionary in pins:
		if String(pin.get("id", "")) == pin_id:
			return pin
	return {}


func get_internal_net_peers(pin_id: String) -> PackedStringArray:
	var peers := PackedStringArray()
	for net_pins: PackedStringArray in internal_nets:
		if net_pins.has(pin_id):
			for pid: String in net_pins:
				if pid != pin_id and not peers.has(pid):
					peers.append(pid)
	return peers


func has_simulation() -> bool:
	return not simulation.is_empty() and not get_sim_type().is_empty()


func get_sim_type() -> String:
	return String(simulation.get("type", "")).strip_edges().to_lower()


func get_sim_float(key: String, default_val: float = 0.0) -> float:
	if not simulation.has(key):
		return default_val
	var v: Variant = simulation[key]
	return float(v) if _is_number(v) else default_val


func get_sim_color(key: String = "color", default_col: Color = Color(1.0, 0.16, 0.16)) -> Color:
	var raw_hex: String = String(simulation.get(key, "")).strip_edges()
	if not raw_hex.is_empty() and Color.html_is_valid(raw_hex):
		return Color.html(raw_hex)
	return default_col


static func _is_number(val: Variant) -> bool:
	return val is int or val is float


static func _format_mm(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return "%d" % int(roundf(value))
	var one_dec: float = snappedf(value, 0.1)
	if is_equal_approx(value, one_dec):
		return "%.1f" % value
	return "%.2f" % value
