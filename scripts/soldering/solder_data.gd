class_name SolderData
extends RefCounted
## Solder on one perfboard: the soldered pads and the bridges between neighboring pads.
## A bridge only joins 4-way neighbors (one grid pitch apart, no diagonals), and both of its pads
## are always soldered. A bus is a set of pads joined by bridges. Everything is stored by pad ID, so snapshots are safe to keep in Undo.

## Half size of the area around a bridge's midpoint that picks the bridge instead of a pad.
const BRIDGE_PICK_HALF_LENGTH_MM: float = 0.45
const BRIDGE_PICK_HALF_WIDTH_MM: float = 0.7

## Set of soldered pad IDs (values are unused).
var soldered_pads: Dictionary = {}
## Order-independent key -> [pad, pad] in grid order.
var solder_bridges: Dictionary = {}

var _board: ComponentData


func _init(board_data: ComponentData) -> void:
	_board = board_data


func is_empty() -> bool:
	return soldered_pads.is_empty()


func is_pad_soldered(pad_id: String) -> bool:
	return soldered_pads.has(pad_id)


func has_bridge(pad_a: String, pad_b: String) -> bool:
	return solder_bridges.has(_bridge_key(pad_a, pad_b))


## True when the pads are direct neighbors along a row or a column.
func can_bridge(pad_a: String, pad_b: String) -> bool:
	var cell_a: Vector2i = _board.get_perfboard_pad_cell(pad_a)
	var cell_b: Vector2i = _board.get_perfboard_pad_cell(pad_b)
	if cell_a.x < 0 or cell_b.x < 0:
		return false
	var step: Vector2i = (cell_b - cell_a).abs()
	return step.x + step.y == 1


func solder_pad(pad_id: String) -> bool:
	if is_pad_soldered(pad_id) or _board.get_perfboard_pad_cell(pad_id).x < 0:
		return false
	soldered_pads[pad_id] = true
	return true


## Removes a pad's solder together with every bridge attached to it.
func desolder_pad(pad_id: String) -> bool:
	if not soldered_pads.erase(pad_id):
		return false
	for key: String in solder_bridges.keys():
		if (solder_bridges[key] as PackedStringArray).has(pad_id):
			solder_bridges.erase(key)
	return true


## Joins two neighboring pads, soldering either of them first when needed.
func add_bridge(pad_a: String, pad_b: String) -> bool:
	if not can_bridge(pad_a, pad_b) or has_bridge(pad_a, pad_b):
		return false
	solder_pad(pad_a)
	solder_pad(pad_b)
	solder_bridges[_bridge_key(pad_a, pad_b)] = _ordered(pad_a, pad_b)
	return true


## Removes only the bridge. Both pads stay soldered.
func remove_bridge(pad_a: String, pad_b: String) -> bool:
	return solder_bridges.erase(_bridge_key(pad_a, pad_b))


func clear() -> bool:
	if is_empty():
		return false
	soldered_pads.clear()
	solder_bridges.clear()
	return true


## Every pad from A to B, both included, when they lie on one row or one column. Empty for a diagonal,
## for a single pad and for unknown pads.
func get_line(pad_a: String, pad_b: String) -> PackedStringArray:
	var line := PackedStringArray()
	var cell: Vector2i = _board.get_perfboard_pad_cell(pad_a)
	var last: Vector2i = _board.get_perfboard_pad_cell(pad_b)
	if cell.x < 0 or last.x < 0 or (cell.x == last.x) == (cell.y == last.y):
		return line
	var step: Vector2i = (last - cell).sign()
	while cell != last:
		line.append(ComponentData.get_perfboard_pad_id(cell.x, cell.y))
		cell += step
	line.append(pad_b)
	return line


## Joins every neighboring pair of pads on the straight line from A to B, soldering pads when needed.
## Returns false when the line is not straight or was already complete.
func add_line(pad_a: String, pad_b: String) -> bool:
	var line: PackedStringArray = get_line(pad_a, pad_b)
	var changed: bool = false
	for i: int in range(1, line.size()):
		changed = add_bridge(line[i - 1], line[i]) or changed
	return changed


## All pads reachable from a soldered pad through bridges, itself included, in grid order.
func get_bus(pad_id: String) -> PackedStringArray:
	if not is_pad_soldered(pad_id):
		return PackedStringArray()
	var neighbors: Dictionary = {}
	for pair: PackedStringArray in solder_bridges.values():
		neighbors.get_or_add(pair[0], []).append(pair[1])
		neighbors.get_or_add(pair[1], []).append(pair[0])
	var found: Dictionary = { pad_id: true }
	var queue: Array[String] = [pad_id]
	while not queue.is_empty():
		for next: String in neighbors.get(queue.pop_back(), []):
			if not found.has(next):
				found[next] = true
				queue.append(next)
	var pads: Array = found.keys()
	pads.sort_custom(_is_before)
	return PackedStringArray(pads)


## Removes all pads and bridges of the bus that a pad belongs to.
func desolder_bus(pad_id: String) -> bool:
	var bus: PackedStringArray = get_bus(pad_id)
	for pad: String in bus:
		desolder_pad(pad)
	return not bus.is_empty()


## Soldered pads in grid order (A1, B1, ...).
func get_pads() -> PackedStringArray:
	var pads: Array = soldered_pads.keys()
	pads.sort_custom(_is_before)
	return PackedStringArray(pads)


## Bridges in grid order, each as a [pad, pad] PackedStringArray.
func get_bridges() -> Array[PackedStringArray]:
	var bridges: Array[PackedStringArray] = []
	bridges.assign(solder_bridges.values())
	bridges.sort_custom(func(a: PackedStringArray, b: PackedStringArray) -> bool:
		return _is_before(a[1], b[1]) if a[0] == b[0] else _is_before(a[0], b[0])
	)
	return bridges


## ID-only copy of the state. Equal states always give equal snapshots.
func get_snapshot() -> Dictionary:
	return { "soldered_pads": get_pads(), "solder_bridges": get_bridges() }


func apply_snapshot(snapshot: Dictionary) -> void:
	clear()
	for pad_id: String in snapshot.get("soldered_pads", []):
		solder_pad(pad_id)
	for pair: PackedStringArray in snapshot.get("solder_bridges", []):
		add_bridge(pair[0], pair[1])


## Bridge whose visible middle part contains an (x, z) point on the board in mm, or an empty array.
func find_bridge_at_mm(x_mm: float, z_mm: float) -> PackedStringArray:
	for pair: PackedStringArray in solder_bridges.values():
		var a_mm: Vector2 = get_pad_xz_mm(pair[0])
		var b_mm: Vector2 = get_pad_xz_mm(pair[1])
		var axis: Vector2 = (b_mm - a_mm).normalized()
		var offset: Vector2 = Vector2(x_mm, z_mm) - (a_mm + b_mm) * 0.5
		if (
			absf(offset.dot(axis)) <= BRIDGE_PICK_HALF_LENGTH_MM
			and absf(offset.cross(axis)) <= BRIDGE_PICK_HALF_WIDTH_MM
		):
			return pair
	return PackedStringArray()


## Pad center on the board in mm.
func get_pad_xz_mm(pad_id: String) -> Vector2:
	var pos_mm: Vector3 = _board.get_pin(pad_id)["pos_mm"] as Vector3
	return Vector2(pos_mm.x, pos_mm.z)


func _is_before(pad_a: String, pad_b: String) -> bool:
	var cell_a: Vector2i = _board.get_perfboard_pad_cell(pad_a)
	var cell_b: Vector2i = _board.get_perfboard_pad_cell(pad_b)
	return cell_a.x < cell_b.x if cell_a.y == cell_b.y else cell_a.y < cell_b.y


func _ordered(pad_a: String, pad_b: String) -> PackedStringArray:
	return (
		PackedStringArray([pad_a, pad_b]) if _is_before(pad_a, pad_b)
		else PackedStringArray([pad_b, pad_a])
	)


func _bridge_key(pad_a: String, pad_b: String) -> String:
	return "|".join(_ordered(pad_a, pad_b))
