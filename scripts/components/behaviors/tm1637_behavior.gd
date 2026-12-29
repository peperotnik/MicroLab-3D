class_name Tm1637Behavior
extends ComponentBehavior
## 4-digit 7-segment red LED display with center colon (:) driven by a TM1637 controller over a
## proprietary 2-wire CLK/DIO protocol on any two GPIO pins.
## CRITICAL: TM1637 is NOT an I2C device and intentionally does NOT implement get_i2c_device().

const SIM_TYPE: String = "tm1637_4digit"
const STATE: StringName = &"tm1637"
const DIGIT_COUNT: int = 4
const MAX_BRIGHTNESS: int = 7
const DEFAULT_MIN_V: float = 3.0
const SEG_NAMES: PackedStringArray = ["A", "B", "C", "D", "E", "F", "G"]

## Electrical model at 5.0 V: 2 mA quiescent + 2.6 mA per lit segment at max brightness 7
## (28 segments + 2 colon LEDs = 30 * 2.6 mA + 2 mA = 80 mA max).
const NOMINAL_V: float = 5.0
const QUIESCENT_A: float = 0.002
const PER_SEG_MAX_A: float = 0.0026
const FORGET_V: float = 0.05

## 3D geometry (all mm, converted through Units in PartMesh).
const PCB_TOP_MM: float = 1.6
const HEADER_X_MM: float = -18.0
const HEADER_TOP_MM: float = 3.1
const BEZEL_CENTER_X_MM: float = 3.5
const BEZEL_WIDTH_MM: float = 30.0
const BEZEL_DEPTH_MM: float = 14.0
const BEZEL_TOP_MM: float = 10.65
const DIGIT_OFFSETS_X_MM: Array[float] = [-10.6, -4.0, 4.0, 10.6]
const DIGIT_HALF_WIDTH_MM: float = 2.0
const DIGIT_HALF_HEIGHT_MM: float = 4.35
const BAR_HALF_WIDTH_MM: float = 0.48
const BAR_GAP_MM: float = 0.14
const BAR_BEVEL_MM: float = 0.08
const LEAN: float = 0.12
const COLON_Z_OFFSET_MM: float = 2.1
const COLON_RADIUS_MM: float = 0.62

const PCB_COLOR := Color(0.055, 0.135, 0.27)
const HOUSING_COLOR := Color(0.18, 0.185, 0.19)
const FACE_COLOR := Color(0.015, 0.015, 0.018)
const OFF_COLOR := Color(0.30, 0.285, 0.275)
const LIT_COLOR := Color(1.0, 0.14, 0.10)
const LIT_ALBEDO: float = 0.2
const SEGMENT_ROUGHNESS: float = 0.60
const EMISSION_ENERGY: float = 4.0
const BRIGHTNESS_POWER: float = 0.5

var is_powered: bool = false
var vcc_v: float = 0.0
var display_on: bool = true
var brightness: int = MAX_BRIGHTNESS
## 4 raw digit bytes: bits 0..6 = segments A..G, bit 7 (0x80) on digit 1 = center colon (:).
var segments := PackedByteArray([0, 0, 0, 0])

## 4 arrays of 7 StandardMaterial3D (per digit, per segment A..G), plus 1 material for the center colon.
var _digit_materials: Array = []
var _colon_material: StandardMaterial3D = null


func get_required_pins() -> PackedStringArray:
	return ["VCC", "GND", "DIO", "CLK"]


func parse_simulation(_sim_raw: Dictionary, sim_clean: Dictionary, _errors: PackedStringArray) -> bool:
	sim_clean["min_v"] = sim_clean.get("min_v", DEFAULT_MIN_V)
	return true


# ---------------------------------------------------------------------------
# Look
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	var base_mat := StandardMaterial3D.new()
	base_mat.roughness = SEGMENT_ROUGHNESS
	base_mat.metallic = 0.0
	base_mat.emission_enabled = false
	_digit_materials.clear()
	for digit_idx: int in DIGIT_COUNT:
		var seg_mats: Array[StandardMaterial3D] = []
		for seg_idx: int in SEG_NAMES.size():
			var mat := base_mat.duplicate() as StandardMaterial3D
			seg_mats.append(mat)
			PartMesh.add_piece(
				parent, data, "Digit%dSeg%s" % [digit_idx, SEG_NAMES[seg_idx]],
				_draw_segment.bind(digit_idx, SEG_NAMES[seg_idx]), mat
			)
		_digit_materials.append(seg_mats)
	_colon_material = base_mat.duplicate() as StandardMaterial3D
	PartMesh.add_piece(parent, data, "CenterColon", _draw_colon, _colon_material)
	_show_segments()


## Header pins are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var ink: Material = PartMaterials.silk()
	var gold: Material = PartMaterials.gold()
	body.circuit_board(
		PartMaterials.solder_mask(PCB_COLOR, 0.75), PartMaterials.board_edge(),
		Vector3(dims.x, PCB_TOP_MM, dims.z), 0.0, Vector2(18.5, 9.5), 1.15
	)
	for sx: float in [-18.5, 18.5]:
		for sz: float in [-9.5, 9.5]:
			silk.disc(gold, 1.65, 1.15, Vector3(sx, PCB_TOP_MM, sz))

	# 4-pin vertical male header on the left edge (-X)
	body.box(
		PartMaterials.black_plastic(), Vector3(2.54, HEADER_TOP_MM - PCB_TOP_MM, 10.3),
		Vector3(HEADER_X_MM, (HEADER_TOP_MM + PCB_TOP_MM) * 0.5, 0.0), 0.16
	)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.pin(body, gold, pos_mm.x, pos_mm.z, PCB_TOP_MM, pos_mm.y)
		silk.text(ink, pin["id"], 0.9, Vector3(pos_mm.x + 3.4, PCB_TOP_MM, pos_mm.z), 2.8)

	# Matte 4-digit display housing + recessed dark matte face
	const FACE_THICKNESS_MM: float = 0.45
	var housing_h: float = BEZEL_TOP_MM - PCB_TOP_MM - FACE_THICKNESS_MM
	body.box(
		PartMaterials.make(HOUSING_COLOR, 0.8),
		Vector3(BEZEL_WIDTH_MM, housing_h, BEZEL_DEPTH_MM),
		Vector3(BEZEL_CENTER_X_MM, PCB_TOP_MM + housing_h * 0.5, 0.0), 0.2
	)
	body.box(
		PartMaterials.make(FACE_COLOR, 0.85),
		Vector3(BEZEL_WIDTH_MM - 0.15, FACE_THICKNESS_MM + 0.15, BEZEL_DEPTH_MM - 0.15),
		Vector3(BEZEL_CENTER_X_MM, BEZEL_TOP_MM - (FACE_THICKNESS_MM + 0.15) * 0.5, 0.0), 0.08
	)
	# Small decoupling caps & silkscreen mark on PCB beside bezel
	BoardDetails.passive(body, -13.5, -8.5, PCB_TOP_MM, true, false, 1.5)
	BoardDetails.passive(body, -13.5, 8.5, PCB_TOP_MM, false, false, 1.5)
	silk.text(ink, "TM1637", 1.1, Vector3(BEZEL_CENTER_X_MM, PCB_TOP_MM, 9.6), 12.0)


func _draw_segment(piece: PartMesh, digit_idx: int, segment: String) -> void:
	var center := Vector2(BEZEL_CENTER_X_MM + DIGIT_OFFSETS_X_MM[digit_idx], 0.0)
	var ends: Array[Vector2] = _get_bar_ends(segment)
	var along: Vector2 = ends[0].direction_to(ends[1])
	var across: Vector2 = along.orthogonal() * BAR_HALF_WIDTH_MM
	var from: Vector2 = ends[0] + along * BAR_GAP_MM * sqrt(2.0)
	var to: Vector2 = ends[1] - along * BAR_GAP_MM * sqrt(2.0)
	var shoulder: Vector2 = along * BAR_HALF_WIDTH_MM
	var outline := PackedVector2Array()
	for point: Vector2 in [
		from, from + shoulder + across, to - shoulder + across, to, to - shoulder - across, from + shoulder - across,
	]:
		outline.append(center + Vector2(point.x - point.y * LEAN, point.y))
	piece.prism(
		PartMaterials.silk(), outline, data.dimensions_mm.y - BEZEL_TOP_MM + 0.08,
		Vector3(0.0, BEZEL_TOP_MM - 0.08, 0.0), BAR_BEVEL_MM
	)


func _draw_colon(piece: PartMesh) -> void:
	var height_mm: float = data.dimensions_mm.y - BEZEL_TOP_MM + 0.08
	for sz: float in [-COLON_Z_OFFSET_MM, COLON_Z_OFFSET_MM]:
		var dot_center := Vector2(BEZEL_CENTER_X_MM - sz * LEAN, sz)
		piece.prism(
			PartMaterials.silk(), PartMesh.circle(COLON_RADIUS_MM, dot_center, 20),
			height_mm, Vector3(0.0, BEZEL_TOP_MM - 0.08, 0.0), BAR_BEVEL_MM
		)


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


func _apply_mat(mat: StandardMaterial3D, is_lit: bool, energy: float) -> void:
	if mat == null:
		return
	mat.albedo_color = Color(LIT_COLOR * LIT_ALBEDO, 1.0) if is_lit else OFF_COLOR
	mat.emission_enabled = is_lit
	mat.emission = LIT_COLOR if is_lit else Color.BLACK
	mat.emission_energy_multiplier = energy if is_lit else 0.0


func _show_segments() -> void:
	if _digit_materials.is_empty():
		return
	var active: bool = is_powered and display_on
	var duty: float = float(brightness + 1) / float(MAX_BRIGHTNESS + 1)
	var energy: float = EMISSION_ENERGY * pow(duty, BRIGHTNESS_POWER)
	for d: int in DIGIT_COUNT:
		var seg_mats: Array = _digit_materials[d]
		var mask: int = int(segments[d]) if active else 0
		for s: int in SEG_NAMES.size():
			_apply_mat(seg_mats[s] as StandardMaterial3D, ((mask >> s) & 1) != 0, energy)
	var colon_lit: bool = active and (int(segments[1]) & 0x80) != 0
	_apply_mat(_colon_material, colon_lit, energy)


# ---------------------------------------------------------------------------
# State & Headless Getter
# ---------------------------------------------------------------------------
func _clear_registers() -> void:
	segments = PackedByteArray([0, 0, 0, 0])
	brightness = MAX_BRIGHTNESS
	display_on = true


func reset_visuals() -> void:
	_clear_registers()
	_set_power(false, 0.0)


func _set_power(powered: bool, supply_v: float) -> void:
	is_powered = powered
	vcc_v = supply_v
	_show_segments()


## Receives a TM1637 2-wire serial update from BusManager.tm1637_update() after CLK/DIO/GND verification.
func apply_tm1637_command(new_segments: PackedByteArray, new_brightness: int, new_on: bool) -> bool:
	if not _is_listening(vcc_v):
		return false
	for i: int in mini(new_segments.size(), DIGIT_COUNT):
		segments[i] = new_segments[i] & 0xFF
	brightness = clampi(new_brightness, 0, MAX_BRIGHTNESS)
	display_on = new_on
	_show_segments()
	return true


func get_lit_segment_count() -> int:
	if not display_on:
		return 0
	var count: int = 0
	for d: int in DIGIT_COUNT:
		var mask: int = int(segments[d]) & 0x7F
		for bit: int in 7:
			count += (mask >> bit) & 1
	if (int(segments[1]) & 0x80) != 0:
		count += 2  # Two LEDs form the center colon
	return count


## Headless inspection state for tests and tooling.
func get_tm1637_state() -> Dictionary:
	var active: bool = is_powered and display_on
	var out_segs := PackedByteArray([0, 0, 0, 0])
	if active:
		for i: int in DIGIT_COUNT:
			out_segs[i] = segments[i]
	var colon: bool = active and (int(segments[1]) & 0x80) != 0
	return {
		"segments": out_segs,
		"colon": colon,
		"brightness": brightness,
		"display_on": display_on,
		"powered": is_powered,
		"vcc_v": vcc_v,
		"lit_segments": get_lit_segment_count() if active else 0,
		"current_a": maxf(vcc_v, 0.0) / get_load_ohm(),
	}


# ---------------------------------------------------------------------------
# Circuit & Dynamic MNA Load
# ---------------------------------------------------------------------------
func get_resistor_sections() -> Array[Dictionary]:
	return [{ "a": "VCC", "b": "GND", "ohm": NOMINAL_V / QUIESCENT_A, "is_load": true }]


func get_nominal_a() -> float:
	var lit: int = get_lit_segment_count()
	if lit <= 0:
		return QUIESCENT_A
	var duty: float = float(brightness + 1) / float(MAX_BRIGHTNESS + 1)
	return QUIESCENT_A + float(lit) * PER_SEG_MAX_A * duty


func get_load_ohm() -> float:
	return NOMINAL_V / get_nominal_a()


func _is_listening(supply_v: float) -> bool:
	return (
		supply_v >= data.get_sim_float("min_v", DEFAULT_MIN_V) - CircuitSolution.MIN_V_TOLERANCE_V
		or (supply_v > FORGET_V and get_nominal_a() > QUIESCENT_A)
	)


func update_load(supply_v: float, _frame: PackedInt32Array) -> bool:
	var before_a: float = get_nominal_a()
	if supply_v <= FORGET_V:
		_clear_registers()
	return not is_equal_approx(get_nominal_a(), before_a)


func evaluate(solution: CircuitSolution) -> void:
	var volts: float = CircuitSolution.get_difference_v(
		solution.get_pin_state(component.instance_id, "VCC"), solution.get_pin_state(component.instance_id, "GND")
	)
	_set_power(solution.is_module_powered(component), volts if is_finite(volts) else 0.0)
	_report(solution)


func cut_power(solution: CircuitSolution) -> void:
	_clear_registers()
	_set_power(false, 0.0)
	_report(solution)


func _report(solution: CircuitSolution) -> void:
	solution.report(STATE, component, get_tm1637_state())
