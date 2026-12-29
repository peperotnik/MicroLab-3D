class_name TftSpiBehavior
extends ComponentBehavior
## 1.8" Color SPI TFT Display (160x128 RGB565, ST7735-compatible).
## Maintains a native 128x160 RGB565 framebuffer with rotation 0..3 (128x160 portrait / 160x128 landscape),
## renders to a per-instance ImageTexture updated via a dirty flag at most once per frame, stamps dynamic
## MNA current for backlight ON (~50 mA) vs OFF (~10 mA) controlled by the BL gpio pin (floating-high default),
## and integrates with BusManager.spi_transfer() & LiveBusDecoder.

const SIM_TYPE: String = "tft_spi_160x128"
const STATE: StringName = &"tft_spi"

const NATIVE_W: int = 128
const NATIVE_H: int = 160
const DEFAULT_MIN_V: float = 3.3

## Electrical model at 5.0 V: 10 mA controller quiescent + 40 mA white LED backlight = 50 mA total.
const NOMINAL_V: float = 5.0
const QUIESCENT_A: float = 0.010
const BACKLIGHT_A: float = 0.040
const BACKLIGHT_HIGH_V: float = 0.8
const FORGET_V: float = 0.05

## 3D geometry (all mm, converted through Units in PartMesh / _get_screen_mesh).
const PCB_TOP_MM: float = 1.6
const HEADER_Z_MM: float = 25.0
const HEADER_TOP_MM: float = 4.5
const BEZEL_Z_MM: float = -2.5
const BEZEL_WIDTH_MM: float = 32.0
const BEZEL_DEPTH_MM: float = 44.0
const BEZEL_TOP_MM: float = 5.20
const GLASS_WIDTH_MM: float = 30.4
const GLASS_DEPTH_MM: float = 41.0
const SCREEN_WIDTH_MM: float = 28.0
const SCREEN_DEPTH_MM: float = 35.0
const SCREEN_Y_MM: float = 5.18

const PCB_COLOR := Color(0.45, 0.075, 0.085)
const BEZEL_COLOR := Color(0.05, 0.055, 0.065)
const GLASS_COLOR := Color(0.02, 0.022, 0.028)
const OFF_SCREEN_COLOR := Color(0.025, 0.028, 0.036)
const SCREEN_ROUGHNESS: float = 0.58
const SCREEN_EMISSION_ENERGY: float = 1.85

static var _shared_screen_mesh: ArrayMesh = null
static var _shared_off_image: Image = null

var is_powered: bool = false
var vcc_v: float = 0.0
var backlight_on: bool = true
var initialized: bool = false
var rotation: int = 0
var inverted: bool = false
var draw_count: int = 0
var text_count: int = 0
var texts := PackedStringArray()

## Native 128 x 160 RGB565 framebuffer (row-major: py * NATIVE_W + px).
var _fb := PackedInt32Array()
var _screen_material: StandardMaterial3D = null
var _screen_image: Image = null
var _screen_texture: ImageTexture = null
var _texture_dirty: bool = true
var _upload_count: int = 0


func _init() -> void:
	_fb.resize(NATIVE_W * NATIVE_H)
	_fb.fill(0)


func get_required_pins() -> PackedStringArray:
	return ["VCC", "GND", "CS", "RST", "DC", "MOSI", "SCK", "BL"]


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
	_screen_image = Image.create_empty(NATIVE_W, NATIVE_H, false, Image.FORMAT_RGB8)
	_screen_image.fill(Color.BLACK)
	_screen_texture = ImageTexture.create_from_image(_get_off_image())

	_screen_material = StandardMaterial3D.new()
	_screen_material.roughness = SCREEN_ROUGHNESS
	_screen_material.metallic = 0.0
	_screen_material.albedo_color = Color.WHITE
	_screen_material.albedo_texture = _screen_texture
	_screen_material.emission_enabled = false
	_screen_material.emission = Color.WHITE
	_screen_material.emission_texture = _screen_texture
	_screen_material.emission_energy_multiplier = 0.0
	_screen_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_screen_material.texture_repeat = false

	var screen_node := MeshInstance3D.new()
	screen_node.name = "TftScreen"
	screen_node.mesh = _get_screen_mesh()
	screen_node.material_override = _screen_material
	parent.add_child(screen_node)
	_texture_dirty = true
	flush_display()


## Header pins are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var ink: Material = PartMaterials.silk()
	var gold: Material = PartMaterials.gold()

	# Matte red breakout PCB with 4 corner mounting holes
	body.circuit_board(
		PartMaterials.solder_mask(PCB_COLOR, 0.72), PartMaterials.board_edge(),
		Vector3(dims.x, PCB_TOP_MM, dims.z), 0.0, Vector2(14.8, 25.3), 1.3
	)
	for sx: float in [-14.8, 14.8]:
		for sz: float in [-25.3, 25.3]:
			silk.disc(gold, 1.85, 1.3, Vector3(sx, PCB_TOP_MM, sz))

	# 8-pin vertical male header along +Z edge (plastic top flush at y=4.5, pin tips at y=6.5)
	body.box(
		PartMaterials.black_plastic(), Vector3(20.5, HEADER_TOP_MM - PCB_TOP_MM, 2.54),
		Vector3(0.0, (HEADER_TOP_MM + PCB_TOP_MM) * 0.5, HEADER_Z_MM), 0.12
	)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.pin(body, gold, pos_mm.x, pos_mm.z, PCB_TOP_MM, pos_mm.y)
		silk.text(ink, pin["id"], 0.65, Vector3(pos_mm.x, PCB_TOP_MM, 21.6), 2.3)

	# Matte dark TFT bezel frame & recessed glass surround centered at z=BEZEL_Z_MM
	var bezel_h: float = BEZEL_TOP_MM - PCB_TOP_MM
	body.box(
		PartMaterials.make(BEZEL_COLOR, 0.62, 0.25),
		Vector3(BEZEL_WIDTH_MM, bezel_h - 0.15, BEZEL_DEPTH_MM),
		Vector3(0.0, PCB_TOP_MM + (bezel_h - 0.15) * 0.5, BEZEL_Z_MM), 0.18
	)
	body.box(
		PartMaterials.make(GLASS_COLOR, 0.56, 0.0),
		Vector3(GLASS_WIDTH_MM, 0.20, GLASS_DEPTH_MM),
		Vector3(0.0, BEZEL_TOP_MM - 0.15, BEZEL_Z_MM), 0.06
	)
	silk.text(ink, "1.8\" TFT  ST7735", 0.9, Vector3(0.0, PCB_TOP_MM, -26.2), 20.0)


static func _get_screen_mesh() -> ArrayMesh:
	if _shared_screen_mesh != null:
		return _shared_screen_mesh
	var hw: float = SCREEN_WIDTH_MM * 0.5
	var hd: float = SCREEN_DEPTH_MM * 0.5
	var cz: float = BEZEL_Z_MM
	var y: float = SCREEN_Y_MM
	var verts := PackedVector3Array([
		Units.mm_v3(-hw, y, cz - hd),
		Units.mm_v3(hw, y, cz - hd),
		Units.mm_v3(hw, y, cz + hd),
		Units.mm_v3(-hw, y, cz - hd),
		Units.mm_v3(hw, y, cz + hd),
		Units.mm_v3(-hw, y, cz + hd),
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


func get_texture_upload_count() -> int:
	return _upload_count


static func _get_off_image() -> Image:
	if _shared_off_image == null:
		_shared_off_image = Image.create_empty(NATIVE_W, NATIVE_H, false, Image.FORMAT_RGB8)
		_shared_off_image.fill(OFF_SCREEN_COLOR)
	return _shared_off_image


## Uploads the per-instance ImageTexture at most once per frame when dirty (never per pixel).
func flush_display() -> void:
	if not _texture_dirty or _screen_material == null or _screen_image == null:
		return
	_texture_dirty = false
	var lit: bool = is_powered and backlight_on
	if not lit:
		_screen_texture.update(_get_off_image())
	elif not inverted:
		_screen_texture.update(_screen_image)
	else:
		var inv_img: Image = Image.create_empty(NATIVE_W, NATIVE_H, false, Image.FORMAT_RGB8)
		for py: int in NATIVE_H:
			var row_off: int = py * NATIVE_W
			for px: int in NATIVE_W:
				inv_img.set_pixel(px, py, rgb565_to_color((~_fb[row_off + px]) & 0xFFFF))
		_screen_texture.update(inv_img)
	_upload_count += 1
	_screen_material.emission_enabled = lit
	_screen_material.emission_energy_multiplier = SCREEN_EMISSION_ENERGY if lit else 0.0


static func rgb565_to_color(c565: int) -> Color:
	var r5: int = (c565 >> 11) & 0x1F
	var g6: int = (c565 >> 5) & 0x3F
	var b5: int = c565 & 0x1F
	return Color(float(r5) / 31.0, float(g6) / 63.0, float(b5) / 31.0, 1.0)


static func color565(r: int, g: int, b: int) -> int:
	var rc: int = clampi(r, 0, 255)
	var gc: int = clampi(g, 0, 255)
	var bc: int = clampi(b, 0, 255)
	return ((rc & 0xF8) << 8) | ((gc & 0xFC) << 3) | (bc >> 3)


# ---------------------------------------------------------------------------
# Logical Coordinate Transform & Drawing Primitives
# ---------------------------------------------------------------------------
func get_logical_width() -> int:
	return NATIVE_H if (rotation & 1) == 1 else NATIVE_W


func get_logical_height() -> int:
	return NATIVE_W if (rotation & 1) == 1 else NATIVE_H


func _map_point(x: int, y: int) -> Vector2i:
	match rotation & 3:
		1:
			return Vector2i(NATIVE_W - 1 - y, x)
		2:
			return Vector2i(NATIVE_W - 1 - x, NATIVE_H - 1 - y)
		3:
			return Vector2i(y, NATIVE_H - 1 - x)
	return Vector2i(x, y)


func _set_logical_pixel(x: int, y: int, c565: int) -> void:
	var lw: int = get_logical_width()
	var lh: int = get_logical_height()
	if x < 0 or x >= lw or y < 0 or y >= lh:
		return
	var p: Vector2i = _map_point(x, y)
	var c: int = c565 & 0xFFFF
	_fb[p.y * NATIVE_W + p.x] = c
	if _screen_image != null:
		_screen_image.set_pixel(p.x, p.y, rgb565_to_color(c))


## Returns the RGB565 pixel value at logical (x, y) in the current rotation, or 0 if unpowered/OOB.
func get_pixel(x: int, y: int) -> int:
	if not is_powered:
		return 0
	var lw: int = get_logical_width()
	var lh: int = get_logical_height()
	if x < 0 or x >= lw or y < 0 or y >= lh:
		return 0
	var p: Vector2i = _map_point(x, y)
	var c565: int = _fb[p.y * NATIVE_W + p.x]
	return ((~c565) & 0xFFFF) if inverted else c565


func apply_draw_command(cmd: Dictionary) -> void:
	if not _is_listening(vcc_v):
		return
	var op: String = String(cmd.get("op", ""))
	match op:
		"init":
			initialized = true
			rotation = int(cmd.get("rotation", 0)) & 3
			inverted = false
			_fb.fill(0)
			if _screen_image != null:
				_screen_image.fill(Color.BLACK)
			draw_count = 0
			text_count = 0
			texts.clear()
			_texture_dirty = true
		"rotation":
			rotation = int(cmd.get("r", 0)) & 3
			_texture_dirty = true
		"invert":
			inverted = bool(cmd.get("inv", false))
			_texture_dirty = true
		"fill_screen":
			var fill_c: int = int(cmd.get("color", 0)) & 0xFFFF
			_fb.fill(fill_c)
			if _screen_image != null:
				_screen_image.fill(rgb565_to_color(fill_c))
			draw_count += 1
			_texture_dirty = true
		"pixel":
			_set_logical_pixel(int(cmd["x"]), int(cmd["y"]), int(cmd["color"]))
			draw_count += 1
			_texture_dirty = true
		"hline":
			_draw_hline(int(cmd["x"]), int(cmd["y"]), int(cmd["w"]), int(cmd["color"]))
			draw_count += 1
			_texture_dirty = true
		"vline":
			_draw_vline(int(cmd["x"]), int(cmd["y"]), int(cmd["h"]), int(cmd["color"]))
			draw_count += 1
			_texture_dirty = true
		"line":
			_draw_line(int(cmd["x0"]), int(cmd["y0"]), int(cmd["x1"]), int(cmd["y1"]), int(cmd["color"]))
			draw_count += 1
			_texture_dirty = true
		"rect":
			_draw_rect(int(cmd["x"]), int(cmd["y"]), int(cmd["w"]), int(cmd["h"]), int(cmd["color"]))
			draw_count += 1
			_texture_dirty = true
		"fill_rect":
			_fill_rect(int(cmd["x"]), int(cmd["y"]), int(cmd["w"]), int(cmd["h"]), int(cmd["color"]))
			draw_count += 1
			_texture_dirty = true
		"round_rect":
			_draw_round_rect(int(cmd["x"]), int(cmd["y"]), int(cmd["w"]), int(cmd["h"]), int(cmd["r"]), int(cmd["color"]))
			draw_count += 1
			_texture_dirty = true
		"fill_round_rect":
			_fill_round_rect(int(cmd["x"]), int(cmd["y"]), int(cmd["w"]), int(cmd["h"]), int(cmd["r"]), int(cmd["color"]))
			draw_count += 1
			_texture_dirty = true
		"circle":
			_draw_circle(int(cmd["x"]), int(cmd["y"]), int(cmd["r"]), int(cmd["color"]))
			draw_count += 1
			_texture_dirty = true
		"fill_circle":
			_fill_circle(int(cmd["x"]), int(cmd["y"]), int(cmd["r"]), int(cmd["color"]))
			draw_count += 1
			_texture_dirty = true
		"triangle":
			_draw_triangle(
				int(cmd["x0"]), int(cmd["y0"]), int(cmd["x1"]), int(cmd["y1"]),
				int(cmd["x2"]), int(cmd["y2"]), int(cmd["color"])
			)
			draw_count += 1
			_texture_dirty = true
		"fill_triangle":
			_fill_triangle(
				int(cmd["x0"]), int(cmd["y0"]), int(cmd["x1"]), int(cmd["y1"]),
				int(cmd["x2"]), int(cmd["y2"]), int(cmd["color"])
			)
			draw_count += 1
			_texture_dirty = true
		"text":
			var txt: String = String(cmd.get("text", ""))
			_draw_text(
				txt, int(cmd["x"]), int(cmd["y"]),
				int(cmd["size"]), int(cmd["fg"]), int(cmd["bg"]), bool(cmd.get("wrap", true))
			)
			draw_count += 1
			text_count += 1
			if not txt.is_empty():
				texts.append(txt)
				if texts.size() > 64:
					texts.remove_at(0)
			_texture_dirty = true


func _draw_hline(x: int, y: int, w: int, color: int) -> void:
	if w <= 0:
		return
	_fill_rect(x, y, w, 1, color)


func _draw_vline(x: int, y: int, h: int, color: int) -> void:
	if h <= 0:
		return
	_fill_rect(x, y, 1, h, color)


func _draw_line(x0: int, y0: int, x1: int, y1: int, color: int) -> void:
	if y0 == y1:
		_draw_hline(mini(x0, x1), y0, absi(x1 - x0) + 1, color)
		return
	if x0 == x1:
		_draw_vline(x0, mini(y0, y1), absi(y1 - y0) + 1, color)
		return
	var dx: int = absi(x1 - x0)
	var sx: int = 1 if x0 < x1 else -1
	var dy: int = -absi(y1 - y0)
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	var cx: int = x0
	var cy: int = y0
	var guard: int = 0
	while guard < 1024:
		guard += 1
		_set_logical_pixel(cx, cy, color)
		if cx == x1 and cy == y1:
			break
		var e2: int = err * 2
		if e2 >= dy:
			err += dy
			cx += sx
		if e2 <= dx:
			err += dx
			cy += sy


func _draw_rect(x: int, y: int, w: int, h: int, color: int) -> void:
	if w <= 0 or h <= 0:
		return
	_draw_hline(x, y, w, color)
	_draw_hline(x, y + h - 1, w, color)
	_draw_vline(x, y, h, color)
	_draw_vline(x + w - 1, y, h, color)


func _fill_rect(x: int, y: int, w: int, h: int, color: int) -> void:
	if w <= 0 or h <= 0:
		return
	var lw: int = get_logical_width()
	var lh: int = get_logical_height()
	var x0: int = maxi(x, 0)
	var x1: int = mini(x + w, lw)
	var y0: int = maxi(y, 0)
	var y1: int = mini(y + h, lh)
	if x0 >= x1 or y0 >= y1:
		return
	var c: int = color & 0xFFFF
	var p0: Vector2i = _map_point(x0, y0)
	var p1: Vector2i = _map_point(x1 - 1, y1 - 1)
	var nx0: int = mini(p0.x, p1.x)
	var nx1: int = maxi(p0.x, p1.x)
	var ny0: int = mini(p0.y, p1.y)
	var ny1: int = maxi(p0.y, p1.y)
	var nw: int = nx1 - nx0 + 1
	var nh: int = ny1 - ny0 + 1
	if _screen_image != null:
		_screen_image.fill_rect(Rect2i(nx0, ny0, nw, nh), rgb565_to_color(c))
	if nw == NATIVE_W and nh == NATIVE_H:
		_fb.fill(c)
		return
	for py: int in range(ny0, ny1 + 1):
		var row_off: int = py * NATIVE_W
		for px: int in range(nx0, nx1 + 1):
			_fb[row_off + px] = c


func _draw_round_rect(x: int, y: int, w: int, h: int, r: int, color: int) -> void:
	if w <= 0 or h <= 0:
		return
	@warning_ignore("integer_division")
	var rad: int = clampi(r, 0, mini(w, h) / 2)
	if rad <= 0:
		_draw_rect(x, y, w, h, color)
		return
	_draw_hline(x + rad, y, w - 2 * rad, color)
	_draw_hline(x + rad, y + h - 1, w - 2 * rad, color)
	_draw_vline(x, y + rad, h - 2 * rad, color)
	_draw_vline(x + w - 1, y + rad, h - 2 * rad, color)
	_draw_circle_helper(x + rad, y + rad, rad, 1, color)
	_draw_circle_helper(x + w - rad - 1, y + rad, rad, 2, color)
	_draw_circle_helper(x + w - rad - 1, y + h - rad - 1, rad, 4, color)
	_draw_circle_helper(x + rad, y + h - rad - 1, rad, 8, color)


func _fill_round_rect(x: int, y: int, w: int, h: int, r: int, color: int) -> void:
	if w <= 0 or h <= 0:
		return
	@warning_ignore("integer_division")
	var rad: int = clampi(r, 0, mini(w, h) / 2)
	if rad <= 0:
		_fill_rect(x, y, w, h, color)
		return
	_fill_rect(x + rad, y, w - 2 * rad, h, color)
	_fill_circle_helper(x + w - rad - 1, y + rad, rad, 1, h - 2 * rad - 1, color)
	_fill_circle_helper(x + rad, y + rad, rad, 2, h - 2 * rad - 1, color)


func _draw_circle_helper(x0: int, y0: int, r: int, corner_mask: int, color: int) -> void:
	var f: int = 1 - r
	var dd_fx: int = 1
	var dd_fy: int = -2 * r
	var x: int = 0
	var y: int = r
	while x < y:
		if f >= 0:
			y -= 1
			dd_fy += 2
			f += dd_fy
		x += 1
		dd_fx += 2
		f += dd_fx
		if (corner_mask & 4) != 0:
			_set_logical_pixel(x0 + x, y0 + y, color)
			_set_logical_pixel(x0 + y, y0 + x, color)
		if (corner_mask & 2) != 0:
			_set_logical_pixel(x0 + x, y0 - y, color)
			_set_logical_pixel(x0 + y, y0 - x, color)
		if (corner_mask & 8) != 0:
			_set_logical_pixel(x0 - y, y0 + x, color)
			_set_logical_pixel(x0 - x, y0 + y, color)
		if (corner_mask & 1) != 0:
			_set_logical_pixel(x0 - y, y0 - x, color)
			_set_logical_pixel(x0 - x, y0 - y, color)


func _fill_circle_helper(x0: int, y0: int, r: int, corners: int, delta: int, color: int) -> void:
	var f: int = 1 - r
	var dd_fx: int = 1
	var dd_fy: int = -2 * r
	var x: int = 0
	var y: int = r
	var px: int = x
	var py: int = y
	var d: int = delta + 1
	while x < y:
		if f >= 0:
			y -= 1
			dd_fy += 2
			f += dd_fy
		x += 1
		dd_fx += 2
		f += dd_fx
		if x < y + 1:
			if (corners & 1) != 0:
				_draw_vline(x0 + x, y0 - y, 2 * y + d, color)
			if (corners & 2) != 0:
				_draw_vline(x0 - x, y0 - y, 2 * y + d, color)
		if y != py:
			if (corners & 1) != 0:
				_draw_vline(x0 + py, y0 - px, 2 * px + d, color)
			if (corners & 2) != 0:
				_draw_vline(x0 - py, y0 - px, 2 * px + d, color)
			py = y
		px = x


func _draw_circle(x0: int, y0: int, r: int, color: int) -> void:
	if r < 0:
		return
	var f: int = 1 - r
	var dd_fx: int = 1
	var dd_fy: int = -2 * r
	var x: int = 0
	var y: int = r
	_set_logical_pixel(x0, y0 + r, color)
	_set_logical_pixel(x0, y0 - r, color)
	_set_logical_pixel(x0 + r, y0, color)
	_set_logical_pixel(x0 - r, y0, color)
	while x < y:
		if f >= 0:
			y -= 1
			dd_fy += 2
			f += dd_fy
		x += 1
		dd_fx += 2
		f += dd_fx
		_set_logical_pixel(x0 + x, y0 + y, color)
		_set_logical_pixel(x0 - x, y0 + y, color)
		_set_logical_pixel(x0 + x, y0 - y, color)
		_set_logical_pixel(x0 - x, y0 - y, color)
		_set_logical_pixel(x0 + y, y0 + x, color)
		_set_logical_pixel(x0 - y, y0 + x, color)
		_set_logical_pixel(x0 + y, y0 - x, color)
		_set_logical_pixel(x0 - y, y0 - x, color)


func _fill_circle(x0: int, y0: int, r: int, color: int) -> void:
	if r < 0:
		return
	_draw_vline(x0, y0 - r, 2 * r + 1, color)
	_fill_circle_helper(x0, y0, r, 3, 0, color)


func _draw_triangle(x0: int, y0: int, x1: int, y1: int, x2: int, y2: int, color: int) -> void:
	_draw_line(x0, y0, x1, y1, color)
	_draw_line(x1, y1, x2, y2, color)
	_draw_line(x2, y2, x0, y0, color)


func _fill_triangle(ax: int, ay: int, bx: int, by: int, cx: int, cy: int, color: int) -> void:
	var x0: int = ax
	var y0: int = ay
	var x1: int = bx
	var y1: int = by
	var x2: int = cx
	var y2: int = cy
	if y0 > y1:
		var tx: int = x0; var ty: int = y0; x0 = x1; y0 = y1; x1 = tx; y1 = ty
	if y1 > y2:
		var tx: int = x1; var ty: int = y1; x1 = x2; y1 = y2; x2 = tx; y2 = ty
	if y0 > y1:
		var tx: int = x0; var ty: int = y0; x0 = x1; y0 = y1; x1 = tx; y1 = ty
	if y0 == y2:
		var lo: int = mini(x0, mini(x1, x2))
		var hi: int = maxi(x0, maxi(x1, x2))
		_draw_hline(lo, y0, hi - lo + 1, color)
		return
	var dx01: int = x1 - x0
	var dy01: int = y1 - y0
	var dx02: int = x2 - x0
	var dy02: int = y2 - y0
	var dx12: int = x2 - x1
	var dy12: int = y2 - y1
	var sa: int = 0
	var sb: int = 0
	var last: int = y1 if y1 == y2 else y1 - 1
	for y: int in range(y0, last + 1):
		@warning_ignore("integer_division")
		var a: int = x0 + (sa / dy01 if dy01 != 0 else 0)
		@warning_ignore("integer_division")
		var b: int = x0 + (sb / dy02 if dy02 != 0 else 0)
		sa += dx01
		sb += dx02
		if a > b:
			var t: int = a; a = b; b = t
		_draw_hline(a, y, b - a + 1, color)
	sa = dx12 * (last + 1 - y1)
	sb = dx02 * (last + 1 - y0)
	for y: int in range(last + 1, y2 + 1):
		@warning_ignore("integer_division")
		var a: int = x1 + (sa / dy12 if dy12 != 0 else 0)
		@warning_ignore("integer_division")
		var b: int = x0 + (sb / dy02 if dy02 != 0 else 0)
		sa += dx12
		sb += dx02
		if a > b:
			var t: int = a; a = b; b = t
		_draw_hline(a, y, b - a + 1, color)


func _draw_text(
	text: String, start_x: int, start_y: int, size: int, fg: int, bg: int, wrap: bool
) -> void:
	var s: int = maxi(size, 1)
	var step_x: int = OledFont.CELL.x * s
	var step_y: int = OledFont.CELL.y * s
	var lw: int = get_logical_width()
	var lh: int = get_logical_height()
	var cx: int = start_x
	var cy: int = start_y
	for i: int in text.length():
		var code: int = text.unicode_at(i)
		if code == 13:
			continue
		if code == 10:
			cx = 0
			cy += step_y
			continue
		if wrap and cx + step_x > lw:
			cx = 0
			cy += step_y
		if cy < lh and cy + step_y > 0 and cx < lw and cx + step_x > 0:
			var cols: PackedByteArray = OledFont.get_columns(code)
			for col: int in OledFont.CELL.x:
				var bits: int = int(cols[col]) if col < OledFont.COLUMNS else 0
				for row: int in OledFont.CELL.y:
					var on: bool = ((bits >> row) & 1) != 0
					if on:
						if s == 1:
							_set_logical_pixel(cx + col, cy + row, fg)
						else:
							_fill_rect(cx + col * s, cy + row * s, s, s, fg)
					elif bg >= 0 and bg != fg:
						if s == 1:
							_set_logical_pixel(cx + col, cy + row, bg)
						else:
							_fill_rect(cx + col * s, cy + row * s, s, s, bg)
		cx += step_x


# ---------------------------------------------------------------------------
# State, Reset & Headless Getter
# ---------------------------------------------------------------------------
func _clear_state() -> void:
	initialized = false
	rotation = 0
	inverted = false
	draw_count = 0
	text_count = 0
	texts.clear()
	_fb.fill(0)
	if _screen_image != null:
		_screen_image.fill(Color.BLACK)
	_texture_dirty = true


func reset_visuals() -> void:
	_clear_state()
	backlight_on = true
	_set_power(false, 0.0)
	flush_display()


func _set_power(powered: bool, supply_v: float) -> void:
	if is_powered != powered:
		_texture_dirty = true
	is_powered = powered
	vcc_v = supply_v


## Headless inspection state for tests and tooling.
func get_tft_state() -> Dictionary:
	return {
		"width": get_logical_width(),
		"height": get_logical_height(),
		"native_width": NATIVE_W,
		"native_height": NATIVE_H,
		"rotation": rotation,
		"inverted": inverted,
		"initialized": initialized,
		"powered": is_powered,
		"backlight": is_powered and backlight_on,
		"vcc_v": vcc_v,
		"current_a": maxf(vcc_v, 0.0) / get_load_ohm() if is_powered else 0.0,
		"draw_count": draw_count,
		"text_count": text_count,
		"texts": texts.duplicate(),
		"upload_count": _upload_count,
		"get_pixel": get_pixel,
	}


# ---------------------------------------------------------------------------
# SPI Device Hook (BusManager & LiveBusDecoder Integration)
# ---------------------------------------------------------------------------
func get_spi_device() -> Dictionary:
	return {
		"mosi": "MOSI",
		"miso": "",
		"sck": "SCK",
		"cs": "CS",
		"gnd": "GND",
		"on_transfer": _on_spi_transfer,
		"is_powered": _is_spi_ready,
	}


func _is_spi_ready() -> bool:
	return _is_listening(vcc_v)


func _on_spi_transfer(_tx_byte: int) -> int:
	return 0xFF


# ---------------------------------------------------------------------------
# Circuit & Dynamic MNA Load (Backlight ON ~50 mA vs OFF ~10 mA)
# ---------------------------------------------------------------------------
func link(topology: CircuitTopology) -> Variant:
	return {
		"bl": topology.find_pin(component.instance_id, "BL"),
		"gnd": topology.find_pin(component.instance_id, "GND"),
	}


func get_resistor_sections() -> Array[Dictionary]:
	return [{ "a": "VCC", "b": "GND", "ohm": NOMINAL_V / QUIESCENT_A, "is_load": true }]


func get_nominal_a() -> float:
	return QUIESCENT_A + (BACKLIGHT_A if backlight_on else 0.0)


func get_load_ohm() -> float:
	return NOMINAL_V / get_nominal_a()


func _is_listening(supply_v: float) -> bool:
	return (
		supply_v >= data.get_sim_float("min_v", DEFAULT_MIN_V) - CircuitSolution.MIN_V_TOLERANCE_V
		or (supply_v > FORGET_V and initialized)
	)


## Updates backlight state from the BL pin voltage (floating = pull-up ON, GND / LOW = OFF) and
## returns true if the equivalent MNA load changed so CircuitSimulator re-solves cleanly.
func update_backlight(period: CircuitNetwork.Period, topology: CircuitTopology) -> bool:
	var before_a: float = get_nominal_a()
	var info: Dictionary = topology.links.get(component.instance_id, {})
	var bl_root: String = String(info.get("bl", ""))
	var gnd_root: String = String(info.get("gnd", ""))
	var next_bl: bool = true
	if not bl_root.is_empty() and not gnd_root.is_empty():
		if bl_root == gnd_root:
			next_bl = false
		elif period.eff_v.has(bl_root) and period.eff_v.has(gnd_root) and period.islands.get(bl_root, -1) == period.islands.get(gnd_root, -2):
			var bl_v: float = float(period.eff_v[bl_root]) - float(period.eff_v[gnd_root])
			next_bl = bl_v >= BACKLIGHT_HIGH_V
	if backlight_on != next_bl:
		backlight_on = next_bl
		_texture_dirty = true
	return not is_equal_approx(get_nominal_a(), before_a)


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
	var bl_state: Dictionary = solution.get_pin_state(component.instance_id, "BL")
	var gnd_state: Dictionary = solution.get_pin_state(component.instance_id, "GND")
	var next_bl: bool = true
	if String(bl_state.get("state", "floating")) != "floating":
		var bl_v: float = CircuitSolution.get_difference_v(bl_state, gnd_state)
		if is_finite(bl_v):
			next_bl = bl_v >= BACKLIGHT_HIGH_V
	if backlight_on != next_bl:
		backlight_on = next_bl
		_texture_dirty = true
	_set_power(solution.is_module_powered(component), volts if is_finite(volts) else 0.0)
	flush_display()
	_report(solution)


func cut_power(solution: CircuitSolution) -> void:
	_clear_state()
	_set_power(false, 0.0)
	flush_display()
	_report(solution)


func _report(solution: CircuitSolution) -> void:
	solution.report(STATE, component, get_tft_state())
