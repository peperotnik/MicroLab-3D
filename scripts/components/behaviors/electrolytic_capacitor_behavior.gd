class_name ElectrolyticCapacitorBehavior
extends CapacitorBehavior
## An aluminum electrolytic capacitor with POS and NEG: a can in a dark sleeve, whose light stripe marks NEG.

const RANGE_F := Vector2(ComponentBehaviors.MICROFARAD, ComponentBehaviors.MICROFARAD * 10000.0)
const PRESETS_UF: Array[float] = [1.0, 10.0, 47.0, 100.0, 470.0, 1000.0]

const SLEEVE_COLOR := Color(0.05, 0.075, 0.17)
const STRIPE_COLOR := Color(0.66, 0.69, 0.74)
const CAN_RADIUS_MM: float = 3.15
## The sleeve is rolled in over the edge of the can, whose bare end shows inside of it.
const RIM_RADIUS_MM: float = 2.45
const CAP_DEPTH_MM: float = 0.2
const EDGE_MM: float = 0.35
## The bead that holds the rubber plug.
const BEAD_MM: float = 1.6
const BEAD_DEPTH_MM: float = 0.22
const STRIPE_HALF_DEG: float = 32.0
const SIDES: int = 48


func get_required_pins() -> PackedStringArray:
	return ["POS", "NEG"]


func get_range_f() -> Vector2:
	return RANGE_F


func get_presets_f() -> Array[float]:
	var presets_f: Array[float] = []
	presets_f.assign(PRESETS_UF.map(func(micro: float) -> float: return micro * ComponentBehaviors.MICROFARAD))
	return presets_f


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	PartMesh.add_piece(parent, data, "TopCap", _draw_cap)
	PartMesh.add_piece(parent, data, "Leads", _draw_leads)


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var top_mm: float = data.dimensions_mm.y
	var base := Vector3(0.0, BODY_BOTTOM_MM, 0.0)
	var height_mm: float = top_mm - BODY_BOTTOM_MM
	# The rubber plug, then the sleeve
	body.lathe(PartMaterials.black_plastic(), PackedVector2Array([
		Vector2(0.0, 0.1), Vector2(CAN_RADIUS_MM - 0.45, 0.1), Vector2(CAN_RADIUS_MM - 0.45, 0.3),
	]), base, SIDES)
	body.lathe(PartMaterials.make(SLEEVE_COLOR, 0.62), PackedVector2Array([
		Vector2(CAN_RADIUS_MM - 0.5, 0.0), Vector2(CAN_RADIUS_MM - 0.12, 0.0), Vector2(CAN_RADIUS_MM, 0.15),
		Vector2(CAN_RADIUS_MM, BEAD_MM - 0.4), Vector2(CAN_RADIUS_MM - BEAD_DEPTH_MM, BEAD_MM),
		Vector2(CAN_RADIUS_MM, BEAD_MM + 0.4), Vector2(CAN_RADIUS_MM, height_mm - EDGE_MM),
		Vector2(CAN_RADIUS_MM - 0.1, height_mm - 0.1), Vector2(CAN_RADIUS_MM - EDGE_MM, height_mm),
		Vector2(RIM_RADIUS_MM, height_mm), Vector2(RIM_RADIUS_MM, height_mm - CAP_DEPTH_MM),
	]), base, SIDES)

	# NEG is on +X. The stripe runs from the bead to the edge, with a row of minus signs on it
	var low_mm: float = BODY_BOTTOM_MM + BEAD_MM + 0.5
	var high_mm: float = top_mm - EDGE_MM - 0.05
	var offset_mm: float = PartMesh.MARK_OFFSET_MM
	_wrap(silk, PartMaterials.make(STRIPE_COLOR, 0.72), CAN_RADIUS_MM + offset_mm, STRIPE_HALF_DEG, low_mm, high_mm)
	const SIGNS: int = 3
	for i: int in SIGNS:
		var middle_mm: float = lerpf(low_mm, high_mm, (i + 0.5) / SIGNS)
		_wrap(
			silk, PartMaterials.make(SLEEVE_COLOR, 0.7), CAN_RADIUS_MM + offset_mm * 2.0, STRIPE_HALF_DEG * 0.55,
			middle_mm - 0.28, middle_mm + 0.28
		)


## A label around +X, as wide as twice `half_deg`.
static func _wrap(mesh: PartMesh, material: Material, radius_mm: float, half_deg: float, low_mm: float, high_mm: float) -> void:
	const STEPS: int = 10
	for i: int in STEPS:
		var from: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(lerpf(-half_deg, half_deg, float(i) / STEPS)))
		var to: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(lerpf(-half_deg, half_deg, float(i + 1) / STEPS)))
		var low := Vector3(0.0, low_mm, 0.0)
		var high := Vector3(0.0, high_mm, 0.0)
		mesh.curved_quad(
			material, from * radius_mm + low, to * radius_mm + low, to * radius_mm + high, from * radius_mm + high, from, to
		)


## The bare end of the can with the scored cross where it may burst open. A flat metal disc under the task lamp is the first
## thing to glare, hence so rough.
func _draw_cap(cap: PartMesh) -> void:
	var face := Vector3(0.0, data.dimensions_mm.y - CAP_DEPTH_MM, 0.0)
	cap.disc(PartMaterials.make(Color(0.56, 0.57, 0.59), 0.68, 0.4), RIM_RADIUS_MM, 0.0, face, SIDES)
	var score: Material = PartMaterials.make(Color(0.20, 0.21, 0.22), 0.8)
	var over: Vector3 = face + Vector3(0.0, PartMesh.MARK_OFFSET_MM, 0.0)
	cap.mark(score, Vector2(RIM_RADIUS_MM * 1.5, 0.16), over)
	cap.mark(score, Vector2(0.16, RIM_RADIUS_MM * 1.5), over)
