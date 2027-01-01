extends SceneTree
## UI & release files: main menu with the live workshop behind it, the built-in example projects
## (validation, loading, simulation, listing, saving a copy), and the files of the public release.
## Run: godot --headless --path . --script res://tests/test_ui_and_release.gd
## Exit code 0 = all passed, 1 = failure.

const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const MENU_SCENE: String = "res://scenes/main/main_menu.tscn"
const TEST_DIR: String = "user://test_ui_and_release_projects"
const VERSION: String = "0.9.8"
const STEP_SEC: float = 0.033

const EYES: String = "01_esp32_c3_robot_eyes"
const DIMMER: String = "02_pwm_dimmer"
const PERFBOARD: String = "03_perfboard_soldered_led"
const STATION: String = "04_esp32_c3_sensor_station"
const NANO_BREADBOARD: String = "05_arduino_nano_9v_breadboard"
const NANO_PERFBOARD: String = "06_arduino_nano_soldered_perfboard"
const RADAR: String = "07_uno_radar_oled"
const SYNTH: String = "08_uno_serial_interrupt_synth"
const GADGET: String = "09_perfboard_oled_enclosure_gadget"
const ROBOT: String = "10_studio_robo_head_hcsr04"
const CONSOLE: String = "11_mini_console_joystick_oled"
const FAN: String = "12_smart_fan_thermostat"
const ALARM: String = "13_night_motion_alarm"
const INDICATOR: String = "14_ws2812b_7seg_indicator"
const DUAL_UART_LCD: String = "15_dual_board_uart_lcd"
const COLOR_TFT_DASH: String = "16_color_tft_matrix_dashboard"
const CODE_LOCK: String = "17_keypad_code_lock"
const WEATHER_STATION: String = "18_dht22_weather_station"
const MOTOR_BOX: String = "19_l298n_dc_motor_controller"
const TURNTABLE: String = "20_stepper_turntable_dial"
## Parts of each example, sorted by ID.
const EXAMPLES: Dictionary = {
	EYES: ["esp32_c3_supermini", "oled_ssd1306_096"],
	DIMMER: ["esp32_wroom_32", "led_5mm_red", "potentiometer_10k", "resistor_220"],
	PERFBOARD: [
		"button_tactile_6mm", "led_5mm_red", "perfboard_50x70", "power_supply_5v", "resistor_220",
	],
	STATION: [
		"esp32_c3_supermini", "resistor_10k", "resistor_220", "sensor_ds18b20", "sensor_hcsr04", "servo_sg90",
	],
	NANO_BREADBOARD: [
		"arduino_nano", "battery_9v", "breadboard_830", "led_5mm_red", "resistor_220", "switch_toggle",
	],
	NANO_PERFBOARD: [
		"arduino_nano", "battery_9v", "led_5mm_red", "perfboard_50x70", "resistor_220", "switch_toggle",
	],
	RADAR: [
		"arduino_uno", "breadboard_830", "buzzer_piezo_5v", "oled_ssd1306_096", "sensor_hcsr04", "servo_sg90",
	],
	SYNTH: ["arduino_uno", "breadboard_830", "button_tactile_6mm", "buzzer_piezo_5v"],
	GADGET: [
		"button_tactile_6mm", "esp32_c3_supermini", "led_5mm_red", "oled_ssd1306_096", "perfboard_50x70", "resistor_220",
		"switch_toggle",
	],
	ROBOT: [
		"button_tactile_6mm", "esp32_c3_supermini", "led_5mm_red", "oled_ssd1306_096", "perfboard_50x70", "resistor_10k",
		"resistor_220", "resistor_220", "sensor_hcsr04",
	],
	CONSOLE: ["buzzer_piezo_5v", "esp32_c3_supermini", "joystick_ky023", "oled_ssd1306_096", "perfboard_50x70"],
	FAN: [
		"arduino_uno", "breadboard_830", "diode_1n4007", "led_5mm_red", "mosfet_n_irlz44n", "motor_dc_3_6v", "power_supply_5v",
		"resistor_220", "resistor_220", "resistor_220", "sensor_ds18b20",
	],
	ALARM: [
		"arduino_uno", "breadboard_830", "buzzer_piezo_5v", "diode_1n4007", "led_5mm_red", "relay_5v_spdt", "resistor_220",
		"resistor_220", "resistor_220", "sensor_ldr", "sensor_pir_hc_sr501", "transistor_npn_2n2222",
	],
	INDICATOR: [
		"arduino_uno", "breadboard_830", "button_tactile_6mm", "display_7seg_1digit", "resistor_220", "resistor_220",
		"resistor_220", "resistor_220", "resistor_220", "resistor_220", "resistor_220", "ws2812b_strip_8",
	],
	DUAL_UART_LCD: [
		"arduino_nano", "arduino_nano", "display_7seg_4digit_tm1637", "lcd_16x2_i2c", "sensor_ds18b20",
	],
	COLOR_TFT_DASH: [
		"arduino_uno", "joystick_ky023", "led_matrix_8x8", "tft_spi_160x128", "ws2812b_ring_12",
	],
	CODE_LOCK: [
		"arduino_uno", "breadboard_830", "buzzer_piezo_5v", "keypad_4x4", "lcd_16x2_i2c",
		"led_5mm_red", "led_5mm_rgb", "resistor_220", "resistor_220", "servo_sg90",
	],
	WEATHER_STATION: [
		"arduino_uno", "lcd_16x2_i2c", "rotary_encoder_ky040", "sensor_dht22", "sensor_mpu6050",
	],
	MOTOR_BOX: [
		"arduino_nano", "battery_aa_1v5", "battery_aa_1v5", "battery_aa_1v5", "battery_aa_1v5",
		"button_tactile_6mm", "driver_l298n", "led_5mm_rgb", "motor_dc_3_6v", "perfboard_50x70",
		"potentiometer_10k", "resistor_220", "resistor_220", "resistor_220", "switch_toggle",
	],
	TURNTABLE: [
		"arduino_nano", "button_tactile_6mm", "button_tactile_6mm", "driver_uln2003",
		"lcd_16x2_i2c", "perfboard_50x70", "power_supply_5v", "stepper_28byj48",
	],
}

const INCLUDED: PackedStringArray = [
	"*.json", "*.glb", "*.png", "*.svg", "*.ttf", "*.otf", "*.ogg",
	"*-OFL.txt",
]
const EXCLUDED: PackedStringArray = ["tests/*", "docs/*", "*.md", "exports/*"]
## The only Markdown files that public files may refer to.
const PUBLIC_DOCS: PackedStringArray = [
	"README.md", "CHANGELOG.md", "CONTRIBUTING.md", "CREDITS.md", "architecture.md",
]

var _checks: int = 0
var _failures: int = 0
var _registry: ComponentRegistry
var _workshop: Node3D
var _inter: WorkbenchInteraction
var _sim: CircuitSimulator


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var orphans_before: int = _orphans()
	_registry = ComponentRegistry.new()
	_registry.load_from_directory()

	await _test_menu()
	_test_example_files()
	await _test_panel()
	await _test_robot_eyes()
	await _test_dimmer()
	await _test_perfboard()
	await _test_station()
	await _test_nano(NANO_BREADBOARD, 330.0)
	await _test_nano(NANO_PERFBOARD, 470.0)
	await _test_menu_to_saved_copy()
	_test_project_settings()
	_test_export_preset()
	_test_public_files()
	_test_font_choice()

	await _frames()
	_check("No orphan nodes are left", _orphans() <= orphans_before)
	print("=== Menu, Examples & Release Tests: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("  FAIL: %s" % label)


func _check_eq(label: String, got: Variant, wanted: Variant) -> void:
	_check("%s (got %s, wanted %s)" % [label, got, wanted], got == wanted)


func _orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _frames(count: int = 3) -> void:
	for i: int in count:
		await process_frame


static func _example_path(stem: String) -> String:
	return ProjectSerializer.EXAMPLES_DIR.path_join(stem + ProjectSerializer.FILE_EXTENSION)


# ---------------------------------------------------------------- Main menu

func _open_menu() -> Control:
	var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate() as Control
	root.add_child(menu)
	return menu


func _close(node: Node) -> void:
	node.get_parent().remove_child(node)
	node.free()


func _test_menu() -> void:
	var state: SceneState = (load(MENU_SCENE) as PackedScene).get_state()
	_check_eq("main_menu.tscn has one node", state.get_node_count(), 1)
	_check_eq("Its root is a Control", state.get_node_type(0), &"Control")

	var menu: Control = _open_menu()
	await _frames()
	for node_name: String in [
		"NewWorkshopButton", "OpenProjectButton", "SettingsButton", "ExitButton", "SettingsPanel",
		"OpenProjectPanel",
	]:
		_check(node_name + " exists", menu.find_child(node_name, true, false) != null)
	_check_eq("The version is shown", (menu.find_child("Version", true, false) as Label).text, "v" + VERSION)

	var showcase: MenuShowcase = menu.get_node_or_null("MenuShowcase") as MenuShowcase
	_check("The live workshop is there", showcase != null and showcase.is_visible_in_tree())
	_check("The old backdrop with its video is gone", menu.get_node_or_null("MenuBackdrop") == null
		and menu.find_children("*", "VideoStreamPlayer", true, false).is_empty())
	if showcase != null:
		_check("Its camera is the one that is seen", showcase.get_camera().is_current())
		_check("There is something on the bench", not showcase.get_parts().is_empty())
	_close(menu)
	for i: int in 3:
		menu = _open_menu()
		await process_frame
		_close(menu)
	_check("Opening the menu again and again is safe", true)


# ---------------------------------------------------------------- Examples

func _test_example_files() -> void:
	var found: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_check_eq("The examples, in order", found.map(func(entry: Dictionary) -> String: return entry["file_name"]),
		EXAMPLES.keys().map(func(stem: String) -> String: return stem + ProjectSerializer.FILE_EXTENSION))
	var names: Dictionary = {}
	for stem: String in EXAMPLES:
		var tag: String = stem + ": "
		var loaded: Dictionary = ProjectSerializer.load_project_file(_example_path(stem), _registry)
		_check(tag + "valid %s" % loaded["error"], loaded["ok"])
		if not loaded["ok"]:
			continue
		names[loaded["project_name"]] = true
		var data: Dictionary = loaded["data"]
		_check_eq(tag + "schema version", int(data["schema_version"]), 1)
		var parts: Array = data["components"].map(
			func(entry: Dictionary) -> String: return entry["component_id"])
		parts.sort()
		_check_eq(tag + "parts", parts, EXAMPLES[stem])
		for entry: Dictionary in data["components"]:
			var pos_mm: Vector3 = ProjectSerializer.parse_pos_mm(entry["pos_mm"])["pos_mm"]
			# Mounted parts stand on their board, which is on the mat itself
			_check(tag + entry["instance_id"] + " stands on the mat, in mm",
				WorkbenchBuilder.is_on_esd_mat(pos_mm.x, pos_mm.z)
				and (pos_mm.y > WorkbenchBuilder.ESD_MAT_TOP_Y_MM if entry.has("mount")
				else pos_mm.y == WorkbenchBuilder.ESD_MAT_TOP_Y_MM))
	_check_eq("Every example has its own name", names.size(), EXAMPLES.size())


func _test_panel() -> void:
	_remove_test_dir()
	var menu: Control = _open_menu()
	var panel: OpenProjectPanel = menu.call("get_open_project_panel")
	panel.set_projects_dir(TEST_DIR)
	panel.open()
	await _frames()
	_check_eq("Without saved projects: count", panel.get_project_count(), 0)
	_check("Without saved projects: message", (panel.find_child("EmptyStateLabel", true, false) as Label).visible)
	_check_eq("Without saved projects: examples are there", panel.get_example_count(), EXAMPLES.size())
	var open_selected: Button = panel.find_child("OpenSelectedButton", true, false) as Button
	_check("Without saved projects: nothing is selected", panel.get_selected_project_path().is_empty()
		and open_selected.disabled)

	for i: int in 2:
		var saved: Dictionary = ProjectSerializer.save_project("mine_%d" % i, [], [], TEST_DIR)
		_check("A project is saved", saved["ok"])
	panel.refresh_list()
	await _frames()
	_check_eq("Only saved projects are counted", panel.get_project_count(), 2)
	_check_eq("The label counts them too", (panel.find_child("CountLabel", true, false) as Label).text, "2 saved projects")
	_check("Entries are saved projects", panel.get_entries().all(
		func(entry: Dictionary) -> bool: return String(entry["path"]).begins_with(TEST_DIR)))
	_check_eq("The first saved project is selected", panel.get_selected_index(), 0)
	_check("Its path is in the projects folder", panel.get_selected_project_path().begins_with(TEST_DIR))
	var saved_list: Node = panel.find_child("ProjectList", true, false)
	var example_list: Node = panel.find_child("ExampleList", true, false)
	_check_eq("Saved rows", saved_list.get_child_count(), 2)
	_check_eq("Example rows", example_list.get_child_count(), EXAMPLES.size())
	_check_eq("The section has a title", (panel.find_child("ExampleHeading", true, false) as Label).text, "Example Projects")
	_check("Examples are below the saved projects",
		(panel.find_child("ExampleSection", true, false) as Control).get_global_rect().position.y
		>= (panel.find_child("ProjectScroll", true, false) as Control).get_global_rect().end.y)
	_check("The dialog fits the window", panel.get_global_rect().encloses(
		(panel.get_node("Center/Panel") as Control).get_global_rect()))

	var heard: Array[String] = []
	panel.project_selected.connect(func(path: String) -> void: heard.append(path))
	panel.project_selected.disconnect(Callable(menu, "_on_project_selected"))
	for i: int in EXAMPLES.size():
		var path: String = _example_path(EXAMPLES.keys()[i])
		var item: Button = panel.find_child("ExampleItemButton_%d" % i, true, false) as Button
		item.pressed.emit()
		_check_eq("Example %d: a click selects it" % i, panel.get_selected_project_path(), path)
		_check("Example %d: it is the only selection" % i, item.button_pressed
			and panel.get_selected_example_index() == i and panel.get_selected_index() == -1
			and not (panel.find_child("ProjectItemButton_0", true, false) as Button).button_pressed)
		_check("Example %d: readable name (%s)" % [i, item.text], not item.text.contains("_"))
		heard.clear()
		open_selected.pressed.emit()
		(panel.find_child("LoadExampleButton_%d" % i, true, false) as Button).pressed.emit()
		_check_eq("Example %d: both buttons open it" % i, heard, [path, path] as Array[String])
	_check("Selecting a saved project works as before", panel.select_project_by_index(1)
		and panel.get_selected_index() == 1 and panel.get_selected_example_index() == -1
		and panel.get_selected_project_path().begins_with(TEST_DIR))
	_check("A wrong example index selects nothing", not panel.select_example_by_index(EXAMPLES.size())
		and panel.get_selected_project_path().is_empty())
	_close(menu)
	_remove_test_dir()


func _remove_test_dir() -> void:
	for file_name: String in DirAccess.get_files_at(TEST_DIR) if DirAccess.dir_exists_absolute(TEST_DIR) else []:
		DirAccess.remove_absolute(TEST_DIR.path_join(file_name))
	if DirAccess.dir_exists_absolute(TEST_DIR):
		DirAccess.remove_absolute(TEST_DIR)


# ---------------------------------------------------------------- Examples in the workshop

func _attach(workshop: Node3D) -> void:
	_workshop = workshop
	_workshop.set_process(false)
	_inter = _workshop.call("get_interaction")
	_sim = _workshop.call("get_simulator")


## Opens an example the way the main menu does and starts it with P.
func _open_example(stem: String) -> void:
	ProjectSerializer.request_open_project(_example_path(stem))
	var workshop: Node3D = (load(WORKSHOP_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(workshop)
	_attach(workshop)
	await _frames()
	var hud: WorkshopHUD = _workshop.call("get_hud")
	_check(stem + ": loads (%s)" % hud.get_toast_text(), hud.is_toast_visible() and not hud.is_toast_error())
	var data: Dictionary = ProjectSerializer.load_project_file(_example_path(stem), _registry)["data"]
	_check_eq(stem + ": all parts", _inter.get_placed_components().size(), (data["components"] as Array).size())
	_check_eq(stem + ": all wires", (_workshop.call("get_wire_manager") as WireManager).get_wire_count(),
		(data["wires"] as Array).size())
	_check(stem + ": no short while editing", not (_workshop.call("get_circuit_graph") as CircuitGraph).has_short_circuit())
	_press_p()
	_check(stem + ": P starts the simulation", bool(_workshop.call("is_simulating")))
	_check_healthy(stem)


func _press_p() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_P
		event.physical_keycode = KEY_P
		event.pressed = pressed
		root.push_input(event, true)


func _run_for(seconds: float) -> void:
	for i: int in ceili(seconds / STEP_SEC):
		_workshop.call("step_mcu_simulation", STEP_SEC)


func _check_healthy(stem: String) -> void:
	_check(stem + ": no short circuit", not _sim.has_short_circuit())
	_check(stem + ": no overcurrent", not _sim.has_overcurrent())
	for comp: ComponentInstance in _inter.get_placed_components():
		if not comp.is_mcu_board():
			continue
		_check(stem + ": the board has a sketch", McuSimulation.has_sketch(comp))
		var runtime: McuRuntime = (_workshop.call("get_mcu_simulation") as McuSimulation).get_runtime(comp.instance_id)
		_check(stem + ": the sketch runs %s" % runtime.get_error(), runtime.is_running() and not runtime.has_error())
	_check(stem + ": nothing on the serial monitor is an error", not _serial().contains("[ERROR]"))


func _close_example(stem: String) -> void:
	_check_healthy(stem)
	_press_p()
	_check(stem + ": P stops it", not bool(_workshop.call("is_simulating")))
	_close(_workshop)
	await process_frame


func _serial() -> String:
	return (_workshop.call("get_hud") as WorkshopHUD).get_code_editor_panel().get_serial_text()


func _part(component_id: String) -> ComponentInstance:
	for comp: ComponentInstance in _inter.get_placed_components():
		if comp.component_data.id == component_id:
			return comp
	return null


func _test_robot_eyes() -> void:
	await _open_example(EYES)
	var oled: ComponentInstance = _part("oled_ssd1306_096")
	var pictures: Dictionary = {}
	var areas: Array[int] = []
	for i: int in 600: # 20 s
		_run_for(STEP_SEC)
		var frame: PackedByteArray = oled.get_oled_screen().get_frame()
		pictures[frame] = true
		areas.append(frame.count(255))
	_check("Eyes: the display is on", oled.is_oled_powered() and oled.get_oled_screen().is_on())
	_check("Eyes: they are drawn all the time (%d px at least)" % areas.min(), areas.min() > 50)
	_check("Eyes: open eyes are large (%d px)" % areas.max(), areas.max() > 2000)
	_check("Eyes: they blink", areas.min() < 400)
	_check("Eyes: the animation is smooth (%d pictures in 600 frames)" % pictures.size(), pictures.size() > 100)
	await _close_example(EYES)


func _test_dimmer() -> void:
	await _open_example(DIMMER)
	var pot: ComponentInstance = _part("potentiometer_10k")
	var led: ComponentInstance = _part("led_5mm_red")
	var levels: Array[float] = []
	for wiper: float in [0.0, 0.5, 1.0]:
		_inter.set_wiper_position(pot, wiper)
		_run_for(0.2)
		levels.append(float(_sim.get_led_state(led.instance_id).get("brightness", 0.0)))
	levels.sort()
	_check("Dimmer: the LED follows the knob %s" % [levels], levels[0] == 0.0 and levels[1] > 0.1
		and levels[2] > levels[1] + 0.1)
	_check("Dimmer: turned up at the end", led.is_led_lit())
	await _close_example(DIMMER)


func _test_perfboard() -> void:
	await _open_example(PERFBOARD)
	var solder: SolderData = _part("perfboard_50x70").get_solder()
	_check("Perfboard: has pads and bridges", solder.get_pads().size() > 8 and solder.get_bridges().size() > 8)
	var wires: Array[WireInstance] = (_workshop.call("get_wire_manager") as WireManager).get_wires()
	_check("Perfboard: every wire ends in solder", wires.all(
		func(wire: WireInstance) -> bool: return wire.get_contact_keys().size() == 2))
	var led: ComponentInstance = _part("led_5mm_red")
	var button: ComponentInstance = _part("button_tactile_6mm")
	_check("Perfboard: dark at first", not led.is_led_lit())
	_workshop.call("_on_interactive_component_clicked", button)
	_check("Perfboard: the button lights the LED", led.is_led_lit() and not led.is_led_overcurrent())
	_check_healthy(PERFBOARD)
	_workshop.call("_on_interactive_component_clicked", button)
	_check("Perfboard: and turns it off", not led.is_led_lit())
	await _close_example(PERFBOARD)


func _test_station() -> void:
	await _open_example(STATION)
	var servo: ComponentInstance = _part("servo_sg90")
	var sonar: ComponentInstance = _part("sensor_hcsr04")
	var thermo: ComponentInstance = _part("sensor_ds18b20")
	_check("Station: both sensors are readable", _sim.get_sensor_state(thermo.instance_id)["readable"]
		and _sim.get_distance_sensor_state(sonar.instance_id)["readable"])
	_check("Station: the servo has power and a signal", servo.is_servo_powered()
		and _sim.get_servo_state(servo.instance_id)["driven"])
	for reading: Array in [[10.0, 18.0], [100.0, 180.0], [300.0, 180.0], [50.0, 90.0]]:
		_inter.set_distance_cm(sonar, reading[0])
		_run_for(2.0)
		_check_eq("Station: horn at %.0f cm" % reading[0], servo.get_servo_angle_deg(), reading[1])
	_check("Station: temperature and distance are printed", _serial().contains(
		"Temp: %.2f C | Distance: 50.00 cm | Servo: 90" % thermo.get_temperature_c()))
	_inter.set_temperature_c(thermo, 55.0)
	_run_for(1.0)
	_check("Station: a hot sensor is reported", _serial().contains("Temp: 55.00 C HOT"))
	await _close_example(STATION)


## The Nano runs from its battery alone, and the toggle switch turns it off and on.
func _test_nano(stem: String, ohm: float) -> void:
	await _open_example(stem)
	var nano: ComponentInstance = _part("arduino_nano")
	var led: ComponentInstance = _part("led_5mm_red")
	_check(stem + ": USB power is off", not (nano.get_behavior() as McuBoardBehavior).is_usb_powered)
	_check_eq(stem + ": resistor", _part("resistor_220").get_behavior().get_value(ResistorBehavior.RESISTANCE), ohm)
	for id: String in ["arduino_nano", "switch_toggle", "resistor_220", "led_5mm_red"]:
		_check("%s: %s is mounted" % [stem, id], _part(id).is_mounted())
	var switch_part: ComponentInstance = _part("switch_toggle")
	for powered: bool in [false, true]:
		_workshop.call("_on_interactive_component_clicked", switch_part)
		var lit: Dictionary = {}
		for i: int in 90: # 3 s
			_run_for(STEP_SEC)
			lit[led.is_led_lit()] = true
		_check_eq("%s: powered with the switch at %s" % [stem, powered], _sim.is_board_powered(nano.instance_id), powered)
		_check_eq("%s: the LED goes on and off only with power" % stem, lit.has(true), powered)
		_check(stem + ": it is dark at times", lit.has(false))
	await _close_example(stem)


## Main menu -> Load on an example -> workshop -> Save, which must create a copy.
func _test_menu_to_saved_copy() -> void:
	var path: String = _example_path(EYES)
	var before: PackedByteArray = FileAccess.get_file_as_bytes(path)
	change_scene_to_file(MENU_SCENE)
	await _frames()
	(current_scene.find_child("OpenProjectButton", true, false) as Button).pressed.emit()
	(current_scene.find_child("LoadExampleButton_0", true, false) as Button).pressed.emit()
	await _frames()
	_check_eq("Load opens the workshop", current_scene.scene_file_path, WORKSHOP_SCENE)
	_attach(current_scene as Node3D)
	_check_eq("The example is on the bench", _inter.get_placed_components().size(), 2)
	_check_eq("Saving goes to the user's folder", _workshop.call("get_projects_dir"), "user://projects")

	_workshop.call("set_projects_dir", TEST_DIR)
	var project_name: String = _workshop.call("get_current_project_name")
	_inter.clear_workbench()
	_workshop.call("_on_save_project_requested", project_name)
	_check("Save writes a copy", FileAccess.file_exists(ProjectSerializer.make_project_path(project_name, TEST_DIR)))
	for dir_path: String in [ProjectSerializer.EXAMPLES_DIR, ProjectSerializer.EXAMPLES_DIR + "/"]:
		_check("The examples folder is refused",
			not (_workshop.call("save_project", EYES, dir_path) as Dictionary)["ok"])
	_check("The example is unchanged", FileAccess.get_file_as_bytes(path) == before)
	_check_eq("No example was added", DirAccess.get_files_at(ProjectSerializer.EXAMPLES_DIR).size(), EXAMPLES.size())
	unload_current_scene()
	await _frames()
	_remove_test_dir()


# ---------------------------------------------------------------- Release files

func _test_project_settings() -> void:
	_check_eq("Project version", ProjectSettings.get_setting("application/config/version"), VERSION)
	_check_eq("Project icon", ProjectSettings.get_setting("application/config/icon"), "res://assets/icon.svg")
	var icon: Texture2D = load("res://assets/icon.svg") as Texture2D
	_check("The icon is a square picture", icon != null and icon.get_width() == icon.get_height()
		and icon.get_width() >= 128)


static func _filters(preset: ConfigFile, key: String) -> PackedStringArray:
	var filters: PackedStringArray = []
	for part: String in String(preset.get_value("preset.0", key, "")).split(",", false):
		filters.append(part.strip_edges())
	return filters


func _test_export_preset() -> void:
	var preset := ConfigFile.new()
	_check_eq("export_presets.cfg can be read", preset.load("res://export_presets.cfg"), OK)
	_check_eq("Platform", preset.get_value("preset.0", "platform", ""), "Windows Desktop")
	_check_eq("File", preset.get_value("preset.0", "export_path", ""), "exports/MicroLab3D.exe")
	_check_eq("Architecture", preset.get_value("preset.0.options", "binary_format/architecture", ""), "x86_64")
	var included: PackedStringArray = _filters(preset, "include_filter")
	for filter: String in INCLUDED:
		_check("Exported: " + filter, included.has(filter))
	var excluded: PackedStringArray = _filters(preset, "exclude_filter")
	for filter: String in EXCLUDED:
		_check("Not exported: " + filter, excluded.has(filter))
	var ignored: PackedStringArray = FileAccess.get_file_as_string("res://.gitignore").split("\n")
	_check("Git ignores exports/ but not the preset", ignored.has("exports/")
		and not ignored.has("export_presets.cfg"))


func _test_public_files() -> void:
	var expected: Dictionary = {
		"LICENSE": [
			"PolyForm Noncommercial License 1.0.0", "Required Notice:", "Olexander Chernychenko (peperotnik)",
			"## Noncommercial Purposes", "## Patent Defense", "## No Liability", "## Definitions",
		],
		"CONTRIBUTING.md": ["## Contributor license", "commercial distribution", "Steam", "sublicensable"],
		"CREDITS.md": [
			"esp32_wroom_32.glb", "CC BY", "esp32_c3_supermini.glb", "breadboard_830.glb", "CC0", "Fira Sans",
			"JetBrains Mono", "Open Font License", "Godot Engine", "MIT",
		],
		"README.md": ["Godot 4.8", "## Controls", "## License", "PolyForm Noncommercial", VERSION],
		"CHANGELOG.md": ["## [%s]" % VERSION, "## [0.3.0]", "### Added"],
	}
	for file_name: String in expected:
		var text: String = FileAccess.get_file_as_string("res://" + file_name)
		_check(file_name + " exists", not text.is_empty())
		for phrase: String in expected[file_name]:
			_check("%s mentions '%s'" % [file_name, phrase], text.contains(phrase))
	_check("The model without a free license is gone",
		not FileAccess.file_exists("res://assets/models/boards/esp32_s3_devkitc.glb"))

	var public_files: PackedStringArray = expected.keys()
	public_files.append("docs/architecture.md")
	_collect_files("scripts", public_files)
	_collect_files("data", public_files)
	_check("The search covers the scripts (%d files)" % public_files.size(), public_files.size() > 60)
	var markdown_name := RegEx.create_from_string("[A-Za-z0-9_-]+\\.md\\b")
	var private_references: PackedStringArray = []
	for file_name: String in public_files:
		var text: String = FileAccess.get_file_as_string("res://" + file_name)
		for found: RegExMatch in markdown_name.search_all(text):
			if not PUBLIC_DOCS.has(found.get_string()):
				private_references.append("%s -> %s" % [file_name, found.get_string()])
	_check("Public files refer to public documents only %s" % [private_references], private_references.is_empty())


func _collect_files(dir_path: String, files: PackedStringArray) -> void:
	for file_name: String in DirAccess.get_files_at("res://" + dir_path):
		if file_name.get_extension() in ["gd", "json"]:
			files.append(dir_path.path_join(file_name))
	for sub_dir: String in DirAccess.get_directories_at("res://" + dir_path):
		_collect_files(dir_path.path_join(sub_dir), files)


func _test_font_choice() -> void:
	var files: PackedStringArray = [
		"Inter-Italic-VariableFont_opsz,wght.ttf", "Inter-VariableFont_opsz,wght.ttf",
		"JetBrainsMono-Italic-VariableFont_wght.ttf", "JetBrainsMono-VariableFont_wght.ttf", "OFL.txt",
	]
	_check_eq("The upright UI font wins", ThemeBuilder.pick_font_file(files, false), files[1])
	_check_eq("The upright code font wins", ThemeBuilder.pick_font_file(files, true), files[3])
	var bundled: Dictionary = {
		"Fira Sans": [ThemeBuilder.build_ui_font(), "FiraSans-OFL.txt"],
		"JetBrains Mono": [ThemeBuilder.build_monospace_font(), "JetBrainsMono-OFL.txt"],
	}
	for font_name: String in bundled:
		var font := bundled[font_name][0] as FontFile
		_check(font_name + " is bundled and used, upright and regular", font != null
			and font.get_font_name() == font_name and font.get_font_weight() == 400
			and not font.get_font_style() & TextServer.FONT_ITALIC)
		_check(font_name + " comes with its license", FileAccess.get_file_as_string(
			ThemeBuilder.FONT_DIR.path_join(bundled[font_name][1])).contains("SIL OPEN FONT LICENSE"))
