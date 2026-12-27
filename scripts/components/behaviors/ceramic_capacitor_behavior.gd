class_name CeramicCapacitorBehavior
extends CapacitorBehavior
## A ceramic disc capacitor, dipped in ochre lacquer. Either of its pins may be the positive one.

const RANGE_F := Vector2(ComponentBehaviors.PICOFARAD * 10.0, ComponentBehaviors.MICROFARAD * 10.0)
const PRESETS_NF: Array[float] = [0.01, 0.022, 0.1, 1.0, 10.0, 22.0, 47.0, 100.0, 1000.0, 10000.0]

const DISC_RADIUS_MM: float = 2.9
const DISC_HALF_THICK_MM: float = 1.15
## The lacquer runs down the leads a little.
const RUN_MM: float = 0.9


func get_required_pins() -> PackedStringArray:
	return ["PIN1", "PIN2"]


func get_range_f() -> Vector2:
	return RANGE_F


func get_presets_f() -> Array[float]:
	var presets_f: Array[float] = []
	presets_f.assign(PRESETS_NF.map(func(nano: float) -> float: return nano * ComponentBehaviors.NANOFARAD))
	return presets_f


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	PartMesh.add_piece(parent, data, "Leads", _draw_leads)


## The outline of the disc is an ellipse with a flat middle, and small cones of lacquer sit around the leads.
func _draw(body: PartMesh, _silk: PartMesh) -> void:
	const STEPS: int = 28
	var lacquer: Material = PartMaterials.make(data.blockout_color, 0.6)
	var middle_mm: float = data.dimensions_mm.y - DISC_RADIUS_MM - 0.05
	var profile := PackedVector2Array()
	for step: int in STEPS + 1:
		# Even steps along the radius, so that no rings show on the flat middle
		var radius: float = sin(PI * step / STEPS) if step % STEPS != 0 else 0.0
		var side: float = signf(step - STEPS * 0.5)
		profile.append(Vector2(
			DISC_RADIUS_MM * radius, DISC_HALF_THICK_MM * side * sqrt(1.0 - pow(radius, 3.6))
		))
	body.at = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, middle_mm, 0.0))
	body.lathe(lacquer, profile, Vector3.ZERO, 36)
	body.at = Transform3D.IDENTITY
	for pin: Dictionary in data.pins:
		var x_mm: float = (pin["pos_mm"] as Vector3).x
		var root_mm: float = middle_mm - sqrt(DISC_RADIUS_MM * DISC_RADIUS_MM - x_mm * x_mm) + 0.45
		body.lathe(lacquer, PackedVector2Array([
			Vector2(LEAD_RADIUS_MM + 0.02, 0.0), Vector2(LEAD_RADIUS_MM + 0.12, 0.05), Vector2(0.75, RUN_MM),
		]), Vector3(x_mm, root_mm - RUN_MM, 0.0), 16)
