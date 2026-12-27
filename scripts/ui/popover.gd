class_name Popover
extends PanelContainer
## Small paper card that pops up next to the button it belongs to, with its items one after the other. The HUD closes it on Esc
## and on a click elsewhere.

signal open_changed(is_open: bool)

const GAP_PX: float = 12.0

var _anchor: Control
## SIDE_TOP: above the anchor, SIDE_BOTTOM: below it.
var _side: Side = SIDE_TOP
var _rows := VBoxContainer.new()


func _init(popover_name: String, anchor_control: Control, side: Side) -> void:
	name = popover_name
	_anchor = anchor_control
	_side = side
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", ThemeBuilder.make_card_box(14, 12))
	_rows.name = "Rows"
	_rows.add_theme_constant_override("separation", 8)
	add_child(_rows)


func _ready() -> void:
	get_viewport().size_changed.connect(func() -> void: place.call_deferred())
	minimum_size_changed.connect(place)


func get_rows() -> VBoxContainer:
	return _rows


func get_anchor_control() -> Control:
	return _anchor


## False as soon as it starts to close.
func is_open() -> bool:
	return visible and not UiSpring.is_leaving(self)


## Items that pop in one after the other. The rows themselves unless one of them is a grid of small things.
func get_items() -> Array[Control]:
	var items: Array[Control] = []
	for row: Node in _rows.get_children():
		if row.has_meta("cascade"):
			items.append_array(row.get_children().filter(func(child: Node) -> bool: return child is Control))
		elif row is Control:
			items.append(row)
	return items


func set_open(open: bool) -> void:
	if open == is_open():
		return
	UiSpring.slide_panel(self, open, SIDE_BOTTOM if _side == SIDE_TOP else SIDE_TOP)
	if open:
		place()
		UiSpring.pop_in_cascade(get_items())
	open_changed.emit(open)


func place() -> void:
	if not is_inside_tree():
		return
	size = get_combined_minimum_size()
	var target: Rect2 = _anchor.get_global_rect()
	var right_px: float = get_viewport_rect().size.x - HudLayout.MARGIN_PX - size.x
	position.x = roundf(clampf(target.get_center().x - size.x * 0.5, HudLayout.MARGIN_PX, maxf(right_px, HudLayout.MARGIN_PX)))
	position.y = roundf(target.position.y - GAP_PX - size.y if _side == SIDE_TOP else target.end.y + GAP_PX)
