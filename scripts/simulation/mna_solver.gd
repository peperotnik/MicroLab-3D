class_name MnaSolver
extends RefCounted
## Solves linear DC circuits with Modified Nodal Analysis: one row per node with an unknown voltage and one per
## voltage source with an unknown current. Nodes are plain numbers from add_node(); add only those that something is
## connected to, the solver never looks at anything else.
##
## Every group of connected nodes is an island with a 0 V reference of its own, so circuits without a common ground
## solve side by side. Islands without any source are left out.
##
## solve() keeps the factorized matrix for each combination of conducting switched branches. A new source voltage or drop
## only costs a substitution, and that is what makes PWM phases and small time steps cheap. Diodes are bent, so they are the
## work of a NewtonSolver on top of this one, which keeps the matrix as well.

## Leak to the reference of nodes that open branches cut off from it.
const GMIN_S: float = 0.000000001
## Anything smaller than this cannot divide a row: the matrix is singular.
const MIN_PIVOT: float = 0.0000000000001
## Share of the largest entry in its column from which the diagonal stays the pivot. Swapping rows only when it is needed
## keeps the matrix sparse.
const PIVOT_SHARE: float = 0.01
## Ideal sources in a loop agree when they differ by less than this.
const LOOP_TOLERANCE_V: float = 0.001
const MAX_KEPT_FACTORS: int = 64
const MAX_KEPT_SETS: int = 64
## A charge below this feeds nobody: a part that stores less does not make an island on its own, see split_islands().
const MIN_STORED_V: float = 0.005
## Island of a node that no source can reach.
const NO_ISLAND: int = -1

## A branch always joins its ends, only while it carries a current, or while it is on.
const LINK_ALWAYS: int = 0
const LINK_BY_CURRENT: int = 1
const LINK_WHILE_ON: int = 2

## What a source with a current limit does, see add_limited_source(). It holds its voltage, or delivers its limit at whatever
## voltage that takes, or nothing because the circuit is above its voltage.
const SOURCE_REGULATES: int = 0
const SOURCE_LIMITS: int = 1
const SOURCE_BLOCKS: int = 2
## How far a limited source may be beyond the point where it has to change over, so that rounding does not switch it.
const LIMIT_TOLERANCE_A: float = 0.000000001
const LIMIT_TOLERANCE_V: float = 0.0000001


## Voltages between nodes that ideal sources join, as a Union-Find with an offset per node. Nodes may be any key.
class Potentials:
	extends RefCounted
	var _parent: Dictionary = {}
	var _offset_v: Dictionary = {}
	var _found_v: float = 0.0

	## Puts `pos` at `volts` above `neg`. Returns NAN, or the voltage that was between them already. Then nothing changes.
	func join(pos: Variant, neg: Variant, volts: float) -> float:
		var pos_root: Variant = _find(pos)
		var pos_v: float = _found_v
		var neg_root: Variant = _find(neg)
		var neg_v: float = _found_v
		if pos_root == neg_root:
			return pos_v - neg_v
		_parent[pos_root] = neg_root
		_offset_v[pos_root] = volts + neg_v - pos_v
		return NAN

	func are_joined(a: Variant, b: Variant) -> bool:
		return _find(a) == _find(b)

	func _find(node: Variant) -> Variant:
		_found_v = 0.0
		if not _parent.has(node):
			_parent[node] = node
			_offset_v[node] = 0.0
		var at: Variant = node
		while _parent[at] != at:
			_found_v += _offset_v[at]
			at = _parent[at]
		return at


## A factorized matrix as the list of steps that solve it.
class Factors:
	extends RefCounted
	var is_singular: bool = false
	## Forward: right[row] -= value * right[pivot row].
	var lower_row := PackedInt32Array()
	var lower_pivot := PackedInt32Array()
	var lower_value := PackedFloat64Array()
	## Backward: the pivot row of every column, and the entries right of its diagonal.
	var pivot_row := PackedInt32Array()
	var pivot_inverse := PackedFloat64Array()
	var upper_start := PackedInt32Array()
	var upper_column := PackedInt32Array()
	var upper_value := PackedFloat64Array()
	## See get_drop_response(). Empty until somebody asks.
	var response := PackedFloat64Array()


## Set it before solve() to get the current of ideal sources too, at the price of a row for each.
var measures_ideal_currents: bool = false

var _node_count: int = 0
var _preferred_references := PackedInt32Array()

# Branches: a resistance with an optional voltage drop from a to b
var _branch_a := PackedInt32Array()
var _branch_b := PackedInt32Array()
var _branch_s := PackedFloat64Array()
var _branch_drop_v := PackedFloat64Array()
var _branch_on := PackedByteArray()
## Whether a branch joins its ends for split_islands(), as one of the LINK values.
var _branch_link := PackedByteArray()
var _branch_stores := PackedByteArray()

var _source_pos := PackedInt32Array()
var _source_neg := PackedInt32Array()
var _source_v := PackedFloat64Array()
var _source_ohm := PackedFloat64Array()
var _source_is_tie := PackedByteArray()
## INF for sources without a limit, and one of the SOURCE values.
var _source_limit_a := PackedFloat64Array()
var _source_mode := PackedByteArray()
var _limited_sources := PackedInt32Array()

# What _analyze() finds out
var _is_analyzed: bool = false
var _island := PackedInt32Array()
var _references := PackedInt32Array()
## Row of every node, or -1 while its voltage is known.
var _node_row := PackedInt32Array()
var _source_row := PackedInt32Array()
var _row_count: int = 0
## Ideal sources that set known voltages, in the order that they build on each other, and which end is the new one.
var _known_sources := PackedInt32Array()
var _known_from_neg := PackedByteArray()
## Ideal sources that close a loop of ideal sources. They have no row, because it would make the matrix singular.
var _loop_sources := PackedInt32Array()
## Which branches are on -> Factors.
var _factors: Dictionary = {}
var _last_factors: Factors = null
## See set_resistances().
var _set_key: Variant = null
var _factors_by_set: Dictionary = {}

var _node_v := PackedFloat64Array()
var _source_a := PackedFloat64Array()


# ---------------------------------------------------------------------------
# Circuit
# ---------------------------------------------------------------------------
func add_node() -> int:
	_is_analyzed = false
	_node_count += 1
	return _node_count - 1


func get_node_count() -> int:
	return _node_count


func add_resistor(a: int, b: int, ohm: float) -> int:
	return add_branch(a, b, ohm, 0.0)


## A resistance in series with a drop: I(a to b) = (V(a) - V(b) - drop_v) / ohm. Also the companion model of parts that
## store energy or bend, such as a capacitor with its last voltage as the drop.
func add_branch(a: int, b: int, ohm: float, drop_v: float) -> int:
	_is_analyzed = false
	_branch_a.append(a)
	_branch_b.append(b)
	_branch_s.append(1.0 / ohm)
	_branch_drop_v.append(drop_v)
	_branch_on.append(1)
	_branch_link.append(LINK_ALWAYS)
	_branch_stores.append(0)
	return _branch_a.size() - 1


## A branch that set_branch_on() can open, or that is worth nothing as a connection while no current flows, such as the gate of
## a transistor.
func add_switched_branch(a: int, b: int, ohm: float, drop_v: float) -> int:
	var branch: int = add_branch(a, b, ohm, drop_v)
	_branch_link[branch] = LINK_BY_CURRENT
	return branch


## A metal contact that set_branch_on() closes. Closed it joins its ends like a wire, even while nothing flows.
func add_contact(a: int, b: int, ohm: float) -> int:
	var branch: int = add_branch(a, b, ohm, 0.0)
	_branch_link[branch] = LINK_WHILE_ON
	return branch


## A branch for a part that holds a charge, with its last voltage as the drop. It feeds what is connected to it, so its nodes
## do not float without a source.
func add_storage(a: int, b: int, ohm: float) -> int:
	var branch: int = add_branch(a, b, ohm, 0.0)
	_branch_stores[branch] = 1
	return branch


func set_branch_on(branch: int, on: bool) -> void:
	_branch_on[branch] = int(on)


func is_branch_on(branch: int) -> bool:
	return _branch_on[branch] == 1


func set_branch_drop(branch: int, drop_v: float) -> void:
	_branch_drop_v[branch] = drop_v


## Gives branches other resistances, without another look at the circuit. `key` names this set of them, and the factorized matrices
## of the last MAX_KEPT_SETS sets are kept. For a circuit that is solved with time steps of different lengths, or with loads that
## change.
func set_resistances(key: Variant, branches: PackedInt32Array, ohms: PackedFloat64Array) -> void:
	if not _is_analyzed:
		_analyze()
		_factors_by_set.clear()
	elif key == _set_key:
		return
	_set_key = key
	if _factors_by_set.size() >= MAX_KEPT_SETS and not _factors_by_set.has(key):
		_factors_by_set.clear()
	_factors = _factors_by_set.get_or_add(key, {})
	for i: int in range(branches.size()):
		_branch_s[branches[i]] = 1.0 / ohms[i]


## A voltage source between any two nodes. With 0 ohm it is ideal.
func add_source(pos: int, neg: int, volts: float, ohm: float = 0.0) -> int:
	_is_analyzed = false
	_source_pos.append(pos)
	_source_neg.append(neg)
	_source_v.append(volts)
	_source_ohm.append(ohm)
	_source_is_tie.append(0)
	_source_limit_a.append(INF)
	_source_mode.append(SOURCE_REGULATES)
	return _source_pos.size() - 1


## A voltage source that never delivers more than `limit_a` and takes nothing back, like a bench power supply. With INF it is a
## source behind an ideal diode. It needs a resistance above 0 ohm. solve() goes by the present mode of the source, and
## is_source_wrong() tells whether that fits the result. Its current falls as its voltage rises all the way, so a circuit has only
## one solution in which all modes fit.
func add_limited_source(pos: int, neg: int, volts: float, ohm: float, limit_a: float) -> int:
	var source: int = add_source(pos, neg, volts, ohm)
	_source_limit_a[source] = limit_a
	_limited_sources.append(source)
	return source


func get_limited_sources() -> PackedInt32Array:
	return _limited_sources


func get_source_mode(source: int) -> int:
	return _source_mode[source]


func set_source_mode(source: int, mode: int) -> void:
	_source_mode[source] = mode


## True when a limited source cannot do what its mode says at the voltages and currents of the last solve().
func is_source_wrong(source: int) -> bool:
	return _get_right_mode(source) != _source_mode[source]


## Puts a limited source into the mode that the last solve() asks for.
func correct_source(source: int) -> void:
	_source_mode[source] = _get_right_mode(source)


## The two modes with a fixed current never follow each other. A source always regulates in between.
func _get_right_mode(source: int) -> int:
	if _source_mode[source] == SOURCE_REGULATES:
		if _source_a[source] > _source_limit_a[source] + LIMIT_TOLERANCE_A:
			return SOURCE_LIMITS
		return SOURCE_BLOCKS if _source_a[source] < -LIMIT_TOLERANCE_A else SOURCE_REGULATES
	var volts: float = _node_v[_source_pos[source]] - _node_v[_source_neg[source]]
	if _source_mode[source] == SOURCE_LIMITS:
		var least_v: float = _source_v[source] - _source_limit_a[source] * _source_ohm[source]
		return SOURCE_REGULATES if volts > least_v + LIMIT_TOLERANCE_V else SOURCE_LIMITS
	return SOURCE_REGULATES if volts < _source_v[source] - LIMIT_TOLERANCE_V else SOURCE_BLOCKS


## Copper between two nodes. Unlike a source of 0 V it does not make an island of nodes that nothing else feeds.
func add_tie(a: int, b: int) -> int:
	var source: int = add_source(a, b, 0.0)
	_source_is_tie[source] = 1
	return source


func set_source_volts(source: int, volts: float) -> void:
	_source_v[source] = volts


## Makes a node the 0 V of its island, unless an earlier call named another one there. Without any call it is the negative end
## of the first source, or else of the first storage branch.
func prefer_reference(node: int) -> void:
	_is_analyzed = false
	_preferred_references.append(node)


# ---------------------------------------------------------------------------
# Results
# ---------------------------------------------------------------------------
## Volts above the reference of its island.
func get_voltage(node: int) -> float:
	return _node_v[node]


func get_voltages() -> PackedFloat64Array:
	return _node_v


## Volts across a branch beyond its drop. Above 0 an open diode would conduct, below 0 a conducting one would block.
func get_branch_excess(branch: int) -> float:
	return _node_v[_branch_a[branch]] - _node_v[_branch_b[branch]] - _branch_drop_v[branch]


## Volts between the ends of a branch.
func get_branch_voltage(branch: int) -> float:
	return _node_v[_branch_a[branch]] - _node_v[_branch_b[branch]]


## The same number for all nodes that are connected with each other, also through switched branches, or NO_ISLAND.
func get_island(node: int) -> int:
	if not _is_analyzed:
		_analyze()
	return _island[node]


func get_references() -> PackedInt32Array:
	return _references


## Amperes from a to b.
func get_branch_current(branch: int) -> float:
	if _branch_on[branch] == 0:
		return 0.0
	return _branch_s[branch] * (
		_node_v[_branch_a[branch]] - _node_v[_branch_b[branch]] - _branch_drop_v[branch]
	)


## Amperes that a source delivers from its positive end, less than 0 while it is charged. NAN for an ideal source, unless
## measures_ideal_currents is set.
func get_source_current(source: int) -> float:
	return _source_a[source]


## Amperes that every node passes on to its branches and to the sources with a resistance. What an ideal source on the node has to
## deliver, if it is the only one there. Call it before split_islands() moves the voltages.
func get_outflows() -> PackedFloat64Array:
	var outflow_a := PackedFloat64Array()
	outflow_a.resize(_node_count)
	for branch: int in range(_branch_a.size()):
		if _branch_on[branch] == 1:
			var current_a: float = get_branch_current(branch)
			outflow_a[_branch_a[branch]] += current_a
			outflow_a[_branch_b[branch]] -= current_a
	for source: int in range(_source_pos.size()):
		if _source_ohm[source] > 0.0:
			outflow_a[_source_pos[source]] -= _source_a[source]
			outflow_a[_source_neg[source]] += _source_a[source]
	return outflow_a


## Unknowns in the matrix.
func get_matrix_size() -> int:
	if not _is_analyzed:
		_analyze()
	return _row_count


## Ideal sources in a loop with others that say something else, such as 5 V and 3.3 V on the same two nodes. Such a circuit has no
## solution: solve() goes by the sources that were added first.
func get_conflicting_sources() -> PackedInt32Array:
	var found := PackedInt32Array()
	for source: int in _loop_sources:
		var volts: float = _node_v[_source_pos[source]] - _node_v[_source_neg[source]]
		if absf(volts - _source_v[source]) > LOOP_TOLERANCE_V:
			found.append(source)
	return found


## Islands as the currents show them after solve(): a switched branch that carries no more than `idle_a` does not connect its ends.
## What it leaves without a reference gets one of its own, and its voltages move along. Nodes that only empty storage
## branches could feed belong to none.
func split_islands(idle_a: float) -> PackedInt32Array:
	var idle: Array[int] = []
	for branch: int in range(_branch_a.size()):
		if _branch_link[branch] == LINK_ALWAYS or _island[_branch_a[branch]] == NO_ISLAND:
			continue
		if (
			_branch_on[branch] == 0 if _branch_link[branch] == LINK_WHILE_ON
			else absf(get_branch_current(branch)) <= idle_a
		):
			idle.append(branch)
	var storage_ends: PackedInt32Array = _get_storage_ends()
	if idle.is_empty() and storage_ends.is_empty():
		return _island
	var parent: PackedInt32Array = _join_ends(idle)
	var is_live := PackedByteArray()
	is_live.resize(_node_count)
	for source: int in range(_source_pos.size()):
		if _source_is_tie[source] == 0:
			is_live[find(parent, _source_pos[source])] = 1
	for branch: int in range(_branch_a.size()):
		if _branch_stores[branch] == 1 and absf(_branch_drop_v[branch]) > MIN_STORED_V:
			is_live[find(parent, _branch_b[branch])] = 1
	var result := PackedInt32Array()
	result.resize(_node_count)
	var base_v: Dictionary = {}
	for node: int in _references + _preferred_references + _source_neg + storage_ends:
		var root: int = find(parent, node)
		if not base_v.has(root):
			base_v[root] = _node_v[node]
	for node: int in range(_node_count):
		var root: int = find(parent, node)
		result[node] = root if is_live[root] == 1 else NO_ISLAND
		if is_live[root] == 1:
			_node_v[node] -= base_v[root]
	return result


# ---------------------------------------------------------------------------
# Solving
# ---------------------------------------------------------------------------
## Returns false when the circuit has no solution. Then all unknown voltages are 0.
func solve() -> bool:
	if not _is_analyzed:
		_analyze()
	var state: PackedByteArray = _branch_on
	if not _limited_sources.is_empty():
		state = _branch_on.duplicate()
		for source: int in _limited_sources:
			state.append(int(_source_mode[source] != SOURCE_REGULATES))
	var factors: Factors = _factors.get(state)
	if factors == null:
		if _factors.size() >= MAX_KEPT_FACTORS:
			_factors.clear()
		factors = _factorize()
		_factors[state.duplicate()] = factors
	_last_factors = factors

	var node_v := PackedFloat64Array()
	node_v.resize(_node_count)
	for i: int in range(_known_sources.size()):
		var source: int = _known_sources[i]
		if _known_from_neg[i] == 1:
			node_v[_source_pos[source]] = node_v[_source_neg[source]] + _source_v[source]
		else:
			node_v[_source_neg[source]] = node_v[_source_pos[source]] - _source_v[source]
	_node_v = node_v
	_source_a.resize(_source_pos.size())
	for source: int in range(_source_pos.size()):
		_source_a[source] = 0.0 if _source_row[source] == -2 else NAN
	if factors.is_singular:
		return false
	if _row_count == 0:
		return true

	var solved: PackedFloat64Array = _substitute(factors, _build_right_side())
	for node: int in range(_node_count):
		if _node_row[node] >= 0:
			node_v[node] = solved[_node_row[node]]
	_node_v = node_v
	for source: int in range(_source_pos.size()):
		if _source_row[source] >= 0:
			_source_a[source] = solved[_source_row[source]]
	return true


## How the currents of these branches answer to their drops, after solve(): entry [i * size + j] is by how many amperes
## branch i carries less per volt that the drop of branch j rises. The matrix is not touched, and the answer is kept with it, so
## always ask for the same branches while the same ones are on.
func get_drop_response(branches: PackedInt32Array) -> PackedFloat64Array:
	var factors: Factors = _last_factors
	var count: int = branches.size()
	if factors.response.size() == count * count:
		return factors.response
	var response := PackedFloat64Array()
	response.resize(count * count)
	for j: int in range(count):
		var branch: int = branches[j]
		var right := PackedFloat64Array()
		right.resize(_row_count)
		if _node_row[_branch_a[branch]] >= 0:
			right[_node_row[_branch_a[branch]]] += _branch_s[branch]
		if _node_row[_branch_b[branch]] >= 0:
			right[_node_row[_branch_b[branch]]] -= _branch_s[branch]
		var solved: PackedFloat64Array = _substitute(factors, right)
		for i: int in range(count):
			var row_a: int = _node_row[_branch_a[branches[i]]]
			var row_b: int = _node_row[_branch_b[branches[i]]]
			var rise_v: float = (solved[row_a] if row_a >= 0 else 0.0) - (solved[row_b] if row_b >= 0 else 0.0)
			response[i * count + j] = _branch_s[branches[i]] * ((1.0 if i == j else 0.0) - rise_v)
	factors.response = response
	return response


## Solves the factorized matrix for one right side, which is used up.
func _substitute(factors: Factors, right: PackedFloat64Array) -> PackedFloat64Array:
	var lower_row: PackedInt32Array = factors.lower_row
	var lower_pivot: PackedInt32Array = factors.lower_pivot
	var lower_value: PackedFloat64Array = factors.lower_value
	for i: int in range(lower_row.size()):
		right[lower_row[i]] -= lower_value[i] * right[lower_pivot[i]]
	var solved := PackedFloat64Array()
	solved.resize(_row_count)
	var upper_start: PackedInt32Array = factors.upper_start
	var upper_column: PackedInt32Array = factors.upper_column
	var upper_value: PackedFloat64Array = factors.upper_value
	for k: int in range(_row_count - 1, -1, -1):
		var sum: float = right[factors.pivot_row[k]]
		for i: int in range(upper_start[k], upper_start[k + 1]):
			sum -= upper_value[i] * solved[upper_column[i]]
		solved[k] = sum * factors.pivot_inverse[k]
	return solved


## The negative ends of the storage branches.
func _get_storage_ends() -> PackedInt32Array:
	var ends := PackedInt32Array()
	for branch: int in range(_branch_b.size()):
		if _branch_stores[branch] == 1:
			ends.append(_branch_b[branch])
	return ends


## Islands, references, known voltages, and which row belongs to what.
func _analyze() -> void:
	_is_analyzed = true
	_factors.clear()
	var no_branches: Array[int] = []
	var parent: PackedInt32Array = _join_ends(no_branches)
	_island.resize(_node_count)
	_island.fill(NO_ISLAND)
	var reference_of: Dictionary = {}
	for source: int in range(_source_pos.size()):
		if _source_is_tie[source] == 0:
			reference_of[find(parent, _source_pos[source])] = -1
	var storage_ends: PackedInt32Array = _get_storage_ends()
	for node: int in storage_ends:
		reference_of[find(parent, node)] = -1
	_references = PackedInt32Array()
	for node: int in _preferred_references + _source_neg + storage_ends:
		var root: int = find(parent, node)
		if reference_of.get(root, 0) == -1:
			reference_of[root] = node
			_references.append(node)
	for node: int in range(_node_count):
		var root: int = find(parent, node)
		if reference_of.has(root):
			_island[node] = root

	_find_known_nodes()
	_number_rows()


## Follows the ideal sources from every reference.
func _find_known_nodes() -> void:
	_loop_sources = PackedInt32Array()
	_known_sources = PackedInt32Array()
	_known_from_neg = PackedByteArray()
	# -2 = has no row and no current, -1 = has no row, 0 = will get one
	_source_row.resize(_source_pos.size())
	_source_row.fill(0)
	_node_row.resize(_node_count)
	_node_row.fill(0)
	var potentials := Potentials.new()
	var sources_at: Dictionary = {}
	for source: int in range(_source_pos.size()):
		if _source_ohm[source] > 0.0:
			continue
		if not is_nan(potentials.join(_source_pos[source], _source_neg[source], 0.0)):
			_loop_sources.append(source)
			_source_row[source] = -2
			continue
		for node: int in [_source_pos[source], _source_neg[source]]:
			(sources_at.get_or_add(node, []) as Array).append(source)

	var open: Array[int] = []
	for node: int in _references:
		_node_row[node] = -1
		open.append(node)
	while not open.is_empty() and not measures_ideal_currents:
		var node: int = open.pop_back()
		for source: int in sources_at.get(node, []):
			if _source_row[source] < 0:
				continue
			var is_neg: bool = _source_neg[source] == node
			var other: int = _source_pos[source] if is_neg else _source_neg[source]
			_source_row[source] = -1
			_node_row[other] = -1
			_known_sources.append(source)
			_known_from_neg.append(int(is_neg))
			open.append(other)


## Sources with a resistance first, because they can leave the matrix without filling it. Then the nodes, those with the fewest
## neighbors first, and ideal sources last.
func _number_rows() -> void:
	_row_count = 0
	for source: int in range(_source_pos.size()):
		if _source_ohm[source] > 0.0:
			_source_row[source] = _row_count
			_row_count += 1
	var degree := PackedInt32Array()
	degree.resize(_node_count)
	for branch: int in range(_branch_a.size()):
		if _node_row[_branch_a[branch]] >= 0 and _node_row[_branch_b[branch]] >= 0:
			degree[_branch_a[branch]] += 1
			degree[_branch_b[branch]] += 1
	for source: int in range(_source_pos.size()):
		degree[_source_pos[source]] += 1
		degree[_source_neg[source]] += 1
	var order: Array[int] = []
	for node: int in range(_node_count):
		if _node_row[node] >= 0 and _island[node] != NO_ISLAND:
			order.append(degree[node] * _node_count + node)
		else:
			_node_row[node] = -1
	order.sort()
	for entry: int in order:
		_node_row[entry % _node_count] = _row_count
		_row_count += 1
	for source: int in range(_source_pos.size()):
		if _source_ohm[source] <= 0.0 and _source_row[source] == 0:
			_source_row[source] = _row_count
			_row_count += 1


func _build_right_side() -> PackedFloat64Array:
	var right := PackedFloat64Array()
	right.resize(_row_count)
	for branch: int in range(_branch_a.size()):
		if _branch_on[branch] == 0:
			continue
		var row_a: int = _node_row[_branch_a[branch]]
		var row_b: int = _node_row[_branch_b[branch]]
		var drop_v: float = _branch_drop_v[branch]
		if row_a >= 0:
			if row_b >= 0:
				if drop_v != 0.0:
					right[row_a] += _branch_s[branch] * drop_v
					right[row_b] -= _branch_s[branch] * drop_v
			else:
				right[row_a] += _branch_s[branch] * (drop_v + _node_v[_branch_b[branch]])
		elif row_b >= 0:
			right[row_b] += _branch_s[branch] * (_node_v[_branch_a[branch]] - drop_v)
	for source: int in range(_source_pos.size()):
		if _source_row[source] >= 0:
			if _source_mode[source] != SOURCE_REGULATES:
				right[_source_row[source]] = _source_limit_a[source] if _source_mode[source] == SOURCE_LIMITS else 0.0
				continue
			# Known ends are in _node_v already, the others are still 0 there
			right[_source_row[source]] = (
				_source_v[source] - _node_v[_source_pos[source]] + _node_v[_source_neg[source]]
			)
	return right


## Gaussian elimination with partial pivoting. Zeros are skipped, so its time follows the wiring and not the cube of the size.
func _factorize() -> Factors:
	var factors := Factors.new()
	var n: int = _row_count
	var matrix: PackedFloat64Array = _build_matrix()
	var row_at := PackedInt32Array()
	row_at.resize(n)
	for i: int in range(n):
		row_at[i] = i
	factors.pivot_row.resize(n)
	factors.pivot_inverse.resize(n)
	factors.upper_start.resize(n + 1)
	for k: int in range(n):
		var best: int = k
		var best_abs: float = 0.0
		var below: Array[int] = []
		for i: int in range(k + 1, n):
			var entry: float = absf(matrix[row_at[i] * n + k])
			if entry > 0.0:
				below.append(i)
				if entry > best_abs:
					best_abs = entry
					best = i
		var own_abs: float = absf(matrix[row_at[k] * n + k])
		if own_abs > 0.0 and own_abs >= best_abs * PIVOT_SHARE:
			best = k
			best_abs = own_abs
		if best_abs < MIN_PIVOT:
			factors.is_singular = true
			return factors
		if best != k:
			var moved: int = row_at[k]
			row_at[k] = row_at[best]
			row_at[best] = moved
		var pivot_row: int = row_at[k]
		var pivot_at: int = pivot_row * n
		var pivot: float = matrix[pivot_at + k]
		var columns: Array[int] = []
		factors.upper_start[k] = factors.upper_column.size()
		for j: int in range(k + 1, n):
			if matrix[pivot_at + j] != 0.0:
				columns.append(j)
				factors.upper_column.append(j)
				factors.upper_value.append(matrix[pivot_at + j])
		factors.pivot_row[k] = pivot_row
		factors.pivot_inverse[k] = 1.0 / pivot
		for i: int in below:
			var row: int = row_at[i]
			var row_start: int = row * n
			var share: float = matrix[row_start + k] / pivot
			# The swap may have put a row without an entry here
			if share == 0.0:
				continue
			factors.lower_row.append(row)
			factors.lower_pivot.append(pivot_row)
			factors.lower_value.append(share)
			for j: int in columns:
				matrix[row_start + j] -= share * matrix[pivot_at + j]
	factors.upper_start[n] = factors.upper_column.size()
	return factors


func _build_matrix() -> PackedFloat64Array:
	var n: int = _row_count
	var matrix := PackedFloat64Array()
	matrix.resize(n * n)
	var open: Array[int] = []
	var has_fixed_current: bool = false
	for branch: int in range(_branch_a.size()):
		if _branch_on[branch] == 0:
			open.append(branch)
			continue
		var row_a: int = _node_row[_branch_a[branch]]
		var row_b: int = _node_row[_branch_b[branch]]
		var siemens: float = _branch_s[branch]
		if row_a == row_b:
			continue
		if row_a >= 0:
			matrix[row_a * n + row_a] += siemens
		if row_b >= 0:
			matrix[row_b * n + row_b] += siemens
			if row_a >= 0:
				matrix[row_a * n + row_b] -= siemens
				matrix[row_b * n + row_a] -= siemens
	for source: int in range(_source_pos.size()):
		var row: int = _source_row[source]
		if row < 0:
			continue
		# With a fixed current the row only says how much it is
		var holds_volts: bool = _source_mode[source] == SOURCE_REGULATES
		has_fixed_current = has_fixed_current or not holds_volts
		matrix[row * n + row] = _source_ohm[source] if holds_volts else 1.0
		var row_pos: int = _node_row[_source_pos[source]]
		var row_neg: int = _node_row[_source_neg[source]]
		if row_pos >= 0:
			if holds_volts:
				matrix[row * n + row_pos] += 1.0
			matrix[row_pos * n + row] -= 1.0
		if row_neg >= 0:
			if holds_volts:
				matrix[row * n + row_neg] -= 1.0
			matrix[row_neg * n + row] += 1.0

	if not open.is_empty() or has_fixed_current:
		var parent: PackedInt32Array = _join_ends(open, true)
		var has_reference: Dictionary = {}
		for node: int in _references:
			has_reference[find(parent, node)] = true
		for node: int in range(_node_count):
			if _node_row[node] >= 0 and not has_reference.has(find(parent, node)):
				matrix[_node_row[node] * n + _node_row[node]] += GMIN_S
	return matrix


## Union-Find over all nodes, joined by every source and by every branch but those `without`. With `only_volts` a source that has a
## fixed current now does not count, because it holds no voltage.
func _join_ends(without: Array[int], only_volts: bool = false) -> PackedInt32Array:
	var parent := PackedInt32Array()
	parent.resize(_node_count)
	for node: int in range(_node_count):
		parent[node] = node
	for branch: int in range(_branch_a.size()):
		if without.is_empty() or not without.has(branch):
			join(parent, _branch_a[branch], _branch_b[branch])
	for source: int in range(_source_pos.size()):
		if not only_volts or _source_mode[source] == SOURCE_REGULATES:
			join(parent, _source_pos[source], _source_neg[source])
	return parent


## The lower number wins, so that islands get the same numbers every time.
static func join(parent: PackedInt32Array, a: int, b: int) -> void:
	var root_a: int = find(parent, a)
	var root_b: int = find(parent, b)
	if root_a != root_b:
		parent[maxi(root_a, root_b)] = mini(root_a, root_b)


static func find(parent: PackedInt32Array, node: int) -> int:
	while parent[node] != node:
		parent[node] = parent[parent[node]]
		node = parent[node]
	return node
