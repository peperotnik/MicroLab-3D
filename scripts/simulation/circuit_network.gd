class_name CircuitNetwork
extends RefCounted
## The part of a circuit that has something to calculate, as the matrix of an MnaSolver: nodes with a source, a resistor,
## a diode, a transistor, a relay or a capacitor. Empty holes of breadboards and unused pads never get in.
##
## A capacitor is open while the network stands still. In time it is a companion after Backward Euler: its last voltage in
## series with STEP_SEC / C and its own resistance, so the voltages come out as they are at the end of the step.
##
## One network fits all moments in which the same nodes have a source. Blinking and fading only change voltages, so
## CircuitTopology keeps its networks, and a network keeps the phases that it has solved, until the wiring changes.

## The step that one solution stands for when it moves in time.
const STEP_SEC: float = 0.001
## LEDs carrying less than this are considered dark (also hides solver leakage current).
const LED_MIN_CURRENT_A: float = 0.000001
## An LED with less resistance than this between two sources is overloaded.
const MIN_SERIES_OHM: float = 0.0001
## Held nodes of an island that are less than this above its lowest one count as its GND.
const GND_TOLERANCE_V: float = 0.001
## A transistor with less than this between collector and emitter is fully on.
const FULLY_ON_V: float = 0.5
const MAX_KEPT_PHASES: int = 64

## Where Phase.transistors has what.
const FIELD_CURRENT_A: int = 0
const FIELD_INPUT_A: int = 1
const FIELD_DROP_V: int = 2
const FIELD_INPUT_V: int = 3
const FIELD_POWER_W: int = 4
const FIELD_COUNT: int = 5


## One part of the PWM period, with every pin fully HIGH or LOW. All lists go by the number of the node, junction or
## capacitor.
class Phase:
	extends RefCounted
	var volts := PackedFloat64Array()
	var islands := PackedInt32Array()
	var capacitor_a := PackedFloat64Array()
	var junction_a := PackedFloat64Array()
	## Of each transistor, one after the other, see the FIELD constants.
	var transistors := PackedFloat64Array()
	## Watts in each resistor, and amperes that each node takes from an ideal source on it.
	var resistor_w := PackedFloat64Array()
	var outflow_a := PackedFloat64Array()
	## Through the closed contact of each relay.
	var contacts_a := PackedFloat64Array()
	## Of each source with a current limit, in the order of _limited: amperes and MnaSolver.SOURCE value.
	var limited_a := PackedFloat64Array()
	var limited_modes := PackedByteArray()
	## From here on only when has_reach is set. Lowest series resistance to a positive source and to GND, or INF.
	var has_reach: bool = false
	var pos_ohm := PackedFloat64Array()
	var gnd_ohm := PackedFloat64Array()
	var junction_ohm := PackedFloat64Array()


## The solved PWM period.
class Period:
	extends RefCounted
	## Node -> volts above the 0 V of its island: on average, and the highest. Nodes that no source reaches are left out: they
	## float.
	var eff_v: Dictionary = {}
	var highest_v: Dictionary = {}
	## Node -> number of its island. Voltages of different islands have nothing to do with each other.
	var islands: Dictionary = {}
	## Node -> { "pos", "gnd", "ohm" }: what it reaches at any time, and the lowest series resistance to it.
	var reach: Dictionary = {}
	## Totals of each diode junction, in the order of CircuitTopology.junctions.
	var junctions: Array[Dictionary] = []
	## The same for CircuitTopology.transistors: { "current_a", "input_a", "drop_v", "input_v", "power_w" }. The input is the base
	## or the gate, seen from the emitter or source, and the others go from collector to emitter or from drain to source.
	var transistors: Array[Dictionary] = []
	## See CircuitSolution.supplies.
	var supplies: Dictionary = {}
	## See CircuitSolution.peaks_v.
	var peaks_v: Dictionary = {}


## Junctions that did not converge, and the iterations of every phase that was solved, since this network exists.
var failed_count: int = 0
var iteration_count: int = 0
var most_iterations: int = 0
var solve_count: int = 0

var _solver := MnaSolver.new()
var _newton := NewtonSolver.new(_solver)
var _roots := PackedStringArray()
var _index: Dictionary = {}
## Source in the solver of every CircuitSource, or -1 while it is idle.
var _source_ids := PackedInt32Array()
## Places in `_source_ids` of the sources with a current limit, and the names of their parts.
var _limited := PackedInt32Array()
var _limited_parts := PackedStringArray()
var _limited_ends: Array[Vector2i] = []
var _limited_volts := PackedFloat64Array()
var _limited_ohms := PackedFloat64Array()
## Positive node of each of them -> true when nothing else holds it.
var _is_only_limited: Dictionary = {}
## Which part of the current out of its node every CircuitSource delivers. Several driven pins on one node share it. 0.0 for
## supplies and rails, and for pins on a node together with one of those, which does the work then.
var _source_shares := PackedFloat64Array()
var _held := PackedByteArray()
## Node -> its neighbors behind a resistor and those resistances, one after the other.
var _neighbors: Array[PackedFloat64Array] = []
var _anodes := PackedInt32Array()
var _cathodes := PackedInt32Array()
## { "model", "a", "b", "c": node, "parts": see NewtonSolver.add_bjt() and add_mosfet() } of each transistor.
var _transistors: Array[Dictionary] = []
## { "com", "no", "nc", "coil_a", "coil_b": node, "to_no", "to_nc": branch } of each relay, and whether it has pulled in.
var _relays: Array[Dictionary] = []
var _contacts := PackedByteArray()
## Branches of CircuitTopology.resistor_edges.
var _resistor_branches := PackedInt32Array()
## Those of them whose resistance changes, see set_loads(), what they have now, and where _neighbors has it: node and place, twice each.
var _load_branches := PackedInt32Array()
var _load_ohms := PackedFloat64Array()
var _load_places := PackedInt32Array()
var _capacitor_branches := PackedInt32Array()
var _capacitor_v := PackedFloat64Array()
var _peak_roots: Dictionary = {}
## Level of every source, position of every relay and resistance of every load -> Phase, and -> NewtonSolver.Guess.
## The guesses also help after the capacitors have moved on.
var _phases: Dictionary = {}
var _guesses: Dictionary = {}
var _last_period: Period = null
var _period_islands := PackedInt32Array()


## `held` has every node with a source or GND. The first node of `references` in an island is its 0 V. Capacitors are open
## unless the network is `timed`.
static func create(
	topology: CircuitTopology, ties: Array[PackedStringArray], sources: Array[CircuitSource],
	pullups: Array[Dictionary], held: Dictionary, references: PackedStringArray, timed: bool = false
) -> CircuitNetwork:
	var network := CircuitNetwork.new()
	network._build(topology, ties, sources, pullups, held, references, timed)
	return network


func _build(
	topology: CircuitTopology, ties: Array[PackedStringArray], sources: Array[CircuitSource],
	pullups: Array[Dictionary], held: Dictionary, references: PackedStringArray, timed: bool
) -> void:
	var solver: MnaSolver = _solver
	for tie: PackedStringArray in ties:
		solver.add_tie(_add_node(tie[0]), _add_node(tie[1]))
	for source: CircuitSource in sources:
		var pos: int = _add_node(source.pos)
		var neg: int = _add_node(source.neg)
		if source.has_limit():
			_limited.append(_source_ids.size())
			_limited_parts.append(source.part_id if is_finite(source.limit_a) else "")
			_limited_ends.append(Vector2i(pos, neg))
			_limited_volts.append(source.volts)
			_limited_ohms.append(source.ohm)
			_source_ids.append(solver.add_limited_source(pos, neg, source.volts, source.ohm, source.limit_a))
			continue
		_source_ids.append(-1 if source.is_idle else solver.add_source(pos, neg, source.volts, source.ohm))
	_share_nodes(ties, sources)
	var hard_nodes: Dictionary = {}
	for tie: PackedStringArray in ties:
		hard_nodes[_index[tie[0]]] = true
		hard_nodes[_index[tie[1]]] = true
	for source: CircuitSource in sources:
		if not source.has_limit() and not source.is_idle:
			hard_nodes[_index[source.pos]] = true
			hard_nodes[_index[source.neg]] = true
	for ends: Vector2i in _limited_ends:
		_is_only_limited[ends.x] = not hard_nodes.has(ends.x)
	for edges: Array[Dictionary] in [topology.resistor_edges, pullups]:
		for edge: Dictionary in edges:
			var a_idx: int = _add_node(edge["a"])
			var b_idx: int = _add_node(edge["b"])
			_resistor_branches.append(
				solver.add_switched_branch(a_idx, b_idx, edge["ohm"], 0.0)
				if edge.get("is_switch", false)
				else solver.add_resistor(a_idx, b_idx, edge["ohm"])
			)
	_resistor_branches.resize(topology.resistor_edges.size())
	for i: int in range(topology.resistor_edges.size()):
		if topology.resistor_edges[i].has("load"):
			_load_branches.append(_resistor_branches[i])
			_load_ohms.append(topology.resistor_edges[i]["ohm"])
	for capacitor: Dictionary in topology.capacitors:
		var pos: int = _add_node(capacitor["a"])
		var neg: int = _add_node(capacitor["b"])
		if timed:
			_capacitor_branches.append(
				solver.add_storage(pos, neg, STEP_SEC / float(capacitor["farad"]) + float(capacitor["ohm"]))
			)
			_capacitor_v.append(0.0)
	for junction: Dictionary in topology.junctions:
		var anode: int = _add_node(junction["a"])
		var cathode: int = _add_node(junction["k"])
		_anodes.append(anode)
		_cathodes.append(cathode)
		_newton.add_junction(anode, cathode, junction["curve"])
	for transistor: Dictionary in topology.transistors:
		_add_transistor(transistor)
	for relay: Dictionary in topology.relays:
		_add_relay(relay)
	for reference: String in references:
		if _index.has(reference):
			solver.prefer_reference(_index[reference])

	for root: String in _roots:
		_held.append(int(held.has(root)))
		_neighbors.append(PackedFloat64Array())
	for edges: Array[Dictionary] in [topology.resistor_edges, pullups]:
		for edge: Dictionary in edges:
			var a: int = _index[edge["a"]]
			var b: int = _index[edge["b"]]
			_neighbors[a].append_array([b, edge["ohm"]])
			_neighbors[b].append_array([a, edge["ohm"]])
			if edge.has("load"):
				_load_places.append_array([a, _neighbors[a].size() - 1, b, _neighbors[b].size() - 1])
	for part_id: String in topology.peak_roots:
		var roots: Array = topology.peak_roots[part_id]
		_peak_roots[part_id] = [_index.get(roots[0], -1), _index.get(roots[1], -1)]


func _share_nodes(ties: Array[PackedStringArray], sources: Array[CircuitSource]) -> void:
	var pins_at: Dictionary = {}
	var taken: Dictionary = {}
	for tie: PackedStringArray in ties:
		taken[tie[0]] = true
		taken[tie[1]] = true
	for source: CircuitSource in sources:
		if source.has_limit() and is_finite(source.limit_a):
			# What it pushes into a pin is part of the current out of the node
			continue
		taken[source.neg] = true
		if source.pin_id.is_empty():
			taken[source.pos] = true
		else:
			pins_at[source.pos] = int(pins_at.get(source.pos, 0)) + 1
	for source: CircuitSource in sources:
		_source_shares.append(0.0 if source.pin_id.is_empty() or taken.has(source.pos) else 1.0 / float(pins_at[source.pos]))


func _add_node(root: String) -> int:
	if not _index.has(root):
		_index[root] = _solver.add_node()
		_roots.append(root)
	return _index[root]


func _add_transistor(transistor: Dictionary) -> void:
	var a: int = _add_node(transistor["a"])
	var b: int = _add_node(transistor["b"])
	var c: int = _add_node(transistor["c"])
	var model: RefCounted = transistor["model"]
	_transistors.append({
		"model": model, "a": a, "b": b, "c": c,
		"parts": _newton.add_bjt(a, b, c, model) if model is BjtModel else _newton.add_mosfet(a, b, c, model),
	})


## Both contacts are always in the matrix. The coil is a resistor.
func _add_relay(relay: Dictionary) -> void:
	var com: int = _add_node(relay["com"])
	var contact: Dictionary = {
		"com": com, "coil_a": _add_node(relay["coil_a"]), "coil_b": _add_node(relay["coil_b"]),
	}
	for throw: String in ["no", "nc"]:
		contact[throw] = _add_node(relay[throw])
		contact["to_" + throw] = _solver.add_contact(com, contact[throw], relay["contact_ohm"])
		_solver.add_switched_branch(com, contact[throw], relay["open_ohm"], 0.0)
	_solver.set_branch_on(contact["to_no"], false)
	_relays.append(contact)
	_contacts.append(0)


## Moves the contacts of the relays, in the order of CircuitTopology.relays: 1 joins COM and NO, 0 joins COM and NC. This only
## changes two conductances, and the matrices for both positions are kept.
func set_contacts(contacts: PackedByteArray) -> void:
	if contacts == _contacts:
		return
	_contacts = contacts.duplicate()
	for i: int in range(_relays.size()):
		_solver.set_branch_on(_relays[i]["to_no"], _contacts[i] == 1)
		_solver.set_branch_on(_relays[i]["to_nc"], _contacts[i] == 0)


## Gives the resistors that depend on what a part does their present resistances, in the order of CircuitTopology.loads. Like the
## contacts this only changes a few conductances.
func set_loads(ohms: PackedFloat64Array) -> void:
	if ohms == _load_ohms:
		return
	_load_ohms = ohms.duplicate()
	for i: int in range(ohms.size()):
		for at: int in [i * 4, i * 4 + 2]:
			_neighbors[_load_places[at]][_load_places[at + 1]] = ohms[i]
	_apply_loads()


func _apply_loads() -> void:
	_solver.set_resistances(_load_ohms, _load_branches, _load_ohms)


func get_node_count() -> int:
	return _roots.size()


## True when the capacitors charge, see create().
func is_timed() -> bool:
	return not _capacitor_branches.is_empty()


## Node -> number of its island, as in the last Period.
func get_islands_by_root() -> Dictionary:
	return _last_period.islands


func get_matrix_size() -> int:
	return _solver.get_matrix_size()


## Voltages of the capacitors at the start of the step, in the order of CircuitTopology.capacitors.
func set_capacitor_volts(volts: PackedFloat64Array) -> void:
	if _capacitor_branches.is_empty() or volts == _capacitor_v:
		return
	_capacitor_v = volts.duplicate()
	for i: int in range(volts.size()):
		_solver.set_branch_drop(_capacitor_branches[i], volts[i])
	_phases.clear()


## Average current into each capacitor during the step, for the same voltages.
func get_capacitor_currents(sources: Array[CircuitSource]) -> PackedFloat64Array:
	var average_a := PackedFloat64Array()
	average_a.resize(_capacitor_branches.size())
	for span: Dictionary in split_pwm_period(sources):
		var phase: Phase = _get_phase(sources, span["start"])
		for i: int in range(average_a.size()):
			average_a[i] += float(span["weight"]) * phase.capacitor_a[i]
	return average_a


## Node -> average volts as in Period.eff_v, and nothing else. Much cheaper than solve_period(). {} when nodes are connected in
## another way than they were in the last Period.
func get_average_volts(sources: Array[CircuitSource]) -> Dictionary:
	var spans: Array[Dictionary] = split_pwm_period(sources)
	var phases: Array[Phase] = []
	for span: Dictionary in spans:
		phases.append(_get_phase(sources, span["start"]))
	var islands: PackedInt32Array = _merge_islands(phases)
	var volts: Dictionary = {}
	if islands != _period_islands:
		return volts
	for node: int in range(_roots.size()):
		if islands[node] != MnaSolver.NO_ISLAND:
			volts[_roots[node]] = _get_average_v(phases, spans, node)
	return volts


## Added up as differences, so that a steady voltage stays exactly what it is.
static func _get_average_v(phases: Array[Phase], spans: Array[Dictionary], node: int) -> float:
	var base_v: float = phases[0].volts[node]
	var average_v: float = base_v
	for i: int in range(1, phases.size()):
		average_v += float(spans[i]["weight"]) * (phases[i].volts[node] - base_v)
	return average_v


## Solves the circuit once per part of the PWM period, with each pin fully HIGH or LOW, and weights the results by time. So
## an LED still sees the peak voltage and dims with the duty, while pin voltages read as the average that a multimeter
## shows. `sources` are those of create(), with any voltage.
func solve_period(sources: Array[CircuitSource]) -> Period:
	var spans: Array[Dictionary] = split_pwm_period(sources)
	var phases: Array[Phase] = []
	for span: Dictionary in spans:
		phases.append(_get_phase(sources, span["start"], true))

	var period := Period.new()
	var islands: PackedInt32Array = _merge_islands(phases)
	_period_islands = islands
	_last_period = period
	for node: int in range(_roots.size()):
		if islands[node] == MnaSolver.NO_ISLAND:
			continue
		var highest_v: float = -INF
		var has_pos: bool = false
		var has_gnd: bool = false
		var ohm: float = INF
		for i: int in range(phases.size()):
			var phase: Phase = phases[i]
			highest_v = maxf(highest_v, phase.volts[node])
			has_pos = has_pos or is_finite(phase.pos_ohm[node])
			has_gnd = has_gnd or is_finite(phase.gnd_ohm[node])
			ohm = minf(ohm, minf(phase.pos_ohm[node], phase.gnd_ohm[node]))
		var root: String = _roots[node]
		period.eff_v[root] = _get_average_v(phases, spans, node)
		period.highest_v[root] = highest_v
		period.islands[root] = islands[node]
		period.reach[root] = { "pos": has_pos, "gnd": has_gnd, "ohm": ohm }

	for junction: int in range(_anodes.size()):
		var total: Dictionary = { "current_a": 0.0, "peak_a": -1.0, "series_resistance_ohm": 0.0, "overcurrent": false }
		for i: int in range(phases.size()):
			var current_a: float = phases[i].junction_a[junction]
			var series_ohm: float = phases[i].junction_ohm[junction]
			# The resistance counts at the peak
			if current_a > total["peak_a"]:
				total["peak_a"] = current_a
				total["series_resistance_ohm"] = series_ohm
			total["current_a"] += float(spans[i]["weight"]) * current_a
			total["overcurrent"] = total["overcurrent"] or (current_a > 0.0 and series_ohm <= MIN_SERIES_OHM)
		period.junctions.append(total)

	period.transistors = _average_transistors(phases, spans)
	for i: int in range(_limited.size()):
		if _limited_parts[i].is_empty():
			continue
		var state: Dictionary = { "current_a": 0.0, "is_limiting": false, "is_blocked": true }
		for at: int in range(phases.size()):
			var mode: int = phases[at].limited_modes[i]
			state["current_a"] += float(spans[at]["weight"]) * phases[at].limited_a[i]
			state["is_limiting"] = state["is_limiting"] or mode == MnaSolver.SOURCE_LIMITS
			state["is_blocked"] = state["is_blocked"] and mode == MnaSolver.SOURCE_BLOCKS
		period.supplies[_limited_parts[i]] = state
	for part_id: String in _peak_roots:
		var ends: Array = _peak_roots[part_id]
		var peak_v: float = -INF
		for phase: Phase in phases:
			peak_v = maxf(peak_v, _get_volts(phase, ends[0]) - _get_volts(phase, ends[1]))
		period.peaks_v[part_id] = peak_v
	return period


## What heats the parts up, on average over the PWM period: { "sources_a": amperes that each of the sources gives or takes,
## "resistors_w", "junctions_a", "transistors" as in Period, "coils_v", "contacts_a" }, all in the order of the lists in
## CircuitTopology. Only the pins that sketches drive count as sources here, see _source_shares.
func get_loads(sources: Array[CircuitSource]) -> Dictionary:
	var spans: Array[Dictionary] = split_pwm_period(sources)
	var phases: Array[Phase] = []
	for span: Dictionary in spans:
		phases.append(_get_phase(sources, span["start"]))
	var resistors_w := PackedFloat64Array()
	resistors_w.resize(_resistor_branches.size())
	var junctions_a := PackedFloat64Array()
	junctions_a.resize(_anodes.size())
	var coils_v := PackedFloat64Array()
	coils_v.resize(_relays.size())
	var contacts_a := PackedFloat64Array()
	contacts_a.resize(_relays.size())
	var sources_a := PackedFloat64Array()
	sources_a.resize(sources.size())
	for at: int in range(phases.size()):
		var phase: Phase = phases[at]
		var weight: float = spans[at]["weight"]
		for i: int in range(resistors_w.size()):
			resistors_w[i] += weight * phase.resistor_w[i]
		for i: int in range(junctions_a.size()):
			junctions_a[i] += weight * phase.junction_a[i]
		for i: int in range(_relays.size()):
			coils_v[i] += weight * (phase.volts[_relays[i]["coil_a"]] - phase.volts[_relays[i]["coil_b"]])
			contacts_a[i] += weight * phase.contacts_a[i]
		for i: int in range(sources.size()):
			if _source_shares[i] > 0.0:
				sources_a[i] += weight * _source_shares[i] * absf(phase.outflow_a[_index[sources[i].pos]])
	for i: int in range(coils_v.size()):
		# A coil does not care which way round it is
		coils_v[i] = absf(coils_v[i])
	return {
		"resistors_w": resistors_w, "junctions_a": junctions_a, "transistors": _average_transistors(phases, spans),
		"coils_v": coils_v, "contacts_a": contacts_a, "sources_a": sources_a,
	}


func _average_transistors(phases: Array[Phase], spans: Array[Dictionary]) -> Array[Dictionary]:
	var averages: Array[Dictionary] = []
	for index: int in range(_transistors.size()):
		var fields := PackedFloat64Array()
		for field: int in range(FIELD_COUNT):
			var average: float = 0.0
			for i: int in range(phases.size()):
				average += float(spans[i]["weight"]) * phases[i].transistors[index * FIELD_COUNT + field]
			fields.append(average)
		averages.append({
			"current_a": fields[FIELD_CURRENT_A], "input_a": fields[FIELD_INPUT_A], "drop_v": fields[FIELD_DROP_V],
			"input_v": fields[FIELD_INPUT_V], "power_w": fields[FIELD_POWER_W],
		})
	return averages


static func _get_volts(phase: Phase, node: int) -> float:
	return phase.volts[node] if node >= 0 else 0.0


## Splits one PWM period (0.0 to 1.0) where pins switch. All pins go HIGH together at the start, as
## they do on one hardware timer, and LOW after their duty. Without PWM there is one part.
static func split_pwm_period(sources: Array[CircuitSource]) -> Array[Dictionary]:
	var edges: Array[float] = [1.0]
	for source: CircuitSource in sources:
		if source.has_pulses() and not edges.has(source.duty):
			edges.append(source.duty)
	edges.sort()
	var spans: Array[Dictionary] = []
	var start: float = 0.0
	for edge: float in edges:
		spans.append({ "start": start, "weight": edge - start })
		start = edge
	return spans


## Nodes that are connected in any part of the period belong together.
func _merge_islands(phases: Array[Phase]) -> PackedInt32Array:
	var merged: PackedInt32Array = phases[0].islands
	for i: int in range(1, phases.size()):
		var other: PackedInt32Array = phases[i].islands
		if other == merged:
			continue
		var next := PackedInt32Array()
		next.resize(merged.size())
		for node: int in range(merged.size()):
			next[node] = node
		var firsts: Dictionary = {}
		for islands: PackedInt32Array in [merged, other]:
			firsts.clear()
			for node: int in range(islands.size()):
				if islands[node] != MnaSolver.NO_ISLAND:
					MnaSolver.join(next, node, firsts.get_or_add(islands[node], node))
		for node: int in range(merged.size()):
			next[node] = (
				MnaSolver.NO_ISLAND
				if merged[node] == MnaSolver.NO_ISLAND and other[node] == MnaSolver.NO_ISLAND
				else MnaSolver.find(next, node)
			)
		merged = next
	return merged


func _get_phase(sources: Array[CircuitSource], start: float, with_reach: bool = false) -> Phase:
	var levels := PackedFloat64Array()
	for source: CircuitSource in sources:
		levels.append(source.get_level(start))
	for contact: int in _contacts:
		levels.append(contact)
	levels.append_array(_load_ohms)
	var phase: Phase = _phases.get(levels)
	if phase == null:
		if _phases.size() >= MAX_KEPT_PHASES:
			_phases.clear()
		phase = _solve_phase(levels)
		_phases[levels] = phase
	if with_reach and not phase.has_reach:
		_measure_reach(phase)
	return phase


func _solve_phase(levels: PackedFloat64Array) -> Phase:
	for i: int in range(_source_ids.size()):
		if _source_ids[i] >= 0:
			_solver.set_source_volts(_source_ids[i], levels[i])
	_newton.solve(_guesses.get(levels))
	if _newton.has_switches():
		if _guesses.size() >= MAX_KEPT_PHASES:
			_guesses.clear()
		_guesses[levels] = _newton.get_guess()
	solve_count += 1
	iteration_count += _newton.iterations
	most_iterations = maxi(most_iterations, _newton.iterations)
	failed_count += int(not _newton.is_converged)
	var phase := Phase.new()
	for junction: int in range(_anodes.size()):
		var current_a: float = _newton.get_current(junction)
		phase.junction_a.append(current_a if current_a > LED_MIN_CURRENT_A else 0.0)
	for branch: int in _capacitor_branches:
		phase.capacitor_a.append(_solver.get_branch_current(branch))
	for transistor: Dictionary in _transistors:
		phase.transistors.append_array(_measure_transistor(transistor))
	for branch: int in _resistor_branches:
		phase.resistor_w.append(absf(_solver.get_branch_current(branch) * _solver.get_branch_voltage(branch)))
	phase.outflow_a = _solver.get_outflows()
	for i: int in range(_relays.size()):
		phase.contacts_a.append(absf(_solver.get_branch_current(_relays[i]["to_no" if _contacts[i] == 1 else "to_nc"])))
	for i: int in _limited:
		phase.limited_a.append(_solver.get_source_current(_source_ids[i]))
		phase.limited_modes.append(_solver.get_source_mode(_source_ids[i]))
	phase.islands = _solver.split_islands(LED_MIN_CURRENT_A)
	phase.volts = _solver.get_voltages()
	for node: int in range(_roots.size()):
		if phase.islands[node] == MnaSolver.NO_ISLAND:
			phase.volts[node] = 0.0
	return phase


func _measure_transistor(transistor: Dictionary) -> PackedFloat64Array:
	var parts: PackedInt32Array = transistor["parts"]
	var first_a: float = _newton.get_current(parts[0])
	var second_a: float = _newton.get_current(parts[1])
	var first_v: float = _newton.get_voltage(parts[0])
	if transistor["model"] is BjtModel:
		# From the base to the emitter and to the collector
		var drop_v: float = first_v - _newton.get_voltage(parts[1])
		var base_a: float = first_a + second_a
		return [-second_a, base_a, drop_v, first_v, absf(drop_v * second_a) + absf(first_v * base_a)]
	var gate_v: float = _newton.get_gate_voltage(parts[0])
	return [first_a - second_a, 0.0, first_v, gate_v, absf(first_v * (first_a - second_a))]


## Series resistances from every node to the sources. Conducting diodes pass current one way with no resistance of
## their own, as do transistors that are fully on, and closed contacts. Capacitors do not count, because what they give does not last.
func _measure_reach(phase: Phase) -> void:
	phase.has_reach = true
	var lowest_v: Dictionary = {}
	for node: int in range(_roots.size()):
		if _held[node] == 1 and phase.islands[node] != MnaSolver.NO_ISLAND:
			lowest_v[phase.islands[node]] = minf(lowest_v.get(phase.islands[node], INF), phase.volts[node])
	var is_pos := PackedByteArray()
	var is_gnd := PackedByteArray()
	is_pos.resize(_roots.size())
	is_gnd.resize(_roots.size())
	for node: int in range(_roots.size()):
		if _held[node] == 1 and phase.islands[node] != MnaSolver.NO_ISLAND:
			if phase.volts[node] > lowest_v[phase.islands[node]] + GND_TOLERANCE_V:
				is_pos[node] = 1
			else:
				is_gnd[node] = 1
	# Node -> [other node, ohm, ...]
	var to_cathodes: Dictionary = {}
	var to_anodes: Dictionary = {}
	for junction: int in range(_anodes.size()):
		if phase.junction_a[junction] > 0.0:
			_link(to_cathodes, to_anodes, _anodes[junction], _cathodes[junction], 0.0)
	for index: int in range(_transistors.size()):
		var transistor: Dictionary = _transistors[index]
		var current_a: float = phase.transistors[index * FIELD_COUNT + FIELD_CURRENT_A]
		var ohm: float = _get_limiting_ohm(phase, index)
		if absf(current_a) > LED_MIN_CURRENT_A:
			var from: int = transistor["a"] if current_a > 0.0 else transistor["c"]
			_link(to_cathodes, to_anodes, from, transistor["c"] if current_a > 0.0 else transistor["a"], ohm)
		if phase.transistors[index * FIELD_COUNT + FIELD_INPUT_A] > LED_MIN_CURRENT_A:
			_link(to_cathodes, to_anodes, transistor["b"], transistor["c"], 0.0)
	for i: int in range(_relays.size()):
		var throw: int = _relays[i]["no" if _contacts[i] == 1 else "nc"]
		_link(to_cathodes, to_anodes, _relays[i]["com"], throw, 0.0)
		_link(to_cathodes, to_anodes, throw, _relays[i]["com"], 0.0)
	phase.pos_ohm = _spread_resistance(is_pos, is_gnd, to_cathodes, _get_supply_ohms(phase))
	phase.gnd_ohm = _spread_resistance(is_gnd, is_pos, to_anodes, {})
	for junction: int in range(_anodes.size()):
		var series_ohm: float = 0.0
		if phase.junction_a[junction] > 0.0:
			# The cathode may also sink into a lower positive rail, which counts as a direct connection
			series_ohm = phase.pos_ohm[_anodes[junction]]
			if is_pos[_cathodes[junction]] == 0:
				series_ohm += phase.gnd_ohm[_cathodes[junction]]
		phase.junction_ohm.append(series_ohm)


static func _link(forward: Dictionary, backward: Dictionary, from: int, to: int, ohm: float) -> void:
	(forward.get_or_add(from, []) as Array).append_array([to, ohm])
	(backward.get_or_add(to, []) as Array).append_array([from, ohm])


## A transistor that is fully on limits nothing. One that is only partly on works like a resistor.
func _get_limiting_ohm(phase: Phase, index: int) -> float:
	var at: int = index * FIELD_COUNT
	var drop_v: float = absf(phase.transistors[at + FIELD_DROP_V])
	if drop_v <= FULLY_ON_V:
		return 0.0
	return drop_v / maxf(absf(phase.transistors[at + FIELD_CURRENT_A]), LED_MIN_CURRENT_A)


## Node -> what stands for the resistor in a supply with a current limit: the resistance that would let the same current through.
## Only for nodes that nothing else holds.
func _get_supply_ohms(phase: Phase) -> Dictionary:
	var ohms: Dictionary = {}
	for i: int in range(_limited.size()):
		var ends: Vector2i = _limited_ends[i]
		if _limited_parts[i].is_empty() or not _is_only_limited[ends.x]:
			continue
		var ohm: float = _limited_ohms[i]
		if phase.limited_modes[i] == MnaSolver.SOURCE_LIMITS:
			ohm = (_limited_volts[i] - phase.volts[ends.x] + phase.volts[ends.y]) / phase.limited_a[i]
		ohms[ends.x] = minf(ohms.get(ends.x, INF), ohm)
	return ohms


## Lowest total series resistance from any node in `from`, never passing through `blocked`. `start_ohm` has the nodes that do not
## start at 0 ohm.
func _spread_resistance(
	from: PackedByteArray, blocked: PackedByteArray, diodes: Dictionary, start_ohm: Dictionary
) -> PackedFloat64Array:
	var ohm := PackedFloat64Array()
	ohm.resize(_roots.size())
	ohm.fill(INF)
	var open: Array[int] = []
	for node: int in range(_roots.size()):
		if from[node] == 1:
			ohm[node] = start_ohm.get(node, 0.0)
			open.append(node)
	var at: int = 0
	while at < open.size():
		var node: int = open[at]
		at += 1
		var neighbors: PackedFloat64Array = _neighbors[node]
		for i: int in range(0, neighbors.size(), 2):
			var other: int = int(neighbors[i])
			if blocked[other] == 0 and ohm[node] + neighbors[i + 1] < ohm[other]:
				ohm[other] = ohm[node] + neighbors[i + 1]
				open.append(other)
		var ways: Array = diodes.get(node, [])
		for i: int in range(0, ways.size(), 2):
			var other: int = ways[i]
			if blocked[other] == 0 and ohm[node] + ways[i + 1] < ohm[other]:
				ohm[other] = ohm[node] + ways[i + 1]
				open.append(other)
	return ohm
