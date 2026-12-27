class_name SketchTabs
extends RefCounted
## Rules for the extra tabs of a sketch. A tab is { "name": String, "code": String }. The main tab,
## McuPreprocessor.MAIN_TAB, is the firmware code of the board and is not in the list.

const NAME_PATTERN: String = "^[A-Za-z0-9_][A-Za-z0-9_-]*\\.(?:h|hpp|ino)\\z"
const DEFAULT_ENDING: String = ".h"
const MAX_NAME_LENGTH: int = 40


## What a person typed as the name of a tab, with .h when it has no ending.
static func complete_name(text: String) -> String:
	text = text.strip_edges()
	return text if text.is_empty() or text.contains(".") else text + DEFAULT_ENDING


## What is wrong with a name, or "". `others` are the names of the other extra tabs. Names that differ only in
## upper and lower case are the same file on Windows.
static func get_name_error(tab_name: String, others: PackedStringArray) -> String:
	if RegEx.create_from_string(NAME_PATTERN).search(tab_name) == null:
		return Loc.t("Use letters, digits, _ and -, with .h, .hpp or .ino at the end")
	if tab_name.length() > MAX_NAME_LENGTH:
		return Loc.t("Use up to %d characters") % MAX_NAME_LENGTH
	for other: String in others + PackedStringArray([McuPreprocessor.MAIN_TAB]):
		if other.to_lower() == tab_name.to_lower():
			return Loc.t("There is already a tab %s") % other
	return ""


static func get_names(tabs: Array[Dictionary]) -> PackedStringArray:
	var names: PackedStringArray = []
	for tab: Dictionary in tabs:
		names.append(tab["name"])
	return names


## What is wrong with the tabs of a project file, worded to follow "Component 'x' ", or "".
static func validate(tabs: Variant) -> String:
	if not tabs is Array:
		return Loc.t("has 'firmware_tabs' that are not a list.")
	var names: PackedStringArray = []
	for tab: Variant in tabs:
		if not (tab is Dictionary and tab.get("name") is String and tab.get("code") is String):
			return Loc.t("has a tab in 'firmware_tabs' without a 'name' and 'code' as text.")
		var error: String = get_name_error(tab["name"], names)
		if not error.is_empty():
			return Loc.t("has a tab '%s' that cannot be used. %s.") % [tab["name"], error]
		names.append(tab["name"])
	return ""
