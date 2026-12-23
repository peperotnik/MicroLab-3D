class_name OpenProjectPanel
extends Control
## Modal dialog on MainMenu listing saved `.microlab.json` projects from `user://projects/` and, below
## them, the built-in examples from `res://data/examples/`. Indexes, counts and entries without "example"
## in their name are about saved projects only.
## Built in GDScript; UI measurements are in px (screen space).

signal project_selected(project_path: String)
signal closed

const BACKDROP_COLOR := Color(0.0, 0.0, 0.0, 0.68)
const PANEL_MIN_WIDTH_PX: float = 560.0
const LIST_MIN_HEIGHT_PX: float = 240.0
const TITLE_FONT_PX: int = 26
const SECTION_FONT_PX: int = 13

var _projects_dir: String = ProjectSerializer.PROJECTS_DIR
var _entries: Array[Dictionary] = []
var _selected_index: int = -1
var _example_entries: Array[Dictionary] = []
## At most one of the two selected indexes is not -1.
var _selected_example_index: int = -1

var _count_label: Label
var _empty_label: Label
var _scroll: ScrollContainer
var _list_box: VBoxContainer
var _item_buttons: Array[Button] = []
var _example_section: VBoxContainer
var _example_list_box: VBoxContainer
var _example_buttons: Array[Button] = []
var _refresh_button: Button
var _close_button: Button
var _open_selected_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	SoundEffects.connect_buttons(self)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("menu_back"):
		close()
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func set_projects_dir(dir_path: String) -> void:
	_projects_dir = dir_path.strip_edges()
	if _projects_dir.is_empty():
		_projects_dir = ProjectSerializer.PROJECTS_DIR
	if visible:
		refresh_list()


func get_projects_dir() -> String:
	return _projects_dir


func open() -> void:
	refresh_list()
	visible = true
	if is_inside_tree():
		if _open_selected_button != null and not _open_selected_button.disabled:
			_open_selected_button.grab_focus()
		elif _close_button != null:
			_close_button.grab_focus()


func close() -> void:
	if not visible:
		return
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

	if _count_label != null:
		_count_label.text = (
			"1 saved project"
			if _entries.size() == 1
			else "%d saved projects" % _entries.size()
		)

	var has_projects: bool = not _entries.is_empty()
	if _empty_label != null:
		_empty_label.text = "No saved projects"
		_empty_label.visible = not has_projects
	if _scroll != null:
		_scroll.visible = has_projects

	var group := ButtonGroup.new()
	_item_buttons = _fill_list(_list_box, _entries, "Project", group, select_project_by_index)
	_example_buttons = _fill_list(
		_example_list_box, _example_entries, "Example", group, select_example_by_index
	)
	if _example_section != null:
		_example_section.visible = not _example_entries.is_empty()

	_selected_example_index = -1
	if has_projects:
		_selected_index = 0
	else:
		_selected_index = -1
	_sync_selection_ui()


## Replaces the rows of one list. Its buttons are named `<kind>ItemButton_<i>` and `Load<kind>Button_<i>`.
## Returns the item buttons in the order of `entries`.
func _fill_list(
	list_box: VBoxContainer, entries: Array[Dictionary], kind: String, group: ButtonGroup,
	select_by_index: Callable
) -> Array[Button]:
	var item_buttons: Array[Button] = []
	if list_box == null:
		return item_buttons
	for child: Node in list_box.get_children():
		list_box.remove_child(child)
		child.queue_free()

	for i: int in entries.size():
		var entry: Dictionary = entries[i]
		var row := HBoxContainer.new()
		row.name = "%sRow_%d" % [kind, i]
		row.add_theme_constant_override("separation", 8)

		var item_btn := Button.new()
		item_btn.name = "%sItemButton_%d" % [kind, i]
		item_btn.toggle_mode = true
		item_btn.button_group = group
		item_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		item_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_btn.text = "%s   —   %s" % [_get_display_name(entry), _get_meta_text(entry)]
		item_btn.tooltip_text = String(entry.get("path", ""))
		item_btn.pressed.connect(func() -> void: select_by_index.call(i))
		row.add_child(item_btn)
		item_buttons.append(item_btn)

		var load_btn := Button.new()
		load_btn.name = "Load%sButton_%d" % [kind, i]
		load_btn.text = "Load"
		load_btn.tooltip_text = "Load %s into Workshop" % _get_display_name(entry)
		load_btn.pressed.connect(func() -> void:
			select_by_index.call(i)
			open_selected_project()
		)
		row.add_child(load_btn)
		list_box.add_child(row)
	SoundEffects.connect_buttons(list_box)
	return item_buttons


static func _is_example(entry: Dictionary) -> bool:
	return String(entry.get("path", "")).begins_with(ProjectSerializer.EXAMPLES_DIR)


## Project names have no spaces, so the names of examples are shown with spaces for underscores.
static func _get_display_name(entry: Dictionary) -> String:
	var project_name: String = String(entry.get("name", "untitled"))
	return project_name.replace("_", " ") if _is_example(entry) else project_name


static func _get_meta_text(entry: Dictionary) -> String:
	var parts: PackedStringArray = [
		"%d components" % int(entry.get("component_count", 0)),
		"%d wires" % int(entry.get("wire_count", 0)),
	]
	var saved_at: String = String(entry.get("saved_at", ""))
	if not saved_at.is_empty() and not _is_example(entry):
		parts.append(saved_at.replace("T", " "))
	return " · ".join(parts)


func _sync_selection_ui() -> void:
	for i: int in _item_buttons.size():
		_item_buttons[i].set_pressed_no_signal(i == _selected_index)
	for i: int in _example_buttons.size():
		_example_buttons[i].set_pressed_no_signal(i == _selected_example_index)
	if _open_selected_button != null:
		_open_selected_button.disabled = get_selected_project_path().is_empty()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = BACKDROP_COLOR
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.name = "Center"
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(PANEL_MIN_WIDTH_PX, 0.0)
	center.add_child(panel)

	var root_col := VBoxContainer.new()
	root_col.name = "Content"
	root_col.add_theme_constant_override("separation", 14)
	panel.add_child(root_col)

	var heading := Label.new()
	heading.name = "Heading"
	heading.text = "Open Project"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", TITLE_FONT_PX)
	root_col.add_child(heading)

	_count_label = Label.new()
	_count_label.name = "CountLabel"
	_count_label.text = "0 saved projects"
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_label.add_theme_font_size_override("font_size", SECTION_FONT_PX)
	_count_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	root_col.add_child(_count_label)

	root_col.add_child(HSeparator.new())

	_empty_label = Label.new()
	_empty_label.name = "EmptyStateLabel"
	_empty_label.text = "No saved projects"
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_label.custom_minimum_size = Vector2(0.0, 120.0)
	_empty_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	root_col.add_child(_empty_label)

	_scroll = ScrollContainer.new()
	_scroll.name = "ProjectScroll"
	_scroll.custom_minimum_size = Vector2(0.0, LIST_MIN_HEIGHT_PX)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.visible = false
	root_col.add_child(_scroll)

	_list_box = VBoxContainer.new()
	_list_box.name = "ProjectList"
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 8)
	_scroll.add_child(_list_box)

	_example_section = VBoxContainer.new()
	_example_section.name = "ExampleSection"
	_example_section.add_theme_constant_override("separation", 8)
	root_col.add_child(_example_section)
	_example_section.add_child(HSeparator.new())

	var example_heading := Label.new()
	example_heading.name = "ExampleHeading"
	example_heading.text = "Example Projects"
	example_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	example_heading.add_theme_font_size_override("font_size", SECTION_FONT_PX)
	example_heading.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	_example_section.add_child(example_heading)

	_example_list_box = VBoxContainer.new()
	_example_list_box.name = "ExampleList"
	_example_list_box.add_theme_constant_override("separation", 8)
	_example_section.add_child(_example_list_box)

	root_col.add_child(HSeparator.new())

	var action_row := HBoxContainer.new()
	action_row.name = "ActionRow"
	action_row.add_theme_constant_override("separation", 10)
	root_col.add_child(action_row)

	_refresh_button = Button.new()
	_refresh_button.name = "RefreshButton"
	_refresh_button.text = "Refresh"
	_refresh_button.pressed.connect(refresh_list)
	action_row.add_child(_refresh_button)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_row.add_child(spacer)

	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "Cancel"
	_close_button.pressed.connect(close)
	action_row.add_child(_close_button)

	_open_selected_button = Button.new()
	_open_selected_button.name = "OpenSelectedButton"
	_open_selected_button.text = "Open Selected"
	_open_selected_button.disabled = true
	_open_selected_button.pressed.connect(func() -> void: open_selected_project())
	action_row.add_child(_open_selected_button)
