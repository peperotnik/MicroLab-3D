class_name PinMounting
extends RefCounted
## Finds which holes the pins of a through-hole part go into, and the pose that follows from them.
## Everything here is a pure function of the two parts: the same holes always give the same pose, which
## keeps Undo, host moves and project files exact. Positions are in mm, X / Z pairs as Vector2.
##
## The holes of a real board are not all on one lattice. On the breadboard rows E and F are nominally
## three pitches (7.62 mm) apart for DIP parts, but its model draws them 6.47 mm apart, and the gaps
## between strips and rails are the same. So each pin takes the hole nearest to its nominal position, the
## part is centered between them, and the leads bend sideways by at most MAX_LEAD_BEND_MM.
##
## A header that is longer than a board has optional pins at its end. Those without a hole under them are cut
## off below their strip and make no contact.

## How far a part may be from its seat to snap into it. Just above half the diagonal of a grid cell.
const CAPTURE_MM: float = 1.9
const MAX_LEAD_BEND_MM: float = 0.65
## Leads end this far below a perfboard, clear of the solder fillets.
const PERFBOARD_PROTRUSION_MM: float = 2.2
## Leads reach this deep into a breadboard's clips.
const BREADBOARD_DEPTH_MM: float = 6.0


## Turns an X / Z offset by whole quarter turns around +Y, without rounding errors.
static func turn(offset_mm: Vector2, steps: int) -> Vector2:
	match posmod(steps, 4):
		1:
			return Vector2(offset_mm.y, -offset_mm.x)
		2:
			return -offset_mm
		3:
			return Vector2(-offset_mm.y, offset_mm.x)
	return offset_mm


## A bench position as X / Z relative to a board.
static func to_board_mm(host: ComponentInstance, world_mm: Vector3) -> Vector2:
	var local: Vector3 = (world_mm - host.get_position_mm()).rotated(
		Vector3.UP, -deg_to_rad(host.get_rotation_deg())
	)
	return Vector2(local.x, local.z)


static func get_hole_mm(host: ComponentInstance, hole_id: String) -> Vector2:
	var pos_mm: Vector3 = host.component_data.get_pin(hole_id)["pos_mm"]
	return Vector2(pos_mm.x, pos_mm.z)


## Lead length below the top of the board.
static func get_lead_depth_mm(board: ComponentData) -> float:
	if board.has_perfboard_grid():
		return board.dimensions_mm.y + PERFBOARD_PROTRUSION_MM
	return BREADBOARD_DEPTH_MM


## Where a part sits on the board for a given pin ID -> hole ID map: { "ok", "center_mm", "steps" }, with
## its origin relative to the board and its rotation in quarter turns. Not ok when the holes do not match
## the part's footprint. A header may leave pins out, see complete_entries().
static func fit(part: ComponentData, board: ComponentData, holes: Dictionary) -> Dictionary:
	var failed: Dictionary = { "ok": false }
	if not part.is_mountable() or not board.has_pin_grid() or holes.size() < 2:
		return failed
	if holes.size() != part.mount["footprint_mm"].size() and part.mount["leads"] != "header":
		return failed
	var used: Dictionary = {}
	for pin_id: Variant in holes:
		var hole: Variant = holes[pin_id]
		if (
			not (pin_id is String and part.is_mount_pin(pin_id)) or not (hole is String)
			or used.has(hole) or board.get_pin(hole).is_empty()
		):
			return failed
		used[hole] = true
	for steps: int in range(4):
		var low := Vector2.INF
		var high := -Vector2.INF
		for pin_id: String in holes:
			var hole_mm: Vector3 = board.get_pin(holes[pin_id])["pos_mm"]
			var center_mm: Vector2 = (
				Vector2(hole_mm.x, hole_mm.z) - turn(part.get_mount_offset_mm(pin_id), steps)
			)
			low = low.min(center_mm)
			high = high.max(center_mm)
		var bend_mm: Vector2 = (high - low) * 0.5
		if maxf(bend_mm.x, bend_mm.y) <= MAX_LEAD_BEND_MM:
			return { "ok": true, "center_mm": (low + high) * 0.5, "steps": steps }
	return failed


## Resting pose on the bench of a part in these holes: { "ok", "pos_mm", "rot_deg" }. A flipped board
## gives the same pose as an unflipped one.
static func get_pose(part: ComponentData, host: ComponentInstance, holes: Dictionary) -> Dictionary:
	var seat: Dictionary = fit(part, host.component_data, holes)
	if not bool(seat["ok"]):
		return seat
	var center_mm: Vector2 = seat["center_mm"]
	var offset_mm := Vector3(center_mm.x, get_seat_height_mm(part, host.component_data), center_mm.y)
	return {
		"ok": true,
		"pos_mm": host.get_position_mm() + offset_mm.rotated(
			Vector3.UP, deg_to_rad(host.get_rotation_deg())
		),
		"rot_deg": fposmod(host.get_rotation_deg() + 90.0 * int(seat["steps"]), 360.0),
	}


## Height of a seated part's origin above the bottom of the board.
static func get_seat_height_mm(part: ComponentData, board: ComponentData) -> float:
	return board.dimensions_mm.y + float(part.mount["standoff_mm"]) - part.get_mount_underside_mm()


## Hole ID -> instance_id of the mounted part in it.
static func get_occupied_holes(host: ComponentInstance, ignored: ComponentInstance = null) -> Dictionary:
	var occupied: Dictionary = {}
	for part: ComponentInstance in host.get_mounted_parts():
		if part != ignored:
			for hole_id: String in part.get_mount()["holes"].values():
				occupied[hole_id] = part.instance_id
	return occupied


## Looks for a seat for `comp`, whose origin is wanted at `pos_mm` with this rotation, on the boards in
## `components`. Returns { "over": false } away from all boards, otherwise
## { "over": true, "ok", "host", "pos_mm", "rot_deg", "holes", "reason" }. Without a seat `ok` is false,
## `reason` says why, and the pose is the wanted one at the height of the board.
static func find_seat(
	comp: ComponentInstance, pos_mm: Vector3, rot_deg: float, components: Array[ComponentInstance]
) -> Dictionary:
	var part: ComponentData = comp.component_data
	var rejected: Dictionary = { "over": false }
	if not part.is_mountable():
		return rejected
	for host: ComponentInstance in components:
		if host == comp or not host.has_pin_grid():
			continue
		var center_mm: Vector2 = to_board_mm(host, pos_mm)
		var steps: int = posmod(roundi((rot_deg - host.get_rotation_deg()) / 90.0), 4)
		if not _is_over(part, host.component_data, center_mm, steps):
			continue
		var reason: String = ""
		var holes: Dictionary = {}
		if host.is_board_flipped():
			reason = Loc.t("Flip the board back before mounting parts on it")
		else:
			holes = _find_holes(part, host.component_data, center_mm, steps)
			if holes.is_empty():
				reason = Loc.t("Every pin must sit on a hole of the board")
			else:
				var occupied: Dictionary = get_occupied_holes(host, comp)
				for hole_id: String in holes.values():
					if occupied.has(hole_id):
						reason = Loc.t("Hole %s is already occupied by %s") % [hole_id, occupied[hole_id]]
						break
		if reason.is_empty():
			var seat: Dictionary = get_pose(part, host, holes)
			seat.merge({ "over": true, "host": host, "holes": holes, "reason": "" })
			return seat
		if not bool(rejected["over"]):
			rejected = {
				"over": true, "ok": false, "host": host, "holes": {}, "reason": reason,
				"pos_mm": Vector3(
					pos_mm.x,
					host.get_position_mm().y + get_seat_height_mm(part, host.component_data),
					pos_mm.z
				),
				"rot_deg": rot_deg,
			}
	return rejected


## True when the part's origin or any of its pins is above the board.
static func _is_over(part: ComponentData, board: ComponentData, center_mm: Vector2, steps: int) -> bool:
	var size_mm := Vector2(board.dimensions_mm.x, board.dimensions_mm.z)
	var area := Rect2(size_mm * -0.5, size_mm)
	if area.has_point(center_mm):
		return true
	return part.mount["footprint_mm"].keys().any(func(pin_id: String) -> bool:
		return area.has_point(center_mm + turn(part.get_mount_offset_mm(pin_id), steps)))


## The holes nearest to the wanted position that fit the whole footprint, or {}. Occupied holes count
## too, so that a part never jumps to other holes than the ones it is held over.
static func _find_holes(
	part: ComponentData, board: ComponentData, center_mm: Vector2, steps: int
) -> Dictionary:
	var pin_ids: Array = part.mount["footprint_mm"].keys()
	var optional: PackedStringArray = part.mount["optional_pins"]
	var first_id: String = pin_ids.filter(func(pin_id: String) -> bool: return not optional.has(pin_id))[0]
	var first_offset_mm: Vector2 = turn(part.get_mount_offset_mm(first_id), steps)
	var best: Dictionary = {}
	var best_mm: float = CAPTURE_MM
	for candidate: Dictionary in board.pins:
		var hole_mm := Vector2(candidate["pos_mm"].x, candidate["pos_mm"].z)
		# The part itself may end up closer than its first pin, by as much as the leads bend
		if hole_mm.distance_to(center_mm + first_offset_mm) > CAPTURE_MM + MAX_LEAD_BEND_MM:
			continue
		var holes: Dictionary = {}
		for pin_id: String in pin_ids:
			var target_mm: Vector2 = (
				hole_mm + turn(part.get_mount_offset_mm(pin_id), steps) - first_offset_mm
			)
			var hole: String = board.find_grid_pin_at_mm(target_mm.x, target_mm.y)
			if not hole.is_empty() or not optional.has(pin_id):
				holes[pin_id] = hole
		var seat: Dictionary = fit(part, board, holes)
		if not bool(seat["ok"]) or int(seat["steps"]) != steps:
			continue
		var shift_mm: float = (seat["center_mm"] as Vector2).distance_to(center_mm)
		if shift_mm <= best_mm:
			best_mm = shift_mm
			best = holes
	return best


## Adds the holes of header pins that a project from an older version does not list, because the board had
## fewer pins then. A pin whose hole does not exist or is taken stays out, so that the project still loads.
## `parts` maps instance IDs to their ComponentData. Call it on entries that passed validate_entries().
static func complete_entries(entries: Array, parts: Dictionary) -> void:
	var occupied: Dictionary = {}
	for entry: Dictionary in entries:
		if entry.get("mount") != null:
			for hole: String in entry["mount"]["holes"].values():
				occupied["%s:%s" % [entry["mount"]["host_id"], hole]] = true
	for entry: Dictionary in entries:
		if entry.get("mount") == null:
			continue
		var part: ComponentData = parts[String(entry["instance_id"]).strip_edges()]
		var host_id: String = entry["mount"]["host_id"]
		var holes: Dictionary = entry["mount"]["holes"]
		if part.mount["leads"] != "header" or holes.size() == part.mount["footprint_mm"].size():
			continue
		var board: ComponentData = parts[host_id]
		var seat: Dictionary = fit(part, board, holes)
		for pin_id: String in part.mount["footprint_mm"]:
			if holes.has(pin_id):
				continue
			var at_mm: Vector2 = seat["center_mm"] + turn(part.get_mount_offset_mm(pin_id), int(seat["steps"]))
			var hole: String = board.find_grid_pin_at_mm(at_mm.x, at_mm.y)
			var key: String = "%s:%s" % [host_id, hole]
			if hole.is_empty() or occupied.has(key):
				continue
			holes[pin_id] = hole
			if bool(fit(part, board, holes)["ok"]):
				occupied[key] = true
			else:
				holes.erase(pin_id)


## Checks the "mount" fields of all entries of a project against each other. `parts` maps instance IDs to
## their ComponentData. Returns what is wrong, or "".
static func validate_entries(entries: Array, parts: Dictionary) -> String:
	var occupied: Dictionary = {}
	for entry: Dictionary in entries:
		var raw: Variant = entry.get("mount")
		if raw == null:
			continue
		var inst_id: String = String(entry["instance_id"]).strip_edges()
		if not (raw is Dictionary and raw.get("host_id") is String and raw.get("holes") is Dictionary):
			return "Component '%s' has an invalid 'mount'." % inst_id
		var host_id: String = raw["host_id"]
		if host_id == inst_id or not parts.has(host_id):
			return "Component '%s' is mounted on unknown board '%s'." % [inst_id, host_id]
		for hole: Variant in (raw["holes"] as Dictionary).values():
			var key: String = "%s:%s" % [host_id, hole]
			if occupied.has(key):
				return "Component '%s' is mounted in occupied hole '%s'." % [inst_id, hole]
			occupied[key] = true
		if parts[inst_id] == null or parts[host_id] == null:
			continue
		if not bool(fit(parts[inst_id], parts[host_id], raw["holes"])["ok"]):
			return "Component '%s' does not fit into its holes on '%s'." % [inst_id, host_id]
	return ""
