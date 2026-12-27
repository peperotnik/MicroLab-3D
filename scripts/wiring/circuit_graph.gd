class_name CircuitGraph
extends RefCounted
## Computes electrical nets from placed ComponentInstances and WireInstances using Union-Find,
## tracks which wires belong to each net, and detects direct power <-> gnd short circuits.
## Wire ends in unsoldered perfboard pads are open, and so are the pins of parts mounted in them.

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


## [part pin key, board hole key, part ID, pin ID, board ID, hole ID] for every pin of a mounted part that
## touches metal. A breadboard clips it at once, a perfboard pad only once it is soldered.
static func get_mount_contacts(components: Array[ComponentInstance]) -> Array[PackedStringArray]:
	var hosts: Dictionary = {}
	for comp: ComponentInstance in components:
		if _comp_alive(comp) and comp.has_pin_grid():
			hosts[comp.instance_id] = comp
	var contacts: Array[PackedStringArray] = []
	for comp: ComponentInstance in components:
		if not _comp_alive(comp) or not comp.is_mounted():
			continue
		var mount: Dictionary = comp.get_mount()
		var host: ComponentInstance = hosts.get(mount["host_id"])
		if host == null:
			continue
		for pin_id: String in mount["holes"]:
			var hole_id: String = mount["holes"][pin_id]
			if host.has_pin_contact(hole_id):
				contacts.append(PackedStringArray([
					make_pin_key(comp.instance_id, pin_id), make_pin_key(host.instance_id, hole_id),
					comp.instance_id, pin_id, host.instance_id, hole_id,
				]))
	return contacts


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

	var mount_contacts: Array[PackedStringArray] = get_mount_contacts(components)
	if live_wires.is_empty() and mount_contacts.is_empty():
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

	for contact: PackedStringArray in mount_contacts:
		for i: int in range(2):
			var key: String = contact[i]
			if not pin_meta.has(key):
				pin_meta[key] = _make_pin_meta(live_comps[contact[2 + i * 2]], contact[3 + i * 2], "")
			_uf_add(uf_parent, key)
		_uf_union(uf_parent, contact[0], contact[1])

	# Group wires and active pins by their Union-Find root.
	# Only Union-Find groups touched by a live wire or a mounted part become active nets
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

	var active_roots: Dictionary = {}
	for root_var: Variant in group_wires:
		active_roots[root_var] = true
	for contact: PackedStringArray in mount_contacts:
		active_roots[_uf_find(uf_parent, contact[0])] = true

	var group_pins: Dictionary = {}
	for key_var: Variant in pin_meta.keys():
		var key: String = String(key_var)
		var root_key: String = _uf_find(uf_parent, key)
		if not active_roots.has(root_key):
			continue
		if not group_pins.has(root_key):
			group_pins[root_key] = []
		(group_pins[root_key] as Array).append(key)

	var roots: Array[String] = []
	for root_var: Variant in group_pins.keys():
		roots.append(String(root_var))
	roots.sort()

	# Batteries and bench supplies that are wired in a circle, as far as the wires alone tell it
	var supplies: Dictionary = {}
	for comp: ComponentInstance in live_comps.values():
		var supply: Dictionary = comp.get_behavior().get_supply()
		if not supply.is_empty():
			supplies[comp.instance_id] = supply
	var loop_roots: Dictionary = {} if supplies.is_empty() else _find_supply_loops(live_comps, supplies, uf_parent)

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

		var net_contacts := SupplyLoops.Contacts.new()
		for pk: String in pin_keys:
			var meta: Dictionary = (pin_meta[pk] as Dictionary).duplicate()
			pins.append(meta)
			var ptype: String = String(meta.get("pin_type", ""))
			net_contacts.add(meta["component_id"], meta["pin_id"], ptype, supplies.get(meta["component_id"], {}))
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

		var is_short: bool = net_contacts.is_short() or loop_roots.has(root_key)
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
				"message": tr(SHORT_CIRCUIT_WARNING_TEXT),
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


## Nodes of all sources that work against each other through nothing but wire. The boards count with their rails, as if they
## had USB power.
static func _find_supply_loops(live_comps: Dictionary, supplies: Dictionary, uf_parent: Dictionary) -> Dictionary:
	var ties: Array[PackedStringArray] = []
	var sources: Array[CircuitSource] = []
	var get_root: Callable = func(comp: ComponentInstance, pin_id: String) -> String:
		var key: String = make_pin_key(comp.instance_id, pin_id)
		return _uf_find(uf_parent, key) if uf_parent.has(key) else key
	for comp: ComponentInstance in live_comps.values():
		if supplies.has(comp.instance_id):
			var supply: Dictionary = supplies[comp.instance_id]
			var source: CircuitSource = CircuitSource.create(
				get_root.call(comp, supply["pos"]), get_root.call(comp, supply["neg"]), supply["volts"]
			)
			source.ohm = supply["ohm"]
			source.max_a = supply["max_a"]
			source.limit_a = supply.get("limit_a", 0.0)
			sources.append(source)
			continue
		var rails: Dictionary = comp.get_behavior().get_rails()
		var ground: String = ""
		for pin_id: String in rails:
			if rails[pin_id] <= 0.0:
				var root: String = get_root.call(comp, pin_id)
				if ground.is_empty():
					ground = root
				else:
					ties.append(PackedStringArray([root, ground]))
		for pin_id: String in rails:
			if rails[pin_id] > 0.0 and not ground.is_empty() and not comp.get_behavior().needs_external_power():
				sources.append(CircuitSource.create(get_root.call(comp, pin_id), ground, rails[pin_id]))
	return SupplyLoops.check(ties, sources)["nodes"]


static func _make_pin_meta(
	comp: ComponentInstance, pin_id: String, fallback_type: String
) -> Dictionary:
	var pin_type: String = fallback_type
	var comp_name: String = comp.instance_id
	if comp.component_data != null:
		comp_name = comp.component_data.get_localized_name()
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
