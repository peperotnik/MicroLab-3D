class_name Uln2003DriverBehavior
extends ComponentBehavior
## 4-channel open-collector Darlington stepper driver board (ULN2003A) with internal COM-VCC
## flyback clamp (0.05 ohm), finite-impedance sinking outputs (R_on = 2.0 ohm, V_sat = 0.7 V),
## and 4 per-instance red SMD phase LEDs (A, B, C, D).

const SIM_TYPE: String = "uln2003_driver"
const STATE: StringName = &"uln2003_driver"

const CHANNEL_COUNT: int = 4
const CHANNEL_NAMES: PackedStringArray = ["A", "B", "C", "D"]
const INPUT_PINS: PackedStringArray = ["IN1", "IN2", "IN3", "IN4"]
const OUTPUT_PINS: PackedStringArray = ["OUT1", "OUT2", "OUT3", "OUT4"]

const DEFAULT_V_MIN_V: float = 4.5
const DEFAULT_V_SAT_V: float = 0.7
const DEFAULT_R_ON_OHM: float = 2.0
const DEFAULT_COM_OHM: float = 0.05
const DEFAULT_V_IH_V: float = 2.0
const DEFAULT_MAX_CHANNEL_MA: float = 500.0
const DEFAULT_V_MAX_BURN_V: float = 15.0
const MA_PER_A: float = 1000.0

## 3D geometry in mm (converted via Units inside PartMesh).
const PCB_TOP_MM: float = 1.6
const HOLE_X_MM: float = 14.0
const HOLE_Z_MM: float = 12.5
const HOLE_RADIUS_MM: float = 1.4
const HEADER_HEIGHT_MM: float = 2.54
const HEADER_TOP_MM: float = PCB_TOP_MM + HEADER_HEIGHT_MM
const JST_Z_MM: float = -11.5
const JST_WALL_H_MM: float = 3.0
const LED_Z_MM: float = 6.2
const LED_X_MM: Array[float] = [-6.0, -2.0, 2.0, 6.0]

const PCB_COLOR := Color(0.11, 0.36, 0.19)
const LED_OFF_COLOR := Color(0.24, 0.05, 0.05)
const LED_ON_COLOR := Color(0.95, 0.15, 0.12)
## Strictly below bloom threshold (~2.9) so LEDs glow crisply with zero parasitic bloom.
const LED_ENERGY: float = 2.2

var is_powered: bool = false
var vcc_v: float = 0.0
var channel_states: Array[bool] = [false, false, false, false]
var channel_currents_ma: Array[float] = [0.0, 0.0, 0.0, 0.0]
var led_materials: Array[StandardMaterial3D] = []

var _is_live: bool = false


func get_required_pins() -> PackedStringArray:
	return ["IN1", "IN2", "IN3", "IN4", "VCC", "GND", "OUT1", "OUT2", "OUT3", "OUT4", "COM"]


func parse_simulation(sim_raw: Dictionary, sim_clean: Dictionary, errors: PackedStringArray) -> bool:
	var defaults: Dictionary = {
		"v_min_v": DEFAULT_V_MIN_V,
		"v_sat_v": DEFAULT_V_SAT_V,
		"r_on_ohm": DEFAULT_R_ON_OHM,
		"com_ohm": DEFAULT_COM_OHM,
		"max_channel_ma": DEFAULT_MAX_CHANNEL_MA,
		"v_max_burn_v": DEFAULT_V_MAX_BURN_V,
	}
	for key: String in defaults:
		var value: Variant = sim_raw.get(key, defaults[key])
		if not is_finite_number(value) or float(value) <= 0.0:
			errors.append(Loc.t("'simulation.%s' must be a number > 0.") % key)
			return false
		sim_clean[key] = float(value)
	return true


# ---------------------------------------------------------------------------
# 3D Procedural Model (Green PCB, DIP-16 ULN2003A IC, Control & Power Headers,
# White 5-Pin JST-XH Output Header, 4 Per-Instance Red Phase LEDs A-D)
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	led_materials.clear()
	var base_mat := StandardMaterial3D.new()
	base_mat.roughness = 0.62
	base_mat.metallic = 0.0
	base_mat.emission_enabled = false
	for i: int in CHANNEL_COUNT:
		var mat := base_mat.duplicate() as StandardMaterial3D
		led_materials.append(mat)
		var x_mm: float = LED_X_MM[i]
		PartMesh.add_piece(
			parent, data, "PhaseLed_%s" % CHANNEL_NAMES[i],
			func(piece: PartMesh) -> void:
				piece.box(
					PartMaterials.white_plastic(), Vector3(1.1, 0.45, 0.9),
					Vector3(x_mm, PCB_TOP_MM + 0.52, LED_Z_MM), 0.12
				),
			mat
		)
	_show_leds()


## All 11 upright male header pins are built directly into the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var top: float = PCB_TOP_MM
	var hw: float = dims.x * 0.5
	var hd: float = dims.z * 0.5

	var white: Material = PartMaterials.silk()
	var white_plastic: Material = PartMaterials.white_plastic()
	var gold: Material = PartMaterials.gold()
	var tin: Material = PartMaterials.tin()
	var laser: Material = PartMaterials.laser()
	var epoxy: Material = PartMaterials.epoxy()
	var cavity: Material = PartMaterials.cavity()

	# Green matte PCB with 4 drilled corner mounting holes
	var outline := PackedVector2Array([
		Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(hw, hd), Vector2(-hw, hd),
	])
	var holes := PackedVector2Array([
		Vector2(-HOLE_X_MM, -HOLE_Z_MM),
		Vector2(HOLE_X_MM, -HOLE_Z_MM),
		Vector2(HOLE_X_MM, HOLE_Z_MM),
		Vector2(-HOLE_X_MM, HOLE_Z_MM),
	])
	body.drilled_board(
		PartMaterials.solder_mask(PCB_COLOR, 0.62), PartMaterials.board_edge(),
		outline, top, 0.0, holes, HOLE_RADIUS_MM
	)
	for h: Vector2 in holes:
		silk.disc(gold, HOLE_RADIUS_MM + 0.55, HOLE_RADIUS_MM, Vector3(h.x, top, h.y))

	# Centered 16-pin black DIP ULN2003A IC
	var ic_z: float = -1.5
	body.box(epoxy, Vector3(19.2, 3.2, 6.4), Vector3(0.0, top + 2.2, ic_z), 0.25)
	# Pin-1 semicircular notch on -X end
	body.cylinder(cavity, 0.9, 0.35, Vector3(-9.3, top + 3.65, ic_z), 0.0, 14)
	# 16 DIP tin legs (8 per long side)
	for i: int in 8:
		var lx: float = -8.89 + float(i) * 2.54
		for side: float in [-1.0, 1.0]:
			body.box(tin, Vector3(0.55, 1.2, 0.4), Vector3(lx, top + 0.6, ic_z + side * 3.65), 0.05)
			body.box(tin, Vector3(0.55, 0.35, 0.7), Vector3(lx, top + 1.15, ic_z + side * 3.45), 0.04)
	silk.text(laser, "ULN2003A", 1.35, Vector3(0.0, top + 3.8, ic_z), 15.0)

	# 4 red phase LED bases + 4 SMD current-limiting resistors + silkscreen A B C D
	for i: int in CHANNEL_COUNT:
		var lx: float = LED_X_MM[i]
		BoardDetails.led_base(body, lx, LED_Z_MM, top)
		BoardDetails.passive(body, lx, 3.8, top, false, false, 1.6)
		silk.text(white, CHANNEL_NAMES[i], 0.95, Vector3(lx, top, 8.0), 2.2)

	# Small SMD decoupling capacitor + power-enable jumper pad accent
	BoardDetails.passive(body, 12.2, -1.5, top, true, true, 1.8)
	BoardDetails.passive(body, -12.2, -1.5, top, true, true, 1.8)

	# 4-pin control input header strip (IN1..IN4) & 2-pin power header strip (VCC, GND)
	BoardDetails.header_strip(body, -9.5, 4, 12.4, top, HEADER_HEIGHT_MM)
	BoardDetails.header_strip(body, 6.35, 2, 12.4, top, HEADER_HEIGHT_MM)

	# White 5-pin JST-XH stepper output header along -Z (base top strictly at HEADER_TOP_MM = 4.14 mm
	# and outer shroud walls strictly clear of the 2.54 x 2.54 mm DuPont sleeve footprint around each pin)
	body.box(white_plastic, Vector3(14.4, HEADER_HEIGHT_MM, 4.4), Vector3(0.0, top + HEADER_HEIGHT_MM * 0.5, JST_Z_MM), 0.18)
	var wall_cy: float = HEADER_TOP_MM + JST_WALL_H_MM * 0.5
	# Back shroud wall (inner face at -13.00 mm < -12.77 mm sleeve limit)
	body.box(white_plastic, Vector3(14.4, JST_WALL_H_MM, 0.7), Vector3(0.0, wall_cy, -13.35), 0.12)
	# Left & right shroud walls (inner faces at +/-6.50 mm > 6.35 mm sleeve limit)
	body.box(white_plastic, Vector3(0.7, JST_WALL_H_MM, 4.4), Vector3(-6.85, wall_cy, JST_Z_MM), 0.12)
	body.box(white_plastic, Vector3(0.7, JST_WALL_H_MM, 4.4), Vector3(6.85, wall_cy, JST_Z_MM), 0.12)
	# Split front keying walls (inner face at -10.00 mm > -10.23 mm sleeve limit)
	body.box(white_plastic, Vector3(4.2, JST_WALL_H_MM, 0.7), Vector3(-5.1, wall_cy, -9.65), 0.12)
	body.box(white_plastic, Vector3(4.2, JST_WALL_H_MM, 0.7), Vector3(5.1, wall_cy, -9.65), 0.12)

	# All 11 upright male pins rising from HEADER_TOP_MM (4.14 mm) to pin pos_mm.y (9.14 mm)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		var pid: String = pin["id"]
		var is_output: bool = pid in ["OUT1", "OUT2", "OUT3", "OUT4", "COM"]
		BoardDetails.pin(body, tin if is_output else gold, pos_mm.x, pos_mm.z, HEADER_TOP_MM, pos_mm.y)
		if not is_output:
			silk.text(white, pid, 0.76, Vector3(pos_mm.x, top, pos_mm.z - 2.35), BoardDetails.LABEL_WIDTH_MM)

	# Crisp silkscreen labels
	silk.text(white, "28BYJ-48", 0.9, Vector3(0.0, top, -7.8), 11.0)
	silk.text(white, "ULN2003", 1.1, Vector3(12.2, top, 4.2), 7.0)
	silk.text(white, "5-12V", 0.8, Vector3(7.62, top, 14.9), 5.5)


func _show_leds() -> void:
	for i: int in mini(led_materials.size(), CHANNEL_COUNT):
		var mat: StandardMaterial3D = led_materials[i]
		if mat == null:
			continue
		var lit: bool = _is_live and is_powered and channel_states[i]
		mat.albedo_color = LED_ON_COLOR if lit else LED_OFF_COLOR
		mat.emission_enabled = lit
		mat.emission = LED_ON_COLOR if lit else Color.BLACK
		mat.emission_energy_multiplier = LED_ENERGY if lit else 0.0


# ---------------------------------------------------------------------------
# State & Deterministic Headless Getters
# ---------------------------------------------------------------------------
func reset_visuals() -> void:
	_is_live = false
	is_powered = false
	vcc_v = 0.0
	channel_states = [false, false, false, false]
	channel_currents_ma = [0.0, 0.0, 0.0, 0.0]
	_show_leds()


func is_driver_powered() -> bool:
	return is_powered


func get_uln2003_channel_states() -> Array[bool]:
	return channel_states.duplicate()


func get_uln2003_state() -> Dictionary:
	return {
		"powered": is_powered,
		"vcc_v": vcc_v,
		"channels": channel_states.duplicate(),
		"currents_ma": channel_currents_ma.duplicate(),
	}


func is_live_selectable() -> bool:
	return true


func get_readouts() -> Dictionary:
	if not _is_live:
		return {}
	var active_labels: PackedStringArray = []
	for i: int in CHANNEL_COUNT:
		active_labels.append("%s:%s" % [CHANNEL_NAMES[i], "1" if channel_states[i] else "0"])
	return {
		"UlnPowerLabel": "%.2f V · %s" % [vcc_v, tr("ON") if is_powered else tr("OFF")],
		"UlnPhasesLabel": " ".join(active_labels),
	}


# ---------------------------------------------------------------------------
# Circuit Hooks (Internal COM-VCC Clamp + Open-Collector Darlington Descriptor)
# ---------------------------------------------------------------------------
func get_resistor_sections() -> Array[Dictionary]:
	return [{
		"a": "COM",
		"b": "VCC",
		"ohm": data.get_sim_float("com_ohm", DEFAULT_COM_OHM),
	}]


func get_uln2003_driver() -> Dictionary:
	return {
		"vcc": "VCC",
		"gnd": "GND",
		"com": "COM",
		"inputs": INPUT_PINS,
		"outputs": OUTPUT_PINS,
		"v_min_v": data.get_sim_float("v_min_v", DEFAULT_V_MIN_V),
		"v_sat_v": data.get_sim_float("v_sat_v", DEFAULT_V_SAT_V),
		"r_on_ohm": data.get_sim_float("r_on_ohm", DEFAULT_R_ON_OHM),
		"v_ih_v": DEFAULT_V_IH_V,
		"max_channel_ma": data.get_sim_float("max_channel_ma", DEFAULT_MAX_CHANNEL_MA),
		"v_max_burn_v": data.get_sim_float("v_max_burn_v", DEFAULT_V_MAX_BURN_V),
	}


func evaluate(solution: CircuitSolution) -> void:
	_is_live = true
	var solved: Dictionary = solution.uln2003_drivers.get(component.instance_id, {})
	if solved.is_empty():
		var diff_vcc: float = CircuitSolution.get_difference_v(
			solution.get_pin_state(component.instance_id, "VCC"),
			solution.get_pin_state(component.instance_id, "GND")
		)
		vcc_v = 0.0 if is_nan(diff_vcc) else diff_vcc
		is_powered = false
		channel_states = [false, false, false, false]
		channel_currents_ma = [0.0, 0.0, 0.0, 0.0]
	else:
		is_powered = bool(solved["powered"])
		vcc_v = float(solved["vcc_v"])
		channel_states = (solved["channels"] as Array[bool]).duplicate()
		channel_currents_ma = (solved["currents_ma"] as Array[float]).duplicate()
	_show_leds()
	solution.report(STATE, component, get_uln2003_state())


func cut_power(solution: CircuitSolution) -> void:
	_is_live = true
	is_powered = false
	vcc_v = 0.0
	channel_states = [false, false, false, false]
	channel_currents_ma = [0.0, 0.0, 0.0, 0.0]
	_show_leds()
	solution.report(STATE, component, get_uln2003_state())
