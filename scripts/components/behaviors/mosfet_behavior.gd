class_name MosfetBehavior
extends TransistorBehavior
## An N-channel power MOSFET in a TO-220 package: G, D and S from the left, seen at the epoxy with the marking. The metal tab at its
## back is joined with D in a real one.

const DEFAULT_THRESHOLD_V: float = 1.6
const DEFAULT_ON_OHM: float = 0.03

const WIDTH_MM: float = 10.2
const TAB_THICKNESS_MM: float = 1.3
const TAB_BACK_MM: float = -2.25
const EPOXY_FRONT_MM: float = 2.2
const EPOXY_HEIGHT_MM: float = 9.2
const HOLE_RADIUS_MM: float = 1.8
## Middle of the hole below the upper edge of the tab.
const HOLE_DEPTH_MM: float = 3.0
const NOTCH_MM: float = 1.1


func get_required_pins() -> PackedStringArray:
	return ["G", "D", "S"]


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var epoxy_back: float = TAB_BACK_MM + TAB_THICKNESS_MM
	var epoxy_middle := Vector3(0.0, BODY_BOTTOM_MM + EPOXY_HEIGHT_MM * 0.5, (epoxy_back + EPOXY_FRONT_MM) * 0.5)
	body.box(
		PartMaterials.make(Color(0.030, 0.031, 0.034), 0.68),
		Vector3(WIDTH_MM, EPOXY_HEIGHT_MM, EPOXY_FRONT_MM - epoxy_back), epoxy_middle, 0.3
	)
	var ink: Material = PartMaterials.make(INK_COLOR, 0.8)
	var front := Vector3(0.0, BODY_BOTTOM_MM, EPOXY_FRONT_MM)
	silk.text(ink, "IRLZ44N", 1.5, front + Vector3(0.0, EPOXY_HEIGHT_MM * 0.66, 0.0), 8.0, true)
	silk.text(ink, "LOGIC N-FET", 0.9, front + Vector3(0.0, EPOXY_HEIGHT_MM * 0.40, 0.0), 7.4, true)
	for pin: Dictionary in data.pins:
		var pin_x: float = pin["pos_mm"].x
		silk.text(ink, pin["id"], 0.9, front + Vector3(pin_x, EPOXY_HEIGHT_MM * 0.14, 0.0), 2.0, true)


func build_model(parent: Node3D) -> void:
	super(parent)
	PartMesh.add_piece(parent, data, "HeatsinkTab", _draw_tab)


## The tab is one plate behind and above the epoxy, made of two halves around the hole. Drawn flat, with its height along -Z, and
## then set upright.
func _draw_tab(tab: PartMesh) -> void:
	var height_mm: float = data.dimensions_mm.y - BODY_BOTTOM_MM
	var half_mm: float = WIDTH_MM * 0.5
	tab.at = Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(0.0, BODY_BOTTOM_MM, TAB_BACK_MM))
	for side: float in [-1.0, 1.0]:
		var outline := PackedVector2Array([
			Vector2(0.0, -0.4), Vector2(side * (half_mm - 0.3), -0.4),
			Vector2(side * (half_mm - 0.3), -EPOXY_HEIGHT_MM - 0.6), Vector2(side * half_mm, -EPOXY_HEIGHT_MM - 0.9),
			Vector2(side * half_mm, NOTCH_MM - height_mm), Vector2(side * (half_mm - NOTCH_MM), -height_mm), Vector2(0.0, -height_mm),
		])
		const STEPS: int = 14
		for step: int in STEPS + 1:
			var angle: float = PI * step / STEPS
			outline.append(Vector2(side * sin(angle), -cos(angle)) * HOLE_RADIUS_MM + Vector2(0.0, HOLE_DEPTH_MM - height_mm))
		tab.prism(PartMaterials.brushed(), outline, TAB_THICKNESS_MM, Vector3.ZERO)


func get_transistor() -> Dictionary:
	return {
		"a": "D", "b": "G", "c": "S",
		"model": MosfetModel.new(
			float(data.specs.get("v_gs_th_v", DEFAULT_THRESHOLD_V)), float(data.specs.get("r_ds_on_ohm", DEFAULT_ON_OHM))
		),
	}


func _get_state_text() -> String:
	var gate_v: float = _state["input_v"]
	if gate_v <= float(data.specs.get("v_gs_th_v", DEFAULT_THRESHOLD_V)):
		return tr("Off")
	return tr("On (fully)") if gate_v >= MosfetModel.ENHANCED_V else tr("Partly on")
