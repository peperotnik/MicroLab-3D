extends SceneTree
## MNA solver & thermals, end to end: RC curves against the formula, batteries in series, semiconductors and the
## relay, parts that burn out, the warning about a missing common GND, the speed of a full bench, all examples and
## saves of older releases.
## Run: godot --headless --path . --script res://tests/test_mna_solver_and_thermals.gd
## Exit code 0 = all passed, 1 = failure.

const SAVES: String = "res://tests/fixtures/saves/"
const VERSION: String = "0.9.8"
const SUPPLY: String = "power_supply_5v"
const BATTERY: String = "battery_9v"
const CELL: String = "battery_aa_1v5"
const RESISTOR: String = "resistor_220"
const LED: String = "led_5mm_red"
const ELECTROLYTIC: String = "capacitor_electrolytic"
const CERAMIC: String = "capacitor_ceramic"
const DIODE: String = "diode_1n4007"
const NPN: String = "transistor_npn_2n2222"
const MOSFET: String = "mosfet_n_irlz44n"
const RELAY: String = "relay_5v_spdt"
const OLED: String = "oled_ssd1306_096"
const SONAR: String = "sensor_hcsr04"
const WROOM: String = "esp32_wroom_32"
const NANO: String = "arduino_nano"
const BREADBOARD: String = "breadboard_830"
const PERFBOARD: String = "perfboard_50x70"
const NEW_PARTS: PackedStringArray = [CELL, ELECTROLYTIC, CERAMIC, DIODE, NPN, MOSFET, RELAY]
const FRAME_SEC: float = 1.0 / 60.0

var _failures: int = 0
var _checks: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if not _ran:
		_ran = true
		_run_all()
	return false


func _run_all() -> void:
	_test_release()
	_test_every_part()
	# RC
	_test_rc_charge_and_discharge()
	_test_fast_rc()
	_test_pwm_through_rc()
	# Batteries
	_test_cells_in_series()
	_test_cells_power_a_nano()
	# Semiconductors and the relay
	_test_diode()
	_test_npn_switches_a_battery_load()
	_test_mosfet_switches_four_coils()
	_test_relay_on_a_breadboard()
	# Heat
	_test_burnouts()
	# GND
	_test_common_ground()
	# Speed
	_test_full_bench_speed()
	# Projects
	_test_examples()
	_test_old_saves()

	for i: int in 3:
		await process_frame
	_check_eq("No orphan nodes remain", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	if _failures == 0:
		print("=== MNA Solver & Thermal Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== MNA Solver & Thermal Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
class Bench:
	extends RefCounted
	var root: Node3D
	var inter: WorkbenchInteraction
	var wm: WireManager
	var sim: CircuitSimulator
	var mcu: McuSimulation
	var meter: Multimeter
	var _next: int = 0

	func add(component_id: String, code: String = "") -> ComponentInstance:
		var comp: ComponentInstance = inter.place_component_at_mm(
			component_id, -480.0 + 90.0 * (_next % 11), -150.0 + 60.0 * floorf(_next / 11.0), 0
		)
		_next += 1
		if not code.is_empty():
			comp.set_firmware_code(code)
		return comp

	func add_ohm(ohm: float) -> ComponentInstance:
		var comp: ComponentInstance = add("resistor_220")
		inter.set_component_value(comp, ResistorBehavior.RESISTANCE, ohm)
		return comp

	func add_farad(component_id: String, farad: float) -> ComponentInstance:
		var comp: ComponentInstance = add(component_id)
		inter.set_component_value(comp, CapacitorBehavior.CAPACITANCE, farad)
		return comp

	func wire(a: ComponentInstance, pin_a: String, b: ComponentInstance, pin_b: String) -> WireInstance:
		var added: WireInstance = wm.add_wire(a, pin_a, b, pin_b)
		if added == null:
			push_error("No wire from %s:%s to %s:%s: %s" % [a.instance_id, pin_a, b.instance_id, pin_b, wm.get_last_error()])
		return added

	func run(on: bool = true) -> void:
		root.call("set_simulation_running", on)

	## Sketches and circuit together, as in a frame of the game.
	func step(sec: float) -> void:
		root.call("step_mcu_simulation", sec)

	func steps(sec: float, frame_sec: float = FRAME_SEC) -> void:
		for i: int in roundi(sec / frame_sec):
			step(frame_sec)

	## Drives a pin as a sketch would.
	func drive(board: ComponentInstance, pin_id: String, value: int, pwm: int = -1) -> void:
		sim.set_mcu_state(board.instance_id, { pin_id: { "mode": McuRuntime.MODE_OUTPUT, "value": value, "pwm": pwm } })
		sim.evaluate_mcu_pins()
		root.call("_apply_simulation_feedback")

	func volts(comp: ComponentInstance, pin_id: String) -> float:
		return sim.get_voltage_by_key(CircuitGraph.make_pin_key(comp.instance_id, pin_id))

	func across(red: ComponentInstance, red_pin: String, black: ComponentInstance, black_pin: String) -> float:
		return sim.get_voltage_by_key(
			CircuitGraph.make_pin_key(red.instance_id, red_pin), CircuitGraph.make_pin_key(black.instance_id, black_pin)
		)

	func measure(red: ComponentInstance, red_pin: String, black: ComponentInstance, black_pin: String) -> String:
		meter.set_active(true)
		meter.set_mode(Multimeter.MeterMode.VOLTAGE)
		meter.clear_probes()
		meter.place_probe(red, red_pin)
		meter.place_probe(black, black_pin)
		return meter.get_reading_text()

	func charge_v(capacitor: ComponentInstance) -> float:
		return sim.get_capacitor_state(capacitor.instance_id).get("voltage_v", NAN)

	func led_a(led: ComponentInstance) -> float:
		return sim.get_led_state(led.instance_id).get("current_a", 0.0)

	func is_dead(comp: ComponentInstance, pin_id: String = "") -> bool:
		return sim.is_burned_out(comp.instance_id, pin_id)

	func is_quiet() -> bool:
		return sim.get_warnings().is_empty()

	func hud() -> WorkshopHUD:
		return root.call("get_hud")

	func serial() -> String:
		return hud().get_code_editor_panel().get_serial_text()

	## Mounts a new part by hand, with a pin over a hole. Null when it does not fit.
	func mount(component_id: String, pin_id: String, board: ComponentInstance, hole: String) -> ComponentInstance:
		inter.start_placement(component_id)
		var offset: Vector2 = inter.get_ghost_component().component_data.get_mount_offset_mm(pin_id)
		var hole_mm: Vector2 = PinMounting.get_hole_mm(board, hole)
		inter._update_ghost_to_mm(board.get_position_mm() + Vector3(hole_mm.x - offset.x, 0.0, hole_mm.y - offset.y), true)
		var part: ComponentInstance = inter.confirm_placement()
		inter.cancel_placement()
		return part

	func of_type(component_id: String) -> Array[ComponentInstance]:
		var found: Array[ComponentInstance] = []
		for comp: ComponentInstance in inter.get_placed_components():
			if comp.component_data.id == component_id:
				found.append(comp)
		return found

	func close() -> void:
		root.get_parent().remove_child(root)
		root.free()


func _open_bench() -> Bench:
	var b := Bench.new()
	b.root = (load("res://scenes/workshop/workshop.tscn") as PackedScene).instantiate() as Node3D
	get_root().add_child(b.root)
	# Time only passes in step()
	b.root.set_process(false)
	b.inter = b.root.call("get_interaction")
	b.wm = b.root.call("get_wire_manager")
	b.sim = b.root.call("get_simulator")
	b.mcu = b.root.call("get_mcu_simulation")
	b.meter = b.root.call("get_multimeter")
	return b


func _registry() -> ComponentRegistry:
	var registry := ComponentRegistry.new()
	registry.load_from_directory()
	return registry


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("  FAIL: %s" % label)


func _check_eq(label: String, actual: Variant, expected: Variant) -> void:
	_check("%s: %s, expected %s" % [label, actual, expected], actual == expected)


func _check_f(label: String, actual: float, expected: float, tolerance: float) -> void:
	_check("%s: %s, expected %s" % [label, actual, expected], absf(actual - expected) <= tolerance)


## Within 3 % of what the formula says.
func _check_curve(label: String, actual: float, ideal: float) -> void:
	_check_f(label, actual, ideal, ideal * 0.03)


## Within 3 % of the formula and of the value in the table.
func _check_golden(label: String, actual: float, table_v: float, ideal_v: float) -> void:
	_check_curve(label, actual, table_v)
	_check_curve(label + " (formula)", actual, ideal_v)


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
	get_root().add_child(menu)
	_check_eq("In the menu", (menu.find_child("Version", true, false) as Label).text, "v" + VERSION)
	get_root().remove_child(menu)
	menu.free()


## All parts on one bench, with the simulation on.
func _test_every_part() -> void:
	var registry: ComponentRegistry = _registry()
	_check_eq("No errors in the parts", registry.get_errors(), PackedStringArray())
	_check_eq("48 parts", registry.get_count(), 48)
	var b: Bench = _open_bench()
	var placed: int = 0
	for data: ComponentData in registry.get_all():
		var part: ComponentInstance = b.add(data.id)
		placed += int(part != null)
		_check(data.id + " has a body", part != null and not part.find_children("*", "MeshInstance3D", true, false).is_empty())
	_check_eq("All placed", placed, 48)
	b.run()
	b.steps(0.5)
	_check("Loose parts warn of nothing: %s" % [b.sim.get_warnings()], b.is_quiet())
	b.close()


# ---------------------------------------------------------------------------
# RC
# ---------------------------------------------------------------------------
func _test_rc_charge_and_discharge() -> void:
	var b: Bench = _open_bench()
	var supply: ComponentInstance = b.add(SUPPLY)
	var resistor: ComponentInstance = b.add_ohm(10000.0)
	var can: ComponentInstance = b.add_farad(ELECTROLYTIC, 100e-6)
	var feed: WireInstance = b.wire(supply, "5V", resistor, "LEAD_A")
	b.wire(resistor, "LEAD_B", can, "POS")
	b.wire(can, "NEG", supply, "GND")
	b.run()
	_check_f("Empty at the start", b.charge_v(can), 0.0, 1e-9)
	var table: Dictionary = { 500: 1.967, 1000: 3.161, 2000: 4.323 }
	var shown: PackedStringArray = []
	for ms: int in range(1, 5001):
		b.sim.step_circuit(0.001)
		if table.has(ms):
			var tau: float = ms / 1000.0
			_check_golden("Charging, %.1f tau" % tau, b.charge_v(can), table[ms], 5.0 * (1.0 - exp(-tau)))
			shown.append("%.1f tau %.4f V" % [tau, b.charge_v(can)])
	shown.append("5.0 tau %.4f V" % b.charge_v(can))
	_check("Full after 5 tau: %s" % b.charge_v(can), b.charge_v(can) > 4.95 and b.charge_v(can) < 5.0)
	print("  RC 10 kOhm + 100 uF, charging: " + ", ".join(shown))

	# Charged all the way, then the resistor goes to GND instead of 5 V
	b.sim.step_circuit(10.0)
	b.wm.remove_wire(feed)
	b.wire(resistor, "LEAD_A", supply, "GND")
	b.root.call("_evaluate_circuit")
	_check_f("The charge stays while the wires change", b.charge_v(can), 5.0, 0.001)
	table = { 1000: 1.839, 3000: 0.249 }
	shown.clear()
	for ms: int in range(1, 3001):
		b.sim.step_circuit(0.001)
		if table.has(ms):
			var tau: float = ms / 1000.0
			_check_golden("Discharging, %.1f tau" % tau, b.charge_v(can), table[ms], 5.0 * exp(-tau))
			shown.append("%.1f tau %.4f V" % [tau, b.charge_v(can)])
	print("  RC 10 kOhm + 100 uF, discharging: " + ", ".join(shown))
	_check_eq("Never failed to converge", b.sim.get_solver_stats()["failed"], 0)
	b.close()


## tau = 10 ms, only ten time steps: still within 3 %.
func _test_fast_rc() -> void:
	var b: Bench = _open_bench()
	var supply: ComponentInstance = b.add(SUPPLY)
	var resistor: ComponentInstance = b.add_ohm(1000.0)
	var can: ComponentInstance = b.add_farad(ELECTROLYTIC, 10e-6)
	b.wire(supply, "5V", resistor, "LEAD_A")
	b.wire(resistor, "LEAD_B", can, "POS")
	b.wire(can, "NEG", supply, "GND")
	b.run()
	var last_v: float = 0.0
	for ms: int in range(1, 101):
		b.sim.step_circuit(0.001)
		var volts: float = b.charge_v(can)
		_check("Rises without ringing at %d ms" % ms, volts >= last_v - 1e-9 and volts <= 5.0 + 1e-9)
		last_v = volts
		if ms == 10:
			_check_curve("1 kOhm + 10 uF after 10 ms", volts, 5.0 * (1.0 - exp(-1.0)))
			print("  RC 1 kOhm + 10 uF after 1 tau: %.4f V (formula %.4f V)" % [volts, 5.0 * (1.0 - exp(-1.0))])
	_check_f("Full", last_v, 5.0, 0.01)
	b.close()


## A PWM pin behind a low-pass filter gives its average, and the same one at any frame rate.
func _test_pwm_through_rc() -> void:
	var goal_v: float = 3.3 * 127.0 / 255.0
	var results: Array[float] = []
	for frame_sec: float in [0.001, 1.0 / 144.0, FRAME_SEC, 0.05]:
		var b: Bench = _open_bench()
		var board: ComponentInstance = b.add(WROOM, "void setup() { analogWrite(25, 127); }\nvoid loop() { delay(100); }")
		var resistor: ComponentInstance = b.add_ohm(1000.0)
		var can: ComponentInstance = b.add_farad(ELECTROLYTIC, 10e-6)
		b.wire(board, "GPIO25", resistor, "LEAD_A")
		b.wire(resistor, "LEAD_B", can, "POS")
		b.wire(can, "NEG", board, "GND_1")
		b.run()
		var last_v: float = 0.0
		var is_smooth: bool = true
		for i: int in roundi(0.3 / frame_sec):
			b.step(frame_sec)
			is_smooth = is_smooth and b.charge_v(can) >= last_v - 1e-9 and b.charge_v(can) <= goal_v + 0.001
			last_v = b.charge_v(can)
		_check("No ripple and no alias with %.4f s frames" % frame_sec, is_smooth)
		_check_f("The average, %.4f s frames" % frame_sec, last_v, goal_v, 0.001)
		results.append(last_v)
		b.close()
	for volts: float in results:
		_check_f("The same at every frame rate", volts, results[0], 1e-6)
	print("  PWM 127/255 of 3.3 V through 1 kOhm + 10 uF: %.4f V (average %.4f V)" % [results[0], goal_v])


# ---------------------------------------------------------------------------
# Batteries
# ---------------------------------------------------------------------------
func _add_stack(b: Bench, count: int) -> Array[ComponentInstance]:
	var cells: Array[ComponentInstance] = []
	for i: int in count:
		cells.append(b.add(CELL))
		if i > 0:
			b.wire(cells[i - 1], "POS", cells[i], "NEG")
	return cells


func _test_cells_in_series() -> void:
	for spec: Array in [[2, "3.00 V"], [3, "4.50 V"]]:
		var b: Bench = _open_bench()
		var cells: Array[ComponentInstance] = _add_stack(b, spec[0])
		b.run()
		_check_eq("%d x AA" % spec[0], b.measure(cells[-1], "POS", cells[0], "NEG"), spec[1])
		_check_eq("%d x AA, probes swapped" % spec[0], b.measure(cells[0], "NEG", cells[-1], "POS"), "-" + spec[1])
		_check("A floating stack warns of nothing", b.is_quiet())
		b.close()
	# The second cell the wrong way round: POS to POS
	var b: Bench = _open_bench()
	var cells: Array[ComponentInstance] = [b.add(CELL), b.add(CELL)]
	b.wire(cells[0], "POS", cells[1], "POS")
	b.run()
	_check_eq("A reversed cell cancels the other", b.measure(cells[1], "NEG", cells[0], "NEG"), "0.00 V")
	_check("That is no short: %s" % [b.sim.get_warnings()], not b.sim.has_short_circuit() and b.is_quiet())
	b.close()
	# A loop of its own, with a load, measured across the parts
	b = _open_bench()
	cells = _add_stack(b, 3)
	var top: ComponentInstance = b.add_ohm(1000.0)
	var bottom: ComponentInstance = b.add_ohm(2000.0)
	var lone: ComponentInstance = b.add(RESISTOR)
	b.wire(cells[-1], "POS", top, "LEAD_A")
	b.wire(top, "LEAD_B", bottom, "LEAD_A")
	b.wire(bottom, "LEAD_B", cells[0], "NEG")
	b.run()
	_check_eq("Across the upper resistor", b.measure(top, "LEAD_A", top, "LEAD_B"), "1.50 V")
	_check_eq("Across the lower one", b.measure(bottom, "LEAD_A", bottom, "LEAD_B"), "3.00 V")
	_check_eq("Against something outside the loop", b.measure(top, "LEAD_A", lone, "LEAD_A"), Multimeter.TEXT_NO_READING)
	b.close()


func _test_cells_power_a_nano() -> void:
	var b: Bench = _open_bench()
	var cells: Array[ComponentInstance] = _add_stack(b, 5)
	var nano: ComponentInstance = b.add(NANO, "void setup() { Serial.begin(9600); Serial.println(\"cells\"); }\nvoid loop() { delay(100); }")
	b.inter.set_component_value(nano, McuBoardBehavior.USB_POWER, 0.0)
	b.wire(cells[-1], "POS", nano, "VIN")
	b.wire(cells[0], "NEG", nano, "GND")
	b.run()
	b.steps(0.5)
	_check("5 x AA power the Nano", b.sim.is_board_powered(nano.instance_id) and b.mcu.is_board_running(nano.instance_id))
	_check("Its sketch prints", b.serial().contains("cells"))
	_check_f("7.5 V on VIN", b.across(nano, "VIN", nano, "GND"), 7.5, 0.05)
	_check_f("5 V rail", b.across(nano, "5V", nano, "GND"), 5.0, 0.01)
	_check("Nothing to warn of: %s" % [b.sim.get_warnings()], b.is_quiet())
	b.close()


# ---------------------------------------------------------------------------
# Semiconductors and the relay
# ---------------------------------------------------------------------------
func _test_diode() -> void:
	for is_forward: bool in [true, false]:
		var b: Bench = _open_bench()
		var supply: ComponentInstance = b.add(SUPPLY)
		var diode: ComponentInstance = b.add(DIODE)
		var load_ohm: ComponentInstance = b.add_ohm(1000.0)
		b.wire(supply, "5V", diode, "ANODE" if is_forward else "CATHODE")
		b.wire(diode, "CATHODE" if is_forward else "ANODE", load_ohm, "LEAD_A")
		b.wire(load_ohm, "LEAD_B", supply, "GND")
		b.run()
		var load_v: float = b.across(load_ohm, "LEAD_A", load_ohm, "LEAD_B")
		if is_forward:
			_check("Forward it drops %.3f V" % (5.0 - load_v), 5.0 - load_v > 0.6 and 5.0 - load_v < 0.75)
		else:
			_check("Backwards it blocks: %s V on the load" % load_v, absf(load_v) < 0.01)
		b.close()
	# A rectifier: the capacitor keeps what came through the diode
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(WROOM)
	var diode: ComponentInstance = b.add(DIODE)
	var can: ComponentInstance = b.add_farad(ELECTROLYTIC, 100e-6)
	b.wire(board, "GPIO25", diode, "ANODE")
	b.wire(diode, "CATHODE", can, "POS")
	b.wire(can, "NEG", board, "GND_1")
	b.run()
	b.drive(board, "GPIO25", 1)
	b.sim.step_circuit(0.2)
	var peak_v: float = b.charge_v(can)
	_check("Charged through the diode to %s V" % peak_v, peak_v > 2.4 and peak_v < 3.3)
	b.drive(board, "GPIO25", 0)
	b.sim.step_circuit(1.0)
	_check("Kept when the pin is low: %s V" % b.charge_v(can), b.charge_v(can) > peak_v - 0.02)
	b.close()


func _test_npn_switches_a_battery_load() -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(NANO)
	var battery: ComponentInstance = b.add(BATTERY)
	var load_ohm: ComponentInstance = b.add_ohm(470.0)
	var led: ComponentInstance = b.add(LED)
	var npn: ComponentInstance = b.add(NPN)
	var base: ComponentInstance = b.add_ohm(1000.0)
	b.wire(battery, "+9V", load_ohm, "LEAD_A")
	b.wire(load_ohm, "LEAD_B", led, "A")
	b.wire(led, "K", npn, "C")
	b.wire(npn, "E", battery, "GND")
	b.wire(board, "D8", base, "LEAD_A")
	b.wire(base, "LEAD_B", npn, "B")
	b.wire(board, "GND", battery, "GND")
	b.run()
	b.drive(board, "D8", 0)
	_check("Low: off", not led.is_led_lit() and b.led_a(led) < 1e-6)
	b.drive(board, "D8", 1)
	b.step(0.5)
	_check("High: the 9 V load is on", led.is_led_lit() and b.led_a(led) > 0.012)
	_check("Saturated: %s V" % b.across(npn, "C", npn, "E"), b.across(npn, "C", npn, "E") < 0.3)
	_check("Quiet: %s" % [b.sim.get_warnings()], b.is_quiet())
	b.close()


## 286 mA of relay coils through one logic-level MOSFET, driven by 3.3 V.
func _test_mosfet_switches_four_coils() -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(WROOM)
	var supply: ComponentInstance = b.add(SUPPLY)
	var mosfet: ComponentInstance = b.add(MOSFET)
	var diode: ComponentInstance = b.add(DIODE)
	var relays: Array[ComponentInstance] = []
	for i: int in 4:
		relays.append(b.add(RELAY))
		b.wire(supply, "5V", relays[i], "COIL1")
		b.wire(relays[i], "COIL2", mosfet, "D")
	b.wire(diode, "ANODE", mosfet, "D")
	b.wire(diode, "CATHODE", supply, "5V")
	b.wire(mosfet, "S", supply, "GND")
	b.wire(board, "GPIO25", mosfet, "G")
	b.wire(board, "GND_1", supply, "GND")
	b.run()
	b.drive(board, "GPIO25", 0)
	b.step(0.05)
	_check("Low: no coil is pulled in", relays.all(func(r: ComponentInstance) -> bool: return not b.sim.get_relay_state(r.instance_id)["is_pulled_in"]))
	b.drive(board, "GPIO25", 1)
	b.step(0.05)
	_check("High: all four pulled in", relays.all(func(r: ComponentInstance) -> bool: return b.sim.get_relay_state(r.instance_id)["is_pulled_in"]))
	var drop_v: float = b.across(mosfet, "D", mosfet, "S")
	_check("Fully on at 3.3 V: %s V across it" % drop_v, drop_v > 0.0 and drop_v < 0.02)
	b.steps(5.0, 0.1)
	_check("Cold and quiet: %s" % [b.sim.get_warnings()], b.is_quiet() and not b.is_dead(mosfet))
	b.close()


## The relay across the trench, a 2N2222 on its coil, and a 1N4007 across the coil or not.
func _test_relay_on_a_breadboard() -> void:
	for with_diode: bool in [true, false]:
		var b: Bench = _open_bench()
		var breadboard: ComponentInstance = b.inter.place_component_at_mm(BREADBOARD, 0.0, 120.0, 0)
		var relay: ComponentInstance = b.mount(RELAY, "COIL1", breadboard, "E20")
		_check("Mounted", relay != null and relay.is_mounted())
		var holes: Dictionary = relay.get_mount()["holes"]
		_check_eq("Across the trench", holes, { "COIL1": "E20", "COM": "E22", "COIL2": "E24", "NC": "F21", "NO": "F23" })
		var board: ComponentInstance = b.add(NANO)
		var supply: ComponentInstance = b.add(SUPPLY)
		var battery: ComponentInstance = b.add(BATTERY)
		var npn: ComponentInstance = b.add(NPN)
		var base: ComponentInstance = b.add_ohm(1000.0)
		b.wire(board, "D8", base, "LEAD_A")
		b.wire(base, "LEAD_B", npn, "B")
		b.wire(supply, "5V", breadboard, "A20")
		b.wire(breadboard, "A24", npn, "C")
		b.wire(npn, "E", supply, "GND")
		b.wire(board, "GND", supply, "GND")
		b.wire(battery, "+9V", breadboard, "A22")
		var leds: Dictionary = {}
		for spec: Array in [["NC", "J21"], ["NO", "J23"]]:
			var ohm: ComponentInstance = b.add_ohm(470.0)
			leds[spec[0]] = b.add(LED)
			b.wire(breadboard, spec[1], ohm, "LEAD_A")
			b.wire(ohm, "LEAD_B", leds[spec[0]], "A")
			b.wire(leds[spec[0]], "K", battery, "GND")
		if with_diode:
			var diode: ComponentInstance = b.add(DIODE)
			b.wire(breadboard, "B24", diode, "ANODE")
			b.wire(diode, "CATHODE", breadboard, "B20")
		b.run()
		var nodes: Dictionary = {}
		for pin_id: String in holes:
			nodes[b.sim._topology.find_pin(relay.instance_id, pin_id)] = true
		_check_eq("Five strips, five nodes", nodes.size(), 5)
		b.drive(board, "D8", 0)
		b.step(0.05)
		_check("At rest on NC", leds["NC"].is_led_lit() and not leds["NO"].is_led_lit())
		b.drive(board, "D8", 1)
		b.step(0.05)
		_check("Pulled in: on NO", leds["NO"].is_led_lit() and not leds["NC"].is_led_lit())
		_check("Quiet while on: %s" % [b.sim.get_warnings()], b.is_quiet())
		b.drive(board, "D8", 0)
		b.step(0.05)
		_check("Back on NC", leds["NC"].is_led_lit() and not leds["NO"].is_led_lit())
		var kinds: Array = b.sim.get_damage_warnings().map(func(warning: Dictionary) -> String: return warning["type"])
		if with_diode:
			_check_eq("With a flyback diode no warning", kinds, [])
		else:
			_check_eq("Without one the spike is reported", kinds, [CircuitSimulator.FLYBACK_MISSING])
			_check("It names the cure", String(b.sim.get_damage_warnings()[0]["message"]).contains("1N4007"))
		b.close()


# ---------------------------------------------------------------------------
# Heat
# ---------------------------------------------------------------------------
## Smoke first, then dead and cut from the circuit, and whole again after Sim is stopped.
func _check_burnout(b: Bench, tag: String, part: ComponentInstance, pin_id: String, word: String, is_out: Callable) -> void:
	_check(tag + ": works at first", not is_out.call() and not b.is_dead(part, pin_id))
	var has_smoked: bool = false
	var sec: float = 0.0
	while not b.is_dead(part, pin_id) and sec < 3.0:
		b.step(FRAME_SEC)
		sec += FRAME_SEC
		var effects: HeatEffects = part.get_heat_effects()
		has_smoked = has_smoked or effects != null and effects.smoke.emitting
	_check(tag + ": smoked", has_smoked)
	_check("%s: burned out after %.2f s" % [tag, sec], b.is_dead(part, pin_id))
	_check(tag + ": cut off", is_out.call())
	_check("%s: the banner says '%s': %s" % [tag, word, b.hud().get_damage_banner_text()],
		b.hud().is_damage_banner_visible() and b.hud().get_damage_banner_text().contains(word))
	b.steps(1.0)
	_check(tag + ": stays dead", is_out.call() and b.is_dead(part, pin_id))
	b.run(false)
	_check(tag + ": whole again", not b.is_dead(part, pin_id) and part.get_heat_effects() == null)
	_check(tag + ": no soot, no banner", not b.hud().is_damage_banner_visible()
		and part.find_children("*", "MeshInstance3D", true, false).all(
			func(mesh: MeshInstance3D) -> bool: return mesh.material_overlay == null))
	b.run()
	_check(tag + ": works again", not is_out.call() and not b.is_dead(part, pin_id))


func _test_burnouts() -> void:
	# More than max_pin_ma: only that pin
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(NANO, "void setup() { pinMode(8, OUTPUT); pinMode(9, OUTPUT); digitalWrite(8, HIGH); digitalWrite(9, HIGH); }\nvoid loop() { delay(100); }")
	var relay: ComponentInstance = b.add(RELAY)
	var ohm: ComponentInstance = b.add(RESISTOR)
	var led: ComponentInstance = b.add(LED)
	b.wire(board, "D8", relay, "COIL1")
	b.wire(relay, "COIL2", board, "GND")
	b.wire(board, "D9", ohm, "LEAD_A")
	b.wire(ohm, "LEAD_B", led, "A")
	b.wire(led, "K", board, "GND_2")
	b.run()
	b.step(FRAME_SEC)
	_check_burnout(b, "71 mA from a pin", board, "D8", "40 mA", func() -> bool:
		return absf(b.sim.get_relay_state(relay.instance_id).get("coil_v", 0.0)) < 0.01)
	b.close()

	# Module above vcc_max_v
	b = _open_bench()
	var battery: ComponentInstance = b.add(BATTERY)
	var oled: ComponentInstance = b.add(OLED)
	b.wire(battery, "+9V", oled, "VCC")
	b.wire(oled, "GND", battery, "GND")
	b.run()
	_check_burnout(b, "9 V on the display", oled, "", "9.0 V", func() -> bool:
		return b.sim._solution.dead_parts.has(oled.instance_id))
	b.close()

	# 5 V into a 3.3 V input
	b = _open_bench()
	var supply: ComponentInstance = b.add(SUPPLY)
	board = b.add(WROOM)
	b.wire(supply, "5V", board, "GPIO25")
	b.wire(supply, "GND", board, "GND_1")
	b.run()
	_check_burnout(b, "5 V on an ESP32 pin", board, "GPIO25", "3.6V", func() -> bool:
		return b.is_dead(board, "GPIO25"))
	b.steps(2.0)
	_check("The board itself lives", b.sim.is_board_powered(board.instance_id) and not b.is_dead(board))
	b.close()

	# LED without a resistor
	b = _open_bench()
	supply = b.add(SUPPLY)
	led = b.add(LED)
	b.wire(supply, "5V", led, "A")
	b.wire(led, "K", supply, "GND")
	b.run()
	_check_burnout(b, "LED without a resistor", led, "", "30 mA", func() -> bool: return not led.is_led_lit())
	b.close()

	# 9 V over 100 ohm are 0.81 W
	b = _open_bench()
	battery = b.add(BATTERY)
	ohm = b.add_ohm(100.0)
	b.wire(battery, "+9V", ohm, "LEAD_A")
	b.wire(ohm, "LEAD_B", battery, "GND")
	b.run()
	_check_burnout(b, "Resistor over its power", ohm, "", "250 mW", func() -> bool:
		return b.across(ohm, "LEAD_A", ohm, "LEAD_B") > 8.99 and b.is_dead(ohm))
	b.close()

	# Electrolytic the wrong way round
	b = _open_bench()
	supply = b.add(SUPPLY)
	ohm = b.add_ohm(220.0)
	var can: ComponentInstance = b.add(ELECTROLYTIC)
	b.wire(supply, "5V", ohm, "LEAD_A")
	b.wire(ohm, "LEAD_B", can, "NEG")
	b.wire(can, "POS", supply, "GND")
	b.run()
	_check_burnout(b, "Reversed capacitor", can, "", "wrong way", func() -> bool:
		return b.sim.get_capacitor_state(can.instance_id).is_empty())
	b.close()


# ---------------------------------------------------------------------------
# Common GND
# ---------------------------------------------------------------------------
func _test_common_ground() -> void:
	# Two circuits side by side that never touch
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(WROOM, "void setup() { pinMode(25, OUTPUT); digitalWrite(25, HIGH); }\nvoid loop() { delay(100); }")
	var first: ComponentInstance = b.add(RESISTOR)
	var blinking: ComponentInstance = b.add(LED)
	b.wire(board, "GPIO25", first, "LEAD_A")
	b.wire(first, "LEAD_B", blinking, "A")
	b.wire(blinking, "K", board, "GND_1")
	var cells: Array[ComponentInstance] = _add_stack(b, 2)
	var second: ComponentInstance = b.add_ohm(47.0)
	var lamp: ComponentInstance = b.add(LED)
	b.wire(cells[1], "POS", second, "LEAD_A")
	b.wire(second, "LEAD_B", lamp, "A")
	b.wire(lamp, "K", cells[0], "NEG")
	b.run()
	b.steps(2.0)
	_check("Both lit", blinking.is_led_lit() and lamp.is_led_lit())
	_check("Side by side: no warning %s" % [b.sim.get_warnings()], b.is_quiet() and not b.hud().is_ground_banner_visible())
	b.close()

	# A board and a supply that share one load, GND not joined
	b = _open_bench()
	board = b.add(NANO, "void setup() { pinMode(8, OUTPUT); digitalWrite(8, HIGH); }\nvoid loop() { delay(100); }")
	var supply: ComponentInstance = b.add(SUPPLY)
	var ohm: ComponentInstance = b.add(RESISTOR)
	var led: ComponentInstance = b.add(LED)
	b.wire(board, "D8", ohm, "LEAD_A")
	b.wire(ohm, "LEAD_B", led, "A")
	b.wire(led, "K", supply, "GND")
	b.run()
	b.steps(0.2)
	_check_eq("One warning", b.sim.get_ground_warnings().size(), 1)
	_check("It says No common GND: " + b.hud().get_ground_banner_text(),
		b.hud().is_ground_banner_visible() and b.hud().get_ground_banner_text().contains("No common GND"))
	_check("The load stays off", not led.is_led_lit() and b.led_a(led) < 1e-6)
	b.run(false)
	_check("Banner gone when stopped", not b.hud().is_ground_banner_visible())
	b.wire(board, "GND", supply, "GND")
	b.run()
	b.steps(0.2)
	_check("With GND to GND quiet: %s" % [b.sim.get_warnings()], b.is_quiet() and not b.hud().is_ground_banner_visible())
	_check("And the load is on", led.is_led_lit())
	b.close()


# ---------------------------------------------------------------------------
# Speed
# ---------------------------------------------------------------------------
## A Nano that draws on a display, fades an RC filter and clicks a relay, with a breadboard and a perfboard on the bench.
func _test_full_bench_speed() -> void:
	const FRAMES: int = 120
	const CODE: String = """
#include <Wire.h>
#include <Adafruit_SSD1306.h>
Adafruit_SSD1306 display(128, 64, &Wire, -1);
int level = 0;
int next = 0;
void setup() {
  pinMode(8, OUTPUT);
  pinMode(9, OUTPUT);
  display.begin(SSD1306_SWITCHCAPVCC, 0x3C);
  Serial.begin(115200);
}
void loop() {
  level = (level + 15) % 255;
  analogWrite(9, level);
  digitalWrite(8, (millis() / 100) % 2);
  if (millis() >= next) {
    next = millis() + 100;
    display.clearDisplay();
    display.setCursor(0, 0);
    display.setTextColor(SSD1306_WHITE);
    display.println(analogRead(A0));
    display.fillRect(0, 20, level / 2, 8, SSD1306_WHITE);
    display.display();
    Serial.println(millis());
  }
  delay(10);
}
"""
	var b: Bench = _open_bench()
	var breadboard: ComponentInstance = b.inter.place_component_at_mm(BREADBOARD, -100.0, 130.0, 0)
	var perfboard: ComponentInstance = b.inter.place_component_at_mm(PERFBOARD, 100.0, 130.0, 0)
	var relay: ComponentInstance = b.mount(RELAY, "COIL1", breadboard, "E20")
	var board: ComponentInstance = b.add(NANO, CODE)
	var oled: ComponentInstance = b.add(OLED)
	var npn: ComponentInstance = b.add(NPN)
	var base: ComponentInstance = b.add_ohm(1000.0)
	var diode: ComponentInstance = b.add(DIODE)
	var filter: ComponentInstance = b.add_ohm(1000.0)
	var can: ComponentInstance = b.add_farad(ELECTROLYTIC, 100e-6)
	var disc: ComponentInstance = b.add(CERAMIC)
	var battery: ComponentInstance = b.add(BATTERY)
	b.wire(board, "5V", oled, "VCC")
	b.wire(board, "GND", oled, "GND")
	b.wire(board, "A4_SDA", oled, "SDA")
	b.wire(board, "A5_SCL", oled, "SCL")
	b.wire(board, "D8", base, "LEAD_A")
	b.wire(base, "LEAD_B", npn, "B")
	b.wire(board, "5V", breadboard, "A20")
	b.wire(breadboard, "A24", npn, "C")
	b.wire(npn, "E", board, "GND_2")
	b.wire(breadboard, "B24", diode, "ANODE")
	b.wire(diode, "CATHODE", breadboard, "B20")
	b.wire(board, "D9", filter, "LEAD_A")
	b.wire(filter, "LEAD_B", can, "POS")
	b.wire(can, "NEG", board, "GND")
	b.wire(filter, "LEAD_B", board, "A0")
	b.wire(board, "5V", disc, "PIN1")
	b.wire(disc, "PIN2", board, "GND")
	b.wire(battery, "+9V", breadboard, "A22")
	var leds: Array[ComponentInstance] = []
	for hole: String in ["J21", "J23"]:
		var ohm: ComponentInstance = b.add_ohm(470.0)
		var led: ComponentInstance = b.mount(LED, "A", perfboard, "C5" if leds.is_empty() else "C10")
		leds.append(led)
		var holes: Dictionary = led.get_mount()["holes"]
		for pad: String in holes.values():
			_check("Soldered " + pad, b.inter.solder_pad(perfboard, pad))
		b.wire(breadboard, hole, ohm, "LEAD_A")
		b.wire(ohm, "LEAD_B", perfboard, holes["A"])
		b.wire(perfboard, holes["K"], battery, "GND")
	_check("The relay is on the breadboard", relay != null)
	b.run()
	b.steps(0.5)
	var builds: int = b.sim.topology_build_count
	var before: Dictionary = b.sim.get_solver_stats()
	var clicks: Array[int] = [0]
	b.sim.relay_switched.connect(func(_id: String) -> void: clicks[0] += 1)
	var was_lit: Dictionary = {}
	var frame_usec: Array[int] = []
	for frame: int in FRAMES:
		var start_usec: int = Time.get_ticks_usec()
		b.step(FRAME_SEC)
		frame_usec.append(Time.get_ticks_usec() - start_usec)
		for i: int in 2:
			if leds[i].is_led_lit():
				was_lit[i] = true
	var total_usec: int = 0
	for usec: int in frame_usec:
		total_usec += usec
	frame_usec.sort()
	var after: Dictionary = b.sim.get_solver_stats()
	var average_ms: float = total_usec / 1000.0 / FRAMES
	_check("The relay clicks: %d" % clicks[0], clicks[0] >= 15)
	_check("Both LEDs have been lit", was_lit.size() == 2)
	_check("The display shows something", b.sim.get_oled_state(oled.instance_id).get("powered", false))
	_check_eq("The wiring was never read again", b.sim.topology_build_count, builds)
	_check_eq("Always converged", after["failed"], 0)
	_check("Nothing hot, one GND: %s" % [b.sim.get_warnings()], b.is_quiet())
	_check("Median frame %.2f ms, half of 16.7 ms at most" % (frame_usec[FRAMES / 2] / 1000.0), frame_usec[FRAMES / 2] < 8333)

	# As in the game, where a frame only gets its slice and the rest waits
	var start_ms: int = _get_sketch_millis(b)
	var budget_usec: Array[int] = []
	for frame: int in FRAMES:
		var start_usec: int = Time.get_ticks_usec()
		b.root.call("_advance_simulation", FRAME_SEC, true)
		budget_usec.append(Time.get_ticks_usec() - start_usec)
	budget_usec.sort()
	var speed: float = (_get_sketch_millis(b) - start_ms) / (FRAMES * FRAME_SEC * 1000.0)
	_check("A frame of the game takes %.2f ms" % (budget_usec[FRAMES / 2] / 1000.0), budget_usec[FRAMES / 2] < 8333)
	_check("The bench runs at %.0f %% of real time, half at least" % (speed * 100.0), speed > 0.5)
	print("  In the game: %.2f ms per frame (median), %.0f %% of real time" % [budget_usec[FRAMES / 2] / 1000.0, speed * 100.0])

	# The circuit alone, without the sketch
	b.mcu.stop()
	var solver_usec: int = 0
	var solver_frames: Array[int] = []
	for frame: int in FRAMES:
		if frame % 6 == 0:
			b.drive(board, "D8", int(frame % 12 == 0))
			b.drive(board, "D9", 1, (frame * 2) % 256)
		var start_usec: int = Time.get_ticks_usec()
		b.sim.step_circuit(FRAME_SEC)
		var usec: int = Time.get_ticks_usec() - start_usec
		solver_usec += usec
		solver_frames.append(usec)
	solver_frames.sort()
	_check("Solver alone %.2f ms per frame" % (solver_frames[FRAMES / 2] / 1000.0), solver_frames[FRAMES / 2] < 8333)
	_check_eq("Still the same wiring", b.sim.topology_build_count, builds)
	print("  Full bench, %d pins: frame %.2f ms on average (median %.2f, worst %.2f), %d solves, at most %d Newton iterations" % [
		b.sim._topology.get_keys().size(), average_ms, frame_usec[FRAMES / 2] / 1000.0, frame_usec[-1] / 1000.0,
		after["solves"] - before["solves"], after["most_iterations"],
	])
	print("  Solver alone: %.3f ms per frame on average, worst %.3f ms" % [solver_usec / 1000.0 / FRAMES, solver_frames[-1] / 1000.0])
	b.close()


# ---------------------------------------------------------------------------
# Examples
# ---------------------------------------------------------------------------
## The last millis() the sketch printed.
func _get_sketch_millis(b: Bench) -> int:
	var lines: PackedStringArray = b.serial().strip_edges().split("\n")
	return lines[-1].to_int()


## Runs the project for `sec` and collects every warning on the way.
func _watch(b: Bench, sec: float, seen: Dictionary) -> void:
	for i: int in roundi(sec / FRAME_SEC):
		b.step(FRAME_SEC)
		for warning: Dictionary in b.sim.get_warnings():
			seen[warning["message"]] = true
		if b.sim.has_short_circuit():
			seen["Short circuit"] = true


func _test_examples() -> void:
	var b: Bench = _open_bench()
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_check_eq("20 examples", examples.size(), 20)
	_check("Strict about GND", b.sim.strict_common_ground)
	for example: Dictionary in examples:
		var tag: String = example["file_name"]
		_check(tag + " loads", b.root.call("load_project", example["path"])["ok"])
		b.run()
		var seen: Dictionary = {}
		_watch(b, 2.0, seen)
		var toggles: Array[ComponentInstance] = []
		toggles.append_array(b.of_type("button_tactile_6mm"))
		toggles.append_array(b.of_type("switch_toggle"))
		for part: ComponentInstance in toggles + toggles:
			b.root.call("_on_interactive_component_clicked", part)
			_watch(b, 0.5, seen)
		_check("%s: no warnings %s" % [tag, seen.keys()], seen.is_empty())
		var serial: String = b.serial()
		_check(tag + ": no errors in the Serial Monitor", not serial.contains("[ERROR]") and not serial.contains("[WARNING]"))
		for part: ComponentInstance in b.inter.get_placed_components():
			var data: ComponentData = part.component_data
			# An LED behind 220 ohm on 5 V takes 13.6 mA of its 20 mA and gets a little warmer
			var limit_c: float = 45.0 if [tag.left(3), data.id] in [["12_", "led_5mm_red"], ["14_", "display_7seg_1digit"], ["17_", "led_5mm_red"], ["19_", "led_5mm_rgb"]] else 40.0
			var heat_c: float = b.sim.get_thermal_state(part.instance_id)["temperature_c"]
			_check("%s: %s is cool: %.1f °C" % [tag, part.instance_id, heat_c], not b.is_dead(part) and heat_c < limit_c)
			if not part.get_firmware_code().is_empty():
				_check("%s: %s runs its sketch" % [tag, part.instance_id], b.mcu.is_board_running(part.instance_id))
			if data.specs.has("vcc_min_v") and data.get_pin("VCC") != {}:
				var supply: Dictionary = b.sim.get_pin_state(part.instance_id, "VCC")
				var ground: Dictionary = b.sim.get_pin_state(part.instance_id, "GND")
				var volts: float = b.across(part, "VCC", part, "GND")
				_check("%s: %s shares its GND" % [tag, part.instance_id], supply.get("island") == ground.get("island"))
				_check("%s: %s gets %s V" % [tag, part.instance_id, volts],
					volts >= float(data.specs["vcc_min_v"]) - 0.25 and volts <= float(data.specs["vcc_max_v"]) + 0.05)
		b.run(false)
	_test_example_distances(b)
	_test_studio_head(b)
	b.close()


## The three examples with an HC-SR04: 5 V supply, and a sketch that reads the distance that is set.
func _test_example_distances(b: Bench) -> void:
	var specs: Array = [
		["04_esp32_c3_sensor_station", "GPIO7_CS", 73.0, "Distance: 73.00 cm"],
		["07_uno_radar_oled", "D4", 33.0, "distance: 33"],
		["10_studio_robo_head_hcsr04", "GPIO20_RX", 62.0, "62 cm"],
	]
	for spec: Array in specs:
		var tag: String = spec[0]
		b.root.call("load_project", "res://data/examples/%s.microlab.json" % tag)
		var sonar: ComponentInstance = b.of_type(SONAR)[0]
		var board: ComponentInstance = null
		for part: ComponentInstance in b.inter.get_placed_components():
			if not part.get_firmware_code().is_empty():
				board = part
		_check(tag + ": distance set", b.inter.set_distance_cm(sonar, spec[2]))
		b.run()
		b.steps(5.0)
		_check_f(tag + ": 5 V on the sensor", b.across(sonar, "VCC", sonar, "GND"), 5.0, 0.01)
		_check("%s: the sketch reads %s: %s" % [tag, spec[3], b.serial().right(120)], b.serial().contains(spec[3]))
		var echo_key: String = CircuitGraph.make_pin_key(board.instance_id, spec[1])
		var signal_v: Dictionary = b.sim._solution.signals_v.get(sonar.instance_id, {})
		var echo_v: float = signal_v.get(b.sim._topology.find(echo_key), 0.0)
		var is_3v3: bool = board.component_data.get_logic_v() < 4.0
		_check_f("%s: ECHO arrives with %s V" % [tag, echo_v], echo_v, 10.0 / 3.0 if is_3v3 else 5.0, 0.02)
		b.run(false)


## The divider of example 10 sits on the perfboard, inside of the printed head.
func _test_studio_head(b: Bench) -> void:
	var path: String = "res://data/examples/10_studio_robo_head_hcsr04.microlab.json"
	var project: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var settings: EnclosureSettings = EnclosureSettings.from_dict(project["enclosure"])
	var layout: EnclosureLayout = EnclosureLayout.solve(project, _registry(), settings.params)
	_check_eq("No warnings of the layout", layout.warnings, [])
	var builder: CsgEnclosureBuilder = CsgEnclosureBuilder.build(settings.studio, layout)
	_check_eq("No warnings of the solids", builder.warnings, [])
	for layer: String in ["base", "lid"]:
		var report: Dictionary = builder.reports[layer]
		_check(layer + " is watertight", report["watertight"] and report["open_edges"] == 0 and report["non_manifold_edges"] == 0)
		_check(layer + " can be printed", builder.is_printable(layer))
	var half := Vector2(layout.cavity_size_mm.x, layout.cavity_size_mm.z) * 0.5
	var divider: int = 0
	for body: Dictionary in layout._bodies:
		if not String(body["id"]).begins_with("resistor_"):
			continue
		var box: AABB = body["box"]
		divider += int(body["id"] in ["resistor_220_8", "resistor_10k_9"])
		_check("%s is inside of the walls: %s in %s" % [body["id"], box, layout.cavity_size_mm],
			box.position.x > -half.x and box.end.x < half.x and box.position.z > -half.y and box.end.z < half.y)
		_check("%s is between floor and lid" % body["id"],
			box.position.y >= layout.get_floor_y_mm() and box.end.y < layout.get_rim_y_mm())
	_check_eq("Both resistors of the divider are in the box", divider, 2)


# ---------------------------------------------------------------------------
# Old saves
# ---------------------------------------------------------------------------
## Files as earlier releases wrote them. The two with a 3.3 V HC-SR04 load, run and say so.
func _test_old_saves() -> void:
	var files: PackedStringArray = DirAccess.get_files_at(SAVES)
	_check_eq("Old saves", files.size(), 6)
	var b: Bench = _open_bench()
	for file: String in files:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVES + file))
		var result: Dictionary = b.root.call("load_project", SAVES + file)
		_check("%s loads: %s" % [file, result.get("error", "")], result["ok"])
		_check_eq(file + ": parts", b.inter.get_placed_components().size(), data["components"].size())
		_check_eq(file + ": wires", b.wm.get_wires().size(), data["wires"].size())
		b.run()
		var seen: Dictionary = {}
		_watch(b, 1.0, seen)
		var serial: String = b.serial()
		_check(file + ": no errors", not serial.contains("[ERROR]") and not b.sim.has_short_circuit())
		_check(file + ": nothing burns", b.sim.get_damage_warnings().is_empty())
		_check(file + ": one GND", b.sim.get_ground_warnings().is_empty())
		var is_3v3_sonar: bool = file in ["v0_3_sensor_station.microlab.json", "v0_6_8_studio_robo_head.microlab.json"]
		var hints: Array = seen.keys().filter(func(message: String) -> bool: return message.contains("HC-SR04"))
		_check_eq("%s: hints %s" % [file, seen.keys()], [seen.size(), hints.size()], [1, 1] if is_3v3_sonar else [0, 0])
		b.run(false)
	b.close()
