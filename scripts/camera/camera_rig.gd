class_name CameraRig
extends Node3D
## Hybrid Orbit + First-Person camera rig for MicroLab 3D.
## All spatial distances, elevations, clip planes, and speeds are defined in mm (or mm/s)
## and converted to Godot world units via Units.

signal mode_changed(mode: Mode, mode_label: String)

enum Mode {
	ORBIT,
	FIRST_PERSON,
}

const CAMERA_NEAR_MM: float = 5.0
const CAMERA_FAR_MM: float = 20000.0
const DEFAULT_CAMERA_FOV: float = 60.0
const DEFAULT_MOUSE_SENSITIVITY: float = 0.2
const DEFAULT_CAMERA_SPEED_MM_S: float = 1200.0
const SPRINT_MULTIPLIER: float = 2.2

## Orbit defaults & limits (mm and degrees).
## MIN_ORBIT_DISTANCE_MM = 30 mm allows inspecting a 20 mm chip closely without hitting the 5 mm near plane.
const DEFAULT_ORBIT_DISTANCE_MM: float = 1650.0
const MIN_ORBIT_DISTANCE_MM: float = 30.0
const MAX_ORBIT_DISTANCE_MM: float = 2500.0
const DEFAULT_ORBIT_YAW_DEG: float = 0.0
const DEFAULT_ORBIT_PITCH_DEG: float = -24.0
const MIN_ORBIT_PITCH_DEG: float = -85.0
const MAX_ORBIT_PITCH_DEG: float = -5.0
const ORBIT_ZOOM_STEP_FACTOR: float = 1.15
const ORBIT_SMOOTHING: float = 14.0
const ORBIT_ROTATE_SENS_SCALE: float = 1.5
const ORBIT_PAN_FACTOR: float = 0.0014

## First-person look limits (degrees).
const MIN_FP_PITCH_DEG: float = -89.0
const MAX_FP_PITCH_DEG: float = 89.0
const FP_LOOK_SENS_SCALE: float = 1.0

## Room & workbench clearances (mm) so the camera never clips through floor, walls, ceiling, or tabletop.
const ROOM_WALL_MARGIN_MM: float = 120.0
const ROOM_CEILING_MARGIN_MM: float = 150.0
const FLOOR_CLEARANCE_MM: float = 120.0
const TABLE_CLEARANCE_MM: float = 15.0
const TABLE_UNDERSIDE_CLEARANCE_MM: float = 20.0
const TABLE_FOOTPRINT_MARGIN_MM: float = 40.0
const ORBIT_FOCUS_WALL_MARGIN_MM: float = 300.0
const ORBIT_FOCUS_MIN_Y_MM: float = WorkbenchBuilder.BENCH_HEIGHT_MM
const ORBIT_FOCUS_MAX_Y_MM: float = 2200.0

var _camera: Camera3D
var _mode: Mode = Mode.ORBIT
var _input_enabled: bool = true

## Live settings cached from /root/Settings.
var _mouse_sensitivity: float = DEFAULT_MOUSE_SENSITIVITY
var _camera_fov: float = DEFAULT_CAMERA_FOV
var _camera_speed_mm_s: float = DEFAULT_CAMERA_SPEED_MM_S

## Shared look angles (radians). Yaw = 0 faces -Z; negative pitch looks downward.
var _yaw: float = deg_to_rad(DEFAULT_ORBIT_YAW_DEG)
var _pitch: float = deg_to_rad(DEFAULT_ORBIT_PITCH_DEG)

## Orbit target (goal) & smoothed current state (stored in Godot units / radians).
var _target_yaw: float = deg_to_rad(DEFAULT_ORBIT_YAW_DEG)
var _target_pitch: float = deg_to_rad(DEFAULT_ORBIT_PITCH_DEG)
var _target_distance: float = Units.mm(DEFAULT_ORBIT_DISTANCE_MM)
var _target_focus: Vector3 = Units.mm_vec(WorkbenchBuilder.BENCH_CENTER_MM)

var _orbit_distance: float = Units.mm(DEFAULT_ORBIT_DISTANCE_MM)
var _orbit_focus: Vector3 = Units.mm_vec(WorkbenchBuilder.BENCH_CENTER_MM)

## First-person position (Godot units).
var _fp_position: Vector3 = Vector3.ZERO

## Drag state for Orbit mode.
var _is_orbiting: bool = false
var _is_panning: bool = false


func _ready() -> void:
	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.near = Units.mm(CAMERA_NEAR_MM)
	_camera.far = Units.mm(CAMERA_FAR_MM)
	_camera.fov = _camera_fov
	_camera.current = true
	add_child(_camera)

	_connect_settings()
	_sync_from_settings()
	reset_orbit_view()


func _exit_tree() -> void:
	if _mode == Mode.FIRST_PERSON and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	# Always release drag flags even if the mouse button is released over HUD controls.
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if not mb.pressed:
			if mb.button_index == MOUSE_BUTTON_MIDDLE:
				_is_panning = false
			elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
				_is_orbiting = false
				_is_panning = false


func _unhandled_input(event: InputEvent) -> void:
	if not _input_enabled:
		return
	if is_text_input_focused():
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			var vp: Viewport = get_viewport()
			if vp != null:
				vp.gui_release_focus()
		elif event is InputEventKey:
			return

	if _mode == Mode.ORBIT:
		_handle_orbit_input(event)
	else:
		_handle_fp_input(event)


func _process(delta: float) -> void:
	if _camera == null:
		return

	if _mode == Mode.ORBIT:
		_step_orbit(delta)
	else:
		_step_fp(delta)


func get_camera() -> Camera3D:
	return _camera


func get_mode() -> Mode:
	return _mode


func get_mode_label() -> String:
	return "First-Person" if _mode == Mode.FIRST_PERSON else "Orbit"


func is_input_enabled() -> bool:
	return _input_enabled


func is_text_input_focused() -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	var focus_owner: Control = vp.gui_get_focus_owner()
	if focus_owner == null:
		return false
	# TextEdit also covers CodeEdit, the sketch editor
	if focus_owner is LineEdit or focus_owner is TextEdit or focus_owner is SpinBox:
		return true
	return focus_owner.get_parent() is SpinBox


func set_input_enabled(enabled: bool) -> void:
	_input_enabled = enabled
	if not enabled:
		_is_orbiting = false
		_is_panning = false


func get_orbit_distance_mm() -> float:
	return Units.to_mm(_orbit_distance)


func get_target_orbit_distance_mm() -> float:
	return Units.to_mm(_target_distance)


func get_orbit_focus_mm() -> Vector3:
	return Units.to_mm_v3(_orbit_focus)


func get_target_orbit_focus_mm() -> Vector3:
	return Units.to_mm_v3(_target_focus)


func get_yaw_deg() -> float:
	return rad_to_deg(_yaw)


func get_pitch_deg() -> float:
	return rad_to_deg(_pitch)


func get_camera_position_mm() -> Vector3:
	if _camera != null:
		return Units.to_mm_v3(_camera.position)
	return Vector3.ZERO


func get_mouse_sensitivity() -> float:
	return _mouse_sensitivity


func get_camera_speed_mm_s() -> float:
	return _camera_speed_mm_s


func reset_orbit_view() -> void:
	_target_focus = _clamp_orbit_focus(Units.mm_vec(WorkbenchBuilder.BENCH_CENTER_MM))
	_target_yaw = deg_to_rad(DEFAULT_ORBIT_YAW_DEG)
	_target_pitch = _clamp_orbit_pitch(deg_to_rad(DEFAULT_ORBIT_PITCH_DEG))
	_target_distance = Units.mm(DEFAULT_ORBIT_DISTANCE_MM)
	_snap_orbit_to_target()


func toggle_mode() -> Mode:
	var next_mode: Mode = Mode.FIRST_PERSON if _mode == Mode.ORBIT else Mode.ORBIT
	set_mode(next_mode)
	return _mode


func set_mode(new_mode: Mode) -> void:
	if new_mode == _mode:
		return

	_is_orbiting = false
	_is_panning = false

	if new_mode == Mode.FIRST_PERSON:
		_transition_to_first_person()
	else:
		_transition_to_orbit()

	_mode = new_mode
	mode_changed.emit(_mode, get_mode_label())


## Orbit controls (public helpers allow both input events and deterministic unit tests).
func orbit_by_pixels(delta_px: Vector2) -> void:
	var rad_per_px: float = deg_to_rad(_mouse_sensitivity * ORBIT_ROTATE_SENS_SCALE)
	_target_yaw -= delta_px.x * rad_per_px
	_target_pitch = _clamp_orbit_pitch(_target_pitch - delta_px.y * rad_per_px)


func zoom_by_factor(factor: float) -> void:
	_target_distance = clampf(
		_target_distance * factor,
		Units.mm(MIN_ORBIT_DISTANCE_MM),
		Units.mm(MAX_ORBIT_DISTANCE_MM)
	)


func pan_by_pixels(delta_px: Vector2) -> void:
	var basis: Basis = _camera.basis if _camera != null else _basis_from_angles(_yaw, _pitch)
	var right: Vector3 = basis.x
	var up: Vector3 = basis.y
	var pan_scale: float = _orbit_distance * ORBIT_PAN_FACTOR
	var offset: Vector3 = (-right * delta_px.x + up * delta_px.y) * pan_scale
	_target_focus = _clamp_orbit_focus(_target_focus + offset)


## First-person controls (public helpers allow deterministic unit tests in headless mode).
func look_by_pixels(delta_px: Vector2) -> void:
	var rad_per_px: float = deg_to_rad(_mouse_sensitivity * FP_LOOK_SENS_SCALE)
	_yaw -= delta_px.x * rad_per_px
	_pitch = _clamp_fp_pitch(_pitch - delta_px.y * rad_per_px)
	_apply_fp_transform()


func move_fp(
	forward_input: float,
	right_input: float,
	vertical_input: float,
	sprinting: bool,
	delta: float
) -> void:
	var horiz := Vector2(right_input, forward_input)
	if horiz.length() > 1.0:
		horiz = horiz.normalized()

	var forward_xz := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var right_xz := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var vertical: float = clampf(vertical_input, -1.0, 1.0)

	var speed_mm_s: float = _camera_speed_mm_s * (SPRINT_MULTIPLIER if sprinting else 1.0)
	var displacement: Vector3 = (
		forward_xz * horiz.y
		+ right_xz * horiz.x
		+ Vector3.UP * vertical
	) * Units.mm(speed_mm_s) * delta

	_fp_position = _clamp_fp_position(_fp_position + displacement)
	_apply_fp_transform()


func snap_orbit_to_target() -> void:
	_snap_orbit_to_target()


func _handle_orbit_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			match mb.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					zoom_by_factor(1.0 / ORBIT_ZOOM_STEP_FACTOR)
					get_viewport().set_input_as_handled()
				MOUSE_BUTTON_WHEEL_DOWN:
					zoom_by_factor(ORBIT_ZOOM_STEP_FACTOR)
					get_viewport().set_input_as_handled()
				MOUSE_BUTTON_MIDDLE:
					_is_panning = true
					get_viewport().set_input_as_handled()
				MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
					if mb.shift_pressed:
						_is_panning = true
					else:
						_is_orbiting = true
					get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		if _is_panning or (_is_orbiting and motion.shift_pressed):
			pan_by_pixels(motion.relative)
			get_viewport().set_input_as_handled()
		elif _is_orbiting:
			orbit_by_pixels(motion.relative)
			get_viewport().set_input_as_handled()


func _handle_fp_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var motion: InputEventMouseMotion = event as InputEventMouseMotion
			look_by_pixels(motion.relative)
			get_viewport().set_input_as_handled()


func _step_orbit(delta: float) -> void:
	var weight: float = 1.0 - exp(-ORBIT_SMOOTHING * maxf(delta, 0.0))
	_yaw = lerpf(_yaw, _target_yaw, weight)
	_pitch = lerpf(_pitch, _target_pitch, weight)
	_orbit_distance = lerpf(_orbit_distance, _target_distance, weight)
	_orbit_focus = _orbit_focus.lerp(_target_focus, weight)
	_apply_orbit_transform()


func _step_fp(delta: float) -> void:
	if not _input_enabled:
		return
	# Ctrl+S saves and is no step back
	if is_text_input_focused() or Input.is_key_pressed(KEY_CTRL):
		return

	var forward_in: float = Input.get_axis("move_back", "move_forward")
	var right_in: float = Input.get_axis("move_left", "move_right")
	var vertical_in: float = Input.get_axis("move_down", "move_up")
	var sprinting: bool = Input.is_action_pressed("sprint")

	if not is_zero_approx(forward_in) or not is_zero_approx(right_in) or not is_zero_approx(vertical_in):
		move_fp(forward_in, right_in, vertical_in, sprinting, delta)


func _transition_to_first_person() -> void:
	_snap_orbit_to_target()
	_fp_position = _clamp_fp_position(_camera.position if _camera != null else Vector3.ZERO)
	_pitch = _clamp_fp_pitch(_pitch)
	_apply_fp_transform()
	if _input_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _transition_to_orbit() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var forward: Vector3 = _forward_from_angles(_yaw, _pitch)
	var bench_y: float = Units.mm(WorkbenchBuilder.BENCH_HEIGHT_MM)
	var min_dist: float = Units.mm(MIN_ORBIT_DISTANCE_MM)
	var max_dist: float = Units.mm(MAX_ORBIT_DISTANCE_MM)

	# Prefer intersecting the forward look ray with the workbench plane for a seamless switch.
	var used_ray_focus: bool = false
	if forward.y < -0.05 and _fp_position.y > bench_y:
		var t: float = (bench_y - _fp_position.y) / forward.y
		if t >= min_dist and t <= max_dist:
			var candidate: Vector3 = _fp_position + forward * t
			if _is_within_orbit_focus_bounds(candidate):
				_target_focus = _clamp_orbit_focus(candidate)
				_target_distance = clampf(t, min_dist, max_dist)
				_target_yaw = _yaw
				_target_pitch = _clamp_orbit_pitch(_pitch)
				used_ray_focus = true

	if not used_ray_focus:
		# Fallback: frame the workbench center from the camera's current side of the room.
		_target_focus = _clamp_orbit_focus(Units.mm_vec(WorkbenchBuilder.BENCH_CENTER_MM))
		var offset: Vector3 = _fp_position - _target_focus
		var dist: float = offset.length()
		if dist < min_dist:
			_target_yaw = deg_to_rad(DEFAULT_ORBIT_YAW_DEG)
			_target_pitch = _clamp_orbit_pitch(deg_to_rad(DEFAULT_ORBIT_PITCH_DEG))
			_target_distance = Units.mm(DEFAULT_ORBIT_DISTANCE_MM)
		else:
			var dir_to_cam: Vector3 = offset / dist
			# Forward points from camera toward focus (-dir_to_cam).
			var look_dir: Vector3 = -dir_to_cam
			_target_yaw = atan2(-look_dir.x, -look_dir.z)
			_target_pitch = _clamp_orbit_pitch(asin(clampf(look_dir.y, -1.0, 1.0)))
			_target_distance = clampf(dist, min_dist, max_dist)

	_snap_orbit_to_target()


func _snap_orbit_to_target() -> void:
	_yaw = _target_yaw
	_pitch = _target_pitch
	_orbit_distance = _target_distance
	_orbit_focus = _target_focus
	_apply_orbit_transform()


func _apply_orbit_transform() -> void:
	if _camera == null:
		return

	var forward: Vector3 = _forward_from_angles(_yaw, _pitch)
	var ideal_pos: Vector3 = _orbit_focus - forward * _orbit_distance
	var clamped_pos: Vector3 = _clamp_orbit_camera_position(ideal_pos)

	var look_vec: Vector3 = _orbit_focus - clamped_pos
	var basis: Basis
	if look_vec.length_squared() > 0.0001:
		var look_dir: Vector3 = look_vec.normalized()
		if absf(look_dir.dot(Vector3.UP)) < 0.999:
			basis = Basis.looking_at(look_dir, Vector3.UP)
		else:
			basis = _basis_from_angles(_yaw, _pitch)
	else:
		basis = _basis_from_angles(_yaw, _pitch)

	_camera.transform = Transform3D(basis, clamped_pos)


func _apply_fp_transform() -> void:
	if _camera == null:
		return
	_camera.transform = Transform3D(_basis_from_angles(_yaw, _pitch), _fp_position)


func _connect_settings() -> void:
	var settings: Node = get_node_or_null("/root/Settings")
	if settings != null and settings.has_signal("settings_changed"):
		if not settings.is_connected("settings_changed", _sync_from_settings):
			settings.connect("settings_changed", _sync_from_settings)


func _sync_from_settings() -> void:
	var settings: Node = get_node_or_null("/root/Settings")
	if settings != null:
		if "mouse_sensitivity" in settings:
			_mouse_sensitivity = float(settings.get("mouse_sensitivity"))
		if "camera_fov" in settings:
			_camera_fov = float(settings.get("camera_fov"))
		if "camera_speed" in settings:
			_camera_speed_mm_s = float(settings.get("camera_speed"))

	if _camera != null:
		_camera.fov = _camera_fov


static func _clamp_orbit_pitch(pitch_rad: float) -> float:
	return clampf(pitch_rad, deg_to_rad(MIN_ORBIT_PITCH_DEG), deg_to_rad(MAX_ORBIT_PITCH_DEG))


static func _clamp_fp_pitch(pitch_rad: float) -> float:
	return clampf(pitch_rad, deg_to_rad(MIN_FP_PITCH_DEG), deg_to_rad(MAX_FP_PITCH_DEG))


static func _basis_from_angles(yaw_rad: float, pitch_rad: float) -> Basis:
	return Basis.from_euler(Vector3(pitch_rad, yaw_rad, 0.0), EULER_ORDER_YXZ)


static func _forward_from_angles(yaw_rad: float, pitch_rad: float) -> Vector3:
	return -_basis_from_angles(yaw_rad, pitch_rad).z


static func _is_within_orbit_focus_bounds(pos_units: Vector3) -> bool:
	var p_mm: Vector3 = Units.to_mm_v3(pos_units)
	var max_x: float = RoomBuilder.ROOM_WIDTH_MM * 0.5 - ORBIT_FOCUS_WALL_MARGIN_MM
	var max_z: float = RoomBuilder.ROOM_DEPTH_MM * 0.5 - ORBIT_FOCUS_WALL_MARGIN_MM
	return (
		absf(p_mm.x) <= max_x
		and absf(p_mm.z) <= max_z
		and p_mm.y >= ORBIT_FOCUS_MIN_Y_MM - 1.0
		and p_mm.y <= ORBIT_FOCUS_MAX_Y_MM + 1.0
	)


static func _clamp_orbit_focus(pos_units: Vector3) -> Vector3:
	var p_mm: Vector3 = Units.to_mm_v3(pos_units)
	var max_x: float = RoomBuilder.ROOM_WIDTH_MM * 0.5 - ORBIT_FOCUS_WALL_MARGIN_MM
	var max_z: float = RoomBuilder.ROOM_DEPTH_MM * 0.5 - ORBIT_FOCUS_WALL_MARGIN_MM
	p_mm.x = clampf(p_mm.x, -max_x, max_x)
	p_mm.z = clampf(p_mm.z, -max_z, max_z)
	p_mm.y = clampf(p_mm.y, ORBIT_FOCUS_MIN_Y_MM, ORBIT_FOCUS_MAX_Y_MM)
	return Units.mm_vec(p_mm)


static func _clamp_orbit_camera_position(pos_units: Vector3) -> Vector3:
	var p_mm: Vector3 = Units.to_mm_v3(pos_units)
	var max_x: float = RoomBuilder.ROOM_WIDTH_MM * 0.5 - ROOM_WALL_MARGIN_MM
	var max_z: float = RoomBuilder.ROOM_DEPTH_MM * 0.5 - ROOM_WALL_MARGIN_MM
	var max_y: float = RoomBuilder.ROOM_HEIGHT_MM - ROOM_CEILING_MARGIN_MM

	p_mm.x = clampf(p_mm.x, -max_x, max_x)
	p_mm.z = clampf(p_mm.z, -max_z, max_z)
	p_mm.y = clampf(p_mm.y, FLOOR_CLEARANCE_MM, max_y)

	var bench_half_x: float = WorkbenchBuilder.BENCH_WIDTH_MM * 0.5 + TABLE_FOOTPRINT_MARGIN_MM
	var bench_half_z: float = WorkbenchBuilder.BENCH_DEPTH_MM * 0.5 + TABLE_FOOTPRINT_MARGIN_MM
	if absf(p_mm.x) <= bench_half_x and absf(p_mm.z) <= bench_half_z:
		var min_table_y: float = (
			WorkbenchBuilder.BENCH_HEIGHT_MM
			+ WorkbenchBuilder.ESD_MAT_THICKNESS_MM
			+ TABLE_CLEARANCE_MM
		)
		p_mm.y = maxf(p_mm.y, min_table_y)

	return Units.mm_vec(p_mm)


static func _clamp_fp_position(pos_units: Vector3) -> Vector3:
	var p_mm: Vector3 = Units.to_mm_v3(pos_units)
	var max_x: float = RoomBuilder.ROOM_WIDTH_MM * 0.5 - ROOM_WALL_MARGIN_MM
	var max_z: float = RoomBuilder.ROOM_DEPTH_MM * 0.5 - ROOM_WALL_MARGIN_MM
	var max_y: float = RoomBuilder.ROOM_HEIGHT_MM - ROOM_CEILING_MARGIN_MM

	p_mm.x = clampf(p_mm.x, -max_x, max_x)
	p_mm.z = clampf(p_mm.z, -max_z, max_z)
	p_mm.y = clampf(p_mm.y, FLOOR_CLEARANCE_MM, max_y)

	var bench_half_x: float = WorkbenchBuilder.BENCH_WIDTH_MM * 0.5 + TABLE_FOOTPRINT_MARGIN_MM
	var bench_half_z: float = WorkbenchBuilder.BENCH_DEPTH_MM * 0.5 + TABLE_FOOTPRINT_MARGIN_MM
	if absf(p_mm.x) <= bench_half_x and absf(p_mm.z) <= bench_half_z:
		var slab_bottom: float = (
			WorkbenchBuilder.BENCH_HEIGHT_MM
			- WorkbenchBuilder.TOP_THICKNESS_MM
			- TABLE_UNDERSIDE_CLEARANCE_MM
		)
		var slab_top: float = (
			WorkbenchBuilder.BENCH_HEIGHT_MM
			+ WorkbenchBuilder.ESD_MAT_THICKNESS_MM
			+ TABLE_CLEARANCE_MM
		)
		if p_mm.y > slab_bottom and p_mm.y < slab_top:
			var slab_mid: float = (slab_bottom + slab_top) * 0.5
			p_mm.y = slab_top if p_mm.y >= slab_mid else slab_bottom

	return Units.mm_vec(p_mm)
