class_name ComponentRegistry
extends RefCounted
## Loads, validates, and indexes electronic component definitions from JSON files.

const DEFAULT_COMPONENTS_DIR: String = "res://data/components"

var _components_by_id: Dictionary = {}
var _ordered_ids: PackedStringArray = []
var _errors: PackedStringArray = []


func clear() -> void:
	_components_by_id.clear()
	_ordered_ids.clear()
	_errors.clear()


## Scans dir_path for *.json files, parses and validates each, and stores valid entries.
## Returns the number of valid components loaded.
func load_from_directory(dir_path: String = DEFAULT_COMPONENTS_DIR) -> int:
	clear()
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		_errors.append("Failed to open component directory: %s" % dir_path)
		return 0

	var json_files: PackedStringArray = []
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.to_lower().ends_with(".json"):
			json_files.append(file_name)
		file_name = dir.get_next()
	dir.list_dir_end()

	json_files.sort()

	for fname: String in json_files:
		var full_path: String = dir_path.path_join(fname)
		var text: String = FileAccess.get_file_as_string(full_path)
		if text.is_empty():
			var open_err: Error = FileAccess.get_open_error()
			if open_err != OK:
				_errors.append("%s: failed to read file (error %d)." % [full_path, open_err])
			else:
				_errors.append("%s: empty JSON file." % full_path)
			continue
		register_from_json_text(text, full_path)

	return _ordered_ids.size()


## Parses a raw JSON string and registers the component if valid.
func register_from_json_text(json_text: String, source_label: String = "<memory>") -> bool:
	var json := JSON.new()
	var parse_err: Error = json.parse(json_text)
	if parse_err != OK:
		_errors.append(
			"%s: JSON parse error at line %d: %s"
			% [source_label, json.get_error_line(), json.get_error_message()]
		)
		return false

	if not (json.data is Dictionary):
		_errors.append("%s: root JSON value must be an object." % source_label)
		return false

	var result: Dictionary = ComponentData.from_dict(json.data as Dictionary, source_label)
	if not bool(result.get("ok", false)):
		var item_errors: PackedStringArray = result.get("errors", PackedStringArray())
		for err_msg: String in item_errors:
			_errors.append("%s: %s" % [source_label, err_msg])
		return false

	var data: ComponentData = result.get("data") as ComponentData
	if _components_by_id.has(data.id):
		_errors.append("%s: duplicate component id '%s'." % [source_label, data.id])
		return false

	_components_by_id[data.id] = data
	_ordered_ids.append(data.id)
	return true


func has_component(component_id: String) -> bool:
	return _components_by_id.has(component_id)


func get_component(component_id: String) -> ComponentData:
	return _components_by_id.get(component_id, null) as ComponentData


func get_count() -> int:
	return _ordered_ids.size()


func get_all() -> Array[ComponentData]:
	var result: Array[ComponentData] = []
	for cid: String in _ordered_ids:
		var data: ComponentData = _components_by_id.get(cid, null) as ComponentData
		if data != null:
			result.append(data)
	return result


func get_categories() -> PackedStringArray:
	return ComponentData.VALID_CATEGORIES.duplicate()


## Filters components by search string (localized or English name, id, category, description) and category ("All" for any).
func filter_components(search_query: String = "", category: String = "All") -> Array[ComponentData]:
	var q: String = search_query.strip_edges().to_lower()
	var cat_filter: String = category.strip_edges()
	var use_cat: bool = not cat_filter.is_empty() and cat_filter != "All"

	var matched: Array[ComponentData] = []
	for cid: String in _ordered_ids:
		var data: ComponentData = _components_by_id.get(cid, null) as ComponentData
		if data == null:
			continue
		if use_cat and data.category != cat_filter:
			continue
		if not q.is_empty():
			var haystack: String = (
				"%s %s %s %s %s %s %s" % [
					data.name, data.id, data.category, data.description,
					data.get_localized_name(), data.get_localized_category(), data.get_localized_description(),
				]
			).to_lower()
			if not haystack.contains(q):
				continue
		matched.append(data)

	return matched


func get_errors() -> PackedStringArray:
	return _errors.duplicate()
