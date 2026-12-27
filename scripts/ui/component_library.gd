class_name ComponentLibrary
extends Control
## The Parts drawer: a paper card above the dock with every electronic component by category, and a search.
## Clicking (or dragging out) a component requests Placement Mode on the workbench and closes the drawer.

signal component_selected_for_placement(component_id: String)
signal component_drag_started(component_id: String)
signal collapsed_changed(is_collapsed: bool)

const DRAWER_PX := Vector2(640.0, 430.0)
const COLUMNS: int = 2
const DRAG_START_DISTANCE_PX: float = 8.0
const ROW_HEIGHT_PX: float = 62.0
const ROW_ACTIVE_BAR_PX: int = 3
const ALL_CATEGORIES: String = "All"

## Color bar on the left of each row, by category. None is copper, which marks the active row.
const CATEGORY_COLORS: Dictionary = {
	"Boards": Color("#3b74b8"),
	"Breadboards": Color("#9a917f"),
	"Displays": Color("#7a66b8"),
	"Sensors": Color("#2e7d5b"),
	"Passives": Color("#b0505e"),
}

var _registry: ComponentRegistry
## Closed until the Parts tile opens it.
var _is_collapsed: bool = true
var _active_placement_id: String = ""
var _placement_locked: bool = false

var _panel: PanelContainer
var _title_label: Label
var _close_button: Button
var _search_input: LineEdit
## Category name -> Button
var _category_tabs: Dictionary = {}
var _selected_category: String = ALL_CATEGORIES
var _count_label: Label
var _scroll: ScrollContainer
var _list_container: GridContainer
var _item_buttons: Dictionary = {}

## Drag-from-library state
var _pressed_item_id: String = ""
var _press_screen_pos: Vector2 = Vector2.ZERO
var _drag_triggered: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -DRAWER_PX.x * 0.5
	offset_right = DRAWER_PX.x * 0.5
	offset_bottom = -HudLayout.DOCK_SPACE_PX
	offset_top = offset_bottom - DRAWER_PX.y
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	if _registry != null:
		_refresh_list()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _panel != null:
		retranslate()


func retranslate() -> void:
	if _title_label != null:
		_title_label.text = tr("Parts")
	if _search_input != null:
		_search_input.placeholder_text = tr("Search components...")
	if _close_button != null:
		_close_button.tooltip_text = tr("Close (Esc)")
	for category: String in _category_tabs:
		(_category_tabs[category] as Button).text = tr(category)
	_refresh_list()


static func get_category_color(category: String) -> Color:
	return CATEGORY_COLORS.get(category, ThemeBuilder.TEXT_MUTED) as Color


func set_registry(registry: ComponentRegistry) -> void:
	_registry = registry
	if _list_container != null:
		_refresh_list()


## True while the drawer is closed.
func is_collapsed() -> bool:
	return _is_collapsed


func set_collapsed(collapsed: bool) -> void:
	if _is_collapsed == collapsed:
		return
	_is_collapsed = collapsed
	if collapsed and _search_input.has_focus():
		_search_input.release_focus()
	UiSpring.slide_panel(_panel, not collapsed, SIDE_BOTTOM)
	if not collapsed:
		_pop_in_items()
	collapsed_changed.emit(_is_collapsed)


func toggle_collapsed() -> void:
	set_collapsed(not _is_collapsed)


func get_panel() -> PanelContainer:
	return _panel


func get_search_input() -> LineEdit:
	return _search_input


func get_category_tab(category_name: String) -> Button:
	return _category_tabs.get(category_name)


func get_item_button(component_id: String) -> Button:
	return _item_buttons.get(component_id)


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
	if not _category_tabs.has(category_name):
		return
	_selected_category = category_name
	for tab_name: String in _category_tabs:
		(_category_tabs[tab_name] as Button).set_pressed_no_signal(tab_name == category_name)
	_scroll.scroll_vertical = 0
	_refresh_list()


func get_selected_category() -> String:
	return _selected_category


## Only the rows on the screen; the ones below would wait for their turn unseen.
func _pop_in_items() -> void:
	var rows_shown: int = ceili(DRAWER_PX.y / ROW_HEIGHT_PX)
	UiSpring.pop_in_cascade(_item_buttons.values().slice(0, rows_shown * COLUMNS))


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "LibraryPanel"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	# The wheel must scroll the list, never zoom the camera behind it
	_panel.mouse_force_pass_scroll_events = false
	_panel.visible = false
	_panel.add_theme_stylebox_override("panel", ThemeBuilder.make_panel_frame())
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.name = "LibraryVBox"
	vbox.add_theme_constant_override("separation", 0)
	_panel.add_child(vbox)

	var header: HBoxContainer = ThemeBuilder.add_panel_header(vbox, "HeaderRow", "LibraryTitle", tr("Parts"))
	_title_label = header.get_node("LibraryTitle") as Label
	(header.get_parent() as Control).custom_minimum_size.y = 46.0
	_count_label = Label.new()
	_count_label.name = "CountLabel"
	_count_label.text = "0"
	_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count_label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	_count_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	header.add_child(_count_label)

	_search_input = LineEdit.new()
	_search_input.name = "SearchInput"
	_search_input.placeholder_text = tr("Search components...")
	_search_input.clear_button_enabled = true
	_search_input.custom_minimum_size.x = 240.0
	_search_input.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_search_input.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_NAME_FONT_SIZE)
	_search_input.add_theme_stylebox_override("normal", ThemeBuilder.make_field_box(false, 8, 5))
	_search_input.add_theme_stylebox_override("focus", ThemeBuilder.make_field_box(true, 8, 5))
	_search_input.text_changed.connect(func(_new_text: String) -> void: _refresh_list())
	header.add_child(_search_input)

	_close_button = Button.new()
	_close_button.name = "CloseLibraryButton"
	_close_button.icon = IconFactory.make_icon(IconFactory.CLOSE, 11)
	_close_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_close_button.tooltip_text = tr("Close (Esc)")
	_close_button.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_header_button(_close_button)
	_close_button.pressed.connect(func() -> void: set_collapsed(true))
	header.add_child(_close_button)

	var tab_margin := MarginContainer.new()
	tab_margin.name = "CategoryMargin"
	for side: String in ["margin_left", "margin_right"]:
		tab_margin.add_theme_constant_override(side, ThemeBuilder.PANEL_PAD_X_PX)
	for side: String in ["margin_top", "margin_bottom"]:
		tab_margin.add_theme_constant_override(side, 8)
	vbox.add_child(tab_margin)
	var tabs := HBoxContainer.new()
	tabs.name = "CategoryTabs"
	tabs.add_theme_constant_override("separation", 6)
	tab_margin.add_child(tabs)
	var categories: PackedStringArray = [ALL_CATEGORIES]
	categories.append_array(ComponentData.VALID_CATEGORIES)
	for category: String in categories:
		var tab := Button.new()
		tab.name = "%sTab" % category
		tab.text = tr(category)
		tab.toggle_mode = true
		tab.button_pressed = category == ALL_CATEGORIES
		tab.focus_mode = Control.FOCUS_NONE
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ThemeBuilder.apply_compact_button(tab, 8, 4, ThemeBuilder.PANEL_NAME_FONT_SIZE)
		tab.pressed.connect(func() -> void:
			set_category_filter(category)
			_pop_in_items()
		)
		tabs.add_child(tab)
		_category_tabs[category] = tab

	vbox.add_child(ThemeBuilder.make_hairline())

	_scroll = ScrollContainer.new()
	_scroll.name = "ComponentScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var scroll_margin := MarginContainer.new()
	scroll_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_margin.add_theme_constant_override("margin_right", 4)
	# The list ends above the round corners
	scroll_margin.add_theme_constant_override("margin_bottom", 8)
	vbox.add_child(scroll_margin)
	scroll_margin.add_child(_scroll)

	var list_margin := MarginContainer.new()
	list_margin.name = "ListMargin"
	list_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		list_margin.add_theme_constant_override(side, 8)
	_scroll.add_child(list_margin)
	_list_container = GridContainer.new()
	_list_container.name = "ComponentList"
	_list_container.columns = COLUMNS
	_list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_container.add_theme_constant_override("h_separation", 6)
	_list_container.add_theme_constant_override("v_separation", 3)
	list_margin.add_child(_list_container)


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
		empty_lbl.text = tr("No matches")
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
	var btn := PartRowButton.new(data)
	btn.name = "Item_%s" % data.id
	btn.focus_mode = Control.FOCUS_NONE
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, ROW_HEIGHT_PX)
	btn.set_meta("component_id", data.id)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_right", 9)
	margin.add_theme_constant_override("margin_bottom", 4)
	btn.add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	var swatch := ColorRect.new()
	swatch.name = "ColorSwatch"
	swatch.color = get_category_color(data.category)
	swatch.custom_minimum_size = Vector2(4.0, 0.0)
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
	name_lbl.text = tr(data.name)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_NAME_FONT_SIZE)
	text_col.add_child(name_lbl)

	var meta_lbl := Label.new()
	meta_lbl.name = "ItemMeta"
	meta_lbl.text = "%s · %s" % [tr(data.category), data.get_dimensions_text()]
	meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	meta_lbl.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_META_FONT_SIZE)
	meta_lbl.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	text_col.add_child(meta_lbl)

	if not data.get_specs_summary().is_empty():
		var specs_lbl := Label.new()
		specs_lbl.name = "ItemSpecs"
		specs_lbl.text = data.get_specs_summary()
		specs_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		specs_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		specs_lbl.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_META_FONT_SIZE)
		specs_lbl.add_theme_color_override("font_color", ThemeBuilder.ACCENT_TEXT)
		text_col.add_child(specs_lbl)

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
	set_collapsed(true)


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
				set_collapsed(true)


## Idle rows have no box, hover adds a light tint, and the active row gets a copper bar and a filled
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
