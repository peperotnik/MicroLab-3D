extends SceneTree
## Sensors & actuators, end to end: the 36-component library, all 6 MCU boards and
## 7 presets, and one station that uses the DS18B20, HC-SR04 and SG90 at once. The station is wired
## through a breadboard and through a soldered perfboard, and checked live, through the Inspector,
## Undo / Redo, shorts, and the save / load round trip including the Main Menu.
## Keys, typing, clicks and drags are pushed through the viewport, so the HUD, camera, interaction and
## workshop handle them as they would from a real keyboard and mouse.
## Run: godot --headless --path . --script res://tests/test_sensors_and_actuators.gd
## Exit code 0 = all passed, 1 = failure.

const TEST_DIR: String = "user://test_sensors_and_actuators"
const PROJECT_NAME: String = "sensor_station"
const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const MENU_SCENE: String = "res://scenes/main/main_menu.tscn"
const TOP_BAR_LIMIT_PX: float = 1600.0
const WROOM: String = "esp32_wroom_32"
const C3: String = "esp32_c3_supermini"
const THERMO: String = "sensor_ds18b20"
const SONAR: String = "sensor_hcsr04"
const SERVO: String = "servo_sg90"
const BREADBOARD: String = "breadboard_830"
const PERFBOARD: String = "perfboard_50x70"
const HUBS: PackedStringArray = [BREADBOARD, PERFBOARD]

## These lists are written out here on purpose: read from the game code they could not notice a change.
const COMPONENTS: Dictionary = {
	"arduino_nano": "Boards", "arduino_uno": "Boards", "battery_9v": "Boards", "battery_aa_1v5": "Boards", "switch_toggle": "Passives",
	"breadboard_830": "Breadboards", "button_tactile_6mm": "Passives", "buzzer_piezo_5v": "Passives",
	"capacitor_ceramic": "Passives", "capacitor_electrolytic": "Passives", "diode_1n4007": "Passives",
	"mosfet_n_irlz44n": "Passives", "relay_5v_spdt": "Passives", "transistor_npn_2n2222": "Passives",
	"esp32_c3_supermini": "Boards", "esp32_s3_devkitc": "Boards", "esp32_wroom_32": "Boards",
	"led_5mm_red": "Passives", "led_5mm_rgb": "Passives", "oled_ssd1306_096": "Displays",
	"perfboard_50x70": "Breadboards", "potentiometer_10k": "Passives", "power_supply_5v": "Boards", "power_supply_bench": "Boards",
	"resistor_10k": "Passives", "resistor_220": "Passives", "sensor_ds18b20": "Sensors",
	"sensor_hcsr04": "Sensors", "joystick_ky023": "Sensors", "sensor_ldr": "Sensors", "sensor_pir_hc_sr501": "Sensors", "servo_sg90": "Passives", "stm32_bluepill": "Boards",
	"motor_dc_3_6v": "Passives", "ws2812b_strip_8": "Displays", "display_7seg_1digit": "Displays",
	"led_matrix_8x8": "Displays", "display_7seg_4digit_tm1637": "Displays", "ws2812b_ring_12": "Displays",
	"lcd_16x2_i2c": "Displays", "tft_spi_160x128": "Displays",
	"rotary_encoder_ky040": "Sensors", "keypad_4x4": "Sensors",
	"sensor_dht22": "Sensors", "sensor_mpu6050": "Sensors",
	"driver_l298n": "Passives",
	"driver_uln2003": "Passives",
	"stepper_28byj48": "Passives",
}
const CATEGORIES: PackedStringArray = ["Boards", "Breadboards", "Displays", "Passives", "Sensors"]
const PIN_TYPES: PackedStringArray = ["analog", "gnd", "gpio", "i2c", "power", "spi"]
const LED_BUILTIN_PINS: Dictionary = {
	"esp32_wroom_32": "GPIO2",
	"esp32_s3_devkitc": "GPIO48",
	"stm32_bluepill": "PC13",
	"esp32_c3_supermini": "GPIO8",
	"arduino_nano": "D13",
	"arduino_uno": "D13",
}
const PRESETS: PackedStringArray = [
	"blink", "button_led", "pot_dimmer", "oled_hello", "temp_monitor", "servo_sweep", "ultrasonic_alert",
]
## Tested with their parts in test_gadgets_and_examples.gd and test_buses_and_displays.gd.
const GADGET_PRESETS: PackedStringArray = [
	"joystick_game", "strip_rainbow", "night_alarm", "digit_counter",
	"matrix_icon", "tm1637_clock", "ring_spinner", "lcd_status", "tft_dashboard",
	"rotary_encoder", "keypad_pin", "dht22_climate", "mpu6050_tilt",
	"l298n_motor_control", "stepper_sweep",
]
## Boards on which the Button LED preset lights its LED with LOW.
const ACTIVE_LOW_BUTTON_LED: String = "stm32_bluepill"
## Boards with 5 V logic. All others run at 3.3 V.
const FIVE_VOLT_BOARDS: PackedStringArray = ["arduino_nano", "arduino_uno"]

## Net of the station -> [pin for the board's wire, pins for the wires to the parts].
const HUB_NETS: Dictionary = {
	BREADBOARD: {
		"vcc": ["RAIL_TOP_POS_L", "RAIL_TOP_POS_M", "RAIL_TOP_POS_R", "RAIL_TOP_POS_R"],
		"gnd": ["RAIL_TOP_NEG_L", "RAIL_TOP_NEG_M", "RAIL_TOP_NEG_R", "RAIL_TOP_NEG_R"],
		"temp": ["A16", "E16"],
		"servo": ["A32", "E32"],
		"trig": ["A48", "E48"],
		"echo": ["F16", "J16"],
	},
	PERFBOARD: {
		"vcc": ["B2", "B12", "B13", "B14"],
		"gnd": ["D2", "D12", "D13", "D14"],
		"temp": ["F2", "F14"],
		"servo": ["H2", "H14"],
		"trig": ["J2", "J14"],
		"echo": ["L2", "L14"],
	},
}
## Prints temperature, distance, and the distance with TRIG and ECHO swapped, and points the servo at the
## temperature. There is no pinMode() for any of them. One line, so it can also be typed.
const STATION_CODE: String = (
	"void setup() { Serial.begin(115200); } void loop() { float t = ds18b20.readTempC({temp}); "
	+ "servo.write({servo}, int(t)); Serial.println(String(t) + \" \" + String(hcsr04.readCm({trig}, {echo})) "
	+ "+ \" \" + String(hcsr04.readCm({echo}, {trig}))); delay(50); }"
)
const PASS_SEC: float = 0.05
const NO_SENSORS: String = "-127.00 -1.00 -1.00"

var _failures: int = 0
var _checks: int = 0
var _started: bool = false


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run()
	return false


func _run() -> void:
	# Library, boards & presets
	_test_library()
	for board_id: String in LED_BUILTIN_PINS:
		_test_led_builtin(board_id)
		for preset_id: String in PRESETS:
			_test_preset(board_id, preset_id)
	# The station
	await _test_built_by_hand(WROOM, BREADBOARD)
	await _test_built_by_hand(C3, PERFBOARD)
	for board_id: String in LED_BUILTIN_PINS:
		for hub_id: String in HUBS:
			_test_station(board_id, hub_id)
			_test_swapped_lines(board_id, hub_id)
	_test_unsoldered()
	_test_servo_release_and_stop()
	_test_short_circuit()
	# Editing
	await _test_sliders_and_history()
	_test_coalescing_window()
	_test_delete_and_undo()
	for size: Vector2i in [Vector2i(1600, 900), Vector2i(1920, 1080)]:
		await _test_top_bar(size)
	# Projects
	for board_id: String in LED_BUILTIN_PINS:
		for hub_id: String in HUBS:
			await _test_round_trip(board_id, hub_id)
	_test_optional_fields()

	await _frames()
	_check_eq("No orphan nodes remain", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	if _failures == 0:
		print("=== Sensors & Actuators Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Sensors & Actuators Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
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
	var panel: CodeEditorPanel
	var inspector: InspectorPanel
	var history: CommandHistory
	# The station
	var board: ComponentInstance
	var hub: ComponentInstance
	var thermo: ComponentInstance
	var sonar: ComponentInstance
	var servo: ComponentInstance

	func _init(workshop: Node3D) -> void:
		root = workshop
		inter = root.call("get_interaction")
		wm = root.call("get_wire_manager")
		hud = root.call("get_hud")
		cam = root.call("get_camera_rig")
		sim = root.call("get_simulator")
		mcu = root.call("get_mcu_simulation")
		panel = hud.get_code_editor_panel()
		inspector = hud.get_inspector_panel()
		history = inter.get_history()

	func add(component_id: String, x_mm: float, z_mm: float = 0.0) -> ComponentInstance:
		return inter.place_component_at_mm(component_id, x_mm, z_mm)

	func find(component_id: String) -> ComponentInstance:
		for comp: ComponentInstance in inter.get_placed_components():
			if comp.component_data.id == component_id:
				return comp
		return null

	## Looks the parts of the station up again after they were placed by hand, loaded or restored.
	func find_station(board_id: String, hub_id: String) -> void:
		board = find(board_id)
		hub = find(hub_id)
		thermo = find("sensor_ds18b20")
		sonar = find("sensor_hcsr04")
		servo = find("servo_sg90")

	func gnd(comp: ComponentInstance) -> String:
		return "GND" if comp.component_data.get_pin("GND_1").is_empty() else "GND_1"

	func wire(a: ComponentInstance, pin_a: String, b: ComponentInstance, pin_b: String) -> void:
		wm.add_wire(a, pin_a, b, pin_b)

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

	func mouse(pos: Vector2, pressed: bool) -> void:
		ViewportInput.mouse(root.get_viewport(), pos, pressed)

	func click_at(pos: Vector2) -> void:
		ViewportInput.click(root.get_viewport(), pos)

	func click(control: Control) -> void:
		click_at(control.get_global_rect().get_center())

	func motion(pos: Vector2, held: bool = false) -> void:
		var ev := InputEventMouseMotion.new()
		ev.position = pos
		ev.global_position = pos
		ev.relative = Vector2(5.0, 0.0)
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
		push(ev)

	func screen(pos_mm: Vector3) -> Vector2:
		return cam.get_camera().unproject_position(Units.mm_vec(pos_mm))

	func click_part(comp: ComponentInstance) -> void:
		click_at(screen(comp.get_position_mm() + Vector3(0.0, comp.component_data.dimensions_mm.y * 0.5, 0.0)))

	func pin_pos(comp: ComponentInstance, pin_id: String) -> Vector2:
		if comp.component_data.has_perfboard_grid():
			return screen(comp.get_pin_world_position_mm(pin_id))
		return screen(comp.get_pin_collider_world_position_mm(pin_id))

	## Presses the slider at the first of these places (0.0 = left end), moves over the others, lets go.
	func drag_slider(slider: HSlider, places: Array) -> void:
		var rect: Rect2 = slider.get_global_rect()
		var points: Array = places.map(func(place: float) -> Vector2:
			return Vector2(rect.position.x + rect.size.x * place, rect.get_center().y))
		mouse(points[0], true)
		for point: Vector2 in points.slice(1):
			motion(point, true)
		mouse(points.back(), false)

	func simulating() -> bool:
		return root.call("is_simulating")

	func run(on: bool = true) -> void:
		root.call("set_simulation_running", on)

	func step(sec: float) -> void:
		root.call("step_mcu_simulation", sec)

	func runtime() -> McuRuntime:
		return mcu.get_runtime(board.instance_id)

	func label(comp: ComponentInstance, pin_id: String) -> String:
		return sim.get_pin_state_label(comp.instance_id, pin_id)

	func last_line() -> String:
		var lines: PackedStringArray = panel.get_serial_text().strip_edges().split("\n")
		return lines[lines.size() - 1]

	## Lets the sketch run one more pass and returns what it printed.
	func next_line() -> String:
		step(0.05)
		return last_line()

	func close() -> void:
		root.get_parent().remove_child(root)
		root.free()


class ViewportInput:
	static func mouse(viewport: Viewport, pos: Vector2, pressed: bool) -> void:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		viewport.push_input(ev, true)

	static func click(viewport: Viewport, pos: Vector2) -> void:
		mouse(viewport, pos, true)
		mouse(viewport, pos, false)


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


## What an output pin of the board reads while it is HIGH.
func _high(board_id: String) -> String:
	return "5.0V" if FIVE_VOLT_BOARDS.has(board_id) else "3.3V"


func _pin(board_id: String, role: String) -> String:
	return FirmwarePresets.BOARD_PINS[board_id][role]


func _station_code(board_id: String) -> String:
	var pins: Dictionary = {}
	for role: String in ["temp", "servo", "trig", "echo"]:
		pins[role] = FirmwarePresets.get_arduino_pin(_pin(board_id, role))
	return STATION_CODE.format(pins)


## What the station's sketch prints.
func _line(temperature_c: float, distance_cm: float) -> String:
	return "%.2f %.2f -1.00" % [temperature_c, distance_cm]


## Every wire of the station as [part, pin, part, pin]. None joins the board and a part directly.
func _station_wires(b: Bench, swapped: bool = false) -> Array:
	var nets: Dictionary = HUB_NETS[b.hub.component_data.id]
	var board_id: String = b.board.component_data.id
	var wires: Array = [
		[b.board, "3V3", b.hub, nets["vcc"][0]],
		[b.board, b.gnd(b.board), b.hub, nets["gnd"][0]],
	]
	for role: String in ["temp", "servo", "trig", "echo"]:
		wires.append([b.board, _pin(board_id, role), b.hub, nets[role][0]])
	var parts: Array[ComponentInstance] = [b.thermo, b.sonar, b.servo]
	for i: int in parts.size():
		wires.append([b.hub, nets["vcc"][i + 1], parts[i], "VCC"])
		wires.append([b.hub, nets["gnd"][i + 1], parts[i], "GND"])
	wires.append([b.hub, nets["temp"][1], b.thermo, "DQ"])
	wires.append([b.hub, nets["servo"][1], b.servo, "PWM"])
	wires.append([b.hub, nets["trig"][1], b.sonar, "ECHO" if swapped else "TRIG"])
	wires.append([b.hub, nets["echo"][1], b.sonar, "TRIG" if swapped else "ECHO"])
	return wires


func _solder_station(b: Bench) -> void:
	for net: Array in HUB_NETS[PERFBOARD].values():
		b.inter.add_solder_bus(b.hub, net[0], net[net.size() - 1])


func _open_station(board_id: String, hub_id: String, swapped: bool = false, soldered: bool = true) -> Bench:
	var b: Bench = _open_bench()
	b.board = b.add(board_id, 0.0, 90.0)
	b.hub = b.add(hub_id, 0.0, 0.0)
	b.servo = b.add(SERVO, -75.0, -90.0)
	b.thermo = b.add(THERMO, 0.0, -90.0)
	b.sonar = b.add(SONAR, 75.0, -90.0)
	b.board.set_firmware_code(_station_code(board_id))
	for wire: Array in _station_wires(b, swapped):
		b.wire(wire[0], wire[1], wire[2], wire[3])
	if hub_id == PERFBOARD and soldered:
		_solder_station(b)
	return b


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("  FAIL: %s" % label)


func _check_eq(label: String, actual: Variant, expected: Variant) -> void:
	_check("%s (got %s, expected %s)" % [label, actual, expected], actual == expected)


func _check_f(label: String, actual: float, expected: float, tolerance: float = 0.0001) -> void:
	_check("%s (got %f, expected %f)" % [label, actual, expected], absf(actual - expected) <= tolerance)


# ---------------------------------------------------------------------------
# 1. Library, boards & presets
# ---------------------------------------------------------------------------
func _sorted(values: Variant) -> Array:
	var list: Array = Array(values)
	list.sort()
	return list


func _test_library() -> void:
	var registry := ComponentRegistry.new()
	registry.load_from_directory()
	_check("The library has no errors: %s" % [registry.get_errors()], registry.get_errors().is_empty())
	_check_eq("48 components", COMPONENTS.size(), 48)
	_check_eq("Exactly the known components", _sorted(registry.get_all().map(
		func(data: ComponentData) -> String: return data.id)), _sorted(COMPONENTS.keys()))
	_check_eq("Exactly 5 categories are allowed", _sorted(ComponentData.VALID_CATEGORIES), Array(CATEGORIES))
	_check_eq("Exactly 6 pin types are allowed", _sorted(ComponentData.VALID_PIN_TYPES), Array(PIN_TYPES))
	_check_eq("Collision Layers 1-4", [
		ComponentFactory.SURFACE_COLLISION_LAYER, ComponentFactory.COMPONENT_COLLISION_LAYER,
		ComponentFactory.PIN_COLLISION_LAYER, ComponentFactory.WIRE_COLLISION_LAYER,
	], [1, 2, 3, 4])

	var b: Bench = _open_bench()
	var used_categories: Dictionary = {}
	var used_types: Dictionary = {}
	var mcu_boards: Array = []
	var index: int = 0
	for id: String in COMPONENTS:
		var data: ComponentData = registry.get_component(id)
		if data == null:
			continue
		_check_eq(id + " category", data.category, COMPONENTS[id])
		used_categories[data.category] = true
		var bad_types: Array = data.pins.filter(
			func(pin: Dictionary) -> bool: return not PIN_TYPES.has(pin["type"]))
		_check_eq(id + " pin types are known", bad_types, [])
		for pin: Dictionary in data.pins:
			used_types[pin["type"]] = true
		if data.is_mcu_board():
			mcu_boards.append(id)
		@warning_ignore("integer_division")
		var comp: ComponentInstance = b.add(id, -400.0 + 200.0 * (index % 5), -200.0 + 130.0 * (index / 5))
		index += 1
		_check(id + " can be placed", comp != null and comp.get_position_mm().y >= 750.0)
		# Layer 2 = value 2, Layer 3 = value 4. Perfboard pads and breadboard holes have no colliders.
		var layers: Array = comp.find_children("*", "CollisionObject3D", true, false).map(
			func(body: CollisionObject3D) -> int: return body.collision_layer)
		_check_eq(id + " bodies on Layer 2", layers.count(2), 1)
		_check_eq(id + " pins on Layer 3", layers.count(4), 0 if data.has_pin_grid() else data.pins.size())
		_check_eq(id + " nothing on other layers", layers.size(), layers.count(2) + layers.count(4))
	_check_eq("All 5 categories are in use", _sorted(used_categories.keys()), Array(CATEGORIES))
	_check_eq("All 6 pin types are in use", _sorted(used_types.keys()), Array(PIN_TYPES))
	_check_eq("Exactly 6 boards run sketches", _sorted(mcu_boards), _sorted(LED_BUILTIN_PINS.keys()))
	_check_eq("Exactly the 11 presets", FirmwarePresets.PRESET_IDS, PRESETS + GADGET_PRESETS)
	b.wire(b.find(WROOM), "GPIO25", b.find(SONAR), "TRIG")
	var wire_layers: Array = b.wm.get_wires()[0].find_children("*", "CollisionObject3D", true, false).map(
		func(body: CollisionObject3D) -> int: return body.collision_layer)
	_check_eq("Wires on Layer 4", wire_layers, [8])
	b.close()


func _test_led_builtin(board_id: String) -> void:
	var b: Bench = _open_bench()
	b.board = b.add(board_id, 0.0)
	b.board.set_firmware_code("void setup() { pinMode(LED_BUILTIN, OUTPUT); digitalWrite(LED_BUILTIN, HIGH); }\nvoid loop() { delay(1); }")
	b.run()
	_check_eq(board_id + " LED_BUILTIN is one pin", b.runtime().get_pin_states().keys(), [LED_BUILTIN_PINS[board_id]])
	_check_eq(board_id + " LED_BUILTIN drives it", b.label(b.board, LED_BUILTIN_PINS[board_id]), _high(board_id))
	b.close()


## Runs a preset with the parts its comments ask for.
func _test_preset(board_id: String, preset_id: String) -> void:
	var tag: String = "%s / %s: " % [board_id, preset_id]
	var b: Bench = _open_bench()
	b.board = b.add(board_id, 0.0, 60.0)
	var gnd: String = b.gnd(b.board)
	b.inter.select_component(b.board)
	_check(tag + "loads", b.panel.load_preset(preset_id))
	_check(tag + "no placeholder is left", not b.board.get_firmware_code().contains("_id}")
		and b.board.get_firmware_code().contains(b.board.component_data.name))
	match preset_id:
		"blink":
			b.run()
			for level: Array in [["HIGH", _high(board_id)], ["LOW", "GND (0V)"], ["HIGH", _high(board_id)]]:
				_check_eq(tag + "serial", b.last_line(), level[0])
				_check_eq(tag + "pin", b.label(b.board, LED_BUILTIN_PINS[board_id]), level[1])
				b.step(0.5)
		"button_led":
			var button: ComponentInstance = b.add("button_tactile_6mm", 0.0, -30.0)
			b.wire(b.board, _pin(board_id, "button"), button, "1A")
			b.wire(button, "2A", b.board, gnd)
			b.run()
			var on: String = "GND (0V)" if board_id == ACTIVE_LOW_BUTTON_LED else _high(board_id)
			var off: String = _high(board_id) if board_id == ACTIVE_LOW_BUTTON_LED else "GND (0V)"
			for expected: String in [off, on, off]:
				b.step(0.02)
				_check_eq(tag + "LED pin", b.label(b.board, _pin(board_id, "led")), expected)
				b.inter.interactive_component_clicked.emit(button)
		"pot_dimmer":
			var pot: ComponentInstance = b.add("potentiometer_10k", 0.0, -30.0)
			b.wire(b.board, "5V" if FIVE_VOLT_BOARDS.has(board_id) else "3V3", pot, "PIN_1")
			b.wire(pot, "PIN_3", b.board, gnd)
			b.wire(pot, "WIPER", b.board, _pin(board_id, "pot"))
			b.run()
			for entry: Array in [[0.5, 127], [0.0, 255], [1.0, 0]]:
				b.inter.set_wiper_position(pot, entry[0])
				b.step(0.06)
				_check_eq(tag + "duty", b.runtime().get_pin_state(_pin(board_id, "dimmer_led"))["pwm"], entry[1])
				_check_eq(tag + "serial", b.last_line(), str(entry[1]))
		"oled_hello":
			var oled: ComponentInstance = _add_oled(b)
			b.run()
			_check_eq(tag + "first page", oled.get_oled_display_lines(), PackedStringArray([
				"Hello, MicroLab 3D!", "SDA: " + _pin(board_id, "sda"), "SCL: " + _pin(board_id, "scl"), "Uptime: 0 s",
			]))
			b.step(2.0)
			_check_eq(tag + "uptime", oled.get_oled_display_lines()[3], "Uptime: 2 s")
		"temp_monitor":
			var oled: ComponentInstance = _add_oled(b)
			var thermo: ComponentInstance = b.add(THERMO, 60.0, -30.0)
			_power(b, thermo)
			b.wire(b.board, _pin(board_id, "temp"), thermo, "DQ")
			b.run()
			_check_eq(tag + "serial", b.last_line(), "Temperature: 25.00 C")
			b.inter.set_temperature_c(thermo, -12.5)
			b.step(0.5)
			_check_eq(tag + "live serial", b.last_line(), "Temperature: -12.50 C")
			_check_eq(tag + "live OLED", oled.get_oled_display_lines()[1], "-12.50 C")
		"servo_sweep":
			var servo: ComponentInstance = b.add(SERVO, 60.0, -30.0)
			_power(b, servo, "5V")
			b.wire(b.board, _pin(board_id, "servo"), servo, "PWM")
			b.run()
			_check_eq(tag + "starts at 0", servo.get_servo_angle_deg(), 0.0)
			b.step(0.9)
			_check_f(tag + "halfway", servo.get_servo_angle_deg(), 90.0, 2.0)
			b.step(0.9)
			_check_f(tag + "at the end", servo.get_servo_angle_deg(), 180.0, 2.0)
		"ultrasonic_alert":
			var oled: ComponentInstance = _add_oled(b)
			var sonar: ComponentInstance = b.add(SONAR, 60.0, -30.0)
			_power(b, sonar)
			b.wire(b.board, _pin(board_id, "trig"), sonar, "TRIG")
			b.wire(b.board, _pin(board_id, "echo"), sonar, "ECHO")
			b.run()
			_check_eq(tag + "serial", b.last_line(), "Distance: 25.00 cm")
			_check_eq(tag + "no alert", b.label(b.board, _pin(board_id, "dimmer_led")), "GND (0V)")
			b.inter.set_distance_cm(sonar, 8.0)
			b.step(0.2)
			_check_eq(tag + "alert", b.last_line(), "ALERT: too close")
			_check_eq(tag + "alert pin", b.label(b.board, _pin(board_id, "dimmer_led")), _high(board_id))
			_check_eq(tag + "alert OLED", oled.get_oled_display_lines()[1], "8.00 cm")
	_check(tag + "runs without errors or shorts", b.runtime().is_running() and not b.runtime().has_error()
		and not b.sim.has_short_circuit())
	b.close()


func _power(b: Bench, part: ComponentInstance, supply: String = "3V3") -> void:
	b.wire(b.board, supply, part, "VCC")
	b.wire(b.board, b.gnd(b.board), part, "GND")


func _add_oled(b: Bench) -> ComponentInstance:
	var oled: ComponentInstance = b.add("oled_ssd1306_096", 0.0, -30.0)
	_power(b, oled)
	b.wire(b.board, _pin(b.board.component_data.id, "sda"), oled, "SDA")
	b.wire(b.board, _pin(b.board.component_data.id, "scl"), oled, "SCL")
	return oled


# ---------------------------------------------------------------------------
# 2. The station: sensors and servo through supernodes
# ---------------------------------------------------------------------------
## A whole session with mouse and keyboard (only the camera angle and board selection are set directly): search and place the parts, wire and solder
## them, type the sketch, start it, select the sensors and drag their sliders.
func _test_built_by_hand(board_id: String, hub_id: String) -> void:
	var tag: String = "%s by hand on %s: " % [board_id, hub_id]
	var b: Bench = _open_bench()
	var search: LineEdit = b.hud.get_component_library().find_child("SearchInput", true, false)
	await _settle()
	for entry: Array in [
		[board_id, 0.0, 90.0], [hub_id, 0.0, 0.0], [SERVO, -75.0, -90.0], [THERMO, 0.0, -90.0], [SONAR, 75.0, -90.0],
	]:
		var id: String = entry[0]
		b.click(b.hud.get_dock().parts_tile)
		await _frames()
		b.click(search)
		search.select_all()
		b.type(b.root.call("get_component_registry").get_component(id).name)
		await _frames()
		var cards: Array = b.hud.get_component_library().find_children("*", "Button", true, false).filter(
			func(card: Button) -> bool: return card.get_meta("component_id", "") == id)
		_check_eq(tag + "the search finds " + id, cards.size(), 1)
		if cards.is_empty():
			b.close()
			return
		b.click(cards[0])
		_check_eq(tag + "a click on the card picks up " + id, b.inter.get_mode(), WorkbenchInteraction.Mode.PLACING)
		var at: Vector2 = b.screen(Vector3(entry[1], 753.0, entry[2]))
		b.motion(at)
		b.click_at(at)
		var placed: ComponentInstance = b.find(id)
		_check(tag + "a click on the mat places " + id, placed != null
			and Vector2(placed.get_position_mm().x - entry[1], placed.get_position_mm().z - entry[2]).length() < 2.0)
		if placed == null:
			b.close()
			return
		await _settle()
	b.find_station(board_id, hub_id)

	# From the low default view, pins 2.54 mm apart hide each other, so look down from above
	b.cam.orbit_by_pixels(Vector2(0.0, 2000.0))
	b.cam.zoom_by_factor(0.4)
	b.cam.snap_orbit_to_target()
	_check(tag + "the camera looks down", b.cam.get_camera().global_basis.z.y > 0.9)
	b.key(KEY_2)
	var wires: Array = _station_wires(b)
	for wire: Array in wires:
		b.click_at(b.pin_pos(wire[0], wire[1]))
		b.click_at(b.pin_pos(wire[2], wire[3]))
		_check(tag + "wire %s - %s" % [wire[1], wire[3]], b.wm.has_wire_between(wire[0], wire[1], wire[2], wire[3]))
	_check_eq(tag + "no other wires", b.wm.get_wires().size(), wires.size())
	if hub_id == PERFBOARD:
		b.key(KEY_3)
		for net: Array in HUB_NETS[PERFBOARD].values():
			var to: Vector2 = b.pin_pos(b.hub, net[net.size() - 1])
			b.mouse(b.pin_pos(b.hub, net[0]), true)
			b.motion(to, true)
			b.mouse(to, false)
			_check(tag + "a solder drag joins %s - %s" % [net[0], net[net.size() - 1]],
				b.hub.get_solder().get_bus(net[0]).has(net[net.size() - 1]))
	b.key(KEY_1)

	b.inter.select_component(b.board)
	b.key(KEY_K)
	b.panel.get_code_edit().grab_focus()
	b.type(_station_code(board_id))
	await _frames()
	_check_eq(tag + "the typed sketch is stored", b.board.get_firmware_code(), _station_code(board_id))
	b.key(KEY_ESCAPE)
	b.inter.deselect_component()
	b.key(KEY_P)
	_check(tag + "P starts it", b.simulating() and b.runtime() != null)
	_check_eq(tag + "first line", b.last_line(), _line(25.0, 25.0))
	_check_eq(tag + "the horn moved", b.servo.get_servo_angle_deg(), 25.0)

	await _settle()
	var undo_count: int = b.history.get_undo_count()
	for sensor: ComponentInstance in [b.thermo, b.sonar]:
		var at: Vector2 = b.screen(sensor.get_position_mm() + Vector3(0.0, sensor.component_data.dimensions_mm.y * 0.5, 0.0))
		b.mouse(at, true)
		_check(tag + "the click starts no orbit", not b.cam._is_orbiting)
		b.mouse(at, false)
		_check_eq(tag + "a click selects " + sensor.component_data.id, b.inter.get_selected_component(), sensor)
		await _frames()
		var is_thermo: bool = sensor == b.thermo
		var slider: HSlider = b.inspector.get_temperature_slider() if is_thermo else b.inspector.get_distance_slider()
		_check(tag + "its slider is on screen", slider.is_visible_in_tree()
			and b.root.get_viewport().get_visible_rect().encloses(slider.get_global_rect()))
		b.drag_slider(slider, [0.3, 0.8, 0.5, 0.6])
		var value: float = sensor.get_temperature_c() if is_thermo else sensor.get_distance_cm()
		_check(tag + "the drag changed it", value != 25.0)
		_check_f(tag + "sensor and slider agree", value, slider.value)
		_check_eq(tag + "the sketch reads it live", b.next_line(),
			_line(b.thermo.get_temperature_c(), b.sonar.get_distance_cm()))
	_check_eq(tag + "the horn follows the temperature", b.servo.get_servo_angle_deg(),
		float(int(b.thermo.get_temperature_c())))
	b.click_part(b.servo)
	_check_eq(tag + "a click selects the servo", b.inter.get_selected_component(), b.servo)
	_check_eq(tag + "Inspector angle", b.inspector.get_servo_angle_text(), "%d°" % int(b.thermo.get_temperature_c()))
	_check_eq(tag + "Inspector power", b.inspector.get_servo_power_text(), "Powered (3.3 V)")
	_check_eq(tag + "two drags are two Undo entries", b.history.get_undo_count(), undo_count + 2)
	b.key(KEY_DELETE)
	b.key(KEY_R)
	b.key(KEY_Z, true)
	_check(tag + "editing is locked while simulating", b.find(SERVO) == b.servo and b.servo.get_rotation_deg() == 0.0
		and b.history.get_undo_count() == undo_count + 2)
	b.key(KEY_P)
	_check(tag + "P stops it", not b.simulating() and b.servo.get_servo_angle_deg() == 90.0)
	b.close()


func _test_station(board_id: String, hub_id: String) -> void:
	var tag: String = "%s on %s: " % [board_id, hub_id]
	var b: Bench = _open_station(board_id, hub_id)
	_check(tag + "the sketch has no pinMode()", not b.board.get_firmware_code().contains("pinMode"))
	b.run()
	_check_eq(tag + "defaults", b.last_line(), _line(25.0, 25.0))
	_check_eq(tag + "servo state", b.sim.get_servo_state(b.servo.instance_id).get("driven"), true)
	for entry: Array in [[0.0, 2.0], [36.6, 123.4], [-55.0, 400.0], [125.0, 19.9]]:
		b.inter.set_temperature_c(b.thermo, entry[0])
		b.inter.set_distance_cm(b.sonar, entry[1])
		_check_eq(tag + "live values", b.next_line(), _line(entry[0], entry[1]))
		var angle: float = maxf(0.0, float(int(entry[0])))
		_check_eq(tag + "servo angle", b.servo.get_servo_angle_deg(), angle)
		_check_f(tag + "the 3D horn", b.servo.get_servo_horn_pivot().rotation.y, deg_to_rad(angle - 90.0))
	_check(tag + "no short circuit", not b.sim.has_short_circuit())
	b.run(false)
	_check_eq(tag + "Stop returns the servo to 90", b.servo.get_servo_angle_deg(), 90.0)
	_check_f(tag + "and its horn", b.servo.get_servo_horn_pivot().rotation.y, 0.0)
	_check_eq(tag + "Stop keeps the sensor values", [b.thermo.get_temperature_c(), b.sonar.get_distance_cm()], [125.0, 19.9])

	# Each lost wire silences only its own part
	for entry: Array in [
		[b.thermo, "DQ", "-127.00 19.90 -1.00", 0.0], [b.sonar, "ECHO", "-127.00 -1.00 -1.00", 0.0],
		[b.servo, "PWM", "-127.00 -1.00 -1.00", 90.0],
	]:
		for wire: WireInstance in b.wm.get_wires_for_pin(entry[0], entry[1]):
			b.wm.remove_wire(wire)
		b.run()
		_check_eq(tag + "without %s" % entry[1], b.last_line(), entry[2])
		_check_eq(tag + "servo without %s" % entry[1], b.servo.get_servo_angle_deg(), entry[3])
		b.run(false)
	b.close()


## With TRIG and ECHO swapped on the hub, only the swapped call finds the sensor.
func _test_swapped_lines(board_id: String, hub_id: String) -> void:
	var b: Bench = _open_station(board_id, hub_id, true)
	b.run()
	_check_eq("%s on %s: swapped TRIG / ECHO" % [board_id, hub_id], b.last_line(), "25.00 -1.00 25.00")
	_check_eq("%s on %s: the sensor itself is fine" % [board_id, hub_id],
		b.sim.get_distance_sensor_state(b.sonar.instance_id).get("readable"), true)
	b.close()


func _test_unsoldered() -> void:
	var b: Bench = _open_station(WROOM, PERFBOARD, false, false)
	b.run()
	_check_eq("Unsoldered: nothing answers", b.last_line(), NO_SENSORS)
	_check_eq("Unsoldered: the servo rests", b.servo.get_servo_angle_deg(), 90.0)
	b.run(false)
	_solder_station(b)
	b.run()
	_check_eq("Soldered: everything answers", b.last_line(), _line(25.0, 25.0))
	b.run(false)
	b.inter.remove_solder_bridge(b.hub, "J7", "J8")
	b.run()
	_check_eq("One missing bridge breaks TRIG only", b.last_line(), "25.00 -1.00 -1.00")
	b.run(false)
	b.key(KEY_Z, true)
	b.run()
	_check_eq("Undo repairs it", b.last_line(), _line(25.0, 25.0))
	b.run(false)
	b.inter.add_solder_bus(b.hub, "J5", "L5")
	b.run()
	_check_eq("TRIG and ECHO joined by solder", b.last_line(), "25.00 -1.00 -1.00")
	b.close()

	# Two wires in one hole touch each other only through solder
	b = _open_bench()
	b.board = b.add(WROOM, 0.0, 90.0)
	b.hub = b.add(PERFBOARD, 0.0, 0.0)
	b.thermo = b.add(THERMO, 0.0, -90.0)
	_power(b, b.thermo)
	b.wire(b.board, "GPIO27", b.hub, "F8")
	b.wire(b.hub, "F8", b.thermo, "DQ")
	b.board.set_firmware_code("void setup() {}\nvoid loop() { Serial.println(ds18b20.readTempC(27)); delay(50); }")
	for soldered: bool in [false, true]:
		if soldered:
			b.inter.solder_pad(b.hub, "F8")
		b.run()
		_check_eq("DQ through one pad, soldered: %s" % soldered, b.last_line(), "25.00" if soldered else "-127.00")
		b.run(false)
	b.close()


func _test_servo_release_and_stop() -> void:
	var b: Bench = _open_station(WROOM, BREADBOARD)
	b.board.set_firmware_code("""
void setup() { servo.write(13, 170); delay(100); servo.write(13, 999); delay(100); servo.write(13, -5); delay(100);
  servo.write(13, 40); delay(100); digitalWrite(13, LOW); }
void loop() { delay(10); }""")
	b.inter.select_component(b.servo)
	for run_no: int in 2:
		b.run()
		for angle: float in [170.0, 180.0, 0.0, 40.0]:
			_check_eq("Run %d: angle" % run_no, b.servo.get_servo_angle_deg(), angle)
			_check_eq("Run %d: Inspector" % run_no, b.inspector.get_servo_angle_text(), "%d°" % int(angle))
			b.step(0.1)
		var state: Dictionary = b.sim.get_servo_state(b.servo.instance_id)
		_check("Run %d: digitalWrite() ends the pulses and the horn stays" % run_no,
			state["powered"] and not state["driven"] and b.servo.get_servo_angle_deg() == 40.0)
		b.run(false)
		_check_eq("Run %d: Stop resets to 90" % run_no, b.servo.get_servo_angle_deg(), 90.0)
		_check_eq("Run %d: also in the Inspector" % run_no,
			[b.inspector.get_servo_angle_text(), b.inspector.get_servo_power_text()], ["90°", "Not powered"])
	b.close()


func _test_short_circuit() -> void:
	var b: Bench = _open_station(WROOM, BREADBOARD)
	var button: ComponentInstance = b.add("button_tactile_6mm", 130.0, 60.0)
	b.wire(b.hub, "RAIL_TOP_POS_M", button, "1A")
	b.wire(button, "2A", b.hub, "RAIL_TOP_NEG_M")
	b.run()
	_check_eq("Before the short", b.last_line(), _line(25.0, 25.0))
	b.inter.interactive_component_clicked.emit(button)
	_check("A pressed button shorts the rails", b.sim.has_short_circuit() and b.hud.is_short_circuit_banner_visible())
	_check_eq("Nothing is powered", [
		b.sim.get_sensor_state(b.thermo.instance_id)["powered"],
		b.sim.get_distance_sensor_state(b.sonar.instance_id)["powered"],
		b.sim.get_servo_state(b.servo.instance_id)["powered"],
	], [false, false, false])
	var printed: String = b.panel.get_serial_text()
	b.inter.set_temperature_c(b.thermo, 60.0)
	b.inter.set_distance_cm(b.sonar, 50.0)
	b.step(0.5)
	_check_eq("The sketch waits", b.panel.get_serial_text(), printed)
	b.inter.interactive_component_clicked.emit(button)
	_check_eq("It goes on with the new values", b.next_line(), _line(60.0, 50.0))
	_check_eq("And turns the servo", b.servo.get_servo_angle_deg(), 60.0)
	_check("The banner is gone", not b.sim.has_short_circuit() and not b.hud.is_short_circuit_banner_visible())
	b.close()


# ---------------------------------------------------------------------------
# 3. Inspector sliders, Undo / Redo, top bar
# ---------------------------------------------------------------------------
func _values(b: Bench) -> Array:
	return [snappedf(b.thermo.get_temperature_c(), 0.01), snappedf(b.sonar.get_distance_cm(), 0.01)]


func _test_sliders_and_history() -> void:
	for simulating: bool in [false, true]:
		var tag: String = "While simulating: " if simulating else "While editing: "
		var b: Bench = _open_station(WROOM, BREADBOARD)
		b.history.clear()
		await _settle()
		if simulating:
			b.key(KEY_P)
		var states: Array = [_values(b)]
		for entry: Array in [[b.thermo, 0.7], [b.sonar, 0.4], [b.thermo, 0.2], [b.thermo, 0.9]]:
			b.inter.select_component(entry[0])
			await _frames()
			var is_thermo: bool = entry[0] == b.thermo
			b.drag_slider(
				b.inspector.get_temperature_slider() if is_thermo else b.inspector.get_distance_slider(),
				[0.5, 0.1, 0.6, 0.95, entry[1]])
			states.append(_values(b))
			_check(tag + "the drag changed the value", states[-1] != states[-2])
			_check_eq(tag + "one drag is one entry", b.history.get_undo_count(), states.size() - 1)
			_check_eq(tag + "its name", b.history.get_undo_label(), "Adjust Temperature" if is_thermo else "Adjust Distance")
			if simulating:
				_check_eq(tag + "the sketch reads it", b.next_line(),
					_line(b.thermo.get_temperature_c(), b.sonar.get_distance_cm()))
		if simulating:
			b.key(KEY_Z, true)
			_check_eq(tag + "Ctrl+Z waits for Stop", _values(b), states[-1])
			b.key(KEY_P)
			_check_eq(tag + "Stop keeps the values", _values(b), states[-1])
		for i: int in range(states.size() - 2, -1, -1):
			b.key(KEY_Z, true)
			_check_eq(tag + "Ctrl+Z to step %d" % i, _values(b), states[i])
			_check_f(tag + "the slider follows Undo", b.inspector.get_temperature_slider().value, b.thermo.get_temperature_c())
		_check(tag + "nothing is left to undo", not b.history.can_undo())
		for i: int in range(1, states.size()):
			b.key(KEY_Y, true)
			_check_eq(tag + "Ctrl+Y to step %d" % i, _values(b), states[i])
		_check(tag + "nothing is left to redo", not b.history.can_redo())
		b.close()


## Changes closer than 800 ms merge, but never across sensors. Uses a fake clock.
func _test_coalescing_window() -> void:
	var b: Bench = _open_station(WROOM, BREADBOARD)
	var second: ComponentInstance = b.add(THERMO, 150.0, -90.0)
	b.history.clear()
	var now: Array[int] = [1000]
	b.history.clock = func() -> int: return now[0]
	for entry: Array in [
		# sensor, value, milliseconds since the last change, expected entries
		[b.thermo, 30.0, 0, 1], [b.thermo, 31.0, 700, 1], [b.thermo, 32.0, 700, 1], [b.thermo, 33.0, 900, 2],
		[second, 40.0, 10, 3], [b.sonar, 50.0, 10, 4], [b.sonar, 51.0, 10, 4], [b.thermo, 34.0, 10, 5],
	]:
		now[0] += entry[2]
		if entry[0] == b.sonar:
			b.inter.set_distance_cm(entry[0], entry[1])
		else:
			b.inter.set_temperature_c(entry[0], entry[1])
		_check_eq("%s = %s after %d ms" % [entry[0].instance_id, entry[1], entry[2]], b.history.get_undo_count(), entry[3])
	for expected: Array in [[33.0, 51.0, 40.0], [33.0, 25.0, 40.0], [33.0, 25.0, 25.0], [32.0, 25.0, 25.0], [25.0, 25.0, 25.0]]:
		b.key(KEY_Z, true)
		_check_eq("Undo of merged entries", _values(b) + [second.get_temperature_c()], expected)
	b.close()


func _test_delete_and_undo() -> void:
	var b: Bench = _open_station(C3, PERFBOARD)
	b.inter.set_temperature_c(b.thermo, 48.5)
	b.inter.set_distance_cm(b.sonar, 77.7)
	var before: Dictionary = _snapshot(b)
	for part: ComponentInstance in [b.thermo, b.sonar, b.servo]:
		b.inter.select_component(part)
		b.key(KEY_DELETE)
	_check("Delete removes sensors, servo and their wires",
		b.inter.get_placed_components().size() == 2 and b.wm.get_wires().size() == 6)
	b.run()
	_check_eq("Nothing answers without them", b.last_line(), NO_SENSORS)
	b.run(false)
	for i: int in 3:
		b.key(KEY_Z, true)
	b.find_station(C3, PERFBOARD)
	_check("Undo restores parts, values and wires", _same_project(_snapshot(b), before))
	b.run()
	_check_eq("The restored station works", b.last_line(), _line(48.5, 77.7))
	_check_eq("Also its servo", b.servo.get_servo_angle_deg(), 48.0)
	b.run(false)
	b.inter.select_component(b.sonar)
	b.key(KEY_D, true)
	_check_f("Ctrl+D copies the distance", b.inter.get_selected_component().get_distance_cm(), 77.7)
	_check("It is a new part", b.inter.get_selected_component() != b.sonar)
	b.close()


func _test_top_bar(size: Vector2i) -> void:
	var viewport := SubViewport.new()
	viewport.size = size
	get_root().add_child(viewport)
	var b: Bench = _open_bench(viewport)
	var tag: String = "%d x %d: " % [size.x, size.y]
	b.inter.select_component(b.add(SONAR, 0.0))
	b.key(KEY_M)
	b.key(KEY_P)
	# Widest top bar: long project name, First-Person labels, simulation running
	b.hud.set_current_project_name("a_very_long_project_name_that_uses_the_whole_sixty_four_letters_")
	b.hud.set_camera_mode("First-Person")
	await _frames()
	var needed: float = (b.hud.find_child("TopBarMargin", true, false) as Control).get_combined_minimum_size().x
	_check(tag + "the top bar needs at most 1600 px (%.0f)" % needed, needed > 0.0 and needed <= TOP_BAR_LIMIT_PX)
	for child: Control in b.hud.find_child("TopBar", true, false).get_children():
		_check(tag + "%s is inside the window" % child.name,
			child.get_global_rect().position.x >= 0.0 and child.get_global_rect().end.x <= size.x)
	b.close()
	viewport.free()


# ---------------------------------------------------------------------------
# 4. Save / load
# ---------------------------------------------------------------------------
func _snapshot(b: Bench) -> Dictionary:
	var data: Dictionary = ProjectSerializer.serialize_state(
		"snapshot", b.inter.get_placed_components(), b.wm.get_wires())
	data.erase("saved_at")
	return data


## Undo may bring parts and wires back in another order.
func _same_project(a: Dictionary, b: Dictionary) -> bool:
	for list_name: String in ["components", "wires"]:
		var sides: Array = [a, b].map(func(data: Dictionary) -> Array:
			return _sorted((data[list_name] as Array).map(func(entry: Dictionary) -> String: return str(entry))))
		if sides[0] != sides[1]:
			return false
	return true


func _project_path() -> String:
	return "%s/%s.microlab.json" % [TEST_DIR, PROJECT_NAME]


func _remove_test_dir() -> void:
	ProjectSerializer.delete_project_file(_project_path())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	_check("The test folder is removed", not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(TEST_DIR)))


func _test_round_trip(board_id: String, hub_id: String) -> void:
	var tag: String = "%s on %s: " % [board_id, hub_id]
	var b: Bench = _open_station(board_id, hub_id)
	b.root.call("set_projects_dir", TEST_DIR)
	b.inter.set_temperature_c(b.thermo, 36.6)
	b.inter.set_distance_cm(b.sonar, 123.4)
	# Run it first: the servo angle must not end up in the file
	b.run()
	_check_eq(tag + "before saving", b.last_line(), _line(36.6, 123.4))
	b.run(false)
	var before: Dictionary = _snapshot(b)
	await _frames()
	b.click(b.hud.find_child("SaveProjectButton", true, false))
	_check(tag + "the Save window opens", b.hud.is_save_modal_open())
	b.type(PROJECT_NAME)
	b.key(KEY_ENTER)
	_check(tag + "Enter saves the project", FileAccess.file_exists(_project_path()) and not b.hud.is_save_modal_open())
	b.close()

	var text: String = FileAccess.get_file_as_string(_project_path())
	var saved: Dictionary = JSON.parse_string(text)
	_check_eq(tag + "schema version stays 1", int(saved["schema_version"]), 1)
	_check(tag + "no servo angle is saved", not text.contains("angle"))
	for entry: Dictionary in saved["components"]:
		var id: String = entry["component_id"]
		_check_eq(tag + id + " temperature_c", entry.get("temperature_c"), 36.6 if id == THERMO else null)
		_check_eq(tag + id + " distance_cm", entry.get("distance_cm"), 123.4 if id == SONAR else null)

	# load_project() on a bench that is running something else
	b = _open_station(WROOM, BREADBOARD)
	b.run()
	var loaded: Dictionary = b.root.call("load_project", _project_path())
	_check(tag + "loading works: %s" % loaded.get("error", ""), loaded["ok"] and not b.simulating())
	_check_loaded(b, board_id, hub_id, before, tag + "loaded: ")
	b.close()
	await _test_main_menu_handoff(board_id, hub_id, before, tag + "from the menu: ")
	_remove_test_dir()


func _check_loaded(b: Bench, board_id: String, hub_id: String, before: Dictionary, tag: String) -> void:
	b.find_station(board_id, hub_id)
	_check(tag + "parts, values, solder, sketch and wires are identical", _snapshot(b) == before)
	_check_eq(tag + "sensor values", _values(b), [36.6, 123.4])
	_check_eq(tag + "the servo rests at 90", b.servo.get_servo_angle_deg(), 90.0)
	_check(tag + "loading is no Undo step", not b.history.can_undo())
	b.key(KEY_P)
	_check_eq(tag + "it runs", b.last_line(), _line(36.6, 123.4))
	_check_eq(tag + "the servo turns", b.servo.get_servo_angle_deg(), 36.0)
	b.inter.select_component(b.sonar)
	b.inspector.get_distance_slider().value = 10.0
	b.inter.select_component(b.thermo)
	b.inspector.get_temperature_slider().value = 80.0
	_check_eq(tag + "the loaded sensors are live", b.next_line(), _line(80.0, 10.0))
	b.key(KEY_P)


## Main Menu -> Open Project -> Load, with real clicks and the real scene change.
func _test_main_menu_handoff(board_id: String, hub_id: String, before: Dictionary, tag: String) -> void:
	change_scene_to_file(MENU_SCENE)
	await _frames()
	var menu: Control = current_scene as Control
	var panel: OpenProjectPanel = menu.call("get_open_project_panel")
	panel.set_projects_dir(TEST_DIR)
	ViewportInput.click(menu.get_viewport(),
		(menu.find_child("OpenProjectButton", true, false) as Button).get_global_rect().get_center())
	await _frames()
	_check(tag + "the project is listed", panel.visible and panel.get_project_count() == 1)
	ViewportInput.click(menu.get_viewport(),
		(panel.find_child("LoadProjectButton_0", true, false) as Button).get_global_rect().get_center())
	await _frames()
	var workshop: Node3D = current_scene as Node3D
	_check(tag + "the workshop opens", workshop != null and workshop.scene_file_path == WORKSHOP_SCENE)
	if workshop != null:
		workshop.set_process(false)
		var b := Bench.new(workshop)
		_check(tag + "a message confirms it", b.hud.get_toast_text().contains(PROJECT_NAME) and not b.hud.is_toast_error())
		_check_loaded(b, board_id, hub_id, before, tag)
	unload_current_scene()
	await _frames()


## Projects from before the live sensors have neither field. Damaged values are refused and leave the bench alone.
func _test_optional_fields() -> void:
	var b: Bench = _open_station(WROOM, BREADBOARD)
	b.inter.set_temperature_c(b.thermo, 60.0)
	b.inter.set_distance_cm(b.sonar, 60.0)
	var saved: Dictionary = b.root.call("save_project", PROJECT_NAME, TEST_DIR)
	_check("Saving works", saved["ok"])
	var original: String = FileAccess.get_file_as_string(_project_path())
	for change: Array in [
		# component, field, value (null = left out), loads
		[THERMO, "temperature_c", null, true], [SONAR, "distance_cm", null, true],
		[THERMO, "temperature_c", 126.0, false], [THERMO, "temperature_c", "60", false],
		[SONAR, "distance_cm", 1.0, false], [SONAR, "distance_cm", 401.0, false],
		[SONAR, "distance_cm", [60.0], false], [SERVO, "distance_cm", 60.0, false],
		[SONAR, "temperature_c", 60.0, false], [WROOM, "temperature_c", 60.0, false],
	]:
		var tag: String = "%s %s = %s: " % [change[0], change[1], change[2]]
		var data: Dictionary = JSON.parse_string(original)
		for entry: Dictionary in data["components"]:
			if entry["component_id"] == change[0]:
				if change[2] == null:
					entry.erase(change[1])
				else:
					entry[change[1]] = change[2]
		var file: FileAccess = FileAccess.open(_project_path(), FileAccess.WRITE)
		file.store_string(JSON.stringify(data))
		file.close()
		b.find_station(WROOM, BREADBOARD)
		b.inter.set_temperature_c(b.thermo, 70.0)
		b.inter.set_distance_cm(b.sonar, 70.0)
		_check_eq(tag + "loads", (b.root.call("load_project", _project_path()) as Dictionary)["ok"], change[3])
		b.find_station(WROOM, BREADBOARD)
		var expected: Array = [70.0, 70.0]
		if change[3]:
			expected = [25.0, 60.0] if change[0] == THERMO else [60.0, 25.0]
		_check_eq(tag + "values", _values(b), expected)
	b.close()
	_remove_test_dir()
