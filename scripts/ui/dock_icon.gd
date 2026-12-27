class_name DockIcon
extends Control
## The icon on a DockTile, apart from the button so that it can move on its own. Every tile has its own short motion for the mouse
## coming in and for a click. None of them changes the layout: they only move the drawn picture (UiSpring).

enum Motion { HOP, NUDGE, WAVE, DAB, FORWARD, TICK, STRETCH, LID, SWEEP, RATTLE }

## Steps of [seconds, offset in px, turn in degrees, scale]. Each motion ends at rest.
const HOVER_STEPS: Dictionary = {
	Motion.HOP: [
		[0.07, Vector2(0.0, 1.5), 0.0, Vector2(1.14, 0.86)],
		[0.11, Vector2(0.0, -6.0), 0.0, Vector2(0.92, 1.12)],
		[0.09, Vector2(0.0, 1.0), 0.0, Vector2(1.10, 0.90)],
	],
	Motion.NUDGE: [[0.06, Vector2(2.0, 2.0), 0.0, Vector2.ONE]],
	Motion.WAVE: [
		[0.07, Vector2(-1.5, 0.0), -6.0, Vector2.ONE],
		[0.09, Vector2(1.5, 0.0), 6.0, Vector2.ONE],
		[0.08, Vector2(-1.0, 0.0), -3.0, Vector2.ONE],
	],
	Motion.DAB: [[0.10, Vector2(-2.0, 3.0), -12.0, Vector2.ONE]],
	Motion.FORWARD: [[0.07, Vector2(3.5, 0.0), 0.0, Vector2(1.08, 0.96)]],
	# Two notches of a dial
	Motion.TICK: [
		[0.04, Vector2.ZERO, 6.0, Vector2.ONE],
		[0.05, Vector2.ZERO, 4.0, Vector2.ONE],
		[0.04, Vector2.ZERO, 11.0, Vector2.ONE],
		[0.06, Vector2.ZERO, 9.0, Vector2.ONE],
	],
	Motion.SWEEP: [[0.08, Vector2.ZERO, 0.0, Vector2(1.0, 1.14)]],
	Motion.RATTLE: [
		[0.06, Vector2(0.0, -2.0), -7.0, Vector2.ONE],
		[0.07, Vector2(0.0, -2.0), 7.0, Vector2.ONE],
		[0.06, Vector2(0.0, -1.0), -3.0, Vector2.ONE],
	],
	Motion.STRETCH: [[0.07, Vector2.ZERO, 0.0, Vector2(1.12, 1.0)]],
}
const CLICK_STEPS: Dictionary = {
	Motion.HOP: [
		[0.05, Vector2(0.0, 2.0), 0.0, Vector2(1.20, 0.78)],
		[0.09, Vector2(0.0, -4.0), 0.0, Vector2(0.92, 1.12)],
	],
	Motion.NUDGE: [[0.05, Vector2(2.0, 2.0), 0.0, Vector2(0.92, 0.92)]],
	Motion.WAVE: [
		[0.05, Vector2(-2.0, 0.0), -6.0, Vector2.ONE],
		[0.07, Vector2(2.0, 0.0), 6.0, Vector2.ONE],
		[0.07, Vector2(-1.5, 0.0), -6.0, Vector2.ONE],
		[0.06, Vector2(1.0, 0.0), 3.0, Vector2.ONE],
	],
	Motion.DAB: [[0.07, Vector2(-2.5, 4.0), -12.0, Vector2(0.96, 0.96)], [0.06, Vector2(-2.0, 3.0), -12.0, Vector2.ONE]],
	Motion.FORWARD: [[0.05, Vector2(-1.5, 0.0), 0.0, Vector2(0.94, 1.04)], [0.07, Vector2(4.0, 0.0), 0.0, Vector2(1.10, 0.94)]],
	Motion.TICK: [
		[0.03, Vector2.ZERO, 9.0, Vector2.ONE],
		[0.04, Vector2.ZERO, 6.0, Vector2.ONE],
		[0.03, Vector2.ZERO, 16.0, Vector2.ONE],
		[0.05, Vector2.ZERO, 13.0, Vector2.ONE],
	],
	Motion.SWEEP: [[0.05, Vector2.ZERO, 0.0, Vector2(1.04, 0.86)], [0.07, Vector2.ZERO, 0.0, Vector2(0.98, 1.16)]],
	Motion.RATTLE: [[0.05, Vector2(0.0, 1.0), -8.0, Vector2(0.94, 0.94)], [0.07, Vector2(0.0, -1.0), 6.0, Vector2.ONE]],
	Motion.STRETCH: [[0.05, Vector2.ZERO, 0.0, Vector2(0.92, 1.0)], [0.06, Vector2.ZERO, 0.0, Vector2(1.12, 1.0)]],
}
const LID_LIFT_PX: float = 3.0
const LID_TILT_DEG: float = 3.0
## At rest the lid is this much closer to the box than in the plain icon.
const LID_REST_PX: float = 1.0
const LID_OPEN_SEC: float = 0.20
const LID_SHUT_SEC: float = 0.10
const SPARK_SEC: float = 0.28
const SPARK_PX: int = 11
const SWEEP_SEC: float = 0.40
## The part of the oscilloscope that its beam has not reached yet.
const SWEEP_REST_ALPHA: float = 0.35

## 0 is a box that is shut, 1 one with its lid up.
var lid_lift: float = 0.0:
	set(value):
		lid_lift = value
		queue_redraw()
## Goes from 0 to 1 while the spark of the soldering iron flies off.
var spark: float = 0.0:
	set(value):
		spark = value
		queue_redraw()
## Goes from 0 to 1 while the beam of the oscilloscope runs across its icon.
var sweep: float = 0.0:
	set(value):
		sweep = value
		queue_redraw()
var color: Color = Color.WHITE:
	set(value):
		if value != color:
			color = value
			queue_redraw()

var _button: Button
var _motion: Motion
var _is_running: bool = false
var _box: Texture2D
var _lid: Texture2D
var _spark_star: Texture2D


func _init(button: Button, motion: Motion) -> void:
	name = "DockIcon"
	_button = button
	size = button.icon.get_size()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_motion(motion)
	visibility_changed.connect(_on_visibility_changed)


func get_motion() -> Motion:
	return _motion


## For a tile that shows another icon now.
func set_motion(motion: Motion) -> void:
	UiSpring.finish(self)
	_motion = motion
	if motion == Motion.LID:
		_box = IconFactory.make_icon(IconFactory.ENCLOSURE_BOX, int(size.x))
		_lid = IconFactory.make_icon(IconFactory.ENCLOSURE_LID, int(size.x))
	elif motion == Motion.DAB:
		_spark_star = IconFactory.make_icon(IconFactory.SPARK, SPARK_PX)
	queue_redraw()


func play_hover() -> void:
	if _motion == Motion.LID:
		UiSpring.spring_value(self, "lid_lift", 1.0, LID_OPEN_SEC)
	else:
		_sweep_with(_play(HOVER_STEPS[_motion]))


func play_leave() -> void:
	if _motion == Motion.LID:
		UiSpring.spring_value(self, "lid_lift", 0.0, LID_SHUT_SEC)


func play_click() -> void:
	if _motion == Motion.LID:
		UiSpring.finish(self)
		lid_lift = 1.0
		UiSpring.spring_value(self, "lid_lift", 0.0, LID_SHUT_SEC)
		return
	var tween: Tween = _play(CLICK_STEPS[_motion])
	if tween != null and _motion == Motion.DAB:
		tween.tween_property(self, "spark", 1.0, SPARK_SEC).from(0.0).set_trans(Tween.TRANS_QUAD)
	_sweep_with(tween)


## A slow, small pulse for as long as what the tile started goes on.
func set_running(is_running: bool) -> void:
	if is_running == _is_running:
		return
	_is_running = is_running
	UiSpring.finish(self)
	_breathe()


func is_running() -> bool:
	return _is_running


func _sweep_with(tween: Tween) -> void:
	if tween != null and _motion == Motion.SWEEP:
		tween.tween_property(self, "sweep", 1.0, SWEEP_SEC).from(0.0).set_trans(Tween.TRANS_LINEAR)


func _play(steps: Array) -> Tween:
	var tween: Tween = UiSpring.play_steps(self, steps, {"spark": 0.0, "sweep": 0.0})
	if tween != null:
		tween.finished.connect(_breathe)
	return tween


func _breathe() -> void:
	if _is_running and is_visible_in_tree():
		UiSpring.breathe(self)


func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		_breathe()
	else:
		UiSpring.finish(self)
		lid_lift = 0.0


func _draw() -> void:
	if _motion == Motion.LID:
		draw_texture(_box, Vector2.ZERO, color)
		var pivot := Vector2(size.x * 0.5, size.y * 0.2)
		draw_set_transform(pivot + Vector2(0.0, LID_REST_PX - LID_LIFT_PX * lid_lift), deg_to_rad(LID_TILT_DEG * lid_lift))
		draw_texture(_lid, -pivot, color)
		return
	if sweep > 0.0 and sweep < 1.0:
		draw_texture(_button.icon, Vector2.ZERO, Color(color, color.a * SWEEP_REST_ALPHA))
		var drawn := Rect2(Vector2.ZERO, Vector2(size.x * sweep, size.y))
		draw_texture_rect_region(_button.icon, drawn, drawn, color)
		return
	draw_texture(_button.icon, Vector2.ZERO, color)
	if spark > 0.0 and spark < 1.0:
		# Off the tip, at the lower left
		var spark_scale: float = 0.5 + 0.7 * spark
		draw_set_transform(Vector2(1.0, size.y - 2.0) + Vector2(-5.0, -3.0) * spark, spark * 0.8, Vector2.ONE * spark_scale)
		draw_texture(_spark_star, -_spark_star.get_size() * 0.5, Color(color, 1.0 - spark * spark))
