class_name SevenSegmentBehavior
extends ComponentBehavior
## A one-digit LED display with a common cathode: eight LEDs, one for each bar and one for the decimal point.

const SEGMENTS: PackedStringArray = ["A", "B", "C", "D", "E", "F", "G", "DP"]
const COMMON: String = "COM1"
## Bars that make up the digits 0 to 9.
const DIGITS: PackedStringArray = ["ABCDEF", "BC", "ABGED", "ABGCD", "FGBC", "AFGCD", "AFGECD", "ABC", "ABCDEFG", "ABCDFG"]

const HOUSING_DEPTH_MM: float = 19.0
const FACE_MM: float = 7.6
const LUG_THICKNESS_MM: float = 0.4
const LUG_WIDTH_MM: float = 0.64
## The digit leans to the right. All of this is flat on the face, with -Z as up.
const DIGIT_CENTER_MM := Vector2(-0.85, 0.0)
const DIGIT_HALF_WIDTH_MM: float = 3.45
const DIGIT_HALF_HEIGHT_MM: float = 6.1
const LEAN: float = 0.14
const BAR_HALF_WIDTH_MM: float = 0.85
## Half of the gap between two bars.
const BAR_GAP_MM: float = 0.2
const BAR_BEVEL_MM: float = 0.12
const POINT_MM := Vector2(4.75, 6.1)
const POINT_RADIUS_MM: float = 0.9
const FACE_COLOR := Color(0.014, 0.014, 0.017)
const HOUSING_COLOR := Color(0.20, 0.205, 0.21)
## The milky plastic of a dark bar.
const OFF_COLOR := Color(0.30, 0.285, 0.275)
const SEGMENT_ROUGHNESS: float = 0.6
## Enough for a halo. With more, the tone mapping bleaches the red.
const EMISSION_ENERGY: float = 4.0
const OVERCURRENT_EMISSION_ENERGY: float = 6.5
## Light of the room that a lit bar throws back.
const LIT_ALBEDO: float = 0.2

## Segment -> { "brightness": 0.0 to 1.0, "current_a", "lit", "overcurrent" }.
var states: Dictionary = {}

var _materials: Dictionary = {}


func get_required_pins() -> PackedStringArray:
	return SEGMENTS + PackedStringArray(["COM1", "COM2"])


# ---------------------------------------------------------------------------
# Look
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	for segment: String in SEGMENTS:
		var material := StandardMaterial3D.new()
		material.roughness = SEGMENT_ROUGHNESS
		_materials[segment] = material
		PartMesh.add_piece(parent, data, "Segment" + segment, _draw_segment.bind(segment), material)
	reset_visuals()


## The lugs are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


## A gray housing with a black face, and a lug per pin along its upper and lower side.
func _draw(body: PartMesh, _silk: PartMesh) -> void:
	const FACE_THICKNESS_MM: float = 0.5
	var width: float = data.dimensions_mm.x
	body.box(
		PartMaterials.make(HOUSING_COLOR, 0.8), Vector3(width, FACE_MM - FACE_THICKNESS_MM, HOUSING_DEPTH_MM),
		Vector3(0.0, (FACE_MM - FACE_THICKNESS_MM) * 0.5, 0.0), 0.2
	)
	body.box(
		PartMaterials.make(FACE_COLOR, 0.85), Vector3(width - 0.1, FACE_THICKNESS_MM + 0.2, HOUSING_DEPTH_MM - 0.1),
		Vector3(0.0, FACE_MM - (FACE_THICKNESS_MM + 0.2) * 0.5, 0.0), 0.1
	)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		var length_mm: float = absf(pos_mm.z) - HOUSING_DEPTH_MM * 0.5 + 0.3
		body.box(
			PartMaterials.tin(), Vector3(LUG_WIDTH_MM, LUG_THICKNESS_MM, length_mm),
			Vector3(pos_mm.x, pos_mm.y, pos_mm.z - signf(pos_mm.z) * length_mm * 0.5), 0.08
		)


## A bar with pointed ends, or the round point.
func _draw_segment(piece: PartMesh, segment: String) -> void:
	var outline: PackedVector2Array
	if segment == "DP":
		outline = PartMesh.circle(POINT_RADIUS_MM, POINT_MM, 28)
	else:
		var ends: Array[Vector2] = _get_bar_ends(segment)
		var along: Vector2 = ends[0].direction_to(ends[1])
		var across: Vector2 = along.orthogonal() * BAR_HALF_WIDTH_MM
		var from: Vector2 = ends[0] + along * BAR_GAP_MM * sqrt(2.0)
		var to: Vector2 = ends[1] - along * BAR_GAP_MM * sqrt(2.0)
		var shoulder: Vector2 = along * BAR_HALF_WIDTH_MM
		for point: Vector2 in [
			from, from + shoulder + across, to - shoulder + across, to, to - shoulder - across, from + shoulder - across,
		]:
			outline.append(DIGIT_CENTER_MM + Vector2(point.x - point.y * LEAN, point.y))
	piece.prism(PartMaterials.silk(), outline, data.dimensions_mm.y - FACE_MM + 0.1, Vector3(0.0, FACE_MM - 0.1, 0.0), BAR_BEVEL_MM)


## The two corners of the digit that a bar joins, before it leans.
static func _get_bar_ends(segment: String) -> Array[Vector2]:
	var x: float = DIGIT_HALF_WIDTH_MM
	var y: float = DIGIT_HALF_HEIGHT_MM
	match segment:
		"A":
			return [Vector2(-x, -y), Vector2(x, -y)]
		"B":
			return [Vector2(x, -y), Vector2(x, 0.0)]
		"C":
			return [Vector2(x, 0.0), Vector2(x, y)]
		"D":
			return [Vector2(-x, y), Vector2(x, y)]
		"E":
			return [Vector2(-x, 0.0), Vector2(-x, y)]
		"F":
			return [Vector2(-x, -y), Vector2(-x, 0.0)]
	return [Vector2(-x, 0.0), Vector2(x, 0.0)]


## A dark bar does not shine at all.
func _show_segment(segment: String) -> void:
	var material: StandardMaterial3D = _materials.get(segment)
	if material == null:
		return
	var state: Dictionary = states[segment]
	var is_lit: bool = state["lit"]
	var color: Color = data.get_sim_color("color", LightBehavior.DEFAULT_COLOR)
	material.albedo_color = Color(color * LIT_ALBEDO, 1.0) if is_lit else OFF_COLOR
	material.emission_enabled = is_lit
	material.emission = color if is_lit else Color.BLACK
	material.emission_energy_multiplier = float(state["brightness"]) * (
		OVERCURRENT_EMISSION_ENERGY if state["overcurrent"] else EMISSION_ENERGY
	) if is_lit else 0.0


# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------
func _set_states(junctions: Dictionary) -> void:
	for segment: String in SEGMENTS:
		var junction: Dictionary = junctions.get(segment, {})
		states[segment] = {
			"brightness": float(junction.get("brightness", 0.0)), "current_a": float(junction.get("current_a", 0.0)),
			"lit": bool(junction.get("lit", false)), "overcurrent": bool(junction.get("overcurrent", false)),
		}
		_show_segment(segment)


func reset_visuals() -> void:
	_set_states({})


## The bars that light up, in the order of SEGMENTS, such as "ABC" for a 7.
func get_lit_segments() -> String:
	var lit: String = ""
	for segment: String in SEGMENTS:
		if states[segment]["lit"]:
			lit += segment
	return lit


# ---------------------------------------------------------------------------
# Circuit
# ---------------------------------------------------------------------------
func get_junctions() -> Array[Dictionary]:
	var junctions: Array[Dictionary] = []
	var forward_v: float = data.get_sim_float("forward_v", LightBehavior.DEFAULT_FORWARD_V)
	for segment: String in SEGMENTS:
		junctions.append({ "anode": segment, "cathode": COMMON, "curve": DiodeCurve.new(forward_v) })
	return junctions


func evaluate(solution: CircuitSolution) -> void:
	_set_states(solution.junctions.get(component.instance_id, {}))
	_report(solution)


func cut_power(solution: CircuitSolution) -> void:
	_set_states({})
	_report(solution)


## Under the same name as an LED, so that a segment without a resistor gives the same warning.
func _report(solution: CircuitSolution) -> void:
	solution.report(LightBehavior.STATE, component, {
		"lit": not get_lit_segments().is_empty(),
		"overcurrent": states.values().any(func(state: Dictionary) -> bool: return state["overcurrent"]),
		"channels": states.duplicate(true),
	})
