class_name CodeEditorPanel
extends Control
## Collapsible bottom panel: the sketch of one MCU board, starter presets and the serial monitor.
## Every edit is written to the board (ComponentInstance.set_firmware_code()) as it is typed.
## All measurements here are in px (screen space).

signal open_changed(is_open: bool)

const PANEL_HEIGHT_PX: float = 330.0
const BOTTOM_OFFSET_PX: float = 48.0
## The panel sits between the Component Library and the Inspector.
const LEFT_OFFSET_PX: float = (
	ComponentLibrary.LEFT_MARGIN_PX + ComponentLibrary.PANEL_WIDTH_PX + 12.0
)
const RIGHT_OFFSET_PX: float = (
	InspectorPanel.RIGHT_MARGIN_PX + InspectorPanel.PANEL_WIDTH_PX + 12.0
)
const HANDLE_MARGIN_PX: float = 8.0
const SERIAL_WIDTH_PX: float = 290.0
const MAX_SERIAL_LINES: int = 1000
## From this many new lines on, writing the whole log again is faster than adding them one by one.
const SERIAL_REWRITE_LINES: int = 25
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
const COMMENT_COLOR := Color(0.48, 0.58, 0.52)
const DIRECTIVE_COLOR := Color(0.78, 0.62, 0.86)
const SYMBOL_COLOR := Color(0.74, 0.78, 0.84)

const KEYWORD_COLORS: Dictionary = {
	TYPE_COLOR: ["void", "int", "float", "bool", "const", "char", "long", "unsigned", "String"],
	CONTROL_COLOR: ["if", "else", "for", "while", "return"],
	CONSTANT_COLOR: [
		"HIGH", "LOW", "INPUT", "OUTPUT", "INPUT_PULLUP", "LED_BUILTIN", "true", "false",
		"WHITE", "BLACK", "SSD1306_WHITE", "SSD1306_BLACK",
	],
	API_COLOR: [
		"setup", "loop", "pinMode", "digitalWrite", "digitalRead", "analogRead", "analogWrite",
		"delay", "millis", "map", "min", "max", "random",
		"Serial", "Wire", "oled", "ds18b20", "servo", "hcsr04",
	],
}

var _is_open: bool = false
var _boards: Array[ComponentInstance] = []
## The board being edited. Read it through get_current_board(), which drops freed boards.
var _board: ComponentInstance = null
## Editor text already stored on the board.
var _stored_code: String = ""
var _serial_lines: PackedStringArray = []
## True while the last serial line has no line end yet.
var _serial_line_open: bool = false
var _editing_locked: bool = false

var _handle_button: Button
var _dock: PanelContainer
var _collapse_button: Button
var _board_selector: OptionButton
var _preset_selector: OptionButton
var _code_edit: CodeEdit
var _empty_state: Control
var _serial_log: RichTextLabel
var _clear_button: Button


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	_refresh_board_ui()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Screen height the open panel takes up, measured from the bottom edge.
static func get_occupied_height_px() -> float:
	return PANEL_HEIGHT_PX + BOTTOM_OFFSET_PX


func is_open() -> bool:
	return _is_open


func set_open(open: bool) -> void:
	if _is_open == open:
		return
	_is_open = open
	if not open:
		release_editor_focus()
		_serial_log.release_focus()
	_dock.visible = open
	_handle_button.visible = not open
	open_changed.emit(open)


func has_editor_focus() -> bool:
	return _code_edit.has_focus()


func release_editor_focus() -> void:
	if _code_edit.has_focus():
		_code_edit.release_focus()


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


func get_serial_text() -> String:
	return "\n".join(_serial_lines)


func is_empty_state_visible() -> bool:
	return _empty_state.visible


func get_dock() -> PanelContainer:
	return _dock


func get_handle_button() -> Button:
	return _handle_button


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


func get_clear_button() -> Button:
	return _clear_button


func _show_board(board: ComponentInstance) -> void:
	var previous: ComponentInstance = get_current_board()
	if board != previous:
		_store_code()
		if previous != null:
			previous.firmware_code_changed.disconnect(_on_board_code_changed)
		_board = board
		if board != null:
			board.firmware_code_changed.connect(_on_board_code_changed)
		_show_code(board.get_firmware_code() if board != null else "")
	_refresh_board_ui()


func _show_code(code: String) -> void:
	_code_edit.text = code
	# Otherwise Ctrl+Z could bring back the sketch of another board
	_code_edit.clear_undo_history()
	_stored_code = _code_edit.text
	_refresh_preset_selection()


## Writes the editor text to the board. CodeEdit reports typing at the end of the frame, so this is
## also called before another board is shown.
func _store_code() -> void:
	var board: ComponentInstance = get_current_board()
	if board == null or _code_edit.text == _stored_code:
		return
	_stored_code = _code_edit.text
	board.set_firmware_code(_stored_code)
	_refresh_preset_selection()


## The board's code was changed from outside the editor (project load, duplicate, undo).
func _on_board_code_changed(code: String) -> void:
	if code != _stored_code:
		_show_code(code)


func _refresh_board_ui() -> void:
	var current: ComponentInstance = get_current_board()
	_board_selector.clear()
	for board: ComponentInstance in _boards:
		_board_selector.add_item("%s (%s)" % [board.component_data.name, board.instance_id])
		_board_selector.set_item_metadata(-1, board.instance_id)
		if board == current:
			_board_selector.select(_board_selector.item_count - 1)
	_board_selector.disabled = current == null
	if current == null:
		_board_selector.text = NO_BOARD_TEXT
	_code_edit.visible = current != null
	_empty_state.visible = current == null

	var has_presets: bool = current != null and FirmwarePresets.has_board(current.component_data.id)
	_preset_selector.disabled = not has_presets or _editing_locked
	_code_edit.tooltip_text = LOCKED_TEXT if _editing_locked else ""
	_preset_selector.tooltip_text = LOCKED_TEXT if _editing_locked else (
		"Replace the sketch with an example for this board (Ctrl+Z in the editor restores it)"
		if has_presets or current == null
		else "There are no examples for this board"
	)
	_refresh_preset_selection()


## Names the preset while the sketch is an unchanged copy of it.
func _refresh_preset_selection() -> void:
	var selected: int = 0
	var board: ComponentInstance = get_current_board()
	if board != null and not _stored_code.is_empty():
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
	_handle_button = _make_button("CodeEditorHandle", "▲ Code [K]", "Open the code editor and serial monitor (K)")
	_handle_button.icon = IconFactory.make_icon(IconFactory.CODE)
	_handle_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_handle_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_handle_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_handle_button.offset_right = -InspectorPanel.RIGHT_MARGIN_PX
	_handle_button.offset_left = _handle_button.offset_right
	_handle_button.offset_bottom = -HANDLE_MARGIN_PX
	_handle_button.offset_top = _handle_button.offset_bottom
	_handle_button.pressed.connect(set_open.bind(true))
	add_child(_handle_button)

	_dock = PanelContainer.new()
	_dock.name = "CodeEditorDock"
	_dock.visible = false
	_dock.mouse_filter = Control.MOUSE_FILTER_STOP
	# The wheel must scroll the sketch, never zoom the camera behind it
	_dock.mouse_force_pass_scroll_events = false
	_dock.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_dock.offset_left = LEFT_OFFSET_PX
	_dock.offset_right = -RIGHT_OFFSET_PX
	_dock.offset_bottom = -BOTTOM_OFFSET_PX
	_dock.offset_top = -get_occupied_height_px()
	_dock.add_theme_stylebox_override("panel", ThemeBuilder.make_panel_frame())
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
	_build_toolbar(editor_column)
	_build_editor(editor_column)

	columns.add_child(ThemeBuilder.make_hairline(true))
	_build_serial_monitor(columns)


func _build_toolbar(parent: Control) -> void:
	var header: HBoxContainer = ThemeBuilder.add_panel_header(parent, "CodeHeader", "CodeTitle", "Code")

	_board_selector = _make_selector("BoardSelector", 200.0)
	_board_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_selector.tooltip_text = "The board whose sketch is shown"
	_board_selector.item_selected.connect(_on_board_item_selected)
	header.add_child(_board_selector)

	_preset_selector = _make_selector("PresetSelector", 200.0)
	_preset_selector.allow_reselect = true
	_preset_selector.add_item(PRESET_PROMPT_TEXT)
	_preset_selector.set_item_disabled(0, true)
	for preset_id: String in FirmwarePresets.PRESET_IDS:
		_preset_selector.add_item(FirmwarePresets.PRESET_NAMES[preset_id])
	_preset_selector.item_selected.connect(_on_preset_item_selected)
	header.add_child(_preset_selector)


func _build_editor(parent: Control) -> void:
	_code_edit = CodeEdit.new()
	_code_edit.name = "SketchEdit"
	_code_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for state: String in ["normal", "read_only"]:
		_code_edit.add_theme_stylebox_override(
			state, ThemeBuilder._make_box(ThemeBuilder.BG_DARK, ThemeBuilder.BORDER, 0, 6, 6)
		)
	_code_edit.placeholder_text = "Write an Arduino sketch, or load a preset"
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
	empty_label.text = "No board to program.\nPlace an ESP32 or STM32."
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_NAME_FONT_SIZE)
	empty_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	_empty_state.add_child(empty_label)


func _build_serial_monitor(parent: Control) -> void:
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(SERIAL_WIDTH_PX, 0.0)
	column.name = "SerialColumn"
	column.add_theme_constant_override("separation", 0)
	parent.add_child(column)

	var header: HBoxContainer = ThemeBuilder.add_panel_header(
		column, "SerialHeader", "SerialTitle", "Serial Monitor"
	)
	(header.get_node("SerialTitle") as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clear_button = _make_button("ClearSerialButton", "Clear", "Remove all serial output")
	ThemeBuilder.apply_header_button(_clear_button)
	_clear_button.disabled = true
	_clear_button.pressed.connect(clear_serial)
	header.add_child(_clear_button)
	# At the right end, like the collapse buttons of the other panels
	_collapse_button = _make_button("CollapseCodeEditorButton", "▼", "Close the code editor (K / Esc)")
	ThemeBuilder.apply_header_button(_collapse_button)
	_collapse_button.pressed.connect(set_open.bind(false))
	header.add_child(_collapse_button)

	_serial_log = RichTextLabel.new()
	_serial_log.name = "SerialLog"
	_serial_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_serial_log.scroll_following = true
	_serial_log.selection_enabled = true
	_serial_log.context_menu_enabled = true
	_serial_log.add_theme_stylebox_override(
		"normal", ThemeBuilder._make_box(ThemeBuilder.BG_DARK, ThemeBuilder.BORDER, 0, 12, 6)
	)
	_serial_log.add_theme_font_override("normal_font", ThemeBuilder.build_monospace_font())
	_serial_log.add_theme_font_size_override("normal_font_size", 13)
	_serial_log.add_theme_color_override("default_color", ThemeBuilder.TEXT_PRIMARY)
	column.add_child(_serial_log)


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
