class_name Dht22Behavior
extends ComponentBehavior
## Classic white AM2302 / DHT22 digital temperature and relative humidity sensor.
## Single-wire digital protocol on DATA (VCC, DATA, NC, GND on 2.54 mm THT leads; NC unused).
## Valid readings require VCC within 3.3..5.5 V relative to GND, valid common GND with the
## reading MCU, and DATA electrically connected without a hard bus conflict.
##
## Persistence & res:// safety:
## - Editing outside Sim [P] pushes coalesced Undo/Redo and persists optional temperature_c /
##   humidity_pct in .microlab.json.
## - Editing during Sim [P] on a loaded res:// example uses keeps_examples = true so it never
##   marks the project dirty, triggers copy-on-edit, or spams autosave.

const SIM_TYPE: String = "dht22"
const STATE: StringName = &"dht22"
## Distinct Inspector value keys so DS18B20's non-lazy slider stays hidden for DHT22.
const DHT_TEMPERATURE: StringName = &"dht_temperature_c"
const DHT_HUMIDITY: StringName = &"dht_humidity_pct"

const MIN_TEMP_C: float = -40.0
const MAX_TEMP_C: float = 80.0
const DEFAULT_TEMP_C: float = 22.5
const MIN_HUMIDITY_PCT: float = 0.0
const MAX_HUMIDITY_PCT: float = 100.0
const DEFAULT_HUMIDITY_PCT: float = 45.0
const DEFAULT_MIN_V: float = 3.3
const DEFAULT_MAX_V: float = 5.5

## Weather-station quick presets: [name, temp_c, humidity_pct].
const PRESET_COLD := Vector2(-5.0, 35.0)
const PRESET_ROOM := Vector2(22.5, 45.0)
const PRESET_TROPICAL := Vector2(34.0, 85.0)

## 3D geometry in millimeters (converted via Units inside PartMesh).
const BODY_BOTTOM_MM: float = 8.0
const BODY_TOP_MM: float = 28.0
const BODY_WIDTH_MM: float = 15.0
const BODY_DEPTH_MM: float = 7.6
const TAB_TOP_MM: float = 33.0
const TAB_WIDTH_MM: float = 11.2
const TAB_THICKNESS_MM: float = 1.8
const TAB_HOLE_RADIUS_MM: float = 1.5
const LEAD_WIDTH_MM: float = 0.55
const WIRE_EXIT_RADIUS_MM: float = 9.0

var temperature_c: float = DEFAULT_TEMP_C
var humidity_pct: float = DEFAULT_HUMIDITY_PCT
var is_powered: bool = false
var vcc_v: float = 0.0
var is_readable: bool = false


func get_required_pins() -> PackedStringArray:
	return ["VCC", "DATA", "NC", "GND"]


func parse_simulation(
	sim_raw: Dictionary, sim_clean: Dictionary, errors: PackedStringArray
) -> bool:
	var min_t: float = float(sim_raw.get("min_temp_c", MIN_TEMP_C))
	var max_t: float = float(sim_raw.get("max_temp_c", MAX_TEMP_C))
	var def_t: float = float(sim_raw.get("default_temp_c", DEFAULT_TEMP_C))
	if not (is_finite(min_t) and is_finite(max_t) and is_finite(def_t)):
		errors.append(Loc.t("'simulation' DHT22 temperature limits must be finite numbers."))
		return false
	if min_t < MIN_TEMP_C or max_t > MAX_TEMP_C or min_t >= max_t or def_t < min_t or def_t > max_t:
		errors.append(Loc.t("'simulation' DHT22 temperature range must stay within -40 to 80 °C."))
		return false
	var min_h: float = float(sim_raw.get("min_humidity_pct", MIN_HUMIDITY_PCT))
	var max_h: float = float(sim_raw.get("max_humidity_pct", MAX_HUMIDITY_PCT))
	var def_h: float = float(sim_raw.get("default_humidity_pct", DEFAULT_HUMIDITY_PCT))
	if not (is_finite(min_h) and is_finite(max_h) and is_finite(def_h)):
		errors.append(Loc.t("'simulation' DHT22 humidity limits must be finite numbers."))
		return false
	if min_h < MIN_HUMIDITY_PCT or max_h > MAX_HUMIDITY_PCT or min_h >= max_h or def_h < min_h or def_h > max_h:
		errors.append(Loc.t("'simulation' DHT22 humidity range must stay within 0 to 100 %."))
		return false
	sim_clean["min_temp_c"] = min_t
	sim_clean["max_temp_c"] = max_t
	sim_clean["default_temp_c"] = def_t
	sim_clean["min_humidity_pct"] = min_h
	sim_clean["max_humidity_pct"] = max_h
	sim_clean["default_humidity_pct"] = def_h
	sim_clean["min_v"] = float(sim_raw.get("min_v", DEFAULT_MIN_V))
	sim_clean["max_v"] = float(sim_raw.get("max_v", DEFAULT_MAX_V))
	return true


func setup(instance: ComponentInstance) -> void:
	super(instance)
	temperature_c = get_default_temp_c()
	humidity_pct = get_default_humidity_pct()


# ---------------------------------------------------------------------------
# 3D Procedural Model (matte off-white AM2302 housing, vented front grille,
# top mounting tab with real circular hole, and 4 bottom 2.54 mm THT leads)
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


func get_wire_exit_radius_mm() -> float:
	return WIRE_EXIT_RADIUS_MM


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	PartMesh.add_piece(parent, data, "Leads", _draw_leads)


## The four bottom THT leads are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	# Matte off-white plastic (roughness 0.72, metallic 0.0, emission_enabled = false)
	var shell: Material = PartMaterials.white_plastic()
	var trim: Material = PartMaterials.make(Color(0.74, 0.75, 0.74), 0.76)
	var cavity: Material = PartMaterials.cavity()
	var ink: Material = PartMaterials.make(Color(0.24, 0.27, 0.30), 0.78)

	var body_h: float = BODY_TOP_MM - BODY_BOTTOM_MM
	var body_mid_y: float = (BODY_BOTTOM_MM + BODY_TOP_MM) * 0.5
	var back_z: float = -BODY_DEPTH_MM * 0.5
	var front_z: float = BODY_DEPTH_MM * 0.5

	# Core rectangular shell behind the recessed front grille
	var core_depth: float = BODY_DEPTH_MM - 0.75
	body.box(
		shell,
		Vector3(BODY_WIDTH_MM, body_h, core_depth),
		Vector3(0.0, body_mid_y, back_z + core_depth * 0.5),
		0.18
	)

	# Dark interior cavity visible through the front vented louvers
	var grille_w: float = 11.0
	var grille_h: float = 13.4
	var grille_mid_y: float = 17.4
	var cavity_z: float = back_z + core_depth
	body.box(
		cavity,
		Vector3(grille_w - 0.1, grille_h - 0.1, 0.30),
		Vector3(0.0, grille_mid_y, cavity_z + 0.15)
	)

	# Front bezel around the recessed vented grille (flush to front_z)
	var bezel_d: float = front_z - cavity_z
	var bezel_mid_z: float = cavity_z + bezel_d * 0.5
	var side_w: float = (BODY_WIDTH_MM - grille_w) * 0.5
	var bot_h: float = (grille_mid_y - grille_h * 0.5) - BODY_BOTTOM_MM
	var top_h: float = BODY_TOP_MM - (grille_mid_y + grille_h * 0.5)
	for side: float in [-1.0, 1.0]:
		body.box(
			shell,
			Vector3(side_w, body_h, bezel_d),
			Vector3(side * (grille_w + side_w) * 0.5, body_mid_y, bezel_mid_z)
		)
	body.box(
		shell,
		Vector3(grille_w, bot_h, bezel_d),
		Vector3(0.0, BODY_BOTTOM_MM + bot_h * 0.5, bezel_mid_z)
	)
	body.box(
		shell,
		Vector3(grille_w, top_h, bezel_d),
		Vector3(0.0, BODY_TOP_MM - top_h * 0.5, bezel_mid_z)
	)

	# 4x5 front vented grille louvers (3 vertical ribs + 4 horizontal ribs)
	var louver_d: float = 0.42
	var louver_mid_z: float = front_z - louver_d * 0.5
	for i: int in [-1, 0, 1]:
		body.box(
			trim,
			Vector3(0.65, grille_h, louver_d),
			Vector3(float(i) * (grille_w / 4.0), grille_mid_y, louver_mid_z)
		)
	for j: int in 4:
		var y_rib: float = (grille_mid_y - grille_h * 0.5) + (float(j + 1) / 5.0) * grille_h
		body.box(
			trim,
			Vector3(grille_w, 0.65, louver_d),
			Vector3(0.0, y_rib, louver_mid_z)
		)

	# Top mounting tab with real circular mounting hole (flush with back wall, narrower at top +Y)
	var tab_h: float = TAB_TOP_MM - BODY_TOP_MM
	var tab_mid_y: float = BODY_TOP_MM + tab_h * 0.5
	# Under Basis(Vector3.RIGHT, +PI/2): local +Y -> +Z (thickness), local +Z -> -Y (down)
	var tab_outline := PackedVector2Array([
		Vector2(-TAB_WIDTH_MM * 0.5, tab_h * 0.5),
		Vector2(TAB_WIDTH_MM * 0.5, tab_h * 0.5),
		Vector2(TAB_WIDTH_MM * 0.5 - 1.2, -tab_h * 0.5),
		Vector2(-TAB_WIDTH_MM * 0.5 + 1.2, -tab_h * 0.5),
	])
	body.at = Transform3D(
		Basis(Vector3.RIGHT, PI * 0.5),
		Vector3(0.0, tab_mid_y, back_z)
	)
	body.drilled_board(
		shell, shell, tab_outline, TAB_THICKNESS_MM, 0.0,
		PackedVector2Array([Vector2(0.0, -0.2)]), TAB_HOLE_RADIUS_MM
	)
	body.at = Transform3D.IDENTITY

	# Crisp AM2302 / DHT22 marking on the top front band above the grille
	silk.at = Transform3D(
		Basis(Vector3.RIGHT, PI * 0.5),
		Vector3(0.0, BODY_TOP_MM - top_h * 0.5, front_z)
	)
	silk.text(ink, "DHT22", 1.55, Vector3(0.0, 0.0, 0.0), 8.5)
	silk.at = Transform3D.IDENTITY


func _draw_leads(leads: PartMesh) -> void:
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		leads.box(
			PartMaterials.tin(),
			Vector3(LEAD_WIDTH_MM, BODY_BOTTOM_MM + 0.2, LEAD_WIDTH_MM),
			Vector3(pos_mm.x, (BODY_BOTTOM_MM + 0.2) * 0.5, pos_mm.z)
		)


# ---------------------------------------------------------------------------
# Headless Environment API, Persistence & Undo/Redo
# ---------------------------------------------------------------------------
func get_default_temp_c() -> float:
	return data.get_sim_float("default_temp_c", DEFAULT_TEMP_C) if data != null else DEFAULT_TEMP_C


func get_default_humidity_pct() -> float:
	return data.get_sim_float("default_humidity_pct", DEFAULT_HUMIDITY_PCT) if data != null else DEFAULT_HUMIDITY_PCT


func get_temp_range() -> Vector2:
	if data == null:
		return Vector2(MIN_TEMP_C, MAX_TEMP_C)
	return Vector2(
		data.get_sim_float("min_temp_c", MIN_TEMP_C),
		data.get_sim_float("max_temp_c", MAX_TEMP_C)
	)


func get_humidity_range() -> Vector2:
	if data == null:
		return Vector2(MIN_HUMIDITY_PCT, MAX_HUMIDITY_PCT)
	return Vector2(
		data.get_sim_float("min_humidity_pct", MIN_HUMIDITY_PCT),
		data.get_sim_float("max_humidity_pct", MAX_HUMIDITY_PCT)
	)


func get_temperature_c() -> float:
	return temperature_c


func get_humidity_pct() -> float:
	return humidity_pct


func set_temperature_c(temp_c: float) -> void:
	if not is_finite(temp_c):
		return
	var r: Vector2 = get_temp_range()
	var clamped: float = clampf(temp_c, r.x, r.y)
	if is_equal_approx(clamped, temperature_c):
		return
	temperature_c = clamped
	if component != null:
		component.temperature_changed.emit(temperature_c)


func set_humidity_pct(hum_pct: float) -> void:
	if not is_finite(hum_pct):
		return
	var r: Vector2 = get_humidity_range()
	var clamped: float = clampf(hum_pct, r.x, r.y)
	if is_equal_approx(clamped, humidity_pct):
		return
	humidity_pct = clamped


func set_environment(temp_c: float, hum_pct: float) -> void:
	set_temperature_c(temp_c)
	set_humidity_pct(hum_pct)


func get_dht22_state() -> Dictionary:
	return {
		"powered": is_powered,
		"vcc_v": vcc_v,
		"readable": is_readable,
		"temperature_c": temperature_c,
		"humidity_pct": humidity_pct,
	}


func get_value_spec(key: StringName) -> Dictionary:
	if key == DHT_TEMPERATURE:
		return {
			"undo_label": tr("Adjust Temperature"),
			"range": get_temp_range(),
			"changes_circuit": false,
			"keeps_examples": true,
		}
	if key == DHT_HUMIDITY:
		return {
			"undo_label": tr("Adjust Humidity"),
			"range": get_humidity_range(),
			"changes_circuit": false,
			"keeps_examples": true,
		}
	return {}


func get_value(key: StringName) -> float:
	if key == DHT_TEMPERATURE:
		return temperature_c
	if key == DHT_HUMIDITY:
		return humidity_pct
	return 0.0


func set_value(key: StringName, value: float) -> void:
	if key == DHT_TEMPERATURE:
		set_temperature_c(value)
	elif key == DHT_HUMIDITY:
		set_humidity_pct(value)


func format_value(key: StringName) -> String:
	if key == DHT_TEMPERATURE:
		return "%.1f °C" % temperature_c
	if key == DHT_HUMIDITY:
		return "%.1f %%" % humidity_pct
	return ""


func get_readouts() -> Dictionary:
	var status_text: String = tr("Unpowered")
	if is_readable:
		status_text = tr("Ready (%.1f V)") % vcc_v
	elif is_powered:
		status_text = tr("DATA bus conflict")
	return {
		"Dht22StatusLabel": status_text,
	}


func is_live_selectable() -> bool:
	return true


func get_snapshot() -> Dictionary:
	return {
		DHT_TEMPERATURE: temperature_c,
		DHT_HUMIDITY: humidity_pct,
	}


func apply_snapshot(snapshot: Dictionary) -> void:
	if snapshot.has(DHT_TEMPERATURE):
		set_temperature_c(float(snapshot[DHT_TEMPERATURE]))
	if snapshot.has(DHT_HUMIDITY):
		set_humidity_pct(float(snapshot[DHT_HUMIDITY]))


func write_entry(entry: Dictionary) -> void:
	if not CommandHistory.is_same_number(temperature_c, get_default_temp_c()):
		entry["temperature_c"] = snappedf(temperature_c, 0.0001)
	if not CommandHistory.is_same_number(humidity_pct, get_default_humidity_pct()):
		entry["humidity_pct"] = snappedf(humidity_pct, 0.0001)


func read_entry(entry: Dictionary) -> void:
	set_temperature_c(float(entry.get("temperature_c", get_default_temp_c())))
	set_humidity_pct(float(entry.get("humidity_pct", get_default_humidity_pct())))


static func validate_entry(entry: Dictionary, part: ComponentData) -> String:
	if entry.has("temperature_c") and part != null and part.get_sim_type() == SIM_TYPE:
		var raw_t: Variant = entry["temperature_c"]
		if not is_finite_number(raw_t):
			return Loc.t("has non-numeric 'temperature_c'.")
		var t: float = float(raw_t)
		var min_t: float = part.get_sim_float("min_temp_c", MIN_TEMP_C)
		var max_t: float = part.get_sim_float("max_temp_c", MAX_TEMP_C)
		if t < min_t or t > max_t:
			return Loc.t("has a 'temperature_c' outside %.1f to %.1f.") % [min_t, max_t]
	if entry.has("humidity_pct"):
		var raw_h: Variant = entry["humidity_pct"]
		if not is_finite_number(raw_h):
			return Loc.t("has non-numeric 'humidity_pct'.")
		var h: float = float(raw_h)
		var min_h: float = MIN_HUMIDITY_PCT
		var max_h: float = MAX_HUMIDITY_PCT
		if part != null:
			if part.get_sim_type() != SIM_TYPE:
				return Loc.t("has 'humidity_pct' but is not a DHT22 sensor.")
			min_h = part.get_sim_float("min_humidity_pct", MIN_HUMIDITY_PCT)
			max_h = part.get_sim_float("max_humidity_pct", MAX_HUMIDITY_PCT)
		if h < min_h or h > max_h:
			return Loc.t("has a 'humidity_pct' outside %.1f to %.1f.") % [min_h, max_h]
	return ""


# ---------------------------------------------------------------------------
# Circuit Simulation Evaluation
# ---------------------------------------------------------------------------
func reset_visuals() -> void:
	is_powered = false
	vcc_v = 0.0
	is_readable = false


func link(topology: CircuitTopology) -> Variant:
	return {
		"data": topology.find_pin(component.instance_id, "DATA"),
		"gnd": topology.find_pin(component.instance_id, "GND"),
	}


func evaluate(solution: CircuitSolution) -> void:
	var links: Dictionary = solution.topology.links[component.instance_id]
	var data_root: String = String(links["data"])
	var vcc_st: Dictionary = solution.get_pin_state(component.instance_id, "VCC")
	var gnd_st: Dictionary = solution.get_pin_state(component.instance_id, "GND")
	var diff_v: float = CircuitSolution.get_difference_v(vcc_st, gnd_st)
	vcc_v = 0.0 if is_nan(diff_v) else diff_v
	var min_v: float = data.get_sim_float("min_v", DEFAULT_MIN_V)
	var max_v: float = data.get_sim_float("max_v", DEFAULT_MAX_V)
	is_powered = (
		not solution.dead_parts.has(component.instance_id)
		and not is_nan(diff_v)
		and diff_v >= min_v - CircuitSolution.MIN_V_TOLERANCE_V
		and diff_v <= max_v + CompatibilityChecker.OVER_TOLERANCE_V
	)
	is_readable = is_powered and not solution.held_roots.has(data_root)
	_report(solution)


func cut_power(solution: CircuitSolution) -> void:
	is_powered = false
	vcc_v = 0.0
	is_readable = false
	_report(solution)


func _report(solution: CircuitSolution) -> void:
	solution.report(STATE, component, get_dht22_state())
