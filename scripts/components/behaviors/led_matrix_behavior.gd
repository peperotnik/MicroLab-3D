class_name LedMatrixBehavior
extends ComponentBehavior
## 8x8 red LED matrix module driven by a MAX7219 serial controller over 3-wire SPI (DIN, CLK, CS).
## Receives 16-bit [register, data] commands via BusManager.spi_transfer(), stamps dynamic MNA current
## proportional to lit dots and intensity, and renders all 64 raised diffused LED dots in one shared
## UV-mapped ArrayMesh with per-instance isolated albedo/emission ImageTextures (zero Bloom when dark).

const SIM_TYPE: String = "led_matrix_max7219"
const STATE: StringName = &"led_matrix"
const GRID_SIZE: int = 8
const MAX_INTENSITY: int = 15
const DEFAULT_MIN_V: float = 4.0

## Electrical model at 5.0 V: 5 mA quiescent + 5 mA per lit LED at full intensity (64 * 5 mA = 320 mA).
const NOMINAL_V: float = 5.0
const QUIESCENT_A: float = 0.005
const PER_LED_MAX_A: float = 0.005
const FORGET_V: float = 0.05

## MAX7219 registers.
const REG_NOOP: int = 0x00
const REG_DIGIT_0: int = 0x01
const REG_DIGIT_7: int = 0x08
const REG_DECODE_MODE: int = 0x09
const REG_INTENSITY: int = 0x0A
const REG_SCAN_LIMIT: int = 0x0B
const REG_SHUTDOWN: int = 0x0C
const REG_DISPLAY_TEST: int = 0x0F

## 3D geometry (all mm, converted through Units in PartMesh / _build_dots_mesh).
const MODULE_Z_CENTER_MM: float = -1.0
const PCB_SIZE_MM: float = 32.0
const PCB_TOP_MM: float = 1.6
const BLOCK_SIZE_MM: float = 31.6
const BLOCK_BOTTOM_MM: float = 3.2
const BLOCK_TOP_MM: float = 13.75
const DOT_PITCH_MM: float = 3.7
const DOT_RADIUS_MM: float = 1.42
const DOT_HEIGHT_MM: float = 0.22
const DOT_SIDES: int = 16
const PIN_Y_MM: float = 2.0
const PIN_BASE_Z_MM: float = 15.0
const PIN_TIP_Z_MM: float = 17.0

const PCB_COLOR := Color(0.055, 0.135, 0.27)
const HOUSING_COLOR := Color(0.04, 0.042, 0.048)
const FACE_COLOR := Color(0.022, 0.023, 0.027)
const OFF_DOT_COLOR := Color(0.32, 0.30, 0.29)
const LIT_LED_COLOR := Color(1.0, 0.14, 0.10)
const LIT_ALBEDO: float = 0.22
const DOT_ROUGHNESS: float = 0.65
const EMISSION_ENERGY: float = 4.2
const BRIGHTNESS_POWER: float = 0.5

## Shared UV-mapped 64-dot ArrayMesh across all instances.
static var _shared_dots_mesh: ArrayMesh = null

var is_powered: bool = false
var vcc_v: float = 0.0
var shutdown_mode: bool = true
var intensity: int = 0
var display_test: bool = false
## 8 row bytes (row 0 = top / -Z, bit 7 = col 0 / -X, bit 0 = col 7 / +X).
var rows := PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])

var _has_pending_reg: bool = false
var _pending_reg: int = 0

var _dots_material: StandardMaterial3D = null
var _albedo_image: Image = null
var _emission_image: Image = null
var _albedo_texture: ImageTexture = null
var _emission_texture: ImageTexture = null


func get_required_pins() -> PackedStringArray:
	return ["VCC", "GND", "DIN", "CS", "CLK"]


func parse_simulation(sim_raw: Dictionary, sim_clean: Dictionary, _errors: PackedStringArray) -> bool:
	sim_clean["min_v"] = sim_clean.get("min_v", DEFAULT_MIN_V)
	return true


# ---------------------------------------------------------------------------
# Look
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	_albedo_image = Image.create_empty(GRID_SIZE, GRID_SIZE, false, Image.FORMAT_RGB8)
	_emission_image = Image.create_empty(GRID_SIZE, GRID_SIZE, false, Image.FORMAT_RGB8)
	_albedo_image.fill(OFF_DOT_COLOR)
	_emission_image.fill(Color.BLACK)
	_albedo_texture = ImageTexture.create_from_image(_albedo_image)
	_emission_texture = ImageTexture.create_from_image(_emission_image)

	_dots_material = StandardMaterial3D.new()
	_dots_material.roughness = DOT_ROUGHNESS
	_dots_material.metallic = 0.0
	_dots_material.albedo_color = Color.WHITE
	_dots_material.albedo_texture = _albedo_texture
	_dots_material.emission_enabled = false
	_dots_material.emission = Color.WHITE
	_dots_material.emission_texture = _emission_texture
	_dots_material.emission_energy_multiplier = 0.0
	_dots_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST

	var dots_node := MeshInstance3D.new()
	dots_node.name = "MatrixDots"
	dots_node.mesh = _get_dots_mesh()
	dots_node.material_override = _dots_material
	parent.add_child(dots_node)
	_update_visuals()


## Right-angle pins are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var ink: Material = PartMaterials.silk()
	var gold: Material = PartMaterials.gold()
	# Base matte blue PCB centered at MODULE_Z_CENTER_MM
	body.at = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, MODULE_Z_CENTER_MM))
	body.circuit_board(
		PartMaterials.solder_mask(PCB_COLOR, 0.75), PartMaterials.board_edge(),
		Vector3(PCB_SIZE_MM, PCB_TOP_MM, PCB_SIZE_MM), 0.0, Vector2(13.5, 13.5), 1.3
	)
	# MAX7219 SOIC-24 chip + decoupling passive visible in the gap between PCB and matrix block
	BoardDetails.chip(body, Vector3(15.2, 1.3, 7.5), 0.0, 0.0, PCB_TOP_MM, 12)
	BoardDetails.passive(body, -10.5, 9.5, PCB_TOP_MM, true, false, 1.6)
	BoardDetails.passive(body, 10.5, 9.5, PCB_TOP_MM, false, false, 1.6)
	# Two 8-pin female socket rails supporting the LED matrix housing
	for side: float in [-1.0, 1.0]:
		body.box(
			PartMaterials.black_plastic(), Vector3(2.4, BLOCK_BOTTOM_MM - PCB_TOP_MM, 21.0),
			Vector3(side * 10.16, (BLOCK_BOTTOM_MM + PCB_TOP_MM) * 0.5, 0.0), 0.1
		)
	# Matte dark 8x8 matrix plastic housing + black recessed face
	body.box(
		PartMaterials.make(HOUSING_COLOR, 0.78),
		Vector3(BLOCK_SIZE_MM, BLOCK_TOP_MM - BLOCK_BOTTOM_MM - 0.3, BLOCK_SIZE_MM),
		Vector3(0.0, (BLOCK_BOTTOM_MM + BLOCK_TOP_MM - 0.3) * 0.5, 0.0), 0.25
	)
	body.box(
		PartMaterials.make(FACE_COLOR, 0.85),
		Vector3(BLOCK_SIZE_MM - 0.4, 0.4, BLOCK_SIZE_MM - 0.4),
		Vector3(0.0, BLOCK_TOP_MM - 0.2, 0.0), 0.08
	)
	body.at = Transform3D.IDENTITY

	# Right-angle 5-pin header along +Z edge (header front flush at z=15.0, pins protrude to z=17.0 at y=2.0)
	body.box(
		PartMaterials.black_plastic(), Vector3(13.0, 2.5, 1.6),
		Vector3(0.0, PIN_Y_MM, PIN_BASE_Z_MM - 0.8), 0.12
	)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		var pin_len: float = PIN_TIP_Z_MM - PIN_BASE_Z_MM + 0.5
		body.box(
			gold, Vector3(BoardDetails.PIN_MM, BoardDetails.PIN_MM, pin_len),
			Vector3(pos_mm.x, pos_mm.y, PIN_TIP_Z_MM - pin_len * 0.5), 0.12
		)
		silk.text(ink, pin["id"], 0.85, Vector3(pos_mm.x, BLOCK_TOP_MM, MODULE_Z_CENTER_MM + 14.9), 2.3)
	silk.text(ink, "MAX7219  8x8", 0.95, Vector3(0.0, BLOCK_TOP_MM, MODULE_Z_CENTER_MM - 14.9), 18.0)


## Builds one shared UV-mapped ArrayMesh containing all 64 raised 3D LED dots.
## Every vertex of dot (row, col) maps to pixel (col, row) in the 8x8 ImageTexture.
static func _get_dots_mesh() -> ArrayMesh:
	if _shared_dots_mesh != null:
		return _shared_dots_mesh
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var start_offset: float = -float(GRID_SIZE - 1) * 0.5 * DOT_PITCH_MM
	var base_y: float = BLOCK_TOP_MM - 0.02
	var top_y: float = BLOCK_TOP_MM + DOT_HEIGHT_MM
	var bevel_r: float = DOT_RADIUS_MM - 0.14
	for row: int in GRID_SIZE:
		for col: int in GRID_SIZE:
			var cx: float = start_offset + col * DOT_PITCH_MM
			var cz: float = MODULE_Z_CENTER_MM + start_offset + row * DOT_PITCH_MM
			var uv := Vector2((float(col) + 0.5) / float(GRID_SIZE), (float(row) + 0.5) / float(GRID_SIZE))
			for step: int in DOT_SIDES:
				var a0: float = TAU * float(step) / float(DOT_SIDES)
				var a1: float = TAU * float(step + 1) / float(DOT_SIDES)
				var d0 := Vector3(cos(a0), 0.0, sin(a0))
				var d1 := Vector3(cos(a1), 0.0, sin(a1))
				var center_top := Units.mm_v3(cx, top_y, cz)
				var top0 := Units.mm_v3(cx + d0.x * bevel_r, top_y, cz + d0.z * bevel_r)
				var top1 := Units.mm_v3(cx + d1.x * bevel_r, top_y, cz + d1.z * bevel_r)
				var mid0 := Units.mm_v3(cx + d0.x * DOT_RADIUS_MM, top_y - 0.10, cz + d0.z * DOT_RADIUS_MM)
				var mid1 := Units.mm_v3(cx + d1.x * DOT_RADIUS_MM, top_y - 0.10, cz + d1.z * DOT_RADIUS_MM)
				var bot0 := Units.mm_v3(cx + d0.x * DOT_RADIUS_MM, base_y, cz + d0.z * DOT_RADIUS_MM)
				var bot1 := Units.mm_v3(cx + d1.x * DOT_RADIUS_MM, base_y, cz + d1.z * DOT_RADIUS_MM)
				# Top cap (clockwise when viewed from +Y -> top0, top1, center_top)
				_append_tri(verts, norms, uvs, center_top, top0, top1, Vector3.UP, Vector3.UP, Vector3.UP, uv)
				# Bevel ring
				var n0: Vector3 = (d0 + Vector3.UP).normalized()
				var n1: Vector3 = (d1 + Vector3.UP).normalized()
				_append_tri(verts, norms, uvs, top0, mid0, mid1, n0, n0, n1, uv)
				_append_tri(verts, norms, uvs, top0, mid1, top1, n0, n1, n1, uv)
				# Cylinder skirt
				_append_tri(verts, norms, uvs, mid0, bot0, bot1, d0, d0, d1, uv)
				_append_tri(verts, norms, uvs, mid0, bot1, mid1, d0, d1, d1, uv)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_shared_dots_mesh = mesh
	return _shared_dots_mesh


static func _append_tri(
	verts: PackedVector3Array,
	norms: PackedVector3Array,
	uvs: PackedVector2Array,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	na: Vector3,
	nb: Vector3,
	nc: Vector3,
	uv: Vector2
) -> void:
	var cw: bool = (b - a).cross(c - a).dot(na + nb + nc) < 0.0
	verts.append(a)
	verts.append(b if cw else c)
	verts.append(c if cw else b)
	norms.append(na)
	norms.append(nb if cw else nc)
	norms.append(nc if cw else nb)
	uvs.append(uv)
	uvs.append(uv)
	uvs.append(uv)


func _update_visuals() -> void:
	if _dots_material == null or _albedo_image == null or _emission_image == null:
		return
	var active: bool = is_powered and (display_test or not shutdown_mode)
	var any_lit: bool = false
	var lit_albedo := Color(LIT_LED_COLOR * LIT_ALBEDO, 1.0)
	for row: int in GRID_SIZE:
		var bits: int = 0xFF if display_test else int(rows[row])
		for col: int in GRID_SIZE:
			var lit: bool = active and ((bits >> (7 - col)) & 1) != 0
			if lit:
				any_lit = true
				_albedo_image.set_pixel(col, row, lit_albedo)
				_emission_image.set_pixel(col, row, LIT_LED_COLOR)
			else:
				_albedo_image.set_pixel(col, row, OFF_DOT_COLOR)
				_emission_image.set_pixel(col, row, Color.BLACK)
	_albedo_texture.update(_albedo_image)
	_emission_texture.update(_emission_image)
	_dots_material.emission_enabled = any_lit
	if any_lit:
		var duty: float = 1.0 if display_test else float(intensity + 1) / float(MAX_INTENSITY + 1)
		_dots_material.emission_energy_multiplier = EMISSION_ENERGY * pow(duty, BRIGHTNESS_POWER)
	else:
		_dots_material.emission_energy_multiplier = 0.0


# ---------------------------------------------------------------------------
# State & Headless Getter
# ---------------------------------------------------------------------------
func _clear_registers() -> void:
	shutdown_mode = true
	intensity = 0
	display_test = false
	rows.fill(0)
	_has_pending_reg = false
	_pending_reg = 0


func reset_visuals() -> void:
	_clear_registers()
	_set_power(false, 0.0)


func _set_power(powered: bool, supply_v: float) -> void:
	is_powered = powered
	vcc_v = supply_v
	_update_visuals()


func get_lit_dot_count() -> int:
	if display_test:
		return GRID_SIZE * GRID_SIZE
	if shutdown_mode:
		return 0
	var count: int = 0
	for row: int in GRID_SIZE:
		var bits: int = int(rows[row])
		for col: int in GRID_SIZE:
			count += (bits >> col) & 1
	return count


## Headless inspection state for tests and tooling.
func get_matrix_state() -> Dictionary:
	var active: bool = is_powered and (display_test or not shutdown_mode)
	var duty: float = (1.0 if display_test else float(intensity + 1) / float(MAX_INTENSITY + 1)) if active else 0.0
	var grid: Array = []
	var intensity_grid: Array = []
	var active_rows := PackedByteArray()
	active_rows.resize(GRID_SIZE)
	var lit_count: int = 0
	for row: int in GRID_SIZE:
		var bits: int = (0xFF if display_test else int(rows[row])) if active else 0
		active_rows[row] = bits
		var row_bools: Array[bool] = []
		var row_vals: Array[float] = []
		for col: int in GRID_SIZE:
			var on: bool = ((bits >> (7 - col)) & 1) != 0
			row_bools.append(on)
			row_vals.append(duty if on else 0.0)
			if on:
				lit_count += 1
		grid.append(row_bools)
		intensity_grid.append(row_vals)
	return {
		"grid": grid,
		"intensity_grid": intensity_grid,
		"rows": active_rows,
		"intensity": intensity,
		"shutdown": shutdown_mode,
		"powered": is_powered,
		"vcc_v": vcc_v,
		"lit_count": lit_count,
		"current_a": maxf(vcc_v, 0.0) / get_load_ohm(),
	}


# ---------------------------------------------------------------------------
# SPI Device Hook (BusManager integration — software or hardware SPI)
# ---------------------------------------------------------------------------
func get_spi_device() -> Dictionary:
	return {
		"mosi": "DIN",
		"miso": "",
		"sck": "CLK",
		"cs": "CS",
		"gnd": "GND",
		"on_transfer": _on_spi_transfer,
		"is_powered": _is_spi_ready,
	}


func _is_spi_ready() -> bool:
	return _is_listening(vcc_v)


## Receives MAX7219 16-bit packets as two consecutive SPI bytes: [register, data].
func _on_spi_transfer(tx_byte: int) -> int:
	if not _is_listening(vcc_v):
		_has_pending_reg = false
		return 0xFF
	var b: int = tx_byte & 0xFF
	if not _has_pending_reg:
		_pending_reg = b & 0x0F
		_has_pending_reg = true
		return 0xFF
	_has_pending_reg = false
	_apply_register(_pending_reg, b)
	return 0xFF


func _apply_register(reg: int, val: int) -> void:
	if reg >= REG_DIGIT_0 and reg <= REG_DIGIT_7:
		rows[reg - REG_DIGIT_0] = val & 0xFF
	elif reg == REG_INTENSITY:
		intensity = val & 0x0F
	elif reg == REG_SHUTDOWN:
		shutdown_mode = (val & 0x01) == 0
	elif reg == REG_DISPLAY_TEST:
		display_test = (val & 0x01) != 0
	elif reg == REG_DECODE_MODE or reg == REG_SCAN_LIMIT or reg == REG_NOOP:
		pass
	_update_visuals()


# ---------------------------------------------------------------------------
# Circuit & Dynamic MNA Load
# ---------------------------------------------------------------------------
func get_resistor_sections() -> Array[Dictionary]:
	return [{ "a": "VCC", "b": "GND", "ohm": NOMINAL_V / QUIESCENT_A, "is_load": true }]


func get_nominal_a() -> float:
	var lit: int = get_lit_dot_count()
	if lit <= 0:
		return QUIESCENT_A
	var duty: float = 1.0 if display_test else float(intensity + 1) / float(MAX_INTENSITY + 1)
	return QUIESCENT_A + float(lit) * PER_LED_MAX_A * duty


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
	solution.report(STATE, component, get_matrix_state())
