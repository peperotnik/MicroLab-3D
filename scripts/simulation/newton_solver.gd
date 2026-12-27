class_name NewtonSolver
extends RefCounted
## Solves a circuit with diodes and transistors: damped Newton-Raphson on top of a linear MnaSolver.
##
## A conducting junction is a branch with its series resistance and its junction voltage as the drop, a blocking one is an open
## branch. So the matrix stays the same while the voltages change. MnaSolver.get_drop_response() boils the circuit around the
## junctions down to one small matrix with a row per conducting junction, and only that one is solved in every iteration:
##
##     current of the branch at the last drops - response * (drops - last drops) = current of the curve at the drops
##
## Both sides fall or rise with the drops all the way, so there is exactly one solution.
##
## A transistor adds branches of the same kind that are always there: two for a BJT, whose junctions share a current, and one
## for the channel of a MOSFET, whose gate only listens. Off means that their curves carry nothing.
##
## Sources with a current limit switch between their modes along with the junctions, see MnaSolver.add_limited_source().

const MAX_ITERATIONS: int = 60
## Largest change of a junction voltage in the last iteration. Steep curves need less, see STEP_SHARE.
const TOLERANCE_V: float = 0.0001
const STEP_SHARE: float = 0.01
## The same for the channel of a MOSFET, which is a much smaller resistance.
const CHANNEL_TOLERANCE_V: float = 0.0000001
## Leak across every junction in the small matrix, so that it has a solution where a junction hangs in the air.
const GMIN_S: float = MnaSolver.GMIN_S
## A conducting junction that carries more than this the wrong way is open. With no current at all it stays closed: it leads to
## nodes that nothing else holds, and those follow it.
const STOP_A: float = 0.000000000001
## A step down never aims at less current than this.
const LEAST_A: float = 0.000000000000001
## Drops that moved less than this are not worth another substitution.
const SAME_V: float = 0.000000001
const SWITCH_TOLERANCE_V: float = 0.000001
## Furthest that the gate of a MOSFET moves in one iteration once its channel is open: this much, or this share of its way to
## the threshold.
const GATE_STEP_V: float = 0.5
const GATE_STEP_SHARE: float = 0.7
## Furthest that any end of a transistor moves in one iteration.
const MAX_STEP_V: float = 50.0
## Transistors can leave nodes that hang in the air together, and those only creep. Currents that are off by less than this are done.
const SETTLED_A: float = 0.000000000001
## Steps get shorter after this many iterations, so that two transistors do not push each other back and forth.
const CALM_AFTER: int = 15
const CALM_SHARE: float = 0.6


## What one solution leaves for the next one of nearly the same circuit.
class Guess:
	extends RefCounted
	var is_on := PackedByteArray()
	var drops_v := PackedFloat64Array()
	## Of the sources with a current limit.
	var modes := PackedByteArray()


## Of the last solve(): iterations altogether, and whether all junctions ended up on their curves.
var iterations: int = 0
var is_converged: bool = true

var _solver: MnaSolver
var _branches := PackedInt32Array()
## Null for the channel of a MOSFET.
var _curves: Array[DiodeCurve] = []
var _drops_v := PackedFloat64Array()
## Junctions of transistors are never switched off.
var _is_fixed := PackedByteArray()
## Base-collector junction -> { "emitter": base-emitter junction, "alpha" }.
var _collectors: Dictionary = {}
## Channel -> { "gate": branch, "model": MosfetModel }.
var _channels: Dictionary = {}


func _init(solver: MnaSolver) -> void:
	_solver = solver


## Adds a diode that conducts from a to b. Returns its number.
func add_junction(a: int, b: int, curve: DiodeCurve) -> int:
	return _add(_solver.add_switched_branch(a, b, curve.ohm, curve.forward_v), curve, false)


## Adds an NPN transistor. Returns the numbers of its junctions, [base to emitter, base to collector].
func add_bjt(collector: int, base: int, emitter: int, model: BjtModel) -> PackedInt32Array:
	var to_emitter: int = _add(
		_solver.add_switched_branch(base, emitter, model.emitter.ohm, 0.0), model.emitter, true
	)
	var to_collector: int = _add(
		_solver.add_switched_branch(base, collector, model.collector.ohm, 0.0), model.collector, true
	)
	_collectors[to_collector] = { "emitter": to_emitter, "alpha": model.alpha }
	return [to_emitter, to_collector]


## Adds an N-channel MOSFET. Returns the numbers of [its channel, its body diode].
func add_mosfet(drain: int, gate: int, source: int, model: MosfetModel) -> PackedInt32Array:
	var channel: int = _add(_solver.add_switched_branch(drain, source, model.lead_ohm, 0.0), null, true)
	_channels[channel] = {
		"gate": _solver.add_switched_branch(gate, source, MosfetModel.GATE_OHM, 0.0), "model": model,
	}
	return [channel, add_junction(source, drain, model.body)]


func _add(branch: int, curve: DiodeCurve, is_fixed: bool) -> int:
	_branches.append(branch)
	_curves.append(curve)
	_drops_v.append(curve.forward_v if curve != null and not is_fixed else 0.0)
	_is_fixed.append(int(is_fixed))
	return _branches.size() - 1


func get_junction_count() -> int:
	return _branches.size()


## False for a plain linear circuit, which needs no Guess.
func has_switches() -> bool:
	return not (_branches.is_empty() and _solver.get_limited_sources().is_empty())


## Amperes from anode to cathode, or from drain to source.
func get_current(junction: int) -> float:
	return _solver.get_branch_current(_branches[junction])


## Volts between the ends of a junction or channel, its series resistance included.
func get_voltage(junction: int) -> float:
	return _solver.get_branch_voltage(_branches[junction])


## Volts between gate and source of the MOSFET with this channel.
func get_gate_voltage(channel: int) -> float:
	return _solver.get_branch_voltage(_channels[channel]["gate"])


func get_guess() -> Guess:
	var guess := Guess.new()
	guess.drops_v = _drops_v.duplicate()
	for branch: int in _branches:
		guess.is_on.append(int(_solver.is_branch_on(branch)))
	for source: int in _solver.get_limited_sources():
		guess.modes.append(_solver.get_source_mode(source))
	return guess


## Leaves the solution in the MnaSolver. Returns false when the circuit has none, see MnaSolver.solve().
func solve(guess: Guess = null) -> bool:
	iterations = 0
	is_converged = true
	if not has_switches():
		return _solver.solve()
	var limited: PackedInt32Array = _solver.get_limited_sources()
	var count: int = _branches.size() + limited.size()
	var is_cold: bool = guess == null
	if is_cold:
		_settle_switches()
	else:
		for i: int in range(_branches.size()):
			_solver.set_branch_on(_branches[i], guess.is_on[i] == 1)
			_set_drop(i, guess.drops_v[i])
		for i: int in range(limited.size()):
			_solver.set_source_mode(limited[i], guess.modes[i])
	for round_i: int in range(4 * count + 8):
		if not _solver.solve():
			return false
		is_converged = _refine(is_cold and round_i == 0)
		var wrong: PackedInt32Array = _find_wrong()
		if wrong.is_empty():
			return true
		# Switching all at once settles fastest; one at a time afterwards avoids endless swapping
		if round_i > count:
			wrong.resize(1)
		for i: int in wrong:
			if i >= _branches.size():
				_solver.correct_source(limited[i - _branches.size()])
				continue
			var is_on: bool = not _solver.is_branch_on(_branches[i])
			if is_on:
				_set_drop(i, _curves[i].start_v)
			_solver.set_branch_on(_branches[i], is_on)
	is_converged = false
	return _solver.solve()


func _set_drop(junction: int, volts: float) -> void:
	_drops_v[junction] = volts
	_solver.set_branch_drop(_branches[junction], volts)


## Finds out which junctions conduct, as if each was a switch with a fixed drop. A start for the first solve of a circuit.
## Transistors are off meanwhile, and start out from the voltages that this gives.
func _settle_switches() -> void:
	var switches := PackedInt32Array()
	var limited: PackedInt32Array = _solver.get_limited_sources()
	for source: int in limited:
		_solver.set_source_mode(source, MnaSolver.SOURCE_REGULATES)
	for i: int in range(_branches.size()):
		_solver.set_branch_on(_branches[i], _is_fixed[i] == 0)
		if _is_fixed[i] == 0:
			switches.append(_branches[i])
			_set_drop(i, _curves[i].forward_v)
	var count: int = switches.size() + limited.size()
	for pass_i: int in range(4 * count + 8):
		_solver.solve()
		var wrong: Array[int] = []
		for branch: int in switches:
			var excess_v: float = _solver.get_branch_excess(branch)
			if excess_v < -SWITCH_TOLERANCE_V if _solver.is_branch_on(branch) else excess_v > SWITCH_TOLERANCE_V:
				wrong.append(branch)
		var wrong_sources: Array[int] = []
		for source: int in limited:
			if _solver.is_source_wrong(source):
				wrong_sources.append(source)
		if wrong.is_empty() and wrong_sources.is_empty():
			break
		if pass_i > count:
			wrong.resize(mini(wrong.size(), 1))
			wrong_sources.resize(1 if wrong.is_empty() else 0)
		for source: int in wrong_sources:
			_solver.correct_source(source)
		for branch: int in wrong:
			_solver.set_branch_on(branch, not _solver.is_branch_on(branch))
	if switches.size() == _branches.size():
		return
	for i: int in range(_branches.size()):
		if _is_fixed[i] == 1:
			var volts: float = _solver.get_branch_voltage(_branches[i])
			_set_drop(i, volts if _curves[i] == null else minf(volts, _curves[i].start_v))
			_solver.set_branch_on(_branches[i], true)


## Junctions that conduct backwards, and open ones with enough voltage to conduct. After the junctions, the limited sources that are
## in the wrong mode.
func _find_wrong() -> PackedInt32Array:
	var wrong := PackedInt32Array()
	for i: int in range(_branches.size()):
		if _is_fixed[i] == 1:
			continue
		if _solver.is_branch_on(_branches[i]):
			if _solver.get_branch_current(_branches[i]) < -STOP_A:
				wrong.append(i)
		elif _solver.get_branch_voltage(_branches[i]) > _curves[i].start_v:
			wrong.append(i)
	var limited: PackedInt32Array = _solver.get_limited_sources()
	for i: int in range(limited.size()):
		if _solver.is_source_wrong(limited[i]):
			wrong.append(_branches.size() + i)
	return wrong


## Moves the conducting junctions onto their curves. Returns false when that takes too many iterations.
func _refine(is_cold: bool) -> bool:
	var on := PackedInt32Array()
	var on_branches := PackedInt32Array()
	for i: int in range(_branches.size()):
		if _solver.is_branch_on(_branches[i]):
			on.append(i)
			on_branches.append(_branches[i])
	var count: int = on.size()
	if count == 0:
		return true
	var system := System.new(self, on, on_branches)
	var start_a: PackedFloat64Array = system.start_a
	var volts := PackedFloat64Array()
	for k: int in range(count):
		# Without a better guess, take the current that the fixed drop gave
		volts.append(
			_curves[on[k]].get_voltage(start_a[k])
			if is_cold and start_a[k] > STOP_A and _is_fixed[on[k]] == 0 else _drops_v[on[k]]
		)

	var is_done: bool = false
	for pass_i: int in range(MAX_ITERATIONS):
		iterations += 1
		system.linearize(volts)
		var right: PackedFloat64Array = system.right
		if system.has_transistors:
			is_done = pass_i > 0 and system.is_settled()
			if is_done:
				break
			_eliminate_with_swaps(system.matrix, right)
			system.limit_gate_steps(volts, right)
			if pass_i >= CALM_AFTER:
				for k: int in range(count):
					right[k] *= CALM_SHARE
		else:
			_eliminate(system.matrix, right)
		is_done = true
		for k: int in range(count):
			var curve: DiodeCurve = _curves[on[k]]
			var next_v: float = volts[k] + right[k]
			var tolerance_v: float = CHANNEL_TOLERANCE_V
			if curve != null:
				next_v = _damp(curve, volts[k], right[k], system.response[k * system.size + k])
				tolerance_v = minf(TOLERANCE_V, STEP_SHARE * curve.slope_v)
			if absf(next_v - volts[k]) >= tolerance_v:
				is_done = false
			volts[k] = next_v
		if is_done:
			break

	var has_moved: bool = false
	for k: int in range(count):
		has_moved = has_moved or absf(volts[k] - _drops_v[on[k]]) > SAME_V
	if has_moved:
		for k: int in range(count):
			_set_drop(on[k], volts[k])
		_solver.solve()
	return is_done


## The small matrix of one _refine().
class System:
	extends RefCounted
	var matrix := PackedFloat64Array()
	var right := PackedFloat64Array()
	## See MnaSolver.get_drop_response(), with a row and a column per junction, and then those of the gates.
	var response := PackedFloat64Array()
	var size: int = 0
	var start_a := PackedFloat64Array()
	var has_transistors: bool = false

	var _newton: NewtonSolver
	var _on: PackedInt32Array
	var _count: int = 0
	var _start_drops_v := PackedFloat64Array()
	## [row, row of the base-emitter junction, alpha] per BJT.
	var _collector_rows: Array[Array] = []
	## [row, row of the gate in `response`, volts at the gate at the start, MosfetModel] per MOSFET.
	var _channel_rows: Array[Array] = []

	func _init(newton: NewtonSolver, on: PackedInt32Array, on_branches: PackedInt32Array) -> void:
		_newton = newton
		_on = on
		_count = on.size()
		has_transistors = not (newton._collectors.is_empty() and newton._channels.is_empty())
		var branches: PackedInt32Array = on_branches.duplicate()
		for k: int in range(_count):
			start_a.append(newton._solver.get_branch_current(on_branches[k]))
			_start_drops_v.append(newton._drops_v[on[k]])
			if not has_transistors:
				continue
			if newton._collectors.has(on[k]):
				var collector: Dictionary = newton._collectors[on[k]]
				_collector_rows.append([k, on.find(collector["emitter"]), collector["alpha"]])
			elif newton._channels.has(on[k]):
				var channel: Dictionary = newton._channels[on[k]]
				_channel_rows.append([
					k, branches.size(), newton._solver.get_branch_voltage(channel["gate"]), channel["model"],
				])
				branches.append(channel["gate"])
		size = branches.size()
		response = newton._solver.get_drop_response(branches)

	## Volts at a gate while the junctions are at `volts`.
	func get_gate_v(channel_row: Array, volts: PackedFloat64Array) -> float:
		var gate_v: float = channel_row[2]
		for j: int in range(_count):
			gate_v -= MosfetModel.GATE_OHM * response[channel_row[1] * size + j] * (volts[j] - _start_drops_v[j])
		return gate_v

	## Fills in `matrix` and `right` for the next step from `volts`.
	func linearize(volts: PackedFloat64Array) -> void:
		var curve_a := PackedFloat64Array()
		var slopes_s := PackedFloat64Array()
		for k: int in range(_count):
			var curve: DiodeCurve = _newton._curves[_on[k]]
			curve_a.append(curve.get_current(volts[k]) if curve != null else 0.0)
			slopes_s.append(curve.get_conductance(curve_a[k]) if curve != null else 0.0)
		matrix.resize(_count * _count)
		right.resize(_count)
		for k: int in range(_count):
			var error_a: float = start_a[k] - curve_a[k]
			for j: int in range(_count):
				var answer_s: float = response[k * size + j]
				matrix[k * _count + j] = answer_s
				error_a -= answer_s * (volts[j] - _start_drops_v[j])
			# Transistors leak that much for real, so their ends are never without a voltage
			if _newton._is_fixed[_on[k]] == 1:
				error_a -= NewtonSolver.GMIN_S * volts[k]
			right[k] = error_a
			matrix[k * _count + k] += slopes_s[k] + NewtonSolver.GMIN_S
		for row: Array in _collector_rows:
			var emitter: int = row[1]
			right[row[0]] += row[2] * curve_a[emitter]
			matrix[row[0] * _count + emitter] -= row[2] * slopes_s[emitter]
		for row: Array in _channel_rows:
			var k: int = row[0]
			var channel: PackedFloat64Array = (row[3] as MosfetModel).get_channel(volts[k], get_gate_v(row, volts))
			right[k] -= channel[0]
			matrix[k * _count + k] += channel[1]
			for j: int in range(_count):
				matrix[k * _count + j] -= channel[2] * MosfetModel.GATE_OHM * response[row[1] * size + j]

	func is_settled() -> bool:
		for error_a: float in right:
			if absf(error_a) > NewtonSolver.SETTLED_A:
				return false
		return true

	## Shortens a step that moves the gate of an open channel too far at once.
	func limit_gate_steps(volts: PackedFloat64Array, step_v: PackedFloat64Array) -> void:
		var share: float = 1.0
		for row: Array in _channel_rows:
			var old_v: float = get_gate_v(row, volts)
			var next: PackedFloat64Array = volts.duplicate()
			for j: int in range(_count):
				next[j] += step_v[j]
			var moved_v: float = absf(get_gate_v(row, next) - old_v)
			var over_v: float = old_v - (row[3] as MosfetModel).threshold_v
			var most_v: float = maxf(NewtonSolver.GATE_STEP_V, over_v * NewtonSolver.GATE_STEP_SHARE)
			if over_v > 0.0 and moved_v > most_v:
				share = minf(share, most_v / moved_v)
		for j: int in range(_count):
			step_v[j] = clampf(step_v[j] * share, -NewtonSolver.MAX_STEP_V, NewtonSolver.MAX_STEP_V)


## Where a junction goes from `old_v` when Newton wants to move it by `step_v`. `siemens` is the slope of the circuit around it.
static func _damp(curve: DiodeCurve, old_v: float, step_v: float, siemens: float) -> float:
	if step_v >= 0.0:
		return curve.limit(old_v + step_v, old_v)
	# Down the steep part a plain step moves only one slope_v at a time. The current of the step is much closer to the
	# solution then, unless the circuit is steeper than the curve
	var old_a: float = curve.get_current(old_v)
	var current_v: float = curve.get_voltage(maxf(old_a + (curve.get_conductance(old_a) + GMIN_S) * step_v, LEAST_A))
	if current_v < old_v + step_v and siemens < curve.get_conductance(curve.get_current(current_v)):
		return current_v
	return old_v + step_v


## Solves a small full matrix in place. Its diagonal is always the largest entry that counts, so rows never have to be swapped.
static func _eliminate(matrix: PackedFloat64Array, right: PackedFloat64Array) -> void:
	var count: int = right.size()
	for k: int in range(count):
		for i: int in range(k + 1, count):
			if matrix[i * count + k] == 0.0:
				continue
			var share: float = matrix[i * count + k] / matrix[k * count + k]
			for j: int in range(k + 1, count):
				matrix[i * count + j] -= share * matrix[k * count + j]
			right[i] -= share * right[k]
	for k: int in range(count - 1, -1, -1):
		for j: int in range(k + 1, count):
			right[k] -= matrix[k * count + j] * right[j]
		right[k] /= matrix[k * count + k]


## The same with rows swapped where it helps. The matrix of a transistor is not symmetric.
static func _eliminate_with_swaps(matrix: PackedFloat64Array, right: PackedFloat64Array) -> void:
	var count: int = right.size()
	for k: int in range(count):
		var best: int = k
		for i: int in range(k + 1, count):
			if absf(matrix[i * count + k]) > absf(matrix[best * count + k]):
				best = i
		if best != k:
			for j: int in range(k, count):
				var moved: float = matrix[k * count + j]
				matrix[k * count + j] = matrix[best * count + j]
				matrix[best * count + j] = moved
			var moved_right: float = right[k]
			right[k] = right[best]
			right[best] = moved_right
		if matrix[k * count + k] == 0.0:
			matrix[k * count + k] = GMIN_S
		for i: int in range(k + 1, count):
			if matrix[i * count + k] == 0.0:
				continue
			var share: float = matrix[i * count + k] / matrix[k * count + k]
			for j: int in range(k + 1, count):
				matrix[i * count + j] -= share * matrix[k * count + j]
			right[i] -= share * right[k]
	for k: int in range(count - 1, -1, -1):
		for j: int in range(k + 1, count):
			right[k] -= matrix[k * count + j] * right[j]
		right[k] /= matrix[k * count + k]
