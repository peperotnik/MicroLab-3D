class_name CircuitSimulator
extends RefCounted
## Basic live DC circuit simulator for MicroLab 3D.
## Propagates positive power rails (e.g. 5.0V / 3.3V) and GND (0V) through CircuitGraph wires,
## component internal_nets (breadboard rails/columns, button sides), perfboard solder bridges,
## resistors, potentiometers, and latched tactile pushbuttons. Node voltages come from a nodal DC solve (LEDs are modeled as a
## fixed forward drop). Drives 3D LED / RGB LED glow, piezo buzzers, OLED screens, servo horns, overcurrent
## warnings, short-circuit halting, and live pin voltage readouts.
## Boards that run a sketch also drive their pins, see set_mcu_state().

const OVERCURRENT_WARNING_TEXT: String = "⚠ LED Overcurrent: add a current-limiting resistor"

## A potentiometer section below this resistance is treated as a direct connection.
const POT_BRIDGE_OHM: float = 0.01
## Small on-resistance that keeps an LED wired straight across a supply solvable.
const LED_ON_RESISTANCE_OHM: float = 0.1
## LEDs carrying less than this are considered dark (also hides solver leakage current).
const LED_MIN_CURRENT_A: float = 0.000001
## LED current shown at full glow (about 5 V through 220 ohm); below it brightness falls off.
const LED_FULL_GLOW_A: float = 0.013
## Tiny leak to 0 V on every unknown node so unconnected islands still have a unique solution.
const LEAK_CONDUCTANCE_S: float = 0.0000000001
const DIODE_TOLERANCE_V: float = 0.000001
## Allowance for solver rounding when a voltage is compared with a part's minimum.
const MIN_V_TOLERANCE_V: float = 0.001
const RGB_CHANNELS: PackedStringArray = ["R", "G", "B"]
## Resistor behind INPUT_PULLUP, from the pin to the board's own logic supply.
const MCU_PULLUP_OHM: float = 45000.0
## Name of that supply in the solver. It is not a pin, so it never shows up in the pin states.
const MCU_LOGIC_NODE: String = "@logic"
## Sources that differ by less than this may share a node.
const SOURCE_TOLERANCE_V: float = 0.001
const MAX_KEPT_SOLUTIONS: int = 64


## What a circuit looks like while no wire, button or wiper changes. A node is named after its root pin.
class Topology:
	extends RefCounted
	var components: Array[ComponentInstance] = []
	var uf_parent: Dictionary = {}
	## Node -> pin keys, and node -> wire IDs.
	var pins: Dictionary = {}
	var wire_ids: Dictionary = {}
	## { "root", "volts", "board_id" } per supply or GND pin of a power source.
	var rails: Array[Dictionary] = []
	var has_graph_short: bool = false
	var graph_short_wire_ids := PackedStringArray()
	var wired_short_roots := PackedStringArray()
	var resistor_edges: Array[Dictionary] = []
	var leds: Array[Dictionary] = []
	## Buzzer instance_id -> [POS node, NEG node].
	var buzzer_roots: Dictionary = {}
	## OLED instance_id -> { "sda", "scl", "boards" }.
	var i2c_links: Dictionary = {}
	## DS18B20 instance_id -> node of its DQ pin.
	var sensor_roots: Dictionary = {}
	## Servo instance_id -> node of its PWM pin.
	var servo_roots: Dictionary = {}
	## HC-SR04 instance_id -> [TRIG node, ECHO node].
	var distance_roots: Dictionary = {}
	## Levels of all sources -> solution. A fading PWM pin only changes how long each one lasts.
	var solutions: Dictionary = {}


var _running: bool = false
var _topology: Topology = null
var _button_states: Dictionary = {}
## instance_id of every board that runs a sketch -> { "pins", "oled_lines", "oled_frame" }.
var _mcu_boards: Dictionary = {}
var _pin_states: Dictionary = {}
var _led_states: Dictionary = {}
var _buzzer_states: Dictionary = {}
var _oled_states: Dictionary = {}
var _sensor_states: Dictionary = {}
var _servo_states: Dictionary = {}
## Node -> the DS18B20 that answers on it.
var _sensors_by_root: Dictionary = {}
var _distance_states: Dictionary = {}
## { "sensor", "trig_root", "echo_root", "trig_driver" } per readable HC-SR04. The driver is the key of
## the one board pin that drives TRIG, or "" while none does.
var _distance_links: Array[Dictionary] = []
var _short_circuit: bool = false
var _short_circuit_wire_ids: PackedStringArray = PackedStringArray()
var _overcurrent_led_ids: PackedStringArray = PackedStringArray()
var _warnings: Array[Dictionary] = []


func is_running() -> bool:
	return _running


func start(
	components: Array[ComponentInstance],
	wires: Array[WireInstance],
	graph: CircuitGraph = null
) -> void:
	_running = true
	_button_states.clear()
	_mcu_boards.clear()
	evaluate(components, wires, graph)


func stop(components: Array[ComponentInstance]) -> void:
	_running = false
	_topology = null
	_button_states.clear()
	_mcu_boards.clear()
	_clear_eval_state()
	for comp: ComponentInstance in components:
		if _comp_alive(comp) and not comp.is_ghost:
			comp.reset_simulation_visuals()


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
## A board without an entry behaves as a plain power source with floating signal pins.
func set_mcu_state(
	instance_id: String,
	pin_states: Dictionary,
	oled_lines: PackedStringArray = PackedStringArray(),
	oled_frame: PackedByteArray = PackedByteArray()
) -> void:
	if _running:
		_mcu_boards[instance_id] = {
			"pins": pin_states, "oled_lines": oled_lines, "oled_frame": oled_frame,
		}


func has_short_circuit() -> bool:
	return _short_circuit


func get_short_circuit_wire_ids() -> PackedStringArray:
	return _short_circuit_wire_ids.duplicate()


func has_overcurrent() -> bool:
	return not _overcurrent_led_ids.is_empty()


func get_overcurrent_led_ids() -> PackedStringArray:
	return _overcurrent_led_ids.duplicate()


func get_warnings() -> Array[Dictionary]:
	return _warnings.duplicate()


func get_warning_count() -> int:
	return _warnings.size()


func get_led_state(instance_id: String) -> Dictionary:
	return (_led_states.get(instance_id, {}) as Dictionary).duplicate(true)


## { "active", "voltage_v" }, where voltage_v is V_POS - V_NEG (0 if either pin floats).
func get_buzzer_state(instance_id: String) -> Dictionary:
	return (_buzzer_states.get(instance_id, {}) as Dictionary).duplicate()


## { "powered", "vcc_v", "i2c_connected" }.
func get_oled_state(instance_id: String) -> Dictionary:
	return (_oled_states.get(instance_id, {}) as Dictionary).duplicate()


## { "powered", "vcc_v", "readable" } of a DS18B20. It is readable while it is powered and nothing else
## holds its DQ line.
func get_sensor_state(instance_id: String) -> Dictionary:
	return (_sensor_states.get(instance_id, {}) as Dictionary).duplicate()


## { "powered", "vcc_v", "driven", "angle_deg" } of a servo. It is driven while it is powered and a
## sketch sends servo pulses on its PWM line; only then its horn moves.
func get_servo_state(instance_id: String) -> Dictionary:
	return (_servo_states.get(instance_id, {}) as Dictionary).duplicate()


## The readable DS18B20 whose DQ is joined to a pin given by CircuitGraph.make_pin_key(), or null.
func get_sensor_by_key(pin_key: String) -> ComponentInstance:
	if _sensors_by_root.is_empty() or not _topology.uf_parent.has(pin_key):
		return null
	var sensor: Variant = _sensors_by_root.get(_uf_find(_topology.uf_parent, pin_key))
	return sensor if is_instance_valid(sensor) else null


## { "powered", "vcc_v", "readable" } of an HC-SR04. It is readable while it is powered, TRIG and ECHO are
## on separate nets, no supply or second pin holds TRIG and nothing holds ECHO.
func get_distance_sensor_state(instance_id: String) -> Dictionary:
	return (_distance_states.get(instance_id, {}) as Dictionary).duplicate()


## Finds the readable HC-SR04 sensors on a board, given its pin IDs -> CircuitGraph.make_pin_key().
## Returns trigger pin ID -> { echo pin ID -> sensor }. The first sensor placed wins on shared lines.
func get_distance_sensors(pin_keys: Dictionary) -> Dictionary:
	var found: Dictionary = {}
	if _distance_links.is_empty():
		return found
	var pins_by_root: Dictionary = {}
	for pin_id: String in pin_keys:
		if _topology.uf_parent.has(pin_keys[pin_id]):
			var root: String = _uf_find(_topology.uf_parent, pin_keys[pin_id])
			(pins_by_root.get_or_add(root, []) as Array).append(pin_id)
	for link: Dictionary in _distance_links:
		if not is_instance_valid(link["sensor"]):
			continue
		for trig_pin: String in pins_by_root.get(link["trig_root"], []):
			if not link["trig_driver"] in ["", pin_keys[trig_pin]]:
				continue
			for echo_pin: String in pins_by_root.get(link["echo_root"], []):
				var echoes: Dictionary = found.get_or_add(trig_pin, {})
				if not echoes.has(echo_pin):
					echoes[echo_pin] = link["sensor"]
	return found


func get_pin_state(instance_id: String, pin_id: String) -> Dictionary:
	var key: String = CircuitGraph.make_pin_key(instance_id, pin_id)
	if _pin_states.has(key):
		return (_pin_states[key] as Dictionary).duplicate()
	return {
		"state": "floating",
		"voltage_v": 0.0,
		"has_power": false,
		"has_gnd": false,
		"current_limited": false,
		"label": "Floating",
	}


## Voltage on a pin given by CircuitGraph.make_pin_key(), or NAN while it floats.
func get_voltage_by_key(pin_key: String) -> float:
	if not _pin_states.has(pin_key):
		return NAN
	var state: Dictionary = _pin_states[pin_key]
	return NAN if state["state"] == "floating" else float(state["voltage_v"])


func get_pin_state_label(instance_id: String, pin_id: String) -> String:
	return String(get_pin_state(instance_id, pin_id).get("label", "Floating"))


## Re-evaluates the entire DC circuit and updates all 3D LED / button / power visuals.
func evaluate(
	components: Array[ComponentInstance],
	wires: Array[WireInstance],
	graph: CircuitGraph = null
) -> void:
	_clear_eval_state()
	_topology = null
	if not _running:
		return

	var comp_list: Array[ComponentInstance] = _live_components(components)
	var live_wires: Array[WireInstance] = _live_wires(wires, comp_list)

	# Sync button physical pressed visuals first
	for comp: ComponentInstance in comp_list:
		if comp.is_interactive_button():
			comp.set_button_pressed(is_button_pressed(comp.instance_id))

	_topology = _build_topology(comp_list, live_wires, graph)
	_solve_topology()


## Solves again after set_mcu_state() only, which is much cheaper than evaluate(). Returns false when
## parts are gone since the last evaluate(), so that one is needed.
func evaluate_mcu_pins() -> bool:
	if not _running or _topology == null:
		return false
	for comp_var: Variant in _topology.components:
		if not is_instance_valid(comp_var) or (comp_var as Node).is_queued_for_deletion():
			return false
	_clear_eval_state()
	_solve_topology()
	return true


## Everything that stays the same while only sketches change their pins.
func _build_topology(
	comp_list: Array[ComponentInstance], live_wires: Array[WireInstance], graph: CircuitGraph
) -> Topology:
	var topology := Topology.new()
	topology.components = comp_list
	if graph != null and graph.has_short_circuit():
		topology.has_graph_short = true
		topology.graph_short_wire_ids = graph.get_short_circuit_wire_ids()

	# Step 1: Union-Find for zero-impedance supernodes (internal_nets + solder + wires + buttons)
	var uf_parent: Dictionary = _build_supernodes(comp_list, live_wires)
	topology.uf_parent = uf_parent
	for key_var: Variant in uf_parent.keys():
		var root: String = _uf_find(uf_parent, String(key_var))
		(topology.pins.get_or_add(root, []) as Array).append(String(key_var))
	for wire: WireInstance in live_wires:
		var contact_keys: PackedStringArray = wire.get_contact_keys()
		if contact_keys.is_empty():
			continue
		var root: String = _uf_find(uf_parent, contact_keys[0])
		(topology.wire_ids.get_or_add(root, []) as Array).append(wire.wire_data.wire_id)

	# Step 2: Gather direct power/GND sources and the nodes where power and gnd pins are wired together
	var power_type_roots: Dictionary = {}
	var gnd_type_roots: Dictionary = {}
	for comp: ComponentInstance in comp_list:
		if comp.component_data == null:
			continue
		var is_source: bool = comp.get_sim_type() == "power_source"
		var default_v: float = comp.component_data.get_sim_float("voltage_v", 5.0)
		var pin_volts: Dictionary = (
			comp.component_data.simulation.get("pin_voltages", {}) as Dictionary
		)
		for pin: Dictionary in comp.component_data.pins:
			var pid: String = String(pin.get("id", ""))
			var ptype: String = String(pin.get("type", ""))
			var fixes_voltage: bool = is_source and pin_volts.has(pid)
			if ptype != CircuitGraph.TYPE_POWER and ptype != CircuitGraph.TYPE_GND and not fixes_voltage:
				continue
			var root: String = _uf_find(uf_parent, CircuitGraph.make_pin_key(comp.instance_id, pid))
			if ptype == CircuitGraph.TYPE_POWER:
				power_type_roots[root] = true
			elif ptype == CircuitGraph.TYPE_GND:
				gnd_type_roots[root] = true
			if not is_source:
				continue
			var volts: float = 0.0
			if fixes_voltage:
				volts = maxf(float(pin_volts[pid]), 0.0)
			elif ptype == CircuitGraph.TYPE_POWER:
				volts = default_v
			topology.rails.append({ "root": root, "volts": volts, "board_id": comp.instance_id })
	for root_var: Variant in power_type_roots.keys():
		if gnd_type_roots.has(root_var) and topology.wire_ids.has(root_var):
			topology.wired_short_roots.append(String(root_var))

	# Step 3: Collect resistive elements (resistors + both potentiometer sections), LED junctions, and
	# the nodes that buzzers, OLEDs, sensors and servos look at
	topology.resistor_edges = _collect_resistor_edges(comp_list, uf_parent)
	for comp: ComponentInstance in comp_list:
		if comp.component_data == null:
			continue
		if comp.is_led():
			_append_led_junction(topology.leds, uf_parent, comp, "A", "K")
		elif comp.is_rgb_led():
			for channel: String in RGB_CHANNELS:
				_append_led_junction(topology.leds, uf_parent, comp, channel, "GND")
		elif comp.is_buzzer():
			topology.buzzer_roots[comp.instance_id] = [
				_uf_find(uf_parent, CircuitGraph.make_pin_key(comp.instance_id, "POS")),
				_uf_find(uf_parent, CircuitGraph.make_pin_key(comp.instance_id, "NEG")),
			]
		elif comp.is_oled():
			topology.i2c_links[comp.instance_id] = _find_i2c_boards(comp, comp_list, uf_parent)
		elif comp.is_temperature_sensor():
			topology.sensor_roots[comp.instance_id] = _uf_find(
				uf_parent, CircuitGraph.make_pin_key(comp.instance_id, "DQ")
			)
		elif comp.is_servo():
			topology.servo_roots[comp.instance_id] = _uf_find(
				uf_parent, CircuitGraph.make_pin_key(comp.instance_id, "PWM")
			)
		elif comp.is_distance_sensor():
			topology.distance_roots[comp.instance_id] = [
				_uf_find(uf_parent, CircuitGraph.make_pin_key(comp.instance_id, "TRIG")),
				_uf_find(uf_parent, CircuitGraph.make_pin_key(comp.instance_id, "ECHO")),
			]
	return topology


## Solves the circuit for the rails plus whatever the sketches drive, and updates every visual.
func _solve_topology() -> void:
	var topology: Topology = _topology
	var supernode_pins: Dictionary = topology.pins
	var supernode_pos_v: Dictionary = {}
	var supernode_has_gnd: Dictionary = {}
	# Root -> { "min_v", "max_v", "strict" } over everything that fixes its voltage
	var source_ranges: Dictionary = {}
	# Root -> keys of the board pins that drive it, with "" for a supply or GND pin
	var drivers: Dictionary = {}
	for rail: Dictionary in topology.rails:
		var root: String = rail["root"]
		(drivers.get_or_add(root, []) as Array).append("")
		var volts: float = rail["volts"]
		_note_source(source_ranges, root, volts, _mcu_boards.has(rail["board_id"]))
		if volts > 0.0:
			supernode_pos_v[root] = maxf(float(supernode_pos_v.get(root, 0.0)), volts)
		else:
			supernode_has_gnd[root] = true

	# Pins driven by sketches. A PWM pin alternates between logic_v and 0 V, see Step 5.
	var pwm_sources: Dictionary = {}
	# Node -> angle of the servo pulses that a sketch sends on it
	var servo_angles_deg: Dictionary = {}
	var pullups: Array[Dictionary] = []
	for comp: ComponentInstance in topology.components:
		if not _mcu_boards.has(comp.instance_id):
			continue
		var logic_v: float = comp.component_data.get_sim_float("voltage_v", 3.3)
		var mcu_pins: Dictionary = (_mcu_boards[comp.instance_id] as Dictionary)["pins"]
		for pid: String in mcu_pins:
			var mcu_pin: Dictionary = mcu_pins[pid]
			var pin_key: String = CircuitGraph.make_pin_key(comp.instance_id, pid)
			var root: String = _uf_find(topology.uf_parent, pin_key)
			if mcu_pin["mode"] == McuRuntime.MODE_INPUT_PULLUP:
				pullups.append({
					"supply": CircuitGraph.make_pin_key(comp.instance_id, MCU_LOGIC_NODE),
					"volts": logic_v,
					"root": root,
				})
			if mcu_pin["mode"] != McuRuntime.MODE_OUTPUT:
				continue
			(drivers.get_or_add(root, []) as Array).append(pin_key)
			var duty: float = float(mcu_pin["value"])
			if int(mcu_pin["pwm"]) >= 0:
				duty = float(mcu_pin["pwm"]) / McuRuntime.PWM_MAX
			elif mcu_pin.has("servo_deg"):
				duty = McuRuntime.get_servo_duty(mcu_pin["servo_deg"])
				servo_angles_deg[root] = float(mcu_pin["servo_deg"])
			_note_source(source_ranges, root, logic_v * duty, true)
			if duty >= 1.0:
				supernode_pos_v[root] = maxf(float(supernode_pos_v.get(root, 0.0)), logic_v)
			elif duty <= 0.0:
				supernode_has_gnd[root] = true
			else:
				pwm_sources[root] = { "duty": duty, "volts": logic_v }

	# Step 4: Detect Short Circuits (static CircuitGraph shorts, live button-closed shorts, and driven
	# pins against any other voltage)
	var short_roots: Dictionary = {}
	for root: String in topology.wired_short_roots:
		short_roots[root] = true
	for root_var: Variant in source_ranges.keys():
		var source_range: Dictionary = source_ranges[root_var]
		var driven_short: bool = (
			bool(source_range["strict"])
			and float(source_range["max_v"]) - float(source_range["min_v"]) > SOURCE_TOLERANCE_V
		)
		if driven_short or (supernode_pos_v.has(root_var) and supernode_has_gnd.has(root_var)):
			short_roots[root_var] = true
	if topology.has_graph_short or not short_roots.is_empty():
		_cut_power(short_roots)
		return

	# Pull-ups work without a wire to 3V3: each board has its own supply node inside
	var resistor_edges: Array[Dictionary] = topology.resistor_edges
	if not pullups.is_empty():
		resistor_edges = resistor_edges.duplicate()
	for pullup: Dictionary in pullups:
		supernode_pos_v[pullup["supply"]] = pullup["volts"]
		resistor_edges.append({
			"a": pullup["supply"], "b": pullup["root"], "ohm": MCU_PULLUP_OHM,
		})

	# Steps 5 + 6: Solve the circuit. With PWM pins it is solved once per part of the PWM period, with
	# each pin fully HIGH or LOW, and weighted by time. So an LED still sees the peak voltage and dims
	# with the duty, while pin voltages read as the average a multimeter shows.
	var leds: Array[Dictionary] = topology.leds
	var supernode_eff_v: Dictionary = {}
	# Root -> { "pos", "gnd", "ohm" }: what it reaches at any time, and its lowest series resistance.
	# Nodes without a source, resistor or LED are left out: they float.
	var reach: Dictionary = {}
	var led_totals: Array[Dictionary] = []
	for led: Dictionary in leds:
		led_totals.append({})
	var buzzer_peaks_v: Dictionary = {}
	for phase: Dictionary in _split_pwm_period(pwm_sources):
		var weight: float = float(phase["weight"])
		var phase_pos_v: Dictionary = supernode_pos_v.duplicate()
		var phase_gnd: Dictionary = supernode_has_gnd.duplicate()
		for root_var: Variant in pwm_sources.keys():
			var pwm: Dictionary = pwm_sources[root_var]
			if float(pwm["duty"]) > float(phase["start"]):
				phase_pos_v[root_var] = float(pwm["volts"])
			else:
				phase_gnd[root_var] = true

		var levels: String = "%s %s %s" % [phase_pos_v, phase_gnd, pullups]
		if not topology.solutions.has(levels):
			if topology.solutions.size() >= MAX_KEPT_SOLUTIONS:
				topology.solutions.clear()
			topology.solutions[levels] = _solve_circuit(phase_pos_v, phase_gnd, resistor_edges, leds)
		var solution: Dictionary = topology.solutions[levels]
		var node_v: Dictionary = solution["node_v"]
		var pos_dist: Dictionary = solution["pos_dist"]
		var gnd_dist: Dictionary = solution["gnd_dist"]
		var phase_v: Dictionary = {}
		for root_var: Variant in node_v.keys():
			var has_p: bool = pos_dist.has(root_var)
			var has_g: bool = gnd_dist.has(root_var)
			phase_v[root_var] = float(node_v[root_var]) if has_p or has_g else 0.0
			supernode_eff_v[root_var] = (
				float(supernode_eff_v.get(root_var, 0.0)) + weight * float(phase_v[root_var])
			)
			if not reach.has(root_var):
				reach[root_var] = { "pos": false, "gnd": false, "ohm": INF }
			var seen: Dictionary = reach[root_var]
			seen["pos"] = bool(seen["pos"]) or has_p
			seen["gnd"] = bool(seen["gnd"]) or has_g
			seen["ohm"] = minf(
				float(seen["ohm"]),
				minf(float(pos_dist.get(root_var, INF)), float(gnd_dist.get(root_var, INF)))
			)
		for i: int in range(leds.size()):
			_add_junction_phase(led_totals[i], solution["junctions"][i], weight)
		for buzzer_id: String in topology.buzzer_roots:
			var roots: Array = topology.buzzer_roots[buzzer_id]
			buzzer_peaks_v[buzzer_id] = maxf(
				float(buzzer_peaks_v.get(buzzer_id, -INF)),
				float(phase_v.get(roots[0], 0.0)) - float(phase_v.get(roots[1], 0.0))
			)

	# Step 7: Compute Pin Electrical States. get_pin_state() reports the pins of all other nodes as
	# floating.
	for root_var: Variant in reach.keys():
		var r: String = String(root_var)
		if not supernode_pins.has(r):
			continue
		var has_p: bool = bool(reach[r]["pos"])
		var has_g: bool = bool(reach[r]["gnd"])
		var state_name: String = "floating"
		var eff_v: float = 0.0
		var limited: bool = false
		var label_str: String = "Floating"

		if supernode_pos_v.has(r):
			state_name = "power"
			eff_v = float(supernode_pos_v[r])
			label_str = _format_voltage(eff_v)
		elif supernode_has_gnd.has(r):
			state_name = "gnd"
			label_str = "GND (0V)"
		elif has_p or has_g:
			eff_v = float(supernode_eff_v[r])
			limited = float(reach[r]["ohm"]) > 0.0
			# Anything that would read 0.00V is reported as ground
			if eff_v < 0.005:
				state_name = "gnd"
				label_str = "GND (0V)"
			else:
				state_name = "power"
				label_str = _format_voltage(eff_v, has_p and has_g)

		supernode_eff_v[r] = eff_v
		var pin_state_dict: Dictionary = {
			"state": state_name,
			"voltage_v": eff_v,
			"has_power": has_p,
			"has_gnd": has_g,
			"current_limited": limited,
			"label": label_str,
		}
		for pk_var: Variant in (supernode_pins[r] as Array):
			_pin_states[String(pk_var)] = pin_state_dict

	# Step 8: Evaluate LEDs, RGB LED channels, buzzers, OLEDs, sensors, servos & Power Supply Indicators
	var junctions_by_comp: Dictionary = {}
	for i: int in range(leds.size()):
		var led: Dictionary = leds[i]
		var state: Dictionary = _finish_junction(led_totals[i], led, supernode_eff_v)
		var comp_id: String = String(led["instance_id"])
		if not junctions_by_comp.has(comp_id):
			junctions_by_comp[comp_id] = {}
		(junctions_by_comp[comp_id] as Dictionary)[String(led["anode_pin"])] = state

	# A line held at a fixed voltage or driven by a sketch cannot carry data
	var held_roots: Dictionary = supernode_pos_v.duplicate()
	held_roots.merge(supernode_has_gnd)
	held_roots.merge(pwm_sources)

	var overcurrent_ids: Array[String] = []
	for comp: ComponentInstance in topology.components:
		if comp.get_sim_type() == "power_source":
			comp.set_power_indicator_active(true, false)
			continue
		if comp.is_buzzer():
			_evaluate_buzzer(comp, float(buzzer_peaks_v[comp.instance_id]))
			continue
		if comp.is_oled():
			var link: Dictionary = topology.i2c_links[comp.instance_id]
			var held: bool = held_roots.has(link["sda"]) or held_roots.has(link["scl"])
			_evaluate_oled(comp, PackedStringArray() if held else link["boards"])
			continue
		if comp.is_temperature_sensor():
			_evaluate_sensor(comp, held_roots)
			continue
		if comp.is_servo():
			_evaluate_servo(comp, servo_angles_deg)
			continue
		if comp.is_distance_sensor():
			_evaluate_distance_sensor(comp, drivers)
			continue
		var junctions: Dictionary = junctions_by_comp.get(comp.instance_id, {}) as Dictionary
		if comp.is_led():
			if not junctions.has("A"):
				comp.set_led_state(false, false)
				continue
			var state: Dictionary = junctions["A"] as Dictionary
			comp.set_led_state(
				bool(state["lit"]), bool(state["overcurrent"]), null, float(state["brightness"])
			)
			_led_states[comp.instance_id] = state
		elif comp.is_rgb_led():
			var any_lit: bool = false
			var any_overcurrent: bool = false
			var levels := Vector3.ZERO
			for i: int in range(RGB_CHANNELS.size()):
				var state: Dictionary = junctions.get(RGB_CHANNELS[i], {}) as Dictionary
				any_lit = any_lit or bool(state.get("lit", false))
				any_overcurrent = any_overcurrent or bool(state.get("overcurrent", false))
				levels[i] = float(state.get("brightness", 0.0))
			comp.set_rgb_led_state(levels, any_overcurrent)
			_led_states[comp.instance_id] = {
				"lit": any_lit, "overcurrent": any_overcurrent, "channels": junctions,
			}
		else:
			continue
		if bool((_led_states[comp.instance_id] as Dictionary)["overcurrent"]):
			overcurrent_ids.append(comp.instance_id)

	overcurrent_ids.sort()
	_overcurrent_led_ids = PackedStringArray(overcurrent_ids)
	if not _overcurrent_led_ids.is_empty():
		_warnings.append({
			"type": "led_overcurrent",
			"severity": "warning",
			"led_ids": _overcurrent_led_ids.duplicate(),
			"message": OVERCURRENT_WARNING_TEXT,
		})


## Reports a short circuit on these nodes and switches everything off.
func _cut_power(short_roots: Dictionary) -> void:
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
		"message": CircuitGraph.SHORT_CIRCUIT_WARNING_TEXT,
		"wire_ids": _short_circuit_wire_ids.duplicate(),
	})

	# Halt power delivery: LEDs, buzzers and OLEDs off, power indicators red, pins flagged halted
	for comp: ComponentInstance in _topology.components:
		if comp.is_led():
			comp.set_led_state(false, false)
			_led_states[comp.instance_id] = {
				"lit": false,
				"overcurrent": false,
				"anode_v": 0.0,
				"cathode_v": 0.0,
				"series_resistance_ohm": 0.0,
				"current_a": 0.0,
				"brightness": 0.0,
			}
		elif comp.is_rgb_led():
			comp.set_rgb_led_state(Vector3.ZERO)
			_led_states[comp.instance_id] = {
				"lit": false, "overcurrent": false, "channels": {},
			}
		elif comp.is_buzzer():
			comp.set_buzzer_active(false)
			_buzzer_states[comp.instance_id] = { "active": false, "voltage_v": 0.0 }
		elif comp.is_oled():
			comp.set_oled_state(false)
			_oled_states[comp.instance_id] = {
				"powered": false, "vcc_v": 0.0, "i2c_connected": false,
			}
		elif comp.is_temperature_sensor():
			_sensor_states[comp.instance_id] = {
				"powered": false, "vcc_v": 0.0, "readable": false,
			}
		elif comp.is_servo():
			_set_servo_state(comp, false, 0.0, false)
		elif comp.is_distance_sensor():
			_distance_states[comp.instance_id] = {
				"powered": false, "vcc_v": 0.0, "readable": false,
			}
		elif comp.get_sim_type() == "power_source":
			comp.set_power_indicator_active(true, true)

	var cut_state: Dictionary = {
		"state": "short_circuit",
		"voltage_v": 0.0,
		"has_power": false,
		"has_gnd": false,
		"current_limited": false,
		"label": "SHORT CIRCUIT",
	}
	for key_var: Variant in _topology.uf_parent.keys():
		_pin_states[key_var] = cut_state


## A buzzer draws no current in this model: it sounds when POS is at least min_v above NEG. A
## floating pin has no voltage to compare, so it always keeps the buzzer silent. A PWM pulse counts
## with its peak voltage; the reported voltage is the average.
func _evaluate_buzzer(comp: ComponentInstance, peak_v: float) -> void:
	var pos: Dictionary = get_pin_state(comp.instance_id, "POS")
	var neg: Dictionary = get_pin_state(comp.instance_id, "NEG")
	var volts: float = 0.0
	var active: bool = false
	if String(pos["state"]) != "floating" and String(neg["state"]) != "floating":
		volts = float(pos["voltage_v"]) - float(neg["voltage_v"])
		active = peak_v >= comp.component_data.get_sim_float("min_v", 2.0) - MIN_V_TOLERANCE_V
	_buzzer_states[comp.instance_id] = { "active": active, "voltage_v": volts }
	comp.set_buzzer_active(active)


## An OLED turns on when VCC reaches min_v and its GND pin sits at 0 V. It shows the text and
## pixels of the first linked board whose sketch has used the display.
func _evaluate_oled(comp: ComponentInstance, linked_boards: PackedStringArray) -> void:
	var i2c_linked: bool = not linked_boards.is_empty()
	var firmware_lines := PackedStringArray()
	var firmware_frame := PackedByteArray()
	for board_id: String in linked_boards:
		if firmware_lines.is_empty() and _mcu_boards.has(board_id):
			firmware_lines = (_mcu_boards[board_id] as Dictionary)["oled_lines"]
			firmware_frame = (_mcu_boards[board_id] as Dictionary)["oled_frame"]
	var vcc_v: float = float(get_pin_state(comp.instance_id, "VCC")["voltage_v"])
	var powered: bool = _is_module_powered(comp, vcc_v)
	_oled_states[comp.instance_id] = {
		"powered": powered, "vcc_v": vcc_v, "i2c_connected": powered and i2c_linked,
	}
	comp.set_oled_state(powered, vcc_v, i2c_linked, firmware_lines, firmware_frame)


## A DS18B20 draws no current in this model. The first one placed answers when several share a line.
func _evaluate_sensor(comp: ComponentInstance, held_roots: Dictionary) -> void:
	var vcc_v: float = float(get_pin_state(comp.instance_id, "VCC")["voltage_v"])
	var powered: bool = _is_module_powered(comp, vcc_v)
	var root: String = _topology.sensor_roots[comp.instance_id]
	var readable: bool = powered and not held_roots.has(root)
	_sensor_states[comp.instance_id] = {
		"powered": powered, "vcc_v": vcc_v, "readable": readable,
	}
	if readable and not _sensors_by_root.has(root):
		_sensors_by_root[root] = comp


## An HC-SR04 draws no current in this model. Sketches may drive TRIG with the pin they read it from, as
## most real ones do.
func _evaluate_distance_sensor(comp: ComponentInstance, drivers: Dictionary) -> void:
	var vcc_v: float = float(get_pin_state(comp.instance_id, "VCC")["voltage_v"])
	var powered: bool = _is_module_powered(comp, vcc_v)
	var roots: Array = _topology.distance_roots[comp.instance_id]
	var trig_drivers: Array = drivers.get(roots[0], [])
	var readable: bool = (
		powered and roots[0] != roots[1] and not drivers.has(roots[1])
		and (trig_drivers.is_empty() or (trig_drivers.size() == 1 and trig_drivers[0] != ""))
	)
	_distance_states[comp.instance_id] = {
		"powered": powered, "vcc_v": vcc_v, "readable": readable,
	}
	if readable:
		_distance_links.append({
			"sensor": comp, "trig_root": roots[0], "echo_root": roots[1],
			"trig_driver": "" if trig_drivers.is_empty() else trig_drivers[0],
		})


## A servo draws no current in this model. Without power or without servo pulses the horn stays where
## it is.
func _evaluate_servo(comp: ComponentInstance, servo_angles_deg: Dictionary) -> void:
	var vcc_v: float = float(get_pin_state(comp.instance_id, "VCC")["voltage_v"])
	var powered: bool = _is_module_powered(comp, vcc_v)
	var root: String = _topology.servo_roots[comp.instance_id]
	var driven: bool = powered and servo_angles_deg.has(root)
	if driven:
		comp.set_servo_angle_deg(servo_angles_deg[root])
	_set_servo_state(comp, powered, vcc_v, driven)


func _set_servo_state(comp: ComponentInstance, powered: bool, vcc_v: float, driven: bool) -> void:
	comp.set_servo_power(powered, vcc_v)
	_servo_states[comp.instance_id] = {
		"powered": powered, "vcc_v": vcc_v, "driven": driven,
		"angle_deg": comp.get_servo_angle_deg(),
	}


## OLEDs, sensors and servos work when VCC reaches min_v and their GND pin sits at 0 V.
func _is_module_powered(comp: ComponentInstance, vcc_v: float) -> bool:
	return (
		String(get_pin_state(comp.instance_id, "GND")["state"]) == "gnd"
		and vcc_v >= comp.component_data.get_sim_float("min_v", 3.0) - MIN_V_TOLERANCE_V
	)


## IDs of the MCU boards on which SDA and SCL reach two separate signal pins. Dedicated I2C pins must
## match (SDA to SDA), other signal pins are accepted for either line. Returns the two nodes as well.
static func _find_i2c_boards(
	oled: ComponentInstance,
	comp_list: Array[ComponentInstance],
	uf_parent: Dictionary
) -> Dictionary:
	var linked := PackedStringArray()
	var sda: String = _uf_find(uf_parent, CircuitGraph.make_pin_key(oled.instance_id, "SDA"))
	var scl: String = _uf_find(uf_parent, CircuitGraph.make_pin_key(oled.instance_id, "SCL"))
	if sda == scl:
		return { "sda": sda, "scl": scl, "boards": linked }
	for board: ComponentInstance in comp_list:
		if board.component_data == null or board.component_data.category != "Boards":
			continue
		# Only boards with I2C pins count as MCUs, which leaves out the bench power supply
		var is_mcu: bool = false
		var has_sda: bool = false
		var has_scl: bool = false
		for pin: Dictionary in board.component_data.pins:
			var pin_id: String = String(pin["id"])
			var pin_type: String = String(pin["type"])
			if pin_type == CircuitGraph.TYPE_POWER or pin_type == CircuitGraph.TYPE_GND:
				continue
			var dedicated: bool = pin_type == "i2c"
			is_mcu = is_mcu or dedicated
			var root: String = _uf_find(
				uf_parent, CircuitGraph.make_pin_key(board.instance_id, pin_id)
			)
			if root == sda and (not dedicated or pin_id.contains("SDA")):
				has_sda = true
			elif root == scl and (not dedicated or pin_id.contains("SCL")):
				has_scl = true
		if is_mcu and has_sda and has_scl:
			linked.append(board.instance_id)
	return { "sda": sda, "scl": scl, "boards": linked }


## Equivalent resistance in ohms between two pins, or INF for an open circuit. Works with the
## simulation on or off: supplies and LEDs count as open, and buttons conduct only while latched.
func measure_resistance_ohm(
	comp_a: ComponentInstance,
	pin_a: String,
	comp_b: ComponentInstance,
	pin_b: String,
	components: Array[ComponentInstance],
	wires: Array[WireInstance]
) -> float:
	var comp_list: Array[ComponentInstance] = _live_components(components)
	var uf_parent: Dictionary = _build_supernodes(comp_list, _live_wires(wires, comp_list))
	var key_a: String = CircuitGraph.make_pin_key(comp_a.instance_id, pin_a)
	var key_b: String = CircuitGraph.make_pin_key(comp_b.instance_id, pin_b)
	if not uf_parent.has(key_a) or not uf_parent.has(key_b):
		return INF
	var root_a: String = _uf_find(uf_parent, key_a)
	var root_b: String = _uf_find(uf_parent, key_b)
	if root_a == root_b:
		return 0.0

	# Only the network reachable from A matters
	var all_edges: Array[Dictionary] = _collect_resistor_edges(comp_list, uf_parent)
	var adj: Dictionary = {}
	for edge: Dictionary in all_edges:
		_add_edge(adj, String(edge["a"]), String(edge["b"]), float(edge["ohm"]))
		_add_edge(adj, String(edge["b"]), String(edge["a"]), float(edge["ohm"]))
	var reachable: Dictionary = _min_resistance({ root_a: true }, adj, {})
	if not reachable.has(root_b):
		return INF

	# Hold A at 1 V and B at 0 V, then R = 1 V / current arriving at B
	var edges: Array[Dictionary] = []
	for edge: Dictionary in all_edges:
		if reachable.has(edge["a"]):
			edges.append(edge)
	var no_leds: Array[Dictionary] = []
	var volts: Dictionary = _solve_dc({ root_a: 1.0, root_b: 0.0 }, edges, no_leds)
	var current_a: float = 0.0
	for edge: Dictionary in edges:
		if edge["a"] == root_b:
			current_a += float(volts[edge["b"]]) / float(edge["ohm"])
		elif edge["b"] == root_b:
			current_a += float(volts[edge["a"]]) / float(edge["ohm"])
	return 1.0 / current_a if current_a > 0.0 else INF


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


## Union-Find of every pin joined with zero impedance: wires, internal_nets, solder bridges, latched
## buttons and potentiometer end stops. A wire end in an unsoldered perfboard pad joins nothing.
func _build_supernodes(
	comp_list: Array[ComponentInstance], live_wires: Array[WireInstance]
) -> Dictionary:
	var uf_parent: Dictionary = {}
	for comp: ComponentInstance in comp_list:
		if comp.component_data == null:
			continue
		for pin: Dictionary in comp.component_data.pins:
			var pid: String = String(pin.get("id", ""))
			if not pid.is_empty():
				_uf_add(uf_parent, CircuitGraph.make_pin_key(comp.instance_id, pid))

		# Internal nets (breadboard rails/columns, tactile button sides 1A-1B and 2A-2B) and
		# perfboard solder bridges
		for group: PackedStringArray in comp.get_joined_pin_groups():
			_union_pins(uf_parent, comp.instance_id, group)

		# Pressed tactile button bridges side 1 <-> side 2
		if comp.is_interactive_button() and is_button_pressed(comp.instance_id):
			var pin_ids := PackedStringArray()
			for pin: Dictionary in comp.component_data.pins:
				pin_ids.append(String(pin.get("id", "")))
			_union_pins(uf_parent, comp.instance_id, pin_ids)

		# A potentiometer section at the end of its travel is a direct 0 ohm connection
		if comp.is_potentiometer():
			for section: Dictionary in _get_pot_sections(comp):
				if float(section["ohm"]) < POT_BRIDGE_OHM:
					_uf_union(uf_parent, String(section["a"]), String(section["b"]))

	for wire: WireInstance in live_wires:
		var keys: PackedStringArray = wire.get_contact_keys()
		for key: String in keys:
			_uf_add(uf_parent, key)
		if keys.size() == 2:
			_uf_union(uf_parent, keys[0], keys[1])
	return uf_parent


static func _union_pins(
	uf_parent: Dictionary, instance_id: String, pin_ids: PackedStringArray
) -> void:
	if pin_ids.size() < 2:
		return
	var first_key: String = CircuitGraph.make_pin_key(instance_id, pin_ids[0])
	_uf_add(uf_parent, first_key)
	for i: int in range(1, pin_ids.size()):
		var key: String = CircuitGraph.make_pin_key(instance_id, pin_ids[i])
		_uf_add(uf_parent, key)
		_uf_union(uf_parent, first_key, key)


## Resistors and both potentiometer sections as edges between supernode roots.
static func _collect_resistor_edges(
	comp_list: Array[ComponentInstance], uf_parent: Dictionary
) -> Array[Dictionary]:
	var edges: Array[Dictionary] = []
	for comp: ComponentInstance in comp_list:
		if comp.component_data == null:
			continue
		var sections: Array[Dictionary] = []
		if comp.is_potentiometer():
			sections = _get_pot_sections(comp)
		elif comp.get_sim_type() == "resistor" and comp.component_data.pins.size() >= 2:
			var pins: Array[Dictionary] = comp.component_data.pins
			sections.append({
				"a": CircuitGraph.make_pin_key(comp.instance_id, String(pins[0].get("id", ""))),
				"b": CircuitGraph.make_pin_key(comp.instance_id, String(pins[1].get("id", ""))),
				"ohm": maxf(comp.component_data.get_sim_float("resistance_ohm", 220.0), 1.0),
			})
		for section: Dictionary in sections:
			var ra: String = _uf_find(uf_parent, String(section["a"]))
			var rb: String = _uf_find(uf_parent, String(section["b"]))
			if ra != rb:
				edges.append({ "a": ra, "b": rb, "ohm": float(section["ohm"]) })
	return edges


func _clear_eval_state() -> void:
	_pin_states.clear()
	_led_states.clear()
	_buzzer_states.clear()
	_oled_states.clear()
	_sensor_states.clear()
	_servo_states.clear()
	_sensors_by_root.clear()
	_distance_states.clear()
	_distance_links.clear()
	_short_circuit = false
	_short_circuit_wire_ids = PackedStringArray()
	_overcurrent_led_ids = PackedStringArray()
	_warnings.clear()


## The two series resistances of a potentiometer at its current wiper position, as pin-key edges.
static func _get_pot_sections(comp: ComponentInstance) -> Array[Dictionary]:
	var max_ohm: float = comp.component_data.get_sim_float("max_resistance_ohm", 10000.0)
	var wiper: float = comp.get_wiper_position()
	var wiper_key: String = CircuitGraph.make_pin_key(comp.instance_id, "WIPER")
	return [
		{
			"a": CircuitGraph.make_pin_key(comp.instance_id, "PIN_1"),
			"b": wiper_key,
			"ohm": max_ohm * wiper,
		},
		{
			"a": wiper_key,
			"b": CircuitGraph.make_pin_key(comp.instance_id, "PIN_3"),
			"ohm": max_ohm * (1.0 - wiper),
		},
	]


static func _append_led_junction(
	leds: Array[Dictionary],
	uf_parent: Dictionary,
	comp: ComponentInstance,
	anode_pin: String,
	cathode_pin: String
) -> void:
	var key_a: String = CircuitGraph.make_pin_key(comp.instance_id, anode_pin)
	var key_k: String = CircuitGraph.make_pin_key(comp.instance_id, cathode_pin)
	if not uf_parent.has(key_a) or not uf_parent.has(key_k):
		return
	leds.append({
		"instance_id": comp.instance_id,
		"anode_pin": anode_pin,
		"a": _uf_find(uf_parent, key_a),
		"k": _uf_find(uf_parent, key_k),
		"forward_v": comp.component_data.get_sim_float("forward_v", 2.0),
		"current_a": 0.0,
	})


## One LED in one part of the PWM period: its current and the series resistance it flows through.
static func _evaluate_junction(
	led: Dictionary, pos_dist: Dictionary, gnd_dist: Dictionary, pos_sources: Dictionary
) -> Dictionary:
	var root_k: String = String(led["k"])
	var current_a: float = float(led["current_a"])
	if current_a <= LED_MIN_CURRENT_A:
		return { "current_a": 0.0, "series_resistance_ohm": 0.0, "overcurrent": false }
	# The cathode may also sink into a lower positive rail, which counts as a direct connection
	var sink_r: float = 0.0 if pos_sources.has(root_k) else float(gnd_dist.get(root_k, INF))
	var series_r: float = float(pos_dist.get(String(led["a"]), INF)) + sink_r
	return {
		"current_a": current_a,
		"series_resistance_ohm": series_r,
		"overcurrent": series_r <= 0.0001,
	}


## Adds one part of the PWM period to `total`: the average current, and the resistance at the peak.
static func _add_junction_phase(total: Dictionary, part: Dictionary, weight: float) -> void:
	if float(part["current_a"]) > float(total.get("peak_a", -1.0)):
		total["peak_a"] = part["current_a"]
		total["series_resistance_ohm"] = part["series_resistance_ohm"]
	total["current_a"] = float(total.get("current_a", 0.0)) + weight * float(part["current_a"])
	total["overcurrent"] = bool(total.get("overcurrent", false)) or bool(part["overcurrent"])


static func _finish_junction(total: Dictionary, led: Dictionary, eff_v: Dictionary) -> Dictionary:
	var current_a: float = float(total["current_a"])
	var lit: bool = current_a > LED_MIN_CURRENT_A
	return {
		"lit": lit,
		"overcurrent": lit and bool(total["overcurrent"]),
		"anode_v": float(eff_v.get(String(led["a"]), 0.0)),
		"cathode_v": float(eff_v.get(String(led["k"]), 0.0)),
		"series_resistance_ohm": float(total["series_resistance_ohm"]) if lit else 0.0,
		"current_a": current_a if lit else 0.0,
		"brightness": _current_to_brightness(current_a) if lit else 0.0,
	}


## Eyes respond roughly to the square root of light output, so low currents stay visible.
static func _current_to_brightness(current_a: float) -> float:
	return sqrt(clampf(current_a / LED_FULL_GLOW_A, 0.0, 1.0))


static func _note_source(ranges: Dictionary, root: String, volts: float, strict: bool) -> void:
	var known: Dictionary = ranges.get_or_add(
		root, { "min_v": volts, "max_v": volts, "strict": false }
	)
	known["min_v"] = minf(float(known["min_v"]), volts)
	known["max_v"] = maxf(float(known["max_v"]), volts)
	known["strict"] = bool(known["strict"]) or strict


## Splits one PWM period (0.0 to 1.0) where pins switch. All pins go HIGH together at the start, as
## they do on one hardware timer, and LOW after their duty. Without PWM there is one part.
static func _split_pwm_period(pwm_sources: Dictionary) -> Array[Dictionary]:
	var edges: Array[float] = [1.0]
	for pwm: Dictionary in pwm_sources.values():
		if not edges.has(pwm["duty"]):
			edges.append(pwm["duty"])
	edges.sort()
	var phases: Array[Dictionary] = []
	var start: float = 0.0
	for edge: float in edges:
		phases.append({ "start": start, "weight": edge - start })
		start = edge
	return phases


## Node voltages, plus the minimum series resistance of every node to a positive source and to GND.
## Conducting LEDs pass current one way with no resistance of their own. "junctions" has one entry
## per LED, see _evaluate_junction().
static func _solve_circuit(
	pos_v: Dictionary,
	gnd: Dictionary,
	resistor_edges: Array[Dictionary],
	leds: Array[Dictionary]
) -> Dictionary:
	var fixed_v: Dictionary = {}
	for root_var: Variant in gnd.keys():
		fixed_v[root_var] = 0.0
	for root_var: Variant in pos_v.keys():
		fixed_v[root_var] = float(pos_v[root_var])
	var node_v: Dictionary = _solve_dc(fixed_v, resistor_edges, leds)

	var pos_adj: Dictionary = {}
	var gnd_adj: Dictionary = {}
	for edge: Dictionary in resistor_edges:
		for adj: Dictionary in [pos_adj, gnd_adj]:
			_add_edge(adj, String(edge["a"]), String(edge["b"]), float(edge["ohm"]))
			_add_edge(adj, String(edge["b"]), String(edge["a"]), float(edge["ohm"]))
	for led: Dictionary in leds:
		if float(led["current_a"]) > LED_MIN_CURRENT_A:
			_add_edge(pos_adj, String(led["a"]), String(led["k"]), 0.0)
			_add_edge(gnd_adj, String(led["k"]), String(led["a"]), 0.0)
	var pos_dist: Dictionary = _min_resistance(pos_v, pos_adj, gnd)
	var gnd_dist: Dictionary = _min_resistance(gnd, gnd_adj, pos_v)
	var junctions: Array[Dictionary] = []
	for led: Dictionary in leds:
		junctions.append(_evaluate_junction(led, pos_dist, gnd_dist, pos_v))
	return {
		"node_v": node_v, "pos_dist": pos_dist, "gnd_dist": gnd_dist, "junctions": junctions,
	}


## Solves node voltages for resistors + LEDs between fixed-voltage nodes, returning root -> volts and
## writing "current_a" into each LED. An LED is either open or a forward drop with a small series
## resistance; states are switched until every LED agrees with the voltage across it.
static func _solve_dc(
	fixed_v: Dictionary, resistor_edges: Array[Dictionary], leds: Array[Dictionary]
) -> Dictionary:
	var index: Dictionary = {}
	for edge: Dictionary in resistor_edges:
		_index_node(index, fixed_v, String(edge["a"]))
		_index_node(index, fixed_v, String(edge["b"]))
	for led: Dictionary in leds:
		_index_node(index, fixed_v, String(led["a"]))
		_index_node(index, fixed_v, String(led["k"]))

	var conducting: Array[bool] = []
	conducting.resize(leds.size())
	conducting.fill(true)
	var volts: Dictionary = {}
	var max_passes: int = 4 * leds.size() + 8

	for pass_i: int in range(max_passes):
		var n: int = index.size()
		var leak := PackedFloat64Array()
		var inflow := PackedFloat64Array()
		leak.resize(n)
		leak.fill(LEAK_CONDUCTANCE_S)
		inflow.resize(n)
		var links: Array[Dictionary] = []
		for i: int in range(n):
			links.append({})
		for edge: Dictionary in resistor_edges:
			_stamp(
				index, fixed_v, leak, inflow, links,
				String(edge["a"]), String(edge["b"]), 1.0 / float(edge["ohm"]), 0.0
			)
		for i: int in range(leds.size()):
			if conducting[i]:
				_stamp(
					index, fixed_v, leak, inflow, links,
					String(leds[i]["a"]), String(leds[i]["k"]),
					1.0 / LED_ON_RESISTANCE_OHM, float(leds[i]["forward_v"])
				)

		var solved: PackedFloat64Array = _solve_nodes(leak, inflow, links)
		volts = fixed_v.duplicate()
		for root_var: Variant in index.keys():
			volts[root_var] = solved[int(index[root_var])]

		var wrong: Array[int] = []
		for i: int in range(leds.size()):
			var led: Dictionary = leds[i]
			var excess_v: float = (
				float(volts[led["a"]]) - float(volts[led["k"]]) - float(led["forward_v"])
			)
			led["current_a"] = maxf(excess_v, 0.0) / LED_ON_RESISTANCE_OHM if conducting[i] else 0.0
			if conducting[i] and excess_v < -DIODE_TOLERANCE_V:
				wrong.append(i)
			elif not conducting[i] and excess_v > DIODE_TOLERANCE_V:
				wrong.append(i)
		if wrong.is_empty():
			break
		# Switching all at once settles fastest; one at a time afterwards avoids endless swapping
		if pass_i > leds.size():
			wrong.resize(1)
		for i: int in wrong:
			conducting[i] = not conducting[i]
	return volts


static func _index_node(index: Dictionary, fixed_v: Dictionary, root: String) -> void:
	if not fixed_v.has(root) and not index.has(root):
		index[root] = index.size()


## Adds a conductance between a and b, with an optional a -> b voltage drop, to the nodal system.
static func _stamp(
	index: Dictionary,
	fixed_v: Dictionary,
	leak: PackedFloat64Array,
	inflow: PackedFloat64Array,
	links: Array[Dictionary],
	a: String,
	b: String,
	conductance: float,
	drop_v: float
) -> void:
	if a == b:
		return
	var ia: int = int(index.get(a, -1))
	var ib: int = int(index.get(b, -1))
	if ia >= 0:
		inflow[ia] += conductance * drop_v
		if ib < 0:
			leak[ia] += conductance
			inflow[ia] += conductance * float(fixed_v[b])
	if ib >= 0:
		inflow[ib] -= conductance * drop_v
		if ia < 0:
			leak[ib] += conductance
			inflow[ib] += conductance * float(fixed_v[a])
	if ia >= 0 and ib >= 0:
		links[ia][ib] = float(links[ia].get(ib, 0.0)) + conductance
		links[ib][ia] = float(links[ib].get(ia, 0.0)) + conductance


## Sparse nodal elimination, least-connected node first. Conductances to 0 V are tracked separately
## from node-to-node links, so nothing is subtracted and nearly floating nodes stay accurate.
static func _solve_nodes(
	leak: PackedFloat64Array, inflow: PackedFloat64Array, links: Array[Dictionary]
) -> PackedFloat64Array:
	var n: int = leak.size()
	var order: Array[int] = []
	var totals := PackedFloat64Array()
	totals.resize(n)
	var remaining: Dictionary = {}
	for i: int in range(n):
		remaining[i] = true

	while not remaining.is_empty():
		var k: int = -1
		for candidate: int in remaining:
			if k < 0 or links[candidate].size() < links[k].size():
				k = candidate
		remaining.erase(k)
		order.append(k)

		var total: float = leak[k]
		for i: int in links[k]:
			total += float(links[k][i])
		totals[k] = total
		for i: int in links[k]:
			var share: float = float(links[k][i]) / total
			leak[i] += share * leak[k]
			inflow[i] += share * inflow[k]
			links[i].erase(k)
			for j: int in links[k]:
				if j != i:
					links[i][j] = float(links[i].get(j, 0.0)) + share * float(links[k][j])

	var volts := PackedFloat64Array()
	volts.resize(n)
	for step: int in range(n - 1, -1, -1):
		var k: int = order[step]
		var sum: float = inflow[k]
		for j: int in links[k]:
			sum += float(links[k][j]) * volts[j]
		volts[k] = sum / totals[k]
	return volts


static func _add_edge(adj: Dictionary, from: String, to: String, ohm: float) -> void:
	if not adj.has(from):
		adj[from] = []
	(adj[from] as Array).append({ "to": to, "ohm": ohm })


## Dijkstra: lowest total series resistance from any source node, never passing through `blocked`.
static func _min_resistance(
	sources: Dictionary, adj: Dictionary, blocked: Dictionary
) -> Dictionary:
	var dist: Dictionary = {}
	for root_var: Variant in sources.keys():
		dist[root_var] = 0.0
	var visited: Dictionary = {}
	while true:
		var best_node: String = ""
		var best_d: float = INF
		for n_var: Variant in dist.keys():
			if not visited.has(n_var) and float(dist[n_var]) < best_d:
				best_d = float(dist[n_var])
				best_node = String(n_var)
		if best_node.is_empty():
			break
		visited[best_node] = true
		for edge: Dictionary in adj.get(best_node, []):
			var nxt: String = String(edge["to"])
			var cand_d: float = best_d + float(edge["ohm"])
			if not blocked.has(nxt) and cand_d < float(dist.get(nxt, INF)):
				dist[nxt] = cand_d
	return dist


## Rails read like "5.0V"; computed voltages (or any that need it) read like "2.50V".
static func _format_voltage(v: float, precise: bool = false) -> String:
	if precise or absf(v - snappedf(v, 0.1)) >= 0.005:
		return "%.2fV" % v
	return "%.1fV" % v


static func _uf_add(parent: Dictionary, key: String) -> void:
	if not parent.has(key):
		parent[key] = key


static func _uf_find(parent: Dictionary, key: String) -> String:
	var cur: String = key
	while String(parent[cur]) != cur:
		cur = String(parent[cur])
	var walk: String = key
	while String(parent[walk]) != cur:
		var nxt: String = String(parent[walk])
		parent[walk] = cur
		walk = nxt
	return cur


static func _uf_union(parent: Dictionary, a: String, b: String) -> void:
	var ra: String = _uf_find(parent, a)
	var rb: String = _uf_find(parent, b)
	if ra == rb:
		return
	if ra < rb:
		parent[rb] = ra
	else:
		parent[ra] = rb


static func _comp_alive(comp: ComponentInstance) -> bool:
	return comp != null and is_instance_valid(comp) and not comp.is_queued_for_deletion()


static func _wire_alive(wire: WireInstance) -> bool:
	return (
		wire != null
		and is_instance_valid(wire)
		and not wire.is_queued_for_deletion()
		and wire.wire_data != null
	)
