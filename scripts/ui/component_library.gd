class_name ComponentLibrary
extends Control
## Collapsible dark-themed left panel displaying searchable/filterable electronic components.
## Clicking (or dragging out) a component requests Placement Mode on the workbench.

signal component_selected_for_placement(component_id: String)
signal component_drag_started(component_id: String)
signal collapsed_changed(is_collapsed: bool)

const PANEL_WIDTH_PX: float = 312.0
const TOP_OFFSET_PX: float = 56.0
const BOTTOM_OFFSET_PX: float = 48.0
const LEFT_MARGIN_PX: float = 16.0
const DRAG_START_DISTANCE_PX: float = 8.0
const ROW_HEIGHT_PX: float = 42.0
const ROW_ACTIVE_BAR_PX: int = 3

## Color bar on the left of each row, by category. None is amber, which marks the active row.
const CATEGORY_COLORS: Dictionary = {
	"Boards": Color("#4f8fc0"),
	"Breadboards": Color("#a3a69c"),
	"Displays": Color("#8d7cc4"),
	"Sensors": Color("#4fa58c"),
	"Passives": Color("#b9707a"),
}

var _registry: ComponentRegistry
var _is_collapsed: bool = false
var _active_placement_id: String = ""
var _placement_locked: bool = false

var _panel: PanelContainer
var _reopen_button: Button
var _collapse_button: Button
var _search_input: LineEdit
var _category_filter: OptionButton
var _count_label: Label
var _list_container: VBoxContainer
var _item_buttons: Dictionary = {}

## Drag-from-library state
var _pressed_item_id: String = ""
var _press_screen_pos: Vector2 = Vector2.ZERO
var _drag_triggered: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	offset_left = LEFT_MARGIN_PX
	offset_top = TOP_OFFSET_PX
	offset_right = LEFT_MARGIN_PX + PANEL_WIDTH_PX
	offset_bottom = -BOTTOM_OFFSET_PX
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	if _registry != null:
		_refresh_list()


static func get_category_color(category: String) -> Color:
	return CATEGORY_COLORS.get(category, ThemeBuilder.TEXT_MUTED) as Color


func set_registry(registry: ComponentRegistry) -> void:
	_registry = registry
	if _list_container != null:
		_refresh_list()


func is_collapsed() -> bool:
	return _is_collapsed


func set_collapsed(collapsed: bool) -> void:
	_is_collapsed = collapsed
	if _panel != null:
		_panel.visible = not _is_collapsed
	if _reopen_button != null:
		_reopen_button.visible = _is_collapsed
	collapsed_changed.emit(_is_collapsed)


func toggle_collapsed() -> void:
	set_collapsed(not _is_collapsed)


func set_active_placement_id(component_id: String) -> void:
	_active_placement_id = component_id
	_update_item_highlights()


func is_placement_locked() -> bool:
	return _placement_locked


func set_placement_locked(locked: bool) -> void:
	_placement_locked = locked
	if locked:
		_pressed_item_id = ""
		_drag_triggered = false
	for btn_var: Variant in _item_buttons.values():
		var btn: Button = btn_var as Button
		if btn != null:
			btn.disabled = locked


func get_visible_component_ids() -> PackedStringArray:
	var ids: PackedStringArray = []
	for key: Variant in _item_buttons.keys():
		ids.append(String(key))
	return ids


func set_search_text(query: String) -> void:
	if _search_input != null:
		_search_input.text = query
	_refresh_list()


func set_category_filter(category_name: String) -> void:
	if _category_filter == null:
		return
	for i: int in range(_category_filter.item_count):
		if _category_filter.get_item_text(i) == category_name:
			_category_filter.select(i)
			_refresh_list()
			return


func get_selected_category() -> String:
	if _category_filter == null or _category_filter.selected < 0:
		return "All"
	return _category_filter.get_item_text(_category_filter.selected)


func _build_ui() -> void:
	# Compact reopen button shown when panel is collapsed
	_reopen_button = Button.new()
	_reopen_button.name = "ExpandLibraryButton"
	_reopen_button.text = "Components »"
	_reopen_button.tooltip_text = "Expand Component Library"
	_reopen_button.focus_mode = Control.FOCUS_NONE
	_reopen_button.position = Vector2.ZERO
	_reopen_button.custom_minimum_size = Vector2(142.0, 38.0)
	_reopen_button.visible = false
	_reopen_button.pressed.connect(func() -> void: set_collapsed(false))
	add_child(_reopen_button)

	# Main collapsible panel
	_panel = PanelContainer.new()
	_panel.name = "LibraryPanel"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", ThemeBuilder.make_panel_frame())
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.name = "LibraryVBox"
	vbox.add_theme_constant_override("separation", 0)
	_panel.add_child(vbox)

	var header: HBoxContainer = ThemeBuilder.add_panel_header(
		vbox, "HeaderRow", "LibraryTitle", "Components"
	)
	(header.get_node("LibraryTitle") as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_count_label = Label.new()
	_count_label.name = "CountLabel"
	_count_label.text = "0"
	_count_label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	_count_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	header.add_child(_count_label)

	_collapse_button = Button.new()
	_collapse_button.name = "CollapseLibraryButton"
	_collapse_button.text = "«"
	_collapse_button.tooltip_text = "Collapse Component Library"
	_collapse_button.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_header_button(_collapse_button)
	_collapse_button.pressed.connect(func() -> void: set_collapsed(true))
	header.add_child(_collapse_button)

	# Search bar and category filter
	var filter_margin := MarginContainer.new()
	filter_margin.name = "FilterMargin"
	for side: String in ["margin_left", "margin_right"]:
		filter_margin.add_theme_constant_override(side, ThemeBuilder.PANEL_PAD_X_PX)
	for side: String in ["margin_top", "margin_bottom"]:
		filter_margin.add_theme_constant_override(side, 8)
	vbox.add_child(filter_margin)
	var filters := VBoxContainer.new()
	filters.name = "Filters"
	filters.add_theme_constant_override("separation", 6)
	filter_margin.add_child(filters)

	_search_input = LineEdit.new()
	_search_input.name = "SearchInput"
	_search_input.placeholder_text = "Search components..."
	_search_input.clear_button_enabled = true
	_search_input.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_NAME_FONT_SIZE)
	_search_input.add_theme_stylebox_override(
		"normal", ThemeBuilder._make_box(ThemeBuilder.BG_DARK, ThemeBuilder.BORDER, 1, 8, 5)
	)
	_search_input.add_theme_stylebox_override(
		"focus", ThemeBuilder._make_box(ThemeBuilder.BG_DARK, ThemeBuilder.ACCENT, 1, 8, 5)
	)
	_search_input.text_changed.connect(func(_new_text: String) -> void: _refresh_list())
	filters.add_child(_search_input)

	var filter_row := HBoxContainer.new()
	filter_row.name = "FilterRow"
	filter_row.add_theme_constant_override("separation", 8)
	filters.add_child(filter_row)

	var cat_label := Label.new()
	cat_label.text = "Category"
	cat_label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	cat_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	filter_row.add_child(cat_label)

	_category_filter = OptionButton.new()
	_category_filter.name = "CategoryFilter"
	_category_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_category_filter.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_compact_button(_category_filter, 8, 4, ThemeBuilder.PANEL_NAME_FONT_SIZE)
	_category_filter.add_item("All")
	for cat: String in ComponentData.VALID_CATEGORIES:
		_category_filter.add_item(cat)
	_category_filter.select(0)
	_category_filter.item_selected.connect(func(_idx: int) -> void: _refresh_list())
	filter_row.add_child(_category_filter)

	vbox.add_child(ThemeBuilder.make_hairline())

	# Scrollable component list
	var scroll := ScrollContainer.new()
	scroll.name = "ComponentScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_list_container = VBoxContainer.new()
	_list_container.name = "ComponentList"
	_list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_container.add_theme_constant_override("separation", 0)
	scroll.add_child(_list_container)

	vbox.add_child(ThemeBuilder.make_hairline())

	# Subtle footer hint
	var footer_hint := Label.new()
	footer_hint.name = "LibraryFooterHint"
	footer_hint.text = "Click or drag to place"
	footer_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer_hint.custom_minimum_size = Vector2(0.0, 26.0)
	footer_hint.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_META_FONT_SIZE)
	footer_hint.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	vbox.add_child(footer_hint)


func _refresh_list() -> void:
	if _list_container == null:
		return

	for child: Node in _list_container.get_children():
		child.queue_free()
	_item_buttons.clear()

	if _registry == null:
		if _count_label != null:
			_count_label.text = "0"
		return

	var query: String = _search_input.text if _search_input != null else ""
	var category: String = get_selected_category()
	var items: Array[ComponentData] = _registry.filter_components(query, category)

	if _count_label != null:
		_count_label.text = "%d" % items.size()

	if items.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.name = "EmptyStateLabel"
		empty_lbl.text = "No matches"
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty_lbl.custom_minimum_size = Vector2(0.0, ROW_HEIGHT_PX)
		empty_lbl.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_NAME_FONT_SIZE)
		empty_lbl.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
		_list_container.add_child(empty_lbl)
		return

	for data: ComponentData in items:
		var item: Button = _create_component_row(data)
		item.disabled = _placement_locked
		_list_container.add_child(item)
		_item_buttons[data.id] = item

	_update_item_highlights()


func _create_component_row(data: ComponentData) -> Button:
	var btn := Button.new()
	btn.name = "Item_%s" % data.id
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, ROW_HEIGHT_PX)
	btn.tooltip_text = "%s\n%s (%d pins)" % [data.description, data.get_dimensions_text(), data.pins.size()]
	btn.set_meta("component_id", data.id)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", ThemeBuilder.PANEL_PAD_X_PX)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_right", ThemeBuilder.PANEL_PAD_X_PX)
	margin.add_theme_constant_override("margin_bottom", 4)
	btn.add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	var swatch := ColorRect.new()
	swatch.name = "ColorSwatch"
	swatch.color = get_category_color(data.category)
	swatch.custom_minimum_size = Vector2(3.0, 0.0)
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(swatch)

	var text_col := VBoxContainer.new()
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.alignment = BoxContainer.ALIGNMENT_CENTER
	text_col.add_theme_constant_override("separation", 0)
	row.add_child(text_col)

	var name_lbl := Label.new()
	name_lbl.name = "ItemName"
	name_lbl.text = data.name
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_NAME_FONT_SIZE)
	text_col.add_child(name_lbl)

	var meta_lbl := Label.new()
	meta_lbl.name = "ItemMeta"
	meta_lbl.text = "%s · %s" % [data.category, data.get_dimensions_text()]
	meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	meta_lbl.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_META_FONT_SIZE)
	meta_lbl.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	text_col.add_child(meta_lbl)

	var cid: String = data.id
	btn.pressed.connect(func() -> void: _on_item_pressed(cid))
	btn.gui_input.connect(func(ev: InputEvent) -> void: _on_item_gui_input(ev, cid))
	return btn


func _on_item_pressed(component_id: String) -> void:
	if _placement_locked:
		return
	if _drag_triggered:
		_drag_triggered = false
		return
	if _search_input != null and _search_input.has_focus():
		_search_input.release_focus()
	component_selected_for_placement.emit(component_id)


func _on_item_gui_input(event: InputEvent, component_id: String) -> void:
	if _placement_locked:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pressed_item_id = component_id
				_press_screen_pos = mb.global_position
				_drag_triggered = false
			else:
				_pressed_item_id = ""
	elif event is InputEventMouseMotion:
		if _pressed_item_id == component_id and not _drag_triggered:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			if mm.global_position.distance_to(_press_screen_pos) >= DRAG_START_DISTANCE_PX:
				_drag_triggered = true
				_pressed_item_id = ""
				if _search_input != null and _search_input.has_focus():
					_search_input.release_focus()
				component_drag_started.emit(component_id)


## Idle rows have no box, hover adds a light tint, and the active row gets an amber bar and a filled
## background. The active row stays marked under the mouse and while placing is locked.
func _update_item_highlights() -> void:
	var idle: StyleBoxFlat = ThemeBuilder.make_row_box(
		Color(ThemeBuilder.SURFACE_HOVER, 0.0), ThemeBuilder.ACCENT, 0, 0, 0
	)
	var hover: StyleBoxFlat = ThemeBuilder.make_row_box(
		Color(ThemeBuilder.SURFACE_HOVER, 0.6), ThemeBuilder.ACCENT, 0, 0, 0
	)
	var active: StyleBoxFlat = ThemeBuilder.make_row_box(
		ThemeBuilder.SURFACE_ACTIVE, ThemeBuilder.ACCENT, ROW_ACTIVE_BAR_PX, 0, 0
	)

	for cid_var: Variant in _item_buttons.keys():
		var cid: String = String(cid_var)
		var btn: Button = _item_buttons[cid] as Button
		if btn == null:
			continue
		var is_active: bool = (cid == _active_placement_id)
		btn.add_theme_stylebox_override("normal", active if is_active else idle)
		btn.add_theme_stylebox_override("hover", active if is_active else hover)
		btn.add_theme_stylebox_override("pressed", active)
		btn.add_theme_stylebox_override("disabled", active if is_active else idle)
