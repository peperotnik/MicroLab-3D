extends SceneTree
## Motor Drivers & Steppers: unified end-to-end release suite (v0.9.8):
##   1. Release 0.9.8 metadata (project.godot, export_presets.cfg + *.translation, MainMenu, README.md,
##      CHANGELOG.md), boot splash disabled (show_image == false, bg_color == SCREEN_BG), OpenProjectPanel
##      20-example fit at 1600x900 & 1920x1080 (en + uk), and TopBar <= 1600 px in both locales.
##   2. Catalog & localization: 48 components (40 cutout parts, all 3 motor parts in "Passives"),
##      22 presets, 20 examples (01_..20_), 100% EN+UK coverage in microlab.csv + compiled .translation,
##      0 user-facing "Arduino" / "NeoPixel" strings.
##   3. InspectorPanel idle node count < 500 + 3 select / collapse / reopen / deselect cycles across
##      driver_l298n, driver_uln2003 and stepper_28byj48 with zero node growth and zero orphan leaks,
##      plus 0 parasitic emissive materials on unpowered motor & driver parts (heatsink, can, LEDs).
##   4. 19_l298n_dc_motor_controller E2E: switch starts ON, VMS 6.0 V / 5V 5.0 V, smooth pot RPM, button
##      CW <-> CCW + RGB status, switch OFF coasts to 0 RPM, 0 errors/warnings, 0 res:// writes.
##   5. 20_stepper_turntable_dial E2E: Stepper.h drives ULN2003 phase LEDs A-D and the 28BYJ-48 during the
##      setup() self-test and on D2 (+45 deg) / D3 (-45 deg), LCD shows live angle, 0 res:// writes.
##   6. Watertight binary .stl (BASE, LID, PLATE) of 19_ and 20_ via StlExporter.parse_binary_stl() +
##      EnclosureMeshValidator, 0 USB-depth warnings (<= 6.0 mm), motor & 8.0 mm-offset stepper cutouts.
##   7. All 20 examples with 0 errors / 0 warnings, save/load round-trip of all 3 motor & driver parts
##      (schema_version 1), and legacy save fixtures with zero orphan nodes.
##
## Run alone, because it measures time: godot --headless --path . --script res://tests/test_motor_drivers_and_steppers.gd

const VERSION: String = "0.9.8"
const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const MENU_SCENE: String = "res://scenes/main/main_menu.tscn"
const CSV_PATH: String = "res://assets/translations/microlab.csv"
const EN_TRANS_PATH: String = "res://assets/translations/microlab.en.translation"
const UK_TRANS_PATH: String = "res://assets/translations/microlab.uk.translation"
const SIZES: Array[Vector2i] = [Vector2i(1600, 900), Vector2i(1920, 1080)]
const GRIDS: PackedStringArray = ["breadboard_830", "perfboard_50x70"]
const MOTOR_PARTS: PackedStringArray = ["driver_l298n", "driver_uln2003", "stepper_28byj48"]
const LAZY_KEYS: Dictionary = {
	"driver_l298n": &"l298n_driver",
	"driver_uln2003": &"uln2003_driver",
	"stepper_28byj48": &"stepper_28byj48",
}
const EX19: String = "19_l298n_dc_motor_controller"
const EX20: String = "20_stepper_turntable_dial"
const STEPPER_SHAFT_OFFSET_MM: float = 8.0
const USB_MAX_SETBACK_MM: float = 6.0
const SAVES_DIR: String = "res://tests/fixtures/saves/"
const OTHER_SAVES: PackedStringArray = [
	"res://tests/fixtures/flat_gadget.microlab.json",
	"res://tests/fixtures/v0_7_0_semiconductor_bench.microlab.json",
	"res://tests/fixtures/v0_8_0_lab_bench.microlab.json",
]

var _work_dir: String = "user://test_motor_drivers_and_steppers_%d" % OS.get_process_id()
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
		_test_release_boot_splash_and_ui_fit,
		_test_catalog_and_localization,
		_test_inspector_lifecycle_and_glow,
		_test_example_19_motor_box_e2e,
		_test_example_20_stepper_dial_e2e,
		_test_binary_stl_watertight_examples,
		_test_regression_roundtrip_and_legacy,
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
		print("=== Motor Drivers & Steppers Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Motor Drivers & Steppers Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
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


static func _has_trademark(text: String) -> bool:
	var clean: String = text.replace("Adafruit_NeoPixel.h", "")
	return clean.containsn("arduino") or clean.containsn("neopixel")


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
	ProjectSerializer.consume_pending_project_path()
	_workshop = (load(WORKSHOP_SCENE) as PackedScene).instantiate()
	root.add_child(_workshop)
	_workshop.set_process(false)
	_workshop.set_projects_dir(_work_dir)
	_hud = _workshop.get_hud()
	_inter = _workshop.get_interaction()
	_wires = _workshop.get_wire_manager()
	_sim = _workshop.get_simulator()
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


## Advances the sketches in 16 ms slices (each slice re-solves the circuit).
func _step(sec: float, step_sec: float = 0.016) -> void:
	var mcu: McuSimulation = _workshop._mcu
	var remaining: float = sec
	while remaining > 0.0001:
		var dt: float = minf(step_sec, remaining)
		mcu.advance(dt)
		remaining -= dt
	_workshop._evaluate_circuit()


func _find_by_id(comp_id: String) -> ComponentInstance:
	for comp: ComponentInstance in _inter.get_placed_components():
		if comp.component_data.id == comp_id:
			return comp
	return null


func _find_all_by_id(comp_id: String) -> Array[ComponentInstance]:
	var out: Array[ComponentInstance] = []
	for comp: ComponentInstance in _inter.get_placed_components():
		if comp.component_data.id == comp_id:
			out.append(comp)
	return out


func _firmware_log_clean() -> bool:
	var log_str: String = "".join(_serial)
	return not log_str.contains("[ERROR]") and not log_str.contains("[WARNING]")


## Every material that would glow on a part: material overrides, surface overrides and mesh materials.
static func _emissive_materials(node: Node) -> Array[String]:
	var out: Array[String] = []
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var mats: Array[Material] = [mi.material_override]
		for s: int in mi.mesh.get_surface_count():
			mats.append(mi.get_surface_override_material(s))
			mats.append(mi.mesh.surface_get_material(s))
		for m: Material in mats:
			var sm := m as StandardMaterial3D
			if sm != null and sm.emission_enabled and sm.emission_energy_multiplier > 0.0:
				out.append("%s/%s" % [mi.name, sm.resource_name])
	return out


# ---------------------------------------------------------------------------
# 1. Release 0.9.8, Boot Splash & UI Fit (OpenProjectPanel 20 examples, TopBar, en + uk)
# ---------------------------------------------------------------------------
func _test_release_boot_splash_and_ui_fit() -> void:
	_check_eq("project.godot version", str(ProjectSettings.get_setting("application/config/version")), VERSION)
	_check_eq("Boot splash image disabled",
		ProjectSettings.get_setting("application/boot_splash/show_image", true), false)
	var bg: Color = ProjectSettings.get_setting("application/boot_splash/bg_color", Color.BLACK)
	_check("Boot splash bg_color matches MainMenu SCREEN_BG (%s)" % bg, bg.is_equal_approx(ThemeBuilder.SCREEN_BG))
	var presets := ConfigFile.new()
	_check_eq("export_presets.cfg loads", presets.load("res://export_presets.cfg"), OK)
	_check_eq("export file_version", presets.get_value("preset.0.options", "application/file_version", ""), VERSION + ".0")
	_check_eq("export product_version", presets.get_value("preset.0.options", "application/product_version", ""), VERSION + ".0")
	var inc: String = String(presets.get_value("preset.0", "include_filter", ""))
	for pat: String in ["*.json", "*.glb", "*.png", "*.svg", "*.translation", "*.ttf", "*.otf", "*.ogg", "*-OFL.txt"]:
		_check("export include_filter keeps %s" % pat, inc.contains(pat))
	var readme: String = FileAccess.get_file_as_string("res://README.md")
	var changelog: String = FileAccess.get_file_as_string("res://CHANGELOG.md")
	_check("README.md names Version %s" % VERSION, readme.contains("**Version %s**" % VERSION))
	_check("README.md lists 48 parts, 20 examples, 22 presets",
		readme.contains("48 parts") and readme.contains("20 example projects") and readme.contains("22 firmware presets"))
	_check("README.md names motor drivers & stepper",
		readme.contains("L298N") and readme.contains("ULN2003") and readme.contains("28BYJ-48") and readme.contains("Stepper.h"))
	var from: int = changelog.find("## [%s]" % VERSION)
	_check("CHANGELOG.md has ## [%s] as newest entry" % VERSION, from >= 0 and from < changelog.find("## [0.9.5]"))
	var section: String = changelog.substr(from, changelog.find("\n## [", from + 4) - from)
	_check("CHANGELOG %s entry mentions clean launch without boot splash" % VERSION, section.containsn("boot splash"))
	_check("CHANGELOG %s entry is trademark-free" % VERSION, not _has_trademark(section))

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
			for idx: int in [0, 9, 18, 19]:
				cards[idx].grab_focus()
				await _frames(2)
				var card_rect: Rect2 = cards[idx].get_global_rect()
				_check("%s %s example %d scrolls into view" % [locale, size, idx + 1],
					scroll.get_global_rect().grow(1.0).encloses(card_rect))
				_check("%s %s example %d card not clipped horizontally (w=%.0f)" % [locale, size, idx + 1, card_rect.size.x],
					card_rect.size.x <= scroll.size.x + 1.0)
			menu.get_parent().remove_child(menu)
			menu.free()
			DirAccess.remove_absolute(empty_dir)
			await _frames()

		await _open_workshop(SIZES[0])
		var top_bar: Control = _hud.find_child("TopBar", true, false) as Control
		var top_w: float = top_bar.get_combined_minimum_size().x if top_bar != null else 9999.0
		print("  [TOPBAR] %s min width=%.1f px" % [locale, top_w])
		_check("%s TopBar width <= 1600 px (actual=%.1f)" % [locale, top_w], top_bar != null and top_w <= 1600.0)
		_close_workshop()
		await _frames()
	TranslationServer.set_locale("en")


# ---------------------------------------------------------------------------
# 2. Catalog (48 / 40 / 22 / 20) & 100% EN+UK Localization, Trademark Cleanliness
# ---------------------------------------------------------------------------
func _test_catalog_and_localization() -> void:
	_check_eq("48 components loaded", _registry.get_count(), 48)
	_check_eq("0 registry errors", _registry.get_errors().size(), 0)
	_check_eq("5 categories", _registry.get_categories().size(), 5)
	_check_eq("6 pin types", ComponentData.VALID_PIN_TYPES.size(), 6)
	_check_eq("22 firmware presets", FirmwarePresets.PRESET_IDS.size(), 22)

	var cutout_parts: int = 0
	for data: ComponentData in _registry.get_all():
		_check("%s has specs" % data.id, not data.specs.is_empty() or GRIDS.has(data.id))
		if not data.enclosure_cutouts.is_empty():
			cutout_parts += 1
		_check("%s EN name/desc trademark-clean" % data.id, not _has_trademark(data.name) and not _has_trademark(data.description))
	_check_eq("40 parts define enclosure_cutouts", cutout_parts, 40)

	for id: String in MOTOR_PARTS:
		var d: ComponentData = _registry.get_component(id)
		_check("%s registered in Passives" % id, d != null and d.category == "Passives")
	var stp: ComponentData = _registry.get_component("stepper_28byj48")
	_check("stepper_28byj48 panel-mountable with top shaft cutout",
		stp.is_panel_mountable() and stp.enclosure_cutouts.size() == 1 and String(stp.enclosure_cutouts[0]["face"]) == "top")
	_check("driver_l298n & driver_uln2003 are not panel-mountable",
		not _registry.get_component("driver_l298n").is_panel_mountable()
		and not _registry.get_component("driver_uln2003").is_panel_mountable())

	# 20 built-in examples 01_..20_
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_check_eq("20 built-in examples", examples.size(), 20)
	var prefixes: PackedStringArray = []
	for entry: Dictionary in examples:
		prefixes.append(String(entry["file_name"]).left(3))
	prefixes.sort()
	var expected_prefixes: PackedStringArray = []
	for i: int in range(1, 21):
		expected_prefixes.append("%02d_" % i)
	_check_eq("Examples numbered 01_..20_", prefixes, expected_prefixes)

	# microlab.csv: every key has en + uk text, and both compiled .translation files carry it
	var en_tr := ResourceLoader.load(EN_TRANS_PATH) as Translation
	var uk_tr := ResourceLoader.load(UK_TRANS_PATH) as Translation
	_check("en + uk .translation resources load", en_tr != null and uk_tr != null)
	var f := FileAccess.open(CSV_PATH, FileAccess.READ)
	_check("microlab.csv opens", f != null)
	var header: PackedStringArray = f.get_csv_line()
	_check_eq("microlab.csv header", header, PackedStringArray(["keys", "en", "uk"]))
	var keys: int = 0
	var seen: Dictionary = {}
	var duplicates: PackedStringArray = []
	var missing_text: PackedStringArray = []
	var missing_compiled: PackedStringArray = []
	var trademarks: PackedStringArray = []
	while not f.eof_reached():
		var row: PackedStringArray = f.get_csv_line()
		if row.size() < 3 or row[0].is_empty():
			continue
		keys += 1
		if seen.has(row[0]):
			duplicates.append(row[0])
		seen[row[0]] = true
		if row[1].strip_edges().is_empty() or row[2].strip_edges().is_empty():
			missing_text.append(row[0])
		if en_tr != null and uk_tr != null:
			if String(en_tr.get_message(StringName(row[0]))).is_empty() or String(uk_tr.get_message(StringName(row[0]))).is_empty():
				missing_compiled.append(row[0])
		if _has_trademark(row[1]) or _has_trademark(row[2]):
			trademarks.append(row[0])
	f.close()
	print("  [I18N] microlab.csv keys=%d" % keys)
	_check("microlab.csv has >= 1,640 keys (got %d)" % keys, keys >= 1640)
	_check_eq("microlab.csv zero duplicate keys", duplicates, PackedStringArray())
	_check_eq("microlab.csv 100%% en + uk text", missing_text, PackedStringArray())
	_check_eq("Compiled en + uk .translation cover 100%% of keys", missing_compiled, PackedStringArray())
	_check_eq("microlab.csv zero user-facing Arduino/NeoPixel strings", trademarks, PackedStringArray())

	# Every component, example and preset is translated into uk and stays trademark-free
	TranslationServer.set_locale("uk")
	var untranslated: PackedStringArray = []
	for data: ComponentData in _registry.get_all():
		var uk_name: String = String(uk_tr.get_message(StringName(data.name))) if uk_tr != null else ""
		var uk_desc: String = String(uk_tr.get_message(StringName(data.description))) if uk_tr != null else ""
		if uk_name.is_empty() or _has_trademark(uk_name):
			untranslated.append("%s:name" % data.id)
		if uk_desc.is_empty() or uk_desc == data.description or _has_trademark(uk_desc):
			untranslated.append("%s:desc" % data.id)
	for entry: Dictionary in examples:
		var stem: String = String(entry["file_name"]).get_slice(".", 0)
		var title: String = ProjectCard.get_display_name(entry)
		var desc: String = OpenProjectPanel.get_description(entry)
		if title.is_empty() or desc.is_empty() or _has_trademark(title) or _has_trademark(desc):
			untranslated.append(String(entry["file_name"]))
		var badges: PackedStringArray = OpenProjectPanel.get_badges(entry)
		if stem == EX19 or stem == EX20:
			_check_eq("%s has 3 badges" % stem.left(3), badges.size(), 3)
		else:
			_check("%s has >= 2 badges (got %d)" % [stem.left(3), badges.size()], badges.size() >= 2)
	for pid: String in FirmwarePresets.PRESET_IDS:
		var en_name: String = String(FirmwarePresets.PRESET_NAMES[pid])
		var uk_name: String = Loc.t(en_name)
		if uk_name.is_empty() or _has_trademark(uk_name) or _has_trademark(en_name):
			untranslated.append(pid)
	TranslationServer.set_locale("en")
	_check_eq("All 48 components, 20 examples, 22 presets translated & trademark-free in uk", untranslated, PackedStringArray())
	for key: String in ["Motor Speed & Reverse Box", "Stepper Turntable Dial", "L298N DC Motor Control", "28BYJ-48 Stepper Sweep"]:
		_check("UK catalog translates '%s'" % key, uk_tr != null and not String(uk_tr.get_message(StringName(key))).is_empty())


# ---------------------------------------------------------------------------
# 3. InspectorPanel Idle Budget, Lazy Lifecycle & Zero Parasitic Glow When Unpowered
# ---------------------------------------------------------------------------
func _test_inspector_lifecycle_and_glow() -> void:
	await _open_workshop()
	var inspector: InspectorPanel = _hud.get_inspector_panel()
	var idle_nodes: int = inspector.get_node_count()
	print("  [INSPECTOR] idle_nodes=%d / 500" % idle_nodes)
	_check("InspectorPanel idle node count strictly < 500 (actual=%d)" % idle_nodes, idle_nodes < 500)
	_check_eq("No lazy sections mounted while idle", inspector.get_active_lazy_section_keys().size(), 0)

	var placed: Dictionary = {}
	var x_mm: float = -90.0
	for id: String in MOTOR_PARTS:
		placed[id] = _inter.place_component_at_mm(id, x_mm, 0.0, 0.0)
		x_mm += 90.0
	await _frames(2)

	# Unpowered / idle: heatsink, metal can, power LED and phase LEDs must not be emissive
	for id: String in MOTOR_PARTS:
		var comp: ComponentInstance = placed[id]
		_check("%s placed" % id, comp != null)
		_check_eq("%s idle: 0 emissive materials (no parasitic Bloom)" % id, _emissive_materials(comp), [] as Array[String])

	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var baseline_by_id: Dictionary = {}
	for cycle: int in 3:
		for id: String in MOTOR_PARTS:
			var comp: ComponentInstance = placed[id]
			var tag: String = "Cycle %d %s" % [cycle + 1, id]
			_inter.select_component(comp)
			await _frames(2)
			_check_eq("%s select mounts its lazy section" % tag, inspector.get_active_lazy_section_keys(), [LAZY_KEYS[id]] as Array[StringName])
			inspector.set_collapsed(true)
			await _frames(2)
			_check_eq("%s collapse unmounts all lazy sections" % tag, inspector.get_active_lazy_section_keys().size(), 0)
			inspector.set_collapsed(false)
			await _frames(2)
			_check_eq("%s reopen remounts its lazy section" % tag, inspector.get_active_lazy_section_keys(), [LAZY_KEYS[id]] as Array[StringName])
			_inter.select_component(null)
			await _frames(2)
			_check_eq("%s deselect unmounts all lazy sections" % tag, inspector.get_active_lazy_section_keys().size(), 0)
			var nodes: int = inspector.get_node_count()
			_check("%s post-deselect < 500 (actual=%d)" % [tag, nodes], nodes < 500)
			if not baseline_by_id.has(id):
				baseline_by_id[id] = nodes
			else:
				_check_eq("%s zero node growth" % tag, nodes, int(baseline_by_id[id]))
	await _frames(3)
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_check("Zero orphan nodes leaked across 9 lifecycle cycles (before=%d, after=%d)" % [orphans_before, orphans_after],
		orphans_after <= orphans_before)
	_check_eq("Post-cycle node count matches last part baseline", inspector.get_node_count(), int(baseline_by_id[MOTOR_PARTS[-1]]))


# ---------------------------------------------------------------------------
# 4. 19_l298n_dc_motor_controller End-to-End + res:// Safety
# ---------------------------------------------------------------------------
func _test_example_19_motor_box_e2e() -> void:
	await _open_workshop()
	var path: String = _example_path(EX19)
	var opened: Dictionary = _workshop.open_project(path)
	_check("Ex19 opens cleanly (%s)" % opened.get("error", ""), bool(opened.get("ok", false)))
	await _frames(2)

	var autosave: AutosaveManager = _workshop.get_autosave()
	var nano: ComponentInstance = _find_by_id("arduino_nano")
	var l298n: ComponentInstance = _find_by_id("driver_l298n")
	var motor: ComponentInstance = _find_by_id("motor_dc_3_6v")
	var pot: ComponentInstance = _find_by_id("potentiometer_10k")
	var btn: ComponentInstance = _find_by_id("button_tactile_6mm")
	var sw: ComponentInstance = _find_by_id("switch_toggle")
	var rgb: ComponentInstance = _find_by_id("led_5mm_rgb")
	_check("Ex19 has Nano, L298N, motor, pot, button, switch, RGB LED, 3x 220R, 4x AA",
		nano != null and l298n != null and motor != null and pot != null and btn != null and sw != null
		and rgb != null and _find_all_by_id("resistor_220").size() == 3 and _find_all_by_id("battery_aa_1v5").size() == 4)
	_check("Ex19 switch_toggle starts ON", (sw.get_behavior() as ToggleSwitchBehavior).is_on)

	var rt := McuRuntime.new()
	_check("Ex19 firmware compiles", rt.load_sketch(nano.get_firmware_code(), nano.component_data))
	var mem: Dictionary = rt.get_memory()
	_check("Ex19 fits Nano Flash & SRAM (%s)" % str(mem),
		int(mem["flash_bytes"]) <= int(mem["flash_max"]) and int(mem["sram_bytes"]) <= int(mem["sram_max"]))

	_workshop.set_simulation_running(true)
	_step(0.30)
	_check_eq("Ex19 zero startup warnings", _all_warnings(), [])
	var st: Dictionary = l298n.get_driver_state()
	print("  [EX19] vms=%.3f V, 5V=%.3f V, rpm=%.1f" % [float(st["vms_v"]), float(st["logic_5v_v"]), motor.get_motor_rpm()])
	_check("Ex19 L298N powered", l298n.is_driver_powered())
	_check("Ex19 VMS ~6.0 V from 4x AA (got %.3f V)" % float(st["vms_v"]), absf(float(st["vms_v"]) - 6.0) <= 0.6)
	_check("Ex19 L298N 5V rail ~5.0 V (got %.3f V)" % float(st["logic_5v_v"]), absf(float(st["logic_5v_v"]) - 5.0) <= 0.25)
	_check("Ex19 motor spins CW at startup (rpm=%.1f, dir=%d)" % [motor.get_motor_rpm(), motor.get_motor_direction()],
		motor.get_motor_rpm() > 200.0 and motor.get_motor_direction() == 1)
	_check("Ex19 RGB green in FWD", rgb.get_rgb_intensities().y > 0.4 and rgb.get_rgb_intensities().x < 0.1)
	_check("Ex19 L298N power LED glows while powered", not _emissive_materials(l298n).is_empty())

	# Potentiometer sweeps RPM up smoothly (strictly increasing with the wiper)
	var rpms: Array[float] = []
	for wiper: float in [0.35, 0.55, 0.75, 0.95]:
		_inter.set_wiper_position(pot, wiper)
		_step(0.8)
		rpms.append(motor.get_motor_rpm())
	print("  [EX19] pot rpm sweep=%s" % str(rpms))
	var monotonic: bool = true
	for i: int in range(1, rpms.size()):
		monotonic = monotonic and rpms[i] > rpms[i - 1] + 20.0
	_check("Ex19 pot raises RPM smoothly & monotonically (%s)" % str(rpms), monotonic and rpms[0] > 50.0)

	# Button click reverses CW -> CCW (+ blue), and again CCW -> CW (+ green)
	_workshop._on_interactive_component_clicked(btn)
	_step(0.12)
	_workshop._on_interactive_component_clicked(btn)
	_step(0.8)
	_check("Ex19 button reverses motor to CCW (rpm=%.1f, dir=%d)" % [motor.get_motor_rpm(), motor.get_motor_direction()],
		motor.get_motor_rpm() > 500.0 and motor.get_motor_direction() == -1)
	_check("Ex19 RGB blue in REV", rgb.get_rgb_intensities().z > 0.4 and rgb.get_rgb_intensities().y < 0.1)
	_workshop._on_interactive_component_clicked(btn)
	_step(0.12)
	_workshop._on_interactive_component_clicked(btn)
	_step(0.8)
	_check("Ex19 second click restores CW (rpm=%.1f, dir=%d)" % [motor.get_motor_rpm(), motor.get_motor_direction()],
		motor.get_motor_rpm() > 500.0 and motor.get_motor_direction() == 1)
	_check("Ex19 RGB green again in FWD", rgb.get_rgb_intensities().y > 0.4 and rgb.get_rgb_intensities().z < 0.1)

	# Power switch OFF: VMS drops to 0 V and the propeller coasts down to 0 RPM (>= 3.0 s)
	_workshop._on_interactive_component_clicked(sw)
	_step(0.25)
	var coasting_rpm: float = motor.get_motor_rpm()
	_step(3.75)
	_check("Ex19 switch OFF cuts VMS (powered=%s, vms=%.2f)" % [str(l298n.is_driver_powered()), float(l298n.get_driver_state()["vms_v"])],
		not l298n.is_driver_powered() and float(l298n.get_driver_state()["vms_v"]) < 0.5)
	_check("Ex19 propeller coasts (still turning 0.25 s after OFF: %.1f RPM) and stops at 0 RPM after 4.0 s (%.2f)" % [
		coasting_rpm, motor.get_motor_rpm()], coasting_rpm > 1.0 and motor.get_motor_rpm() < 1.0)
	_check("Ex19 L298N power LED dark after switch OFF", _emissive_materials(l298n).is_empty())
	_check_eq("Ex19 zero warnings over the full cycle", _all_warnings(), [])
	_check("Ex19 nothing burned out", _inter.get_placed_components().all(
		func(c: ComponentInstance) -> bool: return not _sim.is_burned_out(c.instance_id)))
	_check("Ex19 zero firmware errors/warnings", _firmware_log_clean())

	_workshop.set_simulation_running(false)
	autosave._process(AutosaveManager.DELAY_SEC + 0.5)
	await _frames(2)
	_check_eq("Ex19 zero copy-on-edit / dirty", [autosave.get_project_path(), autosave.has_unsaved_changes()], [path, false])
	_check_eq("Ex19 zero files written", DirAccess.get_files_at(_work_dir).size(), 0)
	_workshop.open_project(path)
	await _frames(2)
	var sw_reloaded: ComponentInstance = _find_by_id("switch_toggle")
	_check("Ex19 reloaded example still has switch ON", sw_reloaded != null and (sw_reloaded.get_behavior() as ToggleSwitchBehavior).is_on)


# ---------------------------------------------------------------------------
# 5. 20_stepper_turntable_dial End-to-End + res:// Safety
# ---------------------------------------------------------------------------
func _test_example_20_stepper_dial_e2e() -> void:
	await _open_workshop()
	var path: String = _example_path(EX20)
	var opened: Dictionary = _workshop.open_project(path)
	_check("Ex20 opens cleanly (%s)" % opened.get("error", ""), bool(opened.get("ok", false)))
	await _frames(2)

	var autosave: AutosaveManager = _workshop.get_autosave()
	var nano: ComponentInstance = _find_by_id("arduino_nano")
	var uln: ComponentInstance = _find_by_id("driver_uln2003")
	var stepper: ComponentInstance = _find_by_id("stepper_28byj48")
	var lcd: ComponentInstance = _find_by_id("lcd_16x2_i2c")
	var btns: Array[ComponentInstance] = _find_all_by_id("button_tactile_6mm")
	_check("Ex20 has Nano, ULN2003, 28BYJ-48, LCD, PSU, 2 buttons",
		nano != null and uln != null and stepper != null and lcd != null
		and _find_by_id("power_supply_5v") != null and btns.size() == 2)
	_check("Ex20 sketch uses #include <Stepper.h>", nano.get_firmware_code().contains("#include <Stepper.h>"))
	var btn_cw: ComponentInstance = null
	var btn_ccw: ComponentInstance = null
	for b: ComponentInstance in btns:
		if b.instance_id.ends_with("_7"):
			btn_cw = b
		else:
			btn_ccw = b
	_check("Ex20 CW (D2) and CCW (D3) buttons found", btn_cw != null and btn_ccw != null)

	var rt := McuRuntime.new()
	_check("Ex20 firmware compiles", rt.load_sketch(nano.get_firmware_code(), nano.component_data))
	var mem: Dictionary = rt.get_memory()
	_check("Ex20 fits Nano Flash & SRAM (%s)" % str(mem),
		int(mem["flash_bytes"]) <= int(mem["flash_max"]) and int(mem["sram_bytes"]) <= int(mem["sram_max"]))

	# setup() self-test: phase LEDs A-D toggle while the stepper turns out and back to 0 deg
	_workshop.set_simulation_running(true)
	var patterns: Dictionary = {}
	var lit_channels: Array[bool] = [false, false, false, false]
	var led_glow_seen: bool = false
	var max_angle: float = 0.0
	var elapsed: float = 0.0
	while elapsed < 0.80:
		_step(0.016)
		elapsed += 0.016
		var ch: Array[bool] = uln.get_uln2003_channel_states()
		patterns[str(ch)] = true
		for i: int in 4:
			lit_channels[i] = lit_channels[i] or ch[i]
		if ch.has(true) and not _emissive_materials(uln).is_empty():
			led_glow_seen = true
		max_angle = maxf(max_angle, absf(stepper.get_stepper_total_angle_deg()))
	_check_eq("Ex20 zero startup warnings", _all_warnings(), [])
	_check("Ex20 ULN2003 powered", uln.is_driver_powered())
	_check("Ex20 phase LEDs toggle through >= 3 patterns (%d)" % patterns.size(), patterns.size() >= 3)
	_check_eq("Ex20 every phase A-D lit during self-test", lit_channels, [true, true, true, true] as Array[bool])
	_check("Ex20 lit phase LEDs glow (emissive)", led_glow_seen)
	_check("Ex20 self-test swings the stepper (max %.1f deg)" % max_angle, max_angle >= 15.0)
	_check("Ex20 self-test returns to 0 deg (%.2f)" % stepper.get_stepper_total_angle_deg(),
		absf(stepper.get_stepper_total_angle_deg()) <= 1.0)
	var lines: Array = lcd.get_lcd_state()["lines"]
	_check("Ex20 LCD shows 0 deg READY ('%s' / '%s')" % [lines[0], lines[1]],
		String(lines[0]).contains("0 deg") and String(lines[1]).contains("READY"))

	# D2 +45 deg, LCD live angle while moving and at rest
	_workshop._on_interactive_component_clicked(btn_cw)
	_step(0.05)
	_workshop._on_interactive_component_clicked(btn_cw)
	_step(0.20)
	var mid_angle: float = stepper.get_stepper_total_angle_deg()
	_check("Ex20 D2 starts turning CW at once (mid %.1f deg)" % mid_angle, mid_angle > 1.0 and mid_angle < 44.0)
	_step(0.55)
	_check("Ex20 D2 rotates to +45 deg (%.2f)" % stepper.get_stepper_total_angle_deg(),
		absf(stepper.get_stepper_total_angle_deg() - 45.0) <= 1.0)
	lines = lcd.get_lcd_state()["lines"]
	_check("Ex20 LCD shows 45 deg ('%s')" % lines[0], String(lines[0]).contains("45 deg") and String(lines[1]).contains("READY"))

	# D3 -45 deg twice: back to 0, then -45 (displayed as wrapped 315 deg on LCD)
	for step_spec: Array in [[0.0, "0 deg"], [-45.0, "315 deg"]]:
		var expected: float = float(step_spec[0])
		var lcd_expected: String = String(step_spec[1])
		_workshop._on_interactive_component_clicked(btn_ccw)
		_step(0.05)
		_workshop._on_interactive_component_clicked(btn_ccw)
		_step(0.75)
		var ang: float = stepper.get_stepper_total_angle_deg()
		_check("Ex20 D3 rotates to %.0f deg (%.2f)" % [expected, ang], absf(ang - expected) <= 1.0)
		lines = lcd.get_lcd_state()["lines"]
		_check("Ex20 LCD shows %s ('%s')" % [lcd_expected, lines[0]], String(lines[0]).contains(lcd_expected))
	_step(0.70)
	_check("Ex20 coils released / at rest after move (rpm=%.2f)" % stepper.get_stepper_rpm(), stepper.get_stepper_rpm() < 1.0)
	_check_eq("Ex20 zero warnings over full cycle", _all_warnings(), [])
	_check("Ex20 nothing burned out", _inter.get_placed_components().all(
		func(c: ComponentInstance) -> bool: return not _sim.is_burned_out(c.instance_id)))
	_check("Ex20 zero firmware errors/warnings", _firmware_log_clean())

	_workshop.set_simulation_running(false)
	await _frames(2)
	_check_eq("Ex20 phase LEDs dark after Stop (no parasitic Bloom)", _emissive_materials(uln), [] as Array[String])
	_check_eq("Ex20 stepper can not emissive", _emissive_materials(stepper), [] as Array[String])
	autosave._process(AutosaveManager.DELAY_SEC + 0.5)
	await _frames(2)
	_check_eq("Ex20 zero copy-on-edit / dirty", [autosave.get_project_path(), autosave.has_unsaved_changes()], [path, false])
	_check_eq("Ex20 zero files written", DirAccess.get_files_at(_work_dir).size(), 0)


# ---------------------------------------------------------------------------
# 6. Watertight Binary .stl of 19_ & 20_ (BASE, LID, PLATE) + Panel-Mount Cutouts
# ---------------------------------------------------------------------------
func _test_binary_stl_watertight_examples() -> void:
	for stem: String in [EX19, EX20]:
		var tag: String = stem.left(3)
		var loaded: Dictionary = ProjectSerializer.load_project_file(_example_path(stem), _registry)
		_check("%s loads via ProjectSerializer" % tag, bool(loaded.get("ok", false)))
		var pdata: Dictionary = loaded["data"]
		_check_eq("%s schema_version" % tag, int(pdata.get("schema_version", 0)), 1)
		var enc: EnclosureSettings = EnclosureSettings.from_dict(pdata.get("enclosure"))
		var layout: EnclosureLayout = EnclosureLayout.solve(pdata, _registry, enc.params)
		_check("%s enclosure eligible" % tag, layout.eligible)
		_check_eq("%s zero EnclosureLayout warnings (USB depth included)" % tag, layout.warnings, [] as Array[Dictionary])
		var usb_count: int = 0
		for c: Dictionary in layout.cutouts:
			if String(c.get("kind", "")) == "usb":
				usb_count += 1
				_check("%s USB recess <= 6.0 mm (%.2f)" % [tag, float(c["setback_mm"])],
					float(c["setback_mm"]) <= USB_MAX_SETBACK_MM + 0.001)
		_check("%s has a USB cutout" % tag, usb_count >= 1)

		# Panel-mounted motor (19_) and stepper with 8.0 mm off-center shaft (20_)
		var panel_id: String = "motor_dc_3_6v" if stem == EX19 else "stepper_28byj48"
		var part: Dictionary = {}
		for p: Dictionary in layout.panel_parts:
			if String(p["component_id"]) == panel_id:
				part = p
		_check("%s %s mounted on lid" % [tag, panel_id], not part.is_empty() and String(part.get("face", "")) == "top")
		var cut: Dictionary = {}
		for c: Dictionary in layout.cutouts:
			if not part.is_empty() and Array(c.get("instance_ids", [])).has(part["instance_id"]):
				cut = c
		_check("%s %s has a lid cutout" % [tag, panel_id], not cut.is_empty() and String(cut.get("face", "")) == "top")
		if stem == EX20 and not cut.is_empty():
			var origin: Vector3 = part["pos_mm"]
			var hole: Vector3 = cut["pos_mm"]
			var offset_mm: float = Vector2(hole.x - origin.x, hole.z - origin.z).length()
			_check("Ex20 stepper shaft cutout is circular (%s)" % String(cut.get("shape", "")), String(cut.get("shape", "")) == "circle")
			_check("Ex20 stepper cutout offset 8.0 mm from body origin (got %.3f mm)" % offset_mm,
				absf(offset_mm - STEPPER_SHAFT_OFFSET_MM) <= 0.05)

		var exporter := StlExporter.new(layout)
		for spec: Array in [
			[StlExporter.Target.BASE, "base", 1], [StlExporter.Target.LID, "lid", 1], [StlExporter.Target.PLATE, "plate", 2],
		]:
			var target: StlExporter.Target = spec[0]
			var stl_path: String = _work_dir.path_join("%s_%s.stl" % [tag, spec[1]])
			var name: String = stl_path.get_file()
			var res: Dictionary = exporter.export_stl(target, stl_path)
			_check("%s export ok (%s)" % [name, res.get("error", "")], bool(res.get("ok", false)))
			var parsed: Dictionary = StlExporter.parse_binary_stl(FileAccess.get_file_as_bytes(stl_path))
			_check("%s parses (%d tris)" % [name, int(parsed.get("triangles", 0))],
				bool(parsed.get("ok", false)) and int(parsed.get("triangles", 0)) > 0)
			var stats: Dictionary = EnclosureMeshValidator.validate(parsed["triangles_mm"], exporter.get_bounds_mm(target))
			var bounds: AABB = stats["bounds_mm"]
			_check("%s watertight" % name, bool(stats["watertight"]))
			_check_eq("%s 0 open edges" % name, int(stats["open_edges"]), 0)
			_check_eq("%s 0 non-manifold edges" % name, int(stats["non_manifold_edges"]), 0)
			_check_eq("%s 0 degenerate triangles" % name, int(stats["degenerate_triangles"]), 0)
			_check("%s positive volume (%.1f mm^3)" % [name, float(stats["signed_volume_mm3"])], float(stats["signed_volume_mm3"]) > 0.0)
			_check("%s min_z == 0.0 (%.4f)" % [name, bounds.position.z], absf(bounds.position.z) <= 0.001)
			_check_eq("%s shells" % name, int(stats["shells"]), int(spec[2]))
			DirAccess.remove_absolute(stl_path)


# ---------------------------------------------------------------------------
# 7. All 20 Examples, Round-Trip of the 3 Motor & Driver Parts & Legacy Saves
# ---------------------------------------------------------------------------
func _test_regression_roundtrip_and_legacy() -> void:
	await _open_workshop()

	# 7a. Round-trip with driver_l298n, driver_uln2003, stepper_28byj48 + Nano + wires
	var nano: ComponentInstance = _inter.place_component_at_mm("arduino_nano", 0.0, 60.0, 0.0)
	var l298n: ComponentInstance = _inter.place_component_at_mm("driver_l298n", -90.0, -40.0, 0.0)
	var uln: ComponentInstance = _inter.place_component_at_mm("driver_uln2003", 0.0, -40.0, 0.0)
	var stp: ComponentInstance = _inter.place_component_at_mm("stepper_28byj48", 90.0, -40.0, 0.0)
	_wires.add_wire(nano, "D5", l298n, "ENA")
	_wires.add_wire(nano, "D6", l298n, "IN1")
	_wires.add_wire(nano, "GND", l298n, "GND")
	_wires.add_wire(nano, "D8", uln, "IN1")
	_wires.add_wire(nano, "D9", uln, "IN2")
	_wires.add_wire(uln, "OUT1", stp, "COIL1")
	_wires.add_wire(uln, "OUT2", stp, "COIL2")
	_wires.add_wire(uln, "COM", stp, "COM")
	var stp_pos: Vector3 = stp.get_position_mm()
	var saved: Dictionary = ProjectSerializer.save_project(
		"s16_roundtrip", _inter.get_placed_components(), _wires.get_wires(), _work_dir
	)
	_check("Round-trip save ok (%s)" % saved.get("error", ""), bool(saved.get("ok", false)))
	var rt_path: String = saved["path"]
	var json: Variant = JSON.parse_string(FileAccess.get_file_as_string(rt_path))
	_check("Round-trip file is schema_version 1", json is Dictionary and int((json as Dictionary).get("schema_version", 0)) == 1)
	var loaded: Dictionary = _workshop.load_project(rt_path)
	_check("Round-trip reload ok (%s)" % loaded.get("error", ""), bool(loaded.get("ok", false)))
	_check_eq("Round-trip restored 4 components", _inter.get_placed_components().size(), 4)
	_check_eq("Round-trip restored 8 wires", _wires.get_wires().size(), 8)
	for id: String in MOTOR_PARTS:
		_check("Round-trip restored %s" % id, _find_by_id(id) != null)
	var stp2: ComponentInstance = _find_by_id("stepper_28byj48")
	_check("Round-trip stepper keeps its position", stp2 != null and stp2.get_position_mm().distance_to(stp_pos) < 0.01)
	DirAccess.remove_absolute(rt_path)
	DirAccess.remove_absolute(rt_path.get_basename().get_basename() + ".thumb.png")

	# 7b. All 20 built-in examples with 0 errors and 0 warnings
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_check_eq("Exactly 20 built-in examples listed", examples.size(), 20)
	var ex_file_count: int = 0
	for fname: String in DirAccess.get_files_at(ProjectSerializer.EXAMPLES_DIR):
		if fname.ends_with(ProjectSerializer.FILE_EXTENSION):
			ex_file_count += 1
	_check_eq("20 example files on disk", ex_file_count, 20)
	var autosave: AutosaveManager = _workshop.get_autosave()
	for entry: Dictionary in examples:
		var tag: String = String(entry["file_name"]).get_slice(".", 0)
		var path: String = entry["path"]
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		_check("%s schema_version 1" % tag, data is Dictionary and int((data as Dictionary).get("schema_version", 0)) == 1)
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
		_check("%s zero firmware errors/warnings" % tag, _firmware_log_clean())
		for comp: ComponentInstance in _inter.get_placed_components():
			_check("%s:%s intact" % [tag, comp.instance_id], not _sim.is_burned_out(comp.instance_id))
		_workshop.set_simulation_running(false)
		autosave._process(AutosaveManager.DELAY_SEC + 0.5)
		await _frames(2)
		_check_eq("%s zero copy-on-edit / dirty" % tag,
			[autosave.get_project_path(), autosave.has_unsaved_changes()], [path, false])
	_check_eq("Zero files written while running 20 examples", DirAccess.get_files_at(_work_dir).size(), 0)

	# 7c. Legacy .microlab.json fixtures load and run cleanly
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
		_check("Legacy %s loads (%s)" % [p.get_file(), l.get("error", "")], bool(l.get("ok", false)))
		_workshop.set_simulation_running(true)
		_step(0.10)
		_check("Legacy %s runs" % p.get_file(), _workshop.is_simulating())
		_workshop.set_simulation_running(false)
	_close_workshop()
	await _frames(3)
	_check_eq("Zero orphan nodes after legacy fixtures", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
