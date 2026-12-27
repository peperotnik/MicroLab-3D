class_name DockTile
extends Button
## One hardware tile of the TactileDock: a keycap with an icon, a short name, the hotkey in one corner and, on tiles that can be
## switched on, a flat bar at the lower edge while they are. The icon is a DockIcon with a motion of its own.

const TILE_PX := Vector2(78.0, 74.0)
const ICON_PX: int = 24
const FONT_SIZE: int = 12
const KEY_FONT_SIZE: int = 10
## The bar while the tile is on.
const BAR_PX := Vector2(24.0, 3.0)
const BAR_BOTTOM_PX: float = 7.0
## Mark of a tile that opens a menu above it, in its upper left corner.
const CHEVRON_PX: int = 9
const CHEVRON_PLACE_PX := Vector2(9.0, 8.0)
const PAD_X_PX: int = 6
const PAD_Y_PX: int = 9
## Icons on colored tiles that are off are a little calmer than on those that are on.
const IDLE_ICON_ALPHA: float = 0.9

var _key_label := Label.new()
var _bar := Panel.new()
var _icon_view: DockIcon
var _is_cream: bool = false
## Moves down with the cap, unlike the button itself.
var _overlay := Control.new()


## `color` is one of the hardware colors, or PANEL_BG for a cream tile with ink on it.
static func create(
	tile_name: String, icon_id: String, title: String, key: String, color: Color, motion: DockIcon.Motion
) -> DockTile:
	var tile := DockTile.new()
	tile.name = tile_name
	tile.text = title
	tile.focus_mode = Control.FOCUS_NONE
	tile.custom_minimum_size = TILE_PX
	tile.icon = IconFactory.make_icon(icon_id, ICON_PX)
	var is_cream: bool = color == ThemeBuilder.PANEL_BG
	tile._is_cream = is_cream
	if is_cream:
		tile._apply_cream()
	else:
		ThemeBuilder.apply_color_button(tile, color, PAD_X_PX, PAD_Y_PX, FONT_SIZE, 14)
	tile.add_theme_font_override("font", ThemeBuilder.build_title_font())
	tile.add_theme_constant_override("h_separation", 3)
	tile.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tile.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	# The button only keeps the place for its icon
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		tile.add_theme_color_override("icon_%s_color" % state, Color(1.0, 1.0, 1.0, 0.0))
	tile._icon_view = DockIcon.new(tile, motion)
	tile.add_child(tile._icon_view)

	tile._overlay.name = "Overlay"
	tile._overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(tile._overlay)
	tile._overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tile._key_label.name = "KeyLabel"
	tile._key_label.text = key
	tile._key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile._key_label.add_theme_font_override("font", ThemeBuilder.build_monospace_font())
	tile._key_label.add_theme_font_size_override("font_size", KEY_FONT_SIZE)
	tile._key_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED if is_cream else Color(1.0, 1.0, 1.0, 0.85))
	tile._overlay.add_child(tile._key_label)
	tile._key_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tile._key_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tile._key_label.offset_right = -8.0
	tile._key_label.offset_left = -8.0
	tile._key_label.offset_top = 4.0
	tile._add_bar(ThemeBuilder.ACCENT if is_cream else Color.WHITE)
	UiSpring.attach_tactile_tile(tile)
	tile.mouse_entered.connect(tile._on_hovered.bind(true))
	tile.mouse_exited.connect(tile._on_hovered.bind(false))
	tile.button_down.connect(tile._icon_view.play_click)
	return tile


func get_icon_view() -> DockIcon:
	return _icon_view


func get_active_bar() -> Panel:
	return _bar


## Whether the flat bar shows that the tile is on.
func is_marked_on() -> bool:
	return _bar.visible


## A tile that is switched on from elsewhere, such as by its hotkey, moves its icon like after a click.
func set_on(is_on: bool, is_moving: bool = true) -> void:
	if is_on and not button_pressed and is_moving:
		_icon_view.play_click()
	set_pressed_no_signal(is_on)
	_refresh_bar()


## Gives the tile another icon, name, hotkey and motion.
func show_face(icon_id: String, title: String, key: String, motion: DockIcon.Motion) -> void:
	icon = IconFactory.make_icon(icon_id, ICON_PX)
	text = title
	_key_label.text = key
	_icon_view.set_motion(motion)


## Marks a tile that opens a menu above it.
func add_chevron() -> void:
	var chevron := StateBadge.new(IconFactory.CHEVRON_UP, CHEVRON_PX)
	chevron.name = "Chevron"
	chevron.color = Color(1.0, 1.0, 1.0, 0.85)
	_overlay.add_child(chevron)
	chevron.position = CHEVRON_PLACE_PX


func _toggled(_is_on: bool) -> void:
	_refresh_bar()


func _refresh_bar() -> void:
	_bar.visible = button_pressed


func _add_bar(color: Color) -> void:
	_bar.name = "ActiveBar"
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_theme_stylebox_override("panel", ThemeBuilder._make_box(color, color, 0, 0, 0, 1))
	_overlay.add_child(_bar)
	_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bar.offset_left = -BAR_PX.x * 0.5
	_bar.offset_right = BAR_PX.x * 0.5
	_bar.offset_bottom = -BAR_BOTTOM_PX
	_bar.offset_top = _bar.offset_bottom - BAR_PX.y
	_refresh_bar()


func _on_hovered(is_hovered_now: bool) -> void:
	if not is_hovered_now:
		_icon_view.play_leave()
	elif not disabled:
		_icon_view.play_hover()


func _get_icon_color() -> Color:
	if disabled:
		return Color(ThemeBuilder.TEXT_DISABLED, 0.6)
	if _is_cream:
		return ThemeBuilder.ACCENT_TEXT if button_pressed else ThemeBuilder.TEXT_PRIMARY
	return Color(1.0, 1.0, 1.0, 1.0 if button_pressed or is_hovered() else IDLE_ICON_ALPHA)


func _apply_cream() -> void:
	var boxes: Dictionary = ThemeBuilder._button_boxes(PAD_X_PX, PAD_Y_PX, 14)
	for state: String in boxes:
		add_theme_stylebox_override(state, boxes[state])
	add_theme_font_size_override("font_size", FONT_SIZE)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAW:
		var is_down: bool = get_draw_mode() in [DRAW_PRESSED, DRAW_HOVER_PRESSED]
		var travel_px: float = float(ThemeBuilder.KEYCAP_TRAVEL_PX) if is_down else 0.0
		_overlay.position.y = travel_px
		_icon_view.position = Vector2(floorf((size.x - _icon_view.size.x) * 0.5), PAD_Y_PX + travel_px)
		_icon_view.color = _get_icon_color()
		_icon_view.queue_redraw()
		_overlay.modulate.a = 0.35 if disabled else 1.0
		# White would be lost on the cream cap of a disabled tile
		_key_label.modulate = ThemeBuilder.TEXT_MUTED if disabled and not _is_cream else Color.WHITE
