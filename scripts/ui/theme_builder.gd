class_name ThemeBuilder
extends RefCounted
## Shared look of the whole UI: warm paper panels, ink text, and buttons like the keycaps of a hardware instrument.
## UI measurements are in px (screen space), not world mm.

## Corners of fields, rows and other parts inside a panel.
const CORNER_RADIUS_PX: int = 8
const PANEL_RADIUS_PX: int = 14
## A button is a keycap: the thick lower border is its front side, and pressing it lowers the cap.
const KEYCAP_RADIUS_PX: int = 12
const KEYCAP_DEPTH_PX: int = 4
const KEYCAP_PRESSED_DEPTH_PX: int = 1
const KEYCAP_TRAVEL_PX: int = KEYCAP_DEPTH_PX - KEYCAP_PRESSED_DEPTH_PX
## Smaller caps for dense toolbars and panels.
const COMPACT_RADIUS_PX: int = 7
const COMPACT_DEPTH_PX: int = 3
const SHADOW_PX: int = 6
const SHADOW_COLOR := Color(0.14, 0.12, 0.10, 0.18)
## Height of the copper bar under an active flat button or tab.
const ACTIVE_BAR_PX: int = 2
## Header bar shared by the panels (Parts, Inspector, Code and Serial Monitor).
const PANEL_HEADER_HEIGHT_PX: int = 38
const PANEL_PAD_X_PX: int = 12
## Type scale of the panels: titles, primary names, then labels, values and metadata.
const PANEL_TITLE_FONT_SIZE: int = 14
const PANEL_NAME_FONT_SIZE: int = 13
const PANEL_LABEL_FONT_SIZE: int = 12
const PANEL_META_FONT_SIZE: int = 11
const REGULAR_WEIGHT: int = 400
const MEDIUM_WEIGHT: int = 500
const SEMIBOLD_WEIGHT: int = 600
const BOLD_WEIGHT: int = 700

## Paper: panels, raised cards and caps, and recessed fields.
const PANEL_BG := Color("#f4efe6")
const SURFACE := Color("#fbf8f2")
const INSET := Color("#e8e0d2")
const SURFACE_HOVER := Color("#ede5d7")
const SURFACE_PRESSED := Color("#e8e0d2")
const SURFACE_DISABLED := Color("#efe9de")
## Selected rows and buttons that are switched on: paper with a little copper.
const SURFACE_ACTIVE := Color("#f6dfca")
## Front side of the cream keycaps, and every line on paper.
const BORDER := Color("#c5baa8")
const BORDER_DISABLED := Color("#d9d0c1")
## Ink.
const TEXT_PRIMARY := Color("#23211e")
const TEXT_MUTED := Color("#6a645b")
const TEXT_DISABLED := Color("#9e9689")

## Colors of the hardware tiles.
const SOLDER_MASK_GREEN := Color("#2e7d5b")
const COPPER := Color("#d97736")
const BAKELITE_RED := Color("#d64545")
const TAPE_BLUE := Color("#3b74b8")
const TEAL_SLATE := Color("#4b6b78")

const ACCENT := COPPER
## Reserved for shorts and warnings.
const DANGER := BAKELITE_RED
const DANGER_BG := Color("#f9dfd9")
const SUCCESS := SOLDER_MASK_GREEN
## The same hues, dark enough for small text on paper.
const ACCENT_TEXT := Color("#9c4a16")
const DANGER_TEXT := Color("#ab2b2b")
## For limits to keep in mind: a part that does not go with another, or memory that gets scarce.
const AMBER := Color("#d99a2b")
const AMBER_BG := Color("#fbecca")
const AMBER_TEXT := Color("#7a5000")
const TERRACOTTA := Color("#b8492c")

## Dark insets that are read like a screen: the sketch, the serial log and the meter's display.
const SCREEN_BG := Color("#262320")
const SCREEN_LINE := Color("#48413a")
const SCREEN_TEXT := Color("#f1e9dc")
const SCREEN_MUTED := Color("#a89e8f")
const SCREEN_AMBER := Color("#f0b45a")

const FONT_DIR: String = "res://assets/fonts"
const UI_FONT_NAMES: Array[String] = ["Fira Sans", "Segoe UI", "Arial", "sans-serif"]
const MONO_FONT_NAMES: Array[String] = ["JetBrains Mono", "Cascadia Code", "Consolas", "Courier New", "monospace"]
const _WEIGHT_TOKENS: Array[String] = [
	"thin", "extralight", "ultralight", "light", "medium",
	"semibold", "demibold", "bold", "extrabold", "ultrabold", "black", "heavy",
]


## RRGGBB -> other color, for the drawings of the theme that is being built.
static var _glyph_colors: Dictionary = {}


## `glyph_colors` replaces colors of the drawn parts, such as switches and arrows: { "rrggbb": Color }.
static func build_tactile_theme(glyph_colors: Dictionary = {}) -> Theme:
	_glyph_colors = glyph_colors
	var theme := Theme.new()
	theme.default_font = build_ui_font()
	_style_button(theme)
	_style_panel_container(theme)
	_style_label(theme)
	_style_check_button(theme)
	_style_option_button(theme)
	_style_popup_menu(theme)
	_style_hslider(theme)
	_style_separators(theme)
	_style_tooltip(theme)
	_style_line_edit(theme)
	_style_spin_box(theme)
	_style_code_edit(theme)
	_style_rich_text_label(theme)
	_style_tab_bar(theme)
	_style_scrollbars(theme)
	_glyph_colors = {}
	return theme


static func _render_glyph(svg: String) -> ImageTexture:
	for from: String in _glyph_colors:
		svg = svg.replace("#" + from, "#" + (_glyph_colors[from] as Color).to_html(false))
	return IconFactory.render_svg(svg)


static func _make_box(
	bg: Color,
	border: Color,
	border_width: int = 1,
	pad_x: int = 16,
	pad_y: int = 10,
	radius_px: int = CORNER_RADIUS_PX
) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius_px)
	box.content_margin_left = float(pad_x)
	box.content_margin_right = float(pad_x)
	box.content_margin_top = float(pad_y)
	box.content_margin_bottom = float(pad_y)
	return box


## One keycap. A pressed one is lower by its travel: the top edge and the content move down, and the total height stays, so
## nothing around it moves.
static func make_keycap_box(
	face: Color, front: Color, pad_x: int, pad_y: int, is_pressed: bool = false,
	radius_px: int = KEYCAP_RADIUS_PX, depth_px: int = KEYCAP_DEPTH_PX
) -> StyleBoxFlat:
	var box: StyleBoxFlat = _make_box(face, front, 1, pad_x, pad_y, radius_px)
	box.content_margin_bottom = float(pad_y + depth_px)
	if is_pressed:
		var travel_px: int = depth_px - KEYCAP_PRESSED_DEPTH_PX
		box.border_width_bottom = KEYCAP_PRESSED_DEPTH_PX
		box.content_margin_top += travel_px
		box.content_margin_bottom -= travel_px
		box.expand_margin_top = -travel_px
	else:
		box.border_width_bottom = depth_px
		box.shadow_color = SHADOW_COLOR
		box.shadow_size = SHADOW_PX if depth_px >= KEYCAP_DEPTH_PX else 2
		box.shadow_offset = Vector2(0.0, 2.0 if depth_px >= KEYCAP_DEPTH_PX else 1.0)
	return box


## Boxes of a cream button for every state. "pressed" is also the look of a toggle that is on.
static func _button_boxes(pad_x: int, pad_y: int, radius_px: int = KEYCAP_RADIUS_PX, depth_px: int = KEYCAP_DEPTH_PX) -> Dictionary:
	var disabled: StyleBoxFlat = make_keycap_box(SURFACE_DISABLED, BORDER_DISABLED, pad_x, pad_y, false, radius_px, depth_px)
	disabled.shadow_size = 0
	var focus: StyleBoxFlat = make_keycap_box(Color(ACCENT, 0.0), ACCENT, pad_x, pad_y, false, radius_px, depth_px)
	focus.set_border_width_all(2)
	focus.draw_center = false
	focus.shadow_size = 0
	return {
		"normal": make_keycap_box(SURFACE, BORDER, pad_x, pad_y, false, radius_px, depth_px),
		"hover": make_keycap_box(SURFACE_HOVER, BORDER.darkened(0.12), pad_x, pad_y, false, radius_px, depth_px),
		"pressed": make_keycap_box(SURFACE_ACTIVE, ACCENT, pad_x, pad_y, true, radius_px, depth_px),
		"hover_pressed": make_keycap_box(SURFACE_ACTIVE.darkened(0.03), ACCENT, pad_x, pad_y, true, radius_px, depth_px),
		"focus": focus,
		"disabled": disabled,
	}


## Gives one button a smaller cap and font (dense toolbars and panels).
static func apply_compact_button(button: Button, pad_x: int, pad_y: int, font_size: int) -> void:
	var boxes: Dictionary = _button_boxes(pad_x, pad_y, COMPACT_RADIUS_PX, COMPACT_DEPTH_PX)
	for state: String in boxes:
		button.add_theme_stylebox_override(state, boxes[state])
	button.add_theme_font_size_override("font_size", font_size)


## Colored keycap with white text and icons, such as a tile of the dock.
static func apply_color_button(button: Button, color: Color, pad_x: int, pad_y: int, font_size: int, radius_px: int = KEYCAP_RADIUS_PX) -> void:
	var front: Color = color.darkened(0.32)
	button.add_theme_stylebox_override("normal", make_keycap_box(color, front, pad_x, pad_y, false, radius_px))
	button.add_theme_stylebox_override("hover", make_keycap_box(color.lightened(0.08), front, pad_x, pad_y, false, radius_px))
	var pressed: StyleBoxFlat = make_keycap_box(color.darkened(0.12), front, pad_x, pad_y, true, radius_px)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	var disabled: StyleBoxFlat = make_keycap_box(SURFACE_DISABLED, BORDER_DISABLED, pad_x, pad_y, false, radius_px)
	disabled.shadow_size = 0
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for state: String in ["", "hover_", "pressed_", "hover_pressed_", "focus_"]:
		button.add_theme_color_override("font_%scolor" % state, Color.WHITE)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		button.add_theme_color_override("icon_%s_color" % state, Color.WHITE)
	button.add_theme_font_size_override("font_size", font_size)


## Flat button for the floating bars: no cap while idle, a plain highlight on hover, and copper while active.
static func apply_flat_button(button: Button, pad_x: int, pad_y: int, font_size: int) -> void:
	var idle: StyleBoxFlat = make_flat_box(false, pad_x, pad_y)
	var hover: StyleBoxFlat = _make_box(SURFACE_HOVER, SURFACE_HOVER, 0, pad_x, pad_y)
	var active: StyleBoxFlat = make_flat_box(true, pad_x, pad_y)
	button.add_theme_stylebox_override("normal", idle)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", active)
	button.add_theme_stylebox_override("hover_pressed", active)
	button.add_theme_stylebox_override("disabled", idle)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_font_size_override("font_size", font_size)


static func make_flat_box(is_active: bool, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = _make_box(
		SURFACE_ACTIVE if is_active else Color(SURFACE, 0.0), ACCENT, 0, pad_x, pad_y
	)
	if is_active:
		box.border_width_bottom = ACTIVE_BAR_PX
	return box


## List row without a box: `fill` over the whole row, plus a colored bar on the left edge if `bar_px` > 0.
static func make_row_box(fill: Color, bar: Color, bar_px: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = _make_box(fill, bar, 0, pad_x, pad_y, 5)
	box.border_width_left = bar_px
	return box


## Frame of a floating panel. It has no padding, so that header bars and hairlines reach its border.
static func make_panel_frame() -> StyleBoxFlat:
	return make_card_box(1, 1)


## Sheet of thick paper that floats over the workbench.
static func make_card_box(pad_x: int, pad_y: int, radius_px: int = PANEL_RADIUS_PX) -> StyleBoxFlat:
	var box: StyleBoxFlat = _make_box(PANEL_BG, BORDER, 1, pad_x, pad_y, radius_px)
	box.border_width_bottom = 3
	box.content_margin_bottom = float(pad_y + 2)
	box.shadow_color = SHADOW_COLOR
	box.shadow_size = SHADOW_PX + 2
	box.shadow_offset = Vector2(0.0, 3.0)
	return box


## Raised sheet on a panel, for a group of facts.
static func make_inset_card_box(pad_x: int, pad_y: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = _make_box(SURFACE, BORDER, 1, pad_x, pad_y)
	box.border_width_bottom = 2
	return box


## The groove or the filled part of a thin usage bar.
static func make_bar_box(color: Color) -> StyleBoxFlat:
	return _make_box(color, color, 0, 0, 0, 3)


## Inset like a screen, with light text on it.
static func make_screen_box(pad_x: int, pad_y: int, radius_px: int = CORNER_RADIUS_PX) -> StyleBoxFlat:
	return _make_box(SCREEN_BG, SCREEN_LINE, 1, pad_x, pad_y, radius_px)


## Thin line between two parts of a panel.
static func make_hairline(vertical: bool = false) -> Separator:
	var line: Separator = VSeparator.new() if vertical else HSeparator.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 1)
	return line


## Adds the standard header bar (title on the left, thin line below) and returns its row for more controls.
static func add_panel_header(
	parent: Control, row_name: String, title_name: String, title_text: String
) -> HBoxContainer:
	var bar := PanelContainer.new()
	bar.name = row_name + "Bar"
	bar.custom_minimum_size = Vector2(0.0, PANEL_HEADER_HEIGHT_PX)
	var box: StyleBoxFlat = _make_box(SURFACE, BORDER, 0, PANEL_PAD_X_PX, 0, 0)
	box.corner_radius_top_left = PANEL_RADIUS_PX - 1
	box.corner_radius_top_right = PANEL_RADIUS_PX - 1
	box.content_margin_right = 8.0
	box.border_width_bottom = 1
	bar.add_theme_stylebox_override("panel", box)
	parent.add_child(bar)

	var row := HBoxContainer.new()
	row.name = row_name
	row.add_theme_constant_override("separation", 8)
	bar.add_child(row)

	var title := Label.new()
	title.name = title_name
	title.text = title_text
	apply_title_font(title)
	row.add_child(title)
	return row


static func apply_title_font(label: Label) -> void:
	label.add_theme_font_override("font", build_title_font())
	label.add_theme_font_size_override("font_size", PANEL_TITLE_FONT_SIZE)


static func apply_bold_font(control: Control) -> void:
	control.add_theme_font_override("font", build_bold_font())


## Small button for a panel header, such as the collapse arrow.
static func apply_header_button(button: Button) -> void:
	apply_compact_button(button, 8, 1, PANEL_LABEL_FONT_SIZE)
	button.custom_minimum_size = Vector2(28.0, 26.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER


## Colored plate with a darker lower edge, for text that must not be overlooked.
static func make_plate_box(color: Color, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = make_card_box(pad_x, pad_y, KEYCAP_RADIUS_PX)
	box.bg_color = color
	box.border_color = color.darkened(0.32)
	return box


## Small keycap in one color, for picking that color. The chosen one is pressed in and has a copper ring.
static func apply_swatch_button(button: Button, color: Color) -> void:
	var front: Color = color.darkened(0.35)
	button.add_theme_stylebox_override("normal", make_keycap_box(color, front, 0, 0, false, COMPACT_RADIUS_PX, COMPACT_DEPTH_PX))
	button.add_theme_stylebox_override("hover", make_keycap_box(color.lightened(0.12), front, 0, 0, false, COMPACT_RADIUS_PX, COMPACT_DEPTH_PX))
	var chosen: StyleBoxFlat = make_keycap_box(color, ACCENT, 0, 0, true, COMPACT_RADIUS_PX, COMPACT_DEPTH_PX)
	chosen.set_border_width_all(3)
	button.add_theme_stylebox_override("pressed", chosen)
	button.add_theme_stylebox_override("hover_pressed", chosen)


## Paper tab that sticks out of the right edge of the window.
static func apply_edge_tab(button: Button) -> void:
	for state: String in ["normal", "hover", "pressed"]:
		var box: StyleBoxFlat = make_card_box(2, 2, 10)
		box.bg_color = PANEL_BG if state == "normal" else SURFACE
		box.corner_radius_top_right = 0
		box.corner_radius_bottom_right = 0
		box.border_width_right = 0
		button.add_theme_stylebox_override(state, box)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("icon_normal_color", TEXT_MUTED)


## Red text and a red cap on hover, for actions that remove something.
static func apply_danger_button(button: Button, pad_x: int, pad_y: int, font_size: int) -> void:
	apply_compact_button(button, pad_x, pad_y, font_size)
	button.add_theme_stylebox_override("hover", make_keycap_box(DANGER_BG, DANGER, pad_x, pad_y, false, COMPACT_RADIUS_PX, COMPACT_DEPTH_PX))
	button.add_theme_stylebox_override("pressed", make_keycap_box(DANGER_BG, DANGER, pad_x, pad_y, true, COMPACT_RADIUS_PX, COMPACT_DEPTH_PX))
	for state: String in ["", "hover_", "pressed_", "hover_pressed_"]:
		button.add_theme_color_override("font_%scolor" % state, DANGER_TEXT)


## Field in a narrow bar.
static func apply_compact_line_edit(field: LineEdit) -> void:
	field.add_theme_stylebox_override("normal", make_field_box(false, 7, 2))
	field.add_theme_stylebox_override("focus", make_field_box(true, 7, 2))
	field.add_theme_stylebox_override("read_only", _make_box(SURFACE_DISABLED, BORDER_DISABLED, 1, 7, 2))
	field.add_theme_font_size_override("font_size", PANEL_NAME_FONT_SIZE)


## Slot pressed into the paper: its upper edge is the darker one.
static func make_field_box(is_focused: bool, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = _make_box(SURFACE if is_focused else INSET, ACCENT if is_focused else BORDER, 1, pad_x, pad_y)
	box.border_width_top = 2
	return box


## Tabs of files: plain text, with a copper bar under the current one.
static func apply_flat_tabs(tabs: TabBar) -> void:
	var current: StyleBoxFlat = make_flat_box(true, 10, 3)
	tabs.add_theme_stylebox_override("tab_selected", current)
	tabs.add_theme_stylebox_override("tab_unselected", make_flat_box(false, 10, 3))
	tabs.add_theme_stylebox_override("tab_hovered", _make_box(SURFACE_HOVER, SURFACE_HOVER, 0, 10, 3))
	tabs.add_theme_stylebox_override("tab_focus", StyleBoxEmpty.new())
	for state: String in ["button_highlight", "button_pressed"]:
		tabs.add_theme_stylebox_override(state, _make_box(SURFACE_HOVER, BORDER, 1, 2, 2))
	tabs.add_theme_color_override("font_selected_color", ACCENT_TEXT)
	tabs.add_theme_color_override("font_unselected_color", TEXT_MUTED)
	tabs.add_theme_color_override("font_hovered_color", TEXT_PRIMARY)
	tabs.add_theme_font_size_override("font_size", PANEL_LABEL_FONT_SIZE)


static func _style_button(theme: Theme) -> void:
	var boxes: Dictionary = _button_boxes(18, 9)
	for state: String in boxes:
		theme.set_stylebox(state, "Button", boxes[state])
	_set_button_font_colors(theme, "Button")
	theme.set_font_size("font_size", "Button", 17)
	_set_icon_colors(theme, "Button")
	theme.set_constant("h_separation", "Button", 5)


static func _set_button_font_colors(theme: Theme, type_name: String) -> void:
	for state: String in ["", "hover_", "focus_"]:
		theme.set_color("font_%scolor" % state, type_name, TEXT_PRIMARY)
	for state: String in ["pressed_", "hover_pressed_"]:
		theme.set_color("font_%scolor" % state, type_name, ACCENT_TEXT)
	theme.set_color("font_disabled_color", type_name, TEXT_DISABLED)


## Icons are drawn white (IconFactory), so these colors are the icon colors.
static func _set_icon_colors(theme: Theme, type_name: String) -> void:
	for state: String in ["normal", "hover", "focus"]:
		theme.set_color("icon_%s_color" % state, type_name, TEXT_PRIMARY)
	for state: String in ["pressed", "hover_pressed"]:
		theme.set_color("icon_%s_color" % state, type_name, ACCENT_TEXT)
	theme.set_color("icon_disabled_color", type_name, Color(TEXT_DISABLED, 0.6))


static func _style_panel_container(theme: Theme) -> void:
	theme.set_stylebox("panel", "PanelContainer", make_card_box(28, 24))


static func _style_label(theme: Theme) -> void:
	theme.set_color("font_color", "Label", TEXT_PRIMARY)
	theme.set_font_size("font_size", "Label", 16)


static func _style_check_button(theme: Theme) -> void:
	var clear := Color(PANEL_BG, 0.0)
	for state: String in ["normal", "pressed", "disabled"]:
		theme.set_stylebox(state, "CheckButton", _make_box(clear, clear, 0, 8, 6))
	for state: String in ["hover", "hover_pressed"]:
		theme.set_stylebox(state, "CheckButton", _make_box(SURFACE_HOVER, BORDER, 0, 8, 6))
	theme.set_stylebox("focus", "CheckButton", _make_box(clear, ACCENT, 1, 8, 6))

	for state: String in ["", "hover_", "pressed_", "hover_pressed_", "focus_"]:
		theme.set_color("font_%scolor" % state, "CheckButton", TEXT_PRIMARY)
	theme.set_color("font_disabled_color", "CheckButton", TEXT_DISABLED)
	theme.set_font_size("font_size", "CheckButton", 16)
	theme.set_icon("checked", "CheckButton", _make_switch_icon(true, 1.0))
	theme.set_icon("unchecked", "CheckButton", _make_switch_icon(false, 1.0))
	theme.set_icon("checked_disabled", "CheckButton", _make_switch_icon(true, 0.4))
	theme.set_icon("unchecked_disabled", "CheckButton", _make_switch_icon(false, 0.4))


## Slide switch: a slot with a cream cap, green when on.
static func _make_switch_icon(is_on: bool, opacity: float) -> ImageTexture:
	var slot: Color = SUCCESS if is_on else INSET
	var knob_x: int = 18 if is_on else 2
	return _render_glyph(
		(
			'<svg xmlns="http://www.w3.org/2000/svg" width="36" height="20" opacity="%.1f">'
			+ '<rect x="0.5" y="1.5" width="35" height="17" rx="7" fill="#%s" stroke="#%s"/>'
			+ '<rect x="%d" y="2" width="16" height="17" rx="5" fill="#%s"/>'
			+ '<rect x="%d" y="2" width="16" height="14" rx="5" fill="#%s"/></svg>'
		) % [
			opacity, slot.to_html(false), (slot.darkened(0.3) if is_on else BORDER).to_html(false),
			knob_x, BORDER.darkened(0.15).to_html(false), knob_x, SURFACE.to_html(false),
		]
	)


static func _style_option_button(theme: Theme) -> void:
	var boxes: Dictionary = _button_boxes(14, 6)
	for state: String in boxes:
		theme.set_stylebox(state, "OptionButton", boxes[state])
	_set_button_font_colors(theme, "OptionButton")
	_set_icon_colors(theme, "OptionButton")
	theme.set_icon("arrow", "OptionButton", _make_glyph(12, 12, '<path d="M2 4.5 L6 8.5 L10 4.5"/>', TEXT_MUTED))
	theme.set_font_size("font_size", "OptionButton", 16)


## Small line drawing for the parts of controls that have no icon color of their own.
static func _make_glyph(width_px: int, height_px: int, shapes: String, color: Color) -> ImageTexture:
	return _render_glyph(
		(
			'<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d"><g fill="none" stroke="#%s" stroke-width="1.8"'
			+ ' stroke-linecap="round" stroke-linejoin="round">%s</g></svg>'
		) % [width_px, height_px, color.to_html(false), shapes]
	)


static func _style_popup_menu(theme: Theme) -> void:
	theme.set_stylebox("panel", "PopupMenu", _make_box(PANEL_BG, BORDER, 1, 6, 6))
	theme.set_stylebox("hover", "PopupMenu", _make_box(SURFACE_ACTIVE, ACCENT, 0, 8, 6, 6))
	theme.set_color("font_color", "PopupMenu", TEXT_PRIMARY)
	theme.set_color("font_hover_color", "PopupMenu", TEXT_PRIMARY)
	theme.set_color("font_disabled_color", "PopupMenu", TEXT_DISABLED)
	theme.set_color("font_separator_color", "PopupMenu", TEXT_MUTED)
	theme.set_color("font_accelerator_color", "PopupMenu", TEXT_MUTED)
	theme.set_font_size("font_size", "PopupMenu", 16)
	for state: String in ["", "_disabled"]:
		var ink: Color = TEXT_DISABLED if state == "_disabled" else TEXT_PRIMARY
		theme.set_icon("radio_checked" + state, "PopupMenu", _make_glyph(14, 14, '<circle cx="7" cy="7" r="5"/><circle cx="7" cy="7" r="1.6"/>', ink))
		theme.set_icon("radio_unchecked" + state, "PopupMenu", _make_glyph(14, 14, '<circle cx="7" cy="7" r="5"/>', Color(ink).lightened(0.35)))
		theme.set_icon("checked" + state, "PopupMenu", _make_glyph(14, 14, '<path d="M2.5 7.5 L6 11 L11.5 3.5"/>', ink))
		theme.set_icon("unchecked" + state, "PopupMenu", _make_glyph(14, 14, '<rect x="2" y="2" width="10" height="10" rx="2"/>', Color(ink).lightened(0.35)))


static func _style_hslider(theme: Theme) -> void:
	var track: StyleBoxFlat = _make_box(INSET, BORDER, 1, 0, 4, 4)
	theme.set_stylebox("slider", "HSlider", track)
	theme.set_stylebox("grabber_area", "HSlider", _make_box(ACCENT, ACCENT, 0, 0, 4, 4))
	theme.set_stylebox("grabber_area_highlight", "HSlider", _make_box(ACCENT.lightened(0.12), ACCENT, 0, 0, 4, 4))
	theme.set_icon("grabber", "HSlider", _make_grabber_icon(SURFACE, BORDER.darkened(0.2)))
	theme.set_icon("grabber_highlight", "HSlider", _make_grabber_icon(Color.WHITE, ACCENT))
	theme.set_icon("grabber_disabled", "HSlider", _make_grabber_icon(SURFACE_DISABLED, BORDER_DISABLED))


## Fader cap with a line in the middle.
static func _make_grabber_icon(face: Color, front: Color) -> ImageTexture:
	return _render_glyph(
		(
			'<svg xmlns="http://www.w3.org/2000/svg" width="14" height="20"><rect width="14" height="20" rx="4" fill="#%s"/>'
			+ '<rect x="1" y="1" width="12" height="15.5" rx="3" fill="#%s"/><rect x="6.2" y="4" width="1.6" height="9" fill="#%s"/></svg>'
		) % [front.to_html(false), face.to_html(false), front.to_html(false)]
	)


static func _style_separators(theme: Theme) -> void:
	var sep := StyleBoxLine.new()
	sep.color = Color(BORDER, 0.7)
	sep.thickness = 1
	theme.set_stylebox("separator", "HSeparator", sep)
	var vertical: StyleBoxLine = sep.duplicate() as StyleBoxLine
	vertical.vertical = true
	theme.set_stylebox("separator", "VSeparator", vertical)


static func _style_tooltip(theme: Theme) -> void:
	theme.set_stylebox("panel", "TooltipPanel", _make_box(SURFACE, BORDER, 1, 10, 6))
	theme.set_color("font_color", "TooltipLabel", TEXT_PRIMARY)
	theme.set_color("font_shadow_color", "TooltipLabel", Color(TEXT_PRIMARY, 0.0))
	theme.set_font_size("font_size", "TooltipLabel", 13)


static func _style_line_edit(theme: Theme) -> void:
	theme.set_stylebox("normal", "LineEdit", make_field_box(false, 10, 7))
	theme.set_stylebox("focus", "LineEdit", make_field_box(true, 10, 7))
	theme.set_stylebox("read_only", "LineEdit", _make_box(SURFACE_DISABLED, BORDER_DISABLED, 1, 10, 7))
	theme.set_color("font_color", "LineEdit", TEXT_PRIMARY)
	theme.set_color("font_uneditable_color", "LineEdit", TEXT_DISABLED)
	theme.set_color("font_selected_color", "LineEdit", TEXT_PRIMARY)
	theme.set_color("font_placeholder_color", "LineEdit", TEXT_MUTED)
	theme.set_color("caret_color", "LineEdit", ACCENT_TEXT)
	theme.set_color("selection_color", "LineEdit", Color(ACCENT, 0.35))
	theme.set_color("clear_button_color", "LineEdit", TEXT_MUTED)
	theme.set_color("clear_button_color_pressed", "LineEdit", ACCENT_TEXT)
	theme.set_font_size("font_size", "LineEdit", 15)


static func _style_spin_box(theme: Theme) -> void:
	var paths: Dictionary = {"up": '<path d="M3.5 7.5 L7 4 L10.5 7.5"/>', "down": '<path d="M3.5 4 L7 7.5 L10.5 4"/>'}
	var inks: Dictionary = {"": TEXT_MUTED, "_hover": TEXT_PRIMARY, "_pressed": ACCENT_TEXT, "_disabled": BORDER}
	for arrow: String in paths:
		for state: String in inks:
			theme.set_icon(arrow + state, "SpinBox", _make_glyph(14, 11, paths[arrow], inks[state]))
			theme.set_color(arrow + state + "_icon_modulate", "SpinBox", Color.WHITE)
		theme.set_stylebox(arrow + "_background_hovered", "SpinBox", _make_box(SURFACE_HOVER, BORDER, 0, 0, 0, 4))
		theme.set_stylebox(arrow + "_background_pressed", "SpinBox", _make_box(SURFACE_ACTIVE, BORDER, 0, 0, 0, 4))


## Light text on a dark inset, where colors of code can be told apart best.
static func _style_code_edit(theme: Theme) -> void:
	theme.set_stylebox("normal", "CodeEdit", make_screen_box(6, 6))
	theme.set_stylebox("focus", "CodeEdit", _make_box(SCREEN_BG, ACCENT, 1, 6, 6))
	theme.set_color("font_color", "CodeEdit", SCREEN_TEXT)
	theme.set_color("font_readonly_color", "CodeEdit", Color(SCREEN_TEXT, 0.8))
	theme.set_color("font_placeholder_color", "CodeEdit", SCREEN_MUTED)
	theme.set_color("caret_color", "CodeEdit", ACCENT)
	theme.set_color("selection_color", "CodeEdit", Color(ACCENT, 0.35))
	theme.set_color("current_line_color", "CodeEdit", Color(1.0, 1.0, 1.0, 0.045))
	theme.set_color("line_number_color", "CodeEdit", SCREEN_MUTED)
	theme.set_font("font", "CodeEdit", build_monospace_font())
	theme.set_font_size("font_size", "CodeEdit", 15)


static func _style_rich_text_label(theme: Theme) -> void:
	theme.set_font("normal_font", "RichTextLabel", build_ui_font())
	theme.set_font("bold_font", "RichTextLabel", build_bold_font())
	theme.set_font("mono_font", "RichTextLabel", build_monospace_font())


## The arrows of a tab bar that is too narrow for its tabs.
static func _style_tab_bar(theme: Theme) -> void:
	for highlight: String in ["", "_highlight"]:
		var ink: Color = TEXT_MUTED if highlight.is_empty() else ACCENT_TEXT
		theme.set_icon("decrement" + highlight, "TabBar", _make_glyph(14, 14, '<path d="M9 2.5 L4.5 7 L9 11.5"/>', ink))
		theme.set_icon("increment" + highlight, "TabBar", _make_glyph(14, 14, '<path d="M5 2.5 L9.5 7 L5 11.5"/>', ink))


## A .ttf / .otf from assets/fonts/ if there is one, else installed system fonts.
static func build_ui_font() -> Font:
	return _load_font(false, UI_FONT_NAMES)


static func build_monospace_font() -> Font:
	return _load_font(true, MONO_FONT_NAMES)


## Medium cut of the UI font (static weight file when bundled, else variable/system fallback).
static func build_medium_font() -> Font:
	return _load_weighted_ui_font(["medium", "regular"], MEDIUM_WEIGHT)


## Semibold cut of the UI font for panel titles and active headings.
static func build_title_font() -> Font:
	return _load_weighted_ui_font(["semibold", "bold", "medium"], SEMIBOLD_WEIGHT)


## Bold cut of the UI font for prominent headings and RichTextLabel bold spans.
static func build_bold_font() -> Font:
	return _load_weighted_ui_font(["bold", "semibold"], BOLD_WEIGHT)


## Path of the bundled font for one role, "" when assets/fonts/ has none.
## When `preferred_weight` is non-empty (e.g. "semibold", "bold", "medium", "regular"),
## only a matching static weight file is returned (or "" if absent).
static func find_font_file(monospace: bool, dir_path: String = FONT_DIR, preferred_weight: String = "") -> String:
	if not DirAccess.dir_exists_absolute(dir_path):
		return ""
	var file_name: String = pick_font_file(ResourceLoader.list_directory(dir_path), monospace, preferred_weight)
	return "" if file_name.is_empty() else dir_path.path_join(file_name)


## A file is monospace when its name says so ("Mono", "Code", "Consol").
## Italic/oblique files are skipped. For default UI text (`preferred_weight == ""`),
## "Regular" wins over variable fonts and plain upright files, never picking "Bold" for body text.
static func pick_font_file(
	file_names: PackedStringArray, monospace: bool, preferred_weight: String = ""
) -> String:
	var matches: PackedStringArray = []
	for file_name: String in file_names:
		if not file_name.get_extension().to_lower() in ["ttf", "otf"]:
			continue
		var lower: String = file_name.to_lower()
		var is_mono: bool = lower.contains("mono") or lower.contains("code") or lower.contains("consol")
		if is_mono != monospace or lower.contains("italic") or lower.contains("oblique"):
			continue
		matches.append(file_name)
	matches.sort()
	if matches.is_empty():
		return ""
	var wanted: String = preferred_weight.strip_edges().to_lower()
	if not wanted.is_empty():
		for file_name: String in matches:
			if _matches_weight_token(file_name, wanted):
				return file_name
		return ""
	for file_name: String in matches:
		if _matches_weight_token(file_name, "regular"):
			return file_name
	for file_name: String in matches:
		if file_name.to_lower().contains("variable"):
			return file_name
	for file_name: String in matches:
		if not _has_any_weight_token(file_name):
			return file_name
	for file_name: String in matches:
		if _matches_weight_token(file_name, "medium"):
			return file_name
	return matches[0]


static func _font_name_tokens(file_name: String) -> PackedStringArray:
	var stem: String = file_name.get_basename().to_lower().replace("_", "-").replace(" ", "-")
	return stem.split("-", false)


static func _matches_weight_token(file_name: String, weight_key: String) -> bool:
	var tokens: PackedStringArray = _font_name_tokens(file_name)
	for token: String in tokens:
		if token == weight_key:
			return true
		if weight_key == "semibold" and token == "demibold":
			return true
	return false


static func _has_any_weight_token(file_name: String) -> bool:
	var tokens: PackedStringArray = _font_name_tokens(file_name)
	for token: String in tokens:
		if token in _WEIGHT_TOKENS:
			return true
	return false


static func _load_font(monospace: bool, system_names: Array[String]) -> Font:
	var path: String = find_font_file(monospace)
	if not path.is_empty():
		var bundled: Font = load(path) as Font
		if bundled != null:
			return bundled
	var font := SystemFont.new()
	font.font_names = PackedStringArray(system_names)
	return font


static func _load_weighted_ui_font(
	preferred_weights: Array[String], fallback_weight: int, dir_path: String = FONT_DIR
) -> Font:
	for weight_key: String in preferred_weights:
		var path: String = find_font_file(false, dir_path, weight_key)
		if not path.is_empty():
			var bundled: Font = load(path) as Font
			if bundled != null:
				return bundled
	var base: Font = build_ui_font()
	if base is SystemFont:
		var sys := SystemFont.new()
		sys.font_names = (base as SystemFont).font_names
		sys.font_weight = fallback_weight
		return sys
	var variation := FontVariation.new()
	variation.base_font = base
	variation.variation_opentype = {
		TextServerManager.get_primary_interface().name_to_tag("wght"): fallback_weight
	}
	return variation


static func _style_scrollbars(theme: Theme) -> void:
	for type_name: String in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", type_name, _make_box(Color(INSET, 0.7), BORDER, 0, 4, 4, 4))
		theme.set_stylebox("grabber", type_name, _make_box(BORDER, BORDER, 0, 0, 0, 4))
		theme.set_stylebox("grabber_highlight", type_name, _make_box(BORDER.darkened(0.2), BORDER, 0, 0, 0, 4))
		theme.set_stylebox("grabber_pressed", type_name, _make_box(ACCENT, ACCENT, 0, 0, 0, 4))
