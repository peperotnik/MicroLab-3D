extends SceneTree
## Gadget Pack & examples, end to end: the catalog of 36 parts, the six new parts together with the rest of the app, the
## .stl files of the joystick console, all 14 built-in examples with their live controls, files of earlier releases, the cost of one
## bench with everything on it, and the fit of the lists and panels in the window.
## Run: godot --headless --path . --script res://tests/test_gadgets_and_examples.gd
## It measures time, so run it alone. Exit code 0 = all passed, 1 = failure. With `-- _test_name`, only that part is run.

const VERSION: String = "0.9.0"
const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const MENU_SCENE: String = "res://scenes/main/main_menu.tscn"
const SIZES: Array[Vector2i] = [Vector2i(1600, 900), Vector2i(1920, 1080)]
const JOYSTICK: String = "joystick_ky023"
const LDR: String = "sensor_ldr"
const PIR: String = "sensor_pir_hc_sr501"
const MOTOR: String = "motor_dc_3_6v"
const STRIP: String = "ws2812b_strip_8"
const DIGIT: String = "display_7seg_1digit"
const NEW_PARTS: PackedStringArray = [JOYSTICK, LDR, PIR, MOTOR, STRIP, DIGIT]
## Their pins are the holes of a grid, which have no colliders of their own.
const GRIDS: PackedStringArray = ["breadboard_830", "perfboard_50x70"]
const OLED: String = "oled_ssd1306_096"
const PSU: String = "power_supply_bench"
const MOSFET: String = "mosfet_n_irlz44n"
const RESISTOR: String = "resistor_220"
const BIG_RESISTOR: String = "resistor_10k"
const BREADBOARD: String = "breadboard_830"
const PERFBOARD: String = "perfboard_50x70"
const BUTTON: String = "button_tactile_6mm"
const UNO: String = "arduino_uno"
const WROOM: String = "esp32_wroom_32"
const C3: String = "esp32_c3_supermini"
const CONSOLE: String = "11_mini_console_joystick_oled"
const FAN: String = "12_smart_fan_thermostat"
const ALARM: String = "13_night_motion_alarm"
const INDICATOR: String = "14_ws2812b_7seg_indicator"
const NEW_EXAMPLES: PackedStringArray = [CONSOLE, FAN, ALARM, INDICATOR]
const SAVES: String = "res://tests/fixtures/saves/"
## Files as other releases wrote them, beside the six in SAVES.
const OTHER_SAVES: PackedStringArray = [
	"res://tests/fixtures/flat_gadget.microlab.json", "res://tests/fixtures/v0_7_0_semiconductor_bench.microlab.json",
	"res://tests/fixtures/v0_8_0_lab_bench.microlab.json",
]
const V: StringName = LabSupplyBehavior.VOLTAGE
const LIMIT: StringName = LabSupplyBehavior.CURRENT_LIMIT
const OUT: StringName = LabSupplyBehavior.OUTPUT
const LIGHT: StringName = LdrBehavior.LIGHT
const PULSE_SEC: float = 3.0
const NEOPIXEL: String = "#include <Adafruit_NeoPixel.h>\n"
## Every text that the Gadget Pack shows outside of a part's own specs, as it is written in the code and the data.
const NEW_TEXTS: PackedStringArray = [
	"Speed", "Direction", "Current", "STOP", "CW", "CCW", "%d RPM", "%.0f mA · %.2f V", "X", "Y", "SW", "Pressed", "Released",
	"Center", "Press SW", "Let go of the stick", "Press the stick down, and click again to release it", "Drag to tilt the stick",
	"Motion", "MOTION DETECTED", "IDLE", "Trigger Motion", "Hold Motion", "Something moves once. Clicking the lens does the same.",
	"Something goes on moving until you switch this off", "Start the simulation (P) to use this", "Light Level",
	"0% = dark, 50% = room light, 100% = bright (adjustable while simulating)", "Adjust Light Level", "Click the lens to trigger motion",
	"Joystick + OLED Game", "WS2812B Rainbow", "LDR + PIR Alarm", "7-Segment Counter",
	"Joystick", "OLED", "Enclosure", "Motor", "PWM", "Relay", "Sensors", "WS2812B", "7-Segment",
]
const MARK: String = "§"
## A language that no real translation of the app uses.
const PSEUDO_LOCALE: String = "eo"
## What _get_pace_usec() takes on the PC of the project at full speed, as in test_oscilloscope_and_psu.
const FULL_PACE_USEC: float = 21.5
## Half of a frame at 60 FPS for the sketch, the circuit and the parts. The rest is for drawing the 3D picture.
const FRAME_BUDGET_USEC: float = 8000.0
const WHOLE_FRAME_USEC: float = 16667.0

var _work_dir: String = "user://test_gadgets_and_examples_%d" % OS.get_process_id()
var _settings_path: String = _work_dir + ".cfg"
var _checks: int = 0
var _failures: int = 0
var _started: bool = false
var _log := Log.new()
var _settings: Node
var _registry: ComponentRegistry
var _workshop: Node3D
var _hud: WorkshopHUD
var _inter: WorkbenchInteraction
var _wires: WireManager
var _sim: CircuitSimulator
var _serial: PackedStringArray = []
var _next: int = 0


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
	_settings = root.get_node("Settings")
	var old_config: String = _settings.config_path
	var old_scale_size: Vector2i = root.content_scale_size
	_settings.config_path = _settings_path
	_settings.reset_defaults()
	_registry = ComponentRegistry.new()
	_registry.load_from_directory()
	DirAccess.make_dir_recursive_absolute(_work_dir)
	for test: Callable in [
		_test_release, _test_catalog, _test_translations, _test_brand_names,
		_test_console, _test_console_stl, _test_light_instruments, _test_motion_instruments, _test_motor_drive, _test_strip,
		_test_digit, _test_examples, _test_old_saves, _test_cost, _test_layout_fit,
	]:
		if OS.get_cmdline_user_args().is_empty() or OS.get_cmdline_user_args().has(String(test.get_method())):
			var from: int = Time.get_ticks_msec()
			await test.call()
			UiSpring.animate_headless = false
			_close_workshop()
			print("  %s: %d ms" % [test.get_method(), Time.get_ticks_msec() - from])
	for file: String in DirAccess.get_files_at(_work_dir):
		DirAccess.remove_absolute(_work_dir.path_join(file))
	DirAccess.remove_absolute(_work_dir)
	DirAccess.remove_absolute(_settings_path)
	_settings.config_path = old_config
	root.content_scale_size = old_scale_size
	await _frames(5)
	_check_eq("No orphan nodes", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	_check_eq("No tweens left", get_processed_tweens().size(), 0)
	_check_eq("No warnings or errors", _log.lines, PackedStringArray())
	OS.remove_logger(_log)
	if _failures == 0:
		print("=== Gadget Pack & Examples Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Gadget Pack & Examples Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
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


func _check_near(label: String, actual: float, expected: float, tolerance: float) -> void:
	_check("%s: %f, expected %f ± %f" % [label, actual, expected, tolerance], absf(actual - expected) <= tolerance)


func _frames(count: int = 3) -> void:
	for i: int in count:
		await process_frame


static func _get_path(stem: String) -> String:
	return ProjectSerializer.EXAMPLES_DIR.path_join(stem + ProjectSerializer.FILE_EXTENSION)


func _set_size(size: Vector2i) -> void:
	root.content_scale_size = size
	root.size = size


func _open_workshop(size: Vector2i = SIZES[0], path: String = "") -> void:
	_close_workshop()
	_set_size(size)
	if not path.is_empty():
		ProjectSerializer.request_open_project(path)
	_workshop = (load(WORKSHOP_SCENE) as PackedScene).instantiate()
	root.add_child(_workshop)
	# Simulated time only passes in _step()
	_workshop.set_process(false)
	_workshop.set_projects_dir(_work_dir)
	_hud = _workshop.get_hud()
	_inter = _workshop.get_interaction()
	_wires = _workshop.get_wire_manager()
	_sim = _workshop.get_simulator()
	_serial.clear()
	_workshop.get_mcu_simulation().serial_text.connect(func(text: String) -> void: _serial.append(text))
	_next = 0
	await _frames()


func _close_workshop() -> void:
	if is_instance_valid(_workshop):
		_workshop.get_parent().remove_child(_workshop)
		_workshop.free()
	_workshop = null


## Places parts in rows, so that a test does not have to say where.
func _add(id: String) -> ComponentInstance:
	var comp: ComponentInstance = _inter.place_component_at_mm(id, -480.0 + 120.0 * (_next % 9), -120.0 + 90.0 * floorf(_next / 9.0), 0)
	_next += 1
	return comp


func _add_ohm(ohm: float) -> ComponentInstance:
	var comp: ComponentInstance = _add(RESISTOR)
	_inter.set_component_value(comp, ResistorBehavior.RESISTANCE, ohm)
	return comp


func _add_psu(volts: float, limit_a: float = 1.0) -> ComponentInstance:
	var psu: ComponentInstance = _add(PSU)
	_inter.set_component_value(psu, V, volts)
	_inter.set_component_value(psu, LIMIT, limit_a)
	return psu


func _find(id: String) -> ComponentInstance:
	for comp: ComponentInstance in _inter.get_placed_components():
		if comp.component_data.id == id:
			return comp
	return null


func _wire(a: ComponentInstance, pin_a: String, b: ComponentInstance, pin_b: String) -> void:
	_check("Wire from %s to %s" % [pin_a, pin_b], _wires.add_wire(a, pin_a, b, pin_b) != null)


## Puts a part into the holes of a board, as with the mouse. `pin_id` goes into `hole`.
func _seat(host: ComponentInstance, id: String, pin_id: String, hole: String) -> ComponentInstance:
	var offset: Vector2 = _registry.get_component(id).get_mount_offset_mm(pin_id)
	var at: Vector2 = PinMounting.get_hole_mm(host, hole) - offset
	_inter.start_placement(id)
	_inter._update_ghost_to_mm(host.get_position_mm() + Vector3(at.x, 0.0, at.y), true)
	var comp: ComponentInstance = _inter.confirm_placement()
	_inter.cancel_placement()
	return comp


func _simulate(on: bool = true) -> void:
	_workshop.set_simulation_running(on)


## Simulated time in steps of a frame, as in the app.
func _step(sec: float) -> void:
	for i: int in roundi(sec * 60.0):
		_workshop.step_mcu_simulation(1.0 / 60.0)


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)
	await _frames()


func _volts(red: ComponentInstance, red_pin: String, black: ComponentInstance, black_pin: String) -> float:
	return _sim.get_voltage_by_key(
		CircuitGraph.make_pin_key(red.instance_id, red_pin), CircuitGraph.make_pin_key(black.instance_id, black_pin)
	)


func _has_warning(type: String) -> bool:
	return _sim.get_warnings().any(func(warning: Dictionary) -> bool: return warning["type"] == type)


func _get_warnings() -> Array:
	return _sim.get_warnings() + _sim.get_ground_warnings() + _sim.get_damage_warnings() + _sim.get_compatibility_warnings()


func _check_quiet(tag: String) -> void:
	_check_eq(tag + ": no warnings", _get_warnings(), [])
	_check(tag + ": no short circuit, no overcurrent", not _sim.has_short_circuit() and not _sim.has_overcurrent())


func _amperes(psu: ComponentInstance) -> float:
	return psu.get_psu_telemetry()["actual_current_a"]


## What the Inspector sends while the user moves a part of a running circuit.
func _touch(comp: ComponentInstance, values: Dictionary) -> void:
	_hud.get_inspector_panel().live_inputs_changed.emit(comp, values)


func _slide(comp: ComponentInstance, key: StringName, value: float) -> void:
	_hud.get_inspector_panel().component_value_changed.emit(comp, key, value)


## A click presses a button until the next click.
func _click_part(part: ComponentInstance) -> void:
	_inter.interactive_component_clicked.emit(part)


## The model of a board, for sketches that need no workshop.
func _load_sketch(code: String, board_id: String = UNO) -> McuRuntime:
	var runtime := McuRuntime.new()
	_check("Compiles: %s" % runtime.error_message, runtime.load_sketch(code, _registry.get_component(board_id)))
	return runtime


# ---------------------------------------------------------------------------
# Release and catalog
# ---------------------------------------------------------------------------
func _test_release() -> void:
	_check_eq("Version", str(ProjectSettings.get_setting("application/config/version")), VERSION)
	var presets := ConfigFile.new()
	_check_eq("Export presets", presets.load("res://export_presets.cfg"), OK)
	for key: String in ["application/file_version", "application/product_version"]:
		_check_eq(key, presets.get_value("preset.0.options", key, ""), VERSION + ".0")
	var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate()
	root.add_child(menu)
	await _frames()
	_check_eq("In the menu", (menu.find_child("Version", true, false) as Label).text, "v" + VERSION)
	root.remove_child(menu)
	menu.free()
	for spec: Array in [["README.md", "**Version %s**" % VERSION], ["CHANGELOG.md", "## [%s]" % VERSION]]:
		_check("%s names %s" % spec, FileAccess.get_file_as_string("res://" + spec[0]).contains(spec[1]))


func _test_catalog() -> void:
	var registry := ComponentRegistry.new()
	_check_eq("41 parts", registry.load_from_directory(), 41)
	_check_eq("No errors", registry.get_errors().size(), 0)
	_check_eq("5 categories", registry.get_categories().size(), 5)
	_check_eq("6 pin types", ComponentData.VALID_PIN_TYPES.size(), 6)
	_check_eq("16 presets", FirmwarePresets.PRESET_IDS.size(), 16)
	_check_eq("16 examples", ProjectSerializer.list_example_projects().size(), 16)
	var parts: Array[ComponentData] = registry.get_all()
	_check_eq("6 programmable boards", parts.filter(func(part: ComponentData) -> bool: return part.is_mcu_board()).size(), 6)
	_check_eq("36 parts have openings", parts.filter(func(part: ComponentData) -> bool: return not part.enclosure_cutouts.is_empty()).size(), 36)
	await _open_workshop()
	var board: ComponentInstance = _inter.place_component_at_mm(PERFBOARD, 0.0, 150.0, 0)
	_check("A perfboard", board != null)
	# Expand the box enough for wider displays (such as the 80 mm 16x2 LCD) to sit on the lid
	var enc_params: EnclosureParams = _hud.get_enclosure_panel().get_params()
	enc_params.expand_left_mm = 20.0
	enc_params.expand_right_mm = 20.0
	var panel_parts: int = 0
	for data: ComponentData in parts:
		var tag: String = data.id
		_check(tag + " has a size", data.dimensions_mm.x > 0.0 and data.dimensions_mm.y > 0.0 and data.dimensions_mm.z > 0.0)
		_check(tag + " has a name and a text", not Loc.t(data.name).is_empty() and not Loc.t(data.description).is_empty())
		_check(tag + " has specs", not data.specs.is_empty() or GRIDS.has(tag))
		for cutout: Dictionary in data.enclosure_cutouts:
			_check("%s: an opening on a face" % tag, ComponentData.CUTOUT_FACES.has(cutout["face"]))
		var part: ComponentInstance = _inter.place_component_at_mm(tag, 0.0, 0.0, 0)
		_check(tag + " can be placed", part != null)
		if part == null:
			continue
		if not GRIDS.has(tag):
			for pin: Dictionary in data.pins:
				var body := part.find_child("PinCollider_" + String(pin["id"]), true, false) as StaticBody3D
				_check("%s %s is on layer 3" % [tag, pin["id"]], body != null and body.collision_layer == 4)
		if data.is_panel_mountable():
			panel_parts += 1
			var cut: Dictionary = data.get_panel_cutout()
			_check(tag + ": panel metadata", ComponentData.CUTOUT_KINDS.has(cut["kind"]) and ComponentData.CUTOUT_FACES.has(cut["face"]))
			_check(tag + " goes on the lid", _workshop.mount_to_face(part, "top"))
			_check_eq(tag + " is there", part.get_panel_mount().get("face", ""), "top")
			_workshop.mount_to_face(part, "")
		_inter.select_component(part)
		_inter.delete_selected()
	enc_params.expand_left_mm = 0.0
	enc_params.expand_right_mm = 0.0
	for id: String in NEW_PARTS:
		_check(id + " goes on a panel", registry.get_component(id).is_panel_mountable())
	print("    %d of 41 parts can be fixed to the lid or a wall" % panel_parts)


## With a language that marks every text, anything that stays without the mark was not handed to tr() or Loc.t().
func _test_translations() -> void:
	var texts: PackedStringArray = NEW_TEXTS.duplicate()
	for id: String in NEW_PARTS:
		texts.append(_registry.get_component(id).name)
	var translation := Translation.new()
	translation.locale = PSEUDO_LOCALE
	for text: String in texts:
		translation.add_message(text, MARK + text)
	var locale: String = TranslationServer.get_locale()
	TranslationServer.add_translation(translation)
	TranslationServer.set_locale(PSEUDO_LOCALE)
	_check_eq("The marked language is on", Loc.t("Speed"), MARK + "Speed")

	for id: String in FirmwarePresets.PRESET_IDS.slice(7, 11):
		_check(id + ": the preset is translated", Loc.t(FirmwarePresets.PRESET_NAMES[id]).begins_with(MARK))
	for entry: Dictionary in ProjectSerializer.list_example_projects().slice(10, 14):
		for badge: String in OpenProjectPanel.get_badges(entry):
			_check("%s: badge %s is translated" % [entry["file_name"], badge], badge.begins_with(MARK))

	await _open_workshop(SIZES[1])
	var inspector: InspectorPanel = _hud.get_inspector_panel()
	var parts: Dictionary = {}
	for id: String in NEW_PARTS:
		parts[id] = _add(id)
	var psu: ComponentInstance = _add_psu(5.0)
	for spec: Array in [[PIR, "VCC", "GND"], [MOTOR, "POS", "NEG"]]:
		_wire(psu, "POS", parts[spec[0]], spec[1])
		_wire(psu, "NEG", parts[spec[0]], spec[2])
	var seen: Dictionary = {}
	var stale: PackedStringArray = []
	for simulating: bool in [false, true]:
		if simulating:
			_simulate()
			_step(1.0)
		for id: String in NEW_PARTS:
			_inter.select_component(parts[id])
			await _frames(5)
			inspector.refresh_live_readouts()
			await _frames()
			_collect_texts(inspector, seen, stale)
	_check_eq("Nothing is left in English", Array(stale), [])
	for text: String in ["Speed", "Direction", "Current", "Center", "Press SW", "Trigger Motion", "Hold Motion", "Light Level"]:
		_check("\"%s\" is shown translated" % text, seen.has(MARK + text))
	for id: String in NEW_PARTS:
		_check(id + ": its name is shown translated", seen.has(MARK + _registry.get_component(id).name))

	TranslationServer.set_locale(locale)
	TranslationServer.remove_translation(translation)
	_check_eq("English again", Loc.t("Speed"), "Speed")


## The shown form of every visible text and tooltip below `node`. Texts of NEW_TEXTS without the mark go into `stale`.
func _collect_texts(node: Node, seen: Dictionary, stale: PackedStringArray) -> void:
	var control := node as Control
	if control != null and control.is_visible_in_tree():
		var found: PackedStringArray = []
		if control is Label:
			found.append(control.atr((control as Label).text))
		elif control is Button:
			found.append(control.atr((control as Button).text))
		if not control.tooltip_text.is_empty():
			found.append(control.atr(control.tooltip_text))
		for text: String in found:
			seen[text] = true
			if NEW_TEXTS.has(text) and not stale.has(text):
				stale.append(text)
	for child: Node in node.get_children():
		_collect_texts(child, seen, stale)


## Names of other companies stay out of everything that the Gadget Pack added. The include line of the strip library has to stay.
func _test_brand_names() -> void:
	var files: PackedStringArray = []
	for id: String in NEW_PARTS:
		files.append("res://data/components/%s.json" % id)
	for behavior: String in ["joystick", "ldr", "pir", "dc_motor", "ws2812b", "seven_segment"]:
		files.append("res://scripts/components/behaviors/%s_behavior.gd" % behavior)
	files.append("res://scripts/ui/joystick_pad.gd")
	for stem: String in NEW_EXAMPLES:
		files.append(_get_path(stem))
	for path: String in files:
		var text: String = FileAccess.get_file_as_string(path)
		# Case matters: the examples name the part "arduino_uno" by its ID, which saved projects depend on
		_check(path.get_file() + " is read and names no brand", not text.is_empty() and not text.contains("Arduino"))
	for id: String in FirmwarePresets.PRESET_IDS.slice(7, 11):
		_check(id + ": name", not String(FirmwarePresets.PRESET_NAMES[id]).containsn("arduino"))
		for board: String in FirmwarePresets.BOARD_PINS:
			var code: String = FirmwarePresets.get_code(id, _registry.get_component(board))
			_check("%s on %s: the sketch" % [id, board], not code.is_empty() and not code.containsn("arduino"))
	var changelog: String = FileAccess.get_file_as_string("res://CHANGELOG.md")
	var from: int = changelog.find("## [%s]" % VERSION)
	var section: String = changelog.substr(from, changelog.find("\n## [", from + 4) - from)
	_check("The changelog entry names no brand: %d characters" % section.length(),
		from >= 0 and section.length() > 200 and not section.containsn("arduino"))
	var words: PackedStringArray = ["gadget", "joystick", "ws2812b", "7-segment", "dc motor", "photoresistor", "motion sensor", VERSION]
	var found: int = 0
	for line: String in FileAccess.get_file_as_string("res://README.md").split("\n"):
		if Array(words).any(func(word: String) -> bool: return line.containsn(word)):
			found += 1
			_check("README: %s" % line.left(80), not line.containsn("arduino"))
	_check("README tells about the new parts in %d lines" % found, found >= 3)


# ---------------------------------------------------------------------------
# Joystick console and its box
# ---------------------------------------------------------------------------
func _test_console() -> void:
	await _open_workshop(SIZES[0], _get_path(CONSOLE))
	await _frames(10)
	var stick: ComponentInstance = _find(JOYSTICK)
	var oled: ComponentInstance = _find(OLED)
	var board: ComponentInstance = _find(C3)
	_check("Stick and display are on the lid", stick.is_panel_mounted() and oled.is_panel_mounted())
	_simulate()
	_step(0.5)
	var runtime: McuRuntime = _workshop.get_mcu_simulation().get_runtime(board.instance_id)
	_check("The game runs", runtime != null and runtime.is_running() and not runtime.has_error())
	var clock_ms: int = runtime.get_millis()
	var still: PackedByteArray = oled.get_oled_screen().get_frame()
	_check("The display draws", oled.is_oled_powered() and still.size() == 128 * 64 and still.size() - still.count(0) > 150)
	_touch(stick, { JoystickBehavior.AXIS_X: 1.0, JoystickBehavior.AXIS_Y: 0.0 })
	_step(0.5)
	_check_near("VRX reaches 3.3 V", _volts(stick, "VRX", stick, "GND"), 3.3, 0.02)
	_check_near("VRY reaches 0 V", _volts(stick, "VRY", stick, "GND"), 0.0, 0.02)
	_check("The picture follows the stick", oled.get_oled_screen().get_frame() != still)
	_check("The loop keeps time: %d ms" % (runtime.get_millis() - clock_ms), runtime.get_millis() - clock_ms >= 450)
	_touch(stick, { JoystickBehavior.AXIS_X: 0.5, JoystickBehavior.AXIS_Y: 0.5, JoystickBehavior.PRESSED: 1.0 })
	_step(0.2)
	_touch(stick, { JoystickBehavior.PRESSED: 0.0 })
	_step(0.2)
	_check_quiet("Playing")
	_simulate(false)
	_check_eq("Stop lets go", stick.get_joystick_state(), { "x": 0.5, "y": 0.5, "sw": false })


## Reads the files back and counts the edges on its own, so that it does not trust the validator that let them be written.
func _test_console_stl() -> void:
	await _open_workshop(SIZES[0], _get_path(CONSOLE))
	await _frames(10)
	var layout: EnclosureLayout = _workshop.get_enclosure_preview().get_layout()
	_check_eq("No warnings about the box", layout.warnings, [] as Array[Dictionary])
	var ports: Array = layout.cutouts.filter(func(cutout: Dictionary) -> bool: return cutout["kind"] == "usb")
	_check_eq("One opening for USB", ports.size(), 1)
	for port: Dictionary in ports:
		_check("USB is %.2f mm behind the wall" % port["setback_mm"], port["setback_mm"] <= 6.0)
	var stick: ComponentInstance = _find(JOYSTICK)
	var openings: Array = layout.cutouts.filter(
		func(cutout: Dictionary) -> bool: return Array(cutout["instance_ids"]).has(stick.instance_id))
	_check_eq("One opening for the stick", openings.size(), 1)
	if openings.size() != 1:
		return
	var opening: Dictionary = openings[0]
	_check_eq("It is a circle in the lid", [opening["face"], opening["shape"]], ["top", "circle"])
	_check("22 mm or wider: %.2f" % opening["diameter_mm"], opening["diameter_mm"] >= 22.0)

	# Where the middle of the opening is in the file of the lid: the lid lies on its top, moved to the middle of the bed
	var lid_mm: PackedVector3Array = EnclosureMeshBuilder.build(layout).lid_triangles_mm
	var box := AABB(lid_mm[0], Vector3.ZERO)
	for corner: Vector3 in lid_mm:
		box = box.expand(corner)
	var at := Vector2(opening["pos_mm"].x - box.get_center().x, opening["pos_mm"].z - box.get_center().z)
	var exporter := StlExporter.new(layout)
	var plate_shift := Vector2((exporter.get_bounds_mm(StlExporter.Target.BASE).size.x + StlExporter.PLATE_GAP_MM) * 0.5, 0.0)

	for spec: Array in [
		[StlExporter.Target.BASE, 1, Vector2.INF], [StlExporter.Target.LID, 1, at], [StlExporter.Target.PLATE, 2, at + plate_shift],
	]:
		var target: StlExporter.Target = spec[0]
		var tag: String = "console" + StlExporter.FILE_SUFFIXES[target]
		var path: String = _work_dir.path_join(tag)
		var result: Dictionary = _workshop.export_enclosure(target, path)
		_check("%s is written: %s" % [tag, result["error"]], result["ok"] and FileAccess.file_exists(path))
		var parsed: Dictionary = StlExporter.parse_binary_stl(FileAccess.get_file_as_bytes(path))
		_check("%s is read back: %s" % [tag, parsed["error"]], parsed["ok"] and parsed["triangles"] == result["triangles"])
		if not parsed["ok"]:
			continue
		var mesh: PackedVector3Array = parsed["triangles_mm"]
		var audit: Dictionary = _audit(mesh)
		print("    %s: %d triangles, %d edges, open %d, non-manifold %d, %d shells, min z %.4f, %.1f mm³" % [
			tag, parsed["triangles"], audit["edges"], audit["open"], audit["non_manifold"], audit["shells"], audit["min_z"], audit["volume"]])
		_check_eq(tag + ": open, non-manifold and flat", [audit["open"], audit["non_manifold"], audit["degenerate"]], [0, 0, 0])
		_check_eq(tag + ": stands on the bed", audit["min_z"], 0.0)
		_check(tag + ": a positive volume", audit["volume"] > 1000.0)
		_check_eq(tag + ": bodies", audit["shells"], spec[1])
		var middle: Vector2 = spec[2]
		if middle.is_finite():
			var radius: float = float(opening["diameter_mm"]) * 0.5
			var through: int = 0
			var solid: int = 0
			# A square hole of the same width would let the rays beside its corners through as well
			for i: int in 16:
				var way := Vector2.from_angle(TAU * i / 16.0 + 0.127)
				through += int(_count_hits(mesh, middle + way * radius * 0.95) == 0)
				solid += int(_count_hits(mesh, middle + way * (radius + 0.4)) >= 2)
			_check_eq("%s: rays through the hole and into the lid around it" % tag, [through, solid], [16, 16])
			_check_eq(tag + ": through the middle", _count_hits(mesh, middle + Vector2(0.013, 0.017)), 0)
		DirAccess.remove_absolute(path)
		_check(tag + " is cleaned up", not FileAccess.file_exists(path))


## Edges of a triangle soup: every edge of a closed solid is used once in each direction.
static func _audit(mesh: PackedVector3Array) -> Dictionary:
	var ids: Dictionary = {}
	var used: Dictionary = {}
	var parents: PackedInt32Array = []
	var degenerate: int = 0
	var volume: float = 0.0
	var min_z: float = INF
	var find: Callable = func(node: int) -> int:
		while parents[node] != node:
			parents[node] = parents[parents[node]]
			node = parents[node]
		return node
	for i: int in range(0, mesh.size(), 3):
		var corners: PackedInt32Array = []
		for j: int in 3:
			var point: Vector3 = mesh[i + j]
			min_z = minf(min_z, point.z)
			var key := Vector3i((point * 1000.0).round())
			if not ids.has(key):
				ids[key] = ids.size()
				parents.append(ids[key])
			corners.append(ids[key])
		volume += mesh[i].dot(mesh[i + 1].cross(mesh[i + 2])) / 6.0
		if corners[0] == corners[1] or corners[1] == corners[2] or corners[2] == corners[0]:
			degenerate += 1
		for j: int in 3:
			var edge := Vector2i(corners[j], corners[(j + 1) % 3])
			used[edge] = int(used.get(edge, 0)) + 1
			var a: int = find.call(edge.x)
			var b: int = find.call(edge.y)
			parents[a] = b
	var open: int = 0
	var non_manifold: int = 0
	var edges: int = 0
	for edge: Vector2i in used:
		var back := Vector2i(edge.y, edge.x)
		if used.has(back) and edge.x > edge.y:
			continue
		edges += 1
		var total: int = int(used[edge]) + int(used.get(back, 0))
		if total == 1:
			open += 1
		elif int(used[edge]) != 1 or int(used.get(back, 0)) != 1:
			non_manifold += 1
	var shells: Dictionary = {}
	for i: int in parents.size():
		shells[find.call(i)] = true
	return {
		"edges": edges, "open": open, "non_manifold": non_manifold, "degenerate": degenerate, "shells": shells.size(),
		"volume": volume, "min_z": min_z,
	}


## How many triangles a vertical line through `at` crosses.
static func _count_hits(mesh: PackedVector3Array, at: Vector2) -> int:
	var hits: int = 0
	for i: int in range(0, mesh.size(), 3):
		var a := Vector2(mesh[i].x, mesh[i].y)
		var b := Vector2(mesh[i + 1].x, mesh[i + 1].y)
		var c := Vector2(mesh[i + 2].x, mesh[i + 2].y)
		if absf((b - a).cross(c - a)) > 0.000001 and Geometry2D.point_is_inside_triangle(at, a, b, c):
			hits += 1
	return hits


# ---------------------------------------------------------------------------
# Sensors and instruments
# ---------------------------------------------------------------------------
func _test_light_instruments() -> void:
	await _open_workshop()
	var psu: ComponentInstance = _add_psu(5.0)
	var ldr: ComponentInstance = _add(LDR)
	var lower: ComponentInstance = _add(BIG_RESISTOR)
	_wire(psu, "POS", ldr, "PIN1")
	_wire(ldr, "PIN2", lower, "LEAD_A")
	_wire(lower, "LEAD_B", psu, "NEG")
	_inter.set_multimeter_active(true)
	var meter: Multimeter = _workshop.get_multimeter()
	meter.set_mode(Multimeter.MeterMode.RESISTANCE)
	meter.place_probe(ldr, "PIN1")
	meter.place_probe(ldr, "PIN2")
	_inter.toggle_oscilloscope()
	var scope: Oscilloscope = _workshop.get_oscilloscope()
	_check("CH1", scope.attach_probe(Oscilloscope.Probe.CH1, ldr, "PIN2"))
	_check("REF", scope.attach_probe(Oscilloscope.Probe.REF, psu, "NEG"))
	_inter.cancel_oscilloscope_step()
	scope.set_time_per_div_sec(0.05)
	_simulate()
	_inter.select_component(ldr)
	await _frames(5)
	var slider: HSlider = _hud.get_inspector_panel().get_light_slider()
	_check("The slider works while simulating", slider.editable)
	var last_v: float = -1.0
	for percent: int in [0, 20, 50, 80, 100]:
		slider.value = percent
		_step(1.0)
		meter.refresh()
		var ohm: float = ldr.get_ldr_resistance_ohm()
		var tag: String = "Light %d %%" % percent
		_check_near(tag + ": light", ldr.get_light_level(), percent / 100.0, 0.000001)
		_check_near(tag + ": the multimeter reads Ω", meter.get_value() / ohm, 1.0, 0.01)
		var expected_v: float = 5.0 * 10000.0 / (10000.0 + ohm)
		var seen: Dictionary = scope.get_measurements(Oscilloscope.Probe.CH1)
		_check_near(tag + ": the scope", float(seen.get("avg_v", -1.0)), expected_v, 0.02)
		_check(tag + ": brighter gives more volts", expected_v > last_v)
		last_v = expected_v
	_check_quiet("Divider")


func _test_motion_instruments() -> void:
	await _open_workshop()
	var psu: ComponentInstance = _add_psu(5.0)
	var pir: ComponentInstance = _add(PIR)
	_wire(psu, "POS", pir, "VCC")
	_wire(psu, "NEG", pir, "GND")
	_inter.toggle_oscilloscope()
	var scope: Oscilloscope = _workshop.get_oscilloscope()
	_check("CH1", scope.attach_probe(Oscilloscope.Probe.CH1, pir, "OUT"))
	_check("REF", scope.attach_probe(Oscilloscope.Probe.REF, pir, "GND"))
	_inter.cancel_oscilloscope_step()
	scope.set_time_per_div_sec(0.1)
	scope.set_trigger_level_v(1.65)
	scope.set_trigger_edge(Oscilloscope.RISING)
	_simulate()
	_inter.select_component(pir)
	await _frames(5)
	var inspector: InspectorPanel = _hud.get_inspector_panel()
	scope.set_trigger_mode(Oscilloscope.SINGLE)
	_step(1.5)
	_check("No edge while nothing moves", not scope.is_stopped_by_trigger())
	inspector.get_motion_trigger_button().pressed.emit()
	_check_near("3.3 V", _volts(pir, "OUT", pir, "GND"), 3.3, 0.001)
	_step(1.5)
	_check("The rising edge is caught", scope.is_stopped_by_trigger())
	var view: Oscilloscope.View = scope.get_view()
	var rise_sec: float = view.trigger_sec
	_check_near("Before it", view.lines[0].get_volts(rise_sec - 0.01), 0.0, 0.05)
	_check_near("After it", view.lines[0].get_volts(rise_sec + 0.01), 3.3, 0.05)

	# The circuit has settled, and the pulse still ends
	scope.set_trigger_edge(Oscilloscope.FALLING)
	scope.set_trigger_mode(Oscilloscope.SINGLE)
	_step(2.2)
	_check("The falling edge is caught", scope.is_stopped_by_trigger())
	view = scope.get_view()
	var width_sec: float = view.trigger_sec - rise_sec
	print("    motion pulse on the scope: %.4f s wide" % width_sec)
	_check_near("The pulse is 3 s wide", width_sec, PULSE_SEC, 0.005)
	_check_near("LOW after it", _volts(pir, "OUT", pir, "GND"), 0.0, 0.0001)
	_check("Idle", not pir.is_motion_active())

	inspector.get_motion_hold_button().button_pressed = true
	_step(10.0)
	_check("Held", pir.is_motion_active() and _volts(pir, "OUT", pir, "GND") > 3.29)
	inspector.get_motion_hold_button().button_pressed = false
	_check_near("Let go", _volts(pir, "OUT", pir, "GND"), 0.0, 0.0001)
	inspector.get_motion_hold_button().button_pressed = true
	_simulate(false)
	await _frames()
	_check("Stop ends it", not pir.is_motion_active() and not inspector.get_motion_hold_button().button_pressed)
	_simulate()
	_check("Idle at the next start", not pir.is_motion_active() and _volts(pir, "OUT", pir, "GND") < 0.001)

	await _open_workshop()
	var board: ComponentInstance = _add(WROOM)
	pir = _add(PIR)
	_wire(board, "3V3", pir, "VCC")
	_wire(board, "GND_1", pir, "GND")
	_simulate()
	_touch(pir, { PirBehavior.HOLD: 1.0 })
	_check("3.3 V is too little", _has_warning(CompatibilityChecker.UNDERVOLTAGE))
	_check_near("Nothing at OUT", _volts(pir, "OUT", pir, "GND"), 0.0, 0.0001)


# ---------------------------------------------------------------------------
# Motor
# ---------------------------------------------------------------------------
## [motor, bench supply, board, MOSFET]: the motor on the supply, switched by a MOSFET on D9.
func _build_drive(duty: int, is_reversed: bool = false, limit_a: float = 1.0, volts: float = 5.0) -> Array[ComponentInstance]:
	var psu: ComponentInstance = _add_psu(volts, limit_a)
	var board: ComponentInstance = _add(UNO)
	var fet: ComponentInstance = _add(MOSFET)
	var motor: ComponentInstance = _add(MOTOR)
	_wire(psu, "POS", motor, "NEG" if is_reversed else "POS")
	_wire(motor, "POS" if is_reversed else "NEG", fet, "D")
	_wire(fet, "S", psu, "NEG")
	_wire(psu, "NEG", board, "GND")
	_wire(board, "D9", fet, "G")
	board.set_firmware_code("void setup() { pinMode(9, OUTPUT); analogWrite(9, %d); }\nvoid loop() { delay(10); }" % duty)
	return [motor, psu, board, fet]


func _test_motor_drive() -> void:
	var speeds: PackedFloat64Array = []
	for spec: Array in [[64, false], [128, false], [255, false], [255, true]]:
		await _open_workshop()
		var made: Array[ComponentInstance] = _build_drive(spec[0], spec[1])
		_simulate()
		_step(3.0)
		var share: float = int(spec[0]) / 255.0
		var tag: String = "%d %%%s" % [roundi(share * 100.0), " reversed" if spec[1] else ""]
		var motor: ComponentInstance = made[0]
		_check_near(tag + ": RPM", motor.get_motor_rpm(), 3000.0 * share, 60.0)
		_check_eq(tag + ": direction", motor.get_motor_direction(), -1 if spec[1] else 1)
		_check_near(tag + ": the supply", _amperes(made[1]) * 1000.0, 227.0 * share, 6.0)
		_check_eq(tag + ": CV", made[1].get_psu_telemetry()["regulation_mode"], "CV")
		_check_quiet(tag)
		speeds.append(motor.get_motor_rpm())
		_simulate(false)
		_check_eq(tag + ": Stop", [motor.get_motor_rpm(), motor.get_motor_direction(), motor.get_motor_current_ma()], [0.0, 0, 0.0])
	print("    motor at 25, 50, 100 %% and reversed: %.0f, %.0f, %.0f, %.0f RPM" % [speeds[0], speeds[1], speeds[2], speeds[3]])

	await _open_workshop()
	var made: Array[ComponentInstance] = _build_drive(255, false, 0.1)
	_simulate()
	_step(3.0)
	_check_eq("100 mA limit: CC", made[1].get_psu_telemetry()["regulation_mode"], "CC")
	_check_near("100 mA", _amperes(made[1]), 0.1, 0.001)
	_check("Slower", made[0].get_motor_rpm() < 1500.0 and made[0].get_motor_rpm() > 1000.0)

	await _open_workshop()
	made = _build_drive(255, false, 2.0, 9.0)
	_simulate()
	_step(0.2)
	_check("9 V: it turns at first", made[0].get_motor_rpm() > 500.0)
	_check("9 V: a warning", _has_warning(CompatibilityChecker.OVERVOLTAGE))
	_step(20.0)
	_check("9 V: burned out", _sim.is_burned_out(made[0].instance_id))
	_check_eq("It stands", [made[0].get_motor_rpm(), made[0].get_motor_direction()], [0.0, 0])
	_check_near("No current", _amperes(made[1]), 0.0, 0.001)
	_simulate(false)
	_inter.set_component_value(made[1], V, 5.0)
	_simulate()
	_step(3.0)
	_check("Whole again after Stop", not _sim.is_burned_out(made[0].instance_id) and made[0].get_motor_rpm() > 2900.0)


# ---------------------------------------------------------------------------
# LED strip
# ---------------------------------------------------------------------------
func _get_colors(strip: ComponentInstance) -> Array:
	return strip.get_ws2812b_colors().map(func(color: Color) -> String: return color.to_html(false))


func _test_strip() -> void:
	var runtime: McuRuntime = _load_sketch(NEOPIXEL + """
Adafruit_NeoPixel strip(8, 6, NEO_GRB + NEO_KHZ800);
uint16_t hue = 65535;
uint32_t wide = 4294967295;
void setup() {
  Serial.begin(9600);
  hue++; wide++;
  Serial.println(hue); Serial.println(wide);
  Serial.println(Adafruit_NeoPixel::Color(1, 2, 3) == 0x010203);
  strip.begin();
  strip.setPixelColor(0, strip.Color(10, 20, 30));
  strip.show();
}
void loop() { delay(10); }""")
	runtime.step(0.01)
	_check_eq("It runs", runtime.get_error(), "")
	_check_eq("uint16_t and uint32_t wrap, ::Color", runtime.take_serial_lines(), PackedStringArray(["0", "0", "1"]))
	_check_eq("The frame", runtime.take_pixel_frames().get("D6", PackedInt32Array()), PackedInt32Array([0x0A141E, 0, 0, 0, 0, 0, 0, 0]))
	var sram: Array = []
	for count: int in [8, 108]:
		var sized: McuRuntime = _load_sketch(
			NEOPIXEL + "Adafruit_NeoPixel strip(%d, 6);\nvoid setup() {}\nvoid loop() {}" % count)
		sram.append(McuMemory.measure(sized._program, _registry.get_component(UNO))["sram_bytes"])
	_check_eq("McuMemory counts 3 bytes per LED", sram[1] - sram[0], 300)

	await _open_workshop()
	var psu: ComponentInstance = _add_psu(5.0)
	var board: ComponentInstance = _add(UNO)
	var bread: ComponentInstance = _inter.place_component_at_mm(BREADBOARD, 0.0, 120.0, 0)
	var ohm: ComponentInstance = _add_ohm(330.0)
	var strip: ComponentInstance = _add(STRIP)
	_wire(psu, "POS", strip, "VCC")
	_wire(psu, "NEG", strip, "GND")
	_wire(psu, "NEG", board, "GND")
	# The data goes over a column of the breadboard and a resistor in the line
	_wire(board, "D6", bread, "A10")
	_wire(bread, "C10", ohm, "LEAD_A")
	_wire(ohm, "LEAD_B", strip, "DIN")
	board.set_firmware_code(NEOPIXEL + """Adafruit_NeoPixel strip(8, 6);
void setup() { strip.begin(); strip.fill(0xFF0000); strip.show(); delay(500); strip.fill(0xFFFFFF); strip.show(); }
void loop() { delay(50); }""")
	_simulate()
	_step(0.2)
	_check_eq("Red over the supernodes", _get_colors(strip), Array(["ff0000", "ff0000", "ff0000", "ff0000", "ff0000", "ff0000", "ff0000", "ff0000"]))
	_check_near("8 red: mA", _amperes(psu) * 1000.0, 2.0 + 8.0 * 20.0, 3.0)
	_step(0.5)
	_check_eq("White", _get_colors(strip)[7], "ffffff")
	_check_near("8 white: mA", _amperes(psu) * 1000.0, 2.0 + 8.0 * 60.0, 9.0)
	_check_quiet("Strip")
	_inter.set_component_value(psu, OUT, 0.0)
	_check("Dark without power", strip.get_ws2812b_colors().all(func(color: Color) -> bool: return color == Color.BLACK))
	_check_near("No current", _amperes(psu), 0.0, 0.0001)
	_inter.set_component_value(psu, OUT, 1.0)
	_step(0.1)
	_check("The chips forgot", strip.get_ws2812b_colors().all(func(color: Color) -> bool: return color == Color.BLACK))


# ---------------------------------------------------------------------------
# 7-segment display
# ---------------------------------------------------------------------------
func _test_digit() -> void:
	for rows: Array in [["G", "C"], ["H", "D"]]:
		await _open_workshop()
		var bread: ComponentInstance = _inter.place_component_at_mm(BREADBOARD, 0.0, 0.0, 0)
		var board: ComponentInstance = _inter.place_component_at_mm(UNO, -200.0, 0.0, 0)
		var digit: ComponentInstance = _seat(bread, DIGIT, "COM1", rows[0] + "20")
		var tag: String = "%s/%s" % rows
		_check(tag + " takes it", digit != null and digit.is_mounted())
		if digit == null or not digit.is_mounted():
			continue
		var holes: Dictionary = digit.get_mount()["holes"]
		var used: Dictionary = {}
		for hole: String in holes.values():
			used[hole.left(1)] = true
		_check_eq(tag + ": across the trench", [used.keys().size(), used.has(rows[0]), used.has(rows[1])], [2, true, true])
		var segments: PackedStringArray = SevenSegmentBehavior.SEGMENTS
		for i: int in segments.size():
			var ohm: ComponentInstance = _inter.place_component_at_mm(RESISTOR, -150.0 + 30.0 * i, 130.0, 0)
			var hole: String = holes[segments[i]]
			_wire(board, "D%d" % (i + 2), ohm, "LEAD_A")
			_wire(ohm, "LEAD_B", bread, ("J" if hole.begins_with(rows[0]) else "A") + hole.substr(1))
		_wire(bread, "A" + String(holes["COM2"]).substr(1), board, "GND")
		board.set_firmware_code("""
void setup() { for (int i = 2; i < 10; i++) pinMode(i, OUTPUT); }
void loop() { for (int i = 2; i < 10; i++) { digitalWrite(i, HIGH); delay(100); digitalWrite(i, LOW); } }
""")
		_simulate()
		_step(0.05)
		for i: int in segments.size():
			var states: Dictionary = digit.get_segment_states()
			var lit: Array = states.keys().filter(func(segment: String) -> bool: return states[segment]["lit"])
			_check_eq("%s: only %s" % [tag, segments[i]], lit, [segments[i]])
			# (5 V − about 2 V) over 220 Ω and the resistance of the pin, on the curve of the diode
			_check_near("%s: mA of %s" % [tag, segments[i]], states[segments[i]]["current_a"], 0.0135, 0.0012)
			_step(0.1)
		_check_quiet(tag)

	# From the 5 V pin of a board. A bench supply at its current limit counts as a resistance, so it raises no such flag.
	await _open_workshop()
	var board: ComponentInstance = _add(UNO)
	var digit: ComponentInstance = _add(DIGIT)
	_wire(board, "5V", digit, "A")
	_wire(board, "GND", digit, "COM1")
	_simulate()
	_check("Without a resistor: overcurrent", digit.get_segment_states()["A"]["overcurrent"])
	_check("Far too much", digit.get_segment_states()["A"]["current_a"] > 0.1)
	_step(5.0)
	_check("It burns out", _sim.is_burned_out(digit.instance_id))
	_check("Dark", not digit.get_segment_states()["A"]["lit"])


# ---------------------------------------------------------------------------
# Built-in examples
# ---------------------------------------------------------------------------
func _hash_examples() -> Dictionary:
	var hashes: Dictionary = {}
	for file: String in DirAccess.get_files_at(ProjectSerializer.EXAMPLES_DIR):
		hashes[file] = FileAccess.get_sha256(ProjectSerializer.EXAMPLES_DIR.path_join(file))
	return hashes


func _collect_warnings(seen: Dictionary, sec: float) -> void:
	for i: int in roundi(sec * 60.0):
		_workshop.step_mcu_simulation(1.0 / 60.0)
		for warning: Dictionary in _get_warnings():
			seen[warning] = true
		if _sim.has_short_circuit() or _sim.has_overcurrent():
			seen["short circuit or overcurrent"] = true


## Moves everything that moves without being an edit of the project. Returns how many parts were touched.
func _play(seen: Dictionary) -> int:
	var touched: int = 0
	for part: ComponentInstance in _inter.get_placed_components():
		var id: String = part.component_data.id
		for turn: int in 2:
			match id:
				BUTTON:
					_click_part(part)
				JOYSTICK:
					_touch(part, { JoystickBehavior.AXIS_X: float(turn), JoystickBehavior.AXIS_Y: 1.0 - turn, JoystickBehavior.PRESSED: float(1 - turn) })
				PIR:
					_touch(part, { PirBehavior.TRIGGER: 1.0, PirBehavior.HOLD: float(1 - turn) })
				LDR:
					_slide(part, LIGHT, 0.05 + 0.9 * turn)
				"sensor_ds18b20":
					_slide(part, TemperatureSensorBehavior.TEMPERATURE, 45.0 - 25.0 * turn)
				_:
					break
			touched += 1
			_collect_warnings(seen, 0.3)
	return touched


func _test_examples() -> void:
	var originals: Dictionary = _hash_examples()
	_check_eq("16 files", originals.size(), 16)
	await _open_workshop()
	var autosave: AutosaveManager = _workshop.get_autosave()
	var played: int = 0
	var edited: PackedStringArray = []
	for entry: Dictionary in ProjectSerializer.list_example_projects():
		var tag: String = String(entry["file_name"]).get_slice(".", 0)
		var path: String = entry["path"]
		var opened: Dictionary = _workshop.open_project(path)
		_check("%s opens: %s" % [tag, opened.get("error", "")], opened["ok"])
		for file: String in DirAccess.get_files_at(_work_dir):
			DirAccess.remove_absolute(_work_dir.path_join(file))
		await _frames(5)
		if FileAccess.get_file_as_string(path).contains("\"enclosure\""):
			_check_eq(tag + ": no USB depth or other box warnings",
				_workshop.get_enclosure_preview().get_layout().warnings, [] as Array[Dictionary])
		_serial.clear()
		await _key(KEY_P)
		_check(tag + ": P starts it", _workshop.is_simulating())
		var seen: Dictionary = {}
		_collect_warnings(seen, 2.0)
		played += _play(seen)
		_check_eq(tag + ": no warnings, shorts, common GND, burnout or flyback", seen.keys(), [])
		var text: String = "".join(_serial)
		_check(tag + ": no errors in the sketch", not text.contains("[ERROR]") and not text.contains("[WARNING]"))
		for part: ComponentInstance in _inter.get_placed_components():
			_check("%s: %s is whole" % [tag, part.instance_id], not _sim.is_burned_out(part.instance_id))
			if not part.get_firmware_code().is_empty():
				_check("%s: the sketch still runs" % tag, _workshop.get_mcu_simulation().is_board_running(part.instance_id))
		autosave._process(AutosaveManager.DELAY_SEC + 0.1)
		await _frames(3)
		_check_eq(tag + ": still the example, nothing to save",
			[autosave.get_project_path(), autosave.has_unsaved_changes(), _inter.get_history().can_undo()], [path, false, false])
		_check_eq(tag + ": no copy", Array(DirAccess.get_files_at(_work_dir)), [])

		# A switch, a wiper and a distance are saved with a project, so moving one makes a copy of the example
		for part: ComponentInstance in _inter.get_placed_components():
			var edit: Callable
			match part.component_data.id:
				"switch_toggle":
					edit = _click_part.bind(part)
				"potentiometer_10k":
					edit = _inter.set_wiper_position.bind(part, 0.8)
				"sensor_hcsr04":
					edit = _slide.bind(part, DistanceSensorBehavior.DISTANCE, 77.0)
				_:
					continue
			edit.call()
			autosave._process(AutosaveManager.DELAY_SEC + 0.1)
			await _frames(3)
			_check("%s: the copy is in the projects folder: %s" % [tag, autosave.get_project_path()],
				autosave.get_project_path().begins_with(_work_dir))
			edited.append("%s %s" % [tag, part.component_data.id])
			break
		await _key(KEY_P)
		_check(tag + ": P stops it", not _workshop.is_simulating())
	_check("Live controls were used: %d" % played, played >= 20)
	print("    edits that copy an example, as before the Gadget Pack: %s" % ", ".join(edited))
	_check_eq("No example was written to", _hash_examples(), originals)


# ---------------------------------------------------------------------------
# Files of earlier releases
# ---------------------------------------------------------------------------
## Everything that `old` says is in `new`, numbers to a thousandth. Fields that newer releases add are fine.
static func _keeps(old: Variant, new: Variant) -> bool:
	if old is Dictionary:
		return new is Dictionary and (old as Dictionary).keys().all(
			func(key: Variant) -> bool: return (new as Dictionary).has(key) and _keeps(old[key], new[key]))
	if old is Array:
		if not new is Array or (old as Array).size() != (new as Array).size():
			return false
		for i: int in (old as Array).size():
			if not _keeps(old[i], new[i]):
				return false
		return true
	if old is float or old is int:
		return (new is float or new is int) and absf(float(old) - float(new)) < 0.001
	return typeof(old) == typeof(new) and old == new


func _test_old_saves() -> void:
	var paths: PackedStringArray = []
	for file: String in DirAccess.get_files_at(SAVES):
		paths.append(SAVES + file)
	_check_eq("Six saves of v0.1 to v0.6.8", paths.size(), 6)
	paths.append_array(OTHER_SAVES)
	for path: String in paths:
		var tag: String = path.get_file().get_slice(".", 0)
		var text: String = FileAccess.get_file_as_string(path)
		_check(tag + " is there", not text.is_empty())
		if text.is_empty():
			continue
		var data: Dictionary = JSON.parse_string(text)
		_check_eq(tag + ": schema_version", int(data["schema_version"]), 1)
		for part: Dictionary in data["components"]:
			_check("%s has no part of the Gadget Pack" % tag, not NEW_PARTS.has(part["component_id"])
				and not part.has("light_level"))
		await _open_workshop()
		var loaded: Dictionary = _workshop.load_project(path)
		_check("%s loads: %s" % [tag, loaded.get("error", "")], loaded["ok"])
		_check_eq(tag + ": parts and wires", [_inter.get_placed_components().size(), _wires.get_wires().size()],
			[(data["components"] as Array).size(), (data["wires"] as Array).size()])
		_simulate()
		_step(1.0)
		_check(tag + " runs", not _sim.has_short_circuit() and not "".join(_serial).contains("[ERROR]"))
		_simulate(false)
		var first: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_workshop.save_project(tag, _work_dir)["path"]))
		_check_eq(tag + ": still schema_version 1", int(first["schema_version"]), 1)
		var written: Dictionary = first.duplicate(true)
		# A loaded part is set down on the bench, so its height is not the one of a hand-written old file
		for list: Array in [data["components"], written["components"]]:
			for part: Dictionary in list:
				part["pos_mm"][1] = 0.0
		for key: String in ["components", "wires", "enclosure", "oscilloscope"]:
			if data.has(key):
				_check("%s: saved again it keeps its %s" % [tag, key], _keeps(data[key], written.get(key)))
		_check(tag + " opens what it saved", _workshop.load_project(_work_dir.path_join(tag + ProjectSerializer.FILE_EXTENSION))["ok"])
		var second: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_workshop.save_project(tag + "_2", _work_dir)["path"]))
		for key: String in ["components", "wires", "enclosure", "oscilloscope"]:
			_check("%s: a second round changes nothing in %s" % [tag, key], first.get(key) == second.get(key))


# ---------------------------------------------------------------------------
# Cost of one bench with everything
# ---------------------------------------------------------------------------
static func _get_pace_usec() -> int:
	var from: int = Time.get_ticks_usec()
	var sum: int = 0
	for i: int in 2000:
		sum += i
	return Time.get_ticks_usec() - from


func _test_cost() -> void:
	await _open_workshop(SIZES[1])
	var psu: ComponentInstance = _add_psu(5.0, 2.0)
	var board: ComponentInstance = _add(UNO)
	var fet: ComponentInstance = _add(MOSFET)
	var motor: ComponentInstance = _add(MOTOR)
	var strip: ComponentInstance = _add(STRIP)
	var digit: ComponentInstance = _add(DIGIT)
	var ldr: ComponentInstance = _add(LDR)
	var lower: ComponentInstance = _add(BIG_RESISTOR)
	var pir: ComponentInstance = _add(PIR)
	var stick: ComponentInstance = _add(JOYSTICK)
	_wire(psu, "POS", motor, "POS")
	_wire(motor, "NEG", fet, "D")
	_wire(fet, "S", psu, "NEG")
	_wire(psu, "NEG", board, "GND")
	_wire(board, "D9", fet, "G")
	_wire(psu, "POS", strip, "VCC")
	_wire(psu, "NEG", strip, "GND")
	_wire(board, "D10", strip, "DIN")
	for i: int in 7:
		var ohm: ComponentInstance = _add_ohm(220.0)
		_wire(board, "D%d" % (i + 2), ohm, "LEAD_A")
		_wire(ohm, "LEAD_B", digit, SevenSegmentBehavior.SEGMENTS[i])
	_wire(digit, "COM1", board, "GND")
	_wire(board, "5V", ldr, "PIN1")
	_wire(ldr, "PIN2", lower, "LEAD_A")
	_wire(lower, "LEAD_B", board, "GND")
	_wire(board, "A0", ldr, "PIN2")
	for part: ComponentInstance in [pir, stick]:
		_wire(board, "5V", part, "VCC")
		_wire(board, "GND", part, "GND")
	_wire(board, "D11", pir, "OUT")
	_wire(board, "A1", stick, "VRX")
	_wire(board, "A2", stick, "VRY")
	_wire(board, "D12", stick, "SW")
	board.set_firmware_code(NEOPIXEL + """Adafruit_NeoPixel strip(8, 10);
const byte DIGITS[10] = {0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F};
uint16_t hue = 0;
unsigned long shown = 0;
void setup() {
  Serial.begin(115200);
  for (int i = 2; i < 10; i++) pinMode(i, OUTPUT);
  pinMode(11, INPUT);
  pinMode(12, INPUT_PULLUP);
  strip.begin();
  strip.setBrightness(60);
}
void loop() {
  int light = analogRead(A0);
  int x = analogRead(A1);
  int y = analogRead(A2);
  analogWrite(9, x / 4);
  for (int i = 0; i < 8; i++) strip.setPixelColor(i, strip.ColorHSV(hue + i * 8192, 255, 255));
  strip.show();
  hue += 700 + y;
  int n = (millis() / 100) % 10;
  for (int i = 0; i < 7; i++) digitalWrite(i + 2, (DIGITS[n] >> i) & 1);
  if (millis() - shown > 200) {
    shown = millis();
    Serial.println(String(light) + " " + String(x) + " " + String(digitalRead(11)) + " " + String(digitalRead(12)));
  }
  delay(20);
}""")
	_inter.toggle_oscilloscope()
	var scope: Oscilloscope = _workshop.get_oscilloscope()
	var panel: OscilloscopePanel = _hud.get_oscilloscope_panel()
	var probes: Array = [[board, "D9"], [board, "D10"], [board, "D2"], [ldr, "PIN2"], [board, "GND"]]
	for i: int in probes.size():
		_check("%s on %s" % [Oscilloscope.PROBE_NAMES[i], probes[i][1]], scope.attach_probe(i, probes[i][0], probes[i][1]))
	_inter.cancel_oscilloscope_step()
	scope.set_time_per_div_sec(0.005)
	panel.set_process(false)
	var nodes_before: int = 0
	_simulate()
	_step(1.0)
	_check_quiet("The bench")
	_check("The motor turns", motor.get_motor_rpm() > 500.0)
	var runtime: McuRuntime = _workshop.get_mcu_simulation().get_runtime(board.instance_id)
	var screen: OscilloscopeScreen = panel.get_screen()
	var frame_usec: Array = []
	var pace: Array = []
	var failed: int = 0
	var clock_ms: int = runtime.get_millis()
	const FRAMES: int = 600
	nodes_before = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for frame: int in FRAMES:
		# A hand on the joystick, the light and the sensor
		if frame % 30 == 0:
			_touch(stick, { JoystickBehavior.AXIS_X: 0.3 + 0.1 * (frame / 30 % 6), JoystickBehavior.AXIS_Y: 0.5 })
			_slide(ldr, LIGHT, 0.2 + 0.1 * (frame / 30 % 7))
		if frame % 240 == 0:
			_touch(pir, { PirBehavior.TRIGGER: 1.0 })
		var from: int = Time.get_ticks_usec()
		# What the app does in one frame: sketch, circuit, recording and the parts that show it
		_workshop._process(1.0 / 60.0)
		screen.show_scope(scope, "")
		for line: int in Oscilloscope.CHANNEL_COUNT + 1:
			screen.get_lines(line)
		if frame % 6 == 0:
			panel._refresh_numbers()
		frame_usec.append(Time.get_ticks_usec() - from)
		pace.append(_get_pace_usec())
		failed = maxi(failed, _sim._network.failed_count)
	pace.sort()
	var slow: float = maxf(float(pace[pace.size() / 2]) / FULL_PACE_USEC, 1.0)
	frame_usec.sort()
	var median: float = float(frame_usec[FRAMES / 2])
	var high: float = float(frame_usec[FRAMES * 95 / 100])
	var share: float = float(runtime.get_millis() - clock_ms) / (FRAMES * 1000.0 / 60.0)
	print("    BENCHMARK full bench, %d frames: median %.2f ms, 95%% %.2f ms, processor at 1/%.2f of full pace, %.1f%% of real time, %d NR failures"
		% [FRAMES, median / 1000.0, high / 1000.0, slow, share * 100.0, failed])
	_check("Median frame: %.0f µs at full pace" % (median / slow), median / slow < FRAME_BUDGET_USEC)
	_check("95 %% of the frames: %.0f µs at full pace" % (high / slow), high / slow < WHOLE_FRAME_USEC)
	_check("The sketch keeps up: %.3f of real time" % share, share > 0.97)
	_check_eq("No Newton-Raphson failures", failed, 0)
	_check("Nodes do not pile up", int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) <= nodes_before)
	_check("The sketch is healthy", runtime.is_running() and not runtime.has_error())
	_check_quiet("After the run")


# ---------------------------------------------------------------------------
# Fit in the window
# ---------------------------------------------------------------------------
func _find_scroll(control: Control) -> ScrollContainer:
	var parent: Node = control.get_parent()
	while parent != null and not parent is ScrollContainer:
		parent = parent.get_parent()
	return parent as ScrollContainer


func _test_layout_fit() -> void:
	for size: Vector2i in SIZES:
		var tag: String = "%dx%d" % [size.x, size.y]
		var window := Rect2(Vector2.ZERO, size)
		await _open_workshop(size)
		var library: ComponentLibrary = _hud.get_component_library()
		library.set_collapsed(false)
		await _frames(10)
		_check("%s: the drawer fits: %s" % [tag, library.get_panel().get_global_rect()], window.encloses(library.get_panel().get_global_rect()))
		_check_eq(tag + ": 41 parts in the drawer", library.get_visible_component_ids().size(), 41)
		for id: String in library.get_visible_component_ids():
			var row: Button = library.get_item_button(id)
			var scroll: ScrollContainer = _find_scroll(row)
			scroll.ensure_control_visible(row)
			await _frames(1)
			_check("%s: %s can be seen: %s in %s" % [tag, id, row.get_global_rect(), scroll.get_global_rect()],
				scroll.get_global_rect().grow(1.0).encloses(row.get_global_rect()))
		library.set_collapsed(true)

		var inspector: InspectorPanel = _hud.get_inspector_panel()
		for data: ComponentData in _registry.get_all():
			var part: ComponentInstance = _inter.place_component_at_mm(data.id, 0.0, 0.0, 0)
			_inter.select_component(part)
			await _frames(3)
			var rect: Rect2 = inspector.get_panel().get_global_rect()
			_check("%s: the Inspector fits with %s: %s" % [tag, data.id, rect], inspector.get_panel().is_visible_in_tree() and window.encloses(rect))
			_inter.delete_selected()

		_workshop.toggle_controls()
		await _frames(10)
		var controls: ControlsPanel = _hud.get_controls_panel()
		var controls_rect: Rect2 = (controls.get_node("Center/Panel") as Control).get_global_rect()
		_check("%s: the controls fit: %s" % [tag, controls_rect], controls.is_visible_in_tree() and window.encloses(controls_rect))
		_workshop.toggle_controls()
		_close_workshop()

		var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate()
		root.add_child(menu)
		var panel: OpenProjectPanel = menu.get_open_project_panel()
		# A folder of its own, empty like that of a new user: the other tests leave projects in the one of the suite
		var empty_dir: String = _work_dir.path_join("no_projects")
		DirAccess.make_dir_recursive_absolute(empty_dir)
		panel.set_projects_dir(empty_dir)
		panel.open()
		await _frames(5)
		var dialog: Rect2 = (panel.get_node("Center/Panel") as Control).get_global_rect()
		_check("%s: the gallery fits: %s" % [tag, dialog], window.encloses(dialog))
		_check_eq(tag + ": 16 examples", panel.get_example_count(), 16)
		var new_card: Rect2 = panel.get_new_card().get_global_rect()
		var new_label: Control = panel.get_new_card().find_child("NewProjectLabel", true, false)
		_check_eq(tag + ": no saved projects here", panel.get_project_count(), 0)
		_check("%s: the + card holds its words without a saved project: %s" % [tag, new_card], new_card.encloses(new_label.get_global_rect()))
		var list: ScrollContainer = panel.find_child("ExampleScroll", true, false)
		_check(tag + ": the examples scroll", list.get_v_scroll_bar().max_value > list.size.y and not list.get_h_scroll_bar().visible)
		var cards: Array[ProjectCard] = panel.get_example_cards()
		for i: int in cards.size():
			cards[i].grab_focus()
			await _frames(2)
			_check("%s: example %d comes into view" % [tag, i + 1], list.get_global_rect().grow(1.0).encloses(cards[i].get_global_rect()))
		menu.get_parent().remove_child(menu)
		menu.free()
		DirAccess.remove_absolute(empty_dir)
		await _frames()
