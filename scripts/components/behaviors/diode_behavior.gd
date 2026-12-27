class_name DiodeBehavior
extends ComponentBehavior
## A silicon rectifier diode. It conducts from ANODE to CATHODE, the end with the silver band.

const DEFAULT_FORWARD_V: float = 0.7
## A 1N4007 drops about 0.6 V at 1 mA, 0.7 V at 10 mA and 0.9 V at 1 A.
const SLOPE_V: float = 0.035
const SERIES_OHM: float = 0.05

const BODY_RADIUS_MM: float = 1.35
const BODY_HALF_LENGTH_MM: float = 2.6
const EDGE_MM: float = 0.2
const BAND_FROM_MM: float = 1.35
const BAND_TO_MM: float = 2.15


func get_required_pins() -> PackedStringArray:
	return ["ANODE", "CATHODE"]


func has_top_label() -> bool:
	return false


## A black epoxy barrel on two bent leads.
func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	PartMesh.add_piece(parent, data, "CathodeBand", _draw_band)
	PartMesh.add_piece(parent, data, "Leads", _draw_leads)


## The leads are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, _silk: PartMesh) -> void:
	body.at = AxialLeads.get_axis()
	body.lathe(PartMaterials.epoxy(), PackedVector2Array([
		Vector2(0.0, -BODY_HALF_LENGTH_MM), Vector2(BODY_RADIUS_MM - EDGE_MM, -BODY_HALF_LENGTH_MM),
		Vector2(BODY_RADIUS_MM, EDGE_MM - BODY_HALF_LENGTH_MM), Vector2(BODY_RADIUS_MM, BODY_HALF_LENGTH_MM - EDGE_MM),
		Vector2(BODY_RADIUS_MM - EDGE_MM, BODY_HALF_LENGTH_MM), Vector2(0.0, BODY_HALF_LENGTH_MM),
	]), Vector3.ZERO, 40)


func _draw_band(band: PartMesh) -> void:
	var radius_mm: float = BODY_RADIUS_MM + PartMesh.MARK_OFFSET_MM
	band.at = AxialLeads.get_axis()
	band.lathe(PartMaterials.make(Color(0.68, 0.69, 0.71), 0.64, 0.3), PackedVector2Array([
		Vector2(radius_mm, BAND_FROM_MM), Vector2(radius_mm, BAND_TO_MM),
	]), Vector3.ZERO, 40)


func _draw_leads(leads: PartMesh) -> void:
	AxialLeads.draw(leads, data.dimensions_mm.x, BODY_HALF_LENGTH_MM)


func get_junctions() -> Array[Dictionary]:
	return [{
		"anode": "ANODE", "cathode": "CATHODE",
		"curve": DiodeCurve.new(data.get_sim_float("forward_v", DEFAULT_FORWARD_V), SLOPE_V, SERIES_OHM),
	}]
