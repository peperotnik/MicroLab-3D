class_name OpenProjectPanel
extends Control
## Gallery of projects on the main menu: a big + card and the saved `.microlab.json` projects from `user://projects/` as cards with
## their pictures and, below them, the built-in examples from `res://data/examples/`. Each of the two lists scrolls on its own. A click
## on a card opens it. Indexes, counts and entries without "example" in their name are about saved projects only.
## Built in GDScript; UI measurements are in px (screen space).

signal project_selected(project_path: String)
## The + card. The menu asks for a name.
signal new_project_requested
signal project_deleted(project_path: String)
signal closed

const BACKDROP_COLOR := Color(ThemeBuilder.TEXT_PRIMARY, 0.45)
const TITLE_FONT_PX: int = 24
const SECTION_FONT_PX: int = 15
const HINT_FONT_PX: int = 13
const PANEL_PAD_X_PX: int = 26
const PANEL_PAD_Y_PX: int = 16
const CARD_GAP_PX: int = 14
## Room around the cards for the shadow and for a card that is lifted by the mouse.
const CARD_ROOM_PX: int = 8
## As high as the card of a project. Without one in its row the + card would have no height of its own.
const NEW_CARD_HEIGHT_PX: float = 165.0
## [height of the window, columns of cards, height of the list of saved projects, height of an example, gap between examples,
## height of the list of examples]. A window lower than the second one gets the values of the first. The list of examples
## ends in the middle of a card, which shows that there are more.
const SIZES: Array[Array] = [[0.0, 5, 206.0, 36.0, 4, 392.0], [1000.0, 6, 300.0, 42.0, 5, 460.0]]
## Words about each built-in example, by the number that its file name starts with.
const EXAMPLE_BADGES: Dictionary = {
	"01": ["OLED", "Animation"], "02": ["LED", "PWM"], "03": ["Soldering", "No code"], "04": ["Sensors", "Servo"],
	"05": ["Nano V3", "9 V battery"], "06": ["Soldering", "Nano V3"], "07": ["Servo", "Uno R3", "OLED"], "08": ["Buzzer", "Uno R3", "Serial"],
	"09": ["OLED", "Enclosure"], "10": ["Robot Head", "Studio"],
	"11": ["Joystick", "OLED", "Enclosure"], "12": ["Motor", "PWM"], "13": ["Relay", "Sensors"], "14": ["WS2812B", "7-Segment"],
	"15": ["UART", "I2C", "LCD 16×2"], "16": ["SPI", "TFT", "LED Matrix"],
	"17": ["Keypad", "LCD 16×2", "Servo"], "18": ["DHT22", "MPU6050", "Encoder"],
	"19": ["L298N", "DC Motor", "Enclosure"], "20": ["Stepper", "ULN2003", "Enclosure"],
}
## Short description of each built-in example, by the number that its file name starts with.
const EXAMPLE_DESCRIPTIONS: Dictionary = {
	"01": "ESP32-C3 driving animated robot eyes on a 128×64 I2C OLED display.",
	"02": "ESP32-WROOM-32 reading a 10 kΩ potentiometer to dim a red LED via PWM.",
	"03": "Pure hardware LED circuit soldered on a 50×70 mm perfboard with a tactile button.",
	"04": "ESP32-C3 reading DS18B20 temperature and HC-SR04 distance to steer an SG90 servo.",
	"05": "Nano V3 powered by a 9 V battery through a toggle switch on an 830-point breadboard.",
	"06": "Nano V3 soldered onto a 50×70 mm perfboard with a 9 V battery, switch, and LED.",
	"07": "Uno R3 ultrasonic radar sweeping an HC-SR04 on an SG90 servo with OLED plot and buzzer.",
	"08": "Uno R3 piezo synthesizer controlled by serial commands and a hardware button interrupt.",
	"09": "Soldered ESP32-C3 perfboard gadget with panel-mounted OLED, button, LED, and printable enclosure.",
	"10": "ESP32-C3 ultrasonic robot head built in Enclosure Studio with OLED eyes and custom CSG shell.",
	"11": "Handheld ESP32-C3 mini console with KY-023 thumb joystick, OLED display, buzzer, and enclosure.",
	"12": "Uno R3 smart fan thermostat: DS18B20 drives a DC motor via IRLZ44N MOSFET PWM and 1N4007 flyback diode.",
	"13": "Uno R3 night motion alarm: LDR light threshold and HC-SR501 PIR trigger a 5 V relay via 2N2222.",
	"14": "Uno R3 interactive indicator combining an 8-LED WS2812B RGB strip and a 7-segment digit.",
	"15": "Two Nano V3 boards linked by UART: Board 1 streams DS18B20 temperature to Board 2 on a 16×2 I2C LCD and TM1637.",
	"16": "Uno R3 telemetry dashboard: KY-023 joystick drives a 160×128 color SPI TFT, 8×8 LED matrix, and 12-LED WS2812B ring.",
	"17": "Uno R3 keypad code lock: 4×4 matrix keypad, 16×2 I2C LCD, SG90 bolt servo, buzzer, and status LEDs (PIN 1234).",
	"18": "Uno R3 weather and tilt station: DHT22 climate sensor, KY-040 rotary encoder, MPU6050 IMU, and 16×2 I2C LCD on a shared I2C bus.",
	"19": "Nano V3 DC motor controller in a printable enclosure: 4× AA battery pack, toggle switch, L298N H-bridge, potentiometer speed dial, FWD/REV button, and RGB status LED.",
	"20": "Nano V3 stepper turntable in a printable enclosure: 28BYJ-48 stepper driven by ULN2003, CW/CCW ±45° buttons, 16×2 I2C LCD, and 5 V supply.",
}

var _projects_dir: String = ProjectSerializer.PROJECTS_DIR
var _entries: Array[Dictionary] = []
var _selected_index: int = -1
var _example_entries: Array[Dictionary] = []
## At most one of the two selected indexes is not -1.
var _selected_example_index: int = -1
## The saved project that the user is asked about, or "".
var _path_to_delete: String = ""
var _name_to_delete: String = ""

var _heading_label: Label
var _saved_heading_label: Label
var _example_heading_label: Label
var _example_hint_label: Label
var _new_card_label: Label
var _count_label: Label
var _empty_label: Label
var _scroll: ScrollContainer
var _project_grid: GridContainer
var _new_card: Button
var _cards: Array[ProjectCard] = []
var _example_section: VBoxContainer
var _example_scroll: ScrollContainer
var _example_list_box: VBoxContainer
var _example_cards: Array[ProjectCard] = []
var _refresh_button: Button
var _close_button: Button
var _open_selected_button: Button
var _delete_dialog: Control
var _delete_label: Label
var _delete_hint_label: Label
var _delete_cancel_button: Button
var _delete_confirm_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	SoundEffects.connect_buttons(self)
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _heading_label != null:
		retranslate()


func retranslate() -> void:
	if _heading_label != null:
		_heading_label.text = tr("Projects")
	if _saved_heading_label != null:
		_saved_heading_label.text = tr("Your projects")
	if _example_heading_label != null:
		_example_heading_label.text = tr("Example Projects")
	if _example_hint_label != null:
		_example_hint_label.text = tr("Read-only. Your first change goes into a copy of your own.")
	if _empty_label != null:
		_empty_label.text = tr("No saved projects")
	if _new_card != null:
		_new_card.tooltip_text = tr("Name a new project and open its workshop")
	if _new_card_label != null:
		_new_card_label.text = tr("New Workshop")
	if _refresh_button != null:
		_refresh_button.text = tr("Refresh")
	if _close_button != null:
		_close_button.text = tr("Cancel")
	if _open_selected_button != null:
		_open_selected_button.text = tr("Open Selected")
	if _delete_hint_label != null:
		_delete_hint_label.text = tr("Its file and its picture are deleted. This cannot be undone.")
	if _delete_cancel_button != null:
		_delete_cancel_button.text = tr("Cancel")
	if _delete_confirm_button != null:
		_delete_confirm_button.text = tr("Delete")
	if _delete_dialog != null and _delete_dialog.visible and not _name_to_delete.is_empty():
		_delete_label.text = tr("Delete '%s'?") % _name_to_delete
	if _example_list_box != null:
		refresh_list()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("menu_back"):
		if is_asking_to_delete():
			cancel_delete()
		else:
			close()
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func set_projects_dir(dir_path: String) -> void:
	_projects_dir = dir_path.strip_edges()
	if _projects_dir.is_empty():
		_projects_dir = ProjectSerializer.PROJECTS_DIR
	if _example_list_box != null:
		refresh_list()


func get_projects_dir() -> String:
	return _projects_dir


func open() -> void:
	refresh_list()
	visible = true
	if not is_inside_tree():
		return
	_scroll.scroll_vertical = 0
	_example_scroll.scroll_vertical = 0
	_focus_default()
	UiSpring.pop_in_cascade([_new_card] + _cards + _example_cards)


func close() -> void:
	if not visible:
		return
	cancel_delete()
	visible = false
	closed.emit()


func get_entries() -> Array[Dictionary]:
	return _entries.duplicate()


func get_project_count() -> int:
	return _entries.size()


func get_selected_index() -> int:
	return _selected_index


func get_example_entries() -> Array[Dictionary]:
	return _example_entries.duplicate()


func get_example_count() -> int:
	return _example_entries.size()


func get_selected_example_index() -> int:
	return _selected_example_index


func get_new_card() -> Button:
	return _new_card


func get_cards() -> Array[ProjectCard]:
	return _cards.duplicate()


func get_example_cards() -> Array[ProjectCard]:
	return _example_cards.duplicate()


## Path of the selected saved project or example, "" when nothing is selected.
func get_selected_project_path() -> String:
	if _selected_example_index >= 0 and _selected_example_index < _example_entries.size():
		return String(_example_entries[_selected_example_index].get("path", ""))
	if _selected_index < 0 or _selected_index >= _entries.size():
		return ""
	return String(_entries[_selected_index].get("path", ""))


func select_example_by_index(index: int) -> bool:
	var found: bool = index >= 0 and index < _example_entries.size()
	_selected_index = -1
	_selected_example_index = index if found else -1
	_sync_selection_ui()
	return found


func select_project_by_index(index: int) -> bool:
	_selected_example_index = -1
	if index < 0 or index >= _entries.size():
		_selected_index = -1
		_sync_selection_ui()
		return false
	_selected_index = index
	_sync_selection_ui()
	return true


func select_project_by_name(project_name: String) -> bool:
	var target: String = ProjectSerializer.sanitize_project_name(project_name)
	for i: int in _entries.size():
		if String(_entries[i].get("name", "")) == target:
			return select_project_by_index(i)
	return false


func open_selected_project() -> bool:
	var path: String = get_selected_project_path()
	if path.is_empty():
		return false
	project_selected.emit(path)
	return true


func refresh_list() -> void:
	_entries = ProjectSerializer.list_saved_projects(_projects_dir)
	_example_entries = ProjectSerializer.list_example_projects()
	var fitting: Array = SIZES[1] if size.y >= SIZES[1][0] else SIZES[0]

	_count_label.text = (
		tr("1 saved project")
		if _entries.size() == 1
		else tr("%d saved projects") % _entries.size()
	)
	_project_grid.columns = fitting[1]
	_scroll.custom_minimum_size = Vector2(
		(ProjectCard.TILE_WIDTH_PX + CARD_GAP_PX) * _project_grid.columns - CARD_GAP_PX + CARD_ROOM_PX * 2 + 12.0, fitting[2]
	)
	_example_scroll.custom_minimum_size.y = fitting[5]
	_empty_label.visible = _entries.is_empty()

	_clear(_project_grid)
	_cards.clear()
	for i: int in _entries.size():
		var entry: Dictionary = _entries[i]
		var card: ProjectCard = ProjectCard.make_tile(entry, ProjectCard.format_modified(entry["modified_unix"]))
		card.add_delete_button("DeleteProjectButton_%d" % i)
		card.delete_requested.connect(ask_to_delete.bind(i))
		_add_card(card, _project_grid, "Project", i, select_project_by_index)
		_cards.append(card)

	_clear(_example_list_box)
	_example_list_box.add_theme_constant_override("separation", fitting[4])
	_example_cards.clear()
	for i: int in _example_entries.size():
		var entry: Dictionary = _example_entries[i]
		var note: String = tr("%d parts · %d wires") % [entry["component_count"], entry["wire_count"]]
		var card: ProjectCard = ProjectCard.make_strip(entry, get_badges(entry), note, fitting[3])
		var desc: String = get_description(entry)
		if not desc.is_empty():
			card.tooltip_text = "%s\n%s" % [card.tooltip_text, desc]
		_add_card(card, _example_list_box, "Example", i, select_example_by_index)
		_example_cards.append(card)
	_example_section.visible = not _example_entries.is_empty()
	SoundEffects.connect_buttons(self)

	_selected_example_index = -1
	_selected_index = -1 if _entries.is_empty() else 0
	_sync_selection_ui()


## What an example shows, in one to three short words.
static func get_badges(entry: Dictionary) -> PackedStringArray:
	var words: Array = EXAMPLE_BADGES.get(String(entry.get("file_name", "")).get_slice("_", 0), [])
	return PackedStringArray(words.map(func(word: String) -> String: return Loc.t(word)))


## Short localized description of a built-in example, or "" when none is defined.
static func get_description(entry: Dictionary) -> String:
	var desc: String = String(EXAMPLE_DESCRIPTIONS.get(String(entry.get("file_name", "")).get_slice("_", 0), ""))
	return Loc.t(desc) if not desc.is_empty() else ""


# ---------------------------------------------------------------------------
# Deleting
# ---------------------------------------------------------------------------
## Asks first. Nothing happens to an example: it has no such button, and ProjectSerializer refuses it.
func ask_to_delete(index: int) -> void:
	_path_to_delete = _entries[index]["path"]
	_name_to_delete = _entries[index]["name"]
	_delete_label.text = tr("Delete '%s'?") % _name_to_delete
	_delete_dialog.visible = true
	_delete_cancel_button.grab_focus()


func is_asking_to_delete() -> bool:
	return _delete_dialog.visible


func cancel_delete() -> void:
	_path_to_delete = ""
	_name_to_delete = ""
	if _delete_dialog.visible:
		_delete_dialog.visible = false
		_focus_default()


## Deletes the project and its picture. True when it is gone.
func confirm_delete() -> bool:
	var path: String = _path_to_delete
	if path.is_empty():
		return false
	if not ProjectSerializer.delete_project_file(path):
		_delete_label.text = tr("The project could not be deleted.")
		return false
	refresh_list()
	cancel_delete()
	project_deleted.emit(path)
	return true


# ---------------------------------------------------------------------------
# Building
# ---------------------------------------------------------------------------
## The card opens the project, also with Enter, and the arrow keys choose one. Named `Load<kind>Button_<i>`, and the button with its
## name `<kind>ItemButton_<i>`.
func _add_card(card: ProjectCard, parent: Container, kind: String, index: int, select_by_index: Callable) -> void:
	card.name = "Load%sButton_%d" % [kind, index]
	card.get_name_plate().name = "%sItemButton_%d" % [kind, index]
	card.get_name_plate().pressed.connect(func() -> void: select_by_index.call(index))
	card.focus_entered.connect(func() -> void: select_by_index.call(index))
	card.pressed.connect(func() -> void:
		select_by_index.call(index)
		open_selected_project()
	)
	parent.add_child(card)


static func _clear(list: Container) -> void:
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()


func _focus_default() -> void:
	if visible and is_inside_tree():
		(_close_button if _open_selected_button.disabled else _open_selected_button).grab_focus()


func _sync_selection_ui() -> void:
	for i: int in _cards.size():
		_cards[i].get_name_plate().set_pressed_no_signal(i == _selected_index)
	for i: int in _example_cards.size():
		_example_cards[i].get_name_plate().set_pressed_no_signal(i == _selected_example_index)
	_open_selected_button.disabled = get_selected_project_path().is_empty()


func _build_ui() -> void:
	_add_backdrop(self)
	var center := CenterContainer.new()
	center.name = "Center"
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override("panel", ThemeBuilder.make_card_box(PANEL_PAD_X_PX, PANEL_PAD_Y_PX))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.name = "Content"
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)

	var heading := Label.new()
	heading.name = "Heading"
	heading.text = tr("Projects")
	heading.add_theme_font_override("font", ThemeBuilder.build_title_font())
	heading.add_theme_font_size_override("font_size", TITLE_FONT_PX)
	_heading_label = heading
	column.add_child(heading)

	_count_label = _add_section_row(column, "SavedHeading", tr("Your projects"), "CountLabel", "")
	_saved_heading_label = _count_label.get_parent().get_node("SavedHeading") as Label
	_build_saved_projects(column)

	_example_section = VBoxContainer.new()
	_example_section.name = "ExampleSection"
	_example_section.add_theme_constant_override("separation", 6)
	column.add_child(_example_section)
	_example_section.add_child(ThemeBuilder.make_hairline())
	_example_hint_label = _add_section_row(
		_example_section, "ExampleHeading", tr("Example Projects"), "ExampleHint", tr("Read-only. Your first change goes into a copy of your own.")
	)
	_example_heading_label = _example_hint_label.get_parent().get_node("ExampleHeading") as Label
	_example_list_box = VBoxContainer.new()
	_example_list_box.name = "ExampleList"
	_example_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_example_scroll = _make_card_scroll("ExampleScroll", _example_list_box)
	_example_section.add_child(_example_scroll)

	_build_actions(column)
	_build_delete_dialog()


func _build_saved_projects(column: Container) -> void:
	_project_grid = GridContainer.new()
	_project_grid.name = "ProjectList"
	_project_grid.add_theme_constant_override("h_separation", CARD_GAP_PX)
	_project_grid.add_theme_constant_override("v_separation", CARD_GAP_PX)
	_scroll = _make_card_scroll("ProjectScroll", _project_grid)
	column.add_child(_scroll)

	# Internal children: the list itself holds nothing but saved projects
	_new_card = _make_new_card()
	_project_grid.add_child(_new_card, false, Node.INTERNAL_MODE_FRONT)
	_empty_label = Label.new()
	_empty_label.name = "EmptyStateLabel"
	_empty_label.text = tr("No saved projects")
	_empty_label.custom_minimum_size.x = ProjectCard.TILE_WIDTH_PX
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	_project_grid.add_child(_empty_label, false, Node.INTERNAL_MODE_BACK)


## A list that scrolls up and down, with room around its cards. The card with the focus is always in view.
static func _make_card_scroll(scroll_name: String, list: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = scroll_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		room.add_theme_constant_override(side, CARD_ROOM_PX)
	scroll.add_child(room)
	room.add_child(list)
	return scroll


func _make_new_card() -> Button:
	var card := Button.new()
	card.name = "NewProjectCard"
	card.tooltip_text = tr("Name a new project and open its workshop")
	card.custom_minimum_size = Vector2(ProjectCard.TILE_WIDTH_PX, NEW_CARD_HEIGHT_PX)
	card.size_flags_vertical = Control.SIZE_FILL
	ThemeBuilder.apply_color_button(card, ThemeBuilder.SOLDER_MASK_GREEN, 8, 8, SECTION_FONT_PX)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 10)
	card.add_child(column)
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.offset_bottom = -ThemeBuilder.KEYCAP_DEPTH_PX
	var plus := StateBadge.new(IconFactory.PLUS, 52)
	plus.color = Color.WHITE
	plus.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(plus)
	var label := Label.new()
	label.name = "NewProjectLabel"
	label.text = tr("New Workshop")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", ThemeBuilder.build_title_font())
	label.add_theme_font_size_override("font_size", SECTION_FONT_PX)
	label.add_theme_color_override("font_color", Color.WHITE)
	_new_card_label = label
	column.add_child(label)
	UiSpring.attach_tactile_tile(card)
	card.pressed.connect(func() -> void: new_project_requested.emit())
	return card


## A title on the left and a few words on the right. Returns the label with the words.
static func _add_section_row(parent: Container, title_name: String, title: String, words_name: String, words: String) -> Label:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var title_label := Label.new()
	title_label.name = title_name
	title_label.text = title
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.add_theme_font_override("font", ThemeBuilder.build_title_font())
	title_label.add_theme_font_size_override("font_size", SECTION_FONT_PX)
	row.add_child(title_label)
	var words_label := Label.new()
	words_label.name = words_name
	words_label.text = words
	words_label.add_theme_font_size_override("font_size", HINT_FONT_PX)
	words_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	row.add_child(words_label)
	return words_label


func _build_actions(column: Container) -> void:
	var row := HBoxContainer.new()
	row.name = "ActionRow"
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	_refresh_button = _add_action(row, "RefreshButton", tr("Refresh"), refresh_list)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_close_button = _add_action(row, "CloseButton", tr("Cancel"), close)
	_open_selected_button = _add_action(row, "OpenSelectedButton", tr("Open Selected"), func() -> void: open_selected_project())
	_open_selected_button.disabled = true


func _build_delete_dialog() -> void:
	_delete_dialog = Control.new()
	_delete_dialog.name = "DeleteDialog"
	_delete_dialog.mouse_filter = Control.MOUSE_FILTER_STOP
	_delete_dialog.visible = false
	add_child(_delete_dialog)
	_delete_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_add_backdrop(_delete_dialog)
	var center := CenterContainer.new()
	_delete_dialog.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.name = "DeletePanel"
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	_delete_label = Label.new()
	_delete_label.name = "DeleteLabel"
	_delete_label.custom_minimum_size.x = 400.0
	_delete_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_delete_label.add_theme_font_override("font", ThemeBuilder.build_title_font())
	_delete_label.add_theme_font_size_override("font_size", 18)
	column.add_child(_delete_label)
	var hint := Label.new()
	hint.text = tr("Its file and its picture are deleted. This cannot be undone.")
	hint.add_theme_font_size_override("font_size", HINT_FONT_PX)
	hint.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	_delete_hint_label = hint
	column.add_child(hint)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	_delete_cancel_button = _add_action(row, "DeleteCancelButton", tr("Cancel"), cancel_delete)
	var delete: Button = _add_action(row, "DeleteConfirmButton", tr("Delete"), func() -> void: confirm_delete())
	_delete_confirm_button = delete
	ThemeBuilder.apply_color_button(delete, ThemeBuilder.DANGER, 18, 9, 17)


static func _add_action(parent: Container, button_name: String, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button


static func _add_backdrop(parent: Control) -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = BACKDROP_COLOR
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
