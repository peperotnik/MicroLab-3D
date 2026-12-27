class_name ProjectCard
extends Button
## One project as a card that lies on the table: its picture, its name and a few words about it. A click opens it, and it lifts a
## little under the mouse. The whole card is the button; the name on it is a second one that only shows whether the card is chosen.
## UI measurements are in px (screen space).

signal delete_requested

const TILE_WIDTH_PX: float = 208.0
const TILE_PICTURE_PX: float = 104.0
const STRIP_PICTURE_PX := Vector2(60.0, 34.0)
const STRIP_NAME_PX: float = 300.0
const PAD_PX: int = 8
const STRIP_PAD_PX: int = 3
const NAME_FONT_PX: int = 14
const NOTE_FONT_PX: int = 12
const DELETE_SIZE_PX := Vector2(26.0, 25.0)

var _picture := ProjectPicture.new()
var _name_plate := Button.new()
var _delete_button: Button = null


## Upright card: the picture, and the name and a note below it.
static func make_tile(entry: Dictionary, note: String, width_px: float = TILE_WIDTH_PX, picture_px: float = TILE_PICTURE_PX) -> ProjectCard:
	var card := ProjectCard.new()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	card._add_content(column, PAD_PX)
	card._picture.custom_minimum_size = Vector2(0.0, picture_px)
	column.add_child(card._picture)
	card._name_plate.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(card._name_plate)
	var note_label: Label = _make_note(note)
	note_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(note_label)
	card._fit(entry, column, Vector2(width_px, 0.0), PAD_PX)
	return card


## Flat card as wide as the list: the picture, the name, `badges` as small plates, and the note at the right end.
static func make_strip(entry: Dictionary, badges: PackedStringArray, note: String, height_px: float) -> ProjectCard:
	var card := ProjectCard.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card._add_content(row, STRIP_PAD_PX)
	var picture_height: float = minf(STRIP_PICTURE_PX.y, height_px - ThemeBuilder.COMPACT_DEPTH_PX - STRIP_PAD_PX * 2.0)
	card._picture.custom_minimum_size = Vector2(STRIP_PICTURE_PX.x, picture_height)
	card._picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(card._picture)
	card._name_plate.custom_minimum_size.x = STRIP_NAME_PX
	card._name_plate.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card._name_plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(card._name_plate)
	for badge: String in badges:
		row.add_child(make_badge(badge))
	var note_label: Label = _make_note(note)
	note_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(note_label)
	var arrow := StateBadge.new(IconFactory.NEXT, 12)
	arrow.color = ThemeBuilder.ACCENT_TEXT
	row.add_child(arrow)
	var end := Control.new()
	end.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(end)
	card._fit(entry, row, Vector2(0.0, height_px), STRIP_PAD_PX)
	return card


## Small plate with a word on it.
static func make_badge(text: String) -> PanelContainer:
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plate.add_theme_stylebox_override("panel", ThemeBuilder._make_box(ThemeBuilder.INSET, ThemeBuilder.BORDER, 1, 8, 1, 6))
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", NOTE_FONT_PX)
	plate.add_child(label)
	return plate


## Names of projects have no spaces, so those of the examples are shown with spaces for underscores and localized.
static func get_display_name(entry: Dictionary) -> String:
	var project_name: String = entry.get("name", "untitled")
	return Loc.t(project_name.replace("_", " ")) if ProjectSerializer.is_example_path(entry.get("path", "")) else project_name


## When a file was changed, in local time: "Today, 14:05", "Yesterday, 09:30" or "2026-12-24".
static func format_modified(modified_unix: int, now_unix: int = int(Time.get_unix_time_from_system())) -> String:
	var bias_sec: int = int(Time.get_time_zone_from_system()["bias"]) * 60
	var local: int = modified_unix + bias_sec
	var clock: String = Time.get_time_string_from_unix_time(local).left(5)
	var seconds_per_day: int = 86400
	match floori(float(now_unix + bias_sec) / seconds_per_day) - floori(float(local) / seconds_per_day):
		0:
			return Loc.t("Today, %s") % clock
		1:
			return Loc.t("Yesterday, %s") % clock
	return Time.get_date_string_from_unix_time(local)


func get_picture() -> ProjectPicture:
	return _picture


## The button with the name. Pressed means that this card is chosen.
func get_name_plate() -> Button:
	return _name_plate


## Puts a small × into the corner of the picture.
func add_delete_button(button_name: String) -> void:
	_delete_button = Button.new()
	_delete_button.name = button_name
	_delete_button.icon = IconFactory.make_icon(IconFactory.CLOSE, 9)
	_delete_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_delete_button.tooltip_text = tr("Delete this project")
	_delete_button.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_danger_button(_delete_button, 4, 2, NOTE_FONT_PX)
	_delete_button.custom_minimum_size = DELETE_SIZE_PX
	_delete_button.pressed.connect(func() -> void: delete_requested.emit())
	add_child(_delete_button)
	_delete_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_delete_button.offset_left = -DELETE_SIZE_PX.x - PAD_PX - 4.0
	_delete_button.offset_right = -PAD_PX - 4.0
	_delete_button.offset_top = PAD_PX + 4.0
	_delete_button.offset_bottom = PAD_PX + 4.0 + DELETE_SIZE_PX.y


func _add_content(content: Container, pad_px: int) -> void:
	var is_strip: bool = content is HBoxContainer
	var boxes: Dictionary = (
		ThemeBuilder._button_boxes(pad_px, pad_px, ThemeBuilder.COMPACT_RADIUS_PX, ThemeBuilder.COMPACT_DEPTH_PX) if is_strip
		else ThemeBuilder._button_boxes(pad_px, pad_px)
	)
	for state: String in boxes:
		add_theme_stylebox_override(state, boxes[state])
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, pad_px)

	ThemeBuilder.apply_flat_button(_name_plate, 5, 1, NAME_FONT_PX)
	_name_plate.toggle_mode = true
	_name_plate.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_name_plate.focus_mode = Control.FOCUS_NONE
	_name_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_plate.add_theme_font_override("font", ThemeBuilder.build_title_font())


## The content of a button does not count for its size.
func _fit(entry: Dictionary, content: Container, least: Vector2, pad_px: int) -> void:
	_picture.show_project(entry)
	_name_plate.text = get_display_name(entry)
	tooltip_text = tr("Open %s") % _name_plate.text
	var depth_px: int = ThemeBuilder.COMPACT_DEPTH_PX if content is HBoxContainer else ThemeBuilder.KEYCAP_DEPTH_PX
	content.offset_bottom = -pad_px - depth_px
	var follow_content: Callable = func() -> void:
		custom_minimum_size = least.max(Vector2(0.0, content.get_combined_minimum_size().y + pad_px * 2 + depth_px))
	follow_content.call()
	# The fonts of the theme come with the tree
	content.minimum_size_changed.connect(follow_content)
	UiSpring.attach_tactile_tile(self)


static func _make_note(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.add_theme_font_size_override("font_size", NOTE_FONT_PX)
	label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	return label
