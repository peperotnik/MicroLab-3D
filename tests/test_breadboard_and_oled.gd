extends SceneTree
## Breadboard and OLED suite: square flat UI with a borderless TopBar and short hints, the full 830-point
## breadboard with its hole picker and old pin names, OLED pixel graphics with min / max / random
## (Robot Eyes on an ESP32-C3), menu sounds, and the ambient music slot with its settings.
## Run: godot --headless --path . --script res://tests/test_breadboard_and_oled.gd
## Exit code 0 = all passed, 1 = failure.

const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const MENU_SCENE: String = "res://scenes/main/main_menu.tscn"
const TEMP_SETTINGS_PATH: String = "user://test_breadboard_and_oled_settings.cfg"
const PROJECTS_DIR: String = "user://test_breadboard_and_oled_projects"
const SCREEN_PX := Vector2i(1600, 900)
const TOP_BAR_LIMIT_PX: float = 1300.0
const MAX_RADIUS_PX: int = 2
const MAX_HINT_CHARS: int = 48
const TOP_BAR_BUTTONS: PackedStringArray = [
	"SimulateButton", "MultimeterButton", "UndoButton", "RedoButton", "SelectToolButton",
	"WireToolButton", "SolderToolButton", "SnapToggleButton", "SnapStepSelector",
	"CameraToggleButton", "SaveProjectButton", "MainMenuButton",
]
const MENU_BUTTONS: Dictionary = {
	"NewWorkshopButton": "New Workshop", "OpenProjectButton": "Open Project",
	"SettingsButton": "Settings", "ExitButton": "Exit",
}

const BOARD_ID: String = "breadboard_830"
const RAILS: PackedStringArray = ["RAIL_TOP_POS", "RAIL_TOP_NEG", "RAIL_BOT_POS", "RAIL_BOT_NEG"]
## Every pin of the board before it had all its holes.
const OLD_PINS: PackedStringArray = [
	"RAIL_TOP_POS_L", "RAIL_TOP_POS_M", "RAIL_TOP_POS_R", "RAIL_TOP_NEG_L", "RAIL_TOP_NEG_M",
	"RAIL_TOP_NEG_R", "RAIL_BOT_POS_L", "RAIL_BOT_POS_M", "RAIL_BOT_POS_R", "RAIL_BOT_NEG_L",
	"RAIL_BOT_NEG_M", "RAIL_BOT_NEG_R",
	"A1", "B1", "C1", "D1", "E1", "F1", "G1", "H1", "I1", "J1",
	"A16", "E16", "F16", "J16", "A32", "E32", "F32", "J32", "A48", "E48", "F48", "J48",
	"A63", "E63", "F63", "J63",
]

const ROBOT_EYES: String = """
int blinkAt = 20;
int lookX = 0;
int frame = 0;

void eye(int cx, int h) {
  int height = max(h, 2);
  oled.fillRoundRect(cx - 18 + lookX, 32 - height / 2, 36, height, min(8, height / 2), WHITE);
  if (height > 20) {
    oled.fillCircle(cx + lookX * 2, 32, 6, BLACK);
  }
}

void setup() {
  Serial.begin(115200);
}

void loop() {
  frame++;
  if (frame % 10 == 0) lookX = random(-6, 7);
  int h = 40;
  if (frame >= blinkAt) {
    h = 4;
    blinkAt = frame + random(10, 30);
  }
  oled.clear();
  eye(36, h);
  eye(92, h);
  oled.display();
  delay(33);
}
"""

var _checks: int = 0
var _failures: int = 0
var _settings: Node
var _ui_audio: Node
var _heard: Array = []
var _view: SubViewport
var _workshop: Node3D
var _inter: WorkbenchInteraction
var _hud: WorkshopHUD


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var orphans_before: int = _orphans()
	# The user's own settings file is never touched
	_settings = root.get_node("Settings")
	_settings.set("config_path", TEMP_SETTINGS_PATH)
	_settings.call("reset_defaults")
	_ui_audio = root.get_node("UiAudio")
	(_ui_audio.call("get_sounds") as SoundEffects).sound_requested.connect(
		func(sound: int) -> void: _heard.append(sound))

	_test_theme()
	await _test_main_menu()
	_test_ambient_settings()
	await _test_settings_panel()
	await _test_ambient_player()
	_test_board_data()
	_test_board_grid_errors()
	_test_oled_drawing()
	_test_oled_modes()
	_test_math_helpers()

	await _open_workshop()
	await _test_top_bar()
	await _test_hints()
	await _test_pause_sounds()
	await _test_board_picking()
	_test_board_matches_model()
	await _test_old_project()
	await _test_robot_eyes()
	await _close_workshop()

	_settings.call("reset_defaults")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_SETTINGS_PATH))
	for i: int in 3:
		await process_frame
	_check("No orphan nodes are left", _orphans() <= orphans_before)
	print("=== Breadboard and OLED Tests === %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("  FAIL: %s" % label)


func _orphans() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _frames(count: int = 3) -> void:
	for i: int in count:
		await process_frame


# ---------------------------------------------------------------- UI

static func _largest_radius(box: StyleBox) -> int:
	var flat := box as StyleBoxFlat
	if flat == null:
		return 0
	return [
		flat.corner_radius_top_left, flat.corner_radius_top_right,
		flat.corner_radius_bottom_left, flat.corner_radius_bottom_right,
	].max()


static func _borders(box: StyleBoxFlat) -> Array[int]:
	return [box.border_width_left, box.border_width_top, box.border_width_right, box.border_width_bottom]


func _test_theme() -> void:
	var theme: Theme = ThemeBuilder.build_dark_theme()
	var round_boxes: PackedStringArray = []
	var thick_boxes: PackedStringArray = []
	var count: int = 0
	for type_name: String in theme.get_stylebox_type_list():
		for box_name: String in theme.get_stylebox_list(type_name):
			var box: StyleBox = theme.get_stylebox(box_name, type_name)
			count += 1
			if _largest_radius(box) > MAX_RADIUS_PX:
				round_boxes.append("%s/%s" % [type_name, box_name])
			if box is StyleBoxFlat and _borders(box).max() > (2 if box_name == "focus" else 1):
				thick_boxes.append("%s/%s" % [type_name, box_name])
	_check("The theme has its boxes (%d)" % count, count > 30)
	_check("No box has round corners (%s)" % [round_boxes], round_boxes.is_empty())
	_check("Borders are 1 px, 2 px with focus (%s)" % [thick_boxes], thick_boxes.is_empty())


## Boxes set directly on the controls of a finished screen.
func _check_square_controls(screen: String, top: Node) -> void:
	var bad: PackedStringArray = []
	var seen: int = 0
	for control: Control in top.find_children("*", "Control", true, false):
		if control.name.begins_with("_"):
			continue # Built into Godot's ScrollContainer, never drawn
		for box_name: String in ["panel", "normal", "hover", "pressed", "focus", "disabled"]:
			if control.has_theme_stylebox_override(box_name):
				seen += 1
				if _largest_radius(control.get_theme_stylebox(box_name)) > MAX_RADIUS_PX:
					bad.append("%s/%s" % [control.name, box_name])
	_check("%s: every box is square (%d, bad: %s)" % [screen, seen, bad], seen > 0 and bad.is_empty())


func _test_main_menu() -> void:
	var view := SubViewport.new()
	view.size = SCREEN_PX
	root.add_child(view)
	var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate() as Control
	view.add_child(menu)
	await _frames()
	_check_square_controls("Menu", menu)
	var click: int = SoundEffects.Sound.CLICK
	var hover: int = SoundEffects.Sound.HOVER
	var left_px: float = -1.0
	for button_name: String in MENU_BUTTONS:
		var button: Button = menu.find_child(button_name, true, false) as Button
		_check(button_name + " keeps its text", button != null and button.text == MENU_BUTTONS[button_name])
		if button == null:
			continue
		var idle := button.get_theme_stylebox("normal") as StyleBoxFlat
		_check(button_name + " has no box", idle.bg_color.a == 0.0 and _borders(idle).max() == 0)
		_check(button_name + " is left-aligned", button.alignment == HORIZONTAL_ALIGNMENT_LEFT)
		_check(button_name + " turns amber on hover",
			button.get_theme_color("font_hover_color") == ThemeBuilder.ACCENT
			and (button.get_theme_stylebox("hover") as StyleBoxFlat).border_width_left > 0)
		if left_px < 0.0:
			left_px = button.get_global_rect().position.x
		_check(button_name + " lines up with the others", button.get_global_rect().position.x == left_px)
		await process_frame
		_heard.clear()
		button.mouse_entered.emit()
		_check(button_name + " has a hover sound (%s)" % [_heard], _heard == [hover])
		_check(button_name + " has one click sound",
			button.pressed.get_connections().filter(
				func(link: Dictionary) -> bool: return (link["callable"] as Callable).get_object() is SoundEffects
			).size() == 1)
	_check("The menu is on the left", left_px > 40.0 and left_px < SCREEN_PX.x * 0.25)

	# The rows of the project list are created when it opens
	DirAccess.make_dir_recursive_absolute(PROJECTS_DIR)
	var project := FileAccess.open(PROJECTS_DIR.path_join("demo.microlab.json"), FileAccess.WRITE)
	project.store_string(JSON.stringify({"schema_version": 1, "components": [], "wires": []}))
	project.close()
	var projects: OpenProjectPanel = menu.find_child("OpenProjectPanel", true, false) as OpenProjectPanel
	projects.set_projects_dir(PROJECTS_DIR)
	projects.open()
	for button_name: String in ["RefreshButton", "ProjectItemButton_0", "LoadProjectButton_0"]:
		var button: Button = projects.find_child(button_name, true, false) as Button
		_check(button_name + " exists", button != null)
		if button == null:
			continue
		await process_frame
		_heard.clear()
		button.mouse_entered.emit()
		_check(button_name + " has a hover sound", _heard == [hover])
	projects.refresh_list()
	projects.refresh_list()
	await process_frame
	_heard.clear()
	var item: Button = projects.find_child("ProjectItemButton_0", true, false) as Button
	item.pressed.emit()
	_check("A refreshed row clicks once (%s)" % [_heard], _heard == [click])
	var open_selected: Button = projects.find_child("OpenSelectedButton", true, false) as Button
	open_selected.disabled = true
	await process_frame
	_heard.clear()
	open_selected.mouse_entered.emit()
	_check("A disabled button stays quiet", _heard.is_empty())
	projects.close()

	var before: int = item.pressed.get_connections().size()
	SoundEffects.connect_buttons(menu)
	_check("Connecting again adds nothing", item.pressed.get_connections().size() == before)
	root.remove_child(view)
	view.free()
	DirAccess.remove_absolute(PROJECTS_DIR.path_join("demo.microlab.json"))


func _test_top_bar() -> void:
	var bar: HBoxContainer = _hud.find_child("TopBar", true, false) as HBoxContainer
	var strip: PanelContainer = _hud.find_child("TopBarStrip", true, false) as PanelContainer
	_check_square_controls("Workshop", _hud)
	_check("The strip spans the whole window", strip.get_global_rect().position == Vector2.ZERO
		and strip.size.x == SCREEN_PX.x and strip.size.y < 48.0)
	_check("The strip is dark and opaque", (strip.get_theme_stylebox("panel") as StyleBoxFlat).bg_color
		== Color(ThemeBuilder.PANEL_BG, 1.0))
	_check("The strip does not let clicks through", strip.mouse_filter == Control.MOUSE_FILTER_STOP)
	_check("The scale badge is gone", _hud.find_child("ScaleBadge", true, false) == null)
	for button_name: String in TOP_BAR_BUTTONS:
		var button: Button = bar.find_child(button_name, true, false) as Button
		_check(button_name + " is in the bar", button != null)
		if button == null:
			continue
		var idle := button.get_theme_stylebox("normal") as StyleBoxFlat
		var over := button.get_theme_stylebox("hover") as StyleBoxFlat
		var active := button.get_theme_stylebox("pressed") as StyleBoxFlat
		_check(button_name + " is invisible while idle", idle.bg_color.a == 0.0 and _borders(idle).max() == 0)
		_check(button_name + " has a flat hover", over.bg_color.a > 0.0 and _borders(over).max() == 0)
		_check(button_name + " has only an amber bar while active", active.border_color == ThemeBuilder.ACCENT
			and _borders(active) == ([0, 0, 0, ThemeBuilder.ACTIVE_BAR_PX] as Array[int]))
		_check(button_name + " shows no hotkey", not button.text.contains("["))
	var lines: Array[Node] = bar.find_children("*", "VSeparator", true, false)
	_check("Lines separate the groups (%d)" % lines.size(), lines.size() >= 5)
	_check("They are 1 px wide", lines.all(
		func(line: Control) -> bool: return is_equal_approx(line.size.x, 1.0)))

	var title: Label = _hud.find_child("TitleLabel", true, false) as Label
	_check("The title is the app name", title.text == "MicroLab 3D")
	_hud.set_current_project_name("night_light")
	_check("Then the project name", title.text == "night_light")
	_hud.set_current_project_name("a_very_long_project_name_that_uses_the_whole_sixty_four_letters_")
	_hud.set_simulation_running(true)
	await _frames()
	var needed: float = (_hud.find_child("TopBarMargin", true, false) as Control).get_combined_minimum_size().x
	_check("The bar needs at most %.0f px (%.0f)" % [TOP_BAR_LIMIT_PX, needed], needed <= TOP_BAR_LIMIT_PX)
	var simulate: Button = _hud.get_simulate_button()
	_check("A running simulation has the amber bar",
		(simulate.get_theme_stylebox("pressed") as StyleBoxFlat).border_width_bottom == ThemeBuilder.ACTIVE_BAR_PX)
	_hud.set_simulation_running(false)
	_check("A stopped one does not", _borders(simulate.get_theme_stylebox("normal") as StyleBoxFlat).max() == 0)
	_hud.set_current_project_name("")
	_hud.set_history_state(false, false, "", "")


func _hint_is_short() -> bool:
	var hint: Label = _hud.find_child("HintLabel", true, false) as Label
	return (
		not hint.text.is_empty() and hint.text.length() <= MAX_HINT_CHARS
		and hint.text.count("·") in [1, 2] and not hint.text.contains("|")
	)


func _test_hints() -> void:
	var hint: Label = _hud.find_child("HintLabel", true, false) as Label
	var tools := WorkbenchInteraction.Tool
	_check("Select hint", hint.text == "LMB Select · Drag Move · R Rotate")
	_inter.set_tool(tools.WIRE)
	_check("Wire hint", hint.text == "LMB Connect · RMB Cancel")
	_inter.set_tool(tools.SOLDER)
	_check("Solder hint", hint.text == "LMB Solder/Bus · RMB Remove · F Flip")
	_inter.set_tool(tools.SELECT)
	_workshop.call("set_simulation_running", true)
	_check("Simulation hint", hint.text == "Click Parts · P Stop")
	_workshop.call("set_simulation_running", false)
	_workshop.call("toggle_multimeter")
	_check("Multimeter hint is short (%s)" % hint.text, _hint_is_short())
	_workshop.call("toggle_multimeter")
	_inter.start_placement("led_5mm_red")
	_check("Placement hint is short (%s)" % hint.text, _hint_is_short())
	_inter.cancel_placement()
	for id: String in ["resistor_220", "perfboard_50x70"]:
		var part: ComponentInstance = _inter.place_component_at_mm(id, 0.0, 0.0, 0)
		_inter.select_component(part)
		_check("Hint for a selected %s is short (%s)" % [id, hint.text], _hint_is_short())
	_inter.clear_workbench()
	_hud.set_camera_mode("First-Person")
	_check("First-Person hint is short (%s)" % hint.text, _hint_is_short())
	_hud.set_camera_mode("Orbit")
	await _frames()
	_check("The hint sits on a dark box", (hint.get_theme_stylebox("normal") as StyleBoxFlat).bg_color.a > 0.8)
	var empty: Label = _hud.find_child("EmptyHintLabel", true, false) as Label
	_check("The empty Inspector says little", empty.is_visible_in_tree() and empty.text.length() < 30)


# ---------------------------------------------------------------- sounds and music

func _test_pause_sounds() -> void:
	var workshop_heard: Array = []
	var record: Callable = func(sound: int) -> void: workshop_heard.append(sound)
	(_workshop.call("get_sounds") as SoundEffects).sound_requested.connect(record)
	_hud.open_pause()
	for button_name: String in [
		"ResumeButton", "PauseSaveProjectButton", "PauseSettingsButton", "PauseControlsButton",
		"PauseMainMenuButton",
	]:
		var button: Button = _hud.find_child(button_name, true, false) as Button
		await process_frame
		_heard.clear()
		button.mouse_entered.emit()
		_check(button_name + " has a hover sound", _heard == [SoundEffects.Sound.HOVER])
	_heard.clear()
	(_hud.find_child("ResumeButton", true, false) as Button).pressed.emit()
	_check("Resume clicks", _heard == [SoundEffects.Sound.CLICK])
	_hud.close_pause()
	_check("The bench sounds stay out of it", workshop_heard.is_empty())
	(_workshop.call("get_sounds") as SoundEffects).sound_requested.disconnect(record)


func _test_ambient_settings() -> void:
	var script: GDScript = load("res://scripts/core/settings.gd")
	var path: String = TEMP_SETTINGS_PATH + ".roundtrip"
	var first: Node = script.new()
	var second: Node = script.new()
	first.set("config_path", path)
	second.set("config_path", path)
	_check("Music is on at 0.35 by default",
		first.get("ambient_enabled") == true and is_equal_approx(first.get("ambient_volume"), 0.35))
	first.set("ambient_volume", -3.0)
	_check("Volume clamps to 0.0", is_equal_approx(first.get("ambient_volume"), 0.0))
	first.set("ambient_volume", 3.0)
	_check("Volume clamps to 1.0", is_equal_approx(first.get("ambient_volume"), 1.0))
	first.set("ambient_enabled", false)
	first.set("ambient_volume", 0.6)
	first.call("save_settings")
	second.call("load_settings")
	_check("Both are saved",
		second.get("ambient_enabled") == false and is_equal_approx(second.get("ambient_volume"), 0.6))
	second.call("reset_defaults")
	first.call("load_settings")
	_check("Reset restores and saves both",
		first.get("ambient_enabled") == true and is_equal_approx(first.get("ambient_volume"), 0.35))
	var old := ConfigFile.new()
	old.set_value("audio", "sfx_volume", 0.2)
	old.save(path)
	first.set("ambient_enabled", false)
	first.call("load_settings")
	_check("An older settings file uses the defaults", first.get("ambient_enabled") == true
		and is_equal_approx(first.get("ambient_volume"), 0.35) and is_equal_approx(first.get("sfx_volume"), 0.2))
	first.free()
	second.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_settings_panel() -> void:
	var view := SubViewport.new()
	view.size = SCREEN_PX
	root.add_child(view)
	var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate() as Control
	view.add_child(menu)
	var panel: SettingsPanel = menu.find_child("SettingsPanel", true, false) as SettingsPanel
	panel.open()
	await _frames()
	var rect: Rect2 = (panel.find_child("Panel", true, false) as Control).get_global_rect()
	_check("Settings fit into 1600 x 900 (%s)" % rect,
		Rect2(Vector2.ZERO, SCREEN_PX).grow(-40.0).encloses(rect))
	_check("Settings are centered", rect.get_center().distance_to(Vector2(SCREEN_PX) * 0.5) <= 1.5)
	var check: CheckButton = panel.find_child("AmbientCheck", true, false) as CheckButton
	var slider: HSlider = panel.find_child("AmbientVolumeSlider", true, false) as HSlider
	var label: Label = panel.find_child("AmbientVolumeValue", true, false) as Label
	for control: Control in [check, slider, label]:
		_check(control.name + " is inside the panel", rect.encloses(control.get_global_rect()))
	_check("The volume slider is usable (%.0f px)" % slider.size.x, slider.size.x >= 80.0)
	_check("They show the defaults",
		check.button_pressed and is_equal_approx(slider.value, 0.35) and label.text == "35%")
	slider.value = 0.8
	_check("The slider sets the volume",
		is_equal_approx(_settings.get("ambient_volume"), 0.8) and label.text == "80%")
	check.button_pressed = false
	_check("The switch turns the music off", _settings.get("ambient_enabled") == false and not slider.editable)
	_check("Sound effects are independent", _settings.get("sfx_enabled") == true)
	var saved := ConfigFile.new()
	saved.load(TEMP_SETTINGS_PATH)
	_check("Both are written to the settings file", saved.get_value("audio", "ambient_enabled") == false
		and is_equal_approx(saved.get_value("audio", "ambient_volume"), 0.8))
	for control: BaseButton in [check, panel.find_child("ResetDefaultsButton", true, false),
			panel.find_child("CloseButton", true, false)]:
		await process_frame
		_heard.clear()
		control.mouse_entered.emit()
		_check(control.name + " has a hover sound", _heard == [SoundEffects.Sound.HOVER])
	(panel.find_child("ResetDefaultsButton", true, false) as Button).pressed.emit()
	_check("Reset Defaults restores both", _settings.get("ambient_enabled") == true and check.button_pressed
		and is_equal_approx(slider.value, 0.35) and slider.editable)
	root.remove_child(view)
	view.free()


func _test_ambient_player() -> void:
	var music: Node = root.get_node("MusicPlayer")
	var script: GDScript = music.get_script()
	_check("A missing music file is no error",
		script.call("load_stream", "res://assets/audio/no_such_file.ogg") == null)
	music.call("load_playlist", "res://no_such_folder")
	var player: AudioStreamPlayer = music.call("get_player")
	_check("Without music nothing plays", not player.playing and not music.call("is_playing"))
	_set_ambient(true, 0.1)
	_check("Its level follows the setting", is_equal_approx(player.volume_db, linear_to_db(0.1)))
	_set_ambient(true, 0.0)
	_check("Volume 0 mutes it", music.call("is_muted") and player.volume_db == SoundEffects.SILENT_DB)
	_set_ambient(false, 0.1)
	_check("So does the switch", music.call("is_muted"))
	music.call("load_playlist")
	_settings.call("reset_defaults")
	var may_play: bool = DisplayServer.get_name() != "headless"
	(_ui_audio.call("get_sounds") as SoundEffects).play(SoundEffects.Sound.HOVER)
	_check("Menu sounds follow the headless guard",
		(_ui_audio.call("get_sounds") as SoundEffects).get_player(SoundEffects.Sound.HOVER).playing == may_play)
	await process_frame


func _set_ambient(enabled: bool, volume: float) -> void:
	_settings.set("ambient_enabled", enabled)
	_settings.set("ambient_volume", volume)
	_settings.call("apply_settings")


# ---------------------------------------------------------------- breadboard

func _board_data() -> ComponentData:
	var registry := ComponentRegistry.new()
	registry.load_from_directory()
	return registry.get_component(BOARD_ID)


func _test_board_data() -> void:
	var data: ComponentData = _board_data()
	_check("830 holes", data.pins.size() == 830)
	var types: Dictionary = {}
	var ids: Dictionary = {}
	for pin: Dictionary in data.pins:
		ids[pin["id"]] = pin["pos_mm"]
		types[pin["type"]] = int(types.get(pin["type"], 0)) + 1
	_check("All names are different", ids.size() == 830)
	_check("630 strip holes, 100 + and 100 - (%s)" % types,
		types == {"gpio": 630, "power": 100, "gnd": 100})
	var missing: PackedStringArray = []
	for col: int in range(1, 64):
		for letter: String in "ABCDEFGHIJ":
			if not ids.has("%s%d" % [letter, col]):
				missing.append("%s%d" % [letter, col])
	for pin_id: String in OLD_PINS:
		if data.get_pin(pin_id).is_empty():
			missing.append(pin_id)
	_check("A1 to J63 and every old name exist (missing: %s)" % [missing], missing.is_empty())
	for rail: String in RAILS:
		var type: String = "power" if rail.ends_with("POS") else "gnd"
		_check(rail + " keeps its type", ["L", "M", "R"].all(
			func(end: String) -> bool: return data.get_pin("%s_%s" % [rail, end])["type"] == type))
		_check(rail + " has numbered holes", ["1", "3", "26", "50"].all(
			func(end: String) -> bool: return ids.has("%s_%s" % [rail, end])))

	var pitch_ok: bool = true
	for col: int in range(1, 63):
		for letter: String in "ABCDEFGHIJ":
			var step: Vector3 = ids["%s%d" % [letter, col + 1]] - ids["%s%d" % [letter, col]]
			pitch_ok = pitch_ok and step.distance_to(Vector3(2.54, 0.0, 0.0)) < 0.001
	for pair: String in ["AB", "BC", "CD", "DE", "FG", "GH", "HI", "IJ"]:
		var step: Vector3 = ids[pair[1] + "1"] - ids[pair[0] + "1"]
		pitch_ok = pitch_ok and step.distance_to(Vector3(0.0, 0.0, -2.54)) < 0.001
	_check("Strip holes are 2.54 mm apart", pitch_ok)

	var owner: Dictionary = {}
	var sizes: Dictionary = {}
	for i: int in range(data.internal_nets.size()):
		var net: PackedStringArray = data.internal_nets[i]
		sizes[net.size()] = int(sizes.get(net.size(), 0)) + 1
		for pin_id: String in net:
			_check_quiet(not owner.has(pin_id), "%s is in two nets" % pin_id)
			owner[pin_id] = i
	_check("126 columns of 5 and 4 rails of 50 (%s)" % sizes, sizes == {5: 126, 50: 4})
	_check("Every hole is in one net", owner.size() == 830)
	var wired_right: bool = true
	for col: int in range(1, 64):
		for side: String in ["ABCDE", "FGHIJ"]:
			for letter: String in side:
				wired_right = wired_right and owner["%s%d" % [letter, col]] == owner["%s%d" % [side[0], col]]
		wired_right = wired_right and owner["E%d" % col] != owner["F%d" % col]
	_check("Columns are joined, the trough separates them", wired_right)
	for rail: String in RAILS:
		_check(rail + " is one net under its old and new names", ["_M", "_R", "_1", "_50"].all(
			func(end: String) -> bool: return owner[rail + end] == owner[rail + "_L"]))

	var wrong: PackedStringArray = []
	for pin_id: String in ids:
		var at: Vector3 = ids[pin_id]
		for offset: Vector2 in [Vector2.ZERO, Vector2(0.8, 0.4), Vector2(-0.8, -0.4)]:
			if data.find_breadboard_hole_at_mm(at.x + offset.x, at.z + offset.y) != pin_id:
				wrong.append(pin_id)
	_check("Every hole is found at and near its center (%s)" % [wrong], wrong.is_empty())
	var a63: Vector3 = ids["A63"]
	for spot: Vector2 in [Vector2.ZERO, Vector2(82.0, 0.0), Vector2(a63.x + 1.4, a63.z), Vector2(0.0, 27.0), Vector2(999.0, -999.0)]:
		_check("Nothing at %s" % spot, data.find_breadboard_hole_at_mm(spot.x, spot.y).is_empty())
	# Rail groups are separated by one empty position
	var group_end: Vector3 = ids["RAIL_TOP_POS_5"]
	_check("Nothing between two rail groups",
		data.find_breadboard_hole_at_mm(group_end.x + 2.54, group_end.z).is_empty()
		and is_equal_approx((ids["RAIL_TOP_POS_6"] as Vector3).x - group_end.x, 5.08))


## Counts only when it fails, for checks inside large loops.
func _check_quiet(ok: bool, label: String) -> void:
	if not ok:
		_check(label, false)


func _test_board_grid_errors() -> void:
	var file := FileAccess.open("res://data/components/breadboard_830.json", FileAccess.READ)
	var raw: Dictionary = JSON.parse_string(file.get_as_text())
	file.close()
	_check("The board file is valid", bool(ComponentData.from_dict(raw)["ok"]))
	var changes: Dictionary = {
		"pins next to the grid": func(d: Dictionary) -> void: d["pins"] = [{"id": "X", "pos_mm": [0, 0, 0], "type": "gpio"}],
		"no strips": func(d: Dictionary) -> void: d["breadboard_grid"].erase("strips"),
		"half a column": func(d: Dictionary) -> void: d["breadboard_grid"]["cols"] = 62.5,
		"a pitch that does not fit": func(d: Dictionary) -> void: d["breadboard_grid"]["pitch_mm"] = 3.0,
		"an unknown rail type": func(d: Dictionary) -> void: d["breadboard_grid"]["rails"][0]["type"] = "analog",
		"a rail twice": func(d: Dictionary) -> void: d["breadboard_grid"]["rails"][1]["id"] = "RAIL_TOP_POS",
		"text as grid": func(d: Dictionary) -> void: d["breadboard_grid"] = "63x10",
		"a model larger than the part": func(d: Dictionary) -> void: d["model_size_mm"] = [200, 9.5, 52],
	}
	for change: String in changes:
		var copy: Dictionary = raw.duplicate(true)
		(changes[change] as Callable).call(copy)
		var result: Dictionary = ComponentData.from_dict(copy)
		_check("Rejected: " + change, not bool(result["ok"]) and not (result["errors"] as PackedStringArray).is_empty())


func _open_workshop() -> void:
	_view = SubViewport.new()
	_view.size = SCREEN_PX
	root.add_child(_view)
	_workshop = (load(WORKSHOP_SCENE) as PackedScene).instantiate() as Node3D
	_view.add_child(_workshop)
	_workshop.set_process(false)
	await _frames()
	_inter = _workshop.call("get_interaction")
	_hud = _workshop.call("get_hud")


func _close_workshop() -> void:
	root.remove_child(_view)
	_view.free()
	await process_frame


func _test_board_picking() -> void:
	var board: ComponentInstance = _inter.place_component_at_mm(BOARD_ID, 0.0, 0.0, 0)
	await _frames()
	_check("No pin colliders at all", board.get_pin_colliders().is_empty()
		and board.find_children("*", "CollisionObject3D", true, false).all(
			func(body: CollisionObject3D) -> bool: return body.collision_layer == ComponentFactory.COMPONENT_COLLISION_MASK))
	_check("The board stays light (%d nodes)" % board.find_children("*", "", true, false).size(),
		board.find_children("*", "", true, false).size() < 40)
	for turn_deg: float in [0.0, 90.0]:
		board.set_rotation_deg(turn_deg)
		await physics_frame
		await physics_frame
		var wrong: PackedStringArray = []
		for pin: Dictionary in board.component_data.pins:
			var at_mm: Vector3 = board.get_pin_world_position_mm(pin["id"])
			var hit: Dictionary = _inter.raycast_pin_ray(
				Units.mm_v3(at_mm.x, at_mm.y + 200.0, at_mm.z), Vector3.DOWN)
			if not bool(hit.get("hit", false)) or hit.get("pin_id", "") != pin["id"]:
				wrong.append(pin["id"])
		_check("A ray finds each of the 830 holes at %.0f degrees (%s)" % [turn_deg, wrong.slice(0, 5)], wrong.is_empty())
	board.set_rotation_deg(0.0)
	await physics_frame
	var c30_mm: Vector3 = board.get_pin_world_position_mm("C30")
	var solder_hit: Dictionary = _inter.raycast_solder_ray(
		Units.mm_v3(c30_mm.x, c30_mm.y + 200.0, c30_mm.z), Vector3.DOWN)
	_check("The solder tool ignores a breadboard", not bool(solder_hit.get("hit", false)))

	# The mouse finds a hole through the camera
	var camera: Camera3D = (_workshop.call("get_camera_rig") as CameraRig).get_camera()
	for pin_id: String in ["C30", "RAIL_BOT_POS_M", "J1"]:
		var motion := InputEventMouseMotion.new()
		motion.position = camera.unproject_position(Units.mm_vec(board.get_pin_world_position_mm(pin_id)))
		motion.global_position = motion.position
		_view.push_input(motion, true)
		await _frames(2)
		var text: String = _hud.get_pin_hover_readout_text()
		_check("Hovering names a hole of the board (%s: %s)" % [pin_id, text], text.contains("Breadboard"))

	_inter.select_component(board)
	await _frames(2)
	var summary: Control = _hud.find_child("BreadboardSummary", true, false) as Control
	_check("The Inspector shows a summary, not 830 rows", summary.is_visible_in_tree()
		and (_hud.find_child("BreadboardHolesLabel", true, false) as Label).text.begins_with("830")
		and _hud.get_inspector_panel().find_children("*", "", true, false).size() < 400)
	_inter.clear_workbench()
	await _frames(2)
	_check("The summary leaves with the board", not summary.is_visible_in_tree())


## Looks straight down on the .glb: at a hole center the surface is deep, between two holes it is not.
func _test_board_matches_model() -> void:
	var board: ComponentInstance = _inter.place_component_at_mm(BOARD_ID, 0.0, 0.0, 0)
	_check("The .glb is used", board.uses_glb_model)
	var body: MeshInstance3D = null
	for node: MeshInstance3D in board.find_children("*", "MeshInstance3D", true, false):
		if node.mesh != null and (body == null or node.mesh.get_faces().size() > body.mesh.get_faces().size()):
			body = node
	var triangles: TriangleMesh = body.mesh.generate_triangle_mesh()
	var to_mesh: Transform3D = body.global_transform.affine_inverse()
	var depth_mm: Callable = func(at_mm: Vector3) -> float:
		var hit: Dictionary = triangles.intersect_segment(
			to_mesh * Units.mm_v3(at_mm.x, at_mm.y + 20.0, at_mm.z),
			to_mesh * Units.mm_v3(at_mm.x, at_mm.y - 9.0, at_mm.z))
		return at_mm.y - Units.to_mm_v3(body.global_transform * (hit["position"] as Vector3)).y if not hit.is_empty() else 9.0
	var missed: PackedStringArray = []
	var open: PackedStringArray = []
	for pin: Dictionary in board.component_data.pins:
		var center_mm: Vector3 = board.get_pin_world_position_mm(pin["id"])
		# The holes are 1 mm wide, so this also proves an error below 0.3 mm
		for offset: Vector3 in [Vector3.ZERO, Vector3(0.3, 0.0, 0.0), Vector3(-0.3, 0.0, 0.0), Vector3(0.0, 0.0, 0.3), Vector3(0.0, 0.0, -0.3)]:
			if float(depth_mm.call(center_mm + offset)) < 0.5:
				missed.append(pin["id"])
				break
		if float(depth_mm.call(center_mm + Vector3(1.27, 0.0, 0.0))) > 0.4:
			open.append(pin["id"])
	_check("All 830 names sit on a hole of the model (%d off: %s)" % [missed.size(), missed.slice(0, 8)], missed.is_empty())
	_check("The model is solid between them (%d: %s)" % [open.size(), open.slice(0, 8)], open.is_empty())
	_inter.clear_workbench()


## A file written with the old pin names loads with all its wires and still works.
func _test_old_project() -> void:
	var board: ComponentInstance = _inter.place_component_at_mm(BOARD_ID, 0.0, 60.0, 0)
	var supply: ComponentInstance = _inter.place_component_at_mm("power_supply_5v", -150.0, -60.0, 0)
	var resistor: ComponentInstance = _inter.place_component_at_mm("resistor_220", 0.0, -60.0, 0)
	var led: ComponentInstance = _inter.place_component_at_mm("led_5mm_red", 60.0, -60.0, 0)
	var wires: WireManager = _workshop.call("get_wire_manager")
	var links: Array = [
		[supply, "5V", board, "RAIL_TOP_POS_L"], [supply, "GND", board, "RAIL_BOT_NEG_R"],
		[board, "RAIL_TOP_POS_R", board, "A16"], [board, "E16", resistor, "LEAD_A"],
		[resistor, "LEAD_B", board, "F1"], [board, "J1", led, "A"], [led, "K", board, "RAIL_BOT_NEG_M"],
	]
	for link: Array in links:
		_check("Old pins %s - %s connect" % [link[1], link[3]], wires.add_wire(link[0], link[1], link[2], link[3]) != null)
	_workshop.call("set_projects_dir", PROJECTS_DIR)
	var saved: Dictionary = _workshop.call("save_project", "old_board")
	_check("The project is saved", bool(saved.get("ok", false)))
	var path: String = PROJECTS_DIR.path_join("old_board.microlab.json")
	_inter.clear_workbench()
	await _frames()
	var loaded: Dictionary = _workshop.call("load_project", path)
	_check("It loads", bool(loaded.get("ok", false)))
	_check("With all 7 wires", wires.get_wire_count() == links.size())
	_workshop.call("set_simulation_running", true)
	var lit: ComponentInstance = null
	for comp: ComponentInstance in _inter.get_placed_components():
		if comp.is_led():
			lit = comp
	_check("The LED lights through both halves of the board",
		lit != null and lit.is_led_lit() and not lit.is_led_overcurrent())
	_workshop.call("set_simulation_running", false)
	_inter.clear_workbench()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(PROJECTS_DIR)
	await _frames()


# ---------------------------------------------------------------- OLED

## Runs `body` once as setup() on an ESP32-C3.
func _sketch(body: String, globals: String = "") -> McuRuntime:
	var registry := ComponentRegistry.new()
	registry.load_from_directory()
	var runtime := McuRuntime.new()
	runtime.load_sketch(
		"%s\nvoid setup() { %s }\nvoid loop() { delay(1000); }" % [globals, body],
		registry.get_component("esp32_c3_supermini"))
	runtime.step(0.01)
	return runtime


## Lit pixels after `body` and oled.display(), as a set of Vector2i.
func _draw(body: String) -> Dictionary:
	var runtime: McuRuntime = _sketch(body + " oled.display();")
	_check_quiet(not runtime.has_error(), "%s: %s" % [body, runtime.get_error()])
	return _lit(runtime.get_oled_frame())


static func _lit(frame: PackedByteArray) -> Dictionary:
	var pixels: Dictionary = {}
	for i: int in range(frame.size()):
		if frame[i] > 0:
			@warning_ignore("integer_division")
			pixels[Vector2i(i % 128, i / 128)] = true
	return pixels


static func _area(x: int, y: int, width: int, height: int) -> Dictionary:
	var pixels: Dictionary = {}
	for row: int in range(y, y + height):
		for col: int in range(x, x + width):
			pixels[Vector2i(col, row)] = true
	return pixels


func _same(label: String, got: Dictionary, wanted: Dictionary) -> void:
	_check("%s (%d pixels, wanted %d)" % [label, got.size(), wanted.size()],
		got.size() == wanted.size() and got.has_all(wanted.keys()))


func _test_oled_drawing() -> void:
	_same("drawPixel", _draw("oled.drawPixel(5, 6, 1);"), {Vector2i(5, 6): true})
	_same("fillRect", _draw("oled.fillRect(10, 20, 30, 8, WHITE);"), _area(10, 20, 30, 8))
	_same("fillRect is cut at the edges", _draw("oled.fillRect(-5, -5, 1000, 8, 1);"), _area(0, 0, 128, 3))
	_same("fillRect without a size", _draw("oled.fillRect(10, 10, 0, 5, 1); oled.fillRect(10, 10, 5, -3, 1);"), {})
	_same("Black erases", _draw("oled.fillRect(0, 0, 10, 10, 1); oled.fillRect(0, 0, 10, 5, BLACK);"), _area(0, 5, 10, 5))
	var frame: Dictionary = _area(10, 10, 12, 9)
	for inner: Vector2i in _area(11, 11, 10, 7):
		frame.erase(inner)
	_same("drawRect is only the outline", _draw("oled.drawRect(10, 10, 12, 9, 1);"), frame)

	_same("Horizontal line, any direction", _draw("oled.drawLine(20, 5, 10, 5, 1);"), _area(10, 5, 11, 1))
	_same("Vertical line", _draw("oled.drawLine(7, 3, 7, 12, 1);"), _area(7, 3, 1, 10))
	var diagonal: Dictionary = _draw("oled.drawLine(0, 0, 63, 63, 1);")
	_check("Diagonal line", diagonal.size() == 64 and diagonal.keys().all(
		func(p: Vector2i) -> bool: return p.x == p.y))
	_same("A line far beyond the display", _draw("oled.drawLine(-9000, 9, 9000, 9, 1);"), _area(0, 9, 128, 1))

	var round_rect: Dictionary = _draw("oled.fillRoundRect(20, 10, 40, 24, 8, 1);")
	var full: Dictionary = _area(20, 10, 40, 24)
	_check("fillRoundRect stays inside its rectangle", full.has_all(round_rect.keys()))
	_check("Its corners are cut", [Vector2i(20, 10), Vector2i(59, 10), Vector2i(20, 33), Vector2i(59, 33)].all(
		func(p: Vector2i) -> bool: return not round_rect.has(p)))
	_check("Only its corners are cut",
		round_rect.has_all(_area(28, 10, 24, 24).keys()) and round_rect.has_all(_area(20, 18, 40, 8).keys()))
	_check("It is symmetric", round_rect.keys().all(func(p: Vector2i) -> bool:
		return round_rect.has(Vector2i(79 - p.x, p.y)) and round_rect.has(Vector2i(p.x, 43 - p.y))))
	_same("Radius 0 is a plain rectangle", _draw("oled.fillRoundRect(3, 3, 9, 7, 0, 1);"), _area(3, 3, 9, 7))

	var uneven: PackedInt32Array = []
	for radius: int in [0, 1, 2, 3, 7, 12, 20, 31]:
		var outline: Dictionary = _draw("oled.drawCircle(64, 32, %d, 1);" % radius)
		var disc: Dictionary = _draw("oled.fillCircle(64, 32, %d, 1);" % radius)
		var ok: bool = disc.has_all(outline.keys())
		for p: Vector2i in outline:
			ok = ok and absf(Vector2(p - Vector2i(64, 32)).length() - radius) <= 0.75
			ok = ok and outline.has(Vector2i(128 - p.x, p.y)) and outline.has(Vector2i(64 + p.y - 32, 32 + p.x - 64))
		for p: Vector2i in disc:
			# Every row of the disc starts and ends on the outline
			if not disc.has(p + Vector2i.LEFT) or not disc.has(p + Vector2i.RIGHT):
				ok = ok and outline.has(p)
		if not ok:
			uneven.append(radius)
	_check("Circles are round and match their discs (bad: %s)" % [uneven], uneven.is_empty())
	_same("A negative radius draws nothing", _draw("oled.drawCircle(9, 9, -1, 1); oled.fillCircle(9, 9, -4, 1);"), {})
	_same("A huge disc covers the display", _draw("oled.fillCircle(64, 32, 30000, 1);"), _area(0, 0, 128, 64))

	var started: int = Time.get_ticks_msec()
	_sketch("for (int i = 0; i < 300; i++) { oled.drawCircle(-30000, 0, 32767, 1); oled.fillCircle(64, 32, 2000000000, 1); oled.drawLine(-99999999, -5, 99999999, 70, 1); }")
	_check("Extreme sizes cost little (%d ms)" % (Time.get_ticks_msec() - started), Time.get_ticks_msec() - started < 1000)

	var errors: Dictionary = {
		"oled.fillRect(1, 2, 3, 4);": "takes 5 arguments",
		"oled.fillRoundRect(1, 2, 3, 4, 5);": "takes 6 arguments",
		"oled.drawPixel(\"a\", 1, 1);": "number is needed",
		"oled.drawTriangle(1, 2, 3);": "Unknown function",
	}
	for body: String in errors:
		var message: String = _sketch(body).get_error()
		_check("%s explains itself (%s)" % [body, message], message.contains("Line 2") and message.contains(errors[body]))


func _test_oled_modes() -> void:
	var text: McuRuntime = _sketch("oled.clear(); oled.print(0, \"Hello\"); oled.println(\"World\");")
	_check("Text needs no display()", text.get_oled_lines() == PackedStringArray(["Hello", "World", "", ""])
		and text.get_oled_frame().is_empty() and text.has_oled_output())
	var hidden: McuRuntime = _sketch("oled.fillRect(0, 0, 9, 9, 1);")
	_check("Drawing stays hidden until display()", hidden.get_oled_frame().is_empty() and hidden.has_oled_output())

	var runtime: McuRuntime = _sketch("oled.fillRect(0, 0, 9, 9, 1); oled.print(3, \"Score\"); oled.display();")
	_check("display() shows pixels and text", _lit(runtime.get_oled_frame()).size() == 81
		and runtime.get_oled_lines()[3] == "Score")
	_check("A frame has one byte per pixel", runtime.get_oled_frame().size() == 128 * 64)
	_check("display() reports a change", runtime.state_dirty)
	runtime.reset()
	_check("A reset clears the pixels", runtime.get_oled_frame().is_empty() and not runtime.has_oled_output())

	var registry := ComponentRegistry.new()
	registry.load_from_directory()
	var steps := McuRuntime.new()
	steps.load_sketch("""
		int n = 0;
		void setup() { oled.fillRect(0, 0, 4, 4, 1); oled.display(); }
		void loop() {
		  delay(100);
		  n++;
		  if (n == 1) oled.display();
		  if (n == 2) oled.clear();
		  if (n == 3) oled.display();
		  if (n == 4) oled.println("Done");
		}
	""", registry.get_component("esp32_c3_supermini"))
	var expected: Array = [
		["the first picture", 16, true], ["the same picture is no change", 16, false],
		["clear() keeps the picture", 16, false], ["until display()", 0, true],
	]
	for i: int in range(expected.size()):
		steps.state_dirty = false
		steps.step(0.05 if i == 0 else 0.1)
		_check("Animation: " + expected[i][0], steps.get_oled_frame().size() == 8192
			and _lit(steps.get_oled_frame()).size() == expected[i][1] and steps.state_dirty == expected[i][2])
	steps.step(0.1)
	_check("println() returns to text", steps.get_oled_frame().is_empty() and steps.get_oled_lines()[0] == "Done")


func _serial(body: String, globals: String = "") -> PackedStringArray:
	var runtime: McuRuntime = _sketch(body, globals)
	_check_quiet(not runtime.has_error(), runtime.get_error())
	return runtime.take_serial_lines()


func _test_math_helpers() -> void:
	_check("min and max", _serial(
		"Serial.println(min(3, 7)); Serial.println(max(3, 7)); Serial.println(min(-2, 2.5)); Serial.println(max(1, 2.5)); Serial.println(max(min(9, 4), 2));"
	) == PackedStringArray(["3", "7", "-2.00", "2.50", "4"]))
	var rolls: String = "for (int i = 0; i < 200; i++) { Serial.println(random(6)); Serial.println(random(-3, 4)); }"
	var numbers: PackedStringArray = _serial(rolls)
	var low: Dictionary = {}
	var high: Dictionary = {}
	for i: int in range(0, numbers.size(), 2):
		low[numbers[i].to_int()] = true
		high[numbers[i + 1].to_int()] = true
	_check("random(6) gives 0 to 5", low.size() == 6 and low.keys().min() == 0 and low.keys().max() == 5)
	_check("random(-3, 4) gives -3 to 3", high.size() == 7 and high.keys().min() == -3 and high.keys().max() == 3)
	_check("Every run repeats the same numbers", numbers == _serial(rolls))
	_check("Empty ranges are safe", _serial(
		"Serial.println(random(0)); Serial.println(random(-5)); Serial.println(random(9, 2));"
	) == PackedStringArray(["0", "0", "9"]))
	_check("A sketch may define its own max()", _serial(
		"Serial.println(max(1, 2));", "int max(int a, int b) { return 99; }") == PackedStringArray(["99"]))
	_check("And its own variables", _serial(
		"int max = 4; random = random + max; Serial.println(random);", "int random = 5;") == PackedStringArray(["9"]))
	for body: String in ["random();", "random(1, 2, 3);", "min(1);", "max(\"a\", 1);"]:
		_check(body + " is an error", _sketch(body).has_error())


func _test_robot_eyes() -> void:
	var board: ComponentInstance = _inter.place_component_at_mm("esp32_c3_supermini", -40.0, 0.0, 0)
	var oled: ComponentInstance = _inter.place_component_at_mm("oled_ssd1306_096", 40.0, 0.0, 0)
	var wires: WireManager = _workshop.call("get_wire_manager")
	for link: Array in [["3V3", "VCC"], ["GND", "GND"], ["GPIO8", "SDA"], ["GPIO9_SCL", "SCL"]]:
		_check("%s - %s" % link, wires.add_wire(board, link[0], oled, link[1]) != null)
	board.set_firmware_code(ROBOT_EYES)
	_workshop.call("set_simulation_running", true)
	var screen: OledScreen = oled.get_oled_screen()
	var viewport: SubViewport = screen.get_viewport_node()
	var shapes: Dictionary = {}
	var areas := PackedInt32Array()
	var redraws: int = 0
	for i: int in range(120):
		var before: PackedByteArray = screen.get_frame()
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_workshop.call("step_mcu_simulation", 0.033)
		var frame: PackedByteArray = screen.get_frame()
		var changed: bool = frame != before
		_check_quiet((viewport.render_target_update_mode == SubViewport.UPDATE_ONCE) == changed,
			"Frame %d renders once when it changed, else never" % i)
		redraws += int(changed)
		shapes[frame] = true
		areas.append(frame.count(255))
	_check("The display is on", screen.is_on() and oled.is_oled_powered())
	_check("It shows exactly what the sketch drew", screen.get_frame().size() == 8192
		and screen.get_node("OledViewport/Pixels").visible)
	_check("Open eyes are large, blinking ones small", areas[-1] > 0 and Array(areas).max() > 2200
		and Array(areas).min() < 400 and Array(areas).min() > 0)
	_check("The eyes look around (%d pictures)" % shapes.size(), shapes.size() >= 5)
	_check("Unchanged pictures are not rendered again (%d of 120)" % redraws, redraws < 60)
	_workshop.call("set_simulation_running", false)
	_check("Stopping turns the display off", not screen.is_on() and screen.get_frame().is_empty())
	_inter.clear_workbench()
	await _frames()
