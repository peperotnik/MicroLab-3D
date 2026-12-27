class_name ResizeHandle
extends Control
## Edge of a panel that can be dragged to resize it, with a small grip in its middle. It only reports how far the mouse went; the
## panel decides on its size.

signal drag_started
## How far the mouse is from where the drag started, along the axis of the handle.
signal dragged(distance_px: float)
signal reset_requested

const THICKNESS_PX: float = 10.0
const GRIP_LENGTH_PX: float = 44.0
const GRIP_THICKNESS_PX: float = 3.0

var _is_horizontal: bool
var _is_dragging: bool = false
var _is_hovered: bool = false
var _start_px: float = 0.0
## Where the grip is, across the handle.
var _grip_offset_px: float


## `is_horizontal` is a handle along a horizontal edge, which moves up and down.
func _init(handle_name: String, is_horizontal: bool, grip_offset_px: float = 0.0) -> void:
	name = handle_name
	_is_horizontal = is_horizontal
	_grip_offset_px = grip_offset_px
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_VSIZE if is_horizontal else Control.CURSOR_HSIZE
	mouse_entered.connect(_set_hovered.bind(true))
	mouse_exited.connect(_set_hovered.bind(false))
	visibility_changed.connect(cancel)


func is_dragging() -> bool:
	return _is_dragging


## Lets go of the mouse. What was dragged keeps its size.
func cancel() -> void:
	_is_dragging = false
	queue_redraw()


func _set_hovered(is_hovered: bool) -> void:
	_is_hovered = is_hovered
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed and button.double_click:
			cancel()
			reset_requested.emit()
		elif button.pressed:
			_is_dragging = true
			_start_px = _get_place_px(button)
			drag_started.emit()
		else:
			cancel()
		queue_redraw()
		accept_event()
		return
	var motion := event as InputEventMouseMotion
	if motion != null and _is_dragging:
		if motion.button_mask & MOUSE_BUTTON_MASK_LEFT == 0:
			# The button was released where nothing told this handle
			cancel()
			return
		dragged.emit(_get_place_px(motion) - _start_px)
		accept_event()


## On the screen, because the handle itself moves along.
func _get_place_px(event: InputEventMouse) -> float:
	return event.global_position.y if _is_horizontal else event.global_position.x


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		cancel()


func _draw() -> void:
	var grip_px := Vector2(GRIP_LENGTH_PX, GRIP_THICKNESS_PX)
	var offset_px := Vector2(0.0, _grip_offset_px)
	if not _is_horizontal:
		grip_px = Vector2(grip_px.y, grip_px.x)
		offset_px = Vector2(_grip_offset_px, 0.0)
	var color: Color = ThemeBuilder.BORDER
	if _is_dragging:
		color = ThemeBuilder.ACCENT
	elif _is_hovered:
		color = ThemeBuilder.TEXT_MUTED
	var grip := ThemeBuilder._make_box(color, color, 0, 0, 0, 2)
	draw_style_box(grip, Rect2(((size - grip_px) * 0.5 + offset_px).round(), grip_px))
