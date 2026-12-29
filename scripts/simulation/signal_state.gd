class_name SignalState
extends RefCounted
## What every source of a circuit does from one moment on, until a sketch, a contact or the wiring changes something. The simulator
## solves averages in steps of 1 ms. The oscilloscope remembers the SignalState of each step, so ScopeTracer can still work
## out the edges between two steps when somebody looks at them.


## A single pulse that the simulator does not solve, because it is only drawn: TRIG and ECHO of an HC-SR04. The sketch got its
## reading in no time.
class Pulse:
	extends RefCounted
	var start_sec: float = 0.0
	var end_sec: float = 0.0
	## Node -> volts above GND during the pulse.
	var volts: Dictionary = {}
	var topology: CircuitTopology = null
	## True for synthesized bus bit pulses whose voltages replace the baseline instead of adding to it.
	var is_absolute: bool = false

	## True when this pulse explicitly specifies a voltage for the node of `pin_key`.
	func has_pin(pin_key: String) -> bool:
		return topology != null and not pin_key.is_empty() and topology.has_key(pin_key) and volts.has(topology.find(pin_key))

	## 0.0 for a pin that does not see the pulse.
	func get_volts(pin_key: String) -> float:
		return float(volts.get(topology.find(pin_key), 0.0)) if topology != null and topology.has_key(pin_key) else 0.0


var topology: CircuitTopology = null
var sources: CircuitSimulator.Sources = null
## Names the nodes that have a source, see CircuitSimulator._get_network().
var network_key: String = ""
## Position of each relay in CircuitTopology.relays.
var contacts := PackedByteArray()
## Resistance of each of CircuitTopology.loads.
var load_ohms := PackedFloat64Array()
## Volts of the capacitors when this began, in the order of CircuitTopology.capacitors.
var capacitor_v := PackedFloat64Array()
## Period of the slowest pulses, or 0.0 without any.
var longest_period_sec: float = 0.0
## What ScopeTracer has worked out for this state.
var plans: Dictionary = {}
var waves: Dictionary = {}
var transients: Dictionary = {}
## When this began. Unknown if nobody watched, for then it may have begun long before.
var start_sec: float = 0.0
var is_start_known: bool = false
## The state before it. Whoever keeps states has to cut this chain at the oldest one, see ScopeBuffer.
var previous: SignalState = null

var _values := PackedFloat64Array()


static func create(
	circuit: CircuitTopology, circuit_sources: CircuitSimulator.Sources, key: String, contact_positions: PackedByteArray,
	volts: PackedFloat64Array, loads: PackedFloat64Array = PackedFloat64Array()
) -> SignalState:
	var state := SignalState.new()
	state.topology = circuit
	state.sources = circuit_sources
	state.network_key = key
	state.contacts = contact_positions.duplicate()
	state.load_ohms = loads.duplicate()
	state.capacitor_v = volts.duplicate()
	for source: CircuitSource in circuit_sources.all:
		state._values.append_array([source.high_v, source.duty, source.period_sec, source.start_sec, source.high_sec])
		state.longest_period_sec = maxf(state.longest_period_sec, source.period_sec)
	return state


## True when nothing but the charge of the capacitors is different.
func is_same(other: SignalState) -> bool:
	return (
		topology == other.topology and network_key == other.network_key and contacts == other.contacts
		and load_ohms == other.load_ohms and _values == other._values
	)


## False when a part burned out and left the circuit since. Then only the recorded steps are left of this state.
func is_traceable() -> bool:
	return (
		capacitor_v.size() == topology.capacitors.size() and contacts.size() == topology.relays.size()
		and load_ohms.size() == topology.loads.size()
	)
