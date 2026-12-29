extends SceneTree
## Headless tests for the hardware specs of boards and modules: the data of all parts, Flash and SRAM budgets, PWM pins,
## EEPROM.h, live compatibility warnings, and where the UI shows all of that. Every built-in example has to run as before.
## Run: godot --headless --path . --script res://tests/test_board_specs_and_compat.gd
## Exit code 0 = all passed, 1 = failure.

const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const COMPONENT_DIR: String = "res://data/components"
const WORK_DIR: String = "user://test_board_specs_and_compat"
const TEMP_SETTINGS_PATH: String = "user://test_board_specs_and_compat.cfg"
const SIZES: Array[Vector2i] = [Vector2i(1600, 900), Vector2i(1920, 1080)]

const UNO: String = "arduino_uno"
const NANO: String = "arduino_nano"
const S3: String = "esp32_s3_devkitc"
const WROOM: String = "esp32_wroom_32"
const C3: String = "esp32_c3_supermini"
const STM32: String = "stm32_bluepill"
const BATTERY: String = "battery_9v"
const SUPPLY: String = "power_supply_5v"
const OLED: String = "oled_ssd1306_096"
const HCSR04: String = "sensor_hcsr04"
const DS18B20: String = "sensor_ds18b20"
const SERVO: String = "servo_sg90"
const BUZZER: String = "buzzer_piezo_5v"
const POT: String = "potentiometer_10k"

const PART_COUNT: int = 41
const EXAMPLE_COUNT: int = 16
## Board -> [clock_mhz, flash_kb, sram_kb, eeprom_bytes, adc_bits, highest voltage on a pin]
const BOARDS: Dictionary = {
	UNO: [16, 32, 2, 1024, 10, 5.5],
	NANO: [16, 32, 2, 1024, 10, 5.5],
	WROOM: [240, 4096, 520, 4096, 12, 3.6],
	S3: [240, 8192, 512, 4096, 12, 3.6],
	C3: [160, 4096, 400, 4096, 12, 3.6],
	STM32: [72, 64, 20, 1024, 12, 3.6],
}
## Everything that must say what it does not go with.
const RESTRICTED: PackedStringArray = [
	UNO, S3, WROOM, C3, STM32, BATTERY, SUPPLY, OLED, HCSR04, DS18B20, SERVO, BUZZER,
]
const AVR_PWM_PINS: Array = [3, 5, 6, 9, 10, 11]
const EMPTY_SKETCH: String = "void setup() {}\nvoid loop() {}\n"
const OLED_SKETCH: String = """#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>
Adafruit_SSD1306 display(128, 64, &Wire, -1);
%s
void setup() { display.begin(SSD1306_SWITCHCAPVCC, 0x3C); display.clearDisplay(); display.display(); }
void loop() {}
"""
const ECHO_SKETCH: String = """void setup() { Serial.begin(9600); }
void loop() { Serial.println(hcsr04.readCm(4, 5)); delay(100); }
"""
const COUNTER_SKETCH: String = """#include <EEPROM.h>
void setup() {
  Serial.begin(9600);
  byte starts = EEPROM.read(0) + 1;
  EEPROM.write(0, starts);
  Serial.println(starts);
}
void loop() {}
"""

var _checks: int = 0
var _failures: int = 0
var _started: bool = false
var _log := Log.new()
var _registry := ComponentRegistry.new()
var _workshop: Node3D
var _hud: WorkshopHUD
var _inter: WorkbenchInteraction
var _wires: WireManager
var _sim: CircuitSimulator
var _editor: CodeEditorPanel
var _next_x_mm: float = 0.0


## Collects every warning and error that the engine or the game reports.
class Log:
	extends Logger
	var lines: PackedStringArray = []
	var _mutex := Mutex.new()

	func _log_error(
		_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
		_error_type: int, _script_backtraces: Array[ScriptBacktrace]
	) -> void:
		_mutex.lock()
		lines.append("%s:%d %s %s" % [file, line, code, rationale])
		_mutex.unlock()


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run()
	return false


func _run() -> void:
	OS.add_logger(_log)
	var settings: Node = root.get_node("Settings")
	var old_config: String = settings.config_path
	var old_scale_size: Vector2i = root.content_scale_size
	settings.config_path = TEMP_SETTINGS_PATH
	settings.reset_defaults()
	DirAccess.make_dir_recursive_absolute(WORK_DIR)
	_registry.load_from_directory()
	var originals: Dictionary = _hash_examples()

	for test: Callable in [
		_test_part_data, _test_schema_errors, _test_old_parts, _test_memory_sizes, _test_memory_limits, _test_pwm_pins,
		_test_eeprom_api, _test_eeprom_on_the_bench, _test_eeprom_in_projects, _test_overvoltage, _test_undervoltage,
		_test_logic_mismatch, _test_warnings_do_not_block, _test_drawer, _test_inspector_cards, _test_memory_in_the_ui,
		_test_warnings_in_the_ui, _test_layout, _test_examples,
	]:
		if OS.get_cmdline_user_args().is_empty() or OS.get_cmdline_user_args().has(String(test.get_method())):
			await test.call()
			_close()
			await _frames()

	_check_eq("Examples are byte for byte as they were", _hash_examples(), originals)
	for file: String in DirAccess.get_files_at(WORK_DIR):
		DirAccess.remove_absolute(WORK_DIR.path_join(file))
	DirAccess.remove_absolute(WORK_DIR)
	DirAccess.remove_absolute(TEMP_SETTINGS_PATH)
	settings.config_path = old_config
	root.content_scale_size = old_scale_size
	await _frames(5)
	_check_eq("No orphan nodes", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	_check_eq("No warnings or errors", _log.lines, PackedStringArray())
	OS.remove_logger(_log)
	if _failures == 0:
		print("=== Board Specs & Compatibility Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Board Specs & Compatibility Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("  FAIL: ", label)


func _check_eq(label: String, actual: Variant, expected: Variant) -> void:
	_check("%s: %s, expected %s" % [label, str(actual).left(500), str(expected).left(500)], actual == expected)


func _frames(count: int = 3) -> void:
	for i: int in count:
		await process_frame


static func _hash_examples() -> Dictionary:
	var hashes: Dictionary = {}
	for file: String in DirAccess.get_files_at(ProjectSerializer.EXAMPLES_DIR):
		hashes[file] = FileAccess.get_md5(ProjectSerializer.EXAMPLES_DIR.path_join(file))
	return hashes


static func _read_json(component_id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [COMPONENT_DIR, component_id]))


func _open(path: String = "", size: Vector2i = SIZES[0]) -> void:
	_close()
	root.content_scale_size = size
	root.size = size
	if not path.is_empty():
		ProjectSerializer.request_open_project(path)
	_workshop = (load(WORKSHOP_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(_workshop)
	# Time only moves in _step()
	_workshop.set_process(false)
	_hud = _workshop.get_hud()
	_inter = _workshop.get_interaction()
	_wires = _workshop.get_wire_manager()
	_sim = _workshop.get_simulator()
	_editor = _hud.get_code_editor_panel()
	_next_x_mm = -420.0


func _close() -> void:
	if _workshop == null:
		return
	root.remove_child(_workshop)
	_workshop.free()
	_workshop = null


func _put(component_id: String, code: String = "") -> ComponentInstance:
	_next_x_mm += 85.0
	var part: ComponentInstance = _inter.place_component_at_mm(component_id, _next_x_mm, 0.0, 0)
	if part.is_mcu_board():
		part.set_firmware_code(code)
	return part


func _wire(a: ComponentInstance, pin_a: String, b: ComponentInstance, pin_b: String) -> WireInstance:
	var wire: WireInstance = _wires.add_wire(a, pin_a, b, pin_b)
	_check("Wire %s - %s" % [pin_a, pin_b], wire != null)
	return wire


func _simulate(on: bool = true) -> void:
	_workshop.set_simulation_running(on)


func _step(sec: float) -> void:
	_workshop.step_mcu_simulation(sec)


## The kinds of the warnings about one part, sorted.
func _kinds(part: ComponentInstance) -> Array:
	var kinds: Array = _sim.get_compatibility_warnings(part.instance_id).map(
		func(warning: Dictionary) -> String: return warning["type"]
	)
	kinds.sort()
	return kinds


func _message(part: ComponentInstance) -> String:
	var warnings: Array[Dictionary] = _sim.get_compatibility_warnings(part.instance_id)
	return warnings[0]["message"] if not warnings.is_empty() else ""


func _load(component_id: String, code: String) -> McuRuntime:
	var runtime := McuRuntime.new()
	runtime.load_sketch(code, _registry.get_component(component_id))
	return runtime


func _measure(component_id: String, code: String) -> Dictionary:
	return _load(component_id, code).get_memory()


## SRAM that these globals take in an otherwise empty sketch.
func _sram_of(component_id: String, globals: String) -> int:
	return (
		int(_measure(component_id, globals + "\n" + EMPTY_SKETCH)["sram_bytes"])
		- int(_measure(component_id, EMPTY_SKETCH)["sram_bytes"])
	)


func _find_label(parent: Node, label_name: String) -> Label:
	return parent.find_child(label_name, true, false) as Label


# ---------------------------------------------------------------------------
# Data
# ---------------------------------------------------------------------------
func _test_part_data() -> void:
	_check_eq("Parts without errors", _registry.get_errors(), PackedStringArray())
	var parts: Array[ComponentData] = _registry.filter_components()
	_check_eq("All parts", parts.size(), PART_COUNT)
	for part: ComponentData in parts:
		_check(part.id + " has specs", not part.specs.is_empty())
		_check(part.id + " is described", part.description.length() >= 60)
		_check(part.id + " has a line for the drawer", not part.get_specs_summary().is_empty())
		if not part.is_mcu_board():
			_check(part.id + " names its interface", part.specs.has("interface"))
			_check(part.id + " names compatible boards", part.specs.has("compatible_boards"))
	for id: String in RESTRICTED:
		_check(id + " says what it does not go with", not _registry.get_component(id).get_restrictions().is_empty())

	for id: String in BOARDS:
		var board: ComponentData = _registry.get_component(id)
		var specs: Dictionary = board.specs
		_check_eq(id + " specs", [
			int(specs["clock_mhz"]), int(specs["flash_kb"]), int(specs["sram_kb"]), board.get_eeprom_bytes(),
			int(specs["adc_bits"]), board.get_logic_v_tolerant_max(),
		], BOARDS[id])
		for text: String in ["mcu", "arch"]:
			_check("%s: the description names its %s" % [id, text], board.description.contains(String(specs[text]).get_slice(" (", 0)))
		_check_eq(id + ": PWM pins", Array(board.get_pwm_pins()), AVR_PWM_PINS if id in [UNO, NANO] else [])
	var found: Array = _registry.filter_components("arduino", "Boards").map(func(part: ComponentData) -> String: return part.name)
	_check("Searching arduino finds the Uno and the Nano", "Uno R3 (ATmega328P)" in found and "Nano V3 (ATmega328P)" in found)
	for id: String in [UNO, NANO]:
		var text: String = _registry.get_component(id).description
		_check(id + " names its form factor and no brand", text.contains("form factor") and not text.containsn("arduino"))
	_check_eq("Uno in one line", _registry.get_component(UNO).get_specs_summary(), "16 MHz · 32 KB Flash · 2 KB SRAM · 5V")
	_check_eq("9 V battery in one line", _registry.get_component(BATTERY).get_specs_summary(), "9V · VIN only")
	_check_eq("HC-SR04 in one line", _registry.get_component(HCSR04).get_specs_summary(), "5V · GPIO · ⚠ 3.3V divider")
	_check_eq("OLED framebuffer", int(_registry.get_component(OLED).specs["sram_overhead_bytes"]), McuMemory.OLED_FRAMEBUFFER_BYTES)
	_check_eq("Range of the SG90", _registry.get_component(SERVO).get_supply_range_text(), "4.8–6.0V")


func _test_schema_errors() -> void:
	for wrong: Array in [
		["adc_bits", 11], ["adc_bits", "10"], ["flash_kb", -1], ["sram_kb", 1.5], ["clock_mhz", "fast"], ["mcu", 328],
		["pwm_pins", "3"], ["pwm_pins", ["D3"]], ["logic_v_tolerant_max", -2.0], ["vin_max_v", "12"], ["notes", []],
	]:
		var raw: Dictionary = _read_json(UNO)
		raw["specs"][wrong[0]] = wrong[1]
		var result: Dictionary = ComponentData.from_dict(raw)
		_check("specs.%s = %s is refused" % wrong, not result["ok"])
		_check("specs.%s: the message names it: %s" % [wrong[0], result["errors"]],
			" ".join(result["errors"]).contains("specs.%s" % wrong[0]))
	var not_a_dictionary: Dictionary = _read_json(UNO)
	not_a_dictionary["specs"] = []
	_check("specs has to be a dictionary", not ComponentData.from_dict(not_a_dictionary)["ok"])
	var upside_down: Dictionary = _read_json(OLED)
	upside_down["specs"]["vcc_min_v"] = 6.0
	_check("vcc_min_v above vcc_max_v is refused", not ComponentData.from_dict(upside_down)["ok"])


## A part file from before the specs.
func _test_old_parts() -> void:
	var raw: Dictionary = _read_json(UNO)
	raw.erase("specs")
	var result: Dictionary = ComponentData.from_dict(raw)
	_check("A board without specs loads: %s" % result["errors"], result["ok"])
	var board: ComponentData = result["data"]
	_check_eq("It has no limits", [
		board.specs, board.get_pwm_pins().size(), board.get_eeprom_bytes(), board.get_specs_summary(), board.get_restrictions(),
		is_inf(board.get_logic_v_tolerant_max()),
	], [{}, 0, 0, "", "", true])
	var runtime := McuRuntime.new()
	_check("Any sketch fits", runtime.load_sketch(
		"int big[4000];\nvoid setup() { analogWrite(13, 64); }\nvoid loop() { delay(1); }", board
	))
	_check_eq("Nothing is measured", runtime.get_memory(), {})
	runtime.step(0.001)
	_check_eq("Every pin has PWM", runtime.get_pin_state("D13")["pwm"], 64)
	_check_eq("No warnings", runtime.take_warnings(), PackedStringArray())


# ---------------------------------------------------------------------------
# Flash and SRAM
# ---------------------------------------------------------------------------
func _test_memory_sizes() -> void:
	# [globals, bytes on an AVR, bytes on a 32-bit chip]
	for sizes: Array in [
		["byte a;", 1, 1], ["uint8_t a;", 1, 1], ["char a = 'x';", 1, 1], ["bool a;", 1, 1], ["int a;", 2, 4],
		["long a;", 4, 4], ["unsigned long a;", 4, 4], ["float a;", 4, 4], ["byte a[100];", 100, 100],
		["int a[100];", 200, 400], ["long a[10];", 40, 40], ["float a[10];", 40, 40], ["int a, b, c;", 6, 12],
		["int a[3] = {1, 2, 3};", 6, 12], ["", 0, 0],
	]:
		_check_eq("Uno: '%s'" % sizes[0], _sram_of(UNO, sizes[0]), sizes[1])
		_check_eq("ESP32-S3: '%s'" % sizes[0], _sram_of(S3, sizes[0]), sizes[2])
		_check_eq("Blue Pill: '%s'" % sizes[0], _sram_of(STM32, sizes[0]), sizes[2])
	var print_text: String = "void setup() { Serial.begin(9600); Serial.println(%s); }\nvoid loop() {}"
	var in_sram: Dictionary = _measure(UNO, print_text % "\"0123456789\"")
	var in_flash: Dictionary = _measure(UNO, print_text % "F(\"0123456789\")")
	_check_eq("F() keeps a text out of the SRAM", int(in_sram["sram_bytes"]) - int(in_flash["sram_bytes"]), 11)
	_check_eq("Both are in Flash", in_sram["flash_bytes"], in_flash["flash_bytes"])

	var empty: Dictionary = _measure(UNO, EMPTY_SKETCH)
	_check_eq("Memory of an Uno", [empty["flash_max"], empty["sram_max"]], [32768, 2048])
	_check_eq("The same sketch gives the same numbers", _measure(UNO, EMPTY_SKETCH), empty)
	_check("More code takes more Flash",
		_measure(UNO, "void setup() { int a = 1; a = a * 2 + 3; }\nvoid loop() {}")["flash_bytes"] > empty["flash_bytes"])
	for library: Array in [
		["Servo.h", "#include <Servo.h>\nServo s;\nvoid setup() { s.attach(9); s.write(90); }\nvoid loop() {}"],
		["EEPROM.h", "#include <EEPROM.h>\nvoid setup() { EEPROM.write(1, 2); }\nvoid loop() {}"],
		["Adafruit_SSD1306.h", OLED_SKETCH % ""],
	]:
		_check("%s takes Flash" % library[0], _measure(UNO, library[1])["flash_bytes"] >= int(empty["flash_bytes"]) + 250)
	for board: String in BOARDS:
		var display: Dictionary = _measure(board, OLED_SKETCH % "")
		_check("%s: the display takes its 1,024 bytes" % board,
			int(display["sram_bytes"]) - int(_measure(board, EMPTY_SKETCH)["sram_bytes"]) >= McuMemory.OLED_FRAMEBUFFER_BYTES)
		_check(board + ": and fits", not _load(board, OLED_SKETCH % "").has_error())


func _test_memory_limits() -> void:
	for board: String in BOARDS:
		var is_avr: bool = board in [UNO, NANO]
		for code: String in ["int log_values[1100];\n" + EMPTY_SKETCH, OLED_SKETCH % "int history[500];"]:
			var runtime: McuRuntime = _load(board, code)
			_check_eq("%s: overflow" % board, runtime.has_error(), is_avr)
			if is_avr:
				_check("%s: says why: %s" % [board, runtime.get_error()],
					runtime.get_error().begins_with("[ERROR] ") and runtime.get_error().contains("SRAM")
					and runtime.get_error().contains("2,048") and runtime.get_error().contains(_registry.get_component(board).name))
				_check("%s: still measured" % board, McuMemory.get_sram_ratio(runtime.get_memory()) > 1.0)
	_check("20 KB of a Blue Pill can overflow too", _load(STM32, "int a[6000];\n" + EMPTY_SKETCH).has_error())
	var just_fits: int = 2048 - int(_measure(UNO, EMPTY_SKETCH)["sram_bytes"])
	_check("The last byte still fits", not _load(UNO, "byte a[%d];\n%s" % [just_fits, EMPTY_SKETCH]).has_error())
	_check("One more does not", _load(UNO, "byte a[%d];\n%s" % [just_fits + 1, EMPTY_SKETCH]).has_error())

	var long_code: String = "void setup() {\n  int a = 0;\n%s}\nvoid loop() {}\n" % "  a = a * 3 + 1;\n".repeat(1400)
	var too_big: McuRuntime = _load(NANO, long_code)
	_check("Too much code for 32 KB: %s" % too_big.get_error(), too_big.has_error() and too_big.get_error().contains("Flash"))
	_check("It fits on an ESP32", not _load(S3, long_code).has_error())

	var tight: Dictionary = _measure(UNO, OLED_SKETCH % "int history[150];")
	_check("More than 75%", McuMemory.is_low(tight) and McuMemory.get_sram_ratio(tight) < 1.0)
	var summary: PackedStringArray = McuMemory.get_summary(tight)
	_check_eq("Three lines", summary.size(), 3)
	_check_eq("Flash as in the Arduino IDE", summary[0], "Sketch uses %s bytes (%d%%) of program storage space. Maximum is 32,768 bytes." % [
		McuMemory.format_bytes(tight["flash_bytes"]), McuMemory.to_percent(McuMemory.get_flash_ratio(tight)),
	])
	_check("SRAM as in the Arduino IDE: %s" % summary[1], summary[1].begins_with("Global variables use ") and summary[1].contains("dynamic memory"))
	_check("With a warning", summary[2].begins_with("[WARNING] Low memory"))
	_check_eq("No warning with room left", McuMemory.get_summary(_measure(UNO, EMPTY_SKETCH)).size(), 2)


# ---------------------------------------------------------------------------
# PWM
# ---------------------------------------------------------------------------
func _test_pwm_pins() -> void:
	for board: String in [UNO, NANO]:
		for pin: int in range(2, 14):
			for value: int in [0, 64, 127, 128, 200, 255]:
				var runtime: McuRuntime = _load(board, "void setup() { analogWrite(%d, %d); }\nvoid loop() { delay(1); }" % [pin, value])
				runtime.step(0.001)
				var state: Dictionary = runtime.get_pin_state("D%d" % pin)
				var has_pwm: bool = pin in AVR_PWM_PINS
				_check_eq("%s D%d, %d" % [board, pin, value], [state["mode"], state["value"], state["pwm"]],
					[McuRuntime.MODE_OUTPUT, int(value >= 128), value if has_pwm else -1])
				_check_eq("%s D%d, %d: warning" % [board, pin, value], runtime.take_warnings().size(), 0 if has_pwm else 1)
	var often: McuRuntime = _load(UNO, "void setup() {}\nvoid loop() { analogWrite(4, 10); analogWrite(7, 200); delay(1); }")
	often.step(0.02)
	var warnings: PackedStringArray = often.take_warnings()
	_check_eq("Once for each pin", warnings.size(), 2)
	_check("It names the real PWM pins: %s" % warnings[0], warnings[0].begins_with("[WARNING] ") and warnings[0].contains("3, 5, 6, 9, 10, 11"))
	for board: String in [S3, WROOM, C3, STM32]:
		var pin_name: String = "PA8" if board == STM32 else "GPIO4_SCK" if board == C3 else "GPIO4"
		var runtime: McuRuntime = _load(board, "void setup() { analogWrite(%s, 64); }\nvoid loop() { delay(1); }" % ("PA8" if board == STM32 else "4"))
		runtime.step(0.001)
		_check_eq("%s: every pin has PWM %s" % [board, runtime.get_error()], runtime.get_pin_state(pin_name)["pwm"], 64)
		_check(board + ": no warning", runtime.take_warnings().is_empty())

	_open()
	var uno: ComponentInstance = _put(UNO, "void setup() { Serial.begin(9600); Serial.println(\"go\"); analogWrite(13, 90); }\nvoid loop() { analogWrite(13, 90); delay(1); }")
	_simulate()
	_step(0.05)
	_check_eq("Once in the Serial Monitor", _editor.get_serial_text().count("[WARNING]"), 1)
	_check("Beside the output", _editor.get_serial_text().contains("go") and _editor.get_serial_text().contains("D13"))
	_check("The sketch goes on", not _workshop.get_mcu_simulation().get_runtime(uno.instance_id).has_error())


# ---------------------------------------------------------------------------
# EEPROM.h
# ---------------------------------------------------------------------------
func _test_eeprom_api() -> void:
	var runtime: McuRuntime = _load(UNO, """#include <EEPROM.h>
void setup() {
  Serial.begin(9600);
  Serial.println(EEPROM.read(7));
  EEPROM.write(7, 42);
  EEPROM.update(8, 300);
  EEPROM.write(9, 255);
  Serial.println(EEPROM.read(7));
  Serial.println(EEPROM.read(8));
  Serial.println(EEPROM.length());
  Serial.println(EEPROM.read(1024));
}
void loop() {}""")
	_check("Compiles: %s" % runtime.get_error(), not runtime.has_error())
	runtime.step(0.001)
	_check_eq("read, write, update and length", runtime.take_serial_lines(), PackedStringArray(["255", "42", "44", "1024", "255"]))
	_check_eq("Only bytes that are not 255 are kept", runtime.eeprom, { 7: 42, 8: 44 })
	_check_eq("A wrong address is named once", runtime.take_warnings().size(), 1)
	_check("It asks for its #include", _load(UNO, "void setup() { EEPROM.write(0, 1); }\nvoid loop() {}").has_error())

	var esp: McuRuntime = _load(S3, """#include <EEPROM.h>
int size = 0;
void setup() { EEPROM.begin(512); EEPROM.write(3, 9); EEPROM.commit(); size = EEPROM.length(); EEPROM.write(size - 1, 5); }
void loop() {}""")
	esp.step(0.001)
	_check_eq("begin() and commit() of an ESP32 %s" % esp.get_error(), esp.eeprom, { 3: 9, 4095: 5 })
	var raw: Dictionary = _read_json(STM32)
	raw.erase("specs")
	var bare := McuRuntime.new()
	bare.load_sketch("#include <EEPROM.h>\nvoid setup() { EEPROM.write(0, 1); }\nvoid loop() {}", ComponentData.from_dict(raw)["data"])
	bare.step(0.001)
	_check_eq("A board without EEPROM says so", [bare.has_error(), bare.eeprom, bare.take_warnings().size()], [false, {}, 1])


func _test_eeprom_on_the_bench() -> void:
	_open()
	var uno: ComponentInstance = _put(UNO, COUNTER_SKETCH)
	_check_eq("Empty at first", uno.get_eeprom(), {})
	# 255 + 1 is 0 in a byte, so the starts count from 0
	for start: int in 3:
		_simulate()
		_step(0.01)
		_check_eq("Start %d" % start, uno.get_eeprom(), { 0: start })
		_simulate(false)
	_simulate()
	_step(0.01)
	_check("RESET", _workshop.get_mcu_simulation().reset_board(uno.instance_id))
	_step(0.01)
	_check_eq("It counts on after RESET", uno.get_eeprom(), { 0: 4 })
	_check("Not while the sketch runs", not _inter.clear_eeprom(uno))
	_simulate(false)

	_inter.select_component(uno)
	var copy: ComponentInstance = _inter.duplicate_selected()
	_check_eq("A duplicate has the same content", copy.get_eeprom(), { 0: 4 })
	copy.set_eeprom({ 1: 1 })
	_check_eq("But its own", uno.get_eeprom(), { 0: 4 })

	_inter.select_component(uno)
	await _frames()
	var button: Button = _hud.get_inspector_panel().get_specs_card().get_clear_eeprom_button()
	_check("Clear EEPROM is there", button.is_visible_in_tree() and not button.disabled)
	button.pressed.emit()
	_check_eq("Cleared", uno.get_eeprom(), {})
	_check("The button is gone", not button.visible)
	_check("Undo", _inter.undo())
	_check_eq("It is back", uno.get_eeprom(), { 0: 4 })
	_check("The button too", button.visible)
	_check("Redo", _inter.redo())
	_check_eq("Cleared again", uno.get_eeprom(), {})
	_check("Undo", _inter.undo())
	_check("Nothing to clear is no step", not _inter.clear_eeprom(_put(NANO)))

	var id: String = uno.instance_id
	_inter.select_component(uno)
	_inter.delete_selected()
	_check("Undo of Delete", _inter.undo())
	_check_eq("Brings the content back", _inter.find_placed_component(id).get_eeprom(), { 0: 4 })


func _test_eeprom_in_projects() -> void:
	_open()
	var uno: ComponentInstance = _put(UNO, COUNTER_SKETCH)
	_put(NANO, EMPTY_SKETCH)
	uno.set_eeprom({ 1023: 7, 0: 0, 20: 254 })
	var saved: Dictionary = ProjectSerializer.save_project("eeprom", _inter.get_placed_components(), _wires.get_wires(), WORK_DIR)
	_check("Saved", saved["ok"])
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(saved["path"]))
	var entries: Dictionary = {}
	for entry: Dictionary in data["components"]:
		entries[entry["component_id"]] = entry
	_check_eq("In order of the addresses", entries[UNO]["eeprom"].keys(), ["0", "20", "1023"])
	_check("Left out when empty", not entries[NANO].has("eeprom"))
	_open(saved["path"])
	await _frames()
	_check_eq("Loaded", _inter.find_placed_component(entries[UNO]["instance_id"]).get_eeprom(), { 0: 0, 20: 254, 1023: 7 })
	_check_eq("Still empty", _inter.find_placed_component(entries[NANO]["instance_id"]).get_eeprom(), {})

	for wrong: Variant in [[], "1", { "a": 1 }, { "-1": 1 }, { "1024": 1 }, { "0": 256 }, { "0": -1 }, { "0": 1.5 }, { "0": "1" }]:
		entries[UNO]["eeprom"] = wrong
		_check("'eeprom': %s is refused" % str(wrong), not ProjectSerializer.validate_project_dict(data, _registry)["ok"])
	entries[UNO].erase("eeprom")
	_check("A project without it is fine", ProjectSerializer.validate_project_dict(data, _registry)["ok"])


# ---------------------------------------------------------------------------
# Live compatibility
# ---------------------------------------------------------------------------
func _test_overvoltage() -> void:
	for id: String in [OLED, HCSR04, DS18B20, SERVO, BUZZER]:
		_open()
		var battery: ComponentInstance = _put(BATTERY)
		var module: ComponentInstance = _put(id)
		var plus: String = "POS" if id == BUZZER else "VCC"
		_wire(battery, "+9V", module, plus)
		_wire(battery, "GND", module, "NEG" if id == BUZZER else "GND")
		_simulate()
		_check_eq(id + " on 9 V", _kinds(module), [CompatibilityChecker.OVERVOLTAGE])
		_check("%s: %s" % [id, _message(module)], _message(module).contains("9.0V")
			and _message(module).contains(module.component_data.get_supply_range_text()) and _message(module).contains(module.component_data.name))
		_check_eq(id + ": counted as a warning", _sim.get_warnings().filter(
			func(warning: Dictionary) -> bool: return warning["instance_id"] == module.instance_id and warning["severity"] == "warning"
		).size(), 1)
		_check_eq(id + ": the battery is fine", _kinds(battery), [])
	for id: String in [OLED, HCSR04, DS18B20, SERVO, BUZZER]:
		_open()
		var supply: ComponentInstance = _put(SUPPLY)
		var module: ComponentInstance = _put(id)
		_wire(supply, "5V", module, "POS" if id == BUZZER else "VCC")
		_wire(supply, "GND", module, "NEG" if id == BUZZER else "GND")
		_simulate()
		_check_eq(id + " on 5 V", _sim.get_compatibility_warnings(), [])


func _test_undervoltage() -> void:
	for id: String in [HCSR04, SERVO, OLED, DS18B20]:
		_open()
		var esp: ComponentInstance = _put(S3)
		var module: ComponentInstance = _put(id)
		_wire(esp, "3V3", module, "VCC")
		var ground: WireInstance = _wire(esp, "GND_1", module, "GND")
		_simulate()
		_check_eq(id + " on 3.3 V", _kinds(module), [CompatibilityChecker.UNDERVOLTAGE] if id in [HCSR04, SERVO] else [])
		if id == HCSR04:
			_check("Says what it needs: %s" % _message(module), _message(module).ends_with("needs 4.5–5.5V (getting 3.3V)"))
		_simulate(false)
		_wires.remove_wire(ground)
		_simulate()
		_check_eq(id + " without GND", _sim.get_compatibility_warnings(), [])


func _test_logic_mismatch() -> void:
	# [board, TRIG, ECHO, GND, sketch]
	for case: Array in [
		[WROOM, "GPIO4", "GPIO5_CS", "GND_1"], [S3, "GPIO4", "GPIO5", "GND_1"], [C3, "GPIO4_SCK", "GPIO5_MISO", "GND"],
	]:
		_open()
		var board: ComponentInstance = _put(case[0], ECHO_SKETCH)
		var sensor: ComponentInstance = _put(HCSR04)
		sensor.set_distance_cm(40.0)
		_wire(board, "5V", sensor, "VCC")
		_wire(board, case[3], sensor, "GND")
		_wire(board, case[1], sensor, "TRIG")
		var direct: WireInstance = _wire(board, case[2], sensor, "ECHO")
		_simulate()
		_step(0.05)
		_check_eq("%s: 5 V ECHO" % case[0], _kinds(board), [CompatibilityChecker.LOGIC_MISMATCH])
		_check("%s: %s" % [case[0], _message(board)],
			_message(board).begins_with("5.0V signal on 3.3V ") and _message(board).ends_with("use a voltage divider"))
		_check_eq("%s: the sensor itself is fine" % case[0], _kinds(sensor), [])
		_check("%s: it works all the same: %s" % [case[0], _editor.get_serial_text()], _editor.get_serial_text().contains("40.00"))
		_simulate(false)

		# 10k from ECHO to the pin and 2 x 10k to GND: 3.33 V
		_wires.remove_wire(direct)
		var upper: ComponentInstance = _put("resistor_10k")
		var lower: ComponentInstance = _put("resistor_10k")
		var lower_2: ComponentInstance = _put("resistor_10k")
		_wire(sensor, "ECHO", upper, "LEAD_A")
		_wire(upper, "LEAD_B", board, case[2])
		_simulate()
		_check_eq("%s: one resistor is no divider" % case[0], _kinds(board), [CompatibilityChecker.LOGIC_MISMATCH])
		_simulate(false)
		_wire(upper, "LEAD_B", lower, "LEAD_A")
		_wire(lower, "LEAD_B", lower_2, "LEAD_A")
		_wire(lower_2, "LEAD_B", board, case[3])
		_simulate()
		_step(0.05)
		_check_eq("%s: the divider clears it" % case[0], _sim.get_compatibility_warnings(), [])
		_check("%s: and the sensor can still be read: %s" % [case[0], _editor.get_serial_text()], _editor.get_serial_text().contains("40.00"))
		_simulate(false)

	_open()
	var uno: ComponentInstance = _put(UNO, ECHO_SKETCH)
	var echo: ComponentInstance = _put(HCSR04)
	for wire: Array in [["5V", "VCC"], ["GND", "GND"], ["D4", "TRIG"], ["D5", "ECHO"]]:
		_wire(uno, wire[0], echo, wire[1])
	_simulate()
	_step(0.05)
	_check_eq("A 5 V board takes it", _sim.get_compatibility_warnings(), [])

	# The wiper of a potentiometer on 5 V, with the hint coming and going as it is turned
	_open()
	var pill: ComponentInstance = _put(STM32)
	var pot: ComponentInstance = _put(POT)
	_wire(pill, "GND_1", pot, "PIN_1")
	_wire(pill, "5V", pot, "PIN_3")
	_wire(pill, "PA0_ADC", pot, "WIPER")
	_inter.set_component_value(pot, PotentiometerBehavior.WIPER, 1.0)
	_simulate()
	_check_eq("5 V from a wiper", _kinds(pill), [CompatibilityChecker.LOGIC_MISMATCH])
	_inter.set_component_value(pot, PotentiometerBehavior.WIPER, 0.5)
	_check_eq("2.5 V is fine", _kinds(pill), [])
	_inter.set_component_value(pot, PotentiometerBehavior.WIPER, 0.95)
	_check_eq("4.75 V is not", _kinds(pill), [CompatibilityChecker.LOGIC_MISMATCH])

	# An output of a 5 V board. The hint stays while the pin blinks
	_open()
	var nano: ComponentInstance = _put(NANO, "void setup() { pinMode(4, OUTPUT); }\nvoid loop() { digitalWrite(4, HIGH); delay(10); digitalWrite(4, LOW); delay(10); }")
	var esp: ComponentInstance = _put(WROOM)
	_wire(nano, "D4", esp, "GPIO4")
	_wire(nano, "GND", esp, "GND_1")
	_simulate()
	for i: int in 6:
		_step(0.01)
		_check_eq("Blinking, step %d" % i, _kinds(esp), [CompatibilityChecker.LOGIC_MISMATCH])


func _test_warnings_do_not_block() -> void:
	_open()
	var nano: ComponentInstance = _put(NANO, "void setup() { Serial.begin(9600); }\nvoid loop() { Serial.println(\"alive\"); delay(10); }")
	var battery: ComponentInstance = _put(BATTERY)
	var sensor: ComponentInstance = _put(HCSR04)
	_wire(battery, "+9V", nano, "VIN")
	_wire(battery, "GND", nano, "GND")
	_wire(battery, "+9V", sensor, "VCC")
	_wire(battery, "GND", sensor, "GND")
	_simulate()
	_step(0.05)
	_check("It is still running", _sim.is_running() and not _sim.has_short_circuit())
	_check("So is the sketch", _editor.get_serial_text().count("alive") >= 4)
	_check_eq("VIN takes 9 V", _kinds(nano), [])
	_check_eq("The sensor does not", _kinds(sensor), [CompatibilityChecker.OVERVOLTAGE])
	_simulate(false)
	_check_eq("Nothing after Stop", _sim.get_compatibility_warnings(), [])


# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------
func _test_drawer() -> void:
	for size: Vector2i in SIZES:
		_open("", size)
		_hud.open_parts()
		await _frames()
		var library: ComponentLibrary = _hud.get_component_library()
		for data: ComponentData in _registry.filter_components():
			var row: Button = library.find_child("Item_" + data.id, true, false) as Button
			var line: Label = _find_label(row, "ItemSpecs")
			_check_eq("%s: %s" % [size, data.id], line.text, data.get_specs_summary())
			_check("%s: %s is not cut off" % [size, data.id], line.get_theme_font("font").get_string_size(
				line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, line.get_theme_font_size("font_size")
			).x <= line.size.x + 0.5)
			_check("%s: %s is inside its row" % [size, data.id], row.get_global_rect().encloses(line.get_global_rect()))
			for text: String in [data.description, data.specs.get("compatible_boards", ""), data.get_restrictions()]:
				_check("%s: the tooltip says '%s'" % [data.id, text], text.is_empty() or row.tooltip_text.contains(text))
	var tooltip: Control = (_hud.get_component_library().find_child("Item_" + HCSR04, true, false) as PartRowButton)._make_custom_tooltip("")
	var restriction: Label = tooltip.get_child(-1)
	_check_eq("Restrictions are amber", restriction.get_theme_color("font_color"), ThemeBuilder.AMBER_TEXT)
	_check("And say what is wrong", restriction.text.contains("voltage divider"))
	tooltip.free()


func _test_inspector_cards() -> void:
	for size: Vector2i in SIZES:
		_open("", size)
		var panel: InspectorPanel = _hud.get_inspector_panel()
		var card: InspectorSpecsCard = panel.get_specs_card()
		for data: ComponentData in _registry.filter_components():
			if data.id == UNO or not data.is_mcu_board():
				_next_x_mm = -300.0
			var part: ComponentInstance = _put(data.id)
			_inter.select_component(part)
			await _frames(4)
			var tag: String = "%s %s" % [size, data.id]
			_check(tag + ": the card is there", panel.is_specs_card_visible() and card.is_visible_in_tree())
			_check_eq(tag + ": its title", _find_label(card, "SpecsTitle").text,
				"Hardware Specs" if data.is_mcu_board() else "Specs & Compatibility")
			var note: Control = card.find_child("RestrictionNote", true, false)
			_check_eq(tag + ": the restrictions", [note.visible, _find_label(card, "RestrictionLabel").text],
				[not data.get_restrictions().is_empty(), data.get_restrictions()])
			_check(tag + ": the panel fits", root.get_visible_rect().encloses(panel.get_panel().get_global_rect()))
			_check(tag + ": no usage bars yet", not (card.find_child("MemoryBox", true, false) as Control).visible)
			_check(tag + ": no EEPROM to clear", not card.get_clear_eeprom_button().visible)
			_check(tag + ": the card is not squeezed to nothing", (card.get_parent() as Control).size.y >= minf(card.size.y, 90.0))
			if data.is_mcu_board():
				_check_eq(tag + ": MCU and clock", [_find_label(card, "SpecMcu").text, _find_label(card, "SpecClock").text],
					[data.specs["mcu"], "%d MHz" % data.specs["clock_mhz"]])
				_check(tag + ": logic and ADC", _find_label(card, "SpecLogic").text.contains("%d-bit ADC" % data.specs["adc_bits"]))
			else:
				_check_eq(tag + ": compatible boards", _find_label(card, "CompatibleLabel").text, data.specs["compatible_boards"])
				_check_eq(tag + ": voltage", _find_label(card, "SpecVoltage") != null, data.specs.has("vcc_min_v"))
			_inter.delete_selected()


func _test_memory_in_the_ui() -> void:
	_open()
	var uno: ComponentInstance = _put(UNO, EMPTY_SKETCH)
	_editor.set_open(true)
	_inter.select_component(uno)
	await _frames()
	var badge: PanelContainer = _editor.get_memory_badge()
	var card: InspectorSpecsCard = _hud.get_inspector_panel().get_specs_card()
	var bars: Control = card.find_child("MemoryBox", true, false)
	_check("Nothing before it is compiled", not badge.visible and _editor.get_notes_text().is_empty())
	# [globals, does it run, color of the badge]
	for case: Array in [
		["", true, ThemeBuilder.INSET], ["byte a[1600];", true, ThemeBuilder.AMBER], ["byte a[2100];", false, ThemeBuilder.TERRACOTTA],
	]:
		uno.set_firmware_code(case[0] + "\n" + EMPTY_SKETCH)
		_check("An edit hides the badge", not badge.visible and not bars.visible)
		_simulate()
		_inter.select_component(uno)
		await _frames()
		var usage: Dictionary = uno.get_memory_usage()
		_check_eq("'%s': the badge" % case[0], _editor.get_memory_badge_text(), "Flash %d%% · SRAM %d%%" % [
			McuMemory.to_percent(McuMemory.get_flash_ratio(usage)), McuMemory.to_percent(McuMemory.get_sram_ratio(usage)),
		])
		_check_eq("'%s': its color" % case[0], (badge.get_theme_stylebox("panel") as StyleBoxFlat).bg_color, case[2])
		_check("'%s': the bars" % case[0], bars.visible and _find_label(card, "SramUsageLabel").text.contains(McuMemory.format_bytes(usage["sram_bytes"])))
		var runtime: McuRuntime = _workshop.get_mcu_simulation().get_runtime(uno.instance_id)
		_check_eq("'%s': runs" % case[0], runtime != null, case[1])
		_check("'%s': the summary is in the Serial Monitor" % case[0], _editor.get_notes_text().contains("Sketch uses ")
			and _editor.get_notes_text().contains("Global variables use "))
		_check_eq("'%s': low memory" % case[0], _editor.get_notes_text().contains("[WARNING] Low memory"), case[2] == ThemeBuilder.AMBER)
		_check_eq("'%s': no line is to blame" % case[0], _editor.get_error_row(), -1)
		_check_eq("'%s': overflow in the log" % case[0], _editor.get_serial_text().contains("[ERROR]"), not case[1])
		_simulate(false)
		_check("It stays after Stop", badge.visible and bars.visible)
	_check("The header still fits", (_editor.find_child("CodeHeaderBar", true, false) as Control).get_combined_minimum_size().x
		<= CodeEditorPanel.MIN_EDITOR_WIDTH_PX + 60.0)

	var nano: ComponentInstance = _put(NANO, EMPTY_SKETCH)
	_simulate()
	_check("With two boards the lines are named", _editor.get_notes_text().contains("[%s] Sketch uses" % nano.instance_id))
	_check("The other board has its own badge", _editor.select_board(nano.instance_id) and badge.tooltip_text.contains("Sketch uses"))
	_check("EEPROM is highlighted", CodeEditorPanel.KEYWORD_COLORS[CodeEditorPanel.API_COLOR].has("EEPROM"))


func _test_warnings_in_the_ui() -> void:
	_open()
	var esp: ComponentInstance = _put(S3, ECHO_SKETCH)
	var sensor: ComponentInstance = _put(HCSR04)
	var battery: ComponentInstance = _put(BATTERY)
	var servo: ComponentInstance = _put(SERVO)
	for wire: Array in [["5V", "VCC"], ["GND_1", "GND"], ["GPIO4", "TRIG"], ["GPIO5", "ECHO"]]:
		_wire(esp, wire[0], sensor, wire[1])
	_wire(battery, "+9V", servo, "VCC")
	_wire(battery, "GND", servo, "GND")
	_editor.set_open(true)
	_simulate()
	await _frames()
	_check("The banner is there", _hud.is_compatibility_banner_visible())
	_check_eq("Both warnings", _hud.get_compatibility_banner_text().split("\n").size(), 2)
	_check_eq("In the Serial Monitor", _editor.get_notes_text().count("[WARNING]"), 2)
	_check("But not in the output of the sketch", not _editor.get_serial_text().contains("[WARNING]"))
	var card: InspectorSpecsCard = _hud.get_inspector_panel().get_specs_card()
	var note: Control = card.find_child("LiveWarningNote", true, false)
	for case: Array in [[esp, true], [servo, true], [battery, false]]:
		_hud.get_inspector_panel().set_selected_component(case[0])
		_check_eq("%s: note in the Inspector" % case[0].instance_id, note.visible, case[1])
		if case[1]:
			_check_eq("%s: its text" % case[0].instance_id, _find_label(card, "LiveWarningLabel").text, _message(case[0]))
	_simulate(false)
	await _frames()
	_check("All gone after Stop", not _hud.is_compatibility_banner_visible() and not _editor.get_notes_text().contains("[WARNING]")
		and not note.visible)


func _test_layout() -> void:
	for size: Vector2i in SIZES:
		_open("", size)
		await _frames()
		var screen: Rect2 = root.get_visible_rect()
		_check("%s: the top bar fits" % size, (_hud.find_child("TopBar", true, false) as Control).get_combined_minimum_size().x <= 1600.0)
		_check("%s: the Studio bar fits" % size, _hud.get_studio_bar().get_combined_minimum_size().x <= 1600.0)
		for pressed: bool in [true, false]:
			var event := InputEventKey.new()
			event.keycode = KEY_F1
			event.physical_keycode = KEY_F1
			event.pressed = pressed
			root.push_input(event, true)
		await _frames()
		_check("%s: F1 opens the controls" % size, _hud.is_modal_open())
		for box: Node in _hud.get_controls_panel().find_children("*", "PanelContainer", true, false):
			_check("%s: %s is on the screen" % [size, box.name], screen.encloses((box as Control).get_global_rect()))
	_open()
	_editor.set_open(true)
	_put(UNO, EMPTY_SKETCH)
	_editor.get_code_edit().grab_focus()
	_check("The code editor counts as typing", _workshop.is_text_input_focused())


# ---------------------------------------------------------------------------
# Built-in examples
# ---------------------------------------------------------------------------
func _test_examples() -> void:
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_check_eq("All built-in examples", examples.size(), EXAMPLE_COUNT)
	var with_warnings: Dictionary = {}
	for example: Dictionary in examples:
		var tag: String = example["file_name"]
		_open(example["path"])
		await _frames()
		_simulate()
		for i: int in 60:
			_step(1.0 / 60.0)
		_check(tag + " runs", _sim.is_running() and not _sim.has_short_circuit() and not _sim.has_overcurrent())
		_check(tag + ": no error or warning of a sketch: " + _editor.get_serial_text().left(200),
			not _editor.get_serial_text().contains("[ERROR]") and not _editor.get_serial_text().contains("[WARNING]"))
		for part: ComponentInstance in _inter.get_placed_components():
			if McuSimulation.has_sketch(part):
				var runtime: McuRuntime = _workshop.get_mcu_simulation().get_runtime(part.instance_id)
				_check("%s: %s has a running sketch" % [tag, part.instance_id], runtime != null and not runtime.has_error())
				_check("%s: %s fits" % [tag, part.instance_id], McuMemory.get_sram_ratio(part.get_memory_usage()) <= 1.0)
		for warning: Dictionary in _sim.get_compatibility_warnings():
			with_warnings["%s %s" % [tag.left(2), warning["type"]]] = _inter.find_placed_component(warning["instance_id"]).component_data.id
	# Every part of every example is within what its data sheet says
	_check_eq("Hints in the examples", with_warnings, {})
