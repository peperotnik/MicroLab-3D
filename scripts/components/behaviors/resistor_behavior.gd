class_name ResistorBehavior
extends ComponentBehavior
## A resistor between its first two pins. The user sets its value; the JSON gives the default.

const RESISTANCE: StringName = &"resistance_ohm"
const DEFAULT_OHM: float = 220.0
const MIN_OHM: float = 1.0
const MAX_OHM: float = 10000000.0

## Digits 0 to 9 of the EIA color code. As a multiplier band they stand for 10^0 to 10^9.
const DIGIT_COLORS: Array[Color] = [
	Color(0.08, 0.08, 0.08), Color(0.45, 0.24, 0.10), Color(0.82, 0.14, 0.14),
	Color(0.92, 0.48, 0.10), Color(0.95, 0.82, 0.12), Color(0.12, 0.55, 0.22),
	Color(0.12, 0.30, 0.78), Color(0.52, 0.22, 0.68), Color(0.50, 0.50, 0.52),
	Color(0.95, 0.95, 0.93),
]
## Multiplier 0.1, and the tolerance band for 5 %.
const GOLD_COLOR := Color(0.74, 0.50, 0.12)
## Three value bands, then the tolerance band behind a wider gap.
const BAND_OFFSETS_MM: Array[float] = [-2.65, -0.95, 0.25, 2.65]
const BAND_WIDTH_MM: float = 0.72

## The body ends clear of the wire plugs, which stand on the leads.
const BODY_HALF_LENGTH_MM: float = 3.75
const BODY_STEPS: int = 60
const END_RADIUS_MM: float = 1.25
const END_ROUNDING_MM: float = 0.65
const WAIST_RADIUS_MM: float = 0.98
const WAIST_HALF_MM: float = 1.35
const AXIS_HEIGHT_MM: float = AxialLeads.AXIS_HEIGHT_MM

var resistance_ohm: float = DEFAULT_OHM

var _band_materials: Array[StandardMaterial3D] = []


func setup(instance: ComponentInstance) -> void:
	super(instance)
	set_resistance_ohm(get_default_ohm())


func get_default_ohm() -> float:
	return clampf(data.get_sim_float("resistance_ohm", DEFAULT_OHM), MIN_OHM, MAX_OHM)


func get_resistance_ohm() -> float:
	return resistance_ohm


## Limited to MIN_OHM - MAX_OHM.
func set_resistance_ohm(ohm: float) -> void:
	if not is_finite(ohm):
		return
	resistance_ohm = clampf(ohm, MIN_OHM, MAX_OHM)
	_update_bands()


## The bands show the value, and a name printed on top would contradict a changed one.
func has_top_label() -> bool:
	return false


## A lacquered body with thicker ends on two bent leads. Each band is a node with a material of its own.
func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	PartMesh.add_piece(parent, data, "Leads", _draw_leads)
	_band_materials.clear()
	for i: int in range(BAND_OFFSETS_MM.size()):
		var material := StandardMaterial3D.new()
		material.roughness = 0.6
		_band_materials.append(material)
		PartMesh.add_piece(parent, data, "ResistorBand_%d" % i, _draw_band.bind(i), material)
	_update_bands()


## The leads are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, _silk: PartMesh) -> void:
	var profile := PackedVector2Array([Vector2(0.0, -BODY_HALF_LENGTH_MM)])
	for step: int in BODY_STEPS + 1:
		var x: float = lerpf(-BODY_HALF_LENGTH_MM, BODY_HALF_LENGTH_MM, float(step) / BODY_STEPS)
		profile.append(Vector2(get_body_radius_mm(x), x))
	profile.append(Vector2(0.0, BODY_HALF_LENGTH_MM))
	body.at = AxialLeads.get_axis()
	body.lathe(PartMaterials.make(data.blockout_color, 0.62), profile, Vector3.ZERO, 32)


## A sleeve of paint that follows the shape of the body.
func _draw_band(band: PartMesh, index: int) -> void:
	const STEPS: int = 6
	var half: float = BAND_WIDTH_MM * 0.5
	var profile := PackedVector2Array()
	for step: int in STEPS + 1:
		var x: float = BAND_OFFSETS_MM[index] + lerpf(-half, half, float(step) / STEPS)
		profile.append(Vector2(get_body_radius_mm(x) + PartMesh.MARK_OFFSET_MM, x))
	band.at = AxialLeads.get_axis()
	band.lathe(PartMaterials.silk(), profile, Vector3.ZERO, 32)


func _draw_leads(leads: PartMesh) -> void:
	AxialLeads.draw(leads, data.dimensions_mm.x, BODY_HALF_LENGTH_MM)


## Radius of the body at a distance from its middle: a narrow waist between two round ends.
static func get_body_radius_mm(x_mm: float) -> float:
	var x: float = absf(x_mm)
	var round_from: float = BODY_HALF_LENGTH_MM - END_ROUNDING_MM
	if x > round_from:
		var share: float = minf((x - round_from) / END_ROUNDING_MM, 1.0)
		return END_RADIUS_MM - END_ROUNDING_MM * (1.0 - sqrt(1.0 - share * share))
	return lerpf(WAIST_RADIUS_MM, END_RADIUS_MM, smoothstep(WAIST_HALF_MM, WAIST_HALF_MM + 0.8, x))


func _update_bands() -> void:
	var colors: Array[Color] = get_band_colors(resistance_ohm)
	for i: int in range(_band_materials.size()):
		_band_materials[i].albedo_color = colors[i]


func get_shown_band_colors() -> Array[Color]:
	var colors: Array[Color] = []
	for material: StandardMaterial3D in _band_materials:
		colors.append(material.albedo_color)
	return colors


## The four EIA bands: two digits, multiplier and 5 % tolerance. Values with more digits show the nearest
## code, as on a real 4-band resistor.
static func get_band_colors(ohm: float) -> Array[Color]:
	var exponent: int = floori(log(ohm) / log(10.0) + 0.000001) - 1
	var digits: int = roundi(ohm / pow(10.0, exponent))
	if digits >= 100:
		digits = roundi(digits / 10.0)
		exponent += 1
	@warning_ignore("integer_division")
	return [
		DIGIT_COLORS[digits / 10], DIGIT_COLORS[digits % 10],
		GOLD_COLOR if exponent < 0 else DIGIT_COLORS[exponent], GOLD_COLOR,
	]


## "220 Ω", "4.7 kΩ" or "10 MΩ", with as many decimals as the value has, up to three.
static func format_ohm(ohm: float) -> String:
	var unit: Array = get_unit(ohm)
	return "%s %s" % [String.num(ohm / float(unit[1]), 3).trim_suffix(".0"), unit[0]]


## The unit a resistance is written in, as [symbol, ohms per unit].
static func get_unit(ohm: float) -> Array:
	if ohm >= 1000000.0:
		return ["MΩ", 1000000.0]
	if ohm >= 1000.0:
		return ["kΩ", 1000.0]
	return ["Ω", 1.0]


func get_value_spec(key: StringName) -> Dictionary:
	if key != RESISTANCE:
		return {}
	return {
		"undo_label": "Change Resistance", "range": Vector2(MIN_OHM, MAX_OHM), "changes_circuit": true,
	}


func get_value(_key: StringName) -> float:
	return resistance_ohm


func set_value(_key: StringName, value: float) -> void:
	set_resistance_ohm(value)


func format_value(_key: StringName) -> String:
	return format_ohm(resistance_ohm)


## Lets a click bring up its value while simulating.
func is_live_selectable() -> bool:
	return true


func get_snapshot() -> Dictionary:
	return { RESISTANCE: resistance_ohm }


func apply_snapshot(snapshot: Dictionary) -> void:
	set_resistance_ohm(snapshot[RESISTANCE])


func write_entry(entry: Dictionary) -> void:
	if not is_equal_approx(resistance_ohm, get_default_ohm()):
		entry["resistance_ohm"] = resistance_ohm


func read_entry(entry: Dictionary) -> void:
	set_resistance_ohm(float(entry.get("resistance_ohm", get_default_ohm())))


static func validate_entry(entry: Dictionary, part: ComponentData) -> String:
	if not entry.has("resistance_ohm"):
		return ""
	var ohm: Variant = entry["resistance_ohm"]
	if not is_finite_number(ohm) or float(ohm) < MIN_OHM or float(ohm) > MAX_OHM:
		return Loc.t("has a 'resistance_ohm' that is not a number from %d to %d.") % [MIN_OHM, MAX_OHM]
	if part != null and part.get_sim_type() != "resistor":
		return Loc.t("has 'resistance_ohm' but is not a resistor.")
	return ""


func get_resistor_sections() -> Array[Dictionary]:
	if data.pins.size() < 2:
		return []
	return [{ "a": data.pins[0]["id"], "b": data.pins[1]["id"], "ohm": resistance_ohm }]
