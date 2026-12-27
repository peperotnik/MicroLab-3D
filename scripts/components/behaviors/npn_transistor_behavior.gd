class_name NpnTransistorBehavior
extends TransistorBehavior
## A small NPN transistor in a TO-92 package: E, B and C from the left, seen at the flat face with the marking.

const DEFAULT_GAIN: float = 100.0
const DEFAULT_FORWARD_V: float = 0.7
const DEFAULT_SATURATED_V: float = 0.2
## Below this from base to emitter it is off. Well under this from collector to emitter it cannot open any further.
const OFF_V: float = 0.55
const SATURATED_MARGIN_V: float = 0.15
## Without a way back, a base can have its full voltage although nothing flows.
const OFF_A: float = 1e-6

const PACKAGE_RADIUS_MM: float = 2.4
## Distance of the flat face from the middle of the round back.
const PACKAGE_FLAT_MM: float = 1.35


func get_required_pins() -> PackedStringArray:
	return ["E", "B", "C"]


## Epoxy with a round back and one flat face, which looks toward +Z.
func _draw(body: PartMesh, silk: PartMesh) -> void:
	var cut_deg: float = rad_to_deg(acos(PACKAGE_FLAT_MM / PACKAGE_RADIUS_MM))
	var base := Vector3(0.0, BODY_BOTTOM_MM, 0.0)
	var height_mm: float = data.dimensions_mm.y - BODY_BOTTOM_MM
	body.prism(
		PartMaterials.make(Color(0.030, 0.031, 0.034), 0.68),
		PartMesh.arc(PACKAGE_RADIUS_MM, 90.0 + cut_deg, 450.0 - cut_deg, 36), height_mm, base, 0.18
	)
	var ink: Material = PartMaterials.make(INK_COLOR, 0.8)
	var front := Vector3(0.0, BODY_BOTTOM_MM, PACKAGE_FLAT_MM)
	silk.text(ink, "2N", 0.95, front + Vector3(0.0, height_mm * 0.72, 0.0), 3.0, true)
	silk.text(ink, "2222", 0.95, front + Vector3(0.0, height_mm * 0.44, 0.0), 3.2, true)
	silk.text(ink, "E B C", 0.55, front + Vector3(0.0, height_mm * 0.16, 0.0), 2.8, true)


## The two outer leads stand at the pitch of the holes and bend in under the package.
func _draw_leads(leads: PartMesh) -> void:
	const BEND_MM: float = 2.4
	const INNER_PITCH_MM: float = 1.27
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		var inner_mm: float = signf(pos_mm.x) * INNER_PITCH_MM
		leads.tube(PartMaterials.tin(), PackedVector3Array([
			Vector3(pos_mm.x, 0.0, pos_mm.z), Vector3(pos_mm.x, BODY_BOTTOM_MM - BEND_MM, pos_mm.z),
			Vector3(inner_mm, BODY_BOTTOM_MM - 0.6, pos_mm.z), Vector3(inner_mm, BODY_BOTTOM_MM + 0.2, pos_mm.z),
		]), LEAD_WIDTH_MM * 0.5, 10)


func get_transistor() -> Dictionary:
	return {
		"a": "C", "b": "B", "c": "E",
		"model": BjtModel.new(
			float(data.specs.get("hfe", DEFAULT_GAIN)), float(data.specs.get("v_be_v", DEFAULT_FORWARD_V)),
			float(data.specs.get("v_ce_sat_v", DEFAULT_SATURATED_V))
		),
	}


func _get_state_text() -> String:
	if float(_state["input_v"]) < OFF_V:
		return tr("Off")
	var saturated_v: float = float(data.specs.get("v_ce_sat_v", DEFAULT_SATURATED_V)) + SATURATED_MARGIN_V
	if float(_state["drop_v"]) < saturated_v:
		return tr("On (saturated)")
	return tr("Partly on (active)") if absf(_state["current_a"]) >= OFF_A else tr("Off")
