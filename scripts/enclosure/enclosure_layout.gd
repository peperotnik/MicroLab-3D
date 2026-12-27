class_name EnclosureLayout
extends RefCounted
## Works out a printed box around a perfboard: which parts go into it, its size, where the standoffs are, and
## the openings in its walls. Only numbers in mm: no nodes, no meshes, no UI.
##
## Coordinates of the result: X and Z run along the axes of the perfboard, whatever its rotation on the
## bench. The origin is the middle of the underside of the box, so Y = 0 is the table that it stands on.
##
## The perfboard stands on standoffs, and mounted parts sit on it. Parts beside it that belong to the circuit
## stand on the inner floor. Bench equipment such as the lab power supply stays outside, wired or not.
##
## The size comes from those parts alone. Only then are the parts placed that are fixed to the lid or a wall, see
## PanelMount, so they never push out the wall that they hang on.

## Codes of `warnings`.
const NO_PERFBOARD: StringName = &"no_perfboard"
const HAS_BREADBOARD: StringName = &"has_breadboard"
const EXTRA_PERFBOARD: StringName = &"extra_perfboard"
const PART_TOO_FAR: StringName = &"part_too_far"
const CUTOUT_SKEWED: StringName = &"cutout_skewed"
const CUTOUT_EDGE: StringName = &"cutout_edge"
const CUTOUT_LID_LIP: StringName = &"cutout_lid_lip"
const CUTOUT_OVERLAP: StringName = &"cutout_overlap"
const CUTOUT_STANDOFF: StringName = &"cutout_standoff"
const PORT_TOO_DEEP: StringName = &"port_too_deep"
const PANEL_NO_ROOM: StringName = &"panel_no_room"
const PANEL_TOO_DEEP: StringName = &"panel_too_deep"
const CORNER_REDUCED: StringName = &"corner_reduced"

## A part without a wire belongs to the box when it is this close to the perfboard, edge to edge.
const NEAR_MM: float = 25.0
## A wired part that is farther away than this stays outside, so that the box never grows over the bench.
const MAX_WIRED_GAP_MM: float = 60.0
## A side opening needs a wall that faces the same way as the part, within this angle.
const MAX_SKEW_DEG: float = 5.0
## Material left between two openings, and between an opening and a corner.
const MIN_WEB_MM: float = 0.8
const MIN_EDGE_MM: float = 0.4
## An opening that would lose more than this share of its width or height is left out.
const MIN_KEPT_SHARE: float = 0.5
## A plug may not reach a port that is farther behind the inside of its wall.
const MAX_PORT_RECESS_MM: float = 6.0
const PORT_KINDS: PackedStringArray = ["usb", "power_jack"]
## Start of the keys of openings that the user added.
const MANUAL_KEY: String = "manual:"
## Positions are stored with single precision.
const TOLERANCE_MM: float = 0.001
## A free place in front of something in the box is worse than any other one.
const BLOCKED_SCORE: float = 1.0e9

## Side of a part or box -> its direction as X / Z.
const SIDES: Dictionary = {
	"front": Vector2(0.0, 1.0), "back": Vector2(0.0, -1.0), "left": Vector2(-1.0, 0.0), "right": Vector2(1.0, 0.0),
}

var params: EnclosureParams
## False when there is no box for this project. `warnings` says why, and everything else is empty.
var eligible: bool = false
## { "code": StringName, "message": translated String, "instance_ids": PackedStringArray }.
var warnings: Array[Dictionary] = []

var board_id: String = ""
## Rotation of the perfboard, and so of the box, on the bench.
var board_rotation_deg: float = 0.0
## Middle of the underside of the perfboard.
var board_pos_mm: Vector3 = Vector3.ZERO
## Space inside the box, and the box with floor, walls and lid.
var cavity_size_mm: Vector3 = Vector3.ZERO
var outer_size_mm: Vector3 = Vector3.ZERO
## The inside of the walls, measured from the middle of the perfboard, and the underside of the lid, measured from the
## underside of the box like all heights. The two sides are independent: the perfboard is not always in the middle.
var inner_min_x_mm: float = 0.0
var inner_max_x_mm: float = 0.0
var inner_min_z_mm: float = 0.0
var inner_max_z_mm: float = 0.0
var inner_max_y_mm: float = 0.0
## Size of the outer corners, 0.0 for sharp ones: the radius of a fillet, or of the arc that a chamfer touches in its
## middle. All corners of a box have the same middle, so the walls keep their thickness around them. It is smaller than
## EnclosureParams.corner_radius_mm where a part, the perfboard or a standoff would be in the way.
var corner_r_mm: float = 0.0
## Face -> how far it is moved out, and the lowest value that it can have before it runs into something. The first one is
## not below the second one, while the value in `params` can be.
var applied_expand_mm: Dictionary = {}
var least_expand_mm: Dictionary = {}
## Parts that stand in the box, apart from the perfboard: { "instance_id", "component_id", "pos_mm": Vector3 of the origin,
## "rot_deg" relative to the box, "on_board": bool }.
var parts: Array[Dictionary] = []
## Parts that are fixed to the inside of the lid or a wall: { "instance_id", "component_id", "face", "u_mm", "v_mm":
## where they fit, which may not be where the user put them, "rot_deg", "basis", "pos_mm": Vector3 of the origin,
## "depth_mm": how far they reach into the box, "free_mm": the space that is there }.
var panel_parts: Array[Dictionary] = []
## Every opening that a part asks for, also those that are not cut: { "key": "<instance ID>:<index>", "instance_id",
## "component_id", "name": of the component, "index", "kind", "face": of the box, or "" when the part is not parallel to
## it, "is_hidden": bool }.
## The keys only depend on the part, so they stay the same however the box changes. Those that a wall or the lid can have
## also have "shape", and "size_mm" as Vector2 along the face with the clearance included. The others have no "shape":
## openings that look into the box or are not parallel to it.
var auto_cutouts: Array[Dictionary] = []
## Openings in the walls and the lid, ready to be cut: inside of their face, clear of each other and of the lid's
## lip, and with the clearance included.
## { "face", "kind", "shape": "rect" or "circle", "pos_mm": Vector3 on the outside of the box, "size_mm": Vector2
## or "diameter_mm": float, "setback_mm": from the inside of the wall to the part, "instance_ids", "keys": of all
## openings that are in it }. Those of the user have the kind "manual" or "vent" and keys that start with MANUAL_KEY.
## `size_mm` runs along X (Z on the left and right), then along Y (Z on the lid), as in the component JSON.
var cutouts: Array[Dictionary] = []
## The same for the floor: screw holes and battery hatches.
var floor_cutouts: Array[Dictionary] = []
## X / Z of the standoffs. They reach from the floor to the underside of the perfboard.
var standoffs_mm: Array[Vector2] = []
## Everything in the box, see _get_bodies().
var _bodies: Array[Dictionary] = []


## Solves the box for a project in the form of ProjectSerializer.serialize_state() or a project file.
static func solve(
	project: Dictionary, registry: ComponentRegistry, box_params: EnclosureParams = null
) -> EnclosureLayout:
	var layout := EnclosureLayout.new()
	layout.params = box_params if box_params != null else EnclosureParams.new()
	layout._solve(project, registry)
	return layout


func has_warning(code: StringName) -> bool:
	return warnings.any(func(warning: Dictionary) -> bool: return warning["code"] == code)


## Height of the inner floor, of the underside of the perfboard, and of the underside of the lid.
func get_floor_y_mm() -> float:
	return params.floor_thickness_mm


func get_board_y_mm() -> float:
	return params.floor_thickness_mm + params.standoff_height_mm


func get_rim_y_mm() -> float:
	return outer_size_mm.y - params.lid_thickness_mm


## Corners of the inside of the walls, and of the outside and inside of the lip of the lid. 0.0 is a sharp one.
func get_inner_corner_r_mm() -> float:
	return maxf(corner_r_mm - params.wall_thickness_mm, 0.0)


func get_lip_corner_r_mm() -> float:
	return maxf(get_inner_corner_r_mm() - params.clearance_mm, 0.0)


func get_lip_inner_corner_r_mm() -> float:
	return maxf(get_lip_corner_r_mm() - EnclosureParams.LID_LIP_THICKNESS_MM, 0.0)


func _warn(code: StringName, message: String, instance_ids: PackedStringArray = []) -> void:
	warnings.append({ "code": code, "message": message, "instance_ids": instance_ids })


func _solve(project: Dictionary, registry: ComponentRegistry) -> void:
	var placed: Dictionary = _read_parts(project, registry)
	var boards: Array = []
	var breadboards: PackedStringArray = []
	for id: String in placed:
		var data: ComponentData = placed[id]["data"]
		if not data.breadboard_grid.is_empty():
			breadboards.append(id)
		elif data.has_perfboard_grid() and not data.mounting_holes.is_empty():
			boards.append(id)
	if not breadboards.is_empty():
		_warn(
			HAS_BREADBOARD,
			Loc.t("Enclosures are made for soldered circuits. Remove the breadboard and use a perfboard."), breadboards
		)
		return
	if boards.is_empty():
		_warn(NO_PERFBOARD, Loc.t("An enclosure needs a perfboard with mounting holes."))
		return
	eligible = true
	board_id = boards[0]
	if boards.size() > 1:
		_warn(
			EXTRA_PERFBOARD, Loc.t("Only one perfboard fits into an enclosure. It is built around %s.") % board_id,
			PackedStringArray(boards.slice(1))
		)
	board_rotation_deg = placed[board_id]["rot_deg"]

	var seated: Array[Dictionary] = _seat_parts(placed, boards, project.get("wires", []))
	var board: ComponentData = placed[board_id]["data"]
	_place_in_box(seated, board)
	_size_corners(_get_bodies(board, seated))
	var on_panels: Array[Dictionary] = _place_on_panels(placed, seated)
	_solve_cutouts(seated, on_panels)


## Instance ID -> { "data", "pos_mm", "rot_deg", "host_id", "holes", "panel": see PanelMount }. Entries of unknown parts and of
## bench equipment are left out.
static func _read_parts(project: Dictionary, registry: ComponentRegistry) -> Dictionary:
	var placed: Dictionary = {}
	for entry: Dictionary in project.get("components", []):
		var data: ComponentData = registry.get_component(String(entry.get("component_id", "")))
		if data == null or data.is_bench_equipment():
			continue
		var mount: Dictionary = entry["mount"] if entry.get("mount") is Dictionary else {}
		var panel: Dictionary = PanelMount.NONE
		if mount.is_empty() and data.is_panel_mountable():
			panel = PanelMount.from_variant(entry.get("panel_mount"))
		placed[String(entry["instance_id"])] = {
			"data": data, "pos_mm": ProjectSerializer.parse_pos_mm(entry.get("pos_mm"))["pos_mm"],
			"rot_deg": float(entry.get("rot_y_deg", 0.0)), "host_id": String(mount.get("host_id", "")),
			"holes": mount.get("holes", {}), "panel": panel,
		}
	return placed


# ---------------------------------------------------------------------------
# Parts and size
# ---------------------------------------------------------------------------
## The parts that go into the box: { "id", "data", "at_mm": X / Z relative to the perfboard, "y_mm": height of the
## origin in the box, "rot_deg" relative to the perfboard, "on_board" }.
func _seat_parts(placed: Dictionary, boards: Array, wires: Array) -> Array[Dictionary]:
	var board: Dictionary = placed[board_id]
	var board_size := Vector2(board["data"].dimensions_mm.x, board["data"].dimensions_mm.z)
	var board_area := Rect2(board_size * -0.5, board_size)
	var seated: Array[Dictionary] = []
	var outside: PackedStringArray = []
	var circuit: Dictionary = { board_id: true }
	for id: String in placed:
		var part: Dictionary = placed[id]
		if boards.has(id) or boards.has(part["host_id"]) and part["host_id"] != board_id:
			continue
		if part["panel"]["enabled"]:
			# It belongs to the circuit, but the box is not built around it
			circuit[id] = true
			continue
		if part["host_id"] != board_id:
			outside.append(id)
			continue
		# The holes decide the pose. The saved one is rounded
		var seat: Dictionary = PinMounting.fit(part["data"], board["data"], part["holes"])
		if not bool(seat["ok"]):
			outside.append(id)
			continue
		circuit[id] = true
		seated.append({
			"id": id, "data": part["data"], "at_mm": seat["center_mm"], "rot_deg": 90.0 * int(seat["steps"]),
			"y_mm": get_board_y_mm() + PinMounting.get_seat_height_mm(part["data"], board["data"]), "on_board": true,
		})
	_follow_wires(circuit, outside, wires)
	for id: String in outside:
		var part: Dictionary = placed[id]
		var offset_mm: Vector3 = part["pos_mm"] - board["pos_mm"]
		var item: Dictionary = {
			"id": id, "data": part["data"], "at_mm": _rotate(Vector2(offset_mm.x, offset_mm.z), -board_rotation_deg),
			"rot_deg": fposmod(float(part["rot_deg"]) - board_rotation_deg, 360.0), "y_mm": get_floor_y_mm(),
			"on_board": false,
		}
		var gap_mm: float = _get_gap_mm(_get_footprint(item), board_area)
		if gap_mm <= (MAX_WIRED_GAP_MM if circuit.has(id) else NEAR_MM):
			seated.append(item)
		elif circuit.has(id):
			_warn(
				PART_TOO_FAR,
				Loc.t("%s is wired to the perfboard but %d mm away from it. Move it within %d mm to put it into the enclosure.")
				% [id, ceili(gap_mm), int(MAX_WIRED_GAP_MM)], [id]
			)
	return seated


## Adds to `circuit` every part of `candidates` that wires join to it, directly or through other parts.
static func _follow_wires(circuit: Dictionary, candidates: PackedStringArray, wires: Array) -> void:
	var grows: bool = true
	while grows:
		grows = false
		for wire: Dictionary in wires:
			var ends: Array[String] = [String(wire["from_instance_id"]), String(wire["to_instance_id"])]
			for i: int in 2:
				if circuit.has(ends[i]) and not circuit.has(ends[1 - i]) and candidates.has(ends[1 - i]):
					circuit[ends[1 - i]] = true
					grows = true


func _place_in_box(seated: Array[Dictionary], board: ComponentData) -> void:
	var board_size := Vector2(board.dimensions_mm.x, board.dimensions_mm.z)
	var area := Rect2(board_size * -0.5, board_size)
	var top_mm: float = get_board_y_mm() + board.dimensions_mm.y
	for part: Dictionary in seated:
		area = area.merge(_get_footprint(part))
		top_mm = maxf(top_mm, float(part["y_mm"]) + (part["data"] as ComponentData).dimensions_mm.y)
	# No wall comes closer to the parts than the lowest padding
	var least_mm: float = EnclosureParams.RANGES_MM["padding_mm"][1]
	var least_wall_mm: float = minf(least_mm - params.padding_mm, 0.0)
	var left_mm: float = maxf(params.expand_left_mm, least_wall_mm)
	var right_mm: float = maxf(params.expand_right_mm, least_wall_mm)
	var back_mm: float = maxf(params.expand_back_mm, least_wall_mm)
	var front_mm: float = maxf(params.expand_front_mm, least_wall_mm)
	inner_min_x_mm = area.position.x - params.padding_mm - left_mm
	inner_max_x_mm = area.end.x + params.padding_mm + right_mm
	inner_min_z_mm = area.position.y - params.padding_mm - back_mm
	inner_max_z_mm = area.end.y + params.padding_mm + front_mm
	var inner: Vector2 = area.size + Vector2.ONE * params.padding_mm * 2.0 + Vector2(left_mm + right_mm, back_mm + front_mm)
	var middle: Vector2 = area.get_center() + Vector2(right_mm - left_mm, front_mm - back_mm) * 0.5

	# Walls that move outward do not lower the lid
	var gap_mm: float = params.padding_mm + minf(0.0, minf(minf(left_mm, right_mm), minf(back_mm, front_mm)))
	var least_rim_mm: float = _get_highest_side_opening_mm(seated) + _get_rim_margin_mm()
	var usual_mm: float = maxf(top_mm + _get_head_mm(params.padding_mm, gap_mm), least_rim_mm)
	var lowest_mm: float = maxf(top_mm + _get_head_mm(least_mm, gap_mm), least_rim_mm)
	inner_max_y_mm = maxf(usual_mm + params.expand_top_mm, lowest_mm)
	applied_expand_mm = {
		"left": left_mm, "right": right_mm, "back": back_mm, "front": front_mm, "top": maxf(params.expand_top_mm, lowest_mm - usual_mm),
	}
	for face: String in SIDES:
		least_expand_mm[face] = least_wall_mm
	least_expand_mm["top"] = lowest_mm - usual_mm
	cavity_size_mm = Vector3(inner.x, inner_max_y_mm - get_floor_y_mm(), inner.y)
	outer_size_mm = cavity_size_mm + Vector3(
		params.wall_thickness_mm * 2.0, params.floor_thickness_mm + params.lid_thickness_mm, params.wall_thickness_mm * 2.0
	)
	board_pos_mm = Vector3(-middle.x, get_board_y_mm(), -middle.y)
	for hole_mm: Vector2 in board.mounting_holes["positions_mm"]:
		standoffs_mm.append(hole_mm - middle)
	for part: Dictionary in seated:
		part["at_mm"] = (part["at_mm"] as Vector2) - middle
		var at_mm: Vector2 = part["at_mm"]
		parts.append({
			"instance_id": part["id"], "component_id": (part["data"] as ComponentData).id,
			"pos_mm": Vector3(at_mm.x, part["y_mm"], at_mm.y), "rot_deg": part["rot_deg"], "on_board": part["on_board"],
		})


## Makes the corners as large as asked for, or as large as fits around what is in the box.
func _size_corners(bodies: Array[Dictionary]) -> void:
	if params.corner_style == EnclosureParams.CORNER_SHARP:
		return
	# [area as X / Z, room to keep around it]. The lip of the lid goes around parts that reach up to it
	var solids: Array[Array] = []
	var lip_mm: float = params.clearance_mm + EnclosureParams.LID_LIP_THICKNESS_MM if params.has_lid_lip() else 0.0
	for body: Dictionary in bodies:
		var box: AABB = body["box"]
		var is_at_lip: bool = box.end.y > get_rim_y_mm() - params.lid_lip_height_mm + TOLERANCE_MM
		solids.append([PanelMount.flatten_box("top", box), maxf(lip_mm, MIN_EDGE_MM) if is_at_lip else MIN_EDGE_MM])
	for at_mm: Vector2 in standoffs_mm:
		solids.append([Rect2(at_mm, Vector2.ZERO), params.standoff_outer_d_mm * 0.5 + MIN_EDGE_MM])
	var inner_mm: float = INF
	for solid: Array in solids:
		for side: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
			var area: Rect2 = solid[0]
			var gap_mm := Vector2(cavity_size_mm.x, cavity_size_mm.z) * 0.5 - (area.get_center() * side + area.size * 0.5)
			inner_mm = minf(inner_mm, _get_largest_corner_mm(gap_mm, solid[1]))
	corner_r_mm = minf(params.corner_radius_mm, floorf(maxf(inner_mm, 0.0) * 100.0) / 100.0 + params.wall_thickness_mm)
	if corner_r_mm < params.corner_radius_mm - TOLERANCE_MM:
		_warn(
			CORNER_REDUCED, Loc.t("The corners are %.1f mm instead of %.1f mm to keep clear of what is in the enclosure.")
			% [corner_r_mm, params.corner_radius_mm]
		)


## The largest corner on the inside of the walls that stays `room_mm` away from a point which is `gap_mm` away from the
## two walls. A point nearer than that to one of them is only limited by the sum.
func _get_largest_corner_mm(gap_mm: Vector2, room_mm: float) -> float:
	if params.corner_style == EnclosureParams.CORNER_CHAMFER:
		return (gap_mm.x + gap_mm.y - room_mm * sqrt(2.0)) / (2.0 - sqrt(2.0))
	var spare: Vector2 = gap_mm - Vector2.ONE * room_mm
	return gap_mm.x + gap_mm.y - room_mm + sqrt(maxf(2.0 * spare.x * spare.y, 0.0))


## Space above the highest part. `gap_mm` is the smallest one between the parts and a wall.
func _get_head_mm(padding_mm: float, gap_mm: float) -> float:
	if params.has_lid_lip() and gap_mm < params.clearance_mm + EnclosureParams.LID_LIP_THICKNESS_MM:
		# The lip reaches over the parts at the walls
		return maxf(padding_mm, params.lid_lip_height_mm)
	return padding_mm


## Top edge of the highest opening in a wall. The lid is above it with its whole lip, so that a port is never
## covered: with the default padding, the lip would reach a few tenths of a mm into most USB openings.
func _get_highest_side_opening_mm(seated: Array[Dictionary]) -> float:
	var highest_mm: float = 0.0
	for part: Dictionary in seated:
		if _is_skewed(part["rot_deg"]):
			continue
		for source: Dictionary in (part["data"] as ComponentData).enclosure_cutouts:
			if SIDES.has(source["face"]):
				var height_mm: float = source["diameter_mm"] if source["shape"] == "circle" else source["size_mm"].y
				highest_mm = maxf(
					highest_mm, float(part["y_mm"]) + source["pos_mm"].y + height_mm * 0.5 + params.clearance_mm
				)
	return highest_mm


## What the lid needs of the top of a wall.
func _get_rim_margin_mm() -> float:
	return params.lid_lip_height_mm + params.clearance_mm if params.has_lid_lip() else MIN_EDGE_MM


static func _is_skewed(rot_deg: float) -> bool:
	return absf(rot_deg - roundi(rot_deg / 90.0) * 90.0) > MAX_SKEW_DEG


## Turns an X / Z offset around +Y, without rounding errors for whole quarter turns.
static func _rotate(offset_mm: Vector2, deg: float) -> Vector2:
	var steps: int = roundi(deg / 90.0)
	if is_equal_approx(deg, steps * 90.0):
		return PinMounting.turn(offset_mm, steps)
	return offset_mm.rotated(-deg_to_rad(deg))


## Size along X and Z of a rectangle that is turned around +Y.
static func _get_turned_size(size_mm: Vector2, deg: float) -> Vector2:
	return _rotate(size_mm, deg).abs().max(_rotate(size_mm * Vector2(1.0, -1.0), deg).abs())


static func _get_footprint(part: Dictionary) -> Rect2:
	var dims_mm: Vector3 = (part["data"] as ComponentData).dimensions_mm
	var size_mm: Vector2 = _get_turned_size(Vector2(dims_mm.x, dims_mm.z), part["rot_deg"])
	return Rect2((part["at_mm"] as Vector2) - size_mm * 0.5, size_mm)


## Distance between the edges of two areas, 0.0 when they touch.
static func _get_gap_mm(a: Rect2, b: Rect2) -> float:
	return (a.position - b.end).max(b.position - a.end).max(Vector2.ZERO).length()


# ---------------------------------------------------------------------------
# Parts on the lid and the walls
# ---------------------------------------------------------------------------
## A place on a face, given as in PanelMount, in the coordinates of the openings: X (Z on the left and right) by Y (Z on
## the lid).
func to_face_point(face: String, u_mm: float, v_mm: float) -> Vector2:
	if face == "top":
		return Vector2(u_mm + board_pos_mm.x, v_mm + board_pos_mm.z)
	return Vector2(u_mm + (board_pos_mm.z if absf(SIDES[face].x) > 0.5 else board_pos_mm.x), v_mm + get_floor_y_mm())


## The other way round: Vector2(u_mm, v_mm).
func to_panel_point(face: String, at_mm: Vector2) -> Vector2:
	return at_mm - to_face_point(face, 0.0, 0.0)


## A point of the inner surface of the lid or a wall, in the box.
func _to_inner_surface(face: String, at_mm: Vector2) -> Vector3:
	if face == "top":
		return Vector3(at_mm.x, get_rim_y_mm(), at_mm.y)
	var out: Vector2 = SIDES[face]
	if absf(out.x) > 0.5:
		return Vector3(out.x * cavity_size_mm.x * 0.5, at_mm.y, at_mm.x)
	return Vector3(at_mm.x, at_mm.y, out.y * cavity_size_mm.z * 0.5)


## The same point on the outside.
func to_outer_surface(face: String, at_mm: Vector2) -> Vector3:
	var out: Vector3 = PanelMount.NORMALS[face]
	return _to_inner_surface(face, at_mm) + out * _get_thickness_mm(face)



## Fixes parts to the finished box. Each one is moved into the part of its face that is free of corners, floor and lip.
## Returns them as { "id", "data", "pose": Transform3D in mm, "face" } for their openings.
func _place_on_panels(placed: Dictionary, seated: Array[Dictionary]) -> Array[Dictionary]:
	var bodies: Array[Dictionary] = _get_bodies(placed[board_id]["data"], seated)
	_bodies = bodies
	var on_panels: Array[Dictionary] = []
	for id: String in placed:
		var mount: Dictionary = placed[id]["panel"]
		if not mount["enabled"]:
			continue
		var data: ComponentData = placed[id]["data"]
		var face: String = mount["face"]
		var basis: Basis = PanelMount.get_basis(data.get_panel_cutout()["face"], face, mount["rot_deg"])
		var pose: Transform3D = _get_panel_pose(data, face, basis)
		var needed: Rect2 = _get_needed_area(data, face, pose)
		var place: Dictionary = _clamp_to_face(face, needed, to_face_point(face, mount["u_mm"], mount["v_mm"]))
		var at_mm: Vector2 = place["at_mm"]
		if not place["fits"]:
			var free: Vector2 = (place["safe"] as Rect2).size.max(Vector2.ZERO)
			_warn(
				PANEL_NO_ROOM,
				Loc.t("%s is too large for its side of the enclosure: it needs %.1f × %.1f mm, but only %.1f × %.1f mm are free.")
				% [id, needed.size.x, needed.size.y, free.x, free.y], [id]
			)
		pose.origin += _to_inner_surface(face, at_mm)
		var body: AABB = pose * PanelMount.get_body_mm(data)
		var space: Dictionary = _measure_space(face, body, bodies)
		if space["depth_mm"] > space["free_mm"] + TOLERANCE_MM:
			_warn(
				PANEL_TOO_DEEP, Loc.t("%s reaches %.1f mm into the enclosure, but only %.1f mm are free there.")
				% [id, space["depth_mm"], space["free_mm"]], [id]
			)
		bodies.append({ "id": id, "box": body })
		on_panels.append({ "id": id, "data": data, "pose": pose, "face": face })
		var uv_mm: Vector2 = to_panel_point(face, at_mm)
		panel_parts.append({
			"instance_id": id, "component_id": data.id, "face": face, "u_mm": uv_mm.x, "v_mm": uv_mm.y,
			"rot_deg": mount["rot_deg"], "basis": basis, "pos_mm": pose.origin, "depth_mm": space["depth_mm"],
			"free_mm": space["free_mm"], "area": Rect2(needed.position + at_mm, needed.size),
		})
		_limit_faces(face, (place["safe"] as Rect2).size - needed.size, space["free_mm"], space["depth_mm"])
	return on_panels


## A part on a face, relative to its place on the inner surface. One that fits through its opening, like the lens of an
## LED, goes into it up to the outer surface.
func _get_panel_pose(data: ComponentData, face: String, basis: Basis) -> Transform3D:
	var through_mm: float = minf(data.get_panel_cutout().get("through_mm", 0.0), _get_thickness_mm(face))
	return Transform3D(basis, (PanelMount.NORMALS[face] as Vector3) * through_mm - basis * PanelMount.get_anchor_mm(data))


func _get_thickness_mm(face: String) -> float:
	return params.lid_thickness_mm if face == "top" else params.wall_thickness_mm


## What has to fit on a face, relative to u / v: the body of a part and its openings.
func _get_needed_area(data: ComponentData, face: String, pose: Transform3D) -> Rect2:
	var needed: Rect2 = PanelMount.flatten_box(face, pose * PanelMount.get_body_mm(data))
	for index: int in data.enclosure_cutouts.size():
		var opening: Dictionary = _project_on_panel("", data, index, pose, face)
		if not opening.is_empty():
			needed = needed.merge(opening["area"])
	return needed


## The place nearest to u / v where a part fits on a face, as Vector2(u_mm, v_mm). With `step_mm` it is on that grid,
## unless the face has no room for it.
func find_panel_place(
	data: ComponentData, face: String, u_mm: float, v_mm: float, rot_deg: int, step_mm: float = 0.0
) -> Vector2:
	var basis: Basis = PanelMount.get_basis(data.get_panel_cutout()["face"], face, rot_deg)
	var needed: Rect2 = _get_needed_area(data, face, _get_panel_pose(data, face, basis))
	return to_panel_point(face, _clamp_to_face(face, needed, to_face_point(face, u_mm, v_mm), step_mm)["at_mm"])


## A free place for a part on a face, as near to the middle of the face as possible: { "ok": bool, "u_mm", "v_mm",
## "needed_mm": the room that it takes there }. It is clear of openings and other parts on that face, and where possible
## also of what is behind it in the box. `id` is the part itself, which is never in its own way.
func find_free_panel_place(id: String, data: ComponentData, face: String, rot_deg: int) -> Dictionary:
	var pose: Transform3D = _get_panel_pose(data, face, PanelMount.get_basis(data.get_panel_cutout()["face"], face, rot_deg))
	var needed: Rect2 = _get_needed_area(data, face, pose)
	var taken: Array[Rect2] = []
	for part: Dictionary in panel_parts:
		if part["face"] == face and part["instance_id"] != id:
			taken.append((part["area"] as Rect2).grow(MIN_WEB_MM))
	for cutout: Dictionary in cutouts:
		if cutout["face"] == face and Array(cutout["instance_ids"]) != [id]:
			taken.append((_get_cut_area(cutout)["area"] as Rect2).grow(MIN_WEB_MM))
	# Bodies that are nearer to the face than the part is deep
	var body: Rect2 = PanelMount.flatten_box(face, pose * PanelMount.get_body_mm(data))
	var inward: Vector3 = -(PanelMount.NORMALS[face] as Vector3)
	var depth_mm: float = inward.dot((pose * PanelMount.get_body_mm(data)).get_support(inward))
	var surface_mm: float = inward.dot(_to_inner_surface(face, Vector2.ZERO))
	var behind: Array[Rect2] = []
	for other: Dictionary in _bodies:
		var box: AABB = other["box"]
		if other["id"] != id and inward.dot(box.get_support(-inward)) - surface_mm < depth_mm - TOLERANCE_MM:
			behind.append(PanelMount.flatten_box(face, box).grow(-TOLERANCE_MM))

	var middle: Vector2 = get_safe_area(face).get_center()
	var best := Vector2.INF
	var best_score: float = INF
	for safe: Rect2 in get_safe_areas(face):
		var from: Vector2 = to_panel_point(face, safe.position - needed.position)
		var to: Vector2 = to_panel_point(face, safe.end - needed.end)
		for u: int in range(ceili(from.x - TOLERANCE_MM), floori(to.x + TOLERANCE_MM) + 1):
			for v: int in range(ceili(from.y - TOLERANCE_MM), floori(to.y + TOLERANCE_MM) + 1):
				var at_mm: Vector2 = to_face_point(face, u, v)
				var score: float = at_mm.distance_squared_to(middle)
				if score >= best_score or _is_taken(taken, Rect2(needed.position + at_mm, needed.size)):
					continue
				if _is_taken(behind, Rect2(body.position + at_mm, body.size)):
					score += BLOCKED_SCORE
				if score < best_score:
					best = Vector2(u, v)
					best_score = score
	return { "ok": best_score < INF, "u_mm": best.x, "v_mm": best.y, "needed_mm": needed.size }


static func _is_taken(taken: Array[Rect2], area: Rect2) -> bool:
	for other: Rect2 in taken:
		if other.intersects(area):
			return true
	return false



## A part on a face keeps that face, and those that end it, from moving in too far. `room` is what is left of the face
## beside the part.
func _limit_faces(face: String, room: Vector2, free_mm: float, depth_mm: float) -> void:
	var is_along_x: bool = face == "top" or absf(SIDES[face].y) > 0.5
	var limits: Dictionary = { face: free_mm - depth_mm }
	for other: String in (["left", "right"] if is_along_x else ["front", "back"]):
		limits[other] = room.x
	for other: String in (["front", "back"] if face == "top" else ["top"]):
		limits[other] = room.y
	if SIDES.has(face) and free_mm > absf(SIDES[face].dot(Vector2(cavity_size_mm.x, cavity_size_mm.z))) - TOLERANCE_MM:
		# Nothing but the other wall is behind it
		limits[SIDES.find_key(-SIDES[face])] = free_mm - depth_mm
	for limited: String in limits:
		least_expand_mm[limited] = maxf(least_expand_mm[limited], applied_expand_mm[limited] - maxf(limits[limited], 0.0))


## Moves a place on a face so that `needed`, relative to it, is inside of a safe area: { "at_mm": Vector2, "fits": bool,
## "safe": that area }. In the middle of a face that is too small.
func _clamp_to_face(face: String, needed: Rect2, wanted_mm: Vector2, step_mm: float = 0.0) -> Dictionary:
	var best: Dictionary = {}
	for safe: Rect2 in get_safe_areas(face):
		var lowest: Vector2 = safe.position - needed.position
		var highest: Vector2 = safe.end - needed.end
		var place: Dictionary = { "at_mm": wanted_mm, "fits": true, "safe": safe }
		for axis: int in 2:
			if lowest[axis] > highest[axis] + TOLERANCE_MM:
				place["fits"] = false
			if lowest[axis] > highest[axis]:
				place["at_mm"][axis] = (lowest[axis] + highest[axis]) * 0.5
				continue
			if step_mm > 0.0:
				# The first and the last step on the face, counted from u = 0 and v = 0
				var zero_mm: float = to_face_point(face, 0.0, 0.0)[axis]
				var first_mm: float = zero_mm + ceilf((lowest[axis] - zero_mm - TOLERANCE_MM) / step_mm) * step_mm
				var last_mm: float = zero_mm + floorf((highest[axis] - zero_mm + TOLERANCE_MM) / step_mm) * step_mm
				if first_mm <= last_mm:
					lowest[axis] = first_mm
					highest[axis] = last_mm
					place["at_mm"][axis] = zero_mm + snappedf(wanted_mm[axis] - zero_mm, step_mm)
			place["at_mm"][axis] = clampf(place["at_mm"][axis], lowest[axis], highest[axis])
		var is_nearer: bool = (
			best.is_empty() or wanted_mm.distance_squared_to(place["at_mm"]) < wanted_mm.distance_squared_to(best["at_mm"])
		)
		if best.is_empty() or place["fits"] and not best["fits"] or place["fits"] == best["fits"] and is_nearer:
			best = place
	return best


## The perfboard and the parts in the box as boxes in mm: { "id", "box": AABB }.
func _get_bodies(board: ComponentData, seated: Array[Dictionary]) -> Array[Dictionary]:
	var bodies: Array[Dictionary] = [{
		"id": board_id, "box": Transform3D(Basis.IDENTITY, board_pos_mm) * PanelMount.get_body_mm(board),
	}]
	for part: Dictionary in seated:
		var area: Rect2 = _get_footprint(part)
		bodies.append({
			"id": part["id"], "box": AABB(
				Vector3(area.position.x, part["y_mm"], area.position.y),
				Vector3(area.size.x, (part["data"] as ComponentData).dimensions_mm.y, area.size.y)
			),
		})
	return bodies


## { "depth_mm": how far a body reaches into the box from its face, "free_mm": how far it could, up to the other side of
## the box or the first body behind it }.
func _measure_space(face: String, body: AABB, bodies: Array[Dictionary]) -> Dictionary:
	var inward: Vector3 = -(PanelMount.NORMALS[face] as Vector3)
	var surface_mm: float = inward.dot(_to_inner_surface(face, Vector2.ZERO))
	var free_mm: float = cavity_size_mm.y if face == "top" else absf(inward.dot(cavity_size_mm))
	var area: Rect2 = PanelMount.flatten_box(face, body).grow(-TOLERANCE_MM)
	for other: Dictionary in bodies:
		var box: AABB = other["box"]
		if area.intersects(PanelMount.flatten_box(face, box)):
			free_mm = minf(free_mm, maxf(inward.dot(box.get_support(-inward)) - surface_mm, 0.0))
	return { "depth_mm": inward.dot(body.get_support(inward)) - surface_mm, "free_mm": free_mm }


# ---------------------------------------------------------------------------
# Openings
# ---------------------------------------------------------------------------
## Openings are handled as flat areas on their face: X (Z on the left and right) by Y (Z on lid and floor).
## A circle is the square around it.
func _solve_cutouts(seated: Array[Dictionary], on_panels: Array[Dictionary]) -> void:
	var by_face: Dictionary = {}
	var recesses: Dictionary = {}
	for part: Dictionary in seated + on_panels:
		var data: ComponentData = part["data"]
		for index: int in data.enclosure_cutouts.size():
			var source: Dictionary = data.enclosure_cutouts[index]
			var key: String = make_cutout_key(part["id"], index)
			var is_hidden: bool = params.hidden_cutout_keys.has(key)
			var entry: Dictionary = {
				"key": key, "instance_id": part["id"], "component_id": data.id, "name": data.name, "index": index,
				"kind": source.get("kind", ""), "face": _get_box_face(part, source["face"]), "is_hidden": is_hidden,
			}
			entry.merge(_get_cut_size(part, index, entry["face"]))
			auto_cutouts.append(entry)
			if is_hidden:
				continue
			var opening: Dictionary = (
				_project_on_panel(part["id"], data, index, part["pose"], part["face"]) if part.has("pose")
				else _project(part, source, key)
			)
			if opening.is_empty() or not _fit_into_face(opening):
				continue
			if opening["face"] == "bottom" and _hits_standoff(opening):
				continue
			_add_opening(by_face, opening)
			if PORT_KINDS.has(opening["kind"]) and SIDES.has(opening["face"]):
				var port: Array = [part["id"], opening["kind"]]
				recesses[port] = maxf(recesses.get(port, 0.0), opening["setback_mm"])
	var vents: Array[Dictionary] = []
	for cutout: Dictionary in params.manual_cutouts:
		var opening: Dictionary = _make_manual_opening(cutout)
		if not _fit_into_face(opening):
			continue
		if cutout["shape"] == EnclosureCutouts.VENT_GRID:
			vents.append({ "cutout": cutout, "opening": opening })
		else:
			_add_opening(by_face, opening)
	for face: String in by_face:
		_merge_overlaps(by_face[face])
		if corner_r_mm > 0.0:
			# Two openings beside a corner of the lid may have become one across it
			by_face[face] = (by_face[face] as Array).filter(_fit_into_face)
	# Last, so that slots make way for everything else instead of being joined to it
	for vent: Dictionary in vents:
		_add_vent(by_face, vent["cutout"], vent["opening"])
	for face: String in by_face:
		for opening: Dictionary in by_face[face]:
			(floor_cutouts if face == "bottom" else cutouts).append(_finish(opening))
	for port: Array in recesses:
		if recesses[port] > MAX_PORT_RECESS_MM + TOLERANCE_MM:
			_warn_deep_port(port[0], port[1], recesses[port])


static func make_cutout_key(instance_id: String, index: int) -> String:
	return "%s:%d" % [instance_id, index]


## The instance ID in a key of make_cutout_key().
static func get_cutout_owner(key: String) -> String:
	return key.substr(0, maxi(key.rfind(":"), 0))


## { "shape", "size_mm" } of an opening of a part, or {} when it is in no wall.
func _get_cut_size(part: Dictionary, index: int, face: String) -> Dictionary:
	var data: ComponentData = part["data"]
	var source: Dictionary = data.enclosure_cutouts[index]
	var is_circle: bool = source["shape"] == "circle"
	var size_mm: Vector2 = Vector2.ONE * float(source["diameter_mm"]) if is_circle else source["size_mm"]
	if part.has("pose"):
		var opening: Dictionary = _project_on_panel(part["id"], data, index, part["pose"], part["face"])
		if opening.is_empty():
			return {}
		size_mm = (opening["area"] as Rect2).size
	else:
		if face.is_empty():
			return {}
		if not is_circle and not SIDES.has(face):
			size_mm = _get_turned_size(size_mm, part["rot_deg"])
		size_mm += Vector2.ONE * params.clearance_mm * 2.0
	return { "shape": source["shape"], "size_mm": size_mm }


## An opening of `cutouts` as a flat area on its face, see _are_too_close().
static func _get_cut_area(cutout: Dictionary) -> Dictionary:
	var is_circle: bool = cutout["shape"] == "circle"
	var size_mm: Vector2 = Vector2.ONE * float(cutout["diameter_mm"]) if is_circle else cutout["size_mm"]
	return { "is_circle": is_circle, "area": Rect2(PanelMount.flatten(cutout["face"], cutout["pos_mm"]) - size_mm * 0.5, size_mm) }


## Why a new opening of the user cannot be cut exactly as it is, or "". It has to be inside of its face, clear of the
## corners and the lip of the lid, and clear of all other openings.
func check_manual_cutout(cutout: Dictionary) -> String:
	var face: String = cutout["face"]
	var size_mm: Vector2 = EnclosureCutouts.get_size_mm(cutout)
	var opening: Dictionary = {
		"is_circle": cutout["shape"] == EnclosureCutouts.CIRCLE,
		"area": Rect2(to_face_point(face, cutout["u_mm"], cutout["v_mm"]) - size_mm * 0.5, size_mm),
	}
	if not get_safe_area_for(face, opening["area"]).grow(TOLERANCE_MM).encloses(opening["area"]):
		if face == "top" and params.has_lid_lip():
			return Loc.t("The opening is too close to the edge of the lid or its lip.")
		return Loc.t("The opening is too close to an edge of the enclosure.")
	for other: Dictionary in cutouts:
		if other["face"] == face and _are_too_close(opening, _get_cut_area(other)):
			return Loc.t("The opening is too close to another one.")
	return ""


static func _add_opening(by_face: Dictionary, opening: Dictionary) -> void:
	if not by_face.has(opening["face"]):
		by_face[opening["face"]] = []
	by_face[opening["face"]].append(opening)


func _warn_deep_port(id: String, kind: String, recess_mm: float) -> void:
	var message: String = (
		Loc.t("The USB port of %s is %.1f mm behind the wall of the enclosure, so a plug may not reach it.") if kind == "usb"
		else Loc.t("The power jack of %s is %.1f mm behind the wall of the enclosure, so a plug may not reach it.")
	)
	_warn(PORT_TOO_DEEP, message % [id, recess_mm], [id])


## The side of the box that a side of a part looks at, or "" when the part is not parallel to the walls.
static func _get_box_face(part: Dictionary, part_face: String) -> String:
	if part.has("pose"):
		var out: Vector3 = (part["pose"] as Transform3D).basis * (PanelMount.NORMALS[part_face] as Vector3)
		return PanelMount.NORMALS.find_key(out)
	if not SIDES.has(part_face):
		return part_face
	if _is_skewed(part["rot_deg"]):
		return ""
	return SIDES.find_key(PinMounting.turn(SIDES[part_face], roundi(float(part["rot_deg"]) / 90.0)))


## An opening of a part that is fixed to `face`, or {} for one that looks elsewhere. `pose` is that of the part, in the
## box or relative to its place on the face.
func _project_on_panel(id: String, data: ComponentData, index: int, pose: Transform3D, face: String) -> Dictionary:
	var source: Dictionary = data.enclosure_cutouts[index]
	if source["face"] != data.get_panel_cutout()["face"]:
		return {}
	var is_circle: bool = source["shape"] == "circle"
	var size_mm: Vector2 = Vector2.ONE * float(source["diameter_mm"]) if is_circle else source["size_mm"]
	if not is_circle:
		# Along the axes of the part first, then along those of the box
		var out: Vector3 = PanelMount.NORMALS[source["face"]]
		var span := Vector3(size_mm.x, size_mm.y, 0.0)
		if absf(out.x) > 0.5:
			span = Vector3(0.0, size_mm.y, size_mm.x)
		elif absf(out.y) > 0.5:
			span = Vector3(size_mm.x, 0.0, size_mm.y)
		size_mm = PanelMount.flatten(face, pose.basis * span).abs()
	size_mm += Vector2.ONE * params.clearance_mm * 2.0
	var middle: Vector2 = PanelMount.flatten(face, pose * (source["pos_mm"] as Vector3))
	return {
		"face": face, "kind": source.get("kind", ""), "is_circle": is_circle, "area": Rect2(middle - size_mm * 0.5, size_mm),
		"setback_mm": 0.0, "instance_ids": PackedStringArray([id]), "names": PackedStringArray([id]),
		"keys": PackedStringArray([make_cutout_key(id, index)]),
	}


## An opening of the user, exactly as large as they want it.
func _make_manual_opening(cutout: Dictionary) -> Dictionary:
	var size_mm: Vector2 = EnclosureCutouts.get_size_mm(cutout)
	var middle: Vector2 = to_face_point(cutout["face"], cutout["u_mm"], cutout["v_mm"])
	return {
		"face": cutout["face"], "kind": "vent" if cutout["shape"] == EnclosureCutouts.VENT_GRID else "manual",
		"is_circle": cutout["shape"] == EnclosureCutouts.CIRCLE, "area": Rect2(middle - size_mm * 0.5, size_mm),
		"setback_mm": 0.0, "instance_ids": PackedStringArray(),
		"names": PackedStringArray([Loc.t("custom cutout \"%s\"") % cutout["id"]]),
		"keys": PackedStringArray([MANUAL_KEY + String(cutout["id"])]),
	}


## Adds the slots of a vent, without those that would run into another opening.
func _add_vent(by_face: Dictionary, cutout: Dictionary, grid: Dictionary) -> void:
	var others: Array = by_face.get(grid["face"], []).duplicate()
	var slots: Array[Rect2] = EnclosureCutouts.get_slots(cutout, grid["area"])
	var is_blocked: bool = false
	for slot: Rect2 in slots:
		var opening: Dictionary = grid.duplicate()
		opening["area"] = slot
		if others.any(_are_too_close.bind(opening)):
			is_blocked = true
		else:
			_add_opening(by_face, opening)
	if is_blocked:
		_warn(CUTOUT_OVERLAP, Loc.t("Slots of %s that run into another opening are left out.") % grid["names"][0])


## An opening of a part on the face of the box that it looks at, with the clearance added, or {}.
func _project(part: Dictionary, source: Dictionary, key: String) -> Dictionary:
	var rot_deg: float = part["rot_deg"]
	var source_mm: Vector3 = source["pos_mm"]
	var at_mm: Vector2 = (part["at_mm"] as Vector2) + _rotate(Vector2(source_mm.x, source_mm.z), rot_deg)
	var y_mm: float = float(part["y_mm"]) + source_mm.y
	var is_circle: bool = source["shape"] == "circle"
	var size_mm: Vector2 = Vector2.ONE * float(source["diameter_mm"]) if is_circle else source["size_mm"]
	var face: String = source["face"]
	var middle: Vector2
	var setback_mm: float
	if not SIDES.has(face):
		if not is_circle:
			size_mm = _get_turned_size(size_mm, rot_deg)
		middle = at_mm
		setback_mm = get_rim_y_mm() - y_mm if face == "top" else y_mm - get_floor_y_mm()
	else:
		if _is_skewed(rot_deg):
			_warn(
				CUTOUT_SKEWED, Loc.t("%s is not parallel to the enclosure, so its side opening is left out.") % part["id"],
				[part["id"]]
			)
			return {}
		face = _get_box_face(part, face)
		var out: Vector2 = SIDES[face]
		middle = Vector2(at_mm.y if absf(out.x) > 0.5 else at_mm.x, y_mm)
		setback_mm = absf(out.dot(Vector2(cavity_size_mm.x, cavity_size_mm.z))) * 0.5 - out.dot(at_mm)
	size_mm += Vector2.ONE * params.clearance_mm * 2.0
	return {
		"face": face, "kind": source.get("kind", ""), "is_circle": is_circle, "area": Rect2(middle - size_mm * 0.5, size_mm),
		"setback_mm": setback_mm, "instance_ids": PackedStringArray([part["id"]]), "names": PackedStringArray([part["id"]]),
		"keys": PackedStringArray([key]),
	}


## The part of a face that can be cut: inside of the corners, above the inner floor, and inside of the lip of the lid.
## Same coordinates as the openings: X (Z on the left and right) by Y (Z on lid and floor). On a lid without sharp corners
## its own corners are not free, see get_safe_areas().
func get_safe_area(face: String) -> Rect2:
	if not SIDES.has(face):
		var inset_mm: float = MIN_EDGE_MM
		if face == "top" and params.has_lid_lip():
			inset_mm = params.clearance_mm + EnclosureParams.LID_LIP_THICKNESS_MM
		var size_mm := Vector2(cavity_size_mm.x, cavity_size_mm.z)
		return Rect2(size_mm * -0.5, size_mm).grow(-inset_mm)
	var length_mm: float = (
		(cavity_size_mm.z if absf(SIDES[face].x) > 0.5 else cavity_size_mm.x) - (MIN_EDGE_MM + corner_r_mm) * 2.0
	)
	var from_mm: float = get_floor_y_mm()
	var to_mm: float = get_rim_y_mm() - _get_rim_margin_mm()
	return Rect2(-length_mm * 0.5, from_mm, length_mm, to_mm - from_mm)


## The same as areas that are free all over. An opening has to be inside of one of them. On a lid with chamfers or
## fillets there are two, across each other, which leave out a square of corner_r_mm in every corner.
func get_safe_areas(face: String) -> Array[Rect2]:
	var area: Rect2 = get_safe_area(face)
	if face != "top" or corner_r_mm <= 0.0:
		return [area]
	return [
		area.grow_individual(-corner_r_mm, 0.0, -corner_r_mm, 0.0), area.grow_individual(0.0, -corner_r_mm, 0.0, -corner_r_mm),
	]


## The one of get_safe_areas() that has the most of an opening.
func get_safe_area_for(face: String, opening: Rect2) -> Rect2:
	var areas: Array[Rect2] = get_safe_areas(face)
	var best: Rect2 = areas[0]
	for area: Rect2 in areas:
		if area.intersection(opening).get_area() > best.intersection(opening).get_area() + TOLERANCE_MM * TOLERANCE_MM:
			best = area
	return best


## Cuts an opening back to the safe part of its face. False when too little of it would be left.
func _fit_into_face(opening: Dictionary) -> bool:
	var face: String = opening["face"]
	var area: Rect2 = opening["area"]
	var safe: Rect2 = get_safe_area_for(face, area)
	if safe.grow(TOLERANCE_MM).encloses(area):
		return true
	var fitted: Rect2 = safe.intersection(area)
	if opening["is_circle"]:
		# A smaller circle around the same middle
		var middle: Vector2 = area.get_center()
		var room: Vector2 = (middle - safe.position).min(safe.end - middle)
		var radius_mm: float = maxf(minf(room.x, room.y), 0.0)
		fitted = Rect2(middle - Vector2.ONE * radius_mm, Vector2.ONE * radius_mm * 2.0)
	var kept: bool = fitted.size.x >= area.size.x * MIN_KEPT_SHARE and fitted.size.y >= area.size.y * MIN_KEPT_SHARE
	var at_lip: bool = face == "top" and params.has_lid_lip()
	var message: String
	if at_lip:
		message = (
			Loc.t("An opening of %s runs into the lip of the lid and was made smaller.") if kept
			else Loc.t("An opening of %s runs into the lip of the lid and is left out.")
		)
	else:
		message = (
			Loc.t("An opening of %s is too close to an edge of the enclosure and was made smaller.") if kept
			else Loc.t("An opening of %s is too close to an edge of the enclosure and is left out.")
		)
	_warn(CUTOUT_LID_LIP if at_lip else CUTOUT_EDGE, message % opening["names"][0], opening["instance_ids"])
	opening["area"] = fitted
	return kept


func _hits_standoff(opening: Dictionary) -> bool:
	var radius := Vector2.ONE * params.standoff_outer_d_mm * 0.5
	for at_mm: Vector2 in standoffs_mm:
		if _are_too_close(opening, { "is_circle": true, "area": Rect2(at_mm - radius, radius * 2.0) }):
			_warn(
				CUTOUT_STANDOFF, Loc.t("A floor opening of %s is below a standoff and is left out.") % opening["instance_ids"][0],
				opening["instance_ids"]
			)
			return true
	return false


## True when less than MIN_WEB_MM of material is between two openings of a face.
static func _are_too_close(a: Dictionary, b: Dictionary) -> bool:
	var area_a: Rect2 = a["area"]
	var area_b: Rect2 = b["area"]
	var gap_mm: float = _get_gap_mm(area_a, area_b)
	if a["is_circle"] and b["is_circle"]:
		gap_mm = area_a.get_center().distance_to(area_b.get_center()) - (area_a.size.x + area_b.size.x) * 0.5
	elif a["is_circle"] or b["is_circle"]:
		var circle: Rect2 = area_a if a["is_circle"] else area_b
		var rect: Rect2 = area_b if a["is_circle"] else area_a
		gap_mm = _get_gap_mm(Rect2(circle.get_center(), Vector2.ZERO), rect) - circle.size.x * 0.5
	return gap_mm < MIN_WEB_MM - TOLERANCE_MM


## Joins openings that overlap into one rectangle, until none do. Both were inside of the safe area, so the result
## is too. Two ports of one board that share an opening, as on the ESP32-S3, are no reason for a warning.
func _merge_overlaps(openings: Array) -> void:
	var i: int = 0
	while i < openings.size():
		var first: Dictionary = openings[i]
		var other: int = -1
		for j: int in range(i + 1, openings.size()):
			if _are_too_close(first, openings[j]):
				other = j
				break
		if other < 0:
			i += 1
			continue
		var second: Dictionary = openings.pop_at(other)
		if first["names"] != second["names"] or first["kind"] != second["kind"]:
			_warn(
				CUTOUT_OVERLAP, Loc.t("Openings of %s and %s overlap and were joined into one.")
				% [first["names"][0], second["names"][0]], first["instance_ids"] + second["instance_ids"]
			)
		first["area"] = (first["area"] as Rect2).merge(second["area"])
		first["is_circle"] = false
		first["setback_mm"] = maxf(first["setback_mm"], second["setback_mm"])
		for list: String in ["instance_ids", "names", "keys"]:
			for entry: String in second[list]:
				if not first[list].has(entry):
					# A new list: warnings keep the old one
					first[list] = first[list] + PackedStringArray([entry])
		# The larger opening may now reach one that was checked before
		i = 0


func _finish(opening: Dictionary) -> Dictionary:
	var face: String = opening["face"]
	var area: Rect2 = opening["area"]
	var middle: Vector2 = area.get_center()
	var pos_mm := Vector3(middle.x, outer_size_mm.y if face == "top" else 0.0, middle.y)
	if SIDES.has(face):
		var out: Vector2 = SIDES[face]
		pos_mm = Vector3(out.x * outer_size_mm.x * 0.5, middle.y, out.y * outer_size_mm.z * 0.5)
		if absf(out.x) > 0.5:
			pos_mm.z = middle.x
		else:
			pos_mm.x = middle.x
	var cutout: Dictionary = {
		"face": face, "kind": opening["kind"], "shape": "circle" if opening["is_circle"] else "rect", "pos_mm": pos_mm,
		"setback_mm": opening["setback_mm"], "instance_ids": opening["instance_ids"], "keys": opening["keys"],
	}
	if opening["is_circle"]:
		cutout["diameter_mm"] = area.size.x
	else:
		cutout["size_mm"] = area.size
	return cutout
