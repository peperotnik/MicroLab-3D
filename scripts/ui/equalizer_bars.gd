class_name EqualizerBars
extends Control
## Four small bars that move while music plays and lie flat otherwise. An indicator only: they do not
## follow the sound itself. UI measurements are in px (screen space).

const BAR_COUNT: int = 4
const BAR_WIDTH_PX: float = 3.0
const GAP_PX: float = 2.0
const HEIGHT_PX: float = 16.0
const FLAT_PX: float = 2.0
## Time the bars take to rise or to drop flat.
const SETTLE_SEC: float = 0.25
## Two speeds in rad/s per bar, so that the pattern does not visibly repeat.
const SPEEDS: Array[Vector2] = [
	Vector2(5.1, 8.3), Vector2(6.7, 4.4), Vector2(4.3, 9.1), Vector2(7.6, 5.5),
]

var _active: bool = false
var _level: float = 0.0
var _time_sec: float = 0.0


func _init() -> void:
	name = "EqualizerBars"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(BAR_COUNT * (BAR_WIDTH_PX + GAP_PX) - GAP_PX, HEIGHT_PX)
	set_process(false)


func set_active(active: bool) -> void:
	_active = active
	set_process(true)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_time_sec += delta
	_level = move_toward(_level, 1.0 if _active else 0.0, delta / SETTLE_SEC)
	if _level == 0.0 and not _active:
		set_process(false)
	queue_redraw()


func get_bar_height_px(index: int) -> float:
	var speed: Vector2 = SPEEDS[index]
	var wave: float = sin(_time_sec * speed.x + index) * 0.6 + sin(_time_sec * speed.y + index * 2.0) * 0.4
	return lerpf(FLAT_PX, HEIGHT_PX, _level * (0.2 + 0.8 * (wave * 0.5 + 0.5)))


func _draw() -> void:
	var color: Color = ThemeBuilder.TEXT_MUTED.lerp(ThemeBuilder.ACCENT, _level)
	for i: int in BAR_COUNT:
		var height: float = get_bar_height_px(i)
		draw_rect(Rect2(i * (BAR_WIDTH_PX + GAP_PX), size.y - height, BAR_WIDTH_PX, height), color)
