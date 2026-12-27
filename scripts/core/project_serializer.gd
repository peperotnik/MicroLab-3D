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
## The picture of a project, next to its file. It can be missing.
const THUMBNAIL_EXTENSION: String = ".thumb.png"
const DEFAULT_NAME: String = "Project"
## Added to the name of a built-in example when the user changes it.
const COPY_SUFFIX: String = "_copy"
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


## True for every project that ships with the app, not only those in EXAMPLES_DIR. They are only read: a change goes into a
## copy. Also true when the path is written with its drive.
static func is_example_path(file_path: String) -> bool:
	return ProjectSettings.localize_path(file_path.strip_edges().simplify_path()).begins_with("res://")


## Where the picture of a project is, whether it exists or not.
static func get_thumbnail_path(project_path: String) -> String:
	return project_path.get_base_dir().path_join(extract_project_name_from_path(project_path) + THUMBNAIL_EXTENSION)


## A name that no project in the folder has yet: `wanted`, or else `wanted_2`, `wanted_3`, ...
static func make_unique_name(wanted: String, dir_path: String = PROJECTS_DIR) -> String:
	var stem: String = sanitize_project_name(wanted)
	if stem.is_empty():
		return make_default_name(dir_path)
	if not FileAccess.file_exists(make_project_path(stem, dir_path)):
		return stem
	return _add_free_number(stem, 2, dir_path)


## The first free one of Project_1, Project_2, ...
static func make_default_name(dir_path: String = PROJECTS_DIR) -> String:
	return _add_free_number(DEFAULT_NAME, 1, dir_path)


## A long name is cut, so that the number is not lost when the name is limited to MAX_NAME_LENGTH.
static func _add_free_number(stem: String, number: int, dir_path: String) -> String:
	while true:
		var suffix: String = "_%d" % number
		var candidate: String = sanitize_project_name(stem.left(MAX_NAME_LENGTH - suffix.length()) + suffix)
		if not FileAccess.file_exists(make_project_path(candidate, dir_path)):
			return candidate
		number += 1
	return stem


## Makes the file of a new, empty project. A project that exists already is never replaced. Returns the same as save_project().
static func create_project(project_name: String, dir_path: String = PROJECTS_DIR) -> Dictionary:
	var error: String = check_new_name(project_name, dir_path)
	if not error.is_empty():
		return { "ok": false, "error": error, "path": "", "project_name": sanitize_project_name(project_name), "data": {} }
	return save_project(project_name, [], [], dir_path)


## Why a project cannot get this name, or "".
static func check_new_name(project_name: String, dir_path: String = PROJECTS_DIR) -> String:
	var path: String = make_project_path(project_name, dir_path)
	if path.is_empty():
		return Loc.t("Please enter a valid project name.")
	if FileAccess.file_exists(path):
		return Loc.t("There is already a project named '%s'.") % sanitize_project_name(project_name)
	return ""


static func ensure_projects_dir(dir_path: String = PROJECTS_DIR) -> Error:
	var abs_dir: String = ProjectSettings.globalize_path(dir_path)
	if DirAccess.dir_exists_absolute(abs_dir):
		return OK
	return DirAccess.make_dir_recursive_absolute(abs_dir)


## Serializes live ComponentInstances and WireInstances into a schema v1 Dictionary (all positions in mm).
## A flipped perfboard and the parts mounted on it are saved in their resting pose: the flip is only a
## view and is never written. So is the place of a circuit that is drawn inside of its enclosure or on it: "pos_mm" and
## "rot_y_deg" are always the pose on the bench. "mount" is written only for mounted parts, "panel_mount" only for parts
## that are fixed to the lid or a wall, and "enclosure" only when the user has set something about it. What was
## built in the Enclosure Studio is a part of it. "oscilloscope" is only written when a probe of Oscilloscope.to_dict() is on a part.
static func serialize_state(
	project_name: String,
	components: Array[ComponentInstance],
	wires: Array[WireInstance],
	enclosure: EnclosureSettings = null,
	oscilloscope: Dictionary = {}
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
		comp.get_behavior().write_entry(entry)
		if comp.is_mounted():
			entry["mount"] = comp.get_mount()
		if comp.is_panel_mounted():
			entry["panel_mount"] = PanelMount.to_entry(comp.get_panel_mount())
		comp_entries.append(entry)
	for entry: Dictionary in comp_entries:
		if entry.has("mount") and not live_comp_ids.has(entry["mount"]["host_id"]):
			entry.erase("mount")

	var wire_entries: Array[Dictionary] = []
	for wire: WireInstance in wires:
		if wire == null or not is_instance_valid(wire) or wire.is_queued_for_deletion():
			continue
		var d: WireData = wire.wire_data
		if d == null:
			continue
		if not live_comp_ids.has(d.component_a_id) or not live_comp_ids.has(d.component_b_id):
			continue
		var wire_entry: Dictionary = {
			"from_instance_id": d.component_a_id,
			"from_pin_id": d.pin_a_id,
			"to_instance_id": d.component_b_id,
			"to_pin_id": d.pin_b_id,
			"color": "#" + d.color.to_html(false),
		}
		if not d.bends_mm.is_empty():
			wire_entry["bends_mm"] = Array(d.bends_mm).map(
				func(bend_mm: Vector3) -> Array: return [
					snappedf(bend_mm.x, 0.001), snappedf(bend_mm.y, 0.001), snappedf(bend_mm.z, 0.001),
				]
			)
		wire_entries.append(wire_entry)

	var state: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"project_name": clean_name,
		"saved_at": Time.get_datetime_string_from_system(false, false),
		"components": comp_entries,
		"wires": wire_entries,
	}
	if enclosure != null and not enclosure.is_default():
		state["enclosure"] = _get_enclosure_entry(enclosure, live_comp_ids)
	var scope_entry: Dictionary = _get_oscilloscope_entry(oscilloscope, live_comp_ids)
	if not scope_entry.is_empty():
		state["oscilloscope"] = scope_entry
	return state


## Without the probes on parts that are gone, or {} when none is left.
static func _get_oscilloscope_entry(oscilloscope: Dictionary, live_comp_ids: Dictionary) -> Dictionary:
	var probes: Dictionary = {}
	var given: Dictionary = oscilloscope.get("probes", {})
	for probe: String in given:
		if live_comp_ids.has(given[probe]["instance_id"]):
			probes[probe] = given[probe]
	if probes.is_empty():
		return {}
	var entry: Dictionary = oscilloscope.duplicate(true)
	entry["probes"] = probes
	return entry


## Without the hidden openings of parts that are gone: after loading, a new part could get one of their IDs.
static func _get_enclosure_entry(enclosure: EnclosureSettings, live_comp_ids: Dictionary) -> Dictionary:
	var entry: Dictionary = enclosure.to_dict()
	var hidden: Array = entry["params"].get("hidden_cutout_keys", [])
	hidden = hidden.filter(func(key: String) -> bool: return live_comp_ids.has(EnclosureLayout.get_cutout_owner(key)))
	entry["params"].erase("hidden_cutout_keys")
	if not hidden.is_empty():
		entry["params"]["hidden_cutout_keys"] = hidden
	return entry


## Saves the current workbench state to `<dir_path>/<sanitized_name>.microlab.json`.
## Returns { "ok": bool, "error": String, "path": String, "project_name": String, "data": Dictionary }.
static func save_project(
	project_name: String,
	components: Array[ComponentInstance],
	wires: Array[WireInstance],
	dir_path: String = PROJECTS_DIR,
	enclosure: EnclosureSettings = null,
	oscilloscope: Dictionary = {}
) -> Dictionary:
	var clean_name: String = sanitize_project_name(project_name)
	if clean_name.is_empty():
		return {
			"ok": false,
			"error": Loc.t("Please enter a valid project name."),
			"path": "",
			"project_name": "",
			"data": {},
		}

	if dir_path.strip_edges().simplify_path().begins_with(EXAMPLES_DIR):
		return {
			"ok": false,
			"error": Loc.t("Built-in examples cannot be overwritten."),
			"path": "",
			"project_name": clean_name,
			"data": {},
		}

	var dir_err: Error = ensure_projects_dir(dir_path)
	if dir_err != OK:
		return {
			"ok": false,
			"error": Loc.t("Could not create projects folder (%s).") % error_string(dir_err),
			"path": "",
			"project_name": clean_name,
			"data": {},
		}

	return save_project_file(make_project_path(clean_name, dir_path), clean_name, components, wires, enclosure, oscilloscope)


## Saves to exactly this file, which may have another name than the project, for example after it was renamed on disk. The old
## file is only replaced by a complete new one. Returns the same as save_project().
static func save_project_file(
	full_path: String,
	project_name: String,
	components: Array[ComponentInstance],
	wires: Array[WireInstance],
	enclosure: EnclosureSettings = null,
	oscilloscope: Dictionary = {}
) -> Dictionary:
	var payload: Dictionary = serialize_state(project_name, components, wires, enclosure, oscilloscope)
	var result: Dictionary = {
		"ok": false, "error": "", "path": full_path, "project_name": payload["project_name"], "data": {},
	}
	if is_example_path(full_path):
		result["error"] = Loc.t("Built-in examples cannot be overwritten.")
		return result

	var temp_path: String = full_path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	var err: Error = FileAccess.get_open_error()
	if file != null:
		err = OK if file.store_string(JSON.stringify(payload, "\t", false) + "\n") else ERR_FILE_CANT_WRITE
		file.close()
	if err == OK:
		err = DirAccess.rename_absolute(temp_path, full_path)
	if err != OK:
		if file != null:
			DirAccess.remove_absolute(temp_path)
		result["error"] = Loc.t("Could not write project file (%s).") % error_string(err)
		return result

	result["ok"] = true
	result["data"] = payload
	return result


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
			"error": Loc.t("Project path is empty."),
			"path": "",
			"project_name": "",
			"data": {},
		}
	if not FileAccess.file_exists(clean_path):
		return {
			"ok": false,
			"error": Loc.t("Project file not found: %s") % clean_path,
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
			"error": Loc.t("Invalid JSON at line %d: %s") % [json.get_error_line(), json.get_error_message()],
			"path": clean_path,
			"project_name": "",
			"data": {},
		}

	if not (json.data is Dictionary):
		return {
			"ok": false,
			"error": Loc.t("Project root JSON value must be an object."),
			"path": clean_path,
			"project_name": "",
			"data": {},
		}

	var data: Dictionary = json.data as Dictionary
	var validation: Dictionary = validate_project_dict(data, registry)
	if not bool(validation.get("ok", false)):
		return {
			"ok": false,
			"error": String(validation.get("error", Loc.t("Invalid project schema."))),
			"path": clean_path,
			"project_name": "",
			"data": {},
		}

	if registry != null:
		var parts: Dictionary = {}
		for entry: Dictionary in data["components"]:
			parts[String(entry["instance_id"]).strip_edges()] = registry.get_component(
				String(entry["component_id"]).strip_edges()
			)
		PinMounting.complete_entries(data["components"], parts)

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
		return { "ok": false, "error": Loc.t("Missing 'schema_version'.") }

	var ver_var: Variant = data.get("schema_version")
	if not (ver_var is int or ver_var is float):
		return { "ok": false, "error": Loc.t("'schema_version' must be a number.") }
	var ver: int = int(ver_var)
	if ver != SCHEMA_VERSION:
		return {
			"ok": false,
			"error": Loc.t("Unsupported schema_version %d (expected %d).") % [ver, SCHEMA_VERSION],
		}

	if not (data.get("components") is Array):
		return { "ok": false, "error": Loc.t("'components' must be an array.") }
	if not (data.get("wires") is Array):
		return { "ok": false, "error": Loc.t("'wires' must be an array.") }

	var comps: Array = data.get("components") as Array
	var instance_to_comp_id: Dictionary = {}

	for i: int in comps.size():
		if not (comps[i] is Dictionary):
			return { "ok": false, "error": Loc.t("Component entry #%d must be an object.") % i }
		var entry: Dictionary = comps[i] as Dictionary
		var inst_id: String = String(entry.get("instance_id", "")).strip_edges()
		var comp_id: String = String(entry.get("component_id", "")).strip_edges()
		if inst_id.is_empty():
			return { "ok": false, "error": Loc.t("Component entry #%d has empty 'instance_id'.") % i }
		if comp_id.is_empty():
			return { "ok": false, "error": Loc.t("Component '%s' has empty 'component_id'.") % inst_id }
		if instance_to_comp_id.has(inst_id):
			return { "ok": false, "error": Loc.t("Duplicate component instance_id '%s'.") % inst_id }
		if registry != null and registry.get_component(comp_id) == null:
			return {
				"ok": false,
				"error": Loc.t("Unknown component_id '%s' on instance '%s'.") % [comp_id, inst_id],
			}
		var pos_res: Dictionary = parse_pos_mm(entry.get("pos_mm"))
		if not bool(pos_res.get("ok", false)):
			return {
				"ok": false,
				"error": Loc.t("Component '%s' has invalid 'pos_mm'.") % inst_id,
			}
		var rot_var: Variant = entry.get("rot_y_deg", 0.0)
		if not (rot_var is int or rot_var is float):
			return {
				"ok": false,
				"error": Loc.t("Component '%s' has non-numeric 'rot_y_deg'.") % inst_id,
			}
		# The optional state of the part, absent in saves made before the part had it
		var cdata: ComponentData = registry.get_component(comp_id) if registry != null else null
		var state_error: String = ComponentBehaviors.validate_entry(entry, cdata)
		if not state_error.is_empty():
			return { "ok": false, "error": Loc.t("Component '%s' %s") % [inst_id, state_error] }
		instance_to_comp_id[inst_id] = comp_id

	# Mounted parts can come before their board in the file, so this needs all of them
	var parts: Dictionary = {}
	for inst_id: String in instance_to_comp_id:
		parts[inst_id] = (
			registry.get_component(instance_to_comp_id[inst_id]) if registry != null else null
		)
	var mount_error: String = PinMounting.validate_entries(comps, parts)
	if not mount_error.is_empty():
		return { "ok": false, "error": mount_error }

	var wires: Array = data.get("wires") as Array
	var seen_pairs: Dictionary = {}

	for i: int in wires.size():
		if not (wires[i] is Dictionary):
			return { "ok": false, "error": Loc.t("Wire entry #%d must be an object.") % i }
		var wentry: Dictionary = wires[i] as Dictionary
		var from_inst: String = String(wentry.get("from_instance_id", "")).strip_edges()
		var from_pin: String = String(wentry.get("from_pin_id", "")).strip_edges()
		var to_inst: String = String(wentry.get("to_instance_id", "")).strip_edges()
		var to_pin: String = String(wentry.get("to_pin_id", "")).strip_edges()

		if from_inst.is_empty() or from_pin.is_empty() or to_inst.is_empty() or to_pin.is_empty():
			return { "ok": false, "error": Loc.t("Wire entry #%d is missing endpoint IDs.") % i }
		if not instance_to_comp_id.has(from_inst):
			return {
				"ok": false,
				"error": Loc.t("Wire #%d references unknown from_instance_id '%s'.") % [i, from_inst],
			}
		if not instance_to_comp_id.has(to_inst):
			return {
				"ok": false,
				"error": Loc.t("Wire #%d references unknown to_instance_id '%s'.") % [i, to_inst],
			}
		if from_inst == to_inst and from_pin == to_pin:
			return { "ok": false, "error": Loc.t("Wire #%d connects pin '%s:%s' to itself.") % [i, from_inst, from_pin] }

		if registry != null:
			var cdata_a: ComponentData = registry.get_component(String(instance_to_comp_id[from_inst]))
			var cdata_b: ComponentData = registry.get_component(String(instance_to_comp_id[to_inst]))
			if cdata_a != null and cdata_a.get_pin(from_pin).is_empty():
				return {
					"ok": false,
					"error": Loc.t("Wire #%d references unknown pin '%s' on '%s'.") % [i, from_pin, from_inst],
				}
			if cdata_b != null and cdata_b.get_pin(to_pin).is_empty():
				return {
					"ok": false,
					"error": Loc.t("Wire #%d references unknown pin '%s' on '%s'.") % [i, to_pin, to_inst],
				}

		var pair_key: String = WireData.make_pair_key(from_inst, from_pin, to_inst, to_pin)
		if seen_pairs.has(pair_key):
			return { "ok": false, "error": Loc.t("Duplicate wire between '%s'") % pair_key }
		seen_pairs[pair_key] = true

		if wentry.has("color"):
			var color_res: Dictionary = parse_wire_color(wentry.get("color"))
			if not bool(color_res.get("ok", false)):
				return { "ok": false, "error": Loc.t("Wire #%d has invalid 'color'.") % i }
		if not bool(parse_wire_bends(wentry.get("bends_mm", []))["ok"]):
			return { "ok": false, "error": Loc.t("Wire #%d has invalid 'bends_mm'.") % i }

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
			# For ProjectPicture, when there is no picture of it
			"component_ids": PackedStringArray(comps.map(func(entry: Dictionary) -> String: return entry["component_id"])),
			"has_studio": pdata.get("enclosure") is Dictionary and pdata["enclosure"].get("studio") is Dictionary,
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


## Deletes a project together with its picture.
static func delete_project_file(file_path: String) -> bool:
	if not FileAccess.file_exists(file_path) or is_example_path(file_path):
		return false
	if DirAccess.remove_absolute(ProjectSettings.globalize_path(file_path)) != OK:
		return false
	var thumbnail_path: String = get_thumbnail_path(file_path)
	if FileAccess.file_exists(thumbnail_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(thumbnail_path))
	return true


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


## Parses the optional `bends_mm` of a wire, a list of [x, y, z]. Returns { "ok", "bends_mm" }.
static func parse_wire_bends(raw: Variant) -> Dictionary:
	var bends_mm := PackedVector3Array()
	if not (raw is Array) or (raw as Array).size() > WireData.MAX_BENDS:
		return { "ok": false, "bends_mm": bends_mm }
	for entry: Variant in raw:
		var parsed: Dictionary = parse_pos_mm(entry)
		if not bool(parsed["ok"]) or not (parsed["pos_mm"] as Vector3).is_finite():
			return { "ok": false, "bends_mm": PackedVector3Array() }
		bends_mm.append(parsed["pos_mm"])
	return { "ok": true, "bends_mm": bends_mm }


## Converts a validated component entry's solder fields into a SolderData snapshot.
static func parse_solder(entry: Dictionary) -> Dictionary:
	var bridges: Array[PackedStringArray] = []
	for pair: Array in entry.get("solder_bridges", []):
		bridges.append(PackedStringArray(pair))
	return {
		"soldered_pads": PackedStringArray(entry.get("solder_pads", []) as Array),
		"solder_bridges": bridges,
	}


static func _is_num(v: Variant) -> bool:
	return (v is int or v is float) and not is_nan(float(v)) and not is_inf(float(v))
