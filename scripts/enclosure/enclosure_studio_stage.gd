class_name EnclosureStudioStage
extends Node3D
## The place where the Enclosure Studio is: a print bed, three lights, its own camera, a see-through copy of the circuit, and the
## shapes with their handles (EnclosureStudioController).
##
## It is part of the workshop scene, but the two never show at the same time. The lights of a hidden node are off as well, but
## to be sure, each one is switched on and off by itself, so that none can shine on the bench. The workshop hides itself in the
## same way, see Workshop.enter_studio().
##
## 1:1 in mm. The origin is the middle of the bed at Y = 0, as in StudioDocument. There are no colliders.

signal active_changed(is_active: bool)
## Ctrl+D and Delete, for the selected shape.
signal duplicate_requested
signal delete_requested
signal undo_requested
signal redo_requested
signal circuit_reference_toggled(is_shown: bool)

const BED_SIZE_MM: float = 220.0
## What is on the bed at Y = 0 has to cover it.
const BED_Y_MM: float = -0.05
const BED_COLOR := Color(0.085, 0.092, 0.105)
const MINOR_COLOR := Color(0.150, 0.162, 0.184)
const MAJOR_COLOR := Color(0.270, 0.290, 0.325)
const X_AXIS_COLOR := Color(0.62, 0.16, 0.14)
const Z_AXIS_COLOR := Color(0.16, 0.30, 0.66)
const BACKGROUND_COLOR := Color(0.235, 0.252, 0.285)
const AMBIENT_COLOR := Color(0.80, 0.86, 0.96)
const AMBIENT_ENERGY: float = 0.45
const SSAO_RADIUS_MM: float = 8.0
const SHADOW_DISTANCE_MM: float = 900.0
## [name, direction to the light as degrees around and above, color, energy]
const LIGHTS: Array[Array] = [
	["KeyLight", 38.0, 52.0, Color(1.0, 0.97, 0.92), 2.2],
	["FillLight", -58.0, 28.0, Color(0.80, 0.89, 1.0), 0.65],
	["RimLight", 178.0, 24.0, Color(0.90, 0.95, 1.0), 1.25],
]

## Lines as wide as a pixel, or 0.12 / 0.22 mm from close up. Where the 1 mm lines would be too close to each other to be told
## apart, they fade away instead of flickering.
const BED_SHADER: String = """
shader_type spatial;
render_mode cull_back;

uniform float units_to_mm = 10.0;
uniform float half_size_mm = 110.0;
uniform vec4 bed_color : source_color;
uniform vec4 minor_color : source_color;
uniform vec4 major_color : source_color;
uniform vec4 x_axis_color : source_color;
uniform vec4 z_axis_color : source_color;

varying vec2 v_mm;

void vertex() {
	v_mm = VERTEX.xz * units_to_mm;
}

float line(float gap_mm, float width_mm, float px_mm) {
	float half_mm = max(width_mm * 0.5, px_mm * 0.6);
	return 1.0 - smoothstep(half_mm - px_mm * 0.5, half_mm + px_mm * 0.5, gap_mm);
}

vec2 get_gap(float step_mm) {
	return abs(fract(v_mm / step_mm - 0.5) - 0.5) * step_mm;
}

void fragment() {
	vec2 px_mm = max(fwidth(v_mm), vec2(0.0001));
	vec2 minor_gap = get_gap(1.0);
	vec2 minor_fade = 1.0 - smoothstep(vec2(0.22), vec2(0.50), px_mm);
	float minor = max(line(minor_gap.x, 0.12, px_mm.x) * minor_fade.x, line(minor_gap.y, 0.12, px_mm.y) * minor_fade.y);
	vec2 major_gap = get_gap(10.0);
	vec2 major_fade = 1.0 - smoothstep(vec2(2.5), vec2(5.0), px_mm);
	float major = max(line(major_gap.x, 0.22, px_mm.x) * major_fade.x, line(major_gap.y, 0.22, px_mm.y) * major_fade.y);
	vec2 edge = half_size_mm - abs(v_mm);
	major = max(major, max(line(edge.x, 1.0, px_mm.x), line(edge.y, 1.0, px_mm.y)));
	vec3 color = mix(bed_color.rgb, minor_color.rgb, minor);
	color = mix(color, major_color.rgb, major);
	color = mix(color, x_axis_color.rgb, line(abs(v_mm.y), 0.5, px_mm.y));
	color = mix(color, z_axis_color.rgb, line(abs(v_mm.x), 0.5, px_mm.x));
	ALBEDO = color;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
}
"""

## The see-through circuit on the bed.
var show_circuit_reference: bool = true:
	set(value):
		show_circuit_reference = value
		_reference.visible = value
		circuit_reference_toggled.emit(value)

var _is_active: bool = false
var _input_enabled: bool = true
var _lights: Array[DirectionalLight3D] = []
var _camera := StudioCamera.new()
var _reference := StudioCircuitReference.new()
var _controller := EnclosureStudioController.new()


func _init() -> void:
	name = "EnclosureStudioStage"
	visible = false
	add_child(_make_bed())
	for spec: Array in LIGHTS:
		var light := DirectionalLight3D.new()
		light.name = spec[0]
		light.basis = Basis.from_euler(Vector3(deg_to_rad(-spec[2]), deg_to_rad(spec[1]), 0.0), EULER_ORDER_YXZ)
		light.light_color = spec[3]
		light.light_energy = spec[4]
		light.light_specular = 0.3
		light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		light.visible = false
		_lights.append(light)
		add_child(light)
	var key: DirectionalLight3D = _lights[0]
	key.shadow_enabled = true
	key.shadow_blur = 1.2
	key.directional_shadow_max_distance = Units.mm(SHADOW_DISTANCE_MM)
	_camera.get_camera().environment = _make_environment()
	add_child(_camera)
	add_child(_reference)
	add_child(_controller)
	_controller.display_mode_changed.connect(func(_mode: String) -> void:
		_reference.set_lid_lift_mm(_controller.get_layer_lift_mm(StudioShape.LID))
	)
	set_process(false)


func _process(_delta: float) -> void:
	_controller.get_gizmo().set_eye_mm(Units.to_mm_v3(_camera.get_camera().global_position))


func is_active() -> bool:
	return _is_active


## Shows the Studio and looks through its camera, or hides it. Whoever turns it off has to choose another camera.
func set_active(is_active: bool) -> void:
	if is_active == _is_active:
		return
	_is_active = is_active
	visible = is_active
	for light: DirectionalLight3D in _lights:
		light.visible = is_active
	_camera.stop_dragging()
	set_process(is_active)
	_camera.set_process(is_active)
	_controller.set_shown(is_active)
	if is_active:
		_camera.snap_to_target()
		_camera.get_camera().make_current()
		_process(0.0)
	active_changed.emit(is_active)


## Off while a window is open above the Studio. A drag is cancelled.
func set_input_enabled(is_enabled: bool) -> void:
	_input_enabled = is_enabled
	if not is_enabled:
		_controller.cancel_drag()
		_controller.leave()
		_camera.stop_dragging()


func is_input_enabled() -> bool:
	return _input_enabled


func get_controller() -> EnclosureStudioController:
	return _controller


func get_camera() -> StudioCamera:
	return _camera


func get_reference() -> StudioCircuitReference:
	return _reference


func get_bed() -> MeshInstance3D:
	return get_node("BuildPlate")


func get_lights() -> Array[DirectionalLight3D]:
	return _lights


func set_display_mode(mode: String) -> void:
	_controller.set_display_mode(mode)


## As it is when the workshop opens: for another project.
func reset_view() -> void:
	_controller.select_shape("")
	_controller.set_display_mode(EnclosureStudioController.MODE_BOTH)
	_controller.get_gizmo().set_mode(StudioGizmo.Mode.MOVE)
	show_circuit_reference = true
	_camera.set_view(
		StudioCamera.DEFAULT_YAW_DEG, StudioCamera.DEFAULT_PITCH_DEG, StudioCamera.DEFAULT_DISTANCE_MM, StudioCamera.DEFAULT_FOCUS_MM
	)


## The circuit as it is on the bench now, in the box of `layout`.
func show_circuit(layout: EnclosureLayout, placed: Array[ComponentInstance]) -> void:
	_reference.show_circuit(layout, placed)
	_reference.set_lid_lift_mm(_controller.get_layer_lift_mm(StudioShape.LID))
	_controller.set_layout(layout if layout != null and layout.eligible else null)


# ---------------------------------------------------------------------------
# Input
# ---------------------------------------------------------------------------
func _can_react() -> bool:
	return _is_active and _input_enabled


## A button can be let go, and the mouse can go, above a panel, where _unhandled_input() is not called.
func _input(event: InputEvent) -> void:
	if not _can_react():
		return
	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_controller.release_mouse(event.position, _camera.get_camera())
		_camera.stop_dragging()
	elif event is InputEventMouseMotion and get_viewport().gui_get_hovered_control() != null:
		_controller.leave()


func _unhandled_input(event: InputEvent) -> void:
	if not _can_react():
		return
	if event is InputEventKey and is_text_input_focused():
		return
	if event is InputEventMouseButton and event.pressed and is_text_input_focused():
		get_viewport().gui_release_focus()
	if (
		event is InputEventKey and _handle_shortcut(event) or _controller.handle_input(event, _camera.get_camera())
		or _camera.handle_input(event)
	):
		get_viewport().set_input_as_handled()


## Keys that change the document. True when the key is one of them.
func _handle_shortcut(event: InputEventKey) -> bool:
	if not event.pressed or event.alt_pressed or event.meta_pressed:
		return false
	var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if not event.ctrl_pressed:
		if code == KEY_DELETE and not event.echo:
			delete_requested.emit()
		return code == KEY_DELETE
	match code:
		KEY_D:
			if not event.echo:
				duplicate_requested.emit()
		KEY_Z:
			if event.shift_pressed:
				redo_requested.emit()
			else:
				undo_requested.emit()
		KEY_Y:
			redo_requested.emit()
		_:
			return false
	return true


func _notification(what: int) -> void:
	# The release of a mouse button is lost when the window loses the focus
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _is_active:
		_controller.get_gizmo().commit_drag()
		_camera.stop_dragging()


func is_text_input_focused() -> bool:
	var focused: Control = get_viewport().gui_get_focus_owner()
	return focused is LineEdit or focused is TextEdit or focused is SpinBox


# ---------------------------------------------------------------------------
# Scenery
# ---------------------------------------------------------------------------
static func _make_bed() -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Units.mm_vec2(Vector2.ONE * BED_SIZE_MM)
	var shader := Shader.new()
	shader.code = BED_SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("units_to_mm", Units.UNITS_TO_MM)
	material.set_shader_parameter("half_size_mm", BED_SIZE_MM * 0.5)
	material.set_shader_parameter("bed_color", BED_COLOR)
	material.set_shader_parameter("minor_color", MINOR_COLOR)
	material.set_shader_parameter("major_color", MAJOR_COLOR)
	material.set_shader_parameter("x_axis_color", X_AXIS_COLOR)
	material.set_shader_parameter("z_axis_color", Z_AXIS_COLOR)
	var bed := MeshInstance3D.new()
	bed.name = "BuildPlate"
	bed.mesh = plane
	bed.material_override = material
	bed.position = Units.mm_v3(0.0, BED_Y_MM, 0.0)
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return bed


## Belongs to the camera, so it replaces the one of the workshop only while this camera is used. Exposure and glow are the
## same as there.
static func _make_environment() -> Environment:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = BACKGROUND_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = AMBIENT_COLOR
	environment.ambient_light_energy = AMBIENT_ENERGY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = LightingBuilder.TONEMAP_EXPOSURE
	environment.tonemap_white = LightingBuilder.TONEMAP_WHITE
	environment.ssao_enabled = true
	environment.ssao_radius = Units.mm(SSAO_RADIUS_MM)
	environment.ssao_intensity = 1.2
	LightingBuilder.apply_glow(environment)
	return environment
