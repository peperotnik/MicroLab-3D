class_name PerfboardBehavior
extends PinGridBehavior
## A perfboard: solder joints and bridges, and a view of its underside. Edit the solder through
## WorkbenchInteraction so that it can be undone.

const PAD_OUTER_RADIUS_MM: float = 0.95
const PAD_HOLE_RADIUS_MM: float = 0.5
## Every flat layer has its own height above the face: board, printing and mounting rings (PartMesh.MARK_OFFSET_MM), drill holes, pads.
const HOLE_OFFSET_MM: float = 0.06
const PAD_OFFSET_MM: float = 0.08
## The dark bore reaches this far below its pad, so that no gap shows from the side.
const HOLE_OVERLAP_MM: float = 0.05
const MOUNT_HOLE_RADIUS_MM: float = 1.6
const MOUNT_HOLE_INSET_MM: float = 3.5
const MOUNT_RING_RADIUS_MM: float = 2.5
const LABEL_HEIGHT_MM: float = 1.25
const TITLE_HEIGHT_MM: float = 2.6
## From the outer pads to the middle of the labels.
const LABEL_GAP_MM: float = 2.3
const RING_SEGMENTS: int = 24
## Copper under a thin layer of gold.
const PLATING_COLOR := Color(0.90, 0.56, 0.22)
## Height of the lifted board's lower face above its resting pose while it is flipped.
const FLIP_LIFT_MM: float = 35.0
## Exact 180 degree turn about X.
const FLIP_BASIS := Basis(Vector3.RIGHT, Vector3.DOWN, Vector3.FORWARD)
const FLIP_SEC: float = 0.24

static var _pad_ring_mesh: ArrayMesh

## Call refresh_solder() after changing it.
var solder: SolderData = null
var solder_visuals: SolderVisuals = null

## Solder-side view. Temporary: never saved, and the part's own pose never changes.
var _flipped: bool = false
## Drawn state of the flip: 0.0 at rest, 1.0 solder side up. Follows _flipped.
var _progress: float = 0.0
var _tween: Tween = null


func setup(instance: ComponentInstance) -> void:
	super(instance)
	solder = SolderData.new(data)


## Double-sided board: FR4 plate, 4 plated mounting holes, one silkscreen mesh for both faces and one
## MultiMeshInstance3D of pad rings per face (constant draw calls however many pads there are).
func build_model(parent: Node3D) -> void:
	var dims: Vector3 = data.dimensions_mm
	var plate := BoxMesh.new()
	plate.size = Units.mm_vec(dims)
	plate.material = PartMaterials.solder_mask(data.blockout_color, 0.55)
	PartMesh.add_node(parent, "BodyMesh", plate).position = Units.mm_v3(0.0, dims.y * 0.5, 0.0)

	var ring_mesh: ArrayMesh = _get_pad_ring_mesh()
	parent.add_child(_build_pads("PadRingsTop", ring_mesh, false))
	parent.add_child(_build_pads("PadRingsBottom", ring_mesh, true))

	var hole_x_mm: float = dims.x * 0.5 - MOUNT_HOLE_INSET_MM
	var hole_z_mm: float = dims.z * 0.5 - MOUNT_HOLE_INSET_MM
	for i: int in range(4):
		PartMesh.add_piece(parent, data, "MountingHole_%d" % (i + 1), _draw_mounting_hole).position = Units.mm_v3(
			hole_x_mm if i % 2 == 1 else -hole_x_mm, 0.0, hole_z_mm if i >= 2 else -hole_z_mm
		)
	PartMesh.add_model(parent, data, _draw)


## Calls `draw` for each face with `mesh.at` set so that up is off the board, X stays and -Z is the rear edge
## of whoever looks at it. Gives it true for the solder side.
func _draw_on_faces(mesh: PartMesh, draw: Callable) -> void:
	mesh.at = Transform3D(Basis.IDENTITY, Vector3(0.0, data.dimensions_mm.y, 0.0))
	draw.call(false)
	mesh.at = Transform3D(FLIP_BASIS, Vector3.ZERO)
	draw.call(true)
	mesh.at = Transform3D.IDENTITY


## A plated ring around a dark bore, on both faces.
func _draw_mounting_hole(hole: PartMesh) -> void:
	_draw_on_faces(hole, func(_bottom: bool) -> void:
		hole.disc(PartMaterials.gold(), MOUNT_RING_RADIUS_MM, MOUNT_HOLE_RADIUS_MM, Vector3.ZERO, 40)
		hole.disc(PartMaterials.cavity(), MOUNT_HOLE_RADIUS_MM, 0.0, Vector3.ZERO, 40)
	)


## Silkscreen: the title, a border, and every column letter and row number on all four sides of the pads. It
## stays clear of the pads, so it never covers solder or a preview.
func _draw(_body: PartMesh, silk: PartMesh) -> void:
	var ink: Material = PartMaterials.silk()
	var dims: Vector3 = data.dimensions_mm
	var grid: Dictionary = data.perfboard_grid
	var pitch: float = grid["pitch_mm"]
	var span := Vector2(int(grid["cols"]) - 1, int(grid["rows"]) - 1) * pitch
	var first: Vector2 = data.get_perfboard_first_pad_mm()
	_draw_on_faces(silk, func(bottom: bool) -> void:
		# The solder side is seen from below, so its rows run the other way
		var side: float = -1.0 if bottom else 1.0
		var center := Vector3(first.x + span.x * 0.5, 0.0, (first.y + span.y * 0.5) * side)
		var half := Vector2(span.x * 0.5 + LABEL_GAP_MM, span.y * 0.5 + LABEL_GAP_MM)
		for col: int in int(grid["cols"]):
			var letter: String = ComponentData.get_perfboard_pad_id(col, 0).left(1)
			for edge: float in [-1.0, 1.0]:
				silk.text(ink, letter, LABEL_HEIGHT_MM, Vector3(first.x + col * pitch, 0.0, center.z + edge * half.y))
		for row: int in int(grid["rows"]):
			for edge: float in [-1.0, 1.0]:
				silk.text(
					ink, str(row + 1), LABEL_HEIGHT_MM,
					Vector3(center.x + edge * (half.x + 0.2), 0.0, (first.y + row * pitch) * side)
				)
		silk.frame(ink, (half + Vector2(1.7, 1.3)) * 2.0, center, 0.2)
		var title_z: float = (center.z + half.y + dims.z * 0.5) * 0.5 + 0.6
		silk.text(ink, "SOLDER SIDE" if bottom else data.name, TITLE_HEIGHT_MM, Vector3(0.0, 0.0, title_z))
		silk.text(ink, "FR-4  %.2f mm" % pitch, 1.4, Vector3(0.0, 0.0, -title_z))
	)


## The rings above are the pin visuals.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _build_pads(node_name: String, ring_mesh: Mesh, bottom: bool) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = ring_mesh
	multimesh.instance_count = data.pins.size()
	var facing: Basis = FLIP_BASIS if bottom else Basis.IDENTITY
	var y_mm: float = get_pad_height_mm(bottom)
	for i: int in range(data.pins.size()):
		var pos_mm: Vector3 = data.pins[i]["pos_mm"] as Vector3
		multimesh.set_instance_transform(
			i, Transform3D(facing, Units.mm_v3(pos_mm.x, y_mm, pos_mm.z))
		)
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Height of the pads of one side above the lower face of the board.
func get_pad_height_mm(bottom: bool) -> float:
	return -PAD_OFFSET_MM if bottom else data.dimensions_mm.y + PAD_OFFSET_MM


## One flat pad facing +Y, shared by all pads of all boards: surface 0 is the plated ring, surface 1 the dark
## drill hole a little below it.
static func _get_pad_ring_mesh() -> ArrayMesh:
	if _pad_ring_mesh != null:
		return _pad_ring_mesh
	var mesh := ArrayMesh.new()
	for spec: Array in [
		[PAD_HOLE_RADIUS_MM, PAD_OUTER_RADIUS_MM, PartMaterials.make(PLATING_COLOR, 0.55, 0.5), 0.0],
		[0.0, PAD_HOLE_RADIUS_MM + HOLE_OVERLAP_MM, PartMaterials.cavity(), HOLE_OFFSET_MM - PAD_OFFSET_MM],
	]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(spec[2])
		st.set_normal(Vector3.UP)
		for i: int in range(RING_SEGMENTS):
			var dir_a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / RING_SEGMENTS)
			var dir_b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / RING_SEGMENTS)
			var inner: float = Units.mm(spec[0])
			var outer: float = Units.mm(spec[1])
			# Clockwise seen from above, which is Godot's front face
			for vertex: Vector3 in [
				dir_a * outer, dir_a * inner, dir_b * outer,
				dir_b * outer, dir_a * inner, dir_b * inner,
			]:
				st.add_vertex(vertex + Vector3.UP * Units.mm(spec[3]))
		st.commit(mesh)
	_pad_ring_mesh = mesh
	return mesh


func is_flipped() -> bool:
	return _flipped


## Lifts the perfboard and turns its solder side up, or puts it back to rest. Only the visuals, body
## collider and pads move: get_position_mm() / get_rotation_deg() keep the resting bench pose.
## is_flipped() changes at once and the board turns over in FLIP_SEC, starting from
## wherever it is now. With `instant`, or without a display, it is there at once.
## Returns true when the state changed. Callers that own wires or probes must refresh them on
## board_pose_changed, see WorkbenchInteraction.
func set_flipped(flipped: bool, instant: bool = false) -> bool:
	var changed: bool = _flipped != flipped
	if not changed and not (instant and is_flip_animating()):
		return false
	_flipped = flipped
	if _tween != null:
		_tween.kill()
		_tween = null
	var target: float = 1.0 if flipped else 0.0
	if instant or not component.can_animate() or is_equal_approx(_progress, target):
		_set_flip_progress(target)
		return changed
	_tween = component.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(
		_set_flip_progress, _progress, target, FLIP_SEC * absf(target - _progress)
	)
	return true


func is_flip_animating() -> bool:
	return _tween != null and _tween.is_running()


func _set_flip_progress(progress: float) -> void:
	_progress = progress
	component.refresh_visual_pose()


## Board space (as in the component JSON) to instance space, in Godot units. In the middle of a flip
## the board rises a little extra, just enough to keep its lower edge off the bench.
func get_visual_pose() -> Transform3D:
	var thickness_mm: float = data.dimensions_mm.y
	if _progress <= 0.0:
		return Transform3D.IDENTITY
	if _progress >= 1.0:
		return Transform3D(
			FLIP_BASIS, Units.mm_v3(0.0, FLIP_LIFT_MM + thickness_mm, 0.0)
		)
	var angle: float = PI * _progress
	var extra_mm: float = maxf(data.dimensions_mm.z * 0.5 - FLIP_LIFT_MM / PI, 0.0)
	var center_mm := Vector3(
		0.0,
		thickness_mm * 0.5 + FLIP_LIFT_MM * _progress + extra_mm * sin(angle),
		0.0
	)
	var turn := Basis(Vector3.RIGHT, angle)
	return Transform3D(
		turn, Units.mm_vec(center_mm - turn * Vector3(0.0, thickness_mm * 0.5, 0.0))
	)


## The underside is visible while it faces up, so the outline has to clear it like every other side.
func get_outline_bottom_mm() -> float:
	return -ComponentFactory.OUTLINE_PADDING_MM * _progress


func get_lift_mm() -> float:
	return FLIP_LIFT_MM if _flipped else 0.0


## A pad is a plated through-hole, so it is reported on whichever face points up. During a flip it
## slides through the hole.
func pose_pin_mm(local_mm: Vector3) -> Vector3:
	if _progress <= 0.0:
		return local_mm
	local_mm.y *= 1.0 - _progress
	return Units.to_mm_v3(get_visual_pose() * Units.mm_vec(local_mm))


## Finds the solder bridge under a world-space ray. Bridges are only on the solder side, so nothing
## is found while the top side is up. Returns { "hit", "pads" ([pad, pad]), "distance" }.
func pick_solder_bridge(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	if not _flipped:
		return { "hit": false }
	var face: Dictionary = intersect_face(ray_origin_units, ray_dir)
	if not bool(face["hit"]):
		return face
	var board_mm: Vector3 = face["board_mm"]
	var pads: PackedStringArray = solder.find_bridge_at_mm(board_mm.x, board_mm.z)
	return { "hit": not pads.is_empty(), "pads": pads, "distance": face["distance"] }


## The declared internal_nets plus the solder bridges. A chain of bridges is several groups that share
## pads.
func get_joined_pin_groups() -> Array[PackedStringArray]:
	var groups: Array[PackedStringArray] = super()
	groups.append_array(solder.get_bridges())
	return groups


## Perfboard holes have no spring clips, so a wire only makes contact once the pad is soldered.
func has_pin_contact(pin_id: String) -> bool:
	return solder.is_pad_soldered(pin_id)


## Redraws the solder meshes. They are created the first time they are needed.
func refresh_solder() -> void:
	if solder_visuals != null or not solder.is_empty():
		_ensure_solder_visuals().refresh()


## Solder tool preview on the face that points up, see SolderVisuals.show_preview().
func show_solder_preview(from_pad: String, to_pad: String) -> void:
	_ensure_solder_visuals().show_preview(from_pad, to_pad, _flipped)


func clear_solder_preview() -> void:
	if solder_visuals != null:
		solder_visuals.clear_preview()


## Smoke over pads that were just soldered by hand.
func show_solder_smoke(pads: PackedStringArray) -> void:
	_ensure_solder_visuals().spawn_smoke(pads, _flipped)


func _ensure_solder_visuals() -> SolderVisuals:
	if solder_visuals == null:
		solder_visuals = SolderVisuals.create(data, solder)
		# VisualRoot carries the flip, so solder turns over with the board
		component.get_node("VisualRoot").add_child(solder_visuals)
	return solder_visuals


func get_readouts() -> Dictionary:
	var grid: Dictionary = data.perfboard_grid
	return {
		"PerfboardGridLabel": tr("%d × %d · %d pads · %.2f mm") % [
			grid["cols"], grid["rows"], data.pins.size(), grid["pitch_mm"],
		],
		"PerfboardSideLabel": tr("Bottom (Solder Side)") if _flipped else tr("Top (Component Side)"),
		"SolderedPadsLabel": str(solder.soldered_pads.size()),
		"SolderBridgesLabel": str(solder.solder_bridges.size()),
		"PerfboardPartsLabel": str(component.get_mounted_parts().size()),
	}


func get_snapshot() -> Dictionary:
	return solder.get_snapshot()


func apply_snapshot(snapshot: Dictionary) -> void:
	solder.apply_snapshot(snapshot)
	refresh_solder()


## Leaves out whichever field is empty.
func write_entry(entry: Dictionary) -> void:
	if solder.is_empty():
		return
	entry["solder_pads"] = Array(solder.get_pads())
	var bridges: Array = []
	for pair: PackedStringArray in solder.get_bridges():
		bridges.append(Array(pair))
	if not bridges.is_empty():
		entry["solder_bridges"] = bridges


func read_entry(entry: Dictionary) -> void:
	apply_snapshot(ProjectSerializer.parse_solder(entry))


## Returns what is wrong with an entry's solder fields, or "" when they are valid or absent. Pad IDs
## and neighbors can only be checked when the component is known (`part` is not null).
static func validate_entry(entry: Dictionary, part: ComponentData) -> String:
	for field: String in ["solder_pads", "solder_bridges"]:
		if not entry.has(field):
			continue
		if not (entry[field] is Array):
			return "has a '%s' that is not an array." % field
		if part != null and not part.has_perfboard_grid():
			return "has '%s' but is not a perfboard." % field

	for pad: Variant in entry.get("solder_pads", []):
		if not (pad is String):
			return "has a non-text pad in 'solder_pads'."
		if part != null and part.get_pin(pad).is_empty():
			return "has unknown pad '%s' in 'solder_pads'." % pad

	var rules: SolderData = SolderData.new(part) if part != null else null
	for pair: Variant in entry.get("solder_bridges", []):
		if not (pair is Array and pair.size() == 2 and pair[0] is String and pair[1] is String):
			return "has a 'solder_bridges' entry that is not a pair of pads."
		if rules != null and not rules.can_bridge(pair[0], pair[1]):
			return "has a solder bridge between '%s' and '%s', which are not neighboring pads." % pair
	return ""
