class_name RelayBehavior
extends ComponentBehavior
## A relay with one changeover contact. The simulator moves the contacts, see CircuitSimulator.get_relay_state().

const DEFAULT_COIL_OHM: float = 70.0
const DEFAULT_CONTACT_OHM: float = 0.05
const DEFAULT_OPEN_OHM: float = 100000000.0
const DEFAULT_PULL_IN_V: float = 3.75
const DEFAULT_DROP_OUT_V: float = 1.0
const DEFAULT_SWITCH_MS: int = 8
const MS_PER_SEC: float = 1000.0

## Matte sky blue. A bright, glossy top would glare under the task lamp.
const HOUSING_COLOR := Color(0.10, 0.34, 0.62)
const INK_COLOR := Color(0.62, 0.70, 0.78)
## The housing without the lugs, which stick out of its two long sides for the plugs of wires.
const HOUSING_DEPTH_MM: float = 15.5
const LUG_THICKNESS_MM: float = 0.4
const LUG_WIDTH_MM: float = 0.64
const BASE_HEIGHT_MM: float = 1.6

## {} while nothing is simulated.
var _state: Dictionary = {}


func get_required_pins() -> PackedStringArray:
	return ["COIL1", "COIL2", "COM", "NO", "NC"]


## The housing has its own marking.
func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)


## The lugs are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


## A blue box on a darker base, with a lug per pin along its two long sides.
func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var depth: float = HOUSING_DEPTH_MM
	body.box(
		PartMaterials.make(HOUSING_COLOR.darkened(0.45), 0.75), Vector3(dims.x - 0.5, BASE_HEIGHT_MM, depth - 0.2),
		Vector3(0.0, BASE_HEIGHT_MM * 0.5, 0.0)
	)
	body.box(
		PartMaterials.make(HOUSING_COLOR, 0.72), Vector3(dims.x, dims.y - BASE_HEIGHT_MM, depth),
		Vector3(0.0, (dims.y + BASE_HEIGHT_MM) * 0.5, 0.0), 0.5
	)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		var length_mm: float = absf(pos_mm.z) - HOUSING_DEPTH_MM * 0.5 + 0.3
		body.box(
			PartMaterials.tin(), Vector3(LUG_WIDTH_MM, LUG_THICKNESS_MM, length_mm),
			Vector3(pos_mm.x, pos_mm.y, pos_mm.z - signf(pos_mm.z) * length_mm * 0.5), 0.08
		)
	_draw_marking(silk)


## The name, and the way the pins are joined inside while the coil is off.
func _draw_marking(silk: PartMesh) -> void:
	const LINE_MM: float = 0.18
	var ink: Material = PartMaterials.make(INK_COLOR, 0.8)
	var top: float = data.dimensions_mm.y
	silk.text(ink, "SRD-05VDC-SL-C", 1.15, Vector3(0.0, top, -0.9), 13.0)
	silk.text(ink, "5V  SPDT  10A", 0.85, Vector3(0.0, top, 0.9), 9.0)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		silk.text(ink, pin["id"], 0.8, Vector3(pos_mm.x, top, signf(pos_mm.z) * (HOUSING_DEPTH_MM * 0.5 - 1.5)), 4.4)
	# The coil between COIL1 and COIL2
	var coil_z: float = 3.6
	silk.frame(ink, Vector2(3.0, 1.3), Vector3(-2.6, top, coil_z), LINE_MM)
	silk.mark(ink, Vector2(1.0, LINE_MM), Vector3(-4.6, top, coil_z))
	silk.mark(ink, Vector2(6.1, LINE_MM), Vector3(1.95, top, coil_z))
	# COM lies on NC
	var contact_z: float = -3.7
	for x: float in [data.get_pin("NC")["pos_mm"].x, data.get_pin("NO")["pos_mm"].x]:
		silk.disc(ink, 0.36, 0.16, Vector3(x, top, contact_z), 20)
	silk.mark(ink, Vector2(2.2, LINE_MM), Vector3(-1.1, top, contact_z + 0.7))
	silk.disc(ink, 0.3, 0.0, Vector3(0.0, top, contact_z + 0.7), 20)


func get_resistor_sections() -> Array[Dictionary]:
	return [{ "a": "COIL1", "b": "COIL2", "ohm": float(data.specs.get("coil_ohm", DEFAULT_COIL_OHM)) }]


func get_relay() -> Dictionary:
	return {
		"coil_a": "COIL1", "coil_b": "COIL2", "com": "COM", "no": "NO", "nc": "NC",
		"contact_ohm": float(data.specs.get("contact_ohm", DEFAULT_CONTACT_OHM)),
		"open_ohm": float(data.specs.get("open_ohm", DEFAULT_OPEN_OHM)),
		"pull_in_v": float(data.specs.get("pull_in_v", DEFAULT_PULL_IN_V)),
		"drop_out_v": float(data.specs.get("drop_out_v", DEFAULT_DROP_OUT_V)),
		"delay_sec": float(data.specs.get("switch_ms", DEFAULT_SWITCH_MS)) / MS_PER_SEC,
	}


## Lets a click bring up its contacts while simulating.
func is_live_selectable() -> bool:
	return true


func evaluate(solution: CircuitSolution) -> void:
	_state = solution.relays.get(component.instance_id, {})


func cut_power(_solution: CircuitSolution) -> void:
	_state = {}


func reset_visuals() -> void:
	_state = {}


func get_readouts() -> Dictionary:
	if _state.is_empty():
		return {}
	var is_pulled_in: bool = _state["is_pulled_in"]
	return {
		"RelayContactLabel": "COM–NO" if is_pulled_in else "COM–NC",
		"RelayCoilLabel": "%.2f V · %s" % [absf(_state["coil_v"]), tr("pulled in") if is_pulled_in else tr("released")],
	}
