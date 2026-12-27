class_name OverloadChecker
extends RefCounted
## Compares what flows through the parts of a solved circuit with the limits in ComponentData.specs, and hands the result to a
## ThermalModel. One checker belongs to one CircuitTopology.
##
## Too little is never a load: a module on 3.3 V instead of 5 V gets a hint from CompatibilityChecker and stays cold.

## Voltage may be this much above the limit of a supply pin before it does harm. Batteries are a little over at first, too.
const SUPPLY_MARGIN: float = 1.1
## Too much voltage does more harm than too much current: a ratio of voltages counts to this power.
const VOLTAGE_POWER: float = 3.0
## An electrolytic capacitor takes this much the wrong way round.
const REVERSE_V: float = 1.0
const MA_PER_A: float = 1000.0
const AMPERES_FROM_MA: float = 2000.0

var _topology: CircuitTopology
## instance_id -> ComponentInstance of everything with specs.
var _parts: Dictionary = {}


static func create(topology: CircuitTopology) -> OverloadChecker:
	var checker := OverloadChecker.new()
	checker._topology = topology
	for part: ComponentInstance in topology.components:
		if not part.component_data.specs.is_empty():
			checker._parts[part.instance_id] = part
	return checker


## `loads` comes from CircuitNetwork.get_loads() for these sources.
func measure(
	thermal: ThermalModel, loads: Dictionary, sources: Array[CircuitSource], capacitors_v: PackedFloat64Array
) -> void:
	thermal.clear_loads()
	_check_board_pins(thermal, sources, loads["sources_a"])
	for i: int in range(_topology.resistor_edges.size()):
		var edge: Dictionary = _topology.resistor_edges[i]
		_check(thermal, edge["part"], "max_power_mw", loads["resistors_w"][i] * MA_PER_A)
		# The voltage that would heat the winding of a motor as much without any PWM
		_check(thermal, edge["part"], "armature_max_v", sqrt(loads["resistors_w"][i] * float(edge["ohm"])))
	for i: int in range(_topology.junctions.size()):
		_check(thermal, _topology.junctions[i]["instance_id"], "max_current_ma", loads["junctions_a"][i] * MA_PER_A)
	for i: int in range(_topology.transistors.size()):
		_check_transistor(thermal, _topology.transistors[i]["instance_id"], loads["transistors"][i])
	for i: int in range(_topology.relays.size()):
		var relay_id: String = _topology.relays[i]["instance_id"]
		_check(thermal, relay_id, "coil_max_v", loads["coils_v"][i])
		_check(thermal, relay_id, "max_contact_a", loads["contacts_a"][i])
	for i: int in range(mini(_topology.capacitors.size(), capacitors_v.size())):
		_check_capacitor(thermal, _topology.capacitors[i]["instance_id"], capacitors_v[i])
	if _topology.compatibility != null:
		for excess: Dictionary in _topology.compatibility.excesses:
			_check_voltage(thermal, excess)


## What each pin of a board gives or takes, and all of them together.
func _check_board_pins(thermal: ThermalModel, sources: Array[CircuitSource], amperes: PackedFloat64Array) -> void:
	var totals_ma: Dictionary = {}
	for i: int in range(sources.size()):
		var source: CircuitSource = sources[i]
		if source.pin_id.is_empty() or not _parts.has(source.part_id):
			continue
		var milliamperes: float = amperes[i] * MA_PER_A
		totals_ma[source.part_id] = float(totals_ma.get(source.part_id, 0.0)) + milliamperes
		var specs: Dictionary = (_parts[source.part_id] as ComponentInstance).component_data.specs
		if specs.has("max_pin_ma"):
			var ratio: float = milliamperes / float(specs["max_pin_ma"])
			thermal.add_load(source.part_id, source.pin_id, ratio, "" if ratio <= 1.0 else (
				tr("%s through pin %s, it takes %d mA at most") % [_format_ma(milliamperes), source.pin_id, specs["max_pin_ma"]]
			))
	for part_id: String in totals_ma:
		var specs: Dictionary = (_parts[part_id] as ComponentInstance).component_data.specs
		if specs.has("max_total_ma"):
			var ratio: float = totals_ma[part_id] / float(specs["max_total_ma"])
			thermal.add_load(part_id, "", ratio, "" if ratio <= 1.0 else (
				tr("%s through all pins together, the board takes %d mA at most") % [
					_format_ma(totals_ma[part_id]), specs["max_total_ma"],
				]
			))


func _check_transistor(thermal: ThermalModel, part_id: String, state: Dictionary) -> void:
	_check(thermal, part_id, "max_collector_ma", absf(state["current_a"]) * MA_PER_A)
	_check(thermal, part_id, "max_drain_a", absf(state["current_a"]))
	_check(thermal, part_id, "max_power_mw", state["power_w"] * MA_PER_A)
	_check(thermal, part_id, "v_ceo_max_v", absf(state["drop_v"]))
	_check(thermal, part_id, "v_ds_max_v", absf(state["drop_v"]))


func _check_capacitor(thermal: ThermalModel, part_id: String, volts: float) -> void:
	if not _parts.has(part_id):
		return
	var specs: Dictionary = (_parts[part_id] as ComponentInstance).component_data.specs
	if specs.get("polarized", false) and volts < -REVERSE_V:
		thermal.add_load(part_id, "", 1.0 - volts, tr("%.1f V the wrong way round, POS and NEG are swapped") % -volts)
	_check(thermal, part_id, "v_max_v", absf(volts))


## Adds a load for the limit that this spec sets, if the part has it.
func _check(thermal: ThermalModel, part_id: String, spec: String, value: float) -> void:
	if not _parts.has(part_id):
		return
	var specs: Dictionary = (_parts[part_id] as ComponentInstance).component_data.specs
	if not specs.has(spec):
		return
	var limit: float = specs[spec]
	var ratio: float = value / limit
	# Voltage alone does not warm a part up. That of a coil does, because of its current
	if ratio <= 1.0 and spec in ["v_max_v", "v_ceo_max_v", "v_ds_max_v", "armature_max_v"]:
		return
	var reason: String = ""
	if ratio > 1.0:
		match spec:
			"max_power_mw":
				reason = tr("%.0f mW of heat, it takes %.0f mW at most") % [value, limit]
			"max_current_ma", "max_collector_ma":
				reason = tr("%s through it, it takes %.0f mA at most") % [_format_ma(value), limit]
			"max_drain_a", "max_contact_a":
				reason = tr("%.1f A through it, it takes %.0f A at most") % [value, limit]
			_:
				reason = tr("%.1f V across it, it takes %s at most") % [value, ComponentData.format_volts(limit)]
				ratio = pow(ratio, VOLTAGE_POWER)
	thermal.add_load(part_id, "", ratio, reason)


## Too much on a supply pin kills the module or board, and on a signal pin of a board only that pin.
func _check_voltage(thermal: ThermalModel, excess: Dictionary) -> void:
	var is_signal: bool = excess["type"] == CompatibilityChecker.LOGIC_MISMATCH
	var ratio: float = float(excess["voltage_v"]) / float(excess["max_v"])
	if excess["type"] == CompatibilityChecker.SIGNAL_OVERVOLTAGE or (not is_signal and ratio <= SUPPLY_MARGIN):
		return
	thermal.add_load(
		excess["instance_id"], excess["pin_id"] if is_signal else "", pow(ratio, VOLTAGE_POWER),
		tr("%.1f V on pin %s, it takes %s at most") % [
			excess["voltage_v"], excess["pin_id"], ComponentData.format_volts(excess["max_v"]),
		]
	)


## Short circuits are easier to read in amperes.
static func _format_ma(milliamperes: float) -> String:
	return "%.0f mA" % milliamperes if milliamperes < AMPERES_FROM_MA else "%.1f A" % (milliamperes / MA_PER_A)
