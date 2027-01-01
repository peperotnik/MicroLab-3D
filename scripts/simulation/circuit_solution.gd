class_name CircuitSolution
extends RefCounted
## Result of one solve. CircuitSimulator fills in the electrical part, then each ComponentBehavior reads
## it in evaluate() and reports the state of its part.

## Allowance for solver rounding when a voltage is compared with a part's minimum.
const MIN_V_TOLERANCE_V: float = 0.001

var topology: CircuitTopology
## instance_id of every powered board that runs a sketch -> { "pins", "oled_lines", "oled_frame" }.
var mcu_boards: Dictionary = {}
## instance_id of every board that has neither USB power nor a supply on its input.
var unpowered_boards: Dictionary = {}
## instance_id -> true for every module of CircuitTopology.signal_outputs that has its supply.
var powered_outputs: Dictionary = {}
## Pin key -> state, see get_pin_state(). Those that do not float also have the number of their "island".
var pin_states: Dictionary = {}
## Nodes held at a fixed voltage or driven by a sketch, which cannot carry data.
var held_roots: Dictionary = {}
## Node -> keys of the board pins that drive it, with "" for a supply or GND pin.
var drivers: Dictionary = {}
## Node -> angle of the servo pulses that a sketch sends on it.
var servo_angles_deg: Dictionary = {}
## Node -> frequency of the tone() that reaches it.
var tones_hz: Dictionary = {}
## instance_id -> highest voltage between the pins of ComponentBehavior.get_peak_pins().
var peaks_v: Dictionary = {}
## Node -> highest voltage in one PWM period.
var highest_v: Dictionary = {}
## instance_id of a part with an output signal of its own, such as ECHO -> { node -> volts while the output is HIGH },
## also behind resistors. See CompatibilityChecker.
var signals_v: Dictionary = {}
## instance_id -> { anode pin ID -> state of that LED or diode }.
var junctions: Dictionary = {}
## instance_id -> state, see CircuitSimulator.get_capacitor_state().
var capacitors: Dictionary = {}
## instance_id -> what CircuitNetwork.Period.transistors has for it.
var transistors: Dictionary = {}
## instance_id -> { "is_pulled_in", "coil_v" }.
var relays: Dictionary = {}
## instance_id -> { "powered", "vms_v", "logic_5v_v", "channels": [...] }.
var h_bridges: Dictionary = {}
## instance_id -> { "powered", "vcc_v", "channels": Array[bool], "currents_ma": Array[float] }.
var uln2003_drivers: Dictionary = {}
## instance_id of a supply with a current limit -> { "current_a": amperes that it delivers, "is_limiting", "is_blocked": the
## circuit is above its voltage all the time, so it delivers nothing }.
var supplies: Dictionary = {}
## instance_id of every part, that burned out, and key of every burned out board pin -> instance_id of its board.
var dead_parts: Dictionary = {}
var dead_pins: Dictionary = {}

## Node -> the DS18B20 that answers on it.
var sensors_by_root: Dictionary = {}
## { "sensor", "trig_root", "echo_root", "trig_driver" } per readable HC-SR04. The driver is the key of
## the one board pin that drives TRIG, or "" while none does.
var distance_links: Array[Dictionary] = []

## What the parts themselves warn about, see add_hint().
var hints: Array[Dictionary] = []

## Kind -> { instance_id -> state }.
var _states: Dictionary = {}


## Stores what a part does now. `kind` keeps the readers of one kind from seeing another.
func report(kind: StringName, comp: ComponentInstance, state: Dictionary) -> void:
	(_states.get_or_add(kind, {}) as Dictionary)[comp.instance_id] = state


## Warns about a part from its evaluate(). Shown along with what CompatibilityChecker finds.
func add_hint(type: String, comp: ComponentInstance, pin_id: String, volts: float, message: String) -> void:
	hints.append({
		"type": type, "severity": "warning", "instance_id": comp.instance_id, "pin_id": pin_id, "voltage_v": volts,
		"message": message,
	})


func get_state(kind: StringName, instance_id: String) -> Dictionary:
	return (_states.get(kind, {}) as Dictionary).get(instance_id, {})


func is_board_powered(instance_id: String) -> bool:
	return not unpowered_boards.has(instance_id)


func get_pin_state(instance_id: String, pin_id: String) -> Dictionary:
	var key: String = CircuitGraph.make_pin_key(instance_id, pin_id)
	if pin_states.has(key):
		return (pin_states[key] as Dictionary).duplicate()
	return {
		"state": "floating",
		"voltage_v": 0.0,
		"has_power": false,
		"has_gnd": false,
		"current_limited": false,
		"label": tr("Floating"),
	}


## True when a burned out pin is how this board is connected to the node.
func is_line_dead(board_id: String, root: String) -> bool:
	for pin_key: String in dead_pins:
		if dead_pins[pin_key] == board_id and topology.find(pin_key) == root:
			return true
	return false


func get_pin_voltage(comp: ComponentInstance, pin_id: String) -> float:
	return float(get_pin_state(comp.instance_id, pin_id)["voltage_v"])


## Volts of one pin state above another, or NAN when one of them floats or they belong to separate circuits.
static func get_difference_v(red: Dictionary, black: Dictionary) -> float:
	if not red.has("island") or not black.has("island") or red["island"] != black["island"]:
		return NAN
	return float(red["voltage_v"]) - float(black["voltage_v"])


## Modules (OLEDs, sensors and servos) work when VCC is at least min_v above their GND pin, unless they burned out.
func is_module_powered(comp: ComponentInstance) -> bool:
	if dead_parts.has(comp.instance_id):
		return false
	var supply_v: float = get_difference_v(
		get_pin_state(comp.instance_id, "VCC"), get_pin_state(comp.instance_id, "GND")
	)
	return supply_v >= comp.component_data.get_sim_float("min_v", 3.0) - MIN_V_TOLERANCE_V
