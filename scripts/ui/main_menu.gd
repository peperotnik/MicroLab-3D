extends Control
## Main menu (entry scene): the live workshop with the project that was open last (MenuShowcase), and in front of it, on the left,
## the name of the app, one keycap for each thing to do, and a few projects to jump into.
## Built in GDScript with ThemeBuilder; UI measurements are in px (screen space).

const WORKSHOP_SCENE_PATH: String = "res://scenes/workshop/workshop.tscn"
const ICON_PATH: String = "res://assets/icon.svg"
const MARGIN_X_PX: int = 56
const MARGIN_Y_PX: int = 40
const COLUMN_WIDTH_PX: float = 440.0
const TITLE_FONT_PX: int = 34
const SUBTITLE_FONT_PX: int = 15
const VERSION_FONT_PX: int = 12
const ENTRY_FONT_PX: int = 20
const ENTRY_ICON_PX: int = 20
const EMBLEM_PX: float = 76.0
## [height of the window, height of a keycap, height of the big one, gap]. A window lower than the second one gets the first values.
const SIZES: Array[Array] = [[0.0, 56.0, 88.0, 10], [1000.0, 66.0, 104.0, 13]]
const QUICK_CARD_COUNT: int = 3
const QUICK_CARD_PX: float = 196.0
const QUICK_PICTURE_PX: float = 98.0
## Examples that fill the quick cards up while there are few own projects.
const FEATURED_EXAMPLES: PackedStringArray = ["10_studio_robo_head_hcsr04", "01_esp32_c3_robot_eyes", "07_uno_radar_oled"]
## The dark side of the window behind the keycaps ends here, and the circuit is shown in the rest. From 0.0 to 1.0.
const SHADE_END: float = 0.46
const SHADE_ALPHA: float = 0.62
const FREE_AREA := Rect2(0.37, 0.04, 0.61, 0.86)

var _showcase: MenuShowcase
var _subtitle_label: Label
var _continue_button: Button
var _continue_title: Label
var _continue_name: Label
var _continue_picture: ProjectPicture
var _new_workshop_button: Button
var _new_project_dialog: NewProjectDialog
## Where new projects go.
var _projects_dir: String = ProjectSerializer.PROJECTS_DIR
var _open_project_button: Button
var _open_project_panel: OpenProjectPanel
var _settings_button: Button
var _settings_panel: SettingsPanel
var _exit_button: Button
var _entries_box: VBoxContainer
var _quick_heading: Label
var _quick_row: HBoxContainer


func _ready() -> void:
	theme = ThemeBuilder.build_tactile_theme()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	_showcase = MenuShowcase.new()
	_showcase.set_free_area(FREE_AREA)
	add_child(_showcase)
	refresh_projects()
	resized.connect(_fit_to_window)
	_fit_to_window()
	SoundEffects.connect_buttons(self)
	UiSpring.pop_in_cascade(_entries_box.get_children() + _quick_row.get_children())


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _entries_box != null:
		retranslate()


func retranslate() -> void:
	if _subtitle_label != null:
		_subtitle_label.text = tr("3D Electronics Workshop")
	if _continue_title != null:
		_continue_title.text = tr("Continue")
	if _new_workshop_button != null:
		_new_workshop_button.text = tr("New Workshop")
	if _open_project_button != null:
		_open_project_button.text = tr("Projects")
		_open_project_button.tooltip_text = tr("Your saved projects and the built-in examples")
	if _settings_button != null:
		_settings_button.text = tr("Settings")
	if _exit_button != null:
		_exit_button.text = tr("Exit")
	if _showcase != null:
		refresh_projects()


func _build_ui() -> void:
	add_child(_build_shade())
	var margin := MarginContainer.new()
	margin.name = "Center"
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", MARGIN_X_PX)
	margin.add_theme_constant_override("margin_top", MARGIN_Y_PX)
	margin.add_theme_constant_override("margin_bottom", MARGIN_Y_PX)
	add_child(margin)

	var column := VBoxContainer.new()
	column.name = "Column"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	margin.add_child(column)
	column.add_child(_make_spacer())
	column.add_child(_build_entries())
	column.add_child(_make_spacer())
	column.add_child(_build_quick_launch())

	add_child(MusicMiniPlayer.new())

	_open_project_panel = OpenProjectPanel.new()
	_open_project_panel.name = "OpenProjectPanel"
	_open_project_panel.project_selected.connect(_on_project_selected)
	_open_project_panel.new_project_requested.connect(_on_new_workshop_pressed)
	_open_project_panel.project_deleted.connect(func(_path: String) -> void: refresh_projects())
	_open_project_panel.closed.connect(_on_open_project_closed)
	add_child(_open_project_panel)

	_new_project_dialog = NewProjectDialog.new()
	_new_project_dialog.name = "NewProjectDialog"
	_new_project_dialog.name_confirmed.connect(func(project_name: String) -> void: create_project(project_name))
	_new_project_dialog.closed.connect(_on_new_project_closed)
	add_child(_new_project_dialog)

	_settings_panel = SettingsPanel.new()
	_settings_panel.name = "SettingsPanel"
	_settings_panel.closed.connect(_on_settings_closed)
	add_child(_settings_panel)


## Only the left side gets darker. The rest of the workshop is seen as it is.
static func _build_shade() -> TextureRect:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(ThemeBuilder.SCREEN_BG, SHADE_ALPHA))
	gradient.set_color(1, Color(ThemeBuilder.SCREEN_BG, 0.0))
	gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.height = 4
	var shade := TextureRect.new()
	shade.name = "Shade"
	shade.texture = texture
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.anchor_right = SHADE_END
	shade.anchor_bottom = 1.0
	return shade


static func _make_spacer() -> Control:
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


func _build_entries() -> VBoxContainer:
	_entries_box = VBoxContainer.new()
	_entries_box.name = "Buttons"
	_entries_box.custom_minimum_size.x = COLUMN_WIDTH_PX
	_entries_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_entries_box.add_child(_build_brand_card())
	_continue_button = _build_continue_button()
	_entries_box.add_child(_continue_button)
	_new_workshop_button = _add_entry("NewWorkshopButton", tr("New Workshop"), IconFactory.PLUS, _on_new_workshop_pressed)
	_open_project_button = _add_entry("OpenProjectButton", tr("Projects"), IconFactory.FOLDER, _on_open_project_pressed)
	_open_project_button.tooltip_text = tr("Your saved projects and the built-in examples")
	_settings_button = _add_entry("SettingsButton", tr("Settings"), IconFactory.SETTINGS, _on_settings_pressed)
	_exit_button = _add_entry("ExitButton", tr("Exit"), IconFactory.EXIT, _on_exit_pressed)
	return _entries_box


func _build_brand_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "BrandCard"
	card.add_theme_stylebox_override("panel", ThemeBuilder.make_card_box(18, 14))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	card.add_child(row)

	var emblem := TextureRect.new()
	emblem.name = "Emblem"
	emblem.texture = _load_emblem()
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	emblem.custom_minimum_size = Vector2(EMBLEM_PX, EMBLEM_PX)
	row.add_child(emblem)

	var text := VBoxContainer.new()
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 2)
	row.add_child(text)
	var title := Label.new()
	title.name = "Title"
	title.text = str(ProjectSettings.get_setting("application/config/name", "MicroLab 3D"))
	title.add_theme_font_override("font", ThemeBuilder.build_title_font())
	title.add_theme_font_size_override("font_size", TITLE_FONT_PX)
	text.add_child(title)
	var below := HBoxContainer.new()
	below.add_theme_constant_override("separation", 10)
	text.add_child(below)
	var subtitle := Label.new()
	subtitle.name = "Subtitle"
	subtitle.text = tr("3D Electronics Workshop")
	subtitle.add_theme_font_size_override("font_size", SUBTITLE_FONT_PX)
	subtitle.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	_subtitle_label = subtitle
	below.add_child(subtitle)
	var pill: PanelContainer = ProjectCard.make_badge("v" + str(ProjectSettings.get_setting("application/config/version", "")))
	pill.name = "VersionPill"
	(pill.get_child(0) as Label).name = "Version"
	below.add_child(pill)
	return card


## The icon of the app with mipmaps, so that it is still sharp at a seventh of its size.
static func _load_emblem() -> Texture2D:
	var icon: Texture2D = load(ICON_PATH)
	var image: Image = icon.get_image()
	if image == null or image.is_compressed() or image.generate_mipmaps() != OK:
		return icon
	return ImageTexture.create_from_image(image)


func _build_continue_button() -> Button:
	var button := Button.new()
	button.name = "ContinueButton"
	ThemeBuilder.apply_color_button(button, ThemeBuilder.SOLDER_MASK_GREEN, 14, 10, ENTRY_FONT_PX)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 12.0
	row.offset_right = -20.0
	row.offset_top = 10.0
	row.offset_bottom = -10.0 - ThemeBuilder.KEYCAP_DEPTH_PX
	_continue_picture = ProjectPicture.new()
	_continue_picture.name = "ContinuePicture"
	row.add_child(_continue_picture)

	var text := VBoxContainer.new()
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)
	var title := Label.new()
	title.name = "ContinueTitle"
	title.text = tr("Continue")
	title.add_theme_font_override("font", ThemeBuilder.build_title_font())
	title.add_theme_font_size_override("font_size", ENTRY_FONT_PX + 6)
	title.add_theme_color_override("font_color", Color.WHITE)
	_continue_title = title
	text.add_child(title)
	_continue_name = Label.new()
	_continue_name.name = "ContinueName"
	_continue_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_continue_name.add_theme_font_size_override("font_size", SUBTITLE_FONT_PX)
	_continue_name.add_theme_color_override("font_color", Color(ThemeBuilder.SURFACE, 0.92))
	text.add_child(_continue_name)
	var arrow := StateBadge.new(IconFactory.PLAY, 22)
	arrow.color = Color.WHITE
	row.add_child(arrow)
	button.pressed.connect(_on_continue_pressed)
	UiSpring.attach_tactile_tile(button)
	return button


func _add_entry(button_name: String, text: String, icon_id: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.icon = IconFactory.make_icon(icon_id, ENTRY_ICON_PX)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", ENTRY_FONT_PX)
	button.add_theme_constant_override("h_separation", 14)
	button.pressed.connect(action)
	UiSpring.attach_tactile_tile(button)
	_entries_box.add_child(button)
	return button


func _build_quick_launch() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "QuickLaunch"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 8)
	_quick_heading = Label.new()
	_quick_heading.name = "QuickLaunchHeading"
	_quick_heading.add_theme_font_override("font", ThemeBuilder.build_title_font())
	_quick_heading.add_theme_font_size_override("font_size", SUBTITLE_FONT_PX)
	_quick_heading.add_theme_color_override("font_color", ThemeBuilder.SCREEN_TEXT)
	box.add_child(_quick_heading)
	_quick_row = HBoxContainer.new()
	_quick_row.name = "QuickLaunchRow"
	_quick_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quick_row.add_theme_constant_override("separation", 12)
	box.add_child(_quick_row)
	return box


func _fit_to_window() -> void:
	var fitting: Array = SIZES[1] if size.y >= SIZES[1][0] else SIZES[0]
	for button: Button in [_new_workshop_button, _open_project_button, _settings_button, _entries_box.get_node("ExitButton")]:
		button.custom_minimum_size.y = fitting[1]
	_continue_button.custom_minimum_size.y = fitting[2]
	var picture_height: float = fitting[2] - 20.0 - ThemeBuilder.KEYCAP_DEPTH_PX
	_continue_picture.custom_minimum_size = Vector2(picture_height * ProjectThumbnail.SIZE_PX.aspect(), picture_height)
	_entries_box.add_theme_constant_override("separation", fitting[3])


# ---------------------------------------------------------------------------
# Projects
# ---------------------------------------------------------------------------
## Brings Continue, the quick cards and the workshop behind them in line with the files that are there now.
func refresh_projects() -> void:
	var last_path: String = get_node("/root/Settings").get_last_opened_project()
	var saved: Array[Dictionary] = ProjectSerializer.list_saved_projects(_projects_dir)
	_continue_button.visible = not last_path.is_empty()
	if _continue_button.visible:
		var project_name: String = ProjectSerializer.extract_project_name_from_path(last_path)
		var entry: Dictionary = { "path": last_path, "name": project_name }
		for other: Dictionary in ProjectSerializer.list_saved_projects(last_path.get_base_dir()):
			if other["path"] == last_path:
				entry = other
		_continue_name.text = entry["name"]
		_continue_picture.show_project(entry)
		_continue_button.tooltip_text = tr("Open %s") % entry["name"]
	_fill_quick_launch(saved.filter(func(entry: Dictionary) -> bool: return entry["path"] != last_path))
	_showcase.show_project(last_path)


## The latest own projects, and then examples until the row is full.
func _fill_quick_launch(saved: Array[Dictionary]) -> void:
	for child: Node in _quick_row.get_children():
		_quick_row.remove_child(child)
		child.queue_free()
	var shown: Array[Dictionary] = saved.slice(0, QUICK_CARD_COUNT)
	var own_count: int = shown.size()
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	for stem: String in FEATURED_EXAMPLES:
		for example: Dictionary in examples:
			if shown.size() < QUICK_CARD_COUNT and example["file_name"] == stem + ProjectSerializer.FILE_EXTENSION:
				shown.append(example)
	if own_count == shown.size():
		_quick_heading.text = tr("Recent projects")
	else:
		_quick_heading.text = tr("Try an example") if own_count == 0 else tr("Recent projects and examples")
	for i: int in shown.size():
		var entry: Dictionary = shown[i]
		var note: String = ProjectCard.format_modified(entry["modified_unix"]) if i < own_count else " · ".join(OpenProjectPanel.get_badges(entry))
		var card: ProjectCard = ProjectCard.make_tile(entry, note, QUICK_CARD_PX, QUICK_PICTURE_PX)
		card.name = "QuickLaunchCard_%d" % i
		card.pressed.connect(func() -> void: open_project_path(entry["path"]))
		_quick_row.add_child(card)
	SoundEffects.connect_buttons(_quick_row)


func get_showcase() -> MenuShowcase:
	return _showcase


func get_open_project_panel() -> OpenProjectPanel:
	return _open_project_panel


func get_new_project_dialog() -> NewProjectDialog:
	return _new_project_dialog


func set_projects_dir(dir_path: String) -> void:
	_projects_dir = dir_path
	_open_project_panel.set_projects_dir(dir_path)
	refresh_projects()


func is_text_input_focused() -> bool:
	return _new_project_dialog.is_text_input_focused()


## Makes the file of a new project, remembers it and opens the workshop with it. The dialog stays open when that fails, and
## says why.
func create_project(project_name: String, change_scene: bool = true) -> bool:
	var result: Dictionary = ProjectSerializer.create_project(project_name, _projects_dir)
	if not result["ok"]:
		_new_project_dialog.show_error(result["error"])
		return false
	get_node("/root/Settings").remember_project(result["path"])
	_new_project_dialog.close()
	return open_project_path(result["path"], change_scene)


## Queues project_path for loading and goes to workshop.tscn, behind a LoadingVignette when there is a screen.
func open_project_path(project_path: String, change_scene: bool = true) -> bool:
	var clean_path: String = project_path.strip_edges()
	if clean_path.is_empty() or not FileAccess.file_exists(clean_path):
		return false
	ProjectSerializer.request_open_project(clean_path)
	if _open_project_panel != null:
		_open_project_panel.close()
	if change_scene and is_inside_tree():
		LoadingVignette.play(get_tree(), get_tree().change_scene_to_file.bind(WORKSHOP_SCENE_PATH))
	return true


## The file may be gone since the menu was opened.
func _on_continue_pressed() -> void:
	if not open_project_path(get_node("/root/Settings").get_last_opened_project()):
		refresh_projects()


func _on_new_workshop_pressed() -> void:
	_new_project_dialog.open(_projects_dir)


func _on_new_project_closed() -> void:
	if is_inside_tree():
		(_open_project_panel.get_new_card() if _open_project_panel.visible else _new_workshop_button).grab_focus()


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
