class_name Lcd16x2Behavior
extends ComponentBehavior
## 16x2 HD44780 character LCD with a PCF8574 I2C backpack (configurable 0x27 / 0x3F address).
## Renders crisp 5x8 dot-matrix characters (plus up to 8 custom glyphs 0..7) on a per-instance
## ImageTexture updated via a dirty flag at most once per frame, stamps dynamic MNA current for
## backlight ON (~22 mA) vs OFF (~2 mA), and integrates with BusManager & LiveBusDecoder over I2C.

const SIM_TYPE: String = "lcd_16x2_i2c"
const STATE: StringName = &"lcd_16x2"
const I2C_ADDRESS: StringName = &"i2c_address"

const COLS: int = 16
const ROWS: int = 2
const CUSTOM_CHAR_SLOTS: int = 8
const DEFAULT_I2C_ADDRESS: int = 0x27
const ALT_I2C_ADDRESS: int = 0x3F
const VALID_I2C_ADDRESSES: Array[int] = [DEFAULT_I2C_ADDRESS, ALT_I2C_ADDRESS]
const DEFAULT_MIN_V: float = 4.5

## Electrical model at 5.0 V: 2 mA logic quiescent + 20 mA backlight LED = 22 mA when lit.
const NOMINAL_V: float = 5.0
const QUIESCENT_A: float = 0.002
const BACKLIGHT_A: float = 0.020
const FORGET_V: float = 0.05

## High-level I2C command framing sent by LiquidCrystal_I2C.h wrapper through BusManager.i2c_write().
const CMD_PREFIX: int = 0xFE
const CMD_INIT: int = 0x01
const CMD_CLEAR: int = 0x02
const CMD_HOME: int = 0x03
const CMD_CURSOR: int = 0x04
const CMD_BACKLIGHT: int = 0x05
const CMD_PRINT: int = 0x06
const CMD_WRITE: int = 0x07
const CMD_CREATE_CHAR: int = 0x08
const CMD_DISPLAY: int = 0x09

## Texture layout: 16 chars x (5px glyph + 1px gap) + margins -> 104 x 28 px.
const TEX_W: int = 104
const TEX_H: int = 28
const CELL_W: int = 6
const CELL_H: int = 10
const MARGIN_X: int = 4
const MARGIN_Y: int = 5

## 3D geometry (all mm, converted through Units in PartMesh / _get_screen_mesh).
const PCB_CENTER_X_MM: float = 1.8
const PCB_WIDTH_MM: float = 76.4
const PCB_DEPTH_MM: float = 36.0
const PCB_TOP_MM: float = 1.6
const PIN_Y_MM: float = 2.0
const PIN_BASE_X_MM: float = -38.0
const PIN_TIP_X_MM: float = -40.0
const BEZEL_WIDTH_MM: float = 71.0
const BEZEL_DEPTH_MM: float = 24.0
const BEZEL_TOP_MM: float = 12.95
const WINDOW_WIDTH_MM: float = 64.5
const WINDOW_DEPTH_MM: float = 14.5
const SCREEN_Y_MM: float = 12.60

const PCB_COLOR := Color(0.055, 0.25, 0.11)
const BEZEL_COLOR := Color(0.08, 0.085, 0.095)
const UNPOWERED_BG := Color(0.16, 0.20, 0.14)
const REFLECTIVE_BG := Color(0.32, 0.42, 0.24)
const BACKLIT_BG := Color(0.44, 0.66, 0.12)
const CELL_SHADOW_LIT := Color(0.38, 0.58, 0.10)
const CELL_SHADOW_DIM := Color(0.28, 0.37, 0.21)
const PIXEL_DARK_LIT := Color(0.02, 0.06, 0.02)
const PIXEL_DARK_DIM := Color(0.08, 0.13, 0.06)
const SCREEN_ROUGHNESS: float = 0.78
const BACKLIGHT_EMISSION_ENERGY: float = 0.70

static var _shared_screen_mesh: ArrayMesh = null

var i2c_address: int = DEFAULT_I2C_ADDRESS
var is_powered: bool = false
var vcc_v: float = 0.0
var backlight_on: bool = false
var display_on: bool = true
var cursor_col: int = 0
var cursor_row: int = 0
## 2 rows x 16 character codes (0..7 = custom chars, 32..126 = ASCII).
var _cells: Array[PackedInt32Array] = []
## 8 custom 5x8 glyphs (each 8 bytes, 5 LSBs per row, row 0 = top, bit 4 = left).
var _custom_chars: Array[PackedByteArray] = []

var _screen_material: StandardMaterial3D = null
var _screen_image: Image = null
var _screen_texture: ImageTexture = null
var _texture_dirty: bool = true


func _init() -> void:
	_init_buffers()


func _init_buffers() -> void:
	_cells.clear()
	for _r: int in ROWS:
		var row := PackedInt32Array()
		row.resize(COLS)
		row.fill(32)
		_cells.append(row)
	_custom_chars.clear()
	for _s: int in CUSTOM_CHAR_SLOTS:
		var glyph := PackedByteArray()
		glyph.resize(8)
		glyph.fill(0)
		_custom_chars.append(glyph)


func get_required_pins() -> PackedStringArray:
	return ["GND", "VCC", "SDA", "SCL"]


func parse_simulation(_sim_raw: Dictionary, sim_clean: Dictionary, _errors: PackedStringArray) -> bool:
	sim_clean["min_v"] = sim_clean.get("min_v", DEFAULT_MIN_V)
	return true


# ---------------------------------------------------------------------------
# 3D Look & Per-Instance Dirty-Flagged ImageTexture
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	_screen_image = Image.create_empty(TEX_W, TEX_H, false, Image.FORMAT_RGB8)
	_screen_image.fill(UNPOWERED_BG)
	_screen_texture = ImageTexture.create_from_image(_screen_image)

	_screen_material = StandardMaterial3D.new()
	_screen_material.roughness = SCREEN_ROUGHNESS
	_screen_material.metallic = 0.0
	_screen_material.metallic_specular = 0.08
	_screen_material.albedo_color = Color.WHITE
	_screen_material.albedo_texture = _screen_texture
	_screen_material.emission_enabled = false
	_screen_material.emission = Color.WHITE
	_screen_material.emission_texture = _screen_texture
	_screen_material.emission_energy_multiplier = 0.0
	_screen_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_screen_material.texture_repeat = false

	var screen_node := MeshInstance3D.new()
	screen_node.name = "LcdScreen"
	screen_node.mesh = _get_screen_mesh()
	screen_node.material_override = _screen_material
	parent.add_child(screen_node)
	_texture_dirty = true
	flush_display()


## Right-angle header pins are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var ink: Material = PartMaterials.silk()
	var gold: Material = PartMaterials.gold()
	var bezel_mat: Material = PartMaterials.make(BEZEL_COLOR, 0.58, 0.55)

	# Matte green PCB centered at PCB_CENTER_X_MM with 4 corner mounting holes
	body.at = Transform3D(Basis.IDENTITY, Vector3(PCB_CENTER_X_MM, 0.0, 0.0))
	body.circuit_board(
		PartMaterials.solder_mask(PCB_COLOR, 0.72), PartMaterials.board_edge(),
		Vector3(PCB_WIDTH_MM, PCB_TOP_MM, PCB_DEPTH_MM), 0.0, Vector2(35.2, 15.2), 1.4
	)
	for sx: float in [-35.2, 35.2]:
		for sz: float in [-15.2, 15.2]:
			silk.disc(gold, 2.05, 1.4, Vector3(sx, PCB_TOP_MM, sz))

	# 16-pin solder row along the top (-Z) edge of the classic 1602A PCB
	for i: int in 16:
		var px: float = -30.5 + float(i) * 2.54
		silk.disc(gold, 0.85, 0.35, Vector3(px, PCB_TOP_MM, -15.5))

	# Dark metallic bezel surrounding the recessed LCD viewing window
	var bezel_h: float = BEZEL_TOP_MM - PCB_TOP_MM
	var side_w: float = (BEZEL_WIDTH_MM - WINDOW_WIDTH_MM) * 0.5
	var rim_d: float = (BEZEL_DEPTH_MM - WINDOW_DEPTH_MM) * 0.5
	# Backing block under the LCD glass
	body.box(
		PartMaterials.black_plastic(),
		Vector3(BEZEL_WIDTH_MM - 0.6, SCREEN_Y_MM - PCB_TOP_MM - 0.05, BEZEL_DEPTH_MM - 0.6),
		Vector3(0.0, (SCREEN_Y_MM + PCB_TOP_MM - 0.05) * 0.5, 0.0), 0.1
	)
	# Four bezel frame walls up to BEZEL_TOP_MM
	for side: float in [-1.0, 1.0]:
		body.box(
			bezel_mat, Vector3(side_w, bezel_h, BEZEL_DEPTH_MM),
			Vector3(side * (WINDOW_WIDTH_MM + side_w) * 0.5, PCB_TOP_MM + bezel_h * 0.5, 0.0), 0.18
		)
		body.box(
			bezel_mat, Vector3(WINDOW_WIDTH_MM, bezel_h, rim_d),
			Vector3(0.0, PCB_TOP_MM + bezel_h * 0.5, side * (WINDOW_DEPTH_MM + rim_d) * 0.5), 0.18
		)
	# Small I2C contrast trimmer accent on left PCB margin
	body.box(
		PartMaterials.make(Color(0.10, 0.28, 0.58), 0.68), Vector3(2.0, 2.4, 5.0),
		Vector3(-36.4, PCB_TOP_MM + 1.2, 10.0), 0.1
	)
	silk.text(ink, "16x2 LCD  I2C", 1.15, Vector3(0.0, PCB_TOP_MM, 15.0), 22.0)
	body.at = Transform3D.IDENTITY

	# Right-angle 4-pin header along -X edge (plastic front flush at x=-38.0, pins protrude to x=-40.0)
	body.box(
		PartMaterials.black_plastic(), Vector3(1.6, 2.5, 10.3),
		Vector3(PIN_BASE_X_MM + 0.8, PIN_Y_MM, 0.0), 0.12
	)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		var pin_len: float = PIN_BASE_X_MM - PIN_TIP_X_MM + 0.5
		body.box(
			gold, Vector3(pin_len, BoardDetails.PIN_MM, BoardDetails.PIN_MM),
			Vector3(PIN_TIP_X_MM + pin_len * 0.5, pos_mm.y, pos_mm.z), 0.12
		)
		silk.text(ink, pin["id"], 0.85, Vector3(-34.8, PCB_TOP_MM, pos_mm.z), 2.8)


static func _get_screen_mesh() -> ArrayMesh:
	if _shared_screen_mesh != null:
		return _shared_screen_mesh
	var hw: float = WINDOW_WIDTH_MM * 0.5
	var hd: float = WINDOW_DEPTH_MM * 0.5
	var cx: float = PCB_CENTER_X_MM
	var y: float = SCREEN_Y_MM
	var verts := PackedVector3Array([
		Units.mm_v3(cx - hw, y, -hd),
		Units.mm_v3(cx + hw, y, -hd),
		Units.mm_v3(cx + hw, y, hd),
		Units.mm_v3(cx - hw, y, -hd),
		Units.mm_v3(cx + hw, y, hd),
		Units.mm_v3(cx - hw, y, hd),
	])
	var norms := PackedVector3Array([
		Vector3.UP, Vector3.UP, Vector3.UP,
		Vector3.UP, Vector3.UP, Vector3.UP,
	])
	var uvs := PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0),
		Vector2(0.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0),
	])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_shared_screen_mesh = mesh
	return _shared_screen_mesh


func is_display_dirty() -> bool:
	return _texture_dirty


## Uploads the per-instance ImageTexture at most once per frame when dirty.
func flush_display() -> void:
	if not _texture_dirty or _screen_material == null or _screen_image == null:
		return
	_texture_dirty = false
	var lit: bool = is_powered and backlight_on
	if not is_powered:
		_screen_image.fill(UNPOWERED_BG)
	else:
		var bg: Color = BACKLIT_BG if lit else REFLECTIVE_BG
		var cell_bg: Color = CELL_SHADOW_LIT if lit else CELL_SHADOW_DIM
		var px_col: Color = PIXEL_DARK_LIT if lit else PIXEL_DARK_DIM
		_screen_image.fill(bg)
		for row: int in ROWS:
			var oy: int = MARGIN_Y + row * CELL_H
			for col: int in COLS:
				var ox: int = MARGIN_X + col * CELL_W
				# Subtle 5x8 LCD character matrix cell background
				for py: int in 8:
					for px: int in 5:
						_screen_image.set_pixel(ox + px, oy + py, cell_bg)
				if not display_on:
					continue
				var code: int = _cells[row][col]
				if code == 32:
					continue
				if code >= 0 and code < CUSTOM_CHAR_SLOTS:
					var glyph: PackedByteArray = _custom_chars[code]
					for py: int in 8:
						var bits: int = int(glyph[py])
						for px: int in 5:
							if ((bits >> (4 - px)) & 1) != 0:
								_screen_image.set_pixel(ox + px, oy + py, px_col)
				else:
					var cols_5x7: PackedByteArray = OledFont.get_columns(code)
					for px: int in OledFont.COLUMNS:
						var bits: int = int(cols_5x7[px])
						for py: int in 7:
							if ((bits >> py) & 1) != 0:
								_screen_image.set_pixel(ox + px, oy + py, px_col)
	_screen_texture.update(_screen_image)
	_screen_material.albedo_color = Color(0.55, 0.55, 0.55) if lit else Color.WHITE
	_screen_material.emission_enabled = lit
	_screen_material.emission_energy_multiplier = BACKLIGHT_EMISSION_ENERGY if lit else 0.0


# ---------------------------------------------------------------------------
# Configurable I2C Address (Inspector, Undo/Redo, Duplicate, Save/Load)
# ---------------------------------------------------------------------------
func get_i2c_address() -> int:
	return i2c_address


func set_i2c_address(addr: int) -> void:
	var clean: int = addr & 0x7F
	if clean in VALID_I2C_ADDRESSES:
		i2c_address = clean


func get_value_spec(key: StringName) -> Dictionary:
	if key != I2C_ADDRESS:
		return {}
	return {
		"undo_label": "I2C Address",
		"range": Vector2(float(DEFAULT_I2C_ADDRESS), float(ALT_I2C_ADDRESS)),
		"changes_circuit": true,
		"is_toggle": true,
	}


func get_value(key: StringName) -> float:
	if key == I2C_ADDRESS:
		return float(i2c_address)
	return 0.0


func set_value(key: StringName, value: float) -> void:
	if key == I2C_ADDRESS:
		set_i2c_address(roundi(value))


func format_value(key: StringName) -> String:
	if key == I2C_ADDRESS:
		return "0x%02X" % i2c_address
	return ""


func is_live_selectable() -> bool:
	return true


func get_snapshot() -> Dictionary:
	return { I2C_ADDRESS: i2c_address }


func apply_snapshot(snapshot: Dictionary) -> void:
	if snapshot.has(I2C_ADDRESS):
		set_i2c_address(int(snapshot[I2C_ADDRESS]))


func write_entry(entry: Dictionary) -> void:
	if i2c_address != DEFAULT_I2C_ADDRESS:
		entry["i2c_address"] = i2c_address


func read_entry(entry: Dictionary) -> void:
	set_i2c_address(int(entry.get("i2c_address", DEFAULT_I2C_ADDRESS)))


static func validate_entry(entry: Dictionary, part: ComponentData) -> String:
	if not entry.has("i2c_address"):
		return ""
	var raw: Variant = entry["i2c_address"]
	if not is_finite_number(raw):
		return Loc.t("has an 'i2c_address' that is not a number.")
	var addr: int = roundi(float(raw))
	if not is_equal_approx(float(raw), float(addr)) or not (addr in VALID_I2C_ADDRESSES):
		return Loc.t("has an invalid 'i2c_address' (expected 0x27 or 0x3F).")
	if part != null and part.get_sim_type() != SIM_TYPE:
		return Loc.t("has 'i2c_address' but is not an I2C LCD.")
	return ""


# ---------------------------------------------------------------------------
# State, Reset & Headless Getter
# ---------------------------------------------------------------------------
func _clear_state() -> void:
	backlight_on = false
	display_on = true
	cursor_col = 0
	cursor_row = 0
	for r: int in ROWS:
		_cells[r].fill(32)
	for s: int in CUSTOM_CHAR_SLOTS:
		_custom_chars[s].fill(0)
	_texture_dirty = true


func reset_visuals() -> void:
	_clear_state()
	_set_power(false, 0.0)
	flush_display()


func _set_power(powered: bool, supply_v: float) -> void:
	if is_powered != powered:
		_texture_dirty = true
	is_powered = powered
	vcc_v = supply_v


func _row_to_string(row_idx: int) -> String:
	if not is_powered or not display_on:
		return ""
	var out: String = ""
	for col: int in COLS:
		var code: int = _cells[row_idx][col]
		if code >= 0 and code < CUSTOM_CHAR_SLOTS:
			out += "[%d]" % code
		elif code >= 32 and code <= 126:
			out += String.chr(code)
		else:
			out += " "
	return out.strip_edges(false, true)


## Headless inspection state for tests and tooling.
func get_lcd_state() -> Dictionary:
	var lines := PackedStringArray([_row_to_string(0), _row_to_string(1)])
	var raw_rows: Array[PackedInt32Array] = []
	for r: int in ROWS:
		raw_rows.append(_cells[r].duplicate())
	var custom_copy: Array[PackedByteArray] = []
	for s: int in CUSTOM_CHAR_SLOTS:
		custom_copy.append(_custom_chars[s].duplicate())
	return {
		"lines": lines,
		"raw_rows": raw_rows,
		"backlight": is_powered and backlight_on,
		"display_on": display_on,
		"address": i2c_address,
		"powered": is_powered,
		"vcc_v": vcc_v,
		"cursor": Vector2i(cursor_col, cursor_row),
		"custom_chars": custom_copy,
		"current_a": maxf(vcc_v, 0.0) / get_load_ohm() if is_powered else 0.0,
	}


# ---------------------------------------------------------------------------
# I2C Device Hook (BusManager & LiveBusDecoder Integration)
# ---------------------------------------------------------------------------
func get_i2c_device() -> Dictionary:
	return {
		"address": i2c_address,
		"get_address": get_i2c_address,
		"sda": "SDA",
		"scl": "SCL",
		"gnd": "GND",
		"on_write": _on_i2c_write,
		"is_powered": _is_i2c_ready,
	}


func _is_i2c_ready() -> bool:
	return _is_listening(vcc_v)


func _on_i2c_write(bytes: PackedByteArray) -> void:
	if not _is_listening(vcc_v) or bytes.size() < 2:
		return
	if bytes[0] != CMD_PREFIX:
		return
	var cmd: int = int(bytes[1])
	match cmd:
		CMD_INIT:
			display_on = true
			cursor_col = 0
			cursor_row = 0
			for r: int in ROWS:
				_cells[r].fill(32)
			_texture_dirty = true
		CMD_CLEAR:
			cursor_col = 0
			cursor_row = 0
			for r: int in ROWS:
				_cells[r].fill(32)
			_texture_dirty = true
		CMD_HOME:
			cursor_col = 0
			cursor_row = 0
		CMD_CURSOR:
			if bytes.size() >= 4:
				cursor_col = clampi(int(bytes[2]), 0, COLS - 1)
				cursor_row = clampi(int(bytes[3]), 0, ROWS - 1)
		CMD_BACKLIGHT:
			if bytes.size() >= 3:
				var next_bl: bool = bytes[2] != 0
				if backlight_on != next_bl:
					backlight_on = next_bl
					_texture_dirty = true
		CMD_DISPLAY:
			if bytes.size() >= 3:
				var next_on: bool = bytes[2] != 0
				if display_on != next_on:
					display_on = next_on
					_texture_dirty = true
		CMD_PRINT:
			for i: int in range(2, bytes.size()):
				_put_char(int(bytes[i]))
			_texture_dirty = true
		CMD_WRITE:
			if bytes.size() >= 3:
				_put_char(int(bytes[2]))
				_texture_dirty = true
		CMD_CREATE_CHAR:
			if bytes.size() >= 11:
				var slot: int = int(bytes[2]) & 0x07
				for i: int in 8:
					_custom_chars[slot][i] = int(bytes[3 + i]) & 0x1F
				_texture_dirty = true


func _put_char(code: int) -> void:
	if code == 10:  # '\n'
		cursor_col = 0
		cursor_row = (cursor_row + 1) % ROWS
		return
	if code == 13:  # '\r'
		cursor_col = 0
		return
	if cursor_col >= 0 and cursor_col < COLS and cursor_row >= 0 and cursor_row < ROWS:
		_cells[cursor_row][cursor_col] = code
	cursor_col += 1


# ---------------------------------------------------------------------------
# Circuit & Dynamic MNA Load
# ---------------------------------------------------------------------------
func get_resistor_sections() -> Array[Dictionary]:
	return [{ "a": "VCC", "b": "GND", "ohm": NOMINAL_V / QUIESCENT_A, "is_load": true }]


func get_nominal_a() -> float:
	return QUIESCENT_A + (BACKLIGHT_A if backlight_on else 0.0)


func get_load_ohm() -> float:
	return NOMINAL_V / get_nominal_a()


func _is_listening(supply_v: float) -> bool:
	return (
		supply_v >= data.get_sim_float("min_v", DEFAULT_MIN_V) - CircuitSolution.MIN_V_TOLERANCE_V
		or (supply_v > FORGET_V and backlight_on)
	)


func update_load(supply_v: float, _frame: PackedInt32Array) -> bool:
	var before_a: float = get_nominal_a()
	if supply_v <= FORGET_V:
		_clear_state()
	return not is_equal_approx(get_nominal_a(), before_a)


func evaluate(solution: CircuitSolution) -> void:
	var volts: float = CircuitSolution.get_difference_v(
		solution.get_pin_state(component.instance_id, "VCC"),
		solution.get_pin_state(component.instance_id, "GND")
	)
	_set_power(solution.is_module_powered(component), volts if is_finite(volts) else 0.0)
	flush_display()
	_report(solution)


func cut_power(solution: CircuitSolution) -> void:
	_clear_state()
	_set_power(false, 0.0)
	flush_display()
	_report(solution)


func _report(solution: CircuitSolution) -> void:
	solution.report(STATE, component, get_lcd_state())
