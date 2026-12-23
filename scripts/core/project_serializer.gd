class_name ProjectSerializer
extends RefCounted
## Serializes and deserializes MicroLab 3D workbench projects as JSON files
## in user://projects/<name>.microlab.json.
## All spatial measurements in saved JSON files are strictly in millimeters (mm),
## and Y rotations are stored in degrees (rot_y_deg).

const SCHEMA_VERSION: int = 1
const PROJECTS_DIR: String = "user://projects"
## Projects that ship with the app. They are only read: saving goes to PROJECTS_DIR.
const EXAMPLES_DIR: String = "res://data/examples"
const FILE_EXTENSION: String = ".microlab.json"
const MAX_NAME_LENGTH: int = 64

## Scene-handoff path set by MainMenu ("Open Project") and consumed by Workshop._ready().
static var _pending_project_path: String = ""


## Queues a .microlab.json file path to be loaded automatically when workshop.tscn opens.
static func request_open_project(file_path: String) -> void:
	_pending_project_path = file_path.strip_edges()


static func peek_pending_project_path() -> String:
	return _pending_project_path


## Returns and clears the queued project file path (empty string if none).
static func consume_pending_project_path() -> String:
	var path: String = _pending_project_path
	_pending_project_path = ""
	return path


static func clear_pending_project_path() -> void:
	_pending_project_path = ""


## Sanitizes a user-typed project name into a safe Windows/cross-platform file stem.
## Returns "" if no valid characters remain.
static func sanitize_project_name(raw_name: String) -> String:
	var trimmed: String = raw_name.strip_edges()
	if trimmed.to_lower().ends_with(FILE_EXTENSION):
		trimmed = trimmed.substr(0, trimmed.length() - FILE_EXTENSION.length()).strip_edges()
	elif trimmed.to_lower().ends_with(".json"):
		trimmed = trimmed.substr(0, trimmed.length() - 5).strip_edges()

	if trimmed.is_empty():
		return ""

	var forbidden: String = "/\\:*?\"<>|"
	var out: String = ""
	var pending_sep: bool = false
	for i: int in trimmed.length():
		var ch: String = trimmed.substr(i, 1)
		var code: int = ch.unicode_at(0)
		if code < 32 or forbidden.contains(ch) or ch == " " or ch == "\t":
			if not out.is_empty():
				pending_sep = true
		else:
			if pending_sep and not out.ends_with("_"):
				out += "_"
			pending_sep = false
			out += ch

	# Trim leading/trailing dots and spaces (Windows disallows trailing dots/spaces).
	while not out.is_empty() and (out.ends_with(".") or out.ends_with(" ")):
		out = out.substr(0, out.length() - 1)
	while not out.is_empty() and (out.begins_with(".") or out.begins_with(" ")):
		out = out.substr(1)

	if out.length() > MAX_NAME_LENGTH:
		out = out.substr(0, MAX_NAME_LENGTH)
		while not out.is_empty() and (out.ends_with(".") or out.ends_with(" ")):
			out = out.substr(0, out.length() - 1)

	# Guard against Windows reserved device names.
	var upper: String = out.to_upper()
	var reserved: Array[String] = [
		"CON", "PRN", "AUX", "NUL",
		"COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
		"LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9",
	]
	if reserved.has(upper):
		out = "project_%s" % out

	return out


## Builds the full path `<dir_path>/<sanitized_name>.microlab.json`, or "" if invalid.
static func make_project_path(project_name: String, dir_path: String = PROJECTS_DIR) -> String:
	var clean_name: String = sanitize_project_name(project_name)
	if clean_name.is_empty():
		return ""
	var base_dir: String = dir_path.strip_edges()
	if base_dir.is_empty():
		base_dir = PROJECTS_DIR
	if base_dir.ends_with("/") or base_dir.ends_with("\\"):
		base_dir = base_dir.substr(0, base_dir.length() - 1)
	return "%s/%s%s" % [base_dir, clean_name, FILE_EXTENSION]


static func ensure_projects_dir(dir_path: String = PROJECTS_DIR) -> Error:
	var abs_dir: String = ProjectSettings.globalize_path(dir_path)
	if DirAccess.dir_exists_absolute(abs_dir):
		return OK
	return DirAccess.make_dir_recursive_absolute(abs_dir)


## Serializes live ComponentInstances and WireInstances into a schema v1 Dictionary (all positions in mm).
## A flipped perfboard is saved in its resting pose: the flip is only a view and is never written.
static func serialize_state(
	project_name: String,
	components: Array[ComponentInstance],
	wires: Array[WireInstance]
) -> Dictionary:
	var clean_name: String = sanitize_project_name(project_name)
	if clean_name.is_empty():
		clean_name = "untitled"

	var live_comp_ids: Dictionary = {}
	var comp_entries: Array[Dictionary] = []

	for comp: ComponentInstance in components:
		if comp == null or not is_instance_valid(comp) or comp.is_queued_for_deletion():
			continue
		if comp.is_ghost or comp.component_data == null or comp.instance_id.is_empty():
			continue
		var pos_mm: Vector3 = comp.get_position_mm()
		var rot_y_deg: float = comp.get_rotation_deg()
		live_comp_ids[comp.instance_id] = true
		var entry: Dictionary = {
			"instance_id": comp.instance_id,
			"component_id": comp.component_data.id,
			"pos_mm": [
				snappedf(pos_mm.x, 0.001),
				snappedf(pos_mm.y, 0.001),
				snappedf(pos_mm.z, 0.001),
			],
			"rot_y_deg": snappedf(rot_y_deg, 0.01),
		}
		if comp.is_potentiometer():
			entry["wiper_position"] = snappedf(comp.get_wiper_position(), 0.0001)
		if comp.is_temperature_sensor():
			entry["temperature_c"] = snappedf(comp.get_temperature_c(), 0.0001)
		if comp.is_distance_sensor():
			entry["distance_cm"] = snappedf(comp.get_distance_cm(), 0.0001)
		_write_solder(comp.get_solder(), entry)
		if not comp.get_firmware_code().is_empty():
			entry["firmware_code"] = comp.get_firmware_code()
		comp_entries.append(entry)

	var wire_entries: Array[Dictionary] = []
	for wire: WireInstance in wires:
		if wire == null or not is_instance_valid(wire) or wire.is_queued_for_deletion():
			continue
		var d: WireData = wire.wire_data
		if d == null:
			continue
		if not live_comp_ids.has(d.component_a_id) or not live_comp_ids.has(d.component_b_id):
			continue
		wire_entries.append({
			"from_instance_id": d.component_a_id,
			"from_pin_id": d.pin_a_id,
			"to_instance_id": d.component_b_id,
			"to_pin_id": d.pin_b_id,
			"color": "#" + d.color.to_html(false),
		})

	return {
		"schema_version": SCHEMA_VERSION,
		"project_name": clean_name,
		"saved_at": Time.get_datetime_string_from_system(false, false),
		"components": comp_entries,
		"wires": wire_entries,
	}


## Saves the current workbench state to `<dir_path>/<sanitized_name>.microlab.json`.
## Returns { "ok": bool, "error": String, "path": String, "project_name": String, "data": Dictionary }.
static func save_project(
	project_name: String,
	components: Array[ComponentInstance],
	wires: Array[WireInstance],
	dir_path: String = PROJECTS_DIR
) -> Dictionary:
	var clean_name: String = sanitize_project_name(project_name)
	if clean_name.is_empty():
		return {
			"ok": false,
			"error": "Please enter a valid project name.",
			"path": "",
			"project_name": "",
			"data": {},
		}

	if dir_path.strip_edges().simplify_path().begins_with(EXAMPLES_DIR):
		return {
			"ok": false,
			"error": "Built-in examples cannot be overwritten.",
			"path": "",
			"project_name": clean_name,
			"data": {},
		}

	var dir_err: Error = ensure_projects_dir(dir_path)
	if dir_err != OK:
		return {
			"ok": false,
			"error": "Could not create projects folder (%s)." % error_string(dir_err),
			"path": "",
			"project_name": clean_name,
			"data": {},
		}

	var full_path: String = make_project_path(clean_name, dir_path)
	var payload: Dictionary = serialize_state(clean_name, components, wires)
	var json_text: String = JSON.stringify(payload, "\t", false) + "\n"

	var file := FileAccess.open(full_path, FileAccess.WRITE)
	if file == null:
		var open_err: Error = FileAccess.get_open_error()
		return {
			"ok": false,
			"error": "Could not write project file (%s)." % error_string(open_err),
			"path": full_path,
			"project_name": clean_name,
			"data": {},
		}

	file.store_string(json_text)
	file.close()

	return {
		"ok": true,
		"error": "",
		"path": full_path,
		"project_name": clean_name,
		"data": payload,
	}


## Reads and validates a `.microlab.json` file from disk.
## Returns { "ok": bool, "error": String, "path": String, "project_name": String, "data": Dictionary }.
static func load_project_file(
	file_path: String,
	registry: ComponentRegistry = null
) -> Dictionary:
	var clean_path: String = file_path.strip_edges()
	if clean_path.is_empty():
		return {
			"ok": false,
			"error": "Project path is empty.",
			"path": "",
			"project_name": "",
			"data": {},
		}
	if not FileAccess.file_exists(clean_path):
		return {
			"ok": false,
			"error": "Project file not found: %s" % clean_path,
			"path": clean_path,
			"project_name": "",
			"data": {},
		}

	var raw_text: String = FileAccess.get_file_as_string(clean_path)
	var json := JSON.new()
	var parse_err: Error = json.parse(raw_text)
	if parse_err != OK:
		return {
			"ok": false,
			"error": "Invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()],
			"path": clean_path,
			"project_name": "",
			"data": {},
		}

	if not (json.data is Dictionary):
		return {
			"ok": false,
			"error": "Project root JSON value must be an object.",
			"path": clean_path,
			"project_name": "",
			"data": {},
		}

	var data: Dictionary = json.data as Dictionary
	var validation: Dictionary = validate_project_dict(data, registry)
	if not bool(validation.get("ok", false)):
		return {
			"ok": false,
			"error": String(validation.get("error", "Invalid project schema.")),
			"path": clean_path,
			"project_name": "",
			"data": {},
		}

	var fallback_stem: String = extract_project_name_from_path(clean_path)
	var proj_name: String = sanitize_project_name(String(data.get("project_name", fallback_stem)))
	if proj_name.is_empty():
		proj_name = fallback_stem if not fallback_stem.is_empty() else "project"

	return {
		"ok": true,
		"error": "",
		"path": clean_path,
		"project_name": proj_name,
		"data": data,
	}


## Validates a parsed project Dictionary against schema version 1 (and optionally ComponentRegistry).
static func validate_project_dict(
	data: Dictionary,
	registry: ComponentRegistry = null
) -> Dictionary:
	if not data.has("schema_version"):
		return { "ok": false, "error": "Missing 'schema_version'." }

	var ver_var: Variant = data.get("schema_version")
	if not (ver_var is int or ver_var is float):
		return { "ok": false, "error": "'schema_version' must be a number." }
	var ver: int = int(ver_var)
	if ver != SCHEMA_VERSION:
		return {
			"ok": false,
			"error": "Unsupported schema_version %d (expected %d)." % [ver, SCHEMA_VERSION],
		}

	if not (data.get("components") is Array):
		return { "ok": false, "error": "'components' must be an array." }
	if not (data.get("wires") is Array):
		return { "ok": false, "error": "'wires' must be an array." }

	var comps: Array = data.get("components") as Array
	var instance_to_comp_id: Dictionary = {}

	for i: int in comps.size():
		if not (comps[i] is Dictionary):
			return { "ok": false, "error": "Component entry #%d must be an object." % i }
		var entry: Dictionary = comps[i] as Dictionary
		var inst_id: String = String(entry.get("instance_id", "")).strip_edges()
		var comp_id: String = String(entry.get("component_id", "")).strip_edges()
		if inst_id.is_empty():
			return { "ok": false, "error": "Component entry #%d has empty 'instance_id'." % i }
		if comp_id.is_empty():
			return { "ok": false, "error": "Component '%s' has empty 'component_id'." % inst_id }
		if instance_to_comp_id.has(inst_id):
			return { "ok": false, "error": "Duplicate component instance_id '%s'." % inst_id }
		if registry != null and registry.get_component(comp_id) == null:
			return {
				"ok": false,
				"error": "Unknown component_id '%s' on instance '%s'." % [comp_id, inst_id],
			}
		var pos_res: Dictionary = parse_pos_mm(entry.get("pos_mm"))
		if not bool(pos_res.get("ok", false)):
			return {
				"ok": false,
				"error": "Component '%s' has invalid 'pos_mm'." % inst_id,
			}
		var rot_var: Variant = entry.get("rot_y_deg", 0.0)
		if not (rot_var is int or rot_var is float):
			return {
				"ok": false,
				"error": "Component '%s' has non-numeric 'rot_y_deg'." % inst_id,
			}
		# Optional (absent in saves made before potentiometers existed).
		if entry.has("wiper_position") and not _is_num(entry["wiper_position"]):
			return {
				"ok": false,
				"error": "Component '%s' has non-numeric 'wiper_position'." % inst_id,
			}
		var cdata: ComponentData = registry.get_component(comp_id) if registry != null else null
		var measurement_error: String = _validate_measurements(entry, cdata)
		if not measurement_error.is_empty():
			return { "ok": false, "error": "Component '%s' %s" % [inst_id, measurement_error] }
		# Optional (absent on other parts, unsoldered boards and saves made before soldering existed).
		var solder_error: String = _validate_solder(entry, cdata)
		if not solder_error.is_empty():
			return { "ok": false, "error": "Component '%s' %s" % [inst_id, solder_error] }
		# Optional (absent on other parts, boards without a sketch and saves made before the code editor).
		if entry.has("firmware_code"):
			if not (entry["firmware_code"] is String):
				return {
					"ok": false,
					"error": "Component '%s' has a 'firmware_code' that is not text." % inst_id,
				}
			if cdata != null and not cdata.is_mcu_board():
				return {
					"ok": false,
					"error": "Component '%s' has 'firmware_code' but is not a programmable board." % inst_id,
				}
		instance_to_comp_id[inst_id] = comp_id

	var wires: Array = data.get("wires") as Array
	var seen_pairs: Dictionary = {}

	for i: int in wires.size():
		if not (wires[i] is Dictionary):
			return { "ok": false, "error": "Wire entry #%d must be an object." % i }
		var wentry: Dictionary = wires[i] as Dictionary
		var from_inst: String = String(wentry.get("from_instance_id", "")).strip_edges()
		var from_pin: String = String(wentry.get("from_pin_id", "")).strip_edges()
		var to_inst: String = String(wentry.get("to_instance_id", "")).strip_edges()
		var to_pin: String = String(wentry.get("to_pin_id", "")).strip_edges()

		if from_inst.is_empty() or from_pin.is_empty() or to_inst.is_empty() or to_pin.is_empty():
			return { "ok": false, "error": "Wire entry #%d is missing endpoint IDs." % i }
		if not instance_to_comp_id.has(from_inst):
			return {
				"ok": false,
				"error": "Wire #%d references unknown from_instance_id '%s'." % [i, from_inst],
			}
		if not instance_to_comp_id.has(to_inst):
			return {
				"ok": false,
				"error": "Wire #%d references unknown to_instance_id '%s'." % [i, to_inst],
			}
		if from_inst == to_inst and from_pin == to_pin:
			return { "ok": false, "error": "Wire #%d connects pin '%s:%s' to itself." % [i, from_inst, from_pin] }

		if registry != null:
			var cdata_a: ComponentData = registry.get_component(String(instance_to_comp_id[from_inst]))
			var cdata_b: ComponentData = registry.get_component(String(instance_to_comp_id[to_inst]))
			if cdata_a != null and cdata_a.get_pin(from_pin).is_empty():
				return {
					"ok": false,
					"error": "Wire #%d references unknown pin '%s' on '%s'." % [i, from_pin, from_inst],
				}
			if cdata_b != null and cdata_b.get_pin(to_pin).is_empty():
				return {
					"ok": false,
					"error": "Wire #%d references unknown pin '%s' on '%s'." % [i, to_pin, to_inst],
				}

		var pair_key: String = WireData.make_pair_key(from_inst, from_pin, to_inst, to_pin)
		if seen_pairs.has(pair_key):
			return { "ok": false, "error": "Duplicate wire between '%s'" % pair_key }
		seen_pairs[pair_key] = true

		if wentry.has("color"):
			var color_res: Dictionary = parse_wire_color(wentry.get("color"))
			if not bool(color_res.get("ok", false)):
				return { "ok": false, "error": "Wire #%d has invalid 'color'." % i }

	return { "ok": true, "error": "" }


## Lists all valid `.microlab.json` files inside dir_path, sorted newest-first (then alphabetically).
static func list_saved_projects(dir_path: String = PROJECTS_DIR) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	# Not as a path on disk: in an exported app res:// only exists inside the pack
	if not DirAccess.dir_exists_absolute(dir_path):
		return results

	var dir := DirAccess.open(dir_path)
	if dir == null:
		return results

	var base_dir: String = dir_path.strip_edges()
	if base_dir.ends_with("/") or base_dir.ends_with("\\"):
		base_dir = base_dir.substr(0, base_dir.length() - 1)

	dir.list_dir_begin()
	while true:
		var fname: String = dir.get_next()
		if fname.is_empty():
			break
		if dir.current_is_dir():
			continue
		if not fname.to_lower().ends_with(FILE_EXTENSION):
			continue

		var full_path: String = "%s/%s" % [base_dir, fname]
		var mod_unix: int = int(FileAccess.get_modified_time(full_path))
		var stem_name: String = extract_project_name_from_path(fname)

		var loaded: Dictionary = load_project_file(full_path)
		if not bool(loaded.get("ok", false)):
			continue
		var pdata: Dictionary = loaded.get("data", {}) as Dictionary
		var comps: Array = pdata.get("components", []) as Array
		var wires: Array = pdata.get("wires", []) as Array

		results.append({
			"name": String(loaded.get("project_name", stem_name)),
			"file_name": fname,
			"path": full_path,
			"modified_unix": mod_unix,
			"saved_at": String(pdata.get("saved_at", "")),
			"component_count": comps.size(),
			"wire_count": wires.size(),
		})
	dir.list_dir_end()

	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ma: int = int(a.get("modified_unix", 0))
		var mb: int = int(b.get("modified_unix", 0))
		if ma != mb:
			return ma > mb
		return String(a.get("name", "")).naturalnocasecmp_to(String(b.get("name", ""))) < 0
	)
	return results


## Lists the built-in example projects in the order of their file names (01_, 02_, ...).
static func list_example_projects(dir_path: String = EXAMPLES_DIR) -> Array[Dictionary]:
	var results: Array[Dictionary] = list_saved_projects(dir_path)
	results.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["file_name"]) < String(b["file_name"])
	)
	return results


static func delete_project_file(file_path: String) -> bool:
	if not FileAccess.file_exists(file_path):
		return false
	var abs_path: String = ProjectSettings.globalize_path(file_path)
	return DirAccess.remove_absolute(abs_path) == OK


static func extract_project_name_from_path(file_path: String) -> String:
	var fname: String = file_path.get_file()
	if fname.to_lower().ends_with(FILE_EXTENSION):
		return fname.substr(0, fname.length() - FILE_EXTENSION.length())
	return fname.get_basename()


## Parses `pos_mm` from `[x, y, z]` or `{"x": x, "y": y, "z": z}`.
static func parse_pos_mm(raw: Variant) -> Dictionary:
	if raw is Array:
		var arr: Array = raw as Array
		if arr.size() == 3 and _is_num(arr[0]) and _is_num(arr[1]) and _is_num(arr[2]):
			return {
				"ok": true,
				"pos_mm": Vector3(float(arr[0]), float(arr[1]), float(arr[2])),
			}
	elif raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		if _is_num(d.get("x")) and _is_num(d.get("y")) and _is_num(d.get("z")):
			return {
				"ok": true,
				"pos_mm": Vector3(float(d["x"]), float(d["y"]), float(d["z"])),
			}
	return { "ok": false, "pos_mm": Vector3.ZERO }


## Parses a hex color string (`"#rrggbb"` / `"rrggbb"`) or `[r, g, b]` float array.
static func parse_wire_color(raw: Variant) -> Dictionary:
	if raw is String:
		var s: String = (raw as String).strip_edges()
		if Color.html_is_valid(s):
			return { "ok": true, "color": Color.html(s) }
	elif raw is Array:
		var arr: Array = raw as Array
		if (arr.size() == 3 or arr.size() == 4) and _is_num(arr[0]) and _is_num(arr[1]) and _is_num(arr[2]):
			var alpha: float = float(arr[3]) if arr.size() == 4 and _is_num(arr[3]) else 1.0
			return {
				"ok": true,
				"color": Color(float(arr[0]), float(arr[1]), float(arr[2]), alpha),
			}
	return { "ok": false, "color": WireData.FALLBACK_COLOR }


## Converts a validated component entry's solder fields into a SolderData snapshot.
static func parse_solder(entry: Dictionary) -> Dictionary:
	var bridges: Array[PackedStringArray] = []
	for pair: Array in entry.get("solder_bridges", []):
		bridges.append(PackedStringArray(pair))
	return {
		"soldered_pads": PackedStringArray(entry.get("solder_pads", []) as Array),
		"solder_bridges": bridges,
	}


## Adds the solder fields to a component entry, leaving out whichever is empty.
static func _write_solder(solder: SolderData, entry: Dictionary) -> void:
	if solder == null or solder.is_empty():
		return
	entry["solder_pads"] = Array(solder.get_pads())
	var bridges: Array = []
	for pair: PackedStringArray in solder.get_bridges():
		bridges.append(Array(pair))
	if not bridges.is_empty():
		entry["solder_bridges"] = bridges


## Returns what is wrong with an entry's optional 'temperature_c' and 'distance_cm', or "" when they are
## valid or absent (as in saves made before these sensors worked).
static func _validate_measurements(entry: Dictionary, cdata: ComponentData) -> String:
	var error: String = _validate_measurement(
		entry, cdata, "temperature_c", "ds18b20", "temp_c", "temperature sensor",
		ComponentData.DS18B20_MIN_TEMP_C, ComponentData.DS18B20_MAX_TEMP_C
	)
	if not error.is_empty():
		return error
	return _validate_measurement(
		entry, cdata, "distance_cm", "hcsr04", "distance_cm", "distance sensor",
		ComponentData.HCSR04_MIN_DISTANCE_CM, ComponentData.HCSR04_MAX_DISTANCE_CM
	)


## The part's own limits (simulation fields min_* and max_* of `quantity`) need a known component
## (`cdata` not null).
static func _validate_measurement(
	entry: Dictionary, cdata: ComponentData, field: String, sim_type: String, quantity: String,
	part_name: String, lowest: float, highest: float
) -> String:
	if not entry.has(field):
		return ""
	if not _is_num(entry[field]):
		return "has non-numeric '%s'." % field
	if cdata != null:
		if cdata.get_sim_type() != sim_type:
			return "has '%s' but is not a %s." % [field, part_name]
		lowest = cdata.get_sim_float("min_" + quantity, lowest)
		highest = cdata.get_sim_float("max_" + quantity, highest)
	var value: float = float(entry[field])
	if value < lowest or value > highest:
		return "has a '%s' outside %.1f to %.1f." % [field, lowest, highest]
	return ""


## Returns what is wrong with an entry's solder fields, or "" when they are valid or absent. Pad IDs
## and neighbors can only be checked when the component is known (`cdata` is not null).
static func _validate_solder(entry: Dictionary, cdata: ComponentData) -> String:
	for field: String in ["solder_pads", "solder_bridges"]:
		if not entry.has(field):
			continue
		if not (entry[field] is Array):
			return "has a '%s' that is not an array." % field
		if cdata != null and not cdata.has_perfboard_grid():
			return "has '%s' but is not a perfboard." % field

	for pad: Variant in entry.get("solder_pads", []):
		if not (pad is String):
			return "has a non-text pad in 'solder_pads'."
		if cdata != null and cdata.get_pin(pad).is_empty():
			return "has unknown pad '%s' in 'solder_pads'." % pad

	var rules: SolderData = SolderData.new(cdata) if cdata != null else null
	for pair: Variant in entry.get("solder_bridges", []):
		if not (pair is Array and pair.size() == 2 and pair[0] is String and pair[1] is String):
			return "has a 'solder_bridges' entry that is not a pair of pads."
		if rules != null and not rules.can_bridge(pair[0], pair[1]):
			return "has a solder bridge between '%s' and '%s', which are not neighboring pads." % pair
	return ""


static func _is_num(v: Variant) -> bool:
	return (v is int or v is float) and not is_nan(float(v)) and not is_inf(float(v))
