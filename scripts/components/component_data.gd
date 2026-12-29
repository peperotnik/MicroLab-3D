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

## Sides of a part that an enclosure wall can face, as seen from the front (+Z).
const CUTOUT_FACES: PackedStringArray = ["front", "back", "left", "right", "top", "bottom"]
## What an opening is for. Optional: parts from before the enclosure generator do not have to say it.
const CUTOUT_KINDS: PackedStringArray = [
	"usb", "power_jack", "display", "button", "led", "shaft", "switch", "sensor", "sound", "servo", "battery", "mounting",
]
## The kinds that people look at, listen to or turn from the outside, see is_panel_mountable().
const PANEL_KINDS: PackedStringArray = ["display", "button", "led", "shaft", "switch", "sound"]

## Logic level of a board whose JSON gives neither logic_v nor voltage_v, and the reading of a 12-bit
## analogRead() at that level.
const DEFAULT_LOGIC_V: float = 3.3
const DEFAULT_ADC_MAX: int = 4095
## Frequency of analogWrite() on boards that do not say.
const DEFAULT_PWM_HZ: float = 1000.0
## 16 bits, the most that an Arduino analogRead() returns.
const ADC_MAX_LIMIT: int = 65535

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

## Pin pitch of breadboards, perfboards and through-hole parts, and how exactly a part must keep it.
const MOUNT_PITCH_MM: float = 2.54
const MOUNT_TOLERANCE_MM: float = 0.05

## Fields of "specs", all optional. See _parse_specs().
const SPEC_TEXTS: PackedStringArray = [
	"mcu", "arch", "interface", "badge", "compatible_boards", "incompatible_with", "incompatible_notes", "notes", "type",
]
const SPEC_COUNTS: PackedStringArray = [
	"clock_mhz", "flash_kb", "sram_kb", "eeprom_bytes", "max_pin_ma", "max_total_ma", "sram_overhead_bytes", "max_current_ma",
	"hfe", "max_collector_ma", "max_power_mw", "switch_ms", "led_count",
]
const SPEC_VOLTS: PackedStringArray = [
	"logic_v_tolerant_max", "vin_min_v", "vin_max_v", "vcc_min_v", "vcc_max_v", "signal_out_v", "logic_v_max", "voltage_v",
	"v_max_v", "forward_v", "v_reverse_max_v", "v_be_v", "v_ce_sat_v", "v_ceo_max_v", "v_gs_th_v", "v_ds_max_v", "coil_v", "coil_max_v",
	"pull_in_v", "drop_out_v", "armature_max_v",
]
const SPEC_OHMS: PackedStringArray = ["r_int_ohm", "r_internal_ohm", "esr_ohm", "r_ds_on_ohm", "coil_ohm", "contact_ohm", "open_ohm"]
const SPEC_AMPERES: PackedStringArray = ["max_drain_a", "max_contact_a"]
const SPEC_FARADS: PackedStringArray = ["capacitance_default_uf"]
## Fields that name one pin of the part.
const SPEC_PINS: PackedStringArray = ["supply_pin", "return_pin"]
const SPEC_ADC_BITS: Array[int] = [10, 12]
const KB: int = 1024
## simulation.type of the parts that are nothing but a source, see ComponentBehavior.get_supply().
const BATTERY_SIM_TYPES: PackedStringArray = ["battery", "battery_cell", BENCH_SUPPLY_SIM_TYPE]
## simulation.type of the lab power supply, see is_bench_equipment().
const BENCH_SUPPLY_SIM_TYPE: String = "bench_supply"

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
## What the data sheet of the real part says, for display, compatibility checks and memory limits. Empty for parts
## from before they existed, which are never warned about. See _parse_specs().
var specs: Dictionary = {}
## Optional pad grid: { "cols": int, "rows": int, "pitch_mm": float, "origin_offset_mm": Vector2 },
## where origin_offset_mm moves the grid center from the board center along X and Z.
var perfboard_grid: Dictionary = {}
## Optional hole layout of a solderless breadboard, see _parse_breadboard_grid(). It generates every
## entry of `pins` and `internal_nets`.
var breadboard_grid: Dictionary = {}
## Openings that an enclosure needs around this part, such as its USB connector:
## { "shape": "rect" or "circle", "face": one of CUTOUT_FACES, "pos_mm": Vector3, and "size_mm": Vector2
## for a rect or "diameter_mm": float for a circle }, and "kind": one of CUTOUT_KINDS where the JSON has it.
## "through_mm" is there when the part itself fits through the opening: how far it can stick out on a panel.
## See _parse_enclosure_cutouts().
var enclosure_cutouts: Array[Dictionary] = []
## True or false where the JSON says whether the part can be fixed to the inside of an enclosure, null where it leaves
## that to is_panel_mountable().
var panel_mountable: Variant = null
## Holes for the screws that hold a board, { "diameter_mm": float, "positions_mm": Array[Vector2] } with X / Z
## relative to the middle of the part, or {}. See _parse_mounting_holes().
var mounting_holes: Dictionary = {}
## How the part plugs into a breadboard or perfboard, or {} when it does not:
## { "leads": "wire" or "header", "standoff_mm": float, "legs_mm": float, "footprint_mm": pin ID -> Vector2
## (X / Z), "optional_pins": PackedStringArray }.
## Only the pins in the footprint go into holes: "exclude_pins" leaves out headers that point up. The
## optional ones may also end up where the board has no hole.
## See _parse_mount() and PinMounting.
var mount: Dictionary = {}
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
			var pin: Dictionary = {
				"id": pid,
				"pos_mm": Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2])),
				"type": ptype_val as String,
			}
			# `false` is the same as none and says so for a female header
			if pin_dict.get("male_pin", null) != null and not is_same(pin_dict["male_pin"], false):
				_parse_male_pin(pin_dict["male_pin"], pin, errors)
			data.pins.append(pin)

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

	# mount: optional through-hole footprint
	if raw.get("mount", null) != null:
		_parse_mount(raw["mount"], data, errors)

	# enclosure_cutouts: optional array of openings, all in mm
	if raw.get("enclosure_cutouts", null) != null:
		_parse_enclosure_cutouts(raw["enclosure_cutouts"], data, errors)

	# panel_mountable: optional, needs an opening
	if raw.get("panel_mountable", null) != null:
		if not raw["panel_mountable"] is bool:
			errors.append(Loc.t("'panel_mountable' must be true or false."))
		elif raw["panel_mountable"] and data.enclosure_cutouts.is_empty():
			errors.append(Loc.t("'panel_mountable' needs an entry in 'enclosure_cutouts'."))
		else:
			data.panel_mountable = raw["panel_mountable"]

	# mounting_holes: optional screw holes of a board, all in mm
	if raw.get("mounting_holes", null) != null:
		_parse_mounting_holes(raw["mounting_holes"], data, errors)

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
				"min_v", "frequency_hz", "logic_v", "capacitance_f",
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

			if sim_raw.has("adc_max"):
				var adc_val: Variant = sim_raw["adc_max"]
				if (
					not _is_number(adc_val) or float(adc_val) != floorf(float(adc_val))
					or float(adc_val) < 1.0 or float(adc_val) > ADC_MAX_LIMIT
				):
					errors.append("'simulation.adc_max' must be a whole number from 1 to %d." % ADC_MAX_LIMIT)
					sim_ok = false
				else:
					sim_clean["adc_max"] = int(adc_val)

			if sim_raw.has("pwm_hz"):
				if not _is_number(sim_raw["pwm_hz"]) or float(sim_raw["pwm_hz"]) <= 0.0:
					errors.append("'simulation.pwm_hz' must be a number > 0.")
					sim_ok = false
				else:
					sim_clean["pwm_hz"] = float(sim_raw["pwm_hz"])

			if sim_raw.has("pwm_hz_by_pin"):
				var by_pin: Variant = sim_raw["pwm_hz_by_pin"]
				if not (by_pin is Dictionary) or not (by_pin as Dictionary).keys().all(func(pin_id: Variant) -> bool:
					return seen_pin_ids.has(pin_id) and _is_number(by_pin[pin_id]) and float(by_pin[pin_id]) > 0.0
				):
					errors.append("'simulation.pwm_hz_by_pin' must be an object mapping pin_id -> a number > 0.")
					sim_ok = false
				else:
					sim_clean["pwm_hz_by_pin"] = (by_pin as Dictionary).duplicate()

			if sim_raw.has("common"):
				var common_val: Variant = sim_raw["common"]
				if not (common_val is String) or (common_val as String).strip_edges().to_lower() != "cathode":
					errors.append("'simulation.common' must be \"cathode\".")
					sim_ok = false
				else:
					sim_clean["common"] = "cathode"

			var sim_type: String = String(sim_clean.get("type", ""))
			var behavior: ComponentBehavior = ComponentBehaviors.create_for_type(sim_type)
			if not behavior.parse_simulation(sim_raw, sim_clean, errors):
				sim_ok = false
			for req_pin: String in behavior.get_required_pins():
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

			if sim_raw.has("external_power") and not _parse_external_power(sim_raw, data, sim_clean, errors):
				sim_ok = false

			# Preserve any additional custom metadata keys cleanly
			for extra_k: Variant in sim_raw.keys():
				var ek: String = String(extra_k)
				if not sim_clean.has(ek):
					sim_clean[ek] = sim_raw[extra_k]

			if sim_ok:
				data.simulation = sim_clean

	# specs: optional data sheet values
	if raw.get("specs", null) != null:
		_parse_specs(raw["specs"], data, errors)

	for i: int in range(data.pins.size()):
		data._pin_index[data.pins[i]["id"]] = i

	var ok: bool = errors.is_empty()
	return {
		"ok": ok,
		"data": data if ok else null,
		"errors": errors,
	}


## Validates the data sheet values. Unknown fields are kept as they are, like those of "simulation".
static func _parse_specs(raw: Variant, data: ComponentData, errors: PackedStringArray) -> void:
	if not (raw is Dictionary):
		errors.append(Loc.t("'specs' must be an object when provided."))
		return
	var error_count: int = errors.size()
	var clean: Dictionary = (raw as Dictionary).duplicate(true)
	for key: String in SPEC_TEXTS:
		if clean.has(key):
			if not (clean[key] is String) or (clean[key] as String).strip_edges().is_empty():
				errors.append(Loc.t("'specs.%s' must be a non-empty string.") % key)
			else:
				clean[key] = (clean[key] as String).strip_edges()
	for key: String in SPEC_COUNTS:
		if clean.has(key):
			if not _is_whole_number(clean[key]) or float(clean[key]) <= 0.0:
				errors.append(Loc.t("'specs.%s' must be a whole number > 0.") % key)
			else:
				clean[key] = int(clean[key])
	for key: String in SPEC_VOLTS + SPEC_OHMS + SPEC_AMPERES + SPEC_FARADS:
		if clean.has(key):
			if not _is_number(clean[key]) or not is_finite(float(clean[key])) or float(clean[key]) <= 0.0:
				errors.append(Loc.t("'specs.%s' must be a number > 0.") % key)
			else:
				clean[key] = float(clean[key])
	if clean.has("polarized") and not clean["polarized"] is bool:
		errors.append(Loc.t("'specs.polarized' must be true or false."))
	if clean.has("adc_bits"):
		if not _is_whole_number(clean["adc_bits"]) or not int(clean["adc_bits"]) in SPEC_ADC_BITS:
			errors.append(Loc.t("'specs.adc_bits' must be 10 or 12."))
		else:
			clean["adc_bits"] = int(clean["adc_bits"])
	if clean.has("pwm_pins"):
		if not (clean["pwm_pins"] is Array) or not (clean["pwm_pins"] as Array).all(
			func(pin: Variant) -> bool: return _is_whole_number(pin) and float(pin) >= 0.0
		):
			errors.append(Loc.t("'specs.pwm_pins' must be an array of pin numbers."))
		else:
			clean["pwm_pins"] = (clean["pwm_pins"] as Array).map(func(pin: Variant) -> int: return int(pin))

	var pin_ids: Array = data.pins.map(func(pin: Dictionary) -> String: return pin["id"])
	for key: String in SPEC_PINS:
		if clean.has(key) and not pin_ids.has(clean[key]):
			errors.append(Loc.t("'specs.%s' must be a pin of the part.") % key)
	if clean.has("signal_out_pins"):
		if not (clean["signal_out_pins"] is Array) or not (clean["signal_out_pins"] as Array).all(pin_ids.has):
			errors.append(Loc.t("'specs.signal_out_pins' must be an array of pins of the part."))
	if errors.size() > error_count:
		return
	for limits: Array in [["vin_min_v", "vin_max_v"], ["vcc_min_v", "vcc_max_v"]]:
		if clean.has(limits[0]) != clean.has(limits[1]) or float(clean.get(limits[0], 0.0)) > float(clean.get(limits[1], 0.0)):
			errors.append(Loc.t("'specs' needs both '%s' and '%s', with the lower one first.") % limits)
			return
	data.specs = clean


static func _is_whole_number(value: Variant) -> bool:
	return _is_number(value) and is_finite(float(value)) and float(value) == floorf(float(value))


## Validates the supply input of a board. Its pin must not be a rail: a "power" type or a fixed voltage
## would turn the input into a source of its own.
static func _parse_external_power(
	sim_raw: Dictionary, data: ComponentData, sim_clean: Dictionary, errors: PackedStringArray
) -> bool:
	var raw: Variant = sim_raw["external_power"]
	if not (raw is Dictionary):
		errors.append("'simulation.external_power' must be an object when provided.")
		return false
	var pin_id: Variant = raw.get("pin", null)
	var fixed: Variant = sim_raw.get("pin_voltages", {})
	var is_input: bool = pin_id is String and data.pins.any(
		func(pin: Dictionary) -> bool: return pin["id"] == pin_id and not pin["type"] in ["power", "gnd"]
	)
	if not is_input or (fixed is Dictionary and (fixed as Dictionary).has(pin_id)):
		errors.append(
			"'simulation.external_power.pin' must be a pin that is not typed power or gnd and is not"
			+ " in 'pin_voltages'."
		)
		return false
	var limits: Array = [raw.get("min_v", null), raw.get("max_v", null)]
	if not _is_finite_array(limits, 2) or float(limits[0]) <= 0.0 or float(limits[1]) < float(limits[0]):
		errors.append("'simulation.external_power' needs 'min_v' > 0 and 'max_v' >= 'min_v'.")
		return false
	sim_clean["external_power"] = {
		"pin": pin_id, "min_v": float(limits[0]), "max_v": float(limits[1]),
	}
	return true


## Marks a pin that sticks out, so that the connector of a wire is pushed over it instead of into it:
## { "length_mm": how far the connector goes down from "pos_mm", "axis": where the pin points }.
static func _parse_male_pin(raw_male: Variant, pin: Dictionary, errors: PackedStringArray) -> void:
	var length: Variant = raw_male.get("length_mm") if raw_male is Dictionary else null
	var axis: Variant = raw_male.get("axis", [0, 1, 0]) if raw_male is Dictionary else null
	if not _is_number(length) or not is_finite(float(length)) or float(length) < 0.0:
		errors.append("Pin '%s' needs 'male_pin.length_mm' as a number >= 0 mm." % pin["id"])
		return
	if not _is_finite_array(axis, 3) or Vector3(axis[0], axis[1], axis[2]).is_zero_approx():
		errors.append("Pin '%s' needs 'male_pin.axis' as a direction [x, y, z]." % pin["id"])
		return
	pin["male_pin"] = {
		"length_mm": float(length), "axis": Vector3(axis[0], axis[1], axis[2]).normalized(),
	}


## Validates the through-hole footprint. `footprint_mm` lists only the pins whose legs are not straight
## below their "pos_mm", which stays the point where wires attach. All legs together must lie on the
## 2.54 mm pitch.
static func _parse_mount(raw_mount: Variant, data: ComponentData, errors: PackedStringArray) -> void:
	if not (raw_mount is Dictionary):
		errors.append("'mount' must be an object when provided.")
		return
	var error_count: int = errors.size()
	if data.has_pin_grid():
		errors.append("'mount' cannot be used on a board with a pin grid.")
	var leads: Variant = raw_mount.get("leads", "wire")
	if not (leads is String and leads in ["wire", "header"]):
		errors.append("'mount.leads' must be \"wire\" or \"header\".")
	var standoff: Variant = raw_mount.get("standoff_mm", 0.0)
	if not _is_number(standoff) or not is_finite(float(standoff)) or float(standoff) < 0.0:
		errors.append("'mount.standoff_mm' must be a number >= 0 mm.")
	var legs: Variant = raw_mount.get("legs_mm", 0.0)
	if not _is_number(legs) or not is_finite(float(legs)) or float(legs) < 0.0:
		errors.append("'mount.legs_mm' must be a number >= 0 mm.")
	elif float(legs) > 0.0 and not (leads is String and leads == "header"):
		errors.append("'mount.legs_mm' needs \"header\" leads.")
	var raw_footprint: Variant = raw_mount.get("footprint_mm", {})
	if not (raw_footprint is Dictionary):
		errors.append("'mount.footprint_mm' must be an object mapping pin_id -> [x, z].")
	var excluded: Variant = raw_mount.get("exclude_pins", [])
	if not (excluded is Array):
		errors.append("'mount.exclude_pins' must be an array of pin IDs.")
	var raw_optional: Variant = raw_mount.get("optional_pins", [])
	if not (raw_optional is Array):
		errors.append("'mount.optional_pins' must be an array of pin IDs.")
	elif not (raw_optional as Array).is_empty() and not (leads is String and leads == "header"):
		errors.append("'mount.optional_pins' needs \"header\" leads.")
	if errors.size() > error_count:
		return

	var footprint: Dictionary = {}
	for pin: Dictionary in data.pins:
		footprint[pin["id"]] = Vector2(pin["pos_mm"].x, pin["pos_mm"].z)
	for pin_id: Variant in excluded:
		if not footprint.erase(pin_id):
			errors.append("'mount.exclude_pins' has the unknown or repeated pin '%s'." % pin_id)
			return
	if footprint.size() < 2:
		errors.append("'mount' needs at least 2 pins.")
		return
	for pin_id: Variant in raw_footprint:
		if not footprint.has(pin_id) or not _is_finite_array(raw_footprint[pin_id], 2):
			errors.append("'mount.footprint_mm' needs known pin ids with [x, z] in mm, unlike '%s'." % pin_id)
			return
		footprint[pin_id] = Vector2(float(raw_footprint[pin_id][0]), float(raw_footprint[pin_id][1]))
	var optional := PackedStringArray()
	for pin_id: Variant in raw_optional:
		if not footprint.has(pin_id) or optional.has(pin_id):
			errors.append("'mount.optional_pins' has the unknown or repeated pin '%s'." % pin_id)
			return
		optional.append(pin_id)
	if footprint.size() - optional.size() < 2:
		errors.append("'mount' needs at least 2 pins that are not optional.")
		return

	var first_mm: Vector2 = footprint.values()[0]
	var taken: Dictionary = {}
	for pin_id: String in footprint:
		var steps: Vector2 = (footprint[pin_id] - first_mm) / MOUNT_PITCH_MM
		var off_mm: Vector2 = (steps - steps.round()).abs() * MOUNT_PITCH_MM
		if maxf(off_mm.x, off_mm.y) > MOUNT_TOLERANCE_MM or taken.has(Vector2i(steps.round())):
			errors.append("'mount' puts pin '%s' off the 2.54 mm pitch or onto another pin." % pin_id)
			return
		taken[Vector2i(steps.round())] = true
	data.mount = {
		"leads": leads, "standoff_mm": float(standoff), "legs_mm": float(legs), "footprint_mm": footprint,
		"optional_pins": optional,
	}


## True for parts that plug into a breadboard or perfboard.
func is_mountable() -> bool:
	return not mount.is_empty()


## The pins that go into holes, in the order of `pins`.
func get_mount_pins() -> Array[Dictionary]:
	return pins.filter(func(pin: Dictionary) -> bool: return is_mount_pin(pin["id"]))


func is_mount_pin(pin_id: String) -> bool:
	return is_mountable() and mount["footprint_mm"].has(pin_id)


## Height of the underside of the part above its origin: 0.0 for one that lies on the bench, more for a board
## that stands on its header. What is below goes into the board when the part is mounted.
func get_mount_underside_mm() -> float:
	var legs_mm: float = mount["legs_mm"]
	return legs_mm + float(mount["standoff_mm"]) if legs_mm > 0.0 else 0.0


## Where a pin's leg leaves the part, as X / Z relative to its origin.
func get_mount_offset_mm(pin_id: String) -> Vector2:
	return mount["footprint_mm"][pin_id]


## Validates the openings for an enclosure and stores them only when all are valid. `pos_mm` is the center
## of the opening on that side of the part, in the coordinates of its pins. The first element of `size_mm`
## runs along X (Z on the left and right), the second along Y (Z on the top and bottom).
static func _parse_enclosure_cutouts(
	raw_cutouts: Variant, data: ComponentData, errors: PackedStringArray
) -> void:
	if not (raw_cutouts is Array):
		errors.append("'enclosure_cutouts' must be an array when provided.")
		return
	var error_count: int = errors.size()
	var cutouts: Array[Dictionary] = []
	for i: int in range((raw_cutouts as Array).size()):
		var entry: Variant = raw_cutouts[i]
		if not (entry is Dictionary):
			errors.append("Enclosure cutout at index %d must be an object." % i)
			continue
		var raw_cutout: Dictionary = entry
		var shape: Variant = raw_cutout.get("shape", null)
		if not (shape is String) or not shape in ["rect", "circle"]:
			errors.append("Enclosure cutout at index %d has an invalid 'shape' (expected: rect, circle)." % i)
			continue
		var face: Variant = raw_cutout.get("face", null)
		if not (face is String) or not CUTOUT_FACES.has(face):
			errors.append(
				"Enclosure cutout at index %d has an invalid 'face' (expected: %s)."
				% [i, ", ".join(CUTOUT_FACES)]
			)
			continue
		var pos: Variant = raw_cutout.get("pos_mm", null)
		if not _is_finite_array(pos, 3):
			errors.append("Enclosure cutout at index %d must have 'pos_mm' as a 3-element numeric array." % i)
			continue
		var pos_mm := Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
		var half_mm: Vector3 = data.dimensions_mm * 0.5
		if (pos_mm - Vector3(0.0, half_mm.y, 0.0)).abs().max(half_mm) != half_mm:
			errors.append("Enclosure cutout at index %d has a 'pos_mm' outside 'dimensions_mm'." % i)
			continue

		var cutout: Dictionary = { "shape": shape, "face": face, "pos_mm": pos_mm }
		if raw_cutout.get("kind", null) != null:
			var kind: Variant = raw_cutout["kind"]
			if not (kind is String) or not CUTOUT_KINDS.has(kind):
				errors.append(
					Loc.t("Enclosure cutout at index %d has an invalid 'kind' (expected: %s).") % [i, ", ".join(CUTOUT_KINDS)]
				)
				continue
			cutout["kind"] = kind
		if shape == "rect":
			var size: Variant = raw_cutout.get("size_mm", null)
			if not _is_finite_array(size, 2) or float(size[0]) <= 0.0 or float(size[1]) <= 0.0:
				errors.append("Enclosure cutout at index %d needs 'size_mm' as two numbers > 0 mm." % i)
				continue
			cutout["size_mm"] = Vector2(float(size[0]), float(size[1]))
		else:
			var diameter: Variant = raw_cutout.get("diameter_mm", null)
			if not _is_number(diameter) or not is_finite(float(diameter)) or float(diameter) <= 0.0:
				errors.append("Enclosure cutout at index %d needs 'diameter_mm' as a number > 0 mm." % i)
				continue
			cutout["diameter_mm"] = float(diameter)
		if raw_cutout.get("through_mm", null) != null:
			var through: Variant = raw_cutout["through_mm"]
			if not _is_number(through) or not is_finite(float(through)) or float(through) <= 0.0:
				errors.append(Loc.t("Enclosure cutout at index %d needs 'through_mm' as a number > 0 mm.") % i)
				continue
			cutout["through_mm"] = float(through)
		if raw_cutout.has("diameter_mm" if shape == "rect" else "size_mm"):
			errors.append("Enclosure cutout at index %d mixes 'size_mm' (rect) and 'diameter_mm' (circle)." % i)
			continue
		cutouts.append(cutout)
	if errors.size() == error_count:
		data.enclosure_cutouts = cutouts


## The opening that decides which side of the part looks out of an enclosure when it is fixed to the inside of it: the
## first one. {} without any.
func get_panel_cutout() -> Dictionary:
	return enclosure_cutouts[0] if not enclosure_cutouts.is_empty() else {}


## True for parts that can be fixed to the inside of the lid or a wall. Everything that only has openings for people to
## see, hear or touch can, unless its JSON says otherwise. A sensor has to say it.
func is_panel_mountable() -> bool:
	if panel_mountable != null:
		return panel_mountable
	return not enclosure_cutouts.is_empty() and enclosure_cutouts.all(
		func(cutout: Dictionary) -> bool: return PANEL_KINDS.has(cutout.get("kind", ""))
	)


## Validates the screw holes of a board. Each hole lies inside the outline and clear of the others.
static func _parse_mounting_holes(raw_holes: Variant, data: ComponentData, errors: PackedStringArray) -> void:
	if not (raw_holes is Dictionary):
		errors.append(Loc.t("'mounting_holes' must be an object when provided."))
		return
	var diameter: Variant = raw_holes.get("diameter_mm", null)
	if not _is_number(diameter) or not is_finite(float(diameter)) or float(diameter) <= 0.0:
		errors.append(Loc.t("'mounting_holes.diameter_mm' must be a number > 0 mm."))
		return
	var raw_positions: Variant = raw_holes.get("positions_mm", null)
	if not (raw_positions is Array) or (raw_positions as Array).is_empty():
		errors.append(Loc.t("'mounting_holes.positions_mm' must be a non-empty array of [x, z]."))
		return
	var diameter_mm: float = float(diameter)
	var limit_mm: Vector2 = (Vector2(data.dimensions_mm.x, data.dimensions_mm.z) - Vector2.ONE * diameter_mm) * 0.5
	var positions: Array[Vector2] = []
	for i: int in (raw_positions as Array).size():
		var raw_position: Variant = raw_positions[i]
		if not _is_finite_array(raw_position, 2):
			errors.append(Loc.t("Mounting hole at index %d must be two numbers in mm.") % i)
			return
		var at_mm := Vector2(float(raw_position[0]), float(raw_position[1]))
		if absf(at_mm.x) > limit_mm.x or absf(at_mm.y) > limit_mm.y:
			errors.append(Loc.t("Mounting hole at index %d does not fit inside 'dimensions_mm'.") % i)
			return
		if positions.any(func(other_mm: Vector2) -> bool: return other_mm.distance_to(at_mm) < diameter_mm):
			errors.append(Loc.t("Mounting hole at index %d overlaps another one.") % i)
			return
		positions.append(at_mm)
	data.mounting_holes = { "diameter_mm": diameter_mm, "positions_mm": positions }


static func _is_finite_array(value: Variant, size: int) -> bool:
	return (
		value is Array and (value as Array).size() == size
		and (value as Array).all(func(item: Variant) -> bool:
			return _is_number(item) and is_finite(float(item)))
	)


func get_localized_name() -> String:
	return Loc.t(name)


func get_localized_description() -> String:
	return Loc.t(description)


func get_localized_category() -> String:
	return Loc.t(category)


func get_dimensions_text() -> String:
	return Loc.t("%s × %s × %s mm") % [
		_format_mm(dimensions_mm.x),
		_format_mm(dimensions_mm.y),
		_format_mm(dimensions_mm.z),
	]


func has_perfboard_grid() -> bool:
	return not perfboard_grid.is_empty()


## True for boards that run a sketch. Supplies are also in "Boards", but have no signal pins, or are batteries whose ends are
## neither power nor gnd.
func is_mcu_board() -> bool:
	return category == "Boards" and not get_sim_type() in BATTERY_SIM_TYPES and pins.any(
		func(pin: Dictionary) -> bool: return not (pin["type"] in ["power", "gnd"])
	)


## True for instruments that stand on the bench beside a circuit and never go into its enclosure.
func is_bench_equipment() -> bool:
	return get_sim_type() == BENCH_SUPPLY_SIM_TYPE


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


## Voltage of a HIGH output pin and of a full-scale analogRead(). Boards whose JSON has no logic_v run
## their logic at voltage_v.
func get_logic_v() -> float:
	return get_sim_float("logic_v", get_sim_float("voltage_v", DEFAULT_LOGIC_V))


## What analogRead() returns at get_logic_v(): 4095 for 12 bits, 1023 for 10 bits.
func get_adc_max() -> int:
	return int(get_sim_float("adc_max", DEFAULT_ADC_MAX))


## The supply input of a board, { "pin", "min_v", "max_v" }, or {} when it has none.
func get_external_power() -> Dictionary:
	return simulation.get("external_power", {})


## Highest voltage that the signal pins of this board survive, or INF where its specs do not say.
func get_logic_v_tolerant_max() -> float:
	return float(specs.get("logic_v_tolerant_max", INF))


## Numbers of the pins that can do PWM, as a sketch writes them. Empty when every output can.
func get_pwm_pins() -> Array:
	return specs.get("pwm_pins", [])


## Frequency of analogWrite() on this pin. Two pins of an AVR hang on a faster timer than the others.
func get_pwm_hz(pin_id: String) -> float:
	var by_pin: Dictionary = simulation.get("pwm_hz_by_pin", {})
	return float(by_pin[pin_id]) if by_pin.has(pin_id) else get_sim_float("pwm_hz", DEFAULT_PWM_HZ)


func get_eeprom_bytes() -> int:
	return int(specs.get("eeprom_bytes", 0))


## Pin that the supply of this part goes to, and the one it returns from. "" when it has none.
func get_supply_pin() -> String:
	return String(specs.get("supply_pin", _find_pin_of_type("power")))


func get_return_pin() -> String:
	return String(specs.get("return_pin", _find_pin_of_type("gnd")))


func _find_pin_of_type(type: String) -> String:
	for pin: Dictionary in pins:
		if pin["type"] == type:
			return pin["id"]
	return ""


## What this part must not be combined with, or "".
func get_restrictions() -> String:
	return Loc.t(String(specs.get("incompatible_with", specs.get("incompatible_notes", ""))))


## One line for lists: "16 MHz · 32 KB Flash · 2 KB SRAM · 5V" for boards, "5V · PWM" for other parts. "" without specs.
func get_specs_summary() -> String:
	if specs.has("badge"):
		return Loc.t(String(specs["badge"]))
	var parts: PackedStringArray = []
	if specs.has("clock_mhz"):
		parts.append(Loc.t("%d MHz") % specs["clock_mhz"])
	if specs.has("flash_kb"):
		parts.append(Loc.t("%s Flash") % format_kb(specs["flash_kb"]))
	if specs.has("sram_kb"):
		parts.append(Loc.t("%s SRAM") % format_kb(specs["sram_kb"]))
	if specs.has("mcu"):
		parts.append(format_volts(get_logic_v()))
	if specs.has("vcc_min_v"):
		parts.append(get_supply_range_text())
	if specs.has("interface"):
		parts.append(Loc.t(String(specs["interface"])))
	return " · ".join(parts)


## "4.5–5.5V", or "" for a part without a supply range.
func get_supply_range_text() -> String:
	if not specs.has("vcc_min_v"):
		return ""
	return Loc.t("%.1f–%.1fV") % [specs["vcc_min_v"], specs["vcc_max_v"]]


## "5V" or "3.3V".
static func format_volts(volts: float) -> String:
	return Loc.t("%sV") % _format_mm(volts)


## Formatted number without trailing ".0", e.g. "6", "3.3", "0.25".
static func format_number(value: float) -> String:
	return _format_mm(value)


## "32 KB" or "4 MB".
static func format_kb(kilobytes: int) -> String:
	if kilobytes >= KB and kilobytes % KB == 0:
		@warning_ignore("integer_division")
		return Loc.t("%d MB") % (kilobytes / KB)
	return Loc.t("%d KB") % kilobytes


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
