class_name VignetteStage
extends Control
## Draws the three motions of LoadingVignette in flat colors. Each picture is worked out from the progress alone (0.0 to 1.0), so
## every moment of a motion can be asked for again and looks the same.
## UI measurements are in px (screen space).

const STAGE_SIZE_PX := Vector2(640.0, 360.0)

const PCB: Color = ThemeBuilder.SOLDER_MASK_GREEN
const GOLD := Color("#e3ac45")
const GOLD_DARK := Color("#b57f28")
const SILVER := Color("#d9dde0")
const SILVER_DARK := Color("#98a1a8")
const PLASTIC := Color("#35312d")
const PLASTIC_LIGHT := Color("#524b45")
const CORAL := Color("#e8785a")
const TEAL := Color("#3b9c96")
const SHADOW := Color(0.14, 0.12, 0.10, 0.12)

const PIN_COUNT: int = 5
const PIN_GAP_PX: float = 74.0
const PIN_BOARD := Rect2(98.0, 214.0, 444.0, 84.0)
## When the first pin starts to fall, how long one takes, and how much later the next one starts.
const PIN_FALL: Vector3 = Vector3(0.0, 0.30, 0.055)
## When the iron is at the first and at the last pin.
const IRON_PASS := Vector2(0.46, 0.90)

const WIRE_COLORS: Array[Color] = [ThemeBuilder.BAKELITE_RED, ThemeBuilder.TAPE_BLUE, GOLD]
const WIRE_BOARD := Rect2(80.0, 236.0, 480.0, 76.0)
const WIRE_PIN_X: Array[float] = [196.0, 262.0, 328.0]
const WIRE_FROM: Array[Vector2] = [Vector2(6.0, 128.0), Vector2(20.0, 58.0), Vector2(120.0, 6.0)]
const WIRE_HOP := Vector3(0.02, 0.36, 0.16)
const LED_AT := Vector2(470.0, 236.0)
const LED_ON: float = 0.76

const LAYER_COUNT: int = 4
const LAYER_HEIGHT_PX: float = 15.0
const TRACE_CENTER := Vector2(320.0, 254.0)
const TRACE_HALF := Vector2(150.0, 58.0)
const TRACE_RADIUS := Vector2(46.0, 22.0)
const TRACE_END: float = 0.94

var _kind: String
var _progress: float = 0.0
var _draw_count: int = 0


func _init(kind: String) -> void:
	name = "Stage"
	_kind = kind
	custom_minimum_size = STAGE_SIZE_PX
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_progress(progress: float) -> void:
	_progress = clampf(progress, 0.0, 1.0)
	queue_redraw()


func get_progress() -> float:
	return _progress


## How many pictures were drawn so far.
func get_draw_count() -> int:
	return _draw_count


func _draw() -> void:
	match _kind:
		LoadingVignette.PIN_HEADER_SOLDER:
			_draw_soldering()
		LoadingVignette.DUPONT_WIRE_DANCE:
			_draw_wires()
		LoadingVignette.PRINTER_NOZZLE_TRACE:
			_draw_printer()
	_draw_count += 1


# ---------------------------------------------------------------------------
# Time
# ---------------------------------------------------------------------------
## 0.0 to 1.0 while the progress goes from `start` to `start + length`.
func _get_part(start: float, length: float) -> float:
	return clampf((_progress - start) / length, 0.0, 1.0)


static func _ease(part: float, transition: Tween.TransitionType, ease_type: Tween.EaseType = Tween.EASE_OUT) -> float:
	return Tween.interpolate_value(0.0, 1.0, part, 1.0, transition, ease_type)


## 0.0 while a pin is still in the air, 1.0 when it is in its hole. It bounces at the end.
func get_pin_fall(index: int) -> float:
	return _ease(_get_part(PIN_FALL.x + PIN_FALL.z * index, PIN_FALL.y), Tween.TRANS_BOUNCE)


## 0.0 before the iron is at this pin, 1.0 when its joint is done.
func get_joint(index: int) -> float:
	var at: float = lerpf(IRON_PASS.x, IRON_PASS.y, float(index) / (PIN_COUNT - 1))
	return _ease(_get_part(at, 0.09), Tween.TRANS_BACK)


## 0.0 where a wire starts, 1.0 when it is plugged in.
func get_plug(index: int) -> float:
	return _ease(_get_part(WIRE_HOP.x + WIRE_HOP.z * index, WIRE_HOP.y), Tween.TRANS_SINE, Tween.EASE_IN_OUT)


## Brightness of the LED.
func get_led_level() -> float:
	return _ease(_get_part(LED_ON, 0.12), Tween.TRANS_BACK)


## How many layers are printed, with the one that is being printed as a fraction.
func get_printed_layers() -> float:
	return _get_part(0.0, TRACE_END) * LAYER_COUNT


# ---------------------------------------------------------------------------
# Shapes
# ---------------------------------------------------------------------------
func _draw_box(rect: Rect2, color: Color, radius_px: float, front: Color = Color.TRANSPARENT, front_px: int = 0) -> void:
	if rect.size.x < 1.0 or rect.size.y < 1.0:
		return
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(radius_px))
	box.border_color = front
	box.border_width_bottom = front_px
	draw_style_box(box, rect)


## With smooth edges, which draw_colored_polygon() alone does not have. Less than a pixel cannot be filled, and the engine would report
## an error for it.
func _draw_shape(points: PackedVector2Array, color: Color) -> void:
	if not is_drawable(points):
		return
	draw_colored_polygon(points, color)
	var outline: PackedVector2Array = points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, color, 1.0, true)


static func is_drawable(points: PackedVector2Array) -> bool:
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point: Vector2 in points:
		bounds = bounds.expand(point)
	return minf(bounds.size.x, bounds.size.y) >= 1.0


func _draw_oval(center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i: int in 28:
		points.append(center + Vector2.from_angle(TAU * i / 28.0) * radius)
	_draw_shape(points, color)


## Board with a front side, printed lines and holes in its corners.
func _draw_board(board: Rect2) -> void:
	_draw_box(Rect2(board.position + Vector2(6.0, 16.0), board.size), SHADOW, 16.0)
	_draw_box(Rect2(board.position, board.size + Vector2(0.0, 12.0)), PCB, 14.0, PCB.darkened(0.32), 12)
	for x: float in [board.position.x + 20.0, board.end.x - 20.0]:
		for y: float in [board.position.y + 18.0, board.end.y - 18.0]:
			draw_circle(Vector2(x, y), 7.0, GOLD, true, -1.0, true)
			draw_circle(Vector2(x, y), 3.6, PCB.darkened(0.45), true, -1.0, true)


func _draw_trace(points: PackedVector2Array) -> void:
	draw_polyline(points, PCB.lightened(0.20), 3.0, true)
	draw_circle(points[points.size() - 1], 3.6, PCB.lightened(0.20), true, -1.0, true)


# ---------------------------------------------------------------------------
# Pins and soldering iron
# ---------------------------------------------------------------------------
func _get_pin_at(index: int) -> Vector2:
	return Vector2(STAGE_SIZE_PX.x * 0.5 + (index - (PIN_COUNT - 1) * 0.5) * PIN_GAP_PX, PIN_BOARD.position.y + 38.0)


func _draw_soldering() -> void:
	_draw_board(PIN_BOARD)
	for i: int in PIN_COUNT:
		var hole: Vector2 = _get_pin_at(i)
		var down: float = 22.0 + 7.0 * (i % 2)
		_draw_trace([hole, hole + Vector2(0.0, down - 10.0), hole + Vector2(12.0, down)])
	for i: int in PIN_COUNT:
		var at: Vector2 = _get_pin_at(i)
		_draw_oval(at, Vector2(17.0, 9.0), GOLD)
		_draw_oval(at, Vector2(7.0, 3.6), PCB.darkened(0.5))
	for i: int in PIN_COUNT:
		_draw_pin(i)
	for i: int in PIN_COUNT:
		_draw_smoke(i)
	_draw_iron()


func _draw_pin(index: int) -> void:
	var part: float = _get_part(PIN_FALL.x + PIN_FALL.z * index, PIN_FALL.y)
	if part <= 0.0:
		return
	var at: Vector2 = _get_pin_at(index)
	at.y -= (1.0 - get_pin_fall(index)) * 210.0
	_draw_box(Rect2(at + Vector2(-5.0, -86.0), Vector2(10.0, 88.0)), GOLD, 3.0)
	_draw_box(Rect2(at + Vector2(1.5, -84.0), Vector2(3.5, 84.0)), GOLD_DARK, 1.0)
	_draw_box(Rect2(at + Vector2(-17.0, -54.0), Vector2(34.0, 27.0)), PLASTIC, 5.0, PLASTIC.darkened(0.4), 5)
	_draw_box(Rect2(at + Vector2(-12.0, -50.0), Vector2(24.0, 4.0)), PLASTIC_LIGHT, 2.0)
	var joint: float = get_joint(index)
	if joint <= 0.0:
		return
	# Silver, wide at the pad and narrow at the pin
	var fillet := PackedVector2Array()
	for i: int in 9:
		var up: float = i / 8.0
		fillet.append(at + Vector2(-lerpf(17.0, 5.0, sqrt(up)) * joint, 3.0 - 21.0 * up * joint))
	for i: int in 9:
		var up: float = 1.0 - i / 8.0
		fillet.append(at + Vector2(lerpf(17.0, 5.0, sqrt(up)) * joint, 3.0 - 21.0 * up * joint))
	_draw_oval(at + Vector2(0.0, 2.0), Vector2(17.0, 8.0) * joint, SILVER_DARK)
	_draw_shape(fillet, SILVER)
	draw_line(at + Vector2(-9.0, -3.0) * joint, at + Vector2(-5.5, -12.0) * joint, Color.WHITE, 3.0, true)


## Three round puffs above a joint that was just made.
func _draw_smoke(index: int) -> void:
	var start: float = lerpf(IRON_PASS.x, IRON_PASS.y, float(index) / (PIN_COUNT - 1))
	for puff: int in 3:
		var part: float = _get_part(start + 0.018 * puff, 0.30)
		if part <= 0.0 or part >= 1.0:
			continue
		var sway: float = sin(part * 5.0 + puff * 2.1) * 8.0
		var at: Vector2 = _get_pin_at(index) + Vector2(sway + (puff - 1) * 9.0, -22.0 - 92.0 * _ease(part, Tween.TRANS_SINE))
		var fade: float = (1.0 - part) * minf(part * 8.0, 1.0)
		draw_circle(at, lerpf(4.0, 13.0, part), Color(1.0, 1.0, 1.0, 0.92 * fade), true, -1.0, true)
		draw_arc(at, lerpf(4.0, 13.0, part), 0.0, TAU, 24, Color(ThemeBuilder.BORDER, 0.55 * fade), 1.5, true)


func _get_iron_tip() -> Vector2:
	var first: Vector2 = _get_pin_at(0) + Vector2(11.0, -4.0)
	var last: Vector2 = _get_pin_at(PIN_COUNT - 1) + Vector2(11.0, -4.0)
	if _progress < IRON_PASS.x:
		return first + Vector2(170.0, -190.0) * (1.0 - _ease(_get_part(IRON_PASS.x - 0.16, 0.16), Tween.TRANS_CUBIC))
	if _progress > IRON_PASS.y + 0.05:
		return last + Vector2(60.0, -46.0) * _ease(_get_part(IRON_PASS.y + 0.05, 0.05), Tween.TRANS_SINE)
	# A short hop from each joint to the next one
	var steps: float = _get_part(IRON_PASS.x, IRON_PASS.y - IRON_PASS.x) * (PIN_COUNT - 1)
	var hop: float = _ease(clampf((steps - floorf(steps)) * 1.6 - 0.6, 0.0, 1.0), Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	var at: Vector2 = first.lerp(last, (floorf(steps) + hop) / (PIN_COUNT - 1))
	return at + Vector2(0.0, -26.0 * sin(hop * PI))


func _draw_iron() -> void:
	if _progress < IRON_PASS.x - 0.16:
		return
	# Along +X from the tip to the cable, then turned up to the right
	draw_set_transform(_get_iron_tip(), deg_to_rad(-52.0))
	var cable := PackedVector2Array()
	for i: int in 17:
		var part: float = i / 16.0
		cable.append(Vector2(222.0 + 74.0 * part, sin(part * PI) * 15.0))
	draw_polyline(cable, PLASTIC, 8.0, true)
	_draw_shape([Vector2(0.0, -2.0), Vector2(34.0, -7.0), Vector2(34.0, 7.0), Vector2(0.0, 2.0)], ThemeBuilder.COPPER.lightened(0.12))
	_draw_box(Rect2(32.0, -9.0, 62.0, 18.0), SILVER, 4.0, SILVER_DARK, 6)
	_draw_box(Rect2(90.0, -16.0, 14.0, 32.0), PLASTIC, 5.0)
	_draw_box(Rect2(102.0, -14.0, 124.0, 28.0), ThemeBuilder.TAPE_BLUE, 12.0, ThemeBuilder.TAPE_BLUE.darkened(0.3), 7)
	for i: int in 4:
		_draw_box(Rect2(122.0 + 15.0 * i, -9.0, 6.0, 13.0), ThemeBuilder.TAPE_BLUE.lightened(0.28), 3.0)
	draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------------------
# Jumper wires and LED
# ---------------------------------------------------------------------------
func _draw_wires() -> void:
	_draw_board(WIRE_BOARD)
	var top: float = WIRE_BOARD.position.y + 30.0
	_draw_trace([Vector2(WIRE_PIN_X[2], top + 12.0), Vector2(WIRE_PIN_X[2] + 18.0, top + 26.0), Vector2(430.0, top + 26.0),
		Vector2(448.0, top + 12.0)])
	_draw_trace([Vector2(WIRE_PIN_X[1], top + 12.0), Vector2(WIRE_PIN_X[1], top + 28.0), Vector2(WIRE_PIN_X[1] - 14.0, top + 36.0)])
	# The strip with its three pins
	_draw_box(Rect2(WIRE_PIN_X[0] - 28.0, top - 10.0, WIRE_PIN_X[2] - WIRE_PIN_X[0] + 56.0, 26.0), PLASTIC, 6.0, PLASTIC.darkened(0.4), 6)
	for x: float in WIRE_PIN_X:
		_draw_box(Rect2(x - 5.0, top - 50.0, 10.0, 46.0), GOLD, 3.0)
		_draw_box(Rect2(x + 1.5, top - 48.0, 3.5, 44.0), GOLD_DARK, 1.0)
	_draw_led()
	for i: int in WIRE_PIN_X.size():
		_draw_wire(i, top)


func _draw_wire(index: int, top: float) -> void:
	var part: float = get_plug(index)
	var color: Color = WIRE_COLORS[index]
	var from: Vector2 = WIRE_FROM[index]
	var socket := Vector2(WIRE_PIN_X[index], top - 12.0)
	# Up in an arc, then straight down onto the pin
	var start: Vector2 = socket + Vector2(-96.0, -66.0)
	var above: Vector2 = socket + Vector2(0.0, -104.0)
	var way: float = clampf(part / 0.72, 0.0, 1.0)
	var plug: Vector2 = start.bezier_interpolate(start + Vector2(4.0, -84.0), above + Vector2(-34.0, -46.0), above, way)
	plug = plug.lerp(socket, _ease(clampf((part - 0.72) / 0.28, 0.0, 1.0), Tween.TRANS_BACK))
	# The wire swings on for a while after it was plugged in
	var since: float = clampf((_progress - WIRE_HOP.x - WIRE_HOP.z * index - WIRE_HOP.y) / 0.34, 0.0, 1.0)
	var swing: float = sin(since * TAU * 2.0) * (1.0 - since) * 26.0 if since > 0.0 else sin(part * PI) * -22.0
	var end: Vector2 = plug + Vector2(0.0, -54.0)
	var line := PackedVector2Array()
	for i: int in 33:
		line.append(from.bezier_interpolate(from + Vector2(74.0, -26.0 + swing), end + Vector2(swing, -92.0 - absf(swing) * 0.4), end, i / 32.0))
	draw_polyline(line, color.darkened(0.28), 13.0, true)
	draw_polyline(line, color, 9.0, true)
	draw_circle(from, 6.5, color.darkened(0.28), true, -1.0, true)
	_draw_box(Rect2(plug + Vector2(-14.0, -56.0), Vector2(28.0, 58.0)), PLASTIC, 6.0, PLASTIC.darkened(0.4), 5)
	_draw_box(Rect2(plug + Vector2(-9.0, -50.0), Vector2(5.0, 40.0)), PLASTIC_LIGHT, 2.0)
	_draw_box(Rect2(plug + Vector2(-1.0, -32.0), Vector2(9.0, 15.0)), GOLD, 2.0)


func _draw_led() -> void:
	var level: float = get_led_level()
	var on: float = clampf(level, 0.0, 1.0)
	var foot: Vector2 = LED_AT + Vector2(0.0, 22.0)
	for x: float in [-10.0, 10.0]:
		_draw_box(Rect2(foot + Vector2(x - 3.0, -34.0), Vector2(6.0, 36.0)), SILVER_DARK, 2.0)
		_draw_oval(foot + Vector2(x, 2.0), Vector2(8.0, 4.5), SILVER)
	var center: Vector2 = foot + Vector2(0.0, -66.0)
	draw_set_transform(center, 0.0, Vector2.ONE * lerpf(1.0, 1.14, sin(clampf(level, 0.0, 1.0) * PI)))
	if on > 0.0:
		for i: int in 9:
			var angle: float = PI + PI * i / 8.0
			var ray: Vector2 = Vector2.from_angle(angle)
			var side: Vector2 = ray.orthogonal() * (4.5 if i % 2 == 0 else 3.0)
			var inner: Vector2 = ray * 44.0
			var tip: Vector2 = ray * lerpf(46.0, 82.0 if i % 2 == 0 else 66.0, level)
			_draw_shape([inner - side, tip, inner + side], ThemeBuilder.COPPER.lightened(0.18 if i % 2 == 0 else 0.42))
	var glass: Color = ThemeBuilder.BAKELITE_RED.darkened(0.30).lerp(Color("#ff6a4d"), on)
	var dome := PackedVector2Array()
	for i: int in 25:
		dome.append(Vector2.from_angle(PI + PI * i / 24.0) * 26.0 + Vector2(0.0, -4.0))
	dome.append_array([Vector2(26.0, 24.0), Vector2(-26.0, 24.0)])
	_draw_shape(dome, glass)
	_draw_box(Rect2(-31.0, 20.0, 62.0, 13.0), glass.darkened(0.18), 5.0, glass.darkened(0.36), 4)
	var shine := PackedVector2Array()
	for i: int in 9:
		shine.append(Vector2.from_angle(PI + 0.25 + 0.95 * i / 8.0) * 17.0 + Vector2(0.0, -4.0))
	draw_polyline(shine, Color("#ffd9c7").lerp(Color.WHITE, on), 4.5, true)
	draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------------------
# 3D printer
# ---------------------------------------------------------------------------
## A place on the outline of the box, from 0.0 to 1.0 once around, starting at the front.
static func get_outline_point(part: float) -> Vector2:
	var straight: Vector2 = (TRACE_HALF - TRACE_RADIUS) * 2.0
	var corner: float = PI * 0.5 * (TRACE_RADIUS.x + TRACE_RADIUS.y) * 0.5
	var lengths: Array[float] = [straight.x * 0.5, corner, straight.y, corner, straight.x, corner, straight.y, corner, straight.x * 0.5]
	var total: float = lengths.reduce(func(sum: float, length: float) -> float: return sum + length)
	var left: float = fposmod(part, 1.0) * total
	var inner: Vector2 = TRACE_HALF - TRACE_RADIUS
	# Front to the right, up on the right, back to the left, down on the left
	var starts: Array[Vector2] = [Vector2(0.0, TRACE_HALF.y), inner, Vector2(TRACE_HALF.x, inner.y), Vector2(inner.x, -inner.y),
		Vector2(inner.x, -TRACE_HALF.y), -inner, Vector2(-TRACE_HALF.x, -inner.y), Vector2(-inner.x, inner.y), Vector2(-inner.x, TRACE_HALF.y)]
	var ways: Array[Vector2] = [Vector2.RIGHT, Vector2.ZERO, Vector2.UP, Vector2.ZERO, Vector2.LEFT, Vector2.ZERO, Vector2.DOWN, Vector2.ZERO, Vector2.RIGHT]
	for i: int in lengths.size():
		if left <= lengths[i] or i == lengths.size() - 1:
			if i % 2 == 0:
				return TRACE_CENTER + starts[i] + ways[i] * left
			var angle: float = PI * 0.5 - PI * 0.5 * ((i - 1) * 0.5 + left / lengths[i])
			return TRACE_CENTER + starts[i] + Vector2.from_angle(angle) * TRACE_RADIUS
		left -= lengths[i]
	return TRACE_CENTER


## Where the nozzle touches the box.
func get_nozzle_at() -> Vector2:
	var layers: float = get_printed_layers()
	var index: float = minf(floorf(layers), LAYER_COUNT - 1.0)
	return get_outline_point(layers) - Vector2(0.0, LAYER_HEIGHT_PX * index)


func _draw_printer() -> void:
	# The bed
	var bed := Rect2(92.0, 176.0, 456.0, 152.0)
	_draw_box(Rect2(bed.position + Vector2(6.0, 18.0), bed.size), SHADOW, 20.0)
	_draw_box(Rect2(bed.position, bed.size + Vector2(0.0, 14.0)), ThemeBuilder.TEAL_SLATE.darkened(0.25), 18.0, ThemeBuilder.TEAL_SLATE.darkened(0.55), 14)
	var line: Color = ThemeBuilder.TEAL_SLATE.darkened(0.08)
	for i: int in range(1, 12):
		var x: float = bed.position.x + bed.size.x * i / 12.0
		draw_line(Vector2(x, bed.position.y + 12.0), Vector2(x, bed.end.y - 12.0), line, 1.5, true)
	for i: int in range(1, 5):
		var y: float = bed.position.y + bed.size.y * i / 5.0
		draw_line(Vector2(bed.position.x + 12.0, y), Vector2(bed.end.x - 12.0, y), line, 1.5, true)

	var layers: float = get_printed_layers()
	for layer_index: int in LAYER_COUNT:
		var part: float = clampf(layers - layer_index, 0.0, 1.0)
		if part > 0.0:
			_draw_layer(layer_index, part)
	_draw_nozzle()


## One line of plastic. From the front it is as high as a layer.
func _draw_layer(index: int, part: float) -> void:
	var color: Color = CORAL if index % 2 == 0 else TEAL
	var points := PackedVector2Array()
	var steps: int = maxi(int(96.0 * part), 1)
	for i: int in steps + 1:
		points.append(get_outline_point(part * i / steps * 0.9999) - Vector2(0.0, LAYER_HEIGHT_PX * index))
	var front: PackedVector2Array = Transform2D(0.0, Vector2(0.0, 5.0)) * points
	for pass_line: Array in [[front, color.darkened(0.26)], [points, color]]:
		draw_polyline(pass_line[0], pass_line[1], 13.0, true)
		for end: Vector2 in [pass_line[0][0], pass_line[0][steps]]:
			draw_circle(end, 6.5, pass_line[1], true, -1.0, true)
	draw_polyline(Transform2D(0.0, Vector2(0.0, -2.5)) * points, color.lightened(0.24), 3.0, true)


func _draw_nozzle() -> void:
	var lift: float = _ease(_get_part(TRACE_END, 1.0 - TRACE_END), Tween.TRANS_BACK) * 26.0
	draw_set_transform(get_nozzle_at() + Vector2(0.0, -7.0 - lift))
	_draw_box(Rect2(-7.0, -190.0, 14.0, 76.0), CORAL if int(get_printed_layers()) % 2 == 0 else TEAL, 4.0)
	_draw_box(Rect2(-34.0, -140.0, 68.0, 52.0), SILVER, 9.0, SILVER_DARK, 7)
	for i: int in 3:
		_draw_box(Rect2(-25.0, -131.0 + 12.0 * i, 50.0, 5.0), SILVER_DARK, 2.0)
	_draw_box(Rect2(-40.0, -90.0, 80.0, 34.0), ThemeBuilder.BAKELITE_RED, 7.0, ThemeBuilder.BAKELITE_RED.darkened(0.32), 7)
	draw_circle(Vector2(24.0, -76.0), 5.0, GOLD, true, -1.0, true)
	# Brass: a hexagon nut and the cone
	_draw_box(Rect2(-22.0, -57.0, 44.0, 24.0), GOLD, 4.0, GOLD_DARK, 5)
	_draw_box(Rect2(-8.0, -57.0, 16.0, 19.0), GOLD.lightened(0.25), 1.0)
	_draw_shape([Vector2(-17.0, -34.0), Vector2(17.0, -34.0), Vector2(5.0, 0.0), Vector2(-5.0, 0.0)], GOLD)
	_draw_shape([Vector2(5.0, -34.0), Vector2(17.0, -34.0), Vector2(5.0, 0.0), Vector2(1.0, 0.0)], GOLD_DARK)
	draw_set_transform(Vector2.ZERO)
