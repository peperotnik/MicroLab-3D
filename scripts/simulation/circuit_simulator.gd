class_name CircuitSimulator
extends RefCounted
## Live circuit simulator for MicroLab 3D.
## Wires, internal_nets (breadboard rails/columns, button sides), solder bridges, parts plugged into breadboards or soldered
## into perfboards, and latched pushbuttons join pins into nodes (CircuitTopology). Supplies, rails of boards and the pins that
## sketches drive are sources between two nodes, and CircuitNetwork solves the voltages between them. Drives 3D LED / RGB LED
## glow, piezo buzzers, OLED screens, servo horns, overcurrent warnings, short-circuit halting, and live pin voltage readouts.
## Boards that run a sketch also drive their pins, see set_mcu_state().
##
## Time stands still until the first step_circuit(): evaluate() shows the circuit as it settles in the end, with all capacitors
## open. From then on capacitors charge and discharge in steps of 1 ms, and evaluate() shows how the circuit starts out from
## their present charge. Steps never look at the wiring again. They only move the voltages of the CircuitNetwork.

## The contacts of a relay moved.
signal relay_switched(instance_id: String)
## A part burned out, or only this pin of it.
signal burned_out(instance_id: String, pin_id: String)

const OVERCURRENT_WARNING_TEXT: String = "⚠ LED Overcurrent: add a current-limiting resistor"

## LED current shown at full glow (about 5 V through 220 ohm); below it brightness falls off.
const LED_FULL_GLOW_A: float = 0.013
## Resistor behind INPUT_PULLUP, from the pin to the board's own logic supply.
const MCU_PULLUP_OHM: float = 45000.0
## Name of that supply in the solver. It is not a pin, so it never shows up in the pin states.
const MCU_LOGIC_NODE: String = "@logic"
## Negative end of a supply without a GND pin.
const INNER_GROUND_NODE: String = "@ground"
## The output of a module in front of its own resistance.
const OUTPUT_NODE: String = "@output"
## Internal Thevenin source prefix for finite-impedance H-bridge channel outputs.
const H_BRIDGE_NODE_PREFIX: String = "@hb"
const H_BRIDGE_MAX_PASSES: int = 8
const H_BRIDGE_V_TOL: float = 0.01
const H_BRIDGE_R_REL_TOL: float = 0.005
const H_BRIDGE_DUTY_ON: float = 0.01
## Internal open-collector Darlington sink prefix for finite-impedance ULN2003 driver outputs.
const ULN_NODE_PREFIX: String = "@uln"
const ULN_MAX_PASSES: int = 4
const ULN_V_TOL: float = 0.01
## Part of the logic voltage from which a pin reads HIGH, as in McuRuntime.
const MCU_HIGH_RATIO: float = 0.5
## How far VIN of a board may be outside of its limits. Batteries sag a little below their nominal voltage under load.
const INPUT_TOLERANCE_V: float = 0.02
## Less than this between the probes is no connection at all.
const MIN_MEASURED_A: float = 0.000000000001
const MAX_KEPT_NETWORKS: int = 16
## Steps of step_circuit(), as those of McuSimulation.
const STEP_USEC: int = roundi(CircuitNetwork.STEP_SEC * 1000000.0)
## Wall-clock time that step_circuit() may use per frame.
const FRAME_BUDGET_USEC: int = 3000
## Most time that later frames catch up after a slow one. The rest is skipped.
const MAX_BACKLOG_USEC: int = 100000
## A capacitor that moves less than this in one step has settled.
const SETTLED_V: float = 0.000000000001
## While capacitors move, the loads of the parts are only looked at this often.
const LOAD_STEPS: int = 5

const OVERHEATING: String = "overheating"
const BURNED_OUT: String = "burned_out"
const FLYBACK_MISSING: String = "flyback_missing"
## TRIG of an HC-SR04 is HIGH for this long. ECHO follows after the 8 cycles of 40 kHz that the sensor sends, and lasts this long for
## each cm.
const TRIG_PULSE_SEC: float = 0.00001
const ECHO_DELAY_SEC: float = 0.0002
const ECHO_SEC_PER_CM: float = 0.000058


## Where the contacts of a relay are, and for how long its coil has wanted them somewhere else.
class RelayState:
	extends RefCounted
	var is_pulled_in: bool = false
	var wait_sec: float = 0.0
	## The coil had enough voltage to pull in and has not lost it since, see _check_flyback().
	var is_coil_on: bool = false


## What fixes the voltage of a node in one round of _solve_topology().
class Sources:
	extends RefCounted
	var all: Array[CircuitSource] = []
	## Pairs of nodes at the same voltage, such as the GND pins of one board.
	var ties: Array[PackedStringArray] = []
	## Nodes with a source, GND or a driven pin.
	var held: Dictionary = {}
	## Resistor edges of the INPUT_PULLUP pins and of the outputs of modules.
	var pullups: Array[Dictionary] = []
	## Those of `all` that supply a circuit or are driven by a board, so without the outputs of modules. For GroundChecker.
	var domains: Array[CircuitSource] = []
	## Nodes to take as 0 V, the first one in each island wins.
	var references: PackedStringArray = []
	## See CircuitSolution.
	var drivers: Dictionary = {}
	var servo_angles_deg: Dictionary = {}
	var tones_hz: Dictionary = {}
	## Nodes on a short circuit, and the largest current there if the solver knows it.
	var short_roots: Dictionary = {}
	var fault_a: float = 0.0


## True: circuits share a ground only where a wire joins it, as on a real bench. False: the GND pins of all boards and
## supplies are joined as one node (legacy mode).
var strict_common_ground: bool = true

## How often evaluate() went through the wiring since the program started.
var topology_build_count: int = 0

var _running: bool = false
var _topology: CircuitTopology = null
var _solution := CircuitSolution.new()
var _button_states: Dictionary = {}
## instance_id of every board that runs a sketch -> { "pins", "oled_lines", "oled_frame", "timing", "frames" }.
var _mcu_boards: Dictionary = {}
var _short_circuit: bool = false
var _short_circuit_wire_ids: PackedStringArray = PackedStringArray()
var _overcurrent_led_ids: PackedStringArray = PackedStringArray()
var _warnings: Array[Dictionary] = []
var _compatibility_warnings: Array[Dictionary] = []

## True from the first step_circuit() on.
var _in_time: bool = false
## Not whole numbers, so that 60 frames are one second and not a step less.
var _pending_usec: float = 0.0
## What the circuit was solved with last. Null while a short circuit has cut the supply.
var _network: CircuitNetwork = null
var _sources: Sources = null
## Node -> the state that its pins share in CircuitSolution.pin_states.
var _states_by_root: Dictionary = {}
## Volts of the capacitors in the order of CircuitTopology.capacitors: now, at the start of the step that the pins show, and when
## the parts reacted last.
var _capacitor_v := PackedFloat64Array()
var _step_start_v := PackedFloat64Array()
var _reported_v := PackedFloat64Array()
## Average amperes into them during that step.
var _capacitor_a := PackedFloat64Array()
## instance_id of a capacitor -> its volts, to carry them over to the next topology.
var _charges_v: Dictionary = {}

var _thermal := ThermalModel.new()
## The solution is newer than what _thermal knows about it, by this many steps. 0 while it is up to date.
var _load_age: int = 0
## instance_id -> RelayState.
var _relays: Dictionary = {}
## Volts across the coil of each relay in CircuitTopology.relays.
var _coils_v := PackedFloat64Array()
## instance_id -> warning about a coil without a flyback diode.
var _flyback_warnings: Dictionary = {}
var _ground_warnings: Array[Dictionary] = []
## Something other than a capacitor changed since the last refresh_parts().
var _has_news: bool = false
## _thermal was alarming at the last refresh_parts().
var _was_alarming: bool = false
## instance_id of the parts that smoke or are charred.
var _shown_hot: Dictionary = {}

## Steps of 1 ms since start().
var _step_count: int = 0
## See set_step_listener().
var _step_listener := Callable()
## The rest is only for that listener. The state of all sources, and the Sources it was made from.
var _signal_state: SignalState = null
var _signal_sources: Sources = null
var _network_key: String = ""
var _contacts := PackedByteArray()
var _signal_pulses: Array[SignalState.Pulse] = []
## Key of a TRIG pin -> time at which the last ECHO after it ends.
var _echo_ends_sec: Dictionary = {}
## Real multi-board I2C, SPI, and UART bus router + oscilloscope event recorder.
var _bus_manager := BusManager.new()
## Active H-bridge driver stamping state during _solve_topology(): instance_id -> { "powered", "vms_v", "channels", ... }.
var _h_bridge_drive: Dictionary = {}
## Active ULN2003 Darlington driver stamping state during _solve_topology(): instance_id -> { "powered", "vcc_v", "channels", "v_sinks" }.
var _uln_drive: Dictionary = {}


func get_bus_manager() -> BusManager:
	return _bus_manager


func has_step_listener() -> bool:
	return _step_listener.is_valid()


func is_running() -> bool:
	return _running


## Simulated time since start(). It stands still while a short circuit has cut the supply.
func get_time_sec() -> float:
	return _step_count * CircuitNetwork.STEP_SEC


## For an instrument that records the pins over time: `listener` gets (first step: int, steps: int) for every step from now on, before
## anything switches at its end. The pins have the voltages that they had from the start of the first step to the end of the last.
## There is more than one step in a call only while nothing moves. An empty Callable ends it, and saves writing the pins each step.
func set_step_listener(listener: Callable) -> void:
	_step_listener = listener
	if not listener.is_valid():
		_signal_state = null
		_signal_sources = null
		_signal_pulses.clear()


## What all sources do in the present step. The same object comes back until something changes. Null without a solved circuit.
func get_signal_state() -> SignalState:
	if _network == null or _sources == null:
		return null
	if _signal_sources != _sources:
		_signal_sources = _sources
		var state: SignalState = SignalState.create(
			_topology, _sources, _network_key, _contacts, _step_start_v, _get_load_ohms()
		)
		if _signal_state == null or not state.is_same(_signal_state):
			state.start_sec = _step_count * STEP_USEC / 1000000.0
			state.is_start_known = _signal_state != null or _step_count == 0
			state.previous = _signal_state
			_signal_state = state
	return _signal_state


## Tells the listener which pulses an hcsr04.readCm() would have put on the wires. Every sensor whose TRIG is on this pin answers
## with its own distance. While its last ECHO goes on a sensor does not listen, so nothing happens then.
func add_distance_read(trig_key: String, logic_v: float, time_sec: float) -> void:
	if (
		not _step_listener.is_valid() or _network == null or not _topology.has_key(trig_key)
		or _solution.dead_pins.has(trig_key) or time_sec < float(_echo_ends_sec.get(trig_key, -INF))
	):
		return
	var trig_root: String = _topology.find(trig_key)
	_add_pulse(time_sec, TRIG_PULSE_SEC, { trig_root: logic_v })
	var echo_sec: float = time_sec + TRIG_PULSE_SEC + ECHO_DELAY_SEC
	for link: Dictionary in _solution.distance_links:
		if link["trig_root"] != trig_root or not is_instance_valid(link["sensor"]):
			continue
		var sensor: ComponentInstance = link["sensor"]
		var length_sec: float = sensor.get_distance_cm() * ECHO_SEC_PER_CM
		_add_pulse(echo_sec, length_sec, (_solution.signals_v.get(sensor.instance_id, {}) as Dictionary).duplicate())
		_echo_ends_sec[trig_key] = maxf(_echo_ends_sec.get(trig_key, -INF), echo_sec + length_sec)


func _add_pulse(start_sec: float, length_sec: float, volts: Dictionary, is_absolute: bool = false) -> void:
	var pulse := SignalState.Pulse.new()
	pulse.start_sec = start_sec
	pulse.end_sec = start_sec + length_sec
	pulse.volts = volts
	pulse.topology = _topology
	pulse.is_absolute = is_absolute
	_signal_pulses.append(pulse)


## Adds an absolute-voltage synthesized bus pulse (I2C/SPI/UART) while the oscilloscope is listening.
func add_bus_pulse(start_sec: float, length_sec: float, volts: Dictionary) -> void:
	if not _step_listener.is_valid() or _network == null or _topology == null:
		return
	_add_pulse(start_sec, length_sec, volts, true)


## True when a pin sits on an active bus net (used by Oscilloscope to show clean idle logic levels).
func is_bus_line(pin_key: String) -> bool:
	return _bus_manager.is_bus_line(pin_key)


func get_bus_idle_v(pin_key: String) -> float:
	return _bus_manager.get_bus_idle_v(pin_key)


## The pulses since the last call, in the order of their start.
func take_signal_pulses() -> Array[SignalState.Pulse]:
	var pulses: Array[SignalState.Pulse] = _signal_pulses
	_signal_pulses = []
	return pulses


## True for the TRIG and ECHO wires of a working HC-SR04, also behind a voltage divider. They are LOW between two pulses, although
## nothing in the solved circuit holds them.
func is_sensor_line(pin_key: String) -> bool:
	if _solution.distance_links.is_empty() or not _topology.has_key(pin_key):
		return false
	var root: String = _topology.find(pin_key)
	for link: Dictionary in _solution.distance_links:
		if link["trig_root"] == root and String(link["trig_driver"]).is_empty():
			return true
		if is_instance_valid(link["sensor"]) and (
			_solution.signals_v.get((link["sensor"] as ComponentInstance).instance_id, {}) as Dictionary
		).has(root):
			return true
	return false


func start(
	components: Array[ComponentInstance],
	wires: Array[WireInstance],
	graph: CircuitGraph = null
) -> void:
	_running = true
	_topology = null
	_step_count = 0
	_signal_state = null
	_signal_sources = null
	_signal_pulses.clear()
	_echo_ends_sec.clear()
	_button_states.clear()
	_mcu_boards.clear()
	_bus_manager.clear_events()
	_discharge()
	_repair()
	evaluate(components, wires, graph)


func stop(components: Array[ComponentInstance]) -> void:
	_running = false
	_topology = null
	_network = null
	_sources = null
	_button_states.clear()
	_mcu_boards.clear()
	_bus_manager.reset()
	_bus_manager.sync_circuit(self, null, null, null)
	_discharge()
	_repair()
	_clear_eval_state()
	for comp: ComponentInstance in components:
		if _comp_alive(comp) and not comp.is_ghost:
			comp.reset_simulation_visuals()


## Everything is cold and whole again, and the relays have dropped out.
func _repair() -> void:
	_thermal.reset()
	_load_age = 0
	_relays.clear()
	_coils_v.clear()
	_flyback_warnings.clear()
	_shown_hot.clear()
	_was_alarming = false
	_has_news = false


## Empties all capacitors and stops their time.
func _discharge() -> void:
	_in_time = false
	_pending_usec = 0.0
	_charges_v.clear()
	_capacitor_v.clear()
	_step_start_v.clear()
	_reported_v.clear()
	_capacitor_a.clear()


func is_button_pressed(instance_id: String) -> bool:
	if not _running or instance_id.is_empty():
		return false
	return bool(_button_states.get(instance_id, false))


func set_button_pressed(
	instance_id: String,
	pressed: bool,
	components: Array[ComponentInstance],
	wires: Array[WireInstance],
	graph: CircuitGraph = null
) -> bool:
	if not _running or instance_id.is_empty():
		return false
	_button_states[instance_id] = pressed
	evaluate(components, wires, graph)
	return pressed


func toggle_button(
	instance_id: String,
	components: Array[ComponentInstance],
	wires: Array[WireInstance],
	graph: CircuitGraph = null
) -> bool:
	if not _running or instance_id.is_empty():
		return false
	var next_state: bool = not bool(_button_states.get(instance_id, false))
	return set_button_pressed(instance_id, next_state, components, wires, graph)


## Hands over what a board's sketch does, for the next evaluate() or evaluate_mcu_pins(). `pin_states` comes from
## McuRuntime.get_pin_states(). `oled_lines` is empty while the sketch has not used the display,
## and `oled_frame` while it shows no pixel graphics.
## `timing` has { "start_sec", "high_sec" } for the pins whose pulses did not begin at 0 s, for instruments: see _time_pulses().
## `frames` has the colors that the sketch has just sent to LED strips, see McuRuntime.take_pixel_frames(). They arrive once.
## A board without an entry behaves as a plain power source with floating signal pins.
func set_mcu_state(
	instance_id: String,
	pin_states: Dictionary,
	oled_lines: PackedStringArray = PackedStringArray(),
	oled_frame: PackedByteArray = PackedByteArray(),
	timing: Dictionary = {},
	frames: Dictionary = {}
) -> void:
	if _running:
		_mcu_boards[instance_id] = {
			"pins": pin_states, "oled_lines": oled_lines, "oled_frame": oled_frame, "timing": timing, "frames": frames,
		}


## True when one of these frames would change the colors of a strip or cascaded ring/strip chain. All others need no new solution.
func takes_frames(instance_id: String, frames: Dictionary) -> bool:
	if frames.is_empty() or _network == null or _topology.loads.is_empty():
		return false
	var frames_by_root: Dictionary = {}
	_add_frames(frames_by_root, instance_id, frames, _sources)
	_propagate_ws2812b_cascade(frames_by_root, _sources, null)
	return _topology.loads.any(func(edge: Dictionary) -> bool:
		if edge.has("load_key"):
			return false
		var sent: Dictionary = frames_by_root.get(_topology.links.get(edge["part"], ""), {})
		if sent.is_empty():
			return false
		var ground_island: int = _get_root_island(String(sent["ground"]), null)
		var part_island: int = _get_root_island(String(edge["b"]), null)
		if ground_island < 0 or ground_island != part_island:
			return false
		return (edge["load"] as ComponentBehavior).wants_frame(sent["colors"]))


## Forgets what the sketch of a board did, as when it lost its supply.
func clear_mcu_state(instance_id: String) -> void:
	_mcu_boards.erase(instance_id)


## False for a board that has neither USB power nor a supply on its input.
func is_board_powered(instance_id: String) -> bool:
	return _solution.is_board_powered(instance_id)


func has_short_circuit() -> bool:
	return _short_circuit


func get_short_circuit_wire_ids() -> PackedStringArray:
	return _short_circuit_wire_ids.duplicate()


func has_overcurrent() -> bool:
	return not _overcurrent_led_ids.is_empty()


func get_overcurrent_led_ids() -> PackedStringArray:
	return _overcurrent_led_ids.duplicate()


func get_warnings() -> Array[Dictionary]:
	return _warnings + get_damage_warnings() + _ground_warnings


func get_warning_count() -> int:
	return get_warnings().size()


## Parts that are too hot or burned out, the worst first, and relay coils without a flyback diode: { "type": OVERHEATING,
## BURNED_OUT or FLYBACK_MISSING, "severity", "instance_id", "pin_id", "message" }.
func get_damage_warnings() -> Array[Dictionary]:
	var warnings: Array[Dictionary] = []
	for spot: ThermalModel.Spot in _thermal.get_hot_spots():
		var is_dead: bool = spot.is_burned_out
		var where: String = _get_part_name(spot.part_id)
		if not spot.pin_id.is_empty():
			where = tr("%s pin %s") % [where, spot.pin_id]
		warnings.append({
			"type": BURNED_OUT if is_dead else OVERHEATING, "severity": "error" if is_dead else "warning",
			"instance_id": spot.part_id, "pin_id": spot.pin_id,
			"message": (tr("%s burned out: %s") if is_dead else tr("%s is overheating: %s")) % [
				where, spot.burnout_reason if is_dead else spot.reason,
			],
		})
	warnings.append_array(_flyback_warnings.values())
	return warnings


## Circuits that touch without a way back for the current, see GroundChecker.
func get_ground_warnings() -> Array[Dictionary]:
	return _ground_warnings


func _get_part_name(instance_id: String) -> String:
	for comp: ComponentInstance in _topology.components if _topology != null else []:
		if comp.instance_id == instance_id:
			return comp.component_data.get_localized_name()
	return instance_id


## How hot a part is and what is left of it, see ThermalModel.get_state().
func get_thermal_state(instance_id: String) -> Dictionary:
	return _thermal.get_state(instance_id)


func is_burned_out(instance_id: String, pin_id: String = "") -> bool:
	return _thermal.is_burned_out(instance_id, pin_id)


## { "current_a", "input_a", "drop_v", "input_v", "power_w" } of a transistor, see CircuitNetwork.Period. {} for all other parts.
func get_transistor_state(instance_id: String) -> Dictionary:
	return (_solution.transistors.get(instance_id, {}) as Dictionary).duplicate()


## { "is_pulled_in": COM is on NO and not on NC, "coil_v" } of a relay. {} for all other parts.
func get_relay_state(instance_id: String) -> Dictionary:
	return (_solution.relays.get(instance_id, {}) as Dictionary).duplicate()


## Live state of an L298N dual H-bridge driver: { "powered", "vms_v", "logic_5v_v", "channels": [...] }.
func get_driver_state(instance_id: String) -> Dictionary:
	if _topology != null:
		for comp: ComponentInstance in _topology.components:
			if comp.instance_id == instance_id and comp.is_l298n_driver():
				return comp.get_driver_state()
	return _solution.get_state(L298nDriverBehavior.STATE, instance_id).duplicate(true)


## Live state of a ULN2003 4-channel stepper driver: { "powered", "vcc_v", "channels": Array[bool], "currents_ma": Array[float] }.
func get_uln2003_state(instance_id: String) -> Dictionary:
	if _topology != null:
		for comp: ComponentInstance in _topology.components:
			if comp.instance_id == instance_id and comp.is_uln2003_driver():
				return comp.get_uln2003_state()
	return _solution.get_state(Uln2003DriverBehavior.STATE, instance_id).duplicate(true)


## Live state of a 28BYJ-48 stepper motor: { "angle_deg", "total_angle_deg", "half_step_position", "rpm", "coils", ... }.
func get_stepper_state(instance_id: String) -> Dictionary:
	if _topology != null:
		for comp: ComponentInstance in _topology.components:
			if comp.instance_id == instance_id and comp.is_stepper_28byj48():
				return comp.get_stepper_state()
	return _solution.get_state(Stepper28byj48Behavior.STATE, instance_id).duplicate(true)


## Deterministic sub-frame hook called on MCU pin transitions so high-speed stepping (e.g. 15 RPM / delay(2))
## never drops steps inside a frame. Only advances steppers when MNA confirms driver_uln2003 is powered,
## stepper_28byj48.COM is powered, common GND holds, no burnout exists, and COIL1..4 are wired through
## driver_uln2003.OUT1..4 to those MCU input nets. Marks each stepped motor as sub-frame-driven so the
## end-of-frame MNA pass validates power/currents/LEDs without ever double-counting a step.
func notify_mcu_stepper_pins(board_id: String, pin_states: Dictionary, time_sec: float, pulse_len_sec: float = 0.0) -> void:
	if not _running or _short_circuit or _topology == null or board_id.is_empty():
		return
	if not _solution.is_board_powered(board_id) or _solution.dead_parts.has(board_id):
		return
	var board_gnd_root: String = String(_topology.grounds.get(board_id, ""))
	var board_gnd_state: Dictionary = _states_by_root.get(board_gnd_root, {})
	if not board_gnd_state.has("island"):
		return
	var board_gnd_island: int = int(board_gnd_state["island"])

	var driven_roots: Dictionary = {}
	var driven_high: Dictionary = {}
	for pid_var: Variant in pin_states:
		var pid: String = String(pid_var)
		var pin_key: String = CircuitGraph.make_pin_key(board_id, pid)
		if _solution.dead_pins.has(pin_key) or not _topology.has_key(pin_key):
			continue
		var pstate: Dictionary = pin_states[pid_var]
		if int(pstate.get("mode", McuRuntime.MODE_UNSET)) != McuRuntime.MODE_OUTPUT:
			continue
		var root: String = _topology.find(pin_key)
		var pwm: int = int(pstate.get("pwm", -1))
		var is_high: bool = pwm >= McuRuntime.PWM_HIGH_FROM if pwm >= 0 else int(pstate.get("value", 0)) != 0
		driven_roots[root] = true
		driven_high[root] = bool(driven_high.get(root, false)) or is_high
	if driven_roots.is_empty():
		return
	if pulse_len_sec > 0.0 and _step_listener.is_valid():
		var logic_v: float = ComponentData.DEFAULT_LOGIC_V
		for comp: ComponentInstance in _topology.components:
			if comp.instance_id == board_id:
				logic_v = comp.component_data.get_logic_v()
				break
		var v_gnd: float = float(board_gnd_state["voltage_v"])
		var pulse_volts: Dictionary = {}
		for root: String in driven_roots:
			pulse_volts[root] = v_gnd + (logic_v if bool(driven_high.get(root, false)) else 0.0)
		add_bus_pulse(time_sec, pulse_len_sec, pulse_volts)
	if _topology.uln2003_drivers.is_empty() or _topology.steppers.is_empty():
		return

	for stepper: Dictionary in _topology.steppers:
		var sid: String = stepper["instance_id"]
		if _solution.dead_parts.has(sid):
			continue
		var com_root: String = stepper["com_root"]
		var com_state: Dictionary = _states_by_root.get(com_root, {})
		if not com_state.has("island") or int(com_state["island"]) != board_gnd_island:
			continue
		var v_com: float = float(com_state["voltage_v"])
		var stepper_min_v: float = float(stepper["v_min_v"]) - CircuitSolution.MIN_V_TOLERANCE_V
		var coil_roots: Array = stepper["coil_roots"]
		var coils: Array[bool] = [false, false, false, false]
		var touched_by_board: bool = false

		for uln: Dictionary in _topology.uln2003_drivers:
			var uid: String = uln["instance_id"]
			if _solution.dead_parts.has(uid):
				continue
			var uln_sol: Dictionary = _solution.uln2003_drivers.get(uid, {})
			if uln_sol.is_empty() or not bool(uln_sol.get("powered", false)):
				continue
			var uln_gnd_state: Dictionary = _states_by_root.get(uln["gnd_root"], {})
			if not uln_gnd_state.has("island") or int(uln_gnd_state["island"]) != board_gnd_island:
				continue
			if v_com - float(uln_gnd_state["voltage_v"]) < stepper_min_v:
				continue
			var out_roots: Array = uln["out_roots"]
			var in_roots: Array = uln["in_roots"]
			var mna_channels: Array = uln_sol.get("channels", [])
			for ci: int in 4:
				var c_root: String = coil_roots[ci]
				if c_root == com_root:
					continue
				for uj: int in Uln2003DriverBehavior.CHANNEL_COUNT:
					if out_roots[uj] != c_root:
						continue
					var in_root: String = in_roots[uj]
					if driven_roots.has(in_root):
						touched_by_board = true
						if bool(driven_high.get(in_root, false)):
							coils[ci] = true
					elif uj < mna_channels.size() and bool(mna_channels[uj]):
						coils[ci] = true
		if touched_by_board:
			(stepper["behavior"] as Stepper28byj48Behavior).apply_subframe_coils(coils, time_sec)


## True when two pins of an inductive load (e.g. DC motor or relay coil) are protected by either a discrete
## flyback diode or the internal H-bridge clamp diodes of a connected L298N motor driver.
func has_flyback_protection(instance_id: String, pin_a: String, pin_b: String) -> bool:
	if _topology == null:
		return false
	var key_a: String = CircuitGraph.make_pin_key(instance_id, pin_a)
	var key_b: String = CircuitGraph.make_pin_key(instance_id, pin_b)
	if not _topology.has_key(key_a) or not _topology.has_key(key_b):
		return false
	var root_a: String = _topology.find(key_a)
	var root_b: String = _topology.find(key_b)
	if _has_internal_flyback_clamp(root_a, root_b):
		return true
	var ends: Array = [root_a, root_b]
	return _topology.junctions.any(func(junction: Dictionary) -> bool:
		return junction["a"] != junction["k"] and ends.has(junction["a"]) and ends.has(junction["k"]))


## What would harm or stall the real parts although the simulation goes on, such as 9 V on a 5 V module. Each one is
## { "type", "severity", "instance_id", "pin_id", "voltage_v", "message" }, see CompatibilityChecker. Only those of
## one part when an ID is given.
func get_compatibility_warnings(instance_id: String = "") -> Array[Dictionary]:
	return _compatibility_warnings.filter(
		func(warning: Dictionary) -> bool: return instance_id.is_empty() or warning["instance_id"] == instance_id
	)


func get_led_state(instance_id: String) -> Dictionary:
	return _solution.get_state(LightBehavior.STATE, instance_id).duplicate(true)


## { "voltage_v", "current_a" } of a capacitor: what it has stored, and what flows into it. Both count from its first pin. {} for
## all other parts.
func get_capacitor_state(instance_id: String) -> Dictionary:
	for i: int in range(_topology.capacitors.size() if _topology != null else 0):
		if _topology.capacitors[i]["instance_id"] == instance_id:
			return _get_capacitor(i)
	return {}


## What it took to solve the diodes and the steps of the present wiring: { "solves", "iterations", "most_iterations", "failed" }.
func get_solver_stats() -> Dictionary:
	var stats: Dictionary = { "solves": 0, "iterations": 0, "most_iterations": 0, "failed": 0 }
	for network: CircuitNetwork in _topology.networks.values() if _topology != null else []:
		stats["solves"] += network.solve_count
		stats["iterations"] += network.iteration_count
		stats["most_iterations"] = maxi(stats["most_iterations"], network.most_iterations)
		stats["failed"] += network.failed_count
	return stats


## { "active", "voltage_v", "frequency_hz" }, where voltage_v is V_POS - V_NEG (0 if either pin floats) and
## frequency_hz is what it plays (0 while silent).
func get_buzzer_state(instance_id: String) -> Dictionary:
	return _solution.get_state(BuzzerBehavior.STATE, instance_id).duplicate()


## { "powered", "vcc_v", "i2c_connected" }.
func get_oled_state(instance_id: String) -> Dictionary:
	return _solution.get_state(OledBehavior.STATE, instance_id).duplicate()


## Live state of an 8x8 LED matrix (MAX7219), see LedMatrixBehavior.get_matrix_state().
func get_matrix_state(instance_id: String) -> Dictionary:
	return _solution.get_state(LedMatrixBehavior.STATE, instance_id).duplicate(true)


## Live state of a 4-digit 7-segment TM1637 display, see Tm1637Behavior.get_tm1637_state().
func get_tm1637_state(instance_id: String) -> Dictionary:
	return _solution.get_state(Tm1637Behavior.STATE, instance_id).duplicate(true)


## Live state of a 16x2 I2C character LCD, see Lcd16x2Behavior.get_lcd_state().
func get_lcd_state(instance_id: String) -> Dictionary:
	if _topology != null:
		for comp: ComponentInstance in _topology.components:
			if comp.instance_id == instance_id and comp.is_lcd_16x2():
				return comp.get_lcd_state()
	return _solution.get_state(Lcd16x2Behavior.STATE, instance_id).duplicate(true)


## Live state of a 1.8" 160x128 color SPI TFT display, see TftSpiBehavior.get_tft_state().
func get_tft_state(instance_id: String) -> Dictionary:
	if _topology != null:
		for comp: ComponentInstance in _topology.components:
			if comp.instance_id == instance_id and comp.is_tft_spi():
				return comp.get_tft_state()
	return _solution.get_state(TftSpiBehavior.STATE, instance_id).duplicate(true)


## { "powered", "vcc_v", "readable" } of a DS18B20. It is readable while it is powered and nothing else
## holds its DQ line.
func get_sensor_state(instance_id: String) -> Dictionary:
	return _solution.get_state(TemperatureSensorBehavior.STATE, instance_id).duplicate()


## { "powered", "vcc_v", "readable", "temperature_c", "humidity_pct" } of a DHT22 sensor.
func get_dht22_state(instance_id: String) -> Dictionary:
	if _topology != null:
		for comp: ComponentInstance in _topology.components:
			if comp.instance_id == instance_id and comp.is_dht22():
				return comp.get_dht22_state()
	return _solution.get_state(Dht22Behavior.STATE, instance_id).duplicate()


## Reads a DHT22 connected to `board_id`'s `pin_id`. Requires valid power (3.3..5.5 V relative to
## GND), valid common GND between board and sensor, and DATA electrically wired without conflict.
## Returns { "ok": bool, "temperature_c": float, "humidity_pct": float, "instance_id": String }
## with NAN values when unpowered or disconnected (used by DHT.h).
func get_dht22_reading(board_id: String, pin_id: String) -> Dictionary:
	var fail: Dictionary = { "ok": false, "temperature_c": NAN, "humidity_pct": NAN, "instance_id": "" }
	if not _running or _short_circuit or _topology == null or board_id.is_empty() or pin_id.is_empty():
		return fail
	var pin_key: String = CircuitGraph.make_pin_key(board_id, pin_id)
	if not _topology.has_key(pin_key) or _solution.dead_pins.has(pin_key):
		return fail
	var pin_root: String = _topology.find(pin_key)
	for comp: ComponentInstance in _topology.components:
		if not comp.is_dht22():
			continue
		var behavior := comp.get_behavior() as Dht22Behavior
		if not behavior.is_readable:
			continue
		var data_root: String = _topology.find_pin(comp.instance_id, "DATA")
		if data_root != pin_root:
			continue
		if not _bus_manager.has_common_gnd(board_id, comp.instance_id, "GND"):
			continue
		return {
			"ok": true,
			"temperature_c": behavior.get_temperature_c(),
			"humidity_pct": behavior.get_humidity_pct(),
			"instance_id": comp.instance_id,
		}
	return fail


## Live state of an MPU6050 6-axis IMU (GY-521), see Mpu6050Behavior.get_mpu6050_state().
func get_mpu6050_state(instance_id: String) -> Dictionary:
	if _topology != null:
		for comp: ComponentInstance in _topology.components:
			if comp.instance_id == instance_id and comp.is_mpu6050():
				return comp.get_mpu6050_state()
	return _solution.get_state(Mpu6050Behavior.STATE, instance_id).duplicate()


## { "powered", "vcc_v", "driven", "angle_deg" } of a servo. It is driven while it is powered and a
## sketch sends servo pulses on its PWM line; only then its horn moves.
func get_servo_state(instance_id: String) -> Dictionary:
	return _solution.get_state(ServoBehavior.STATE, instance_id).duplicate()


## The readable DS18B20 whose DQ is joined to a pin given by CircuitGraph.make_pin_key(), or null.
func get_sensor_by_key(pin_key: String) -> ComponentInstance:
	if (
		_solution.sensors_by_root.is_empty() or not _topology.has_key(pin_key) or _solution.dead_pins.has(pin_key)
	):
		return null
	var sensor: Variant = _solution.sensors_by_root.get(_topology.find(pin_key))
	return sensor if is_instance_valid(sensor) else null


## { "powered", "vcc_v", "readable" } of an HC-SR04. It is readable while it is powered, TRIG and ECHO are
## on separate nets, no supply or second pin holds TRIG and nothing holds ECHO.
func get_distance_sensor_state(instance_id: String) -> Dictionary:
	return _solution.get_state(DistanceSensorBehavior.STATE, instance_id).duplicate()


## Finds the readable HC-SR04 sensors on a board, given its pin IDs -> CircuitGraph.make_pin_key().
## Returns trigger pin ID -> { echo pin ID -> sensor }. The first sensor placed wins on shared lines.
## ECHO may come through a voltage divider when enough of it is left to read HIGH at `logic_v`.
func get_distance_sensors(pin_keys: Dictionary, logic_v: float = ComponentData.DEFAULT_LOGIC_V) -> Dictionary:
	var found: Dictionary = {}
	if _solution.distance_links.is_empty():
		return found
	var pins_by_root: Dictionary = {}
	for pin_id: String in pin_keys:
		if _topology.has_key(pin_keys[pin_id]) and not _solution.dead_pins.has(pin_keys[pin_id]):
			var root: String = _topology.find(pin_keys[pin_id])
			(pins_by_root.get_or_add(root, []) as Array).append(pin_id)
	for link: Dictionary in _solution.distance_links:
		if not is_instance_valid(link["sensor"]):
			continue
		var echo_pins: Array = (pins_by_root.get(link["echo_root"], []) as Array).duplicate()
		var signal_v: Dictionary = _solution.signals_v.get((link["sensor"] as ComponentInstance).instance_id, {})
		for root: String in signal_v:
			if root != link["echo_root"] and signal_v[root] >= logic_v * MCU_HIGH_RATIO:
				echo_pins.append_array(pins_by_root.get(root, []))
		for trig_pin: String in pins_by_root.get(link["trig_root"], []):
			if not link["trig_driver"] in ["", pin_keys[trig_pin]]:
				continue
			for echo_pin: String in echo_pins:
				var echoes: Dictionary = found.get_or_add(trig_pin, {})
				if not echoes.has(echo_pin):
					echoes[echo_pin] = link["sensor"]
	return found


func get_pin_state(instance_id: String, pin_id: String) -> Dictionary:
	return _solution.get_pin_state(instance_id, pin_id)


## Voltage on a pin given by CircuitGraph.make_pin_key(), or NAN while it floats. With `ground_key` it is the voltage above that
## pin, and NAN as well when the two belong to separate circuits.
func get_voltage_by_key(pin_key: String, ground_key: String = "") -> float:
	if not _solution.pin_states.has(pin_key):
		return NAN
	var state: Dictionary = _solution.pin_states[pin_key]
	if ground_key.is_empty():
		return NAN if state["state"] == "floating" else float(state["voltage_v"])
	return CircuitSolution.get_difference_v(state, _solution.pin_states.get(ground_key, {}))


## What a sketch reads: get_voltage_by_key(), or NAN on a pin that burned out.
func get_input_voltage(pin_key: String, ground_key: String) -> float:
	return NAN if _solution.dead_pins.has(pin_key) else get_voltage_by_key(pin_key, ground_key)


func get_pin_state_label(instance_id: String, pin_id: String) -> String:
	return String(get_pin_state(instance_id, pin_id).get("label", tr("Floating")))


## Reads the whole wiring, solves the circuit and updates all 3D LED / button / power visuals. No time passes.
func evaluate(
	components: Array[ComponentInstance],
	wires: Array[WireInstance],
	graph: CircuitGraph = null
) -> void:
	_clear_eval_state()
	if _topology != null:
		_charges_v.clear()
		for i: int in range(_topology.capacitors.size()):
			_charges_v[_topology.capacitors[i]["instance_id"]] = _capacitor_v[i]
	_topology = null
	_network = null
	if not _running:
		return

	var comp_list: Array[ComponentInstance] = _live_components(components)
	var live_wires: Array[WireInstance] = _live_wires(wires, comp_list)

	for comp: ComponentInstance in comp_list:
		comp.get_behavior().sync_controls(self)

	_topology = _build_topology(comp_list, live_wires, graph)
	topology_build_count += 1
	_capacitor_v.clear()
	for capacitor: Dictionary in _topology.capacitors:
		_capacitor_v.append(_charges_v.get(capacitor["instance_id"], 0.0))
	_step_start_v = _capacitor_v.duplicate()
	var part_ids: Dictionary = {}
	for comp: ComponentInstance in comp_list:
		part_ids[comp.instance_id] = true
	_thermal.keep_parts(part_ids)
	for relay_id: String in _relays.keys():
		if not part_ids.has(relay_id):
			_relays.erase(relay_id)
			_flyback_warnings.erase(relay_id)
	for relay: Dictionary in _topology.relays:
		if _has_flyback_diode(relay):
			_flyback_warnings.erase(relay["instance_id"])
	_solve_topology()


## Solves again after set_mcu_state() only, which is much cheaper than evaluate(). Returns false when
## parts are gone since the last evaluate(), so that one is needed.
func evaluate_mcu_pins() -> bool:
	if not _running or _topology == null:
		return false
	for comp_var: Variant in _topology.components:
		if not is_instance_valid(comp_var) or (comp_var as Node).is_queued_for_deletion():
			return false
	_step_start_v = _capacitor_v.duplicate()
	_clear_eval_state()
	_solve_topology()
	return true


# ---------------------------------------------------------------------------
# Time
# ---------------------------------------------------------------------------
## Moves the capacitors, relays and temperatures on by `dt_sec` in steps of 1 ms and lets all parts react to the result. What is
## left over of a step waits for the next call. When `budget_usec` (0 = no limit) is used up, the rest waits as well, up to
## MAX_BACKLOG_USEC. Returns true when something changed. The first call also sets the capacitors free, so step_circuit(0.0) shows
## the circuit at the moment it is switched on. While sketches run, McuSimulation.advance() takes the steps instead.
func step_circuit(dt_sec: float, budget_usec: int = 0) -> bool:
	if not _running or _topology == null:
		return false
	var has_begun: bool = not _in_time and not _topology.capacitors.is_empty()
	_in_time = true
	if has_begun and not evaluate_mcu_pins():
		return false
	if _network == null:
		_pending_usec = 0.0
		# Without a supply, what turns runs down
		_move_parts(maxf(dt_sec, 0.0))
		return refresh_parts() or has_begun
	var deadline_usec: int = Time.get_ticks_usec() + budget_usec
	_pending_usec += maxf(dt_sec, 0.0) * 1000000.0
	if budget_usec > 0:
		_pending_usec = minf(_pending_usec, MAX_BACKLOG_USEC)
	while _pending_usec > STEP_USEC - 0.001 and _network != null:
		var steps: int = 1
		if _topology.capacitors.is_empty() or (
			not _step(_step_listener.is_valid() or not _topology.unpowered_inputs.is_empty()) and _capacitor_v == _step_start_v
		):
			# No voltage moves any more, so all steps look the same until a relay switches or a part burns out
			steps = _get_steps_to_event(floori((_pending_usec + 0.001) / STEP_USEC))
		_pending_usec -= STEP_USEC * steps
		_count_steps(steps)
		_advance_parts(steps)
		if budget_usec > 0 and Time.get_ticks_usec() >= deadline_usec:
			break
	return refresh_parts() or has_begun


## One step of 1 ms for McuSimulation. Returns true when voltages on pins changed. get_voltage_by_key() has them already, all else
## waits for refresh_parts().
func step_pins() -> bool:
	if not _in_time or _network == null:
		return false
	var has_moved: bool = not _topology.capacitors.is_empty() and _step(true)
	_count_steps(1)
	return _network != null and _advance_parts(1) or has_moved


func _count_steps(steps: int) -> void:
	if _network != null and _step_listener.is_valid():
		_step_listener.call(_step_count, steps)
	_step_count += steps
	_move_parts(steps * CircuitNetwork.STEP_SEC)


## Motors do not change the circuit by turning, so this needs no solution.
func _move_parts(sec: float) -> void:
	if sec > 0.0:
		for mover: ComponentBehavior in _topology.movers:
			_has_news = mover.advance_motion(sec) or _has_news


## Lets all parts react to the steps since the last time. Returns false when there was nothing new.
func refresh_parts() -> bool:
	if not _in_time:
		return false
	var is_alarming: bool = _thermal.is_alarming()
	# Once more after the alarm, so that the smoke stops
	var has_changed: bool = _has_news or is_alarming or _was_alarming
	_has_news = false
	_was_alarming = is_alarming
	if _network != null and _capacitor_v != _reported_v:
		_clear_eval_state()
		_solve_topology()
		has_changed = true
	if has_changed:
		_show_heat()
	if _topology != null:
		for comp: ComponentInstance in _topology.components:
			var behavior: ComponentBehavior = comp.get_behavior()
			if behavior is Lcd16x2Behavior and (behavior as Lcd16x2Behavior).is_display_dirty():
				(behavior as Lcd16x2Behavior).flush_display()
				(behavior as Lcd16x2Behavior)._report(_solution)
			elif behavior is TftSpiBehavior and (behavior as TftSpiBehavior).is_display_dirty():
				(behavior as TftSpiBehavior).flush_display()
				(behavior as TftSpiBehavior)._report(_solution)
	return has_changed


# ---------------------------------------------------------------------------
# Heat and relays
# ---------------------------------------------------------------------------
## Lets this much time pass for the temperatures, relays and modules with an output of their own, whose loads do not change
## meanwhile. Returns true when a contact or output switched or a part burned out. Then the circuit is solved again, on the same
## step and without another look at the wiring.
func _advance_parts(steps: int) -> bool:
	if _load_age > 0:
		_measure_loads()
	var sec: float = steps * CircuitNetwork.STEP_SEC
	var has_switched: bool = _advance_relays(sec)
	for output: Dictionary in _topology.signal_outputs:
		has_switched = (output["behavior"] as ComponentBehavior).advance_time(sec) or has_switched
	for timed: ComponentBehavior in _topology.timed_behaviors:
		has_switched = timed.advance_time(sec) or has_switched
	var burned: ThermalModel.Spot = _thermal.advance(sec)
	if burned == null and not has_switched:
		return false
	if burned != null:
		_break_part(burned)
	_step_start_v = _capacitor_v.duplicate()
	_clear_eval_state()
	_solve_topology()
	_has_news = true
	return true


## How many of the next `most` steps can be taken at once before something happens.
func _get_steps_to_event(most: int) -> int:
	if _load_age > 0:
		_measure_loads(true)
	var sec: float = _thermal.get_sec_to_burnout()
	for i: int in range(_coils_v.size()):
		var state: RelayState = _relays[_topology.relays[i]["instance_id"]]
		if _get_relay_target(i, state) != state.is_pulled_in:
			sec = minf(sec, float(_topology.relays[i]["delay_sec"]) - state.wait_sec)
	for output: Dictionary in _topology.signal_outputs:
		sec = minf(sec, (output["behavior"] as ComponentBehavior).get_sec_to_change())
	for timed: ComponentBehavior in _topology.timed_behaviors:
		sec = minf(sec, timed.get_sec_to_change())
	return clampi(ceili(sec / CircuitNetwork.STEP_SEC - 0.000001), 1, maxi(most, 1)) if is_finite(sec) else maxi(most, 1)


## While capacitors move, every few steps are enough, unless it `must` be now.
func _measure_loads(must: bool = false) -> void:
	if not must and _load_age > 1 and _load_age <= LOAD_STEPS:
		_load_age += 1
		return
	_load_age = 0
	var loads: Dictionary = _network.get_loads(_sources.all)
	_coils_v = loads["coils_v"]
	_topology.overloads.measure(_thermal, loads, _sources.all, _capacitor_v, _solution.h_bridges, _solution.uln2003_drivers)


## Moves the contacts whose coil has wanted it for long enough.
func _advance_relays(sec: float) -> bool:
	var has_switched: bool = false
	for i: int in range(_coils_v.size()):
		var relay: Dictionary = _topology.relays[i]
		var state: RelayState = _relays[relay["instance_id"]]
		if state.is_coil_on and _coils_v[i] <= float(relay["drop_out_v"]):
			state.is_coil_on = false
			_check_flyback(relay)
		elif _coils_v[i] >= float(relay["pull_in_v"]):
			state.is_coil_on = true
		if _get_relay_target(i, state) == state.is_pulled_in:
			state.wait_sec = 0.0
			continue
		state.wait_sec += sec
		if state.wait_sec >= float(relay["delay_sec"]) - 0.000001:
			state.wait_sec = 0.0
			state.is_pulled_in = not state.is_pulled_in
			has_switched = true
			relay_switched.emit(relay["instance_id"])
	return has_switched


## Where the coil pulls the contacts. Between its two limits it only holds what it has.
func _get_relay_target(index: int, state: RelayState) -> bool:
	var relay: Dictionary = _topology.relays[index]
	if _coils_v[index] >= float(relay["pull_in_v"]):
		return true
	return state.is_pulled_in and _coils_v[index] > float(relay["drop_out_v"])


## A coil that is switched off drives its current on, at whatever voltage that takes, unless a diode lets it run out.
func _check_flyback(relay: Dictionary) -> void:
	if _has_flyback_diode(relay):
		return
	_has_news = true
	_flyback_warnings[relay["instance_id"]] = {
		"type": FLYBACK_MISSING, "severity": "warning", "instance_id": relay["instance_id"], "pin_id": "",
		"message": tr("%s: its coil made a voltage spike when it was switched off. Put a 1N4007 across COIL1 and COIL2.")
			% _get_part_name(relay["instance_id"]),
	}


func _has_flyback_diode(relay: Dictionary) -> bool:
	if _has_internal_flyback_clamp(relay["coil_a"], relay["coil_b"]):
		return true
	var ends: Array = [relay["coil_a"], relay["coil_b"]]
	return _topology.junctions.any(func(junction: Dictionary) -> bool:
		return junction["a"] != junction["k"] and ends.has(junction["a"]) and ends.has(junction["k"]))


## Recognizes inductive loads connected to an active L298N (OUT1..OUT4 / VMS / GND) or ULN2003
## (OUT1..OUT4 / COM / VCC / GND) as protected by internal clamp diodes (zero false flyback_missing warnings).
func _has_internal_flyback_clamp(root_a: String, root_b: String) -> bool:
	if _topology == null:
		return false
	for hb: Dictionary in _topology.h_bridges:
		if _solution.dead_parts.has(hb["instance_id"]):
			continue
		var clamped: Array = [hb["vms_root"], hb["gnd_root"]]
		for ch: Dictionary in hb["channels"]:
			clamped.append(ch["out1_root"])
			clamped.append(ch["out2_root"])
		if clamped.has(root_a) and clamped.has(root_b):
			return true
	for uln: Dictionary in _topology.uln2003_drivers:
		if _solution.dead_parts.has(uln["instance_id"]):
			continue
		var clamped: Array = [uln["com_root"], uln["vcc_root"], uln["gnd_root"]]
		for out_r: String in uln["out_roots"]:
			clamped.append(out_r)
		if clamped.has(root_a) and clamped.has(root_b):
			return true
	return false


## Cuts a part, or one pin of a board, out of the circuit. The nodes stay as they are.
func _break_part(spot: ThermalModel.Spot) -> void:
	if spot.pin_id.is_empty():
		_remove_dead_part(spot.part_id)
	_topology.networks.clear()
	burned_out.emit(spot.part_id, spot.pin_id)


func _remove_dead_part(instance_id: String) -> void:
	for i: int in range(_topology.capacitors.size() - 1, -1, -1):
		if _topology.capacitors[i]["instance_id"] == instance_id and i < _capacitor_v.size():
			_capacitor_v.remove_at(i)
	_topology.remove_part(instance_id)


## Smoke and burn marks, also for parts that have just cooled down.
func _show_heat() -> void:
	var hot: Dictionary = {}
	for spot: ThermalModel.Spot in _thermal.get_hot_spots():
		hot[spot.part_id] = true
	for comp: ComponentInstance in _topology.components:
		if hot.has(comp.instance_id) or _shown_hot.has(comp.instance_id):
			comp.show_heat(_thermal.get_state(comp.instance_id))
	_shown_hot = hot


# ---------------------------------------------------------------------------
# Steps
# ---------------------------------------------------------------------------
## Returns false when the voltages of this step are those of the last one.
func _step(with_pins: bool) -> bool:
	var is_new: bool = _capacitor_v != _step_start_v
	if is_new and _load_age == 0:
		_load_age = 2
	_step_start_v = _capacitor_v.duplicate()
	_network.set_capacitor_volts(_step_start_v)
	if is_new and with_pins and not _move_pins():
		# Other nodes float now, or a board got its supply or lost it
		_clear_eval_state()
		_solve_topology()
		if _network == null:
			return true
	_capacitor_a = _network.get_capacitor_currents(_sources.all)
	for i: int in range(_capacitor_v.size()):
		var rise_v: float = _capacitor_a[i] * CircuitNetwork.STEP_SEC / float(_topology.capacitors[i]["farad"])
		if absf(rise_v) > SETTLED_V:
			_capacitor_v[i] += rise_v
	return is_new


## Writes the voltages of the present step into the pin states. Returns false when more than voltages changed.
func _move_pins() -> bool:
	var volts: Dictionary = _network.get_average_volts(_sources.all)
	if volts.is_empty():
		return false
	for board_id: String in _topology.unpowered_inputs:
		var is_supplied: bool = not _solution.dead_parts.has(board_id) and _is_input_supplied(
			_topology.unpowered_inputs[board_id], volts, _network.get_islands_by_root()
		)
		if is_supplied != _solution.is_board_powered(board_id):
			return false
	for output: Dictionary in _topology.signal_outputs:
		if (
			_is_output_supplied(output, volts, _network.get_islands_by_root())
			!= _solution.powered_outputs.has(output["instance_id"])
		):
			return false
	for root: String in volts:
		if _states_by_root.has(root):
			_states_by_root[root]["voltage_v"] = volts[root]
	return true


func _get_capacitor(index: int) -> Dictionary:
	return { "voltage_v": _capacitor_v[index], "current_a": _capacitor_a[index] if index < _capacitor_a.size() else 0.0 }


## Everything that stays the same while only sketches change their pins.
func _build_topology(
	comp_list: Array[ComponentInstance], live_wires: Array[WireInstance], graph: CircuitGraph
) -> CircuitTopology:
	# Step 1: Zero-impedance supernodes (internal_nets + solder + wires + buttons)
	var topology: CircuitTopology = _build_supernodes(comp_list, live_wires)
	if graph != null and graph.has_short_circuit():
		topology.has_graph_short = true
		topology.graph_short_wire_ids = graph.get_short_circuit_wire_ids()
	for key: String in topology.get_keys():
		(topology.pins.get_or_add(topology.find(key), []) as Array).append(key)
	for wire: WireInstance in live_wires:
		var contact_keys: PackedStringArray = wire.get_contact_keys()
		if contact_keys.is_empty():
			continue
		var root: String = topology.find(contact_keys[0])
		(topology.wire_ids.get_or_add(root, []) as Array).append(wire.wire_data.wire_id)

	for contact: PackedStringArray in CircuitGraph.get_mount_contacts(comp_list):
		topology.mount_roots[topology.find(contact[0])] = true

	# Step 2: Gather direct power/GND sources and the nodes where power and gnd pins are wired together
	_collect_sources(topology)

	# Step 3: Collect resistances, diode junctions, capacitors, and the nodes that the parts look at
	topology.resistor_edges = _collect_resistor_edges(topology, true)
	topology.loads = topology.resistor_edges.filter(func(edge: Dictionary) -> bool: return edge.has("load"))
	for comp: ComponentInstance in comp_list:
		var behavior: ComponentBehavior = comp.get_behavior()
		for junction: Dictionary in behavior.get_junctions():
			_append_junction(topology, comp, junction)
		var capacitor: Dictionary = behavior.get_capacitor()
		if not capacitor.is_empty():
			topology.capacitors.append({
				"instance_id": comp.instance_id,
				"a": topology.find_pin(comp.instance_id, capacitor["a"]),
				"b": topology.find_pin(comp.instance_id, capacitor["b"]),
				"farad": capacitor["farad"],
				"ohm": capacitor["ohm"],
			})
		if behavior.needs_external_power() and not comp.component_data.get_external_power().is_empty():
			topology.unpowered_inputs[comp.instance_id] = _find_input(topology, comp)
		var peak_pins: PackedStringArray = behavior.get_peak_pins()
		if not peak_pins.is_empty():
			topology.peak_roots[comp.instance_id] = [
				topology.find_pin(comp.instance_id, peak_pins[0]),
				topology.find_pin(comp.instance_id, peak_pins[1]),
			]
		var transistor: Dictionary = behavior.get_transistor()
		if not transistor.is_empty():
			topology.transistors.append({
				"instance_id": comp.instance_id, "model": transistor["model"],
				"a": topology.find_pin(comp.instance_id, transistor["a"]),
				"b": topology.find_pin(comp.instance_id, transistor["b"]),
				"c": topology.find_pin(comp.instance_id, transistor["c"]),
			})
		var relay: Dictionary = behavior.get_relay().duplicate()
		if not relay.is_empty():
			for end: String in ["coil_a", "coil_b", "com", "no", "nc"]:
				relay[end] = topology.find_pin(comp.instance_id, relay[end])
			relay["instance_id"] = comp.instance_id
			topology.relays.append(relay)
		var hb: Dictionary = behavior.get_h_bridge()
		if not hb.is_empty() and _is_part_connected(topology, comp):
			var ch_list: Array[Dictionary] = []
			for ci: int in range((hb["channels"] as Array).size()):
				var ch: Dictionary = (hb["channels"] as Array)[ci]
				ch_list.append({
					"en_root": topology.find_pin(comp.instance_id, ch["en"]),
					"in1_root": topology.find_pin(comp.instance_id, ch["in1"]),
					"in2_root": topology.find_pin(comp.instance_id, ch["in2"]),
					"out1_root": topology.find_pin(comp.instance_id, ch["out1"]),
					"out2_root": topology.find_pin(comp.instance_id, ch["out2"]),
					"node_a": CircuitGraph.make_pin_key(comp.instance_id, "%s_%d_a" % [H_BRIDGE_NODE_PREFIX, ci]),
					"node_b": CircuitGraph.make_pin_key(comp.instance_id, "%s_%d_b" % [H_BRIDGE_NODE_PREFIX, ci]),
				})
			topology.h_bridges.append({
				"instance_id": comp.instance_id,
				"behavior": behavior,
				"vms_root": topology.find_pin(comp.instance_id, hb["vms"]),
				"gnd_root": topology.find_pin(comp.instance_id, hb["gnd"]),
				"v5_root": topology.find_pin(comp.instance_id, hb["v5"]),
				"v_min_v": float(hb["v_min_v"]),
				"v_reg_min_v": float(hb["v_reg_min_v"]),
				"v_5v_min_v": float(hb["v_5v_min_v"]),
				"v_drop_v": float(hb["v_drop_v"]),
				"r_leg_ohm": float(hb["r_on_ohm"]) * 0.5,
				"v_ih_v": float(hb["v_ih_v"]),
				"quiescent_a": float(hb["quiescent_a"]),
				"max_channel_ma": float(hb["max_channel_ma"]),
				"v_max_burn_v": float(hb["v_max_burn_v"]),
				"channels": ch_list,
			})
		var uln: Dictionary = behavior.get_uln2003_driver()
		if not uln.is_empty() and _is_part_connected(topology, comp):
			var in_roots: Array[String] = []
			var out_roots: Array[String] = []
			var sink_nodes: Array[String] = []
			for ci: int in range(Uln2003DriverBehavior.CHANNEL_COUNT):
				in_roots.append(topology.find_pin(comp.instance_id, (uln["inputs"] as PackedStringArray)[ci]))
				out_roots.append(topology.find_pin(comp.instance_id, (uln["outputs"] as PackedStringArray)[ci]))
				sink_nodes.append(CircuitGraph.make_pin_key(comp.instance_id, "%s_%d" % [ULN_NODE_PREFIX, ci]))
			topology.uln2003_drivers.append({
				"instance_id": comp.instance_id,
				"behavior": behavior,
				"vcc_root": topology.find_pin(comp.instance_id, uln["vcc"]),
				"gnd_root": topology.find_pin(comp.instance_id, uln["gnd"]),
				"com_root": topology.find_pin(comp.instance_id, uln["com"]),
				"in_roots": in_roots,
				"out_roots": out_roots,
				"sink_nodes": sink_nodes,
				"v_min_v": float(uln["v_min_v"]),
				"v_sat_v": float(uln["v_sat_v"]),
				"r_on_ohm": float(uln["r_on_ohm"]),
				"v_ih_v": float(uln["v_ih_v"]),
				"max_channel_ma": float(uln["max_channel_ma"]),
				"v_max_burn_v": float(uln["v_max_burn_v"]),
			})
		if behavior is Stepper28byj48Behavior and _is_part_connected(topology, comp):
			var coil_roots: Array[String] = []
			for cpin: String in Stepper28byj48Behavior.COIL_PINS:
				coil_roots.append(topology.find_pin(comp.instance_id, cpin))
			topology.steppers.append({
				"instance_id": comp.instance_id,
				"behavior": behavior,
				"com_root": topology.find_pin(comp.instance_id, "COM"),
				"coil_roots": coil_roots,
				"v_min_v": comp.component_data.get_sim_float("v_min_v", Stepper28byj48Behavior.DEFAULT_V_MIN_V),
			})
		var output: Dictionary = behavior.get_signal_output()
		if not output.is_empty():
			topology.signal_outputs.append({
				"instance_id": comp.instance_id, "behavior": behavior,
				"node": CircuitGraph.make_pin_key(comp.instance_id, OUTPUT_NODE),
				"out": topology.find_pin(comp.instance_id, output["pin"]),
				"supply": topology.find_pin(comp.instance_id, comp.component_data.get_supply_pin()),
				"ground": topology.find_pin(comp.instance_id, comp.component_data.get_return_pin()),
				"volts": float(output["volts"]), "ohm": float(output["ohm"]), "min_v": comp.component_data.get_sim_float("min_v"),
			})
		if behavior.has_timed_state():
			topology.timed_behaviors.append(behavior)
		if behavior.has_motion():
			topology.movers.append(behavior)
		var link: Variant = behavior.link(topology)
		if link != null:
			topology.links[comp.instance_id] = link
	topology.compatibility = CompatibilityChecker.create(topology)
	topology.ground_checker = GroundChecker.create(topology)
	for comp: ComponentInstance in comp_list:
		if _thermal.is_burned_out(comp.instance_id):
			topology.remove_part(comp.instance_id)
	topology.overloads = OverloadChecker.create(topology)
	return topology


## Step 2: Supplies, rails and GND pins, and the nodes where power and gnd pins are wired together.
static func _collect_sources(topology: CircuitTopology) -> void:
	# Node -> SupplyLoops.Contacts
	var contacts: Dictionary = {}
	for comp: ComponentInstance in topology.components:
		var behavior: ComponentBehavior = comp.get_behavior()
		var supply: Dictionary = behavior.get_supply()
		var rails: Dictionary = {} if not supply.is_empty() else behavior.get_rails()
		if not supply.is_empty():
			topology.add_supply(comp, supply)
		for pin: Dictionary in comp.component_data.pins:
			var pin_id: String = pin["id"]
			var type: String = pin["type"]
			var is_end: bool = not supply.is_empty() and pin_id in [supply["pos"], supply["neg"]]
			if not type in [CircuitGraph.TYPE_POWER, CircuitGraph.TYPE_GND] and not rails.has(pin_id) and not is_end:
				continue
			var root: String = topology.find_pin(comp.instance_id, pin_id)
			if topology.wire_ids.has(root) or topology.mount_roots.has(root):
				if not contacts.has(root):
					contacts[root] = SupplyLoops.Contacts.new()
				(contacts[root] as SupplyLoops.Contacts).add(comp.instance_id, pin_id, type, supply)
			if rails.has(pin_id):
				topology.rails.append({ "root": root, "volts": rails[pin_id], "board_id": comp.instance_id })
				if rails[pin_id] <= 0.0 and not topology.grounds.has(comp.instance_id):
					topology.grounds[comp.instance_id] = root
			elif type == CircuitGraph.TYPE_GND and comp.is_mcu_board() and not topology.grounds.has(comp.instance_id):
				topology.grounds[comp.instance_id] = root
		if not topology.grounds.has(comp.instance_id) and (not rails.is_empty() or comp.is_mcu_board()):
			topology.grounds[comp.instance_id] = CircuitGraph.make_pin_key(comp.instance_id, INNER_GROUND_NODE)
	topology.sort_supply_references()
	for root: String in contacts:
		if (contacts[root] as SupplyLoops.Contacts).is_short():
			topology.wired_short_roots.append(root)


## Solves the circuit for the rails plus whatever the sketches drive, and updates every visual.
## Boards without USB power start switched off: their rails and signal pins are no sources. So the first pass solves the
## supplies around them. It starts every board that gets a valid voltage on its input, and the next pass solves the
## circuit with its rails and pins, all within this one call. The outputs of modules start in the same way. Last come the parts whose
## load depends on what a sketch sends them: one more pass when it changed.
func _solve_topology() -> void:
	var topology: CircuitTopology = _topology
	var solution: CircuitSolution = _solution
	solution.topology = topology
	for comp: ComponentInstance in topology.components:
		var is_dead: bool = _thermal.is_burned_out(comp.instance_id)
		if is_dead:
			solution.dead_parts[comp.instance_id] = true
		if comp.get_behavior().needs_external_power() or (is_dead and comp.is_mcu_board()):
			solution.unpowered_boards[comp.instance_id] = true
	for spot: ThermalModel.Spot in _thermal.get_hot_spots():
		if spot.is_burned_out and not spot.pin_id.is_empty():
			solution.dead_pins[ThermalModel.get_key(spot.part_id, spot.pin_id)] = spot.part_id
	var contacts := PackedByteArray()
	for relay: Dictionary in topology.relays:
		contacts.append(int((_relays.get_or_add(relay["instance_id"], RelayState.new()) as RelayState).is_pulled_in))

	_contacts = contacts
	_network = null
	_states_by_root.clear()
	_reported_v = _capacitor_v.duplicate()
	_h_bridge_drive.clear()
	_uln_drive.clear()
	for hb: Dictionary in topology.h_bridges:
		(hb["behavior"] as L298nDriverBehavior).set_supply_load_ohm(L298nDriverBehavior.IDLE_OHM)
	var hb_passes: int = 0
	var hb_unloaded_powered: Dictionary = {}
	var uln_passes: int = 0
	var uln_unloaded_powered: Dictionary = {}
	var sources: Sources = _gather_sources()
	var period: CircuitNetwork.Period = null
	var has_updated_loads: bool = topology.loads.is_empty()
	while sources.short_roots.is_empty() and not topology.has_graph_short:
		_network = _get_network(sources)
		_network.set_contacts(contacts)
		if not topology.loads.is_empty():
			_network.set_loads(_get_load_ohms())
		_network.set_capacitor_volts(_step_start_v)
		period = _network.solve_period(sources.all)
		if _start_supplied_boards(period) or _start_supplied_outputs(period):
			sources = _gather_sources()
			continue
		if not topology.h_bridges.is_empty() and hb_passes < H_BRIDGE_MAX_PASSES:
			if _step_h_bridges(period, hb_passes, hb_unloaded_powered):
				hb_passes += 1
				sources = _gather_sources()
				continue
		if not topology.uln2003_drivers.is_empty() and uln_passes < ULN_MAX_PASSES:
			if _step_uln2003_drivers(period, uln_unloaded_powered):
				uln_passes += 1
				sources = _gather_sources()
				continue
		if has_updated_loads:
			break
		has_updated_loads = true
		if not _update_loads(sources, period):
			break
	for board: Dictionary in _mcu_boards.values():
		board["frames"] = {}

	_sources = sources
	solution.drivers = sources.drivers
	solution.servo_angles_deg = sources.servo_angles_deg
	solution.tones_hz = _spread_over_resistors(sources.tones_hz, sources)
	for board_id: String in _mcu_boards:
		if solution.is_board_powered(board_id):
			solution.mcu_boards[board_id] = _mcu_boards[board_id]
	if topology.has_graph_short or not sources.short_roots.is_empty():
		_network = null
		_thermal.clear_loads()
		_coils_v.clear()
		_cut_power(sources.short_roots, sources.fault_a)
		_bus_manager.sync_circuit(self, topology, _solution, null)
		return
	if _network.is_timed():
		_capacitor_a = _network.get_capacitor_currents(sources.all)
	for i: int in range(topology.capacitors.size()):
		solution.capacitors[topology.capacitors[i]["instance_id"]] = _get_capacitor(i)
	for i: int in range(topology.transistors.size()):
		solution.transistors[topology.transistors[i]["instance_id"]] = period.transistors[i]
	for i: int in range(topology.relays.size()):
		var relay: Dictionary = topology.relays[i]
		solution.relays[relay["instance_id"]] = {
			"is_pulled_in": contacts[i] == 1,
			"coil_v": float(period.eff_v.get(relay["coil_a"], 0.0)) - float(period.eff_v.get(relay["coil_b"], 0.0)),
		}
	solution.supplies = period.supplies
	solution.peaks_v = period.peaks_v
	solution.highest_v = period.highest_v
	if not topology.h_bridges.is_empty():
		_finalize_h_bridges(period)
	if not topology.uln2003_drivers.is_empty():
		_finalize_uln2003_drivers(period)
	_report_pin_states(sources, period)
	_update_parts(sources, period)
	_bus_manager.sync_circuit(self, topology, solution, sources)


func _get_load_ohms() -> PackedFloat64Array:
	var ohms := PackedFloat64Array()
	for edge: Dictionary in _topology.loads:
		var behavior := edge["load"] as ComponentBehavior
		ohms.append(behavior.get_section_load_ohm(edge["load_key"]) if edge.has("load_key") else behavior.get_load_ohm())
	return ohms


## Hands the parts with a changing load their voltage and the frames that have just arrived. Data needs a common ground, like any
## other signal. Propagates WS2812B DOUT -> DIN cascade frames cleanly across chained rings and strips. Returns true when a load changed.
func _update_loads(sources: Sources, period: CircuitNetwork.Period) -> bool:
	var frames_by_root: Dictionary = {}
	for board_id: String in _mcu_boards:
		if _solution.is_board_powered(board_id):
			_add_frames(frames_by_root, board_id, _mcu_boards[board_id]["frames"], sources)
	_propagate_ws2812b_cascade(frames_by_root, sources, period)
	var has_changed: bool = false
	for edge: Dictionary in _topology.loads:
		if edge.has("load_key"):
			continue
		var supply_v: float = float(period.eff_v.get(edge["a"], 0.0)) - float(period.eff_v.get(edge["b"], 0.0))
		var sent: Dictionary = frames_by_root.get(_topology.links.get(edge["part"], ""), {})
		var colors := PackedInt32Array()
		if not sent.is_empty() and period.islands.get(sent["ground"], -1) == period.islands.get(edge["b"], -2):
			colors = sent["colors"]
		var load_behavior := edge["load"] as ComponentBehavior
		if load_behavior is TftSpiBehavior:
			has_changed = (load_behavior as TftSpiBehavior).update_backlight(period, _topology) or has_changed
		has_changed = load_behavior.update_load(supply_v, colors) or has_changed
	return has_changed


## Island index of a net root from either the active Period or the last reported pin states (-1 when unknown).
func _get_root_island(root: String, period: CircuitNetwork.Period) -> int:
	if root.is_empty():
		return -1
	if period != null:
		return int(period.islands.get(root, -1))
	var state: Dictionary = _states_by_root.get(root, {})
	return int(state.get("island", -1))


## Propagates overflow pixels (led_count..N-1) from powered WS2812B parts with a DOUT pin (e.g. ws2812b_ring_12)
## to downstream DIN nets while verifying common GND and guarding against DOUT -> DIN feedback cycles.
func _propagate_ws2812b_cascade(
	frames_by_root: Dictionary, sources: Sources, period: CircuitNetwork.Period
) -> void:
	if frames_by_root.is_empty() or _topology == null:
		return
	var propagated: Dictionary = {}
	var progressed: bool = true
	while progressed:
		progressed = false
		for edge: Dictionary in _topology.loads:
			var part_id: String = String(edge["part"])
			if propagated.has(part_id):
				continue
			if not edge["load"] is Ws2812bBehavior:
				continue
			var ws := edge["load"] as Ws2812bBehavior
			if not ws.has_dout():
				continue
			var din_root: String = String(_topology.links.get(part_id, ""))
			var sent: Dictionary = frames_by_root.get(din_root, {})
			if sent.is_empty():
				continue
			var sent_island: int = _get_root_island(String(sent["ground"]), period)
			var part_island: int = _get_root_island(String(edge["b"]), period)
			if sent_island < 0 or sent_island != part_island:
				continue
			var supply_v: float = (
				float(period.eff_v.get(edge["a"], 0.0)) - float(period.eff_v.get(edge["b"], 0.0))
				if period != null else ws.vcc_v
			)
			if not ws._is_listening(supply_v):
				continue
			propagated[part_id] = true
			var cascade: PackedInt32Array = ws.get_cascade_frame(sent["colors"])
			if cascade.is_empty():
				continue
			var dout_key: String = CircuitGraph.make_pin_key(part_id, "DOUT")
			if _solution.dead_pins.has(dout_key) or not _topology.has_key(dout_key):
				continue
			var dout_root: String = _topology.find(dout_key)
			if dout_root == din_root:
				continue
			var spread: Dictionary = _spread_over_resistors(
				{ dout_root: { "colors": cascade, "ground": edge["b"] } }, sources
			)
			for r: String in spread:
				if not frames_by_root.has(r):
					frames_by_root[r] = spread[r]
					progressed = true


## Adds node -> { "colors", "ground" } for every node that these frames reach. Like a tone they pass through resistors.
func _add_frames(frames_by_root: Dictionary, board_id: String, frames: Dictionary, sources: Sources) -> void:
	for pin_id: String in frames:
		var pin_key: String = CircuitGraph.make_pin_key(board_id, pin_id)
		if _solution.dead_pins.has(pin_key) or not _topology.has_key(pin_key):
			continue
		var frame: Dictionary = { "colors": frames[pin_id], "ground": _topology.grounds.get(board_id, "") }
		frames_by_root.merge(_spread_over_resistors({ _topology.find(pin_key): frame }, sources), true)


## Switches on every board whose input pin is at a voltage it accepts, measured against one of its GND pins in the same
## circuit. Returns true when there was one.
func _start_supplied_boards(period: CircuitNetwork.Period) -> bool:
	var started: bool = false
	for board_id: String in _topology.unpowered_inputs:
		if (
			not _solution.is_board_powered(board_id) and not _solution.dead_parts.has(board_id)
		) and _is_input_supplied(
			_topology.unpowered_inputs[board_id], period.eff_v, period.islands
		):
			_solution.unpowered_boards.erase(board_id)
			started = true
	return started


## The same for the modules with an output of their own. Only those that are HIGH need another pass.
func _start_supplied_outputs(period: CircuitNetwork.Period) -> bool:
	var started: bool = false
	for output: Dictionary in _topology.signal_outputs:
		if (
			not _solution.powered_outputs.has(output["instance_id"])
			and _is_output_supplied(output, period.eff_v, period.islands)
		):
			_solution.powered_outputs[output["instance_id"]] = true
			started = started or (output["behavior"] as ComponentBehavior).is_signal_high()
	return started


static func _is_output_supplied(output: Dictionary, volts: Dictionary, islands: Dictionary) -> bool:
	var supply: String = output["supply"]
	var ground: String = output["ground"]
	return (
		volts.has(supply) and volts.has(ground) and islands[supply] == islands[ground]
		and volts[supply] - volts[ground] >= float(output["min_v"]) - CircuitSolution.MIN_V_TOLERANCE_V
	)


## Where a board takes its supply from: { "root", "grounds": nodes of its GND pins, "min_v", "max_v" }.
static func _find_input(topology: CircuitTopology, comp: ComponentInstance) -> Dictionary:
	var input: Dictionary = comp.component_data.get_external_power()
	var grounds := PackedStringArray()
	for pin: Dictionary in comp.component_data.pins:
		if pin["type"] == CircuitGraph.TYPE_GND:
			grounds.append(topology.find_pin(comp.instance_id, pin["id"]))
	return {
		"root": topology.find_pin(comp.instance_id, input["pin"]), "grounds": grounds,
		"min_v": float(input["min_v"]), "max_v": float(input["max_v"]),
	}


## `volts` and `islands` go by node and leave out those that float.
static func _is_input_supplied(input: Dictionary, volts: Dictionary, islands: Dictionary) -> bool:
	var root: String = input["root"]
	if not volts.has(root):
		return false
	for ground: String in input["grounds"]:
		if not volts.has(ground) or islands[ground] != islands[root]:
			continue
		var input_v: float = volts[root] - volts[ground]
		if input_v >= input["min_v"] - INPUT_TOLERANCE_V and input_v <= input["max_v"] + INPUT_TOLERANCE_V:
			return true
	return false


## The matrix for these sources. It is only built again when other nodes get a source than ever before with this wiring.
func _get_network(sources: Sources) -> CircuitNetwork:
	var is_timed: bool = _in_time and not _topology.capacitors.is_empty()
	var parts: PackedStringArray = ["~" if is_timed else "="]
	for source: CircuitSource in sources.all:
		parts.append(source.pos)
		parts.append("-" if source.is_idle else source.neg)
		if source.has_limit():
			parts.append("~")
	for tie: PackedStringArray in sources.ties:
		parts.append_array(tie)
	parts.append("|")
	for pullup: Dictionary in sources.pullups:
		parts.append(pullup["a"])
		parts.append(pullup["b"])
	var key: String = " ".join(parts)
	_network_key = key
	if not _topology.networks.has(key):
		if _topology.networks.size() >= MAX_KEPT_NETWORKS:
			_topology.networks.clear()
		_topology.networks[key] = CircuitNetwork.create(
			_topology, sources.ties, sources.all, sources.pullups, sources.held, sources.references, is_timed
		)
	return _topology.networks[key]


## Everything that fixes a voltage: supplies, rails, and the pins that sketches drive. Leaves out unpowered boards.
func _gather_sources() -> Sources:
	var topology: CircuitTopology = _topology
	var sources := Sources.new()
	for rail: Dictionary in topology.rails:
		var board_id: String = rail["board_id"]
		var root: String = rail["root"]
		var ground: String = topology.grounds[board_id]
		if not _solution.is_board_powered(board_id):
			# Its GND pins are still one piece of copper
			if rail["volts"] <= 0.0 and root != ground:
				sources.ties.append(PackedStringArray([root, ground]))
				sources.held[root] = true
				sources.held[ground] = true
			continue
		(sources.drivers.get_or_add(root, []) as Array).append("")
		sources.held[root] = true
		if rail["volts"] > 0.0:
			var source: CircuitSource = CircuitSource.create(root, ground, rail["volts"])
			source.is_driven = _mcu_boards.has(board_id)
			source.part_id = board_id
			sources.all.append(source)
		elif root != ground:
			sources.ties.append(PackedStringArray([root, ground]))
	for supply: CircuitSource in topology.supplies:
		for root: String in [supply.pos, supply.neg]:
			(sources.drivers.get_or_add(root, []) as Array).append("")
			sources.held[root] = true
		sources.all.append(supply)

	# Pins driven by sketches. A PWM pin alternates between logic_v and 0 V, see CircuitNetwork.solve_period().
	for comp: ComponentInstance in topology.components:
		if not _solution.is_board_powered(comp.instance_id) or not topology.grounds.has(comp.instance_id):
			continue
		var ground: String = topology.grounds[comp.instance_id]
		sources.references.append(ground)
		if not _mcu_boards.has(comp.instance_id):
			continue
		var logic_v: float = comp.component_data.get_logic_v()
		var logic_node: String = CircuitGraph.make_pin_key(comp.instance_id, MCU_LOGIC_NODE)
		var mcu_pins: Dictionary = (_mcu_boards[comp.instance_id] as Dictionary)["pins"]
		for pid: String in mcu_pins:
			var mcu_pin: Dictionary = mcu_pins[pid]
			var pin_key: String = CircuitGraph.make_pin_key(comp.instance_id, pid)
			if _solution.dead_pins.has(pin_key):
				continue
			var root: String = topology.find(pin_key)
			if mcu_pin["mode"] == McuRuntime.MODE_INPUT_PULLUP:
				# Works without a wire to 3V3: each board has its own supply node inside
				if not sources.held.has(logic_node):
					sources.held[logic_node] = true
					var pullup_source: CircuitSource = CircuitSource.create(logic_node, ground, logic_v)
					pullup_source.part_id = comp.instance_id
					sources.all.append(pullup_source)
				sources.pullups.append({ "a": logic_node, "b": root, "ohm": MCU_PULLUP_OHM })
			if mcu_pin["mode"] != McuRuntime.MODE_OUTPUT:
				continue
			(sources.drivers.get_or_add(root, []) as Array).append(pin_key)
			sources.held[root] = true
			var duty: float = float(mcu_pin["value"])
			if int(mcu_pin["pwm"]) >= 0:
				duty = float(mcu_pin["pwm"]) / McuRuntime.PWM_MAX
			elif mcu_pin.has("servo_deg"):
				duty = McuRuntime.get_servo_duty(mcu_pin["servo_deg"])
				sources.servo_angles_deg[root] = float(mcu_pin["servo_deg"])
			elif mcu_pin.has("tone_hz"):
				# A square wave: parts that react to the peak see all of logic_v, not half of it
				duty = McuRuntime.TONE_DUTY
				sources.tones_hz[root] = float(mcu_pin["tone_hz"])
			var source: CircuitSource = CircuitSource.create(root, ground, logic_v, duty)
			source.is_driven = true
			source.part_id = comp.instance_id
			source.pin_id = pid
			_time_pulses(source, comp.component_data, mcu_pin, (_mcu_boards[comp.instance_id] as Dictionary)["timing"].get(pid, {}))
			sources.all.append(source)
	if not strict_common_ground:
		var commons: PackedStringArray = sources.references + topology.supply_grounds
		for i: int in range(1, commons.size()):
			sources.ties.append(PackedStringArray([commons[i], commons[0]]))
	sources.references.append_array(topology.supply_references)
	sources.domains = sources.all
	if not topology.signal_outputs.is_empty() or not _h_bridge_drive.is_empty() or not _uln_drive.is_empty():
		sources.domains = sources.all.duplicate()
		_add_signal_outputs(sources)
		_add_h_bridges(sources)
		_add_uln2003_drivers(sources)

	# Step 4: Detect Short Circuits (power wired to gnd, and sources that work against each other)
	for root: String in topology.wired_short_roots:
		sources.short_roots[root] = true
	var loops: Dictionary = SupplyLoops.check(sources.ties, sources.all)
	sources.short_roots.merge(loops["nodes"])
	sources.fault_a = loops["current_a"]
	return sources


## The outputs of modules: a voltage behind a resistance, which pulls OUT to the ground of the module while it is LOW or has no
## supply. In front of the resistance is a node of its own, so OUT may be wired to anything without a short circuit.
func _add_signal_outputs(sources: Sources) -> void:
	for output: Dictionary in _topology.signal_outputs:
		if _solution.dead_parts.has(output["instance_id"]):
			continue
		var is_high: bool = (
			_solution.powered_outputs.has(output["instance_id"]) and (output["behavior"] as ComponentBehavior).is_signal_high()
		)
		var source: CircuitSource = CircuitSource.create(output["node"], output["ground"], output["volts"] if is_high else 0.0)
		source.part_id = output["instance_id"]
		sources.all.append(source)
		sources.held[output["node"]] = true
		sources.pullups.append({ "a": output["node"], "b": output["out"], "ohm": output["ohm"] })


## Stamps finite-impedance Thevenin H-bridge outputs on private internal nodes so direct OUT1-OUT2
## or OUT3-OUT4 shorts never cause singular matrices and always produce real finite overcurrent.
func _add_h_bridges(sources: Sources) -> void:
	for hb: Dictionary in _topology.h_bridges:
		var pid: String = hb["instance_id"]
		if _solution.dead_parts.has(pid) or not _h_bridge_drive.has(pid):
			continue
		var drive: Dictionary = _h_bridge_drive[pid]
		if not bool(drive["powered"]):
			continue
		var gnd_root: String = hb["gnd_root"]
		var r_leg: float = float(hb["r_leg_ohm"])
		var ch_drives: Array = drive["channels"]
		for ci: int in range(ch_drives.size()):
			var ch_d: Dictionary = ch_drives[ci]
			if not bool(ch_d["active"]):
				continue
			var ch: Dictionary = hb["channels"][ci]
			var src_a: CircuitSource = CircuitSource.create(ch["node_a"], gnd_root, float(ch_d["v_a"]))
			src_a.part_id = pid
			sources.all.append(src_a)
			sources.held[ch["node_a"]] = true
			sources.pullups.append({ "a": ch["node_a"], "b": ch["out1_root"], "ohm": r_leg })

			var src_b: CircuitSource = CircuitSource.create(ch["node_b"], gnd_root, float(ch_d["v_b"]))
			src_b.part_id = pid
			sources.all.append(src_b)
			sources.held[ch["node_b"]] = true
			sources.pullups.append({ "a": ch["node_b"], "b": ch["out2_root"], "ohm": r_leg })


## Updates active H-bridge output states and VMS-GND reflected supply load until VMS, channel outputs,
## and supply current (quiescent + |I_chA| + |I_chB|) reach equilibrium (including CC foldback & battery sag).
func _step_h_bridges(period: CircuitNetwork.Period, pass_idx: int, unloaded_powered: Dictionary) -> bool:
	var changed: bool = false
	for hb: Dictionary in _topology.h_bridges:
		var pid: String = hb["instance_id"]
		var behavior := hb["behavior"] as L298nDriverBehavior
		if _solution.dead_parts.has(pid):
			if _h_bridge_drive.erase(pid):
				behavior.set_supply_load_ohm(L298nDriverBehavior.IDLE_OHM)
				changed = true
			continue

		var gnd_root: String = hb["gnd_root"]
		var gnd_island: int = int(period.islands.get(gnd_root, -1))
		var v_gnd: float = float(period.eff_v.get(gnd_root, 0.0))
		var vms_v: float = 0.0
		if gnd_island >= 0 and int(period.islands.get(hb["vms_root"], -2)) == gnd_island:
			vms_v = float(period.eff_v.get(hb["vms_root"], 0.0)) - v_gnd
		var v5_v: float = 0.0
		if gnd_island >= 0 and int(period.islands.get(hb["v5_root"], -2)) == gnd_island:
			v5_v = float(period.eff_v.get(hb["v5_root"], 0.0)) - v_gnd

		var motor_ok: bool = vms_v >= float(hb["v_min_v"]) - CircuitSolution.MIN_V_TOLERANCE_V
		var logic_ok: bool = (
			v5_v >= float(hb["v_5v_min_v"]) - CircuitSolution.MIN_V_TOLERANCE_V
			or vms_v >= float(hb["v_reg_min_v"]) - CircuitSolution.MIN_V_TOLERANCE_V
		)
		if motor_ok and logic_ok:
			unloaded_powered[pid] = true
		var powered: bool = (
			(motor_ok and logic_ok)
			or (bool(unloaded_powered.get(pid, false)) and vms_v > float(hb["v_drop_v"]) + 0.05)
		)

		var prev_drive: Dictionary = _h_bridge_drive.get(pid, {})
		var prev_channels: Array = prev_drive.get("channels", [])
		var prev_ohm: float = behavior.get_load_ohm()
		var prev_vms_v: float = float(prev_drive.get("vms_v", vms_v))
		var r_leg: float = float(hb["r_leg_ohm"])
		var v_drop: float = float(hb["v_drop_v"])
		var v_ih: float = float(hb["v_ih_v"])

		var new_channels: Array[Dictionary] = []
		var total_ch_a: float = 0.0
		var part_changed: bool = (
			prev_drive.is_empty() != (not powered)
			or bool(prev_drive.get("powered", false)) != powered
		)

		for ci: int in range((hb["channels"] as Array).size()):
			var ch: Dictionary = (hb["channels"] as Array)[ci]
			var prev_ch: Dictionary = prev_channels[ci] if ci < prev_channels.size() else {}
			var ch_i_a: float = _measure_h_bridge_channel_a(period, ch, prev_ch, r_leg)
			if String(prev_ch.get("mode", "")) in [L298nDriverBehavior.MODE_FWD, L298nDriverBehavior.MODE_REV]:
				total_ch_a += ch_i_a

			var mode: String = L298nDriverBehavior.MODE_OFF
			var duty: float = 0.0
			var active: bool = false
			var v_a: float = 0.0
			var v_b: float = 0.0
			if powered:
				var en_d: float = _read_logic_duty(period, ch["en_root"], gnd_root, gnd_island, v_ih)
				var in1_d: float = _read_logic_duty(period, ch["in1_root"], gnd_root, gnd_island, v_ih)
				var in2_d: float = _read_logic_duty(period, ch["in2_root"], gnd_root, gnd_island, v_ih)
				var in1_hi: bool = in1_d > H_BRIDGE_DUTY_ON
				var in2_hi: bool = in2_d > H_BRIDGE_DUTY_ON
				if en_d <= H_BRIDGE_DUTY_ON or (not in1_hi and not in2_hi):
					mode = L298nDriverBehavior.MODE_COAST
				elif in1_hi and in2_hi:
					mode = L298nDriverBehavior.MODE_BRAKE
					duty = en_d
					active = true
				elif in1_hi and not in2_hi:
					mode = L298nDriverBehavior.MODE_FWD
					duty = clampf(en_d * in1_d, 0.0, 1.0)
					active = true
					v_a = maxf(0.0, (vms_v - v_drop) * duty)
				else:
					mode = L298nDriverBehavior.MODE_REV
					duty = clampf(en_d * in2_d, 0.0, 1.0)
					active = true
					v_b = maxf(0.0, (vms_v - v_drop) * duty)

			if (
				String(prev_ch.get("mode", "")) != mode
				or bool(prev_ch.get("active", false)) != active
				or absf(float(prev_ch.get("v_a", 0.0)) - v_a) > H_BRIDGE_V_TOL
				or absf(float(prev_ch.get("v_b", 0.0)) - v_b) > H_BRIDGE_V_TOL
			):
				part_changed = true
			new_channels.append({ "mode": mode, "duty": duty, "active": active, "v_a": v_a, "v_b": v_b })

		var target_ohm: float = L298nDriverBehavior.IDLE_OHM
		if powered:
			var target_i_a: float = float(hb["quiescent_a"]) + total_ch_a
			target_ohm = clampf(maxf(vms_v, 0.5) / maxf(target_i_a, 0.001), 0.2, L298nDriverBehavior.IDLE_OHM)
			if pass_idx >= 2 and prev_ohm < L298nDriverBehavior.IDLE_OHM * 0.5 and absf(vms_v - prev_vms_v) > 0.02:
				target_ohm = lerpf(prev_ohm, target_ohm, 0.6)

		if absf(target_ohm - prev_ohm) > maxf(0.05, prev_ohm * H_BRIDGE_R_REL_TOL):
			part_changed = true

		if part_changed:
			_h_bridge_drive[pid] = {
				"powered": powered,
				"vms_v": vms_v,
				"logic_5v_v": v5_v,
				"channels": new_channels,
			}
			behavior.set_supply_load_ohm(target_ohm)
			changed = true
	return changed


func _finalize_h_bridges(period: CircuitNetwork.Period) -> void:
	for hb: Dictionary in _topology.h_bridges:
		var pid: String = hb["instance_id"]
		var gnd_root: String = hb["gnd_root"]
		var gnd_island: int = int(period.islands.get(gnd_root, -1))
		var v_gnd: float = float(period.eff_v.get(gnd_root, 0.0))
		var vms_v: float = 0.0
		if gnd_island >= 0 and int(period.islands.get(hb["vms_root"], -2)) == gnd_island:
			vms_v = float(period.eff_v.get(hb["vms_root"], 0.0)) - v_gnd
		var v5_v: float = 0.0
		if gnd_island >= 0 and int(period.islands.get(hb["v5_root"], -2)) == gnd_island:
			v5_v = float(period.eff_v.get(hb["v5_root"], 0.0)) - v_gnd
		var drive: Dictionary = _h_bridge_drive.get(pid, {})
		var powered: bool = not _solution.dead_parts.has(pid) and bool(drive.get("powered", false))
		var ch_drives: Array = drive.get("channels", [])
		var r_leg: float = float(hb["r_leg_ohm"])
		var ch_states: Array[Dictionary] = []
		for ci: int in range((hb["channels"] as Array).size()):
			var ch: Dictionary = (hb["channels"] as Array)[ci]
			var ch_d: Dictionary = ch_drives[ci] if ci < ch_drives.size() else {}
			var mode: String = String(ch_d.get("mode", L298nDriverBehavior.MODE_OFF)) if powered else L298nDriverBehavior.MODE_OFF
			var duty: float = float(ch_d.get("duty", 0.0)) if powered else 0.0
			var diff_v: float = 0.0
			var out1_island: int = int(period.islands.get(ch["out1_root"], -1))
			var out2_island: int = int(period.islands.get(ch["out2_root"], -2))
			if powered and out1_island >= 0 and out1_island == out2_island:
				diff_v = float(period.eff_v.get(ch["out1_root"], 0.0)) - float(period.eff_v.get(ch["out2_root"], 0.0))
			var i_a: float = _measure_h_bridge_channel_a(period, ch, ch_d, r_leg) if powered else 0.0
			ch_states.append({
				"mode": mode,
				"voltage_v": diff_v,
				"current_ma": i_a * L298nDriverBehavior.MA_PER_A,
				"duty": duty,
			})
		_solution.h_bridges[pid] = {
			"powered": powered,
			"vms_v": vms_v,
			"logic_5v_v": v5_v,
			"channels": ch_states,
		}


static func _measure_h_bridge_channel_a(
	period: CircuitNetwork.Period, ch: Dictionary, ch_drive: Dictionary, r_leg: float
) -> float:
	if not bool(ch_drive.get("active", false)):
		return 0.0
	if not period.eff_v.has(ch["node_a"]) or not period.eff_v.has(ch["node_b"]):
		return 0.0
	var va_src: float = float(period.eff_v[ch["node_a"]])
	var vb_src: float = float(period.eff_v[ch["node_b"]])
	var va_out: float = float(period.eff_v.get(ch["out1_root"], va_src))
	var vb_out: float = float(period.eff_v.get(ch["out2_root"], vb_src))
	return maxf(absf((va_src - va_out) / r_leg), absf((vb_src - vb_out) / r_leg))


## Stamps finite-impedance open-collector Darlington sinks (R_on ~ 2.0 ohm, V_sat ~ 0.7 V) on
## private internal nodes so direct OUTk-COM/VCC shorts never cause singular matrices and always
## produce real finite overcurrent (> 500 mA) and thermal burnout.
func _add_uln2003_drivers(sources: Sources) -> void:
	for uln: Dictionary in _topology.uln2003_drivers:
		var pid: String = uln["instance_id"]
		if _solution.dead_parts.has(pid) or not _uln_drive.has(pid):
			continue
		var drive: Dictionary = _uln_drive[pid]
		if not bool(drive["powered"]):
			continue
		var gnd_root: String = uln["gnd_root"]
		var r_on: float = float(uln["r_on_ohm"])
		var active_list: Array = drive["channels"]
		var v_sinks: Array = drive["v_sinks"]
		var sink_nodes: Array = uln["sink_nodes"]
		var out_roots: Array = uln["out_roots"]
		for ci: int in Uln2003DriverBehavior.CHANNEL_COUNT:
			if not bool(active_list[ci]):
				continue
			var s_node: String = sink_nodes[ci]
			var src: CircuitSource = CircuitSource.create(s_node, gnd_root, float(v_sinks[ci]))
			src.part_id = pid
			sources.all.append(src)
			sources.held[s_node] = true
			sources.pullups.append({ "a": s_node, "b": out_roots[ci], "ohm": r_on })


## Updates active ULN2003 Darlington channel sink states until VCC and active outputs converge.
func _step_uln2003_drivers(period: CircuitNetwork.Period, unloaded_powered: Dictionary) -> bool:
	var changed: bool = false
	for uln: Dictionary in _topology.uln2003_drivers:
		var pid: String = uln["instance_id"]
		if _solution.dead_parts.has(pid):
			if _uln_drive.erase(pid):
				changed = true
			continue

		var gnd_root: String = uln["gnd_root"]
		var gnd_island: int = int(period.islands.get(gnd_root, -1))
		var v_gnd: float = float(period.eff_v.get(gnd_root, 0.0))
		var vcc_v: float = 0.0
		if gnd_island >= 0 and int(period.islands.get(uln["vcc_root"], -2)) == gnd_island:
			vcc_v = float(period.eff_v.get(uln["vcc_root"], 0.0)) - v_gnd

		var v_sat: float = float(uln["v_sat_v"])
		var vcc_ok: bool = vcc_v >= float(uln["v_min_v"]) - CircuitSolution.MIN_V_TOLERANCE_V
		if vcc_ok:
			unloaded_powered[pid] = true
		var powered: bool = vcc_ok or (bool(unloaded_powered.get(pid, false)) and vcc_v > v_sat + 0.2)

		var prev_drive: Dictionary = _uln_drive.get(pid, {})
		var prev_channels: Array = prev_drive.get("channels", [])
		var prev_sinks: Array = prev_drive.get("v_sinks", [])
		var part_changed: bool = (
			prev_drive.is_empty() != (not powered)
			or bool(prev_drive.get("powered", false)) != powered
		)

		var in_roots: Array = uln["in_roots"]
		var out_roots: Array = uln["out_roots"]
		var v_ih: float = float(uln["v_ih_v"])
		var new_channels: Array[bool] = [false, false, false, false]
		var new_sinks: Array[float] = [0.0, 0.0, 0.0, 0.0]

		for ci: int in Uln2003DriverBehavior.CHANNEL_COUNT:
			var prev_on: bool = ci < prev_channels.size() and bool(prev_channels[ci])
			var prev_vs: float = float(prev_sinks[ci]) if ci < prev_sinks.size() else 0.0
			var active: bool = false
			var v_sink: float = 0.0
			if powered:
				active = _read_logic_duty(period, in_roots[ci], gnd_root, gnd_island, v_ih) >= 0.5
				if active:
					var out_root: String = out_roots[ci]
					if out_root != gnd_root and int(period.islands.get(out_root, -2)) == gnd_island:
						var v_out_rel: float = float(period.eff_v.get(out_root, v_gnd)) - v_gnd
						# Clamp sink voltage to [0, V_sat] so open-collector Darlington never sources reverse current.
						v_sink = clampf(v_sat, 0.0, maxf(0.0, v_out_rel))
			new_channels[ci] = active
			new_sinks[ci] = v_sink
			if prev_on != active or absf(prev_vs - v_sink) > ULN_V_TOL:
				part_changed = true

		if part_changed:
			_uln_drive[pid] = {
				"powered": powered,
				"vcc_v": vcc_v,
				"channels": new_channels,
				"v_sinks": new_sinks,
			}
			changed = true
	return changed


func _finalize_uln2003_drivers(period: CircuitNetwork.Period) -> void:
	for uln: Dictionary in _topology.uln2003_drivers:
		var pid: String = uln["instance_id"]
		var gnd_root: String = uln["gnd_root"]
		var gnd_island: int = int(period.islands.get(gnd_root, -1))
		var v_gnd: float = float(period.eff_v.get(gnd_root, 0.0))
		var vcc_v: float = 0.0
		if gnd_island >= 0 and int(period.islands.get(uln["vcc_root"], -2)) == gnd_island:
			vcc_v = float(period.eff_v.get(uln["vcc_root"], 0.0)) - v_gnd
		var drive: Dictionary = _uln_drive.get(pid, {})
		var powered: bool = not _solution.dead_parts.has(pid) and bool(drive.get("powered", false))
		var active_list: Array = drive.get("channels", [])
		var sink_nodes: Array = uln["sink_nodes"]
		var out_roots: Array = uln["out_roots"]
		var r_on: float = float(uln["r_on_ohm"])
		var ch_states: Array[bool] = [false, false, false, false]
		var ch_currents_ma: Array[float] = [0.0, 0.0, 0.0, 0.0]
		for ci: int in Uln2003DriverBehavior.CHANNEL_COUNT:
			var active: bool = powered and ci < active_list.size() and bool(active_list[ci])
			ch_states[ci] = active
			if active and period.eff_v.has(sink_nodes[ci]) and period.eff_v.has(out_roots[ci]):
				var v_out: float = float(period.eff_v[out_roots[ci]])
				var v_src: float = float(period.eff_v[sink_nodes[ci]])
				ch_currents_ma[ci] = maxf(0.0, (v_out - v_src) / r_on) * Uln2003DriverBehavior.MA_PER_A
		_solution.uln2003_drivers[pid] = {
			"powered": powered,
			"vcc_v": vcc_v,
			"channels": ch_states,
			"currents_ma": ch_currents_ma,
		}


## Reads a logic/PWM pin relative to the driver's GND (strictly requiring the same electrical island).
static func _read_logic_duty(
	period: CircuitNetwork.Period, pin_root: String, gnd_root: String, gnd_island: int, v_ih: float
) -> float:
	if gnd_island < 0 or int(period.islands.get(pin_root, -2)) != gnd_island:
		return 0.0
	var v_gnd: float = float(period.eff_v.get(gnd_root, 0.0))
	var v_peak: float = float(period.highest_v.get(pin_root, v_gnd)) - v_gnd
	if v_peak < v_ih:
		return 0.0
	var v_avg: float = float(period.eff_v.get(pin_root, v_gnd)) - v_gnd
	return clampf(v_avg / maxf(v_peak, 0.001), 0.0, 1.0)


static func _is_part_connected(topology: CircuitTopology, comp: ComponentInstance) -> bool:
	for pin: Dictionary in comp.component_data.pins:
		var root: String = topology.find_pin(comp.instance_id, pin["id"])
		if topology.wire_ids.has(root) or topology.mount_roots.has(root):
			return true
	return false


## Gives a pulsing pin its real period: that of its timer, of its tone, or the 20 ms of a servo. The solver only needs the duty.
static func _time_pulses(source: CircuitSource, board: ComponentData, pin_state: Dictionary, timing: Dictionary) -> void:
	var start_sec: float = timing.get("start_sec", 0.0)
	if int(pin_state["pwm"]) >= 0:
		var period_sec: float = 1.0 / board.get_pwm_hz(source.pin_id)
		source.set_timing(period_sec, start_sec, period_sec * source.duty)
	elif pin_state.has("servo_deg"):
		source.set_timing(
			McuRuntime.SERVO_PERIOD_US / 1000000.0, start_sec,
			timing.get("high_sec", McuRuntime.get_sg90_pulse_us(pin_state["servo_deg"]) / 1000000.0)
		)
	elif pin_state.has("tone_hz"):
		var period_sec: float = 1.0 / float(pin_state["tone_hz"])
		source.set_timing(period_sec, start_sec, period_sec * McuRuntime.TONE_DUTY)


## Node -> what a sketch sends there, such as the frequency of a tone. Resistors pass it on, nodes with a source of their own do not.
func _spread_over_resistors(signals: Dictionary, sources: Sources) -> Dictionary:
	var spread: Dictionary = signals.duplicate()
	var open: Array = spread.keys()
	while not open.is_empty():
		var root: String = open.pop_back()
		for edge: Dictionary in _topology.resistor_edges:
			if edge["a"] != root and edge["b"] != root:
				continue
			var other: String = edge["b"] if edge["a"] == root else edge["a"]
			if not spread.has(other) and not sources.held.has(other):
				spread[other] = spread[root]
				open.append(other)
	return spread


## Step 7: Computes the electrical state of the pins. get_pin_state() reports the pins of all other nodes
## as floating.
func _report_pin_states(sources: Sources, period: CircuitNetwork.Period) -> void:
	for root: String in period.eff_v:
		if not _topology.pins.has(root):
			continue
		var volts: float = period.eff_v[root]
		var reach: Dictionary = period.reach[root]
		var is_held: bool = sources.held.has(root)
		# Anything that would read 0.00V is reported as ground
		var is_gnd: bool = absf(volts) < 0.005
		var is_precise: bool = not is_held and (_network.is_timed() or (reach["pos"] and reach["gnd"]))
		var pin_state: Dictionary = {
			"state": "gnd" if is_gnd else "power",
			"voltage_v": volts,
			"has_power": reach["pos"],
			"has_gnd": reach["gnd"],
			"current_limited": not is_held and float(reach["ohm"]) > 0.0,
			"label": tr("GND (0V)") if is_gnd else _format_voltage(volts, is_precise),
			"island": period.islands[root],
		}
		_states_by_root[root] = pin_state
		for pin_key: String in _topology.pins[root]:
			_solution.pin_states[pin_key] = pin_state


## Step 8: Lets every part react.
func _update_parts(sources: Sources, period: CircuitNetwork.Period) -> void:
	var solution: CircuitSolution = _solution
	for i: int in range(_topology.junctions.size()):
		var junction: Dictionary = _topology.junctions[i]
		var part_junctions: Dictionary = solution.junctions.get_or_add(junction["instance_id"], {})
		part_junctions[junction["anode_pin"]] = _finish_junction(period.junctions[i], junction, period.eff_v)
	solution.held_roots = sources.held

	var overcurrent_ids: Array[String] = []
	for comp: ComponentInstance in _topology.components:
		if solution.dead_parts.has(comp.instance_id) and not comp.is_mcu_board():
			comp.get_behavior().cut_power(solution)
			continue
		comp.get_behavior().evaluate(solution)
		if bool(solution.get_state(LightBehavior.STATE, comp.instance_id).get("overcurrent", false)):
			overcurrent_ids.append(comp.instance_id)

	overcurrent_ids.sort()
	_overcurrent_led_ids = PackedStringArray(overcurrent_ids)
	if not _overcurrent_led_ids.is_empty():
		_warnings.append({
			"type": "led_overcurrent",
			"severity": "warning",
			"led_ids": _overcurrent_led_ids.duplicate(),
			"message": tr(OVERCURRENT_WARNING_TEXT),
		})
	if _topology.compatibility != null:
		_compatibility_warnings = _topology.compatibility.check(solution)
	_compatibility_warnings.append_array(solution.hints)
	_warnings.append_array(_compatibility_warnings)
	var lit := PackedByteArray()
	for total: Dictionary in period.junctions:
		lit.append(int(float(total["current_a"]) > 0.0))
	var is_on := PackedByteArray()
	for state: Dictionary in period.transistors:
		is_on.append(int(absf(state["current_a"]) > CircuitNetwork.LED_MIN_CURRENT_A))
	_ground_warnings = _topology.ground_checker.check(sources.domains, sources.ties, solution, lit, is_on)
	_load_age = 1


## Reports a short circuit on these nodes and switches everything off. `fault_a` is 0 where power and gnd pins met, whose
## current nobody calculated.
func _cut_power(short_roots: Dictionary, fault_a: float) -> void:
	_short_circuit = true
	var short_wire_set: Dictionary = {}
	for wid: String in _topology.graph_short_wire_ids:
		short_wire_set[wid] = true
	for root_var: Variant in short_roots.keys():
		for wid_var: Variant in _topology.wire_ids.get(root_var, []):
			short_wire_set[String(wid_var)] = true
	var sorted_wids: Array[String] = []
	for w_var: Variant in short_wire_set.keys():
		sorted_wids.append(String(w_var))
	sorted_wids.sort()
	_short_circuit_wire_ids = PackedStringArray(sorted_wids)

	_warnings.append({
		"type": "short_circuit",
		"severity": "error",
		"message": tr(CircuitGraph.SHORT_CIRCUIT_WARNING_TEXT),
		"wire_ids": _short_circuit_wire_ids.duplicate(),
		"current_a": fault_a,
	})

	# Halt power delivery: parts off, power indicators red, pins flagged halted
	for comp: ComponentInstance in _topology.components:
		comp.get_behavior().cut_power(_solution)

	var cut_state: Dictionary = {
		"state": "short_circuit",
		"voltage_v": 0.0,
		"has_power": false,
		"has_gnd": false,
		"current_limited": false,
		"label": tr("SHORT CIRCUIT"),
	}
	for key_var: Variant in _topology.get_keys():
		_solution.pin_states[key_var] = cut_state


## Equivalent resistance in ohms between two pins, or INF for an open circuit. Works with the
## simulation on or off: supplies, diodes and capacitors count as open, and buttons conduct only while latched.
func measure_resistance_ohm(
	comp_a: ComponentInstance,
	pin_a: String,
	comp_b: ComponentInstance,
	pin_b: String,
	components: Array[ComponentInstance],
	wires: Array[WireInstance]
) -> float:
	var comp_list: Array[ComponentInstance] = _live_components(components)
	var nodes: CircuitTopology = _build_supernodes(comp_list, _live_wires(wires, comp_list))
	var key_a: String = CircuitGraph.make_pin_key(comp_a.instance_id, pin_a)
	var key_b: String = CircuitGraph.make_pin_key(comp_b.instance_id, pin_b)
	if not nodes.has_key(key_a) or not nodes.has_key(key_b):
		return INF
	var root_a: String = nodes.find(key_a)
	var root_b: String = nodes.find(key_b)
	if root_a == root_b:
		return 0.0

	# Hold A at 1 V above B, then R = 1 V / current that this takes. Circuits that neither probe touches are left out
	var solver := MnaSolver.new()
	solver.measures_ideal_currents = true
	var index: Dictionary = { root_a: solver.add_node(), root_b: solver.add_node() }
	for edge: Dictionary in _collect_resistor_edges(nodes) + _collect_closed_contacts(nodes):
		for root: String in [edge["a"], edge["b"]]:
			if not index.has(root):
				index[root] = solver.add_node()
		solver.add_resistor(index[edge["a"]], index[edge["b"]], edge["ohm"])
	var source: int = solver.add_source(index[root_a], index[root_b], 1.0)
	solver.solve()
	var current_a: float = solver.get_source_current(source)
	return 1.0 / current_a if current_a > MIN_MEASURED_A else INF


static func _live_components(components: Array[ComponentInstance]) -> Array[ComponentInstance]:
	var result: Array[ComponentInstance] = []
	for comp: ComponentInstance in components:
		if _comp_alive(comp) and not comp.is_ghost and not comp.instance_id.is_empty():
			result.append(comp)
	return result


static func _live_wires(
	wires: Array[WireInstance], comp_list: Array[ComponentInstance]
) -> Array[WireInstance]:
	var ids: Dictionary = {}
	for comp: ComponentInstance in comp_list:
		ids[comp.instance_id] = true
	var result: Array[WireInstance] = []
	for wire: WireInstance in wires:
		if not _wire_alive(wire):
			continue
		if ids.has(wire.wire_data.component_a_id) and ids.has(wire.wire_data.component_b_id):
			result.append(wire)
	return result


## Joins every pin connected with zero impedance: wires, mounted pins, internal_nets, solder bridges,
## latched buttons and potentiometer end stops. A wire end or mounted pin in an unsoldered perfboard pad joins nothing.
func _build_supernodes(
	comp_list: Array[ComponentInstance], live_wires: Array[WireInstance]
) -> CircuitTopology:
	var topology := CircuitTopology.new()
	topology.components = comp_list
	for comp: ComponentInstance in comp_list:
		for pin: Dictionary in comp.component_data.pins:
			topology.add_key(CircuitGraph.make_pin_key(comp.instance_id, pin["id"]))
		for group: PackedStringArray in comp.get_joined_pin_groups():
			topology.join_pins(comp.instance_id, group)
		for group: PackedStringArray in comp.get_behavior().get_live_pin_groups(self):
			topology.join_pins(comp.instance_id, group)

	for wire: WireInstance in live_wires:
		var keys: PackedStringArray = wire.get_contact_keys()
		for key: String in keys:
			topology.add_key(key)
		if keys.size() == 2:
			topology.join(keys[0], keys[1])
	for contact: PackedStringArray in CircuitGraph.get_mount_contacts(comp_list):
		topology.join(contact[0], contact[1])
	return topology


## The resistances inside all parts as edges between nodes.
static func _collect_resistor_edges(topology: CircuitTopology, skip_unwired: bool = false) -> Array[Dictionary]:
	var edges: Array[Dictionary] = []
	for comp: ComponentInstance in topology.components:
		var sections: Array[Dictionary] = comp.get_behavior().get_resistor_sections()
		if sections.is_empty():
			continue
		if skip_unwired and comp.get_behavior().get_rails().is_empty() and comp.get_behavior().get_supply().is_empty():
			var connected: bool = false
			for pin: Dictionary in comp.component_data.pins:
				var root: String = topology.find_pin(comp.instance_id, pin["id"])
				if topology.wire_ids.has(root) or topology.mount_roots.has(root):
					connected = true
					break
			if not connected:
				continue
		for section: Dictionary in sections:
			var ra: String = topology.find_pin(comp.instance_id, section["a"])
			var rb: String = topology.find_pin(comp.instance_id, section["b"])
			if ra != rb:
				var edge: Dictionary = { "a": ra, "b": rb, "ohm": float(section["ohm"]), "part": comp.instance_id }
				if section.get("is_load", false):
					edge["load"] = comp.get_behavior()
					if section.has("load_key"):
						edge["load_key"] = section["load_key"]
				if section.get("is_switch", false):
					edge["is_switch"] = true
				edges.append(edge)
	return edges


## The contact of every relay that is closed now, for the multimeter.
func _collect_closed_contacts(topology: CircuitTopology) -> Array[Dictionary]:
	var edges: Array[Dictionary] = []
	for comp: ComponentInstance in topology.components:
		var relay: Dictionary = comp.get_behavior().get_relay()
		if relay.is_empty() or _thermal.is_burned_out(comp.instance_id):
			continue
		var is_pulled_in: bool = _relays.has(comp.instance_id) and (_relays[comp.instance_id] as RelayState).is_pulled_in
		var com: String = topology.find_pin(comp.instance_id, relay["com"])
		var throw: String = topology.find_pin(comp.instance_id, relay["no" if is_pulled_in else "nc"])
		if com != throw:
			edges.append({ "a": com, "b": throw, "ohm": relay["contact_ohm"], "part": comp.instance_id })
	return edges


func _clear_eval_state() -> void:
	_solution = CircuitSolution.new()
	_short_circuit = false
	_short_circuit_wire_ids = PackedStringArray()
	_overcurrent_led_ids = PackedStringArray()
	_warnings.clear()
	_compatibility_warnings = []
	_ground_warnings = []


static func _append_junction(
	topology: CircuitTopology, comp: ComponentInstance, junction: Dictionary
) -> void:
	var key_a: String = CircuitGraph.make_pin_key(comp.instance_id, junction["anode"])
	var key_k: String = CircuitGraph.make_pin_key(comp.instance_id, junction["cathode"])
	if not topology.has_key(key_a) or not topology.has_key(key_k):
		return
	topology.junctions.append({
		"instance_id": comp.instance_id,
		"anode_pin": junction["anode"],
		"a": topology.find(key_a),
		"k": topology.find(key_k),
		"curve": junction["curve"],
	})


static func _finish_junction(total: Dictionary, junction: Dictionary, eff_v: Dictionary) -> Dictionary:
	var current_a: float = float(total["current_a"])
	var lit: bool = current_a > CircuitNetwork.LED_MIN_CURRENT_A
	return {
		"lit": lit,
		"overcurrent": lit and bool(total["overcurrent"]),
		"anode_v": float(eff_v.get(String(junction["a"]), 0.0)),
		"cathode_v": float(eff_v.get(String(junction["k"]), 0.0)),
		"series_resistance_ohm": float(total["series_resistance_ohm"]) if lit else 0.0,
		"current_a": current_a if lit else 0.0,
		"brightness": _current_to_brightness(current_a) if lit else 0.0,
	}


## Eyes respond roughly to the square root of light output, so low currents stay visible.
static func _current_to_brightness(current_a: float) -> float:
	return sqrt(clampf(current_a / LED_FULL_GLOW_A, 0.0, 1.0))


## Voltages of the nodes on these resistors while those of `fixed_v` are held, as node -> volts.
static func solve_dc(fixed_v: Dictionary, resistor_edges: Array[Dictionary]) -> Dictionary:
	var solver := MnaSolver.new()
	var ground: int = solver.add_node()
	var index: Dictionary = {}
	for root: String in fixed_v:
		index[root] = solver.add_node()
		solver.add_source(index[root], ground, fixed_v[root])
	for edge: Dictionary in resistor_edges:
		for root: String in [edge["a"], edge["b"]]:
			if not index.has(root):
				index[root] = solver.add_node()
		solver.add_resistor(index[edge["a"]], index[edge["b"]], edge["ohm"])
	solver.solve()
	var volts: Dictionary = {}
	for root: String in index:
		volts[root] = solver.get_voltage(index[root])
	return volts


## Rails read like "5.0V"; computed voltages (or any that need it) read like "2.50V".
static func _format_voltage(v: float, precise: bool = false) -> String:
	if precise or absf(v - snappedf(v, 0.1)) >= 0.005:
		return "%.2fV" % v
	return "%.1fV" % v


static func _comp_alive(comp: ComponentInstance) -> bool:
	return comp != null and is_instance_valid(comp) and not comp.is_queued_for_deletion()


static func _wire_alive(wire: WireInstance) -> bool:
	return (
		wire != null
		and is_instance_valid(wire)
		and not wire.is_queued_for_deletion()
		and wire.wire_data != null
	)
