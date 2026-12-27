class_name MusicMiniPlayer
extends PanelContainer
## Small music player for the main menu: equalizer, track name, and previous / play / next.
## Hidden while there are no tracks. UI measurements are in px (screen space).

const MusicPlayerNode := preload("res://scripts/core/music_player.gd")
const WIDTH_PX: float = 380.0
const MARGIN_PX: float = 28.0
const BUTTON_ICON_PX: int = 14

var _music: MusicPlayerNode
var _equalizer: EqualizerBars
var _title_label: Label
var _artist_label: Label
var _prev_button: Button
var _play_button: Button
var _next_button: Button
var _play_icon: Texture2D
var _pause_icon: Texture2D


func _init() -> void:
	name = "MusicMiniPlayer"
	custom_minimum_size = Vector2(WIDTH_PX, 0.0)
	add_theme_stylebox_override("panel", ThemeBuilder.make_card_box(14, 7))

	var row := HBoxContainer.new()
	row.name = "Row"
	row.add_theme_constant_override("separation", 0)
	add_child(row)

	_equalizer = EqualizerBars.new()
	_equalizer.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_equalizer)

	var text_margin := MarginContainer.new()
	text_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_margin.add_theme_constant_override("margin_left", 12)
	text_margin.add_theme_constant_override("margin_right", 8)
	row.add_child(text_margin)

	var text := VBoxContainer.new()
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.custom_minimum_size = Vector2(0.0, 38.0)
	text.add_theme_constant_override("separation", 0)
	text_margin.add_child(text)
	_title_label = _add_label(text, "TrackTitle", 14, ThemeBuilder.TEXT_PRIMARY)
	_artist_label = _add_label(text, "TrackArtist", 12, ThemeBuilder.TEXT_MUTED.lightened(0.15))

	_play_icon = IconFactory.make_icon(IconFactory.PLAY, BUTTON_ICON_PX)
	_pause_icon = IconFactory.make_icon(IconFactory.PAUSE, BUTTON_ICON_PX)
	_prev_button = _add_button(row, "PreviousTrackButton", tr("Previous track"),
		IconFactory.make_icon(IconFactory.PREVIOUS, BUTTON_ICON_PX), func() -> void: _music.prev_track())
	_play_button = _add_button(row, "PlayPauseButton", "", _play_icon,
		func() -> void: _music.toggle_pause())
	_next_button = _add_button(row, "NextTrackButton", tr("Next track"),
		IconFactory.make_icon(IconFactory.NEXT, BUTTON_ICON_PX), func() -> void: _music.next_track())


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, int(MARGIN_PX))
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	_music = MusicPlayerNode.find() as MusicPlayerNode
	if _music != null:
		_music.track_changed.connect(func(_title: String, _artist: String) -> void: refresh())
		_music.playback_state_changed.connect(func(_is_playing: bool) -> void: refresh())
		_music.playlist_changed.connect(refresh)
		# Turning the music off while it is paused changes only the play button
		var settings: Node = SoundEffects.get_settings()
		if settings != null:
			settings.connect("settings_changed", refresh)
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _play_button != null:
		retranslate()


func retranslate() -> void:
	if _prev_button != null:
		_prev_button.tooltip_text = tr("Previous track")
	if _next_button != null:
		_next_button.tooltip_text = tr("Next track")
	refresh()


func refresh() -> void:
	visible = _music != null and _music.has_tracks()
	if not visible:
		return
	_title_label.text = _music.get_title()
	_artist_label.text = _music.get_artist()
	_artist_label.visible = not _artist_label.text.is_empty()
	var playing: bool = _music.is_playing()
	_equalizer.set_active(playing)
	_play_button.icon = _pause_icon if playing else _play_icon
	_play_button.disabled = _music.is_muted()
	if _play_button.disabled:
		_play_button.tooltip_text = tr("Ambient Music is off in Settings")
	else:
		_play_button.tooltip_text = tr("Pause") if playing else tr("Play")


func get_equalizer() -> EqualizerBars:
	return _equalizer


## Long names are cut with an ellipsis, so the player keeps its width.
static func _add_label(parent: Control, label_name: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = label_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


static func _add_button(
	parent: Control, button_name: String, tip: String, icon_texture: Texture2D, action: Callable
) -> Button:
	var button := Button.new()
	button.name = button_name
	button.icon = icon_texture
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ThemeBuilder.apply_flat_button(button, 8, 8, 12)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
