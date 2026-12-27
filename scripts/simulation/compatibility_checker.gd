class_name CompatibilityChecker
extends RefCounted
## Compares the voltages of a solved circuit with what ComponentData.specs says about the parts: 9 V on a 5 V module, a
## 5 V sensor on 3.3 V, or a 5 V signal on a 3.3 V pin. These are hints. Nothing in the simulation stops or changes.
##
## One checker belongs to one CircuitTopology. It remembers what it found until a wire, button or value changes the
## circuit, so that the hint about a pin that blinks does not blink as well.

const OVERVOLTAGE: String = "module_overvoltage"
const UNDERVOLTAGE: String = "module_undervoltage"
const RAIL_OVERVOLTAGE: String = "board_overvoltage"
const INPUT_OVERVOLTAGE: String = "input_overvoltage"
const LOGIC_MISMATCH: String = "logic_mismatch"
const SIGNAL_OVERVOLTAGE: String = "signal_overvoltage"

const OVER_TOLERANCE_V: float = 0.2
const UNDER_TOLERANCE_V: float = 0.1
## The limits of signal pins already have their reserve.
const SIGNAL_TOLERANCE_V: float = 0.05
## Below this there is no supply at all, and so nothing to say about it.
const MIN_SUPPLY_V: float = 0.5


## A part with a supply range, an output signal of its own, or both.
class Module:
	extends RefCounted
	var part: ComponentInstance
	var supply_pin: String = ""
	var return_pin: String = ""
	var supply_root: String = ""
	## Nodes of the pins that send at up to signal_v.
	var signal_roots: PackedStringArray = []
	var signal_v: float = 0.0


## The most that a pin takes.
class Limit:
	extends RefCounted
	var part: ComponentInstance
	var pin_id: String = ""
	var root: String = ""
	var max_v: float = 0.0
	var kind: String = ""


var _modules: Array[Module] = []
var _limits: Array[Limit] = []
## Node -> resistors on it, as in CircuitTopology.resistor_edges.
var _resistors: Dictionary = {}
## What _spread_signal() has solved so far.
var _solved: Dictionary = {}
## Key -> warning.
var _found: Dictionary = {}

## What is too high right now, for OverloadChecker: { "type", "instance_id", "pin_id", "voltage_v", "max_v" }.
var excesses: Array[Dictionary] = []


## Returns null when nothing in the circuit has a limit.
static func create(topology: CircuitTopology) -> CompatibilityChecker:
	var checker := CompatibilityChecker.new()
	for part: ComponentInstance in topology.components:
		if not part.component_data.specs.is_empty():
			checker._add_part(part, topology)
	for rail: Dictionary in topology.rails:
		checker._add_rail(rail, topology)
	if checker._modules.is_empty() and checker._limits.is_empty():
		return null
	if checker._modules.any(func(module: Module) -> bool: return not module.signal_roots.is_empty()):
		for edge: Dictionary in topology.resistor_edges:
			for root: String in [edge["a"], edge["b"]]:
				(checker._resistors.get_or_add(root, []) as Array).append(edge)
	return checker


func _add_part(part: ComponentInstance, topology: CircuitTopology) -> void:
	var data: ComponentData = part.component_data
	var is_board: bool = data.is_mcu_board()
	if not is_board and (data.specs.has("vcc_min_v") or data.specs.has("signal_out_v")):
		var module := Module.new()
		module.part = part
		module.supply_pin = data.get_supply_pin()
		module.return_pin = data.get_return_pin()
		if not module.supply_pin.is_empty() and not module.return_pin.is_empty():
			module.supply_root = topology.find_pin(part.instance_id, module.supply_pin)
			module.signal_v = float(data.specs.get("signal_out_v", 0.0))
			for pin_id: String in data.specs.get("signal_out_pins", []):
				module.signal_roots.append(topology.find_pin(part.instance_id, pin_id))
			_modules.append(module)

	var max_v: float = data.get_logic_v_tolerant_max() if is_board else float(data.specs.get("logic_v_max", INF))
	if is_inf(max_v):
		return
	var supply_input: String = data.get_external_power().get("pin", "")
	if not supply_input.is_empty():
		var input_root: String = topology.find_pin(part.instance_id, supply_input)
		if (topology.pins[input_root] as Array).size() > 1:
			_add_limit(part, supply_input, input_root, data.get_external_power()["max_v"], INPUT_OVERVOLTAGE)
	var seen: Dictionary = {}
	for pin: Dictionary in data.pins:
		if pin["type"] in [CircuitGraph.TYPE_POWER, CircuitGraph.TYPE_GND] or pin["id"] == supply_input:
			continue
		var root: String = topology.find_pin(part.instance_id, pin["id"])
		# Two pins of a board can be the same one, and a pin with nothing on it has nothing to fear
		if not seen.has(root) and (topology.pins[root] as Array).size() > 1:
			seen[root] = true
			_add_limit(part, pin["id"], root, max_v, LOGIC_MISMATCH if is_board else SIGNAL_OVERVOLTAGE)


## A supply pin of a board gets no more than its own voltage.
func _add_rail(rail: Dictionary, topology: CircuitTopology) -> void:
	if float(rail["volts"]) <= 0.0 or (topology.pins[rail["root"]] as Array).size() < 2:
		return
	for part: ComponentInstance in topology.components:
		if part.instance_id == rail["board_id"] and part.is_mcu_board() and not part.component_data.specs.is_empty():
			for pin: Dictionary in part.component_data.pins:
				if topology.find_pin(part.instance_id, pin["id"]) == rail["root"]:
					_add_limit(part, pin["id"], rail["root"], rail["volts"], RAIL_OVERVOLTAGE)
					return


func _add_limit(part: ComponentInstance, pin_id: String, root: String, max_v: float, kind: String) -> void:
	var limit := Limit.new()
	limit.part = part
	limit.pin_id = pin_id
	limit.root = root
	limit.max_v = max_v
	limit.kind = kind
	_limits.append(limit)


## Returns everything found since the circuit last changed, and fills in `solution.signals_v`.
func check(solution: CircuitSolution) -> Array[Dictionary]:
	excesses = []
	var signals: Dictionary = {}
	for module: Module in _modules:
		var part_id: String = module.part.instance_id
		if solution.dead_parts.has(part_id):
			continue
		var return_pin: Dictionary = solution.get_pin_state(part_id, module.return_pin)
		if return_pin["state"] == "floating" or return_pin.get("island") != solution.get_pin_state(
			part_id, module.supply_pin
		).get("island", return_pin.get("island")):
			continue
		var volts: float = solution.highest_v.get(module.supply_root, 0.0) - return_pin["voltage_v"]
		_check_supply(module, volts)
		if volts < module.part.component_data.get_sim_float("min_v", MIN_SUPPLY_V) - CircuitSolution.MIN_V_TOLERANCE_V:
			continue
		var spread: Dictionary = {}
		for root: String in module.signal_roots:
			spread.merge(_spread_signal(root, minf(volts, module.signal_v), solution))
		if not spread.is_empty():
			solution.signals_v[module.part.instance_id] = spread
			for root: String in spread:
				signals[root] = maxf(float(signals.get(root, 0.0)), spread[root])
	for limit: Limit in _limits:
		_check_limit(limit, maxf(float(solution.highest_v.get(limit.root, 0.0)), float(signals.get(limit.root, 0.0))))
	var warnings: Array[Dictionary] = []
	warnings.assign(_found.values())
	return warnings


func _check_supply(module: Module, volts: float) -> void:
	var data: ComponentData = module.part.component_data
	if not data.specs.has("vcc_min_v"):
		return
	if volts > float(data.specs["vcc_max_v"]) + OVER_TOLERANCE_V:
		_add_excess(OVERVOLTAGE, module.part, module.supply_pin, volts, data.specs["vcc_max_v"])
		_report(OVERVOLTAGE, module.part, module.supply_pin, volts,
			tr("%s needs %s (getting %.1fV): too much, it would be damaged") % [
				data.get_localized_name(), data.get_supply_range_text(), volts,
			])
	elif volts > MIN_SUPPLY_V and volts < float(data.specs["vcc_min_v"]) - UNDER_TOLERANCE_V:
		_report(UNDERVOLTAGE, module.part, module.supply_pin, volts,
			tr("%s needs %s (getting %.1fV)") % [
				data.get_localized_name(), data.get_supply_range_text(), volts,
			])


func _check_limit(limit: Limit, volts: float) -> void:
	var data: ComponentData = limit.part.component_data
	var is_supply: bool = limit.kind in [RAIL_OVERVOLTAGE, INPUT_OVERVOLTAGE]
	if volts > limit.max_v + (OVER_TOLERANCE_V if is_supply else SIGNAL_TOLERANCE_V):
		_add_excess(limit.kind, limit.part, limit.pin_id, volts, limit.max_v)
	match limit.kind:
		RAIL_OVERVOLTAGE, INPUT_OVERVOLTAGE:
			if volts > limit.max_v + OVER_TOLERANCE_V:
				_report(limit.kind, limit.part, limit.pin_id, volts, tr("%.1fV on the %s pin of %s: it takes %s at most") % [
					volts, limit.pin_id, data.get_localized_name(), ComponentData.format_volts(limit.max_v),
				])
		LOGIC_MISMATCH:
			if volts > limit.max_v + SIGNAL_TOLERANCE_V:
				_report(limit.kind, limit.part, limit.pin_id, volts, tr("%.1fV signal on %s %s pin %s — use a voltage divider") % [
					volts, ComponentData.format_volts(data.get_logic_v()), data.get_localized_name(), limit.pin_id,
				])
		SIGNAL_OVERVOLTAGE:
			if volts > limit.max_v + SIGNAL_TOLERANCE_V:
				_report(limit.kind, limit.part, limit.pin_id, volts, tr("%.1fV signal on %s pin %s: it takes %s at most") % [
					volts, data.get_localized_name(), limit.pin_id, ComponentData.format_volts(limit.max_v),
				])


func _add_excess(kind: String, part: ComponentInstance, pin_id: String, volts: float, max_v: float) -> void:
	excesses.append({
		"type": kind, "instance_id": part.instance_id, "pin_id": pin_id, "voltage_v": volts, "max_v": max_v,
	})


func _report(kind: String, part: ComponentInstance, pin_id: String, volts: float, message: String) -> void:
	var key: String = "%s %s %s" % [kind, part.instance_id, pin_id]
	if _found.has(key) and volts <= float(_found[key]["voltage_v"]):
		return
	_found[key] = {
		"type": kind, "severity": "warning", "instance_id": part.instance_id, "pin_id": pin_id, "voltage_v": volts,
		"message": message,
	}


## Node -> volts while a part holds `root` at `volts`, for that node and those behind resistors. Empty when something
## else holds it already. The simulator does not know this signal: the sketch gets the reading, not the pulses.
func _spread_signal(root: String, volts: float, solution: CircuitSolution) -> Dictionary:
	if solution.held_roots.has(root) or solution.drivers.has(root):
		return {}
	var edges: Array[Dictionary] = []
	var fixed_v: Dictionary = { root: volts }
	var open: Array[String] = [root]
	var seen: Dictionary = { root: true }
	while not open.is_empty():
		for edge: Dictionary in _resistors.get(open.pop_back(), []):
			if not edges.has(edge):
				edges.append(edge)
			for other: String in [edge["a"], edge["b"]]:
				if seen.has(other):
					continue
				seen[other] = true
				if solution.held_roots.has(other):
					fixed_v[other] = solution.highest_v.get(other, 0.0)
				else:
					open.append(other)
	var key: String = str(fixed_v)
	if not _solved.has(key):
		var node_v: Dictionary = CircuitSimulator.solve_dc(fixed_v, edges)
		for other: String in fixed_v:
			if other != root:
				node_v.erase(other)
		_solved[key] = node_v
	return _solved[key]
