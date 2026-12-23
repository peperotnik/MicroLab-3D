extends Node
## Ambient music playlist (registered as Autoload "MusicPlayer" in project.godot).
## It outlives the scenes, so a track goes on while the menu and the workshop change places.
## Plays every .ogg in assets/audio/; without any there is silence, and the player widgets stay hidden.
## Follows ambient_enabled and ambient_volume of the Settings. Never plays when headless.

signal track_changed(title: String, artist: String)
signal playback_state_changed(is_playing: bool)
## The list was read again, or a track that cannot be played was dropped.
signal playlist_changed

const NODE_NAME: String = "MusicPlayer"
const AUDIO_DIR: String = "res://assets/audio"
## Optional names and order: [{"file": "...", "title": "...", "artist": "..."}]
const TRACKS_FILE: String = "tracks.json"
const TRACK_EXTENSION: String = "ogg"
const ARTIST_SEPARATOR: String = " - "

var _player: AudioStreamPlayer
## { "path", "title", "artist" } of every track, in playing order.
var _tracks: Array[Dictionary] = []
var _index: int = 0
var _paused: bool = false
## True once the current stream was started; it may be paused since.
var _started: bool = false
var _was_playing: bool = false


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.name = "Player"
	_player.finished.connect(next_track)
	add_child(_player)

	var settings: Node = SoundEffects.get_settings()
	if settings != null:
		settings.connect("settings_changed", _refresh_playback)
	load_playlist()


## The autoload, or null when it is not running.
static func find() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(NODE_NAME) if tree != null else null


## Reads the tracks of a folder and starts with the first one.
func load_playlist(dir_path: String = AUDIO_DIR) -> void:
	_tracks = scan_tracks(dir_path)
	_paused = false
	_select_track(0, 1)
	playlist_changed.emit()


func next_track() -> void:
	_skip(1)


func prev_track() -> void:
	_skip(-1)


func toggle_pause() -> void:
	if has_tracks():
		_paused = not _paused
		_refresh_playback()


func has_tracks() -> bool:
	return not _tracks.is_empty()


func get_tracks() -> Array[Dictionary]:
	return _tracks


func get_track_index() -> int:
	return _index


func get_title() -> String:
	return String(_tracks[_index]["title"]) if has_tracks() else ""


## "" when it is not known.
func get_artist() -> String:
	return String(_tracks[_index]["artist"]) if has_tracks() else ""


## False while paused or muted. Also true when headless, where no sound is started.
func is_playing() -> bool:
	return has_tracks() and not _paused and not is_muted()


## Switched off or at volume 0 in the Settings.
func is_muted() -> bool:
	return get_volume() <= 0.0


## Volume chosen by the user (0.0-1.0), 0.0 while the music is switched off.
static func get_volume() -> float:
	var settings: Node = SoundEffects.get_settings()
	if settings == null or not bool(settings.get("ambient_enabled")):
		return 0.0
	return float(settings.get("ambient_volume"))


func get_player() -> AudioStreamPlayer:
	return _player


## Like in most players, skipping also ends a pause.
func _skip(step: int) -> void:
	if not has_tracks():
		return
	_paused = false
	_select_track(_index + step, step)


## Makes a track the current one. Files that cannot be played are dropped, and the search goes on in
## the direction of `step`.
func _select_track(index: int, step: int) -> void:
	_started = false
	_player.stop()
	_player.stream = null
	var count_before: int = _tracks.size()
	while has_tracks():
		_index = posmod(index, _tracks.size())
		if DisplayServer.get_name() == "headless":
			break
		_player.stream = load_stream(_tracks[_index]["path"])
		if _player.stream != null:
			break
		push_warning("MusicPlayer: cannot play %s" % _tracks[_index]["path"])
		_tracks.remove_at(_index)
		index = _index - 1 if step < 0 else _index
	if not has_tracks():
		_index = 0
	if _tracks.size() != count_before:
		playlist_changed.emit()
	_refresh_playback()
	if has_tracks():
		track_changed.emit(get_title(), get_artist())


## Starts, pauses or re-levels the music to match the settings. Muting only pauses it, so it goes on
## at the same place.
func _refresh_playback() -> void:
	var volume: float = get_volume()
	_player.volume_db = linear_to_db(volume) if volume > 0.0 else SoundEffects.SILENT_DB
	var active: bool = is_playing()
	if DisplayServer.get_name() != "headless" and _player.stream != null:
		_player.stream_paused = not active
		if active and not _started:
			_started = true
			_player.play()
	if active != _was_playing:
		_was_playing = active
		playback_state_changed.emit(active)


# ---------------------------------------------------------------- Files and names

## Every track of a folder: first those in tracks.json, in its order, then the others by file name.
static func scan_tracks(dir_path: String) -> Array[Dictionary]:
	var tracks: Array[Dictionary] = []
	var files: PackedStringArray = list_track_files(dir_path)
	for entry: Dictionary in _read_metadata(dir_path.path_join(TRACKS_FILE)):
		for file_name: String in files:
			if file_name.nocasecmp_to(entry["file"]) == 0:
				var known: Dictionary = parse_file_name(file_name)
				tracks.append({
					"path": dir_path.path_join(file_name),
					"title": known["title"] if String(entry["title"]).is_empty() else entry["title"],
					"artist": known["artist"] if String(entry["artist"]).is_empty() else entry["artist"],
				})
				files.remove_at(files.find(file_name))
				break
	for file_name: String in files:
		var track: Dictionary = parse_file_name(file_name)
		track["path"] = dir_path.path_join(file_name)
		tracks.append(track)
	return tracks


## The .ogg files of a folder, sorted. In an exported app only their .import or .remap file may be
## there, which ResourceLoader.list_directory() already shows under the original name.
static func list_track_files(dir_path: String) -> PackedStringArray:
	if not DirAccess.dir_exists_absolute(dir_path):
		return PackedStringArray()
	return pick_track_files(
		ResourceLoader.list_directory(dir_path) + DirAccess.get_files_at(dir_path)
	)


static func pick_track_files(file_names: PackedStringArray) -> PackedStringArray:
	var picked: PackedStringArray = []
	for raw_name: String in file_names:
		var file_name: String = raw_name.trim_suffix(".import").trim_suffix(".remap")
		if file_name.get_extension().to_lower() == TRACK_EXTENSION and not picked.has(file_name):
			picked.append(file_name)
	picked.sort()
	return picked


## "Artist - Title.ogg" gives both names, any other file name only a title. Underscores count as
## spaces, and a track number in front ("01 - ", "01. ") is left out.
static func parse_file_name(file_name: String) -> Dictionary:
	var words: PackedStringArray = file_name.get_file().get_basename().replace("_", " ").split(" ", false)
	var text: String = " ".join(words)
	var number := RegEx.create_from_string("^\\d{1,2}(\\.| -) (?=.)")
	text = number.sub(text, "")
	var parts: PackedStringArray = text.split(ARTIST_SEPARATOR, true, 1)
	if parts.size() == 2 and not parts[0].strip_edges().is_empty() and not parts[1].strip_edges().is_empty():
		return {"title": parts[1].strip_edges(), "artist": parts[0].strip_edges()}
	# "night-drive" was written for a file system, "Lo-Fi Night" was not
	if text == text.to_lower():
		text = text.capitalize()
	return {"title": text, "artist": ""}


## Entries of a tracks.json text as { "file", "title", "artist" }. Entries without a file are left out.
static func parse_metadata(json_text: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var json := JSON.new()
	if json.parse(json_text) != OK or not json.data is Array:
		return entries
	for raw: Variant in json.data as Array:
		if not raw is Dictionary:
			continue
		var entry: Dictionary = {}
		for key: String in ["file", "title", "artist"]:
			var value: Variant = (raw as Dictionary).get(key)
			entry[key] = (value as String).strip_edges() if value is String else ""
		if not String(entry["file"]).is_empty():
			entries.append(entry)
	return entries


static func _read_metadata(path: String) -> Array[Dictionary]:
	if not FileAccess.file_exists(path):
		return []
	var entries: Array[Dictionary] = parse_metadata(FileAccess.get_file_as_string(path))
	if entries.is_empty():
		push_warning("MusicPlayer: no usable entries in %s, file names are used" % path)
	return entries


## Null when the file is missing or no Ogg Vorbis. It never loops, so that the next track can follow.
static func load_stream(path: String) -> AudioStream:
	var stream: AudioStreamOggVorbis = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStreamOggVorbis
	elif FileAccess.file_exists(path):
		# Added since the editor last imported the project
		stream = AudioStreamOggVorbis.load_from_file(path)
	if stream != null:
		stream.loop = false
	return stream
