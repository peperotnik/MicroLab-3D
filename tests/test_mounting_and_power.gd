extends SceneTree
## Mounting & board power, end to end: the 30-component library, behavior classes and
## translation, and one circuit (9 V battery, toggle switch, Arduino Nano, resistor, LED) that is built by
## hand on a breadboard and soldered on a perfboard. It is then powered, moved, turned, flipped, duplicated,
## undone, bent, saved and loaded, together with the built-in examples and projects from before mounting.
## Keys, typing, clicks and drags are pushed through the viewport, so the HUD, camera, interaction and
## workshop handle them as they would from a real keyboard and mouse.
## Run: godot --headless --path . --script res://tests/test_mounting_and_power.gd
## Exit code 0 = all passed, 1 = failure.

const TEST_DIR: String = "user://test_mounting_and_power"
const PROJECT_NAME: String = "portable_nano"
const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const MENU_SCENE: String = "res://scenes/main/main_menu.tscn"
const TOP_BAR_LIMIT_PX: float = 1600.0
const MAT_Y_MM: float = 753.0
const NANO: String = "arduino_nano"
const BATTERY: String = "battery_9v"
const SWITCH: String = "switch_toggle"
const LED: String = "led_5mm_red"
const R220: String = "resistor_220"
const R10K: String = "resistor_10k"
const SUPPLY: String = "power_supply_5v"
const BREADBOARD: String = "breadboard_830"
const PERFBOARD: String = "perfboard_50x70"
const HOSTS: PackedStringArray = [BREADBOARD, PERFBOARD]

## These lists are written out here on purpose: read from the game code they could not notice a change.
## Part -> [category, behavior class file].
const COMPONENTS: Dictionary = {
	"arduino_nano": ["Boards", "arduino_nano_behavior"],
	"arduino_uno": ["Boards", "arduino_uno_behavior"],
	"battery_9v": ["Boards", "battery_behavior"],
	"battery_aa_1v5": ["Boards", "battery_holder_behavior"],
	"breadboard_830": ["Breadboards", "breadboard_behavior"],
	"button_tactile_6mm": ["Passives", "button_behavior"],
	"buzzer_piezo_5v": ["Passives", "buzzer_behavior"],
	"capacitor_ceramic": ["Passives", "ceramic_capacitor_behavior"],
	"capacitor_electrolytic": ["Passives", "electrolytic_capacitor_behavior"],
	"diode_1n4007": ["Passives", "diode_behavior"],
	"mosfet_n_irlz44n": ["Passives", "mosfet_behavior"],
	"relay_5v_spdt": ["Passives", "relay_behavior"],
	"transistor_npn_2n2222": ["Passives", "npn_transistor_behavior"],
	"esp32_c3_supermini": ["Boards", "mcu_board_behavior"],
	"esp32_s3_devkitc": ["Boards", "esp32_s3_behavior"],
	"esp32_wroom_32": ["Boards", "mcu_board_behavior"],
	"led_5mm_red": ["Passives", "led_behavior"],
	"led_5mm_rgb": ["Passives", "rgb_led_behavior"],
	"oled_ssd1306_096": ["Displays", "oled_behavior"],
	"perfboard_50x70": ["Breadboards", "perfboard_behavior"],
	"potentiometer_10k": ["Passives", "potentiometer_behavior"],
	"power_supply_5v": ["Boards", "bench_supply_behavior"],
	"power_supply_bench": ["Boards", "lab_supply_behavior"],
	"resistor_10k": ["Passives", "resistor_behavior"],
	"resistor_220": ["Passives", "resistor_behavior"],
	"sensor_ds18b20": ["Sensors", "temperature_sensor_behavior"],
	"joystick_ky023": ["Sensors", "joystick_behavior"],
	"sensor_ldr": ["Sensors", "ldr_behavior"],
	"sensor_pir_hc_sr501": ["Sensors", "pir_behavior"],
	"rotary_encoder_ky040": ["Sensors", "rotary_encoder_behavior"],
	"keypad_4x4": ["Sensors", "keypad_4x4_behavior"],
	"sensor_dht22": ["Sensors", "dht22_behavior"],
	"sensor_mpu6050": ["Sensors", "mpu6050_behavior"],
	"motor_dc_3_6v": ["Passives", "dc_motor_behavior"],
	"driver_l298n": ["Passives", "l298n_driver_behavior"],
	"driver_uln2003": ["Passives", "uln2003_driver_behavior"],
	"stepper_28byj48": ["Passives", "stepper_28byj48_behavior"],
	"ws2812b_strip_8": ["Displays", "ws2812b_behavior"],
	"display_7seg_1digit": ["Displays", "seven_segment_behavior"],
	"led_matrix_8x8": ["Displays", "led_matrix_behavior"],
	"display_7seg_4digit_tm1637": ["Displays", "tm1637_behavior"],
	"ws2812b_ring_12": ["Displays", "ws2812b_behavior"],
	"lcd_16x2_i2c": ["Displays", "lcd_16x2_behavior"],
	"tft_spi_160x128": ["Displays", "tft_spi_behavior"],
	"sensor_hcsr04": ["Sensors", "distance_sensor_behavior"],
	"servo_sg90": ["Passives", "servo_behavior"],
	"stm32_bluepill": ["Boards", "blue_pill_behavior"],
	"switch_toggle": ["Passives", "toggle_switch_behavior"],
}
const CATEGORY_COUNTS: Dictionary = {
	"Boards": 10, "Breadboards": 2, "Displays": 8, "Passives": 19, "Sensors": 9,
}
const PIN_TYPES: PackedStringArray = ["analog", "gnd", "gpio", "i2c", "power", "spi"]
const MCU_BOARDS: PackedStringArray = [
	"arduino_nano", "arduino_uno", "esp32_c3_supermini", "esp32_s3_devkitc", "esp32_wroom_32", "stm32_bluepill",
]
## Part -> [face, shape] of each opening.
const CUTOUTS: Dictionary = {
	"arduino_nano": [["left", "rect"]],
	"arduino_uno": [
		["left", "rect"], ["left", "rect"], ["bottom", "circle"], ["bottom", "circle"], ["bottom", "circle"],
		["bottom", "circle"],
	],
	"battery_9v": [["bottom", "rect"]],
	"battery_aa_1v5": [["bottom", "rect"]],
	"button_tactile_6mm": [["top", "circle"]],
	"buzzer_piezo_5v": [["top", "circle"]],
	"capacitor_ceramic": [["bottom", "circle"]],
	"capacitor_electrolytic": [["bottom", "circle"]],
	"diode_1n4007": [["bottom", "circle"]],
	"mosfet_n_irlz44n": [["back", "circle"]],
	"relay_5v_spdt": [["bottom", "rect"]],
	"transistor_npn_2n2222": [["bottom", "circle"]],
	"esp32_c3_supermini": [["left", "rect"]],
	"esp32_s3_devkitc": [["left", "rect"], ["left", "rect"]],
	"esp32_wroom_32": [["left", "rect"]],
	"led_5mm_red": [["top", "circle"]],
	"led_5mm_rgb": [["top", "circle"]],
	"oled_ssd1306_096": [["top", "rect"]],
	"potentiometer_10k": [["top", "circle"]],
	"power_supply_5v": [["left", "rect"], ["left", "rect"]],
	"sensor_ds18b20": [["top", "circle"]],
	"joystick_ky023": [["top", "circle"]],
	"sensor_ldr": [["top", "circle"]],
	"sensor_pir_hc_sr501": [["top", "circle"]],
	"rotary_encoder_ky040": [["top", "circle"]],
	"keypad_4x4": [["top", "rect"]],
	"sensor_dht22": [["front", "rect"]],
	"motor_dc_3_6v": [["top", "circle"]],
	"stepper_28byj48": [["top", "circle"]],
	"ws2812b_strip_8": [["top", "rect"]],
	"display_7seg_1digit": [["top", "rect"]],
	"led_matrix_8x8": [["top", "rect"]],
	"display_7seg_4digit_tm1637": [["top", "rect"]],
	"ws2812b_ring_12": [["top", "circle"]],
	"lcd_16x2_i2c": [["top", "rect"]],
	"tft_spi_160x128": [["top", "rect"]],
	"sensor_hcsr04": [["top", "circle"], ["top", "circle"]],
	"servo_sg90": [["top", "rect"]],
	"stm32_bluepill": [["left", "rect"]],
	"switch_toggle": [["top", "circle"]],
}

## Where the circuit goes on each board: part -> [pin, its hole, quarter turns].
const SEATS: Dictionary = {
	BREADBOARD: {
		NANO: ["VIN", "H20", 2], SWITCH: ["1", "H8", 0], R220: ["LEAD_A", "C40", 0], LED: ["A", "D44", 0],
	},
	PERFBOARD: {
		NANO: ["VIN", "G1", 1], SWITCH: ["2", "J3", 1], R220: ["LEAD_A", "K15", 1], LED: ["A", "K9", 2],
	},
}
## Wires of the circuit as [part, pin, part, pin]. HOST is the board.
const HOST: String = "host"
const WIRES: Dictionary = {
	BREADBOARD: [
		[BATTERY, "+9V", HOST, "J8"], [BATTERY, "GND", HOST, "RAIL_BOT_NEG_5"], [HOST, "J10", HOST, "J20"],
		[HOST, "A23", HOST, "RAIL_BOT_NEG_20"], [HOST, "J34", HOST, "A40"], [HOST, "A45", HOST, "RAIL_BOT_NEG_40"],
	],
	PERFBOARD: [[BATTERY, "+9V", HOST, "L7"], [BATTERY, "GND", HOST, "L3"]],
}
## Straight solder strokes of the perfboard.
const BUSES: Array = [
	["G1", "J1"], ["J1", "J3"], ["J5", "L5"], ["L5", "L7"], ["G2", "H2"], ["H2", "H9"], ["H4", "L4"],
	["L3", "L4"], ["H9", "J9"], ["G15", "K15"], ["K9", "K11"],
]
const BATTERY_MM: Dictionary = { BREADBOARD: Vector2(-60.0, -45.0), PERFBOARD: Vector2(60.0, -10.0) }
const HOST_Z_MM: float = 20.0
## D9 and D13 stay HIGH. Each pass prints the ADC. One line, so it can also be typed.
const SKETCH: String = (
	"void setup() { Serial.begin(9600); pinMode(LED_BUILTIN, OUTPUT); digitalWrite(LED_BUILTIN, HIGH); "
	+ "Serial.println(\"boot\"); } void loop() { Serial.println(analogRead(A0)); delay(10); }"
)
const TYPED_OHM: float = 1000.0

var _failures: int = 0
var _checks: int = 0
var _started: bool = false


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run()
	return false


func _run() -> void:
	_remove_test_dir()
	# Library, behaviors and translation
	_test_library()
	_test_behaviors()
	await _test_translation()
	# The circuit
	for host_id: String in HOSTS:
		await _test_built_by_hand(host_id)
		await _test_board_edits(host_id)
	await _test_occupied()
	_test_contacts()
	# Nano
	_test_nano_logic_and_adc()
	_test_vin_limits_and_shorts()
	_test_usb_and_vin_together()
	# Resistors
	for id: String in [R220, R10K]:
		_test_resistor(id)
	# Wires
	await _test_bends()
	# Projects
	for host_id: String in HOSTS:
		await _test_round_trip(host_id)
	_test_all_examples()
	await _test_examples_from_menu()
	_test_legacy_project()
	for size: Vector2i in [Vector2i(1600, 900), Vector2i(1920, 1080)]:
		await _test_top_bar(size)
	_remove_test_dir()

	await _frames()
	_check_eq("No orphan nodes remain", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	if _failures == 0:
		print("=== Mounting & Board Power Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Mounting & Board Power Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
class Bench:
	extends RefCounted
	var root: Node3D
	var inter: WorkbenchInteraction
	var wm: WireManager
	var hud: WorkshopHUD
	var cam: CameraRig
	var sim: CircuitSimulator
	var mcu: McuSimulation
	var graph: CircuitGraph
	var panel: CodeEditorPanel
	var inspector: InspectorPanel
	var history: CommandHistory

	func _init(workshop: Node3D) -> void:
		root = workshop
		inter = root.call("get_interaction")
		wm = root.call("get_wire_manager")
		hud = root.call("get_hud")
		cam = root.call("get_camera_rig")
		sim = root.call("get_simulator")
		mcu = root.call("get_mcu_simulation")
		graph = root.call("get_circuit_graph")
		panel = hud.get_code_editor_panel()
		inspector = hud.get_inspector_panel()
		history = inter.get_history()

	func add(component_id: String, x_mm: float, z_mm: float = 0.0) -> ComponentInstance:
		return inter.place_component_at_mm(component_id, x_mm, z_mm)

	## The first part of a kind.
	func find(component_id: String) -> ComponentInstance:
		for comp: ComponentInstance in inter.get_placed_components():
			if comp.component_data.id == component_id:
				return comp
		return null

	func wire(a: ComponentInstance, pin_a: String, b: ComponentInstance, pin_b: String) -> WireInstance:
		return wm.add_wire(a, pin_a, b, pin_b)

	func set_value(comp: ComponentInstance, key: StringName, value: float) -> void:
		inter.set_component_value(comp, key, value)

	func push(event: InputEvent) -> void:
		root.get_viewport().push_input(event, true)

	func key(code: Key, ctrl: bool = false, unicode: int = 0) -> void:
		for pressed: bool in [true, false]:
			var ev := InputEventKey.new()
			ev.keycode = code
			ev.physical_keycode = code
			ev.pressed = pressed
			ev.ctrl_pressed = ctrl
			ev.unicode = unicode if pressed else 0
			push(ev)

	func type(text: String) -> void:
		for i: int in text.length():
			var letter: bool = text[i].to_upper() != text[i].to_lower()
			key(OS.find_keycode_from_string(text[i].to_upper()) if letter else KEY_NONE, false, text.unicode_at(i))

	func click_at(pos: Vector2) -> void:
		mouse(pos, true)
		mouse(pos, false)

	func click(control: Control) -> void:
		click_at(control.get_global_rect().get_center())

	func mouse(pos: Vector2, pressed: bool) -> void:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		push(ev)

	func motion(pos: Vector2, held: bool = false) -> void:
		var ev := InputEventMouseMotion.new()
		ev.position = pos
		ev.global_position = pos
		ev.relative = Vector2(5.0, 0.0)
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
		push(ev)

	func drag(from: Vector2, to: Vector2) -> void:
		mouse(from, true)
		motion(from.lerp(to, 0.5), true)
		motion(to, true)
		mouse(to, false)

	## Replaces the number in a SpinBox like a user does.
	func type_into(spin: SpinBox, text: String) -> void:
		click(spin.get_line_edit())
		# The field selects its text one frame after the click
		await root.get_tree().process_frame
		spin.get_line_edit().select_all()
		type(text)
		key(KEY_ENTER)
		# and takes over the number one frame after Enter
		await root.get_tree().process_frame
		spin.get_line_edit().release_focus()

	## Looks down on this place, so that pins 2.54 mm apart do not hide each other.
	func look_at(x_mm: float, z_mm: float, distance_mm: float) -> void:
		cam._target_yaw = 0.0
		cam.orbit_by_pixels(Vector2(0.0, 2000.0))
		cam._target_focus = Units.mm_v3(x_mm, 753.0, z_mm)
		cam._target_distance = Units.mm(distance_mm)
		cam.snap_orbit_to_target()

	func screen(pos_mm: Vector3) -> Vector2:
		return cam.get_camera().unproject_position(Units.mm_vec(pos_mm))

	## Clicks a pin from above. If a taller part is in front, the camera goes around to the other side first.
	func click_pin(comp: ComponentInstance, pin_id: String) -> void:
		var at: Vector3 = comp.get_pin_world_position_mm(pin_id)
		look_at(at.x, at.z, 200.0)
		if inter.raycast_pin_from_screen(pin_pos(comp, pin_id)).get("pin_id", "") != pin_id:
			cam._target_yaw += PI
			cam.snap_orbit_to_target()
		click_at(pin_pos(comp, pin_id))

	func part_pos(comp: ComponentInstance) -> Vector2:
		return screen(comp.get_position_mm() + Vector3(0.0, comp.component_data.dimensions_mm.y * 0.5, 0.0))

	func pin_pos(comp: ComponentInstance, pin_id: String) -> Vector2:
		if comp.component_data.has_perfboard_grid():
			return screen(comp.get_pin_world_position_mm(pin_id))
		return screen(comp.get_pin_collider_world_position_mm(pin_id))

	## Where the cursor has to be so that a pin of the held part ends up over a hole.
	func seat_pos(part: ComponentData, pin_id: String, board: ComponentInstance, hole: String, turns: int) -> Vector2:
		var offset: Vector2 = PinMounting.turn(part.get_mount_offset_mm(pin_id), turns)
		var at: Vector2 = PinMounting.get_hole_mm(board, hole) - offset
		return screen(board.get_position_mm() + Vector3(at.x, board.component_data.dimensions_mm.y, at.y))

	func simulating() -> bool:
		return root.call("is_simulating")

	func run(on: bool = true) -> void:
		root.call("set_simulation_running", on)

	func step(sec: float) -> void:
		root.call("step_mcu_simulation", sec)

	func volts(comp: ComponentInstance, pin_id: String) -> float:
		return sim.get_voltage_by_key(CircuitGraph.make_pin_key(comp.instance_id, pin_id))

	func has_short() -> bool:
		return sim.has_short_circuit() or graph.has_short_circuit()

	func last_line() -> String:
		var lines: PackedStringArray = panel.get_serial_text().strip_edges().split("\n")
		return lines[lines.size() - 1]

	func close() -> void:
		root.get_parent().remove_child(root)
		root.free()


## A workshop whose sketches only advance in step().
func _open_bench(parent: Node = null) -> Bench:
	var workshop: Node3D = (load(WORKSHOP_SCENE) as PackedScene).instantiate() as Node3D
	(parent if parent != null else get_root()).add_child(workshop)
	workshop.set_process(false)
	return Bench.new(workshop)


func _frames(count: int = 3) -> void:
	for i: int in count:
		await process_frame


## Colliders of new parts can be picked after the next physics frames.
func _settle() -> void:
	await _frames()
	for i: int in 2:
		await physics_frame


func _registry() -> ComponentRegistry:
	var registry := ComponentRegistry.new()
	registry.load_from_directory()
	return registry


func _sorted(values: Variant) -> Array:
	var list: Array = Array(values)
	list.sort()
	return list


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("  FAIL: %s" % label)


func _check_eq(label: String, actual: Variant, expected: Variant) -> void:
	_check("%s (got %s, expected %s)" % [label, actual, expected], actual == expected)


func _check_f(label: String, actual: float, expected: float, tolerance: float = 0.001) -> void:
	_check("%s (got %f, expected %f)" % [label, actual, expected], absf(actual - expected) <= tolerance)


## Parts, poses, mounts, solder, values, sketches, wires, colors and bends of the whole bench.
func _snapshot(b: Bench) -> Dictionary:
	var data: Dictionary = ProjectSerializer.serialize_state(
		"snapshot", b.inter.get_placed_components(), b.wm.get_wires())
	# Undo may bring parts and wires back in another order
	return {
		"components": _sorted((data["components"] as Array).map(func(entry: Dictionary) -> String: return str(entry))),
		"wires": _sorted((data["wires"] as Array).map(func(entry: Dictionary) -> String: return str(entry))),
	}


## Every leg is over its hole, every wire ends on its pins and stays above the bench.
func _check_attached(tag: String, b: Bench) -> void:
	for part: ComponentInstance in b.inter.get_placed_components():
		if not part.is_mounted():
			continue
		var host: ComponentInstance = part.get_mount_host()
		var holes: Dictionary = part.get_mount()["holes"]
		var worst_mm: float = 0.0
		for pin_id: String in holes:
			var offset: Vector2 = part.component_data.get_mount_offset_mm(pin_id)
			var leg_mm: Vector3 = part.get_position_mm() + Vector3(offset.x, 0.0, offset.y).rotated(
				Vector3.UP, deg_to_rad(part.get_rotation_deg()))
			var hole: Vector2 = PinMounting.get_hole_mm(host, holes[pin_id])
			var hole_mm: Vector3 = host.get_position_mm() + Vector3(hole.x, 0.0, hole.y).rotated(
				Vector3.UP, deg_to_rad(host.get_rotation_deg()))
			worst_mm = maxf(worst_mm, Vector2(leg_mm.x - hole_mm.x, leg_mm.z - hole_mm.z).length())
		_check("%s: %s is over its holes (%.2f mm off)" % [tag, part.instance_id, worst_mm], worst_mm < 0.95)
		_check("%s: %s shows its legs" % [tag, part.instance_id], part.has_visible_leads())
	for wire: WireInstance in b.wm.get_wires():
		var path: PackedVector3Array = wire.get_path_mm()
		_check("%s: wire %s ends on its pins" % [tag, wire.wire_data.get_pair_key()],
			path[0].distance_to(wire.component_a.get_pin_collider_world_position_mm(wire.wire_data.pin_a_id)) < 0.1
			and path[-1].distance_to(wire.component_b.get_pin_collider_world_position_mm(wire.wire_data.pin_b_id)) < 0.1)


## The circuit of SEATS and WIRES without mouse and keyboard, with the switch ON and USB power off.
func _open_circuit(host_id: String) -> Bench:
	var b: Bench = _open_bench()
	var host: ComponentInstance = b.add(host_id, 0.0, HOST_Z_MM)
	for id: String in SEATS[host_id]:
		var seat: Array = SEATS[host_id][id]
		b.inter.start_placement(id)
		b.inter.rotate_active_90(seat[2])
		var data: ComponentData = b.inter.get_ghost_component().component_data
		var at: Vector2 = PinMounting.get_hole_mm(host, seat[1]) - PinMounting.turn(data.get_mount_offset_mm(seat[0]), seat[2])
		b.inter._update_ghost_to_mm(host.get_position_mm() + Vector3(at.x, 0.0, at.y), true)
		b.inter.confirm_placement()
	b.add(BATTERY, BATTERY_MM[host_id].x, BATTERY_MM[host_id].y)
	for wire: Array in WIRES[host_id]:
		b.wire(_end(b, wire[0], host), wire[1], _end(b, wire[2], host), wire[3])
	if host_id == PERFBOARD:
		for bus: Array in BUSES:
			b.inter.add_solder_bus(host, bus[0], bus[1])
	b.find(NANO).set_firmware_code(SKETCH)
	b.set_value(b.find(NANO), McuBoardBehavior.USB_POWER, 0.0)
	b.set_value(b.find(SWITCH), ToggleSwitchBehavior.SWITCH_ON, 1.0)
	return b


func _end(b: Bench, id: String, host: ComponentInstance) -> ComponentInstance:
	return host if id == HOST else b.find(id)


func _check_powered(tag: String, b: Bench, powered: bool, ohm: float = 220.0) -> void:
	var nano: ComponentInstance = b.find(NANO)
	_check_eq(tag + ": Nano powered", b.sim.is_board_powered(nano.instance_id), powered)
	_check_eq(tag + ": sketch runs", b.mcu.is_board_running(nano.instance_id), powered)
	_check_eq(tag + ": LED", b.find(LED).is_led_lit(), powered)
	_check(tag + ": no short", not b.has_short())
	if powered:
		_check_f(tag + ": VIN", b.volts(nano, "VIN"), 9.0)
		_check_f(tag + ": 5V rail", b.volts(nano, "5V"), 5.0)
		_check_f(tag + ": D13 HIGH is 5 V", b.volts(nano, "D13"), 5.0)
		var current_a: float = b.sim.get_led_state(b.find(LED).instance_id)["current_a"]
		_check_f(tag + ": LED current", current_a, 3.0 / ohm, 0.06 * 3.0 / ohm)
	else:
		for pin_id: String in ["5V", "3V3", "D13"]:
			var volts: float = b.volts(nano, pin_id)
			_check("%s: %s is dead (%s)" % [tag, pin_id, volts], is_nan(volts) or volts == 0.0)


# ---------------------------------------------------------------------------
# 1. Library, behaviors & translation
# ---------------------------------------------------------------------------
func _test_library() -> void:
	var registry: ComponentRegistry = _registry()
	_check("The library has no errors: %s" % [registry.get_errors()], registry.get_errors().is_empty())
	_check_eq("48 components", COMPONENTS.size(), 48)
	_check_eq("Exactly the known components", _sorted(registry.get_all().map(
		func(data: ComponentData) -> String: return data.id)), _sorted(COMPONENTS.keys()))
	_check_eq("Exactly the known categories", _sorted(ComponentData.VALID_CATEGORIES), _sorted(CATEGORY_COUNTS.keys()))
	for category: String in CATEGORY_COUNTS:
		_check_eq(category, registry.filter_components("", category).size(), CATEGORY_COUNTS[category])
	_check_eq("Exactly the known pin types", _sorted(ComponentData.VALID_PIN_TYPES), Array(PIN_TYPES))
	_check_eq("Collision Layers 1-4", [
		ComponentFactory.SURFACE_COLLISION_LAYER, ComponentFactory.COMPONENT_COLLISION_LAYER,
		ComponentFactory.PIN_COLLISION_LAYER, ComponentFactory.WIRE_COLLISION_LAYER,
	], [1, 2, 3, 4])

	var programmable: Array = []
	for data: ComponentData in registry.get_all():
		_check_eq(data.id + " category", data.category, COMPONENTS[data.id][0])
		_check(data.id + " pin types", data.pins.all(
			func(pin: Dictionary) -> bool: return PIN_TYPES.has(pin["type"])))
		if data.is_mcu_board():
			programmable.append(data.id)
		_check_eq(data.id + " openings", data.enclosure_cutouts.map(
			func(cutout: Dictionary) -> Array: return [cutout["face"], cutout["shape"]]), CUTOUTS.get(data.id, []))
		for cutout: Dictionary in data.enclosure_cutouts:
			var at: Vector3 = cutout["pos_mm"]
			var size: Vector3 = data.dimensions_mm
			_check(data.id + " opening is at the part, in mm", absf(at.x) <= size.x * 0.5
				and absf(at.z) <= size.z * 0.5 and at.y >= 0.0 and at.y <= size.y)
			if cutout["shape"] == "circle":
				_check(data.id + " opening has a diameter", float(cutout["diameter_mm"]) > 0.0)
			else:
				_check(data.id + " opening has a size", cutout["size_mm"].x > 0.0 and cutout["size_mm"].y > 0.0)
	_check_eq("Exactly 6 programmable boards", _sorted(programmable), Array(MCU_BOARDS))
	for id: String in [BATTERY, SUPPLY]:
		_check(id + " is not programmable", not registry.get_component(id).is_mcu_board())
	for id: String in MCU_BOARDS:
		var data: ComponentData = registry.get_component(id)
		var is_arduino: bool = id in [NANO, "arduino_uno"]
		_check_f(id + " logic level", data.get_logic_v(), 5.0 if is_arduino else 3.3)
		_check_eq(id + " ADC range", data.get_adc_max(), 1023 if is_arduino else 4095)
		_check_eq(id + " has VIN", not data.get_external_power().is_empty(), is_arduino)


func _test_behaviors() -> void:
	var b: Bench = _open_bench()
	for id: String in COMPONENTS:
		var part: ComponentInstance = b.add(id, 0.0)
		var behavior: ComponentBehavior = part.get_behavior()
		_check_eq(id + " behavior", (behavior.get_script() as Script).resource_path.get_file().get_basename(),
			COMPONENTS[id][1])
		_check(id + " has its own object", behavior.component == part)
		# State goes through a snapshot and a file entry without a change
		var snapshot: Dictionary = behavior.get_snapshot().duplicate(true)
		behavior.apply_snapshot(snapshot)
		_check_eq(id + " snapshot", behavior.get_snapshot(), snapshot)
		var entry: Dictionary = {}
		behavior.write_entry(entry)
		behavior.read_entry(entry)
		_check_eq(id + " file entry", behavior.get_snapshot(), snapshot)
		_check_eq(id + " USB Power in the Inspector", b.inspector.is_usb_power_control_visible() if _select(b, part) else null,
			MCU_BOARDS.has(id))
		_check_eq(id + " Resistance in the Inspector", b.inspector.get_resistance_section().row.is_visible_in_tree(),
			id in [R220, R10K])
		_check_eq(id + " Switch in the Inspector", b.inspector.is_switch_control_visible(), id == SWITCH)
		b.inter.clear_workbench()
	b.close()


func _select(b: Bench, part: ComponentInstance) -> bool:
	b.inter.select_component(part)
	return b.inter.get_selected_component() == part


## tr() in instances and Loc.t() in static functions, seen where the user sees them.
func _test_translation() -> void:
	var locale: String = TranslationServer.get_locale()
	_check_eq("English is the key", [tr("No power"), Loc.t("No power")], ["No power", "No power"])
	var ukrainian := Translation.new()
	ukrainian.locale = "xx_TEST"
	ukrainian.add_message("No power", "Немає живлення")
	ukrainian.add_message("Every pin must sit on a hole of the board", "Кожна ніжка має стояти в отворі плати")
	TranslationServer.add_translation(ukrainian)
	TranslationServer.set_locale("xx_TEST")

	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(PERFBOARD, 0.0, HOST_Z_MM)
	b.look_at(0.0, HOST_Z_MM, 200.0)
	await _settle()
	b.inter.start_placement(R220)
	var edge: Vector2 = b.seat_pos(b.inter.get_ghost_component().component_data, "LEAD_B", board, "A5", 0)
	b.motion(edge)
	b.click_at(edge)
	_check_eq("Loc.t(): why the part does not fit", b.hud.get_toast_text(), "Кожна ніжка має стояти в отворі плати")
	b.key(KEY_ESCAPE)
	var nano: ComponentInstance = b.add(NANO, 100.0)
	b.set_value(nano, McuBoardBehavior.USB_POWER, 0.0)
	b.inter.select_component(nano)
	b.key(KEY_P)
	_check_eq("tr(): the Inspector readout", b.inspector.get_board_power_text(), "Немає живлення")
	_check_eq("No translation: English", tr("Flip the board back before mounting parts on it"),
		"Flip the board back before mounting parts on it")
	b.close()
	TranslationServer.set_locale(locale)
	TranslationServer.remove_translation(ukrainian)
	_check_eq("Back to English", Loc.t("No power"), "No power")


# ---------------------------------------------------------------------------
# 2. The circuit, built with mouse and keyboard
# ---------------------------------------------------------------------------
## Picks a part from the library, turns it with R and puts it down with a click.
func _place_by_hand(b: Bench, id: String, turns: int, target: Callable) -> ComponentInstance:
	var library: ComponentLibrary = b.hud.get_component_library()
	var search: LineEdit = library.find_child("SearchInput", true, false)
	b.click(b.hud.get_dock().parts_tile)
	await _frames()
	b.click(search)
	search.select_all()
	b.type(b.root.call("get_component_registry").get_component(id).name)
	await _frames()
	var cards: Array = library.find_children("*", "Button", true, false).filter(
		func(card: Button) -> bool: return card.get_meta("component_id", "") == id)
	_check_eq("The search finds " + id, cards.size(), 1)
	b.click(cards[0])
	_check_eq("The card picks up " + id, b.inter.get_mode(), WorkbenchInteraction.Mode.PLACING)
	for i: int in turns:
		b.key(KEY_R)
	var at: Vector2 = target.call(b.inter.get_ghost_component().component_data)
	b.motion(at)
	b.click_at(at)
	await _settle()
	return b.find(id)


func _test_built_by_hand(host_id: String) -> void:
	var tag: String = host_id + " by hand"
	var b: Bench = _open_bench()
	var on_mat := func(_data: ComponentData, x_mm: float, z_mm: float) -> Vector2: return b.screen(Vector3(x_mm, MAT_Y_MM, z_mm))
	b.look_at(0.0, 0.0, 270.0 if host_id == BREADBOARD else 200.0)
	await _settle()
	var host: ComponentInstance = await _place_by_hand(b, host_id, 0, on_mat.bind(0.0, HOST_Z_MM))
	_check(tag + ": the board is on the mat", host != null and absf(host.get_position_mm().y - MAT_Y_MM) < 0.001)
	for id: String in SEATS[host_id]:
		var seat: Array = SEATS[host_id][id]
		var part: ComponentInstance = await _place_by_hand(b, id, seat[2],
			func(data: ComponentData) -> Vector2: return b.seat_pos(data, seat[0], host, seat[1], seat[2]))
		_check("%s: %s is mounted" % [tag, id], part != null and part.get_mount_host() == host)
		if part == null or not part.is_mounted():
			b.close()
			return
		_check_eq("%s: %s sits in the clicked hole" % [tag, id], part.get_mount()["holes"][seat[0]], seat[1])
	await _place_by_hand(b, BATTERY, 0, on_mat.bind(BATTERY_MM[host_id].x, BATTERY_MM[host_id].y))
	var nano: ComponentInstance = b.find(NANO)
	if host_id == BREADBOARD:
		var sides: Dictionary = {}
		for hole: String in nano.get_mount()["holes"].values():
			sides[hole.left(1)] = int(sides.get(hole.left(1), 0)) + 1
		_check_eq(tag + ": the Nano straddles the trench", sides, { "H": 15, "D": 15 })

	b.key(KEY_2)
	for wire: Array in WIRES[host_id]:
		var from: ComponentInstance = _end(b, wire[0], host)
		var to: ComponentInstance = _end(b, wire[2], host)
		b.click_pin(from, wire[1])
		b.click_pin(to, wire[3])
		_check("%s: wire %s - %s" % [tag, wire[1], wire[3]], b.wm.has_wire_between(from, wire[1], to, wire[3]))
	b.key(KEY_1)
	b.look_at(0.0, 0.0, 270.0 if host_id == BREADBOARD else 200.0)

	# The value of the resistor, typed into the Inspector
	b.click_at(b.part_pos(b.find(R220)))
	_check_eq(tag + ": a click selects the resistor", b.inter.get_selected_component(), b.find(R220))
	await _frames()
	await b.type_into(b.inspector.get_resistance_section().spin, "%d" % int(TYPED_OHM))
	_check_f(tag + ": typed resistance", b.find(R220).get_behavior().get_value(ResistorBehavior.RESISTANCE), TYPED_OHM)

	# USB Power, clicked in the Inspector, and the sketch
	b.click_at(b.part_pos(nano))
	_check_eq(tag + ": a click selects the Nano", b.inter.get_selected_component(), nano)
	await _frames()
	b.click(b.inspector.get_usb_power_button())
	_check_eq(tag + ": USB Power is off", nano.get_behavior().get_value(McuBoardBehavior.USB_POWER), 0.0)
	b.key(KEY_K)
	b.panel.get_code_edit().grab_focus()
	b.type(SKETCH)
	await _frames()
	_check_eq(tag + ": the typed sketch is stored", nano.get_firmware_code(), SKETCH)
	b.key(KEY_ESCAPE)
	b.key(KEY_ESCAPE if b.panel.is_open() else KEY_1)

	var switch_part: ComponentInstance = b.find(SWITCH)
	if host_id == PERFBOARD:
		await _solder_by_hand(tag, b, host)
	b.key(KEY_P)
	_check(tag + ": P starts it", b.simulating())
	_check_powered(tag + ", switch off", b, false)
	await _settle()
	# Nothing is stepped here: power has to follow within the click itself
	for i: int in 2:
		b.click_at(b.part_pos(switch_part))
		_check_powered(tag + ", switched on", b, true, TYPED_OHM)
		b.step(0.05)
		b.click_at(b.part_pos(switch_part))
		_check_powered(tag + ", switched off", b, false)
		var text: String = b.panel.get_serial_text()
		b.step(0.05)
		_check_eq(tag + ": silent without power", b.panel.get_serial_text(), text)
	_check_eq(tag + ": every start runs setup() again", b.panel.get_serial_text().count("boot"), 2)
	b.click_at(b.part_pos(switch_part))
	b.key(KEY_P)
	_check(tag + ": P stops it", not b.simulating() and not b.find(LED).is_led_lit())
	_check(tag + ": the switch keeps its position", (switch_part.get_behavior() as ToggleSwitchBehavior).is_on)
	_check_attached(tag, b)

	# All of it is in the history
	var built: Dictionary = _snapshot(b)
	var steps: int = b.history.get_undo_count()
	while b.history.can_undo():
		b.key(KEY_Z, true)
	_check(tag + ": Ctrl+Z empties the bench", b.inter.get_placed_components().is_empty() and b.wm.get_wires().is_empty())
	while b.history.can_redo():
		b.key(KEY_Y, true)
	_check_eq(tag + ": Ctrl+Y brings everything back", _snapshot(b), built)
	_check_eq(tag + ": in as many steps", b.history.get_undo_count(), steps)
	b.key(KEY_P)
	_check_powered(tag + ", after undo and redo", b, true, TYPED_OHM)
	b.close()


## Unsoldered legs have no contact. Then every joint is made on the flipped board with the mouse.
func _solder_by_hand(tag: String, b: Bench, host: ComponentInstance) -> void:
	b.set_value(b.find(SWITCH), ToggleSwitchBehavior.SWITCH_ON, 1.0)
	b.key(KEY_P)
	_check_powered(tag + ", not soldered", b, false)
	var hover: Dictionary = b.root.call("_format_live_pin_hover_info", {
		"component_instance": host, "pin_id": "L7", "readout": "x",
	})
	_check_eq(tag + ": an unsoldered pad says so", hover["sim_state_label"], "Floating (Unsoldered)")
	b.key(KEY_P)
	b.set_value(b.find(SWITCH), ToggleSwitchBehavior.SWITCH_ON, 0.0)

	b.click_at(b.pin_pos(host, "L16"))
	_check_eq(tag + ": a click selects the board", b.inter.get_selected_component(), host)
	b.key(KEY_F)
	_check(tag + ": F flips the board", host.is_board_flipped())
	await _settle()
	b.key(KEY_3)
	for part: ComponentInstance in host.get_mounted_parts():
		for pad: String in part.get_mount()["holes"].values():
			b.click_at(b.pin_pos(host, pad))
			_check("%s: pad %s of %s can be soldered from below" % [tag, pad, part.component_data.id], host.has_pin_contact(pad))
	for bus: Array in BUSES:
		b.drag(b.pin_pos(host, bus[0]), b.pin_pos(host, bus[1]))
		_check("%s: a drag joins %s - %s" % [tag, bus[0], bus[1]], host.get_solder().get_bus(bus[0]).has(bus[1]))
	b.key(KEY_1)
	b.inter.select_component(host)
	b.key(KEY_F)
	_check(tag + ": F flips it back", not host.is_board_flipped())
	await _settle()


# ---------------------------------------------------------------------------
# 3. Boards with mounted parts
# ---------------------------------------------------------------------------
func _test_board_edits(host_id: String) -> void:
	var tag: String = host_id + " edited"
	var b: Bench = _open_circuit(host_id)
	var host: ComponentInstance = b.find(host_id)
	var free_pin: String = "J63" if host_id == BREADBOARD else "L16"
	b.look_at(0.0, 10.0, 270.0)
	await _settle()
	b.history.clear()
	var states: Array[Dictionary] = [_snapshot(b)]

	# Move
	b.drag(b.pin_pos(host, free_pin), b.screen(Vector3(12.7, MAT_Y_MM, 30.48)))
	_check(tag + ": the drag moved it (%s)" % host.get_position_mm(),
		Vector2(host.get_position_mm().x - 12.7, host.get_position_mm().z - 30.48).length() < 2.6)
	_check_attached(tag + ", moved", b)
	states.append(_snapshot(b))
	# Rotate
	await _settle()
	b.key(KEY_R)
	_check_f(tag + ": R turned it", host.get_rotation_deg(), 90.0, 0.01)
	_check_attached(tag + ", turned", b)
	states.append(_snapshot(b))
	for i: int in states.size():
		_check(tag + ": step %d changed the bench" % i, i == 0 or states[i] != states[i - 1])
	b.key(KEY_P)
	_check_powered(tag + ", moved and turned", b, true)
	b.key(KEY_P)

	# Duplicate: a free copy of a mounted part with its value, and a board without its parts
	var resistor: ComponentInstance = b.find(R220)
	b.set_value(resistor, ResistorBehavior.RESISTANCE, 4700.0)
	states.append(_snapshot(b))
	b.inter.select_component(resistor)
	b.key(KEY_D, true)
	var copy: ComponentInstance = b.inter.get_selected_component()
	_check(tag + ": Ctrl+D makes a free copy", copy != resistor and copy.component_data.id == R220 and not copy.is_mounted())
	_check_f(tag + ": on the mat", copy.get_position_mm().y, MAT_Y_MM)
	_check_f(tag + ": with its value", copy.get_behavior().get_value(ResistorBehavior.RESISTANCE), 4700.0)
	_check(tag + ": the original stays", resistor.get_mount_host() == host)
	states.append(_snapshot(b))
	b.inter.select_component(host)
	b.key(KEY_D, true)
	var twin: ComponentInstance = b.inter.get_selected_component()
	_check(tag + ": the board copy is empty", twin != host and twin.component_data.id == host_id and twin.get_mounted_parts().is_empty())
	_check_eq(tag + ": the parts stay on the first board", host.get_mounted_parts().size(), 4)
	states.append(_snapshot(b))

	# Flip Board [F] works on perfboards only and carries the parts
	b.inter.select_component(b.find(NANO))
	b.key(KEY_F)
	_check_eq(tag + ": F on a mounted part", host.is_board_flipped(), host_id == PERFBOARD)
	if host.is_board_flipped():
		_check(tag + ": the Nano hangs below", b.find(NANO).global_transform.basis.y.y < -0.99)
		_check_attached(tag + ", flipped", b)
		b.key(KEY_R)
		b.key(KEY_G)
		_check_eq(tag + ": no move or turn while flipped", _snapshot(b), states[-1])
		b.key(KEY_P)
		_check_powered(tag + ", flipped", b, true, 4700.0)
		b.key(KEY_P)
		b.inter.select_component(b.find(NANO))
		b.key(KEY_F)
	_check(tag + ": component side up", not host.is_board_flipped() and b.find(NANO).global_transform.basis.y.y > 0.99)

	# Delete the board: its parts drop
	b.inter.select_component(host)
	b.key(KEY_DELETE)
	_check(tag + ": the parts drop onto the mat", b.inter.get_placed_components().all(
		func(part: ComponentInstance) -> bool: return not part.is_mounted() and absf(part.get_position_mm().y - MAT_Y_MM) < 0.001))
	states.append(_snapshot(b))

	for lap: int in 2:
		for i: int in range(states.size() - 2, -1, -1):
			b.key(KEY_Z, true)
			_check_eq("%s: lap %d, undo to %d" % [tag, lap, i], _snapshot(b), states[i])
		_check_attached(tag + ", undone", b)
		for i: int in range(1, states.size()):
			b.key(KEY_Y, true)
			_check_eq("%s: lap %d, redo to %d" % [tag, lap, i], _snapshot(b), states[i])
	b.key(KEY_Z, true)
	b.key(KEY_P)
	_check_powered(tag + ", board restored", b, true, 4700.0)
	b.close()


func _test_occupied() -> void:
	for host_id: String in HOSTS:
		var b: Bench = _open_circuit(host_id)
		var host: ComponentInstance = b.find(host_id)
		b.look_at(0.0, 10.0, 270.0)
		await _settle()
		var before: Dictionary = _snapshot(b)
		var used: String = b.find(LED).get_mount()["holes"]["A"]
		b.inter.start_placement(LED)
		var at: Vector2 = b.seat_pos(b.inter.get_ghost_component().component_data, "A", host, used, 0)
		b.motion(at)
		b.click_at(at)
		_check(host_id + ": an occupied hole is refused (%s)" % b.hud.get_toast_text(),
			b.hud.is_toast_error() and b.hud.get_toast_text().contains(used))
		_check_eq(host_id + ": the part stays in hand", b.inter.get_mode(), WorkbenchInteraction.Mode.PLACING)
		b.key(KEY_ESCAPE)
		_check_eq(host_id + ": nothing was placed", _snapshot(b), before)
		b.close()


## A leg feeds the hole it sits in: at once on the breadboard, after soldering on the perfboard.
func _test_contacts() -> void:
	for host_id: String in HOSTS:
		var b: Bench = _open_circuit(host_id)
		var host: ComponentInstance = b.find(host_id)
		var resistor: ComponentInstance = b.find(R220)
		var hole: String = resistor.get_mount()["holes"]["LEAD_A"]
		b.inter.clear_solder(host)
		for wire: WireInstance in b.wm.get_wires().duplicate():
			b.wm.remove_wire(wire)
		b.wire(b.find(BATTERY), "+9V", resistor, "LEAD_A")
		b.run()
		if host_id == PERFBOARD:
			_check("An unsoldered leg does not feed its pad", is_nan(b.volts(host, hole)))
			b.run(false)
			b.inter.solder_pad(host, hole)
			b.run()
		_check_f(host_id + ": the leg feeds its hole", b.volts(host, hole), 9.0)
		b.close()


# ---------------------------------------------------------------------------
# 4. Arduino Nano
# ---------------------------------------------------------------------------
## 5 V logic and a 10-bit ADC, all of it powered by the battery alone.
func _test_nano_logic_and_adc() -> void:
	var b: Bench = _open_circuit(BREADBOARD)
	var nano: ComponentInstance = b.find(NANO)
	var pot: ComponentInstance = b.add("potentiometer_10k", 60.0, -60.0)
	b.wire(nano, "5V", pot, "PIN_1")
	b.wire(nano, "GND", pot, "PIN_3")
	b.wire(nano, "A0", pot, "WIPER")
	b.run()
	_check_eq("LED_BUILTIN is D13", b.mcu.get_runtime(nano.instance_id).get_pin_states().keys(), ["D13"])
	_check("The L LED glows", (nano.get_behavior() as ArduinoNanoBehavior).led_material.emission_enabled)
	for spec: Array in [[1.0, 0], [0.75, 256], [0.5, 512], [0.25, 767], [0.0, 1023]]:
		b.inter.set_wiper_position(pot, spec[0])
		b.step(0.05)
		_check("analogRead at %s: %s, about %d" % [spec[0], b.last_line(), spec[1]], absi(int(b.last_line()) - int(spec[1])) <= 1)
	b.inter.select_component(nano)
	_check_eq("The Inspector names the supply", b.inspector.get_board_power_text(), "VIN 9.00 V")
	b.close()


func _test_vin_limits_and_shorts() -> void:
	# A divider for VIN: 9 V * 10k / (10k + R)
	for spec: Array in [[1.0, true], [4900.0, true], [5100.0, false], [10000.0, false]]:
		var b: Bench = _open_bench()
		var nano: ComponentInstance = b.add(NANO, -100.0)
		var battery: ComponentInstance = b.add(BATTERY, 0.0)
		var upper: ComponentInstance = b.add(R220, 60.0)
		var lower: ComponentInstance = b.add(R10K, 100.0)
		nano.set_firmware_code(SKETCH)
		b.set_value(nano, McuBoardBehavior.USB_POWER, 0.0)
		b.set_value(upper, ResistorBehavior.RESISTANCE, spec[0])
		b.wire(battery, "+9V", upper, "LEAD_A")
		b.wire(upper, "LEAD_B", nano, "VIN")
		b.wire(lower, "LEAD_A", nano, "VIN")
		b.wire(lower, "LEAD_B", nano, "GND")
		b.wire(battery, "GND", nano, "GND_2")
		b.run()
		_check_f("VIN behind %s Ω" % spec[0], b.volts(nano, "VIN"), 90000.0 / (10000.0 + float(spec[0])), 0.01)
		_check_eq("Runs behind %s Ω" % spec[0], b.mcu.is_board_running(nano.instance_id), spec[1])
		b.close()

	# 9 V on VIN is not enough without the common GND
	var b: Bench = _open_circuit(BREADBOARD)
	b.wm.remove_wire(b.wm.get_wires().filter(
		func(wire: WireInstance) -> bool: return wire.wire_data.pin_a_id == "A23")[0])
	b.run()
	_check_powered("Nano without GND", b, false)
	b.close()

	# A real short is still one, but only while the switch feeds it
	b = _open_circuit(BREADBOARD)
	b.wire(b.find(BREADBOARD), "J22", b.find(BREADBOARD), "RAIL_TOP_NEG_10")
	b.run()
	_check_powered("9 V on VIN", b, true)
	b.run(false)
	b.wire(b.find(BREADBOARD), "I20", b.find(BREADBOARD), "RAIL_BOT_NEG_10")
	b.run()
	_check("VIN on GND is a short", b.has_short() and not b.find(LED).is_led_lit())
	b.set_value(b.find(SWITCH), ToggleSwitchBehavior.SWITCH_ON, 0.0)
	_check_powered("The switch opens the short", b, false)
	b.close()


func _test_usb_and_vin_together() -> void:
	var b: Bench = _open_circuit(PERFBOARD)
	var nano: ComponentInstance = b.find(NANO)
	b.set_value(nano, McuBoardBehavior.USB_POWER, 1.0)
	b.run()
	_check_powered("USB and VIN", b, true)
	b.inter.select_component(nano)
	b.inspector.get_usb_power_button().button_pressed = false
	_check_powered("VIN takes over", b, true)
	_check_eq("Without a restart", b.panel.get_serial_text().count("boot"), 1)
	b.set_value(b.find(SWITCH), ToggleSwitchBehavior.SWITCH_ON, 0.0)
	_check_powered("Neither", b, false)
	b.inspector.get_usb_power_button().button_pressed = true
	_check_eq("USB brings it back", b.mcu.is_board_running(nano.instance_id), true)
	_check("With a restart", b.panel.get_serial_text().count("boot") == 2 and not b.has_short())
	b.close()


# ---------------------------------------------------------------------------
# 5. Resistors
# ---------------------------------------------------------------------------
func _test_resistor(id: String) -> void:
	var digit: Array[Color] = ResistorBehavior.DIGIT_COLORS
	var gold: Color = ResistorBehavior.GOLD_COLOR
	var default_ohm: float = 220.0 if id == R220 else 10000.0
	var b: Bench = _open_bench()
	var supply: ComponentInstance = b.add(SUPPLY, -100.0)
	var part: ComponentInstance = b.add(id, 0.0)
	var load_part: ComponentInstance = b.add(R10K, 60.0)
	var led: ComponentInstance = b.add(LED, 100.0)
	b.wire(supply, "5V", part, "LEAD_A")
	b.wire(part, "LEAD_B", load_part, "LEAD_A")
	b.wire(load_part, "LEAD_B", supply, "GND")
	var behavior := part.get_behavior() as ResistorBehavior
	_check_f(id + " default", behavior.resistance_ohm, default_ohm)
	b.run()
	for spec: Array in [ # Ω, bands
		[default_ohm, [2, 2, 1] if id == R220 else [1, 0, 3]], [330.0, [3, 3, 1]], [1000.0, [1, 0, 2]],
		[4700.0, [4, 7, 2]], [1000000.0, [1, 0, 5]],
	]:
		var ohm: float = spec[0]
		var bands: Array = (spec[1] as Array).map(func(i: int) -> Color: return digit[i])
		b.set_value(part, ResistorBehavior.RESISTANCE, ohm)
		_check_eq("%s bands at %s" % [id, ohm], Array(behavior.get_shown_band_colors()), bands + [gold])
		_check_f("%s divider at %s" % [id, ohm], b.volts(part, "LEAD_B"), 50000.0 / (10000.0 + ohm), 0.002)
	b.run(false)
	b.wire(part, "LEAD_B", led, "A")
	b.wire(led, "K", supply, "GND")
	b.run()
	var last_a: float = INF
	for ohm: float in [220.0, 1000.0, 10000.0]:
		b.set_value(part, ResistorBehavior.RESISTANCE, ohm)
		var current_a: float = b.sim.get_led_state(led.instance_id)["current_a"]
		# The other resistor is in parallel to the LED
		_check_f("%s: I = U / R at %s" % [id, ohm], current_a, (5.0 - b.volts(led, "A")) / ohm - b.volts(led, "A") / 10000.0, 0.00005)
		_check("%s: less current at %s" % [id, ohm], current_a < last_a)
		last_a = current_a
	b.close()


# ---------------------------------------------------------------------------
# 6. Wire bends
# ---------------------------------------------------------------------------
func _test_bends() -> void:
	var b: Bench = _open_bench()
	var wire: WireInstance = b.wire(b.add(R220, -40.0, 0.0), "LEAD_B", b.add(R10K, 40.0, 0.0), "LEAD_A")
	b.look_at(0.0, 0.0, 200.0)
	await _settle()
	var arch: PackedVector3Array = wire.get_path_mm()
	@warning_ignore("integer_division")
	b.click_at(b.screen(arch[arch.size() / 2]))
	_check_eq("A click selects the wire", b.inter.get_selected_wire(), wire)
	await _frames()
	var section: InspectorWireBends = b.inspector.get_wire_bends()
	b.click(section.add_button)
	_check_eq("Add Bend", wire.wire_data.bends_mm.size(), 1)
	await _frames()
	var wanted := Vector3(5.5, 790.0, 30.0)
	for axis: int in 3:
		await b.type_into(section.get_field(0, axis), "%.1f" % wanted[axis])
		await _frames()
	_check_eq("X, Y and Z were typed", wire.wire_data.bends_mm, PackedVector3Array([wanted]))
	var nearest_mm: float = INF
	for point: Vector3 in wire.get_path_mm():
		nearest_mm = minf(nearest_mm, point.distance_to(wanted))
	_check("The wire passes the bend (%.2f mm)" % nearest_mm, nearest_mm < 3.0)

	# Below the bench is not possible
	await b.type_into(section.get_field(0, 1), "100")
	_check("The bend stays above the mat (%s)" % wire.wire_data.bends_mm[0].y, wire.wire_data.bends_mm[0].y >= MAT_Y_MM)
	b.inter.set_wire_bends_mm(wire, PackedVector3Array([Vector3(0.0, -500.0, 20.0), Vector3(20.0, 9000.0, 20.0)]))
	for point: Vector3 in wire.get_path_mm():
		_check("The wire stays over the bench (%s)" % point, point.y >= MAT_Y_MM and point.y <= MAT_Y_MM + 201.0)

	var bent: Dictionary = _snapshot(b)
	while b.history.can_undo():
		b.key(KEY_Z, true)
	_check("Ctrl+Z gives the arch back", b.wm.get_wires()[0].wire_data.bends_mm.is_empty() and b.wm.get_wires()[0].get_path_mm() == arch)
	while b.history.can_redo():
		b.key(KEY_Y, true)
	_check_eq("Ctrl+Y bends it again", _snapshot(b), bent)
	var saved: Dictionary = b.root.call("save_project", "bends", TEST_DIR)
	b.inter.clear_workbench()
	_check("A bent wire loads", b.root.call("load_project", saved["path"])["ok"])
	_check_eq("With its bends", _snapshot(b), bent)
	b.close()
	_remove_test_dir()


# ---------------------------------------------------------------------------
# 7. Projects
# ---------------------------------------------------------------------------
func _project_path() -> String:
	return "%s/%s.microlab.json" % [TEST_DIR, PROJECT_NAME]


func _remove_test_dir() -> void:
	if not DirAccess.dir_exists_absolute(TEST_DIR):
		return
	for file_name: String in DirAccess.get_files_at(TEST_DIR):
		DirAccess.remove_absolute(TEST_DIR.path_join(file_name))
	DirAccess.remove_absolute(TEST_DIR)


## Saved with the Save window (the perfboard flipped), loaded on a running bench and from the Main Menu.
func _test_round_trip(host_id: String) -> void:
	var tag: String = host_id + " saved"
	var b: Bench = _open_circuit(host_id)
	b.root.call("set_projects_dir", TEST_DIR)
	b.set_value(b.find(R220), ResistorBehavior.RESISTANCE, 680.0)
	b.inter.set_wire_bends_mm(b.wm.get_wires()[0], PackedVector3Array([Vector3(10.0, 795.0, -20.0), Vector3(20.5, 790.0, 0.0)]))
	var before: Dictionary = _snapshot(b)
	b.inter.select_component(b.find(host_id))
	b.key(KEY_F)
	_check_eq(tag + ": flipped", b.find(host_id).is_board_flipped(), host_id == PERFBOARD)
	await _frames()
	b.click(b.hud.find_child("SaveProjectButton", true, false))
	b.type(PROJECT_NAME)
	b.key(KEY_ENTER)
	_check(tag + ": Enter saves the project", FileAccess.file_exists(_project_path()))
	b.close()

	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_project_path()))
	_check_eq(tag + ": schema version stays 1", int(saved["schema_version"]), 1)
	var optional: Dictionary = {}
	for entry: Dictionary in (saved["components"] as Array) + (saved["wires"] as Array):
		for field: String in ["usb_powered", "resistance_ohm", "switch_on", "mount", "bends_mm"]:
			optional[field] = int(optional.get(field, 0)) + int(entry.has(field))
	_check_eq(tag + ": only what differs is written", optional,
		{ "usb_powered": 1, "resistance_ohm": 1, "switch_on": 1, "mount": 4, "bends_mm": 1 })

	b = _open_circuit(BREADBOARD)
	b.run()
	var loaded: Dictionary = b.root.call("load_project", _project_path())
	_check(tag + ": loads: %s" % loaded["error"], loaded["ok"] and not b.simulating())
	_check_loaded(tag + ", loaded", b, before)
	b.close()
	await _open_menu()
	(current_scene.call("get_open_project_panel") as OpenProjectPanel).set_projects_dir(TEST_DIR)
	b = await _load_from_menu("LoadProjectButton_0")
	_check(tag + ": a message confirms it", b.hud.get_toast_text().contains(PROJECT_NAME) and not b.hud.is_toast_error())
	_check_loaded(tag + ", from the menu", b, before)
	unload_current_scene()
	await _frames()
	_remove_test_dir()


func _check_loaded(tag: String, b: Bench, before: Dictionary) -> void:
	_check_eq(tag + ": identical", _snapshot(b), before)
	_check(tag + ": component side up", b.inter.get_placed_components().all(
		func(part: ComponentInstance) -> bool: return not part.is_board_flipped() and part.global_transform.basis.y.y > 0.99))
	_check(tag + ": loading is no Undo step", not b.history.can_undo())
	_check_attached(tag, b)
	b.key(KEY_P)
	_check_powered(tag, b, true, 680.0)
	b.key(KEY_P)


func _open_menu() -> void:
	change_scene_to_file(MENU_SCENE)
	await _frames()


## Clicks Open Project and then a Load button, and returns the workshop that opens.
func _load_from_menu(button_name: String) -> Bench:
	_click_in_menu("OpenProjectButton")
	await _frames()
	var button: Button = current_scene.find_child(button_name, true, false)
	var parent: Node = button.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			(parent as ScrollContainer).ensure_control_visible(button)
		parent = parent.get_parent()
	await _frames()
	_click_in_menu(button_name)
	await _frames()
	_check_eq(button_name + " opens the workshop", current_scene.scene_file_path, WORKSHOP_SCENE)
	current_scene.set_process(false)
	return Bench.new(current_scene as Node3D)


func _click_in_menu(button_name: String) -> void:
	var at: Vector2 = (current_scene.find_child(button_name, true, false) as Button).get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		current_scene.get_viewport().push_input(ev, true)


## The examples 01 to 04 are v0.3 files: on USB, with default resistors, free parts and plain wires.
## 05 and 06 run from the battery, all others from USB.
func _test_all_examples() -> void:
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_check_eq("20 built-in examples", examples.size(), 20)
	for i: int in examples.size():
		var tag: String = examples[i]["file_name"]
		var b: Bench = _open_bench()
		var loaded: Dictionary = b.root.call("load_project", examples[i]["path"])
		_check(tag + ": loads %s" % loaded["error"], loaded["ok"])
		var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(examples[i]["path"]))
		var again: Dictionary = JSON.parse_string(JSON.stringify(ProjectSerializer.serialize_state(
			file["project_name"], b.inter.get_placed_components(), b.wm.get_wires())))
		for list_name: String in ["components", "wires"]:
			_check_eq("%s: %s are the same when saved again" % [tag, list_name], again[list_name], file[list_name])
		for part: ComponentInstance in b.inter.get_placed_components():
			var value: String = "%s: %s" % [tag, part.instance_id]
			if part.is_mcu_board():
				_check_eq(value + " on USB", part.get_behavior().get_value(McuBoardBehavior.USB_POWER), float(not i in [4, 5]))
			if part.get_behavior() is ResistorBehavior and i < 4:
				var ohm: float = 220.0 if part.component_data.id == R220 else 10000.0
				if tag.begins_with("04_"):
					# The divider on ECHO of the HC-SR04
					ohm = 1000.0 if part.component_data.id == R220 else 2000.0
				_check_f(value + " value", part.get_behavior().get_value(ResistorBehavior.RESISTANCE), ohm)
			if i < 4:
				_check(value + " is free", not part.is_mounted())
		_check_attached(tag, b)
		for wire: WireInstance in b.wm.get_wires():
			_check(tag + ": wires stay above the bench", Array(wire.get_path_mm()).all(
				func(point: Vector3) -> bool: return point.y >= MAT_Y_MM))
		b.run()
		b.step(1.0)
		_check(tag + ": runs without a short or overcurrent", b.simulating() and not b.has_short() and not b.sim.has_overcurrent())
		_check(tag + ": no errors on the serial monitor", not b.panel.get_serial_text().contains("[ERROR]"))
		for part: ComponentInstance in b.inter.get_placed_components():
			if part.is_mcu_board():
				_check(tag + ": the sketch runs", b.mcu.is_board_running(part.instance_id))
		b.close()


func _test_examples_from_menu() -> void:
	for spec: Array in [[4, BREADBOARD, 330.0], [5, PERFBOARD, 470.0]]:
		await _open_menu()
		var b: Bench = await _load_from_menu("LoadExampleButton_%d" % spec[0])
		var tag: String = "Example %d" % (spec[0] + 1)
		var nano: ComponentInstance = b.find(NANO)
		var led: ComponentInstance = b.find(LED)
		_check_eq(tag + ": the Nano is on its board", nano.get_mount_host(), b.find(spec[1]))
		_check(tag + ": it has bent wires", b.wm.get_wires().any(
			func(wire: WireInstance) -> bool: return not wire.wire_data.bends_mm.is_empty()))
		_check_f(tag + ": custom resistor", b.find(R220).get_behavior().get_value(ResistorBehavior.RESISTANCE), spec[2])
		if spec[1] == PERFBOARD:
			for part: ComponentInstance in b.find(PERFBOARD).get_mounted_parts():
				_check(tag + ": every leg is soldered", part.get_mount()["holes"].values().all(
					func(pad: String) -> bool: return b.find(PERFBOARD).has_pin_contact(pad)))
		b.look_at(0.0, 20.0, 250.0)
		await _settle()
		b.key(KEY_P)
		_check(tag + ": runs from the battery", b.sim.is_board_powered(nano.instance_id) and not b.has_short())
		_check(tag + ": the LED comes on", _lights_up(b, led))
		b.click_at(b.part_pos(b.find(SWITCH)))
		_check(tag + ": the switch cuts the power", not b.sim.is_board_powered(nano.instance_id) and not _lights_up(b, led))
		b.click_at(b.part_pos(b.find(SWITCH)))
		_check(tag + ": and brings it back", b.sim.is_board_powered(nano.instance_id) and _lights_up(b, led))
		unload_current_scene()
		await _frames()


func _lights_up(b: Bench, led: ComponentInstance) -> bool:
	for i: int in 100:
		b.step(0.02)
		if led.is_led_lit():
			return true
	return false


## A file as v0.3 wrote it, with the breadboard holes that had other names then.
func _test_legacy_project() -> void:
	var parts: Array = []
	for spec: Array in [["esp32_wroom_32", -100.0, 90.0], [BREADBOARD, 0.0, 0.0], [R220, 0.0, -60.0], [R10K, 40.0, -60.0], [LED, 80.0, -60.0]]:
		parts.append({
			"instance_id": spec[0] + "_1", "component_id": spec[0], "pos_mm": [spec[1], MAT_Y_MM, spec[2]], "rot_y_deg": 0.0,
		})
	parts[0]["firmware_code"] = "void setup() { pinMode(4, OUTPUT); digitalWrite(4, HIGH); }\nvoid loop() { delay(1); }"
	var wires: Array = []
	for wire: Array in [
		["esp32_wroom_32", "GPIO4", BREADBOARD, "A10"], ["esp32_wroom_32", "GND_1", BREADBOARD, "RAIL_TOP_NEG_L"],
		[BREADBOARD, "B10", R220, "LEAD_A"], [R220, "LEAD_B", LED, "A"], [LED, "K", BREADBOARD, "RAIL_TOP_NEG_R"],
	]:
		wires.append({
			"from_instance_id": wire[0] + "_1", "from_pin_id": _legacy_pin(wire[0], wire[1]),
			"to_instance_id": wire[2] + "_1", "to_pin_id": wire[3], "color": "#f0c419",
		})
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	var file: FileAccess = FileAccess.open(_project_path(), FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"schema_version": 1, "project_name": PROJECT_NAME, "saved_at": "2026-12-23T12:00:00",
		"components": parts, "wires": wires,
	}))
	file.close()
	var b: Bench = _open_bench()
	var loaded: Dictionary = b.root.call("load_project", _project_path())
	_check("A v0.3 project loads: %s" % loaded["error"], loaded["ok"])
	_check_eq("With all parts and wires", [loaded["component_count"], loaded["wire_count"]], [5, 5])
	_check_eq("On USB", b.find("esp32_wroom_32").get_behavior().get_value(McuBoardBehavior.USB_POWER), 1.0)
	_check_f("220 Ω", b.find(R220).get_behavior().get_value(ResistorBehavior.RESISTANCE), 220.0)
	_check_f("10 kΩ", b.find(R10K).get_behavior().get_value(ResistorBehavior.RESISTANCE), 10000.0)
	_check("Nothing is mounted or bent", b.inter.get_placed_components().all(
		func(part: ComponentInstance) -> bool: return not part.is_mounted())
		and b.wm.get_wires().all(func(wire: WireInstance) -> bool: return wire.wire_data.bends_mm.is_empty()))
	b.run()
	_check("It works as before", b.find(LED).is_led_lit() and not b.has_short() and not b.sim.has_overcurrent())
	b.close()
	_remove_test_dir()


## Full ID of a pin whose name starts like this, for example GPIO4 -> GPIO4_ADC.
func _legacy_pin(component_id: String, start: String) -> String:
	for pin: Dictionary in _registry().get_component(component_id).pins:
		if pin["id"] == start or String(pin["id"]).begins_with(start + "_"):
			return pin["id"]
	return start


# ---------------------------------------------------------------------------
# 8. Top bar
# ---------------------------------------------------------------------------
func _test_top_bar(size: Vector2i) -> void:
	var viewport := SubViewport.new()
	viewport.size = size
	get_root().add_child(viewport)
	var b: Bench = _open_bench(viewport)
	b.inter.select_component(b.add(NANO, 0.0))
	b.key(KEY_M)
	b.key(KEY_P)
	# Widest top bar: long project name, First-Person labels, simulation running
	b.hud.set_current_project_name("a_very_long_project_name_that_uses_the_whole_sixty_four_letters_")
	b.hud.set_camera_mode("First-Person")
	await _frames()
	var needed: float = (b.hud.find_child("TopBarMargin", true, false) as Control).get_combined_minimum_size().x
	_check("%s: the top bar needs at most 1600 px (%.0f)" % [size, needed], needed > 0.0 and needed <= TOP_BAR_LIMIT_PX)
	for child: Control in b.hud.find_child("TopBar", true, false).get_children():
		_check("%s: %s is inside the window" % [size, child.name],
			child.get_global_rect().position.x >= 0.0 and child.get_global_rect().end.x <= size.x)
	b.close()
	viewport.free()
