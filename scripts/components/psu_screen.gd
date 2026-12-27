class_name PsuScreen
extends MeshInstance3D
## Display of the bench power supply: a flat quad facing +Y textured by its own SubViewport. The viewport renders one frame when a
## text on it changes and costs nothing in between.

const RESOLUTION := Vector2i(384, 184)
const ACTIVE_AREA_MM := Vector2(48.0, 23.0)
const BACKGROUND_COLOR := Color(0.010, 0.016, 0.024)
const PANEL_OFF_COLOR := Color(0.012, 0.016, 0.022)
const VOLTAGE_COLOR := Color(0.42, 0.95, 0.62)
const CURRENT_COLOR := Color(0.40, 0.82, 1.0)
const POWER_COLOR := Color(0.92, 0.80, 0.52)
const SETPOINT_COLOR := Color(0.72, 0.78, 0.84)
## All readings while the output is off.
const IDLE_COLOR := Color(0.44, 0.49, 0.54)
const PILL_COLORS: Dictionary = {
	"CV": Color(0.16, 0.72, 0.36), "CC": Color(1.0, 0.40, 0.12), "OFF": Color(0.26, 0.29, 0.33),
}
const PILL_TEXT_COLORS: Dictionary = {
	"CV": Color(0.01, 0.06, 0.03), "CC": Color(0.08, 0.02, 0.0), "OFF": Color(0.70, 0.74, 0.78),
}
## Linear brightness of the panel. Both stay below LightingBuilder.GLOW_HDR_THRESHOLD, so the digits are crisp and nothing around
## them glows.
const ON_BRIGHTNESS: float = 1.7
const IDLE_BRIGHTNESS: float = 0.9
const PILL_RECT_PX := Rect2(268, 14, 100, 48)
const DIVIDER_Y_PX: float = 148.0

var _viewport: SubViewport
var _labels: Dictionary = {}
var _pill: Panel
var _pill_box: StyleBoxFlat
var _material: StandardMaterial3D
var _state: Dictionary = {}


func _init() -> void:
	name = "PsuScreen"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := PlaneMesh.new()
	quad.size = Units.mm_vec2(ACTIVE_AREA_MM)
	mesh = quad

	_viewport = SubViewport.new()
	_viewport.name = "PsuViewport"
	_viewport.size = RESOLUTION
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)

	_add_rect("Background", BACKGROUND_COLOR, Rect2(Vector2.ZERO, RESOLUTION))
	_add_rect("Divider", Color(0.16, 0.20, 0.25), Rect2(14, DIVIDER_Y_PX, RESOLUTION.x - 28, 2))
	_add_label("voltage", Rect2(14, 2, 250, 54), 48)
	_add_label("current", Rect2(14, 52, 250, 54), 48)
	_add_label("power", Rect2(14, 104, 250, 42), 34)
	_add_label("setpoint", Rect2(14, 150, 356, 32), 23)

	_pill_box = StyleBoxFlat.new()
	_pill_box.set_corner_radius_all(12)
	_pill = Panel.new()
	_pill.name = "ModePill"
	_pill.position = PILL_RECT_PX.position
	_pill.size = PILL_RECT_PX.size
	_pill.add_theme_stylebox_override("panel", _pill_box)
	_viewport.add_child(_pill)
	_add_label("mode", PILL_RECT_PX, 33, HORIZONTAL_ALIGNMENT_CENTER)

	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = PANEL_OFF_COLOR
	_material.texture_repeat = false
	material_override = _material


func _add_rect(node_name: String, color: Color, rect: Rect2) -> void:
	var node := ColorRect.new()
	node.name = node_name
	node.color = color
	node.position = rect.position
	node.size = rect.size
	_viewport.add_child(node)


func _add_label(
	key: String, rect: Rect2, font_size: int, alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> void:
	var label := Label.new()
	label.name = key.capitalize()
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", ThemeBuilder.build_monospace_font())
	label.add_theme_font_size_override("font_size", font_size)
	_viewport.add_child(label)
	_labels[key] = label


## Shows the texts of LabSupplyBehavior.get_psu_display_state(). Returns true when that was something new, which is the only case
## in which the viewport renders.
func show_state(state: Dictionary) -> bool:
	if state == _state:
		return false
	_state = state.duplicate()
	if not state["is_on"]:
		_material.albedo_texture = null
		_material.albedo_color = PANEL_OFF_COLOR
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return true
	var mode: String = state["mode"]
	var is_idle: bool = mode == "OFF"
	for key: String in _labels:
		(_labels[key] as Label).text = state[key]
	_set_color("voltage", IDLE_COLOR if is_idle else VOLTAGE_COLOR)
	_set_color("current", IDLE_COLOR if is_idle else CURRENT_COLOR)
	_set_color("power", IDLE_COLOR if is_idle else POWER_COLOR)
	_set_color("setpoint", SETPOINT_COLOR)
	_set_color("mode", PILL_TEXT_COLORS[mode])
	_pill_box.bg_color = PILL_COLORS[mode]
	_material.albedo_texture = _viewport.get_texture()
	_material.albedo_color = (Color.WHITE * (IDLE_BRIGHTNESS if is_idle else ON_BRIGHTNESS)).linear_to_srgb()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return true


func _set_color(key: String, color: Color) -> void:
	(_labels[key] as Label).add_theme_color_override("font_color", color)


func is_on() -> bool:
	return _state.get("is_on", false)


func get_viewport_node() -> SubViewport:
	return _viewport
