class_name StudioCamera
extends Node3D
## The camera of the Enclosure Studio. It turns around a point above the print bed, and only the mouse moves it: G, R and S belong
## to the handles, and W, A, S, D do nothing here. It has its own Environment, so the one of the workshop stays as it is.
##
## LMB or RMB drag turns, MMB or Shift + drag moves, the wheel zooms.

const MIN_DISTANCE_MM: float = 20.0
const MAX_DISTANCE_MM: float = 400.0
const DEFAULT_DISTANCE_MM: float = 250.0
const DEFAULT_FOCUS_MM := Vector3(0.0, 20.0, 0.0)
const DEFAULT_YAW_DEG: float = 32.0
const DEFAULT_PITCH_DEG: float = -32.0
## It may look at the model from below: the print bed is only drawn from above.
const MIN_PITCH_DEG: float = -89.0
const MAX_PITCH_DEG: float = 60.0
## As far as the middle of the picture can be from the middle of the bed.
const FOCUS_RANGE_MM := Vector3(200.0, 200.0, 200.0)
const NEAR_MM: float = 1.0
const FAR_MM: float = 3000.0

var _camera := Camera3D.new()
var _is_turning: bool = false
var _is_panning: bool = false

var _yaw: float = 0.0
var _pitch: float = 0.0
var _distance_mm: float = 0.0
var _focus_mm: Vector3 = Vector3.ZERO
## Where the camera is on its way to.
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _target_distance_mm: float = 0.0
var _target_focus_mm: Vector3 = Vector3.ZERO
var _sensitivity: float = CameraRig.DEFAULT_MOUSE_SENSITIVITY


func _init() -> void:
	name = "StudioCamera"
	_camera.name = "Camera3D"
	_camera.near = Units.mm(NEAR_MM)
	_camera.far = Units.mm(FAR_MM)
	_camera.fov = CameraRig.DEFAULT_CAMERA_FOV
	_camera.current = false
	add_child(_camera)
	set_view(DEFAULT_YAW_DEG, DEFAULT_PITCH_DEG, DEFAULT_DISTANCE_MM, DEFAULT_FOCUS_MM)


func _ready() -> void:
	var settings: Node = get_node_or_null("/root/Settings")
	if settings != null:
		settings.connect("settings_changed", _read_settings.bind(settings))
		_read_settings(settings)


func _process(delta: float) -> void:
	var weight: float = 1.0 - exp(-CameraRig.ORBIT_SMOOTHING * maxf(delta, 0.0))
	_yaw = lerpf(_yaw, _target_yaw, weight)
	_pitch = lerpf(_pitch, _target_pitch, weight)
	_distance_mm = lerpf(_distance_mm, _target_distance_mm, weight)
	_focus_mm = _focus_mm.lerp(_target_focus_mm, weight)
	_apply()


func _read_settings(settings: Node) -> void:
	_sensitivity = settings.get("mouse_sensitivity")
	_camera.fov = settings.get("camera_fov")


func get_camera() -> Camera3D:
	return _camera


func get_distance_mm() -> float:
	return _target_distance_mm


func get_focus_mm() -> Vector3:
	return _target_focus_mm


## Yaw and pitch.
func get_angles_deg() -> Vector2:
	return Vector2(rad_to_deg(_target_yaw), rad_to_deg(_target_pitch))


## Goes there at once.
func set_view(yaw_deg: float, pitch_deg: float, distance_mm: float, focus_mm: Vector3) -> void:
	_target_yaw = deg_to_rad(yaw_deg)
	_target_pitch = deg_to_rad(clampf(pitch_deg, MIN_PITCH_DEG, MAX_PITCH_DEG))
	_target_distance_mm = clampf(distance_mm, MIN_DISTANCE_MM, MAX_DISTANCE_MM)
	_target_focus_mm = _limit_focus(focus_mm)
	snap_to_target()


func snap_to_target() -> void:
	_yaw = _target_yaw
	_pitch = _target_pitch
	_distance_mm = _target_distance_mm
	_focus_mm = _target_focus_mm
	_apply()


func turn_by_pixels(delta_px: Vector2) -> void:
	var rad_per_px: float = deg_to_rad(_sensitivity * CameraRig.ORBIT_ROTATE_SENS_SCALE)
	_target_yaw -= delta_px.x * rad_per_px
	_target_pitch = clampf(
		_target_pitch - delta_px.y * rad_per_px, deg_to_rad(MIN_PITCH_DEG), deg_to_rad(MAX_PITCH_DEG)
	)


func pan_by_pixels(delta_px: Vector2) -> void:
	var offset: Vector3 = _camera.basis.y * delta_px.y - _camera.basis.x * delta_px.x
	_target_focus_mm = _limit_focus(_target_focus_mm + offset * _distance_mm * CameraRig.ORBIT_PAN_FACTOR)


func zoom_by_factor(factor: float) -> void:
	_target_distance_mm = clampf(_target_distance_mm * factor, MIN_DISTANCE_MM, MAX_DISTANCE_MM)


## Turns, moves or zooms. False for everything else, and for every key.
func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed:
		match (event as InputEventMouseButton).button_index:
			MOUSE_BUTTON_WHEEL_UP:
				zoom_by_factor(1.0 / CameraRig.ORBIT_ZOOM_STEP_FACTOR)
				return true
			MOUSE_BUTTON_WHEEL_DOWN:
				zoom_by_factor(CameraRig.ORBIT_ZOOM_STEP_FACTOR)
				return true
			MOUSE_BUTTON_MIDDLE:
				_is_panning = true
				return true
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				_is_panning = event.shift_pressed
				_is_turning = not event.shift_pressed
				return true
	elif event is InputEventMouseMotion:
		if _is_panning or _is_turning and event.shift_pressed:
			pan_by_pixels(event.relative)
			return true
		if _is_turning:
			turn_by_pixels(event.relative)
			return true
	return false


## A mouse button was let go, wherever the mouse is by now.
func stop_dragging() -> void:
	_is_turning = false
	_is_panning = false


func is_dragging() -> bool:
	return _is_turning or _is_panning


func _limit_focus(focus_mm: Vector3) -> Vector3:
	return focus_mm.clamp(Vector3(-FOCUS_RANGE_MM.x, 0.0, -FOCUS_RANGE_MM.z), FOCUS_RANGE_MM)


func _apply() -> void:
	var turned := Basis.from_euler(Vector3(_pitch, _yaw, 0.0), EULER_ORDER_YXZ)
	_camera.transform = Transform3D(turned, Units.mm_vec(_focus_mm + turned.z * _distance_mm))
