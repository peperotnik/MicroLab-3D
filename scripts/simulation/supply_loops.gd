class_name SupplyLoops
extends RefCounted
## Finds short circuits: sources that are connected to each other with nothing but wire in between. Batteries in a row are
## fine as long as the row is open, whatever the types of their pins say. Used by CircuitGraph for the wiring alone, and by
## CircuitSimulator with the pins that sketches drive.

## Below this no current flows that is worth looking at.
const TOLERANCE_V: float = 0.001


## What is plugged into one node, as far as it tells a short circuit from the types of the pins.
class Contacts:
	extends RefCounted
	var _has_power: bool = false
	var _has_gnd: bool = false
	var _has_supply_power: bool = false
	var _has_supply_gnd: bool = false
	## Supplies with their positive and with their negative end here.
	var _positive: Dictionary = {}
	var _negative: Dictionary = {}

	## `supply` is ComponentBehavior.get_supply() of the part.
	func add(part_id: String, pin_id: String, pin_type: String, supply: Dictionary) -> void:
		if supply.has("limit_a"):
			return
		if supply.is_empty():
			_has_power = _has_power or pin_type == CircuitGraph.TYPE_POWER
			_has_gnd = _has_gnd or pin_type == CircuitGraph.TYPE_GND
			return
		_has_supply_power = _has_supply_power or pin_type == CircuitGraph.TYPE_POWER
		_has_supply_gnd = _has_supply_gnd or pin_type == CircuitGraph.TYPE_GND
		if pin_id == supply["pos"]:
			_positive[part_id] = true
		elif pin_id == supply["neg"]:
			_negative[part_id] = true

	## True where power meets GND. Not where one supply stands on another: there only the other pins count, and check()
	## decides about the supplies.
	func is_short() -> bool:
		for part_id: String in _positive:
			if _negative.has(part_id):
				return true
		var is_series: bool = not _positive.is_empty() and not _negative.is_empty()
		return (
			(_has_power or (_has_supply_power and not is_series))
			and (_has_gnd or (_has_supply_gnd and not is_series))
		)


## Returns { "nodes": node -> true for every node on such a loop, "current_a": the largest fault current }. `ties` are pairs of
## nodes at the same voltage, such as two GND pins of a board. Sets CircuitSource.is_idle where a source has to stay
## out of the solve, because another one gives the same or, for the rail of an idle board, a higher voltage.
## Sources with a current limit may be shorted, so they never count. A rail with a higher one of them on it gives way.
static func check(ties: Array[PackedStringArray], sources: Array[CircuitSource]) -> Dictionary:
	var nodes: Dictionary = {}
	var potentials := MnaSolver.Potentials.new()
	for tie: PackedStringArray in ties:
		potentials.join(tie[0], tie[1], 0.0)

	var limited: Array[CircuitSource] = sources.filter(func(source: CircuitSource) -> bool: return source.has_limit())
	for rail: CircuitSource in sources:
		if rail.pin_id.is_empty() and rail.ohm <= 0.0 and limited.any(func(supply: CircuitSource) -> bool:
			return (
				supply.volts > rail.volts + TOLERANCE_V and potentials.are_joined(supply.pos, rail.pos)
				and potentials.are_joined(supply.neg, rail.neg)
			)
		):
			rail.give_way()

	# Ideal sources, highest first, so that a rail finds the voltage it has to give way to
	var ideal: Array[CircuitSource] = []
	var supplies: Array[CircuitSource] = []
	var driven_nodes: Dictionary = {}
	for source: CircuitSource in sources:
		source.is_idle = false
		if source.has_limit():
			continue
		if source.ohm > 0.0:
			supplies.append(source)
			continue
		ideal.append(source)
		if source.is_driven:
			driven_nodes[source.pos] = true
	ideal.sort_custom(func(a: CircuitSource, b: CircuitSource) -> bool:
		return a.volts > b.volts if a.volts != b.volts else a.pos < b.pos)
	var active: Array[CircuitSource] = []
	for source: CircuitSource in ideal:
		var found_v: float = potentials.join(source.pos, source.neg, source.volts)
		if is_nan(found_v):
			active.append(source)
			continue
		source.is_idle = true
		if absf(found_v - source.volts) <= TOLERANCE_V:
			continue
		if found_v < source.volts or driven_nodes.has(source.pos):
			nodes[source.pos] = true
			if absf(found_v) > TOLERANCE_V:
				nodes[source.neg] = true

	var has_loop: bool = false
	for supply: CircuitSource in supplies:
		var found_v: float = potentials.join(supply.pos, supply.neg, supply.volts)
		has_loop = has_loop or (not is_nan(found_v) and absf(found_v - supply.volts) > TOLERANCE_V)
	var fault_a: float = _solve_loops(ties, active, supplies, nodes) if has_loop else 0.0
	return { "nodes": nodes, "current_a": fault_a }


## Solves only the sources and the wires between them. Whatever current flows there is a fault.
static func _solve_loops(
	ties: Array[PackedStringArray], ideal: Array[CircuitSource], supplies: Array[CircuitSource], nodes: Dictionary
) -> float:
	while true:
		var solver := MnaSolver.new()
		solver.measures_ideal_currents = true
		var index: Dictionary = {}
		for tie: PackedStringArray in ties:
			solver.add_tie(_get_node(solver, index, tie[0]), _get_node(solver, index, tie[1]))
		var first: int = ties.size()
		var all: Array[CircuitSource] = ideal + supplies
		for source: CircuitSource in all:
			solver.add_source(
				_get_node(solver, index, source.pos), _get_node(solver, index, source.neg), source.volts, source.ohm
			)
		solver.solve()

		# The rail that takes the most current back switches itself off
		var weakest: int = -1
		for i: int in range(ideal.size()):
			var current_a: float = solver.get_source_current(first + i)
			if not ideal[i].is_driven and current_a < -CircuitSource.DRIVEN_MAX_A and (
				weakest < 0 or current_a < solver.get_source_current(first + weakest)
			):
				weakest = i
		if weakest >= 0:
			ideal[weakest].is_idle = true
			ideal.remove_at(weakest)
			continue

		var fault_a: float = 0.0
		for i: int in range(all.size()):
			var source: CircuitSource = all[i]
			if source.ohm <= 0.0 and not source.is_driven:
				continue
			var current_a: float = absf(solver.get_source_current(first + i))
			if current_a > (CircuitSource.DRIVEN_MAX_A if source.is_driven else source.max_a):
				nodes[source.pos] = true
				nodes[source.neg] = true
				fault_a = maxf(fault_a, current_a)
		return fault_a
	return 0.0


static func _get_node(solver: MnaSolver, index: Dictionary, key: String) -> int:
	if not index.has(key):
		index[key] = solver.add_node()
	return index[key]
