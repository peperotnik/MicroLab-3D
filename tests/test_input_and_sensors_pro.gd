extends SceneTree
## Pro Input & Sensors: unified end-to-end verification suite (v0.9.5):
##   1. Release metadata consistency (project.godot, export_presets.cfg, MainMenu, README.md,
##      CHANGELOG.md) + OpenProjectPanel gallery layout fit at 1600x900 & 1920x1080 (en + uk).
##   2. Full catalog verification: registered components, 5 categories, 6 pin types, presets,
##      cutout parts, specs & Panel-Mount validity for the 4 input & sensor parts
##      (rotary_encoder_ky040, keypad_4x4, sensor_dht22, sensor_mpu6050), plus 100% EN+UK translation
##      coverage & trademark cleanliness.
##   3. InspectorPanel idle node count <= 500 and clean lazy mount/unmount with zero orphan leaks
##      and zero node growth across repeated select/deselect cycles of all 4 input & sensor parts.
##   4. Full simulation of 17_keypad_code_lock.microlab.json: wrong PIN denied & locked (0 deg),
##      correct PIN (1234#) unlocks servo (90 deg), lights green LED, updates LCD; * re-locks (0 deg);
##      0 warnings; transient res:// safety (no copy-on-edit / autosave on keypad operation).
##   5. Full simulation of 18_dht22_weather_station.microlab.json: live DHT22 temp/humidity -> LCD,
##      rotary encoder SW C/F toggle + detent page switch, MPU6050 tilt I2C telemetry + oscilloscope
##      LiveBusDecoder I2C frames (0x68 & 0x27); 0 warnings; transient res:// safety.
##   6. Mandatory binary .stl watertight audit with all 3 panel-mountable input & sensor parts
##      (rotary_encoder_ky040, keypad_4x4, sensor_dht22) mounted on lid/walls via
##      StlExporter.parse_binary_stl() + EnclosureMeshValidator (0 open edges, 0 non-manifold edges,
##      0 degenerate triangles, positive signed volume, min_z == 0.0).
##   7. Save/load round-trip with all 4 input & sensor parts + all built-in examples and
##      legacy .microlab.json fixtures simulating with 0 errors and 0 warnings.
##
## Run alone, because it measures time: godot --headless --path . --script res://tests/test_input_and_sensors_pro.gd

const VERSION: String = "0.9.8"
const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const MENU_SCENE: String = "res://scenes/main/main_menu.tscn"
const UK_TRANS_PATH: String = "res://assets/translations/microlab.uk.translation"
const SIZES: Array[Vector2i] = [Vector2i(1600, 900), Vector2i(1920, 1080)]
const GRIDS: PackedStringArray = ["breadboard_830", "perfboard_50x70"]
const INPUT_SENSOR_PARTS: PackedStringArray = [
	"rotary_encoder_ky040", "keypad_4x4", "sensor_dht22", "sensor_mpu6050",
]
const INPUT_SENSOR_PANEL_PARTS: PackedStringArray = [
	"rotary_encoder_ky040", "keypad_4x4", "sensor_dht22",
]
const EX17: String = "17_keypad_code_lock"
const EX18: String = "18_dht22_weather_station"
const SAVES_DIR: String = "res://tests/fixtures/saves/"
const OTHER_SAVES: PackedStringArray = [
	"res://tests/fixtures/flat_gadget.microlab.json",
	"res://tests/fixtures/v0_7_0_semiconductor_bench.microlab.json",
	"res://tests/fixtures/v0_8_0_lab_bench.microlab.json",
]
const CH1: int = Oscilloscope.Probe.CH1
const CH2: int = Oscilloscope.Probe.CH2

var _work_dir: String = "user://test_input_and_sensors_pro_%d" % OS.get_process_id()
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
var _scope: Oscilloscope
var _serial: PackedStringArray = []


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
		_test_release_and_gallery_fit,
		_test_catalog_panel_mount_and_localization,
		_test_inspector_idle_and_lazy_lifecycle,
		_test_example_17_code_lock_e2e,
		_test_example_18_weather_station_e2e,
		_test_binary_stl_watertight_panel_parts,
		_test_roundtrip_all_18_examples_and_legacy,
	]:
		if OS.get_cmdline_user_args().is_empty() or OS.get_cmdline_user_args().has(String(test.get_method())):
			var from: int = Time.get_ticks_msec()
			await test.call()
			_close_workshop()
			print("  %s: %d ms" % [test.get_method(), Time.get_ticks_msec() - from])

	TranslationServer.set_locale("en")
	_cleanup_dir(_work_dir)
	DirAccess.remove_absolute(_settings_path)
	_settings.config_path = old_config
	root.content_scale_size = old_scale_size
	await _frames(5)
	_check_eq("No orphan nodes", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	_check_eq("No tweens left", get_processed_tweens().size(), 0)
	_check_eq("No warnings or errors", _log.lines, PackedStringArray())
	OS.remove_logger(_log)
	if _failures == 0:
		print("=== Pro Input & Sensors Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Pro Input & Sensors Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("  FAIL: %s" % label)


func _check_eq(label: String, actual: Variant, expected: Variant) -> void:
	_check("%s (got %s, expected %s)" % [label, str(actual).left(320), str(expected).left(320)], actual == expected)


func _frames(count: int = 3) -> void:
	for _i: int in count:
		await process_frame


static func _example_path(stem: String) -> String:
	return ProjectSerializer.EXAMPLES_DIR.path_join(stem + ProjectSerializer.FILE_EXTENSION)


func _cleanup_dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for file: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	for sub: String in DirAccess.get_directories_at(path):
		_cleanup_dir(path.path_join(sub))
	DirAccess.remove_absolute(path)


func _open_workshop(size: Vector2i = SIZES[0]) -> void:
	_close_workshop()
	root.content_scale_size = size
	root.size = size
	_workshop = (load(WORKSHOP_SCENE) as PackedScene).instantiate()
	root.add_child(_workshop)
	_workshop.set_process(false)
	_workshop.set_projects_dir(_work_dir)
	_hud = _workshop.get_hud()
	_inter = _workshop.get_interaction()
	_wires = _workshop.get_wire_manager()
	_sim = _workshop.get_simulator()
	_scope = _workshop.get_oscilloscope()
	_serial.clear()
	_workshop.get_mcu_simulation().serial_text.connect(func(t: String) -> void: _serial.append(t))
	await _frames()


func _close_workshop() -> void:
	if is_instance_valid(_workshop):
		_workshop.set_simulation_running(false)
		_workshop.get_parent().remove_child(_workshop)
		_workshop.free()
	_workshop = null


func _all_warnings() -> Array:
	return _sim.get_warnings() + _sim.get_ground_warnings() + _sim.get_damage_warnings() + _sim.get_compatibility_warnings()


func _step(sec: float) -> void:
	var n: int = maxi(1, roundi(sec * 60.0))
	for _i: int in n:
		_workshop.step_mcu_simulation(1.0 / 60.0)


func _find_by_id(comp_id: String) -> ComponentInstance:
	for comp: ComponentInstance in _inter.get_placed_components():
		if comp.component_data.id == comp_id:
			return comp
	return null


func _press_pin_keys(kp: ComponentInstance, seq: PackedStringArray) -> void:
	for key: String in seq:
		kp.press_keypad_key(key)
		_step(0.05)
		kp.release_keypad_key(key)
		_step(0.05)


# ---------------------------------------------------------------------------
# 1. Release 0.9.5 & OpenProjectPanel 18-Example Fit (1600x900 & 1920x1080, en + uk)
# ---------------------------------------------------------------------------
func _test_release_and_gallery_fit() -> void:
	_check_eq("project.godot version", str(ProjectSettings.get_setting("application/config/version")), VERSION)
	var presets := ConfigFile.new()
	_check_eq("export_presets.cfg loads", presets.load("res://export_presets.cfg"), OK)
	_check_eq("export file_version", presets.get_value("preset.0.options", "application/file_version", ""), VERSION + ".0")
	_check_eq("export product_version", presets.get_value("preset.0.options", "application/product_version", ""), VERSION + ".0")
	var inc: String = String(presets.get_value("preset.0", "include_filter", ""))
	for pat: String in ["*.json", "*.glb", "*.png", "*.svg", "*.translation", "*.ttf", "*-OFL.txt"]:
		_check("export include_filter covers %s" % pat, inc.contains(pat))
	_check("README.md names Version %s" % VERSION, FileAccess.get_file_as_string("res://README.md").contains("**Version %s**" % VERSION))
	_check("CHANGELOG.md has ## [%s]" % VERSION, FileAccess.get_file_as_string("res://CHANGELOG.md").contains("## [%s]" % VERSION))

	for locale: String in ["en", "uk"]:
		TranslationServer.set_locale(locale)
		for size: Vector2i in SIZES:
			root.content_scale_size = size
			root.size = size
			var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate()
			root.add_child(menu)
			await _frames()
			_check_eq("%s %s MainMenu version badge" % [locale, size],
				(menu.find_child("Version", true, false) as Label).text, "v" + VERSION)
			var panel: OpenProjectPanel = menu.get_open_project_panel()
			var empty_dir: String = _work_dir.path_join("empty_%s_%d" % [locale, size.x])
			DirAccess.make_dir_recursive_absolute(empty_dir)
			panel.set_projects_dir(empty_dir)
			panel.open()
			await _frames(4)
			var window := Rect2(Vector2.ZERO, Vector2(size))
			var dialog: Rect2 = (panel.get_node("Center/Panel") as Control).get_global_rect()
			_check("%s %s gallery fits inside window" % [locale, size], window.encloses(dialog))
			_check_eq("%s %s gallery lists 20 examples" % [locale, size], panel.get_example_count(), 20)
			var scroll: ScrollContainer = panel.find_child("ExampleScroll", true, false) as ScrollContainer
			_check("%s %s example list scrolls vertically only" % [locale, size],
				scroll.get_v_scroll_bar().max_value > scroll.size.y and not scroll.get_h_scroll_bar().visible)
			var cards: Array[ProjectCard] = panel.get_example_cards()
			for idx: int in [0, 8, 16, 17]:
				cards[idx].grab_focus()
				await _frames(2)
				_check("%s %s example %d scrolls into view" % [locale, size, idx + 1],
					scroll.get_global_rect().grow(1.0).encloses(cards[idx].get_global_rect()))
			menu.get_parent().remove_child(menu)
			menu.free()
			DirAccess.remove_absolute(empty_dir)
			await _frames()
	TranslationServer.set_locale("en")


# ---------------------------------------------------------------------------
# 2. All 45 Components, Cutouts, Panel-Mount Validity & 100% EN/UK Localization
# ---------------------------------------------------------------------------
func _test_catalog_panel_mount_and_localization() -> void:
	_check_eq("48 components loaded", _registry.get_count(), 48)
	_check_eq("0 registry errors", _registry.get_errors().size(), 0)
	_check_eq("5 categories", _registry.get_categories().size(), 5)
	_check_eq("6 pin types", ComponentData.VALID_PIN_TYPES.size(), 6)
	_check_eq("22 firmware presets", FirmwarePresets.PRESET_IDS.size(), 22)

	var parts: Array[ComponentData] = _registry.get_all()
	var cutout_parts: int = 0
	var uk_tr := ResourceLoader.load(UK_TRANS_PATH) as Translation
	_check("uk translation resource loaded", uk_tr != null)

	for data: ComponentData in parts:
		_check("%s has valid specs" % data.id, not data.specs.is_empty() or GRIDS.has(data.id))
		if not data.enclosure_cutouts.is_empty():
			cutout_parts += 1
			for cut: Dictionary in data.enclosure_cutouts:
				_check("%s cutout face valid" % data.id, ComponentData.CUTOUT_FACES.has(cut["face"]))
		var desc_clean: String = data.description.replace("Adafruit_NeoPixel.h", "")
		_check("%s EN copy trademark-clean" % data.id,
			not data.name.containsn("arduino") and not data.name.containsn("neopixel")
			and not desc_clean.containsn("arduino") and not desc_clean.containsn("neopixel"))
		if uk_tr != null:
			var uk_name: String = String(uk_tr.get_message(StringName(data.name)))
			var uk_desc: String = String(uk_tr.get_message(StringName(data.description)))
			var uk_desc_clean: String = uk_desc.replace("Adafruit_NeoPixel.h", "")
			_check("%s has uk name & desc" % data.id,
				not uk_name.is_empty() and not uk_desc.is_empty() and uk_desc != data.description)
			_check("%s UK copy trademark-clean" % data.id,
				not uk_name.containsn("arduino") and not uk_name.containsn("neopixel")
				and not uk_desc_clean.containsn("arduino") and not uk_desc_clean.containsn("neopixel"))
	_check_eq("40 parts define enclosure_cutouts", cutout_parts, 40)

	# Input & sensor component specs & panel-mount contract
	for id: String in INPUT_SENSOR_PANEL_PARTS:
		var d: ComponentData = _registry.get_component(id)
		_check("%s is Sensors, panel_mountable, has cutouts" % id,
			d != null and d.category == "Sensors" and d.is_panel_mountable() and not d.enclosure_cutouts.is_empty())
	var mpu_d: ComponentData = _registry.get_component("sensor_mpu6050")
	_check("sensor_mpu6050 is Sensors, non-panel-mountable, 5V-tolerant I2C",
		mpu_d != null and mpu_d.category == "Sensors" and not mpu_d.is_panel_mountable()
		and mpu_d.enclosure_cutouts.is_empty() and is_equal_approx(float(mpu_d.specs.get("logic_v_tolerant_max", 0.0)), 5.5))

	# Verify 100% EN/UK coverage for Examples 17 & 18 and input/sensor badges/presets
	if uk_tr != null:
		TranslationServer.set_locale("uk")
		var all_examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
		for stem: String in [EX17, EX18]:
			var entry: Dictionary = all_examples.filter(
				func(e: Dictionary) -> bool: return String(e["file_name"]).begins_with(stem)
			)[0]
			var uk_title: String = ProjectCard.get_display_name(entry)
			var uk_desc: String = OpenProjectPanel.get_description(entry)
			var uk_badges: PackedStringArray = OpenProjectPanel.get_badges(entry)
			_check("%s uk title translated ('%s')" % [stem, uk_title],
				not uk_title.is_empty() and uk_title != String(entry["name"]).replace("_", " ")
				and not uk_title.containsn("arduino") and not uk_title.containsn("neopixel"))
			_check("%s uk desc translated" % stem,
				not uk_desc.is_empty() and not uk_desc.containsn("arduino") and not uk_desc.containsn("neopixel"))
			_check_eq("%s has 3 badges" % stem, uk_badges.size(), 3)
		for key: String in [
			"Keypad", "DHT22", "MPU6050", "Encoder",
			"Keypad Code Lock", "DHT22 Weather Station",
			"Rotary Encoder Counter", "4×4 Keypad PIN Reader",
			"DHT22 Climate Monitor", "MPU6050 Tilt & Gyro Monitor",
		]:
			_check("UK catalog has key '%s'" % key, not String(uk_tr.get_message(StringName(key))).is_empty())
		TranslationServer.set_locale("en")


# ---------------------------------------------------------------------------
# 3. InspectorPanel Idle Node Count (<= 500) & Lazy Mount/Unmount Leak Check
# ---------------------------------------------------------------------------
func _test_inspector_idle_and_lazy_lifecycle() -> void:
	await _open_workshop()
	var inspector: InspectorPanel = _hud.get_inspector_panel()
	var idle_nodes: int = inspector.get_node_count()
	print("  [INSPECTOR] idle_nodes=%d / 500" % idle_nodes)
	_check("InspectorPanel idle node count <= 500 (actual=%d)" % idle_nodes, idle_nodes <= 500)
	_check_eq("No lazy sections mounted while idle", inspector.get_active_lazy_section_keys().size(), 0)

	var placed: Dictionary = {}
	var x_mm: float = -120.0
	for id: String in INPUT_SENSOR_PARTS:
		placed[id] = _inter.place_component_at_mm(id, x_mm, 0.0, 0.0)
		x_mm += 80.0
	await _frames(2)

	var expected_keys: Dictionary = {
		"rotary_encoder_ky040": &"rotary_encoder",
		"keypad_4x4": &"keypad_4x4",
		"sensor_dht22": &"dht22",
		"sensor_mpu6050": &"mpu6050",
	}
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	# Repeat 3 full mount/unmount cycles across all 4 input & sensor parts via WorkbenchInteraction
	var deselect_baseline: Dictionary = {}
	for cycle: int in 3:
		for id: String in INPUT_SENSOR_PARTS:
			var comp: ComponentInstance = placed[id]
			_inter.select_component(comp)
			await _frames(2)
			var keys: Array[StringName] = inspector.get_active_lazy_section_keys()
			_check("Cycle %d: %s mounts lazy key %s (got %s)" % [cycle + 1, id, String(expected_keys[id]), str(keys)],
				keys == [expected_keys[id]])
			_inter.select_component(null)
			await _frames(2)
			_check_eq("Cycle %d: %s deselect unmounts all lazy sections" % [cycle + 1, id],
				inspector.get_active_lazy_section_keys().size(), 0)
			var post_nodes: int = inspector.get_node_count()
			_check("Cycle %d: %s post-deselect <= 500 (actual=%d)" % [cycle + 1, id, post_nodes], post_nodes <= 500)
			if not deselect_baseline.has(id):
				deselect_baseline[id] = post_nodes
			else:
				_check_eq("Cycle %d: %s zero node growth after deselect" % [cycle + 1, id], post_nodes, int(deselect_baseline[id]))

	# Collapse while selected must also unmount lazy sections cleanly
	_inter.select_component(placed["sensor_mpu6050"])
	await _frames(2)
	inspector.set_collapsed(true)
	await _frames(2)
	_check_eq("Collapse unmounts lazy sections", inspector.get_active_lazy_section_keys().size(), 0)
	_inter.select_component(null)
	inspector.set_collapsed(false)
	await _frames(3)
	var after_nodes: int = inspector.get_node_count()
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_check("InspectorPanel stays <= 500 after 12 mount/unmount cycles (after=%d)" % after_nodes, after_nodes <= 500)
	_check_eq("InspectorPanel has zero node growth vs MPU6050 deselect baseline", after_nodes, int(deselect_baseline["sensor_mpu6050"]))
	_check("Zero orphan nodes leaked across InspectorPanel lazy cycles (before=%d, after=%d)" % [orphans_before, orphans_after],
		orphans_after <= orphans_before)


# ---------------------------------------------------------------------------
# 4. Full Simulation of 17_keypad_code_lock.microlab.json + res:// Safety
# ---------------------------------------------------------------------------
func _test_example_17_code_lock_e2e() -> void:
	await _open_workshop()
	var path: String = _example_path(EX17)
	var opened: Dictionary = _workshop.open_project(path)
	_check("Ex17 opens cleanly (%s)" % opened.get("error", ""), bool(opened.get("ok", false)))
	await _frames(2)

	var autosave: AutosaveManager = _workshop.get_autosave()
	var uno: ComponentInstance = _find_by_id("arduino_uno")
	var kp: ComponentInstance = _find_by_id("keypad_4x4")
	var lcd: ComponentInstance = _find_by_id("lcd_16x2_i2c")
	var servo: ComponentInstance = _find_by_id("servo_sg90")
	var buzzer: ComponentInstance = _find_by_id("buzzer_piezo_5v")
	var led_green: ComponentInstance = _find_by_id("led_5mm_rgb")
	var led_red: ComponentInstance = _find_by_id("led_5mm_red")
	_check("Ex17 contains Uno, Keypad, LCD, Servo, Buzzer, Green+Red LEDs",
		uno != null and kp != null and lcd != null and servo != null
		and buzzer != null and led_green != null and led_red != null)

	# Verify Flash/SRAM budget on Uno R3
	var rt := McuRuntime.new()
	_check("Ex17 firmware compiles cleanly", rt.load_sketch(uno.get_firmware_code(), uno.component_data))
	var mem: Dictionary = rt.get_memory()
	_check("Ex17 fits inside Uno Flash & SRAM (%s)" % str(mem),
		int(mem["flash_bytes"]) <= int(mem["flash_max"]) and int(mem["sram_bytes"]) <= int(mem["sram_max"]))

	_workshop.set_simulation_running(true)
	_step(0.15)
	_check_eq("Ex17 zero startup warnings", _all_warnings(), [])
	_check("Ex17 starts locked (servo=0 deg, red ON, green OFF)",
		is_equal_approx(servo.get_servo_angle_deg(), 0.0) and led_red.is_led_lit() and not led_green.is_led_lit())
	_check("Ex17 initial LCD shows CODE LOCK", String(lcd.get_lcd_state()["lines"][0]).contains("CODE LOCK"))

	# Wrong PIN (9999#) -> ACCESS DENIED, stays locked at 0 deg
	_press_pin_keys(kp, PackedStringArray(["9", "9", "9", "9", "#"]))
	_check("Ex17 wrong PIN shows ACCESS DENIED on LCD ('%s')" % String(lcd.get_lcd_state()["lines"][0]),
		String(lcd.get_lcd_state()["lines"][0]).contains("DENIED"))
	_check("Ex17 wrong PIN keeps servo locked at 0 deg", is_equal_approx(servo.get_servo_angle_deg(), 0.0))
	_check("Ex17 wrong PIN keeps red LED ON and green LED OFF", led_red.is_led_lit() and not led_green.is_led_lit())

	# Correct PIN (1234#) -> UNLOCKED, servo 90 deg, green LED ON, red LED OFF
	_press_pin_keys(kp, PackedStringArray(["1", "2", "3", "4", "#"]))
	_check("Ex17 correct PIN shows UNLOCKED on LCD ('%s')" % String(lcd.get_lcd_state()["lines"][0]),
		String(lcd.get_lcd_state()["lines"][0]).contains("UNLOCKED"))
	_check("Ex17 correct PIN unlocks servo to 90 deg (got %.1f)" % servo.get_servo_angle_deg(),
		is_equal_approx(servo.get_servo_angle_deg(), 90.0))
	_check("Ex17 correct PIN lights green LED & turns off red LED",
		led_green.get_rgb_intensities().y > 0.5 and not led_red.is_led_lit())

	# Re-lock with * -> servo returns to 0 deg, red LED ON, green LED OFF
	_press_pin_keys(kp, PackedStringArray(["*"]))
	_check("Ex17 '*' re-locks servo to 0 deg", is_equal_approx(servo.get_servo_angle_deg(), 0.0))
	_check("Ex17 '*' restores red LED ON and green LED OFF", led_red.is_led_lit() and not led_green.is_led_lit())
	_check("Ex17 '*' restores CODE LOCK LCD prompt", String(lcd.get_lcd_state()["lines"][0]).contains("CODE LOCK"))
	_check_eq("Ex17 zero warnings after full unlock/relock cycle", _all_warnings(), [])

	# Transient res:// safety: operating keypad during Sim [P] NEVER triggers copy-on-edit or autosave
	_workshop.set_simulation_running(false)
	autosave._process(AutosaveManager.DELAY_SEC + 0.5)
	await _frames(2)
	_check_eq("Ex17 zero copy-on-edit / dirty after keypad play",
		[autosave.get_project_path(), autosave.has_unsaved_changes()], [path, false])
	_check_eq("Ex17 zero files written to user dir", DirAccess.get_files_at(_work_dir).size(), 0)


# ---------------------------------------------------------------------------
# 5. Full Simulation of 18_dht22_weather_station.microlab.json + res:// Safety
# ---------------------------------------------------------------------------
func _test_example_18_weather_station_e2e() -> void:
	await _open_workshop()
	var path: String = _example_path(EX18)
	var opened: Dictionary = _workshop.open_project(path)
	_check("Ex18 opens cleanly (%s)" % opened.get("error", ""), bool(opened.get("ok", false)))
	await _frames(2)

	var autosave: AutosaveManager = _workshop.get_autosave()
	var uno: ComponentInstance = _find_by_id("arduino_uno")
	var dht: ComponentInstance = _find_by_id("sensor_dht22")
	var enc: ComponentInstance = _find_by_id("rotary_encoder_ky040")
	var mpu: ComponentInstance = _find_by_id("sensor_mpu6050")
	var lcd: ComponentInstance = _find_by_id("lcd_16x2_i2c")
	_check("Ex18 contains Uno, DHT22, KY-040, MPU6050, LCD",
		uno != null and dht != null and enc != null and mpu != null and lcd != null)
	_check("Ex18 saved oscilloscope probes restored on CH1 (A4) & CH2 (A5)",
		_scope.is_attached(CH1) and _scope.is_attached(CH2))

	# Verify Flash/SRAM budget on Uno R3
	var rt := McuRuntime.new()
	_check("Ex18 firmware compiles cleanly", rt.load_sketch(uno.get_firmware_code(), uno.component_data))
	var mem: Dictionary = rt.get_memory()
	_check("Ex18 fits inside Uno Flash & SRAM (%s)" % str(mem),
		int(mem["flash_bytes"]) <= int(mem["flash_max"]) and int(mem["sram_bytes"]) <= int(mem["sram_max"]))

	_scope.set_open(true)
	_scope.set_bus_decoder_protocol(LiveBusDecoder.PROTOCOL_I2C)
	_scope.set_bus_decoder_channel("SDA", CH1)
	_scope.set_bus_decoder_channel("SCL", CH2)

	_workshop.set_simulation_running(true)
	_step(0.20)
	_check_eq("Ex18 zero startup warnings", _all_warnings(), [])
	_check("Ex18 LCD starts on DHT22 page (22.5C, 45%)",
		String(lcd.get_lcd_state()["lines"][0]).contains("22.5C") and String(lcd.get_lcd_state()["lines"][0]).contains("45%"))

	# Live DHT22 temperature & humidity update via Inspector signals
	_hud.get_inspector_panel().component_value_changed.emit(dht, Dht22Behavior.DHT_TEMPERATURE, 32.0)
	_hud.get_inspector_panel().component_value_changed.emit(dht, Dht22Behavior.DHT_HUMIDITY, 75.0)
	_step(0.18)
	_check("Ex18 live DHT22 temp/humidity reaches LCD ('%s' / '%s')" % [
		String(lcd.get_lcd_state()["lines"][0]), String(lcd.get_lcd_state()["lines"][1])
	], String(lcd.get_lcd_state()["lines"][0]).contains("32.0C")
		and String(lcd.get_lcd_state()["lines"][0]).contains("75%")
		and String(lcd.get_lcd_state()["lines"][1]).contains("WARM"))

	# Press rotary encoder SW to toggle C -> F
	enc.set_rotary_sw_pressed(true)
	_step(0.12)
	enc.set_rotary_sw_pressed(false)
	_step(0.12)
	_check("Ex18 rotary SW toggles LCD to Fahrenheit ('%s')" % String(lcd.get_lcd_state()["lines"][0]),
		String(lcd.get_lcd_state()["lines"][0]).contains("89.6F"))

	# Step rotary encoder +1 detent (D2 FALLING interrupt) -> Page 1 (MPU6050 Tilt)
	enc.step_rotary(1)
	_step(0.18)
	_check("Ex18 rotary detent switches to IMU FLAT page ('%s')" % String(lcd.get_lcd_state()["lines"][0]),
		String(lcd.get_lcd_state()["lines"][0]).contains("IMU FLAT"))

	# Tilt MPU6050 via Inspector live_inputs_changed -> updates I2C telemetry & LCD
	_hud.get_inspector_panel().live_inputs_changed.emit(mpu, {
		Mpu6050Behavior.PITCH_INPUT: 45.0,
		Mpu6050Behavior.ROLL_INPUT: -25.0,
	})
	_step(0.18)
	_check("Ex18 tilting MPU6050 updates LCD to IMU TILT ('%s' / '%s')" % [
		String(lcd.get_lcd_state()["lines"][0]), String(lcd.get_lcd_state()["lines"][1])
	], String(lcd.get_lcd_state()["lines"][0]).contains("IMU TILT")
		and not String(lcd.get_lcd_state()["lines"][1]).contains("X:0 Y:0"))

	# Verify LiveBusDecoder captured I2C frames for both 0x68 (MPU6050) and 0x27 (LCD)
	var i2c_state: Dictionary = _scope.get_bus_decoder_state()
	var labels: Array = (i2c_state["all_annotations"] as Array).map(func(a: Dictionary) -> String: return String(a["label"]))
	_check("Ex18 LiveBusDecoder captured I2C frames (%d events)" % int(i2c_state["event_count"]),
		int(i2c_state["event_count"]) >= 10)
	_check("Ex18 I2C decoder saw MPU6050 0x68 ACK", labels.has("0x68 W ACK") or labels.has("0x68 R ACK"))
	_check("Ex18 I2C decoder saw LCD 0x27 W ACK", labels.has("0x27 W ACK"))
	_check_eq("Ex18 zero warnings after all sensor/encoder/IMU interactions", _all_warnings(), [])

	# Transient res:// safety: operating DHT22, KY-040, MPU6050, and Scope during Sim [P] NEVER writes files
	_scope.set_open(false)
	_workshop.set_simulation_running(false)
	autosave._process(AutosaveManager.DELAY_SEC + 0.5)
	await _frames(2)
	_check_eq("Ex18 zero copy-on-edit / dirty after live sensor/encoder/IMU play",
		[autosave.get_project_path(), autosave.has_unsaved_changes()], [path, false])
	_check_eq("Ex18 zero files written to user dir", DirAccess.get_files_at(_work_dir).size(), 0)


# ---------------------------------------------------------------------------
# 6. Mandatory Binary .stl Watertight Audit (All 3 Panel-Mountable Input & Sensor Parts)
# ---------------------------------------------------------------------------
func _test_binary_stl_watertight_panel_parts() -> void:
	# Mount keypad_4x4 + rotary_encoder_ky040 on top lid and sensor_dht22 on front wall
	var project: Dictionary = {
		"components": [
			{ "instance_id": "perf_1", "component_id": "perfboard_50x70", "pos_mm": [0.0, 753.0, 0.0], "rot_y_deg": 0.0 },
			{
				"instance_id": "kp_1", "component_id": "keypad_4x4", "pos_mm": [140.0, 753.0, 0.0], "rot_y_deg": 0.0,
				"panel_mount": PanelMount.to_entry(PanelMount.make("top", -24.0, 0.0, 0.0)),
			},
			{
				"instance_id": "enc_1", "component_id": "rotary_encoder_ky040", "pos_mm": [140.0, 753.0, 80.0], "rot_y_deg": 0.0,
				"panel_mount": PanelMount.to_entry(PanelMount.make("top", 44.0, 0.0, 0.0)),
			},
			{
				"instance_id": "dht_1", "component_id": "sensor_dht22", "pos_mm": [140.0, 753.0, 120.0], "rot_y_deg": 0.0,
				"panel_mount": PanelMount.to_entry(PanelMount.make("front", 0.0, 0.0, 0.0)),
			},
		],
		"wires": [],
	}
	var params := EnclosureParams.new()
	params.expand_left_mm = 50.0
	params.expand_right_mm = 50.0
	params.expand_front_mm = 25.0
	params.expand_back_mm = 25.0
	params.expand_top_mm = 26.0
	params.corner_style = "fillet"
	params.corner_radius_mm = 4.0

	var layout: EnclosureLayout = EnclosureLayout.solve(project, _registry, params)
	_check("3-part panel enclosure eligible", layout.eligible)
	_check_eq("All 3 panel-mountable input & sensor parts mounted", layout.panel_parts.size(), 3)
	_check_eq("All 3 cutouts generated (keypad + encoder on lid, DHT22 on front wall)", layout.cutouts.size(), 3)

	var exporter := StlExporter.new(layout)
	for spec: Array in [
		[StlExporter.Target.BASE, _work_dir.path_join("s15_base.stl"), 1],
		[StlExporter.Target.LID, _work_dir.path_join("s15_lid.stl"), 1],
		[StlExporter.Target.PLATE, _work_dir.path_join("s15_plate.stl"), 2],
	]:
		var target: StlExporter.Target = spec[0]
		var stl_path: String = spec[1]
		var expected_shells: int = spec[2]
		var res: Dictionary = exporter.export_stl(target, stl_path)
		_check("STL export %s ok (%s)" % [stl_path.get_file(), res.get("error", "")], bool(res.get("ok", false)))
		var parsed: Dictionary = StlExporter.parse_binary_stl(FileAccess.get_file_as_bytes(stl_path))
		_check("STL parse %s ok (%d tris)" % [stl_path.get_file(), int(parsed.get("triangles", 0))],
			bool(parsed.get("ok", false)) and int(parsed.get("triangles", 0)) > 0)
		var stats: Dictionary = EnclosureMeshValidator.validate(parsed["triangles_mm"], exporter.get_bounds_mm(target))
		var bounds: AABB = stats["bounds_mm"]
		_check("STL %s watertight" % stl_path.get_file(), bool(stats["watertight"]))
		_check_eq("STL %s 0 open edges" % stl_path.get_file(), int(stats["open_edges"]), 0)
		_check_eq("STL %s 0 non-manifold edges" % stl_path.get_file(), int(stats["non_manifold_edges"]), 0)
		_check_eq("STL %s 0 degenerate triangles" % stl_path.get_file(), int(stats["degenerate_triangles"]), 0)
		_check("STL %s positive volume (%.1f mm^3)" % [stl_path.get_file(), float(stats["signed_volume_mm3"])],
			float(stats["signed_volume_mm3"]) > 0.0)
		_check("STL %s min_z == 0.0 (got %.4f)" % [stl_path.get_file(), bounds.position.z],
			absf(bounds.position.z) <= 0.001)
		_check_eq("STL %s shells" % stl_path.get_file(), int(stats["shells"]), expected_shells)
		DirAccess.remove_absolute(stl_path)


# ---------------------------------------------------------------------------
# 7. Save/Load Round-Trip (All 4 New Parts) + All 18 Examples + Legacy Saves
# ---------------------------------------------------------------------------
func _test_roundtrip_all_18_examples_and_legacy() -> void:
	await _open_workshop()

	# 7a. Round-trip save/load containing all 4 input & sensor parts + Uno + wires
	var uno: ComponentInstance = _inter.place_component_at_mm("arduino_uno", 0.0, 40.0, 0.0)
	var enc: ComponentInstance = _inter.place_component_at_mm("rotary_encoder_ky040", -90.0, 40.0, 0.0)
	var kp: ComponentInstance = _inter.place_component_at_mm("keypad_4x4", -90.0, -45.0, 0.0)
	var dht: ComponentInstance = _inter.place_component_at_mm("sensor_dht22", 10.0, -45.0, 0.0)
	var mpu: ComponentInstance = _inter.place_component_at_mm("sensor_mpu6050", 70.0, -45.0, 0.0)
	dht.set_environment(28.5, 62.0)
	_wires.add_wire(uno, "5V", enc, "VCC")
	_wires.add_wire(uno, "GND", enc, "GND")
	_wires.add_wire(uno, "5V", dht, "VCC")
	_wires.add_wire(uno, "GND_2", dht, "GND")
	_wires.add_wire(uno, "D7", dht, "DATA")
	_wires.add_wire(uno, "ICSP_5V", mpu, "VCC")
	_wires.add_wire(uno, "ICSP_GND", mpu, "GND")
	_wires.add_wire(uno, "A4", mpu, "SDA")
	_wires.add_wire(uno, "A5", mpu, "SCL")
	_wires.add_wire(kp, "R1", uno, "D8")

	var saved: Dictionary = ProjectSerializer.save_project(
		"s15_roundtrip", _inter.get_placed_components(), _wires.get_wires(), _work_dir
	)
	_check("Round-trip save ok (%s)" % saved.get("error", ""), bool(saved.get("ok", false)))
	var rt_path: String = saved["path"]

	var loaded: Dictionary = _workshop.load_project(rt_path)
	_check("Round-trip reload ok (%s)" % loaded.get("error", ""), bool(loaded.get("ok", false)))
	_check_eq("Round-trip restored 5 components", _inter.get_placed_components().size(), 5)
	_check_eq("Round-trip restored 10 wires", _wires.get_wires().size(), 10)
	var dht2: ComponentInstance = _find_by_id("sensor_dht22")
	_check("Round-trip preserved DHT22 temp & humidity",
		dht2 != null and is_equal_approx(dht2.get_temperature_c(), 28.5)
		and is_equal_approx(dht2.get_humidity_pct(), 62.0))
	_check("Round-trip restored all 4 input & sensor parts",
		_find_by_id("rotary_encoder_ky040") != null and _find_by_id("keypad_4x4") != null
		and dht2 != null and _find_by_id("sensor_mpu6050") != null)
	DirAccess.remove_absolute(rt_path)

	# 7b. All 18 built-in examples load and simulate with 0 errors and 0 warnings
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_check_eq("Exactly 20 built-in examples listed", examples.size(), 20)
	_check_eq("20 example files on disk", DirAccess.get_files_at(ProjectSerializer.EXAMPLES_DIR).size(), 20)
	var autosave: AutosaveManager = _workshop.get_autosave()

	for entry: Dictionary in examples:
		var tag: String = String(entry["file_name"]).get_slice(".", 0)
		var path: String = entry["path"]
		var res: Dictionary = _workshop.open_project(path)
		_check("%s opens cleanly (%s)" % [tag, res.get("error", "")], bool(res.get("ok", false)))
		await _frames(2)

		_serial.clear()
		_workshop.set_simulation_running(true)
		var seen_warns: Array = []
		for _f: int in 24:
			_workshop.step_mcu_simulation(1.0 / 60.0)
			var w: Array = _all_warnings()
			if not w.is_empty():
				seen_warns = w
				break
		_check_eq("%s zero simulation warnings" % tag, seen_warns, [])
		_check("%s zero short/overcurrent" % tag, not _sim.has_short_circuit() and not _sim.has_overcurrent())
		var log_str: String = "".join(_serial)
		_check("%s zero firmware errors/warnings" % tag,
			not log_str.contains("[ERROR]") and not log_str.contains("[WARNING]"))
		for comp: ComponentInstance in _inter.get_placed_components():
			_check("%s:%s intact" % [tag, comp.instance_id], not _sim.is_burned_out(comp.instance_id))

		_workshop.set_simulation_running(false)
		autosave._process(AutosaveManager.DELAY_SEC + 0.5)
		await _frames(2)
		_check_eq("%s zero copy-on-edit / dirty" % tag,
			[autosave.get_project_path(), autosave.has_unsaved_changes()], [path, false])

	# 7c. Legacy .microlab.json save fixtures load and simulate cleanly
	var fixture_paths: PackedStringArray = []
	for f: String in DirAccess.get_files_at(SAVES_DIR):
		if f.ends_with(ProjectSerializer.FILE_EXTENSION):
			fixture_paths.append(SAVES_DIR.path_join(f))
	for extra: String in OTHER_SAVES:
		if FileAccess.file_exists(extra):
			fixture_paths.append(extra)
	_check("Found legacy fixture saves (%d)" % fixture_paths.size(), fixture_paths.size() >= 8)
	for p: String in fixture_paths:
		var l: Dictionary = _workshop.load_project(p)
		_check("Legacy save %s loads (%s)" % [p.get_file(), l.get("error", "")], bool(l.get("ok", false)))
		_workshop.set_simulation_running(true)
		_step(0.10)
		_check("Legacy save %s runs cleanly" % p.get_file(), _workshop.is_simulating())
		_workshop.set_simulation_running(false)
