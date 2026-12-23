class_name MusicStrip
extends HBoxContainer
## Quiet music controls in the free space of the workshop's top bar: two small skip buttons, and the
## name of a new track for a few seconds. Hovering a button shows the name again.
## The name only uses space that is free, so it never makes the top bar wider.
## Hidden while there are no tracks. UI measurements are in px (screen space).

const MusicPlayerNode := preload("res://scripts/core/music_player.gd")
const TITLE_HOLD_SEC: float = 5.0
## How long the name stays after the mouse left the buttons.
const HOVER_HOLD_SEC: float = 0.8
const FADE_SEC: float = 0.6
## A frame can be long right after the workshop was built; it must not swallow the fade.
const MAX_STEP_SEC: float = 0.1
const ICON_PX: int = 12
const FONT_SIZE: int = 12
const TEXT_COLOR := Color("#8b919ad9")
const ICON_COLOR := Color("#8b919aa6")

var _music: MusicPlayerNode
var _previous_button: Button
var _next_button: Button
var _title_label: Label
var _hold_sec: float = 0.0
var _hovered: bool = false


func _init() -> void:
	name = "MusicStrip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(14.0, 0.0)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gap)
	_previous_button = _add_button(
		"PreviousTrackButton", IconFactory.PREVIOUS, "Previous track", func() -> void: _music.prev_track()
	)
	_next_button = _add_button(
		"NextTrackButton", IconFactory.NEXT, "Next track", func() -> void: _music.next_track()
	)

	var title_margin := MarginContainer.new()
	title_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_margin.add_theme_constant_override("margin_left", 8)
	title_margin.add_theme_constant_override("margin_right", 16)
	add_child(title_margin)
	_title_label = Label.new()
	_title_label.name = "TrackLabel"
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.size_flags_vertical = Control.SIZE_FILL
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_title_label.add_theme_color_override("font_color", TEXT_COLOR)
	_title_label.modulate.a = 0.0
	title_margin.add_child(_title_label)


func _ready() -> void:
	_music = MusicPlayerNode.find() as MusicPlayerNode
	if _music != null:
		_music.track_changed.connect(func(_title: String, _artist: String) -> void: _announce_track())
		_music.playlist_changed.connect(_refresh_visibility)
	_refresh_visibility()
	set_process(false)
	if visible and _music.is_playing():
		_announce_track()


func _process(delta: float) -> void:
	advance(minf(delta, MAX_STEP_SEC))


## Fades the name in while it is wanted, then out again.
func advance(delta: float) -> void:
	var wanted: bool = _hovered or _hold_sec > 0.0
	_title_label.modulate.a = move_toward(
		_title_label.modulate.a, 1.0 if wanted else 0.0, delta / FADE_SEC
	)
	# The time counts from the moment the name is fully shown
	if not _hovered and _title_label.modulate.a >= 1.0:
		_hold_sec = maxf(_hold_sec - delta, 0.0)
	if not wanted and _title_label.modulate.a <= 0.0:
		set_process(false)


func get_track_text() -> String:
	return _title_label.text


func get_title_opacity() -> float:
	return _title_label.modulate.a


static func format_track(title: String, artist: String) -> String:
	return "♪ %s" % title if artist.is_empty() else "♪ %s — %s" % [artist, title]


## The space stays in the layout without tracks, because it pushes the tools to the right.
func _refresh_visibility() -> void:
	var has_tracks: bool = _music != null and _music.has_tracks()
	for child: Node in get_children():
		(child as Control).visible = has_tracks


func _announce_track() -> void:
	_title_label.text = format_track(_music.get_title(), _music.get_artist())
	_hold_sec = TITLE_HOLD_SEC
	set_process(true)


func _on_button_hovered(hovered: bool) -> void:
	_hovered = hovered
	if hovered:
		_title_label.text = format_track(_music.get_title(), _music.get_artist())
	_hold_sec = maxf(_hold_sec, HOVER_HOLD_SEC)
	set_process(true)


func _add_button(button_name: String, icon_id: String, tip: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = button_name
	button.icon = IconFactory.make_icon(icon_id, ICON_PX)
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_flat_button(button, 6, 12, FONT_SIZE)
	button.add_theme_color_override("icon_normal_color", ICON_COLOR)
	button.pressed.connect(action)
	button.mouse_entered.connect(_on_button_hovered.bind(true))
	button.mouse_exited.connect(_on_button_hovered.bind(false))
	add_child(button)
	return button
