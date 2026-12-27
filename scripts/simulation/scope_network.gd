class_name ScopeNetwork
extends CircuitNetwork
## The circuit once more, for the oscilloscope: it solves single moments and time steps much shorter than STEP_SEC, without touching
## the network that the simulation runs on. Nothing here changes what parts or sketches see.
##
## One PWM period is traced part by part, each part with all pins fully HIGH or LOW. The steps in a part begin short, where voltages
## move fast, and grow. Every step is a stiffly accurate SDIRK of second order: two solves with the same matrix. So a ripple is
## within a few mV of the exact exponential with a dozen steps, and a capacitor right on a pin does not ring.

const GAMMA: float = 1.0 - sqrt(0.5)
## The parts of a period are cut into this many units at least. Steps are 1, 2, 4... units long and no longer than BIG_STEP_UNITS, so a
## few matrices are enough for every duty.
const LEAST_UNITS: int = 192
const BIG_STEP_UNITS: int = 32
## Units of the steps that replace the first big one when nothing shorter comes before it.
const FIRST_STEPS: Array[int] = [2, 2, 4, 8, 16]
## Key of the matrix for a single moment, in which no capacitor has time to move.
const INSTANT: int = 1000
const UNKNOWN_STEP: int = 9999
const LEAST_OHM: float = 0.001
## A traced period has to end where it began, to this voltage.
const PERIODIC_V: float = 0.0005
## Most periods that are traced to find the steady one.
const MAX_PERIODS: int = 12
## A Transient whose capacitors gain less than this in a period has settled.
const SETTLED_V: float = 0.0005
const LEAST_PART_SEC: float = 0.00000001


## One traced period.
class Wave:
	extends RefCounted
	## From the start of the period. An edge is there twice, with the voltages before and after it.
	var times_sec := PackedFloat64Array()
	## Volts of all nodes at each of these times.
	var volts: Array[PackedFloat64Array] = []
	## And of all capacitors.
	var capacitor_v: Array[PackedFloat64Array] = []

	func get_capacitor_v(time_sec: float) -> PackedFloat64Array:
		var next: int = clampi(times_sec.bsearch(time_sec, false), 1, times_sec.size() - 1)
		var part: float = 0.0
		if times_sec[next] > times_sec[next - 1]:
			part = clampf(inverse_lerp(times_sec[next - 1], times_sec[next], time_sec), 0.0, 1.0)
		var result := PackedFloat64Array()
		for i: int in range(capacitor_v[next].size()):
			result.append(lerpf(capacitor_v[next - 1][i], capacitor_v[next][i], part))
		return result


## What really happens from the start of a SignalState on, until the capacitors have settled. The times are simulated time.
class Transient:
	extends Wave
	## Traced up to here.
	var end_sec: float = 0.0
	## Where the period begins that is traced next, or the present one while `end_sec` is within it.
	var period_start_sec: float = 0.0
	## Volts of the capacitors at `end_sec`.
	var last_v := PackedFloat64Array()
	## The last period ended where it began, so all others look like it.
	var is_steady: bool = false


## What can move the voltage of a node.
class Influence:
	extends RefCounted
	## Places in Sources.all.
	var sources := PackedInt32Array()
	var has_storage: bool = false


var _farads := PackedFloat64Array()
var _series_ohm := PackedFloat64Array()
## The step that the matrix is for: units of 2^this many microseconds.
var _step_exponent: int = UNKNOWN_STEP
var _levels := PackedFloat64Array()
var _guess: NewtonSolver.Guess = null
var _influences: Dictionary = {}
## Node -> places of its sources, and node -> nodes that it is connected to.
var _sources_at: Dictionary = {}
var _links: Dictionary = {}
var _storage_nodes: Dictionary = {}


## The network for a state. All states with the same nodes and sources share one.
static func of_state(state: SignalState) -> ScopeNetwork:
	var networks: Dictionary = state.topology.scope_networks
	if not networks.has(state.network_key):
		if networks.size() >= CircuitSimulator.MAX_KEPT_NETWORKS:
			networks.clear()
		var network := ScopeNetwork.new()
		var sources: CircuitSimulator.Sources = state.sources
		network._build(
			state.topology, sources.ties, sources.all, sources.pullups, sources.held, sources.references,
			not state.topology.capacitors.is_empty()
		)
		network._link_nodes(state.topology, sources.all)
		networks[state.network_key] = network
	return networks[state.network_key]


func _link_nodes(topology: CircuitTopology, sources: Array[CircuitSource]) -> void:
	for i: int in range(sources.size()):
		(_sources_at.get_or_add(_index[sources[i].pos], []) as Array).append(i)
	for node: int in range(_neighbors.size()):
		for i: int in range(0, _neighbors[node].size(), 2):
			_join(node, int(_neighbors[node][i]))
	for capacitor: Dictionary in topology.capacitors:
		_farads.append(capacitor["farad"])
		_series_ohm.append(capacitor["ohm"])
		var ends: Array[int] = [_index[capacitor["a"]], _index[capacitor["b"]]]
		_join(ends[0], ends[1])
		for end: int in ends:
			_storage_nodes[end] = true
	for i: int in range(_anodes.size()):
		_join(_anodes[i], _cathodes[i])
	for transistor: Dictionary in _transistors:
		_join(transistor["a"], transistor["b"])
		_join(transistor["b"], transistor["c"])
		_join(transistor["a"], transistor["c"])
	for relay: Dictionary in _relays:
		_join(relay["com"], relay["no"])
		_join(relay["com"], relay["nc"])


func _join(a: int, b: int) -> void:
	(_links.get_or_add(a, []) as Array).append(b)
	(_links.get_or_add(b, []) as Array).append(a)


## Number of the node of a pin, or -1 when nothing in the matrix is connected to it.
func find_node(topology: CircuitTopology, pin_key: String) -> int:
	return _index.get(topology.find(pin_key), -1) if topology.has_key(pin_key) else -1


## Follows the circuit from a node up to those that a source holds.
func get_influence(node: int) -> Influence:
	if _influences.has(node):
		return _influences[node]
	var influence := Influence.new()
	var seen: Dictionary = { node: true }
	var open: Array[int] = [node]
	while not open.is_empty():
		var at: int = open.pop_back()
		influence.sources.append_array(PackedInt32Array(_sources_at.get(at, [])))
		if at >= 0 and _held[at] == 1:
			continue
		influence.has_storage = influence.has_storage or _storage_nodes.has(at)
		for other: int in _links.get(at, []):
			if not seen.has(other):
				seen[other] = true
				open.append(other)
	_influences[node] = influence
	return influence


## Volts of all nodes at one moment, with the capacitors as they were when the state began. `levels` has the volts of every source.
func solve_moment(state: SignalState, levels: PackedFloat64Array) -> PackedFloat64Array:
	set_contacts(state.contacts)
	set_loads(state.load_ohms)
	_use_step(INSTANT)
	_solve(levels, state.capacitor_v)
	var volts: PackedFloat64Array = _solver.get_voltages().duplicate()
	return _add(volts, _get_shift(volts))


## Traces the steady period of the pulsing sources at these places in Sources.all, which share their period and start. All other
## sources stay at their average.
func trace_period(state: SignalState, pulsing: PackedInt32Array) -> Wave:
	set_contacts(state.contacts)
	set_loads(state.load_ohms)
	var edges: Array[float] = _get_edges(state, pulsing)
	var levels: Array[PackedFloat64Array] = _get_levels(state, pulsing, edges)

	# The capacitors have to end up where they began. Two periods in a row tell how fast they get there
	var start_v: PackedFloat64Array = state.capacitor_v.duplicate()
	var wave: Wave = null
	var last_gain := PackedFloat64Array()
	for period: int in range(MAX_PERIODS):
		var volts: PackedFloat64Array = start_v.duplicate()
		wave = _trace_parts(edges, levels, volts)
		var gain := PackedFloat64Array()
		var most_v: float = 0.0
		for i: int in range(volts.size()):
			gain.append(volts[i] - start_v[i])
			most_v = maxf(most_v, absf(gain[i]))
		if most_v < PERIODIC_V:
			break
		if last_gain.is_empty():
			last_gain = gain
			start_v = volts
			continue
		for i: int in range(volts.size()):
			var rate: float = gain[i] / last_gain[i] if absf(last_gain[i]) > 0.000000001 else 0.0
			start_v[i] = volts[i] + (gain[i] * rate / (1.0 - rate) if rate > 0.0 and rate < 0.9999 else 0.0)
		last_gain = PackedFloat64Array()
	return wave


## Goes on for one period, or for the rest of the one in which the state began.
func extend_transient(state: SignalState, pulsing: PackedInt32Array, transient: Transient) -> void:
	set_contacts(state.contacts)
	set_loads(state.load_ohms)
	var edges: Array[float] = _get_edges(state, pulsing)
	var from_sec: float = maxf(transient.end_sec - transient.period_start_sec, 0.0)
	var before_v: PackedFloat64Array = transient.last_v.duplicate()
	var wave: Wave = _trace_parts(edges, _get_levels(state, pulsing, edges), transient.last_v, from_sec)
	for time_sec: float in wave.times_sec:
		transient.times_sec.append(transient.period_start_sec + time_sec)
	transient.volts.append_array(wave.volts)
	transient.capacitor_v.append_array(wave.capacitor_v)
	if from_sec == 0.0:
		var most_v: float = 0.0
		for i: int in range(before_v.size()):
			most_v = maxf(most_v, absf(transient.last_v[i] - before_v[i]))
		if most_v < SETTLED_V:
			transient.is_steady = true
			state.waves[pulsing] = wave
	transient.period_start_sec += edges[-1]
	transient.end_sec = transient.period_start_sec


## Times in the period of the pulsing sources at which one of them switches, with both ends.
static func _get_edges(state: SignalState, pulsing: PackedInt32Array) -> Array[float]:
	var sources: Array[CircuitSource] = state.sources.all
	var edges: Array[float] = [0.0, sources[pulsing[0]].period_sec]
	for i: int in pulsing:
		if not edges.has(sources[i].high_sec):
			edges.append(sources[i].high_sec)
	edges.sort()
	return edges


## Volts of every source between two of the edges.
static func _get_levels(state: SignalState, pulsing: PackedInt32Array, edges: Array[float]) -> Array[PackedFloat64Array]:
	var sources: Array[CircuitSource] = state.sources.all
	var levels: Array[PackedFloat64Array] = []
	for part: int in range(edges.size() - 1):
		var part_levels := PackedFloat64Array()
		for source: CircuitSource in sources:
			part_levels.append(source.volts)
		for i: int in pulsing:
			part_levels[i] = sources[i].high_v if sources[i].high_sec > edges[part] else 0.0
		levels.append(part_levels)
	return levels


## Goes through one period, or the rest of it, and moves the capacitors, whose volts are in `capacitor_v`, along.
func _trace_parts(
	edges: Array[float], levels: Array[PackedFloat64Array], capacitor_v: PackedFloat64Array, from_sec: float = 0.0
) -> Wave:
	var wave := Wave.new()
	for part: int in range(levels.size()):
		var at_sec: float = maxf(edges[part], from_sec)
		var length_sec: float = edges[part + 1] - at_sec
		if length_sec <= LEAST_PART_SEC:
			continue
		_guess = _guesses.get(levels[part])
		_use_step(INSTANT)
		_solve(levels[part], capacitor_v)
		var first_v: PackedFloat64Array = _solver.get_voltages().duplicate()
		var shift: PackedFloat64Array = _get_shift(first_v)
		wave.times_sec.append(at_sec)
		wave.volts.append(_add(first_v, shift))
		wave.capacitor_v.append(capacitor_v.duplicate())
		var exponent: int = floori(log(length_sec * 1000000.0 / LEAST_UNITS) / log(2.0))
		var unit_sec: float = pow(2.0, exponent) / 1000000.0
		var units: int = roundi(length_sec / unit_sec)
		var done: int = 0
		for step: int in _get_steps(units):
			_advance(levels[part], exponent, step, unit_sec * step, capacitor_v)
			done += step
			wave.times_sec.append(at_sec + length_sec * done / units)
			wave.volts.append(_add(_solver.get_voltages(), shift))
			wave.capacitor_v.append(capacitor_v.duplicate())
		if _newton.has_switches():
			if _guesses.size() >= MAX_KEPT_PHASES:
				_guesses.clear()
			_guesses[levels[part]] = _guess
	return wave


## Short steps first. Together they are `units` long.
static func _get_steps(units: int) -> PackedInt32Array:
	var steps := PackedInt32Array()
	var big: int = units >> 5
	var rest: int = units - big * BIG_STEP_UNITS
	if rest & 7 == 0 and big > 0:
		steps.append_array(PackedInt32Array(FIRST_STEPS))
		big -= 1
	var size: int = 1
	while size < BIG_STEP_UNITS:
		if rest & size:
			steps.append(size)
		size *= 2
	for i: int in range(big):
		steps.append(BIG_STEP_UNITS)
	return steps


func _advance(levels: PackedFloat64Array, exponent: int, units: int, step_sec: float, capacitor_v: PackedFloat64Array) -> void:
	_use_step(exponent + roundi(log(units) / log(2.0)))
	_solve(levels, capacitor_v)
	var middle_v: PackedFloat64Array = capacitor_v.duplicate()
	for i: int in range(capacitor_v.size()):
		var rise_v: float = _solver.get_branch_current(_capacitor_branches[i]) * step_sec / _farads[i]
		middle_v[i] += (1.0 - GAMMA) * rise_v
	_solve(levels, middle_v)
	for i: int in range(capacitor_v.size()):
		capacitor_v[i] = middle_v[i] + GAMMA * _solver.get_branch_current(_capacitor_branches[i]) * step_sec / _farads[i]


func _use_step(exponent: int) -> void:
	if exponent == _step_exponent:
		return
	_step_exponent = exponent
	var ohms := PackedFloat64Array()
	var share_sec: float = 0.0 if exponent == INSTANT else GAMMA * pow(2.0, exponent) / 1000000.0
	for i: int in range(_capacitor_branches.size()):
		ohms.append(maxf(share_sec / _farads[i] + _series_ohm[i], LEAST_OHM))
	if _load_ohms.is_empty():
		_solver.set_resistances(exponent, _capacitor_branches, ohms)
	else:
		_solver.set_resistances([exponent, _load_ohms], _capacitor_branches + _load_branches, ohms + _load_ohms)


## The next step brings them into the matrix, together with the capacitors.
func _apply_loads() -> void:
	_step_exponent = UNKNOWN_STEP


func _solve(levels: PackedFloat64Array, capacitor_v: PackedFloat64Array) -> void:
	if levels != _levels:
		_levels = levels.duplicate()
		for i: int in range(levels.size()):
			if _source_ids[i] >= 0:
				_solver.set_source_volts(_source_ids[i], levels[i])
	for i: int in range(_capacitor_branches.size()):
		_solver.set_branch_drop(_capacitor_branches[i], capacitor_v[i])
	_newton.solve(_guess)
	if _newton.has_switches():
		_guess = _newton.get_guess()


## What to add to the volts that the solver just found, so that every separate circuit counts from its own GND and nodes that float
## are at 0 V, as in the phases of the simulation.
func _get_shift(volts: PackedFloat64Array) -> PackedFloat64Array:
	var islands: PackedInt32Array = _solver.split_islands(LED_MIN_CURRENT_A)
	var after: PackedFloat64Array = _solver.get_voltages()
	var shift := PackedFloat64Array()
	for node: int in range(volts.size()):
		shift.append((after[node] if islands[node] != MnaSolver.NO_ISLAND else 0.0) - volts[node])
	return shift


static func _add(volts: PackedFloat64Array, shift: PackedFloat64Array) -> PackedFloat64Array:
	var sum: PackedFloat64Array = volts.duplicate()
	for node: int in range(sum.size()):
		if shift[node] != 0.0:
			sum[node] += shift[node]
	return sum
