class_name NewProjectDialog
extends Control
## Small window of the main menu that asks for the name of a new project. A free name is already filled in, so Enter is enough.
## It only asks: whoever hears `name_confirmed` makes the file, and calls show_error() when that is not possible.
## Built in GDScript; UI measurements are in px (screen space).

signal name_confirmed(project_name: String)
signal closed

const PANEL_WIDTH_PX: float = 420.0
const TITLE_FONT_PX: int = 22
const HINT_FONT_PX: int = 12

var _projects_dir: String = ProjectSerializer.PROJECTS_DIR
var _title_label: Label
var _cancel_button: Button
var _name_input := LineEdit.new()
var _file_label := Label.new()
var _error_label := Label.new()
var _create_button := Button.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	SoundEffects.connect_buttons(self)
	visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _title_label != null:
		retranslate()


func retranslate() -> void:
	if _title_label != null:
		_title_label.text = tr("New Project")
	_name_input.placeholder_text = tr("Project name")
	if _cancel_button != null:
		_cancel_button.text = tr("Cancel")
	_create_button.text = tr("Create")
	if visible:
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("menu_back"):
		close()
		get_viewport().set_input_as_handled()


func open(projects_dir: String = ProjectSerializer.PROJECTS_DIR) -> void:
	_projects_dir = projects_dir
	_name_input.text = ProjectSerializer.make_default_name(projects_dir)
	_refresh()
	visible = true
	_name_input.grab_focus()
	_name_input.select_all()


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func get_name_input() -> LineEdit:
	return _name_input


func get_error_text() -> String:
	return _error_label.text if _error_label.visible else ""


func show_error(message: String) -> void:
	_error_label.text = message
	_error_label.visible = not message.is_empty()


## Enter and the Create button.
func confirm() -> void:
	if visible:
		name_confirmed.emit(_name_input.text)


func is_text_input_focused() -> bool:
	return visible and _name_input.has_focus()


## Says at once what is wrong with a name, and which file it will be otherwise.
func _refresh(_text: String = "") -> void:
	var error: String = ProjectSerializer.check_new_name(_name_input.text, _projects_dir)
	show_error(error)
	_create_button.disabled = not error.is_empty()
	_file_label.visible = error.is_empty()
	_file_label.text = tr("File: %s") % ProjectSerializer.make_project_path(_name_input.text, _projects_dir)


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = OpenProjectPanel.BACKDROP_COLOR
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size.x = PANEL_WIDTH_PX
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)

	var title := Label.new()
	title.name = "Heading"
	title.text = tr("New Project")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", TITLE_FONT_PX)
	_title_label = title
	column.add_child(title)

	_name_input.name = "NewProjectNameInput"
	_name_input.placeholder_text = tr("Project name")
	_name_input.max_length = ProjectSerializer.MAX_NAME_LENGTH
	_name_input.text_changed.connect(_refresh)
	_name_input.text_submitted.connect(func(_text: String) -> void: confirm())
	column.add_child(_name_input)

	_file_label.name = "NewProjectFileLabel"
	_file_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_file_label.add_theme_font_size_override("font_size", HINT_FONT_PX)
	_file_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	column.add_child(_file_label)
	_error_label.name = "NewProjectErrorLabel"
	_error_label.visible = false
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.add_theme_font_size_override("font_size", HINT_FONT_PX)
	_error_label.add_theme_color_override("font_color", ThemeBuilder.DANGER_TEXT)
	column.add_child(_error_label)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 10)
	column.add_child(actions)
	var cancel := Button.new()
	cancel.name = "NewProjectCancelButton"
	cancel.text = tr("Cancel")
	cancel.pressed.connect(close)
	_cancel_button = cancel
	actions.add_child(cancel)
	_create_button.name = "NewProjectCreateButton"
	_create_button.text = tr("Create")
	_create_button.pressed.connect(confirm)
	actions.add_child(_create_button)
