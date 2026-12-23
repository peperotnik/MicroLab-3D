class_name MenuBackdrop
extends Control
## Full-screen backdrop behind the main menu: looping gameplay footage, blurred and darkened so that
## the menu text stays readable, or a drawn graphite board pattern while there is no footage.
## UI measurements are in px (screen space).

## The video slot: drop a file here and it loops, muted, behind the menu.
const VIDEO_PATH: String = "res://assets/video/menu_bg.ogv"

## The holes of a perfboard, lit from the upper right. Drawn once, it does not move.
const BOARD_SHADER: String = """
shader_type canvas_item;

uniform vec4 base_color : source_color;
uniform vec4 light_color : source_color;
uniform vec4 line_color : source_color;
uniform float pitch_px = 36.0;
uniform float hole_radius_px = 3.0;
uniform float cells_per_line = 8.0;

varying vec2 v_px;

void vertex() {
	v_px = VERTEX;
}

float ring(vec2 p, float radius) {
	return 1.0 - smoothstep(0.4, 1.4, abs(length(p) - radius));
}

void fragment() {
	float light = 1.0 - smoothstep(0.0, 1.05, distance(UV, vec2(0.86, 0.12)));
	vec3 color = mix(base_color.rgb, light_color.rgb, light * light);

	vec2 cell = mod(v_px, pitch_px) - pitch_px * 0.5;
	float hole = ring(cell, hole_radius_px) * 0.55;
	vec2 wide = abs(mod(v_px + pitch_px * cells_per_line * 0.5, pitch_px * cells_per_line)
		- pitch_px * cells_per_line * 0.5);
	float line = (1.0 - smoothstep(0.5, 1.5, min(wide.x, wide.y))) * 0.45;
	// The pattern fades out towards the menu text on the left
	color = mix(color, line_color.rgb, max(hole, line) * smoothstep(0.12, 0.85, UV.x) * 0.75);

	// Noise of less than one color step hides the bands of the slow gradient
	color += (fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255.0;
	COLOR = vec4(color, 1.0);
}
"""

## Blur from the mipmaps of the screen texture (9 samples), then a tint that is darker on the left,
## under the text, and at the edges.
const VEIL_SHADER: String = """
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 tint_color : source_color;
uniform float blur_lod = 1.6;
uniform float blur_radius_px = 3.0;
uniform float tint_strength = 0.46;
uniform float text_shade = 0.50;
uniform float vignette = 0.45;

void fragment() {
	vec3 color = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 offset = vec2(float(x), float(y)) * blur_radius_px * SCREEN_PIXEL_SIZE;
			color += textureLod(screen_texture, SCREEN_UV + offset, blur_lod).rgb;
		}
	}
	color /= 9.0;
	float shade = tint_strength + text_shade * (1.0 - smoothstep(0.10, 0.60, UV.x));
	shade += vignette * smoothstep(0.45, 0.95, distance(UV, vec2(0.5)) * 1.25);
	COLOR = vec4(mix(color, tint_color.rgb, clamp(shade, 0.0, 0.94)), 1.0);
}
"""

## Set before the node enters the tree to use another file.
var video_path: String = VIDEO_PATH

var _player: VideoStreamPlayer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Stays below the video, so there is no black flash before the first frame
	_add_shader_rect("Board", BOARD_SHADER, {
		"base_color": ThemeBuilder.BG_DARK,
		"light_color": ThemeBuilder.SURFACE_HOVER,
		"line_color": ThemeBuilder.BORDER,
	})
	var stream: VideoStream = load_video(video_path)
	if stream != null and can_play_video():
		_add_video(stream)


func _exit_tree() -> void:
	if _player != null:
		_player.stop()
		_player.stream = null
		_player.queue_free()
		_player = null


## Footage never starts when headless.
static func can_play_video() -> bool:
	return DisplayServer.get_name() != "headless"


## The video file, or null when there is none.
static func load_video(path: String) -> VideoStream:
	if ResourceLoader.exists(path):
		return load(path) as VideoStream
	if not FileAccess.file_exists(path):
		return null
	# Outside the project's resources
	var stream := VideoStreamTheora.new()
	stream.file = path
	return stream


## Null while the drawn backdrop is shown.
func get_video_player() -> VideoStreamPlayer:
	return _player


func _add_video(stream: VideoStream) -> void:
	_player = VideoStreamPlayer.new()
	_player.name = "Video"
	_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_player.stream = stream
	_player.expand = true
	_player.loop = true
	_player.volume = 0.0
	add_child(_player)
	_add_shader_rect("Veil", VEIL_SHADER, {"tint_color": ThemeBuilder.BG_DARK})
	_player.play()
	resized.connect(_fit_video)
	_fit_video()


## Covers the whole backdrop without stretching the picture; what sticks out is cut off.
func _fit_video() -> void:
	if _player == null:
		return
	var texture: Texture2D = _player.get_video_texture()
	var frame: Vector2 = texture.get_size() if texture != null else Vector2.ZERO
	var fitted: Vector2 = size
	if frame.x > 0.0 and frame.y > 0.0:
		fitted = frame * maxf(size.x / frame.x, size.y / frame.y)
	_player.size = fitted
	_player.position = (size - fitted) * 0.5


func _add_shader_rect(rect_name: String, code: String, parameters: Dictionary) -> void:
	var shader := Shader.new()
	shader.code = code
	var shader_material := ShaderMaterial.new()
	shader_material.shader = shader
	for parameter: String in parameters:
		shader_material.set_shader_parameter(parameter, parameters[parameter])
	var rect := ColorRect.new()
	rect.name = rect_name
	rect.material = shader_material
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
