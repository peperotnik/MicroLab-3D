extends SceneTree
## Autosave & tactile UI, end to end: from the live main menu through a named project that saves itself, back to Continue and
## the gallery and its deletion; built-in projects that stay as they are; Ctrl in the Enclosure Studio and its .stl files; the
## floating HUD, dock, code panel and lighting; the loading vignettes; and every built-in example.
## Run: godot --headless --path . --script res://tests/test_autosave_and_tactile_ui.gd
## Exit code 0 = all passed, 1 = failure. With `-- _test_name`, only that part is run.

const MENU_SCENE: String = "res://scenes/main/main_menu.tscn"
const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const WORK_DIR: String = "user://test_autosave_and_tactile_ui"
const TEMP_SETTINGS_PATH: String = "user://test_autosave_and_tactile_ui.cfg"
const FIXTURE: String = "res://tests/fixtures/flat_gadget.microlab.json"
const DIMMER: String = "res://data/examples/02_pwm_dimmer.microlab.json"
const NANO_PERFBOARD: String = "res://data/examples/06_arduino_nano_soldered_perfboard.microlab.json"
const ROBOT: String = "res://data/examples/10_studio_robo_head_hcsr04.microlab.json"
const EXAMPLE_COUNT: int = 16
const SIZES: Array[Vector2i] = [Vector2i(1600, 900), Vector2i(1920, 1080)]
const CHAIN: Array = [["A1", "A2"], ["A2", "A3"], ["A3", "A4"]]
const EYE_MM := Vector3(150.0, 130.0, 210.0)

var _checks: int = 0
var _failures: int = 0
var _started: bool = false
var _log := Log.new()
var _settings: Node
var _workshop: Node3D
var _hud: WorkshopHUD
var _inter: WorkbenchInteraction
var _autosave: AutosaveManager
var _view: SubViewport
var _menu: Control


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
	var old_project: String = _settings.last_opened_project
	var old_scale_size: Vector2i = root.content_scale_size
	_settings.config_path = TEMP_SETTINGS_PATH
	_settings.reset_defaults()
	var originals: Dictionary = _hash_built_ins()

	for test: Callable in [
		_test_flow, _test_built_ins_stay, _test_studio, _test_hud, _test_code_panel, _test_inspector_and_lighting,
		_test_perfboard_layers, _test_menu_and_gallery, _test_vignettes, _test_examples,
	]:
		if OS.get_cmdline_user_args().is_empty() or OS.get_cmdline_user_args().has(String(test.get_method())):
			var from: int = Time.get_ticks_msec()
			_clear_work_dir()
			DirAccess.make_dir_recursive_absolute(WORK_DIR)
			_settings.last_opened_project = ""
			await test.call()
			UiSpring.animate_headless = false
			ComponentInstance.animate_headless = false
			LoadingVignette.animate_headless = false
			_close_menu()
			_close_workshop()
			if current_scene != null:
				unload_current_scene()
			await _frames()
			print("  %s: %d ms" % [test.get_method(), Time.get_ticks_msec() - from])

	_check_eq("Examples and fixtures are byte for byte as they were", _hash_built_ins(), originals)
	_clear_work_dir()
	DirAccess.remove_absolute(TEMP_SETTINGS_PATH)
	_settings.config_path = old_config
	_settings.last_opened_project = old_project
	root.content_scale_size = old_scale_size
	await _frames(5)
	_check_eq("No orphan nodes", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	_check_eq("No tweens left", get_processed_tweens().size(), 0)
	_check_eq("No warnings or errors", _log.lines, PackedStringArray())
	OS.remove_logger(_log)
	if _failures == 0:
		print("=== Autosave & Tactile UI Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Autosave & Tactile UI Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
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


## False if it does not get true within the time.
func _wait_until(condition: Callable, limit_sec: float = 10.0) -> bool:
	var end: int = Time.get_ticks_msec() + int(limit_sec * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


func _clear_work_dir() -> void:
	if DirAccess.dir_exists_absolute(WORK_DIR):
		for file: String in DirAccess.get_files_at(WORK_DIR):
			DirAccess.remove_absolute(WORK_DIR.path_join(file))
		DirAccess.remove_absolute(WORK_DIR)


static func _hash_built_ins() -> Dictionary:
	var hashes: Dictionary = {FIXTURE: FileAccess.get_md5(FIXTURE)}
	for file: String in DirAccess.get_files_at(ProjectSerializer.EXAMPLES_DIR):
		var path: String = ProjectSerializer.EXAMPLES_DIR.path_join(file)
		hashes[path] = FileAccess.get_md5(path)
	return hashes


static func _path(project_name: String) -> String:
	return ProjectSerializer.make_project_path(project_name, WORK_DIR)


static func _load_data(path: String) -> Dictionary:
	var loaded: Dictionary = ProjectSerializer.load_project_file(path)
	return loaded["data"] if loaded["ok"] else {}


static func _count_saved(path: String) -> int:
	return (_load_data(path).get("components", []) as Array).size()


## Parts and wires as the file would have them, in an order that does not depend on the history.
static func _sorted_entries(entries: Array) -> Array:
	var texts: Array = entries.map(func(entry: Variant) -> String: return JSON.stringify(entry, "", true))
	texts.sort()
	return texts


func _open_workshop(path: String = "", size: Vector2i = SIZES[0]) -> void:
	_close_workshop()
	root.content_scale_size = size
	root.size = size
	if not path.is_empty():
		ProjectSerializer.request_open_project(path)
	root.add_child((load(WORKSHOP_SCENE) as PackedScene).instantiate())
	_attach(root.get_child(root.get_child_count() - 1) as Node3D)
	await _frames()


func _attach(workshop: Node3D) -> void:
	_workshop = workshop
	_workshop.set_projects_dir(WORK_DIR)
	_hud = _workshop.get_hud()
	_inter = _workshop.get_interaction()
	_autosave = _workshop.get_autosave()


func _close_workshop() -> void:
	if is_instance_valid(_workshop) and _workshop != current_scene:
		_workshop.get_parent().remove_child(_workshop)
		_workshop.free()
	_workshop = null


## The menu in a window of its own size.
func _open_menu(size: Vector2i = SIZES[1]) -> void:
	_close_menu()
	_view = SubViewport.new()
	_view.size = size
	_view.own_world_3d = true
	root.add_child(_view)
	_menu = (load(MENU_SCENE) as PackedScene).instantiate()
	_view.add_child(_menu)
	_menu.set_projects_dir(WORK_DIR)
	await _frames()


func _close_menu() -> void:
	if is_instance_valid(_view):
		root.remove_child(_view)
		_view.free()
	_view = null
	_menu = null


func _find(from: Node, node_name: String) -> Node:
	return from.find_child(node_name, true, false)


func _key(code: Key, ctrl: bool = false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		event.ctrl_pressed = ctrl
		root.push_input(event, true)
	await _frames()


## A part as the user places it, with a step in the history.
func _put(component_id: String, x_mm: float, z_mm: float) -> ComponentInstance:
	_inter.set_grid_snap_enabled(false)
	_check("%s is taken up" % component_id, _inter.start_placement(component_id))
	_inter._update_ghost_to_mm(Vector3(x_mm, 753.0, z_mm), true)
	var part: ComponentInstance = _inter.confirm_placement()
	_inter.select_component(null)
	return part


func _wire(a: ComponentInstance, pin_a: String, b: ComponentInstance, pin_b: String) -> void:
	_check("Wire %s - %s" % [pin_a, pin_b], _inter.begin_wire(a, pin_a) and _inter.commit_wire(b, pin_b) != null)


func _wait_scene(path: String) -> bool:
	var is_there: bool = await _wait_until(func() -> bool:
		return current_scene != null and current_scene.scene_file_path == path and not LoadingVignette.is_playing(), 20.0)
	await _frames()
	return is_there


# ---------------------------------------------------------------------------
# Menu, a new project, autosave, Continue, gallery, delete
# ---------------------------------------------------------------------------
func _test_flow() -> void:
	change_scene_to_file(MENU_SCENE)
	_check("The menu opens", await _wait_scene(MENU_SCENE))
	current_scene.set_projects_dir(WORK_DIR)
	var showcase: MenuShowcase = current_scene.get_showcase()
	_check("A live bench is behind the menu", showcase.is_running() and not showcase.get_parts().is_empty())
	_check("No Continue at first", not (_find(current_scene, "ContinueButton") as Button).visible)
	(_find(current_scene, "OpenProjectButton") as Button).pressed.emit()
	await _frames()
	current_scene.get_open_project_panel().get_new_card().pressed.emit()
	await _frames()
	var dialog: NewProjectDialog = current_scene.get_new_project_dialog()
	_check("The + card asks for a name", dialog.visible and current_scene.is_text_input_focused())
	var field: LineEdit = dialog.get_name_input()
	field.text = "Lamp"
	field.text_changed.emit(field.text)
	await _key(KEY_ENTER)
	_check("The workshop opens", await _wait_scene(WORKSHOP_SCENE))
	if current_scene.scene_file_path != WORKSHOP_SCENE:
		return
	_attach(current_scene as Node3D)
	var path: String = _path("Lamp")
	_check_eq("It is bound to its file", _autosave.get_project_path(), path)
	_check_eq("The file is empty", _count_saved(path), 0)

	var psu: ComponentInstance = _put("power_supply_5v", -110.0, 0.0)
	var board: ComponentInstance = _put("perfboard_50x70", 0.0, 0.0)
	var resistor: ComponentInstance = _put("resistor_220", 90.0, -40.0)
	var led: ComponentInstance = _put("led_5mm_red", 90.0, 40.0)
	_wire(psu, "5V", board, "A1")
	_wire(board, "A4", resistor, "LEAD_A")
	_wire(resistor, "LEAD_B", led, "A")
	_wire(led, "K", psu, "GND")
	for pair: Array in CHAIN:
		_check("Bridge %s - %s" % pair, _inter.add_solder_bridge(board, pair[0], pair[1]))
	_check_eq("Edits are waiting to be saved", _autosave.get_state(), AutosaveManager.STATE_DIRTY)
	_check("It simulates", _workshop.set_simulation_running(true))
	await _frames()
	_check("The LED is lit through the solder", _workshop.get_simulator().get_led_state(led.instance_id)["lit"])
	_workshop.set_simulation_running(false)

	var from: int = Time.get_ticks_msec()
	_check("Autosave writes by itself", await _wait_until(func() -> bool: return _autosave.get_state() == AutosaveManager.STATE_SAVED, 8.0))
	_check("After its pause, not at once", Time.get_ticks_msec() - from > 500)
	_check_eq("All parts are in the file", _count_saved(path), 4)
	_check_eq("And the wires", (_load_data(path)["wires"] as Array).size(), 4)
	var picture: String = ProjectSerializer.get_thumbnail_path(path)
	if ProjectThumbnail.is_available():
		_check("The picture is made", await _wait_until(func() -> bool: return FileAccess.file_exists(picture)))
	else:
		# Headless runs draw nothing; a stand-in shows that deleting takes the picture along
		Image.create(320, 180, false, Image.FORMAT_RGB8).save_png(picture)

	# A last change that only leaving can save
	_put("led_5mm_red", 140.0, 40.0)
	_check("Saved on request", _workshop.flush_autosave() and _count_saved(path) == 5)
	_put("resistor_220", 140.0, -40.0)
	_workshop._on_main_menu_requested()
	_check("Back in the menu", await _wait_scene(MENU_SCENE))
	_workshop = null
	_check_eq("Leaving saved what was not saved yet", _count_saved(path), 6)
	var saved: Dictionary = _load_data(path)
	current_scene.set_projects_dir(WORK_DIR)
	await _frames()
	var button := _find(current_scene, "ContinueButton") as Button
	_check("Continue is there", button.is_visible_in_tree())
	_check_eq("It points to this project", (_find(current_scene, "ContinueName") as Label).text, "Lamp")
	_check_eq("The bench shows it", current_scene.get_showcase().get_project_path(), path)

	(_find(current_scene, "OpenProjectButton") as Button).pressed.emit()
	await _frames()
	var panel: OpenProjectPanel = current_scene.get_open_project_panel()
	_check_eq("One card", panel.get_cards().size(), 1)
	_check("With its picture", panel.get_cards()[0].get_picture().has_thumbnail())
	panel.get_cards()[0].pressed.emit()
	_check("The gallery opens it again", await _wait_scene(WORKSHOP_SCENE))
	if current_scene.scene_file_path != WORKSHOP_SCENE:
		return
	_attach(current_scene as Node3D)
	_check_eq("Same parts", _inter.get_placed_components().size(), (saved["components"] as Array).size())
	_check_eq("Same wires", _inter.get_wire_manager().get_wire_count(), (saved["wires"] as Array).size())
	_check("Saves unchanged", _workshop.save_project("Lamp_copy_check", WORK_DIR)["ok"])
	var again: Dictionary = _load_data(_path("Lamp_copy_check"))
	_check_eq("Parts are 1:1, with their solder", _sorted_entries(again["components"]), _sorted_entries(saved["components"]))
	_check_eq("Wires are 1:1", _sorted_entries(again["wires"]), _sorted_entries(saved["wires"]))
	_workshop.set_simulation_running(true)
	await _frames()
	_check("The restored circuit lights the LED", _inter.get_placed_components().any(func(part: ComponentInstance) -> bool:
		return part.component_data.id == "led_5mm_red" and _workshop.get_simulator().get_led_state(part.instance_id).get("lit", false)))
	_workshop.set_simulation_running(false)
	DirAccess.remove_absolute(_path("Lamp_copy_check"))
	DirAccess.remove_absolute(ProjectSerializer.get_thumbnail_path(_path("Lamp_copy_check")))
	_workshop._on_main_menu_requested()
	_check("Back again", await _wait_scene(MENU_SCENE))
	_workshop = null

	current_scene.set_projects_dir(WORK_DIR)
	(_find(current_scene, "OpenProjectButton") as Button).pressed.emit()
	await _frames()
	panel = current_scene.get_open_project_panel()
	(_find(panel, "DeleteProjectButton_0") as Button).pressed.emit()
	_check("× asks first", panel.is_asking_to_delete() and FileAccess.file_exists(path))
	(_find(current_scene, "DeleteConfirmButton") as Button).pressed.emit()
	await _frames()
	_check("The project is gone", not FileAccess.file_exists(path))
	_check("Its picture too", not FileAccess.file_exists(picture))
	_check("And Continue", not (_find(current_scene, "ContinueButton") as Button).visible)
	_check_eq("No card is left", panel.get_cards().size(), 0)


# ---------------------------------------------------------------------------
# Built-in projects are only read
# ---------------------------------------------------------------------------
func _test_built_ins_stay() -> void:
	var sources: Array[String] = [FIXTURE]
	for example: Dictionary in ProjectSerializer.list_example_projects():
		sources.append(example["path"])
	for source: String in sources:
		var tag: String = source.get_file()
		var before: String = FileAccess.get_md5(source)
		_clear_work_dir()
		DirAccess.make_dir_recursive_absolute(WORK_DIR)
		await _open_workshop(source)
		_autosave.flush()
		_check_eq(tag + ": opening makes no file", DirAccess.get_files_at(WORK_DIR).size(), 0)
		_put("led_5mm_red", -300.0, 180.0)
		await _frames()
		var copy: String = _autosave.get_project_path()
		_check(tag + ": the first edit forks, " + copy, copy.begins_with(WORK_DIR) and copy.ends_with("_copy.microlab.json"))
		_check(tag + ": the copy is saved", _autosave.flush() and FileAccess.file_exists(copy))
		_check_eq(tag + ": the original is byte identical", FileAccess.get_md5(source), before)


# ---------------------------------------------------------------------------
# Enclosure Studio
# ---------------------------------------------------------------------------
func _drag(gizmo: StudioGizmo, mode: StudioGizmo.Mode, by_mm: float, ctrl: bool, is_committed: bool = true) -> void:
	gizmo.set_mode(mode)
	gizmo.set_eye_mm(EYE_MM)
	gizmo.set_ctrl_held(ctrl)
	var grip: Vector3 = gizmo.get_grip_mm(0)
	var along: Vector3 = gizmo.get_axis_direction(0)
	_check("The handle is grabbed", gizmo.begin_drag(0, EYE_MM, (grip - EYE_MM).normalized()))
	for i: int in range(1, 6):
		gizmo.drag_to_ray(EYE_MM, (grip + along * by_mm * i / 5.0 - EYE_MM).normalized(), false)
	if is_committed:
		gizmo.commit_drag()
		gizmo.set_ctrl_held(false)


func _shape(id: String) -> StudioShape:
	for shape: StudioShape in _workshop.get_studio().get_controller().get_document().shapes:
		if shape.id == id:
			return shape
	return null


func _test_studio() -> void:
	await _open_workshop(ROBOT)
	_check("The Studio opens", _workshop.enter_studio())
	await _frames(5)
	var editor: StudioEditor = _workshop.get_studio_editor()
	var control: EnclosureStudioController = _workshop.get_studio().get_controller()
	var gizmo: StudioGizmo = control.get_gizmo()
	var id: String = editor.add_primitive("box").id
	editor.set_value(id, "size_mm", Vector3(20.0, 20.0, 20.0))
	editor.set_value(id, "pos_mm", Vector3(90.0, 10.0, 0.0))
	await _frames()

	var size: Vector3 = _shape(id).size_mm
	var pos: Vector3 = _shape(id).pos_mm
	_drag(gizmo, StudioGizmo.Mode.MOVE, 10.0, true)
	_check_eq("Ctrl in Move stretches", _shape(id).size_mm, size + Vector3(10.0, 0.0, 0.0))
	_check_eq("The other side stays", _shape(id).pos_mm, pos + Vector3(5.0, 0.0, 0.0))
	_workshop.undo()
	_check_eq("Undo", [_shape(id).size_mm, _shape(id).pos_mm], [size, pos])
	_workshop.redo()
	_check_eq("Redo", _shape(id).size_mm, size + Vector3(10.0, 0.0, 0.0))
	_workshop.undo()

	_drag(gizmo, StudioGizmo.Mode.SCALE, 6.0, true)
	_check_eq("Ctrl in Scale grows both sides", _shape(id).size_mm, size + Vector3(12.0, 0.0, 0.0))
	_check_eq("Around the middle", _shape(id).pos_mm, pos)
	_workshop.undo()

	_drag(gizmo, StudioGizmo.Mode.MOVE, 10.0, true, false)
	_check("A drag is going on", gizmo.is_dragging())
	await _key(KEY_ESCAPE)
	gizmo.set_ctrl_held(false)
	_check_eq("Esc takes it back", [_shape(id).size_mm, _shape(id).pos_mm, gizmo.is_dragging()], [size, pos, false])
	_check("Deleted", editor.delete_shape(id))

	var bar: StudioBar = _hud.get_studio_bar()
	control.flush_rebuild()
	_check("Watertight", await _wait_until(func() -> bool: return bar.get_status_text() == "Watertight", 20.0))
	_check_eq("A flat shield badge", bar.get_status_badge().icon_id, IconFactory.SHIELD_CHECK)
	_check("The bar fits: %s" % bar.get_combined_minimum_size().x, bar.get_combined_minimum_size().x <= 1600.0)
	_check_eq("The Studio is warm dark", bar.get_theme_color("font_color", "Label"), StudioTheme.TEXT_PRIMARY)
	for target: StlExporter.Target in [StlExporter.Target.BASE, StlExporter.Target.LID, StlExporter.Target.PLATE]:
		var file: String = WORK_DIR.path_join("out" + StlExporter.FILE_SUFFIXES[target])
		var result: Dictionary = _workshop.export_enclosure(target, file)
		var parsed: Dictionary = StlExporter.parse_binary_stl(FileAccess.get_file_as_bytes(file))
		_check("%s is exported: %s" % [file.get_file(), result["error"]], result["ok"] and parsed["ok"]
			and parsed["triangles"] == result["triangles"] and result["triangles"] > 100)
		_check_eq("%s is closed" % file.get_file(), _count_open_edges(parsed["triangles_mm"]), 0)
	_workshop.exit_studio()
	await _frames()
	_check_eq("The workbench stays cream", _hud.get_dock().get_theme_stylebox("panel").bg_color, ThemeBuilder.PANEL_BG)
	_check_eq("And the top bar", (_find(_hud, "TopBar") as Control).get_theme_color("font_color", "Label"), ThemeBuilder.TEXT_PRIMARY)


## Edges that are not used once in each direction.
static func _count_open_edges(corners: PackedVector3Array) -> int:
	var edges: Dictionary = {}
	for i: int in range(0, corners.size(), 3):
		for side: int in 3:
			var a: Vector3i = Vector3i((corners[i + side] * 1000.0).round())
			var b: Vector3i = Vector3i((corners[i + (side + 1) % 3] * 1000.0).round())
			edges[[a, b]] = edges.get([a, b], 0) + 1
	var open: int = 0
	for edge: Array in edges:
		open += int(edges[edge] != edges.get([edge[1], edge[0]], 0))
	return open


# ---------------------------------------------------------------------------
# Floating HUD: badges, dock, music, controls, typing
# ---------------------------------------------------------------------------
func _test_hud() -> void:
	for size: Vector2i in SIZES:
		await _open_workshop(DIMMER, size)
		var dock: TactileDock = _hud.get_dock()
		_check("%s: no lamp class is left" % size, ProjectSettings.get_global_class_list().all(
			func(entry: Dictionary) -> bool: return entry["class"] != &"LedDot"))
		for tile: DockTile in dock.get_tiles():
			var box := tile.get_active_bar().get_theme_stylebox("panel") as StyleBoxFlat
			_check("%s %s: flat bar without gloss" % [size, tile.name], box.shadow_size == 0)
		for is_on: bool in [true, false]:
			await _key(KEY_P)
			_check_eq("%s: the Simulate tile and its bar follow P" % size,
				[dock.simulate_tile.is_marked_on(), dock.simulate_tile.get_active_bar().visible], [is_on, is_on])
		_hud.set_autosave_state(AutosaveManager.STATE_SAVED, _path("x"))
		_check_eq("%s: Saved is a flat tick" % size, _hud.get_autosave_badge().icon_id, IconFactory.CHECK_CIRCLE)

		UiSpring.animate_headless = true
		var motions: Dictionary = {}
		_hud.get_tools_flyout().set_open(true)
		for tile: DockTile in dock.get_tiles() + _hud.get_tools_flyout().get_tiles():
			var view: DockIcon = tile.get_icon_view()
			motions[view.get_motion()] = true
			view.play_hover()
			view.play_click()
			view.play_leave()
		_check_eq("%s: ten motions of their own" % size, motions.size(), 10)
		_check("%s: they end" % size, await _wait_until(func() -> bool: return get_processed_tweens().is_empty(), 5.0))
		UiSpring.animate_headless = false

		var music: Node = root.get_node("MusicPlayer")
		var strip := _find(_hud, "MusicStrip") as MusicStrip
		var names: Array = _find(strip, "MusicButtons").get_children().map(func(child: Node) -> String: return String(child.name))
		_check_eq("%s: previous, pause, next" % size, names, ["PreviousTrackButton", "PlayPauseButton", "NextTrackButton"])
		var was_playing: bool = music.is_playing()
		strip.get_play_button().pressed.emit()
		_check("%s: the button pauses and plays" % size, music.is_playing() != was_playing)
		strip.get_play_button().pressed.emit()
		_check_eq("%s: and back" % size, music.is_playing(), was_playing)

		var screen: Rect2 = root.get_visible_rect()
		_check("%s: the pills fit" % size, screen.encloses((_find(_hud, "TopBar") as Control).get_global_rect()))
		_check("%s: the dock fits" % size, screen.encloses(dock.get_global_rect()))
		await _key(KEY_F1)
		_check("%s: F1 opens the controls" % size, _hud.is_modal_open())
		var controls: ControlsPanel = _hud.get_controls_panel()
		for box: Node in controls.find_children("*", "PanelContainer", true, false):
			_check("%s: controls %s is on the screen" % [size, box.name], screen.encloses((box as Control).get_global_rect()))
		await _key(KEY_ESCAPE)
		_check("%s: Esc closes them" % size, not _hud.is_modal_open())

		_hud.open_parts()
		await _frames()
		var search: Array[Node] = _hud.get_component_library().find_children("*", "LineEdit", true, false)
		(search[0] as LineEdit).grab_focus()
		_check("%s: the search counts as typing" % size, _workshop.is_text_input_focused())
		var tool: int = _inter.get_tool()
		await _key(KEY_3)
		_check_eq("%s: so 3 changes no tool" % size, _inter.get_tool(), tool)
		(search[0] as LineEdit).release_focus()
		_hud.close_popovers()
		await _key(KEY_3)
		_check("%s: afterwards it does" % size, _inter.get_tool() != tool)


# ---------------------------------------------------------------------------
# Code panel and multimeter
# ---------------------------------------------------------------------------
func _test_code_panel() -> void:
	for size: Vector2i in SIZES:
		await _open_workshop(NANO_PERFBOARD, size)
		var panel: CodeEditorPanel = _hud.get_code_editor_panel()
		var meter: MultimeterPanel = _hud.get_multimeter_panel()
		panel.set_open(true)
		await _frames()
		panel.set_height_px(10.0)
		await _frames()
		_check_eq("%s: lowest height" % size, panel.get_dock().size.y, CodeEditorPanel.MIN_HEIGHT_PX)
		panel.set_height_px(5000.0)
		await _frames()
		_check("%s: highest height, %s" % [size, panel.get_dock().size.y], absf(panel.get_dock().size.y - size.y * 0.72) <= 1.0)
		panel.set_height_px(400.0)
		await _frames()
		panel.get_expand_button().pressed.emit()
		await _frames()
		_check("%s: expanded" % size, panel.is_expanded() and panel.get_height_px() == panel.get_max_height_px())
		panel.get_expand_button().pressed.emit()
		await _frames()
		_check_eq("%s: restored" % size, [panel.is_expanded(), panel.get_height_px()], [false, 400.0])
		panel.set_serial_width_px(5000.0)
		await _frames()
		var editor := _find(panel, "EditorColumn") as Control
		_check("%s: the sketch keeps its room, %s" % [size, editor.size.x], editor.size.x >= CodeEditorPanel.MIN_EDITOR_WIDTH_PX - 2.0)
		panel.set_serial_width_px(1.0)
		await _frames()
		_check_eq("%s: narrowest serial monitor" % size, panel.get_serial_width_px(), CodeEditorPanel.MIN_SERIAL_WIDTH_PX)

		await _key(KEY_M)
		_check("%s: the multimeter is on" % size, meter.visible)
		panel.set_height_px(5000.0)
		_hud.show_toast("Loaded project 'Robo_Buddy'")
		await _frames(5)
		var toast := _find(_hud, "ToastPanel") as PanelContainer
		var seen := Rect2(toast.get_global_rect().position + toast.offset_transform_position, toast.size)
		_check("%s: the toast is beside the meter, %s and %s" % [size, seen, meter.get_global_rect()],
			toast.visible and not seen.intersects(meter.get_global_rect()) and root.get_visible_rect().encloses(seen))
		_hud.hide_toast()
		for height: float in [180.0, 420.0, 5000.0]:
			panel.set_height_px(height)
			await _frames()
			var meter_rect: Rect2 = meter.get_global_rect()
			_check("%s at %s: the meter is above the code and on the screen" % [size, height], meter.is_visible_in_tree()
				and meter_rect.end.y <= panel.get_dock().get_global_rect().position.y
				and root.get_visible_rect().encloses(meter_rect) and not meter_rect.intersects(_hud.get_dock().get_global_rect()))


# ---------------------------------------------------------------------------
# Inspector and lighting
# ---------------------------------------------------------------------------
func _test_inspector_and_lighting() -> void:
	await _open_workshop(DIMMER)
	var inspector: InspectorPanel = _hud.get_inspector_panel()
	_check("No Inspector without a selection", not inspector.is_shown() and inspector.get_edge_tab().is_visible_in_tree())
	UiSpring.animate_headless = true
	_inter.select_component(_inter.get_placed_components()[0])
	_check("It springs in", inspector.is_shown() and UiSpring.is_animating(inspector.get_panel()))
	_inter.deselect_component()
	_check("And hides by itself", await _wait_until(func() -> bool: return not inspector.get_panel().visible))
	UiSpring.animate_headless = false

	var env: Environment = (_workshop.get_node("Lighting/WorldEnvironment") as WorldEnvironment).environment
	var day_ambient: float = env.ambient_light_energy
	_workshop.set_lighting_mode(LightingBuilder.Mode.DESK_LAMP)
	_check("Desk lamp is darker around", env.ambient_light_energy < day_ambient and _settings.workshop_lighting == 1)
	_check("Nothing blooms", env.glow_bloom == 0.0 and is_equal_approx(env.glow_hdr_threshold, LightingBuilder.GLOW_HDR_THRESHOLD))
	_workshop.set_lighting_mode(LightingBuilder.Mode.DAYLIGHT)
	_check_eq("Daylight again", env.ambient_light_energy, day_ambient)


# ---------------------------------------------------------------------------
# Flipped perfboard: no two layers in one plane
# ---------------------------------------------------------------------------
## Heights in mm above the lower face of all level faces of a mesh that look up or down.
func _get_levels(part: ComponentInstance, node: Node3D, mesh: Mesh, extra: Transform3D, up: float) -> Array:
	var levels: Dictionary = {}
	var to_part: Transform3D = part.get_behavior().get_visual_pose().affine_inverse() * part.global_transform.affine_inverse() * node.global_transform * extra
	var faces: PackedVector3Array = mesh.get_faces()
	for i: int in range(0, faces.size(), 3):
		var a: Vector3 = to_part * faces[i]
		var normal: Vector3 = (to_part * faces[i + 2] - a).cross(to_part * faces[i + 1] - a)
		if normal.length() > 1e-9 and normal.normalized().y * up > 0.999:
			levels[snappedf(Units.to_mm(a.y), 0.001)] = true
	return levels.keys()


func _test_perfboard_layers() -> void:
	await _open_workshop()
	var board: ComponentInstance = _inter.place_component_at_mm("perfboard_50x70", 0.0, 0.0)
	_inter.set_board_flipped(board, true)
	_inter.select_component(board)
	await _frames()
	var thickness: float = board.component_data.dimensions_mm.y
	for up: float in [1.0, -1.0]:
		var face: float = thickness if up > 0.0 else 0.0
		var offsets: Dictionary = {}
		for node: Node in board.find_children("*", "GeometryInstance3D", true, false):
			var levels: Array = []
			if node is MultiMeshInstance3D:
				var is_bottom: bool = String(node.name).contains("Bottom")
				levels = _get_levels(board, node, (node as MultiMeshInstance3D).multimesh.mesh, Transform3D(
					PerfboardBehavior.FLIP_BASIS if is_bottom else Basis.IDENTITY,
					Units.mm_v3(0.0, (board.get_behavior() as PerfboardBehavior).get_pad_height_mm(is_bottom), 0.0)
				), up)
			elif node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
				levels = _get_levels(board, node, (node as MeshInstance3D).mesh, Transform3D.IDENTITY, up)
			for level: float in levels:
				var offset: float = snappedf((level - face) * up, 0.001)
				if offset > -0.01 and offset < 3.0:
					offsets[offset] = true
		var heights: Array = offsets.keys()
		heights.sort()
		_check("Side %d: board, printing, holes, pads: %s" % [up, heights], heights.size() >= 5 and heights.slice(0, 4) == [0.0, 0.04, 0.06, 0.08])
		for i: int in range(1, heights.size()):
			_check("Side %d: %s is clear of %s" % [up, heights[i], heights[i - 1]], heights[i] - heights[i - 1] >= 0.0199)


# ---------------------------------------------------------------------------
# Main menu and gallery
# ---------------------------------------------------------------------------
func _test_menu_and_gallery() -> void:
	_check("A project", ProjectSerializer.create_project("Mine", WORK_DIR)["ok"])
	for size: Vector2i in SIZES:
		await _open_menu(size)
		_check("%s: no Continue without a last project" % size, not (_find(_menu, "ContinueButton") as Button).visible)
		_check_eq("%s: three quick cards" % size, _find(_menu, "QuickLaunchRow").get_child_count(), 3)
		var panel: OpenProjectPanel = _menu.get_open_project_panel()
		panel.open()
		await _frames()
		var cards: Array[ProjectCard] = panel.get_example_cards()
		_check_eq("%s: all examples" % size, cards.size(), EXAMPLE_COUNT)
		var user_bottom: float = (_find(_menu, "ProjectScroll") as Control).get_global_rect().end.y
		var dialog: Rect2 = (panel.get_node("Center/Panel") as Control).get_global_rect()
		_check("%s: the dialog is on the screen" % size, Rect2(Vector2.ZERO, size).encloses(dialog))
		var scroll := _find(_menu, "ExampleScroll") as ScrollContainer
		_check("%s: the list of examples is in the dialog" % size, dialog.encloses(scroll.get_global_rect()))
		for i: int in cards.size():
			scroll.ensure_control_visible(cards[i])
			await _frames()
			var rect: Rect2 = cards[i].get_global_rect()
			_check("%s: example %d is whole, below the saved ones" % [size, i + 1],
				scroll.get_global_rect().encloses(rect) and rect.position.y > user_bottom and cards[i].find_child("Delete*", true, false) == null)
			for j: int in i:
				_check("%s: examples %d and %d are apart" % [size, j + 1, i + 1], not rect.intersects(cards[j].get_global_rect()))
	_settings.remember_project(_path("Mine"))
	await _open_menu()
	_check("Continue with a last project", (_find(_menu, "ContinueButton") as Button).visible)
	_check("Quick cards can be pressed", _find(_menu, "QuickLaunchRow").get_children().all(
		func(card: ProjectCard) -> bool: return not card.disabled and not card.pressed.get_connections().is_empty()))


# ---------------------------------------------------------------------------
# Loading vignettes
# ---------------------------------------------------------------------------
func _test_vignettes() -> void:
	_check_eq("Three kinds", Array(LoadingVignette.KINDS), ["pin_header_solder", "dupont_wire_dance", "printer_nozzle_trace"])
	for kind: String in LoadingVignette.KINDS:
		var stage := VignetteStage.new(kind)
		root.add_child(stage)
		for step: int in 21:
			var drawn: int = stage.get_draw_count()
			stage.set_progress(step / 20.0)
			await process_frame
			_check("%s draws t = %.2f" % [kind, step / 20.0], stage.get_draw_count() > drawn and is_equal_approx(stage.get_progress(), step / 20.0))
		stage.free()
	var runs: Array[int] = []
	var children: int = root.get_child_count()
	for kind: String in LoadingVignette.KINDS:
		_check(kind + ": headless it is done at once", LoadingVignette.play(self, func() -> void: runs.append(1), kind) == null)
	_check_eq("Each action ran, without a node", [runs.size(), root.get_child_count()], [3, children])

	LoadingVignette.animate_headless = true
	await _open_workshop(ROBOT)
	_workshop.request_studio()
	_check("The printer leads into the Studio", LoadingVignette.is_playing()
		and LoadingVignette.get_current().get_kind() == LoadingVignette.PRINTER_NOZZLE_TRACE and not _workshop.is_studio_active())
	_check("It ends in the Studio", await _wait_until(func() -> bool: return not LoadingVignette.is_playing()) and _workshop.is_studio_active())


# ---------------------------------------------------------------------------
# Every built-in example, also files from older releases
# ---------------------------------------------------------------------------
func _test_examples() -> void:
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_check_eq("All built-in examples", examples.size(), EXAMPLE_COUNT)
	for example: Dictionary in examples:
		var tag: String = example["file_name"]
		var loaded: Dictionary = ProjectSerializer.load_project_file(example["path"])
		_check("%s validates: %s" % [tag, loaded.get("error", "")], loaded["ok"])
		var errors: int = _log.lines.size()
		await _open_workshop(example["path"])
		_check_eq(tag + ": all parts", _inter.get_placed_components().size(), loaded["data"]["components"].size())
		_check_eq(tag + ": all wires", _inter.get_wire_manager().get_wire_count(), loaded["data"]["wires"].size())
		_check(tag + " simulates", _workshop.set_simulation_running(true))
		for i: int in 60:
			_workshop.step_mcu_simulation(1.0 / 60.0)
		await _frames()
		var simulator: CircuitSimulator = _workshop.get_simulator()
		_check(tag + ": no short circuit, no overcurrent", not simulator.has_short_circuit() and not simulator.has_overcurrent())
		for part: ComponentInstance in _inter.get_placed_components():
			var runtime: McuRuntime = _workshop.get_mcu_simulation().get_runtime(part.instance_id)
			_check("%s %s: the sketch has no error" % [tag, part.instance_id], runtime == null or not runtime.has_error())
		_check_eq(tag + ": no errors", _log.lines.size(), errors)
		_workshop.set_simulation_running(false)
