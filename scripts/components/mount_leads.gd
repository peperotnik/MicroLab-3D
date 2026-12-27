class_name MountLeads
extends MeshInstance3D
## The legs of a mounted part: from its body into the holes and, on a perfboard, out of the solder side.
## Legs whose hole is not straight below bend above the board. Parts with a pin header also show its
## plastic strip, also over optional pins without a hole, whose legs are cut off. One mesh in the part's own space
## and no colliders, so legs never block picking.

const WIRE_WIDTH_MM: float = 0.5
const HEADER_WIDTH_MM: float = 0.64
## Slightly less than the pitch, so that single header blocks stay visible.
const STRIP_WIDTH_MM: float = 2.45
const STRAIGHT_TOLERANCE_MM: float = 0.02

static var _metal: StandardMaterial3D
static var _plastic: StandardMaterial3D


## Rebuilds the legs for a part in these holes, given as pin ID -> hole ID.
func build(part: ComponentData, board: ComponentData, holes: Dictionary) -> void:
	var seat: Dictionary = PinMounting.fit(part, board, holes)
	var is_header: bool = part.mount["leads"] == "header"
	var standoff_mm: float = part.mount["standoff_mm"]
	var underside_mm: float = part.get_mount_underside_mm()
	var contact_mm: float = underside_mm - standoff_mm
	var bottom_mm: float = contact_mm - PinMounting.get_lead_depth_mm(board)
	var metal := SurfaceTool.new()
	metal.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plastic := SurfaceTool.new()
	plastic.begin(Mesh.PRIMITIVE_TRIANGLES)
	for pin: Dictionary in part.get_mount_pins():
		if not holes.has(pin["id"]):
			if part.mount["optional_pins"].has(pin["id"]):
				var at_mm: Vector2 = part.get_mount_offset_mm(pin["id"])
				_add_bar(
					plastic, Vector3(at_mm.x, underside_mm, at_mm.y), Vector3(at_mm.x, contact_mm, at_mm.y),
					Vector2.ONE * STRIP_WIDTH_MM
				)
			continue
		var hole_mm: Vector3 = board.get_pin(holes[pin["id"]])["pos_mm"]
		var leg_mm: Vector2 = PinMounting.turn(
			Vector2(hole_mm.x, hole_mm.z) - (seat["center_mm"] as Vector2), -int(seat["steps"])
		)
		var entry_mm := Vector3(leg_mm.x, contact_mm, leg_mm.y)
		var top_mm: Vector3 = pin["pos_mm"]
		var width_mm: float = WIRE_WIDTH_MM
		if is_header:
			width_mm = HEADER_WIDTH_MM
			top_mm = Vector3(leg_mm.x, underside_mm, leg_mm.y)
			_add_bar(
				plastic, top_mm, entry_mm, Vector2.ONE * STRIP_WIDTH_MM
			)
		if Vector2(top_mm.x, top_mm.z).distance_to(leg_mm) <= STRAIGHT_TOLERANCE_MM:
			entry_mm = top_mm
		else:
			_add_bar(metal, top_mm, entry_mm, Vector2.ONE * width_mm)
			# Half a leg higher, which fills the corner of the bend
			entry_mm.y += width_mm * 0.5
		_add_bar(metal, entry_mm, Vector3(leg_mm.x, bottom_mm, leg_mm.y), Vector2.ONE * width_mm)

	var legs := ArrayMesh.new()
	metal.set_material(PartMaterials.gold() if is_header else _get_metal())
	metal.commit(legs)
	if is_header:
		plastic.set_material(_get_plastic())
		plastic.commit(legs)
	mesh = legs


## A square bar between two points in mm.
static func _add_bar(tool: SurfaceTool, from_mm: Vector3, to_mm: Vector3, width_mm: Vector2) -> void:
	var length_mm: float = from_mm.distance_to(to_mm)
	if length_mm < STRAIGHT_TOLERANCE_MM:
		return
	var box := BoxMesh.new()
	box.size = Units.mm_v3(width_mm.x, length_mm, width_mm.y)
	tool.append_from(box, 0, Transform3D(
		Basis(Quaternion(Vector3.DOWN, (to_mm - from_mm).normalized())),
		Units.mm_vec((from_mm + to_mm) * 0.5)
	))


static func _get_metal() -> StandardMaterial3D:
	if _metal == null:
		_metal = StandardMaterial3D.new()
		_metal.albedo_color = Color(0.74, 0.73, 0.70)
		_metal.metallic = 0.8
		_metal.roughness = 0.35
	return _metal


static func _get_plastic() -> StandardMaterial3D:
	if _plastic == null:
		_plastic = StandardMaterial3D.new()
		_plastic.albedo_color = Color(0.03, 0.03, 0.035)
		_plastic.roughness = 0.8
	return _plastic
