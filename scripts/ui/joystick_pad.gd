class_name JoystickPad
extends Control
## A small pad in the Inspector that a joystick is steered with: drag the knob, and it stays where it is let go. Right is +X and
## up is +Y.

## Both axes from 0.0 to 1.0.
signal moved(position: Vector2)

const SIZE_PX: float = 96.0
const KNOB_RADIUS_PX: float = 13.0
const CENTER := Vector2(0.5, 0.5)

var _stick: Vector2 = CENTER
var _is_locked: bool = false
var _is_dragging: bool = false
var _base: StyleBoxFlat


func _init() -> void:
	name = "JoystickPad"
	custom_minimum_size = Vector2.ONE * SIZE_PX
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_base = ThemeBuilder._make_box(ThemeBuilder.INSET, ThemeBuilder.BORDER, 1, 0, 0)


func set_stick(stick: Vector2) -> void:
	if stick != _stick:
		_stick = stick
		queue_redraw()


func get_stick() -> Vector2:
	return _stick


## Only a running simulation has a hand on the stick.
func set_locked(locked: bool) -> void:
	if locked != _is_locked:
		_is_locked = locked
		_is_dragging = false
		mouse_default_cursor_shape = Control.CURSOR_ARROW if locked else Control.CURSOR_MOVE
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _is_locked:
		return
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_is_dragging = button.pressed
		if button.pressed:
			_steer(button.position)
		accept_event()
	elif event is InputEventMouseMotion and _is_dragging:
		_steer((event as InputEventMouseMotion).position)
		accept_event()


func _steer(point_px: Vector2) -> void:
	var track: Rect2 = _get_track()
	var stick: Vector2 = ((point_px - track.position) / track.size).clamp(Vector2.ZERO, Vector2.ONE)
	stick = Vector2(snappedf(stick.x, 0.01), snappedf(1.0 - stick.y, 0.01))
	if stick != _stick:
		set_stick(stick)
		moved.emit(stick)


## Where the middle of the knob can be.
func _get_track() -> Rect2:
	return Rect2(Vector2.ZERO, size).grow(-KNOB_RADIUS_PX - 3.0)


func _draw() -> void:
	draw_style_box(_base, Rect2(Vector2.ZERO, size))
	var track: Rect2 = _get_track()
	var middle: Vector2 = track.get_center()
	draw_line(Vector2(track.position.x, middle.y), Vector2(track.end.x, middle.y), ThemeBuilder.BORDER, 1.0)
	draw_line(Vector2(middle.x, track.position.y), Vector2(middle.x, track.end.y), ThemeBuilder.BORDER, 1.0)
	var knob: Vector2 = track.position + Vector2(_stick.x, 1.0 - _stick.y) * track.size
	var color: Color = ThemeBuilder.TEXT_DISABLED if _is_locked else ThemeBuilder.TEXT_PRIMARY
	draw_circle(knob, KNOB_RADIUS_PX, color, true, -1.0, true)
	draw_circle(knob, KNOB_RADIUS_PX * 0.6, color.lightened(0.18), true, -1.0, true)
