class_name CircuitTopology
extends RefCounted
## What a circuit looks like while no wire, button or wiper changes. Pins joined with zero resistance
## form one node (Union-Find), which is named after its root pin.

var components: Array[ComponentInstance] = []
## Node -> pin keys, and node -> wire IDs.
var pins: Dictionary = {}
var wire_ids: Dictionary = {}
## Nodes that a mounted part is plugged into.
var mount_roots: Dictionary = {}
## { "root", "volts", "board_id" } per pin that a board holds at a fixed voltage.
var rails: Array[Dictionary] = []
## instance_id of every board without USB power -> its supply input, see CircuitSimulator._find_input().
var unpowered_inputs: Dictionary = {}
## instance_id of a board -> node of the GND pin that its voltages count from.
var grounds: Dictionary = {}
## Batteries and bench supplies: sources between any two nodes.
var supplies: Array[CircuitSource] = []
## Their negative ends, those of a pin of type "gnd" and all in the order to take them as 0 V.
var supply_grounds := PackedStringArray()
var supply_references := PackedStringArray()
var has_graph_short: bool = false
var graph_short_wire_ids := PackedStringArray()
var wired_short_roots := PackedStringArray()
## { "a", "b": node, "ohm", "part": instance_id }.
var resistor_edges: Array[Dictionary] = []
## Those of them whose resistance depends on what the part does, see ComponentBehavior.get_load_ohm(). They also have its behavior
## as "load", and "ohm" is what they have at rest.
var loads: Array[Dictionary] = []
## Behaviors of the parts that turn, see ComponentBehavior.advance_motion().
var movers: Array[ComponentBehavior] = []
## Diodes and LEDs: { "instance_id", "anode_pin", "a", "k": node, "curve": DiodeCurve }.
var junctions: Array[Dictionary] = []
## { "instance_id", "a", "b": node, "farad", "ohm" }.
var capacitors: Array[Dictionary] = []
## Transistors: { "instance_id", "a": node of the collector or drain, "b": of the base or gate, "c": of the emitter or source,
## "model": BjtModel or MosfetModel }.
var transistors: Array[Dictionary] = []
## What ComponentBehavior.get_relay() says, with nodes instead of pin IDs, and the "instance_id".
var relays: Array[Dictionary] = []
## Active H-bridge motor drivers (e.g. L298N) connected to at least one wire or mount.
var h_bridges: Array[Dictionary] = []
## Active open-collector Darlington stepper drivers (e.g. ULN2003) connected to at least one wire or mount.
var uln2003_drivers: Array[Dictionary] = []
## Connected unipolar stepper motors (e.g. 28BYJ-48) for deterministic sub-frame MCU synchronization.
var steppers: Array[Dictionary] = []
## Modules with an output of their own, see ComponentBehavior.get_signal_output(): { "instance_id", "behavior", "node": the output in
## front of its resistance, "out", "supply", "ground": node, "volts", "ohm", "min_v" }.
var signal_outputs: Array[Dictionary] = []
## Parts with time-stepped switch/phase state (e.g. rotary encoder quadrature, keypad tap windows).
var timed_behaviors: Array[ComponentBehavior] = []
## instance_id -> [positive node, negative node], see ComponentBehavior.get_peak_pins().
var peak_roots: Dictionary = {}
## instance_id -> result of ComponentBehavior.link(), for the parts that have one.
var links: Dictionary = {}
## Nodes with a source -> CircuitNetwork, see CircuitSimulator._get_network().
var networks: Dictionary = {}
## The same for ScopeNetwork.
var scope_networks: Dictionary = {}
## What CompatibilityChecker looks at, or null while nothing in the circuit has such limits.
var compatibility: CompatibilityChecker = null
## What can overheat, and what lacks a common GND.
var overloads: OverloadChecker = null
var ground_checker: GroundChecker = null
## instance_id -> true of the parts that remove_part() took out.
var removed_parts: Dictionary = {}

var _parent: Dictionary = {}


func has_key(pin_key: String) -> bool:
	return _parent.has(pin_key)


func get_keys() -> Array:
	return _parent.keys()


func add_key(pin_key: String) -> void:
	if not _parent.has(pin_key):
		_parent[pin_key] = pin_key


## Node of a pin given by CircuitGraph.make_pin_key().
func find(pin_key: String) -> String:
	var cur: String = pin_key
	while String(_parent[cur]) != cur:
		cur = String(_parent[cur])
	var walk: String = pin_key
	while String(_parent[walk]) != cur:
		var nxt: String = String(_parent[walk])
		_parent[walk] = cur
		walk = nxt
	return cur


func find_pin(instance_id: String, pin_id: String) -> String:
	return find(CircuitGraph.make_pin_key(instance_id, pin_id))


func join(key_a: String, key_b: String) -> void:
	var ra: String = find(key_a)
	var rb: String = find(key_b)
	if ra == rb:
		return
	if ra < rb:
		_parent[rb] = ra
	else:
		_parent[ra] = rb


func join_pins(instance_id: String, pin_ids: PackedStringArray) -> void:
	if pin_ids.size() < 2:
		return
	var first_key: String = CircuitGraph.make_pin_key(instance_id, pin_ids[0])
	add_key(first_key)
	for i: int in range(1, pin_ids.size()):
		var key: String = CircuitGraph.make_pin_key(instance_id, pin_ids[i])
		add_key(key)
		join(first_key, key)


## Adds a battery or bench supply. `supply` comes from ComponentBehavior.get_supply().
func add_supply(part: ComponentInstance, supply: Dictionary) -> void:
	var source: CircuitSource = CircuitSource.create(
		find_pin(part.instance_id, supply["pos"]), find_pin(part.instance_id, supply["neg"]), supply["volts"]
	)
	source.ohm = supply["ohm"]
	source.max_a = supply["max_a"]
	source.limit_a = supply.get("limit_a", 0.0)
	source.part_id = part.instance_id
	supplies.append(source)
	if part.component_data.get_pin(supply["neg"])["type"] == CircuitGraph.TYPE_GND:
		supply_grounds.append(source.neg)


## Puts the lowest end of every row of batteries first, so that it reads 0 V and the row counts up from there.
func sort_supply_references() -> void:
	var positive: Dictionary = {}
	for supply: CircuitSource in supplies:
		positive[supply.pos] = true
	for is_inner: bool in [false, true]:
		for supply: CircuitSource in supplies:
			if positive.has(supply.neg) == is_inner:
				supply_references.append(supply.neg)


## Takes a part that burned out from the circuit, as if it was cut off at its pins. Its node names and wires stay.
func remove_part(instance_id: String) -> void:
	removed_parts[instance_id] = true
	var is_other := func(entry: Dictionary) -> bool: return entry["instance_id"] != instance_id
	resistor_edges = resistor_edges.filter(func(edge: Dictionary) -> bool: return edge["part"] != instance_id)
	loads = loads.filter(func(edge: Dictionary) -> bool: return edge["part"] != instance_id)
	junctions = junctions.filter(is_other)
	capacitors = capacitors.filter(is_other)
	transistors = transistors.filter(is_other)
	relays = relays.filter(is_other)
	h_bridges = h_bridges.filter(is_other)
	uln2003_drivers = uln2003_drivers.filter(is_other)
	steppers = steppers.filter(is_other)
	signal_outputs = signal_outputs.filter(is_other)
	timed_behaviors = timed_behaviors.filter(func(behavior: ComponentBehavior) -> bool:
		return behavior.component == null or behavior.component.instance_id != instance_id)
	networks.clear()
	scope_networks.clear()
	# It counts junctions and transistors by their place in the lists
	ground_checker = GroundChecker.create(self)
