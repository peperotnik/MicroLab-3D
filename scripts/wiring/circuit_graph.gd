class_name CircuitGraph
extends RefCounted
## Computes electrical nets from placed ComponentInstances and WireInstances using Union-Find,
## tracks which wires belong to each net, and detects direct power <-> gnd short circuits.
## Wire ends in unsoldered perfboard pads are open.

const TYPE_POWER: String = "power"
const TYPE_GND: String = "gnd"
const SHORT_CIRCUIT_WARNING_TEXT: String = "⚠ SHORT CIRCUIT DETECTED: power ↔ gnd"

var _component_count: int = 0
var _wire_count: int = 0
var _nets: Array[Dictionary] = []
var _nets_by_id: Dictionary = {}
var _pin_to_net_id: Dictionary = {}
var _wire_to_net_id: Dictionary = {}
var _short_circuit_nets: Array[Dictionary] = []
var _short_circuit_wire_ids: PackedStringArray = PackedStringArray()
var _short_wire_set: Dictionary = {}
var _warnings: Array[Dictionary] = []


static func make_pin_key(component_id: String, pin_id: String) -> String:
	return "%s:%s" % [component_id, pin_id]


func clear() -> void:
	_component_count = 0
	_wire_count = 0
	_nets.clear()
	_nets_by_id.clear()
	_pin_to_net_id.clear()
	_wire_to_net_id.clear()
	_short_circuit_nets.clear()
	_short_circuit_wire_ids = PackedStringArray()
	_short_wire_set.clear()
	_warnings.clear()


## Recomputes all electrical nets and short-circuit diagnostics from placed components + wires.
## Only live (non-ghost, non-queued-for-deletion) components and wires whose endpoints are live
## are included in the netlist.
func rebuild(components: Array[ComponentInstance], wires: Array[WireInstance]) -> void:
	clear()

	var live_comps: Dictionary = {}
	for comp: ComponentInstance in components:
		if not _comp_alive(comp) or comp.is_ghost or comp.instance_id.is_empty():
			continue
		live_comps[comp.instance_id] = comp
	_component_count = live_comps.size()

	var live_wires: Array[WireInstance] = []
	for wire: WireInstance in wires:
		if not _wire_alive(wire):
			continue
		var d: WireData = wire.wire_data
		if not live_comps.has(d.component_a_id) or not live_comps.has(d.component_b_id):
			continue
		live_wires.append(wire)
	_wire_count = live_wires.size()

	if live_wires.is_empty():
		return

	# Union-Find across connected pin endpoints ("component_id:pin_id").
	# First union the pins joined inside each placed component (internal_nets such as breadboard
	# rails/columns, and perfboard solder bridges), then union all live external jumper wires.
	var uf_parent: Dictionary = {}
	var pin_meta: Dictionary = {}

	for comp_var: Variant in live_comps.values():
		var comp: ComponentInstance = comp_var as ComponentInstance
		for net_group: PackedStringArray in comp.get_joined_pin_groups():
			if net_group.size() < 2:
				continue
			var first_pid: String = net_group[0]
			var first_key: String = make_pin_key(comp.instance_id, first_pid)
			if not pin_meta.has(first_key):
				pin_meta[first_key] = _make_pin_meta(comp, first_pid, "")
			_uf_add(uf_parent, first_key)
			for i: int in range(1, net_group.size()):
				var pid: String = net_group[i]
				var key: String = make_pin_key(comp.instance_id, pid)
				if not pin_meta.has(key):
					pin_meta[key] = _make_pin_meta(comp, pid, "")
				_uf_add(uf_parent, key)
				_uf_union(uf_parent, first_key, key)

	# Wire ID -> keys of the ends that touch metal. An end in an unsoldered perfboard pad is open.
	var contacts: Dictionary = {}
	for wire: WireInstance in live_wires:
		var d: WireData = wire.wire_data
		var keys: PackedStringArray = wire.get_contact_keys()
		contacts[d.wire_id] = keys
		var comp_a: ComponentInstance = live_comps[d.component_a_id] as ComponentInstance
		var comp_b: ComponentInstance = live_comps[d.component_b_id] as ComponentInstance
		var key_a: String = make_pin_key(d.component_a_id, d.pin_a_id)
		var key_b: String = make_pin_key(d.component_b_id, d.pin_b_id)

		if keys.has(key_a) and not pin_meta.has(key_a):
			pin_meta[key_a] = _make_pin_meta(comp_a, d.pin_a_id, d.pin_a_type)
		if keys.has(key_b) and not pin_meta.has(key_b):
			pin_meta[key_b] = _make_pin_meta(comp_b, d.pin_b_id, d.pin_b_type)

		for key: String in keys:
			_uf_add(uf_parent, key)
		if keys.size() == 2:
			_uf_union(uf_parent, key_a, key_b)

	# Group wires and active pins by their Union-Find root.
	# Only Union-Find groups touched by at least one live wire become active nets
	# (unwired breadboard strips and solder bridges stay quiet until connected).
	var group_wires: Dictionary = {}
	for wire: WireInstance in live_wires:
		var d: WireData = wire.wire_data
		var keys: PackedStringArray = contacts[d.wire_id]
		if keys.is_empty():
			continue
		var root_key: String = _uf_find(uf_parent, keys[0])
		if not group_wires.has(root_key):
			group_wires[root_key] = []
		(group_wires[root_key] as Array).append(d.wire_id)

	var group_pins: Dictionary = {}
	for key_var: Variant in pin_meta.keys():
		var key: String = String(key_var)
		var root_key: String = _uf_find(uf_parent, key)
		if not group_wires.has(root_key):
			continue
		if not group_pins.has(root_key):
			group_pins[root_key] = []
		(group_pins[root_key] as Array).append(key)

	var roots: Array[String] = []
	for root_var: Variant in group_pins.keys():
		roots.append(String(root_var))
	roots.sort()

	var short_wires: Array[String] = []

	for idx: int in roots.size():
		var root_key: String = roots[idx]
		var net_id: String = "net_%d" % (idx + 1)

		var pin_keys: Array[String] = []
		for pk_var: Variant in (group_pins[root_key] as Array):
			pin_keys.append(String(pk_var))
		pin_keys.sort()

		var wire_ids: Array[String] = []
		if group_wires.has(root_key):
			for wid_var: Variant in (group_wires[root_key] as Array):
				wire_ids.append(String(wid_var))
		wire_ids.sort()

		var pins: Array[Dictionary] = []
		var type_set: Dictionary = {}
		var power_pins: Array[String] = []
		var gnd_pins: Array[String] = []
		var has_power: bool = false
		var has_gnd: bool = false

		for pk: String in pin_keys:
			var meta: Dictionary = (pin_meta[pk] as Dictionary).duplicate()
			pins.append(meta)
			var ptype: String = String(meta.get("pin_type", ""))
			if not ptype.is_empty():
				type_set[ptype] = true
			var label: String = "%s · %s" % [String(meta.get("component_name", "")), String(meta.get("pin_id", ""))]
			if ptype == TYPE_POWER:
				has_power = true
				power_pins.append(label)
			elif ptype == TYPE_GND:
				has_gnd = true
				gnd_pins.append(label)

		var pin_types: Array[String] = []
		for t_var: Variant in type_set.keys():
			pin_types.append(String(t_var))
		pin_types.sort()

		var is_short: bool = has_power and has_gnd
		var net: Dictionary = {
			"id": net_id,
			"pins": pins,
			"pin_keys": PackedStringArray(pin_keys),
			"wire_ids": PackedStringArray(wire_ids),
			"pin_types": PackedStringArray(pin_types),
			"has_power": has_power,
			"has_gnd": has_gnd,
			"is_short_circuit": is_short,
		}

		_nets.append(net)
		_nets_by_id[net_id] = net
		for pk: String in pin_keys:
			_pin_to_net_id[pk] = net_id
		for wid: String in wire_ids:
			_wire_to_net_id[wid] = net_id

		if is_short:
			_short_circuit_nets.append(net)
			for wid: String in wire_ids:
				if not _short_wire_set.has(wid):
					_short_wire_set[wid] = true
					short_wires.append(wid)
			_warnings.append({
				"type": "short_circuit",
				"severity": "error",
				"net_id": net_id,
				"wire_ids": PackedStringArray(wire_ids),
				"power_pins": PackedStringArray(power_pins),
				"gnd_pins": PackedStringArray(gnd_pins),
				"message": SHORT_CIRCUIT_WARNING_TEXT,
			})

	short_wires.sort()
	_short_circuit_wire_ids = PackedStringArray(short_wires)


func get_component_count() -> int:
	return _component_count


func get_wire_count() -> int:
	return _wire_count


func get_net_count() -> int:
	return _nets.size()


func get_nets() -> Array[Dictionary]:
	return _nets.duplicate()


func get_net(net_id: String) -> Dictionary:
	return _nets_by_id.get(net_id, {}) as Dictionary


func get_net_for_pin(component_id: String, pin_id: String) -> Dictionary:
	var key: String = make_pin_key(component_id, pin_id)
	var net_id: String = String(_pin_to_net_id.get(key, ""))
	if net_id.is_empty():
		return {}
	return get_net(net_id)


func get_net_for_wire(wire_id: String) -> Dictionary:
	var net_id: String = String(_wire_to_net_id.get(wire_id, ""))
	if net_id.is_empty():
		return {}
	return get_net(net_id)


func get_wire_ids_in_net(net_id: String) -> PackedStringArray:
	var net: Dictionary = get_net(net_id)
	if net.is_empty():
		return PackedStringArray()
	return net.get("wire_ids", PackedStringArray()) as PackedStringArray


func get_short_circuit_nets() -> Array[Dictionary]:
	return _short_circuit_nets.duplicate()


func get_short_circuit_wire_ids() -> PackedStringArray:
	return _short_circuit_wire_ids.duplicate()


func is_wire_shorted(wire_id: String) -> bool:
	return _short_wire_set.has(wire_id)


func has_short_circuit() -> bool:
	return not _short_circuit_nets.is_empty()


func get_warnings() -> Array[Dictionary]:
	return _warnings.duplicate()


func get_warning_count() -> int:
	return _warnings.size()


func get_summary() -> Dictionary:
	return {
		"components": _component_count,
		"wires": _wire_count,
		"nets": _nets.size(),
		"warnings": _warnings.size(),
		"short_circuits": _short_circuit_nets.size(),
		"short_wire_ids": _short_circuit_wire_ids.duplicate(),
	}


static func _make_pin_meta(
	comp: ComponentInstance, pin_id: String, fallback_type: String
) -> Dictionary:
	var pin_type: String = fallback_type
	var comp_name: String = comp.instance_id
	if comp.component_data != null:
		comp_name = comp.component_data.name
		var pin_dict: Dictionary = comp.component_data.get_pin(pin_id)
		if not pin_dict.is_empty():
			pin_type = String(pin_dict.get("type", fallback_type))
	return {
		"key": make_pin_key(comp.instance_id, pin_id),
		"component_id": comp.instance_id,
		"component_name": comp_name,
		"pin_id": pin_id,
		"pin_type": pin_type,
	}


static func _uf_add(parent: Dictionary, key: String) -> void:
	if not parent.has(key):
		parent[key] = key


static func _uf_find(parent: Dictionary, key: String) -> String:
	var cur: String = key
	while String(parent[cur]) != cur:
		cur = String(parent[cur])
	var walk: String = key
	while String(parent[walk]) != cur:
		var nxt: String = String(parent[walk])
		parent[walk] = cur
		walk = nxt
	return cur


static func _uf_union(parent: Dictionary, a: String, b: String) -> void:
	var ra: String = _uf_find(parent, a)
	var rb: String = _uf_find(parent, b)
	if ra == rb:
		return
	if ra < rb:
		parent[rb] = ra
	else:
		parent[ra] = rb


static func _comp_alive(comp: ComponentInstance) -> bool:
	return comp != null and is_instance_valid(comp) and not comp.is_queued_for_deletion()


static func _wire_alive(wire: WireInstance) -> bool:
	return (
		wire != null
		and is_instance_valid(wire)
		and not wire.is_queued_for_deletion()
		and wire.wire_data != null
	)
