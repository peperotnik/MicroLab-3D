class_name L298nDriverBehavior
extends ComponentBehavior
## Dual H-bridge motor driver module (L298N) with onboard 5 V regulator, internal flyback clamp diodes,
## finite-impedance output stages, and live supply current reflection on VMS-GND.

const SIM_TYPE: String = "l298n_driver"
const STATE: StringName = &"l298n_driver"

const MODE_OFF: String = "OFF"
const MODE_COAST: String = "COAST"
const MODE_BRAKE: String = "BRAKE"
const MODE_FWD: String = "FWD"
const MODE_REV: String = "REV"

const DEFAULT_V_MIN_V: float = 4.5
const DEFAULT_V_REG_MIN_V: float = 6.5
const DEFAULT_V_5V_MIN_V: float = 4.5
const DEFAULT_V_DROP_V: float = 1.4
const DEFAULT_R_ON_OHM: float = 1.5
const DEFAULT_V_IH_V: float = 2.0
const DEFAULT_QUIESCENT_MA: float = 25.0
const DEFAULT_MAX_CHANNEL_MA: float = 2000.0
const DEFAULT_V_MAX_BURN_V: float = 28.0
## Effectively open circuit when unpowered or idle.
const IDLE_OHM: float = 100000000.0
const MA_PER_A: float = 1000.0

## 3D geometry in mm (converted via Units inside PartMesh).
const PCB_TOP_MM: float = 1.6
const HOLE_OFFSET_MM: float = 18.5
const HOLE_RADIUS_MM: float = 1.5
const TERM_HEIGHT_MM: float = 9.0
const TERM_TOP_MM: float = PCB_TOP_MM + TERM_HEIGHT_MM
const HEADER_HEIGHT_MM: float = 2.54
const HEADER_TOP_MM: float = PCB_TOP_MM + HEADER_HEIGHT_MM
const LED_POS_MM := Vector2(10.4, 11.2)

const PCB_COLOR := Color(0.56, 0.06, 0.055)
const HEATSINK_COLOR := Color(0.06, 0.065, 0.075)
const TERMINAL_COLOR := Color(0.07, 0.28, 0.58)
const SCREW_COLOR := Color(0.66, 0.68, 0.70)
const CAP_SLEEVE_COLOR := Color(0.06, 0.07, 0.12)
const LED_OFF_COLOR := Color(0.24, 0.05, 0.05)
const LED_ON_COLOR := Color(0.95, 0.15, 0.12)
## Subtle red power LED glow strictly below bloom threshold (2.9) -> zero parasitic bloom.
const LED_ENERGY: float = 2.2

var is_powered: bool = false
var vms_v: float = 0.0
var logic_5v_v: float = 0.0
var channels: Array[Dictionary] = []
var led_material: StandardMaterial3D = null

var _is_live: bool = false
var _supply_load_ohm: float = IDLE_OHM


func _init() -> void:
	_reset_channel_states()


func get_required_pins() -> PackedStringArray:
	return [
		"VMS", "GND", "5V",
		"OUT1", "OUT2", "OUT3", "OUT4",
		"ENA", "IN1", "IN2", "IN3", "IN4", "ENB",
	]


func parse_simulation(sim_raw: Dictionary, sim_clean: Dictionary, errors: PackedStringArray) -> bool:
	var defaults: Dictionary = {
		"v_min_v": DEFAULT_V_MIN_V,
		"v_reg_min_v": DEFAULT_V_REG_MIN_V,
		"v_5v_min_v": DEFAULT_V_5V_MIN_V,
		"v_drop_v": DEFAULT_V_DROP_V,
		"r_on_ohm": DEFAULT_R_ON_OHM,
		"quiescent_ma": DEFAULT_QUIESCENT_MA,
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
# 3D Procedural Model (Red L298N PCB, Multi-Fin Heatsink, Multiwatt-15 IC,
# 3 Blue Screw Terminal Blocks, 2 Electrolytic Bulk Caps, 8 Flyback Diodes,
# 6-Pin Logic Header, and Per-Instance Red Power LED)
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	led_material = StandardMaterial3D.new()
	led_material.roughness = 0.62
	led_material.metallic = 0.0
	led_material.emission_enabled = false
	PartMesh.add_piece(parent, data, "PowerLed", _draw_led, led_material)
	_show_led()


## Terminal posts and 6-pin logic header pins are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var top: float = PCB_TOP_MM
	var hw: float = dims.x * 0.5
	var hd: float = dims.z * 0.5

	var white: Material = PartMaterials.silk()
	var gold: Material = PartMaterials.gold()
	var tin: Material = PartMaterials.tin()
	var laser: Material = PartMaterials.laser()
	var epoxy: Material = PartMaterials.epoxy()
	var cavity: Material = PartMaterials.cavity()
	# Aluminum heatsink and screw heads stay strictly matte (roughness >= 0.60, metallic <= 0.55) -> zero glare/bloom
	var heatsink: Material = PartMaterials.make(HEATSINK_COLOR, 0.64, 0.50)
	var terminal: Material = PartMaterials.make(TERMINAL_COLOR, 0.65, 0.0)
	var screw: Material = PartMaterials.make(SCREW_COLOR, 0.60, 0.50)
	var cap_sleeve: Material = PartMaterials.make(CAP_SLEEVE_COLOR, 0.65, 0.0)

	# Red matte PCB with 4 corner mounting holes
	var outline := PackedVector2Array([
		Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(hw, hd), Vector2(-hw, hd),
	])
	var holes := PackedVector2Array([
		Vector2(-HOLE_OFFSET_MM, -HOLE_OFFSET_MM),
		Vector2(HOLE_OFFSET_MM, -HOLE_OFFSET_MM),
		Vector2(HOLE_OFFSET_MM, HOLE_OFFSET_MM),
		Vector2(-HOLE_OFFSET_MM, HOLE_OFFSET_MM),
	])
	body.drilled_board(
		PartMaterials.solder_mask(PCB_COLOR, 0.62), PartMaterials.board_edge(),
		outline, top, 0.0, holes, HOLE_RADIUS_MM
	)
	for h: Vector2 in holes:
		silk.disc(gold, HOLE_RADIUS_MM + 0.65, HOLE_RADIUS_MM, Vector3(h.x, top, h.y))

	# Rear black multi-fin aluminum heatsink (X: -11.5..+11.5, Z: -19.5..-9.5, Y: 1.6..25.4)
	var hs_h: float = 23.8
	var hs_cy: float = top + hs_h * 0.5
	body.box(heatsink, Vector3(23.0, hs_h, 2.0), Vector3(0.0, hs_cy, -10.5), 0.15)
	for i: int in 7:
		var fx: float = -10.85 + float(i) * (21.7 / 6.0)
		body.box(heatsink, Vector3(1.3, hs_h, 8.0), Vector3(fx, hs_cy, -15.5), 0.12)

	# Multiwatt-15 L298N IC mounted against heatsink front face (+Z)
	body.box(epoxy, Vector3(19.6, 10.6, 4.2), Vector3(0.0, top + 9.2, -7.4), 0.25)
	# Upper metal mounting tab + matte silver screw securing IC to heatsink
	body.box(screw, Vector3(19.6, 5.8, 0.8), Vector3(0.0, top + 17.4, -9.1), 0.12)
	body.at = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, top + 18.0, -8.3))
	body.cylinder(screw, 1.75, 1.2, Vector3.ZERO, 0.15, 20)
	body.box(cavity, Vector3(2.2, 0.15, 0.45), Vector3(0.0, 0.62, 0.0))
	body.box(cavity, Vector3(0.45, 0.15, 2.2), Vector3(0.0, 0.62, 0.0))
	body.at = Transform3D.IDENTITY
	silk.text(laser, "L298N", 2.1, Vector3(0.0, top + 10.2, -5.3), 14.0, true)
	silk.text(laser, "ST  HN", 1.15, Vector3(0.0, top + 7.4, -5.3), 12.0, true)
	# 15 staggered Multiwatt-15 tin legs down to PCB
	for i: int in 8:
		var lx: float = -8.89 + float(i) * 2.54
		body.box(tin, Vector3(0.65, 4.0, 0.45), Vector3(lx, top + 2.0, -6.8), 0.06)
	for i: int in 7:
		var lx: float = -7.62 + float(i) * 2.54
		body.box(tin, Vector3(0.65, 4.0, 0.45), Vector3(lx, top + 2.0, -4.6), 0.06)

	# 8 freewheeling M7 SMD flyback diodes in front of IC legs
	for i: int in 8:
		var dx: float = -10.5 + float(i) * 3.0
		body.box(epoxy, Vector3(1.8, 1.1, 2.8), Vector3(dx, top + 0.55, -1.2), 0.08)
		body.box(tin, Vector3(1.2, 0.35, 0.6), Vector3(dx, top + 0.18, -2.7))
		body.box(tin, Vector3(1.2, 0.35, 0.6), Vector3(dx, top + 0.18, 0.3))
		silk.mark(laser, Vector2(1.6, 0.38), Vector3(dx, top + 1.1, -2.1))

	# 2 cylindrical bulk electrolytic capacitors
	BoardDetails.electrolytic(body, cap_sleeve, 3.6, 10.5, Vector3(-6.8, top, 5.8), 180.0)
	BoardDetails.electrolytic(body, cap_sleeve, 3.6, 10.5, Vector3(4.8, top, 5.8), 0.0)

	# Onboard 78M05 5 V regulator + 5V-EN jumper block + SMD bypass passives
	BoardDetails.chip(body, Vector3(4.6, 1.5, 4.0), -1.0, 7.6, top, 3)
	body.box(tin, Vector3(3.6, 0.45, 1.4), Vector3(-1.0, top + 0.22, 5.0), 0.05)
	BoardDetails.header_strip(body, -1.0, 1, 2.6, top, 4.2)
	BoardDetails.passive(body, 10.4, 7.8, top, false, false, 1.8)
	BoardDetails.passive(body, 10.4, 5.4, top, true, false, 1.8)

	# Onboard red power LED base
	BoardDetails.led_base(body, LED_POS_MM.x, LED_POS_MM.y, top)
	silk.text(white, "PWR", 0.95, Vector3(LED_POS_MM.x, top, LED_POS_MM.y - 1.8), 3.4)

	# 3 Blue screw terminal blocks (top flat strictly at TERM_TOP_MM = 10.6 mm for 0.00 mm DuPont socket fit)
	# Left block: OUT1, OUT2 (Channel A)
	body.box(terminal, Vector3(7.8, TERM_HEIGHT_MM, 10.8), Vector3(-17.3, top + TERM_HEIGHT_MM * 0.5, 1.0), 0.2)
	for z_pos: float in [-1.54, 3.54]:
		_draw_terminal_screw(silk, screw, cavity, Vector3(-15.1, TERM_TOP_MM, z_pos))
		body.box(cavity, Vector3(0.25, 3.0, 2.8), Vector3(-21.1, top + 3.4, z_pos))
	# Right block: OUT3, OUT4 (Channel B)
	body.box(terminal, Vector3(7.8, TERM_HEIGHT_MM, 10.8), Vector3(17.3, top + TERM_HEIGHT_MM * 0.5, 1.0), 0.2)
	for z_pos: float in [-1.54, 3.54]:
		_draw_terminal_screw(silk, screw, cavity, Vector3(15.1, TERM_TOP_MM, z_pos))
		body.box(cavity, Vector3(0.25, 3.0, 2.8), Vector3(21.1, top + 3.4, z_pos))
	# Front-left block: VMS, GND, 5V (Power)
	body.box(terminal, Vector3(15.6, TERM_HEIGHT_MM, 7.8), Vector3(-8.0, top + TERM_HEIGHT_MM * 0.5, 17.3), 0.2)
	for x_pos: float in [-13.08, -8.0, -2.92]:
		_draw_terminal_screw(silk, screw, cavity, Vector3(x_pos, TERM_TOP_MM, 15.1))
		body.box(cavity, Vector3(2.8, 3.0, 0.25), Vector3(x_pos, top + 3.4, 21.1))

	# 6-pin logic header strip along front-right (plastic top strictly at HEADER_TOP_MM = 4.14 mm)
	BoardDetails.header_strip(body, 2.3, 6, 18.6, top, HEADER_HEIGHT_MM)

	# Upright male terminal posts & gold logic header pins
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		var pid: String = pin["id"]
		if pid in ["ENA", "IN1", "IN2", "IN3", "IN4", "ENB"]:
			BoardDetails.pin(body, gold, pos_mm.x, pos_mm.z, HEADER_TOP_MM, pos_mm.y)
			silk.text(white, pid, 0.78, Vector3(pos_mm.x, top, pos_mm.z - 2.65), BoardDetails.LABEL_WIDTH_MM)
		else:
			BoardDetails.pin(body, tin, pos_mm.x, pos_mm.z, TERM_TOP_MM, pos_mm.y)

	# Crisp board & terminal markings
	silk.text(white, "OUT1", 0.9, Vector3(-11.4, top, -1.54), 3.6)
	silk.text(white, "OUT2", 0.9, Vector3(-11.4, top, 3.54), 3.6)
	silk.text(white, "OUT3", 0.9, Vector3(11.4, top, -1.54), 3.6)
	silk.text(white, "OUT4", 0.9, Vector3(11.4, top, 3.54), 3.6)
	silk.text(white, "VMS", 0.9, Vector3(-13.08, top, 12.1), 3.6)
	silk.text(white, "GND", 0.9, Vector3(-8.0, top, 12.1), 3.6)
	silk.text(white, "5V", 0.9, Vector3(-2.92, top, 12.1), 3.0)
	silk.text(white, "L298N", 1.35, Vector3(-15.5, top, -11.5), 7.0)
	silk.text(white, "DUAL", 0.95, Vector3(15.5, top, -11.5), 6.0)


## Flush matte metallic slotted screw head on top of a blue terminal block (offset clear of DuPont sleeve).
static func _draw_terminal_screw(silk: PartMesh, screw: Material, cavity: Material, center_mm: Vector3) -> void:
	silk.disc(cavity, 1.35, 0.0, center_mm, 18)
	silk.disc(screw, 1.15, 0.0, center_mm + Vector3(0.0, PartMesh.MARK_OFFSET_MM * 0.5, 0.0), 18)
	silk.mark(cavity, Vector2(1.7, 0.28), center_mm + Vector3(0.0, PartMesh.MARK_OFFSET_MM, 0.0))


func _draw_led(piece: PartMesh) -> void:
	piece.box(
		PartMaterials.white_plastic(), Vector3(1.1, 0.45, 0.9),
		Vector3(LED_POS_MM.x, PCB_TOP_MM + 0.52, LED_POS_MM.y), 0.12
	)


func _show_led() -> void:
	if led_material == null:
		return
	var lit: bool = _is_live and is_powered
	led_material.albedo_color = LED_ON_COLOR if lit else LED_OFF_COLOR
	led_material.emission_enabled = lit
	led_material.emission = LED_ON_COLOR if lit else Color.BLACK
	led_material.emission_energy_multiplier = LED_ENERGY if lit else 0.0


# ---------------------------------------------------------------------------
# State & Deterministic Headless Getters
# ---------------------------------------------------------------------------
func _reset_channel_states() -> void:
	channels = [
		{ "mode": MODE_OFF, "voltage_v": 0.0, "current_ma": 0.0, "duty": 0.0 },
		{ "mode": MODE_OFF, "voltage_v": 0.0, "current_ma": 0.0, "duty": 0.0 },
	]


func reset_visuals() -> void:
	_is_live = false
	is_powered = false
	vms_v = 0.0
	logic_5v_v = 0.0
	_supply_load_ohm = IDLE_OHM
	_reset_channel_states()
	_show_led()


func is_driver_powered() -> bool:
	return is_powered


func get_driver_channel_state(channel: int) -> String:
	if channel < 0 or channel >= channels.size():
		return MODE_OFF
	return String(channels[channel]["mode"])


func get_driver_channel_voltage_v(channel: int) -> float:
	if channel < 0 or channel >= channels.size():
		return 0.0
	return float(channels[channel]["voltage_v"])


func get_driver_channel_current_ma(channel: int) -> float:
	if channel < 0 or channel >= channels.size():
		return 0.0
	return float(channels[channel]["current_ma"])


func get_driver_channel_duty(channel: int) -> float:
	if channel < 0 or channel >= channels.size():
		return 0.0
	return float(channels[channel]["duty"])


func get_driver_state() -> Dictionary:
	return {
		"powered": is_powered,
		"vms_v": vms_v,
		"logic_5v_v": logic_5v_v,
		"channels": channels.duplicate(true),
	}


func is_live_selectable() -> bool:
	return true


func get_readouts() -> Dictionary:
	if not _is_live:
		return {}
	return {
		"DriverVmsLabel": "%.2f V · %s" % [vms_v, tr("ON") if is_powered else tr("OFF")],
		"DriverChALabel": _format_channel_readout(0),
		"DriverChBLabel": _format_channel_readout(1),
	}


func _format_channel_readout(channel: int) -> String:
	var ch: Dictionary = channels[channel]
	var mode: String = String(ch["mode"])
	if mode == MODE_OFF:
		return tr("OFF")
	if mode == MODE_COAST:
		return tr("COAST")
	if mode == MODE_BRAKE:
		return tr("BRAKE · %.0f mA") % float(ch["current_ma"])
	return "%s %d%% · %.2f V · %.0f mA" % [
		mode,
		roundi(float(ch["duty"]) * 100.0),
		float(ch["voltage_v"]),
		float(ch["current_ma"]),
	]


# ---------------------------------------------------------------------------
# Circuit Hooks (MNA H-Bridge Descriptor + Supply Current Reflection)
# ---------------------------------------------------------------------------
func get_resistor_sections() -> Array[Dictionary]:
	return [{ "a": "VMS", "b": "GND", "ohm": IDLE_OHM, "is_load": true }]


func get_load_ohm() -> float:
	return _supply_load_ohm


func set_supply_load_ohm(ohm: float) -> void:
	_supply_load_ohm = clampf(ohm, 0.1, IDLE_OHM)


func get_h_bridge() -> Dictionary:
	return {
		"vms": "VMS",
		"gnd": "GND",
		"v5": "5V",
		"v_min_v": data.get_sim_float("v_min_v", DEFAULT_V_MIN_V),
		"v_reg_min_v": data.get_sim_float("v_reg_min_v", DEFAULT_V_REG_MIN_V),
		"v_5v_min_v": data.get_sim_float("v_5v_min_v", DEFAULT_V_5V_MIN_V),
		"v_drop_v": data.get_sim_float("v_drop_v", DEFAULT_V_DROP_V),
		"r_on_ohm": data.get_sim_float("r_on_ohm", DEFAULT_R_ON_OHM),
		"v_ih_v": DEFAULT_V_IH_V,
		"quiescent_a": data.get_sim_float("quiescent_ma", DEFAULT_QUIESCENT_MA) / MA_PER_A,
		"max_channel_ma": data.get_sim_float("max_channel_ma", DEFAULT_MAX_CHANNEL_MA),
		"v_max_burn_v": data.get_sim_float("v_max_burn_v", DEFAULT_V_MAX_BURN_V),
		"channels": [
			{ "en": "ENA", "in1": "IN1", "in2": "IN2", "out1": "OUT1", "out2": "OUT2" },
			{ "en": "ENB", "in1": "IN3", "in2": "IN4", "out1": "OUT3", "out2": "OUT4" },
		],
	}


func evaluate(solution: CircuitSolution) -> void:
	_is_live = true
	var solved: Dictionary = solution.h_bridges.get(component.instance_id, {})
	if solved.is_empty():
		var diff_vms: float = CircuitSolution.get_difference_v(
			solution.get_pin_state(component.instance_id, "VMS"),
			solution.get_pin_state(component.instance_id, "GND")
		)
		var diff_5v: float = CircuitSolution.get_difference_v(
			solution.get_pin_state(component.instance_id, "5V"),
			solution.get_pin_state(component.instance_id, "GND")
		)
		vms_v = 0.0 if is_nan(diff_vms) else diff_vms
		logic_5v_v = 0.0 if is_nan(diff_5v) else diff_5v
		is_powered = false
		_reset_channel_states()
	else:
		is_powered = bool(solved["powered"])
		vms_v = float(solved["vms_v"])
		logic_5v_v = float(solved["logic_5v_v"])
		channels = (solved["channels"] as Array[Dictionary]).duplicate(true)
	_show_led()
	solution.report(STATE, component, get_driver_state())


func cut_power(solution: CircuitSolution) -> void:
	_is_live = true
	is_powered = false
	vms_v = 0.0
	logic_5v_v = 0.0
	_supply_load_ohm = IDLE_OHM
	_reset_channel_states()
	_show_led()
	solution.report(STATE, component, get_driver_state())
