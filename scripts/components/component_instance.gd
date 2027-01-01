class_name ComponentInstance
extends Node3D
## Runtime 3D instance of an electronic component on the workbench (or placement ghost).
## Local origin is bottom-center (Y = 0 sits flush on workbench or ESD mat).
## All external positions and dimensions are exposed in millimeters (mm) via Units.
## What the part does is up to its ComponentBehavior, see get_behavior(). The methods below that only
## one kind of part has pass on to it and are harmless on every other part.

signal firmware_code_changed(code: String)
## An extra tab of the sketch was added, removed, renamed or edited.
signal firmware_tabs_changed
## A sketch wrote to the EEPROM of this board, or it was cleared.
signal eeprom_changed
## The sketch of this board was measured, or it was changed since then.
signal memory_usage_changed
signal temperature_changed(temperature_c: float)
signal distance_changed(distance_cm: float)
## The pads moved: emitted on every step of a board flip.
signal board_pose_changed

const GHOST_COLOR_VALID := Color(0.22, 0.78, 1.0, 0.48)
const GHOST_COLOR_INVALID := Color(0.95, 0.25, 0.25, 0.48)
const BUTTON_PRESS_TRAVEL_MM: float = ButtonBehavior.PRESS_TRAVEL_MM
const BUTTON_CAP_RELEASED_COLOR: Color = ButtonBehavior.CAP_RELEASED_COLOR
const LED_LIGHT_RANGE_MM: float = LightBehavior.LIGHT_RANGE_MM
const LED_EMISSION_ENERGY: float = LightBehavior.EMISSION_ENERGY
const LED_LIGHT_ENERGY: float = LightBehavior.LIGHT_ENERGY
const RGB_LED_OFF_COLOR: Color = RgbLedBehavior.OFF_COLOR
const BUZZER_RING_IDLE_COLOR: Color = BuzzerBehavior.RING_IDLE_COLOR
const BOARD_FLIP_LIFT_MM: float = PerfboardBehavior.FLIP_LIFT_MM
const BOARD_FLIP_BASIS: Basis = PerfboardBehavior.FLIP_BASIS
const PLACE_SEC: float = 0.16
const PLACE_DROP_MM: float = 6.0
const PLACE_START_SCALE: float = 0.88
## The part touches the surface after this share of PLACE_SEC. The rest is for the squash, this deep.
const PLACE_TOUCH: float = 0.45
const PLACE_SQUASH: float = 0.16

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

var _behavior: ComponentBehavior = null

## The board this part is plugged into, and its pin ID -> hole ID map. Empty on the bench.
var _mount_host_id: String = ""
var _mount_holes: Dictionary = {}
var _leads: MountLeads = null
## What the part stands on at the bench, see BenchLegs, or null for a part that lies on it.
var _bench_legs: Node3D = null
## Height of the lowest thing above the board while the part is in its holes, 0.0 on the bench.
var _bottom_mm: float = 0.0
## A mounted part rides along while its board is lifted and turned over, and every part of an enclosure is
## drawn higher while it sits in the box: the node is drawn at _ride * its resting pose, plus the seat lift.
## _rest_position keeps the resting pose for everything that is saved. _riding is true while either one counts.
var _riding: bool = false
var _ride: Transform3D = Transform3D.IDENTITY
var _seat_lift_mm: float = 0.0
var _rest_position: Vector3 = Vector3.ZERO
var _host_flipped: bool = false
## Where the part is fixed to the enclosure, see PanelMount, and the pose it is drawn at while the box is shown. That
## pose counts instead of the ride and the seat lift.
var _panel_mount: Dictionary = PanelMount.NONE
var _on_panel: bool = false
var _panel_pose: Transform3D = Transform3D.IDENTITY

## 0.0 while a placed part is still above the bench, 1.0 when it has landed.
var _place_progress: float = 1.0
var _place_tween: Tween = null

## See show_heat().
var _heat: HeatEffects = null
var _heat_state: Dictionary = {}


func setup(
	data: ComponentData,
	inst_id: String,
	ghost: bool,
	glb_loaded: bool,
	selection_outline: Node3D,
	ghost_mat: StandardMaterial3D,
	pin_colliders: Dictionary = {},
	pin_highlight: MeshInstance3D = null,
	behavior: ComponentBehavior = null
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
	_behavior = behavior if behavior != null else ComponentBehaviors.create(data)
	_behavior.setup(self)
	_bench_legs = get_node("VisualRoot").find_child(BenchLegs.NODE_NAME, true, false) as Node3D
	if not ghost:
		_behavior.reset_visuals()
	set_selected(false)


## What this kind of part does. Null only before setup().
func get_behavior() -> ComponentBehavior:
	return _behavior


func get_sim_type() -> String:
	return component_data.get_sim_type() if component_data != null else ""


func is_interactive_button() -> bool:
	return not is_ghost and _behavior is ButtonBehavior


func is_led() -> bool:
	return not is_ghost and _behavior is LedBehavior


func is_rgb_led() -> bool:
	return not is_ghost and _behavior is RgbLedBehavior


func is_potentiometer() -> bool:
	return not is_ghost and _behavior is PotentiometerBehavior


func is_buzzer() -> bool:
	return not is_ghost and _behavior is BuzzerBehavior


func is_oled() -> bool:
	return not is_ghost and _behavior is OledBehavior


func is_temperature_sensor() -> bool:
	return not is_ghost and _behavior is TemperatureSensorBehavior


func is_distance_sensor() -> bool:
	return not is_ghost and _behavior is DistanceSensorBehavior


func is_joystick() -> bool:
	return not is_ghost and _behavior is JoystickBehavior


func is_ldr() -> bool:
	return not is_ghost and _behavior is LdrBehavior


func is_pir() -> bool:
	return not is_ghost and _behavior is PirBehavior


func is_rotary_encoder() -> bool:
	return not is_ghost and _behavior is RotaryEncoderBehavior


func get_rotary_state() -> Dictionary:
	return (_behavior as RotaryEncoderBehavior).get_rotary_state() if is_rotary_encoder() else {}


func step_rotary(steps: int) -> bool:
	return (_behavior as RotaryEncoderBehavior).step_detents(steps) if is_rotary_encoder() else false


func set_rotary_sw_pressed(pressed: bool) -> bool:
	return (_behavior as RotaryEncoderBehavior).set_sw_pressed(pressed) if is_rotary_encoder() else false


func is_keypad_4x4() -> bool:
	return not is_ghost and _behavior is Keypad4x4Behavior


func is_dht22() -> bool:
	return not is_ghost and _behavior is Dht22Behavior


func get_dht22_state() -> Dictionary:
	return (_behavior as Dht22Behavior).get_dht22_state() if is_dht22() else {}


func get_humidity_pct() -> float:
	if is_dht22():
		return (_behavior as Dht22Behavior).get_humidity_pct()
	return Dht22Behavior.DEFAULT_HUMIDITY_PCT


func set_humidity_pct(hum_pct: float) -> void:
	if is_dht22():
		(_behavior as Dht22Behavior).set_humidity_pct(hum_pct)


func set_environment(temp_c: float, hum_pct: float) -> void:
	if is_dht22():
		(_behavior as Dht22Behavior).set_environment(temp_c, hum_pct)


func is_mpu6050() -> bool:
	return not is_ghost and _behavior is Mpu6050Behavior


func get_mpu6050_state() -> Dictionary:
	return (_behavior as Mpu6050Behavior).get_mpu6050_state() if is_mpu6050() else {}


func get_keypad_state() -> Dictionary:
	return (_behavior as Keypad4x4Behavior).get_keypad_state() if is_keypad_4x4() else {}


func press_keypad_key(key_label: String) -> bool:
	return (_behavior as Keypad4x4Behavior).press_key(key_label) if is_keypad_4x4() else false


func release_keypad_key(key_label: String = "") -> bool:
	return (_behavior as Keypad4x4Behavior).release_key(key_label) if is_keypad_4x4() else false


func tap_keypad_key(key_label: String, duration_sec: float = Keypad4x4Behavior.DEFAULT_TAP_SEC) -> bool:
	return (_behavior as Keypad4x4Behavior).tap_key(key_label, duration_sec) if is_keypad_4x4() else false


func is_dc_motor() -> bool:
	return not is_ghost and _behavior is DcMotorBehavior


## Turns per minute of a motor, without its direction. 0.0 for any other part.
func get_motor_rpm() -> float:
	return absf((_behavior as DcMotorBehavior).rpm) if is_dc_motor() else 0.0


## 1 while a motor turns clockwise, seen from the end of its shaft, -1 counter-clockwise, and 0 at rest or for any other part.
func get_motor_direction() -> int:
	return (_behavior as DcMotorBehavior).get_direction() if is_dc_motor() else 0


## Average volts of POS above NEG. Negative while the motor is wired the other way round.
func get_motor_voltage_v() -> float:
	return (_behavior as DcMotorBehavior).voltage_v if is_dc_motor() else 0.0


## Average current through a motor in either direction.
func get_motor_current_ma() -> float:
	return (_behavior as DcMotorBehavior).get_current_a() * DcMotorBehavior.MA_PER_A if is_dc_motor() else 0.0


func is_l298n_driver() -> bool:
	return not is_ghost and _behavior is L298nDriverBehavior


func is_uln2003_driver() -> bool:
	return not is_ghost and _behavior is Uln2003DriverBehavior


func is_stepper_28byj48() -> bool:
	return not is_ghost and _behavior is Stepper28byj48Behavior


func is_driver_powered() -> bool:
	if is_l298n_driver():
		return (_behavior as L298nDriverBehavior).is_driver_powered()
	if is_uln2003_driver():
		return (_behavior as Uln2003DriverBehavior).is_driver_powered()
	return false


func get_uln2003_channel_states() -> Array[bool]:
	return (_behavior as Uln2003DriverBehavior).get_uln2003_channel_states() if is_uln2003_driver() else ([false, false, false, false] as Array[bool])


func get_uln2003_state() -> Dictionary:
	return (_behavior as Uln2003DriverBehavior).get_uln2003_state() if is_uln2003_driver() else {}


func get_stepper_angle_deg() -> float:
	return (_behavior as Stepper28byj48Behavior).get_stepper_angle_deg() if is_stepper_28byj48() else 0.0


func get_stepper_total_angle_deg() -> float:
	return (_behavior as Stepper28byj48Behavior).get_stepper_total_angle_deg() if is_stepper_28byj48() else 0.0


## Signed rotor position in half-steps (4096 half-steps = 2048 full steps = 360.0 deg).
func get_stepper_step_count() -> int:
	return (_behavior as Stepper28byj48Behavior).get_stepper_step_count() if is_stepper_28byj48() else 0


func get_stepper_rpm() -> float:
	return (_behavior as Stepper28byj48Behavior).get_stepper_rpm() if is_stepper_28byj48() else 0.0


func get_stepper_direction() -> int:
	return (_behavior as Stepper28byj48Behavior).get_stepper_direction() if is_stepper_28byj48() else 0


func get_stepper_coil_states() -> Array[bool]:
	return (_behavior as Stepper28byj48Behavior).get_stepper_coil_states() if is_stepper_28byj48() else ([false, false, false, false] as Array[bool])


func get_stepper_state() -> Dictionary:
	return (_behavior as Stepper28byj48Behavior).get_stepper_state() if is_stepper_28byj48() else {}


func get_driver_channel_state(channel: int) -> String:
	return (_behavior as L298nDriverBehavior).get_driver_channel_state(channel) if is_l298n_driver() else L298nDriverBehavior.MODE_OFF


func get_driver_channel_voltage_v(channel: int) -> float:
	return (_behavior as L298nDriverBehavior).get_driver_channel_voltage_v(channel) if is_l298n_driver() else 0.0


func get_driver_channel_current_ma(channel: int) -> float:
	return (_behavior as L298nDriverBehavior).get_driver_channel_current_ma(channel) if is_l298n_driver() else 0.0


func get_driver_channel_duty(channel: int) -> float:
	return (_behavior as L298nDriverBehavior).get_driver_channel_duty(channel) if is_l298n_driver() else 0.0


func get_driver_state() -> Dictionary:
	return (_behavior as L298nDriverBehavior).get_driver_state() if is_l298n_driver() else {}


## What every LED of an addressable strip or ring shows now, black while it has no supply. [] for any other part.
func get_ws2812b_colors() -> Array[Color]:
	if is_ghost or not _behavior is Ws2812bBehavior:
		return []
	return (_behavior as Ws2812bBehavior).get_colors()


## Live state of an 8x8 LED matrix (MAX7219): { "grid", "intensity_grid", "rows", "intensity", "shutdown",
## "powered", "vcc_v", "lit_count", "current_a" }. {} for any other part.
func get_matrix_state() -> Dictionary:
	if is_ghost or not _behavior is LedMatrixBehavior:
		return {}
	return (_behavior as LedMatrixBehavior).get_matrix_state()


## Live state of a 4-digit 7-segment TM1637 display: { "segments", "colon", "brightness", "display_on",
## "powered", "vcc_v", "lit_segments", "current_a" }. {} for any other part.
func get_tm1637_state() -> Dictionary:
	if is_ghost or not _behavior is Tm1637Behavior:
		return {}
	return (_behavior as Tm1637Behavior).get_tm1637_state()


func is_lcd_16x2() -> bool:
	return not is_ghost and _behavior is Lcd16x2Behavior


func is_tft_spi() -> bool:
	return not is_ghost and _behavior is TftSpiBehavior


## Live state of a 16x2 I2C character LCD: { "lines", "raw_rows", "backlight", "display_on", "address",
## "powered", "vcc_v", "cursor", "custom_chars", "current_a" }. {} for any other part.
func get_lcd_state() -> Dictionary:
	if not is_lcd_16x2():
		return {}
	return (_behavior as Lcd16x2Behavior).get_lcd_state()


func get_i2c_address() -> int:
	if is_lcd_16x2():
		return (_behavior as Lcd16x2Behavior).get_i2c_address()
	if is_mpu6050():
		return (_behavior as Mpu6050Behavior).resolve_active_i2c_address()
	if is_oled():
		return OledBehavior.DEFAULT_I2C_ADDRESS
	return 0


func set_i2c_address(addr: int) -> void:
	if is_lcd_16x2():
		(_behavior as Lcd16x2Behavior).set_i2c_address(addr)


## Live state of a 1.8" 160x128 color SPI TFT display: { "width", "height", "native_width", "native_height",
## "rotation", "inverted", "initialized", "powered", "backlight", "vcc_v", "current_a", "draw_count",
## "text_count", "texts", "upload_count", "get_pixel" }. {} for any other part.
func get_tft_state() -> Dictionary:
	if not is_tft_spi():
		return {}
	return (_behavior as TftSpiBehavior).get_tft_state()


## Segment "A" to "G" and "DP" of a 7-segment display -> { "brightness": 0.0 to 1.0, "current_a", "lit", "overcurrent" }.
## {} for any other part.
func get_segment_states() -> Dictionary:
	if is_ghost or not _behavior is SevenSegmentBehavior:
		return {}
	return (_behavior as SevenSegmentBehavior).states.duplicate(true)


func is_lab_supply() -> bool:
	return not is_ghost and _behavior is LabSupplyBehavior


## What the display of a bench power supply shows, see LabSupplyBehavior. {} for any other part.
func get_psu_display_state() -> Dictionary:
	return (_behavior as LabSupplyBehavior).get_psu_display_state() if is_lab_supply() else {}


## Live readings of a bench power supply: { "actual_voltage_v", "actual_current_a", "actual_power_w", "regulation_mode": "OFF",
## "CV" or "CC" }. {} for any other part.
func get_psu_telemetry() -> Dictionary:
	if not is_lab_supply():
		return {}
	var supply := _behavior as LabSupplyBehavior
	return {
		"actual_voltage_v": supply.actual_voltage_v, "actual_current_a": supply.actual_current_a,
		"actual_power_w": supply.actual_power_w, "regulation_mode": supply.regulation_mode,
	}


func is_servo() -> bool:
	return not is_ghost and _behavior is ServoBehavior


func is_perfboard() -> bool:
	return not is_ghost and _behavior is PerfboardBehavior


func is_breadboard() -> bool:
	return not is_ghost and _behavior is BreadboardBehavior


## True for boards whose pads or holes are picked mathematically instead of with pin colliders.
func has_pin_grid() -> bool:
	return not is_ghost and _behavior is PinGridBehavior


## True for boards that can hold a sketch (ESP32, STM32), false for power supplies and other parts.
func is_mcu_board() -> bool:
	return not is_ghost and _behavior is McuBoardBehavior


func get_firmware_code() -> String:
	return (_behavior as McuBoardBehavior).firmware_code if is_mcu_board() else ""


func set_firmware_code(code: String) -> void:
	if is_mcu_board():
		(_behavior as McuBoardBehavior).set_firmware_code(code)


## Copies of the extra tabs of the sketch, see SketchTabs.
func get_firmware_tabs() -> Array[Dictionary]:
	return (_behavior as McuBoardBehavior).get_firmware_tabs() if is_mcu_board() else [] as Array[Dictionary]


func set_firmware_tabs(tabs: Array) -> void:
	if is_mcu_board():
		(_behavior as McuBoardBehavior).set_firmware_tabs(tabs)


## Copy of the EEPROM of a board: address -> value of every byte that is not 255.
func get_eeprom() -> Dictionary:
	return (_behavior as McuBoardBehavior).eeprom.duplicate() if is_mcu_board() else {}


func set_eeprom(bytes: Dictionary) -> void:
	if is_mcu_board():
		(_behavior as McuBoardBehavior).set_eeprom(bytes)


## What the sketch takes of this board, see McuMemory.measure(). {} until it is compiled, and again after every edit.
func get_memory_usage() -> Dictionary:
	return (_behavior as McuBoardBehavior).memory_usage if is_mcu_board() else {}


func set_memory_usage(usage: Dictionary) -> void:
	if is_mcu_board():
		(_behavior as McuBoardBehavior).set_memory_usage(usage)


## The extra tabs as McuRuntime.load_sketch() takes them: name -> code.
func get_firmware_files() -> Dictionary:
	var files: Dictionary = {}
	for tab: Dictionary in get_firmware_tabs():
		files[tab["name"]] = tab["code"]
	return files


func is_board_flipped() -> bool:
	return is_perfboard() and (_behavior as PerfboardBehavior).is_flipped()


func is_mounted() -> bool:
	return not _mount_host_id.is_empty()


## { "host_id", "holes": pin ID -> hole ID }, or {} on the bench. IDs only, for Undo and project files.
func get_mount() -> Dictionary:
	if not is_mounted():
		return {}
	return { "host_id": _mount_host_id, "holes": _mount_holes.duplicate() }


## The board this part is plugged into, or null.
func get_mount_host() -> ComponentInstance:
	if is_mounted() and get_parent() != null:
		for node: Node in get_parent().get_children():
			var part := node as ComponentInstance
			if part != null and part.instance_id == _mount_host_id and not part.is_ghost and not part.is_queued_for_deletion():
				return part
	return null


## The parts plugged into this board.
func get_mounted_parts() -> Array[ComponentInstance]:
	var parts: Array[ComponentInstance] = []
	if is_ghost or not has_pin_grid() or get_parent() == null:
		return parts
	for node: Node in get_parent().get_children():
		var part := node as ComponentInstance
		if part != null and part._mount_host_id == instance_id and not part.is_queued_for_deletion():
			parts.append(part)
	return parts


## Plugs the part into these holes and moves it to its seat. Returns false, without any change, when they
## do not match its pins. Whether they are free is up to the caller, see PinMounting.find_seat().
func mount_on(host: ComponentInstance, holes: Dictionary) -> bool:
	if not bool(PinMounting.fit(component_data, host.component_data, holes)["ok"]):
		return false
	clear_panel_mount()
	clear_panel_pose()
	_mount_host_id = host.instance_id
	_mount_holes = holes.duplicate()
	follow_host(host)
	show_leads(host, holes)
	return true


## Unplugs the part. It stays where it rests until the caller moves it.
func unmount() -> void:
	_mount_host_id = ""
	_mount_holes = {}
	_host_flipped = false
	_set_drawn_offset(Transform3D.IDENTITY, 0.0)
	hide_leads()


## Moves a mounted part to where its board is now: turned over with it while it is flipped, and as high as it
## while it sits in an enclosure.
func follow_host(host: ComponentInstance) -> void:
	var seat: Dictionary = PinMounting.get_pose(component_data, host, _mount_holes)
	_host_flipped = host.is_board_flipped()
	var lift: Transform3D = host.get_behavior().get_visual_pose()
	var ride := Transform3D.IDENTITY
	if lift != Transform3D.IDENTITY:
		var host_rest: Transform3D = host._get_rest_transform()
		ride = host_rest * lift * host_rest.affine_inverse()
	_set_drawn_offset(ride, host._seat_lift_mm)
	set_rotation_deg(seat["rot_deg"])
	set_position_mm(seat["pos_mm"])
	_flush_colliders()


## Draws the legs that go into these holes. Ghosts and parts being moved show them as a preview.
func show_leads(host: ComponentInstance, holes: Dictionary) -> void:
	if _leads == null:
		_leads = MountLeads.new()
		_leads.name = "MountLeads"
		get_node("VisualRoot").add_child(_leads)
		_leads.material_override = _ghost_material
	_leads.build(component_data, host.component_data, holes)
	_leads.visible = true
	_set_legs_in_board(true)


func hide_leads() -> void:
	if _leads != null:
		_leads.visible = false
	_set_legs_in_board(false)


## The legs that a part stands on are inside of the board while it is plugged in, so they are neither drawn
## nor picked or outlined there.
func _set_legs_in_board(inside: bool) -> void:
	var bottom_mm: float = component_data.mount["legs_mm"] if inside else 0.0
	if _bench_legs != null:
		_bench_legs.visible = not inside
	if is_equal_approx(bottom_mm, _bottom_mm):
		return
	_bottom_mm = bottom_mm
	if is_ghost:
		return
	_fit_outline()
	ComponentFactory.fit_collision_body(get_node("CollisionBody") as StaticBody3D, component_data.dimensions_mm, bottom_mm)


func _fit_outline() -> void:
	ComponentFactory.fit_selection_outline(
		_selection_outline, component_data.dimensions_mm, _bottom_mm + _behavior.get_outline_bottom_mm(), _behavior.get_visual_pose()
	)


func has_visible_leads() -> bool:
	return _leads != null and _leads.visible


## A copy of where the part is fixed to the enclosure, see PanelMount. "enabled" is false for one that is not.
func get_panel_mount() -> Dictionary:
	return _panel_mount.duplicate()


## True when the part belongs on the lid or a wall. It is only drawn there while the box is shown, see is_on_panel().
func is_panel_mounted() -> bool:
	return _panel_mount["enabled"]


## Why the part cannot be fixed to this face of an enclosure, or "".
func check_panel_mount(face: String) -> String:
	if not PanelMount.FACES.has(face):
		return tr("An enclosure has no side \"%s\" for parts.") % face
	if is_ghost or not component_data.is_panel_mountable():
		return tr("%s cannot be fixed to the enclosure.") % component_data.get_localized_name()
	if is_mounted():
		return tr("%s is plugged into a board. Pull it out first to fix it to the enclosure.") % component_data.get_localized_name()
	return ""


## Fixes the part to the inside of the lid or a wall, or moves it there. Returns false, without any change, where
## check_panel_mount() has a reason or a number is not finite. Only a state: the workshop draws it, see
## set_panel_pose(). The pose on the bench stays the same.
func set_panel_mount(face: String, u_mm: float, v_mm: float, rot_deg: float = 0.0) -> bool:
	var mount: Dictionary = PanelMount.make(face, u_mm, v_mm, rot_deg)
	if not mount["enabled"] or not check_panel_mount(face).is_empty():
		return false
	_panel_mount = mount
	return true


func clear_panel_mount() -> void:
	_panel_mount = PanelMount.NONE


## True while the part is drawn on the lid or a wall.
func is_on_panel() -> bool:
	return _on_panel


## Draws the part at this pose in the world. Like the seat lift it is only a view: get_position_mm() and
## get_rotation_deg() stay those of the bench. Callers that own wires or probes refresh them, see
## WorkbenchInteraction.set_panel_poses().
func set_panel_pose(pose: Transform3D) -> void:
	if not _on_panel or pose != _panel_pose:
		_change_drawn_pose(Transform3D.IDENTITY, 0.0, true, pose)
		_flush_colliders()


## Puts the part back exactly where it rests.
func clear_panel_pose() -> void:
	if _on_panel:
		_change_drawn_pose(Transform3D.IDENTITY, 0.0, false, Transform3D.IDENTITY)
		_flush_colliders()


## True while the part cannot be moved or rotated on its own because it, or its board, is flipped, or because it is
## fixed to the enclosure.
func is_pose_locked() -> bool:
	return is_board_flipped() or _host_flipped or _on_panel


## Draws the part this much higher than it rests, on the standoffs or the floor of an enclosure. Like the flip of
## a board it is only a view: get_position_mm() stays the same, so nothing of it is saved. Callers that own wires
## or probes refresh them, see WorkbenchInteraction.set_seat_lifts_mm().
func set_seat_lift_mm(lift_mm: float) -> void:
	if lift_mm != _seat_lift_mm:
		_set_drawn_offset(_ride, lift_mm)
		if not is_ghost:
			_flush_colliders()


func get_seat_lift_mm() -> float:
	return _seat_lift_mm


func _set_drawn_offset(ride: Transform3D, seat_lift_mm: float) -> void:
	if ride != _ride or seat_lift_mm != _seat_lift_mm:
		_change_drawn_pose(ride, seat_lift_mm, _on_panel, _panel_pose)


## The resting position is handed over as it is, without a conversion, so any number of changes leaves no trace.
func _change_drawn_pose(ride: Transform3D, seat_lift_mm: float, on_panel: bool, panel_pose: Transform3D) -> void:
	var rest: Vector3 = _rest_position if _riding else position
	_ride = ride
	_seat_lift_mm = seat_lift_mm
	_on_panel = on_panel
	_panel_pose = panel_pose
	# The light of an LED must not shine through the walls of its box
	if get_led_light() != null:
		get_led_light().shadow_enabled = on_panel or seat_lift_mm != 0.0
	_riding = on_panel or seat_lift_mm != 0.0 or ride != Transform3D.IDENTITY
	if _riding:
		_rest_position = rest
	else:
		# Turning a part leaves rounding errors in its scale
		scale = Vector3.ONE
		position = rest
	_apply_rotation()


func _get_rest_transform() -> Transform3D:
	return Transform3D(
		Basis(Vector3.UP, deg_to_rad(_rotation_y_deg)), _rest_position if _riding else position
	)


## Tells the physics server about the new pose now, so ray queries in this same frame see it.
func _flush_colliders() -> void:
	if not is_inside_tree():
		return
	(get_node("CollisionBody") as Node3D).force_update_transform()
	for body: StaticBody3D in get_pin_colliders():
		body.force_update_transform()


## See PerfboardBehavior.set_flipped(). False on every other part.
func set_board_flipped(flipped: bool, instant: bool = false) -> bool:
	return is_perfboard() and (_behavior as PerfboardBehavior).set_flipped(flipped, instant)


func is_flip_animating() -> bool:
	return is_perfboard() and (_behavior as PerfboardBehavior).is_flip_animating()


## Lets a part that was just placed by hand drop the last few millimeters, squash and spring back. Only its visuals move.
func play_place_animation() -> void:
	if is_ghost or not can_animate():
		return
	if _place_tween != null:
		_place_tween.kill()
	_set_place_progress(0.0)
	_place_tween = create_tween()
	_place_tween.tween_method(_set_place_progress, 0.0, 1.0, PLACE_SEC)


func is_place_animating() -> bool:
	return _place_tween != null and _place_tween.is_running()


func can_animate() -> bool:
	return is_inside_tree() and (animate_headless or DisplayServer.get_name() != "headless")


func _set_place_progress(progress: float) -> void:
	_place_progress = progress
	_update_visual_root()


## Grows to its size on the way down. Then it is flat and wide for a moment, and a little too tall before it rests.
func _get_place_scale() -> Vector3:
	if _place_progress < PLACE_TOUCH:
		return Vector3.ONE * lerpf(PLACE_START_SCALE, 1.0, _place_progress / PLACE_TOUCH)
	var after: float = (_place_progress - PLACE_TOUCH) / (1.0 - PLACE_TOUCH)
	var squash: float = PLACE_SQUASH * sin(after * TAU * 0.75) * (1.0 - after)
	return Vector3(1.0 + squash * 0.5, 1.0 - squash, 1.0 + squash * 0.5)


## The flip and the placement both move VisualRoot, so its transform is always built from the two.
func _update_visual_root() -> void:
	var pose: Transform3D = _behavior.get_visual_pose()
	if _place_progress < 1.0:
		pose = Transform3D(
			Basis.from_scale(_get_place_scale()),
			Units.mm_v3(0.0, PLACE_DROP_MM * (1.0 - pow(minf(_place_progress / PLACE_TOUCH, 1.0), 2.0)), 0.0)
		) * pose
	(get_node("VisualRoot") as Node3D).transform = pose


## Moves the visuals, body collider and pins to where the behavior wants them. Callers that own wires or
## probes follow board_pose_changed.
func refresh_visual_pose() -> void:
	var pose: Transform3D = _behavior.get_visual_pose()
	_update_visual_root()
	_fit_outline()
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


## Like pick_grid_pin(), but only for perfboards: the Solder tool ignores breadboards.
func pick_perfboard_pad(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	return pick_grid_pin(ray_origin_units, ray_dir) if is_perfboard() else { "hit": false }


## The pad or hole under a world-space ray, see PinGridBehavior.pick_pin().
func pick_grid_pin(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	if not has_pin_grid():
		return { "hit": false }
	return (_behavior as PinGridBehavior).pick_pin(ray_origin_units, ray_dir)


## The button or jumper on this part under a world-space ray, without any physics: the entry of
## ComponentBehavior.get_onboard_controls() with "hit" and "distance" (Godot units), or { "hit": false }.
func pick_onboard_control(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	var best: Dictionary = { "hit": false, "distance": INF }
	if is_ghost or not is_inside_tree():
		return best
	var to_part: Transform3D = global_transform.affine_inverse()
	var origin: Vector3 = to_part * ray_origin_units
	var dir: Vector3 = to_part.basis * ray_dir.normalized()
	for control: Dictionary in _behavior.get_onboard_controls():
		# The far side of a tall part hides what is on its front
		if dir.dot(control.get("facing", Vector3.ZERO)) > 0.0:
			continue
		var size: Vector3 = Units.mm_vec(control["size_mm"])
		var point: Variant = AABB(Units.mm_vec(control["center_mm"]) - size * 0.5, size).intersects_ray(origin, dir)
		if point is Vector3 and origin.distance_to(point) < float(best["distance"]):
			best = control
			best["hit"] = true
			best["distance"] = origin.distance_to(point)
	return best


## The solder bridge under a world-space ray, see PerfboardBehavior.pick_solder_bridge().
func pick_solder_bridge(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	if not is_perfboard():
		return { "hit": false }
	return (_behavior as PerfboardBehavior).pick_solder_bridge(ray_origin_units, ray_dir)


## Solder on this perfboard, or null for any other part. Call refresh_solder() after changing it.
func get_solder() -> SolderData:
	return (_behavior as PerfboardBehavior).solder if is_perfboard() else null


## ID-only copy of the solder for Undo. Empty for any other part.
func get_solder_snapshot() -> Dictionary:
	return _behavior.get_snapshot() if is_perfboard() else {}


func apply_solder_snapshot(snapshot: Dictionary) -> void:
	if is_perfboard():
		_behavior.apply_snapshot(snapshot)


## Groups of pins joined with zero resistance inside this part, such as its declared internal_nets.
func get_joined_pin_groups() -> Array[PackedStringArray]:
	return _behavior.get_joined_pin_groups()


## True when a wire plugged into this pin touches its metal.
func has_pin_contact(pin_id: String) -> bool:
	return _behavior.has_pin_contact(pin_id)


func refresh_solder() -> void:
	if is_perfboard():
		(_behavior as PerfboardBehavior).refresh_solder()


func get_solder_visuals() -> SolderVisuals:
	return (_behavior as PerfboardBehavior).solder_visuals if is_perfboard() else null


## Solder tool preview. It replaces the pin halo, which would cover the solder.
func show_solder_preview(from_pad: String, to_pad: String) -> void:
	if is_perfboard():
		(_behavior as PerfboardBehavior).show_solder_preview(from_pad, to_pad)
		_pin_highlight.visible = false


func show_solder_smoke(pads: PackedStringArray) -> void:
	if is_perfboard():
		(_behavior as PerfboardBehavior).show_solder_smoke(pads)


func clear_solder_preview() -> void:
	if is_perfboard():
		(_behavior as PerfboardBehavior).clear_solder_preview()


## Wiper travel from 0.0 (at PIN_1) to 1.0 (at PIN_3).
func get_wiper_position() -> float:
	if is_potentiometer():
		return (_behavior as PotentiometerBehavior).wiper_position
	return PotentiometerBehavior.DEFAULT_WIPER_POSITION


func set_wiper_position(wiper_position: float) -> void:
	if is_potentiometer():
		(_behavior as PotentiometerBehavior).set_wiper_position(wiper_position)


func get_knob_angle_deg() -> float:
	return (_behavior as PotentiometerBehavior).get_knob_angle_deg() if is_potentiometer() else 0.0


func get_pot_knob_mesh() -> MeshInstance3D:
	return (_behavior as PotentiometerBehavior).knob if is_potentiometer() else null


## x = lowest, y = highest temperature the sensor can be set to, in degrees Celsius.
func get_temperature_range_c() -> Vector2:
	if is_temperature_sensor():
		return (_behavior as SensorBehavior).get_reading_range()
	return Vector2(ComponentData.DS18B20_MIN_TEMP_C, ComponentData.DS18B20_MAX_TEMP_C)


func get_temperature_c() -> float:
	if is_dht22():
		return (_behavior as Dht22Behavior).get_temperature_c()
	if is_temperature_sensor():
		return (_behavior as SensorBehavior).reading
	return ComponentData.DS18B20_DEFAULT_TEMP_C


## Limited to the range of the sensor.
func set_temperature_c(temperature_c: float) -> void:
	if is_dht22():
		(_behavior as Dht22Behavior).set_temperature_c(temperature_c)
	elif is_temperature_sensor():
		(_behavior as SensorBehavior).set_reading(temperature_c)


## Tilts and presses the stick: `x` and `y` from 0.0 to 1.0, both 0.5 at rest. Solve the circuit afterwards. Stop lets it go.
func set_joystick_state(x: float, y: float, pressed: bool) -> void:
	if is_joystick():
		(_behavior as JoystickBehavior).set_state(x, y, pressed)


## { "x", "y": 0.0 to 1.0, "sw": true while pressed }.
func get_joystick_state() -> Dictionary:
	if not is_joystick():
		return { "x": JoystickBehavior.CENTER, "y": JoystickBehavior.CENTER, "sw": false }
	var joystick := _behavior as JoystickBehavior
	return { "x": joystick.joy_x, "y": joystick.joy_y, "sw": joystick.joy_sw_pressed }


## Light on a photoresistor from 0.0 (dark) to 1.0 (bright).
func set_light_level(light_level: float) -> void:
	if is_ldr():
		(_behavior as LdrBehavior).set_light_level(light_level)


func get_light_level() -> float:
	return (_behavior as LdrBehavior).light_level if is_ldr() else LdrBehavior.DEFAULT_LIGHT


## What a photoresistor has at its light level, or INF for any other part.
func get_ldr_resistance_ohm() -> float:
	return (_behavior as LdrBehavior).get_resistance_ohm() if is_ldr() else INF


## Something moves in front of a motion sensor for its hold time. Solve the circuit afterwards. Stop ends it.
func trigger_motion() -> void:
	if is_pir():
		(_behavior as PirBehavior).trigger_motion()


## Something goes on moving there until this is off again.
func set_motion_hold(held: bool) -> void:
	if is_pir():
		(_behavior as PirBehavior).set_motion_hold(held)


func is_motion_active() -> bool:
	return is_pir() and (_behavior as PirBehavior).is_motion_active()


## x = nearest, y = farthest distance the sensor can be set to, in centimeters.
func get_distance_range_cm() -> Vector2:
	if is_distance_sensor():
		return (_behavior as SensorBehavior).get_reading_range()
	return Vector2(ComponentData.HCSR04_MIN_DISTANCE_CM, ComponentData.HCSR04_MAX_DISTANCE_CM)


func get_distance_cm() -> float:
	if is_distance_sensor():
		return (_behavior as SensorBehavior).reading
	return ComponentData.HCSR04_DEFAULT_DISTANCE_CM


## Limited to the range of the sensor.
func set_distance_cm(distance_cm: float) -> void:
	if is_distance_sensor():
		(_behavior as SensorBehavior).set_reading(distance_cm)


## See RgbLedBehavior.set_state().
func set_rgb_led_state(intensities: Vector3, overcurrent: bool = false) -> void:
	if is_rgb_led():
		(_behavior as RgbLedBehavior).set_state(intensities, overcurrent)


func get_rgb_intensities() -> Vector3:
	return (_behavior as RgbLedBehavior).intensities if is_rgb_led() else Vector3.ZERO


func get_rgb_mixed_color() -> Color:
	return (_behavior as RgbLedBehavior).get_mixed_color() if is_rgb_led() else Color.BLACK


## See LedBehavior.set_state().
func set_led_state(
	lit: bool,
	overcurrent: bool = false,
	custom_color: Variant = null,
	brightness: float = 1.0
) -> void:
	if is_led():
		(_behavior as LedBehavior).set_state(lit, overcurrent, custom_color, brightness)


func is_led_lit() -> bool:
	return _behavior is LightBehavior and (_behavior as LightBehavior).is_lit


func is_led_overcurrent() -> bool:
	return _behavior is LightBehavior and (_behavior as LightBehavior).is_overcurrent


func get_led_light() -> OmniLight3D:
	return (_behavior as LightBehavior).light if _behavior is LightBehavior else null


func get_led_bulb_material() -> StandardMaterial3D:
	return (_behavior as LightBehavior).bulb_material if _behavior is LightBehavior else null


func set_button_pressed(pressed: bool) -> void:
	if is_interactive_button():
		(_behavior as ButtonBehavior).set_pressed(pressed)


func is_button_pressed() -> bool:
	return is_interactive_button() and (_behavior as ButtonBehavior).is_pressed


func get_button_cap_mesh() -> MeshInstance3D:
	return (_behavior as ButtonBehavior).cap if _behavior is ButtonBehavior else null


func get_button_cap_rest_y_mm() -> float:
	return (_behavior as ButtonBehavior).cap_rest_y_mm if _behavior is ButtonBehavior else 0.0


func set_power_indicator_active(active: bool, shorted: bool = false) -> void:
	if _behavior is PowerSourceBehavior:
		(_behavior as PowerSourceBehavior).set_indicator(active, shorted)


func set_buzzer_active(active: bool) -> void:
	if is_buzzer():
		(_behavior as BuzzerBehavior).set_active(active)


func is_buzzer_active() -> bool:
	return is_buzzer() and (_behavior as BuzzerBehavior).is_active


func get_buzzer_tone_player() -> PiezoTonePlayer:
	return (_behavior as BuzzerBehavior).tone if is_buzzer() else null


## See OledBehavior.set_state().
func set_oled_state(
	powered: bool,
	vcc_v: float = 0.0,
	i2c_connected: bool = false,
	firmware_lines: PackedStringArray = PackedStringArray(),
	firmware_frame: PackedByteArray = PackedByteArray()
) -> void:
	if is_oled():
		(_behavior as OledBehavior).set_state(
			powered, vcc_v, i2c_connected, firmware_lines, firmware_frame
		)


func is_oled_powered() -> bool:
	return is_oled() and get_oled_screen().is_on()


## Text currently shown on the OLED, top to bottom. Empty while the screen is off.
func get_oled_display_lines() -> PackedStringArray:
	return get_oled_screen().get_lines() if is_oled() else PackedStringArray()


func get_oled_screen() -> OledScreen:
	return (_behavior as OledBehavior).screen if is_oled() else null


func get_servo_angle_deg() -> float:
	if is_servo():
		return (_behavior as ServoBehavior).angle_deg
	return ComponentData.SERVO_DEFAULT_ANGLE_DEG


## Turns the horn, limited to 0-180 degrees.
func set_servo_angle_deg(angle_deg: float) -> void:
	if is_servo():
		(_behavior as ServoBehavior).set_angle_deg(angle_deg)


func get_servo_horn_pivot() -> Node3D:
	return (_behavior as ServoBehavior).horn_pivot if is_servo() else null


func set_servo_power(powered: bool, vcc_v: float = 0.0) -> void:
	if is_servo():
		(_behavior as ServoBehavior).set_power(powered, vcc_v)


func is_servo_powered() -> bool:
	return is_servo() and (_behavior as ServoBehavior).is_powered


func get_servo_vcc_v() -> float:
	return (_behavior as ServoBehavior).vcc_v if is_servo() else 0.0


## Returns live visuals to their unpowered look. What the user has set, such as a wiper or what a
## sensor measures, stays.
func reset_simulation_visuals() -> void:
	_behavior.reset_visuals()
	if _heat != null:
		_heat.restore()
		_heat.queue_free()
		_heat = null
	_heat_state = {}


## Smoke while the part overheats, and burn marks once it is broken. `state` comes from CircuitSimulator.get_thermal_state().
func show_heat(state: Dictionary) -> void:
	_heat_state = state if state["stage"] != ThermalModel.Stage.NORMAL else {}
	if _heat == null:
		if _heat_state.is_empty():
			return
		_heat = HeatEffects.create(self)
		add_child(_heat)
	_heat.show_state(state)


## The last state of show_heat(), or {} for a part that is neither too hot nor broken.
func get_heat_state() -> Dictionary:
	return _heat_state


## The smoke and burn marks, or null.
func get_heat_effects() -> HeatEffects:
	return _heat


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


## How the connector of a wire sits on a pin: { "mouth_mm": Vector3, "basis": Basis, "is_socket": bool }. The
## mouth is the open end of the connector in the world, and Y of the basis points from there to where the wire
## comes out. A socket goes over a "male_pin" of the JSON, down to the header. Anything else is a hole or a flat
## pad: a plug goes into it and stands on its surface.
func get_pin_plug(pin_id: String) -> Dictionary:
	var pin: Dictionary = component_data.get_pin(pin_id)
	if has_pin_grid() or pin.is_empty():
		# The holes of a board that is turned over are open on the side that faces up
		return {
			"mouth_mm": get_pin_world_position_mm(pin_id),
			"basis": Basis(Vector3.UP, deg_to_rad(get_rotation_deg())), "is_socket": false,
		}
	var pose: Transform3D = global_transform if is_inside_tree() else transform
	if _on_panel:
		return _get_panel_plug(pin, pose)
	var male: Dictionary = pin.get("male_pin", { "length_mm": 0.0, "axis": Vector3.UP })
	var axis: Vector3 = male["axis"]
	var mouth_mm: Vector3 = (pin["pos_mm"] as Vector3) - axis * float(male["length_mm"])
	return {
		"mouth_mm": Units.to_mm_v3(pose * Units.mm_vec(mouth_mm)),
		"basis": pose.basis.orthonormalized() * (
			Basis(Quaternion(Vector3.UP, axis)) if axis.y > -0.999 else Basis(Vector3.RIGHT, PI)
		),
		"is_socket": pin.has("male_pin"),
	}


## On the lid or a wall the connector is on the back of the part, where there is room for it, and points into the box.
func _get_panel_plug(pin: Dictionary, pose: Transform3D) -> Dictionary:
	var inward: Vector3 = -(PanelMount.NORMALS[component_data.get_panel_cutout()["face"]] as Vector3)
	var pin_mm: Vector3 = pin["pos_mm"]
	var back_mm: float = inward.dot(PanelMount.get_body_mm(component_data).get_support(inward))
	var turn := Basis(Quaternion(Vector3.UP, inward)) if inward.y > -0.999 else Basis(Vector3.RIGHT, PI)
	return {
		"mouth_mm": Units.to_mm_v3(pose * Units.mm_vec(pin_mm + inward * (back_mm - inward.dot(pin_mm)))),
		"basis": pose.basis.orthonormalized() * turn, "is_socket": pin.has("male_pin"),
	}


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
	return _to_drawn_mm(get_position_mm() + rotated_mm)


## Where a point of the resting part is while its board is lifted and turned over, or while it is in or on a box.
func _to_drawn_mm(rest_mm: Vector3) -> Vector3:
	if not _riding:
		return rest_mm
	if _on_panel:
		return Units.to_mm_v3(_panel_pose * _get_rest_transform().affine_inverse() * Units.mm_vec(rest_mm))
	return Units.to_mm_v3(_ride * Units.mm_vec(rest_mm)) + Vector3(0.0, _seat_lift_mm, 0.0)


func set_ghost_valid(valid: bool) -> void:
	if _ghost_material != null:
		_ghost_material.albedo_color = GHOST_COLOR_VALID if valid else GHOST_COLOR_INVALID
	elif _selection_outline != null:
		ComponentFactory.tint_selection_outline(_selection_outline, valid)


func rotate_90(steps: int = 1) -> void:
	var rem: float = fposmod(_rotation_y_deg, 90.0)
	if rem < 0.001 or absf(rem - 90.0) < 0.001:
		set_rotation_step_90(rotation_step_90 + steps)
	else:
		set_rotation_deg(_rotation_y_deg + float(steps) * 90.0)


func set_rotation_step_90(step: int) -> void:
	rotation_step_90 = posmod(step, 4)
	_rotation_y_deg = float(rotation_step_90) * 90.0
	_apply_rotation()


func set_rotation_deg(deg: float) -> void:
	var normalized: float = fposmod(deg, 360.0)
	if is_equal_approx(normalized, 360.0) or is_zero_approx(normalized):
		normalized = 0.0
	_rotation_y_deg = normalized
	rotation_step_90 = posmod(int(round(_rotation_y_deg / 90.0)), 4)
	_apply_rotation()


func get_rotation_deg() -> float:
	return _rotation_y_deg


func _apply_rotation() -> void:
	if _riding:
		_apply_ride()
	else:
		rotation = Vector3(0.0, deg_to_rad(_rotation_y_deg), 0.0)


func _apply_ride() -> void:
	if _on_panel:
		transform = _panel_pose
		return
	transform = _ride * _get_rest_transform()
	position.y += Units.mm(_seat_lift_mm)


## Sets the resting pose on the bench, or on the board the part is mounted on.
func set_position_mm(pos_mm: Vector3) -> void:
	if _riding:
		_rest_position = Units.mm_vec(pos_mm)
		_apply_ride()
	else:
		position = Units.mm_vec(pos_mm)


## The resting pose, also while the part is turned over with its board or drawn inside of or on an enclosure.
func get_position_mm() -> Vector3:
	return Units.to_mm_v3(_rest_position if _riding else position)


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
	if _riding:
		var size: Vector3 = Units.mm_vec(component_data.dimensions_mm - Vector3(0.0, _bottom_mm, 0.0))
		return global_transform * AABB(Vector3(size.x * -0.5, Units.mm(_bottom_mm), size.z * -0.5), size)
	var fp_mm: Vector2 = get_footprint_mm()
	var height_mm: float = component_data.dimensions_mm.y - _bottom_mm
	var size_units: Vector3 = Units.mm_v3(fp_mm.x, height_mm, fp_mm.y)
	var origin_units := Vector3(
		global_position.x - size_units.x * 0.5,
		global_position.y + Units.mm(_behavior.get_lift_mm() + _bottom_mm),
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
	return _to_drawn_mm(get_position_mm() + rotated_mm)


## Drawn pin position relative to the instance origin in mm.
func _get_pin_local_mm(pin_id: String) -> Vector3:
	return _behavior.pose_pin_mm(component_data.get_pin(pin_id)["pos_mm"] as Vector3)
