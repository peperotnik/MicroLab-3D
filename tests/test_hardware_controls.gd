extends SceneTree
## Hardware controls: complete pin headers with ICSP and SWD, room for plugs and
## wires under the domes of the LEDs, the RESET and BOOT buttons, the BOOT0 / BOOT1 jumpers with the
## bootloader, and the LEDs on the boards. Clicks go through the viewport like those of a real mouse.
## Run: godot --headless --path . --script res://tests/test_hardware_controls.gd
## Exit code 0 = all passed, 1 = failure.

const TEST_DIR: String = "user://test_hardware_controls"
const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const S3: String = "esp32_s3_devkitc"
const WROOM: String = "esp32_wroom_32"
const C3: String = "esp32_c3_supermini"
const BLUE_PILL: String = "stm32_bluepill"
const NANO: String = "arduino_nano"
const UNO: String = "arduino_uno"
const RED_LED: String = "led_5mm_red"
const RGB_LED: String = "led_5mm_rgb"
const SUPPLY: String = "power_supply_5v"
const BATTERY: String = "battery_9v"
const BREADBOARD: String = "breadboard_830"
const PERFBOARD: String = "perfboard_50x70"
const MCU_BOARDS: PackedStringArray = [S3, WROOM, C3, BLUE_PILL, NANO, UNO]
const PITCH_MM: float = 2.54
const RESET: StringName = &"reset"
const BOOT: StringName = &"boot"

## Pins and positions from before the full headers. Saved wires depend on them, so they are written out here. The
## headers of the ESP32-S3 and the Blue Pill have since been turned over: X and Z are the old ones, and the
## height is that of the pads on top of the board.
const OLD_PINS: Dictionary = {
	"esp32_s3_devkitc": {
		"3V3": [-25.4, 10.1, -11.43], "5V": [-22.86, 10.1, -11.43], "GND_1": [-20.32, 10.1, -11.43],
		"GPIO1_ADC": [-15.24, 10.1, -11.43], "GPIO2_ADC": [-12.7, 10.1, -11.43], "GPIO4": [-7.62, 10.1, -11.43],
		"GPIO5": [-5.08, 10.1, -11.43], "GPIO8_SDA": [2.54, 10.1, -11.43], "GPIO9_SCL": [5.08, 10.1, -11.43],
		"GPIO10_CS": [7.62, 10.1, -11.43], "GPIO11_MOSI": [10.16, 10.1, -11.43], "GPIO12_SCK": [12.7, 10.1, -11.43],
		"GPIO13_MISO": [15.24, 10.1, -11.43], "GND_2": [-25.4, 10.1, 11.43], "GPIO43_TX": [-15.24, 10.1, 11.43],
		"GPIO44_RX": [-12.7, 10.1, 11.43], "GPIO38": [0.0, 10.1, 11.43], "GPIO48": [15.24, 10.1, 11.43],
	},
	"stm32_bluepill": {
		"3V3": [-22.86, 10.1, -7.62], "GND_1": [-20.32, 10.1, -7.62], "5V": [-17.78, 10.1, -7.62],
		"PB9": [-15.24, 10.1, -7.62], "PB7_SDA": [-10.16, 10.1, -7.62], "PB6_SCL": [-7.62, 10.1, -7.62],
		"PA0_ADC": [5.08, 10.1, -7.62], "PA1_ADC": [7.62, 10.1, -7.62], "PA4_NSS": [15.24, 10.1, -7.62],
		"PA5_SCK": [17.78, 10.1, -7.62], "PA6_MISO": [20.32, 10.1, -7.62], "PA7_MOSI": [22.86, 10.1, -7.62],
		"GND_2": [-22.86, 10.1, 7.62], "PC13": [-12.7, 10.1, 7.62], "PB12": [0.0, 10.1, 7.62],
		"PA9_TX": [12.7, 10.1, 7.62], "PA10_RX": [15.24, 10.1, 7.62],
	},
	"arduino_nano": {
		"D13": [-17.78, 1.6, 7.62], "3V3": [-15.24, 1.6, 7.62], "AREF": [-12.7, 1.6, 7.62],
		"A0": [-10.16, 1.6, 7.62], "A1": [-7.62, 1.6, 7.62], "A2": [-5.08, 1.6, 7.62], "A3": [-2.54, 1.6, 7.62],
		"A4_SDA": [0.0, 1.6, 7.62], "A5_SCL": [2.54, 1.6, 7.62], "A6": [5.08, 1.6, 7.62], "A7": [7.62, 1.6, 7.62],
		"5V": [10.16, 1.6, 7.62], "RST": [12.7, 1.6, 7.62], "GND": [15.24, 1.6, 7.62], "VIN": [17.78, 1.6, 7.62],
		"D12": [-17.78, 1.6, -7.62], "D11": [-15.24, 1.6, -7.62], "D10": [-12.7, 1.6, -7.62],
		"D9": [-10.16, 1.6, -7.62], "D8": [-7.62, 1.6, -7.62], "D7": [-5.08, 1.6, -7.62], "D6": [-2.54, 1.6, -7.62],
		"D5": [0.0, 1.6, -7.62], "D4": [2.54, 1.6, -7.62], "D3": [5.08, 1.6, -7.62], "D2": [7.62, 1.6, -7.62],
		"GND_2": [10.16, 1.6, -7.62], "RST_2": [12.7, 1.6, -7.62], "D0_RX": [15.24, 1.6, -7.62],
		"D1_TX": [17.78, 1.6, -7.62],
	},
	"led_5mm_red": {
		"A": [-1.27, 0.7, 0.0], "K": [1.27, 0.7, 0.0],
	},
	"led_5mm_rgb": {
		"R": [-1.905, 0.7, -1.27], "GND": [-0.635, 0.7, 1.27], "G": [0.635, 0.7, -1.27], "B": [1.905, 0.7, 1.27],
	},
}
## Board -> [positions in each header row, pins that are not in those rows].
const HEADERS: Dictionary = { S3: [21, 0], BLUE_PILL: [20, 4], NANO: [15, 6] }
const ICSP: Dictionary = {
	"ICSP_MISO": "D12", "ICSP_5V": "5V", "ICSP_SCK": "D13", "ICSP_MOSI": "D11", "ICSP_RST": "RST",
	"ICSP_GND": "GND",
}
## Board -> [pin in a sketch, pin ID] of the BOOT button.
const BOOT_PINS: Dictionary = { S3: ["0", "GPIO0"], WROOM: ["0", "GPIO0"], C3: ["9", "GPIO9_SCL"] }

const COUNTER: String = (
	"int n = 0;\nvoid setup() { Serial.begin(9600); Serial.println(\"boot\"); }\n"
	+ "void loop() { n++; Serial.println(n); delay(100); }"
)
const IDLE: String = "void setup() { }\nvoid loop() { }"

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
	# Headers
	_test_old_pins()
	_test_headers()
	await _test_pins_can_be_wired()
	_test_new_gpios_in_sketches()
	_test_icsp()
	_test_swd()
	for id: String in [S3, BLUE_PILL, NANO]:
		await _test_mounting(id)
	# LEDs
	for id: String in [RED_LED, RGB_LED]:
		_test_led_plug_room(id)
		_test_led_wire_paths(id)
		_test_mounted_led(id)
	_test_led_wires_in_place()
	# Buttons and jumpers
	for id: String in MCU_BOARDS:
		await _test_reset(id)
	await _test_reset_only_one_board()
	await _test_reset_without_power()
	for id: String in BOOT_PINS:
		await _test_boot(id)
	await _test_release_paths()
	await _test_picking()
	await _test_jumpers()
	await _test_bootloader()
	_test_jumper_projects()
	# LEDs on the boards
	_test_s3_rgb_led()
	_test_pc13_led()
	_test_supply_led()
	_test_examples()
	_remove_test_dir()

	await _frames()
	_check_eq("No orphan nodes remain", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	if _failures == 0:
		print("=== Hardware Controls Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Hardware Controls Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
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

	func _init(workshop: Node3D) -> void:
		root = workshop
		inter = root.call("get_interaction")
		wm = root.call("get_wire_manager")
		hud = root.call("get_hud")
		cam = root.call("get_camera_rig")
		sim = root.call("get_simulator")
		mcu = root.call("get_mcu_simulation")
		graph = root.call("get_circuit_graph")

	func add(component_id: String, x_mm: float, z_mm: float = 0.0, code: String = "") -> ComponentInstance:
		var part: ComponentInstance = inter.place_component_at_mm(component_id, x_mm, z_mm)
		if not code.is_empty():
			part.set_firmware_code(code)
		return part

	func wire(a: ComponentInstance, pin_a: String, b: ComponentInstance, pin_b: String) -> WireInstance:
		return wm.add_wire(a, pin_a, b, pin_b)

	func push(event: InputEvent) -> void:
		root.get_viewport().push_input(event, true)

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
		ev.relative = Vector2(40.0, 25.0)
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
		push(ev)

	func click_at(pos: Vector2) -> void:
		mouse(pos, true)
		mouse(pos, false)

	## Looks down on this place.
	func look_at(at_mm: Vector3, distance_mm: float = 160.0) -> void:
		cam._target_yaw = 0.0
		cam.orbit_by_pixels(Vector2(0.0, 2000.0))
		cam._target_focus = Units.mm_v3(at_mm.x, 753.0, at_mm.z)
		cam._target_distance = Units.mm(distance_mm)
		cam.snap_orbit_to_target()

	func screen(pos_mm: Vector3) -> Vector2:
		return cam.get_camera().unproject_position(Units.mm_vec(pos_mm))

	func pin_pos(comp: ComponentInstance, pin_id: String) -> Vector2:
		return screen(comp.get_pin_collider_world_position_mm(pin_id))

	## Moves the camera over a button or jumper and returns where to click it.
	func aim(comp: ComponentInstance, control_id: StringName) -> Vector2:
		for control: Dictionary in comp.get_behavior().get_onboard_controls():
			if control["id"] == control_id:
				var top_mm: Vector3 = control["center_mm"] + Vector3(0.0, control["size_mm"].y * 0.5, 0.0)
				var at_mm: Vector3 = Units.to_mm_v3(comp.global_transform * Units.mm_vec(top_mm))
				look_at(at_mm)
				return screen(at_mm)
		return Vector2.INF

	func click_control(comp: ComponentInstance, control_id: StringName) -> void:
		click_at(aim(comp, control_id))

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

	func serial() -> String:
		return hud.get_code_editor_panel().get_serial_text()

	func lines() -> PackedStringArray:
		return serial().strip_edges().split("\n")

	func close() -> void:
		root.get_parent().remove_child(root)
		root.free()


## A workshop whose sketches only advance in step().
func _open_bench() -> Bench:
	var workshop: Node3D = (load(WORKSHOP_SCENE) as PackedScene).instantiate() as Node3D
	get_root().add_child(workshop)
	workshop.set_process(false)
	return Bench.new(workshop)


func _frames(count: int = 3) -> void:
	for i: int in count:
		await process_frame


## Colliders of new parts can be picked after the next physics frames.
func _settle() -> void:
	await _frames()
	await physics_frame
	await physics_frame


func _registry() -> ComponentRegistry:
	var registry := ComponentRegistry.new()
	registry.load_from_directory()
	return registry


func _remove_test_dir() -> void:
	if DirAccess.dir_exists_absolute(TEST_DIR):
		for file: String in DirAccess.get_files_at(TEST_DIR):
			DirAccess.remove_absolute(TEST_DIR.path_join(file))
		DirAccess.remove_absolute(TEST_DIR)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("  FAIL: %s" % label)


func _check_eq(label: String, actual: Variant, expected: Variant) -> void:
	_check("%s (got %s, expected %s)" % [label, actual, expected], actual == expected)


func _check_f(label: String, actual: float, expected: float, tolerance: float = 0.01) -> void:
	_check("%s (got %f, expected %f)" % [label, actual, expected], absf(actual - expected) <= tolerance)


func _get_mesh(part: ComponentInstance, node_name: String) -> MeshInstance3D:
	return part.find_child(node_name, true, false) as MeshInstance3D


func _get_top_mm(node: MeshInstance3D) -> float:
	return Units.to_mm((node.global_transform * node.get_aabb()).end.y)


## Seats a part on a board at the first free place.
func _mount(b: Bench, part: ComponentInstance, host: ComponentInstance) -> bool:
	for rot_deg: float in [0.0, 90.0]:
		for i: int in 49:
			@warning_ignore("integer_division")
			var shift := Vector3((i % 7 - 3) * 1.27, 0.0, (i / 7 - 3) * 1.27)
			var seat: Dictionary = PinMounting.find_seat(
				part, host.get_position_mm() + shift, rot_deg, b.inter.get_placed_components()
			)
			if bool(seat["ok"]):
				return part.mount_on(host, seat["holes"])
	return false


# ---------------------------------------------------------------------------
# Headers
# ---------------------------------------------------------------------------
func _test_old_pins() -> void:
	var registry: ComponentRegistry = _registry()
	for id: String in OLD_PINS:
		var data: ComponentData = registry.get_component(id)
		for pin_id: String in OLD_PINS[id]:
			var old: Array = OLD_PINS[id][pin_id]
			var pin: Dictionary = data.get_pin(pin_id)
			_check("%s %s has not moved" % [id, pin_id],
				not pin.is_empty() and (pin["pos_mm"] as Vector3).is_equal_approx(Vector3(old[0], old[1], old[2])))


func _test_headers() -> void:
	var registry: ComponentRegistry = _registry()
	for id: String in HEADERS:
		var data: ComponentData = registry.get_component(id)
		var rows: Dictionary = {}
		for pin: Dictionary in data.get_mount_pins():
			(rows.get_or_add(pin["pos_mm"].z, []) as Array).append(pin["pos_mm"].x)
		_check_eq(id + ": two header rows", rows.size(), 2)
		for xs: Array in rows.values():
			xs.sort()
			_check_eq(id + ": pins in a row", xs.size(), HEADERS[id][0])
			for i: int in range(1, xs.size()):
				_check_f(id + ": no gap", xs[i] - xs[i - 1], PITCH_MM, 0.001)
		_check_eq(id + ": other pins", data.pins.size() - data.get_mount_pins().size(), HEADERS[id][1])
		_check(id + ": the pins fit the board", data.pins.all(func(pin: Dictionary) -> bool:
			return absf(pin["pos_mm"].x) < data.dimensions_mm.x * 0.5 and absf(pin["pos_mm"].z) < data.dimensions_mm.z * 0.5))
		# Every position of a strip has metal, with a low solder joint on its pad
		var part: ComponentInstance = ComponentFactory.create_instance(data)
		get_root().add_child(part)
		var shape: TriangleMesh = _get_mesh(part, "BodyMesh").mesh.generate_triangle_mesh()
		for pin: Dictionary in data.pins:
			var at: Vector3 = pin["pos_mm"]
			var hit: Dictionary = shape.intersect_segment(Units.mm_v3(at.x, 30.0, at.z), Units.mm_v3(at.x, -1.0, at.z))
			_check("%s: gold on %s" % [id, pin["id"]], not hit.is_empty())
			if not hit.is_empty() and data.is_mount_pin(pin["id"]) and id != NANO:
				var stub_mm: float = Units.to_mm((hit["position"] as Vector3).y) - at.y
				_check("%s: %s ends in a low solder joint (%.2f mm)" % [id, pin["id"], stub_mm], stub_mm > 0.0 and stub_mm <= 1.0)
		part.free()


## Every pin can be hit with the mouse, and the Wire tool connects a new one.
func _test_pins_can_be_wired() -> void:
	var b: Bench = _open_bench()
	var x_mm: float = -120.0
	var boards: Dictionary = {}
	for id: String in HEADERS:
		boards[id] = b.add(id, x_mm)
		x_mm += 110.0
	await _settle()
	for id: String in HEADERS:
		var part: ComponentInstance = boards[id]
		for pin: Dictionary in part.component_data.pins:
			b.look_at(part.get_pin_world_position_mm(pin["id"]))
			_check_eq("%s: the cursor finds %s" % [id, pin["id"]],
				b.inter.raycast_pin_from_screen(b.pin_pos(part, pin["id"])).get("pin_id", ""), pin["id"])
	b.inter.set_tool(WorkbenchInteraction.Tool.WIRE)
	var links: Array[Array] = [
		[boards[S3], "GPIO35", boards[S3], "GPIO36"], [boards[BLUE_PILL], "SWCLK", boards[BLUE_PILL], "PB0"],
		[boards[NANO], "ICSP_SCK", boards[NANO], "ICSP_MOSI"],
	]
	for link: Array in links:
		var before: int = b.wm.get_wires().size()
		for i: int in 2:
			b.look_at((link[i * 2] as ComponentInstance).get_pin_world_position_mm(link[i * 2 + 1]))
			b.click_at(b.pin_pos(link[i * 2], link[i * 2 + 1]))
		_check_eq("Clicks wire %s to %s" % [link[1], link[3]], b.wm.get_wires().size(), before + 1)
	b.close()


func _test_new_gpios_in_sketches() -> void:
	for spec: Array in [[S3, 3.3], [BLUE_PILL, 3.3]]:
		var b: Bench = _open_bench()
		var part: ComponentInstance = b.add(spec[0], 0.0)
		var map := McuPinMap.new(part.component_data)
		var driven: PackedStringArray = []
		var code: String = "void setup() {"
		for pin: Dictionary in part.component_data.pins:
			if not OLD_PINS[spec[0]].has(pin["id"]) and map.has_pin(pin["id"]):
				driven.append(pin["id"])
				code += " pinMode(%s, OUTPUT); digitalWrite(%s, HIGH);" % [pin["id"], pin["id"]]
		part.set_firmware_code(code + " }\nvoid loop() { }")
		_check(spec[0] + ": it has new GPIOs", driven.size() >= 18)
		b.run()
		b.step(0.01)
		for pin_id: String in driven:
			_check_f("%s: %s is HIGH" % [spec[0], pin_id], b.volts(part, pin_id), spec[1])
		_check(spec[0] + ": no short, no errors", not b.has_short() and not b.serial().contains("ERROR"))
		b.close()


func _test_icsp() -> void:
	for power: String in ["usb", "vin", "none"]:
		var b: Bench = _open_bench()
		var nano: ComponentInstance = b.add(
			NANO, 0.0, 0.0, "void setup() { pinMode(13, OUTPUT); digitalWrite(13, HIGH); pinMode(12, INPUT_PULLUP); pinMode(11, OUTPUT); }\nvoid loop() { }"
		)
		for pin_id: String in ICSP:
			_check(pin_id + " is no hole pin", not nano.component_data.is_mount_pin(pin_id))
		b.inter.set_component_value(nano, McuBoardBehavior.USB_POWER, float(power == "usb"))
		if power == "vin":
			var battery: ComponentInstance = b.add(BATTERY, -80.0)
			b.wire(battery, "+9V", nano, "VIN")
			b.wire(battery, "GND", nano, "ICSP_GND")
		# An LED on the ICSP header, and wires between pins that are one net anyway
		var led: ComponentInstance = b.add(RED_LED, 60.0)
		var resistor: ComponentInstance = b.add("resistor_220", 80.0)
		b.wire(nano, "ICSP_SCK", resistor, "LEAD_A")
		b.wire(resistor, "LEAD_B", led, "A")
		b.wire(led, "K", nano, "ICSP_GND")
		b.wire(nano, "ICSP_5V", nano, "5V")
		b.run()
		b.step(0.01)
		_check(power + ": ICSP makes no short", not b.has_short())
		_check_eq(power + ": the LED on ICSP_SCK", b.sim.get_led_state(led.instance_id).get("lit", false), power != "none")
		_check_eq(power + ": the board runs", b.mcu.is_board_running(nano.instance_id), power != "none")
		if power != "none":
			for pin_id: String in ICSP:
				var volts: Array[float] = [b.volts(nano, pin_id), b.volts(nano, ICSP[pin_id])]
				# Nothing drives RST
				_check("%s: %s is %s (%s)" % [power, pin_id, ICSP[pin_id], volts],
					is_nan(volts[0]) and is_nan(volts[1]) if pin_id == "ICSP_RST" else absf(volts[0] - volts[1]) < 0.001)
			_check_f(power + ": ICSP_5V", b.volts(nano, "ICSP_5V"), 5.0)
			_check_f(power + ": ICSP_GND", b.volts(nano, "ICSP_GND"), 0.0)
		b.run(false)
		b.wire(nano, "ICSP_5V", nano, "ICSP_GND")
		b.run()
		_check(power + ": 5V to GND on ICSP is a short, as on the header pins", b.has_short())
		b.close()


func _test_swd() -> void:
	var b: Bench = _open_bench()
	var part: ComponentInstance = b.add(BLUE_PILL, 0.0, 0.0, IDLE)
	var led: ComponentInstance = b.add(RED_LED, 60.0)
	var resistor: ComponentInstance = b.add("resistor_220", 80.0)
	b.wire(part, "SWD_3V3", resistor, "LEAD_A")
	b.wire(resistor, "LEAD_B", led, "A")
	b.wire(led, "K", part, "SWD_GND")
	b.wire(part, "SWD_3V3", part, "3V3")
	b.wire(part, "SWD_GND", part, "GND_1")
	b.run()
	b.step(0.01)
	_check("SWD makes no short", not b.has_short())
	_check("An LED runs from SWD power", b.sim.get_led_state(led.instance_id)["lit"])
	for link: Array in [["SWD_3V3", 3.3], ["3V3_2", 3.3], ["SWD_GND", 0.0], ["GND_3", 0.0]]:
		_check_f("%s voltage" % link[0], b.volts(part, link[0]), link[1])
	b.run(false)
	for pin_id: String in ["SWD_3V3", "SWDIO", "SWCLK", "SWD_GND"]:
		_check(pin_id + " is no hole pin", not part.component_data.is_mount_pin(pin_id))
	b.wire(part, "SWD_3V3", part, "SWD_GND")
	b.run()
	_check("SWD power to ground is a short", b.has_short())
	b.close()


## A board in a breadboard uses a hole per header pin. A project that was saved when the board had fewer pins
## gets the other holes when it loads.
func _test_mounting(id: String) -> void:
	var b: Bench = _open_bench()
	var host: ComponentInstance = b.add(BREADBOARD, 0.0, 0.0)
	var part: ComponentInstance = b.add(id, 0.0, 100.0)
	_check(id + " fits the breadboard", _mount(b, part, host))
	var holes: Dictionary = part.get_mount()["holes"].duplicate()
	_check_eq(id + ": a hole per header pin", holes.size(), part.component_data.get_mount_pins().size())
	for pin: Dictionary in part.component_data.get_mount_pins():
		var pin_mm: Vector3 = part.get_pin_world_position_mm(pin["id"])
		var hole_mm: Vector3 = host.get_pin_world_position_mm(holes[pin["id"]])
		_check("%s: %s is over its hole" % [id, pin["id"]],
			Vector2(pin_mm.x, pin_mm.z).distance_to(Vector2(hole_mm.x, hole_mm.z)) <= PinMounting.MAX_LEAD_BEND_MM + 0.01)

	b.root.call("set_projects_dir", TEST_DIR)
	var saved: Dictionary = b.root.call("save_project", "mounted_" + id)
	_check(id + ": saved", saved["ok"])
	var path: String = TEST_DIR.path_join("mounted_%s.microlab.json" % id)
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for entry: Dictionary in file["components"]:
		if entry.has("mount"):
			for pin_id: String in (entry["mount"]["holes"] as Dictionary).keys():
				if not OLD_PINS[id].has(pin_id):
					entry["mount"]["holes"].erase(pin_id)
	var writer := FileAccess.open(path, FileAccess.WRITE)
	writer.store_string(JSON.stringify(file))
	writer.close()
	var loaded: Dictionary = b.root.call("load_project", path)
	_check("%s: an old project loads (%s)" % [id, loaded["error"]], loaded["ok"])
	for comp: ComponentInstance in b.inter.get_placed_components():
		if comp.component_data.id == id:
			_check(id + ": still mounted", comp.is_mounted())
			_check_eq(id + ": all holes are back", comp.get_mount()["holes"], holes)
	b.close()
	await _frames(1)


# ---------------------------------------------------------------------------
# LEDs
# ---------------------------------------------------------------------------
func _test_led_plug_room(id: String) -> void:
	var b: Bench = _open_bench()
	var led: ComponentInstance = b.add(id, 0.0)
	var supply: ComponentInstance = b.add(SUPPLY, 80.0)
	var lens: MeshInstance3D = _get_mesh(led, "LEDBulbMesh")
	var lens_box: AABB = lens.global_transform * lens.get_aabb()
	var base_mm: float = led.get_position_mm().y
	_check_f(id + ": the lens starts at the flange", Units.to_mm(lens_box.position.y) - base_mm, LightBehavior.FLANGE_MM)
	_check_f(id + ": the dome fills the height", Units.to_mm(lens_box.end.y) - base_mm, led.component_data.dimensions_mm.y)
	_check(id + ": the leads reach the lens", _get_top_mm(_get_mesh(led, "Leads")) >= Units.to_mm(lens_box.position.y) - 0.01)
	var light_mm: float = Units.to_mm(led.get_led_light().global_position.y) - base_mm
	_check(id + ": the light is inside the lens", light_mm > LightBehavior.FLANGE_MM and light_mm < led.component_data.dimensions_mm.y)
	for pin: Dictionary in led.component_data.pins:
		var wire: WireInstance = b.wire(led, pin["id"], supply, "GND" if pin["type"] == "gnd" else "5V")
		var sleeve: MeshInstance3D = wire.get_sleeves()[0]
		var top_mm: float = _get_top_mm(sleeve)
		_check("%s: the sleeve on %s ends below the lens" % [id, pin["id"]], top_mm < Units.to_mm(lens_box.position.y) - 1.0)
		_check("%s: the sleeve on %s stands on its lead" % [id, pin["id"]], sleeve.global_basis.y.normalized().is_equal_approx(Vector3.UP))
	b.close()


## Smallest distance between the surface of the tube and the lens, seen as a cylinder around the rim.
func _get_lens_gap_mm(path: PackedVector3Array, led: ComponentInstance) -> float:
	var middle: Vector3 = led.get_position_mm()
	var bottom: float = middle.y + LightBehavior.FLANGE_MM
	var top: float = middle.y + led.component_data.dimensions_mm.y
	var rim: float = led.component_data.dimensions_mm.x * 0.5
	var gap: float = INF
	for i: int in range(1, path.size()):
		for step: int in 6:
			var at: Vector3 = path[i - 1].lerp(path[i], step / 5.0)
			var side: float = Vector2(at.x - middle.x, at.z - middle.z).length() - rim
			var above: float = maxf(bottom - at.y, at.y - top)
			gap = minf(gap, Vector2(maxf(side, 0.0), maxf(above, 0.0)).length() if maxf(side, above) > 0.0 else maxf(side, above))
	return gap - WireData.DEFAULT_RADIUS_MM


## Wires in all directions, near and far, straight and bent, at several angles of the LED.
func _test_led_wire_paths(id: String) -> void:
	var b: Bench = _open_bench()
	var led: ComponentInstance = b.add(id, 0.0)
	for yaw: float in [0.0, 90.0, 37.0]:
		led.set_rotation_deg(yaw)
		for pin: Dictionary in led.component_data.pins:
			var pin_id: String = pin["id"]
			var pin_mm: Vector3 = led.get_pin_collider_world_position_mm(pin_id)
			var smallest: float = INF
			var neighbor: float = INF
			for i: int in 24:
				for distance: float in [9.0, 15.0, 40.0, 200.0]:
					for height: float in [-1.0, 12.0]:
						var dir := Vector3(cos(TAU * i / 24.0), 0.0, sin(TAU * i / 24.0))
						var end_mm: Vector3 = led.get_position_mm() + dir * distance + Vector3(0.0, height, 0.0)
						var side := Vector3(-dir.z, 0.0, dir.x)
						for bends: PackedVector3Array in [
							PackedVector3Array(),
							PackedVector3Array([led.get_position_mm() + dir * 12.0 + side * 12.0 + Vector3(0.0, 6.0, 0.0)]),
						]:
							var exit_mm: Vector3 = WireInstance.find_exit_mm(led, pin_id, end_mm if bends.is_empty() else bends[0])
							var path: PackedVector3Array = WireInstance.compute_path_mm(pin_mm, end_mm, bends, exit_mm)
							# The other end has no exit, so a wire that ends close by is not judged there
							if bends.is_empty() or distance > 15.0:
								smallest = minf(smallest, _get_lens_gap_mm(path, led))
							for other: Dictionary in led.component_data.pins:
								if other["id"] == pin_id:
									continue
								var other_mm: Vector3 = led.get_pin_collider_world_position_mm(other["id"])
								for point: Vector3 in path:
									if point.y < led.get_position_mm().y + LightBehavior.FLANGE_MM:
										neighbor = minf(neighbor, Vector2(point.x - other_mm.x, point.z - other_mm.z).length())
			_check("%s at %d°: wires on %s stay out of the lens (%.2f mm)" % [id, int(yaw), pin_id, smallest], smallest > 0.1)
			_check("%s at %d°: wires on %s pass the other leads (%.2f mm)" % [id, int(yaw), pin_id, neighbor], neighbor >= 1.2)
	b.close()


## Real wires: from an LED to itself, to another LED, to a board, bent, and the preview.
func _test_led_wires_in_place() -> void:
	var b: Bench = _open_bench()
	var red: ComponentInstance = b.add(RED_LED, 0.0)
	var rgb: ComponentInstance = b.add(RGB_LED, 25.0)
	var nano: ComponentInstance = b.add(NANO, -60.0, 20.0)
	var wires: Array[WireInstance] = [
		b.wire(red, "A", red, "K"), b.wire(red, "K", rgb, "GND"), b.wire(red, "A", rgb, "R"),
		b.wire(rgb, "R", rgb, "B"), b.wire(rgb, "G", nano, "D9"), b.wire(rgb, "GND", nano, "GND"),
		b.wire(red, "A", nano, "D13"), b.wire(red, "K", nano, "GND"),
	]
	wires[6].set_bends_mm(PackedVector3Array([Vector3(20.0, 770.0, -25.0), Vector3(-40.0, 765.0, -30.0)]))
	for wire: WireInstance in wires:
		var tag: String = "%s %s - %s %s" % [
			wire.component_a.component_data.id, wire.wire_data.pin_a_id, wire.component_b.component_data.id, wire.wire_data.pin_b_id,
		]
		for led: ComponentInstance in [red, rgb]:
			if wire.component_a == led or wire.component_b == led:
				_check("%s stays out of %s" % [tag, led.component_data.id], _get_lens_gap_mm(wire.get_path_mm(), led) > 0.1)
		_check(tag + " ends on its pins", wire.get_path_mm()[0].is_equal_approx(wire.get_endpoint_a_mm())
			and wire.get_path_mm()[-1].is_equal_approx(wire.get_endpoint_b_mm()))
	red.set_position_mm(red.get_position_mm() + Vector3(0.0, 0.0, 30.0))
	wires[7].refresh_geometry()
	_check("It still does after the LED moved", _get_lens_gap_mm(wires[7].get_path_mm(), red) > 0.1)
	# The preview is built like the wire that it becomes
	b.wm.begin_preview(red, "A")
	b.wm.update_preview(rgb.get_pin_collider_world_position_mm("B"), rgb, "B")
	var preview: AABB = b.wm.get_preview_mesh_instance().mesh.get_aabb()
	b.wm.cancel_preview()
	_check("The preview has the shape of the wire", preview.is_equal_approx(b.wire(red, "A", rgb, "B").get_mesh_instance().mesh.get_aabb()))
	# Parts whose body is not above their pins keep the free arch
	_check("No exit on a board", not WireInstance.find_exit_mm(nano, "D9", Vector3.ZERO).is_finite())
	b.close()


func _test_mounted_led(id: String) -> void:
	for host_id: String in [BREADBOARD, PERFBOARD]:
		var b: Bench = _open_bench()
		var host: ComponentInstance = b.add(host_id, 0.0)
		var led: ComponentInstance = b.add(id, 0.0, 80.0)
		var tag: String = "%s on %s" % [id, host_id]
		_check(tag + ": mounts", _mount(b, led, host))
		_check_eq(tag + ": a hole per lead", led.get_mount()["holes"].size(), led.component_data.pins.size())
		var legs: MeshInstance3D = null
		for node: Node in led.find_children("*", "MountLeads", true, false):
			legs = node
		var low_mm: float = Units.to_mm((legs.global_transform * legs.get_aabb()).position.y)
		var top_mm: float = host.get_position_mm().y + host.component_data.dimensions_mm.y
		_check(tag + ": the legs go into the holes", low_mm < top_mm - 1.0)
		_check(tag + ": the lens is above the board", Units.to_mm(
			(_get_mesh(led, "LEDBulbMesh").global_transform * _get_mesh(led, "LEDBulbMesh").get_aabb()).position.y) > top_mm + 10.0)
		if host_id == PERFBOARD:
			_check(tag + ": the legs come out below", low_mm < host.get_position_mm().y - 0.5)
			b.inter.set_board_flipped(host, true, true)
			var tip_mm: float = Units.to_mm((legs.global_transform * legs.get_aabb()).end.y)
			var lens_mm: float = _get_top_mm(_get_mesh(led, "LEDBulbMesh"))
			_check(tag + ": flipped, the legs point up", tip_mm > lens_mm + 10.0)
			_check(tag + ": flipped, the lens stays above the bench", Units.to_mm(
				(_get_mesh(led, "LEDBulbMesh").global_transform * _get_mesh(led, "LEDBulbMesh").get_aabb()).position.y) >= 752.9)
		b.close()


# ---------------------------------------------------------------------------
# RESET and BOOT
# ---------------------------------------------------------------------------
func _count(lines: PackedStringArray, text: String) -> int:
	var found: int = 0
	for line: String in lines:
		found += int(line.contains(text))
	return found


func _test_reset(id: String) -> void:
	var b: Bench = _open_bench()
	var part: ComponentInstance = b.add(id, 0.0, 0.0, COUNTER)
	await _settle()
	# While editing, a click on the button only selects the board
	b.click_control(part, RESET)
	_check_eq(id + ": RESET does nothing while editing", b.inter.get_selected_component(), part)
	b.run()
	b.step(0.45)
	_check_eq(id + ": it counts", b.lines()[-1], "5")
	var cap: MeshInstance3D = _get_mesh(part, "ResetButtonCap")
	_check_eq(id + ": boards drawn here have a cap", cap != null, id in [S3, BLUE_PILL, NANO, UNO])
	var rest_mm: float = _get_top_mm(cap) if cap != null else 0.0
	var at: Vector2 = b.aim(part, RESET)
	var yaw: float = b.cam._target_yaw
	var pose: Vector3 = part.get_position_mm()
	b.motion(at)
	_check(id + ": the hint names the button", b.inter._get_context_hint().contains("RESET"))
	b.mouse(at, true)
	_check_eq(id + ": one [RST] line", _count(b.lines(), "[RST]"), 1)
	if cap != null:
		_check_f(id + ": the cap goes down", rest_mm - _get_top_mm(cap), BoardDetails.BUTTON_TRAVEL_MM)
		_check(id + ": the cap stays above the frame", _get_top_mm(cap) - pose.y > 3.0)
	b.motion(at + Vector2(40.0, 25.0), true)
	_check_f(id + ": the camera does not turn", b.cam._target_yaw, yaw, 0.00001)
	b.mouse(at, false)
	_check(id + ": the board stays", part.get_position_mm().is_equal_approx(pose))
	if cap != null:
		_check_f(id + ": the cap comes up", _get_top_mm(cap), rest_mm)
	_check_eq(id + ": setup() ran again", _count(b.lines(), "boot"), 2)
	_check_eq(id + ": the variables start over", b.lines()[-1], "1")
	b.step(0.25)
	_check_eq(id + ": it counts on", b.lines()[-1], "3")
	b.close()


func _test_reset_only_one_board() -> void:
	var b: Bench = _open_bench()
	var code: String = COUNTER.replace("n++;", "n++; pinMode(%s, OUTPUT); digitalWrite(%s, n > 3);")
	var nano: ComponentInstance = b.add(NANO, -50.0, 0.0, code % ["9", "9"])
	var other: ComponentInstance = b.add(BLUE_PILL, 50.0, 0.0, code % ["PB5", "PB5"])
	await _settle()
	b.run()
	b.step(0.45)
	_check("Both pins are HIGH", b.volts(nano, "D9") > 4.9 and b.volts(other, "PB5") > 3.2)
	b.click_control(nano, RESET)
	_check_f("The pin of the reset board is LOW again", b.volts(nano, "D9"), 0.0)
	_check_f("The other board keeps its pin", b.volts(other, "PB5"), 3.3)
	b.step(0.2)
	var last: Dictionary = {}
	for line: String in b.lines():
		last[line.get_slice("]", 0).trim_prefix("[")] = line.get_slice("] ", line.count("] "))
	_check_eq("The Nano counts from 1", last[nano.instance_id], "3")
	_check_eq("The other board counts on", last[other.instance_id], "7")
	_check_eq("The [RST] line names the board", _count(b.lines(), "[%s] [RST]" % nano.instance_id), 1)
	b.close()


func _test_reset_without_power() -> void:
	var b: Bench = _open_bench()
	var nano: ComponentInstance = b.add(NANO, 0.0, 0.0, COUNTER)
	b.inter.set_component_value(nano, McuBoardBehavior.USB_POWER, 0.0)
	await _settle()
	b.run()
	b.click_control(nano, RESET)
	_check("RESET without power starts nothing", not b.serial().contains("RST") and not b.serial().contains("boot"))
	b.close()


func _test_boot(id: String) -> void:
	var b: Bench = _open_bench()
	var part: ComponentInstance = b.add(id, 0.0, 0.0, (
		"void setup() { Serial.begin(9600); pinMode(%s, INPUT_PULLUP); }\n"
		+ "void loop() { Serial.println(digitalRead(%s)); delay(10); }"
	).replace("%s", BOOT_PINS[id][0]))
	await _settle()
	b.run()
	b.step(0.05)
	var pin_id: String = BOOT_PINS[id][1]
	_check_eq(id + ": HIGH at rest", b.lines()[-1], "1")
	var cap: MeshInstance3D = _get_mesh(part, "BootButtonCap")
	_check_eq(id + ": cap", cap != null, id == S3)
	var rest_mm: float = _get_top_mm(cap) if cap != null else 0.0
	for round_number: int in 2:
		var at: Vector2 = b.aim(part, BOOT)
		b.mouse(at, true)
		_check_f(id + ": the pin is at GND", b.volts(part, pin_id), 0.0)
		b.step(0.05)
		_check_eq(id + ": LOW while held", b.lines()[-1], "0")
		if cap != null:
			_check_f(id + ": the cap goes down", rest_mm - _get_top_mm(cap), BoardDetails.BUTTON_TRAVEL_MM)
		b.step(0.5)
		_check_eq(id + ": still LOW", b.lines()[-1], "0")
		b.mouse(at, false)
		b.step(0.05)
		_check_eq(id + ": HIGH when released", b.lines()[-1], "1")
		if cap != null:
			_check_f(id + ": the cap comes up", _get_top_mm(cap), rest_mm)
	_check(id + ": no reset, no short", not b.serial().contains("RST") and not b.has_short())
	b.run(false)
	b.click_control(part, BOOT)
	_check(id + ": nothing is held while editing", not part.get_behavior().is_control_held(BOOT))
	b.close()


## However a press ends, the button comes up.
func _test_release_paths() -> void:
	for way: String in ["over the HUD", "stop", "pause", "focus", "delete all"]:
		var b: Bench = _open_bench()
		var part: ComponentInstance = b.add(S3, 0.0, 0.0, IDLE)
		await _settle()
		b.run()
		b.mouse(b.aim(part, BOOT), true)
		_check(way + ": held", part.get_behavior().is_control_held(BOOT))
		match way:
			"over the HUD":
				b.mouse(Vector2(20.0, 20.0), false)
			"stop":
				b.run(false)
			"pause":
				b.root.call("open_pause")
			"focus":
				b.inter.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
			"delete all":
				b.run(false)
				b.inter.clear_workbench()
		if way != "delete all":
			_check(way + ": released", not part.get_behavior().is_control_held(BOOT))
		if b.simulating():
			_check(way + ": GPIO0 is no longer at GND", is_nan(b.volts(part, "GPIO0")))
		b.close()


## The zones cover the buttons only, have no colliders, and lose against whatever is in front of them.
func _test_picking() -> void:
	var b: Bench = _open_bench()
	var part: ComponentInstance = b.add(BLUE_PILL, 0.0, 0.0, COUNTER)
	await _settle()
	var bodies: int = part.find_children("*", "CollisionObject3D", true, false).size()
	_check_eq("One collider for the body and one per pin", bodies, 1 + part.component_data.pins.size())
	b.run()
	b.look_at(part.get_position_mm())
	var beside: Vector2 = b.screen(part.get_position_mm() + Vector3(8.0, 3.0, 0.0))
	b.click_at(beside)
	_check("A click beside the button does nothing", not b.serial().contains("RST"))
	for pin_id: String in ["SWDIO", "PA4_NSS", "PA9_TX"]:
		b.look_at(part.get_pin_world_position_mm(pin_id))
		_check(pin_id + " is not covered by a button", not b.inter.raycast_onboard_control_from_screen(b.pin_pos(part, pin_id))["hit"])
	var at: Vector2 = b.aim(part, RESET)
	var origin: Vector3 = b.cam.get_camera().project_ray_origin(at)
	var dir: Vector3 = b.cam.get_camera().project_ray_normal(at)
	_check("The ray finds RESET", b.inter.raycast_onboard_control_ray(origin, dir).get("id", &"") == RESET)
	b.run(false)
	_check("While editing RESET is no control", not b.inter.raycast_onboard_control_ray(origin, dir)["hit"])
	# Turned boards
	for yaw: float in [90.0, 180.0, 270.0]:
		part.set_rotation_deg(yaw)
		await _settle()
		at = b.aim(part, &"boot0")
		_check_eq("BOOT0 at %d°" % int(yaw), b.inter.raycast_onboard_control_from_screen(at).get("id", &""), &"boot0")
	b.close()


# ---------------------------------------------------------------------------
# Jumpers and bootloader
# ---------------------------------------------------------------------------
func _test_jumpers() -> void:
	var b: Bench = _open_bench()
	var part: ComponentInstance = b.add(BLUE_PILL, 0.0, 0.0, COUNTER)
	await _settle()
	var behavior: BluePillBehavior = part.get_behavior()
	for simulating: bool in [false, true]:
		b.run(simulating)
		for row: int in 2:
			var key: StringName = BluePillBehavior.JUMPERS[row]
			var tag: String = "%s, simulating %s" % [key, simulating]
			var cap: MeshInstance3D = _get_mesh(part, "Boot%dJumper" % row)
			var rest_mm: float = Units.to_mm(cap.position.x)
			var other: StringName = BluePillBehavior.JUMPERS[1 - row]
			var at: Vector2 = b.aim(part, key)
			var yaw: float = b.cam._target_yaw
			var pose: Vector3 = part.get_position_mm()
			b.motion(at)
			_check(tag + ": the hint names it", b.inter._get_context_hint().contains(String(key).to_upper()))
			b.mouse(at, true)
			b.motion(at + Vector2(60.0, 40.0), true)
			b.mouse(at + Vector2(60.0, 40.0), false)
			_check_eq(tag + ": on 1", behavior.get_value(key), 1.0)
			_check_eq(tag + ": the other stays", behavior.get_value(other), 0.0)
			_check(tag + ": the board and the camera stay",
				part.get_position_mm().is_equal_approx(pose) and is_equal_approx(b.cam._target_yaw, yaw))
			await create_timer(0.15).timeout
			_check_f(tag + ": the cap moved one pin", absf(Units.to_mm(cap.position.x) - rest_mm), PITCH_MM)
			_check(tag + ": the Inspector shows it", b.hud.get_inspector_panel().is_boot_jumper_control_visible()
				and b.hud.get_inspector_panel().get_boot_jumper_button(row).button_pressed)
			b.click_control(part, key)
			_check_eq(tag + ": back on 0", behavior.get_value(key), 0.0)
			await create_timer(0.15).timeout
			_check_f(tag + ": the cap is back", Units.to_mm(cap.position.x), rest_mm)
	b.run(false)
	b.click_control(part, &"boot0")
	b.inter.get_history().undo()
	_check_eq("Undo", behavior.get_value(&"boot0"), 0.0)
	b.inter.get_history().redo()
	_check_eq("Redo", behavior.get_value(&"boot0"), 1.0)
	b.inter.select_component(part)
	var copy: ComponentInstance = b.inter.duplicate_selected()
	_check_eq("A duplicate keeps it", copy.get_behavior().get_value(&"boot0"), 1.0)
	b.hud.get_inspector_panel().get_boot_jumper_button(1).button_pressed = true
	_check_eq("The Inspector switch moves BOOT1", b.inter.get_selected_component().get_behavior().get_value(&"boot1"), 1.0)
	b.close()


func _test_bootloader() -> void:
	var b: Bench = _open_bench()
	var part: ComponentInstance = b.add(BLUE_PILL, 0.0, 0.0, COUNTER)
	await _settle()
	b.click_control(part, &"boot0")
	b.run()
	b.step(0.5)
	_check("BOOT0 = 1: setup() does not run", not b.serial().contains("boot\n") and not b.mcu.is_board_running(part.instance_id))
	_check("The board is in its bootloader", b.mcu.is_board_in_bootloader(part.instance_id))
	_check("The monitor says what to do", b.serial().contains("BOOT0") and b.serial().contains("RESET"))
	_check_eq("Once", _count(b.lines(), "[BOOT]"), 1)
	_check("The board has power", b.sim.is_board_powered(part.instance_id) and part.get_behavior().indicator_material.emission_enabled)
	b.click_control(part, RESET)
	_check_eq("RESET stays in the bootloader", _count(b.lines(), "[BOOT]"), 2)
	# Moving the jumper alone does nothing, as on a real board
	b.click_control(part, &"boot0")
	b.step(0.2)
	_check("The sketch waits for RESET", b.mcu.is_board_in_bootloader(part.instance_id))
	b.click_control(part, RESET)
	_check("RESET starts the sketch", b.mcu.is_board_running(part.instance_id))
	b.step(0.25)
	_check_eq("It counts from 1", b.lines()[-1], "3")
	b.click_control(part, &"boot0")
	b.step(0.2)
	_check_eq("It goes on until RESET", b.lines()[-1], "5")
	b.click_control(part, &"boot1")
	b.click_control(part, RESET)
	b.step(0.2)
	_check("BOOT0 = BOOT1 = 1: no sketch either", b.mcu.is_board_in_bootloader(part.instance_id) and b.serial().contains("RAM"))
	b.click_control(part, &"boot0")
	b.click_control(part, RESET)
	_check("BOOT1 alone does not stop it", b.mcu.is_board_running(part.instance_id))
	b.close()


func _test_jumper_projects() -> void:
	var b: Bench = _open_bench()
	b.root.call("set_projects_dir", TEST_DIR)
	b.add(BLUE_PILL, 0.0)
	var path: String = TEST_DIR.path_join("jumpers.microlab.json")
	b.root.call("save_project", "jumpers")
	var text: String = FileAccess.get_file_as_string(path)
	_check("Position 0 is not written", not text.contains("boot0") and not text.contains("boot1"))
	b.inter.set_component_value(b.inter.get_placed_components()[0], &"boot0", 1.0)
	b.root.call("save_project", "jumpers")
	_check("It loads", b.root.call("load_project", path)["ok"])
	var part: ComponentInstance = b.inter.get_placed_components()[0]
	_check("BOOT0 is saved", part.get_behavior().get_value(&"boot0") == 1.0 and part.get_behavior().get_value(&"boot1") == 0.0)
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var blue_pill: ComponentData = part.component_data
	for bad: Variant in [2, 0.5, "1", null, true]:
		var entry: Dictionary = (file["components"][0] as Dictionary).duplicate(true)
		entry["boot0"] = bad
		_check("Refused: %s" % [bad], not BluePillBehavior.validate_entry(entry, blue_pill).is_empty())
	_check("Refused on other boards", not BluePillBehavior.validate_entry(
		file["components"][0], b.root.call("get_component_registry").get_component(NANO)).is_empty())
	b.close()


# ---------------------------------------------------------------------------
# LEDs on the boards
# ---------------------------------------------------------------------------
func _get_led(part: ComponentInstance) -> StandardMaterial3D:
	return (part.get_behavior() as McuBoardBehavior).led_material


func _test_s3_rgb_led() -> void:
	var b: Bench = _open_bench()
	var part: ComponentInstance = b.add(S3, 0.0, 0.0, (
		"void setup() { pinMode(48, OUTPUT); }\nvoid loop() { digitalWrite(48, HIGH); delay(100); analogWrite(48, 64); "
		+ "delay(100); digitalWrite(48, LOW); delay(100); }"
	))
	var led: StandardMaterial3D = _get_led(part)
	_check("The RGB LED is a node", _get_mesh(part, "RgbLED").material_override == led)
	_check("Dark while stopped", not led.emission_enabled)
	b.run()
	b.step(0.05)
	var full: float = led.emission_energy_multiplier
	_check("Lit while GPIO48 is HIGH", led.emission_enabled and full > 1.0)
	b.step(0.1)
	_check("Dimmed by PWM", led.emission_enabled and led.emission_energy_multiplier < full * 0.4)
	b.step(0.1)
	_check("Dark while LOW", not led.emission_enabled)
	b.step(0.1)
	b.run(false)
	_check("Dark after Stop", not led.emission_enabled)
	b.close()


## The LED hangs between 3.3 V and PC13, so it is lit while the pin is LOW.
func _test_pc13_led() -> void:
	var b: Bench = _open_bench()
	var part: ComponentInstance = b.add(BLUE_PILL, 0.0, 0.0, FirmwarePresets.get_code("blink", _registry().get_component(BLUE_PILL)))
	var led: StandardMaterial3D = _get_led(part)
	_check("The PC13 LED is a node", _get_mesh(part, "UserLED").get_active_material(0) == led)
	_check("Dark while stopped", not led.emission_enabled)
	b.run()
	var seen: Dictionary = {}
	for i: int in 50:
		b.step(0.1)
		var is_low: bool = b.volts(part, "PC13") < 0.1
		seen[is_low] = true
		_check("PC13 LED follows the pin", led.emission_enabled == is_low)
	_check_eq("The Blink preset blinks it", seen.size(), 2)
	b.run(false)
	_check("Dark after Stop", not led.emission_enabled)
	part.set_firmware_code(IDLE)
	b.run()
	b.step(0.01)
	_check("Dark while nothing drives PC13", not led.emission_enabled)
	b.close()


func _test_supply_led() -> void:
	var b: Bench = _open_bench()
	var supply: ComponentInstance = b.add(SUPPLY, 0.0)
	var led: StandardMaterial3D = supply.get_behavior().indicator_material
	_check("Supply LED: dark while stopped", not led.emission_enabled)
	b.run()
	_check("Supply LED: green while simulating", led.emission_enabled and led.emission.g > led.emission.r and led.emission.g > led.emission.b)
	b.run(false)
	_check("Supply LED: dark after Stop", not led.emission_enabled)
	b.close()


func _test_examples() -> void:
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_check_eq("20 built-in examples", examples.size(), 20)
	for example: Dictionary in examples:
		var tag: String = example["file_name"]
		var b: Bench = _open_bench()
		_check(tag + ": loads", b.root.call("load_project", example["path"])["ok"])
		var boards: Array = b.inter.get_placed_components().filter(
			func(part: ComponentInstance) -> bool: return part.is_mcu_board())
		b.run()
		b.step(0.5)
		_check(tag + ": no short, no errors", not b.has_short() and not b.serial().contains("ERROR"))
		for part: ComponentInstance in boards:
			_check(tag + ": the sketch runs", b.mcu.is_board_running(part.instance_id))
			_check(tag + ": RESET works", b.mcu.reset_board(part.instance_id) and b.mcu.is_board_running(part.instance_id))
		for wire: WireInstance in b.wm.get_wires():
			for part: ComponentInstance in [wire.component_a, wire.component_b]:
				if part.get_behavior() is LightBehavior:
					_check("%s: %s stays out of the lens" % [tag, wire.wire_data.wire_id], _get_lens_gap_mm(wire.get_path_mm(), part) > 0.1)
		b.close()
