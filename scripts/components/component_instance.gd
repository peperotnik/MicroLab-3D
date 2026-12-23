class_name ComponentInstance
extends Node3D
## Runtime 3D instance of an electronic component on the workbench (or placement ghost).
## Local origin is bottom-center (Y = 0 sits flush on workbench or ESD mat).
## All external positions and dimensions are exposed in millimeters (mm) via Units.

signal firmware_code_changed(code: String)
signal temperature_changed(temperature_c: float)
signal distance_changed(distance_cm: float)
## The pads moved: emitted on every step of a board flip.
signal board_pose_changed

const GHOST_COLOR_VALID := Color(0.22, 0.78, 1.0, 0.48)
const GHOST_COLOR_INVALID := Color(0.95, 0.25, 0.25, 0.48)
const BUTTON_PRESS_TRAVEL_MM: float = 0.5
const LED_LIGHT_RANGE_MM: float = 120.0
const LED_OVERCURRENT_LIGHT_RANGE_MM: float = 160.0
const LED_EMISSION_ENERGY: float = 4.5
const LED_OVERCURRENT_EMISSION_ENERGY: float = 8.5
const LED_LIGHT_ENERGY: float = 2.8
const LED_OVERCURRENT_LIGHT_ENERGY: float = 5.0
const LED_OVERLOAD_TINT := Color(1.0, 0.62, 0.18)
const RGB_CHANNEL_COLORS: Dictionary = {
	"R": Color(1.0, 0.0, 0.0),
	"G": Color(0.0, 1.0, 0.0),
	"B": Color(0.0, 0.0, 1.0),
}
const RGB_LED_OFF_COLOR := Color(0.90, 0.92, 0.95, 0.55)
const RGB_LED_LIT_ALPHA: float = 0.80
const DEFAULT_WIPER_POSITION: float = 0.5
const POT_KNOB_SWEEP_DEG: float = 270.0
const BUTTON_CAP_RELEASED_COLOR := Color(0.14, 0.15, 0.18)
const BUTTON_CAP_PRESSED_COLOR := Color(0.16, 0.68, 0.48)
const BUZZER_RING_IDLE_COLOR := Color(0.20, 0.21, 0.24)
const BUZZER_RING_ACTIVE_COLOR := Color(1.0, 0.45, 0.06)
const BUZZER_RING_EMISSION_ENERGY: float = 0.8
## Height of the lifted board's lower face above its resting pose while it is flipped.
const BOARD_FLIP_LIFT_MM: float = 35.0
## Exact 180 degree turn about X.
const BOARD_FLIP_BASIS := Basis(Vector3.RIGHT, Vector3.DOWN, Vector3.FORWARD)
const BOARD_FLIP_SEC: float = 0.24
const PLACE_SEC: float = 0.15
const PLACE_DROP_MM: float = 6.0
const PLACE_START_SCALE: float = 0.88
const OLED_TITLE_TEXT: String = "MicroLab 3D"
const OLED_I2C_CONNECTED_TEXT: String = "SDA/SCL: CONNECTED"
const OLED_I2C_IDLE_TEXT: String = "I2C: IDLE"

## Tests set this to run the animations without a display. Normally they are skipped when headless.
static var animate_headless: bool = false

var component_data: ComponentData
var instance_id: String = ""
var is_ghost: bool = false
var is_selected: bool = false
var uses_glb_model: bool = false
var rotation_step_90: int = 0
var _rotation_y_deg: float = 0.0

var _selection_outline: Node3D
var _ghost_material: StandardMaterial3D
var _pin_colliders: Dictionary = {}
var _pin_highlight: MeshInstance3D
var _hovered_pin_id: String = ""

## Live simulation visual handles (optional per component type)
var _led_bulb_material: StandardMaterial3D = null
var _led_base_color: Color = Color(1.0, 0.16, 0.16)
var _led_light: OmniLight3D = null
var _led_lit: bool = false
var _led_overcurrent: bool = false
var _button_cap: MeshInstance3D = null
var _button_cap_material: StandardMaterial3D = null
var _button_cap_rest_y_mm: float = 0.0
var _button_pressed: bool = false
var _power_indicator_material: StandardMaterial3D = null
var _rgb_intensities: Vector3 = Vector3.ZERO
var _buzzer_active: bool = false
var _buzzer_tone: PiezoTonePlayer = null
var _buzzer_ring_material: StandardMaterial3D = null
var _oled_screen: OledScreen = null

## Potentiometer state. This is saved user data, so stopping the simulation never resets it.
var _wiper_position: float = DEFAULT_WIPER_POSITION
var _pot_knob: MeshInstance3D = null

## What a temperature sensor measures. Saved user data like the wiper, so it also survives Stop.
var _temperature_c: float = ComponentData.DS18B20_DEFAULT_TEMP_C

## How far away the target of a distance sensor is. Saved user data, kept like the temperature.
var _distance_cm: float = ComponentData.HCSR04_DEFAULT_DISTANCE_CM

## Where the servo horn points. Runtime state: never saved, and back at the default angle after Stop.
var _servo_angle_deg: float = ComponentData.SERVO_DEFAULT_ANGLE_DEG
var _servo_powered: bool = false
var _servo_vcc_v: float = 0.0
var _servo_horn_pivot: Node3D = null

## Arduino sketch of an MCU board (always empty on other parts). Saved with the project.
var _firmware_code: String = ""

## Perfboard solder-side view. Temporary: never saved, and the instance's own pose never changes.
var _board_flipped: bool = false
## Drawn state of the flip: 0.0 at rest, 1.0 solder side up. Follows _board_flipped.
var _flip_progress: float = 0.0
var _flip_tween: Tween = null

## 0.0 while a placed part is still above the bench, 1.0 when it has landed.
var _place_progress: float = 1.0
var _place_tween: Tween = null

## Perfboard solder (null on every other part). Edit it through WorkbenchInteraction so it is undoable.
var _solder: SolderData = null
var _solder_visuals: SolderVisuals = null


func setup(
	data: ComponentData,
	inst_id: String,
	ghost: bool,
	glb_loaded: bool,
	selection_outline: Node3D,
	ghost_mat: StandardMaterial3D,
	pin_colliders: Dictionary = {},
	pin_highlight: MeshInstance3D = null
) -> void:
	component_data = data
	instance_id = inst_id
	is_ghost = ghost
	uses_glb_model = glb_loaded
	_selection_outline = selection_outline
	_ghost_material = ghost_mat
	_pin_colliders = pin_colliders
	_pin_highlight = pin_highlight
	_hovered_pin_id = ""
	if _pin_highlight != null:
		_pin_highlight.visible = false
	_wiper_position = get_default_wiper_position()
	_temperature_c = get_default_temperature_c()
	_distance_cm = get_default_distance_cm()
	if is_perfboard():
		_solder = SolderData.new(data)
	set_selected(false)


func setup_simulation_visuals(sim_nodes: Dictionary) -> void:
	_led_bulb_material = sim_nodes.get("led_bulb_material", null) as StandardMaterial3D
	_led_light = sim_nodes.get("led_light", null) as OmniLight3D
	if sim_nodes.has("led_base_color") and sim_nodes["led_base_color"] is Color:
		_led_base_color = sim_nodes["led_base_color"] as Color
	elif component_data != null:
		_led_base_color = component_data.get_sim_color("color", Color(1.0, 0.16, 0.16))
	_button_cap = sim_nodes.get("button_cap", null) as MeshInstance3D
	_button_cap_material = sim_nodes.get("button_cap_material", null) as StandardMaterial3D
	_button_cap_rest_y_mm = float(sim_nodes.get("button_cap_rest_y_mm", 0.0))
	_power_indicator_material = sim_nodes.get("power_indicator_material", null) as StandardMaterial3D
	_pot_knob = sim_nodes.get("pot_knob", null) as MeshInstance3D
	_buzzer_tone = sim_nodes.get("buzzer_tone", null) as PiezoTonePlayer
	_buzzer_ring_material = sim_nodes.get("buzzer_ring_material", null) as StandardMaterial3D
	_oled_screen = sim_nodes.get("oled_screen", null) as OledScreen
	_servo_horn_pivot = sim_nodes.get("servo_horn_pivot", null) as Node3D
	_apply_knob_rotation()
	reset_simulation_visuals()


func get_sim_type() -> String:
	return component_data.get_sim_type() if component_data != null else ""


func is_interactive_button() -> bool:
	return not is_ghost and get_sim_type() == "button"


func is_led() -> bool:
	return not is_ghost and get_sim_type() == "led"


func is_rgb_led() -> bool:
	return not is_ghost and get_sim_type() == "rgb_led"


func is_potentiometer() -> bool:
	return not is_ghost and get_sim_type() == "potentiometer"


func is_buzzer() -> bool:
	return not is_ghost and get_sim_type() == "buzzer"


func is_oled() -> bool:
	return not is_ghost and get_sim_type() == "oled_ssd1306"


func is_temperature_sensor() -> bool:
	return not is_ghost and get_sim_type() == "ds18b20"


func is_distance_sensor() -> bool:
	return not is_ghost and get_sim_type() == "hcsr04"


func is_servo() -> bool:
	return not is_ghost and get_sim_type() == "servo"


func is_perfboard() -> bool:
	return not is_ghost and component_data != null and component_data.has_perfboard_grid()


func is_breadboard() -> bool:
	return not is_ghost and component_data != null and component_data.has_breadboard_grid()


## True for boards whose pads or holes are picked mathematically instead of with pin colliders.
func has_pin_grid() -> bool:
	return is_perfboard() or is_breadboard()


## True for boards that can hold a sketch (ESP32, STM32), false for power supplies and other parts.
func is_mcu_board() -> bool:
	return not is_ghost and component_data != null and component_data.is_mcu_board()


func get_firmware_code() -> String:
	return _firmware_code


func set_firmware_code(code: String) -> void:
	if not is_mcu_board() or code == _firmware_code:
		return
	_firmware_code = code
	firmware_code_changed.emit(code)


func is_board_flipped() -> bool:
	return _board_flipped


## Lifts the perfboard and turns its solder side up, or puts it back to rest. Only the visuals, body
## collider and pads move: get_position_mm() / get_rotation_deg() keep the resting bench pose.
## is_board_flipped() changes at once and the board turns over in BOARD_FLIP_SEC, starting from
## wherever it is now. With `instant`, or without a display, it is there at once.
## Returns true when the state changed. Callers that own wires or probes must refresh them on
## board_pose_changed, see WorkbenchInteraction.
func set_board_flipped(flipped: bool, instant: bool = false) -> bool:
	if not is_perfboard():
		return false
	var changed: bool = _board_flipped != flipped
	if not changed and not (instant and is_flip_animating()):
		return false
	_board_flipped = flipped
	if _flip_tween != null:
		_flip_tween.kill()
		_flip_tween = null
	var target: float = 1.0 if flipped else 0.0
	if instant or not _can_animate() or is_equal_approx(_flip_progress, target):
		_set_flip_progress(target)
		return changed
	_flip_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_flip_tween.tween_method(
		_set_flip_progress, _flip_progress, target, BOARD_FLIP_SEC * absf(target - _flip_progress)
	)
	return true


func is_flip_animating() -> bool:
	return _flip_tween != null and _flip_tween.is_running()


## Lets a part that was just placed by hand drop the last few millimeters. Only its visuals move.
func play_place_animation() -> void:
	if is_ghost or not _can_animate():
		return
	if _place_tween != null:
		_place_tween.kill()
	_set_place_progress(0.0)
	_place_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_place_tween.tween_method(_set_place_progress, 0.0, 1.0, PLACE_SEC)


func is_place_animating() -> bool:
	return _place_tween != null and _place_tween.is_running()


func _can_animate() -> bool:
	return is_inside_tree() and (animate_headless or DisplayServer.get_name() != "headless")


func _set_place_progress(progress: float) -> void:
	_place_progress = progress
	_update_visual_root()


## The flip and the placement both move VisualRoot, so its transform is always built from the two.
func _update_visual_root() -> void:
	var pose: Transform3D = _get_board_pose()
	if _place_progress < 1.0:
		pose = Transform3D(
			Basis.from_scale(Vector3.ONE * lerpf(PLACE_START_SCALE, 1.0, _place_progress)),
			Units.mm_v3(0.0, PLACE_DROP_MM * (1.0 - _place_progress), 0.0)
		) * pose
	(get_node("VisualRoot") as Node3D).transform = pose


func _set_flip_progress(progress: float) -> void:
	_flip_progress = progress
	var pose: Transform3D = _get_board_pose()
	_update_visual_root()
	(get_node("SelectionOutline") as Node3D).transform = pose
	var body: Node3D = get_node("CollisionBody") as Node3D
	body.transform = pose * Transform3D(
		Basis.IDENTITY, Units.mm_v3(0.0, component_data.dimensions_mm.y * 0.5, 0.0)
	)
	if body.is_inside_tree():
		# Tell the physics server now, so ray queries in this same frame see the new pose
		body.force_update_transform()
	if has_pin(_hovered_pin_id):
		_place_pin_highlight(_hovered_pin_id)
	board_pose_changed.emit()


## Board space (as in the component JSON) to instance space, in Godot units. In the middle of a flip
## the board rises a little extra, just enough to keep its lower edge off the bench.
func _get_board_pose() -> Transform3D:
	var thickness_mm: float = component_data.dimensions_mm.y
	if _flip_progress <= 0.0:
		return Transform3D.IDENTITY
	if _flip_progress >= 1.0:
		return Transform3D(
			BOARD_FLIP_BASIS, Units.mm_v3(0.0, BOARD_FLIP_LIFT_MM + thickness_mm, 0.0)
		)
	var angle: float = PI * _flip_progress
	var extra_mm: float = maxf(component_data.dimensions_mm.z * 0.5 - BOARD_FLIP_LIFT_MM / PI, 0.0)
	var center_mm := Vector3(
		0.0,
		thickness_mm * 0.5 + BOARD_FLIP_LIFT_MM * _flip_progress + extra_mm * sin(angle),
		0.0
	)
	var turn := Basis(Vector3.RIGHT, angle)
	return Transform3D(
		turn, Units.mm_vec(center_mm - turn * Vector3(0.0, thickness_mm * 0.5, 0.0))
	)


## Like pick_grid_pin(), but only for perfboards: the Solder tool ignores breadboards.
func pick_perfboard_pad(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	return pick_grid_pin(ray_origin_units, ray_dir) if is_perfboard() else { "hit": false }


## Finds the perfboard pad or breadboard hole under a world-space ray without any physics: the ray is
## intersected with the board face that currently points up, and the hit point is rounded to the
## nearest grid cell.
## Returns { "hit", "pin_id", "pin_type", "distance" (Godot units), "pos_mm" }.
func pick_grid_pin(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	var face: Dictionary = _intersect_board_face(ray_origin_units, ray_dir)
	if not bool(face["hit"]):
		return face
	var board_mm: Vector3 = face["board_mm"]
	var pin_id: String = component_data.find_grid_pin_at_mm(board_mm.x, board_mm.z)
	if pin_id.is_empty():
		return { "hit": false }
	var distance: float = face["distance"]
	return {
		"hit": true,
		"pin_id": pin_id,
		"pin_type": String(component_data.get_pin(pin_id)["type"]),
		"distance": distance,
		"pos_mm": Units.to_mm_v3(ray_origin_units + ray_dir.normalized() * distance),
	}


## Finds the solder bridge under a world-space ray. Bridges are only on the solder side, so nothing
## is found while the top side is up. Returns { "hit", "pads" ([pad, pad]), "distance" }.
func pick_solder_bridge(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	if not _board_flipped:
		return { "hit": false }
	var face: Dictionary = _intersect_board_face(ray_origin_units, ray_dir)
	if not bool(face["hit"]):
		return face
	var board_mm: Vector3 = face["board_mm"]
	var pads: PackedStringArray = _solder.find_bridge_at_mm(board_mm.x, board_mm.z)
	return { "hit": not pads.is_empty(), "pads": pads, "distance": face["distance"] }


## Where a world-space ray meets the face that points up, as { "hit", "board_mm", "distance" }.
func _intersect_board_face(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	if not has_pin_grid() or not is_inside_tree():
		return { "hit": false }
	var to_board: Transform3D = (global_transform * _get_board_pose()).affine_inverse()
	var origin: Vector3 = to_board * ray_origin_units
	var dir: Vector3 = to_board.basis * ray_dir.normalized()
	var face_sign: float = -1.0 if _board_flipped else 1.0
	if dir.y * face_sign > -0.0001:
		return { "hit": false }
	var face_y: float = 0.0 if _board_flipped else Units.mm(component_data.dimensions_mm.y)
	var distance: float = (face_y - origin.y) / dir.y
	if distance < 0.0:
		return { "hit": false }
	return {
		"hit": true, "board_mm": Units.to_mm_v3(origin + dir * distance), "distance": distance,
	}


## Solder on this perfboard, or null for any other part. Call refresh_solder() after changing it.
func get_solder() -> SolderData:
	return _solder


## ID-only copy of the solder for Undo, Duplicate and restore. Empty for any other part.
func get_solder_snapshot() -> Dictionary:
	return _solder.get_snapshot() if _solder != null else {}


func apply_solder_snapshot(snapshot: Dictionary) -> void:
	if _solder != null:
		_solder.apply_snapshot(snapshot)
		refresh_solder()


## Groups of pins joined with zero resistance inside this part: its declared internal_nets plus the
## current solder bridges. A chain of bridges is several groups that share pads.
func get_joined_pin_groups() -> Array[PackedStringArray]:
	var groups: Array[PackedStringArray] = []
	if component_data != null:
		groups.append_array(component_data.internal_nets)
	if _solder != null:
		groups.append_array(_solder.get_bridges())
	return groups


## True when a wire plugged into this pin touches its metal. Perfboard holes have no spring clips, so
## a wire only makes contact once the pad is soldered. Every other part always makes contact.
func has_pin_contact(pin_id: String) -> bool:
	return _solder == null or _solder.is_pad_soldered(pin_id)


## Redraws the solder meshes. They are created the first time they are needed.
func refresh_solder() -> void:
	if _solder != null and (_solder_visuals != null or not _solder.is_empty()):
		_ensure_solder_visuals().refresh()


func get_solder_visuals() -> SolderVisuals:
	return _solder_visuals


## Solder tool preview on the face that points up, see SolderVisuals.show_preview(). It replaces the
## pin halo, which would cover the solder.
func show_solder_preview(from_pad: String, to_pad: String) -> void:
	if _solder == null:
		return
	_ensure_solder_visuals().show_preview(from_pad, to_pad, _board_flipped)
	_pin_highlight.visible = false


## Smoke over pads that were just soldered by hand.
func show_solder_smoke(pads: PackedStringArray) -> void:
	if _solder != null:
		_ensure_solder_visuals().spawn_smoke(pads, _board_flipped)


func clear_solder_preview() -> void:
	if _solder_visuals != null:
		_solder_visuals.clear_preview()


func _ensure_solder_visuals() -> SolderVisuals:
	if _solder_visuals == null:
		_solder_visuals = SolderVisuals.create(component_data, _solder)
		# VisualRoot carries the flip, so solder turns over with the board
		get_node("VisualRoot").add_child(_solder_visuals)
	return _solder_visuals


func get_default_wiper_position() -> float:
	if component_data == null:
		return DEFAULT_WIPER_POSITION
	return clampf(
		component_data.get_sim_float("default_position", DEFAULT_WIPER_POSITION), 0.0, 1.0
	)


## Wiper travel from 0.0 (at PIN_1) to 1.0 (at PIN_3).
func get_wiper_position() -> float:
	return _wiper_position


func set_wiper_position(wiper_position: float) -> void:
	if not is_potentiometer() or not is_finite(wiper_position):
		return
	_wiper_position = clampf(wiper_position, 0.0, 1.0)
	_apply_knob_rotation()


func get_default_temperature_c() -> float:
	if component_data == null:
		return ComponentData.DS18B20_DEFAULT_TEMP_C
	return component_data.get_sim_float("default_temp_c", ComponentData.DS18B20_DEFAULT_TEMP_C)


## x = lowest, y = highest temperature the sensor can be set to, in degrees Celsius.
func get_temperature_range_c() -> Vector2:
	if component_data == null:
		return Vector2(ComponentData.DS18B20_MIN_TEMP_C, ComponentData.DS18B20_MAX_TEMP_C)
	return Vector2(
		component_data.get_sim_float("min_temp_c", ComponentData.DS18B20_MIN_TEMP_C),
		component_data.get_sim_float("max_temp_c", ComponentData.DS18B20_MAX_TEMP_C)
	)


func get_temperature_c() -> float:
	return _temperature_c


## Limited to the range of the sensor. Ignored on every other part.
func set_temperature_c(temperature_c: float) -> void:
	if not is_temperature_sensor() or not is_finite(temperature_c):
		return
	var limits: Vector2 = get_temperature_range_c()
	var limited: float = clampf(temperature_c, limits.x, limits.y)
	if limited == _temperature_c:
		return
	_temperature_c = limited
	temperature_changed.emit(limited)


func get_default_distance_cm() -> float:
	if component_data == null:
		return ComponentData.HCSR04_DEFAULT_DISTANCE_CM
	return component_data.get_sim_float("default_distance_cm", ComponentData.HCSR04_DEFAULT_DISTANCE_CM)


## x = nearest, y = farthest distance the sensor can be set to, in centimeters.
func get_distance_range_cm() -> Vector2:
	if component_data == null:
		return Vector2(ComponentData.HCSR04_MIN_DISTANCE_CM, ComponentData.HCSR04_MAX_DISTANCE_CM)
	return Vector2(
		component_data.get_sim_float("min_distance_cm", ComponentData.HCSR04_MIN_DISTANCE_CM),
		component_data.get_sim_float("max_distance_cm", ComponentData.HCSR04_MAX_DISTANCE_CM)
	)


func get_distance_cm() -> float:
	return _distance_cm


## Limited to the range of the sensor. Ignored on every other part.
func set_distance_cm(distance_cm: float) -> void:
	if not is_distance_sensor() or not is_finite(distance_cm):
		return
	var limits: Vector2 = get_distance_range_cm()
	var limited: float = clampf(distance_cm, limits.x, limits.y)
	if limited == _distance_cm:
		return
	_distance_cm = limited
	distance_changed.emit(limited)


## Knob dial angle: -135 deg at position 0.0, 0 deg at 0.5, +135 deg at 1.0 (clockwise from above).
func get_knob_angle_deg() -> float:
	return (_wiper_position - 0.5) * POT_KNOB_SWEEP_DEG


func get_pot_knob_mesh() -> MeshInstance3D:
	return _pot_knob


func _apply_knob_rotation() -> void:
	if _pot_knob != null and is_instance_valid(_pot_knob):
		# Positive Y rotation is counter-clockwise from above, so a clockwise dial angle is negated.
		_pot_knob.rotation = Vector3(0.0, -deg_to_rad(get_knob_angle_deg()), 0.0)


## Drives the RGB LED. Each intensity component (x = R, y = G, z = B) is 0.0-1.0 brightness;
## active channels are summed into one emissive color and one OmniLight3D color.
func set_rgb_led_state(intensities: Vector3, overcurrent: bool = false) -> void:
	_rgb_intensities = (
		Vector3.ZERO if is_ghost else intensities.clamp(Vector3.ZERO, Vector3.ONE)
	)
	var peak: float = maxf(_rgb_intensities.x, maxf(_rgb_intensities.y, _rgb_intensities.z))
	_led_lit = peak > 0.0
	_led_overcurrent = _led_lit and overcurrent

	# Hue is carried by the color and overall brightness by the energy multiplier.
	var hue: Color = get_rgb_mixed_color()
	if _led_lit:
		hue = Color(hue.r / peak, hue.g / peak, hue.b / peak)

	if _led_bulb_material != null:
		_led_bulb_material.emission_enabled = _led_lit
		if _led_lit:
			var tint: Color = hue.lightened(0.18)
			_led_bulb_material.albedo_color = Color(tint.r, tint.g, tint.b, RGB_LED_LIT_ALPHA)
			_led_bulb_material.emission = hue
			_led_bulb_material.emission_energy_multiplier = peak * (
				LED_OVERCURRENT_EMISSION_ENERGY if _led_overcurrent else LED_EMISSION_ENERGY
			)
		else:
			_led_bulb_material.albedo_color = RGB_LED_OFF_COLOR
			_led_bulb_material.emission = Color.BLACK
			_led_bulb_material.emission_energy_multiplier = 0.0

	if _led_light != null and is_instance_valid(_led_light):
		_led_light.visible = _led_lit
		if _led_lit:
			_led_light.light_color = hue
			_led_light.light_energy = peak * (
				LED_OVERCURRENT_LIGHT_ENERGY if _led_overcurrent else LED_LIGHT_ENERGY
			)
			_led_light.omni_range = Units.mm(
				LED_OVERCURRENT_LIGHT_RANGE_MM if _led_overcurrent else LED_LIGHT_RANGE_MM
			)


func get_rgb_intensities() -> Vector3:
	return _rgb_intensities


## Additive blend of the R, G and B channels at their current intensities.
func get_rgb_mixed_color() -> Color:
	var mixed := Color(0.0, 0.0, 0.0)
	var weights: Dictionary = {
		"R": _rgb_intensities.x, "G": _rgb_intensities.y, "B": _rgb_intensities.z,
	}
	for channel: String in RGB_CHANNEL_COLORS:
		mixed += (RGB_CHANNEL_COLORS[channel] as Color) * float(weights[channel])
	return Color(minf(mixed.r, 1.0), minf(mixed.g, 1.0), minf(mixed.b, 1.0))


## `brightness` (0.0-1.0) scales glow and light energy of a normally lit LED.
func set_led_state(
	lit: bool,
	overcurrent: bool = false,
	custom_color: Variant = null,
	brightness: float = 1.0
) -> void:
	var level: float = clampf(brightness, 0.0, 1.0)
	var active_lit: bool = lit and not is_ghost
	_led_lit = active_lit
	_led_overcurrent = active_lit and overcurrent

	var base_col: Color = _led_base_color
	if custom_color is Color:
		base_col = custom_color as Color
	elif component_data != null:
		base_col = component_data.get_sim_color("color", _led_base_color)

	if _led_bulb_material != null:
		if not active_lit:
			_led_bulb_material.albedo_color = base_col.darkened(0.45)
			_led_bulb_material.emission_enabled = false
			_led_bulb_material.emission = Color.BLACK
			_led_bulb_material.emission_energy_multiplier = 0.0
		elif _led_overcurrent:
			var overload_col: Color = base_col.lerp(LED_OVERLOAD_TINT, 0.55)
			_led_bulb_material.albedo_color = overload_col.lightened(0.25)
			_led_bulb_material.emission_enabled = true
			_led_bulb_material.emission = overload_col
			_led_bulb_material.emission_energy_multiplier = LED_OVERCURRENT_EMISSION_ENERGY
		else:
			_led_bulb_material.albedo_color = base_col.lightened(0.18)
			_led_bulb_material.emission_enabled = true
			_led_bulb_material.emission = base_col
			_led_bulb_material.emission_energy_multiplier = LED_EMISSION_ENERGY * level

	if _led_light != null and is_instance_valid(_led_light):
		if not active_lit:
			_led_light.visible = false
		elif _led_overcurrent:
			var overload_col: Color = base_col.lerp(LED_OVERLOAD_TINT, 0.55)
			_led_light.light_color = overload_col
			_led_light.light_energy = LED_OVERCURRENT_LIGHT_ENERGY
			_led_light.omni_range = Units.mm(LED_OVERCURRENT_LIGHT_RANGE_MM)
			_led_light.visible = true
		else:
			_led_light.light_color = base_col
			_led_light.light_energy = LED_LIGHT_ENERGY * level
			_led_light.omni_range = Units.mm(LED_LIGHT_RANGE_MM)
			_led_light.visible = true


func is_led_lit() -> bool:
	return _led_lit


func is_led_overcurrent() -> bool:
	return _led_overcurrent


func get_led_light() -> OmniLight3D:
	return _led_light


func get_led_bulb_material() -> StandardMaterial3D:
	return _led_bulb_material


func set_button_pressed(pressed: bool) -> void:
	_button_pressed = pressed and not is_ghost
	if _button_cap != null and is_instance_valid(_button_cap):
		var target_y_mm: float = (
			_button_cap_rest_y_mm - BUTTON_PRESS_TRAVEL_MM
			if _button_pressed
			else _button_cap_rest_y_mm
		)
		_button_cap.position.y = Units.mm(target_y_mm)
	if _button_cap_material != null:
		if _button_pressed:
			_button_cap_material.albedo_color = BUTTON_CAP_PRESSED_COLOR
			_button_cap_material.emission_enabled = true
			_button_cap_material.emission = Color(0.18, 0.85, 0.58)
			_button_cap_material.emission_energy_multiplier = 0.7
		else:
			_button_cap_material.albedo_color = BUTTON_CAP_RELEASED_COLOR
			_button_cap_material.emission_enabled = false
			_button_cap_material.emission = Color.BLACK
			_button_cap_material.emission_energy_multiplier = 0.0


func is_button_pressed() -> bool:
	return _button_pressed


func get_button_cap_mesh() -> MeshInstance3D:
	return _button_cap


func get_button_cap_rest_y_mm() -> float:
	return _button_cap_rest_y_mm


func set_power_indicator_active(active: bool, shorted: bool = false) -> void:
	if _power_indicator_material == null:
		return
	if not active or is_ghost:
		_power_indicator_material.albedo_color = Color(0.18, 0.28, 0.22)
		_power_indicator_material.emission_enabled = false
		_power_indicator_material.emission = Color.BLACK
		_power_indicator_material.emission_energy_multiplier = 0.0
	elif shorted:
		var red_col := Color(1.0, 0.20, 0.18)
		_power_indicator_material.albedo_color = red_col
		_power_indicator_material.emission_enabled = true
		_power_indicator_material.emission = red_col
		_power_indicator_material.emission_energy_multiplier = 3.5
	else:
		var green_col := Color(0.18, 0.92, 0.45)
		_power_indicator_material.albedo_color = green_col
		_power_indicator_material.emission_enabled = true
		_power_indicator_material.emission = green_col
		_power_indicator_material.emission_energy_multiplier = 2.6


## Sounds or silences the buzzer and lights its ring. When headless only the state changes.
func set_buzzer_active(active: bool) -> void:
	_buzzer_active = active and is_buzzer()
	if _buzzer_ring_material != null:
		_buzzer_ring_material.albedo_color = (
			BUZZER_RING_ACTIVE_COLOR if _buzzer_active else BUZZER_RING_IDLE_COLOR
		)
		_buzzer_ring_material.emission_enabled = _buzzer_active
		_buzzer_ring_material.emission = (
			BUZZER_RING_ACTIVE_COLOR if _buzzer_active else Color.BLACK
		)
		_buzzer_ring_material.emission_energy_multiplier = (
			BUZZER_RING_EMISSION_ENERGY if _buzzer_active else 0.0
		)
	if _buzzer_tone != null:
		_buzzer_tone.set_sounding(_buzzer_active)


func is_buzzer_active() -> bool:
	return _buzzer_active


func get_buzzer_tone_player() -> PiezoTonePlayer:
	return _buzzer_tone


## Turns the OLED on, or off (dark panel, no text). It shows `firmware_lines` and the pixels of
## `firmware_frame` (see OledScreen.set_content()) when a sketch draws on it, else live telemetry.
func set_oled_state(
	powered: bool,
	vcc_v: float = 0.0,
	i2c_connected: bool = false,
	firmware_lines: PackedStringArray = PackedStringArray(),
	firmware_frame: PackedByteArray = PackedByteArray()
) -> void:
	if _oled_screen == null:
		return
	var lines := PackedStringArray()
	var frame := PackedByteArray()
	if powered and not firmware_lines.is_empty():
		lines = firmware_lines
		frame = firmware_frame
	elif powered:
		lines.append(OLED_TITLE_TEXT)
		lines.append("VCC: %.1fV" % vcc_v)
		lines.append(OLED_I2C_CONNECTED_TEXT if i2c_connected else OLED_I2C_IDLE_TEXT)
	_oled_screen.set_content(lines, frame)


func is_oled_powered() -> bool:
	return _oled_screen != null and _oled_screen.is_on()


## Text currently shown on the OLED, top to bottom. Empty while the screen is off.
func get_oled_display_lines() -> PackedStringArray:
	return _oled_screen.get_lines() if _oled_screen != null else PackedStringArray()


func get_oled_screen() -> OledScreen:
	return _oled_screen


func get_default_servo_angle_deg() -> float:
	if component_data == null:
		return ComponentData.SERVO_DEFAULT_ANGLE_DEG
	return component_data.get_sim_float("default_angle_deg", ComponentData.SERVO_DEFAULT_ANGLE_DEG)


func get_servo_angle_deg() -> float:
	return _servo_angle_deg


## Turns the horn, limited to 0-180 degrees. Ignored on every other part.
func set_servo_angle_deg(angle_deg: float) -> void:
	if not is_servo() or not is_finite(angle_deg):
		return
	_servo_angle_deg = clampf(
		angle_deg, ComponentData.SERVO_MIN_ANGLE_DEG, ComponentData.SERVO_MAX_ANGLE_DEG
	)
	if _servo_horn_pivot != null:
		# The arm is modeled at 90 degrees, pointing to the rear (-Z). Larger angles turn it
		# counter-clockwise seen from above: 0 = right (+X), 180 = left (-X).
		_servo_horn_pivot.rotation = Vector3(
			0.0, deg_to_rad(_servo_angle_deg - ComponentData.SERVO_DEFAULT_ANGLE_DEG), 0.0
		)


func get_servo_horn_pivot() -> Node3D:
	return _servo_horn_pivot


## Supply of the servo as the simulation sees it. The horn stays where it is when power is lost.
func set_servo_power(powered: bool, vcc_v: float = 0.0) -> void:
	_servo_powered = powered and is_servo()
	_servo_vcc_v = vcc_v if _servo_powered else 0.0


func is_servo_powered() -> bool:
	return _servo_powered


func get_servo_vcc_v() -> float:
	return _servo_vcc_v


## Returns live visuals to their unpowered look and the servo horn to its resting angle. The
## potentiometer wiper and what the sensors measure stay.
func reset_simulation_visuals() -> void:
	if is_rgb_led():
		set_rgb_led_state(Vector3.ZERO)
	else:
		set_led_state(false, false)
	set_button_pressed(false)
	set_power_indicator_active(false, false)
	set_buzzer_active(false)
	set_oled_state(false)
	set_servo_power(false)
	set_servo_angle_deg(get_default_servo_angle_deg())


func set_selected(selected: bool) -> void:
	is_selected = selected and not is_ghost
	if _selection_outline != null:
		_selection_outline.visible = is_selected


func set_hovered_pin(pin_id: String) -> void:
	if not has_pin(pin_id):
		_hovered_pin_id = ""
		if _pin_highlight != null:
			_pin_highlight.visible = false
		return

	_hovered_pin_id = pin_id
	if _pin_highlight != null:
		_place_pin_highlight(pin_id)
		_pin_highlight.visible = true


func _place_pin_highlight(pin_id: String) -> void:
	if _pin_highlight == null:
		return
	var collider: StaticBody3D = get_pin_collider(pin_id)
	_pin_highlight.position = (
		collider.position if collider != null else Units.mm_vec(_get_pin_local_mm(pin_id))
	)


func clear_hovered_pin() -> void:
	set_hovered_pin("")


func get_hovered_pin_id() -> String:
	return _hovered_pin_id


## True when wires and probes can attach to this pin (pin collider, perfboard pad or breadboard hole).
func has_pin(pin_id: String) -> bool:
	if has_pin_grid():
		return not component_data.get_pin(pin_id).is_empty()
	return not is_ghost and get_pin_collider(pin_id) != null


func get_pin_collider(pin_id: String) -> StaticBody3D:
	if not _pin_colliders.has(pin_id):
		return null
	var body: StaticBody3D = _pin_colliders[pin_id] as StaticBody3D
	if body != null and is_instance_valid(body):
		return body
	return null


func get_pin_colliders() -> Array[StaticBody3D]:
	var result: Array[StaticBody3D] = []
	for body_var: Variant in _pin_colliders.values():
		if body_var is StaticBody3D and is_instance_valid(body_var):
			result.append(body_var as StaticBody3D)
	return result


func get_pin_collider_world_position_mm(pin_id: String) -> Vector3:
	var collider: StaticBody3D = get_pin_collider(pin_id)
	if collider == null:
		return get_pin_world_position_mm(pin_id)
	if collider.is_inside_tree():
		return Units.to_mm_v3(collider.global_position)
	var local_mm: Vector3 = Units.to_mm_v3(collider.position)
	var rotated_mm: Vector3 = local_mm.rotated(Vector3.UP, deg_to_rad(get_rotation_deg()))
	return get_position_mm() + rotated_mm


func set_ghost_valid(valid: bool) -> void:
	if _ghost_material != null:
		_ghost_material.albedo_color = GHOST_COLOR_VALID if valid else GHOST_COLOR_INVALID


func rotate_90(steps: int = 1) -> void:
	var rem: float = fposmod(_rotation_y_deg, 90.0)
	if rem < 0.001 or absf(rem - 90.0) < 0.001:
		set_rotation_step_90(rotation_step_90 + steps)
	else:
		set_rotation_deg(_rotation_y_deg + float(steps) * 90.0)


func set_rotation_step_90(step: int) -> void:
	rotation_step_90 = posmod(step, 4)
	_rotation_y_deg = float(rotation_step_90) * 90.0
	rotation = Vector3(0.0, deg_to_rad(_rotation_y_deg), 0.0)


func set_rotation_deg(deg: float) -> void:
	var normalized: float = fposmod(deg, 360.0)
	if is_equal_approx(normalized, 360.0) or is_zero_approx(normalized):
		normalized = 0.0
	_rotation_y_deg = normalized
	rotation_step_90 = posmod(int(round(_rotation_y_deg / 90.0)), 4)
	rotation = Vector3(0.0, deg_to_rad(_rotation_y_deg), 0.0)


func get_rotation_deg() -> float:
	return _rotation_y_deg


func set_position_mm(pos_mm: Vector3) -> void:
	position = Units.mm_vec(pos_mm)


func get_position_mm() -> Vector3:
	return Units.to_mm_v3(position)


## Returns the component's horizontal (X, Z) footprint in mm accounting for Y rotation.
func get_footprint_mm() -> Vector2:
	if component_data == null:
		return Vector2.ZERO
	var dims: Vector3 = component_data.dimensions_mm
	var rem: float = fposmod(_rotation_y_deg, 90.0)
	if rem < 0.001 or absf(rem - 90.0) < 0.001:
		if rotation_step_90 % 2 == 1:
			return Vector2(dims.z, dims.x)
		return Vector2(dims.x, dims.z)
	var theta: float = deg_to_rad(_rotation_y_deg)
	var c: float = absf(cos(theta))
	var s: float = absf(sin(theta))
	return Vector2(dims.x * c + dims.z * s, dims.x * s + dims.z * c)


## Returns the axis-aligned bounding box of this component in Godot world units.
func get_world_aabb() -> AABB:
	if component_data == null:
		return AABB(global_position, Vector3.ZERO)
	var fp_mm: Vector2 = get_footprint_mm()
	var height_mm: float = component_data.dimensions_mm.y
	var size_units: Vector3 = Units.mm_v3(fp_mm.x, height_mm, fp_mm.y)
	var lift_mm: float = BOARD_FLIP_LIFT_MM if _board_flipped else 0.0
	var origin_units := Vector3(
		global_position.x - size_units.x * 0.5,
		global_position.y + Units.mm(lift_mm),
		global_position.z - size_units.z * 0.5
	)
	return AABB(origin_units, size_units)


## Returns a pin's world-space position in mm, accounting for placement position and Y rotation.
func get_pin_world_position_mm(pin_id: String) -> Vector3:
	if component_data == null or component_data.get_pin(pin_id).is_empty():
		return get_position_mm()
	var rotated_mm: Vector3 = _get_pin_local_mm(pin_id).rotated(
		Vector3.UP, deg_to_rad(get_rotation_deg())
	)
	return get_position_mm() + rotated_mm


## Pin position relative to the instance origin in mm. A perfboard pad is a plated through-hole, so
## it is reported on whichever face points up. During a flip it slides through the hole.
func _get_pin_local_mm(pin_id: String) -> Vector3:
	var local_mm: Vector3 = component_data.get_pin(pin_id)["pos_mm"] as Vector3
	if _flip_progress <= 0.0:
		return local_mm
	local_mm.y *= 1.0 - _flip_progress
	return Units.to_mm_v3(_get_board_pose() * Units.mm_vec(local_mm))
