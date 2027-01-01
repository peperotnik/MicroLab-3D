extends SceneTree
## Oscilloscope & bench supply, end to end: the Tools tile and its menu, one lab bench with the bench power supply, a board, an
## RC filter, a diode, an LED, all oscilloscope probes and the multimeter, the supply in CV and CC, the built-in examples, project
## files and the cost of a frame.
## Run: godot --headless --path . --script res://tests/test_oscilloscope_and_psu.gd
## Exit code 0 = all passed, 1 = failure. With `-- _test_name`, only that part is run.

const VERSION: String = "0.9.8"
const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const SIZES: Array[Vector2i] = [Vector2i(1600, 900), Vector2i(1920, 1080)]
const PSU: String = "power_supply_bench"
const RESISTOR: String = "resistor_10k"
const SMALL_RESISTOR: String = "resistor_220"
const CAPACITOR: String = "capacitor_ceramic"
const DIODE: String = "diode_1n4007"
const LED: String = "led_5mm_red"
const PERFBOARD: String = "perfboard_50x70"
const UNO: String = "arduino_uno"
const NANO: String = "arduino_nano"
const CH1: int = Oscilloscope.Probe.CH1
const CH2: int = Oscilloscope.Probe.CH2
const CH3: int = Oscilloscope.Probe.CH3
const CH4: int = Oscilloscope.Probe.CH4
const REF: int = Oscilloscope.Probe.REF
const V: StringName = LabSupplyBehavior.VOLTAGE
const I: StringName = LabSupplyBehavior.CURRENT_LIMIT
const OUT: StringName = LabSupplyBehavior.OUTPUT
const PWM_LEVEL: int = 128
const PWM_HZ: float = 490.0
const SKETCH: String = "void setup() { analogWrite(9, 128); }\nvoid loop() { delay(10); }"
## What _get_pace_usec() takes on the PC of the project at full speed.
const FULL_PACE_USEC: float = 21.5
## Half of a frame at 60 FPS. The rest is for drawing the 3D picture.
const FRAME_BUDGET_USEC: float = 8000.0

var _work_dir: String = "user://test_oscilloscope_and_psu_%d" % OS.get_process_id()
var _settings_path: String = _work_dir + ".cfg"
var _checks: int = 0
var _failures: int = 0
var _started: bool = false
var _log := Log.new()
var _settings: Node
var _workshop: Node3D
var _hud: WorkshopHUD
var _inter: WorkbenchInteraction
var _wires: WireManager
var _sim: CircuitSimulator
var _dock: TactileDock
var _flyout: ToolsFlyout
var _scope: Oscilloscope
var _panel: OscilloscopePanel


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


class MockDecoder:
	extends ScopeBusDecoder
	var frames: Array[ScopeBusAnnotation] = []

	func get_protocol() -> String:
		return "TEST"

	func get_channel_bindings() -> Dictionary:
		return { "DATA": Oscilloscope.Probe.CH1 }

	func get_annotations(start_sec: float, end_sec: float) -> Array[ScopeBusAnnotation]:
		return frames.filter(func(frame: ScopeBusAnnotation) -> bool: return frame.end_sec > start_sec and frame.start_sec < end_sec)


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
	DirAccess.make_dir_recursive_absolute(_work_dir)
	for test: Callable in [
		_test_release, _test_tools_menu, _test_lab_bench, _test_foldback_and_overload, _test_out_button_and_enclosure,
		_test_examples, _test_round_trip, _test_cost,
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
		print("=== Oscilloscope & Bench Supply Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Oscilloscope & Bench Supply Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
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


func _open_workshop(size: Vector2i = SIZES[0], path: String = "") -> void:
	_close_workshop()
	# Without the stretching of the project, so that the small window really has less room
	root.content_scale_size = size
	root.size = size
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
	_dock = _hud.get_dock()
	_flyout = _hud.get_tools_flyout()
	_scope = _workshop.get_oscilloscope()
	_panel = _hud.get_oscilloscope_panel()
	await _frames()


func _close_workshop() -> void:
	if is_instance_valid(_workshop):
		_workshop.get_parent().remove_child(_workshop)
		_workshop.free()
	_workshop = null


func _put(id: String, x_mm: float, z_mm: float) -> ComponentInstance:
	return _inter.place_component_at_mm(id, x_mm, z_mm, 0)


func _wire(a: ComponentInstance, pin_a: String, b: ComponentInstance, pin_b: String) -> void:
	_check("Wire from %s to %s" % [pin_a, pin_b], _wires.add_wire(a, pin_a, b, pin_b) != null)


func _simulate(on: bool = true) -> void:
	_workshop.set_simulation_running(on)


func _step(sec: float) -> void:
	_workshop.step_mcu_simulation(sec)


func _volts(red: ComponentInstance, red_pin: String, black: ComponentInstance, black_pin: String) -> float:
	return _sim.get_voltage_by_key(
		CircuitGraph.make_pin_key(red.instance_id, red_pin), CircuitGraph.make_pin_key(black.instance_id, black_pin)
	)


func _mouse_to(at: Vector2, buttons: int = 0) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	motion.button_mask = buttons
	root.push_input(motion, true)


func _mouse_button(at: Vector2, is_pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = is_pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if is_pressed else 0
	event.position = at
	event.global_position = at
	root.push_input(event, true)


func _click(at: Vector2) -> void:
	_mouse_to(at)
	_mouse_button(at, true)
	_mouse_button(at, false)
	await _frames()


func _click_on(control: Control) -> void:
	await _click(control.get_global_rect().get_center())


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)
	await _frames()


func _camera() -> Camera3D:
	return (_workshop.get_camera_rig() as CameraRig).get_camera()


## Where a pin is in the window, with the camera close above it.
func _aim_at(comp: ComponentInstance, pin_id: String) -> Vector2:
	(_workshop.get_camera_rig() as CameraRig).set_process(false)
	var pin: Vector3 = Units.mm_vec(comp.get_pin_collider_world_position_mm(pin_id))
	var camera: Camera3D = _camera()
	camera.global_position = pin + Units.mm_v3(5.0, 160.0, 60.0)
	camera.look_at(pin)
	await physics_frame
	await _frames()
	return camera.unproject_position(pin)


## The bench power supply on VIN of a board without USB. D9 gives PWM to 10 kΩ and 1 µF, and through a diode and 220 Ω to an LED.
func _build_lab(board_id: String = UNO) -> Dictionary:
	var lab: Dictionary = {
		"psu": _put(PSU, -170.0, 0.0),
		"board": _put(board_id, -40.0, 0.0),
		"resistor": _put(RESISTOR, 60.0, -40.0),
		"capacitor": _put(CAPACITOR, 100.0, -40.0),
		"diode": _put(DIODE, 60.0, 40.0),
		"series": _put(SMALL_RESISTOR, 100.0, 40.0),
		"led": _put(LED, 140.0, 40.0),
	}
	var psu: ComponentInstance = lab["psu"]
	var board: ComponentInstance = lab["board"]
	_inter.set_component_value(lab["capacitor"], CapacitorBehavior.CAPACITANCE, 0.000001)
	_inter.set_component_value(psu, V, 9.0)
	_inter.set_component_value(psu, I, 0.5)
	_inter.set_component_value(board, McuBoardBehavior.USB_POWER, 0.0)
	board.set_firmware_code(SKETCH)
	_wire(psu, "POS", board, "VIN")
	_wire(psu, "NEG", board, "GND")
	_wire(board, "D9", lab["resistor"], "LEAD_A")
	_wire(lab["resistor"], "LEAD_B", lab["capacitor"], "PIN1")
	_wire(lab["capacitor"], "PIN2", board, "GND")
	_wire(board, "D9", lab["diode"], "ANODE")
	_wire(lab["diode"], "CATHODE", lab["series"], "LEAD_A")
	_wire(lab["series"], "LEAD_B", lab["led"], "A")
	_wire(lab["led"], "K", board, "GND")
	return lab


## All five probes and both probes of the multimeter.
func _probe_lab(lab: Dictionary) -> void:
	_inter.set_multimeter_active(true)
	var meter: Multimeter = _workshop.get_multimeter()
	meter.place_probe(lab["resistor"], "LEAD_B")
	meter.place_probe(lab["board"], "GND")
	if not _scope.is_open():
		_inter.toggle_oscilloscope()
	var pins: Array = [[lab["board"], "D9"], [lab["resistor"], "LEAD_B"], [lab["diode"], "CATHODE"], [lab["psu"], "POS"], [lab["board"], "GND"]]
	for i: int in pins.size():
		_check("%s on %s" % [Oscilloscope.PROBE_NAMES[i], pins[i][1]], _scope.attach_probe(i, pins[i][0], pins[i][1]))
	_inter.cancel_oscilloscope_step()
	_scope.set_time_per_div_sec(0.0005)
	_scope.set_trigger_level_v(2.5)


# ---------------------------------------------------------------------------
# Release
# ---------------------------------------------------------------------------
func _test_release() -> void:
	_check_eq("Version", str(ProjectSettings.get_setting("application/config/version")), VERSION)
	var presets := ConfigFile.new()
	_check_eq("Export presets", presets.load("res://export_presets.cfg"), OK)
	for key: String in ["application/file_version", "application/product_version"]:
		_check_eq(key, presets.get_value("preset.0.options", key, ""), VERSION + ".0")
	var menu: Control = (load("res://scenes/main/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _frames()
	_check_eq("In the menu", (menu.find_child("Version", true, false) as Label).text, "v" + VERSION)
	root.remove_child(menu)
	menu.free()
	for spec: Array in [["README.md", "**Version %s**" % VERSION], ["CHANGELOG.md", "## [%s]" % VERSION]]:
		_check("%s names %s" % spec, FileAccess.get_file_as_string("res://" + spec[0]).contains(spec[1]))
	var registry := ComponentRegistry.new()
	_check_eq("48 parts", registry.load_from_directory(), 48)
	_check_eq("6 programmable boards", registry.get_all().filter(func(part: ComponentData) -> bool: return part.is_mcu_board()).size(), 6)


# ---------------------------------------------------------------------------
# Tools tile
# ---------------------------------------------------------------------------
func _test_tools_menu() -> void:
	for size: Vector2i in SIZES:
		await _open_workshop(size)
		_check_eq("%s: seven tiles" % size, _dock.get_tiles().map(func(tile: DockTile) -> String: return tile.text),
			["Parts", "Select", "Wire", "Tools", "Simulate", "Code", "Enclosure"])
		_check_eq("Three tools", _flyout.get_tiles().map(func(tile: DockTile) -> String: return tile.text), ["Solder", "Meter", "Scope"])
		_mouse_to(_dock.tools_tile.get_global_rect().get_center())
		await _frames()
		var menu: Rect2 = _flyout.get_global_rect()
		_check("%s: hovering opens the menu" % size, _flyout.is_open())
		_check("%s: on the screen, above the dock" % size,
			root.get_visible_rect().encloses(menu) and menu.end.y <= _dock.get_global_rect().position.y)
		_check_near("Above its tile", menu.get_center().x, _dock.tools_tile.get_global_rect().get_center().x, 1.0)
		_flyout.set_open(false)
		await _click_on(_dock.tools_tile)
		_check("A click opens it too", _flyout.is_open())
		await _key(KEY_ESCAPE)
		_check("Esc closes it and nothing else", not _flyout.is_open() and not _hud.is_pause_open())

		for spec: Array in [[KEY_3, "solder"], [KEY_M, "meter"], [KEY_O, "scope"]]:
			await _key(spec[0])
			_check_eq("Its key picks %s" % spec[1], _dock.get_shown_tool(), spec[1])
		await _key(KEY_O)
		await _key(KEY_3)

		# While it simulates, only the iron waits
		await _key(KEY_P)
		_check("P starts the simulation and puts the iron away", _workshop.is_simulating() and _dock.get_shown_tool() == "")
		await _click_on(_dock.tools_tile)
		_check_eq("Only Solder is locked", _flyout.get_tiles().map(func(tile: DockTile) -> bool: return tile.disabled), [true, false, false])
		await _key(KEY_3)
		_check("Its key does nothing", _inter.get_tool() == WorkbenchInteraction.Tool.SELECT and _dock.get_shown_tool() == "")
		await _click_on(_dock.meter_tile)
		_check("Meter works", _inter.is_multimeter_active())
		await _key(KEY_O)
		_check("Scope works", _inter.is_oscilloscope_active() and _panel.visible)
		await _key(KEY_P)
		_check("Stopped, Solder is back", not _workshop.is_simulating() and not _dock.solder_tile.disabled)

		_hud.open_controls()
		await _frames(5)
		var controls: ControlsPanel = _hud.get_controls_panel()
		for box: Node in controls.find_children("*", "PanelContainer", true, false):
			_check("%s: %s is on the screen" % [size, box.name], root.get_visible_rect().encloses((box as Control).get_global_rect()))
		for scroll: Node in controls.find_children("*", "ScrollContainer", true, false):
			var bar: VScrollBar = (scroll as ScrollContainer).get_v_scroll_bar()
			_check("%s: nothing to scroll" % size, bar.max_value <= bar.page)
		_hud.close_controls()


# ---------------------------------------------------------------------------
# The whole bench
# ---------------------------------------------------------------------------
func _test_lab_bench() -> void:
	for board_id: String in [UNO, NANO]:
		await _open_workshop()
		var lab: Dictionary = _build_lab(board_id)
		var board: ComponentInstance = lab["board"]
		var psu: ComponentInstance = lab["psu"]
		_probe_lab(lab)
		_simulate()
		_step(0.3)
		var label: String = board_id
		_check("%s runs from VIN" % label, _sim.is_board_powered(board.instance_id))
		_check_near("%s: 5V" % label, _volts(board, "5V", board, "GND"), 5.0, 0.001)
		_check_eq("%s: the supply regulates" % label, psu.get_psu_telemetry()["regulation_mode"], "CV")
		_check_near("%s: 9 V out" % label, psu.get_psu_telemetry()["actual_voltage_v"], 9.0, 0.02)
		_check_eq("%s: quiet" % label, [_sim.get_warnings(), _sim.get_damage_warnings(), _sim.has_short_circuit()], [[], [], false])
		_check("%s: the LED is lit" % label, _sim.get_led_state(lab["led"].instance_id)["lit"])
		_check("%s: all probes and the multimeter at once" % label, range(5).all(func(i: int) -> bool: return _scope.is_attached(i))
			and _inter.is_multimeter_active())
		_check_near("%s: multimeter reads the average" % label, _workshop.get_multimeter().get_value(), 5.0 * PWM_LEVEL / 255.0, 0.1)

		# CH1: the square
		var square: Dictionary = _scope.get_measurements(CH1)
		_check_near("%s: duty" % label, square["duty"], PWM_LEVEL / 255.0, 0.001)
		_check_near("%s: Hz" % label, square["hz"], PWM_HZ, 0.05)
		_check("%s: from 0 V to about 5 V: %s" % [label, square], square["min_v"] < 0.05 and square["max_v"] > 4.5)
		_panel.refresh()
		_check_eq("%s: duty in the window" % label, _panel.get_value_text("duty"), "%.1f %%" % (PWM_LEVEL / 2.55))

		# CH2: every point of the ripple against the exponentials of a steady period
		var view: Oscilloscope.View = _scope.get_view()
		var high_v: float = square["max_v"]
		var period_sec: float = 1.0 / PWM_HZ
		var high_sec: float = period_sec * PWM_LEVEL / 255.0
		var tau_sec: float = 10000.0 * 0.000001
		var top_v: float = high_v * (1.0 - exp(-high_sec / tau_sec)) / (1.0 - exp(-period_sec / tau_sec))
		var bottom_v: float = top_v * exp(-(period_sec - high_sec) / tau_sec)
		var worst_v: float = 0.0
		for i: int in 1000:
			var time_sec: float = view.start_sec + view.span_sec * (i + 0.5) / 1000.0
			var phase_sec: float = fposmod(time_sec - view.trigger_sec, period_sec)
			var exact_v: float = high_v + (bottom_v - high_v) * exp(-phase_sec / tau_sec)
			if phase_sec > high_sec:
				exact_v = top_v * exp(-(phase_sec - high_sec) / tau_sec)
			worst_v = maxf(worst_v, absf(view.lines[CH2].get_volts(time_sec) - exact_v))
		print("    %s: ripple %.3f V, at most %.4f V off" % [label, top_v - bottom_v, worst_v])
		_check("%s: the ripple is at most %.4f V off" % [label, worst_v], worst_v <= 0.05)

		# CH3 behind the diode, CH4 on the supply
		var behind: Dictionary = _scope.get_measurements(CH3)
		_check_near("%s: the diode pulses with the pin" % label, behind["hz"], PWM_HZ, 0.05)
		_check("%s: a diode drop lower: %s" % [label, behind], behind["max_v"] < high_v - 0.5 and behind["max_v"] > 2.0)
		_check_near("%s: CH4 is the supply" % label, _scope.get_measurements(CH4)["avg_v"], psu.get_psu_telemetry()["actual_voltage_v"], 0.02)
		_check_near("%s: flat" % label, _scope.get_measurements(CH4)["vpp_v"], 0.0, 0.01)

		# Cursors
		_scope.set_time_cursors(true)
		_scope.set_volt_cursors(true)
		_scope.set_cursor_sec(Oscilloscope.Cursor.T1, 0.0)
		_scope.set_cursor_sec(Oscilloscope.Cursor.T2, period_sec)
		_scope.set_cursor_v(Oscilloscope.Cursor.V1, 5.0)
		_scope.set_cursor_v(Oscilloscope.Cursor.V2, 0.0)
		var cursors: Dictionary = _scope.get_cursor_values()
		_check_near("ΔT", cursors["dt_sec"], period_sec, 0.000000001)
		_check_near("1/ΔT", cursors["hz"], PWM_HZ, 0.001)
		_check_near("ΔV", cursors["dv_v"], -5.0, 0.000001)

		# CH1 − CH2
		_scope.set_math(true)
		_step(0.05)
		view = _scope.get_view()
		var difference: ScopeTracer.Line = view.get_line(Oscilloscope.MATH)
		var math_worst_v: float = 0.0
		for i: int in 500:
			var time_sec: float = view.start_sec + view.span_sec * (i + 0.37) / 500.0
			math_worst_v = maxf(math_worst_v, absf(
				difference.get_volts(time_sec) - (view.lines[CH1].get_volts(time_sec) - view.lines[CH2].get_volts(time_sec))
			))
		_check("Math is CH1 − CH2, at most %.6f V off" % math_worst_v, math_worst_v < 0.001)
		var math: Dictionary = _scope.get_math_measurements()
		_check("Math goes both ways: %s" % math, math["min_v"] < -1.0 and math["max_v"] > 1.0)

		# Triggers
		_scope.set_trigger_mode(Oscilloscope.SINGLE)
		_step(0.1)
		_check("single stops at an edge", not _scope.is_running() and _scope.is_stopped_by_trigger())
		_check_eq("Its status", _scope.get_status_text(), "STOPPED (TRIG)")
		_scope.set_trigger_mode(Oscilloscope.NORMAL)
		_scope.set_running(true)
		_step(0.1)
		_check_eq("normal triggers", _scope.get_status_text(), "TRIG'D")
		var held_sec: float = _scope.get_view().trigger_sec
		_scope.set_trigger_level_v(20.0)
		_step(0.5)
		_check_near("normal keeps the last picture without an edge", _scope.get_view().trigger_sec, held_sec, 0.01)
		_scope.set_trigger_mode(Oscilloscope.AUTO)
		_step(0.5)
		_check_eq("auto runs freely", _scope.get_status_text(), "AUTO")
		_scope.set_trigger_level_v(2.5)
		_step(0.2)
		_check_eq("auto triggers again", _scope.get_status_text(), "TRIG'D")

		# A bus lane for a decoder
		_scope.set_running(false)
		view = _scope.get_view()
		var decoder := MockDecoder.new()
		for spec: Array in [[0.0, "S", ScopeBusDecoder.Kind.START], [1.0, "0xA5", ScopeBusDecoder.Kind.DATA]]:
			var from_sec: float = view.trigger_sec + float(spec[0]) * 0.001
			decoder.frames.append(ScopeBusDecoder.ScopeBusAnnotation.create(from_sec, from_sec + 0.0005, "TEST", spec[1], spec[2], true))
		var screen: OscilloscopeScreen = _panel.get_screen()
		await _frames()
		var plain: Vector2 = screen.size
		_scope.add_bus_decoder(decoder)
		await _frames(5)
		_check_eq("Pills", screen.get_bus_pills().map(func(pill: OscilloscopeScreen.BusPill) -> String: return pill.annotation.label), ["S", "0xA5"])
		_check_eq("In a lane below the grid", screen.size, plain + Vector2(0.0, OscilloscopeScreen.LANE_PX))
		_scope.remove_bus_decoder(decoder)
		await _frames()
		_check_eq("Gone with its decoder", [screen.get_bus_pills().size(), screen.size], [0, plain])


# ---------------------------------------------------------------------------
# CV and CC
# ---------------------------------------------------------------------------
func _test_foldback_and_overload() -> void:
	await _open_workshop()
	var psu: ComponentInstance = _put(PSU, -100.0, 0.0)
	var led: ComponentInstance = _put(LED, 0.0, 0.0)
	_inter.set_component_value(psu, V, 5.0)
	_inter.set_component_value(psu, I, 0.02)
	_wire(psu, "POS", led, "A")
	_wire(led, "K", psu, "NEG")
	_simulate()
	var now: Dictionary = psu.get_psu_telemetry()
	_check_eq("Folds back to CC", now["regulation_mode"], "CC")
	_check_near("20 mA", now["actual_current_a"], 0.02, 0.000001)
	_check("The voltage drops to the LED's", now["actual_voltage_v"] > 1.8 and now["actual_voltage_v"] < 2.2)
	var shown: Dictionary = psu.get_psu_display_state()
	_check_eq("Display", [shown["is_on"], shown["mode"], shown["current"], shown["setpoint"]], [true, "CC", "0.020 A", "SET 5.0V / 0.02A"])
	# A settled circuit is stepped in big leaps. The scope still gets one sample per millisecond.
	var scope: Oscilloscope = _scope
	_inter.toggle_oscilloscope()
	scope.attach_probe(CH1, led, "A")
	_inter.cancel_oscilloscope_step()
	_step(1.0)
	_check_near("Settled DC: one second of samples", scope.get_sample_count(), 1000.0, 2.0)
	_check_near("At the LED's voltage", scope.get_measurements(CH1)["avg_v"], psu.get_psu_telemetry()["actual_voltage_v"], 0.005)
	_inter.close_oscilloscope()
	_step(20.0)
	_check("Lit, and no smoke after 20 s", _sim.get_led_state(led.instance_id)["lit"] and not _sim.is_burned_out(led.instance_id)
		and _sim.get_damage_warnings().is_empty())
	_inter.set_component_value(psu, V, 1.0)
	_check_eq("A low voltage is CV again", psu.get_psu_telemetry()["regulation_mode"], "CV")
	_inter.set_component_value(psu, V, 5.0)
	_check_eq("And back to CC", psu.get_psu_telemetry()["regulation_mode"], "CC")
	_inter.set_component_value(psu, I, 0.5)
	_check("500 mA flow", psu.get_psu_telemetry()["actual_current_a"] > 0.1)
	var saw_smoke: bool = false
	for i: int in 300:
		_step(0.01)
		saw_smoke = saw_smoke or (not _sim.is_burned_out(led.instance_id) and not _sim.get_damage_warnings().is_empty())
		if _sim.is_burned_out(led.instance_id):
			break
	_check("Smoke, then burned out", saw_smoke and _sim.is_burned_out(led.instance_id))
	_check_eq("Open again: CV", psu.get_psu_telemetry()["regulation_mode"], "CV")
	_check_near("No current", psu.get_psu_telemetry()["actual_current_a"], 0.0, 0.000001)


func _test_out_button_and_enclosure() -> void:
	for size: Vector2i in SIZES:
		await _open_workshop(size)
		var psu: ComponentInstance = _put(PSU, 0.0, 0.0)
		var ohm: ComponentInstance = _put(SMALL_RESISTOR, 0.0, 80.0)
		_wire(psu, "POS", ohm, "LEAD_A")
		_wire(ohm, "LEAD_B", psu, "NEG")
		_simulate()
		var rig := _workshop.get_camera_rig() as CameraRig
		rig.set_process(false)
		var camera: Camera3D = rig.get_camera()
		var button: Node3D = psu.find_child("OutputButton", true, false)
		camera.global_position = psu.global_transform * Units.mm_vec(Vector3(-20, 120, 220))
		camera.look_at(psu.global_transform * Units.mm_v3(-15.0, 20.0, 15.0))
		await physics_frame
		await _frames()
		await _click(camera.unproject_position(button.global_position))
		_check_eq("%s: OUT switches off" % size, psu.get_psu_display_state()["mode"], "OFF")
		await _click(camera.unproject_position(button.global_position))
		_check_eq("%s: and on" % size, psu.get_psu_display_state()["mode"], "CV")

	await _open_workshop()
	_check("A perfboard", _put(PERFBOARD, 0.0, 0.0) != null)
	var registry := ComponentRegistry.new()
	registry.load_from_directory()
	var before: EnclosureLayout = EnclosureLayout.solve(_workshop._get_enclosure_project(), registry, EnclosureParams.new())
	var bench: ComponentInstance = _put(PSU, 85.0, 0.0)
	_wire(bench, "POS", _inter.get_placed_components()[0], "A1")
	var after: EnclosureLayout = EnclosureLayout.solve(_workshop._get_enclosure_project(), registry, EnclosureParams.new())
	_check("Solved", after.cavity_size_mm.x > 50.0)
	_check_eq("The supply does not change the box",
		[after.outer_size_mm, after.cavity_size_mm, after.board_pos_mm, after.cutouts, after.warnings],
		[before.outer_size_mm, before.cavity_size_mm, before.board_pos_mm, before.cutouts, before.warnings])


# ---------------------------------------------------------------------------
# Older projects
# ---------------------------------------------------------------------------
func _test_examples() -> void:
	var examples: PackedStringArray = []
	for file: String in DirAccess.get_files_at(ProjectSerializer.EXAMPLES_DIR):
		if file.ends_with(ProjectSerializer.FILE_EXTENSION):
			examples.append(ProjectSerializer.EXAMPLES_DIR.path_join(file))
	_check_eq("20 examples", examples.size(), 20)
	await _open_workshop()
	var autosave: AutosaveManager = _workshop.get_autosave()
	var files: PackedStringArray = DirAccess.get_files_at(_work_dir)
	var serial: PackedStringArray = []
	_workshop._mcu.serial_text.connect(func(text: String) -> void: serial.append(text))
	# Something on the scope, which the first example has to take off
	var part: ComponentInstance = _put(UNO, 0.0, 0.0)
	_inter.toggle_oscilloscope()
	_scope.attach_probe(CH1, part, "D13")
	for path: String in examples:
		var tag: String = path.get_file().get_slice(".", 0)
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		var has_saved_scope: bool = tag.begins_with("15_") or tag.begins_with("16_") or tag.begins_with("18_")
		if not has_saved_scope:
			_check("%s has no scope block" % tag, not FileAccess.get_file_as_string(path).contains("\"oscilloscope\""))
		var opened: Dictionary = _workshop.open_project(path)
		_check("%s opens: %s" % [tag, opened.get("error", "")], opened["ok"])
		if not has_saved_scope:
			_check("%s: the scope is clear" % tag, _scope.to_dict().is_empty()
				and range(5).all(func(i: int) -> bool: return not _scope.is_attached(i)))
		else:
			_check("%s: saved oscilloscope probes restored" % tag, not _scope.to_dict().is_empty())
		serial.clear()
		_simulate()
		_step(2.0)
		var parts: Array[ComponentInstance] = _inter.get_placed_components()
		_check("%s: parts" % tag, not parts.is_empty())
		_check_eq("%s: no warnings" % tag, [_sim.get_warnings(), _sim.get_damage_warnings(), _sim.get_ground_warnings()], [[], [], []])
		_check("%s: no short circuit, no sketch error" % tag, not _sim.has_short_circuit() and not "".join(serial).contains("[ERROR]"))
		# Look around with the scope
		if not _scope.is_open():
			_inter.toggle_oscilloscope()
		var probed: int = 0
		for found: ComponentInstance in parts:
			for pin: Dictionary in found.component_data.pins:
				if probed < Oscilloscope.PROBE_COUNT and found.has_pin(pin["id"]):
					probed += int(_scope.attach_probe(probed, found, pin["id"]))
		_check_eq("%s: probes" % tag, probed, Oscilloscope.PROBE_COUNT)
		_inter.cancel_oscilloscope_step()
		_scope.set_time_per_div_sec(0.001)
		_scope.set_math(true)
		_scope.set_time_cursors(true)
		_scope.auto_scale()
		_step(0.1)
		await _frames()
		_simulate(false)
		autosave._process(AutosaveManager.DELAY_SEC + 0.1)
		_check("%s: looking is no change" % tag, not autosave.has_unsaved_changes() and autosave.get_project_path() == path)
		_check("%s: the file is as it was" % tag, FileAccess.get_file_as_bytes(path) == bytes)
		_check_eq("%s: no copy" % tag, DirAccess.get_files_at(_work_dir), files)


# ---------------------------------------------------------------------------
# Project files
# ---------------------------------------------------------------------------
func _test_round_trip() -> void:
	await _open_workshop()
	var lab: Dictionary = _build_lab()
	_probe_lab(lab)
	var psu: ComponentInstance = lab["psu"]
	_inter.set_component_value(psu, V, 7.25)
	_inter.set_component_value(psu, I, 0.125)
	_inter.set_component_value(psu, OUT, 0.0)
	_scope.set_volts_per_div(CH2, 1.0)
	_scope.set_offset_div(CH3, -2.0)
	_scope.set_coupling(CH4, Oscilloscope.AC)
	_scope.set_trigger_source(CH2)
	_scope.set_trigger_edge(Oscilloscope.FALLING)
	_scope.set_trigger_mode(Oscilloscope.NORMAL)
	_scope.set_math(true)
	var block: Dictionary = _scope.to_dict()
	var settings: Dictionary = psu.get_behavior().get_snapshot()
	var saved: Dictionary = _workshop.save_project("lab", _work_dir)
	_check("Saved", saved["ok"])
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(saved["path"]))
	_check_eq("schema_version 1", int(data["schema_version"]), 1)
	_check_eq("All probes", data["oscilloscope"]["probes"].keys(), Oscilloscope.PROBE_NAMES)
	var parts: int = _inter.get_placed_components().size()
	var wires: int = _wires.get_wires().size()
	await _open_workshop(SIZES[0], saved["path"])
	_check_eq("Parts and wires", [_inter.get_placed_components().size(), _wires.get_wires().size()], [parts, wires])
	psu = _inter.get_placed_components()[0]
	_check_eq("Supply settings", psu.get_behavior().get_snapshot(), settings)
	_check_eq("Scope bindings and settings", _scope.to_dict(), block)
	var again: Dictionary = _workshop.save_project("lab_again", _work_dir)
	var second: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(again["path"]))
	for key: String in ["components", "wires", "oscilloscope"]:
		_check_eq("Saved again, the same %s" % key, second[key], data[key])
	_inter.set_component_value(psu, OUT, 1.0)
	_simulate()
	_step(0.1)
	_check_near("It runs from the loaded settings", psu.get_psu_telemetry()["actual_voltage_v"], 7.25, 0.02)


# ---------------------------------------------------------------------------
# Speed
# ---------------------------------------------------------------------------
static func _get_pace_usec() -> int:
	var from: int = Time.get_ticks_usec()
	var sum: int = 0
	for i: int in 2000:
		sum += i
	return Time.get_ticks_usec() - from


static func _get_median(values: Array) -> float:
	values.sort()
	return values[values.size() / 2]


## Median of a whole frame of the bench, in µs at full speed of the processor.
func _measure_frame(frames: int, is_scope_shown: bool) -> float:
	var frame_usec: Array = []
	var pace: Array = []
	var screen: OscilloscopeScreen = _panel.get_screen()
	for frame: int in frames:
		var from: int = Time.get_ticks_usec()
		# What the app does in one frame: sketch, circuit, recording and the parts that show it
		_workshop._process(1.0 / 60.0)
		if is_scope_shown:
			screen.show_scope(_scope, "")
			for line: int in Oscilloscope.CHANNEL_COUNT + 1:
				screen.get_lines(line)
			if frame % 6 == 0:
				_panel._refresh_numbers()
		frame_usec.append(Time.get_ticks_usec() - from)
		pace.append(_get_pace_usec())
	return _get_median(frame_usec) / maxf(_get_median(pace) / FULL_PACE_USEC, 1.0)


func _test_cost() -> void:
	await _open_workshop()
	var lab: Dictionary = _build_lab()
	_panel.set_process(false)
	_simulate()
	_step(0.3)
	var without_usec: float = _measure_frame(120, false)
	_probe_lab(lab)
	_scope.set_math(true)
	_scope.set_time_cursors(true)
	_step(0.3)
	for sec_per_div: float in [0.0005, 0.005, 0.1]:
		_scope.set_time_per_div_sec(sec_per_div)
		_step(maxf(sec_per_div * 12.0, 0.3))
		var usec: float = INF
		for turn: int in 5:
			usec = minf(usec, _measure_frame(60, true))
		print("    %s/div: %.2f ms per frame with four channels, %.2f ms without the scope" % [
			OscilloscopePanel.format_time(sec_per_div), usec / 1000.0, without_usec / 1000.0])
		_check("%s/div: %.0f µs per frame" % [OscilloscopePanel.format_time(sec_per_div), usec], usec < FRAME_BUDGET_USEC)
	var nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for i: int in 300:
		_workshop._process(1.0 / 60.0)
	await _frames()
	_check("Nodes do not pile up", int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) <= nodes)
