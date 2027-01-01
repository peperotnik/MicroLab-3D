class_name PotentiometerBehavior
extends ComponentBehavior
## A rotary potentiometer: two resistances that meet at WIPER.

const WIPER: StringName = &"wiper_position"
const DEFAULT_WIPER_POSITION: float = 0.5
const KNOB_SWEEP_DEG: float = 270.0
## A section below this resistance is treated as a direct connection.
const BRIDGE_OHM: float = 0.01

const CAN_HEIGHT_MM: float = 6.2
## Distance of the flat front of the can from the shaft. The wire plugs stand in front of it.
const CAN_FRONT_MM: float = 6.8
const KNOB_BOTTOM_MM: float = 9.2
const KNOB_RADIUS_MM: float = 5.5
const POINTER_WIDTH_MM: float = 0.9
const POINTER_RISE_MM: float = 0.15

## Wiper travel from 0.0 (at PIN_1) to 1.0 (at PIN_3). Saved user data: Stop never resets it.
var wiper_position: float = DEFAULT_WIPER_POSITION
var knob: MeshInstance3D = null


func get_required_pins() -> PackedStringArray:
	return ["PIN_1", "WIPER", "PIN_3"]


func parse_simulation(
	sim_raw: Dictionary, _sim_clean: Dictionary, errors: PackedStringArray
) -> bool:
	if sim_raw.has("max_resistance_ohm"):
		return true
	errors.append("'simulation.max_resistance_ohm' is required for a potentiometer.")
	return false


func has_top_label() -> bool:
	return false


## A metal can, cut flat at the front where the terminals are, a threaded bushing with its nut, and a knob
## that turns about Y. The knob's pointer faces local -Z at the middle of its travel.
func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	knob = PartMesh.add_piece(parent, data, "PotKnobMesh", _draw_knob)
	knob.position = Units.mm_v3(0.0, KNOB_BOTTOM_MM, 0.0)
	PartMesh.add_piece(knob, data, "PotKnobPointer", _draw_pointer)


## The terminals are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var radius: float = data.dimensions_mm.x * 0.5 - 0.1
	var cut_deg: float = rad_to_deg(asin(CAN_FRONT_MM / radius))
	var outline: PackedVector2Array = PartMesh.arc(radius, 180.0 - cut_deg, 360.0 + cut_deg, 48)
	var brown: Material = PartMaterials.make(Color(0.20, 0.10, 0.045), 0.7)
	var tin: Material = PartMaterials.tin()
	body.prism(PartMaterials.brushed(), outline, CAN_HEIGHT_MM, Vector3.ZERO, 0.45)
	body.cylinder(PartMaterials.steel(), 5.9, 0.35, Vector3(0.0, CAN_HEIGHT_MM + 0.175, 0.0), 0.12, 40)
	# The terminal block stays below the wire plugs, which stand on its front edge
	var front: float = data.dimensions_mm.z * 0.5
	var block_depth: float = front - 0.4 - CAN_FRONT_MM
	body.box(
		brown, Vector3(14.4, 0.9, block_depth + 0.6),
		Vector3(0.0, 0.45, CAN_FRONT_MM + block_depth * 0.5 - 0.3), 0.12
	)
	for pin: Dictionary in data.pins:
		var x: float = (pin["pos_mm"] as Vector3).x
		body.cylinder(tin, 0.75, 0.16, Vector3(x, 0.98, front - 0.95), 0.06, 16)
		body.box(tin, Vector3(1.1, 0.2, 0.9), Vector3(x, 0.98, front - 0.45), 0.05)
		body.box(tin, Vector3(0.7, 1.0, 0.25), Vector3(x, 0.5, front - 0.125), 0.05)
	var bushing := Vector3(0.0, CAN_HEIGHT_MM + 0.35, 0.0)
	BoardDetails.threaded_bushing(body, PartMaterials.chrome(), 3.4, KNOB_BOTTOM_MM + 0.2 - bushing.y, bushing)
	BoardDetails.hex_nut(body, PartMaterials.chrome(), 5.2, 1.6, bushing + Vector3(0.0, 0.1, 0.0))
	silk.text(PartMaterials.epoxy(), "B10K", 1.9, Vector3(0.0, CAN_HEIGHT_MM * 0.55, CAN_FRONT_MM), INF, true)


## A skirt, knurled sides and a flat top, upward from where the node sits.
func _draw_knob(piece: PartMesh) -> void:
	var plastic: Material = PartMaterials.make(Color(0.028, 0.029, 0.033), 0.66)
	var top: float = data.dimensions_mm.y - POINTER_RISE_MM - KNOB_BOTTOM_MM
	piece.cylinder(plastic, KNOB_RADIUS_MM + 0.5, 0.9, Vector3(0.0, 0.45, 0.0), 0.2, 40)
	piece.prism(plastic, PartMesh.ribbed(KNOB_RADIUS_MM, KNOB_RADIUS_MM - 0.3, 32), top - 1.4, Vector3(0.0, 0.9, 0.0))
	piece.cylinder(plastic, KNOB_RADIUS_MM - 0.15, 0.7, Vector3(0.0, top - 0.35, 0.0), 0.35, 48)


## A stripe from the middle of the knob over its edge and down to the skirt.
func _draw_pointer(piece: PartMesh) -> void:
	var paint: Material = PartMaterials.white_plastic()
	var top: float = data.dimensions_mm.y - KNOB_BOTTOM_MM
	var outer: float = KNOB_RADIUS_MM + 0.08
	piece.box(
		paint, Vector3(POINTER_WIDTH_MM, 0.6, outer - 0.6), Vector3(0.0, top - 0.3, -(outer + 0.6) * 0.5)
	)
	piece.box(
		paint, Vector3(POINTER_WIDTH_MM, top - 0.85, 0.6), Vector3(0.0, (top + 0.85) * 0.5, 0.3 - outer)
	)


func setup(instance: ComponentInstance) -> void:
	super(instance)
	set_wiper_position(get_default_wiper_position(data))


static func get_default_wiper_position(part: ComponentData) -> float:
	return clampf(part.get_sim_float("default_position", DEFAULT_WIPER_POSITION), 0.0, 1.0)


func set_wiper_position(position: float) -> void:
	if not is_finite(position):
		return
	wiper_position = clampf(position, 0.0, 1.0)
	if knob != null:
		# Positive Y rotation is counter-clockwise from above, so a clockwise dial angle is negated.
		knob.rotation = Vector3(0.0, -deg_to_rad(get_knob_angle_deg()), 0.0)


## Knob dial angle: -135 deg at position 0.0, 0 deg at 0.5, +135 deg at 1.0 (clockwise from above).
func get_knob_angle_deg() -> float:
	return (wiper_position - 0.5) * KNOB_SWEEP_DEG


func get_value_spec(key: StringName) -> Dictionary:
	if key != WIPER:
		return {}
	return {
		"undo_label": "Adjust Potentiometer", "range": Vector2(0.0, 1.0), "changes_circuit": true,
		"keeps_examples": true,
	}


func get_value(_key: StringName) -> float:
	return wiper_position


func set_value(_key: StringName, value: float) -> void:
	set_wiper_position(value)


func format_value(_key: StringName) -> String:
	return "%d%%" % roundi(wiper_position * 100.0)


func get_snapshot() -> Dictionary:
	return { WIPER: wiper_position }


func apply_snapshot(snapshot: Dictionary) -> void:
	set_wiper_position(float(snapshot[WIPER]))


func write_entry(entry: Dictionary) -> void:
	entry["wiper_position"] = snappedf(wiper_position, 0.0001)


func read_entry(entry: Dictionary) -> void:
	set_wiper_position(float(entry.get("wiper_position", get_default_wiper_position(data))))


static func validate_entry(entry: Dictionary, _part: ComponentData) -> String:
	if entry.has("wiper_position") and not is_finite_number(entry["wiper_position"]):
		return "has non-numeric 'wiper_position'."
	return ""


## The two series resistances at the current wiper position.
func get_resistor_sections() -> Array[Dictionary]:
	var max_ohm: float = data.get_sim_float("max_resistance_ohm", 10000.0)
	return [
		{ "a": "PIN_1", "b": "WIPER", "ohm": max_ohm * wiper_position },
		{ "a": "WIPER", "b": "PIN_3", "ohm": max_ohm * (1.0 - wiper_position) },
	]


## A section at the end of its travel is a direct 0 ohm connection.
func get_live_pin_groups(_simulator: CircuitSimulator) -> Array[PackedStringArray]:
	var groups: Array[PackedStringArray] = []
	for section: Dictionary in get_resistor_sections():
		if float(section["ohm"]) < BRIDGE_OHM:
			groups.append(PackedStringArray([section["a"], section["b"]]))
	return groups
