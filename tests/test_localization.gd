extends SceneTree
## Localization (UA / EN): end-to-end verification suite:
##   1. All 36 components have valid, non-empty `en` and `uk` localized names, descriptions,
##      category labels, specs badges, compatibility/restriction notes, zero "Arduino" brand
##      strings, and live Inspector / ComponentLibrary retranslation + bilingual search
##      (Ukrainian name, English name, component ID).
##   2. All 14 built-in examples have valid `en` and `uk` localized display names, descriptions,
##      and badges in OpenProjectPanel (with Saved Projects before Example Projects), and every
##      example loads and simulates cleanly in `uk` locale with zero errors.
##   3. ControlsPanel (F1) renders all 6 sections cleanly in both `en` and `uk`, preserves physical
##      keyboard keycaps (W/A/S/D/G/R/S/Delete), translates mouse keycaps, and fits inside both
##      1600x900 and 1920x1080 without clipping or vertical scrolling.
##   4. Complete catalog integrity: zero missing keys (across scripts/, all 36 components, all 14
##      examples, and ControlsPanel) and 100% format-placeholder parity across microlab.csv and
##      compiled .translation resources.
##   5. Export readiness: export_presets.cfg includes *.translation, *.ttf (all 4 FiraSans static
##      weights present on disk), and FiraSans-OFL.txt.
##   6. Zero orphan nodes leaked and clean restoration of Settings + "en" locale.
##
## Run: godot --headless --path . --script res://tests/test_localization.gd

const EN_TRANS_PATH: String = "res://assets/translations/microlab.en.translation"
const UK_TRANS_PATH: String = "res://assets/translations/microlab.uk.translation"
const CSV_PATH: String = "res://assets/translations/microlab.csv"
const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const EXPECTED_COMPONENT_COUNT: int = 41
const EXPECTED_EXAMPLE_COUNT: int = 16
const FIRA_FILES: PackedStringArray = [
	"res://assets/fonts/FiraSans-Regular.ttf",
	"res://assets/fonts/FiraSans-Medium.ttf",
	"res://assets/fonts/FiraSans-SemiBold.ttf",
	"res://assets/fonts/FiraSans-Bold.ttf",
	"res://assets/fonts/FiraSans-OFL.txt",
]

var _passed: int = 0
var _failed: int = 0
var _total_csv_keys: int = 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Localization Tests ===")
	var orphans_before: int = _orphan_count()
	var settings: Node = get_root().get_node_or_null("Settings")
	var orig_lang: String = str(settings.get("language")) if settings != null else "en"

	var registry := ComponentRegistry.new()
	var loaded_count: int = registry.load_from_directory()
	_check_eq("ComponentRegistry loads all 36 components", loaded_count, EXPECTED_COMPONENT_COUNT)
	_check_eq("ComponentRegistry has zero load errors", registry.get_errors().size(), 0)

	await _test_components_and_bilingual_search(registry)
	await _test_examples_localized_and_simulating(registry)
	await _test_controls_panel_en_and_uk()
	_test_catalog_completeness_and_placeholders(registry)
	_test_export_and_fonts()

	# Clean restore
	TranslationServer.set_locale("en")
	if settings != null:
		settings.set("language", orig_lang)
		settings.call("apply_settings")

	await _frames(4)
	var orphans_after: int = _orphan_count()
	_check(
		"Zero orphan nodes leaked (before=%d, after=%d)" % [orphans_before, orphans_after],
		orphans_after <= orphans_before
	)

	print("  [INFO] Total catalog keys: %d | Components: %d | Examples: %d" % [
		_total_csv_keys, loaded_count, ProjectSerializer.list_example_projects().size()
	])
	print("=== Localization Tests: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("  [FAIL] %s" % label)


func _check_eq(label: String, actual: Variant, expected: Variant) -> void:
	if actual == expected:
		_passed += 1
	else:
		_failed += 1
		printerr("  [FAIL] %s: got %s, expected %s" % [label, str(actual), str(expected)])


func _frames(count: int = 2) -> void:
	for _i: int in range(count):
		await process_frame


func _orphan_count() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


# ---------------------------------------------------------------------------
# 1. All 36 components + bilingual ComponentLibrary search + Inspector live refresh
# ---------------------------------------------------------------------------
func _test_components_and_bilingual_search(registry: ComponentRegistry) -> void:
	print("[1/5] All 36 components localization, specs, and bilingual search...")
	var uk_tr := ResourceLoader.load(UK_TRANS_PATH) as Translation
	_check("uk Translation loaded", uk_tr != null)
	if uk_tr == null:
		return

	var parts: Array[ComponentData] = registry.get_all()
	_check_eq("Exactly 36 components", parts.size(), EXPECTED_COMPONENT_COUNT)
	_check_eq("Exactly 5 categories", ComponentData.VALID_CATEGORIES.size(), 5)
	_check_eq("Exactly 6 pin types", ComponentData.VALID_PIN_TYPES.size(), 6)

	for cat: String in ComponentData.VALID_CATEGORIES:
		var uk_cat: String = String(uk_tr.get_message(StringName(cat)))
		_check("Category '%s' has non-empty uk translation ('%s')" % [cat, uk_cat],
			not uk_cat.is_empty() and uk_cat != cat)

	var non_translated_descs: PackedStringArray = []
	var missing_fields: PackedStringArray = []
	var brand_hits: PackedStringArray = []

	TranslationServer.set_locale("uk")
	for data: ComponentData in parts:
		var uk_name: String = String(uk_tr.get_message(StringName(data.name)))
		var uk_desc: String = String(uk_tr.get_message(StringName(data.description)))
		if uk_name.is_empty():
			missing_fields.append("%s.name" % data.id)
		if uk_desc.is_empty():
			missing_fields.append("%s.description" % data.id)
		elif uk_desc == data.description:
			non_translated_descs.append(data.id)
		if data.name.containsn("arduino") or data.description.containsn("arduino") or uk_name.containsn("arduino") or uk_desc.containsn("arduino"):
			brand_hits.append(data.id)

		for spec_key: String in ["type", "badge", "interface", "arch", "compatible_boards", "incompatible_with", "incompatible_notes", "notes", "v_range_v", "i_limit_range_a"]:
			if data.specs.has(spec_key):
				var raw_val: String = String(data.specs[spec_key])
				if not raw_val.is_empty() and String(uk_tr.get_message(StringName(raw_val))).is_empty():
					missing_fields.append("%s.specs.%s" % [data.id, spec_key])

		# Verify Ukrainian units in dimensions text
		_check("%s dimensions text uses Ukrainian 'мм'" % data.id, data.get_dimensions_text().ends_with("мм"))

	_check("Zero missing component name/description/specs keys in uk (%s)" % ", ".join(missing_fields.slice(0, 10)),
		missing_fields.is_empty())
	_check("All 36 component descriptions are genuinely translated in uk (%s)" % ", ".join(non_translated_descs.slice(0, 10)),
		non_translated_descs.is_empty())
	_check("Zero user-facing 'Arduino' strings in component en/uk copy (%s)" % ", ".join(brand_hits),
		brand_hits.is_empty())

	# Bilingual search via ComponentRegistry and ComponentLibrary in uk locale
	var lib_vp := SubViewport.new()
	lib_vp.size = Vector2i(1600, 900)
	get_root().add_child(lib_vp)

	var library := ComponentLibrary.new()
	library.set_registry(registry)
	lib_vp.add_child(library)
	await _frames(2)

	# Ukrainian search: "резистор" -> finds resistor_220, resistor_10k, sensor_ldr (Фоторезистор)
	library.set_search_text("резистор")
	var uk_res_ids: PackedStringArray = library.get_visible_component_ids()
	_check("Bilingual search 'резистор' finds 220Ω and 10kΩ resistors (%s)" % str(uk_res_ids),
		uk_res_ids.has("resistor_220") and uk_res_ids.has("resistor_10k"))

	# Mixed-case Ukrainian search: "ДАТЧИК"
	library.set_search_text("ДАТЧИК")
	var uk_sens_ids: PackedStringArray = library.get_visible_component_ids()
	_check("Case-insensitive Ukrainian search 'ДАТЧИК' finds sensors (%s)" % str(uk_sens_ids),
		uk_sens_ids.has("sensor_ds18b20") and uk_sens_ids.has("sensor_hcsr04") and uk_sens_ids.has("sensor_pir_hc_sr501"))

	# Canonical English search while in Ukrainian locale: "uno"
	library.set_search_text("uno")
	var en_uno_ids: PackedStringArray = library.get_visible_component_ids()
	_check("English search 'uno' works in uk locale (%s)" % str(en_uno_ids), en_uno_ids.has("arduino_uno"))

	# Component ID search while in Ukrainian locale: "ws2812b"
	library.set_search_text("ws2812b")
	var id_ws_ids: PackedStringArray = library.get_visible_component_ids()
	_check("ID search 'ws2812b' works in uk locale (%s)" % str(id_ws_ids), id_ws_ids.has("ws2812b_strip_8"))

	# Verify localized item row text and PartRowButton tooltip
	library.set_search_text("")
	var res_btn: Button = library.get_item_button("resistor_220")
	_check("ComponentLibrary shows Ukrainian name for resistor_220",
		res_btn != null and _tree_has_text(res_btn, "Резистор 220 Ом"))
	_check("PartRowButton tooltip is localized in uk",
		res_btn != null and res_btn.tooltip_text.contains("Струмообмежувальний"))

	# Live locale switch to English updates library labels
	TranslationServer.set_locale("en")
	library.retranslate()
	await _frames(1)
	var res_btn_en: Button = library.get_item_button("resistor_220")
	_check("ComponentLibrary reverts to English name for resistor_220",
		res_btn_en != null and _tree_has_text(res_btn_en, "220Ω Axial Resistor"))

	# InspectorPanel & InspectorSpecsCard live refresh in uk
	var inspector := InspectorPanel.new()
	lib_vp.add_child(inspector)
	var bench_data: ComponentData = registry.get_component("power_supply_bench")
	var bench_inst: ComponentInstance = ComponentFactory.create_instance(bench_data, false, "test_psu_1")
	lib_vp.add_child(bench_inst)
	inspector.set_selected_component(bench_inst)
	await _frames(1)
	_check("Inspector displays English name in en", _tree_has_text(inspector, "Bench Power Supply 30V 3A"))

	TranslationServer.set_locale("uk")
	inspector.retranslate()
	await _frames(1)
	_check("Inspector refreshes live to Ukrainian name", _tree_has_text(inspector, "Лабораторний БЖ 30 В 3 А"))
	_check("InspectorSpecsCard refreshes live to Ukrainian voltage range", _tree_has_text(inspector.get_specs_card(), "0–30 В"))
	_check("InspectorSpecsCard refreshes live to Ukrainian current range", _tree_has_text(inspector.get_specs_card(), "0.01–3.00 А"))

	TranslationServer.set_locale("en")
	lib_vp.queue_free()
	await _frames(3)


# ---------------------------------------------------------------------------
# 2. All 14 built-in examples localized + load/simulate cleanly in uk locale
# ---------------------------------------------------------------------------
func _test_examples_localized_and_simulating(registry: ComponentRegistry) -> void:
	print("[2/5] All 14 built-in examples localized in OpenProjectPanel and simulating in uk...")
	var uk_tr := ResourceLoader.load(UK_TRANS_PATH) as Translation
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_check_eq("Exactly 16 built-in examples found", examples.size(), EXPECTED_EXAMPLE_COUNT)

	var vp := SubViewport.new()
	vp.size = Vector2i(1600, 900)
	get_root().add_child(vp)

	var panel := OpenProjectPanel.new()
	vp.add_child(panel)
	await _frames(2)

	# Verify Saved Projects section appears before Example Projects section
	var saved_heading: Control = panel.find_child("SavedHeading", true, false) as Control
	var example_heading: Control = panel.find_child("ExampleHeading", true, false) as Control
	panel.open()
	await _frames(2)
	_check("Saved Projects listed before Example Projects",
		saved_heading != null and example_heading != null
		and saved_heading.get_global_rect().position.y < example_heading.get_global_rect().position.y)

	# Check en display names, descriptions, and badges
	TranslationServer.set_locale("en")
	panel.retranslate()
	await _frames(2)
	var en_cards: Array[ProjectCard] = panel.get_example_cards()
	_check_eq("OpenProjectPanel renders 16 example cards in en", en_cards.size(), EXPECTED_EXAMPLE_COUNT)
	var en_names: Array[String] = []
	var en_descs: Array[String] = []
	for i: int in range(examples.size()):
		var entry: Dictionary = examples[i]
		var en_name: String = ProjectCard.get_display_name(entry)
		var en_desc: String = OpenProjectPanel.get_description(entry)
		en_names.append(en_name)
		en_descs.append(en_desc)
		_check("Example %02d has non-empty en name & description" % (i + 1),
			not en_name.is_empty() and not en_desc.is_empty())
		_check("Example %02d en card shows display name & description tooltip" % (i + 1),
			en_cards[i].get_name_plate().text == en_name and en_cards[i].tooltip_text.contains(en_desc))

	# Switch to uk and verify all 14 examples translate cleanly
	TranslationServer.set_locale("uk")
	panel.retranslate()
	await _frames(2)
	var uk_cards: Array[ProjectCard] = panel.get_example_cards()
	_check_eq("OpenProjectPanel renders 16 example cards in uk", uk_cards.size(), EXPECTED_EXAMPLE_COUNT)
	for i: int in range(examples.size()):
		var entry: Dictionary = examples[i]
		var uk_name: String = ProjectCard.get_display_name(entry)
		var uk_desc: String = OpenProjectPanel.get_description(entry)
		var uk_badges: PackedStringArray = OpenProjectPanel.get_badges(entry)
		_check("Example %02d translated in uk ('%s')" % [i + 1, uk_name],
			not uk_name.is_empty() and uk_name != en_names[i] and not uk_name.containsn("arduino"))
		_check("Example %02d description translated in uk" % (i + 1),
			not uk_desc.is_empty() and uk_desc != en_descs[i] and not uk_desc.containsn("arduino"))
		_check("Example %02d badges present (%s)" % [i + 1, str(uk_badges)], uk_badges.size() >= 2)
		_check("Example %02d uk card shows translated name & tooltip" % (i + 1),
			uk_cards[i].get_name_plate().text == uk_name and uk_cards[i].tooltip_text.contains(uk_desc))
		# Copy-on-edit protection: example path stays under res:// and cannot be deleted
		_check("Example %02d remains read-only res:// path" % (i + 1),
			ProjectSerializer.is_example_path(entry["path"]) and uk_cards[i].find_child("Delete*", true, false) == null)

	panel.close()
	vp.queue_free()
	await _frames(3)

	# Load and briefly simulate every single one of the 14 examples in uk locale
	TranslationServer.set_locale("uk")
	var ws_vp := SubViewport.new()
	ws_vp.size = Vector2i(1600, 900)
	get_root().add_child(ws_vp)
	var workshop: Node3D = (load(WORKSHOP_SCENE) as PackedScene).instantiate() as Node3D
	ws_vp.add_child(workshop)
	workshop.set_process(false)
	await _frames(3)

	var mcu_sim: McuSimulation = workshop.call("get_mcu_simulation")
	var inter: WorkbenchInteraction = workshop.call("get_interaction")
	for i: int in range(examples.size()):
		var entry: Dictionary = examples[i]
		var load_res: Dictionary = workshop.call("open_project", entry["path"])
		_check("Example %02d (%s) loads cleanly in uk locale" % [i + 1, entry["file_name"]],
			bool(load_res.get("ok", false)))
		workshop.set_process(true)
		if not bool(workshop.call("is_simulating")):
			workshop.call("toggle_simulation")
		_check("Example %02d starts simulation in uk locale" % (i + 1), bool(workshop.call("is_simulating")))
		await _frames(4)
		var any_err: String = ""
		if mcu_sim != null and inter != null:
			for comp: ComponentInstance in inter.get_placed_components():
				if comp.is_mcu_board():
					var rt: McuRuntime = mcu_sim.get_runtime(comp.instance_id)
					if rt != null and rt.has_error():
						any_err = rt.get_error()
		_check("Example %02d simulates cleanly in uk locale (err='%s')" % [i + 1, any_err], any_err.is_empty())
		if bool(workshop.call("is_simulating")):
			workshop.call("toggle_simulation")
		workshop.set_process(false)

	ws_vp.queue_free()
	await _frames(4)
	TranslationServer.set_locale("en")


# ---------------------------------------------------------------------------
# 3. ControlsPanel (F1) accuracy, keycap hygiene, and fit at 1600x900 & 1920x1080
# ---------------------------------------------------------------------------
func _test_controls_panel_en_and_uk() -> void:
	print("[3/5] ControlsPanel (F1) localization, keycap fidelity, and fit...")
	var uk_tr := ResourceLoader.load(UK_TRANS_PATH) as Translation
	var all_sections: Dictionary = ControlsPanel.LEFT_COLUMN.merged(ControlsPanel.RIGHT_COLUMN)
	_check_eq("ControlsPanel has 6 sections", all_sections.size(), 6)

	for sec_title: String in all_sections:
		_check("ControlsPanel section '%s' has uk translation" % sec_title,
			not String(uk_tr.get_message(StringName(sec_title))).is_empty())
		for row: Array in all_sections[sec_title]:
			var keys: String = row[0]
			var action: String = row[1]
			_check("ControlsPanel action '%s' has uk translation" % action,
				not String(uk_tr.get_message(StringName(action))).is_empty())
			for k: String in keys.split(" / "):
				if ControlsPanel.TRANSLATABLE_KEY_BADGES.has(k):
					_check("ControlsPanel mouse badge '%s' has uk translation" % k,
						not String(uk_tr.get_message(StringName(k))).is_empty())

	for locale: String in ["en", "uk"]:
		TranslationServer.set_locale(locale)
		for screen: Vector2i in [Vector2i(1600, 900), Vector2i(1920, 1080)]:
			var vp := SubViewport.new()
			vp.size = screen
			get_root().add_child(vp)
			var panel := ControlsPanel.new()
			panel.theme = ThemeBuilder.build_tactile_theme()
			vp.add_child(panel)
			await _frames(2)
			panel.open()
			await _frames(3)

			var box: Control = panel.find_child("Panel", true, false) as Control
			var scroll: ScrollContainer = panel.find_child("Scroll", true, false) as ScrollContainer
			var rect: Rect2 = box.get_global_rect()
			_check("ControlsPanel [%s %dx%d] fits within screen margins (%s)" % [locale, screen.x, screen.y, str(rect)],
				Rect2(Vector2.ZERO, Vector2(screen)).grow(-ControlsPanel.SCREEN_MARGIN_PX + 1.0).encloses(rect))
			var vbar: VScrollBar = scroll.get_v_scroll_bar()
			_check("ControlsPanel [%s %dx%d] shows all rows without vertical overflow (max=%.1f, page=%.1f)" % [
				locale, screen.x, screen.y, vbar.max_value, vbar.page
			], vbar.max_value <= vbar.page + 1.0)

			var left: Control = panel.find_child("LeftColumn", true, false) as Control
			var right: Control = panel.find_child("RightColumn", true, false) as Control
			_check("ControlsPanel [%s %dx%d] two columns do not overlap or clip" % [locale, screen.x, screen.y],
				left.get_global_rect().end.x < right.get_global_rect().position.x
				and rect.encloses(left.get_global_rect()) and rect.encloses(right.get_global_rect()))

			if locale == "uk":
				# Physical keyboard keycaps W, A, S, D, Delete stay physical keycaps (never "Т" or "Видалити")
				var cam_sec: Control = panel.find_child("Camera", true, false) as Control
				var tools_sec: Control = panel.find_child("Tools & Editing".validate_node_name(), true, false) as Control
				var studio_sec: Control = panel.find_child("Enclosure Studio".validate_node_name(), true, false) as Control
				_check("ControlsPanel uk keeps physical 'S' keycap in WASD (not 'Т')",
					cam_sec != null and _tree_has_text(cam_sec, "S") and not _tree_has_text(cam_sec, "Т"))
				_check("ControlsPanel uk keeps physical 'S' keycap in Studio G/R/S (not 'Т')",
					studio_sec != null and _tree_has_text(studio_sec, "S") and not _tree_has_text(studio_sec, "Т"))
				_check("ControlsPanel uk keeps physical 'Delete' keycap (not 'Видалити')",
					tools_sec != null and _tree_has_text(tools_sec, "Delete") and not _tree_has_text(tools_sec, "Видалити"))
				_check("ControlsPanel uk disables Label auto-translate on physical keycaps",
					cam_sec != null and cam_sec.find_children("KeyBadge*", "Label", true, false).all(
						func(lbl: Node) -> bool: return lbl.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED
					))
				_check("ControlsPanel uk translates mouse keycap 'LMB Drag' -> 'Тягнути ЛКМ'",
					cam_sec != null and _tree_has_text(cam_sec, "Тягнути ЛКМ"))

			panel.close()
			vp.queue_free()
			await _frames(2)

	TranslationServer.set_locale("en")


# ---------------------------------------------------------------------------
# 4. Full catalog completeness & placeholder parity
# ---------------------------------------------------------------------------
func _test_catalog_completeness_and_placeholders(registry: ComponentRegistry) -> void:
	print("[4/5] Full microlab.csv / .translation catalog integrity & placeholder parity...")
	var uk_tr := ResourceLoader.load(UK_TRANS_PATH) as Translation
	var en_tr := ResourceLoader.load(EN_TRANS_PATH) as Translation
	_check("en and uk Translation resources loaded", en_tr != null and uk_tr != null)
	if en_tr == null or uk_tr == null:
		return

	var rows: Array[PackedStringArray] = _read_csv_rows(CSV_PATH)
	_total_csv_keys = maxi(0, rows.size() - 1)
	_check("microlab.csv contains UI + components + examples + F1 keys (%d)" % _total_csv_keys,
		_total_csv_keys >= 1400)

	var fmt_re := RegEx.create_from_string("%%|(?<!\\d)%[-+#0]*\\d*(?:\\.\\d+)?[sdifxXoecgp]")
	var seen: Dictionary = {}
	var dup_keys: PackedStringArray = []
	var bad_ph: PackedStringArray = []
	var empty_uk: PackedStringArray = []
	var brand_hits: PackedStringArray = []

	for i: int in range(1, rows.size()):
		var row: PackedStringArray = rows[i]
		if row.size() < 3:
			continue
		var key: String = row[0]
		var en_val: String = row[1]
		var uk_val: String = row[2]
		if seen.has(key):
			dup_keys.append(key)
		seen[key] = true
		if uk_val.strip_edges().is_empty():
			empty_uk.append(key)
		if key.containsn("arduino") or en_val.containsn("arduino") or uk_val.containsn("arduino"):
			brand_hits.append(key)
		if _join_placeholders(fmt_re, key) != _join_placeholders(fmt_re, uk_val):
			bad_ph.append(key)
		if String(uk_tr.get_message(StringName(key))).is_empty():
			empty_uk.append("compiled:" + key)

	_check("Zero duplicate keys in microlab.csv (%s)" % ", ".join(dup_keys.slice(0, 5)), dup_keys.is_empty())
	_check("Zero empty keys in CSV or compiled uk translation (%s)" % ", ".join(empty_uk.slice(0, 5)), empty_uk.is_empty())
	_check("100%% format-placeholder parity across entire catalog (%s)" % ", ".join(bad_ph.slice(0, 5)), bad_ph.is_empty())
	_check("Zero user-facing 'Arduino' strings in catalog (%s)" % ", ".join(brand_hits.slice(0, 5)), brand_hits.is_empty())

	# Confirm every component & example key is present in compiled uk translation
	for data: ComponentData in registry.get_all():
		_check("Compiled uk has component name '%s'" % data.id,
			not String(uk_tr.get_message(StringName(data.name))).is_empty())
	for ex: Dictionary in ProjectSerializer.list_example_projects():
		var disp_key: String = String(ex["name"]).replace("_", " ")
		_check("Compiled uk has example name '%s'" % disp_key,
			not String(uk_tr.get_message(StringName(disp_key))).is_empty())


# ---------------------------------------------------------------------------
# 5. Export preset & Fira Sans static font bundle check
# ---------------------------------------------------------------------------
func _test_export_and_fonts() -> void:
	print("[5/5] export_presets.cfg and Fira Sans static font bundle checks...")
	for fpath: String in FIRA_FILES:
		_check("Font/license asset exists: %s" % fpath, FileAccess.file_exists(fpath))
	_check("Compiled en translation exists", FileAccess.file_exists(EN_TRANS_PATH))
	_check("Compiled uk translation exists", FileAccess.file_exists(UK_TRANS_PATH))

	var cfg: String = FileAccess.get_file_as_string("res://export_presets.cfg")
	var include_line: String = ""
	var exclude_line: String = ""
	for line: String in cfg.split("\n"):
		if line.begins_with("include_filter="):
			include_line = line
		elif line.begins_with("exclude_filter="):
			exclude_line = line
	_check("export_presets.cfg includes *.translation", include_line.contains("*.translation"))
	_check("export_presets.cfg includes *.ttf", include_line.contains("*.ttf"))
	_check("export_presets.cfg includes *-OFL.txt", include_line.contains("*-OFL.txt"))
	_check("export_presets.cfg does not exclude translations or fonts",
		not exclude_line.contains("translations") and not exclude_line.contains("fonts"))


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
static func _read_csv_rows(path: String) -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = []
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return rows
	while not f.eof_reached():
		var row: PackedStringArray = f.get_csv_line()
		if row.size() == 1 and row[0].is_empty():
			continue
		rows.append(row)
	return rows


static func _join_placeholders(re: RegEx, text: String) -> String:
	var parts: PackedStringArray = []
	for m: RegExMatch in re.search_all(text):
		parts.append(m.get_string())
	return "|".join(parts)


func _tree_has_text(node: Node, expected: String) -> bool:
	if node == null:
		return false
	if node is Label and (node as Label).text == expected:
		return true
	if node is Button and (node as Button).text == expected:
		return true
	for child: Node in node.get_children():
		if _tree_has_text(child, expected):
			return true
	return false
