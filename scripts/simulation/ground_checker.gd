class_name GroundChecker
extends RefCounted
## Finds circuits with supplies of their own that touch each other, but have no way back for the current: "No common GND".
##
## Everything that one supply or board holds together is a domain, and a wire from GND to GND makes one domain out of two.
## Two domains side by side on the bench are fine. They only need a common GND when something reaches into both: a pin that
## drives the transistor of the other circuit, a servo with a battery of its own, or a load from one to the other.
##
## The insides of the parts are edges between nodes. Current can come back between two domains when two separate ways lead
## through the edges that conduct (resistors, contacts, diodes and transistors that are on), or one from GND to GND. One checker
## belongs to one CircuitTopology.

const WARNING: String = "no_common_ground"
const TEXT: String = "No common GND"
const MAX_KEPT: int = 32


class Edge:
	extends RefCounted
	var a: String
	var b: String
	var part_id: String
	## Passes current both ways at any time.
	var is_linear: bool = false
	## Joins the control side of a part with its power side, so it only works with a common GND.
	var is_control: bool = false
	## Junction or transistor in the topology, or -1.
	var junction: int = -1
	var transistor: int = -1


var _topology: CircuitTopology
var _edges: Array[Edge] = []
## instance_id -> edges from the signal pins of a board to its GND. They count while the board has power.
var _board_edges: Dictionary = {}
var _names: Dictionary = {}
## State of the sources and junctions -> warnings, because a pin that blinks asks the same two questions all the time.
var _kept: Dictionary = {}


static func create(topology: CircuitTopology) -> GroundChecker:
	var checker := GroundChecker.new()
	checker._topology = topology
	for part: ComponentInstance in topology.components:
		if topology.removed_parts.has(part.instance_id):
			continue
		checker._names[part.instance_id] = part.component_data.get_localized_name()
		checker._add_part(part)
	for edge: Dictionary in topology.resistor_edges:
		checker._add(edge["a"], edge["b"], edge["part"], true)
	for i: int in range(topology.junctions.size()):
		var junction: Dictionary = topology.junctions[i]
		var edge: Edge = checker._add(junction["a"], junction["k"], junction["instance_id"])
		if edge != null:
			edge.junction = i
	for i: int in range(topology.transistors.size()):
		var transistor: Dictionary = topology.transistors[i]
		for ends: Array in [["b", "c"], ["a", "c"], ["a", "b"]]:
			var edge: Edge = checker._add(transistor[ends[0]], transistor[ends[1]], transistor["instance_id"])
			if edge != null:
				edge.is_control = true
				if ends == ["a", "c"]:
					edge.transistor = i
	for relay: Dictionary in topology.relays:
		checker._add(relay["com"], relay["no"], relay["instance_id"], true)
		checker._add(relay["com"], relay["nc"], relay["instance_id"], true)
	return checker


func _add_part(part: ComponentInstance) -> void:
	var data: ComponentData = part.component_data
	# A button that nobody presses is no missing wire
	for group: PackedStringArray in part.get_behavior().get_switch_pin_groups():
		for i: int in range(1, group.size()):
			_add(
				_topology.find_pin(part.instance_id, group[0]), _topology.find_pin(part.instance_id, group[i]),
				part.instance_id, true
			)
	if part.is_mcu_board():
		var ground: String = _topology.grounds.get(part.instance_id, "")
		var input_pin: String = data.get_external_power().get("pin", "")
		for pin: Dictionary in data.pins:
			var root: String = _topology.find_pin(part.instance_id, pin["id"])
			if (
				ground.is_empty() or root == ground or pin["id"] == input_pin
				or pin["type"] in [CircuitGraph.TYPE_POWER, CircuitGraph.TYPE_GND] or (_topology.pins[root] as Array).size() < 2
			):
				continue
			var edge: Edge = _make(root, ground, part.instance_id)
			edge.is_control = true
			(_board_edges.get_or_add(part.instance_id, []) as Array).append(edge)
	elif data.specs.has("vcc_min_v") and not data.get_return_pin().is_empty():
		var return_root: String = _topology.find_pin(part.instance_id, data.get_return_pin())
		for pin: Dictionary in data.pins:
			var edge: Edge = _add(_topology.find_pin(part.instance_id, pin["id"]), return_root, part.instance_id)
			if edge != null:
				edge.is_control = true


func _add(a: String, b: String, part_id: String, is_linear: bool = false) -> Edge:
	if a == b:
		return null
	var edge: Edge = _make(a, b, part_id)
	edge.is_linear = is_linear
	_edges.append(edge)
	return edge


static func _make(a: String, b: String, part_id: String) -> Edge:
	var edge := Edge.new()
	edge.a = a
	edge.b = b
	edge.part_id = part_id
	return edge


## One warning per pair of domains that meet without a way back: { "type", "severity", "instance_id": the part where they meet,
## "domains": [name, name], "message" }. `junctions` and `transistors` say which of them carry current now.
func check(
	sources: Array[CircuitSource], ties: Array[PackedStringArray], solution: CircuitSolution,
	junctions: PackedByteArray, transistors: PackedByteArray
) -> Array[Dictionary]:
	var key: PackedStringArray = [junctions.hex_encode(), transistors.hex_encode()]
	for source: CircuitSource in sources:
		key.append(source.pos)
		key.append(source.neg)
	key.append_array(solution.unpowered_boards.keys())
	var joined_key: String = " ".join(key)
	if not _kept.has(joined_key):
		if _kept.size() >= MAX_KEPT:
			_kept.clear()
		_kept[joined_key] = _find(sources, ties, solution, junctions, transistors)
	return _kept[joined_key]


func _find(
	sources: Array[CircuitSource], ties: Array[PackedStringArray], solution: CircuitSolution,
	junctions: PackedByteArray, transistors: PackedByteArray
) -> Array[Dictionary]:
	var warnings: Array[Dictionary] = []
	var domains := Groups.new()
	for tie: PackedStringArray in ties:
		domains.join(tie[0], tie[1])
	for source: CircuitSource in sources:
		domains.join(source.pos, source.neg)
	# Domain -> name of the board or battery in it. A board names it better than a battery
	var names: Dictionary = {}
	var grounds: Dictionary = {}
	for source: CircuitSource in sources:
		var root: String = domains.find(source.neg)
		grounds[source.neg] = true
		if not names.has(root) or _topology.grounds.has(source.part_id):
			names[root] = _names.get(source.part_id, source.part_id)
	if names.size() < 2:
		return warnings

	var edges: Array[Edge] = _edges.duplicate()
	for board_id: String in _board_edges:
		if solution.is_board_powered(board_id):
			edges.append_array(_board_edges[board_id])
	var returns: Groups = _find_returns(domains, edges, grounds, junctions, transistors)

	var at_node: Dictionary = {}
	for edge: Edge in edges:
		for node: String in [domains.find(edge.a), domains.find(edge.b)]:
			(at_node.get_or_add(node, []) as Array).append(edge)
	var seen_pairs: Dictionary = {}
	for start: String in names:
		for found: Array in _follow(start, names, domains, at_node):
			var other: String = found[0]
			var pair: Array = [start, other]
			pair.sort()
			if returns.find(start) == returns.find(other) or seen_pairs.has(pair):
				continue
			var meeting: Edge = _pick_meeting(found[1], start, other, domains, solution)
			if meeting == null:
				continue
			seen_pairs[pair] = true
			warnings.append({
				"type": WARNING, "severity": "warning", "instance_id": meeting.part_id, "domains": [names[start], names[other]],
				"message": tr("No common GND: %s and %s meet at %s, but no current can come back. Join their GND pins.") % [
					names[start], names[other], _names[meeting.part_id],
				],
			})
	return warnings


## Domains and nodes between which current can go and come back.
func _find_returns(
	domains: Groups, edges: Array[Edge], grounds: Dictionary, junctions: PackedByteArray, transistors: PackedByteArray
) -> Groups:
	var returns := Groups.new()
	var ways: Array[PackedStringArray] = []
	for edge: Edge in edges:
		if not (
			edge.is_linear or (edge.junction >= 0 and junctions[edge.junction] == 1)
			or (edge.transistor >= 0 and transistors[edge.transistor] == 1)
		):
			continue
		var a: String = domains.find(edge.a)
		var b: String = domains.find(edge.b)
		if a == b:
			continue
		if edge.is_linear and grounds.has(edge.a) and grounds.has(edge.b):
			returns.join(a, b)
		ways.append(PackedStringArray([a, b]))
	# A way whose ends stay connected without it is part of a loop
	for i: int in range(ways.size()):
		var rest := Groups.new()
		for j: int in range(ways.size()):
			if j != i:
				rest.join(ways[j][0], ways[j][1])
		if rest.find(ways[i][0]) == rest.find(ways[i][1]):
			returns.join(ways[i][0], ways[i][1])
	return returns


## [other domain, edges on the way] for every domain that can be reached from `start` without passing through a third one.
static func _follow(start: String, names: Dictionary, domains: Groups, at_node: Dictionary) -> Array[Array]:
	var found: Array[Array] = []
	var came_by: Dictionary = { start: null }
	var open: Array[String] = [start]
	while not open.is_empty():
		var node: String = open.pop_front()
		for edge: Edge in at_node.get(node, []):
			var a: String = domains.find(edge.a)
			var other: String = domains.find(edge.b) if a == node else a
			if came_by.has(other):
				continue
			came_by[other] = edge
			if not names.has(other):
				open.append(other)
				continue
			var way: Array[Edge] = []
			var at: String = other
			while came_by[at] != null:
				var step: Edge = came_by[at]
				way.append(step)
				at = domains.find(step.a) if domains.find(step.b) == at else domains.find(step.b)
			found.append([other, way])
	return found


## The part to name: the first one that has a control side. Batteries that only meet at a resistor or lamp are a row of batteries
## that is not finished, unless a board is one of the two.
func _pick_meeting(way: Array, start: String, other: String, domains: Groups, solution: CircuitSolution) -> Edge:
	for edge: Edge in way:
		if edge.is_control and not _board_edges.has(edge.part_id):
			return edge
	for board_id: String in _topology.grounds:
		var root: String = domains.find(_topology.grounds[board_id])
		if solution.is_board_powered(board_id) and root in [start, other] and _names.has(board_id):
			return way[0]
	return null


## Union-Find over names.
class Groups:
	extends RefCounted
	var _parent: Dictionary = {}

	func find(node: String) -> String:
		while _parent.has(node):
			node = _parent[node]
		return node

	func join(a: String, b: String) -> void:
		var root_a: String = find(a)
		var root_b: String = find(b)
		if root_a != root_b:
			_parent[root_b] = root_a
