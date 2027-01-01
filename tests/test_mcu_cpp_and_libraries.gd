extends SceneTree
## MCU C++ & libraries: one Arduino Uno that uses all language and library features at once, the speed of the
## sketches, projects from before these features, all built-in examples, and the wiring of the two new ones.
## Run: godot --headless --path . --script res://tests/test_mcu_cpp_and_libraries.gd
## Exit code 0 = all passed, 1 = failure. The lines that start with BENCHMARK are measured, not checked, values.

const TEST_DIR: String = "user://test_mcu_cpp_and_libraries"
const UNO: String = "arduino_uno"
const NANO: String = "arduino_nano"
const WROOM: String = "esp32_wroom_32"
const STM32: String = "stm32_bluepill"
const BREADBOARD: String = "breadboard_830"
const PERFBOARD: String = "perfboard_50x70"
const OLED: String = "oled_ssd1306_096"
const SERVO: String = "servo_sg90"
const SONAR: String = "sensor_hcsr04"
const BUZZER: String = "buzzer_piezo_5v"
const BUTTON: String = "button_tactile_6mm"
const LED: String = "led_5mm_red"
const R220: String = "resistor_220"
const POT: String = "potentiometer_10k"
const SUPPLY: String = "power_supply_5v"
const THERMO: String = "sensor_ds18b20"
const SWITCH: String = "switch_toggle"
const RADAR: String = "07_uno_radar_oled"
const SYNTH: String = "08_uno_serial_interrupt_synth"
const EXAMPLE_COUNT: int = 20
const MAIN: String = "sketch.ino"
const FRAME_SEC: float = 1.0 / 60.0
const FRAME_BUDGET_MS: float = 1000.0 / 60.0
## A wide limit, because compiling happens once per start and other programs may be running.
const COMPILE_LIMIT_MS: float = 100.0
## Name -> wait between two passes of the heavy sketch in ms, the most that a median frame may take, and how many
## frames to run. The first is about one picture per frame, as in a busy sketch. The other draws 3 to 4 pictures per
## frame, more than anyone sees.
const WORKLOADS: Dictionary = {
	"busy sketch, 60 pictures per s": [16, FRAME_BUDGET_MS * 0.5, 300],
	"stress, 200 pictures per s": [5, FRAME_BUDGET_MS * 3.0, 100],
}
## Fields that files from older releases do not have.
const NEW_FIELDS: PackedStringArray = ["firmware_tabs", "usb_powered", "boot0", "boot1", "mount"]

const MELODY_H: String = """#pragma once
#define NOTE_C4 262
#define NOTE_E4 330
#define NOTE_G4 392
#define NOTE_C5 523
const int MELODY[] = {NOTE_C4, NOTE_E4, NOTE_G4, NOTE_C5};
const int MELODY_LENGTH = sizeof(MELODY) / sizeof(MELODY[0]);
"""
## Button on D2, buzzer on D8, servo on D9. The button goes through the modes, the serial monitor sets values.
const CONSOLE: String = """#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>
#include <Servo.h>
#include "melody.h"

#define BUTTON_PIN 2
#define BUZZER_PIN 8
#define SERVO_PIN 9
#define FLAG_BUTTON (1 << 0)
#define FLAG_REDRAW (1 << 1)
#define NOTE_US 100000

Adafruit_SSD1306 display(128, 64, &Wire, -1);
Servo arm;
volatile byte flags = FLAG_REDRAW;
volatile int presses = 0;
int mode = 0;
int angle = 90;
int note = 0;
int phase = 0;
int nextStep = 0;

void onButton() { presses++; flags |= FLAG_BUTTON; }

void setAngle(int value) {
  angle = constrain(value, 0, 180);
  arm.write(angle);
  flags |= FLAG_REDRAW;
}

void readCommand() {
  String name = Serial.readStringUntil(' ');
  int value = Serial.parseInt();
  Serial.readStringUntil('\\n');
  if (name == "angle") setAngle(value);
  else if (name == "tone") tone(BUZZER_PIN, constrain(value, 100, 4000), 50);
  Serial.print(name);
  Serial.print("=");
  Serial.println(value);
}

void draw() {
  display.clearDisplay();
  display.setCursor(0, 0);
  display.print("Mode ");
  display.print(mode);
  display.fillRect(0, 40, map(angle, 0, 180, 0, 128), 8, SSD1306_WHITE);
  display.display();
}

void setup() {
  Serial.begin(9600);
  pinMode(BUTTON_PIN, INPUT_PULLUP);
  attachInterrupt(digitalPinToInterrupt(BUTTON_PIN), onButton, FALLING);
  arm.attach(SERVO_PIN);
  if (!display.begin(SSD1306_SWITCHCAPVCC, 0x3C)) for (;;);
  display.setTextColor(SSD1306_WHITE);
  Serial.println("ready");
}

void loop() {
  if (flags & FLAG_BUTTON) {
    flags &= ~FLAG_BUTTON;
    flags |= FLAG_REDRAW;
    mode = (mode + 1) % 3;
    note = 0;
    phase = 0;
    nextStep = micros();
    noTone(BUZZER_PIN);
    Serial.println(String("mode ") + mode + " after " + presses);
  }
  if (Serial.available() > 0) readCommand();
  switch (mode) {
    case 1:
      if (micros() >= nextStep) {
        noTone(BUZZER_PIN);
        tone(BUZZER_PIN, MELODY[note]);
        note = (note + 1) % MELODY_LENGTH;
        nextStep += NOTE_US;
      }
      break;
    case 2:
      if (micros() >= nextStep) {
        setAngle(180 - abs(180 - phase));
        phase = (phase + 20) % 360;
        nextStep += 20000;
      }
      break;
    default:
      break;
  }
  if (flags & FLAG_REDRAW) {
    flags &= ~FLAG_REDRAW;
    draw();
  }
  delay(1);
}
"""

const TABLES_H: String = """#pragma once
#define CELLS 64
#define WAIT_MS %d
#define BARS 16
#define MASK 0x3F
const byte WEIGHTS[4][4] = {{1, 2, 4, 8}, {16, 32, 64, 128}, {3, 6, 12, 24}, {48, 96, 192, 129}};
"""
## Per pass: 64 cells with bit operators and a switch, micros(), and a new picture with 16 bars and text.
## WAIT_MS is the wait between two passes in ms, see WORKLOADS.
const HEAVY: String = """#include <Wire.h>
#include <Adafruit_GFX.h>
#include <Adafruit_SSD1306.h>
#include <Servo.h>
#include "tables.h"

Adafruit_SSD1306 display(128, 64, &Wire, -1);
Servo arm;
byte cells[CELLS];
int bars[BARS];
int seed = 1;
int pass = 0;

void updateCells() {
  for (int i = 0; i < CELLS; i++) {
    int value = cells[i] ^ (seed >> (i & 7));
    switch (i & 3) {
      case 0: value += WEIGHTS[(i >> 2) & 3][i & 3]; break;
      case 1: value ^= WEIGHTS[(i >> 4) & 3][i & 3]; break;
      case 2: value = (value << 1) | ((value >> 7) & 1); break;
      default: value = ~value & 0xFF;
    }
    cells[i] = value;
    bars[i % BARS] = value & MASK;
  }
}

void draw() {
  display.clearDisplay();
  display.setCursor(0, 0);
  display.print(pass);
  for (int i = 0; i < BARS; i++) {
    int height = constrain(bars[i], 1, 50);
    display.fillRect(i * 8, 64 - height, 6, height, SSD1306_WHITE);
  }
  display.display();
}

void setup() {
  arm.attach(9);
  display.begin(SSD1306_SWITCHCAPVCC, 0x3C);
  display.setTextColor(SSD1306_WHITE);
}

void loop() {
  int start = micros();
  seed = (seed * 75 + 74) & 0xFFFF;
  updateCells();
  draw();
  arm.write(abs(90 - pass % 180) * 2);
  pass++;
  if (micros() - start < 1000) delay(WAIT_MS);
}
"""

var _failures: int = 0
var _checks: int = 0
var _ran: bool = false
var _registry := ComponentRegistry.new()
## Part -> TriangleMesh of everything it shows, in mm of the part.
var _shapes: Dictionary = {}
var _log := Log.new()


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

	func take() -> PackedStringArray:
		_mutex.lock()
		var taken: PackedStringArray = lines
		lines = PackedStringArray()
		_mutex.unlock()
		return taken


func _process(_delta: float) -> bool:
	if not _ran:
		_ran = true
		_run_all()
	return false


func _run_all() -> void:
	OS.add_logger(_log)
	_registry.load_from_directory()
	# Everything at once on one Uno
	await _test_console()
	_test_console_does_not_depend_on_steps()
	await _test_console_project()
	_test_error_in_the_tab()
	# Speed
	_benchmark_compiler()
	_benchmark_runtime()
	_benchmark_workshop()
	_benchmark_examples()
	# Files from before
	_test_logger()
	_test_all_examples()
	_test_legacy_v0_1()
	_test_legacy_v0_2()
	_test_legacy_v0_3()
	_test_legacy_v0_4()
	# The new examples
	_test_radar()
	await _test_synth()
	_test_wiring_check()
	_test_wiring()
	await _test_example_cards()
	_test_font_license()
	_remove_test_dir()

	for i: int in 3:
		await process_frame
	_equal(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0, "no orphan nodes")
	_equal(_log.take(), PackedStringArray(), "no warnings or errors in the whole run")
	OS.remove_logger(_log)
	if _failures == 0:
		print("=== MCU C++ & Library Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== MCU C++ & Library Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("  FAIL: %s" % label)


func _equal(actual: Variant, expected: Variant, label: String) -> void:
	_check(
		typeof(actual) == typeof(expected) and actual == expected,
		"%s: expected %s, got %s" % [label, var_to_str(expected), var_to_str(actual)]
	)


class Bench:
	extends RefCounted
	var root: Node3D
	var inter: WorkbenchInteraction
	var wm: WireManager
	var sim: CircuitSimulator
	var mcu: McuSimulation
	var cam: CameraRig
	var panel: CodeEditorPanel
	var next_x_mm: float = -420.0

	func add(component_id: String, code: String = "", tabs: Array = []) -> ComponentInstance:
		next_x_mm += 90.0
		var comp: ComponentInstance = inter.place_component_at_mm(component_id, next_x_mm, 0.0, 0)
		comp.set_firmware_code(code)
		comp.set_firmware_tabs(tabs)
		return comp

	func part(component_id: String) -> ComponentInstance:
		for comp: ComponentInstance in inter.get_placed_components():
			if comp.component_data.id == component_id:
				return comp
		return null

	func wire(a: ComponentInstance, pin_a: String, b: ComponentInstance, pin_b: String) -> WireInstance:
		return wm.add_wire(a, pin_a, b, pin_b)

	func run(on: bool = true) -> void:
		root.call("set_simulation_running", on)

	func step(sec: float) -> void:
		root.call("step_mcu_simulation", sec)

	func serial() -> String:
		return panel.get_serial_text()

	func send(text: String) -> void:
		panel.get_serial_input().text = text
		panel.submit_serial()

	func hz(buzzer: ComponentInstance) -> float:
		return float(sim.get_buzzer_state(buzzer.instance_id)["frequency_hz"]) if buzzer.is_buzzer_active() else 0.0

	## The left mouse button on the middle of the top of a part, seen from straight above.
	func click(comp: ComponentInstance) -> void:
		var top_mm: Vector3 = comp.get_position_mm() + Vector3(0.0, comp.component_data.dimensions_mm.y, 0.0)
		cam._target_yaw = 0.0
		cam.orbit_by_pixels(Vector2(0.0, 2000.0))
		cam._target_focus = Units.mm_vec(top_mm)
		cam._target_distance = Units.mm(160.0)
		cam.snap_orbit_to_target()
		var at: Vector2 = cam.get_camera().unproject_position(Units.mm_vec(top_mm))
		for pressed: bool in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
			ev.pressed = pressed
			ev.position = at
			ev.global_position = at
			root.get_viewport().push_input(ev, true)

	func close() -> void:
		root.get_parent().remove_child(root)
		root.free()


## Frames are switched off, so time only moves in step().
func _open_bench() -> Bench:
	var b := Bench.new()
	b.root = (load("res://scenes/workshop/workshop.tscn") as PackedScene).instantiate() as Node3D
	get_root().add_child(b.root)
	b.root.set_process(false)
	b.inter = b.root.call("get_interaction")
	b.wm = b.root.call("get_wire_manager")
	b.sim = b.root.call("get_simulator")
	b.mcu = b.root.call("get_mcu_simulation")
	b.cam = b.root.call("get_camera_rig")
	b.panel = (b.root.call("get_hud") as WorkshopHUD).get_code_editor_panel()
	return b


## New bodies are only found by a mouse ray after the physics server has seen them.
func _settle() -> void:
	for i: int in 3:
		await process_frame
	for i: int in 2:
		await physics_frame


func _remove_test_dir() -> void:
	if DirAccess.dir_exists_absolute(TEST_DIR):
		for file: String in DirAccess.get_files_at(TEST_DIR):
			DirAccess.remove_absolute(TEST_DIR.path_join(file))
		DirAccess.remove_absolute(TEST_DIR)


static func _example_path(stem: String) -> String:
	return ProjectSerializer.EXAMPLES_DIR.path_join(stem + ProjectSerializer.FILE_EXTENSION)


## Lit pixels of one row of the display.
static func _count_row(oled: ComponentInstance, y: int) -> int:
	return oled.get_oled_screen().get_frame().slice(y * 128, (y + 1) * 128).count(255)


func _check_healthy(b: Bench, tag: String) -> void:
	_check(b.sim.is_running() and not b.sim.has_short_circuit() and not b.sim.has_overcurrent(), tag + ": no faults")
	_check(not b.serial().contains("[ERROR]"), tag + ": no errors (%s)" % b.serial().right(200))
	for comp: ComponentInstance in b.inter.get_placed_components():
		if McuSimulation.has_sketch(comp):
			_check(b.mcu.is_board_running(comp.instance_id) and not b.mcu.get_runtime(comp.instance_id).has_error(),
				"%s: the sketch of %s runs" % [tag, comp.instance_id])


# ---------------------------------------------------------------------------
# Everything at once
# ---------------------------------------------------------------------------
func _open_console(code: String = CONSOLE, tab: String = MELODY_H) -> Bench:
	var b: Bench = _open_bench()
	var uno: ComponentInstance = b.add(UNO, code, [{ "name": "melody.h", "code": tab }])
	var button: ComponentInstance = b.add(BUTTON)
	var buzzer: ComponentInstance = b.add(BUZZER)
	var servo: ComponentInstance = b.add(SERVO)
	var oled: ComponentInstance = b.add(OLED)
	for link: Array in [
		["D2", button, "1A"], ["GND", button, "2A"], ["D8", buzzer, "POS"], ["GND_2", buzzer, "NEG"],
		["D9", servo, "PWM"], ["ICSP_5V", servo, "VCC"], ["ICSP_GND", servo, "GND"],
		["SDA", oled, "SDA"], ["SCL", oled, "SCL"], ["5V", oled, "VCC"], ["GND_3", oled, "GND"],
	]:
		_check(b.wire(uno, link[0], link[1], link[2]) != null, "wire %s" % link[0])
	return b


func _test_console() -> void:
	var b: Bench = _open_console()
	await _settle()
	await _check_console(b, "Console")
	b.close()


## Uses the button and the serial monitor like a person and looks at the buzzer, the servo and the display.
func _check_console(b: Bench, tag: String) -> void:
	var button: ComponentInstance = b.part(BUTTON)
	var buzzer: ComponentInstance = b.part(BUZZER)
	var servo: ComponentInstance = b.part(SERVO)
	var oled: ComponentInstance = b.part(OLED)
	b.run()
	b.step(0.05)
	_check_healthy(b, tag)
	_equal(b.serial(), "ready", tag + ": no interrupt at the start")
	_equal(b.hz(buzzer), 0.0, tag + ": silent")
	_equal(servo.get_servo_angle_deg(), 90.0, tag + ": the servo at 90°")
	_equal(_count_row(oled, 44), 64, tag + ": the bar for 90°")

	for case: Array in [["angle 45", 45.0, 32], ["angle 999", 180.0, 128], ["angle -20", 0.0, 0]]:
		b.send(case[0])
		b.step(0.01)
		_check(b.serial().ends_with(String(case[0]).replace(" ", "=")), "%s: %s is answered" % [tag, case[0]])
		_equal(servo.get_servo_angle_deg(), case[1], "%s: %s turns the servo" % [tag, case[0]])
		_equal(_count_row(oled, 44), case[2], "%s: %s draws the bar" % [tag, case[0]])
	b.send("tone 1000")
	b.step(0.01)
	_equal(b.hz(buzzer), 1000.0, tag + ": a tone from the serial monitor")
	b.step(0.06)
	_equal(b.hz(buzzer), 0.0, tag + ": it ends by itself")

	# The first click presses the button and starts the melody
	b.click(button)
	b.step(0.005)
	_check(b.serial().ends_with("mode 1 after 1"), tag + ": a click interrupts the sketch")
	var heard: Array = []
	for i: int in 5:
		heard.append(b.hz(buzzer))
		b.step(0.1)
	_equal(heard, [262.0, 330.0, 392.0, 523.0, 262.0], tag + ": the melody from melody.h")
	# Letting go is no falling edge
	b.click(button)
	b.step(0.02)
	_check(b.serial().ends_with("mode 1 after 1"), tag + ": letting go does nothing")
	b.click(button)
	b.step(0.005)
	_check(b.serial().ends_with("mode 2 after 2"), tag + ": the next press")
	_equal(b.hz(buzzer), 0.0, tag + ": noTone()")
	var angles: Dictionary = {}
	for i: int in 36:
		var angle: float = servo.get_servo_angle_deg()
		angles[angle] = true
		_equal(_count_row(oled, 44), int(angle) * 128 / 180, "%s: display and servo agree at %d°" % [tag, int(angle)])
		b.step(0.02)
	_check(angles.size() == 10 and angles.has(0.0) and angles.has(180.0), "%s: the whole sweep %s" % [tag, angles.keys()])
	_check_healthy(b, tag)
	b.run(false)


## The same 2 s in one step, in frames and in ms give the same output, display and pins.
func _test_console_does_not_depend_on_steps() -> void:
	var results: Array = []
	for step_ms: int in [1, 10, 2000]:
		var mcu := McuRuntime.new()
		_check(mcu.load_sketch(CONSOLE, _registry.get_component(UNO), { "melody.h": MELODY_H }), "loads: " + mcu.get_error())
		mcu.step(0.0)
		mcu.send_serial("angle 120\n")
		@warning_ignore("integer_division")
		for i: int in 2000 / step_ms:
			mcu.step(step_ms / 1000.0)
		results.append([mcu.get_micros(), mcu.take_serial_lines(), mcu.get_oled_frame(), mcu.get_pin_states()])
	_check(results[0] == results[1] and results[1] == results[2], "the result does not depend on the length of a step")


func _test_console_project() -> void:
	var b: Bench = _open_console()
	var wires: Array[WireInstance] = b.wm.get_wires()
	var saved: Dictionary = ProjectSerializer.save_project("console", b.inter.get_placed_components(), wires, TEST_DIR)
	_check(saved["ok"], "the console is saved")
	b.close()
	b = _open_bench()
	var loaded: Dictionary = b.root.call("load_project", saved["path"])
	_check(loaded["ok"], "and loaded %s" % loaded["error"])
	_equal(b.part(UNO).get_firmware_files(), { "melody.h": MELODY_H }, "with its tab")
	await _settle()
	await _check_console(b, "Loaded console")
	b.close()


func _test_error_in_the_tab() -> void:
	var b: Bench = _open_console(CONSOLE, MELODY_H.replace("NOTE_G4, NOTE_C5}", "NOTE_G4, NOTE_X}"))
	b.run()
	_check(b.serial().begins_with("[ERROR] melody.h, Line 6: "), "an error in melody.h names its line: " + b.serial())
	_equal([b.panel.get_error_row(), b.mcu.get_board_count()], [5, 0], "the line is marked and nothing runs")
	b.close()


# ---------------------------------------------------------------------------
# Speed
# ---------------------------------------------------------------------------
static func _median(values: Array[float]) -> float:
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	@warning_ignore("integer_division")
	return sorted[sorted.size() / 2]


## The median of the fastest third of the run. The limits use it, because the clock of the processor and other programs
## change the speed of the same work by a factor of two.
static func _best_median(values: Array[float]) -> float:
	@warning_ignore("integer_division")
	var part: int = values.size() / 3
	return minf(_median(values.slice(0, part)), minf(_median(values.slice(part, 2 * part)), _median(values.slice(2 * part))))


static func _percentile_95(values: Array[float]) -> float:
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	return sorted[int(sorted.size() * 0.95)]


func _load_heavy(mcu: Object, wait_ms: int) -> void:
	var loaded: bool = mcu.call("load_sketch", HEAVY, _registry.get_component(UNO), { "tables.h": TABLES_H % wait_ms })
	_check(loaded, "the heavy sketch compiles: %s" % mcu.call("get_error"))


func _benchmark_compiler() -> void:
	for case: Array in [["console + melody.h", CONSOLE, { "melody.h": MELODY_H }], ["heavy + tables.h", HEAVY, { "tables.h": TABLES_H % 16 }]]:
		var times: Array[float] = []
		var mcu := McuRuntime.new()
		for i: int in 21:
			var start: int = Time.get_ticks_usec()
			mcu.load_sketch(case[1], _registry.get_component(UNO), case[2])
			times.append((Time.get_ticks_usec() - start) / 1000.0)
		_equal(mcu.get_error(), "", case[0])
		var lines: int = String(case[1]).count("\n") + String(case[2].values()[0]).count("\n")
		print("BENCHMARK compile, %s (%d lines): median %.2f ms, first %.2f ms, slowest %.2f ms" % [
			case[0], lines, _median(times), times[0], times.max()])
		_check(_median(times) < COMPILE_LIMIT_MS, "%s compiles in %.2f ms" % [case[0], _median(times)])


## The interpreter with a counter in its main loop. The one of the game has none, because it would slow it down.
func _make_counting_runtime() -> Object:
	var source: String = (McuRuntime as GDScript).source_code
	var fetch: String = "\t\tvar op: int = ops[at]\n\t\t_ip += 1\n"
	_equal([source.count(fetch), source.count("class_name McuRuntime\n")], [1, 1], "the main loop of the interpreter is found")
	var script := GDScript.new()
	script.source_code = source.replace("class_name McuRuntime\n", "").replace(fetch, fetch + "\t\texecuted += 1\n") + "\n\nvar executed: int = 0\n"
	_equal(script.reload(), OK, "the counting interpreter compiles")
	return script.new()


## Instructions of the heavy sketch in this many frames. The number is the same on every computer.
func _count_heavy_instructions(wait_ms: int, frames: int) -> int:
	var counter: Object = _make_counting_runtime()
	_load_heavy(counter, wait_ms)
	counter.call("step", 0.0)
	counter.set("executed", 0)
	for i: int in frames:
		counter.call("step", FRAME_SEC)
	_equal(counter.call("get_error"), "", "the counted sketch")
	return counter.get("executed")


func _benchmark_runtime() -> void:
	for workload: String in WORKLOADS:
		var wait_ms: int = WORKLOADS[workload][0]
		var frames: int = WORKLOADS[workload][2]
		var instructions: int = _count_heavy_instructions(wait_ms, frames)
		_equal(_count_heavy_instructions(wait_ms, frames), instructions, workload + ": the same work every time")
		var mcu := McuRuntime.new()
		_load_heavy(mcu, wait_ms)
		mcu.step(0.0)
		var times: Array[float] = []
		for i: int in frames:
			var start: int = Time.get_ticks_usec()
			mcu.step(FRAME_SEC)
			times.append((Time.get_ticks_usec() - start) / 1000.0)
		_equal(mcu.get_error(), "", workload)
		_check(mcu.get_oled_frame().count(255) > 500, workload + ": it draws")
		var total_ms: float = times.reduce(func(sum: float, ms: float) -> float: return sum + ms, 0.0)
		_print_times("interpreter alone, " + workload, times)
		print("BENCHMARK   %d instructions per frame, %.2f million instructions per second" % [
			roundi(float(instructions) / frames), instructions / total_ms / 1000.0])
		_check(instructions > frames * 1000, workload + ": a lot of work")
		_check(_best_median(times) < WORKLOADS[workload][1], "%s: a frame of the interpreter takes %.2f ms" % [workload, _best_median(times)])


func _print_times(tag: String, times: Array[float]) -> void:
	print("BENCHMARK %s: median %.2f ms, 95%% %.2f ms, slowest %.2f ms per frame of 1/60 s" % [
		tag, _median(times), _percentile_95(times), times.max()])


## The same sketch in the workshop, with solving the circuit, moving the servo and drawing on the OLED.
func _benchmark_workshop() -> void:
	for workload: String in WORKLOADS:
		var frames: int = WORKLOADS[workload][2]
		var b: Bench = _open_console(HEAVY, "")
		b.part(UNO).set_firmware_tabs([{ "name": "tables.h", "code": TABLES_H % WORKLOADS[workload][0] }])
		b.run()
		b.step(0.1)
		var times: Array[float] = []
		for i: int in frames:
			var start: int = Time.get_ticks_usec()
			b.step(FRAME_SEC)
			times.append((Time.get_ticks_usec() - start) / 1000.0)
		_check_healthy(b, workload)
		_print_times("workshop, " + workload, times)
		_check(_best_median(times) < WORKLOADS[workload][1], "%s: a frame of the workshop takes %.2f ms" % [workload, _best_median(times)])
		# With the time limit of the app a sketch may fall behind, but it never takes the frame away
		var runtime: McuRuntime = b.mcu.get_runtime(b.part(UNO).instance_id)
		var before_us: int = runtime.get_micros()
		times.clear()
		for i: int in frames:
			var start: int = Time.get_ticks_usec()
			b.mcu.advance(FRAME_SEC, McuSimulation.FRAME_BUDGET_USEC)
			times.append((Time.get_ticks_usec() - start) / 1000.0)
		_print_times("workshop with the 4 ms limit of the app, " + workload, times)
		print("BENCHMARK   the sketch runs at %.0f%% of real time" % ((runtime.get_micros() - before_us) / (frames * FRAME_SEC * 10000.0)))
		_check(_best_median(times) < FRAME_BUDGET_MS * 0.5, "%s: a limited frame takes %.2f ms" % [workload, _best_median(times)])
		b.close()


## Whether the new examples keep up with real time inside the 4 ms per frame that the app gives to sketches.
func _benchmark_examples() -> void:
	const FRAMES: int = 240
	for stem: String in [RADAR, SYNTH]:
		var b: Bench = _open_bench()
		_check(b.root.call("load_project", _example_path(stem))["ok"], stem + " loads")
		b.run()
		var runtime: McuRuntime = b.mcu.get_runtime(b.part(UNO).instance_id)
		var times: Array[float] = []
		for i: int in FRAMES:
			var start: int = Time.get_ticks_usec()
			b.mcu.advance(FRAME_SEC, McuSimulation.FRAME_BUDGET_USEC)
			times.append((Time.get_ticks_usec() - start) / 1000.0)
		_print_times("workshop with the 4 ms limit of the app, " + stem, times)
		print("BENCHMARK   the sketch runs at %.0f%% of real time" % (runtime.get_micros() / (FRAMES * FRAME_SEC * 10000.0)))
		_check_healthy(b, stem)
		b.close()


# ---------------------------------------------------------------------------
# Files from before
# ---------------------------------------------------------------------------
func _test_logger() -> void:
	_equal(_log.take(), PackedStringArray(), "no warnings so far")
	push_warning("test_mcu_cpp_and_libraries: this warning is a test")
	_equal(_log.take().size(), 1, "a warning would be noticed")


## Loads a file, which must not cause a single message, and starts it.
func _open_project(tag: String, path: String) -> Bench:
	var valid: Dictionary = ProjectSerializer.load_project_file(path, _registry)
	_check(valid["ok"], "%s: valid (%s)" % [tag, valid["error"]])
	var b: Bench = _open_bench()
	var loaded: Dictionary = b.root.call("load_project", path)
	_check(loaded["ok"], "%s: loads (%s)" % [tag, loaded["error"]])
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_equal([b.inter.get_placed_components().size(), b.wm.get_wire_count()],
		[(file["components"] as Array).size(), (file["wires"] as Array).size()], tag + ": all parts and wires")
	_check(not (b.root.call("get_circuit_graph") as CircuitGraph).has_short_circuit(), tag + ": no short while editing")
	b.run()
	b.step(0.5)
	_check_healthy(b, tag)
	_equal(_log.take(), PackedStringArray(), tag + ": no warnings")
	return b


func _test_all_examples() -> void:
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_equal(examples.size(), EXAMPLE_COUNT, "built-in examples")
	_equal(DirAccess.get_files_at(ProjectSerializer.EXAMPLES_DIR).size(), EXAMPLE_COUNT, "every file is a valid example")
	for i: int in examples.size():
		var tag: String = examples[i]["file_name"]
		_check(tag.begins_with("%02d_" % (i + 1)), tag + ": is number %d" % (i + 1))
		var b: Bench = _open_project(tag, examples[i]["path"])
		var led: ComponentInstance = b.part(LED)
		match i:
			0:
				_check(b.part(OLED).get_oled_screen().get_frame().count(255) > 50, tag + ": draws its eyes")
			1:
				b.inter.set_wiper_position(b.part(POT), 0.0)
				b.step(0.1)
				var at_start: bool = led.is_led_lit()
				b.inter.set_wiper_position(b.part(POT), 1.0)
				b.step(0.1)
				_check(at_start != led.is_led_lit(), tag + ": the knob dims the LED")
			2:
				_check(not led.is_led_lit(), tag + ": dark")
				b.inter.interactive_component_clicked.emit(b.part(BUTTON))
				_check(led.is_led_lit(), tag + ": the button lights the LED")
			3:
				b.inter.set_distance_cm(b.part(SONAR), 50.0)
				b.step(2.0)
				_equal(b.part(SERVO).get_servo_angle_deg(), 90.0, tag + ": the gauge at 50 cm")
			4, 5:
				var lit: Dictionary = {}
				for frame: int in 180:
					b.step(FRAME_SEC)
					lit[led.is_led_lit()] = true
				_equal(lit.size(), 2, tag + ": the LED goes on and off")
				_check(b.part(NANO).is_mounted(), tag + ": the Nano is on its board")
		_equal(_log.take(), PackedStringArray(), tag + ": no warnings while it runs")
		b.close()


static func _entry(component_id: String, x_mm: float, z_mm: float, extra: Dictionary = {}) -> Dictionary:
	var entry: Dictionary = {
		"instance_id": component_id + "_1", "component_id": component_id,
		"pos_mm": [x_mm, WorkbenchBuilder.ESD_MAT_TOP_Y_MM, z_mm], "rot_y_deg": 0.0,
	}
	entry.merge(extra)
	return entry


## Writes a file with the fields of an old version and opens it. A wire is [part, pin, part, pin].
func _open_legacy(tag: String, parts: Array, links: Array, bends_mm: Array = []) -> Bench:
	var wires: Array = []
	for link: Array in links:
		wires.append({
			"from_instance_id": link[0] + "_1", "from_pin_id": link[1], "to_instance_id": link[2] + "_1",
			"to_pin_id": link[3], "color": "#f0c419",
		})
	if not bends_mm.is_empty():
		wires[0]["bends_mm"] = bends_mm
	var text: String = JSON.stringify({
		"schema_version": 1, "project_name": tag, "saved_at": "2026-12-16T12:00:00", "components": parts, "wires": wires,
	}, "\t")
	for field: String in NEW_FIELDS:
		_check(not text.contains("\"%s\"" % field), "%s: the file has no %s" % [tag, field])
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	var path: String = TEST_DIR.path_join(tag + ProjectSerializer.FILE_EXTENSION)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	var b: Bench = _open_project(tag, path)
	for comp: ComponentInstance in b.inter.get_placed_components():
		_check(not comp.is_mounted(), "%s: %s is a free part" % [tag, comp.instance_id])
		if comp.is_mcu_board():
			_check((comp.get_behavior() as McuBoardBehavior).is_usb_powered and comp.get_firmware_tabs().is_empty(),
				"%s: %s is on USB and has one tab" % [tag, comp.instance_id])
	# Saved again, it still has none of the new fields and the same contents
	var again: Dictionary = JSON.parse_string(JSON.stringify(
		ProjectSerializer.serialize_state(tag, b.inter.get_placed_components(), b.wm.get_wires())))
	var before: Dictionary = JSON.parse_string(text)
	for list_name: String in ["components", "wires"]:
		_equal(again[list_name], before[list_name], "%s: %s are the same when saved again" % [tag, list_name])
	return b


## Parts and wires only.
func _test_legacy_v0_1() -> void:
	var b: Bench = _open_legacy("v0_1", [_entry(SUPPLY, -80.0, 0.0), _entry(R220, 0.0, 0.0), _entry(LED, 60.0, 0.0)],
		[[SUPPLY, "5V", R220, "LEAD_A"], [R220, "LEAD_B", LED, "A"], [LED, "K", SUPPLY, "GND"]])
	_check(b.part(LED).is_led_lit(), "v0_1: the LED is lit")
	_check(absf(float(b.sim.get_led_state(LED + "_1")["current_a"]) - 3.0 / 220.0) < 0.0005, "v0_1: through 220 Ω")
	b.close()


## A knob and the first sketches.
func _test_legacy_v0_2() -> void:
	var sketch: String = ("void setup() { pinMode(4, OUTPUT); Serial.begin(115200); }\n"
		+ "void loop() { int v = analogRead(34); analogWrite(4, map(v, 0, 4095, 0, 255)); Serial.println(v); delay(100); }\n")
	var b: Bench = _open_legacy("v0_2", [
		_entry(WROOM, -80.0, 0.0, { "firmware_code": sketch }), _entry(POT, 0.0, 0.0, { "wiper_position": 0.25 }),
		_entry(R220, 50.0, 0.0), _entry(LED, 90.0, 0.0),
	], [
		[WROOM, "3V3", POT, "PIN_1"], [WROOM, _pin(WROOM, "GPIO34"), POT, "WIPER"], [WROOM, "GND_1", POT, "PIN_3"],
		[WROOM, _pin(WROOM, "GPIO4"), R220, "LEAD_A"], [R220, "LEAD_B", LED, "A"], [LED, "K", WROOM, "GND_1"],
	])
	var reading: int = int(b.serial().get_slice("\n", b.serial().count("\n")))
	_check(absi(reading - 3071) <= 2, "v0_2: the sketch reads the knob (%d)" % reading)
	_check(b.part(LED).is_led_lit(), "v0_2: and dims the LED")
	b.close()


## Solder, sensors and a Blue Pill, whose jumpers were not there yet.
func _test_legacy_v0_3() -> void:
	var sketch: String = ("void setup() {}\nvoid loop() { Serial.println(String(ds18b20.readTempC(PA1)) + \" \" "
		+ "+ String(hcsr04.readCm(PA2, PA3))); servo.write(PA8, 30); delay(100); }\n")
	var b: Bench = _open_legacy("v0_3", [
		_entry(STM32, -120.0, 0.0, { "firmware_code": sketch }), _entry(THERMO, -60.0, 60.0, { "temperature_c": 36.5 }),
		_entry(SONAR, 0.0, 60.0, { "distance_cm": 123.4 }), _entry(SERVO, 60.0, 60.0), _entry(SUPPLY, 60.0, -60.0),
		_entry(PERFBOARD, 0.0, -40.0, { "solder_pads": ["A1", "A2", "A3"], "solder_bridges": [["A1", "A2"], ["A2", "A3"]] }),
	], [
		[SUPPLY, "GND", PERFBOARD, "A1"], [PERFBOARD, "A3", SERVO, "GND"], [SUPPLY, "5V", SERVO, "VCC"],
		[STM32, _pin(STM32, "PA8"), SERVO, "PWM"],
		[STM32, "3V3", THERMO, "VCC"], [STM32, _pin(STM32, "GND"), THERMO, "GND"], [STM32, _pin(STM32, "PA1"), THERMO, "DQ"],
		[STM32, "3V3", SONAR, "VCC"], [STM32, _pin(STM32, "GND"), SONAR, "GND"],
		[STM32, _pin(STM32, "PA2"), SONAR, "TRIG"], [STM32, _pin(STM32, "PA3"), SONAR, "ECHO"],
	])
	_check(b.serial().contains("36.50 123.40"), "v0_3: both sensors are read: " + b.serial().left(80))
	_check(not b.mcu.is_board_in_bootloader(STM32 + "_1"), "v0_3: the jumpers are on 0")
	_equal(b.part(SERVO).get_servo_angle_deg(), 30.0, "v0_3: the servo has GND through solder")
	b.close()


## Resistor values, the toggle switch and bends.
func _test_legacy_v0_4() -> void:
	var b: Bench = _open_legacy("v0_4", [
		_entry(NANO, -80.0, 0.0, { "firmware_code": "void setup() { pinMode(9, OUTPUT); digitalWrite(9, HIGH); }\nvoid loop() { delay(10); }\n" }),
		_entry(SWITCH, -20.0, 0.0, { "switch_on": true }), _entry(R220, 30.0, 0.0, { "resistance_ohm": 1000.0 }), _entry(LED, 80.0, 0.0),
	], [[NANO, "D9", SWITCH, "1"], [SWITCH, "2", R220, "LEAD_A"], [R220, "LEAD_B", LED, "A"], [LED, "K", NANO, "GND"]],
		[[-50.0, 790.0, 10.0]])
	_check(absf(float(b.sim.get_led_state(LED + "_1")["current_a"]) - 0.003) < 0.0002, "v0_4: the LED through 1 kΩ")
	b.inter.interactive_component_clicked.emit(b.part(SWITCH))
	_check(not b.part(LED).is_led_lit(), "v0_4: the switch cuts it")
	b.close()


## Full ID of the pin with this name or one that starts with it, for example GPIO4 -> GPIO4_ADC.
func _pin(component_id: String, pin_name: String) -> String:
	var fallback: String = ""
	for pin: Dictionary in _registry.get_component(component_id).pins:
		if pin["id"] == pin_name:
			return pin_name
		if fallback.is_empty() and String(pin["id"]).begins_with(pin_name + "_"):
			fallback = pin["id"]
	return fallback


# ---------------------------------------------------------------------------
# The new examples
# ---------------------------------------------------------------------------
func _test_radar() -> void:
	var b: Bench = _open_project("Radar", _example_path(RADAR))
	var servo: ComponentInstance = b.part(SERVO)
	var sonar: ComponentInstance = b.part(SONAR)
	var buzzer: ComponentInstance = b.part(BUZZER)
	var screen: OledScreen = b.part(OLED).get_oled_screen()
	for part: ComponentInstance in [sonar, buzzer]:
		_check(part.is_mounted(), "Radar: %s is on the breadboard" % part.instance_id)
	# distance -> beeps
	var highest: Array[float] = []
	for case: Array in [[15.0, true], [5.0, true], [45.0, false], [300.0, false]]:
		b.inter.set_distance_cm(sonar, case[0])
		b.step(0.1)
		var angles: Dictionary = {}
		var pictures: Dictionary = {}
		var tones: Array[float] = []
		var silent: int = 0
		for i: int in 200: # 4 s, more than a sweep there and back
			b.step(0.02)
			angles[servo.get_servo_angle_deg()] = true
			pictures[screen.get_frame()] = true
			if b.hz(buzzer) > 0.0:
				tones.append(b.hz(buzzer))
			else:
				silent += 1
		var tag: String = "Radar at %.0f cm" % case[0]
		_equal([angles.size(), angles.has(0.0), angles.has(180.0)], [37, true, true], tag + ": the servo sweeps from 0 to 180°")
		_check(pictures.size() >= 37, "%s: the picture moves (%d)" % [tag, pictures.size()])
		_equal(not tones.is_empty(), case[1], tag + ": it beeps only when something is close")
		_check(silent > 20, tag + ": in short beeps")
		if case[1]:
			highest.append(tones.max())
		_check_healthy(b, tag)
	_check(highest[1] > highest[0], "Radar: closer is higher %s" % [highest])
	_check(b.serial().contains("Sweep done, distance: 15"), "Radar: reports on the serial monitor")
	# Without an echo there are three rings and the line. With one there is an arc of dots, too.
	var empty: int = screen.get_frame().count(255)
	b.inter.set_distance_cm(sonar, 30.0)
	b.step(4.0)
	_check(screen.get_frame().count(255) > empty + 60, "Radar: the echoes are drawn")
	b.close()


func _test_synth() -> void:
	var b: Bench = _open_project("Synth", _example_path(SYNTH))
	var button: ComponentInstance = b.part(BUTTON)
	var buzzer: ComponentInstance = b.part(BUZZER)
	_equal(b.part(UNO).get_firmware_files().keys(), ["notes.h"], "Synth: the songs are in a tab")
	_check(button.is_mounted() and buzzer.is_mounted(), "Synth: both parts are on the breadboard")
	await _settle()
	b.run(false)
	b.run()
	# A note is an eighth of 250 ms, times its length, and sounds for 9/10 of it
	_equal(_hear(b, buzzer, 6, 0.5), [330.0, 330.0, 349.0, 392.0, 392.0, 349.0], "Synth: Ode to Joy")
	b.send("s 2")
	b.step(0.5)
	_equal(_hear(b, buzzer, 7, 0.5), [262.0, 262.0, 392.0, 392.0, 440.0, 440.0, 392.0], "Synth: Twinkle, Twinkle")
	b.send("t 240")
	b.step(1.0)
	_check(b.serial().contains("Song 2") and b.serial().contains("Tempo 240"), "Synth: the commands are answered")
	b.send("t 9999")
	b.step(0.01)
	_check(b.serial().ends_with("Tempo 400"), "Synth: the tempo has a limit")

	b.click(button)
	b.step(0.002)
	_check(b.serial().ends_with("Paused"), "Synth: a click pauses at once")
	b.step(1.0)
	_equal(b.hz(buzzer), 0.0, "Synth: silence")
	b.send("n 880")
	b.step(0.01)
	_equal(b.hz(buzzer), 880.0, "Synth: a single note while paused")
	b.step(0.4)
	_equal(b.hz(buzzer), 0.0, "Synth: it ends")
	b.click(button)
	b.step(0.1)
	_check(b.serial().ends_with("Note 880"), "Synth: letting go does nothing")
	b.click(button)
	b.step(0.01)
	_check(b.serial().ends_with("Playing") and b.hz(buzzer) > 0.0, "Synth: the next click goes on")
	b.send("p")
	b.step(0.01)
	_check(b.serial().ends_with("Paused"), "Synth: p pauses, too")
	b.send("?")
	b.step(0.01)
	_check(b.serial().ends_with("? = help"), "Synth: help")
	_check_healthy(b, "Synth")
	b.close()
	_equal(_log.take(), PackedStringArray(), "Synth: no warnings")


func _hear(b: Bench, buzzer: ComponentInstance, count: int, note_sec: float) -> Array:
	var heard: Array = []
	b.step(0.01)
	for i: int in count:
		heard.append(b.hz(buzzer))
		b.step(note_sec)
	return heard


# ---------------------------------------------------------------------------
# Wiring
# ---------------------------------------------------------------------------
## Whether anything that the part shows is on this line, in mm of the bench.
func _is_hit(part: ComponentInstance, from_mm: Vector3, to_mm: Vector3) -> bool:
	# In mm of the part, because model files can have units that are too large for the epsilon of TriangleMesh
	if not _shapes.has(part):
		var faces := PackedVector3Array()
		for node: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
			if node.mesh != null and node.is_visible_in_tree():
				var to_part: Transform3D = part.global_transform.affine_inverse() * node.global_transform
				for point: Vector3 in to_part * node.mesh.get_faces():
					faces.append(Units.to_mm_v3(point))
		var shape := TriangleMesh.new()
		shape.create_from_faces(faces)
		_shapes[part] = shape
	var inverse: Transform3D = part.global_transform.affine_inverse()
	return not (_shapes[part] as TriangleMesh).intersect_segment(
		Units.to_mm_v3(inverse * Units.mm_vec(from_mm)), Units.to_mm_v3(inverse * Units.mm_vec(to_mm))).is_empty()


static func _get_name(wire: WireInstance) -> String:
	var data: WireData = wire.wire_data
	return "%s %s - %s %s" % [data.component_a_id, data.pin_a_id, data.component_b_id, data.pin_b_id]


## Where wires and their connectors go through parts or through each other.
func _find_collisions(b: Bench) -> PackedStringArray:
	var found: PackedStringArray = []
	var wires: Array[WireInstance] = b.wm.get_wires()
	for i: int in wires.size():
		var path: PackedVector3Array = wires[i].get_path_mm()
		for part: ComponentInstance in b.inter.get_placed_components():
			if _runs_through(part, path):
				found.append("%s runs through %s" % [_get_name(wires[i]), part.instance_id])
			for sleeve: MeshInstance3D in wires[i].get_sleeves():
				if _is_sleeve_in(part, sleeve):
					found.append("a connector of %s is in %s" % [_get_name(wires[i]), part.instance_id])
		for k: int in range(i + 1, wires.size()):
			if _get_distance_mm(path, wires[k].get_path_mm()) < 2.0 * WireData.DEFAULT_RADIUS_MM:
				found.append("%s touches %s" % [_get_name(wires[i]), _get_name(wires[k])])
	return found


## Six lines on the surface of the wire, from connector to connector.
func _runs_through(part: ComponentInstance, path: PackedVector3Array) -> bool:
	for i: int in range(2, path.size() - 1):
		var along: Vector3 = path[i - 1].direction_to(path[i])
		var side: Vector3 = along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		for turn: int in 6:
			var offset: Vector3 = side.rotated(along, TAU * turn / 6.0) * WireData.DEFAULT_RADIUS_MM
			if _is_hit(part, path[i - 1] + offset, path[i] + offset):
				return true
	return false


## Vertical lines through the housing, above the tip that belongs into the hole.
func _is_sleeve_in(part: ComponentInstance, sleeve: MeshInstance3D) -> bool:
	# Up to here a male pin may stand inside of its socket
	const FOOT_MM: float = 1.6
	const INSET_MM: float = 0.05
	var box: AABB = sleeve.global_transform * sleeve.get_aabb()
	var from_mm: Vector3 = Units.to_mm_v3(box.position)
	var to_mm: Vector3 = Units.to_mm_v3(box.end)
	from_mm.y = to_mm.y - WireInstance.SLEEVE_SIZE_MM.y + FOOT_MM
	for x: int in 5:
		for z: int in 5:
			var at := Vector3(
				lerpf(from_mm.x + INSET_MM, to_mm.x - INSET_MM, x / 4.0), from_mm.y, lerpf(from_mm.z + INSET_MM, to_mm.z - INSET_MM, z / 4.0))
			if _is_hit(part, at, Vector3(at.x, to_mm.y, at.z)):
				return true
	return false


static func _get_distance_mm(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var shortest: float = INF
	for i: int in range(1, a.size()):
		for k: int in range(1, b.size()):
			var points: PackedVector3Array = Geometry3D.get_closest_points_between_segments(a[i - 1], a[i], b[k - 1], b[k])
			shortest = minf(shortest, points[0].distance_to(points[1]))
	return shortest


## Shows that the check of the next test sees all three kinds of collisions.
func _test_wiring_check() -> void:
	var b: Bench = _open_bench()
	var left: ComponentInstance = b.inter.place_component_at_mm(BREADBOARD, 0.0, 0.0)
	var servo: ComponentInstance = b.inter.place_component_at_mm(SERVO, 0.0, 60.0)
	var right: ComponentInstance = b.inter.place_component_at_mm(BREADBOARD, 0.0, 120.0)
	_equal(_find_collisions(b), PackedStringArray(), "nothing without wires")
	var wire: WireInstance = b.wire(left, "A32", right, "J32")
	b.wm.set_wire_bends_mm(wire, PackedVector3Array([Vector3(0.0, 768.0, 40.0), Vector3(0.0, 768.0, 80.0)]))
	_equal(_find_collisions(b), PackedStringArray(["%s runs through %s" % [_get_name(wire), servo.instance_id]]), "a wire through the servo")
	b.wm.clear_all_wires()
	b.wire(left, "A10", left, "A20")
	b.wire(left, "A15", left, "E15")
	_equal(_find_collisions(b).size(), 0, "a small arch below a large one")
	b.wm.clear_all_wires()
	b.wire(left, "C10", left, "C20")
	b.wire(left, "A15", left, "E15").set_bends_mm(PackedVector3Array([Vector3(-43.2, 775.0, 14.0), Vector3(-43.2, 775.0, 4.0)]))
	b.wm.get_wires()[0].set_bends_mm(PackedVector3Array([Vector3(-55.0, 775.0, 9.1), Vector3(-31.0, 775.0, 9.1)]))
	_equal(_find_collisions(b).size(), 1, "two wires that cross at the same height")
	b.wm.clear_all_wires()
	var button: ComponentInstance = b.inter.place_component_at_mm(BUTTON, 200.0, 0.0)
	b.wire(button, "1A", left, "A5")
	_check(Array(_find_collisions(b)).any(func(line: String) -> bool: return line.begins_with("a connector")),
		"a connector in the body of a button")
	b.close()
	_shapes.clear()


func _test_wiring() -> void:
	for stem: String in [RADAR, SYNTH]:
		var b: Bench = _open_bench()
		_check(b.root.call("load_project", _example_path(stem))["ok"], stem + " loads")
		_equal(_find_collisions(b), PackedStringArray(), stem + ": clean wiring")
		var used: Dictionary = {}
		for wire: WireInstance in b.wm.get_wires():
			for end: String in [wire.wire_data.component_a_id + wire.wire_data.pin_a_id, wire.wire_data.component_b_id + wire.wire_data.pin_b_id]:
				_check(not used.has(end), "%s: one wire on %s" % [stem, end])
				used[end] = true
		if stem == RADAR:
			# The horn passes above the wires of its own servo
			for angle: float in [0.0, 45.0, 90.0, 135.0, 180.0]:
				b.part(SERVO).set_servo_angle_deg(angle)
				_shapes.clear()
				_equal(_find_collisions(b), PackedStringArray(), "%s: with the horn at %.0f°" % [stem, angle])
		b.close()
		_shapes.clear()


# ---------------------------------------------------------------------------
# Open Project and credits
# ---------------------------------------------------------------------------
func _test_example_cards() -> void:
	for i: int in 12:
		_check(ProjectSerializer.save_project("saved_%02d" % i, [], [], TEST_DIR)["ok"], "a project is saved")
	var menu: Control = (load("res://scenes/main/main_menu.tscn") as PackedScene).instantiate() as Control
	get_root().add_child(menu)
	var panel: OpenProjectPanel = menu.call("get_open_project_panel")
	panel.set_projects_dir(TEST_DIR)
	panel.open()
	for i: int in 5:
		await process_frame
	_equal(panel.get_example_count(), EXAMPLE_COUNT, "all examples are listed")
	var dialog: Rect2 = (panel.get_node("Center/Panel") as Control).get_global_rect()
	_check(get_root().get_visible_rect().encloses(dialog), "the dialog fits the window (%s)" % dialog)
	var examples := panel.find_child("ExampleScroll", true, false) as ScrollContainer
	var bottom: float = -INF
	for i: int in EXAMPLE_COUNT:
		var item := panel.find_child("ExampleItemButton_%d" % i, true, false) as Button
		var load_button := panel.find_child("LoadExampleButton_%d" % i, true, false) as Button
		examples.ensure_control_visible(load_button)
		await process_frame
		await process_frame
		for button: Button in [item, load_button]:
			_check(dialog.encloses(button.get_global_rect()), "card %d is inside the dialog" % i)
			var text_px: float = button.get_theme_font("font").get_string_size(
				button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
			_check(text_px <= button.size.x, "card %d shows its whole text" % i)
		_check(examples.get_global_rect().encloses(load_button.get_global_rect()), "card %d can be scrolled into view" % i)
		_check(load_button.position.y >= bottom, "card %d is below the one before" % i)
		bottom = load_button.get_rect().end.y
	# The list of saved projects scrolls to its last row and stays inside of its frame
	var scroll := panel.find_child("ProjectScroll", true, false) as ScrollContainer
	var last := panel.find_child("ProjectItemButton_%d" % (panel.get_project_count() - 1), true, false) as Button
	_check(not scroll.get_global_rect().encloses(last.get_global_rect()), "the last saved project needs scrolling")
	scroll.scroll_vertical = 100000
	await process_frame
	await process_frame
	_check(scroll.get_global_rect().encloses(last.get_global_rect()), "scrolling brings it in")
	_check(scroll.clip_contents and scroll.get_h_scroll_bar().visible == false, "rows do not stick out")
	get_root().remove_child(menu)
	menu.free()


## The license of the display font has to come with its text, not only as a link.
func _test_font_license() -> void:
	var credits: String = FileAccess.get_file_as_string("res://CREDITS.md")
	for part: String in ["Copyright (c) 2012 Adafruit Industries", "Redistributions of source code must retain",
			"Redistributions in binary form must reproduce", "THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS"]:
		_check(credits.contains(part), "CREDITS.md: " + part)
