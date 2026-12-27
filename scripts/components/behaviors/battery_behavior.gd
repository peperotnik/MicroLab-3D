class_name BatteryBehavior
extends PowerSourceBehavior
## A block battery on its side. In the circuit it is a supply like any other; only the look differs.

## Everything from the end of the case to the tips of the snaps.
const CONNECTOR_LENGTH_MM: float = 5.4
const CAP_LENGTH_MM: float = 1.0
const BAND_SHARE: float = 0.30
const EDGE_RADIUS_MM: float = 2.6
const BLACK_COLOR := Color(0.020, 0.021, 0.024)
const COPPER_COLOR := Color(0.80, 0.40, 0.13)
const AMBER_COLOR := Color(0.95, 0.58, 0.10)


func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)


## Part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


## A battery has no power LED.
func build_accents(_parent: Node3D) -> void:
	pass


## The case along X: black, then the copper band next to the terminals at +X.
func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var rear: float = -dims.x * 0.5
	var case_mm: float = dims.x - CONNECTOR_LENGTH_MM
	var end: float = rear + case_mm
	var seam: float = end - case_mm * BAND_SHARE
	var steel: Material = PartMaterials.steel()
	var black: Material = PartMaterials.make(BLACK_COLOR, 0.42)
	var copper: Material = PartMaterials.make(COPPER_COLOR, 0.55, 0.4)
	var amber: Material = PartMaterials.make(AMBER_COLOR, 0.6)

	# Crimped metal rims a step below the printed jacket
	_add_section(body, steel, rear, rear + 1.0, 0.5, 0.35)
	_add_section(body, black, rear + 0.8, seam - 0.35, 0.0, 0.3)
	_add_section(body, amber, seam - 0.7, seam + 0.7, 0.12, 0.0)
	_add_section(body, copper, seam + 0.35, end - 0.7, 0.0, 0.3)
	_add_section(body, steel, end - 1.0, end, 0.5, 0.35)
	_add_section(body, PartMaterials.black_plastic(), end - 0.2, end + CAP_LENGTH_MM, 1.5, 0.3)

	var top: float = dims.y
	var front: float = dims.z * 0.5
	var ink: Material = PartMaterials.silk()
	var black_x: float = (rear + seam) * 0.5
	silk.text(amber, "9V", 8.8, Vector3(black_x - 8.0, top, 0.0))
	silk.text(ink, "MicroLab", 2.4, Vector3(black_x + 8.2, top, -3.2))
	silk.text(ink, "ALKALINE", 1.5, Vector3(black_x + 8.4, top, 0.8))
	silk.text(ink, "6LR61", 1.5, Vector3(black_x + 8.4, top, 3.8))
	silk.text(amber, "9V", 7.0, Vector3(black_x - 8.0, top * 0.5, front), INF, true)
	silk.text(ink, "MicroLab", 2.4, Vector3(black_x + 8.2, top * 0.5 + 1.6, front), INF, true)
	silk.text(ink, "ALKALINE 6LR61", 1.3, Vector3(black_x + 8.4, top * 0.5 - 2.6, front), INF, true)

	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		var is_positive: bool = pin["type"] == "power"
		silk.text(
			PartMaterials.make(BLACK_COLOR, 0.5), "+" if is_positive else "\u2212", 4.0,
			Vector3((seam + end) * 0.5 + 1.0, top, pos_mm.z)
		)
		_draw_terminal(body, pos_mm, end + CAP_LENGTH_MM, is_positive)


## A piece of the case between two X positions, `inset_mm` smaller all around than the battery.
func _add_section(
	body: PartMesh, material: Material, from_mm: float, to_mm: float, inset_mm: float, bevel_mm: float
) -> void:
	var dims: Vector3 = data.dimensions_mm
	body.at = PartMesh.along_x(Vector3(from_mm, dims.y * 0.5, 0.0))
	body.rounded(
		material, Vector2(dims.y, dims.z) - Vector2.ONE * inset_mm * 2.0, EDGE_RADIUS_MM - inset_mm * 0.5,
		to_mm - from_mm, Vector3.ZERO, bevel_mm
	)
	body.at = Transform3D.IDENTITY


## A snap on the end face: a round stud for plus, a flared hexagonal socket for minus. The lug clamped
## behind it reaches up to where the wire attaches.
func _draw_terminal(body: PartMesh, pin_mm: Vector3, face_mm: float, is_positive: bool) -> void:
	const LUG_MM := Vector2(0.5, 3.0)
	var steel: Material = PartMaterials.steel()
	var tin: Material = PartMaterials.tin()
	var axis_y: float = data.dimensions_mm.y * 0.5
	var tip: float = data.dimensions_mm.x * 0.5 - face_mm
	body.box(
		tin, Vector3(LUG_MM.x, pin_mm.y - axis_y, LUG_MM.y),
		Vector3(pin_mm.x, (pin_mm.y + axis_y) * 0.5, pin_mm.z), 0.12
	)
	body.at = PartMesh.along_x(Vector3(face_mm, axis_y, pin_mm.z))
	var lug_mm: float = pin_mm.x - face_mm
	body.cylinder(tin, 4.7, LUG_MM.x, Vector3(0.0, lug_mm, 0.0), 0.1, 32)
	body.cylinder(steel, 4.4, lug_mm - LUG_MM.x * 0.5, Vector3(0.0, (lug_mm - LUG_MM.x * 0.5) * 0.5, 0.0), 0.0, 32)
	var base: float = lug_mm + LUG_MM.x * 0.5
	if is_positive:
		body.lathe(steel, PackedVector2Array([
			Vector2(3.5, base), Vector2(3.5, base + 0.3), Vector2(2.7, base + 0.5), Vector2(2.7, tip - 1.2),
			Vector2(2.95, tip - 0.9), Vector2(2.95, tip - 0.4), Vector2(2.6, tip), Vector2(0.0, tip),
		]), Vector3.ZERO, 32)
	else:
		body.lathe(steel, PackedVector2Array([
			Vector2(4.0, base), Vector2(4.0, tip - 1.1), Vector2(4.35, tip - 0.4), Vector2(4.35, tip),
			Vector2(3.75, tip), Vector2(3.45, tip - 1.1), Vector2(3.45, base + 0.5), Vector2(0.0, base + 0.5),
		]), Vector3.ZERO, 6, true)
		body.cylinder(PartMaterials.cavity(), 2.8, 0.1, Vector3(0.0, base + 0.55, 0.0), 0.0, 24)
	body.at = Transform3D.IDENTITY
