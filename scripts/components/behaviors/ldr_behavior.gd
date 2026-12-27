class_name LdrBehavior
extends ComponentBehavior
## A photoresistor: the more light the user puts on it, the less resistance it has.

const LIGHT: StringName = &"light_level"
const SIM_TYPE: String = "ldr"
const DEFAULT_LIGHT: float = 0.5
const DEFAULT_DARK_OHM: float = 1000000.0
const DEFAULT_BRIGHT_OHM: float = 500.0
## At a light level of 0.5, like a room.
const ROOM_OHM: float = 10000.0

const HEAD_BOTTOM_MM: float = LightBehavior.FLANGE_MM
const HEAD_RADIUS_MM: float = 2.55
## The disc is cut flat on two sides.
const FLAT_Z_MM: float = 2.15
const LEAD_RADIUS_MM: float = 0.25
const TRACK_WIDTH_MM: float = 0.24
const TRACK_ROWS: int = 6
const TRACK_PITCH_MM: float = 0.56

## 0.0 is dark and 1.0 bright. Saved user data: Stop never resets it.
var light_level: float = DEFAULT_LIGHT


func get_required_pins() -> PackedStringArray:
	return ["PIN1", "PIN2"]


func parse_simulation(sim_raw: Dictionary, sim_clean: Dictionary, errors: PackedStringArray) -> bool:
	var dark: Variant = sim_raw.get("resistance_dark_ohm", DEFAULT_DARK_OHM)
	var bright: Variant = sim_raw.get("resistance_bright_ohm", DEFAULT_BRIGHT_OHM)
	if (
		not is_finite_number(dark) or not is_finite_number(bright)
		or float(bright) <= 0.0 or float(bright) >= ROOM_OHM or float(dark) <= ROOM_OHM
	):
		errors.append(Loc.t("'simulation.resistance_bright_ohm' must be below %d and 'resistance_dark_ohm' above it.") % ROOM_OHM)
		return false
	var light: Variant = sim_raw.get("default_light", DEFAULT_LIGHT)
	if not is_finite_number(light) or float(light) < 0.0 or float(light) > 1.0:
		errors.append(Loc.t("'simulation.default_light' must be a number from 0.0 to 1.0."))
		return false
	sim_clean["resistance_dark_ohm"] = float(dark)
	sim_clean["resistance_bright_ohm"] = float(bright)
	sim_clean["default_light"] = float(light)
	return true


# ---------------------------------------------------------------------------
# Look
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


func get_wire_exit_radius_mm() -> float:
	return HEAD_RADIUS_MM + LightBehavior.WIRE_EXIT_RADIUS_MM - LightBehavior.LENS_RADIUS_MM


## The head is as high above the bench as that of an LED, so the plugs of wires fit under it.
func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	PartMesh.add_piece(parent, data, "Leads", _draw_leads)


## The leads are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


## A ceramic disc with a clear-coated face: two tinned halves, and between them the track of cadmium sulfide that winds from one
## side to the other.
func _draw(body: PartMesh, silk: PartMesh) -> void:
	var ceramic: Material = PartMaterials.make(data.blockout_color, 0.85)
	var track: Material = PartMaterials.make(Color(0.42, 0.13, 0.055), 0.9)
	var height: float = data.dimensions_mm.y - PartMesh.MARK_OFFSET_MM - HEAD_BOTTOM_MM
	var flat_deg: float = rad_to_deg(asin(FLAT_Z_MM / HEAD_RADIUS_MM))
	var outline: PackedVector2Array = PartMesh.arc(HEAD_RADIUS_MM, -flat_deg, flat_deg, 20)
	outline.append_array(PartMesh.arc(HEAD_RADIUS_MM, 180.0 - flat_deg, 180.0 + flat_deg, 20))
	body.prism(ceramic, outline, height, Vector3(0.0, HEAD_BOTTOM_MM, 0.0), 0.15)
	var top: float = HEAD_BOTTOM_MM + height
	for side: float in [-1.0, 1.0]:
		silk.disc(PartMaterials.tin(), 0.42, 0.0, Vector3(side * 2.02, top, 0.0), 16)
	for row: int in TRACK_ROWS:
		var z: float = (row - (TRACK_ROWS - 1) * 0.5) * TRACK_PITCH_MM
		var reach: float = minf(sqrt(pow(HEAD_RADIUS_MM - 0.35, 2.0) - z * z), 1.45)
		silk.mark(track, Vector2(reach * 2.0, TRACK_WIDTH_MM), Vector3(0.0, top, z))
		if row < TRACK_ROWS - 1:
			var next_z: float = z + TRACK_PITCH_MM
			var next_reach: float = minf(sqrt(pow(HEAD_RADIUS_MM - 0.35, 2.0) - next_z * next_z), 1.45)
			var side: float = 1.0 if row % 2 == 0 else -1.0
			silk.mark(
				track, Vector2(TRACK_WIDTH_MM, TRACK_PITCH_MM - TRACK_WIDTH_MM),
				Vector3(side * (minf(reach, next_reach) - TRACK_WIDTH_MM * 0.5), top, z + TRACK_PITCH_MM * 0.5)
			)


## Straight leads from the bench up into the disc.
func _draw_leads(leads: PartMesh) -> void:
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		var inward: float = -signf(pos_mm.x) * 0.5
		leads.tube(PartMaterials.tin(), PackedVector3Array([
			Vector3(pos_mm.x, 0.0, pos_mm.z), Vector3(pos_mm.x, HEAD_BOTTOM_MM - 0.9, pos_mm.z),
			Vector3(pos_mm.x + inward, HEAD_BOTTOM_MM + 0.2, pos_mm.z),
		]), LEAD_RADIUS_MM, 12)


# ---------------------------------------------------------------------------
# Value
# ---------------------------------------------------------------------------
func setup(instance: ComponentInstance) -> void:
	super(instance)
	light_level = get_default_light()


func get_default_light() -> float:
	return clampf(data.get_sim_float("default_light", DEFAULT_LIGHT), 0.0, 1.0)


func set_light_level(level: float) -> void:
	if is_finite(level):
		light_level = clampf(level, 0.0, 1.0)


func get_resistance_ohm() -> float:
	return get_ohm_at(
		light_level, data.get_sim_float("resistance_dark_ohm", DEFAULT_DARK_OHM),
		data.get_sim_float("resistance_bright_ohm", DEFAULT_BRIGHT_OHM)
	)


## A parabola through the logarithms of the three resistances, so the curve has no kink at ROOM_OHM.
static func get_ohm_at(level: float, dark_ohm: float, bright_ohm: float) -> float:
	var to_room: float = log(ROOM_OHM / dark_ohm)
	var to_bright: float = log(bright_ohm / dark_ohm)
	return dark_ohm * exp(level * (4.0 * to_room - to_bright) + level * level * (2.0 * to_bright - 4.0 * to_room))


func get_value_spec(key: StringName) -> Dictionary:
	if key != LIGHT:
		return {}
	return {
		"undo_label": tr("Adjust Light Level"), "range": Vector2(0.0, 1.0), "changes_circuit": true, "keeps_examples": true,
	}


func get_value(_key: StringName) -> float:
	return light_level


func set_value(_key: StringName, value: float) -> void:
	set_light_level(value)


## "50% · 10 kΩ", with three digits of the resistance.
func format_value(_key: StringName) -> String:
	var ohm: float = get_resistance_ohm()
	var digit: float = pow(10.0, floorf(log(ohm) / log(10.0) + 0.000001) - 2.0)
	return "%d%% · %s" % [roundi(light_level * 100.0), ResistorBehavior.format_ohm(roundf(ohm / digit) * digit)]


func is_live_selectable() -> bool:
	return true


func get_snapshot() -> Dictionary:
	return { LIGHT: light_level }


func apply_snapshot(snapshot: Dictionary) -> void:
	set_light_level(float(snapshot[LIGHT]))


func write_entry(entry: Dictionary) -> void:
	if not CommandHistory.is_same_number(light_level, get_default_light()):
		entry["light_level"] = snappedf(light_level, 0.0001)


func read_entry(entry: Dictionary) -> void:
	set_light_level(float(entry.get("light_level", get_default_light())))


static func validate_entry(entry: Dictionary, part: ComponentData) -> String:
	if not entry.has("light_level"):
		return ""
	var level: Variant = entry["light_level"]
	if not is_finite_number(level) or float(level) < 0.0 or float(level) > 1.0:
		return Loc.t("has a 'light_level' that is not a number from 0.0 to 1.0.")
	if part != null and part.get_sim_type() != SIM_TYPE:
		return Loc.t("has 'light_level' but is not a photoresistor.")
	return ""


func get_resistor_sections() -> Array[Dictionary]:
	return [{ "a": "PIN1", "b": "PIN2", "ohm": get_resistance_ohm() }]
