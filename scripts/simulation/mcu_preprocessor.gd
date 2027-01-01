class_name McuPreprocessor
extends RefCounted
## Handles the lines of a sketch that start with #, before McuLexer reads it: #include, #define, #undef,
## #ifdef, #ifndef, #else and #endif.
## A line of the result holds what one line of one tab became, and SourceMap knows which. Without local files,
## line N of the result is line N of the sketch.

## Name of the tab with setup() and loop(). It cannot be renamed.
const MAIN_TAB: String = "sketch.ino"
## Tabs with this ending belong to the sketch without an #include, as in the Arduino IDE.
const SKETCH_ENDING: String = ".ino"

## Header -> headers it brings along. What a header makes available is up to McuCompiler.
const LIBRARIES: Dictionary = {
	"Arduino.h": [],
	"Wire.h": [],
	"SPI.h": [],
	"SoftwareSerial.h": [],
	"Servo.h": [],
	"EEPROM.h": [],
	"Adafruit_GFX.h": [],
	"Adafruit_SSD1306.h": ["Adafruit_GFX.h", "Wire.h"],
	"Adafruit_NeoPixel.h": [],
	"LedControl.h": [],
	"TM1637Display.h": [],
	"LiquidCrystal_I2C.h": ["Wire.h"],
	"Adafruit_ST7735.h": ["Adafruit_GFX.h", "SPI.h"],
	"TFT.h": ["Adafruit_GFX.h", "SPI.h"],
	"Keypad.h": [],
	"DHT.h": [],
	"MPU6050.h": ["Wire.h"],
	"Stepper.h": [],
}
const HEADER_PATTERN: String = "^(?:<([^>]+)>|\"([^\"]+)\")"
## Macros inside macros, and files inside files; keeps the recursion within Godot's limit.
const MAX_DEPTH: int = 64
## Characters that macros and local files may add to a sketch. A few macros that use each other twice could
## otherwise fill the memory.
const MAX_ADDED_CHARS: int = 200000


## Where each line of the result comes from.
class SourceMap:
	extends RefCounted
	## Index in `names` per line, counted from 0. Empty when the result is the sketch itself.
	var tabs := PackedInt32Array()
	## 1-based line in that tab.
	var lines := PackedInt32Array()
	var names := PackedStringArray([MAIN_TAB])

	## Line 0 stands for the sketch as a whole and is its first line.
	func get_tab(line: int) -> String:
		return names[tabs[line - 1]] if line > 0 and line <= tabs.size() else MAIN_TAB

	func get_line(line: int) -> int:
		return lines[line - 1] if line > 0 and line <= lines.size() else maxi(line, 1)

	func add(tab: String, line: int) -> void:
		if not names.has(tab):
			names.append(tab)
		tabs.append(names.find(tab))
		lines.append(line)

	func drop_last() -> void:
		tabs.resize(tabs.size() - 1)
		lines.resize(lines.size() - 1)


## An #ifdef or #ifndef up to its #endif.
class Condition:
	extends RefCounted
	var directive: String = ""
	var line: int = 0
	## False when the lines around it are skipped already.
	var is_reachable: bool = true
	var is_active: bool = true
	var has_else: bool = false


## The tab with the error, the 1-based line in that tab, and what is wrong.
var error_tab: String = MAIN_TAB
var error_line: int = 0
var error_message: String = ""
var source_map := SourceMap.new()
## Built-in headers that the sketch includes, as a set.
var headers: Dictionary = {}

## Name of a local file -> its text.
var _local_files: Dictionary = {}
## Name -> tokens of its replacement, with " " for any space between them.
var _macros: Dictionary = {}
## Names that count as defined for #ifdef although they have no replacement here, as a set.
var _known_names: Dictionary = {}
var _tokens: RegEx = RegEx.create_from_string(McuLexer.TOKEN_PATTERN)
var _open_files: PackedStringArray = []
## Local files that were included at least once, and those among them with #pragma once, as sets.
var _included_files: Dictionary = {}
var _once_files: Dictionary = {}
var _added_chars: int = 0


## Returns the text to compile, or "" with `error_line` and `error_message` set. `local_files` holds the other
## files of the sketch (name -> text) for #include "name". Those that end with .ino follow the sketch by
## themselves, sorted by name. `known_names` are defined by the board.
func process(
	code: String, local_files: Dictionary = {}, known_names: PackedStringArray = []
) -> String:
	var more_code: PackedStringArray = []
	for file_name: String in local_files:
		if file_name.ends_with(SKETCH_ENDING):
			more_code.append(file_name)
	if not code.contains("#") and more_code.is_empty():
		return code
	more_code.sort()
	_local_files = local_files
	for known: String in known_names:
		_known_names[known] = true
	source_map.add(MAIN_TAB, 1)
	var text: String = _process_file(code, MAIN_TAB)
	for file_name: String in more_code:
		if not _included_files.has(file_name) and not has_error():
			source_map.add(file_name, 1)
			text += "\n" + _include_local(file_name, 1)
	return text if not has_error() else ""


func has_error() -> bool:
	return not error_message.is_empty()


## Keeps the first error. `line` is a line of the file that is being read.
func _fail(message: String, line: int) -> void:
	if not has_error():
		error_message = message
		error_tab = MAIN_TAB if _open_files.is_empty() else _open_files[-1]
		error_line = line


## Every line break in the result comes from here, so `source_map` gets one entry for each.
func _break_lines(tab: String, line: int, breaks: int) -> String:
	for i: int in range(breaks):
		source_map.add(tab, line + i + 1)
	return "\n".repeat(breaks)


func _process_file(code: String, tab: String) -> String:
	var tokens: PackedStringArray = []
	for found: RegExMatch in _tokens.search_all(code):
		tokens.append(found.get_string())
	var parts: PackedStringArray = []
	var conditions: Array[Condition] = []
	var line: int = 1
	var starts_line: bool = true
	var i: int = 0
	while i < tokens.size() and not has_error():
		var token: String = tokens[i]
		if token == "#" and starts_line:
			var end: int = _find_directive_end(tokens, i)
			_run_directive(tokens.slice(i + 1, end), line, conditions, parts)
			while i < end:
				var breaks: int = tokens[i].count("\n")
				parts.append(_break_lines(tab, line, breaks))
				line += breaks
				i += 1
			continue
		if _is_space(token):
			# Comments leave with their text, but not with their line breaks
			var breaks: int = token.count("\n")
			parts.append(_break_lines(tab, line, breaks) if breaks > 0 else " ")
			line += breaks
			starts_line = starts_line or breaks > 0
		else:
			starts_line = false
			# An open comment is a mistake in skipped lines too, and McuLexer reports it
			if token == "/*" or _is_active(conditions):
				parts.append(_replace(tokens, i, line, []))
		i += 1
	if not conditions.is_empty():
		_fail(tr("#%s is never closed: missing #endif") % conditions[-1].directive, conditions[-1].line)
	return "".join(parts)


## The position after the last token of the directive that starts at `from`: the end of the line, unless there
## is a \ in front of it.
static func _find_directive_end(tokens: PackedStringArray, from: int) -> int:
	for i: int in range(from + 1, tokens.size()):
		var breaks: int = 0 if tokens[i].begins_with("/") else tokens[i].count("\n")
		if breaks > 1 or (breaks == 1 and tokens[i - 1] != "\\") or tokens[i] == "/*":
			return i
	return tokens.size()


static func _is_active(conditions: Array[Condition]) -> bool:
	return conditions.is_empty() or conditions[-1].is_active


## Spaces, line breaks and complete comments.
static func _is_space(token: String) -> bool:
	return (
		token.begins_with("//") or (token.begins_with("/*") and token.length() > 2)
		or token.strip_edges().is_empty()
	)


static func _is_number(token: String) -> bool:
	return token.trim_prefix(".").left(1).is_valid_int()


# ---------------------------------------------------------------------------
# Directives
# ---------------------------------------------------------------------------
## `raw` are the tokens between the # and the end of the line.
func _run_directive(
	raw: PackedStringArray, line: int, conditions: Array[Condition], parts: PackedStringArray
) -> void:
	var tokens: PackedStringArray = []
	for token: String in raw:
		if not _is_space(token) and token != "\\":
			tokens.append(token)
		elif not tokens.is_empty() and tokens[-1] != " ":
			tokens.append(" ")
	if not tokens.is_empty() and tokens[-1] == " ":
		tokens.remove_at(tokens.size() - 1)
	if tokens.is_empty():
		return  # A lone # is allowed and does nothing
	var directive: String = tokens[0]
	var rest: PackedStringArray = tokens.slice(2 if tokens.size() > 1 and tokens[1] == " " else 1)

	if directive in ["ifdef", "ifndef", "if"]:
		_open_condition(directive, rest, line, conditions)
	elif directive in ["else", "elif", "endif"]:
		_change_condition(directive, line, conditions)
	elif not _is_active(conditions):
		return
	elif directive == "pragma":
		if "".join(rest) == "once" and not _open_files.is_empty():
			_once_files[_open_files[-1]] = true
	elif directive == "define":
		_define(rest, line)
	elif directive == "undef":
		var macro: String = _get_name(directive, rest, line)
		_macros.erase(macro)
		_known_names.erase(macro)
	elif directive == "include":
		parts.append(_include("".join(rest), line))
	else:
		_fail(tr("#%s is not supported") % directive, line)


## The name after #define, #undef, #ifdef or #ifndef, or "" with an error.
func _get_name(directive: String, rest: PackedStringArray, line: int) -> String:
	if rest.is_empty() or not rest[0].is_valid_ascii_identifier():
		_fail(tr("#%s needs a name") % directive, line)
		return ""
	return rest[0]


func _open_condition(
	directive: String, rest: PackedStringArray, line: int, conditions: Array[Condition]
) -> void:
	var condition := Condition.new()
	condition.directive = directive
	condition.line = line
	condition.is_reachable = _is_active(conditions)
	condition.is_active = condition.is_reachable
	# In skipped lines only the matching #endif counts
	if condition.is_reachable:
		if directive == "if":
			_fail(tr("#%s is not supported: use #ifdef or #ifndef") % directive, line)
			return
		var macro: String = _get_name(directive, rest, line)
		var is_defined: bool = _macros.has(macro) or _known_names.has(macro)
		condition.is_active = is_defined == (directive == "ifdef")
	conditions.append(condition)


func _change_condition(directive: String, line: int, conditions: Array[Condition]) -> void:
	if conditions.is_empty():
		_fail(tr("#%s without a matching #ifdef or #ifndef") % directive, line)
		return
	var condition: Condition = conditions[-1]
	if directive == "endif":
		conditions.pop_back()
	elif not condition.is_reachable:
		return
	elif directive == "elif":
		_fail(tr("#%s is not supported: use #ifdef or #ifndef") % directive, line)
	elif condition.has_else:
		_fail(tr("There is a second #else for the #%s in line %d") % [condition.directive, condition.line], line)
	else:
		condition.has_else = true
		condition.is_active = not condition.is_active


func _include(target: String, line: int) -> String:
	var found: RegExMatch = RegEx.create_from_string(HEADER_PATTERN).search(target)
	if found == null:
		_fail(tr("#include needs a file name, like <Servo.h>"), line)
		return ""
	var local: String = found.get_string(2)
	if _local_files.has(local):
		return _include_local(local, line)
	var header: String = local if not local.is_empty() else found.get_string(1)
	if not LIBRARIES.has(header):
		var hint: String = (
			tr("There is no library %s. Built-in libraries: %s") if local.is_empty()
			else tr("There is no library %s. Add a tab with this name, or use a built-in library: %s")
		)
		_fail(hint % [header, ", ".join(LIBRARIES.keys())], line)
		return ""
	headers[header] = true
	for other: String in LIBRARIES[header]:
		headers[other] = true
	return ""


## The text of a local file. Its first line shares a line of the result with what is before the #include, which
## is only space, and counts as the line of the file.
func _include_local(file_name: String, line: int) -> String:
	if _once_files.has(file_name):
		return ""
	if _open_files.has(file_name) or _open_files.size() == MAX_DEPTH:
		_fail(tr("%s includes itself") % file_name, line)
		return ""
	var code: String = _local_files[file_name]
	if not _add_chars(code.length(), line):
		return ""
	_included_files[file_name] = true
	_open_files.append(file_name)
	source_map.drop_last()
	source_map.add(file_name, 1)
	var text: String = _process_file(code, file_name)
	_open_files.remove_at(_open_files.size() - 1)
	return " %s " % text


# ---------------------------------------------------------------------------
# Macros
# ---------------------------------------------------------------------------
func _define(rest: PackedStringArray, line: int) -> void:
	var macro: String = _get_name("define", rest, line)
	if rest.size() > 1 and rest[1] == "(":
		_fail(tr("Macro '%s' has parameters, which is not supported: write a function") % macro, line)
	_macros[macro] = rest.slice(2 if rest.size() > 1 and rest[1] == " " else 1)


## The token at this position, or what its macro stands for. `active` are the macros being replaced already.
func _replace(tokens: PackedStringArray, i: int, line: int, active: PackedStringArray) -> String:
	var token: String = tokens[i]
	# What directly follows a number belongs to it: the x in 5x is no name
	if not _macros.has(token) or (i > 0 and _is_number(tokens[i - 1])):
		return token
	var path: PackedStringArray = active + PackedStringArray([token])
	if active.has(token):
		_fail(tr("Macro '%s' is defined by itself: %s") % [token, " → ".join(path)], line)
		return ""
	if active.size() == MAX_DEPTH:
		_fail(tr("Macro '%s' needs too many other macros") % active[0], line)
		return ""
	var body: PackedStringArray = _macros[token]
	# The spaces keep a minus in front of the macro and one inside it from becoming a --
	var parts: PackedStringArray = [" "]
	for k: int in range(body.size()):
		if not _add_chars(body[k].length(), line):
			return ""
		parts.append(_replace(body, k, line, path))
	parts.append(" ")
	return "".join(parts)


func _add_chars(count: int, line: int) -> bool:
	_added_chars += count + 1
	if _added_chars > MAX_ADDED_CHARS:
		_fail(tr("The macros and files of this sketch become too long"), line)
	return not has_error()
