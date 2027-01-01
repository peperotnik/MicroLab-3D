extends SceneTree
## Buses & displays, end to end, with a performance check (v0.9.0):
##   1. Release metadata & version consistency (0.9.0 across project.godot, export_presets.cfg,
##      MainMenu, README.md, CHANGELOG.md) + OpenProjectPanel 16-example layout fit at 1600x900
##      and 1920x1080 in both `en` and `uk`.
##   2. Complete catalog verification: all 41 components, 5 categories, 6 pin types, valid specs,
##      36 parts with enclosure_cutouts, 100% EN/UK translations, zero "Arduino"/"NeoPixel" copy.
##   3. All 16 built-in examples (01_..16_): load & simulate with 0 warnings, 0 errors, 0 burnouts,
##      zero copy-on-edit / autosave triggers when opening, simulating, or toggling LiveBusDecoder;
##      deep verification of Example 15 (Dual-Board UART -> LCD 16x2 + TM1637 + LiveBusDecoder UART
##      & I2C + live DS18B20 update) and Example 16 (Color SPI TFT + 8x8 Matrix + 12-LED Ring +
##      live KY-023 joystick + LiveBusDecoder SPI).
##   4. 100% backward compatibility with older .microlab.json fixtures (v0.3..v0.8 saves).
##   5. Enclosure cutouts + Panel-Mount + StlExporter.parse_binary_stl() watertight validation
##      (0 open edges, 0 non-manifold edges) with all 5 new displays mounted on the lid.
##   6. Headless performance benchmark: continuous dual-board UART/I2C traffic + TFT 160x128
##      redraws + LiveBusDecoder active staying well inside the 60 FPS frame budget (< 16.6 ms).
##
## Run alone, because it measures time: godot --headless --path . --script res://tests/test_buses_and_displays.gd

const VERSION: String = "0.9.8"
const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const MENU_SCENE: String = "res://scenes/main/main_menu.tscn"
const UK_TRANS_PATH: String = "res://assets/translations/microlab.uk.translation"
const SIZES: Array[Vector2i] = [Vector2i(1600, 900), Vector2i(1920, 1080)]
const GRIDS: PackedStringArray = ["breadboard_830", "perfboard_50x70"]
const NEW_DISPLAYS: PackedStringArray = [
	"led_matrix_8x8", "display_7seg_4digit_tm1637", "ws2812b_ring_12",
	"lcd_16x2_i2c", "tft_spi_160x128",
]
const EX15: String = "15_dual_board_uart_lcd"
const EX16: String = "16_color_tft_matrix_dashboard"
const SAVES_DIR: String = "res://tests/fixtures/saves/"
const OTHER_SAVES: PackedStringArray = [
	"res://tests/fixtures/flat_gadget.microlab.json",
	"res://tests/fixtures/v0_7_0_semiconductor_bench.microlab.json",
	"res://tests/fixtures/v0_8_0_lab_bench.microlab.json",
]
const FRAME_BUDGET_MS: float = 16.6
const CH1: int = Oscilloscope.Probe.CH1
const CH2: int = Oscilloscope.Probe.CH2
const CH3: int = Oscilloscope.Probe.CH3

var _work_dir: String = "user://test_buses_and_displays_%d" % OS.get_process_id()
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
		_test_catalog_cutouts_and_localization,
		_test_all_16_examples_and_zero_copy,
		_test_example_15_uart_lcd_live,
		_test_example_16_tft_matrix_ring_live,
		_test_backward_compat_old_saves,
		_test_enclosure_stl_watertight_all_5_displays,
		_test_performance_benchmark,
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
		print("=== Buses & Displays Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Buses & Displays Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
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


# ---------------------------------------------------------------------------
# 1. Release 0.9.0 & OpenProjectPanel 16-Example Fit (1600x900 & 1920x1080, en + uk)
# ---------------------------------------------------------------------------
func _test_release_and_gallery_fit() -> void:
	_check_eq("project.godot version", str(ProjectSettings.get_setting("application/config/version")), VERSION)
	var presets := ConfigFile.new()
	_check_eq("export_presets.cfg loads", presets.load("res://export_presets.cfg"), OK)
	_check_eq("export file_version", presets.get_value("preset.0.options", "application/file_version", ""), VERSION + ".0")
	_check_eq("export product_version", presets.get_value("preset.0.options", "application/product_version", ""), VERSION + ".0")
	var inc: String = String(presets.get_value("preset.0", "include_filter", ""))
	for pat: String in ["*.json", "*.glb", "*.png", "*.svg", "*.translation", "*.ttf"]:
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
			for idx: int in [0, 7, 14, 15]:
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
# 2. All 41 Components, 36 Cutouts & 100% EN/UK Translations
# ---------------------------------------------------------------------------
func _test_catalog_cutouts_and_localization() -> void:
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
			_check("%s has uk name & desc" % data.id, not uk_name.is_empty() and not uk_desc.is_empty() and uk_desc != data.description)
			_check("%s UK copy trademark-clean" % data.id,
				not uk_name.containsn("arduino") and not uk_name.containsn("neopixel")
				and not uk_desc_clean.containsn("arduino") and not uk_desc_clean.containsn("neopixel"))
	_check_eq("40 parts define enclosure_cutouts", cutout_parts, 40)

	for id: String in NEW_DISPLAYS:
		var d: ComponentData = _registry.get_component(id)
		_check("%s registered & panel_mountable" % id, d != null and d.is_panel_mountable() and not d.enclosure_cutouts.is_empty())

	# Examples 15 & 16 EN/UK titles, descriptions, and badges
	if uk_tr != null:
		TranslationServer.set_locale("uk")
		for stem: String in [EX15, EX16]:
			var entry: Dictionary = ProjectSerializer.list_example_projects().filter(
				func(e: Dictionary) -> bool: return String(e["file_name"]).begins_with(stem)
			)[0]
			var uk_title: String = ProjectCard.get_display_name(entry)
			var uk_desc: String = OpenProjectPanel.get_description(entry)
			var uk_badges: PackedStringArray = OpenProjectPanel.get_badges(entry)
			_check("%s uk title translated ('%s')" % [stem, uk_title],
				not uk_title.is_empty() and uk_title != String(entry["name"]).replace("_", " "))
			_check("%s uk desc translated" % stem,
				not uk_desc.is_empty() and not uk_desc.containsn("arduino") and not uk_desc.containsn("neopixel"))
			_check("%s has 3 badges (%s)" % [stem, str(uk_badges)], uk_badges.size() == 3)
		TranslationServer.set_locale("en")


# ---------------------------------------------------------------------------
# 3. All 16 Built-In Examples: Zero Warnings, Zero Errors, Zero Copy-on-Edit
# ---------------------------------------------------------------------------
func _test_all_16_examples_and_zero_copy() -> void:
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_check_eq("Exactly 20 examples listed", examples.size(), 20)
	_check_eq("20 example files on disk", DirAccess.get_files_at(ProjectSerializer.EXAMPLES_DIR).size(), 20)
	await _open_workshop()
	var autosave: AutosaveManager = _workshop.get_autosave()
	var scope_panel: OscilloscopePanel = _hud.get_oscilloscope_panel()

	for entry: Dictionary in examples:
		var tag: String = String(entry["file_name"]).get_slice(".", 0)
		var path: String = entry["path"]
		var opened: Dictionary = _workshop.open_project(path)
		_check("%s opens cleanly (%s)" % [tag, opened.get("error", "")], bool(opened.get("ok", false)))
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
		_check("%s zero firmware errors/warnings" % tag, not log_str.contains("[ERROR]") and not log_str.contains("[WARNING]"))
		for comp: ComponentInstance in _inter.get_placed_components():
			_check("%s:%s intact" % [tag, comp.instance_id], not _sim.is_burned_out(comp.instance_id))

		# Toggle LiveBusDecoder while inspecting example -> must NEVER trigger copy-on-edit / autosave
		if tag.begins_with("15_") or tag.begins_with("16_"):
			_scope.set_open(true)
			scope_panel.set_bus_bar_expanded(true)
			for proto: String in ["I2C", "SPI", "UART", "OFF"]:
				_scope.set_bus_decoder_protocol(proto)
			scope_panel.set_bus_bar_expanded(false)
			_scope.set_open(false)

		_workshop.set_simulation_running(false)
		autosave._process(AutosaveManager.DELAY_SEC + 0.5)
		await _frames(2)
		_check_eq("%s zero copy-on-edit / dirty" % tag,
			[autosave.get_project_path(), autosave.has_unsaved_changes()], [path, false])
		_check_eq("%s no files written to user dir" % tag, DirAccess.get_files_at(_work_dir).size(), 0)


# ---------------------------------------------------------------------------
# 4. Deep Check: Example 15 (Dual-Board UART -> LCD 16x2 + TM1637 + LiveBusDecoder)
# ---------------------------------------------------------------------------
func _test_example_15_uart_lcd_live() -> void:
	await _open_workshop()
	var path: String = _example_path(EX15)
	_check("Ex15 opens", bool(_workshop.open_project(path).get("ok", false)))
	var autosave: AutosaveManager = _workshop.get_autosave()
	var lcd: ComponentInstance = _find_by_id("lcd_16x2_i2c")
	var tm: ComponentInstance = _find_by_id("display_7seg_4digit_tm1637")
	var ds: ComponentInstance = _find_by_id("sensor_ds18b20")
	_check("Ex15 has LCD, TM1637, DS18B20", lcd != null and tm != null and ds != null)
	_check("Ex15 saved probes restored on CH1/CH2/CH3",
		_scope.is_attached(CH1) and _scope.is_attached(CH2) and _scope.is_attached(CH3))

	# Decode UART on CH1 first
	_scope.set_open(true)
	_scope.set_bus_decoder_protocol(LiveBusDecoder.PROTOCOL_UART)
	_workshop.set_simulation_running(true)
	_step(0.35)

	_check_eq("Ex15 zero warnings", _all_warnings(), [])
	var lcd_st: Dictionary = lcd.get_lcd_state()
	_check("Ex15 LCD powered & backlit", bool(lcd_st["powered"]) and bool(lcd_st["backlight"]))
	_check("Ex15 LCD line 0 shows 25.0C ('%s')" % String(lcd_st["lines"][0]), String(lcd_st["lines"][0]).contains("25.0"))
	_check("Ex15 LCD line 1 shows OK PKT # ('%s')" % String(lcd_st["lines"][1]), String(lcd_st["lines"][1]).contains("PKT #"))
	var tm_st: Dictionary = tm.get_tm1637_state()
	_check("Ex15 TM1637 powered, colon ON & segments lit",
		bool(tm_st["powered"]) and bool(tm_st["colon"]) and int(tm_st["lit_segments"]) >= 16)
	var uart_state: Dictionary = _scope.get_bus_decoder_state()
	_check("Ex15 LiveBusDecoder captured UART frames (%d)" % int(uart_state["event_count"]),
		int(uart_state["event_count"]) >= 2 and int(uart_state["annotation_count"]) >= 4)

	# Switch LiveBusDecoder to I2C (CH2=SDA, CH3=SCL) and raise DS18B20 temperature live to 42.5 C
	_scope.set_bus_decoder_protocol(LiveBusDecoder.PROTOCOL_I2C)
	_scope.set_bus_decoder_channel("SDA", CH2)
	_scope.set_bus_decoder_channel("SCL", CH3)
	_hud.get_inspector_panel().component_value_changed.emit(ds, TemperatureSensorBehavior.TEMPERATURE, 42.5)
	_step(0.30)

	var lcd_warm: Dictionary = lcd.get_lcd_state()
	_check("Ex15 live temp update reaches LCD row 0 ('%s')" % String(lcd_warm["lines"][0]),
		String(lcd_warm["lines"][0]).contains("42.5"))
	_check("Ex15 live temp update reaches LCD row 1 WARM ('%s')" % String(lcd_warm["lines"][1]),
		String(lcd_warm["lines"][1]).contains("WARM"))
	var i2c_state: Dictionary = _scope.get_bus_decoder_state()
	var i2c_labels: Array = (i2c_state["all_annotations"] as Array).map(func(a: Dictionary) -> String: return String(a["label"]))
	_check("Ex15 LiveBusDecoder captured I2C 0x27 W ACK (%d events)" % int(i2c_state["event_count"]),
		int(i2c_state["event_count"]) >= 4 and i2c_labels.has("0x27 W ACK"))

	_workshop.set_simulation_running(false)
	autosave._process(AutosaveManager.DELAY_SEC + 0.5)
	_check_eq("Ex15 live DS18B20 + decoder switch causes zero copy-on-edit",
		[autosave.get_project_path(), autosave.has_unsaved_changes()], [path, false])


# ---------------------------------------------------------------------------
# 5. Deep Check: Example 16 (Color SPI TFT + 8x8 Matrix + 12-LED Ring + Live Joystick)
# ---------------------------------------------------------------------------
func _test_example_16_tft_matrix_ring_live() -> void:
	await _open_workshop()
	var path: String = _example_path(EX16)
	_check("Ex16 opens", bool(_workshop.open_project(path).get("ok", false)))
	var autosave: AutosaveManager = _workshop.get_autosave()
	var tft: ComponentInstance = _find_by_id("tft_spi_160x128")
	var mat: ComponentInstance = _find_by_id("led_matrix_8x8")
	var ring: ComponentInstance = _find_by_id("ws2812b_ring_12")
	var joy: ComponentInstance = _find_by_id("joystick_ky023")
	_check("Ex16 has TFT, Matrix, Ring, Joystick", tft != null and mat != null and ring != null and joy != null)
	_check("Ex16 saved SPI probes restored on CH1/CH2/CH3",
		_scope.is_attached(CH1) and _scope.is_attached(CH2) and _scope.is_attached(CH3))

	_scope.set_open(true)
	_scope.set_bus_decoder_protocol(LiveBusDecoder.PROTOCOL_SPI)
	_scope.set_bus_decoder_channel("SCK", CH1)
	_scope.set_bus_decoder_channel("MOSI", CH2)
	_scope.set_bus_decoder_channel("CS", CH3)

	_workshop.set_simulation_running(true)
	_step(0.20)
	_check_eq("Ex16 zero warnings", _all_warnings(), [])

	var tft_st: Dictionary = tft.get_tft_state()
	var get_px: Callable = tft_st["get_pixel"]
	_check("Ex16 TFT powered & landscape 160x128", bool(tft_st["powered"]) and int(tft_st["width"]) == 160 and int(tft_st["height"]) == 128)
	_check("Ex16 TFT drew primitives (%d)" % int(tft_st["draw_count"]), int(tft_st["draw_count"]) >= 15)
	_check_eq("Ex16 TFT header bar pixel is BLUE", int(get_px.call(2, 2)), 0x001F)
	_check("Ex16 TFT rendered dashboard title", (tft_st["texts"] as PackedStringArray).has("SPI TELEMETRY DASH"))

	var mat_st: Dictionary = mat.get_matrix_state()
	_check("Ex16 Matrix powered & lit (%d dots)" % int(mat_st["lit_count"]),
		bool(mat_st["powered"]) and int(mat_st["lit_count"]) >= 4)

	var ring_cols: Array[Color] = ring.get_ws2812b_colors()
	var lit_ring: int = ring_cols.filter(func(c: Color) -> bool: return c.r > 0.01 or c.g > 0.01 or c.b > 0.01).size()
	_check("Ex16 Ring has 12 LEDs with active arc (%d lit)" % lit_ring, ring_cols.size() == 12 and lit_ring >= 4)

	var spi_state: Dictionary = _scope.get_bus_decoder_state()
	_check("Ex16 LiveBusDecoder captured SPI frames (%d)" % int(spi_state["event_count"]),
		int(spi_state["event_count"]) >= 10 and int(spi_state["annotation_count"]) >= 10)

	# Interactive joystick tilt + button press updates TFT & Matrix with zero warnings & zero copy-on-edit
	var draws_before: int = int(tft_st["draw_count"])
	_hud.get_inspector_panel().live_inputs_changed.emit(joy, { "joy_x": 0.95, "joy_y": 0.10, "joy_sw_pressed": 1.0 })
	_step(0.20)
	_check_eq("Ex16 zero warnings after joystick tilt", _all_warnings(), [])
	_check("Ex16 TFT redrew after joystick input", int(tft.get_tft_state()["draw_count"]) > draws_before)

	_workshop.set_simulation_running(false)
	autosave._process(AutosaveManager.DELAY_SEC + 0.5)
	_check_eq("Ex16 live joystick + SPI decoder causes zero copy-on-edit",
		[autosave.get_project_path(), autosave.has_unsaved_changes()], [path, false])


# ---------------------------------------------------------------------------
# 6. 100% Backward Compatibility with Older .microlab.json Fixtures
# ---------------------------------------------------------------------------
func _test_backward_compat_old_saves() -> void:
	var fixture_paths: PackedStringArray = []
	for f: String in DirAccess.get_files_at(SAVES_DIR):
		if f.ends_with(ProjectSerializer.FILE_EXTENSION):
			fixture_paths.append(SAVES_DIR.path_join(f))
	for extra: String in OTHER_SAVES:
		if FileAccess.file_exists(extra):
			fixture_paths.append(extra)
	_check("Found legacy fixture saves (%d)" % fixture_paths.size(), fixture_paths.size() >= 8)

	await _open_workshop()
	for p: String in fixture_paths:
		var loaded: Dictionary = _workshop.load_project(p)
		_check("Legacy save %s loads (%s)" % [p.get_file(), loaded.get("error", "")], bool(loaded.get("ok", false)))
		_workshop.set_simulation_running(true)
		_step(0.10)
		_check("Legacy save %s runs without crash" % p.get_file(), _workshop.is_simulating())
		_workshop.set_simulation_running(false)


# ---------------------------------------------------------------------------
# 7. Enclosure Cutouts + Panel-Mount + Watertight Binary STL for All 5 New Displays
# ---------------------------------------------------------------------------
func _test_enclosure_stl_watertight_all_5_displays() -> void:
	# Layout all 5 new displays cleanly on a wide enclosure lid (LCD is 80 mm wide!)
	var project: Dictionary = {
		"components": [
			{ "instance_id": "perf_1", "component_id": "perfboard_50x70", "pos_mm": [0.0, 753.0, 0.0], "rot_y_deg": 0.0 },
			{
				"instance_id": "lcd_1", "component_id": "lcd_16x2_i2c", "pos_mm": [120.0, 753.0, 0.0], "rot_y_deg": 0.0,
				"panel_mount": { "enabled": true, "face": "top", "u_mm": -52.0, "v_mm": -42.0, "rot_deg": 0 },
			},
			{
				"instance_id": "tm_1", "component_id": "display_7seg_4digit_tm1637", "pos_mm": [120.0, 753.0, 40.0], "rot_y_deg": 0.0,
				"panel_mount": { "enabled": true, "face": "top", "u_mm": 52.0, "v_mm": -42.0, "rot_deg": 0 },
			},
			{
				"instance_id": "tft_1", "component_id": "tft_spi_160x128", "pos_mm": [120.0, 753.0, 80.0], "rot_y_deg": 0.0,
				"panel_mount": { "enabled": true, "face": "top", "u_mm": -60.0, "v_mm": 32.0, "rot_deg": 0 },
			},
			{
				"instance_id": "mat_1", "component_id": "led_matrix_8x8", "pos_mm": [120.0, 753.0, 120.0], "rot_y_deg": 0.0,
				"panel_mount": { "enabled": true, "face": "top", "u_mm": 0.0, "v_mm": 32.0, "rot_deg": 0 },
			},
			{
				"instance_id": "ring_1", "component_id": "ws2812b_ring_12", "pos_mm": [120.0, 753.0, 160.0], "rot_y_deg": 0.0,
				"panel_mount": { "enabled": true, "face": "top", "u_mm": 60.0, "v_mm": 32.0, "rot_deg": 0 },
			},
		],
		"wires": [],
	}
	var params := EnclosureParams.new()
	params.expand_left_mm = 75.0
	params.expand_right_mm = 75.0
	params.expand_front_mm = 60.0
	params.expand_back_mm = 60.0
	params.expand_top_mm = 18.0
	params.corner_style = "fillet"
	params.corner_radius_mm = 4.0

	var layout: EnclosureLayout = EnclosureLayout.solve(project, _registry, params)
	_check("5-display enclosure eligible", layout.eligible)
	_check_eq("All 5 new displays panel-mounted", layout.panel_parts.size(), 5)
	_check_eq("All 5 display cutouts generated on top lid", layout.cutouts.size(), 5)

	var exporter := StlExporter.new(layout)
	for spec: Array in [
		[StlExporter.Target.BASE, _work_dir.path_join("s14_base.stl"), 1],
		[StlExporter.Target.LID, _work_dir.path_join("s14_lid.stl"), 1],
		[StlExporter.Target.PLATE, _work_dir.path_join("s14_plate.stl"), 2],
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
		_check("STL %s watertight" % stl_path.get_file(), bool(stats["watertight"]))
		_check_eq("STL %s 0 open edges" % stl_path.get_file(), int(stats["open_edges"]), 0)
		_check_eq("STL %s 0 non-manifold edges" % stl_path.get_file(), int(stats["non_manifold_edges"]), 0)
		_check_eq("STL %s shells" % stl_path.get_file(), int(stats["shells"]), expected_shells)
		DirAccess.remove_absolute(stl_path)


# ---------------------------------------------------------------------------
# 8. Headless Performance Benchmark: Dual-Board UART/I2C + TFT 160x128 + LiveBusDecoder
# ---------------------------------------------------------------------------
func _test_performance_benchmark() -> void:
	await _open_workshop()
	# Combined bench: Dual-board UART -> I2C LCD + continuous TFT 160x128 redraws + LiveBusDecoder active
	var nano_tx: ComponentInstance = _inter.place_component_at_mm("arduino_nano", -130.0, 20.0, 0)
	var nano_rx: ComponentInstance = _inter.place_component_at_mm("arduino_nano", -50.0, 20.0, 0)
	var lcd: ComponentInstance = _inter.place_component_at_mm("lcd_16x2_i2c", 50.0, 20.0, 0)
	var uno_tft: ComponentInstance = _inter.place_component_at_mm("arduino_uno", -60.0, -70.0, 0)
	var tft: ComponentInstance = _inter.place_component_at_mm("tft_spi_160x128", 50.0, -70.0, 0)

	_wires.add_wire(nano_tx, "GND", nano_rx, "GND")
	_wires.add_wire(nano_tx, "D3", nano_rx, "D4")
	_wires.add_wire(nano_rx, "5V", lcd, "VCC")
	_wires.add_wire(nano_rx, "GND_2", lcd, "GND")
	_wires.add_wire(nano_rx, "A4_SDA", lcd, "SDA")
	_wires.add_wire(nano_rx, "A5_SCL", lcd, "SCL")
	_wires.add_wire(uno_tft, "5V", tft, "VCC")
	_wires.add_wire(uno_tft, "GND", tft, "GND")
	_wires.add_wire(uno_tft, "D13", tft, "SCK")
	_wires.add_wire(uno_tft, "D11", tft, "MOSI")
	_wires.add_wire(uno_tft, "D10", tft, "CS")
	_wires.add_wire(uno_tft, "D9", tft, "DC")
	_wires.add_wire(uno_tft, "D8", tft, "RST")

	nano_tx.set_firmware_code("""#include <SoftwareSerial.h>
SoftwareSerial link(2, 3);
int n = 0;
void setup() { link.begin(9600); }
void loop() {
  n++;
  link.print("T");
  link.println(200 + (n % 100));
  delay(33);
}
""")
	nano_rx.set_firmware_code("""#include <Wire.h>
#include <SoftwareSerial.h>
#include <LiquidCrystal_I2C.h>
SoftwareSerial link(4, 5);
LiquidCrystal_I2C lcd(0x27, 16, 2);
void setup() {
  link.begin(9600);
  lcd.init();
  lcd.backlight();
}
void loop() {
  if (link.available()) {
    int c = link.read();
    if (c == 'T') {
      int v = link.parseInt();
      lcd.setCursor(0, 0);
      lcd.print("VAL=");
      lcd.print(v);
      lcd.print("   ");
    }
  }
  delay(10);
}
""")
	uno_tft.set_firmware_code("""#include <SPI.h>
#include <Adafruit_GFX.h>
#include <Adafruit_ST7735.h>
Adafruit_ST7735 tft(10, 9, 8);
int frame = 0;
void setup() {
  tft.initR(INITR_BLACKTAB);
  tft.setRotation(1);
  tft.fillScreen(ST77XX_BLACK);
}
void loop() {
  int x = (frame * 7) % 120;
  tft.fillRect(0, 0, 160, 128, ST77XX_BLACK);
  tft.fillRect(10 + x, 20, 24, 24, ST77XX_CYAN);
  tft.drawCircle(80, 80, 20, ST77XX_YELLOW);
  tft.setCursor(8, 108);
  tft.setTextColor(ST77XX_WHITE, ST77XX_BLACK);
  tft.print("F=");
  tft.print(frame);
  frame++;
  delay(16);
}
""")

	# Active oscilloscope with LiveBusDecoder on I2C
	_scope.set_channel_enabled(CH1, true)
	_scope.set_channel_enabled(CH2, true)
	_scope.attach_probe(CH1, lcd, "SDA")
	_scope.attach_probe(CH2, lcd, "SCL")
	_scope.set_bus_decoder_protocol(LiveBusDecoder.PROTOCOL_I2C)
	_scope.set_open(true)

	_workshop.set_simulation_running(true)
	# Warm up 10 frames
	for _w: int in 10:
		_workshop.step_mcu_simulation(1.0 / 60.0)

	# Measure 60 frames (1.0 simulated second)
	var samples_ms: PackedFloat64Array = []
	var total_usec: int = 0
	var max_usec: int = 0
	for _i: int in 60:
		var t0: int = Time.get_ticks_usec()
		_workshop.step_mcu_simulation(1.0 / 60.0)
		var dt_usec: int = Time.get_ticks_usec() - t0
		total_usec += dt_usec
		if dt_usec > max_usec:
			max_usec = dt_usec
		samples_ms.append(dt_usec / 1000.0)

	var avg_ms: float = (total_usec / 60.0) / 1000.0
	var max_ms: float = max_usec / 1000.0
	samples_ms.sort()
	var p95_ms: float = samples_ms[56]
	print("  [BENCHMARK] Dual-board UART/I2C + TFT 160x128 redraw + LiveBusDecoder (60 frames): avg=%.2f ms/frame, p95=%.2f ms, max=%.2f ms (budget < %.1f ms)" % [
		avg_ms, p95_ms, max_ms, FRAME_BUDGET_MS
	])
	_check("Benchmark produced live LCD text", String(lcd.get_lcd_state()["lines"][0]).contains("VAL="))
	_check("Benchmark produced continuous TFT redraws (%d)" % int(tft.get_tft_state()["draw_count"]),
		int(tft.get_tft_state()["draw_count"]) >= 120)
	_check("Benchmark decoded live I2C frames (%d)" % int(_scope.get_bus_decoder_state()["event_count"]),
		int(_scope.get_bus_decoder_state()["event_count"]) >= 10)
	_check("Average frame time well inside 60 FPS budget (%.2f ms < %.1f ms)" % [avg_ms, FRAME_BUDGET_MS],
		avg_ms < FRAME_BUDGET_MS)
	_check("95th percentile frame time inside 60 FPS budget (%.2f ms < %.1f ms)" % [p95_ms, FRAME_BUDGET_MS],
		p95_ms < FRAME_BUDGET_MS)
