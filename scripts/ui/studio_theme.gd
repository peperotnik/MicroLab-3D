class_name StudioTheme
extends RefCounted
## Warm dark look of the Enclosure Studio. It is made from the cream look of ThemeBuilder: each of its colors has a dark partner, so
## both have the same keycaps, fields and distances. Everything else of the UI stays cream.

const PANEL_BG := Color("#262421")
const SURFACE := Color("#312e2a")
const INSET := Color("#1d1b19")
const SURFACE_HOVER := Color("#3b3732")
const SURFACE_DISABLED := Color("#2a2825")
const SURFACE_ACTIVE := Color("#4a3325")
const BORDER := Color("#46413b")
const BORDER_DISABLED := Color("#35312c")
## Front side of the keycaps, and the one under the mouse.
const BEVEL := Color("#151412")
const BEVEL_HOVER := Color("#100f0d")
const TEXT_PRIMARY := Color("#f0eae0")
const TEXT_MUTED := Color("#ada496")
const TEXT_DISABLED := Color("#6f685e")
const SUCCESS := Color("#3b946e")
const ACCENT_TEXT := Color("#f0a36b")
const DANGER_TEXT := Color("#f08a80")
const DANGER_BG := Color("#47241f")
## The caps of switches and sliders have to stand out from their slots.
const KNOB := Color("#c9c0b2")

## The overrides that the UI uses.
const COLOR_NAMES: Array[StringName] = [
	&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color", &"font_disabled_color",
	&"font_selected_color", &"font_unselected_color", &"font_hovered_color", &"default_color", &"icon_normal_color", &"icon_hover_color",
	&"icon_pressed_color", &"icon_hover_pressed_color", &"icon_focus_color", &"icon_disabled_color",
]
const BOX_NAMES: Array[StringName] = [
	&"panel", &"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus", &"read_only", &"separator",
]


## Theme of everything in the Studio.
static func build() -> Theme:
	var glyphs: Dictionary = _make_table(true)
	glyphs[ThemeBuilder.SURFACE.to_html(false)] = KNOB
	var theme: Theme = ThemeBuilder.build_tactile_theme(glyphs)
	var table: Dictionary = _make_table(true)
	for type_name: String in theme.get_stylebox_type_list():
		for box_name: String in theme.get_stylebox_list(type_name):
			theme.set_stylebox(box_name, type_name, _convert_box(theme.get_stylebox(box_name, type_name), table, true))
	for type_name: String in theme.get_color_type_list():
		for color_name: String in theme.get_color_list(type_name):
			theme.set_color(color_name, type_name, _convert(theme.get_color(color_name, type_name), table))
	return theme


## The dark partner of a color of ThemeBuilder. Other colors stay as they are.
static func to_dark(color: Color) -> Color:
	return _convert(color, _make_table(true))


## Turns the overrides of a control and all below it dark, or back to cream. It is safe to call again after some of them were set
## anew. A box is never changed itself, because others may use it too.
static func apply(root: Node, is_dark: bool) -> void:
	_apply(root, _make_table(is_dark), is_dark)


static func _apply(node: Node, table: Dictionary, is_dark: bool) -> void:
	var control := node as Control
	if control != null:
		control.begin_bulk_theme_override()
		for color_name: StringName in COLOR_NAMES:
			if control.has_theme_color_override(color_name):
				control.add_theme_color_override(color_name, _convert(control.get_theme_color(color_name), table))
		for box_name: StringName in BOX_NAMES:
			if control.has_theme_stylebox_override(box_name):
				control.add_theme_stylebox_override(box_name, _convert_box(control.get_theme_stylebox(box_name), table, is_dark))
		control.end_bulk_theme_override()
		if control is StateBadge:
			(control as StateBadge).color = _convert((control as StateBadge).color, table)
	for child: Node in node.get_children(true):
		_apply(child, table, is_dark)


static func _convert(color: Color, table: Dictionary) -> Color:
	var partner: Variant = table.get(color.to_html(false))
	return Color(partner, color.a) if partner != null else color


static func _convert_box(box: StyleBox, table: Dictionary, is_dark: bool) -> StyleBox:
	if box is StyleBoxLine:
		var line: StyleBoxLine = box.duplicate()
		line.color = _convert(line.color, table)
		return line
	if not box is StyleBoxFlat:
		return box
	var flat: StyleBoxFlat = box.duplicate()
	# On paper, the front side of a keycap has the color of every other line
	var is_keycap: bool = (
		flat.border_width_bottom >= ThemeBuilder.COMPACT_DEPTH_PX and flat.border_color == ThemeBuilder.BORDER
		and flat.bg_color != ThemeBuilder.PANEL_BG
	)
	flat.border_color = BEVEL if is_dark and is_keycap else _convert(flat.border_color, table)
	flat.bg_color = _convert(flat.bg_color, table)
	return flat


## RRGGBB of a color -> its partner. Two colors on paper never share one here, except the lines and the keycaps, so there is a way back.
static func _make_table(is_dark: bool) -> Dictionary:
	var pairs: Array[Array] = [
		[ThemeBuilder.PANEL_BG, PANEL_BG],
		[ThemeBuilder.SURFACE, SURFACE],
		[ThemeBuilder.INSET, INSET],
		[ThemeBuilder.SURFACE_HOVER, SURFACE_HOVER],
		[ThemeBuilder.SURFACE_DISABLED, SURFACE_DISABLED],
		[ThemeBuilder.SURFACE_ACTIVE, SURFACE_ACTIVE],
		[ThemeBuilder.SURFACE_ACTIVE.darkened(0.03), SURFACE_ACTIVE.darkened(0.08)],
		[ThemeBuilder.BORDER, BORDER],
		[ThemeBuilder.BORDER.darkened(0.12), BEVEL_HOVER],
		[ThemeBuilder.BORDER.darkened(0.15), TEXT_DISABLED.darkened(0.3)],
		[ThemeBuilder.BORDER.darkened(0.2), TEXT_DISABLED.lightened(0.1)],
		[ThemeBuilder.BORDER_DISABLED, BORDER_DISABLED],
		[ThemeBuilder.TEXT_PRIMARY, TEXT_PRIMARY],
		[ThemeBuilder.TEXT_PRIMARY.lightened(0.35), TEXT_MUTED.darkened(0.2)],
		[ThemeBuilder.TEXT_MUTED, TEXT_MUTED],
		[ThemeBuilder.TEXT_DISABLED, TEXT_DISABLED],
		[ThemeBuilder.TEXT_DISABLED.lightened(0.35), TEXT_DISABLED.darkened(0.2)],
		[ThemeBuilder.SUCCESS, SUCCESS],
		[ThemeBuilder.ACCENT_TEXT, ACCENT_TEXT],
		[ThemeBuilder.DANGER_TEXT, DANGER_TEXT],
		[ThemeBuilder.DANGER_BG, DANGER_BG],
	]
	var table: Dictionary = {}
	for pair: Array in pairs:
		table[(pair[0 if is_dark else 1] as Color).to_html(false)] = pair[1 if is_dark else 0]
	if not is_dark:
		table[BEVEL.to_html(false)] = ThemeBuilder.BORDER
	return table
