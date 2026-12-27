class_name ProjectPicture
extends Control
## Picture of a project with round corners: its `.thumb.png`, or, while it has none, a flat drawing of a circuit board with the
## kinds of parts that are in it.
## UI measurements are in px (screen space).

const CORNER_PX: float = 8.0
const CORNER_STEPS: int = 6
## The drawing is made for this size and scaled to the real one.
const ART_SIZE := Vector2(160.0, 90.0)
const MAX_PARTS: int = 4
## The first bytes of every PNG file.
const PNG_SIGNATURE: PackedByteArray = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
## Beginning of a component ID -> how it is drawn. What comes first is drawn when there is no room for all of them.
const PART_ART: Dictionary = {
	"oled": "screen", "sensor_hcsr04": "sonar", "esp32": "chip", "arduino": "chip", "stm32": "chip", "servo": "servo", "led": "led",
	"battery": "battery", "power": "battery", "potentiometer": "knob", "buzzer": "buzzer", "button": "button", "switch": "switch",
	"sensor": "sensor", "resistor": "resistor",
}
const GROUNDS: Array[Color] = [Color("#ecd2b4"), Color("#cfdcd3"), Color("#d3dbe2"), Color("#ecdcb4"), Color("#e9cfc4")]
const SILVER := Color("#d3d8db")
const GOLD := Color("#e3ac45")

var _texture: Texture2D = null
var _kinds: PackedStringArray = []
var _has_breadboard: bool = false
var _has_studio: bool = false
var _ground: Color = GROUNDS[0]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


## `entry` is one of ProjectSerializer.list_saved_projects() or list_example_projects().
func show_project(entry: Dictionary) -> void:
	_texture = load_thumbnail(entry.get("path", ""))
	var ids: PackedStringArray = entry.get("component_ids", PackedStringArray())
	_kinds = get_part_kinds(ids)
	_has_breadboard = Array(ids).any(func(id: String) -> bool: return id.begins_with("breadboard"))
	_has_studio = entry.get("has_studio", false)
	_ground = GROUNDS[absi(String(entry.get("name", "")).hash()) % GROUNDS.size()]
	queue_redraw()


## True for a real picture, false for the drawing.
func has_thumbnail() -> bool:
	return _texture != null


## null when the project has no picture, or a broken one.
static func load_thumbnail(project_path: String) -> Texture2D:
	var path: String = ProjectSerializer.get_thumbnail_path(project_path)
	if not FileAccess.file_exists(path):
		return null
	# The engine reports an error for a file that is no picture at all
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.slice(0, PNG_SIGNATURE.size()) != PNG_SIGNATURE:
		return null
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK or image.is_empty():
		return null
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Up to MAX_PARTS different kinds, the most telling ones first.
static func get_part_kinds(component_ids: PackedStringArray) -> PackedStringArray:
	var kinds: PackedStringArray = []
	for start: String in PART_ART:
		for id: String in component_ids:
			# "sensor" comes after "sensor_hcsr04", which has its own drawing
			if id.begins_with(start) and not kinds.has(PART_ART[start]) and not (start == "sensor" and id.begins_with("sensor_hcsr04")):
				kinds.append(PART_ART[start])
	return kinds.slice(0, MAX_PARTS)


func _draw() -> void:
	if size.x < 2.0 or size.y < 2.0:
		return
	var outline: PackedVector2Array = _get_outline()
	if _texture != null:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var uvs := PackedVector2Array()
		# Fills the frame without being stretched
		var picture: Vector2 = _texture.get_size()
		var shown: Vector2 = size / maxf(size.x / picture.x, size.y / picture.y) / picture
		for point: Vector2 in outline:
			uvs.append((Vector2.ONE - shown) * 0.5 + point / size * shown)
		draw_colored_polygon(outline, Color.WHITE, uvs, _texture)
	else:
		draw_colored_polygon(outline, _ground)
		_draw_art()
	outline.append(outline[0])
	draw_polyline(outline, Color(ThemeBuilder.TEXT_PRIMARY, 0.22), 1.5, true)


func _get_outline() -> PackedVector2Array:
	var radius: float = minf(CORNER_PX, minf(size.x, size.y) * 0.25)
	var points := PackedVector2Array()
	var centers: Array[Vector2] = [Vector2(radius, radius), Vector2(size.x - radius, radius), size - Vector2(radius, radius), Vector2(radius, size.y - radius)]
	for corner: int in 4:
		for step: int in CORNER_STEPS + 1:
			points.append(centers[corner] + Vector2.from_angle(PI + PI * 0.5 * (corner + float(step) / CORNER_STEPS)) * radius)
	return points


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------
func _draw_art() -> void:
	var zoom: float = minf(size.x / ART_SIZE.x, size.y / ART_SIZE.y)
	draw_set_transform((size - ART_SIZE * zoom) * 0.5, 0.0, Vector2.ONE * zoom)
	var board: Color = ThemeBuilder.SURFACE if _has_breadboard else ThemeBuilder.SOLDER_MASK_GREEN
	var rect := Rect2(18.0, 17.0, 124.0, 54.0)
	if _has_studio:
		# A printed case with two antennas around it
		board = ThemeBuilder.TEAL_SLATE
		for x: float in [54.0, 106.0]:
			_box(Rect2(x - 2.0, 5.0, 4.0, 14.0), board.darkened(0.25), 1.0)
			draw_circle(Vector2(x, 6.0), 4.0, ThemeBuilder.COPPER, true, -1.0, true)
	_box(Rect2(rect.position + Vector2(3.0, 6.0), rect.size), Color(ThemeBuilder.TEXT_PRIMARY, 0.14), 7.0)
	_box(Rect2(rect.position, rect.size + Vector2(0.0, 4.0)), board.darkened(0.30 if not _has_breadboard else 0.18), 7.0)
	_box(rect, board, 7.0)
	if _has_breadboard:
		for y: float in [23.0, 65.0]:
			draw_line(Vector2(26.0, y), Vector2(134.0, y), ThemeBuilder.BAKELITE_RED if y < 40.0 else ThemeBuilder.TAPE_BLUE, 1.4, true)
	for column: int in 14:
		for y: float in [28.0, 60.0]:
			draw_circle(Vector2(28.0 + 8.0 * column, y), 1.1, board.darkened(0.28), true, -1.0, true)

	var step: float = 104.0 / maxi(_kinds.size(), 1)
	if _kinds.size() > 1:
		draw_polyline([Vector2(28.0 + step * 0.5, 46.0), Vector2(132.0 - step * 0.5, 46.0)], board.lightened(0.25) if not _has_breadboard else GOLD, 2.4, true)
	for i: int in _kinds.size():
		_draw_part(_kinds[i], Vector2(28.0 + step * (i + 0.5), 44.0))
	draw_set_transform(Vector2.ZERO)


func _box(rect: Rect2, color: Color, radius_px: float) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(radius_px))
	draw_style_box(box, rect)


func _disc(at: Vector2, radius_px: float, color: Color) -> void:
	draw_circle(at, radius_px, color, true, -1.0, true)


func _draw_part(kind: String, at: Vector2) -> void:
	var ink: Color = ThemeBuilder.SCREEN_BG
	match kind:
		"chip":
			_box(Rect2(at + Vector2(-12.0, -15.0), Vector2(24.0, 30.0)), ThemeBuilder.TAPE_BLUE.darkened(0.35), 3.0)
			_box(Rect2(at + Vector2(-7.5, -7.0), Vector2(15.0, 14.0)), SILVER, 2.0)
			_box(Rect2(at + Vector2(-5.0, 11.0), Vector2(10.0, 6.0)), SILVER.darkened(0.2), 1.0)
			for i: int in 5:
				for x: float in [-10.0, 10.0]:
					_disc(at + Vector2(x, -11.0 + 5.0 * i), 1.2, GOLD)
		"screen":
			_box(Rect2(at + Vector2(-13.0, -13.0), Vector2(26.0, 26.0)), ThemeBuilder.TAPE_BLUE.darkened(0.1), 3.0)
			_box(Rect2(at + Vector2(-11.0, -9.0), Vector2(22.0, 16.0)), ink, 2.0)
			for x: float in [-5.0, 5.0]:
				_box(Rect2(at + Vector2(x - 2.0, -6.0), Vector2(4.0, 6.0)), Color("#8fe0ea"), 2.0)
			draw_arc(at + Vector2(0.0, 0.0), 4.5, 0.35, PI - 0.35, 10, Color("#8fe0ea"), 1.4, true)
		"sonar":
			_box(Rect2(at + Vector2(-16.0, -9.0), Vector2(32.0, 18.0)), ThemeBuilder.TAPE_BLUE, 3.0)
			for x: float in [-8.0, 8.0]:
				_disc(at + Vector2(x, 0.0), 7.0, SILVER)
				_disc(at + Vector2(x, 0.0), 4.6, ink)
		"servo":
			_box(Rect2(at + Vector2(-11.0, -7.0), Vector2(22.0, 18.0)), ThemeBuilder.TAPE_BLUE, 2.0)
			_disc(at + Vector2(-4.0, -7.0), 4.5, ThemeBuilder.SURFACE)
			draw_line(at + Vector2(-4.0, -7.0), at + Vector2(9.0, -15.0), ThemeBuilder.SURFACE, 4.0, true)
		"led":
			_disc(at + Vector2(0.0, -4.0), 7.5, ThemeBuilder.BAKELITE_RED)
			_box(Rect2(at + Vector2(-7.5, -4.0), Vector2(15.0, 11.0)), ThemeBuilder.BAKELITE_RED, 0.0)
			_box(Rect2(at + Vector2(-9.0, 5.0), Vector2(18.0, 5.0)), ThemeBuilder.BAKELITE_RED.darkened(0.25), 1.0)
			_disc(at + Vector2(-2.8, -6.0), 2.0, Color("#f7b5a6"))
		"battery":
			_box(Rect2(at + Vector2(-5.0, -16.0), Vector2(10.0, 5.0)), SILVER, 1.0)
			_box(Rect2(at + Vector2(-9.0, -13.0), Vector2(18.0, 28.0)), ink, 3.0)
			_box(Rect2(at + Vector2(-9.0, -8.0), Vector2(18.0, 9.0)), ThemeBuilder.COPPER, 0.0)
		"knob":
			_disc(at, 11.0, ThemeBuilder.TEAL_SLATE.darkened(0.3))
			_disc(at, 7.0, SILVER)
			draw_line(at, at + Vector2(4.5, -4.5), ink, 2.2, true)
		"buzzer":
			_disc(at, 11.0, ink)
			_disc(at, 2.6, ThemeBuilder.SCREEN_MUTED)
		"button":
			_box(Rect2(at + Vector2(-9.0, -9.0), Vector2(18.0, 18.0)), SILVER, 2.0)
			_disc(at, 5.5, ink)
		"switch":
			_box(Rect2(at + Vector2(-9.0, -5.0), Vector2(18.0, 12.0)), ThemeBuilder.BAKELITE_RED.darkened(0.1), 2.0)
			draw_line(at, at + Vector2(6.0, -13.0), SILVER, 4.5, true)
		"sensor":
			_disc(at + Vector2(0.0, -3.0), 8.0, ink)
			_box(Rect2(at + Vector2(-8.0, -3.0), Vector2(16.0, 9.0)), ink, 0.0)
			for x: float in [-4.0, 0.0, 4.0]:
				draw_line(at + Vector2(x, 6.0), at + Vector2(x, 15.0), SILVER, 1.6, true)
		"resistor":
			draw_line(at + Vector2(-14.0, 0.0), at + Vector2(14.0, 0.0), SILVER, 2.0, true)
			_box(Rect2(at + Vector2(-9.0, -5.0), Vector2(18.0, 10.0)), Color("#d9b98a"), 4.0)
			for i: int in 3:
				var bands: Array[Color] = [ThemeBuilder.BAKELITE_RED, ThemeBuilder.BAKELITE_RED, ThemeBuilder.TEXT_PRIMARY]
				_box(Rect2(at + Vector2(-5.0 + 4.0 * i, -5.0), Vector2(2.0, 10.0)), bands[i], 0.0)
