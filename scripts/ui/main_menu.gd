extends Control
## Main menu (entry scene).
## Built in GDScript with ThemeBuilder; UI measurements are in px (screen space).

const WORKSHOP_SCENE_PATH: String = "res://scenes/workshop/workshop.tscn"
const MENU_WIDTH_PX: float = 360.0
const LEFT_MARGIN_PX: int = 128
## Text margin of the menu entries. The title starts at the same distance.
const TEXT_INSET_PX: int = 18
const TITLE_FONT_PX: int = 52
const SUBTITLE_FONT_PX: int = 17
const VERSION_FONT_PX: int = 13
const ENTRY_FONT_PX: int = 22

var _open_project_button: Button
var _open_project_panel: OpenProjectPanel
var _settings_button: Button
var _settings_panel: SettingsPanel


func _ready() -> void:
	theme = ThemeBuilder.build_dark_theme()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	SoundEffects.connect_buttons(self)


func _build_ui() -> void:
	var background := ColorRect.new()
	background.name = "Background"
	background.color = ThemeBuilder.BG_DARK
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var backdrop := MenuBackdrop.new()
	backdrop.name = "MenuBackdrop"
	add_child(backdrop)

	# One column of plain text on the left, vertically centered
	var center := MarginContainer.new()
	center.name = "Center"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.add_theme_constant_override("margin_left", LEFT_MARGIN_PX)
	add_child(center)

	var card := PanelContainer.new()
	card.name = "MenuCard"
	card.custom_minimum_size = Vector2(MENU_WIDTH_PX, 0.0)
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	center.add_child(card)

	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", 36)
	card.add_child(column)

	var header_margin := MarginContainer.new()
	header_margin.add_theme_constant_override("margin_left", TEXT_INSET_PX)
	header_margin.add_child(_build_header())
	column.add_child(header_margin)
	column.add_child(_build_buttons())

	add_child(MusicMiniPlayer.new())

	_open_project_panel = OpenProjectPanel.new()
	_open_project_panel.name = "OpenProjectPanel"
	_open_project_panel.project_selected.connect(_on_project_selected)
	_open_project_panel.closed.connect(_on_open_project_closed)
	add_child(_open_project_panel)

	_settings_panel = SettingsPanel.new()
	_settings_panel.name = "SettingsPanel"
	_settings_panel.closed.connect(_on_settings_closed)
	add_child(_settings_panel)


func _build_header() -> VBoxContainer:
	var header := VBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 4)

	var title := Label.new()
	title.name = "Title"
	title.text = str(ProjectSettings.get_setting("application/config/name", "MicroLab 3D"))
	title.add_theme_font_size_override("font_size", TITLE_FONT_PX)
	title.add_theme_color_override("font_color", ThemeBuilder.TEXT_PRIMARY)
	header.add_child(title)

	var subtitle := Label.new()
	subtitle.name = "Subtitle"
	subtitle.text = "3D Electronics Workshop"
	subtitle.add_theme_font_size_override("font_size", SUBTITLE_FONT_PX)
	subtitle.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	header.add_child(subtitle)

	var version := Label.new()
	version.name = "Version"
	version.text = "v%s" % str(ProjectSettings.get_setting("application/config/version", "0.3.0"))
	version.add_theme_font_size_override("font_size", VERSION_FONT_PX)
	version.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	header.add_child(version)

	return header


func _build_buttons() -> VBoxContainer:
	var buttons := VBoxContainer.new()
	buttons.name = "Buttons"
	buttons.add_theme_constant_override("separation", 4)

	var new_workshop_btn := Button.new()
	new_workshop_btn.name = "NewWorkshopButton"
	new_workshop_btn.text = "New Workshop"
	new_workshop_btn.pressed.connect(_on_new_workshop_pressed)
	buttons.add_child(new_workshop_btn)

	_open_project_button = Button.new()
	_open_project_button.name = "OpenProjectButton"
	_open_project_button.text = "Open Project"
	_open_project_button.tooltip_text = "Open a saved project or a built-in example"
	_open_project_button.pressed.connect(_on_open_project_pressed)
	buttons.add_child(_open_project_button)

	_settings_button = Button.new()
	_settings_button.name = "SettingsButton"
	_settings_button.text = "Settings"
	_settings_button.pressed.connect(_on_settings_pressed)
	buttons.add_child(_settings_button)

	var exit_btn := Button.new()
	exit_btn.name = "ExitButton"
	exit_btn.text = "Exit"
	exit_btn.pressed.connect(_on_exit_pressed)
	buttons.add_child(exit_btn)

	for button: Button in [new_workshop_btn, _open_project_button, _settings_button, exit_btn]:
		ThemeBuilder.apply_menu_button(button, ENTRY_FONT_PX, TEXT_INSET_PX)
	return buttons


func get_open_project_panel() -> OpenProjectPanel:
	return _open_project_panel


## Queues project_path for loading and transitions directly into workshop.tscn.
func open_project_path(project_path: String, change_scene: bool = true) -> bool:
	var clean_path: String = project_path.strip_edges()
	if clean_path.is_empty() or not FileAccess.file_exists(clean_path):
		return false
	ProjectSerializer.request_open_project(clean_path)
	if _open_project_panel != null:
		_open_project_panel.close()
	if change_scene and is_inside_tree():
		get_tree().change_scene_to_file(WORKSHOP_SCENE_PATH)
	return true


func _on_new_workshop_pressed() -> void:
	ProjectSerializer.clear_pending_project_path()
	get_tree().change_scene_to_file(WORKSHOP_SCENE_PATH)


func _on_open_project_pressed() -> void:
	if _open_project_panel != null:
		_open_project_panel.open()


func _on_project_selected(project_path: String) -> void:
	open_project_path(project_path, true)


func _on_open_project_closed() -> void:
	if _open_project_button != null and is_inside_tree():
		_open_project_button.grab_focus()


func _on_settings_pressed() -> void:
	_settings_panel.open()


func _on_settings_closed() -> void:
	if _settings_button != null and is_inside_tree():
		_settings_button.grab_focus()


func _on_exit_pressed() -> void:
	get_tree().quit()
