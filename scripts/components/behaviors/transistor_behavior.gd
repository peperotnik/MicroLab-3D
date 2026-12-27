class_name TransistorBehavior
extends ComponentBehavior
## A transistor on three straight leads in one row: what all kinds share. Its model for the circuit comes from the specs in the JSON.

## Underside of the body. As under an LED, the leads leave room for the plug of a wire and its turn.
const BODY_BOTTOM_MM: float = LightBehavior.FLANGE_MM
const LEAD_WIDTH_MM: float = 0.5
const INK_COLOR := Color(0.62, 0.63, 0.64)
const MA_PER_A: float = 1000.0

## See CircuitSimulator.get_transistor_state(). {} while nothing is simulated.
var _state: Dictionary = {}


## The marking is on the front.
func has_top_label() -> bool:
	return false


func get_wire_exit_radius_mm() -> float:
	return data.dimensions_mm.x * 0.5 + LightBehavior.WIRE_EXIT_RADIUS_MM - LightBehavior.LENS_RADIUS_MM


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	PartMesh.add_piece(parent, data, "Leads", _draw_leads)


## The leads are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(_body: PartMesh, _silk: PartMesh) -> void:
	pass


func _draw_leads(leads: PartMesh) -> void:
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		leads.box(
			PartMaterials.tin(), Vector3(LEAD_WIDTH_MM, BODY_BOTTOM_MM, LEAD_WIDTH_MM),
			Vector3(pos_mm.x, BODY_BOTTOM_MM * 0.5, pos_mm.z)
		)


## Lets a click bring up its state while simulating.
func is_live_selectable() -> bool:
	return true


func evaluate(solution: CircuitSolution) -> void:
	_state = solution.transistors.get(component.instance_id, {})


func cut_power(_solution: CircuitSolution) -> void:
	_state = {}


func reset_visuals() -> void:
	_state = {}


## "Off", "Fully on" and so on.
func _get_state_text() -> String:
	return ""


func get_readouts() -> Dictionary:
	if _state.is_empty():
		return {}
	var amperes: float = absf(_state["current_a"])
	return {
		"TransistorStateLabel": _get_state_text(),
		"TransistorCurrentLabel": "%.2f A" % amperes if amperes >= 1.0 else "%.1f mA" % (amperes * MA_PER_A),
		"TransistorDropLabel": "%.2f V" % (_state["drop_v"] if absf(_state["drop_v"]) >= 0.005 else 0.0),
	}
