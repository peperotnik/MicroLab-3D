class_name CodeEditorPanel
extends Control
## Panel above the dock: the sketch of one MCU board in its tabs, starter presets and the serial monitor.
## Every edit is written to the board (ComponentInstance.set_firmware_code() or set_firmware_tabs()) as it is
## typed. The line of an error stays marked after the simulation, until the code changes, another board is
## shown or the sketch compiles.
## All measurements here are in px (screen space).

signal open_changed(is_open: bool)
## The open panel got higher or lower.
signal height_changed
## Text for the sketch of a board, with the chosen line ending.
signal serial_submitted(instance_id: String, text: String)

## The height at first. The upper edge can be dragged from the lowest one up to this part of the window.
const PANEL_HEIGHT_PX: float = 330.0
const MIN_HEIGHT_PX: float = 180.0
const MAX_HEIGHT_RATIO: float = 0.72
const BOTTOM_OFFSET_PX: float = HudLayout.DOCK_SPACE_PX
## Above the dock and centered like it, so that the side panels have room on both sides.
const SIDE_OFFSET_PX: float = HudLayout.MARGIN_PX + HudLayout.SIDE_PANEL_WIDTH_PX + 12.0
const SERIAL_WIDTH_PX: float = 290.0
const MIN_SERIAL_WIDTH_PX: float = 250.0
const MIN_EDITOR_WIDTH_PX: float = 440.0
## The frame of the panel and the line between its columns.
const COLUMN_LINES_PX: float = 3.0
## Away from the scroll bar of the sketch.
const SPLIT_HANDLE_SHIFT_PX: float = 2.0
const MAX_SERIAL_LINES: int = 1000
## From this many new lines on, writing the whole log again is faster than adding them one by one.
const SERIAL_REWRITE_LINES: int = 25
## Names and characters of the line endings that Send can add. The first one is the default.
const LINE_ENDINGS: Dictionary = { "NL": "\n", "CR": "\r", "CRLF": "\r\n", "None": "" }
const MAX_SERIAL_INPUT_CHARS: int = 512
const TAB_STRIP_HEIGHT_PX: float = 30.0
const TAB_NAME_WIDTH_PX: float = 170.0
## Most room for the notes above the serial log, in px and as a part of the panel's height.
const MAX_NOTES_HEIGHT_PX: float = 92.0
const MAX_NOTES_RATIO: float = 0.3
const NEW_TAB_NAME: String = "helper.h"
## Behind the line with an error.
const ERROR_LINE_COLOR := Color(ThemeBuilder.DANGER, 0.32)
const NO_LINE_COLOR := Color(0.0, 0.0, 0.0, 0.0)
const PRESET_PROMPT_TEXT: String = "Load preset…"
const NO_BOARD_TEXT: String = "No MCU board placed"
const LOCKED_TEXT: String = "Stop the simulation (P) to change the sketch"

const TYPE_COLOR := Color(0.36, 0.72, 0.98)
const CONTROL_COLOR := Color(0.86, 0.56, 0.92)
const CONSTANT_COLOR := Color(0.98, 0.66, 0.38)
const API_COLOR := Color(0.36, 0.86, 0.80)
const FUNCTION_COLOR := Color(0.90, 0.86, 0.60)
const NUMBER_COLOR := Color(0.72, 0.88, 0.58)
const STRING_COLOR := Color(0.94, 0.72, 0.50)
const COMMENT_COLOR := Color(0.62, 0.70, 0.58)
const DIRECTIVE_COLOR := Color(0.78, 0.62, 0.86)
const SYMBOL_COLOR := Color(0.74, 0.78, 0.84)

const KEYWORD_COLORS: Dictionary = {
	TYPE_COLOR: [
		"void", "int", "float", "bool", "const", "char", "byte", "uint8_t", "long", "unsigned", "String", "volatile",
		"uint16_t", "int16_t", "uint32_t", "int32_t", "Servo", "Adafruit_SSD1306", "Adafruit_NeoPixel",
		"SoftwareSerial", "LedControl", "TM1637Display", "LiquidCrystal_I2C", "Adafruit_ST7735", "TFT",
		"Keypad", "DHT", "MPU6050", "Stepper",
	],
	CONTROL_COLOR: [
		"if", "else", "for", "while", "switch", "case", "default", "break", "continue", "return", "sizeof",
	],
	CONSTANT_COLOR: [
		"HIGH", "LOW", "INPUT", "OUTPUT", "INPUT_PULLUP", "LED_BUILTIN", "true", "false",
		"RISING", "FALLING", "CHANGE",
		"WHITE", "BLACK", "SSD1306_WHITE", "SSD1306_BLACK", "SSD1306_INVERSE",
		"SSD1306_SWITCHCAPVCC", "SSD1306_EXTERNALVCC",
		"NEO_GRB", "NEO_RGB", "NEO_RGBW", "NEO_KHZ800", "NEO_KHZ400",
		"ST77XX_BLACK", "ST77XX_WHITE", "ST77XX_RED", "ST77XX_GREEN", "ST77XX_BLUE",
		"ST77XX_CYAN", "ST77XX_MAGENTA", "ST77XX_YELLOW", "ST77XX_ORANGE",
		"ST7735_BLACK", "ST7735_WHITE", "ST7735_RED", "ST7735_GREEN", "ST7735_BLUE",
		"ST7735_CYAN", "ST7735_MAGENTA", "ST7735_YELLOW", "ST7735_ORANGE",
		"INITR_BLACKTAB", "INITR_GREENTAB", "INITR_REDTAB",
		"NAN", "NO_KEY", "IDLE", "PRESSED", "HOLD", "RELEASED", "DHT11", "DHT22", "AM2302",
	],
	API_COLOR: [
		"setup", "loop", "pinMode", "digitalWrite", "digitalRead", "analogRead", "analogWrite",
		"delay", "millis", "micros", "map", "min", "max", "constrain", "abs", "random", "tone", "noTone",
		"isnan", "makeKeymap", "setSpeed", "step",
		"attachInterrupt", "detachInterrupt", "digitalPinToInterrupt", "interrupts", "noInterrupts",
		"Serial", "Serial1", "Wire", "SPI", "oled", "ds18b20", "servo", "hcsr04", "EEPROM",
	],
}

var _is_open: bool = false
var _boards: Array[ComponentInstance] = []
## The board being edited. Read it through get_current_board(), which drops freed boards.
var _board: ComponentInstance = null
## The tab in the editor: McuPreprocessor.MAIN_TAB or one of the extra tabs of the board.
var _tab: String = McuPreprocessor.MAIN_TAB
## The tab that gets a new name, or "" while a new tab gets its first one.
var _renamed_tab: String = ""
## Board ID -> { "tab", "line", "message" } of the error its sketch stopped with.
var _errors: Dictionary = {}
## Editor text already stored on the board.
var _stored_code: String = ""
var _serial_lines: PackedStringArray = []
## True while the last serial line has no line end yet.
var _serial_line_open: bool = false
var _editing_locked: bool = false

## What was dragged to. The panel is lower while there is less room.
var _wanted_height_px: float = PANEL_HEIGHT_PX
var _wanted_serial_width_px: float = SERIAL_WIDTH_PX
var _is_expanded: bool = false
## Kept free above the panel for others.
var _space_above_px: float = 0.0
var _drag_start_px: float = 0.0

var _dock: PanelContainer
var _height_handle: ResizeHandle
var _split_handle: ResizeHandle
var _editor_column: VBoxContainer
var _serial_column: VBoxContainer
var _code_title_label: Label
var _serial_title_label: Label
var _empty_label: Label
var _tab_name_ok_button: Button
var _tab_name_cancel_button: Button
var _tab_remove_button: Button
var _tab_keep_button: Button
var _expand_button: Button
var _expand_icon: Texture2D
var _restore_icon: Texture2D
var _collapse_button: Button
var _board_selector: OptionButton
var _preset_selector: OptionButton
var _code_edit: CodeEdit
var _empty_state: Control
var _serial_log: RichTextLabel
var _clear_button: Button
var _memory_badge: PanelContainer
var _memory_label: Label
## What the compiler and the circuit say, apart from the output of the sketch.
var _notes_log: RichTextLabel
var _build_summary: PackedStringArray = []
var _live_warnings: PackedStringArray = []
## The strip shows one of these rows at a time.
var _tab_row: HBoxContainer
var _name_row: HBoxContainer
var _remove_row: HBoxContainer
var _tab_bar: TabBar
var _add_tab_button: Button
var _rename_tab_button: Button
var _name_label: Label
var _name_edit: LineEdit
var _name_error: Label
var _remove_label: Label
var _serial_input: LineEdit
var _ending_selector: OptionButton
var _send_button: Button


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	_refresh_board_ui()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_fit_size)
	_fit_size()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _dock != null:
		retranslate()


func retranslate() -> void:
	if _code_title_label != null:
		_code_title_label.text = tr("Code")
	if _serial_title_label != null:
		_serial_title_label.text = tr("Serial Monitor")
	if _board_selector != null:
		_board_selector.tooltip_text = tr("The board whose sketch is shown")
	if _preset_selector != null and _preset_selector.item_count > 0:
		_preset_selector.set_item_text(0, tr(PRESET_PROMPT_TEXT))
		for i: int in FirmwarePresets.PRESET_IDS.size():
			if i + 1 < _preset_selector.item_count:
				_preset_selector.set_item_text(i + 1, tr(FirmwarePresets.PRESET_NAMES[FirmwarePresets.PRESET_IDS[i]]))
	if _code_edit != null:
		_code_edit.placeholder_text = tr("Write a C/C++ sketch, or load a preset")
	if _empty_label != null:
		_empty_label.text = tr("No board to program.\nPlace an AVR board, ESP32 or STM32.")
	if _clear_button != null:
		_clear_button.text = tr("Clear")
		_clear_button.tooltip_text = tr("Remove all serial output")
	if _expand_button != null:
		_expand_button.tooltip_text = tr("Restore height") if _is_expanded else tr("Expand to the full height")
	if _collapse_button != null:
		_collapse_button.tooltip_text = tr("Close the code editor (K / Esc)")
	if _height_handle != null:
		_height_handle.tooltip_text = tr("Drag to change the height. Double-click for the usual one")
	if _split_handle != null:
		_split_handle.tooltip_text = tr("Drag to share the room between sketch and serial monitor")
	if _rename_tab_button != null:
		_rename_tab_button.text = tr("Rename")
	if _tab_name_ok_button != null:
		_tab_name_ok_button.text = tr("OK")
	if _tab_name_cancel_button != null:
		_tab_name_cancel_button.text = tr("Cancel")
	if _tab_remove_button != null:
		_tab_remove_button.text = tr("Delete")
	if _tab_keep_button != null:
		_tab_keep_button.text = tr("Keep")
	if _ending_selector != null:
		_ending_selector.tooltip_text = tr("What is sent after the text: a new line (NL), a carriage return (CR), both or nothing")
		var keys: Array = LINE_ENDINGS.keys()
		for i: int in mini(keys.size(), _ending_selector.item_count):
			_ending_selector.set_item_text(i, tr(String(keys[i])))
	if _send_button != null:
		_send_button.text = tr("Send")
		_send_button.tooltip_text = tr("Send the text to the board (Enter)")
	_refresh_board_ui()
	_refresh_notes()


## Screen height the open panel takes up at first, measured from the bottom edge.
static func get_occupied_height_px() -> float:
	return PANEL_HEIGHT_PX + BOTTOM_OFFSET_PX


func get_height_px() -> float:
	return -_dock.offset_top - BOTTOM_OFFSET_PX


## Never into the pills at the top, whatever is above the panel, or more than a part of the window.
func get_max_height_px() -> float:
	var window_px: float = get_viewport_rect().size.y if is_inside_tree() else 1080.0
	var free_px: float = window_px - BOTTOM_OFFSET_PX - HudLayout.PANEL_TOP_PX - _space_above_px
	return maxf(floorf(minf(window_px * MAX_HEIGHT_RATIO, free_px)), MIN_HEIGHT_PX)


func set_height_px(height_px: float) -> void:
	_is_expanded = false
	_wanted_height_px = clampf(height_px, MIN_HEIGHT_PX, get_max_height_px())
	_fit_size()


## Keeps room for a panel above this one. The height comes back when the room does.
func set_space_above_px(space_px: float) -> void:
	_space_above_px = space_px
	_fit_size()


func is_expanded() -> bool:
	return _is_expanded


## As high as possible, or back to the height before.
func set_expanded(expanded: bool) -> void:
	_is_expanded = expanded
	_fit_size()


func get_serial_width_px() -> float:
	return _serial_column.custom_minimum_size.x


func set_serial_width_px(width_px: float) -> void:
	_wanted_serial_width_px = clampf(width_px, MIN_SERIAL_WIDTH_PX, _get_max_serial_width_px())
	_fit_size()


func _get_max_serial_width_px() -> float:
	var window_px: float = get_viewport_rect().size.x if is_inside_tree() else 1920.0
	return maxf(window_px - SIDE_OFFSET_PX * 2.0 - MIN_EDITOR_WIDTH_PX - COLUMN_LINES_PX, MIN_SERIAL_WIDTH_PX)


func _fit_size() -> void:
	var old_px: float = get_height_px()
	var max_px: float = get_max_height_px()
	_dock.offset_top = -BOTTOM_OFFSET_PX - (max_px if _is_expanded else minf(_wanted_height_px, max_px))
	_serial_column.custom_minimum_size.x = minf(_wanted_serial_width_px, _get_max_serial_width_px())
	_expand_button.icon = _restore_icon if _is_expanded else _expand_icon
	_expand_button.tooltip_text = tr("Restore height") if _is_expanded else tr("Expand to the full height")
	_fit_notes.call_deferred()
	if not is_equal_approx(old_px, get_height_px()):
		height_changed.emit()


func _place_split_handle() -> void:
	_split_handle.position = Vector2(
		_serial_column.position.x - _split_handle.size.x * 0.5 + SPLIT_HANDLE_SHIFT_PX, ThemeBuilder.PANEL_HEADER_HEIGHT_PX
	)
	_split_handle.size.y = _serial_column.size.y - ThemeBuilder.PANEL_HEADER_HEIGHT_PX

func is_open() -> bool:
	return _is_open


func set_open(open: bool) -> void:
	if _is_open == open:
		return
	_is_open = open
	if not open:
		release_editor_focus()
		_serial_log.release_focus()
		_height_handle.cancel()
		_split_handle.cancel()
	UiSpring.slide_panel(_dock, open, SIDE_BOTTOM)
	if open:
		# Closed, the editor has no size to scroll in
		_mark_error.call_deferred()
	open_changed.emit(open)


## True while the keyboard types into the sketch, the name of a tab or the serial input.
func has_editor_focus() -> bool:
	return _code_edit.has_focus() or _name_edit.has_focus() or _serial_input.has_focus()


func release_editor_focus() -> void:
	for field: Control in [_code_edit, _name_edit, _serial_input]:
		if field.has_focus():
			field.release_focus()


## Opens the panel on a board, ready to type.
func edit_board(instance_id: String) -> void:
	if not select_board(instance_id):
		return
	set_open(true)
	_code_edit.grab_focus()


## Updates the board list from the parts on the workbench. Keeps the current board while it is still
## there, else shows the first one.
func set_boards(components: Array[ComponentInstance]) -> void:
	_boards = components.filter(func(c: ComponentInstance) -> bool: return c.is_mcu_board())
	var current: ComponentInstance = get_current_board()
	if not _boards.has(current):
		current = _boards[0] if not _boards.is_empty() else null
	var ids: Array = _boards.map(func(c: ComponentInstance) -> String: return c.instance_id)
	for id: String in _errors.keys():
		if not ids.has(id):
			_errors.erase(id)
	_show_board(current)


## Returns false when no placed MCU board has this ID.
func select_board(instance_id: String) -> bool:
	for board: ComponentInstance in _boards:
		if board.instance_id == instance_id:
			_show_board(board)
			return true
	return false


func get_current_board() -> ComponentInstance:
	if not is_instance_valid(_board):
		_board = null
	return _board


## Replaces the sketch with a preset for the current board. Ctrl+Z in the editor brings the old one back.
func load_preset(preset_id: String) -> bool:
	var board: ComponentInstance = get_current_board()
	if board == null or _editing_locked:
		return false
	var code: String = FirmwarePresets.get_code(preset_id, board.component_data)
	if code.is_empty():
		return false
	select_tab(McuPreprocessor.MAIN_TAB)
	_code_edit.begin_complex_operation()
	_code_edit.select_all()
	_code_edit.insert_text_at_caret(code)
	_code_edit.end_complex_operation()
	_code_edit.set_caret_line(0)
	_code_edit.set_caret_column(0)
	_store_code()
	return true


## Makes the sketch read-only while it runs. Boards can still be switched and code copied.
func set_editing_locked(locked: bool) -> void:
	if _editing_locked == locked:
		return
	_store_code()
	_editing_locked = locked
	_code_edit.editable = not locked
	release_editor_focus()
	cancel_tab_question()
	_refresh_board_ui()


func is_editing_locked() -> bool:
	return _editing_locked


## Adds text to the serial monitor as its own line (or lines). The oldest lines are dropped at the limit.
func append_serial_line(text: String) -> void:
	for line: String in text.replace("\r", "").split("\n"):
		_add_serial_line(line)
	_serial_line_open = false


## Adds serial output as it arrives: the last line stays open until a "\n" comes.
func append_serial_text(text: String) -> void:
	var parts: PackedStringArray = text.replace("\r", "").split("\n")
	if parts.size() >= SERIAL_REWRITE_LINES:
		_rewrite_serial(parts)
		return
	for i: int in range(parts.size()):
		if i > 0:
			if not _serial_line_open:
				_add_serial_line("")
			_serial_line_open = false
		if parts[i].is_empty():
			continue
		if _serial_line_open:
			_serial_lines[-1] += parts[i]
			_serial_log.add_text(parts[i])
		else:
			_add_serial_line(parts[i])
			_serial_line_open = true


func _rewrite_serial(parts: PackedStringArray) -> void:
	if _serial_line_open:
		_serial_lines[-1] += parts[0]
		parts.remove_at(0)
	_serial_lines.append_array(parts)
	_serial_line_open = not _serial_lines[-1].is_empty()
	if not _serial_line_open:
		_serial_lines.remove_at(_serial_lines.size() - 1)
	_serial_lines = _serial_lines.slice(maxi(_serial_lines.size() - MAX_SERIAL_LINES, 0))
	_serial_log.clear()
	_serial_log.add_text("\n".join(_serial_lines))
	_clear_button.disabled = false


func _add_serial_line(line: String) -> void:
	if not _serial_lines.is_empty():
		_serial_log.newline()
	_serial_lines.append(line)
	_serial_log.add_text(line)
	if _serial_lines.size() > MAX_SERIAL_LINES:
		_serial_lines.remove_at(0)
		_serial_log.remove_paragraph(0)
	_clear_button.disabled = false


func clear_serial() -> void:
	_serial_line_open = false
	_serial_lines.clear()
	_serial_log.clear()
	_clear_button.disabled = true


## Adds what McuSimulation measured to the notes above the log.
func add_build_summary(_instance_id: String, _usage: Dictionary, summary: PackedStringArray) -> void:
	_build_summary.append_array(summary)
	_refresh_notes()


func clear_build_summary() -> void:
	_build_summary.clear()
	_refresh_notes()


## Warnings that hold right now. They replace the ones before.
func show_live_warnings(messages: PackedStringArray) -> void:
	if messages == _live_warnings:
		return
	_live_warnings = messages.duplicate()
	_refresh_notes()


## The notes above the log, one per line: the warnings that hold now, what the compiler warns about, and the memory of the
## sketches.
func get_notes_text() -> String:
	var lines: PackedStringArray = []
	for message: String in _live_warnings:
		lines.append(tr("[WARNING] %s") % message)
	var facts: PackedStringArray = []
	for line: String in _build_summary:
		(lines if _is_warning(line) else facts).append(line)
	return "\n".join(lines + facts)


func _is_warning(line: String) -> bool:
	return line.contains(tr("[WARNING] %s").get_slice("%s", 0).strip_edges())


func _refresh_notes() -> void:
	var text: String = get_notes_text()
	_notes_log.visible = not text.is_empty()
	_notes_log.clear()
	var is_first: bool = true
	for line: String in text.split("\n"):
		if not is_first:
			_notes_log.newline()
		is_first = false
		_notes_log.push_color(ThemeBuilder.SCREEN_AMBER if _is_warning(line) else ThemeBuilder.SCREEN_MUTED)
		_notes_log.add_text(line)
		_notes_log.pop()
	_fit_notes.call_deferred()


func _fit_notes() -> void:
	if not _notes_log.visible:
		return
	var box: StyleBox = _notes_log.get_theme_stylebox("normal")
	_notes_log.custom_minimum_size.y = minf(
		_notes_log.get_content_height() + box.get_minimum_size().y, minf(MAX_NOTES_HEIGHT_PX, get_height_px() * MAX_NOTES_RATIO)
	)


func get_serial_text() -> String:
	return "\n".join(_serial_lines)


func is_empty_state_visible() -> bool:
	return _empty_state.visible


func get_dock() -> PanelContainer:
	return _dock


func get_height_handle() -> ResizeHandle:
	return _height_handle


func get_split_handle() -> ResizeHandle:
	return _split_handle


func get_expand_button() -> Button:
	return _expand_button


func get_collapse_button() -> Button:
	return _collapse_button


func get_board_selector() -> OptionButton:
	return _board_selector


func get_preset_selector() -> OptionButton:
	return _preset_selector


func get_code_edit() -> CodeEdit:
	return _code_edit


func get_serial_log() -> RichTextLabel:
	return _serial_log


func get_memory_badge() -> PanelContainer:
	return _memory_badge


func get_memory_badge_text() -> String:
	return _memory_label.text if _memory_badge.visible else ""


func get_clear_button() -> Button:
	return _clear_button


func get_tab_bar() -> TabBar:
	return _tab_bar


func get_add_tab_button() -> Button:
	return _add_tab_button


func get_rename_tab_button() -> Button:
	return _rename_tab_button


func get_tab_name_edit() -> LineEdit:
	return _name_edit


func get_serial_input() -> LineEdit:
	return _serial_input


func get_line_ending_selector() -> OptionButton:
	return _ending_selector


func get_send_button() -> Button:
	return _send_button


# ---------------------------------------------------------------------------
# Tabs
# ---------------------------------------------------------------------------
func get_current_tab() -> String:
	return _tab


## The main tab and the extra tabs of the current board, in the order of the strip.
func get_tab_names() -> PackedStringArray:
	var board: ComponentInstance = get_current_board()
	if board == null:
		return []
	return PackedStringArray([McuPreprocessor.MAIN_TAB]) + SketchTabs.get_names(board.get_firmware_tabs())


## Shows a tab of the current board. Returns false when it has none with this name.
func select_tab(tab_name: String) -> bool:
	if not get_tab_names().has(tab_name):
		return false
	if tab_name != _tab:
		_store_code()
		_tab = tab_name
		_show_code(_get_tab_code())
	_refresh_tabs()
	return true


## Adds an extra tab and shows it. Returns what is wrong with the name, or "".
func add_tab(text: String, code: String = "") -> String:
	var tab_name: String = SketchTabs.complete_name(text)
	var tabs: Array[Dictionary] = _get_editable_tabs()
	var error: String = _get_tab_error(tab_name, tabs, "")
	if error.is_empty():
		tabs.append({ "name": tab_name, "code": code })
		_change_tabs(tabs, tab_name)
	return error


## Renames an extra tab. Returns what is wrong with the new name, or "".
func rename_tab(old_name: String, text: String) -> String:
	var tab_name: String = SketchTabs.complete_name(text)
	var tabs: Array[Dictionary] = _get_editable_tabs()
	var index: int = SketchTabs.get_names(tabs).find(old_name)
	if index < 0:
		return tr("This tab cannot be renamed")
	var error: String = _get_tab_error(tab_name, tabs, old_name)
	if error.is_empty() and tab_name != old_name:
		tabs[index]["name"] = tab_name
		_change_tabs(tabs, tab_name if _tab == old_name else _tab)
	return error


## Removes an extra tab with its code. Returns false for the main tab, which always stays.
func remove_tab(tab_name: String) -> bool:
	var tabs: Array[Dictionary] = _get_editable_tabs()
	var index: int = SketchTabs.get_names(tabs).find(tab_name)
	if index < 0 or _editing_locked:
		return false
	tabs.remove_at(index)
	_change_tabs(tabs, McuPreprocessor.MAIN_TAB if _tab == tab_name else _tab)
	return true


## Closes the row that asks for the name of a tab or whether to delete one. Returns false when none is open.
func cancel_tab_question() -> bool:
	if _tab_row.visible:
		return false
	_show_strip_row(_tab_row)
	return true


func _get_editable_tabs() -> Array[Dictionary]:
	_store_code()
	var board: ComponentInstance = get_current_board()
	return board.get_firmware_tabs() if board != null else [] as Array[Dictionary]


func _get_tab_error(tab_name: String, tabs: Array[Dictionary], old_name: String) -> String:
	if get_current_board() == null or _editing_locked:
		return tr(LOCKED_TEXT) if _editing_locked else tr(NO_BOARD_TEXT)
	var others: PackedStringArray = SketchTabs.get_names(tabs)
	if not old_name.is_empty():
		others.remove_at(others.find(old_name))
	return SketchTabs.get_name_error(tab_name, others)


func _change_tabs(tabs: Array[Dictionary], shown_tab: String) -> void:
	var board: ComponentInstance = get_current_board()
	clear_error(board.instance_id)
	var is_other: bool = shown_tab != _tab
	# First, so that the signal of the board finds the tab that stays
	_tab = shown_tab
	board.set_firmware_tabs(tabs)
	if is_other and _get_tab_code() != _stored_code:
		_show_code(_get_tab_code())
	_refresh_tabs()


func _get_tab_code() -> String:
	var board: ComponentInstance = get_current_board()
	if board == null:
		return ""
	return board.get_firmware_files().get(_tab, "") if _tab != McuPreprocessor.MAIN_TAB else board.get_firmware_code()


func _refresh_tabs() -> void:
	var names: PackedStringArray = get_tab_names()
	_tab_bar.set_block_signals(true)
	_tab_bar.clear_tabs()
	for tab_name: String in names:
		_tab_bar.add_tab(tab_name)
		if tab_name != McuPreprocessor.MAIN_TAB and not _editing_locked:
			_tab_bar.set_tab_button_icon(-1 + _tab_bar.tab_count, IconFactory.make_icon(IconFactory.CLOSE, 10))
	if names.has(_tab):
		_tab_bar.current_tab = names.find(_tab)
	_tab_bar.set_block_signals(false)
	var is_locked: bool = _editing_locked or names.is_empty()
	_add_tab_button.disabled = is_locked
	_add_tab_button.tooltip_text = tr(LOCKED_TEXT) if _editing_locked else tr("Add a tab, such as helper.h")
	_rename_tab_button.visible = _tab != McuPreprocessor.MAIN_TAB
	_rename_tab_button.disabled = is_locked
	_rename_tab_button.tooltip_text = tr(LOCKED_TEXT) if _editing_locked else tr("Rename this tab")


func _show_strip_row(row: Control) -> void:
	if _name_edit.has_focus():
		_name_edit.release_focus()
	for other: Control in [_tab_row, _name_row, _remove_row]:
		other.visible = other == row


## `tab_name` is the tab to rename, or "" for a new one.
func _ask_tab_name(tab_name: String) -> void:
	if _editing_locked or get_current_board() == null:
		return
	_renamed_tab = tab_name
	_name_label.text = tr("New tab:") if tab_name.is_empty() else tr("Rename %s:") % tab_name
	_name_edit.text = NEW_TAB_NAME if tab_name.is_empty() else tab_name
	_name_error.text = ""
	_show_strip_row(_name_row)
	_name_edit.grab_focus()
	_name_edit.select(0, _name_edit.text.rfind("."))
	_name_edit.caret_column = _name_edit.text.rfind(".")


func _submit_tab_name(_text: String = "") -> void:
	var error: String = (
		add_tab(_name_edit.text) if _renamed_tab.is_empty() else rename_tab(_renamed_tab, _name_edit.text)
	)
	_name_error.text = error
	_name_error.tooltip_text = error
	if error.is_empty():
		_show_strip_row(_tab_row)
		_code_edit.grab_focus()


func _on_tab_changed(index: int) -> void:
	select_tab(_tab_bar.get_tab_title(index))


func _on_tab_bar_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.double_click and click.button_index == MOUSE_BUTTON_LEFT:
		var index: int = _tab_bar.get_tab_idx_at_point(click.position)
		if index > 0:
			_ask_tab_name(_tab_bar.get_tab_title(index))


## Asks first, unless the tab is empty: Ctrl+Z does not bring a tab back.
func _on_tab_close_pressed(index: int) -> void:
	var tab_name: String = _tab_bar.get_tab_title(index)
	if not select_tab(tab_name) or _editing_locked:
		return
	if _stored_code.strip_edges().is_empty():
		remove_tab(tab_name)
		return
	_remove_label.text = tr("Delete %s with its code?") % tab_name
	_show_strip_row(_remove_row)


func _confirm_remove_tab() -> void:
	remove_tab(_tab)
	_show_strip_row(_tab_row)


# ---------------------------------------------------------------------------
# Errors
# ---------------------------------------------------------------------------
## Marks the line where the sketch of a board stopped, and shows it if the board is the current one. `line`
## counts from 1. An error about the whole sketch has the tab "" and marks nothing.
func show_error(instance_id: String, tab: String, line: int, message: String) -> void:
	_errors[instance_id] = { "tab": tab, "line": line, "message": message }
	var board: ComponentInstance = get_current_board()
	if board != null and board.instance_id == instance_id:
		cancel_tab_question()
		select_tab(tab)
		_mark_error()


func clear_error(instance_id: String) -> void:
	if _errors.erase(instance_id):
		_mark_error()


## 0-based editor line that is marked now, or -1.
func get_error_row() -> int:
	for row: int in range(_code_edit.get_line_count()):
		if _code_edit.get_line_background_color(row) == ERROR_LINE_COLOR:
			return row
	return -1


## Draws the mark in the visible tab, or removes it.
func _mark_error() -> void:
	# The mark moves along when lines are added above it, so look at all of them
	for row: int in range(_code_edit.get_line_count()):
		_code_edit.set_line_background_color(row, NO_LINE_COLOR)
	var board: ComponentInstance = get_current_board()
	var error: Dictionary = _errors.get(board.instance_id, {}) if board != null else {}
	if error.is_empty() or error["tab"] != _tab:
		return
	var row: int = clampi(int(error["line"]) - 1, 0, _code_edit.get_line_count() - 1)
	_code_edit.set_line_background_color(row, ERROR_LINE_COLOR)
	_code_edit.set_caret_line(row)
	_code_edit.set_caret_column(0)
	_code_edit.set_line_as_center_visible(row)


# ---------------------------------------------------------------------------
# Serial input
# ---------------------------------------------------------------------------
## Sends the text of the input bar to the current board. An empty text sends only the line ending.
func submit_serial(_text: String = "") -> void:
	var board: ComponentInstance = get_current_board()
	if board == null or not _serial_input.editable:
		return
	var text: String = _serial_input.text + String(LINE_ENDINGS.values()[_ending_selector.selected])
	_serial_input.clear()
	if not text.is_empty():
		serial_submitted.emit(board.instance_id, text)


func _refresh_serial_input() -> void:
	var board: ComponentInstance = get_current_board()
	var can_send: bool = _editing_locked and board != null and McuSimulation.has_sketch(board)
	_serial_input.editable = can_send
	_serial_input.placeholder_text = tr("Send to the board…") if can_send else tr("Start the simulation (P)")
	if not can_send:
		_serial_input.tooltip_text = tr("The sketch reads this text with Serial.read() while the simulation runs")
	else:
		_serial_input.tooltip_text = tr("Text for the sketch of %s. Enter sends it") % board.instance_id
	_send_button.disabled = not can_send


func _show_board(board: ComponentInstance) -> void:
	var previous: ComponentInstance = get_current_board()
	if board != previous:
		_store_code()
		cancel_tab_question()
		if previous != null:
			previous.firmware_code_changed.disconnect(_on_board_code_changed)
			previous.firmware_tabs_changed.disconnect(_on_board_tabs_changed)
			previous.memory_usage_changed.disconnect(_refresh_memory_badge)
			_errors.erase(previous.instance_id)
		_board = board
		_tab = McuPreprocessor.MAIN_TAB
		if board != null:
			board.firmware_code_changed.connect(_on_board_code_changed)
			board.firmware_tabs_changed.connect(_on_board_tabs_changed)
			board.memory_usage_changed.connect(_refresh_memory_badge)
			var error: Dictionary = _errors.get(board.instance_id, {})
			if get_tab_names().has(error.get("tab", "")):
				_tab = error["tab"]
		_show_code(_get_tab_code())
	_refresh_board_ui()


func _show_code(code: String) -> void:
	_code_edit.text = code
	# Otherwise Ctrl+Z could bring back the sketch of another board
	_code_edit.clear_undo_history()
	_stored_code = _code_edit.text
	_mark_error()
	_refresh_preset_selection()


## Before the project is saved.
func store_code() -> void:
	_store_code()


## Writes the editor text to the board. CodeEdit reports typing at the end of the frame, so this is
## also called before another board is shown.
func _store_code() -> void:
	var board: ComponentInstance = get_current_board()
	if board == null or _code_edit.text == _stored_code:
		return
	_stored_code = _code_edit.text
	clear_error(board.instance_id)
	if _tab == McuPreprocessor.MAIN_TAB:
		board.set_firmware_code(_stored_code)
	else:
		var tabs: Array[Dictionary] = board.get_firmware_tabs()
		for tab: Dictionary in tabs:
			if tab["name"] == _tab:
				tab["code"] = _stored_code
		board.set_firmware_tabs(tabs)
	_refresh_preset_selection()


## The board's code was changed from outside the editor (project load, duplicate, undo).
func _on_board_code_changed(code: String) -> void:
	if _tab == McuPreprocessor.MAIN_TAB and code != _stored_code:
		_errors.erase(_board.instance_id)
		_show_code(code)


func _on_board_tabs_changed() -> void:
	var names: PackedStringArray = get_tab_names()
	if not names.has(_tab):
		_tab = McuPreprocessor.MAIN_TAB
	if _get_tab_code() != _stored_code:
		_errors.erase(_board.instance_id)
		_show_code(_get_tab_code())
	if _tab_bar.tab_count != names.size() or _tab_bar.get_tab_title(_tab_bar.current_tab) != _tab:
		_refresh_tabs()


func _refresh_board_ui() -> void:
	var current: ComponentInstance = get_current_board()
	_board_selector.clear()
	for board: ComponentInstance in _boards:
		_board_selector.add_item("%s (%s)" % [tr(board.component_data.name), board.instance_id])
		_board_selector.set_item_metadata(-1, board.instance_id)
		if board == current:
			_board_selector.select(_board_selector.item_count - 1)
	_board_selector.disabled = current == null
	if current == null:
		_board_selector.text = tr(NO_BOARD_TEXT)
	_code_edit.visible = current != null
	_empty_state.visible = current == null
	_refresh_tabs()
	_refresh_serial_input()
	_refresh_memory_badge()

	var has_presets: bool = current != null and FirmwarePresets.has_board(current.component_data.id)
	_preset_selector.disabled = not has_presets or _editing_locked
	_code_edit.tooltip_text = tr(LOCKED_TEXT) if _editing_locked else ""
	_preset_selector.tooltip_text = tr(LOCKED_TEXT) if _editing_locked else (
		tr("Replace the sketch with an example for this board (Ctrl+Z in the editor restores it)")
		if has_presets or current == null
		else tr("There are no examples for this board")
	)
	_refresh_preset_selection()


## Hidden until the sketch is compiled, and again after an edit.
func _refresh_memory_badge() -> void:
	var board: ComponentInstance = get_current_board()
	var usage: Dictionary = board.get_memory_usage() if board != null else {}
	_memory_badge.visible = not usage.is_empty()
	if usage.is_empty():
		return
	var flash: float = McuMemory.get_flash_ratio(usage)
	var sram: float = McuMemory.get_sram_ratio(usage)
	_memory_label.text = tr("Flash %d%% · SRAM %d%%") % [McuMemory.to_percent(flash), McuMemory.to_percent(sram)]
	_memory_badge.tooltip_text = "\n".join(McuMemory.get_summary(usage))
	var fill: Color = ThemeBuilder.INSET
	var text: Color = ThemeBuilder.TEXT_PRIMARY
	if maxf(flash, sram) > 1.0:
		fill = ThemeBuilder.TERRACOTTA
		text = Color.WHITE
	elif maxf(flash, sram) > McuMemory.LOW_SRAM_RATIO:
		fill = ThemeBuilder.AMBER
	_memory_badge.add_theme_stylebox_override("panel", ThemeBuilder._make_box(fill, fill.darkened(0.2), 1, 8, 2, 6))
	_memory_label.add_theme_color_override("font_color", text)


## Names the preset while the sketch is an unchanged copy of it.
func _refresh_preset_selection() -> void:
	var selected: int = 0
	var board: ComponentInstance = get_current_board()
	if board != null and _tab == McuPreprocessor.MAIN_TAB and not _stored_code.is_empty():
		for i: int in FirmwarePresets.PRESET_IDS.size():
			if FirmwarePresets.get_code(FirmwarePresets.PRESET_IDS[i], board.component_data) == _stored_code:
				selected = i + 1
	_preset_selector.select(selected)


func _on_board_item_selected(index: int) -> void:
	select_board(String(_board_selector.get_item_metadata(index)))


func _on_preset_item_selected(index: int) -> void:
	if index > 0 and load_preset(FirmwarePresets.PRESET_IDS[index - 1]):
		# So that Ctrl+Z undoes the preset and not the last workbench edit
		_code_edit.grab_focus()


func _build_ui() -> void:
	_dock = PanelContainer.new()
	_dock.name = "CodeEditorDock"
	_dock.visible = false
	_dock.mouse_filter = Control.MOUSE_FILTER_STOP
	# The wheel must scroll the sketch, never zoom the camera behind it
	_dock.mouse_force_pass_scroll_events = false
	_dock.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_dock.offset_left = SIDE_OFFSET_PX
	_dock.offset_right = -SIDE_OFFSET_PX
	_dock.offset_bottom = -BOTTOM_OFFSET_PX
	_dock.offset_top = -get_occupied_height_px()
	var frame: StyleBoxFlat = ThemeBuilder.make_panel_frame()
	# Room for the round corners below the dark code
	frame.content_margin_bottom = 9.0
	_dock.add_theme_stylebox_override("panel", frame)
	add_child(_dock)

	# Editor and serial monitor side by side, each below its own header bar
	var columns := HBoxContainer.new()
	columns.name = "CodeColumns"
	columns.add_theme_constant_override("separation", 0)
	_dock.add_child(columns)

	var editor_column := VBoxContainer.new()
	editor_column.name = "EditorColumn"
	editor_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor_column.add_theme_constant_override("separation", 0)
	columns.add_child(editor_column)
	_editor_column = editor_column
	_build_toolbar(editor_column)
	_build_tab_strip(editor_column)
	_build_editor(editor_column)

	columns.add_child(ThemeBuilder.make_hairline(true))
	_build_serial_monitor(columns)
	_build_handles()


## They lie over the edges, so that they take no room.
func _build_handles() -> void:
	var layer := Control.new()
	layer.name = "HandleLayer"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock.add_child(layer)
	_height_handle = ResizeHandle.new("HeightHandle", true, 3.0)
	_height_handle.tooltip_text = tr("Drag to change the height. Double-click for the usual one")
	layer.add_child(_height_handle)
	_height_handle.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_height_handle.offset_top = -ResizeHandle.THICKNESS_PX * 0.5
	_height_handle.offset_bottom = ResizeHandle.THICKNESS_PX * 0.5
	_height_handle.drag_started.connect(func() -> void: _drag_start_px = get_height_px())
	_height_handle.dragged.connect(func(distance_px: float) -> void: set_height_px(_drag_start_px - distance_px))
	_height_handle.reset_requested.connect(set_height_px.bind(PANEL_HEIGHT_PX))
	_split_handle = ResizeHandle.new("SplitHandle", false, 1.0 - SPLIT_HANDLE_SHIFT_PX)
	_split_handle.tooltip_text = tr("Drag to share the room between sketch and serial monitor")
	layer.add_child(_split_handle)
	_split_handle.size.x = ResizeHandle.THICKNESS_PX
	_split_handle.drag_started.connect(func() -> void: _drag_start_px = get_serial_width_px())
	_split_handle.dragged.connect(func(distance_px: float) -> void: set_serial_width_px(_drag_start_px - distance_px))
	_split_handle.reset_requested.connect(set_serial_width_px.bind(SERIAL_WIDTH_PX))
	_serial_column.item_rect_changed.connect(_place_split_handle)


func _build_toolbar(parent: Control) -> void:
	var header: HBoxContainer = ThemeBuilder.add_panel_header(parent, "CodeHeader", "CodeTitle", tr("Code"))
	_code_title_label = header.get_node("CodeTitle") as Label

	_board_selector = _make_selector("BoardSelector", 110.0)
	_board_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_selector.tooltip_text = tr("The board whose sketch is shown")
	_board_selector.item_selected.connect(_on_board_item_selected)
	header.add_child(_board_selector)

	_memory_badge = PanelContainer.new()
	_memory_badge.name = "MemoryBadge"
	_memory_badge.visible = false
	_memory_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_memory_badge)
	_memory_label = Label.new()
	_memory_label.name = "MemoryLabel"
	_memory_label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_META_FONT_SIZE)
	_memory_badge.add_child(_memory_label)

	_preset_selector = _make_selector("PresetSelector", 110.0)
	_preset_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_selector.size_flags_stretch_ratio = 0.7
	_preset_selector.allow_reselect = true
	_preset_selector.add_item(tr(PRESET_PROMPT_TEXT))
	_preset_selector.set_item_disabled(0, true)
	for preset_id: String in FirmwarePresets.PRESET_IDS:
		_preset_selector.add_item(tr(FirmwarePresets.PRESET_NAMES[preset_id]))
	_preset_selector.get_popup().max_size = Vector2i(400, 300)
	_preset_selector.item_selected.connect(_on_preset_item_selected)
	header.add_child(_preset_selector)


func _build_tab_strip(parent: Control) -> void:
	var strip := PanelContainer.new()
	strip.name = "TabStrip"
	strip.custom_minimum_size = Vector2(0.0, TAB_STRIP_HEIGHT_PX)
	strip.add_theme_stylebox_override("panel", ThemeBuilder._make_box(ThemeBuilder.PANEL_BG, ThemeBuilder.BORDER, 0, 4, 0))
	parent.add_child(strip)

	_tab_row = _make_strip_row(strip, "TabRow")
	_tab_bar = TabBar.new()
	_tab_bar.name = "SketchTabBar"
	_tab_bar.focus_mode = Control.FOCUS_NONE
	_tab_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_bar.tab_close_display_policy = TabBar.CLOSE_BUTTON_SHOW_NEVER
	_tab_bar.max_tab_width = 200
	ThemeBuilder.apply_flat_tabs(_tab_bar)
	_tab_bar.tab_changed.connect(_on_tab_changed)
	_tab_bar.tab_button_pressed.connect(_on_tab_close_pressed)
	_tab_bar.gui_input.connect(_on_tab_bar_input)
	_tab_row.add_child(_tab_bar)
	_rename_tab_button = _make_strip_button(_tab_row, "RenameTabButton", tr("Rename"))
	_rename_tab_button.pressed.connect(func() -> void: _ask_tab_name(_tab))
	_add_tab_button = _make_strip_button(_tab_row, "AddTabButton", "+")
	_add_tab_button.pressed.connect(_ask_tab_name.bind(""))

	_name_row = _make_strip_row(strip, "TabNameRow")
	_name_label = _make_strip_label(_name_row, "TabNameLabel", ThemeBuilder.TEXT_MUTED)
	_name_edit = LineEdit.new()
	_name_edit.name = "TabNameEdit"
	_name_edit.custom_minimum_size = Vector2(TAB_NAME_WIDTH_PX, 0.0)
	_name_edit.max_length = SketchTabs.MAX_NAME_LENGTH
	_name_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Enter with a wrong name keeps the cursor here to correct it
	_name_edit.keep_editing_on_text_submit = true
	ThemeBuilder.apply_compact_line_edit(_name_edit)
	_name_edit.text_submitted.connect(_submit_tab_name)
	_name_row.add_child(_name_edit)
	_name_error = _make_strip_label(_name_row, "TabNameError", ThemeBuilder.DANGER_TEXT)
	_name_error.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_error.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_error.mouse_filter = Control.MOUSE_FILTER_PASS
	_tab_name_ok_button = _make_strip_button(_name_row, "TabNameOkButton", tr("OK"))
	_tab_name_ok_button.pressed.connect(_submit_tab_name)
	_tab_name_cancel_button = _make_strip_button(_name_row, "TabNameCancelButton", tr("Cancel"))
	_tab_name_cancel_button.pressed.connect(cancel_tab_question)

	_remove_row = _make_strip_row(strip, "TabRemoveRow")
	_remove_label = _make_strip_label(_remove_row, "TabRemoveLabel", ThemeBuilder.TEXT_PRIMARY)
	_remove_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_remove_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_tab_remove_button = _make_strip_button(_remove_row, "TabRemoveButton", tr("Delete"))
	_tab_remove_button.pressed.connect(_confirm_remove_tab)
	_tab_keep_button = _make_strip_button(_remove_row, "TabKeepButton", tr("Keep"))
	_tab_keep_button.pressed.connect(cancel_tab_question)
	_show_strip_row(_tab_row)


static func _make_strip_row(parent: Control, node_name: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = node_name
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	return row


static func _make_strip_label(parent: Control, node_name: String, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


static func _make_strip_button(parent: Control, node_name: String, text: String) -> Button:
	var button: Button = _make_button(node_name, text, "")
	ThemeBuilder.apply_compact_button(button, 8, 0, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	button.custom_minimum_size = Vector2(26.0, 22.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(button)
	return button


func _build_editor(parent: Control) -> void:
	_code_edit = CodeEdit.new()
	_code_edit.name = "SketchEdit"
	_code_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for state: String in ["normal", "read_only"]:
		_code_edit.add_theme_stylebox_override(
			state, ThemeBuilder.make_screen_box(6, 6)
		)
	_code_edit.placeholder_text = tr("Write a C/C++ sketch, or load a preset")
	_code_edit.gutters_draw_line_numbers = true
	_code_edit.highlight_current_line = true
	_code_edit.indent_automatic = true
	_code_edit.indent_size = 2
	_code_edit.indent_use_spaces = true
	_code_edit.auto_brace_completion_enabled = true
	_code_edit.add_comment_delimiter("//", "", true)
	_code_edit.add_comment_delimiter("/*", "*/")
	_code_edit.syntax_highlighter = _build_highlighter()
	_code_edit.text_changed.connect(_store_code)
	parent.add_child(_code_edit)

	_empty_state = CenterContainer.new()
	_empty_state.name = "CodeEmptyState"
	_empty_state.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(_empty_state)
	var empty_label := Label.new()
	empty_label.text = tr("No board to program.\nPlace an AVR board, ESP32 or STM32.")
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_NAME_FONT_SIZE)
	empty_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	_empty_label = empty_label
	_empty_state.add_child(empty_label)


func _build_serial_monitor(parent: Control) -> void:
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(SERIAL_WIDTH_PX, 0.0)
	column.name = "SerialColumn"
	_serial_column = column
	column.add_theme_constant_override("separation", 0)
	parent.add_child(column)

	var header: HBoxContainer = ThemeBuilder.add_panel_header(
		column, "SerialHeader", "SerialTitle", tr("Serial Monitor")
	)
	_serial_title_label = header.get_node("SerialTitle") as Label
	_serial_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clear_button = _make_button("ClearSerialButton", tr("Clear"), tr("Remove all serial output"))
	ThemeBuilder.apply_header_button(_clear_button)
	_clear_button.disabled = true
	_clear_button.pressed.connect(clear_serial)
	header.add_child(_clear_button)
	_expand_icon = IconFactory.make_icon(IconFactory.EXPAND, 14)
	_restore_icon = IconFactory.make_icon(IconFactory.RESTORE, 14)
	_expand_button = _make_button("ExpandCodeEditorButton", "", "")
	ThemeBuilder.apply_header_button(_expand_button)
	_expand_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_expand_button.pressed.connect(func() -> void: set_expanded(not _is_expanded))
	header.add_child(_expand_button)
	# At the right end, like the collapse buttons of the other panels
	_collapse_button = _make_button("CollapseCodeEditorButton", "▼", tr("Close the code editor (K / Esc)"))
	ThemeBuilder.apply_header_button(_collapse_button)
	_collapse_button.pressed.connect(set_open.bind(false))
	header.add_child(_collapse_button)

	_notes_log = RichTextLabel.new()
	_notes_log.name = "SerialNotes"
	_notes_log.visible = false
	_notes_log.selection_enabled = true
	_notes_log.context_menu_enabled = true
	_notes_log.add_theme_stylebox_override("normal", ThemeBuilder.make_screen_box(12, 5))
	_notes_log.add_theme_font_size_override("normal_font_size", ThemeBuilder.PANEL_META_FONT_SIZE)
	_notes_log.resized.connect(func() -> void: _fit_notes.call_deferred())
	column.add_child(_notes_log)

	_serial_log = RichTextLabel.new()
	_serial_log.name = "SerialLog"
	_serial_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_serial_log.scroll_following = true
	_serial_log.selection_enabled = true
	_serial_log.context_menu_enabled = true
	_serial_log.add_theme_stylebox_override(
		"normal", ThemeBuilder.make_screen_box(12, 6)
	)
	_serial_log.add_theme_font_override("normal_font", ThemeBuilder.build_monospace_font())
	_serial_log.add_theme_font_size_override("normal_font_size", 13)
	_serial_log.add_theme_color_override("default_color", ThemeBuilder.SCREEN_TEXT)
	column.add_child(_serial_log)
	_build_serial_input(column)


func _build_serial_input(parent: Control) -> void:
	var bar := PanelContainer.new()
	bar.name = "SerialInputBar"
	var box: StyleBoxFlat = ThemeBuilder._make_box(ThemeBuilder.SURFACE, ThemeBuilder.BORDER, 0, 6, 5)
	box.border_width_top = 1
	bar.add_theme_stylebox_override("panel", box)
	parent.add_child(bar)
	var row := HBoxContainer.new()
	row.name = "SerialInputRow"
	row.add_theme_constant_override("separation", 5)
	bar.add_child(row)

	_serial_input = LineEdit.new()
	_serial_input.name = "SerialInput"
	_serial_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_serial_input.max_length = MAX_SERIAL_INPUT_CHARS
	_serial_input.keep_editing_on_text_submit = true
	ThemeBuilder.apply_compact_line_edit(_serial_input)
	_serial_input.text_submitted.connect(submit_serial)
	row.add_child(_serial_input)

	_ending_selector = _make_selector("LineEndingSelector", 66.0)
	_ending_selector.tooltip_text = tr("What is sent after the text: a new line (NL), a carriage return (CR), both or nothing")
	for ending: String in LINE_ENDINGS:
		_ending_selector.add_item(tr(ending))
	row.add_child(_ending_selector)

	_send_button = _make_button("SendSerialButton", tr("Send"), tr("Send the text to the board (Enter)"))
	ThemeBuilder.apply_header_button(_send_button)
	_send_button.pressed.connect(submit_serial)
	row.add_child(_send_button)


static func _build_highlighter() -> CodeHighlighter:
	var highlighter := CodeHighlighter.new()
	highlighter.number_color = NUMBER_COLOR
	highlighter.symbol_color = SYMBOL_COLOR
	highlighter.function_color = FUNCTION_COLOR
	highlighter.member_variable_color = FUNCTION_COLOR
	for color: Color in KEYWORD_COLORS:
		for keyword: String in KEYWORD_COLORS[color]:
			highlighter.add_keyword_color(keyword, color)
	highlighter.add_color_region("//", "", COMMENT_COLOR, true)
	highlighter.add_color_region("/*", "*/", COMMENT_COLOR)
	highlighter.add_color_region("\"", "\"", STRING_COLOR)
	highlighter.add_color_region("'", "'", STRING_COLOR)
	highlighter.add_color_region("#", "", DIRECTIVE_COLOR, true)
	return highlighter


static func _make_button(node_name: String, text: String, tip: String) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.text = text
	btn.tooltip_text = tip
	btn.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_compact_button(btn, 12, 4, 14)
	return btn


static func _make_selector(node_name: String, width_px: float) -> OptionButton:
	var selector := OptionButton.new()
	selector.name = node_name
	selector.custom_minimum_size = Vector2(width_px, 0.0)
	selector.fit_to_longest_item = false
	selector.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	selector.focus_mode = Control.FOCUS_NONE
	selector.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ThemeBuilder.apply_compact_button(selector, 8, 3, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	return selector
