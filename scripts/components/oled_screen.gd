class_name OledScreen
extends MeshInstance3D
## Live 128 x 64 px OLED panel: a flat quad facing +Y textured by its own SubViewport.
## The viewport renders one frame when the content changes and costs nothing in between.

const RESOLUTION := Vector2i(128, 64)
## Active area of a 0.96" SSD1306 panel (2:1, same as the resolution).
const ACTIVE_AREA_MM := Vector2(21.74, 10.87)
const LINE_COUNT: int = 4
## Up to three lines: a title above a divider. The fourth label stays empty.
const TITLE_FONT_SIZES: Array[int] = [14, 12, 11, 11]
const TITLE_TOPS_PX: Array[int] = [0, 23, 43, 48]
const DIVIDER_Y_PX: int = 21
## Four lines: equal rows that share the full height, without the divider.
const ROW_FONT_SIZE: int = 11
const ROW_HEIGHT_PX: int = 16
const PIXEL_ON_COLOR := Color(0.16, 0.80, 1.0)
const PIXEL_OFF_COLOR := Color(0.004, 0.014, 0.030)
## Linear brightness of a lit panel. It is this high because pixel strokes are thin and the glow filter
## averages them with the dark background before it compares them with the threshold.
const PANEL_ON_BRIGHTNESS: float = 12.0
## Pixel graphics fill larger areas, which would glow so much that dark details in them disappear.
const PANEL_GRAPHICS_BRIGHTNESS: float = 3.0
const PANEL_OFF_COLOR := Color(0.012, 0.016, 0.022)

var _viewport: SubViewport
var _labels: Array[Label] = []
var _divider: ColorRect
var _pixels: TextureRect
var _pixel_texture: ImageTexture
var _material: StandardMaterial3D
var _lines: PackedStringArray = PackedStringArray()
var _frame: PackedByteArray = PackedByteArray()


func _init() -> void:
	name = "OledScreen"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# PlaneMesh faces +Y with the top of the texture toward -Z, the pin header side
	var quad := PlaneMesh.new()
	quad.size = Units.mm_vec2(ACTIVE_AREA_MM)
	mesh = quad

	_viewport = SubViewport.new()
	_viewport.name = "OledViewport"
	_viewport.size = RESOLUTION
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)

	var background := ColorRect.new()
	background.name = "Background"
	background.color = PIXEL_OFF_COLOR
	background.size = Vector2(RESOLUTION)
	_viewport.add_child(background)

	# Black pixels add nothing, so the background shows through
	_pixel_texture = ImageTexture.create_from_image(
		Image.create_empty(RESOLUTION.x, RESOLUTION.y, false, Image.FORMAT_L8)
	)
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_pixels = TextureRect.new()
	_pixels.name = "Pixels"
	_pixels.texture = _pixel_texture
	_pixels.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_pixels.modulate = PIXEL_ON_COLOR
	_pixels.material = additive
	_pixels.size = Vector2(RESOLUTION)
	_pixels.visible = false
	_viewport.add_child(_pixels)

	_divider = ColorRect.new()
	_divider.name = "Divider"
	_divider.color = PIXEL_ON_COLOR
	_divider.position = Vector2(0, DIVIDER_Y_PX)
	_divider.size = Vector2(RESOLUTION.x, 1)
	_viewport.add_child(_divider)

	for i: int in range(LINE_COUNT):
		var label := Label.new()
		label.name = "Line%d" % (i + 1)
		label.add_theme_color_override("font_color", PIXEL_ON_COLOR)
		_viewport.add_child(label)
		_labels.append(label)
	_apply_layout(false)

	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = PANEL_OFF_COLOR
	# Without this the first pixel row also shows along the opposite edge
	_material.texture_repeat = false
	material_override = _material


func _apply_layout(rows: bool) -> void:
	_divider.visible = not rows
	for i: int in range(LINE_COUNT):
		_labels[i].position = Vector2(3, i * ROW_HEIGHT_PX if rows else TITLE_TOPS_PX[i])
		_labels[i].add_theme_font_size_override(
			"font_size", ROW_FONT_SIZE if rows else TITLE_FONT_SIZES[i]
		)


## Shows up to LINE_COUNT lines of text. An empty array turns the panel off, blank lines leave it on.
func set_lines(lines: PackedStringArray) -> void:
	set_content(lines, PackedByteArray())


## Shows pixel graphics behind the lines of text. `frame` has one byte per pixel (0 or 255), row by
## row; an empty one shows text only.
func set_content(lines: PackedStringArray, frame: PackedByteArray) -> void:
	if lines == _lines and frame == _frame:
		return
	_lines = lines.duplicate()
	_frame = frame
	_pixels.visible = not _frame.is_empty()
	if _pixels.visible:
		_pixel_texture.update(Image.create_from_data(
			RESOLUTION.x, RESOLUTION.y, false, Image.FORMAT_L8, _frame
		))
	if _lines.is_empty():
		_material.albedo_texture = null
		_material.albedo_color = PANEL_OFF_COLOR
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_apply_layout(_lines.size() == LINE_COUNT)
	for i: int in range(LINE_COUNT):
		_labels[i].text = _lines[i] if i < _lines.size() else ""
	_material.albedo_texture = _viewport.get_texture()
	var brightness: float = PANEL_GRAPHICS_BRIGHTNESS if _pixels.visible else PANEL_ON_BRIGHTNESS
	_material.albedo_color = (Color.WHITE * brightness).linear_to_srgb()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func is_on() -> bool:
	return not _lines.is_empty()


func get_lines() -> PackedStringArray:
	return _lines.duplicate()


## The pixels shown behind the text, 0 or 255, row by row. Empty in text mode.
func get_frame() -> PackedByteArray:
	return _frame


func get_viewport_node() -> SubViewport:
	return _viewport
