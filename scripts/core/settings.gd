extends Node
## Persistent user settings (registered as Autoload "Settings" in project.godot).
## Stores display, graphics, controls, camera, and sound preferences in user://settings.cfg.

signal settings_changed

const DEFAULT_FULLSCREEN: bool = false
const DEFAULT_VSYNC: bool = true
const DEFAULT_MSAA_3D: int = 1
const DEFAULT_MOUSE_SENSITIVITY: float = 0.2
const DEFAULT_CAMERA_FOV: float = 60.0
const DEFAULT_CAMERA_SPEED_MM_S: float = 1200.0
const DEFAULT_SFX_ENABLED: bool = true
const DEFAULT_SFX_VOLUME: float = 0.7
const DEFAULT_AMBIENT_ENABLED: bool = true
const DEFAULT_AMBIENT_VOLUME: float = 0.35
## A LightingBuilder.Mode: daylight.
const DEFAULT_WORKSHOP_LIGHTING: int = 0
const DEFAULT_LANGUAGE: String = "en"
const SUPPORTED_LANGUAGES: PackedStringArray = ["en", "uk"]

const MIN_MSAA_3D: int = 0
const MAX_MSAA_3D: int = 2
const MIN_MOUSE_SENSITIVITY: float = 0.05
const MAX_MOUSE_SENSITIVITY: float = 1.0
const MIN_CAMERA_FOV: float = 45.0
const MAX_CAMERA_FOV: float = 90.0
const MIN_CAMERA_SPEED_MM_S: float = 300.0
const MAX_CAMERA_SPEED_MM_S: float = 3000.0
const MIN_SFX_VOLUME: float = 0.0
const MAX_SFX_VOLUME: float = 1.0
const MIN_AMBIENT_VOLUME: float = 0.0
const MAX_AMBIENT_VOLUME: float = 1.0
const MAX_WORKSHOP_LIGHTING: int = 1

## Overridable path so headless unit tests can use a temporary config file.
var config_path: String = "user://settings.cfg"

var fullscreen: bool = DEFAULT_FULLSCREEN
var vsync: bool = DEFAULT_VSYNC
var msaa_3d: int = DEFAULT_MSAA_3D:
	set(value):
		msaa_3d = clampi(value, MIN_MSAA_3D, MAX_MSAA_3D)
var mouse_sensitivity: float = DEFAULT_MOUSE_SENSITIVITY:
	set(value):
		mouse_sensitivity = clampf(value, MIN_MOUSE_SENSITIVITY, MAX_MOUSE_SENSITIVITY)
var camera_fov: float = DEFAULT_CAMERA_FOV:
	set(value):
		camera_fov = clampf(value, MIN_CAMERA_FOV, MAX_CAMERA_FOV)
## First-person camera movement speed in mm/s (converted via Units in CameraRig).
var camera_speed: float = DEFAULT_CAMERA_SPEED_MM_S:
	set(value):
		camera_speed = clampf(value, MIN_CAMERA_SPEED_MM_S, MAX_CAMERA_SPEED_MM_S)
## Sound switch and volume of all workshop audio (applied through SoundEffects).
var sfx_enabled: bool = DEFAULT_SFX_ENABLED
var sfx_volume: float = DEFAULT_SFX_VOLUME:
	set(value):
		sfx_volume = clampf(value, MIN_SFX_VOLUME, MAX_SFX_VOLUME)
## Ambient music (applied by the MusicPlayer autoload).
var ambient_enabled: bool = DEFAULT_AMBIENT_ENABLED
var ambient_volume: float = DEFAULT_AMBIENT_VOLUME:
	set(value):
		ambient_volume = clampf(value, MIN_AMBIENT_VOLUME, MAX_AMBIENT_VOLUME)
## Lights of the workshop, a LightingBuilder.Mode (applied by the Workshop).
var workshop_lighting: int = DEFAULT_WORKSHOP_LIGHTING:
	set(value):
		workshop_lighting = clampi(value, 0, MAX_WORKSHOP_LIGHTING)
## UI language code ("en" or "uk"). Applied via TranslationServer.set_locale().
var language: String = DEFAULT_LANGUAGE:
	set(value):
		language = value if SUPPORTED_LANGUAGES.has(value) else DEFAULT_LANGUAGE
## Project file that was open last, for the main menu. It is no preference, so reset_defaults() keeps it.
var last_opened_project: String = ""


func _init() -> void:
	# Override OS locale detection immediately so fresh installs and headless tests start in English.
	TranslationServer.set_locale(DEFAULT_LANGUAGE)


func _ready() -> void:
	load_settings()
	TranslationServer.set_locale(language)
	apply_settings()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(config_path)
	if err != OK:
		return

	fullscreen = bool(cfg.get_value("display", "fullscreen", DEFAULT_FULLSCREEN))
	vsync = bool(cfg.get_value("display", "vsync", DEFAULT_VSYNC))
	msaa_3d = int(cfg.get_value("graphics", "msaa_3d", DEFAULT_MSAA_3D))
	mouse_sensitivity = float(cfg.get_value("controls", "mouse_sensitivity", DEFAULT_MOUSE_SENSITIVITY))
	camera_fov = float(cfg.get_value("camera", "fov", DEFAULT_CAMERA_FOV))
	camera_speed = float(cfg.get_value("camera", "speed_mm_s", DEFAULT_CAMERA_SPEED_MM_S))
	sfx_enabled = bool(cfg.get_value("audio", "sfx_enabled", DEFAULT_SFX_ENABLED))
	sfx_volume = float(cfg.get_value("audio", "sfx_volume", DEFAULT_SFX_VOLUME))
	ambient_enabled = bool(cfg.get_value("audio", "ambient_enabled", DEFAULT_AMBIENT_ENABLED))
	ambient_volume = float(cfg.get_value("audio", "ambient_volume", DEFAULT_AMBIENT_VOLUME))
	workshop_lighting = int(cfg.get_value("graphics", "workshop_lighting", DEFAULT_WORKSHOP_LIGHTING))
	language = str(cfg.get_value("locale", "language", DEFAULT_LANGUAGE))
	last_opened_project = str(cfg.get_value("project", "last_opened_project", ""))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "vsync", vsync)
	cfg.set_value("graphics", "msaa_3d", msaa_3d)
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("camera", "fov", camera_fov)
	cfg.set_value("camera", "speed_mm_s", camera_speed)
	cfg.set_value("audio", "sfx_enabled", sfx_enabled)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "ambient_enabled", ambient_enabled)
	cfg.set_value("audio", "ambient_volume", ambient_volume)
	cfg.set_value("graphics", "workshop_lighting", workshop_lighting)
	cfg.set_value("locale", "language", language)
	cfg.set_value("project", "last_opened_project", last_opened_project)

	var err: Error = cfg.save(config_path)
	if err != OK:
		push_warning("Settings: failed to save config to %s (error %d)" % [config_path, err])


## Remembers a project of the user, also for the next start.
func remember_project(path: String) -> void:
	if path != last_opened_project:
		last_opened_project = path
		save_settings()


## "" when the last project is not there any more.
func get_last_opened_project() -> String:
	return last_opened_project if FileAccess.file_exists(last_opened_project) else ""


func apply_settings() -> void:
	if TranslationServer.get_locale() != language:
		TranslationServer.set_locale(language)

	if is_inside_tree():
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.msaa_3d = _msaa_index_to_enum(msaa_3d)

	if DisplayServer.get_name() != "headless":
		var target_mode: DisplayServer.WindowMode = (
			DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen
			else DisplayServer.WINDOW_MODE_WINDOWED
		)
		if DisplayServer.window_get_mode() != target_mode:
			DisplayServer.window_set_mode(target_mode)

		var target_vsync: DisplayServer.VSyncMode = (
			DisplayServer.VSYNC_ENABLED if vsync
			else DisplayServer.VSYNC_DISABLED
		)
		DisplayServer.window_set_vsync_mode(target_vsync)

	settings_changed.emit()


func reset_defaults() -> void:
	fullscreen = DEFAULT_FULLSCREEN
	vsync = DEFAULT_VSYNC
	msaa_3d = DEFAULT_MSAA_3D
	mouse_sensitivity = DEFAULT_MOUSE_SENSITIVITY
	camera_fov = DEFAULT_CAMERA_FOV
	camera_speed = DEFAULT_CAMERA_SPEED_MM_S
	sfx_enabled = DEFAULT_SFX_ENABLED
	sfx_volume = DEFAULT_SFX_VOLUME
	ambient_enabled = DEFAULT_AMBIENT_ENABLED
	ambient_volume = DEFAULT_AMBIENT_VOLUME
	workshop_lighting = DEFAULT_WORKSHOP_LIGHTING
	language = DEFAULT_LANGUAGE
	apply_settings()
	save_settings()


static func _msaa_index_to_enum(index: int) -> Viewport.MSAA:
	match index:
		0:
			return Viewport.MSAA_DISABLED
		1:
			return Viewport.MSAA_2X
		2:
			return Viewport.MSAA_4X
		_:
			return Viewport.MSAA_2X
