class_name StateBadge
extends Control
## Small flat icon in one matte color that says how something is: saved, closed, wrong, or simply on. The shape says the same as the
## color.

const DEFAULT_SIZE_PX: int = 14

var color: Color = ThemeBuilder.TEXT_MUTED:
	set(value):
		color = value
		queue_redraw()
## One of IconFactory's icons.
var icon_id: String = "":
	set(value):
		if value == icon_id:
			return
		icon_id = value
		_texture = IconFactory.make_icon(icon_id, _size_px)
		queue_redraw()

var _size_px: int
var _texture: Texture2D


func _init(id: String = IconFactory.DOT, size_px: int = DEFAULT_SIZE_PX) -> void:
	_size_px = size_px
	icon_id = id
	custom_minimum_size = Vector2(size_px, size_px)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_state(id: String, new_color: Color) -> void:
	icon_id = id
	color = new_color


func _draw() -> void:
	draw_texture(_texture, ((size - _texture.get_size()) * 0.5).round(), color)
