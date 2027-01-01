extends SceneTree
## MCU runtime & code editor, end to end: code editor, sketches running in the circuit
## on ESP32 and STM32, 4-line OLED, serial monitor, shorts, error safety, the multimeter on live
## pins, and the save / load round trip through load_project() and the Main Menu.
## Keys, typing and clicks are pushed through the viewport, so the HUD, camera, interaction and
## workshop handle them as they would from a real keyboard and mouse.
## Run: godot --headless --path . --script res://tests/test_mcu_runtime_and_ide.gd
## Exit code 0 = all passed, 1 = failure.

const TEST_DIR: String = "user://test_mcu_runtime_and_ide"
const PROJECT_NAME: String = "firmware_demo"
const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const MENU_SCENE: String = "res://scenes/main/main_menu.tscn"
const TOP_BAR_LIMIT_PX: float = 1600.0
const WROOM: String = "esp32_wroom_32"
const S3: String = "esp32_s3_devkitc"
const STM32: String = "stm32_bluepill"
const C3: String = "esp32_c3_supermini"
const MCU_IDS: PackedStringArray = [WROOM, S3, C3, STM32]
const LOGIC_V: float = 3.3
## Red LED (2.0 V) behind 220 ohm at 3.3 V, with the solver's 0.1 ohm LED resistance.
const LED_PEAK_A: float = (3.3 - 2.0) / 220.1
## Two spare output pins per board, by component pin ID.
const SPARE_PINS: Dictionary = {
	WROOM: ["GPIO25", "GPIO26"],
	S3: ["GPIO4", "GPIO5"],
	C3: ["GPIO1_ADC", "GPIO2_ADC"],
	STM32: ["PB12", "PB9"],
}
## Uses every sketch output and input at once.
const DEMO_CODE: String = """// Demo "Привіт"
const int BUTTON_PIN = {button};
const int POT_PIN = {pot};
const int PWM_PIN = {pwm};
int count = 0;

void setup() {
  Serial.begin(115200);
  pinMode(LED_BUILTIN, OUTPUT);
  pinMode(BUTTON_PIN, INPUT_PULLUP);
  pinMode(PWM_PIN, OUTPUT);
  oled.clear();
}

void loop() {
  if (count % 2 == 0) {
    digitalWrite(LED_BUILTIN, HIGH);
  } else {
    digitalWrite(LED_BUILTIN, LOW);
  }
  int raw = analogRead(POT_PIN);
  analogWrite(PWM_PIN, map(raw, 0, 4095, 0, 255));
  oled.print(0, "MicroLab 3D");
  oled.print(1, "Count: " + String(count));
  oled.print(2, "ADC: " + String(raw));
  if (digitalRead(BUTTON_PIN) == LOW) {
    oled.print(3, "Button: down");
  } else {
    oled.print(3, "Button: up");
  }
  Serial.println(String(millis()) + " ms, count " + String(count));
  count++;
  delay(250);
}
"""

var _failures: int = 0
var _checks: int = 0
var _started: bool = false


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run()
	return false


func _run() -> void:
	# Editor
	await _test_open_and_close()
	await _test_focus_guards()
	await _test_presets()
	await _test_typed_sketch_runs()
	for size: Vector2i in [Vector2i(1600, 900), Vector2i(1920, 1080)]:
		await _test_layout(size)
	# Firmware
	for board_id: String in MCU_IDS:
		await _test_blink(board_id)
		await _test_button(board_id)
		await _test_dimmer_and_multimeter(board_id)
		_test_digital_levels_on_multimeter(board_id)
		_test_oled(board_id)
		await _test_output_shorts(board_id)
		await _test_error_safety(board_id)
	_test_short_between_boards()
	await _test_live_serial()
	# Projects
	for board_id: String in MCU_IDS:
		await _test_round_trip(board_id)

	await _frames()
	_check_eq("No orphan nodes remain", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	if _failures == 0:
		print("=== MCU Runtime & Code Editor Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== MCU Runtime & Code Editor Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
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
	var meter: Multimeter
	var panel: CodeEditorPanel
	var edit: CodeEdit

	func _init(workshop: Node3D) -> void:
		root = workshop
		inter = root.call("get_interaction")
		wm = root.call("get_wire_manager")
		hud = root.call("get_hud")
		cam = root.call("get_camera_rig")
		sim = root.call("get_simulator")
		mcu = root.call("get_mcu_simulation")
		meter = root.call("get_multimeter")
		panel = hud.get_code_editor_panel()
		edit = panel.get_code_edit()

	func add(component_id: String, x_mm: float, z_mm: float = 0.0) -> ComponentInstance:
		return inter.place_component_at_mm(component_id, x_mm, z_mm)

	func find(component_id: String) -> ComponentInstance:
		for comp: ComponentInstance in inter.get_placed_components():
			if comp.component_data.id == component_id:
				return comp
		return null

	## The ground pin of a board: small boards have one "GND", others "GND_1" and "GND_2".
	func gnd(board: ComponentInstance, preferred: String = "GND_1") -> String:
		return "GND" if board.component_data.get_pin(preferred).is_empty() else preferred

	func wire(a: ComponentInstance, pin_a: String, b: ComponentInstance, pin_b: String) -> void:
		wm.add_wire(a, pin_a, b, pin_b)

	## `from` -> 220 ohm -> red LED -> `to` on one board, placed behind it. Returns the LED.
	func led(board: ComponentInstance, from_pin: String, to_pin: String, x_mm: float) -> ComponentInstance:
		var resistor: ComponentInstance = add("resistor_220", x_mm, -90.0)
		var red: ComponentInstance = add("led_5mm_red", x_mm, -115.0)
		wire(board, from_pin, resistor, resistor.component_data.pins[0]["id"])
		wire(resistor, resistor.component_data.pins[1]["id"], red, "A")
		wire(red, "K", board, to_pin)
		return red

	func key(code: Key, ctrl: bool = false, unicode: int = 0) -> void:
		for pressed: bool in [true, false]:
			var ev := InputEventKey.new()
			ev.keycode = code
			ev.physical_keycode = code
			ev.pressed = pressed
			ev.ctrl_pressed = ctrl
			ev.unicode = unicode if pressed else 0
			root.get_viewport().push_input(ev, true)

	func type(text: String) -> void:
		for i: int in text.length():
			var letter: bool = text[i].to_upper() != text[i].to_lower()
			key(OS.find_keycode_from_string(text[i].to_upper()) if letter else KEY_NONE, false, text.unicode_at(i))

	func click_at(pos: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT, shift: bool = false) -> void:
		ViewportInput.click(root.get_viewport(), pos, button, shift)

	func click(control: Control) -> void:
		click_at(control.get_global_rect().get_center())

	func click_part(
		comp: ComponentInstance, button: MouseButton = MOUSE_BUTTON_LEFT, shift: bool = false
	) -> void:
		var top_mm: Vector3 = comp.get_position_mm() + Vector3(0.0, comp.component_data.dimensions_mm.y, 0.0)
		click_at(cam.get_camera().unproject_position(Units.mm_vec(top_mm)), button, shift)

	func click_pin(comp: ComponentInstance, pin_id: String) -> void:
		click_at(cam.get_camera().unproject_position(
			Units.mm_vec(comp.get_pin_collider_world_position_mm(pin_id))))

	func simulating() -> bool:
		return root.call("is_simulating")

	func step(sec: float) -> void:
		root.call("step_mcu_simulation", sec)

	func runtime(comp: ComponentInstance) -> McuRuntime:
		return mcu.get_runtime(comp.instance_id)

	func current(comp: ComponentInstance) -> float:
		return sim.get_led_state(comp.instance_id).get("current_a", 0.0)

	func label(comp: ComponentInstance, pin_id: String) -> String:
		return sim.get_pin_state_label(comp.instance_id, pin_id)

	func serial() -> String:
		return panel.get_serial_text()

	func close() -> void:
		root.get_parent().remove_child(root)
		root.free()


class ViewportInput:
	static func click(
		viewport: Viewport, pos: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT, shift: bool = false
	) -> void:
		for pressed: bool in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = button
			ev.pressed = pressed
			ev.shift_pressed = shift
			ev.position = pos
			ev.global_position = pos
			viewport.push_input(ev, true)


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


func _pin(board_id: String, role: String) -> String:
	return FirmwarePresets.BOARD_PINS[board_id][role]


## Pin as a sketch writes it: "GPIO25" -> "25", "PB12" -> "PB12".
func _name(pin_id: String) -> String:
	return FirmwarePresets.get_arduino_pin(pin_id)


func _setup_code(body: String) -> String:
	return "void setup() {\n%s\n}\nvoid loop() { delay(1); }\n" % body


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
# 1. Code editor
# ---------------------------------------------------------------------------
func _test_open_and_close() -> void:
	var b: Bench = _open_bench()
	var esp: ComponentInstance = b.add(WROOM, -60.0)
	var stm: ComponentInstance = b.add(STM32, 60.0)
	var tile: Button = b.hud.get_code_button()
	await _frames()
	_check("Closed at start with a visible tile", not b.panel.is_open() and tile.is_visible_in_tree())
	b.key(KEY_K)
	_check("K opens", b.panel.is_open() and b.panel.get_dock().is_visible_in_tree())
	b.key(KEY_K)
	_check("K closes", not b.panel.is_open())
	await _frames()
	b.click(tile)
	_check("The tile in the dock opens", b.panel.is_open())
	b.key(KEY_ESCAPE)
	_check("Esc closes without opening Pause", not b.panel.is_open() and not b.hud.is_pause_open())

	for board: ComponentInstance in [stm, esp]:
		b.inter.select_component(board)
		await _frames()
		var edit_code: Button = b.hud.get_inspector_panel().get_edit_code_button()
		_check_eq("Inspector button text", edit_code.text, "Edit Code [K]")
		b.click(edit_code)
		_check("Edit Code opens the selected board", b.panel.is_open() and b.panel.get_current_board() == board)
		_check("Edit Code is ready to type", b.edit.has_focus())
		# CodeEdit uses Esc itself while text is selected
		b.type("abc")
		b.edit.select_all()
		b.key(KEY_ESCAPE)
		_check("Esc closes while typing, even with text selected", not b.panel.is_open() and not b.edit.has_focus())
		_check("Esc while typing does not pause", not b.hud.is_pause_open())
	b.key(KEY_ESCAPE)
	_check("With the editor closed, Esc pauses", b.hud.is_pause_open())
	b.key(KEY_K)
	_check("K is blocked under Pause", not b.panel.is_open())
	b.key(KEY_ESCAPE)
	b.close()


func _bench_state(b: Bench) -> Array:
	var state: Array = [
		b.inter.get_tool(), b.inter.get_mode(), b.inter.is_grid_snap_enabled(),
		b.inter.get_history().get_undo_count(), b.simulating(), b.meter.is_active(), b.panel.is_open(),
		b.cam.get_mode(), b.cam.get_target_orbit_focus_mm(), b.cam.get_target_orbit_distance_mm(),
	]
	for comp: ComponentInstance in b.inter.get_placed_components():
		state.append([comp.instance_id, comp.get_position_mm(), comp.get_rotation_deg()])
	return state


func _test_focus_guards() -> void:
	var b: Bench = _open_bench()
	var esp: ComponentInstance = b.add(WROOM, 0.0)
	b.inter.select_component(esp)
	b.panel.set_open(true)
	b.edit.grab_focus()
	_check("Camera, bench and workshop see the focus", b.cam.is_text_input_focused()
		and b.inter.is_text_input_focused() and b.root.call("is_text_input_focused"))
	var before: Array = _bench_state(b)
	b.type("wasdqerfgpmkxc 123")
	await _frames()
	_check_eq("Hotkey letters land in the sketch", esp.get_firmware_code(), "wasdqerfgpmkxc 123")
	_check_eq("They do not reach the bench or camera", _bench_state(b), before)
	for shortcut: Key in [KEY_D, KEY_Z, KEY_Y]:
		b.key(shortcut, true)
	b.key(KEY_DELETE)
	b.key(KEY_TAB)
	await _frames()
	_check_eq("Ctrl+D / Z / Y, Delete and Tab stay in the editor", _bench_state(b), before)

	# Held movement keys are polled, not sent as events
	b.cam.set_mode(CameraRig.Mode.FIRST_PERSON)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	b.edit.grab_focus()
	var eye: Vector3 = b.cam.get_camera_position_mm()
	Input.action_press("move_forward")
	b.cam._process(0.1)
	_check_eq("Holding W does not walk while typing", b.cam.get_camera_position_mm(), eye)
	b.edit.release_focus()
	b.cam._process(0.1)
	_check("W walks again without focus", b.cam.get_camera_position_mm() != eye)
	Input.action_release("move_forward")
	b.cam.set_mode(CameraRig.Mode.ORBIT)

	b.inter.select_component(esp)
	b.key(KEY_R)
	_check("R rotates again without focus", esp.get_rotation_deg() != 0.0)
	b.close()


## Opens the preset list with a click and picks an entry with the arrow keys and Enter.
func _test_presets() -> void:
	var b: Bench = _open_bench()
	var x_mm: float = -90.0
	for board_id: String in MCU_IDS:
		b.add(board_id, x_mm)
		x_mm += 90.0
	b.panel.set_open(true)
	await _frames()
	var selector: OptionButton = b.panel.get_preset_selector()
	for board: ComponentInstance in b.inter.get_placed_components():
		var board_id: String = board.component_data.id
		b.inter.select_component(board)
		_check_eq(board_id + " is shown", b.panel.get_current_board(), board)
		for i: int in FirmwarePresets.PRESET_IDS.size():
			var preset_id: String = FirmwarePresets.PRESET_IDS[i]
			b.click(selector)
			await _frames(2)
			var popup: PopupMenu = selector.get_popup()
			_check("%s: a click opens the preset list" % board_id, popup.visible)
			popup.set_focused_item(i + 1)
			b.key(KEY_ENTER)
			await _frames(2)
			var code: String = board.get_firmware_code()
			_check_eq("%s / %s is loaded" % [board_id, preset_id], code,
				FirmwarePresets.get_code(preset_id, board.component_data))
			_check_eq("%s / %s is shown" % [board_id, preset_id], b.edit.text, code)
			var roles: Array = {
				"blink": [], "button_led": ["button", "led"], "pot_dimmer": ["pot", "dimmer_led"],
				"oled_hello": ["sda", "scl"], "temp_monitor": ["temp", "sda", "scl"],
				"servo_sweep": ["servo"],
				"ultrasonic_alert": ["trig", "echo", "dimmer_led", "sda", "scl"],
				"joystick_game": ["joy_x", "joy_y", "joy_sw", "sda", "scl"], "strip_rainbow": ["strip"],
				"night_alarm": ["light", "motion", "alarm"],
				"digit_counter": ["seg_a", "seg_b", "seg_c", "seg_d", "seg_e", "seg_f", "seg_g"],
				"matrix_icon": ["matrix_din", "matrix_clk", "matrix_cs"],
				"tm1637_clock": ["tm_clk", "tm_dio"],
				"ring_spinner": ["ring"],
				"lcd_status": ["sda", "scl"],
				"tft_dashboard": ["tft_cs", "tft_dc", "tft_rst"],
				"rotary_encoder": ["enc_clk", "enc_dt", "enc_sw"],
				"keypad_pin": ["kp_r1", "kp_r2", "kp_r3", "kp_r4", "kp_c1", "kp_c2", "kp_c3", "kp_c4"],
				"dht22_climate": ["dht_data"],
				"mpu6050_tilt": ["sda", "scl"],
				"l298n_motor_control": ["mot_ena", "mot_in1", "mot_in2"],
				"stepper_sweep": ["stp_in1", "stp_in2", "stp_in3", "stp_in4"],
			}[preset_id]
			_check("%s / %s names the board" % [board_id, preset_id], code.contains(board.component_data.name))
			for role: String in roles:
				var pin_id: String = _pin(board_id, role)
				_check("%s / %s uses its own pin %s" % [board_id, preset_id, pin_id],
					code.contains(pin_id) and not board.component_data.get_pin(pin_id).is_empty())
	_check("ESP32 and STM32 get different sketches",
		b.find(WROOM).get_firmware_code() != b.find(STM32).get_firmware_code())
	b.close()


## A sketch typed key by key, then started with P.
func _test_typed_sketch_runs() -> void:
	var b: Bench = _open_bench()
	var esp: ComponentInstance = b.add(WROOM, 0.0)
	var led: ComponentInstance = b.led(esp, "GPIO2", "GND_1", 60.0)
	b.inter.select_component(esp)
	b.key(KEY_K)
	b.edit.grab_focus()
	var code: String = "void setup() { pinMode(2, OUTPUT); digitalWrite(2, HIGH); Serial.println(\"typed\"); } void loop() { delay(10); }"
	b.type(code)
	await _frames()
	_check_eq("The typed sketch is stored", esp.get_firmware_code(), code)
	b.key(KEY_ESCAPE)
	b.key(KEY_P)
	_check("P runs it", b.simulating() and led.is_led_lit())
	_check_eq("Its output is in the serial monitor", b.serial(), "typed")
	b.key(KEY_K)
	b.edit.grab_focus()
	b.type("x")
	await _frames()
	_check_eq("The sketch is read-only while it runs", esp.get_firmware_code(), code)
	b.key(KEY_P)
	_check("P stops it, also from the read-only editor", not b.simulating() and not led.is_led_lit())
	b.close()


func _test_layout(size: Vector2i) -> void:
	var viewport := SubViewport.new()
	viewport.size = size
	get_root().add_child(viewport)
	var b: Bench = _open_bench(viewport)
	var tag: String = "%d x %d: " % [size.x, size.y]
	var screen := Rect2(Vector2.ZERO, size)
	var meter_panel: MultimeterPanel = b.hud.get_multimeter_panel()
	b.add(WROOM, 0.0)
	b.key(KEY_M)
	await _frames()
	var rest: Rect2 = meter_panel.get_global_rect()
	b.key(KEY_K)
	b.key(KEY_P)
	# Widest top bar: long project name, First-Person labels, simulation running
	b.hud.set_current_project_name("a_very_long_project_name_that_uses_the_whole_sixty_four_letters_")
	b.hud.set_camera_mode("First-Person")
	await _frames()
	var dock: Rect2 = b.panel.get_dock().get_global_rect()
	var lifted: Rect2 = meter_panel.get_global_rect()
	_check(tag + "Sim, Meter and Code are on together",
		b.simulating() and meter_panel.is_visible_in_tree() and b.panel.get_dock().is_visible_in_tree())
	_check(tag + "the multimeter does not overlap the editor", not lifted.intersects(dock))
	_check(tag + "both are on screen", screen.encloses(lifted) and screen.encloses(dock))
	for side: Control in [b.hud.get_dock(), b.hud.get_inspector_panel()]:
		_check(tag + "the editor is clear of " + side.name, not dock.intersects(side.get_global_rect()))

	var margin: Control = b.hud.find_child("TopBarMargin", true, false)
	var needed: float = margin.get_combined_minimum_size().x
	_check(tag + "top bar needs at most 1600 px (%.0f)" % needed, needed <= TOP_BAR_LIMIT_PX)
	for child: Control in b.hud.find_child("TopBar", true, false).get_children():
		_check(tag + "%s is inside the window" % child.name,
			child.get_global_rect().position.x >= 0.0 and child.get_global_rect().end.x <= size.x)
	b.key(KEY_K)
	await _frames()
	_check_eq(tag + "the multimeter returns to its place", meter_panel.get_global_rect(), rest)
	b.close()
	viewport.free()


# ---------------------------------------------------------------------------
# 2. Firmware in the circuit
# ---------------------------------------------------------------------------
## Adds an LED on LED_BUILTIN. The Blue Pill's is wired from 3V3 into the pin, so LOW lights it.
func _builtin_led(b: Bench, board: ComponentInstance, x_mm: float = 60.0) -> ComponentInstance:
	var pin_id: String = _pin(board.component_data.id, "builtin_led")
	if FirmwarePresets.ACTIVE_LOW_LED_BOARDS.has(board.component_data.id):
		return b.led(board, "3V3", pin_id, x_mm)
	return b.led(board, pin_id, b.gnd(board), x_mm)


func _test_blink(board_id: String) -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(board_id, -40.0)
	var led: ComponentInstance = _builtin_led(b, board)
	var lit_when_high: bool = not FirmwarePresets.ACTIVE_LOW_LED_BOARDS.has(board_id)
	board.set_firmware_code("""
void setup() { pinMode(LED_BUILTIN, OUTPUT); }
void loop() {
  digitalWrite(LED_BUILTIN, HIGH);
  Serial.println("HIGH " + String(millis()));
  delay(500);
  digitalWrite(LED_BUILTIN, LOW);
  Serial.println("LOW " + String(millis()));
  delay(500);
}
""")
	await _frames()
	b.click(b.hud.get_simulate_button())
	_check(board_id + " Sim [P] button starts the sketch", b.simulating() and b.runtime(board) != null)
	var pin_id: String = _pin(board_id, "builtin_led")
	for i: int in 4:
		var high: bool = i % 2 == 0
		var tag: String = "%s Blink phase %d: " % [board_id, i]
		_check_eq(tag + "pin", b.label(board, pin_id), "3.3V" if high else "GND (0V)")
		_check_eq(tag + "LED", led.is_led_lit(), high == lit_when_high)
		if led.is_led_lit():
			_check_f(tag + "LED current", b.current(led), LED_PEAK_A, 0.00001)
		b.step(0.499)
		_check_eq(tag + "still the same after 499 ms", led.is_led_lit(), high == lit_when_high)
		b.step(0.001)
	_check_eq(board_id + " millis() follows delay()", b.serial(),
		"HIGH 0\nLOW 500\nHIGH 1000\nLOW 1500\nHIGH 2000")
	b.key(KEY_P)
	_check(board_id + " P stops it", not b.simulating() and not led.is_led_lit() and b.mcu.get_board_count() == 0)
	b.close()


## The button only connects the pin to GND. No wire goes to 3V3.
func _test_button(board_id: String) -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(board_id, -50.0)
	var button: ComponentInstance = b.add("button_tactile_6mm", 40.0, 20.0)
	var input: String = _pin(board_id, "button")
	b.wire(board, input, button, "1A")
	b.wire(button, "2A", board, b.gnd(board))
	var led: ComponentInstance = (
		b.led(board, "3V3", _pin(board_id, "led"), 60.0) if board_id == STM32
		else b.led(board, _pin(board_id, "led"), b.gnd(board), 60.0)
	)
	b.panel.load_preset("button_led")
	await _settle()
	b.key(KEY_P)
	b.step(0.05)
	_check_eq(board_id + " INPUT_PULLUP holds the pin HIGH", b.label(board, input), "3.3V")
	_check(board_id + " LED is off", not led.is_led_lit())
	for i: int in 2:
		b.click_part(button)
		_check(board_id + " a click presses the button", b.sim.is_button_pressed(button.instance_id))
		_check_eq(board_id + " pressed pin", b.label(board, input), "GND (0V)")
		b.step(0.02)
		_check(board_id + " LED is on while pressed", led.is_led_lit() and not b.sim.has_short_circuit())
		b.click_part(button)
		b.step(0.02)
		_check(board_id + " LED is off after release", not led.is_led_lit())
	b.close()


## Potentiometer -> analogRead -> analogWrite -> LED, with the multimeter on the PWM pin.
func _test_dimmer_and_multimeter(board_id: String) -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(board_id, -50.0)
	var pot: ComponentInstance = b.add("potentiometer_10k", 45.0, 20.0)
	var out_pin: String = _pin(board_id, "dimmer_led")
	b.wire(board, "3V3", pot, "PIN_1")
	b.wire(pot, "PIN_3", board, b.gnd(board))
	b.wire(pot, "WIPER", board, _pin(board_id, "pot"))
	var led: ComponentInstance = b.led(board, out_pin, b.gnd(board), 60.0)
	b.panel.load_preset("pot_dimmer")
	await _settle()
	b.key(KEY_P)
	b.key(KEY_M)
	b.click_pin(board, out_pin)
	b.click_pin(board, b.gnd(board))
	_check(board_id + " probes are placed by clicking the pins",
		b.meter.get_red_label().contains(out_pin) and b.meter.get_black_label().contains(b.gnd(board)))

	# The potentiometer starts at 50%
	b.step(0.06)
	_check_eq(board_id + " 50%: pwm", b.runtime(board).get_pin_state(out_pin)["pwm"], 127)
	_check_eq(board_id + " 50%: serial", b.serial().get_slice("\n", 0), "127")
	_check(board_id + " 50%: the LED is lit although 1.65 V is below its 2 V", led.is_led_lit())
	_check_f(board_id + " 50%: LED current is half", b.current(led), LED_PEAK_A * 127.0 / 255.0, 0.00001)
	_check_eq(board_id + " 50%: the multimeter shows the average", b.meter.get_reading_text(), "1.64 V")

	# Each Shift+Scroll step lowers the wiper position by 5%, which raises this divider's voltage.
	# (Right-clicks belong to the multimeter while it is on: they clear its probes.)
	var last_brightness: float = b.sim.get_led_state(led.instance_id)["brightness"]
	for percent: int in [60, 70, 80, 90, 100]:
		var tag: String = "%s %d%%: " % [board_id, percent]
		for i: int in 2:
			b.click_part(pot, MOUSE_BUTTON_WHEEL_DOWN, true)
		_check_f(tag + "Shift+Scroll turns the wiper", pot.get_wiper_position(), 1.0 - percent / 100.0)
		b.step(0.06)
		var duty: float = b.runtime(board).get_pin_state(out_pin)["pwm"] / 255.0
		_check_f(tag + "duty", duty, percent / 100.0, 0.005)
		_check_f(tag + "LED current", b.current(led), LED_PEAK_A * duty, 0.00001)
		_check_f(tag + "multimeter", b.meter.get_value(), LOGIC_V * duty, 0.0001)
		var brightness: float = b.sim.get_led_state(led.instance_id)["brightness"]
		_check(tag + "the LED gets brighter", brightness > last_brightness)
		last_brightness = brightness
	_check_eq(board_id + " 100%: multimeter text", b.meter.get_reading_text(), "3.30 V")
	for i: int in 20:
		b.click_part(pot, MOUSE_BUTTON_WHEEL_UP, true)
	b.step(0.06)
	_check(board_id + " 0%: the LED is off", not led.is_led_lit())
	_check_f(board_id + " 0%: multimeter", b.meter.get_value(), 0.0)
	b.key(KEY_P)
	_check_eq(board_id + " the multimeter is blank after stopping", b.meter.get_reading_text(), "---")
	b.close()


func _test_digital_levels_on_multimeter(board_id: String) -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(board_id, 0.0)
	var pin_id: String = SPARE_PINS[board_id][0]
	board.set_firmware_code(
		"void setup() { pinMode({p}, OUTPUT); }\nvoid loop() { digitalWrite({p}, HIGH); delay(100); digitalWrite({p}, LOW); delay(100); analogWrite({p}, 64); delay(100); }"
		.replace("{p}", _name(pin_id)))
	b.key(KEY_M)
	b.meter.place_probe(board, pin_id)
	b.meter.place_probe(board, b.gnd(board))
	b.key(KEY_P)
	for expected: String in ["3.30 V", "0.00 V", "0.83 V", "3.30 V"]:
		_check_eq(board_id + " the multimeter follows the pin", b.meter.get_reading_text(), expected)
		b.step(0.1)
	b.close()


func _test_oled(board_id: String) -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(board_id, -50.0)
	var oled: ComponentInstance = _wire_oled(b, board)
	board.set_firmware_code("""
int n = 0;
void loop() {
  oled.print(0, "Line zero");
  oled.print(1, "n = " + String(n));
  oled.print(2, "Third");
  oled.print(3, "t = " + String(millis()));
  n++;
  delay(100);
}
void setup() { oled.clear(); }
""")
	b.key(KEY_P)
	_check(board_id + " OLED is on", oled.is_oled_powered())
	for i: int in 3:
		var expected := PackedStringArray(["Line zero", "n = %d" % i, "Third", "t = %d" % (i * 100)])
		_check_eq(board_id + " OLED lines", oled.get_oled_display_lines(), expected)
		var labels: Array = oled.get_oled_screen().get_viewport_node().find_children("Line*", "Label", true, false)
		_check_eq(board_id + " the 3D screen draws them",
			PackedStringArray(labels.map(func(line: Label) -> String: return line.text)), expected)
		b.step(0.1)
	b.key(KEY_P)
	_check(board_id + " OLED is off after stopping", not oled.is_oled_powered())
	b.close()


func _wire_oled(b: Bench, board: ComponentInstance,
	sda: String = _pin(board.component_data.id, "sda"), scl: String = _pin(board.component_data.id, "scl")
) -> ComponentInstance:
	var oled: ComponentInstance = b.add("oled_ssd1306_096", 0.0, 50.0)
	b.wire(board, "3V3", oled, "VCC")
	b.wire(board, b.gnd(board), oled, "GND")
	b.wire(board, sda, oled, "SDA")
	b.wire(board, scl, oled, "SCL")
	return oled


## Two outputs joined by a wire: harmless at the same level, a short once they differ.
func _test_output_shorts(board_id: String) -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(board_id, 0.0)
	var pins: Array = SPARE_PINS[board_id]
	var led: ComponentInstance = b.led(board, "3V3", b.gnd(board), 60.0)
	b.wire(board, pins[0], board, pins[1])
	board.set_firmware_code(_setup_code(
		"pinMode({a}, OUTPUT); pinMode({b}, OUTPUT); digitalWrite({a}, HIGH); digitalWrite({b}, HIGH); delay(100); digitalWrite({b}, LOW);"
		.format({ "a": _name(pins[0]), "b": _name(pins[1]) })))
	b.key(KEY_P)
	b.step(0.099)
	_check(board_id + " HIGH to HIGH is no short", not b.sim.has_short_circuit() and led.is_led_lit())
	b.step(0.001)
	_check(board_id + " HIGH to LOW is a short", b.sim.has_short_circuit() and not led.is_led_lit())
	_check(board_id + " the banner is shown", b.hud.is_short_circuit_banner_visible())
	_check_eq(board_id + " the pin says so", b.label(board, pins[0]), "SHORT CIRCUIT")
	_check(board_id + " the wire is marked", b.wm.get_wires().back().is_short_circuit)
	b.key(KEY_P)
	_check(board_id + " stopping clears it",
		not b.sim.has_short_circuit() and not b.hud.is_short_circuit_banner_visible())

	# Two PWM outputs: only different duties fight each other
	for duty: int in [128, 64]:
		board.set_firmware_code(_setup_code("analogWrite(%s, 128); analogWrite(%s, %d);" % [
			_name(pins[0]), _name(pins[1]), duty,
		]))
		b.key(KEY_P)
		_check_eq("%s PWM 128 to PWM %d is a short" % [board_id, duty], b.sim.has_short_circuit(), duty != 128)
		b.key(KEY_P)
	await _frames()
	b.close()


func _test_short_between_boards() -> void:
	for level: String in ["HIGH", "LOW"]:
		var b: Bench = _open_bench()
		var esp: ComponentInstance = b.add(WROOM, -50.0)
		var stm: ComponentInstance = b.add(STM32, 50.0)
		esp.set_firmware_code(_setup_code("pinMode(25, OUTPUT); digitalWrite(25, HIGH);"))
		stm.set_firmware_code(_setup_code("pinMode(PB12, OUTPUT); digitalWrite(PB12, %s);" % level))
		b.wire(esp, "GND_1", stm, "GND_1")
		b.wire(esp, "GPIO25", stm, "PB12")
		b.key(KEY_P)
		b.step(0.01)
		_check_eq("ESP32 HIGH to STM32 %s is a short" % level, b.sim.has_short_circuit(), level == "LOW")
		b.close()


## Runs in real frames: a broken sketch must neither freeze the app nor block a corrected one.
func _test_error_safety(board_id: String) -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(board_id, 0.0)
	b.root.set_process(true)
	for entry: Array in [
		["while (true)", "void setup() {}\nvoid loop() {\n  while (true) {}\n}", 3, true],
		["for (;;) in setup()", "void setup() {\n  for (;;) { int x = 1; }\n}\nvoid loop() {}", 2, true],
		["endless recursion", "void f() {\n  f();\n}\nvoid setup() { f(); }\nvoid loop() {}", 2, true],
		["a missing semicolon", "void setup() {\n  int x = 1\n}\nvoid loop() {}", 0, false],
		["an unknown function", "void setup() {\n  nope();\n}\nvoid loop() {}", 2, false],
		["a missing brace", "void setup() {\nvoid loop() {", 0, false],
	]:
		var tag: String = "%s, %s: " % [board_id, entry[0]]
		board.set_firmware_code(entry[1])
		var started: int = Time.get_ticks_msec()
		b.key(KEY_P)
		await _frames()
		_check(tag + "the app stays responsive", Time.get_ticks_msec() - started < 1000 and b.simulating())
		var line: String = "" if entry[2] == 0 else "%d: " % entry[2]
		_check(tag + "the error names its line (%s)" % b.serial(), b.serial().begins_with("[ERROR] Line " + line))
		_check_eq(tag + "it is reported once", b.serial().count("[ERROR]"), 1)
		_check_eq(tag + "only a sketch that compiles is loaded", b.runtime(board) != null, entry[3])
		b.key(KEY_P)
		_check(tag + "the simulation can be stopped", not b.simulating())
	b.root.set_process(false)
	board.set_firmware_code(_setup_code("Serial.println(\"fixed\");"))
	b.key(KEY_P)
	_check_eq(board_id + " a corrected sketch runs", b.serial(), "fixed")
	b.close()


## Real frames, without step().
func _test_live_serial() -> void:
	var b: Bench = _open_bench()
	var esp: ComponentInstance = b.add(WROOM, 0.0)
	esp.set_firmware_code("int n = 0;\nvoid setup() { Serial.begin(115200); }\nvoid loop() { Serial.println(n); n++; delay(5); }")
	b.key(KEY_K)
	b.key(KEY_P)
	b.root.set_process(true)
	var first: int = b.serial().split("\n").size()
	var started: int = Time.get_ticks_msec()
	while b.serial().split("\n").size() < first + 10 and Time.get_ticks_msec() - started < 5000:
		await process_frame
	b.root.set_process(false)
	var lines: PackedStringArray = b.serial().split("\n")
	_check("Serial output streams in while frames run (%d lines)" % lines.size(), lines.size() >= first + 10)
	var in_order: bool = true
	for i: int in lines.size():
		in_order = in_order and lines[i] == str(i)
	_check("No line is lost or repeated", in_order)
	_check_eq("The visible log shows the same", b.panel.get_serial_log().get_parsed_text(), b.serial())
	await _frames()
	b.click(b.panel.get_clear_button())
	_check_eq("Clear empties it", b.serial(), "")
	b.close()


# ---------------------------------------------------------------------------
# 3. Save / load
# ---------------------------------------------------------------------------
func _build_demo(b: Bench, board_id: String) -> void:
	var board: ComponentInstance = b.add(board_id, -50.0)
	var pwm_pin: String = _pin(board_id, "dimmer_led")
	var button_pin: String = _pin(board_id, "button")
	if board_id == WROOM:
		pwm_pin = "GPIO25"  # GPIO2 is LED_BUILTIN
	elif board_id == STM32:
		button_pin = "PB12"  # PA0 reads the potentiometer
	_builtin_led(b, board, 30.0)
	b.led(board, pwm_pin, b.gnd(board), 60.0)
	var button: ComponentInstance = b.add("button_tactile_6mm", 30.0, 20.0)
	b.wire(board, button_pin, button, "1A")
	b.wire(button, "2A", board, b.gnd(board))
	var pot: ComponentInstance = b.add("potentiometer_10k", 60.0, 20.0)
	b.inter.set_wiper_position(pot, 0.25)
	b.wire(board, "3V3", pot, "PIN_1")
	b.wire(pot, "PIN_3", board, b.gnd(board))
	b.wire(pot, "WIPER", board, _pin(board_id, "pot"))
	if board_id == C3:
		_wire_oled(b, board, "GPIO6_MOSI", "GPIO7_CS")  # GPIO8 is both SDA and LED_BUILTIN
	else:
		_wire_oled(b, board)
	board.set_firmware_code(DEMO_CODE.format({
		"button": _name(button_pin), "pot": _name(_pin(board_id, "pot")), "pwm": _name(pwm_pin),
	}))


## Starts with P and checks every output at once.
func _check_demo_runs(b: Bench, board_id: String, tag: String) -> void:
	var board: ComponentInstance = b.find(board_id)
	var oled: ComponentInstance = b.find("oled_ssd1306_096")
	var leds: Array = b.inter.get_placed_components().filter(
		func(comp: ComponentInstance) -> bool: return comp.component_data.id == "led_5mm_red")
	b.key(KEY_P)
	_check(tag + "P runs the sketch at once", b.simulating() and b.runtime(board) != null
		and b.runtime(board).is_running() and not b.sim.has_short_circuit())
	_check_eq(tag + "first OLED page", oled.get_oled_display_lines(),
		PackedStringArray(["MicroLab 3D", "Count: 0", "ADC: 3071", "Button: up"]))
	_check_eq(tag + "first serial line", b.serial(), "0 ms, count 0")
	_check_eq(tag + "LED_BUILTIN is HIGH", leds[0].is_led_lit(), not FirmwarePresets.ACTIVE_LOW_LED_BOARDS.has(board_id))
	_check_f(tag + "PWM LED follows the potentiometer", b.current(leds[1]), LED_PEAK_A * 191.0 / 255.0, 0.00001)
	b.click_part(b.find("button_tactile_6mm"))
	b.step(0.25)
	_check_eq(tag + "second OLED page", oled.get_oled_display_lines(),
		PackedStringArray(["MicroLab 3D", "Count: 1", "ADC: 3071", "Button: down"]))
	_check_eq(tag + "second serial line", b.serial(), "0 ms, count 0\n250 ms, count 1")
	_check_eq(tag + "LED_BUILTIN is LOW", leds[0].is_led_lit(), FirmwarePresets.ACTIVE_LOW_LED_BOARDS.has(board_id))
	b.key(KEY_P)


func _snapshot(b: Bench) -> Dictionary:
	var data: Dictionary = ProjectSerializer.serialize_state(
		"snapshot", b.inter.get_placed_components(), b.wm.get_wires())
	data.erase("saved_at")
	return data


func _test_round_trip(board_id: String) -> void:
	# Saved through the Save window
	var b: Bench = _open_bench()
	b.root.call("set_projects_dir", TEST_DIR)
	_build_demo(b, board_id)
	var code: String = b.find(board_id).get_firmware_code()
	await _settle()
	_check_demo_runs(b, board_id, board_id + " before saving: ")
	var before: Dictionary = _snapshot(b)
	b.click(b.hud.find_child("SaveProjectButton", true, false))
	_check(board_id + " the Save window opens", b.hud.is_save_modal_open())
	b.type(PROJECT_NAME)
	b.key(KEY_ENTER)
	var path: String = "%s/%s.microlab.json" % [TEST_DIR, PROJECT_NAME]
	_check(board_id + " Enter saves the project", FileAccess.file_exists(path) and not b.hud.is_save_modal_open())
	b.close()

	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check_eq(board_id + " schema version stays 1", int(saved["schema_version"]), 1)
	for entry: Dictionary in saved["components"]:
		_check_eq("%s firmware_code of %s" % [board_id, entry["component_id"]],
			entry.get("firmware_code", ""), code if entry["component_id"] == board_id else "")

	# load_project() on a bench that is running something else
	b = _open_bench()
	b.add(S3, 0.0).set_firmware_code(_setup_code("Serial.println(\"old\");"))
	b.key(KEY_P)
	var loaded: Dictionary = b.root.call("load_project", path)
	_check(board_id + " loading works: %s" % loaded.get("error", ""), loaded["ok"])
	_check(board_id + " loading stops the old sketch", not b.simulating() and b.mcu.get_board_count() == 0)
	await _settle()
	_check_loaded(b, board_id, code, before, board_id + " loaded: ")
	b.close()

	await _test_main_menu_handoff(board_id, code, before)

	_check(board_id + " the test project is removed", ProjectSerializer.delete_project_file(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	_check(board_id + " the test folder is removed",
		not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(TEST_DIR)))


func _check_loaded(b: Bench, board_id: String, code: String, before: Dictionary, tag: String) -> void:
	_check_eq(tag + "firmware_code is identical", b.find(board_id).get_firmware_code(), code)
	_check(tag + "parts, wiper and wires are identical", _snapshot(b) == before)
	_check_eq(tag + "the editor shows the sketch", b.edit.text, code)
	_check_demo_runs(b, board_id, tag)


## Main Menu -> Open Project -> Load, with real clicks and the real scene change.
func _test_main_menu_handoff(board_id: String, code: String, before: Dictionary) -> void:
	var tag: String = board_id + " from the menu: "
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
		await _settle()
		var b := Bench.new(workshop)
		_check(tag + "a message confirms it",
			b.hud.get_toast_text().contains(PROJECT_NAME) and not b.hud.is_toast_error())
		_check_loaded(b, board_id, code, before, tag)
	unload_current_scene()
	await _frames()
