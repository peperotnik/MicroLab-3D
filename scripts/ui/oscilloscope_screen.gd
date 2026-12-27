class_name OscilloscopeScreen
extends Control
## The dark screen of the oscilloscope: a grid of 10 × 8 divisions, the traces of the channels and of CH1 - CH2, an arrow at the left
## edge where each channel has its 0 V, the trigger level at the right edge, and the cursors. Arrows, trigger
## marker and cursors can be dragged. Each ScopeBusDecoder gets a lane below the grid, aligned with the traces, and the readouts of the
## cursors and of the math trace have a row each below that, where they hide nothing.

const DIVISION_PX: float = float(ScopeColumns.COUNT) / Oscilloscope.DIVISIONS_X
const SCREEN_PX := Vector2(DIVISION_PX * Oscilloscope.DIVISIONS_X, DIVISION_PX * Oscilloscope.DIVISIONS_Y)
## A line with fewer points is drawn with all of them, so that its edges are exactly vertical.
const MOST_EXACT_POINTS: int = 1500
const TRACE_WIDTH_PX: float = 1.6
const GRID_COLOR := Color(1.0, 0.95, 0.85, 0.11)
const AXIS_COLOR := Color(1.0, 0.95, 0.85, 0.30)
const TICK_PX: float = 3.0
const TICKS_PER_DIVISION: int = 5
## CH1 to CH4 and CH1 - CH2. They differ in lightness as well as in hue.
const CHANNEL_COLORS: Array[Color] = [Color("#ffc94d"), Color("#35c3cb"), Color("#ff6f91"), Color("#b4ec51"), Color("#e2d6ff")]
const ARROW_PX := Vector2(9.0, 5.0)
const TRIGGER_COLOR := Color("#f58a4b")
const TRIGGER_FLASH_COLOR := Color("#ffe3cf")
const CURSOR_COLOR := Color("#f3ece0")
const DASH_PX: float = 5.0
## How long the marker stays bright after a trigger.
const FLASH_SEC: float = 0.15
## Distance at which an arrow or the marker can be taken.
const GRAB_PX: float = 9.0
const GRAB_WIDTH_PX: float = 26.0
const CURSOR_GRAB_PX: float = 6.0
## From here on the average of a channel is only taken anew this often per screen.
const SLOW_SPAN_SEC: float = 1.5
const ZERO_STEPS: float = 40.0
const DRAG_NONE: int = -1
const DRAG_TRIGGER: int = Oscilloscope.CHANNEL_COUNT
## Plus the Oscilloscope.Cursor.
const DRAG_CURSOR: int = DRAG_TRIGGER + 1
const CURSOR_NAMES: Array[String] = ["T1", "T2", "V1", "V2"]

const READOUT_FONT_SIZE: int = 11
const READOUT_ROW_PX: float = 16.0
const LANE_PX: float = 20.0
const LANE_GAP_PX: float = 2.0
const PILL_PAD_PX: float = 4.0
## Below this width a pill has no room for a label.
const LEAST_LABEL_PX: float = 10.0
const KIND_COLORS: Dictionary = {
	ScopeBusDecoder.Kind.START: Color("#8fb8de"), ScopeBusDecoder.Kind.ADDRESS: Color("#e8b75a"),
	ScopeBusDecoder.Kind.DATA: Color("#8ccf9f"), ScopeBusDecoder.Kind.ACK: Color("#c3cbb5"),
	ScopeBusDecoder.Kind.NACK: Color("#e79b7c"), ScopeBusDecoder.Kind.STOP: Color("#b3a6d6"),
	ScopeBusDecoder.Kind.OTHER: Color("#cfc7ba"),
}
const INVALID_COLOR := Color("#e2604f")


## A frame of a bus on the screen.
class BusPill:
	extends RefCounted
	var rect := Rect2()
	var annotation: ScopeBusDecoder.ScopeBusAnnotation = null


var _scope: Oscilloscope = null
var _view: Oscilloscope.View = null
## In the middle while there is no trace.
var _message: String = ""
## Copied by refresh_numbers().
var _math_text: String = ""
## The average of each channel with AC coupling, and for which picture it was taken.
var _zeros_v := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
var _zero_keys: Array = [null, null, null, null]
var _flash_sec: float = 0.0
var _last_trigger_sec: float = NAN
## A channel whose arrow is dragged, DRAG_TRIGGER, a cursor or DRAG_NONE.
var _drag: int = DRAG_NONE
var _hovered: int = DRAG_NONE


func _init() -> void:
	name = "OscilloscopeScreen"
	custom_minimum_size = SCREEN_PX
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = tr("Drag an arrow to move its trace, the dashed line on the right to move the trigger level, and cursors to measure")
	mouse_exited.connect(_set_hovered.bind(DRAG_NONE))
	visibility_changed.connect(func() -> void: _drag = DRAG_NONE)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		retranslate()


func retranslate() -> void:
	tooltip_text = tr("Drag an arrow to move its trace, the dashed line on the right to move the trigger level, and cursors to measure")
	refresh_numbers()
	queue_redraw()


func show_scope(scope: Oscilloscope, message: String) -> void:
	_scope = scope
	_message = message
	_view = scope.get_view()
	if not is_nan(_view.trigger_sec) and _view.trigger_sec != _last_trigger_sec:
		_flash_sec = FLASH_SEC
	_last_trigger_sec = _view.trigger_sec
	var readouts: int = int(scope.has_time_cursors()) + int(scope.has_volt_cursors()) + int(scope.has_math())
	var height_px: float = SCREEN_PX.y + scope.get_bus_decoders().size() * LANE_PX + readouts * READOUT_ROW_PX
	if custom_minimum_size.y != height_px:
		custom_minimum_size.y = height_px
		update_minimum_size()
	queue_redraw()


## Copies the numbers of CH1 - CH2. Less often than the traces, so that they can be read.
func refresh_numbers() -> void:
	if _scope == null or not _scope.has_math():
		return
	var measured: Dictionary = _scope.get_math_measurements()
	var texts: Array[String] = []
	for key: String in ["min_v", "max_v", "avg_v"]:
		texts.append(OscilloscopePanel.format_measurement(key, measured))
	_math_text = tr("CH1 − CH2   Vmin %s   Vmax %s   Vavg %s") % texts
	queue_redraw()


func is_flashing() -> bool:
	return _flash_sec > 0.0


func _process(delta: float) -> void:
	if _flash_sec > 0.0:
		_flash_sec -= delta
		if _flash_sec <= 0.0:
			queue_redraw()


## Where a voltage of a channel or of Oscilloscope.MATH is, measured from REF. With AC coupling the average on the screen is in the
## place of 0 V.
func get_y_px(line: int, volts: float) -> float:
	return _to_y_px((volts - _get_zero_v(line)) / _get_volts_per_div(line) + _get_offset_div(line))


## Of a time in simulated seconds.
func get_x_px(time_sec: float) -> float:
	return (time_sec - _view.start_sec) / _view.span_sec * SCREEN_PX.x


## The line of a channel or of Oscilloscope.MATH, in as many pieces as the voltage has gaps.
func get_lines(line_id: int) -> Array[PackedVector2Array]:
	var lines: Array[PackedVector2Array] = []
	if _view == null:
		return lines
	var drawn: ScopeColumns.Drawn = _view.drawn[line_id]
	if drawn == null:
		var line: ScopeTracer.Line = _view.get_line(line_id)
		if line == null:
			return lines
		drawn = ScopeColumns.Drawn.new()
		drawn.base_sec = line.origin_sec
		drawn.points = ScopeColumns.reduce(line.times_sec, line.volts, _view.span_sec / SCREEN_PX.x, line.origin_sec) if (
			line.times_sec.size() > MOST_EXACT_POINTS
		) else ScopeColumns.copy(line.times_sec, line.volts, line.origin_sec)
	var px_per_sec: float = SCREEN_PX.x / _view.span_sec
	var px_per_v: float = -DIVISION_PX / _get_volts_per_div(line_id)
	var zero_y_px: float = _to_y_px(_get_offset_div(line_id)) - _get_zero_v(line_id) * px_per_v
	var points: PackedVector2Array = Transform2D(
		Vector2(px_per_sec, 0.0), Vector2(0.0, px_per_v), Vector2((drawn.base_sec - _view.start_sec) * px_per_sec, zero_y_px)
	) * drawn.points
	var from: int = 0
	while from < points.size():
		# NAN is not equal to anything, so a gap can only be found by looking at each point. Most lines have none
		var to: int = _find_gap(points, from)
		if to > from:
			lines.append(points.slice(from, to))
		from = to + 1
	return lines


static func _find_gap(points: PackedVector2Array, from: int) -> int:
	for i: int in range(from, points.size()):
		if points[i].y != points[i].y:
			return i
	return points.size()


## What the cursors and the math trace say, from the top down. Only for what is switched on.
func get_readouts() -> PackedStringArray:
	var texts := PackedStringArray()
	if _scope == null:
		return texts
	var values: Dictionary = _scope.get_cursor_values()
	if _scope.has_time_cursors():
		texts.append(tr("T1 %s   T2 %s   ΔT %s   1/ΔT %s") % [
			OscilloscopePanel.format_time(values["t1_sec"]), OscilloscopePanel.format_time(values["t2_sec"]),
			OscilloscopePanel.format_time(values["dt_sec"]), OscilloscopePanel.format_measurement("hz", values),
		])
	if _scope.has_volt_cursors():
		texts.append(tr("%s   V1 %s   V2 %s   ΔV %s") % [
			Oscilloscope.PROBE_NAMES[_scope.get_selected_channel()], OscilloscopePanel.format_measurement("v1_v", values),
			OscilloscopePanel.format_measurement("v2_v", values), OscilloscopePanel.format_measurement("dv_v", values),
		])
	if _scope.has_math():
		texts.append(_math_text)
	return texts


## The frames of all decoders that are in the picture, in one lane for each decoder.
func get_bus_pills() -> Array[BusPill]:
	var pills: Array[BusPill] = []
	if _scope == null or _view == null or _view.span_sec <= 0.0:
		return pills
	var decoders: Array[ScopeBusDecoder] = _scope.get_bus_decoders()
	for lane: int in range(decoders.size()):
		for annotation: ScopeBusDecoder.ScopeBusAnnotation in decoders[lane].get_annotations(
			_view.start_sec, _view.start_sec + _view.span_sec
		):
			var from_px: float = maxf(get_x_px(annotation.start_sec), 0.0)
			var to_px: float = minf(get_x_px(annotation.end_sec), SCREEN_PX.x)
			if to_px < 0.0 or from_px > SCREEN_PX.x:
				continue
			var pill := BusPill.new()
			pill.annotation = annotation
			pill.rect = Rect2(from_px, SCREEN_PX.y + lane * LANE_PX + LANE_GAP_PX, maxf(to_px - from_px, 1.0), LANE_PX - LANE_GAP_PX * 2.0)
			pills.append(pill)
	return pills


## Middle of a cursor on its line.
func get_cursor_px(cursor: Oscilloscope.Cursor) -> Vector2:
	var div: float = _scope.get_cursor_div(cursor)
	if cursor <= Oscilloscope.Cursor.T2:
		return Vector2(SCREEN_PX.x * 0.5 + div * DIVISION_PX, SCREEN_PX.y * 0.5)
	return Vector2(SCREEN_PX.x * 0.5, _to_y_px(div))


func _get_volts_per_div(line: int) -> float:
	return _scope.channels[_get_scale_channel(line)].volts_per_div


func _get_offset_div(line: int) -> float:
	return 0.0 if line == Oscilloscope.MATH else _scope.channels[line].offset_div


## CH1 - CH2 has the scale of CH1.
static func _get_scale_channel(line: int) -> int:
	return Oscilloscope.Probe.CH1 if line == Oscilloscope.MATH else line


func _get_zero_v(line: int) -> float:
	if line == Oscilloscope.MATH or _view == null or _scope.channels[line].coupling != Oscilloscope.AC:
		return 0.0
	# On a slow screen it moves on in small steps, for it takes a while to add up 10,000 samples
	var step: int = 0 if _view.span_sec < SLOW_SPAN_SEC else floori(_view.start_sec / _view.span_sec * ZERO_STEPS)
	var key: Array = [_view.span_sec, step, _scope.is_running()]
	if step == 0 or _zero_keys[line] != key:
		_zero_keys[line] = key
		_zeros_v[line] = _view.measure(line).get("mean_v", 0.0)
	return _zeros_v[line]


static func _to_y_px(division: float) -> float:
	return SCREEN_PX.y * 0.5 - division * DIVISION_PX


func _get_trigger_y_px() -> float:
	return clampf(get_y_px(_scope.get_trigger_source(), _scope.get_trigger_level_v()), 0.0, SCREEN_PX.y)


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), ThemeBuilder.SCREEN_BG.darkened(0.35))
	_draw_grid()
	if _scope == null:
		return
	var has_trace: bool = false
	# CH1 comes last, on top of the others
	for line_id: int in [Oscilloscope.MATH, Oscilloscope.Probe.CH4, Oscilloscope.Probe.CH3, Oscilloscope.Probe.CH2, Oscilloscope.Probe.CH1]:
		for line: PackedVector2Array in get_lines(line_id):
			has_trace = true
			if line.size() == 1:
				draw_circle(line[0], TRACE_WIDTH_PX, CHANNEL_COLORS[line_id])
			else:
				draw_polyline(line, CHANNEL_COLORS[line_id], TRACE_WIDTH_PX, true)
	for i: int in range(Oscilloscope.CHANNEL_COUNT):
		if _is_arrow_shown(i):
			_draw_arrow(i)
	_draw_trigger()
	_draw_cursors()
	_draw_readouts()
	_draw_bus_lanes()
	if not has_trace and not _message.is_empty():
		var font: Font = get_theme_default_font()
		draw_string(
			font, Vector2(0.0, SCREEN_PX.y * 0.5 - DIVISION_PX * 0.5), _message, HORIZONTAL_ALIGNMENT_CENTER, SCREEN_PX.x,
			ThemeBuilder.PANEL_NAME_FONT_SIZE, ThemeBuilder.SCREEN_MUTED
		)


func _draw_grid() -> void:
	for i: int in range(1, Oscilloscope.DIVISIONS_X):
		var x: float = i * DIVISION_PX + 0.5
		draw_line(Vector2(x, 0.0), Vector2(x, SCREEN_PX.y), AXIS_COLOR if i * 2 == Oscilloscope.DIVISIONS_X else GRID_COLOR, 1.0)
	for i: int in range(1, Oscilloscope.DIVISIONS_Y):
		var y: float = i * DIVISION_PX + 0.5
		draw_line(Vector2(0.0, y), Vector2(SCREEN_PX.x, y), AXIS_COLOR if i * 2 == Oscilloscope.DIVISIONS_Y else GRID_COLOR, 1.0)
	var center: Vector2 = SCREEN_PX * 0.5 + Vector2(0.5, 0.5)
	var ticks := PackedVector2Array()
	for i: int in range(1, Oscilloscope.DIVISIONS_X * TICKS_PER_DIVISION):
		var x: float = roundf(i * DIVISION_PX / TICKS_PER_DIVISION) + 0.5
		ticks.append_array([Vector2(x, center.y - TICK_PX), Vector2(x, center.y + TICK_PX)])
	for i: int in range(1, Oscilloscope.DIVISIONS_Y * TICKS_PER_DIVISION):
		var y: float = roundf(i * DIVISION_PX / TICKS_PER_DIVISION) + 0.5
		ticks.append_array([Vector2(center.x - TICK_PX, y), Vector2(center.x + TICK_PX, y)])
	draw_multiline(ticks, AXIS_COLOR, 1.0)


## Channels without a probe would only be in the way, except for the selected one.
func _is_arrow_shown(channel: int) -> bool:
	return _scope.channels[channel].enabled and (_scope.is_attached(channel) or channel == _scope.get_selected_channel())


## Points at the 0 V of its channel.
func _draw_arrow(channel: int) -> void:
	var y: float = _to_y_px(_scope.channels[channel].offset_div)
	var half_px: float = ARROW_PX.y + (1.0 if channel in [_hovered, _drag] else 0.0)
	draw_colored_polygon(
		PackedVector2Array([Vector2(0.0, y - half_px), Vector2(ARROW_PX.x, y), Vector2(0.0, y + half_px)]), CHANNEL_COLORS[channel]
	)


## Dashed over the outer divisions on the right, with an arrow at the edge.
func _draw_trigger() -> void:
	var y: float = _get_trigger_y_px()
	var is_bright: bool = _flash_sec > 0.0 or _drag == DRAG_TRIGGER or _hovered == DRAG_TRIGGER
	var color: Color = TRIGGER_FLASH_COLOR if is_bright else TRIGGER_COLOR
	var end_px: float = SCREEN_PX.x
	draw_dashed_line(Vector2(end_px * 0.5, y), Vector2(end_px - ARROW_PX.x, y), Color(color, 0.8), 1.0, DASH_PX)
	draw_colored_polygon(
		PackedVector2Array([Vector2(end_px, y - ARROW_PX.y), Vector2(end_px - ARROW_PX.x, y), Vector2(end_px, y + ARROW_PX.y)]), color
	)


## The V cursors have the color of the channel that they belong to.
func _draw_cursors() -> void:
	for cursor: int in Oscilloscope.Cursor.values():
		if not _is_cursor_shown(cursor):
			continue
		var is_time: bool = cursor <= Oscilloscope.Cursor.T2
		var color: Color = CURSOR_COLOR if is_time else CHANNEL_COLORS[_scope.get_selected_channel()]
		var width_px: float = 2.0 if DRAG_CURSOR + cursor in [_hovered, _drag] else 1.0
		var at: Vector2 = get_cursor_px(cursor).round()
		if is_time:
			draw_dashed_line(Vector2(at.x, 0.0), Vector2(at.x, SCREEN_PX.y), Color(color, 0.85), width_px, DASH_PX)
			_draw_tag(Vector2(clampf(at.x, 10.0, SCREEN_PX.x - 10.0), SCREEN_PX.y - 8.0), CURSOR_NAMES[cursor], color)
		else:
			draw_dashed_line(Vector2(0.0, at.y), Vector2(SCREEN_PX.x, at.y), Color(color, 0.85), width_px, DASH_PX)
			_draw_tag(Vector2(GRAB_WIDTH_PX, clampf(at.y, 8.0, SCREEN_PX.y - 8.0)), CURSOR_NAMES[cursor], color)


func _draw_tag(center: Vector2, text: String, color: Color) -> void:
	var box := Rect2(center - Vector2(9.0, 6.5), Vector2(18.0, 13.0))
	draw_rect(box, color)
	draw_string(
		get_theme_default_font(), Vector2(box.position.x, center.y + 4.0), text, HORIZONTAL_ALIGNMENT_CENTER, box.size.x,
		READOUT_FONT_SIZE - 1, ThemeBuilder.SCREEN_BG
	)


## Below the grid and the lanes.
func _draw_readouts() -> void:
	var texts: PackedStringArray = get_readouts()
	var top_px: float = SCREEN_PX.y + _scope.get_bus_decoders().size() * LANE_PX
	for i: int in range(texts.size()):
		var row_px: float = top_px + i * READOUT_ROW_PX
		draw_rect(Rect2(0.0, row_px, SCREEN_PX.x, READOUT_ROW_PX), ThemeBuilder.SCREEN_BG)
		var color: Color = CURSOR_COLOR
		if _scope.has_math() and i == texts.size() - 1:
			color = CHANNEL_COLORS[Oscilloscope.MATH]
		elif i > 0 or not _scope.has_time_cursors():
			color = CHANNEL_COLORS[_scope.get_selected_channel()]
		draw_string(
			get_theme_default_font(), Vector2(6.0, row_px + READOUT_ROW_PX - 4.0), texts[i], HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			READOUT_FONT_SIZE, color
		)


func _draw_bus_lanes() -> void:
	var decoders: Array[ScopeBusDecoder] = _scope.get_bus_decoders()
	if decoders.is_empty():
		return
	var font: Font = get_theme_default_font()
	for lane: int in range(decoders.size()):
		var top_px: float = SCREEN_PX.y + lane * LANE_PX
		draw_line(Vector2(0.0, top_px + 0.5), Vector2(SCREEN_PX.x, top_px + 0.5), AXIS_COLOR, 1.0)
		draw_string(
			font, Vector2(0.0, top_px + LANE_PX - 6.0), decoders[lane].get_protocol(), HORIZONTAL_ALIGNMENT_RIGHT, SCREEN_PX.x - 4.0,
			READOUT_FONT_SIZE - 1, ThemeBuilder.SCREEN_MUTED
		)
	for pill: BusPill in get_bus_pills():
		var annotation: ScopeBusDecoder.ScopeBusAnnotation = pill.annotation
		var box := StyleBoxFlat.new()
		box.bg_color = KIND_COLORS[annotation.kind]
		box.set_corner_radius_all(int(minf(pill.rect.size.y, pill.rect.size.x) * 0.5))
		if not annotation.valid:
			box.set_border_width_all(2)
			box.border_color = INVALID_COLOR
		draw_style_box(box, pill.rect)
		if pill.rect.size.x >= LEAST_LABEL_PX:
			draw_string(
				font, Vector2(pill.rect.position.x + PILL_PAD_PX * 0.5, pill.rect.end.y - 4.0), annotation.label, HORIZONTAL_ALIGNMENT_CENTER,
				pill.rect.size.x - PILL_PAD_PX, READOUT_FONT_SIZE, ThemeBuilder.SCREEN_BG
			)


# ---------------------------------------------------------------------------
# Dragging
# ---------------------------------------------------------------------------
func _gui_input(event: InputEvent) -> void:
	if _scope == null:
		return
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_drag = _find_handle(button.position) if button.pressed else DRAG_NONE
		queue_redraw()
		accept_event()
		return
	var motion := event as InputEventMouseMotion
	if motion == null:
		return
	if _drag != DRAG_NONE and motion.button_mask & MOUSE_BUTTON_MASK_LEFT == 0:
		_drag = DRAG_NONE
	if _drag == DRAG_NONE:
		_set_hovered(_find_handle(motion.position))
		return
	accept_event()
	var division: float = (SCREEN_PX.y * 0.5 - motion.position.y) / DIVISION_PX
	if _drag == DRAG_TRIGGER:
		var source: int = _scope.get_trigger_source()
		var channel: Oscilloscope.Channel = _scope.channels[source]
		var limited_div: float = clampf(division, -Oscilloscope.DIVISIONS_Y * 0.5, Oscilloscope.DIVISIONS_Y * 0.5)
		_scope.set_trigger_level_v(snappedf(
			(limited_div - channel.offset_div) * channel.volts_per_div + _get_zero_v(source), OscilloscopePanel.LEVEL_STEP_V
		))
	elif _drag >= DRAG_CURSOR:
		if _drag - DRAG_CURSOR <= Oscilloscope.Cursor.T2:
			division = (motion.position.x - SCREEN_PX.x * 0.5) / DIVISION_PX
		_scope.set_cursor_div(_drag - DRAG_CURSOR, snappedf(division, 0.01))
	else:
		_scope.set_offset_div(_drag, snappedf(division, 0.1))


func _is_cursor_shown(cursor: int) -> bool:
	return _scope.has_time_cursors() if cursor <= Oscilloscope.Cursor.T2 else _scope.has_volt_cursors()


## Channel, DRAG_TRIGGER, DRAG_CURSOR plus a cursor, or DRAG_NONE. At the edges the arrows and the marker come first.
func _find_handle(point_px: Vector2) -> int:
	if point_px.y > SCREEN_PX.y:
		return DRAG_NONE
	if point_px.x >= SCREEN_PX.x - GRAB_WIDTH_PX and absf(point_px.y - _get_trigger_y_px()) <= GRAB_PX:
		return DRAG_TRIGGER
	var best: int = DRAG_NONE
	var best_px: float = GRAB_PX
	if point_px.x <= GRAB_WIDTH_PX * 0.5:
		for i: int in range(Oscilloscope.CHANNEL_COUNT):
			var distance_px: float = absf(point_px.y - _to_y_px(_scope.channels[i].offset_div))
			# Of several arrows in one place, the selected channel is the one that is meant
			var is_better: bool = distance_px < best_px or distance_px == best_px and (best == DRAG_NONE or i == _scope.get_selected_channel())
			if _is_arrow_shown(i) and is_better:
				best = i
				best_px = distance_px
	if best != DRAG_NONE:
		return best
	best_px = CURSOR_GRAB_PX
	for cursor: int in Oscilloscope.Cursor.values():
		if not _is_cursor_shown(cursor):
			continue
		var away: Vector2 = (point_px - get_cursor_px(cursor)).abs()
		var distance_px: float = away.x if cursor <= Oscilloscope.Cursor.T2 else away.y
		if distance_px <= best_px:
			best = DRAG_CURSOR + cursor
			best_px = distance_px
	return best


func _set_hovered(handle: int) -> void:
	if handle == DRAG_NONE:
		mouse_default_cursor_shape = Control.CURSOR_ARROW
	elif handle == DRAG_CURSOR + Oscilloscope.Cursor.T1 or handle == DRAG_CURSOR + Oscilloscope.Cursor.T2:
		mouse_default_cursor_shape = Control.CURSOR_HSIZE
	else:
		mouse_default_cursor_shape = Control.CURSOR_VSIZE
	if handle != _hovered:
		_hovered = handle
		queue_redraw()
