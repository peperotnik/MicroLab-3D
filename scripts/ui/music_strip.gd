class_name MusicStrip
extends HBoxContainer
## Quiet music controls in the free space of the workshop's top bar: skip, pause, skip, and the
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
const TITLE_PAD_X_PX: int = 10
const TITLE_GAP_PX: float = 8.0
const TEXT_COLOR := ThemeBuilder.TEXT_MUTED
const ICON_COLOR := ThemeBuilder.TEXT_MUTED

var _music: MusicPlayerNode
var _previous_button: Button
var _play_button: Button
var _next_button: Button
var _play_icon: Texture2D = IconFactory.make_icon(IconFactory.PLAY, ICON_PX)
var _pause_icon: Texture2D = IconFactory.make_icon(IconFactory.PAUSE, ICON_PX)
var _buttons := HBoxContainer.new()
## The room for the name. No container, so that a long name never moves the rest of the top bar.
var _title_space: Control
var _title_label: Label
var _hold_sec: float = 0.0
var _hovered: bool = false


func _init() -> void:
	name = "MusicStrip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)

	var pill := PanelContainer.new()
	pill.name = "MusicPill"
	pill.add_theme_stylebox_override("panel", ThemeBuilder.make_card_box(5, 4, 16))
	add_child(pill)
	_buttons.name = "MusicButtons"
	_buttons.add_theme_constant_override("separation", 0)
	pill.add_child(_buttons)
	_previous_button = _add_button(
		"PreviousTrackButton", IconFactory.PREVIOUS, tr("Previous track"), func() -> void: _music.prev_track()
	)
	_play_button = _add_button("PlayPauseButton", IconFactory.PLAY, tr("Play music"), func() -> void: _music.toggle_pause())
	_next_button = _add_button(
		"NextTrackButton", IconFactory.NEXT, tr("Next track"), func() -> void: _music.next_track()
	)

	_title_space = Control.new()
	_title_space.name = "TrackSpace"
	_title_space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_space.resized.connect(_fit_title)
	add_child(_title_space)
	_title_label = Label.new()
	_title_label.name = "TrackLabel"
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_title_label.add_theme_stylebox_override("normal", ThemeBuilder.make_card_box(TITLE_PAD_X_PX, 3, 9))
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_title_label.add_theme_color_override("font_color", TEXT_COLOR)
	_title_label.modulate.a = 0.0
	_title_space.add_child(_title_label)


func _ready() -> void:
	_music = MusicPlayerNode.find() as MusicPlayerNode
	if _music != null:
		_music.track_changed.connect(func(_title: String, _artist: String) -> void: _announce_track())
		_music.playlist_changed.connect(_refresh_visibility)
		_music.playback_state_changed.connect(func(_is_playing: bool) -> void: _refresh_play_button())
		# Turning the music off while it is paused changes nothing else
		var settings: Node = SoundEffects.get_settings()
		if settings != null:
			settings.connect("settings_changed", _refresh_play_button)
	_refresh_visibility()
	set_process(false)
	if visible and _music.is_playing():
		_announce_track()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _play_button != null:
		retranslate()


func retranslate() -> void:
	if _previous_button != null:
		_previous_button.tooltip_text = tr("Previous track")
	if _next_button != null:
		_next_button.tooltip_text = tr("Next track")
	_refresh_play_button()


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


func get_play_button() -> Button:
	return _play_button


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
	_refresh_play_button()


func _refresh_play_button() -> void:
	var is_playing: bool = _music != null and _music.is_playing()
	_play_button.icon = _pause_icon if is_playing else _play_icon
	_play_button.disabled = _music == null or _music.is_muted()
	if _play_button.disabled:
		_play_button.tooltip_text = tr("Ambient Music is off in Settings")
	else:
		_play_button.tooltip_text = tr("Pause music") if is_playing else tr("Play music")


func _announce_track() -> void:
	_show_title()
	_hold_sec = TITLE_HOLD_SEC
	set_process(true)


func _show_title() -> void:
	_title_label.text = format_track(_music.get_title(), _music.get_artist())
	_fit_title()


## As wide as the name, up to the space beside the pill.
func _fit_title() -> void:
	var text_px: float = _title_label.get_theme_font("font").get_string_size(
		_title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE
	).x
	var free_px: float = maxf(_title_space.size.x - TITLE_GAP_PX * 2.0, 0.0)
	var height_px: float = _title_label.get_combined_minimum_size().y
	_title_label.size = Vector2(minf(ceilf(text_px) + TITLE_PAD_X_PX * 2.0 + 2.0, free_px), height_px)
	_title_label.position = Vector2(TITLE_GAP_PX, roundf((_title_space.size.y - height_px) * 0.5))


func _on_button_hovered(hovered: bool) -> void:
	_hovered = hovered
	if hovered:
		_show_title()
	_hold_sec = maxf(_hold_sec, HOVER_HOLD_SEC)
	set_process(true)


func _add_button(button_name: String, icon_id: String, tip: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = button_name
	button.icon = IconFactory.make_icon(icon_id, ICON_PX)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.custom_minimum_size.y = 34.0
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_flat_button(button, 8, 8, FONT_SIZE)
	button.add_theme_color_override("icon_normal_color", ICON_COLOR)
	button.pressed.connect(action)
	button.mouse_entered.connect(_on_button_hovered.bind(true))
	button.mouse_exited.connect(_on_button_hovered.bind(false))
	_buttons.add_child(button)
	return button
