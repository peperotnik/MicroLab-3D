class_name UiSpring
extends RefCounted
## Short springy motions for the UI. They only move the drawn picture of a control (offset_transform_*), never its rectangle, so
## containers, clicks and size checks always see the final layout.
##
## Every motion belongs to its control: a new one replaces the running one, and it is gone with the control. Outside of the tree,
## and in headless runs unless `animate_headless` is set, a call goes straight to the final state.

const HOVER_SEC: float = 0.18
const PRESS_SEC: float = 0.12
const RELEASE_SEC: float = 0.22
const POP_SEC: float = 0.18
const SLIDE_IN_SEC: float = 0.24
const SLIDE_OUT_SEC: float = 0.14
const PULSE_SEC: float = 0.28
const REST_SEC: float = 0.16
## One slow pulse of breathe(), in and out.
const BREATH_SEC: float = 1.6
const BREATH_SCALE: float = 1.09
## The last control of a cascade starts no later than this, however many there are.
const MAX_CASCADE_SEC: float = 0.20

const HOVER_LIFT_PX: float = -4.0
const HOVER_TILT_DEG: float = 2.0
const HOVER_SCALE: float = 1.04
## The ends of a wide button move up or down by the tilt, and out by the growth, no further than this.
const MAX_TILT_PX: float = 4.0
const MAX_GROWTH_PX: float = 5.0
const PRESS_SCALE: float = 0.96
const POP_START_SCALE: float = 0.82
const POP_START_PX: float = 14.0
const PULSE_SCALE: float = 1.10
## A panel comes from half of its width away while it fades in, so that the overshoot stays small.
const SLIDE_RATIO: float = 0.5
const MAX_SLIDE_PX: float = 170.0

const _TWEEN_META := &"ui_spring_tween"
const _FINAL_META := &"ui_spring_final"
const _TILE_META := &"ui_spring_tile"

## Tests can run the motions without a screen.
static var animate_headless: bool = false


static func can_animate(control: Control) -> bool:
	return control.is_inside_tree() and (animate_headless or DisplayServer.get_name() != "headless")


static func is_animating(control: Control) -> bool:
	return control.has_meta(_TWEEN_META)


## True while slide_panel() moves the panel out.
static func is_leaving(panel: Control) -> bool:
	return panel.has_meta(_FINAL_META) and (panel.get_meta(_FINAL_META) as Dictionary).get("visible", true) == false


## Ends the running motion of a control in its final state.
static func finish(control: Control) -> void:
	if not control.has_meta(_TWEEN_META):
		return
	(control.get_meta(_TWEEN_META) as Tween).kill()
	_settle(control)


## Lets a button lift and tilt a little under the mouse and squash while it is pressed. Safe to call twice.
static func attach_tactile_tile(button: BaseButton) -> void:
	if button.has_meta(_TILE_META):
		return
	button.set_meta(_TILE_META, true)
	button.mouse_entered.connect(_rest_tile.bind(button, HOVER_SEC))
	button.mouse_exited.connect(_rest_tile.bind(button, HOVER_SEC))
	button.button_down.connect(_press_tile.bind(button))
	button.button_up.connect(_rest_tile.bind(button, RELEASE_SEC))
	button.hidden.connect(finish.bind(button))


## Lets the controls appear one after the other.
static func pop_in_cascade(controls: Array, stagger_sec: float = 0.025) -> void:
	var shown: Array[Control] = []
	for control: Control in controls:
		finish(control)
		if control.is_visible_in_tree():
			shown.append(control)
	if shown.size() > 1:
		stagger_sec = minf(stagger_sec, MAX_CASCADE_SEC / (shown.size() - 1))
	for i: int in shown.size():
		var control: Control = shown[i]
		if not can_animate(control):
			continue
		var tween: Tween = _start(control, {"modulate:a": control.modulate.a})
		control.offset_transform_scale = Vector2.ONE * POP_START_SCALE
		control.offset_transform_position = Vector2(0.0, POP_START_PX)
		var alpha: float = control.modulate.a
		control.modulate.a = 0.0
		var delay_sec: float = stagger_sec * i
		tween.tween_property(control, "offset_transform_scale", Vector2.ONE, POP_SEC).set_delay(delay_sec)
		tween.tween_property(control, "offset_transform_position", Vector2.ZERO, POP_SEC).set_delay(delay_sec)
		tween.tween_property(control, "modulate:a", alpha, POP_SEC * 0.6).set_delay(delay_sec).set_trans(Tween.TRANS_LINEAR)


## Shows or hides a panel that belongs to one edge of the window (SIDE_LEFT, SIDE_TOP, SIDE_RIGHT or SIDE_BOTTOM). While it
## leaves, it is still visible but takes no clicks any more.
static func slide_panel(panel: Control, shown: bool, from_edge: Side) -> void:
	# A panel that turns around on its way goes on from where it is
	var is_moving: bool = is_animating(panel)
	var offset: Vector2 = panel.offset_transform_position
	var opacity: float = panel.modulate.a
	finish(panel)
	if panel.visible == shown:
		return
	if not can_animate(panel) or (not shown and not panel.is_visible_in_tree()):
		panel.visible = shown
		return
	panel.visible = true
	var alpha: float = panel.modulate.a
	var extent: Vector2 = panel.size.max(panel.get_combined_minimum_size())
	var away: Vector2 = Vector2.ZERO
	match from_edge:
		SIDE_LEFT:
			away.x = -minf(extent.x * SLIDE_RATIO, MAX_SLIDE_PX)
		SIDE_RIGHT:
			away.x = minf(extent.x * SLIDE_RATIO, MAX_SLIDE_PX)
		SIDE_TOP:
			away.y = -minf(extent.y * SLIDE_RATIO, MAX_SLIDE_PX)
		SIDE_BOTTOM:
			away.y = minf(extent.y * SLIDE_RATIO, MAX_SLIDE_PX)
	var tween: Tween = _start(panel, {
		"modulate:a": alpha, "visible": shown, "mouse_behavior_recursive": panel.mouse_behavior_recursive,
	})
	if shown:
		panel.offset_transform_position = offset if is_moving else away
		panel.modulate.a = opacity if is_moving else 0.0
		tween.tween_property(panel, "offset_transform_position", Vector2.ZERO, SLIDE_IN_SEC)
		tween.tween_property(panel, "modulate:a", alpha, SLIDE_IN_SEC * 0.5).set_trans(Tween.TRANS_LINEAR)
	else:
		if is_moving:
			panel.offset_transform_position = offset
			panel.modulate.a = opacity
		panel.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(panel, "offset_transform_position", away, SLIDE_OUT_SEC)
		tween.tween_property(panel, "modulate:a", 0.0, SLIDE_OUT_SEC)


## Shows the way of a control that got a new place: `from_px` is where it was, seen from the new place.
static func glide(control: Control, from_px: Vector2) -> void:
	finish(control)
	if not can_animate(control) or not control.is_visible_in_tree():
		return
	var tween: Tween = _start(control, {})
	control.offset_transform_position = from_px
	tween.tween_property(control, "offset_transform_position", Vector2.ZERO, SLIDE_IN_SEC).set_trans(Tween.TRANS_CUBIC)


## One small bounce.
static func pulse_wink(control: Control, start_scale: float = PULSE_SCALE) -> void:
	finish(control)
	if not can_animate(control) or not control.is_visible_in_tree():
		return
	var tween: Tween = _start(control, {})
	control.offset_transform_scale = Vector2.ONE * start_scale
	tween.tween_property(control, "offset_transform_scale", Vector2.ONE, PULSE_SEC)


## Goes through `steps` of [seconds, offset in px, turn in degrees, scale] and then springs back to rest. Returns null where nothing
## can move. Other values of the control may be moved on the same tween; `finals` holds what they are at the end.
static func play_steps(control: Control, steps: Array, finals: Dictionary = {}) -> Tween:
	var from: Array = [control.offset_transform_position, control.offset_transform_rotation, control.offset_transform_scale]
	var was_offset: bool = control.offset_transform_enabled
	finish(control)
	if not can_animate(control) or not control.is_visible_in_tree():
		return null
	var tween: Tween = _start(control, finals)
	if was_offset:
		control.offset_transform_position = from[0]
		control.offset_transform_rotation = from[1]
		control.offset_transform_scale = from[2]
	var delay_sec: float = 0.0
	for step: Array in steps:
		_add_step(tween, control, step, delay_sec, Tween.TRANS_QUAD)
		delay_sec += step[0]
	_add_step(tween, control, [REST_SEC, Vector2.ZERO, 0.0, Vector2.ONE], delay_sec, Tween.TRANS_BACK)
	return tween


static func _add_step(tween: Tween, control: Control, step: Array, delay_sec: float, transition: Tween.TransitionType) -> void:
	tween.tween_property(control, "offset_transform_position", step[1], step[0]).set_delay(delay_sec).set_trans(transition)
	tween.tween_property(control, "offset_transform_rotation", deg_to_rad(step[2]), step[0]).set_delay(delay_sec).set_trans(transition)
	tween.tween_property(control, "offset_transform_scale", step[3], step[0]).set_delay(delay_sec).set_trans(transition)


## Springs one value of the control's own to `to`, from what it is now.
static func spring_value(control: Control, property: String, to: float, seconds: float) -> void:
	var from: float = control.get(property)
	finish(control)
	if not can_animate(control) or not control.is_visible_in_tree():
		control.set(property, to)
		return
	control.set(property, from)
	_start(control, {property: to}).tween_property(control, property, to, seconds)


## Lets a control pulse slowly until finish() is called.
static func breathe(control: Control) -> void:
	finish(control)
	if not can_animate(control) or not control.is_visible_in_tree():
		return
	var tween: Tween = _start(control, {}).set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(control, "offset_transform_scale", Vector2.ONE * BREATH_SCALE, BREATH_SEC * 0.5)
	tween.chain().tween_property(control, "offset_transform_scale", Vector2.ONE, BREATH_SEC * 0.5)


static func _press_tile(button: BaseButton) -> void:
	_move_tile(button, 0.0, 0.0, PRESS_SCALE, PRESS_SEC, Tween.TRANS_QUAD)


static func _rest_tile(button: BaseButton, seconds: float) -> void:
	if button.is_hovered() and not button.disabled:
		# Neighbors tilt to different sides
		var half_width: float = maxf(button.size.x * 0.5, 1.0)
		var tilt_deg: float = minf(HOVER_TILT_DEG, rad_to_deg(MAX_TILT_PX / half_width))
		var hover_scale: float = minf(HOVER_SCALE, 1.0 + MAX_GROWTH_PX / half_width)
		_move_tile(button, HOVER_LIFT_PX, tilt_deg if button.get_index() % 2 == 0 else -tilt_deg, hover_scale, seconds, Tween.TRANS_BACK)
	else:
		_move_tile(button, 0.0, 0.0, 1.0, seconds, Tween.TRANS_BACK)


static func _move_tile(
	button: BaseButton, lift_px: float, tilt_deg: float, new_scale: float, seconds: float, transition: Tween.TransitionType
) -> void:
	# From where the tile is now, so that a quick mouse makes no jumps
	var from: Array = [button.offset_transform_position, button.offset_transform_rotation, button.offset_transform_scale]
	var was_offset: bool = button.offset_transform_enabled
	finish(button)
	if not can_animate(button):
		return
	var to: Array = [Vector2(0.0, lift_px), deg_to_rad(tilt_deg), Vector2.ONE * new_scale]
	var tween: Tween = _start(button, {"offset": to})
	if was_offset:
		button.offset_transform_position = from[0]
		button.offset_transform_rotation = from[1]
		button.offset_transform_scale = from[2]
	tween.set_trans(transition)
	tween.tween_property(button, "offset_transform_position", to[0], seconds)
	tween.tween_property(button, "offset_transform_rotation", to[1], seconds)
	tween.tween_property(button, "offset_transform_scale", to[2], seconds)


## `finals` holds the property values at the end; "offset" stands for a picture that stays moved: [position, rotation, scale].
static func _start(control: Control, finals: Dictionary) -> Tween:
	control.offset_transform_enabled = true
	control.offset_transform_visual_only = true
	control.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	control.offset_transform_position = Vector2.ZERO
	control.offset_transform_rotation = 0.0
	control.offset_transform_scale = Vector2.ONE
	var tween: Tween = control.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	control.set_meta(_TWEEN_META, tween)
	control.set_meta(_FINAL_META, finals)
	tween.finished.connect(_settle.bind(control))
	return tween


static func _settle(control: Control) -> void:
	var finals: Dictionary = control.get_meta(_FINAL_META)
	control.remove_meta(_TWEEN_META)
	control.remove_meta(_FINAL_META)
	var offset: Array = finals.get("offset", [Vector2.ZERO, 0.0, Vector2.ONE])
	control.offset_transform_position = offset[0]
	control.offset_transform_rotation = offset[1]
	control.offset_transform_scale = offset[2]
	control.offset_transform_enabled = finals.has("offset") and offset[2] != Vector2.ONE
	for property: String in finals:
		if property != "offset":
			control.set_indexed(property, finals[property])
