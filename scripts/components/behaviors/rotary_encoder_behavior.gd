class_name RotaryEncoderBehavior
extends ComponentBehavior
## KY-040 incremental quadrature rotary encoder (EC11, 20 detents/rev) with built-in 10 kOhm pull-ups
## on CLK and DT plus an active-low push button on SW.
##
## Electrical model:
## - Permanent 10 kOhm pull-up resistors from VCC to CLK and from VCC to DT.
## - Switchable low-resistance closure (~10 Ohm closed, > 10 MOhm open) from CLK/DT/SW to GND.
## - Zero stiff voltage sources on CLK/DT/SW, so accidentally setting an MCU pin to OUTPUT never
##   triggers a false short circuit in SupplyLoops.
## - Stepping CW emits the 2-bit Gray-code sequence 11 -> 01 -> 00 -> 10 -> 11 across simulation ticks;
##   CCW emits 11 -> 10 -> 00 -> 01 -> 11. Both loop() polling and attachInterrupt() catch every detent
##   with zero phantom edges on simulation start.
##
## Transient live input: detent steps and SW presses are never saved, never add Undo, and reset on Stop.

const SIM_TYPE: String = "rotary_encoder"
const STATE: StringName = &"rotary_encoder"
const STEP_INPUT: StringName = &"rotary_step"
const SW_INPUT: StringName = &"rotary_sw"

const LOAD_CLK: StringName = &"clk"
const LOAD_DT: StringName = &"dt"
const LOAD_SW: StringName = &"sw"

const DEFAULT_PULLUP_OHM: float = 10000.0
const DEFAULT_DETENTS_PER_REV: int = 20
const SWITCH_CLOSED_OHM: float = 10.0
const SWITCH_OPEN_OHM: float = 100000000.0
## Duration of each intermediate quadrature phase (4 phases per detent = 16 ms/detent).
const PHASE_SEC: float = 0.004
const TIME_TOLERANCE_SEC: float = 0.000001
const MAX_QUEUED_PHASES: int = 400

## 2-bit Gray-code phases as Vector2i(clk_high, dt_high). Rest detent is (1, 1).
const REST_PHASE := Vector2i(1, 1)
const CW_PHASES: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1),
]
const CCW_PHASES: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1),
]

## 3D geometry in millimeters (converted via Units in PartMesh / pose updates).
const PCB_BOTTOM_MM: float = 1.2
const PCB_TOP_MM: float = 2.8
const HOLE_POS_MM := Vector2(12.2, 10.5)
const HOLE_RADIUS_MM: float = 1.4
const SHAFT_X_MM: float = 3.5
const HOUSING_SIZE_MM := Vector3(12.0, 6.0, 12.0)
const BUSHING_BASE_MM: float = 8.8
const BUSHING_HEIGHT_MM: float = 2.6
const KNOB_BASE_MM: float = 11.4
const KNOB_HEIGHT_MM: float = 7.4
const KNOB_RADIUS_MM: float = 5.6
const SW_TRAVEL_MM: float = 0.8
const POINTER_WIDTH_MM: float = 0.9
const POINTER_RISE_MM: float = 0.15

var detent_count: int = 0
var sw_pressed: bool = false
var is_powered: bool = false
var vcc_v: float = 0.0
var knob: MeshInstance3D = null

var _phase: Vector2i = REST_PHASE
var _phase_queue: Array[Vector2i] = []
var _phase_timer_sec: float = 0.0
## Set when live input changes outside Workshop._evaluate_circuit() so step_circuit() solves immediately.
var _state_dirty: bool = false


func get_required_pins() -> PackedStringArray:
	return ["CLK", "DT", "SW", "VCC", "GND"]


func parse_simulation(sim_raw: Dictionary, sim_clean: Dictionary, errors: PackedStringArray) -> bool:
	var pullup: Variant = sim_raw.get("pullup_ohm", DEFAULT_PULLUP_OHM)
	if not is_finite_number(pullup) or float(pullup) <= 0.0:
		errors.append(Loc.t("'simulation.pullup_ohm' must be a number > 0."))
		return false
	sim_clean["pullup_ohm"] = float(pullup)
	var detents: Variant = sim_raw.get("detents_per_rev", DEFAULT_DETENTS_PER_REV)
	if not is_finite_number(detents) or int(detents) < 4:
		errors.append(Loc.t("'simulation.detents_per_rev' must be an integer >= 4."))
		return false
	sim_clean["detents_per_rev"] = int(detents)
	return true


# ---------------------------------------------------------------------------
# 3D Procedural Model (shared meshes, zero parasitic bloom)
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	knob = PartMesh.add_piece(parent, data, "EncoderKnob", _draw_knob)
	PartMesh.add_piece(knob, data, "EncoderPointer", _draw_pointer)
	_pose_knob()


func build_pin_visuals(parent: Node3D) -> void:
	PartMesh.add_piece(parent, data, "PinMarkers", _draw_pins)


func _draw_pins(pins: PartMesh) -> void:
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.pin(pins, PartMaterials.gold(), pos_mm.x, pos_mm.z, PCB_TOP_MM, pos_mm.y)


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var white: Material = PartMaterials.silk()
	var gold: Material = PartMaterials.gold()
	# Dark matte navy-black KY-040 PCB with 4 mounting holes
	body.circuit_board(
		PartMaterials.solder_mask(Color(0.022, 0.032, 0.052), 0.62), PartMaterials.board_edge(),
		Vector3(dims.x, PCB_TOP_MM - PCB_BOTTOM_MM, dims.z), PCB_BOTTOM_MM, HOLE_POS_MM, HOLE_RADIUS_MM
	)
	for x: float in [-HOLE_POS_MM.x, HOLE_POS_MM.x]:
		for z: float in [-HOLE_POS_MM.y, HOLE_POS_MM.y]:
			silk.disc(gold, HOLE_RADIUS_MM + 0.5, HOLE_RADIUS_MM, Vector3(x, PCB_TOP_MM, z))

	# EC11 metal housing, solder tabs, threaded bushing & hex nut (all roughness >= 0.55, metallic <= 0.65)
	body.box(
		PartMaterials.steel(), HOUSING_SIZE_MM,
		Vector3(SHAFT_X_MM, PCB_TOP_MM + HOUSING_SIZE_MM.y * 0.5, 0.0), 0.45
	)
	for sz: float in [-1.0, 1.0]:
		body.box(
			PartMaterials.tin(), Vector3(2.4, 1.4, 0.8),
			Vector3(SHAFT_X_MM, PCB_TOP_MM + 0.7, sz * (HOUSING_SIZE_MM.z * 0.5 + 0.4)), 0.1
		)
	var bushing := Vector3(SHAFT_X_MM, BUSHING_BASE_MM, 0.0)
	BoardDetails.threaded_bushing(body, PartMaterials.chrome(), 3.4, BUSHING_HEIGHT_MM, bushing)
	BoardDetails.hex_nut(body, PartMaterials.chrome(), 5.0, 1.5, bushing + Vector3(0.0, 0.1, 0.0))

	# Under-PCB support pads beneath EC11 housing
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			body.box(
				PartMaterials.black_plastic(), Vector3(2.0, PCB_BOTTOM_MM, 2.0),
				Vector3(SHAFT_X_MM + sx * 4.5, PCB_BOTTOM_MM * 0.5, sz * 4.5), 0.2
			)

	# 10 kOhm SMD pull-up resistors (R1, R2) + KY-040 silkscreen
	BoardDetails.passive(body, -5.8, -7.8, PCB_TOP_MM, false)
	BoardDetails.passive(body, -5.8, 7.8, PCB_TOP_MM, false)
	silk.text(white, "R1", 0.9, Vector3(-5.8, PCB_TOP_MM, -9.8))
	silk.text(white, "R2", 0.9, Vector3(-5.8, PCB_TOP_MM, 9.8))
	silk.text(white, "KY-040", 1.35, Vector3(SHAFT_X_MM, PCB_TOP_MM, 10.6))

	# 5-pin male header block along left edge (-X)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.header_strip(body, pos_mm.x, 1, pos_mm.z, 0.0, PCB_BOTTOM_MM)
		BoardDetails.header_strip(
			body, pos_mm.x, 1, pos_mm.z, PCB_TOP_MM, pos_mm.y - float(pin["male_pin"]["length_mm"]) - PCB_TOP_MM
		)
		silk.text(white, pin["id"], 1.05, Vector3(pos_mm.x + 3.4, PCB_TOP_MM, pos_mm.z), 3.0)


## Metallic lower shaft stub + matte dark knurled encoder knob.
func _draw_knob(piece: PartMesh) -> void:
	var plastic: Material = PartMaterials.make(Color(0.032, 0.034, 0.040), 0.66)
	# Inner chrome shaft connecting into bushing (roughness 0.56, metallic 0.55)
	piece.cylinder(PartMaterials.chrome(), 2.3, 1.8, Vector3(0.0, -0.3, 0.0), 0.12, 24)
	# Knurled knob skirt, ribbed body, beveled cap
	piece.cylinder(plastic, KNOB_RADIUS_MM + 0.35, 0.85, Vector3(0.0, 0.425, 0.0), 0.2, 36)
	piece.prism(plastic, PartMesh.ribbed(KNOB_RADIUS_MM, KNOB_RADIUS_MM - 0.3, 24), KNOB_HEIGHT_MM - 1.3, Vector3(0.0, 0.85, 0.0))
	piece.cylinder(plastic, KNOB_RADIUS_MM - 0.18, 0.7, Vector3(0.0, KNOB_HEIGHT_MM - 0.35, 0.0), 0.32, 40)


## Crisp white indicator stripe on top of knob so 18-deg detent steps are unmistakable.
func _draw_pointer(piece: PartMesh) -> void:
	var paint: Material = PartMaterials.white_plastic()
	var outer: float = KNOB_RADIUS_MM - 0.3
	piece.box(
		paint, Vector3(POINTER_WIDTH_MM, POINTER_RISE_MM + 0.35, outer - 0.6),
		Vector3(0.0, KNOB_HEIGHT_MM - 0.15, -(outer + 0.6) * 0.5)
	)


func _pose_knob() -> void:
	if knob == null:
		return
	var press_mm: float = SW_TRAVEL_MM if sw_pressed else 0.0
	knob.position = Units.mm_v3(SHAFT_X_MM, KNOB_BASE_MM - press_mm, 0.0)
	# Positive Y rotation is CCW from above, so clockwise detents negate the angle.
	knob.rotation = Vector3(0.0, -deg_to_rad(get_angle_deg()), 0.0)


# ---------------------------------------------------------------------------
# Transient Runtime State & Live Inputs
# ---------------------------------------------------------------------------
func get_detents_per_rev() -> int:
	return maxi(4, int(data.simulation.get("detents_per_rev", DEFAULT_DETENTS_PER_REV))) if data != null else DEFAULT_DETENTS_PER_REV


func get_degrees_per_detent() -> float:
	return 360.0 / float(get_detents_per_rev())


func get_angle_deg() -> float:
	return fposmod(float(detent_count) * get_degrees_per_detent(), 360.0)


func is_clk_high() -> bool:
	return _phase.x == 1


func is_dt_high() -> bool:
	return _phase.y == 1


## Queues `steps` full quadrature detent cycles (+steps = CW, -steps = CCW).
func step_detents(steps: int) -> bool:
	if (component != null and component.is_ghost) or steps == 0:
		return false
	var seq: Array[Vector2i] = CW_PHASES if steps > 0 else CCW_PHASES
	var count: int = absi(steps)
	detent_count += steps
	_pose_knob()
	for _i: int in count:
		if _phase_queue.size() + seq.size() > MAX_QUEUED_PHASES:
			break
		for p: Vector2i in seq:
			_phase_queue.append(p)
	# Start immediately if encoder was resting at a detent
	if _phase_timer_sec <= 0.0 and not _phase_queue.is_empty():
		_phase = _phase_queue.pop_front()
		_phase_timer_sec = PHASE_SEC if not _phase_queue.is_empty() else 0.0
		_state_dirty = true
	return true


func set_sw_pressed(pressed: bool) -> bool:
	if component != null and component.is_ghost:
		return false
	if sw_pressed == pressed:
		return false
	sw_pressed = pressed
	_state_dirty = true
	_pose_knob()
	return true


func get_rotary_state() -> Dictionary:
	return {
		"detents": detent_count,
		"angle_deg": get_angle_deg(),
		"clk": is_clk_high(),
		"dt": is_dt_high(),
		"sw": sw_pressed,
		"powered": is_powered,
		"vcc_v": vcc_v,
		"queued_phases": _phase_queue.size(),
	}


func reset_visuals() -> void:
	detent_count = 0
	sw_pressed = false
	is_powered = false
	vcc_v = 0.0
	_phase = REST_PHASE
	_phase_queue.clear()
	_phase_timer_sec = 0.0
	_state_dirty = false
	_pose_knob()


func get_live_input(key: StringName) -> float:
	match key:
		SW_INPUT:
			return float(sw_pressed)
		STEP_INPUT:
			return float(detent_count)
	return 0.0


func set_live_inputs(values: Dictionary) -> bool:
	var changed: bool = false
	if values.has(STEP_INPUT):
		changed = step_detents(int(round(float(values[STEP_INPUT])))) or changed
	if values.has(SW_INPUT):
		changed = set_sw_pressed(float(values[SW_INPUT]) >= 0.5) or changed
	return changed


func get_readouts() -> Dictionary:
	return {
		"RotaryDetentLabel": "%+d (%d°)" % [detent_count, roundi(get_angle_deg())],
		"RotaryPhaseLabel": "%d%d · %s" % [
			int(is_clk_high()), int(is_dt_high()),
			tr("SW Pressed") if sw_pressed else tr("SW Open"),
		],
	}


func is_live_selectable() -> bool:
	return true


# ---------------------------------------------------------------------------
# Electrical Model (10 kOhm pull-ups + switchable GND closures, zero stiff sources)
# ---------------------------------------------------------------------------
func get_resistor_sections() -> Array[Dictionary]:
	var pullup_ohm: float = data.get_sim_float("pullup_ohm", DEFAULT_PULLUP_OHM)
	return [
		{ "a": "VCC", "b": "CLK", "ohm": pullup_ohm },
		{ "a": "VCC", "b": "DT", "ohm": pullup_ohm },
		{ "a": "CLK", "b": "GND", "ohm": get_section_load_ohm(LOAD_CLK), "is_load": true, "load_key": LOAD_CLK },
		{ "a": "DT", "b": "GND", "ohm": get_section_load_ohm(LOAD_DT), "is_load": true, "load_key": LOAD_DT },
		{ "a": "SW", "b": "GND", "ohm": get_section_load_ohm(LOAD_SW), "is_load": true, "load_key": LOAD_SW, "is_switch": true },
	]


func get_section_load_ohm(load_key: Variant) -> float:
	match load_key:
		LOAD_CLK:
			return SWITCH_OPEN_OHM if is_clk_high() else SWITCH_CLOSED_OHM
		LOAD_DT:
			return SWITCH_OPEN_OHM if is_dt_high() else SWITCH_CLOSED_OHM
		LOAD_SW:
			return SWITCH_CLOSED_OHM if sw_pressed else SWITCH_OPEN_OHM
	return SWITCH_OPEN_OHM


func has_timed_state() -> bool:
	return true


func get_sec_to_change() -> float:
	if _state_dirty:
		return 0.0005
	if _phase_timer_sec > 0.0:
		return _phase_timer_sec
	if not _phase_queue.is_empty():
		return PHASE_SEC
	return INF


func advance_time(sec: float) -> bool:
	var changed: bool = false
	if _state_dirty:
		_state_dirty = false
		changed = true
	if _phase_timer_sec <= 0.0 and _phase_queue.is_empty():
		return changed
	var remaining: float = maxf(sec, 0.0)
	while remaining > TIME_TOLERANCE_SEC and (_phase_timer_sec > 0.0 or not _phase_queue.is_empty()):
		if _phase_timer_sec <= 0.0:
			_phase = _phase_queue.pop_front()
			_phase_timer_sec = PHASE_SEC if not _phase_queue.is_empty() else 0.0
			changed = true
			break
		if remaining + TIME_TOLERANCE_SEC >= _phase_timer_sec:
			remaining -= _phase_timer_sec
			_phase_timer_sec = 0.0
			if not _phase_queue.is_empty():
				_phase = _phase_queue.pop_front()
				_phase_timer_sec = PHASE_SEC if not _phase_queue.is_empty() else 0.0
				changed = true
			else:
				if _phase != REST_PHASE:
					_phase = REST_PHASE
					changed = true
				break
		else:
			_phase_timer_sec -= remaining
			remaining = 0.0
	return changed


func evaluate(solution: CircuitSolution) -> void:
	_state_dirty = false
	var vcc_st: Dictionary = solution.get_pin_state(component.instance_id, "VCC")
	var gnd_st: Dictionary = solution.get_pin_state(component.instance_id, "GND")
	var diff_v: float = CircuitSolution.get_difference_v(vcc_st, gnd_st)
	vcc_v = 0.0 if is_nan(diff_v) else diff_v
	is_powered = vcc_v >= 2.5
	solution.report(STATE, component, get_rotary_state())


func cut_power(solution: CircuitSolution) -> void:
	_state_dirty = false
	is_powered = false
	vcc_v = 0.0
	solution.report(STATE, component, get_rotary_state())
