class_name PiezoTonePlayer
extends AudioStreamPlayer
## Continuous buzzer tone generated in memory. A looped buffer needs no per-frame refilling, so the
## tone cannot crackle when the frame rate drops. Follows the sound settings. Never plays when headless.

const MIX_RATE: int = 44100
const VOLUME_DB: float = -18.0
const ATTACK_SEC: float = 0.02
const LOOP_SEC: float = 0.1
## Extra samples after the loop point, read only by the mixer's interpolation.
const GUARD_SAMPLES: int = 8
const MIN_FREQUENCY_HZ: float = 20.0
const MAX_FREQUENCY_HZ: float = 15000.0
const AMPLITUDE: float = 32000.0

var _sounding: bool = false


static func create(tone_hz: float) -> PiezoTonePlayer:
	var player := PiezoTonePlayer.new()
	player.name = "BuzzerTone"
	player.volume_db = VOLUME_DB
	player.stream = _build_tone(tone_hz)
	return player


func _ready() -> void:
	var settings: Node = SoundEffects.get_settings()
	if settings != null:
		settings.connect("settings_changed", _update_playback)
	_update_playback()


## Starts or silences the tone. AudioServer ramps the volume down on stop(), which avoids a pop.
func set_sounding(sounding: bool) -> void:
	if _sounding == sounding:
		return
	_sounding = sounding
	_update_playback()


## Muting only stops the audio. The buzzer stays active and is heard again after unmuting.
func _update_playback() -> void:
	if not is_inside_tree():
		return
	volume_db = SoundEffects.to_volume_db(VOLUME_DB)
	if not _sounding or not SoundEffects.can_play():
		stop()
	elif not playing:
		play()


## Sine tone (16-bit mono) with a soft attack followed by a loop of whole cycles.
static func _build_tone(tone_hz: float) -> AudioStreamWAV:
	var attack: int = int(ATTACK_SEC * MIX_RATE)
	var loop_length: int = int(LOOP_SEC * MIX_RATE)
	# A whole number of cycles per loop keeps the seam continuous
	var cycles: float = roundf(clampf(tone_hz, MIN_FREQUENCY_HZ, MAX_FREQUENCY_HZ) * LOOP_SEC)
	var count: int = attack + loop_length + GUARD_SAMPLES
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i: int in range(count):
		var gain: float = minf(float(i) / attack, 1.0)
		var sample: float = sin(TAU * cycles * float(i) / loop_length) * gain
		bytes.encode_s16(i * 2, int(sample * AMPLITUDE))

	var tone := AudioStreamWAV.new()
	tone.format = AudioStreamWAV.FORMAT_16_BITS
	tone.mix_rate = MIX_RATE
	tone.data = bytes
	tone.loop_mode = AudioStreamWAV.LOOP_FORWARD
	tone.loop_begin = attack
	tone.loop_end = attack + loop_length
	return tone
