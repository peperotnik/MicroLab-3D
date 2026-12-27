class_name SoundEffects
extends Node
## Short workshop sounds, synthesized in memory (no audio assets).
## Its static helpers apply the user's sound settings to every player in the workshop, so the
## multimeter beep and the buzzer tone follow the same switch and volume. Never plays when headless.

## Emitted for every sound that is asked for, also when it is muted or headless.
signal sound_requested(sound: Sound)

enum Sound {
	## Button presses and mode or tool changes.
	CLICK,
	## A part, wire end or probe that is put in place.
	PLUG,
	## Solder melting on a pad.
	SIZZLE,
	## The mouse moves onto a menu button.
	HOVER,
	## The contacts of a relay flip over.
	RELAY,
	## A part burns out.
	POP,
}

const MIX_RATE: int = 44100
const SILENT_DB: float = -80.0
const BASE_VOLUME_DB: Dictionary = {
	Sound.CLICK: -15.0,
	Sound.PLUG: -11.0,
	Sound.SIZZLE: -21.0,
	Sound.HOVER: -30.0,
	Sound.RELAY: -13.0,
	Sound.POP: -14.0,
}
const CLICK_SEC: float = 0.03
const PLUG_SEC: float = 0.09
const SIZZLE_SEC: float = 0.18
const HOVER_SEC: float = 0.02
const RELAY_SEC: float = 0.045
const POP_SEC: float = 0.32
const PEAK: float = 0.9
## The end of every sound fades to zero over this time, so it cannot pop.
const FADE_OUT_SEC: float = 0.006
## Small random pitch change, so repeated sounds are less tiring.
const PITCH_SPREAD: float = 0.04
const MAX_POLYPHONY: int = 4

var _players: Dictionary = {}
var _last_frame: Dictionary = {}


func _init() -> void:
	name = "SoundEffects"
	for sound: Sound in BASE_VOLUME_DB:
		var player := AudioStreamPlayer.new()
		player.name = String(Sound.find_key(sound)).capitalize()
		player.stream = build_stream(sound)
		player.max_polyphony = MAX_POLYPHONY
		add_child(player)
		_players[sound] = player


func _ready() -> void:
	var settings: Node = get_settings()
	if settings != null:
		settings.connect("settings_changed", _apply_settings)
	_apply_settings()


## Plays a sound at most once per frame, however many events asked for it.
func play(sound: Sound) -> void:
	var frame: int = Engine.get_process_frames()
	if int(_last_frame.get(sound, -1)) == frame:
		return
	_last_frame[sound] = frame
	sound_requested.emit(sound)
	if not can_play() or not is_inside_tree():
		return
	var player: AudioStreamPlayer = _players[sound]
	player.pitch_scale = randf_range(1.0 - PITCH_SPREAD, 1.0 + PITCH_SPREAD)
	player.play()


func get_player(sound: Sound) -> AudioStreamPlayer:
	return _players[sound]


func _apply_settings() -> void:
	for sound: Sound in _players:
		var player: AudioStreamPlayer = _players[sound]
		player.volume_db = to_volume_db(BASE_VOLUME_DB[sound])
		if not can_play() and player.playing:
			player.stop()


## Gives the menu buttons below `root` hover and click sounds, see scripts/core/ui_audio.gd.
static func connect_buttons(root: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var ui_audio: Node = tree.root.get_node_or_null("UiAudio") if tree != null else null
	if ui_audio != null:
		ui_audio.call("connect_buttons", root)


## The Settings autoload, or null when it is not running.
static func get_settings() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Settings") if tree != null else null


## Volume chosen by the user (0.0-1.0), 0.0 while sound is switched off.
static func get_volume() -> float:
	var settings: Node = get_settings()
	if settings == null:
		return 1.0
	return float(settings.get("sfx_volume")) if bool(settings.get("sfx_enabled")) else 0.0


## A player's own level combined with the user's volume.
static func to_volume_db(base_db: float) -> float:
	var volume: float = get_volume()
	return maxf(base_db + linear_to_db(volume), SILENT_DB) if volume > 0.0 else SILENT_DB


## Every start of playback in the workshop has to check this first.
static func can_play() -> bool:
	return DisplayServer.get_name() != "headless" and get_volume() > 0.0


## 16-bit mono buffer of one sound. The noise is seeded, so the result is always the same.
static func build_stream(sound: Sound) -> AudioStreamWAV:
	var samples: PackedFloat32Array
	match sound:
		Sound.CLICK:
			samples = _build_click()
		Sound.PLUG:
			samples = _build_plug()
		Sound.HOVER:
			samples = _build_hover()
		Sound.RELAY:
			samples = _build_relay()
		Sound.POP:
			samples = _build_pop()
		_:
			samples = _build_sizzle()

	var loudest: float = 0.0
	for sample: float in samples:
		loudest = maxf(loudest, absf(sample))
	var count: int = samples.size()
	var fade_count: float = FADE_OUT_SEC * MIX_RATE
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i: int in range(count):
		var fade: float = minf(float(count - 1 - i) / fade_count, 1.0)
		bytes.encode_s16(i * 2, int(samples[i] / loudest * PEAK * fade * 32767.0))

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.data = bytes
	return stream


## Two bright, quickly damped tones with a tick of noise on top.
static func _build_click() -> PackedFloat32Array:
	var rng: RandomNumberGenerator = _make_rng()
	var samples := PackedFloat32Array()
	for i: int in range(int(CLICK_SEC * MIX_RATE)):
		var t: float = float(i) / MIX_RATE
		samples.append(
			sin(TAU * 2600.0 * t) * exp(-t * 320.0)
			+ sin(TAU * 1150.0 * t) * exp(-t * 210.0) * 0.6
			+ rng.randf_range(-1.0, 1.0) * exp(-t * 1400.0) * 0.5
		)
	return samples


## One soft, quickly damped tone.
static func _build_hover() -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	for i: int in range(int(HOVER_SEC * MIX_RATE)):
		var t: float = float(i) / MIX_RATE
		samples.append(sin(TAU * 1500.0 * t) * minf(t / 0.001, 1.0) * exp(-t * 260.0))
	return samples


## Low thud that drops in pitch, with a soft contact tick.
static func _build_plug() -> PackedFloat32Array:
	var rng: RandomNumberGenerator = _make_rng()
	var samples := PackedFloat32Array()
	var phase: float = 0.0
	var noise: float = 0.0
	for i: int in range(int(PLUG_SEC * MIX_RATE)):
		var t: float = float(i) / MIX_RATE
		phase += TAU * (150.0 + 130.0 * exp(-t * 60.0)) / MIX_RATE
		noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.3)
		samples.append(
			sin(phase) * exp(-t * 48.0) * minf(t / 0.002, 1.0)
			+ noise * exp(-t * 420.0) * 0.7
		)
	return samples


## Noise between about 1.8 and 6.5 kHz with a quick attack, a slow decay and an uneven crackle.
static func _build_sizzle() -> PackedFloat32Array:
	var rng: RandomNumberGenerator = _make_rng()
	var samples := PackedFloat32Array()
	var low_blend: float = 1.0 - exp(-TAU * 1800.0 / MIX_RATE)
	var high_blend: float = 1.0 - exp(-TAU * 6500.0 / MIX_RATE)
	var low: float = 0.0
	var band: float = 0.0
	var crackle: float = 1.0
	for i: int in range(int(SIZZLE_SEC * MIX_RATE)):
		var t: float = float(i) / MIX_RATE
		var white: float = rng.randf_range(-1.0, 1.0)
		low = lerpf(low, white, low_blend)
		band = lerpf(band, white - low, high_blend)
		# A new loudness every 4 ms
		if i % 176 == 0:
			crackle = rng.randf_range(0.45, 1.0)
		samples.append(band * crackle * minf(t / 0.012, 1.0) * exp(-t * 14.0))
	return samples


## The armature hits the core and bounces once: two dry knocks in a small plastic box.
static func _build_relay() -> PackedFloat32Array:
	const BOUNCE_SEC: float = 0.009
	var rng: RandomNumberGenerator = _make_rng()
	var samples := PackedFloat32Array()
	for i: int in range(int(RELAY_SEC * MIX_RATE)):
		var t: float = float(i) / MIX_RATE
		var sample: float = 0.0
		for knock: Vector2 in [Vector2(0.0, 1.0), Vector2(BOUNCE_SEC, 0.45)]:
			var since: float = t - knock.x
			if since >= 0.0:
				sample += knock.y * (
					sin(TAU * 1850.0 * since) * exp(-since * 260.0) + sin(TAU * 620.0 * since) * exp(-since * 150.0) * 0.8
					+ rng.randf_range(-1.0, 1.0) * exp(-since * 900.0) * 0.7
				)
		samples.append(sample)
	return samples


## A dull pop, then a short dying sizzle.
static func _build_pop() -> PackedFloat32Array:
	var rng: RandomNumberGenerator = _make_rng()
	var samples := PackedFloat32Array()
	var phase: float = 0.0
	var noise: float = 0.0
	var crackle: float = 1.0
	for i: int in range(int(POP_SEC * MIX_RATE)):
		var t: float = float(i) / MIX_RATE
		phase += TAU * (90.0 + 260.0 * exp(-t * 55.0)) / MIX_RATE
		var white: float = rng.randf_range(-1.0, 1.0)
		noise = lerpf(noise, white, 0.35)
		if i % 260 == 0:
			crackle = rng.randf_range(0.2, 1.0)
		samples.append(
			(sin(phase) + noise * 0.8) * exp(-t * 42.0) * minf(t / 0.001, 1.0) + (white - noise) * crackle * 0.16 * exp(-t * 11.0)
		)
	return samples


static func _make_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 85
	return rng
