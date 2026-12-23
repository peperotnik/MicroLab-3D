class_name ThemeBuilder
extends RefCounted
## Shared dark electronics lab UI theme builder.
## UI measurements are in px (screen space), not world mm.

## Corners of every panel, button and field: square to the eye. It is not 0 because Godot smooths
## only boxes with corners, and unsmoothed 1 px borders partly disappear when the window is scaled.
const CORNER_RADIUS_PX: int = 1
## Height of the amber bar under an active toolbar button.
const ACTIVE_BAR_PX: int = 2
## Header bar shared by the docked panels (Components, Inspector, Code and Serial Monitor).
const PANEL_HEADER_HEIGHT_PX: int = 38
const PANEL_PAD_X_PX: int = 12
## Type scale of the docked panels: titles, primary names, then labels, values and metadata.
const PANEL_TITLE_FONT_SIZE: int = 14
const PANEL_NAME_FONT_SIZE: int = 13
const PANEL_LABEL_FONT_SIZE: int = 12
const PANEL_META_FONT_SIZE: int = 11
const SEMIBOLD_WEIGHT: int = 600

## Precision-instrument palette: matte graphite, 1 px borders, warm amber for active states.
const BG_DARK := Color("#101113")
const PANEL_BG := Color("#16181af5")
const SURFACE := Color("#1e2126")
const SURFACE_HOVER := Color("#282c33")
const SURFACE_PRESSED := Color("#141619")
const SURFACE_DISABLED := Color("#191b1e")
const SURFACE_ACTIVE := Color("#33270f")
const BORDER := Color("#353a42")
## Same amber as the app icon.
const ACCENT := Color("#e5a024")
const TEXT_PRIMARY := Color("#e6e8eb")
const TEXT_MUTED := Color("#8b919a")
## Reserved for shorts and warnings.
const DANGER := Color("#ef4444")
const DANGER_BG := Color("#3a1416f5")
const SUCCESS := Color("#4ade80")

const FONT_DIR: String = "res://assets/fonts"
const UI_FONT_NAMES: Array[String] = ["Inter", "Segoe UI", "Arial", "sans-serif"]
const MONO_FONT_NAMES: Array[String] = ["JetBrains Mono", "Cascadia Code", "Consolas", "Courier New", "monospace"]


static func build_dark_theme() -> Theme:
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
	_style_code_edit(theme)
	_style_vscrollbar(theme)
	return theme


static func _make_box(
	bg: Color,
	border: Color,
	border_width: int = 1,
	pad_x: int = 16,
	pad_y: int = 10
) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(CORNER_RADIUS_PX)
	box.content_margin_left = float(pad_x)
	box.content_margin_right = float(pad_x)
	box.content_margin_top = float(pad_y)
	box.content_margin_bottom = float(pad_y)
	return box


static func _button_boxes(pad_x: int, pad_y: int) -> Dictionary:
	return {
		"normal": _make_box(SURFACE, BORDER, 1, pad_x, pad_y),
		"hover": _make_box(SURFACE_HOVER, ACCENT, 1, pad_x, pad_y),
		"pressed": _make_box(SURFACE_ACTIVE, ACCENT, 1, pad_x, pad_y),
		"focus": _make_box(SURFACE_HOVER, ACCENT, 2, pad_x, pad_y),
		"disabled": _make_box(SURFACE_DISABLED, BORDER.darkened(0.3), 1, pad_x, pad_y),
	}


## Gives one button the standard look with tighter padding and a smaller font (dense toolbars).
static func apply_compact_button(button: Button, pad_x: int, pad_y: int, font_size: int) -> void:
	var boxes: Dictionary = _button_boxes(pad_x, pad_y)
	for state: String in boxes:
		button.add_theme_stylebox_override(state, boxes[state])
	button.add_theme_font_size_override("font_size", font_size)


## Flat toolbar button: no box while idle, a plain highlight on hover, and an amber bar with an amber
## icon while active.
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
	var box: StyleBoxFlat = _make_box(fill, bar, 0, pad_x, pad_y)
	box.border_width_left = bar_px
	return box


## Frame of a docked panel. It has no padding, so that header bars and hairlines reach its border.
static func make_panel_frame() -> StyleBoxFlat:
	return _make_box(PANEL_BG, BORDER, 1, 1, 1)


## 1 px line between two parts of a panel.
static func make_hairline(vertical: bool = false) -> Separator:
	var line: Separator = VSeparator.new() if vertical else HSeparator.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 1)
	return line


## Adds the standard header bar (title on the left, 1 px line below) and returns its row for more controls.
static func add_panel_header(
	parent: Control, row_name: String, title_name: String, title_text: String
) -> HBoxContainer:
	var bar := PanelContainer.new()
	bar.name = row_name + "Bar"
	bar.custom_minimum_size = Vector2(0.0, PANEL_HEADER_HEIGHT_PX)
	var box: StyleBoxFlat = _make_box(SURFACE, BORDER, 0, PANEL_PAD_X_PX, 0)
	box.content_margin_right = 6.0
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


## Small button for a panel header, such as the collapse arrow.
static func apply_header_button(button: Button) -> void:
	apply_compact_button(button, 8, 2, PANEL_LABEL_FONT_SIZE)
	button.custom_minimum_size = Vector2(28.0, 26.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER


## Menu entry: left-aligned text without a box. Hover and keyboard focus show an amber bar on the left.
static func apply_menu_button(button: Button, font_size: int, pad_x: int) -> void:
	var idle: StyleBoxFlat = _make_box(Color(SURFACE, 0.0), ACCENT, 0, pad_x, 8)
	var marked: StyleBoxFlat = _make_box(Color(SURFACE_HOVER, 0.55), ACCENT, 0, pad_x, 8)
	marked.border_width_left = 3
	for state: String in ["normal", "disabled"]:
		button.add_theme_stylebox_override(state, idle)
	for state: String in ["hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, marked)
	for color_name: String in ["font_hover_color", "font_focus_color"]:
		button.add_theme_color_override(color_name, ACCENT)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_font_size_override("font_size", font_size)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT


static func _style_button(theme: Theme) -> void:
	var boxes: Dictionary = _button_boxes(18, 11)
	for state: String in boxes:
		theme.set_stylebox(state, "Button", boxes[state])

	theme.set_color("font_color", "Button", TEXT_PRIMARY)
	theme.set_color("font_hover_color", "Button", TEXT_PRIMARY)
	theme.set_color("font_pressed_color", "Button", ACCENT)
	theme.set_color("font_focus_color", "Button", TEXT_PRIMARY)
	theme.set_color("font_hover_pressed_color", "Button", ACCENT)
	theme.set_color("font_disabled_color", "Button", TEXT_MUTED)
	theme.set_font_size("font_size", "Button", 18)
	_set_icon_colors(theme, "Button")
	theme.set_constant("h_separation", "Button", 5)


## Icons are drawn white (IconFactory), so these colors are the icon colors.
static func _set_icon_colors(theme: Theme, type_name: String) -> void:
	theme.set_color("icon_normal_color", type_name, TEXT_PRIMARY)
	theme.set_color("icon_hover_color", type_name, Color.WHITE)
	theme.set_color("icon_pressed_color", type_name, ACCENT)
	theme.set_color("icon_hover_pressed_color", type_name, ACCENT.lightened(0.2))
	theme.set_color("icon_focus_color", type_name, TEXT_PRIMARY)
	theme.set_color("icon_disabled_color", type_name, Color(TEXT_MUTED, 0.45))


static func _style_panel_container(theme: Theme) -> void:
	var panel := _make_box(PANEL_BG, BORDER, 1, 28, 24)
	theme.set_stylebox("panel", "PanelContainer", panel)


static func _style_label(theme: Theme) -> void:
	theme.set_color("font_color", "Label", TEXT_PRIMARY)
	theme.set_font_size("font_size", "Label", 16)


static func _style_check_button(theme: Theme) -> void:
	var transparent := Color(0.0, 0.0, 0.0, 0.0)
	theme.set_stylebox("normal", "CheckButton", _make_box(transparent, transparent, 0, 8, 6))
	theme.set_stylebox("hover", "CheckButton", _make_box(SURFACE_HOVER, BORDER, 1, 8, 6))
	theme.set_stylebox("pressed", "CheckButton", _make_box(transparent, transparent, 0, 8, 6))
	theme.set_stylebox("hover_pressed", "CheckButton", _make_box(SURFACE_HOVER, BORDER, 1, 8, 6))
	theme.set_stylebox("focus", "CheckButton", _make_box(transparent, ACCENT, 1, 8, 6))
	theme.set_stylebox("disabled", "CheckButton", _make_box(transparent, transparent, 0, 8, 6))

	theme.set_color("font_color", "CheckButton", TEXT_PRIMARY)
	theme.set_color("font_hover_color", "CheckButton", TEXT_PRIMARY)
	theme.set_color("font_pressed_color", "CheckButton", ACCENT)
	theme.set_color("font_hover_pressed_color", "CheckButton", ACCENT)
	theme.set_color("font_focus_color", "CheckButton", TEXT_PRIMARY)
	theme.set_color("font_disabled_color", "CheckButton", TEXT_MUTED)
	theme.set_font_size("font_size", "CheckButton", 16)
	# Square switches instead of the default round ones
	theme.set_icon("checked", "CheckButton", _make_switch_icon(true, 1.0))
	theme.set_icon("unchecked", "CheckButton", _make_switch_icon(false, 1.0))
	theme.set_icon("checked_disabled", "CheckButton", _make_switch_icon(true, 0.4))
	theme.set_icon("unchecked_disabled", "CheckButton", _make_switch_icon(false, 0.4))


static func _make_switch_icon(is_on: bool, opacity: float) -> ImageTexture:
	return IconFactory.render_svg(
		(
			'<svg xmlns="http://www.w3.org/2000/svg" width="34" height="18" opacity="%.1f">'
			+ '<rect x="0.5" y="0.5" width="33" height="17" fill="#%s" stroke="#%s"/>'
			+ '<rect x="%d" y="3" width="12" height="12" fill="#%s"/></svg>'
		) % [
			opacity,
			(SURFACE_ACTIVE if is_on else SURFACE_PRESSED).to_html(false),
			(ACCENT if is_on else BORDER).to_html(false),
			19 if is_on else 3,
			(ACCENT if is_on else TEXT_MUTED).to_html(false),
		]
	)


static func _style_option_button(theme: Theme) -> void:
	theme.set_stylebox("normal", "OptionButton", _make_box(SURFACE, BORDER, 1, 14, 8))
	theme.set_stylebox("hover", "OptionButton", _make_box(SURFACE_HOVER, ACCENT, 1, 14, 8))
	theme.set_stylebox("pressed", "OptionButton", _make_box(SURFACE_PRESSED, ACCENT, 1, 14, 8))
	theme.set_stylebox("focus", "OptionButton", _make_box(SURFACE_HOVER, ACCENT, 2, 14, 8))
	theme.set_stylebox("disabled", "OptionButton", _make_box(SURFACE_DISABLED, BORDER.darkened(0.3), 1, 14, 8))

	theme.set_color("font_color", "OptionButton", TEXT_PRIMARY)
	theme.set_color("font_hover_color", "OptionButton", TEXT_PRIMARY)
	theme.set_color("font_pressed_color", "OptionButton", ACCENT)
	theme.set_color("font_focus_color", "OptionButton", TEXT_PRIMARY)
	theme.set_color("font_disabled_color", "OptionButton", TEXT_MUTED)
	_set_icon_colors(theme, "OptionButton")
	theme.set_font_size("font_size", "OptionButton", 16)


static func _style_popup_menu(theme: Theme) -> void:
	theme.set_stylebox("panel", "PopupMenu", _make_box(PANEL_BG, BORDER, 1, 6, 6))
	theme.set_stylebox("hover", "PopupMenu", _make_box(SURFACE_HOVER, ACCENT, 1, 8, 6))
	theme.set_color("font_color", "PopupMenu", TEXT_PRIMARY)
	theme.set_color("font_hover_color", "PopupMenu", TEXT_PRIMARY)
	theme.set_color("font_disabled_color", "PopupMenu", TEXT_MUTED)
	theme.set_font_size("font_size", "PopupMenu", 16)


static func _style_hslider(theme: Theme) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = SURFACE
	track.border_color = BORDER
	track.set_border_width_all(1)
	track.set_corner_radius_all(CORNER_RADIUS_PX)
	track.content_margin_top = 4.0
	track.content_margin_bottom = 4.0

	var fill := StyleBoxFlat.new()
	fill.bg_color = ACCENT
	fill.set_corner_radius_all(CORNER_RADIUS_PX)
	fill.content_margin_top = 4.0
	fill.content_margin_bottom = 4.0

	var fill_hover := StyleBoxFlat.new()
	fill_hover.bg_color = ACCENT.lightened(0.15)
	fill_hover.set_corner_radius_all(CORNER_RADIUS_PX)
	fill_hover.content_margin_top = 4.0
	fill_hover.content_margin_bottom = 4.0

	theme.set_stylebox("slider", "HSlider", track)
	theme.set_stylebox("grabber_area", "HSlider", fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", fill_hover)
	theme.set_icon("grabber", "HSlider", _make_grabber_icon(TEXT_PRIMARY))
	theme.set_icon("grabber_highlight", "HSlider", _make_grabber_icon(Color.WHITE))
	theme.set_icon("grabber_disabled", "HSlider", _make_grabber_icon(TEXT_MUTED))


static func _make_grabber_icon(color: Color) -> ImageTexture:
	return IconFactory.render_svg(
		'<svg xmlns="http://www.w3.org/2000/svg" width="8" height="18"><rect width="8" height="18" fill="#%s"/></svg>'
		% color.to_html(false)
	)


static func _style_separators(theme: Theme) -> void:
	var sep := StyleBoxLine.new()
	sep.color = BORDER
	sep.thickness = 1
	theme.set_stylebox("separator", "HSeparator", sep)
	var vertical: StyleBoxLine = sep.duplicate() as StyleBoxLine
	vertical.vertical = true
	theme.set_stylebox("separator", "VSeparator", vertical)


static func _style_tooltip(theme: Theme) -> void:
	theme.set_stylebox("panel", "TooltipPanel", _make_box(BG_DARK, BORDER, 1, 8, 5))
	theme.set_color("font_color", "TooltipLabel", TEXT_PRIMARY)
	theme.set_font_size("font_size", "TooltipLabel", 13)


static func _style_line_edit(theme: Theme) -> void:
	theme.set_stylebox("normal", "LineEdit", _make_box(BG_DARK, BORDER, 1, 10, 7))
	theme.set_stylebox("focus", "LineEdit", _make_box(BG_DARK, ACCENT, 2, 10, 7))
	theme.set_stylebox("read_only", "LineEdit", _make_box(SURFACE_DISABLED, BORDER.darkened(0.3), 1, 10, 7))
	theme.set_color("font_color", "LineEdit", TEXT_PRIMARY)
	theme.set_color("font_placeholder_color", "LineEdit", TEXT_MUTED)
	theme.set_color("caret_color", "LineEdit", ACCENT)
	theme.set_color("selection_color", "LineEdit", Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.35))
	theme.set_font_size("font_size", "LineEdit", 15)


static func _style_code_edit(theme: Theme) -> void:
	theme.set_stylebox("normal", "CodeEdit", _make_box(BG_DARK, BORDER, 1, 6, 6))
	theme.set_stylebox("focus", "CodeEdit", _make_box(BG_DARK, ACCENT, 1, 6, 6))
	theme.set_color("font_color", "CodeEdit", TEXT_PRIMARY)
	theme.set_color("font_placeholder_color", "CodeEdit", TEXT_MUTED)
	theme.set_color("caret_color", "CodeEdit", ACCENT)
	theme.set_color("selection_color", "CodeEdit", Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.35))
	theme.set_color("current_line_color", "CodeEdit", Color(1.0, 1.0, 1.0, 0.045))
	theme.set_color("line_number_color", "CodeEdit", TEXT_MUTED)
	theme.set_font("font", "CodeEdit", build_monospace_font())
	theme.set_font_size("font_size", "CodeEdit", 15)


## A .ttf / .otf from assets/fonts/ if there is one, else installed system fonts.
static func build_ui_font() -> Font:
	return _load_font(false, UI_FONT_NAMES)


static func build_monospace_font() -> Font:
	return _load_font(true, MONO_FONT_NAMES)


## Semibold cut of the UI font for panel titles.
static func build_title_font() -> Font:
	var font := FontVariation.new()
	font.base_font = build_ui_font()
	font.variation_opentype = {
		TextServerManager.get_primary_interface().name_to_tag("wght"): SEMIBOLD_WEIGHT
	}
	return font


## Path of the bundled font for one role, "" when assets/fonts/ has none.
static func find_font_file(monospace: bool, dir_path: String = FONT_DIR) -> String:
	if not DirAccess.dir_exists_absolute(dir_path):
		return ""
	var file_name: String = pick_font_file(ResourceLoader.list_directory(dir_path), monospace)
	return "" if file_name.is_empty() else dir_path.path_join(file_name)


## A file is monospace when its name says so ("Mono", "Code", "Consol"); among several, "Regular" wins.
## Italic files are skipped: they sort before the upright ones of the same family.
static func pick_font_file(file_names: PackedStringArray, monospace: bool) -> String:
	var matches: PackedStringArray = []
	for file_name: String in file_names:
		if not file_name.get_extension().to_lower() in ["ttf", "otf"]:
			continue
		var lower: String = file_name.to_lower()
		var is_mono: bool = lower.contains("mono") or lower.contains("code") or lower.contains("consol")
		if is_mono != monospace or lower.contains("italic"):
			continue
		if lower.contains("regular"):
			return file_name
		matches.append(file_name)
	matches.sort()
	return "" if matches.is_empty() else matches[0]


static func _load_font(monospace: bool, system_names: Array[String]) -> Font:
	var path: String = find_font_file(monospace)
	if not path.is_empty():
		var bundled: Font = load(path) as Font
		if bundled != null:
			return bundled
	var font := SystemFont.new()
	font.font_names = PackedStringArray(system_names)
	return font


static func _style_vscrollbar(theme: Theme) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(BG_DARK, 0.7)
	track.set_corner_radius_all(CORNER_RADIUS_PX)
	track.content_margin_left = 4.0
	track.content_margin_right = 4.0

	var grabber := StyleBoxFlat.new()
	grabber.bg_color = BORDER
	grabber.set_corner_radius_all(CORNER_RADIUS_PX)

	var grabber_hi := StyleBoxFlat.new()
	grabber_hi.bg_color = ACCENT.darkened(0.15)
	grabber_hi.set_corner_radius_all(CORNER_RADIUS_PX)

	theme.set_stylebox("scroll", "VScrollBar", track)
	theme.set_stylebox("grabber", "VScrollBar", grabber)
	theme.set_stylebox("grabber_highlight", "VScrollBar", grabber_hi)
	theme.set_stylebox("grabber_pressed", "VScrollBar", grabber_hi)
