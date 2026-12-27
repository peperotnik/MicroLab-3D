class_name StudioShapePanel
extends PanelContainer
## Left panel of the Enclosure Studio: shapes to add, ready-made boxes, what the circuit adds by itself, and the list of all shapes
## in the order in which they are put together. It reads the document and hands every click to the StudioEditor.

const PANEL_WIDTH_PX: float = 312.0
const TREE_MIN_HEIGHT_PX: float = 120.0
const ROW_BUTTON_PX := Vector2(22.0, 22.0)
const ROW_ICON_PX: int = 12
const BADGE_WIDTH_PX: float = 18.0
## [primitive, node name, icon, label, tooltip]
const PRIMITIVES: Array[Array] = [
	[StudioShape.BOX, "AddBoxButton", IconFactory.SHAPE_BOX, "Box", "Add a box"],
	[StudioShape.ROUNDED_BOX, "AddRoundedBoxButton", IconFactory.SHAPE_ROUNDED_BOX, "Rounded Box", "Add a box with round edges"],
	[StudioShape.CYLINDER, "AddCylinderButton", IconFactory.SHAPE_CYLINDER, "Cylinder", "Add a cylinder"],
	[StudioShape.WEDGE, "AddWedgeButton", IconFactory.SHAPE_WEDGE, "Wedge / Slope", "Add a slope: high at the back, flat at the front"],
	[StudioShape.TUBE, "AddTubeButton", IconFactory.SHAPE_TUBE, "Tube", "Add a tube that is open at both ends"],
	[StudioShape.DOME, "AddDomeButton", IconFactory.SHAPE_DOME, "Dome", "Add half a sphere"],
]
const LAYERS: Array[Array] = [
	[StudioShape.BASE, "ActiveBaseButton", "Base", "New shapes go into the base"],
	[StudioShape.LID, "ActiveLidButton", "Lid", "New shapes go into the lid"],
]

var _controller: EnclosureStudioController
var _editor: StudioEditor
var _add_buttons: Dictionary = {}
var _layer_buttons: Dictionary = {}
var _auto_box_button: Button
var _hollow_button: Button
var _standoffs_check: CheckButton
var _cutouts_check: CheckButton
var _tree_scroll: ScrollContainer
var _tree: VBoxContainer
## Shape ID -> its row, a PanelContainer.
var _rows: Dictionary = {}
## What the rows were built from.
var _shown: Array = []
var _loc_bindings: Array[Array] = []


func _init() -> void:
	name = "StudioShapePanel"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	add_theme_stylebox_override("panel", ThemeBuilder.make_panel_frame())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	add_child(column)
	var header: HBoxContainer = ThemeBuilder.add_panel_header(column, "StudioShapesHeader", "StudioShapesTitle", tr("Shapes"))
	_bind_loc(header.get_node("StudioShapesTitle") as Label, "Shapes")
	_build_library(EnclosurePanel._add_section(column))
	column.add_child(ThemeBuilder.make_hairline())
	_build_helpers(EnclosurePanel._add_section(column))
	column.add_child(ThemeBuilder.make_hairline())
	_tree_scroll = ScrollContainer.new()
	_tree_scroll.name = "StudioTreeScroll"
	_tree_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tree_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree_scroll.custom_minimum_size.y = TREE_MIN_HEIGHT_PX
	column.add_child(_tree_scroll)
	_tree = VBoxContainer.new()
	_tree.name = "StudioTree"
	_tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tree.add_theme_constant_override("separation", 0)
	_tree_scroll.add_child(_tree)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _tree != null:
		retranslate()


func retranslate() -> void:
	for entry: Array in _loc_bindings:
		var ctrl := entry[0] as Control
		if is_instance_valid(ctrl):
			ctrl.set(entry[2], tr(String(entry[1])))
	if _controller != null:
		_shown.clear()
		refresh()


func _bind_loc(ctrl: Control, key: String, prop: String = "text") -> void:
	if not key.is_empty():
		_loc_bindings.append([ctrl, key, prop])


func setup(controller: EnclosureStudioController, editor: StudioEditor) -> void:
	_controller = controller
	_editor = editor
	_editor.active_layer_changed.connect(func(_layer: String) -> void: _show_active_layer())
	_controller.selection_changed.connect(_on_selection_changed)
	_show_active_layer()
	refresh()


func get_add_button(primitive: String) -> Button:
	return _add_buttons[primitive]


func get_layer_button(layer: String) -> Button:
	return _layer_buttons[layer]


func get_auto_box_button() -> Button:
	return _auto_box_button


func get_hollow_button() -> Button:
	return _hollow_button


func get_standoffs_check() -> CheckButton:
	return _standoffs_check


func get_cutouts_check() -> CheckButton:
	return _cutouts_check


## IDs from top to bottom: the base, then the lid.
func get_listed_ids() -> PackedStringArray:
	return PackedStringArray(_rows.keys())


## A button in the row of a shape: "Select", "Visible", "Lock", "Up", "Down" or "Delete".
func get_row_button(shape_id: String, button_name: String) -> Button:
	return (_rows[shape_id] as Control).find_child(button_name + "Button", true, false) if _rows.has(shape_id) else null


func get_tree_scroll() -> ScrollContainer:
	return _tree_scroll


# ---------------------------------------------------------------------------
# Showing
# ---------------------------------------------------------------------------
## Call it after every change of the document. The rows are only made again when something in them is different.
func refresh() -> void:
	var document: StudioDocument = _controller.get_document()
	_standoffs_check.set_pressed_no_signal(document.include_auto_standoffs)
	_cutouts_check.set_pressed_no_signal(document.include_auto_cutouts)
	var wanted: Array = document.shapes.map(func(shape: StudioShape) -> Array:
		return [shape.id, shape.name, shape.operation, shape.layer, shape.visible, shape.locked]
	)
	if wanted != _shown or _tree.get_child_count() == 0:
		_shown = wanted
		_build_rows(document)
	_show_selection()


func _on_selection_changed(shape_id: String) -> void:
	_show_selection()
	if _rows.has(shape_id):
		_scroll_to(shape_id)


func _scroll_to(shape_id: String) -> void:
	# A new row has no place before the next layout
	await get_tree().process_frame
	if _rows.has(shape_id) and is_visible_in_tree():
		_tree_scroll.ensure_control_visible(_rows[shape_id])


func _show_selection() -> void:
	var selected_id: String = _controller.get_selected_id()
	for id: String in _rows:
		var is_selected: bool = id == selected_id
		(_rows[id] as PanelContainer).add_theme_stylebox_override("panel", ThemeBuilder.make_row_box(
			StudioTheme.SURFACE_ACTIVE if is_selected else Color(StudioTheme.SURFACE, 0.0), ThemeBuilder.ACCENT if is_selected
			else Color(ThemeBuilder.ACCENT, 0.0), 3, 7, 2
		))
	var shape: StudioShape = _controller.get_selected_shape()
	_hollow_button.disabled = shape == null or shape.is_hole()


func _show_active_layer() -> void:
	for layer: String in _layer_buttons:
		(_layer_buttons[layer] as Button).set_pressed_no_signal(layer == _editor.active_layer)


# ---------------------------------------------------------------------------
# Controls
# ---------------------------------------------------------------------------
func _build_library(rows: VBoxContainer) -> void:
	var layer_row: HBoxContainer = EnclosurePanel.add_row(rows, tr("Add to"))
	_bind_loc(layer_row.get_child(0) as Label, "Add to")
	for spec: Array in LAYERS:
		var button: Button = _make_button(spec[1], tr(spec[2]), tr(spec[3]))
		_bind_loc(button, spec[2])
		_bind_loc(button, spec[3], "tooltip_text")
		button.toggle_mode = true
		button.custom_minimum_size.x = 64.0
		button.pressed.connect(func() -> void:
			_editor.active_layer = spec[0]
			_show_active_layer()
		)
		layer_row.add_child(button)
		_layer_buttons[spec[0]] = button
	var grid := GridContainer.new()
	grid.columns = 2
	for side: String in ["h_separation", "v_separation"]:
		grid.add_theme_constant_override(side, 4)
	rows.add_child(grid)
	for spec: Array in PRIMITIVES:
		var button: Button = _make_button(spec[1], tr(spec[3]), tr(spec[4]))
		_bind_loc(button, spec[3])
		_bind_loc(button, spec[4], "tooltip_text")
		button.icon = IconFactory.make_icon(spec[2], 14)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void: _editor.add_primitive(spec[0]))
		grid.add_child(button)
		_add_buttons[spec[0]] = button


func _build_helpers(rows: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	rows.add_child(row)
	_auto_box_button = _make_button(
		"StartFromAutoBoxButton", tr("Start from Auto-Box"), tr("Replace all shapes with the plain box of your circuit. Undo brings them back")
	)
	_bind_loc(_auto_box_button, "Start from Auto-Box")
	_bind_loc(_auto_box_button, "Replace all shapes with the plain box of your circuit. Undo brings them back", "tooltip_text")
	_auto_box_button.icon = IconFactory.make_icon(IconFactory.ENCLOSURE, 14)
	_auto_box_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_auto_box_button.pressed.connect(func() -> void: _editor.start_from_auto_box())
	row.add_child(_auto_box_button)
	_hollow_button = _make_button(
		"HollowButton", tr("Hollow"), tr("Add a matching hole inside of the selected solid, open at the top in the base and at the bottom in the lid")
	)
	_bind_loc(_hollow_button, "Hollow")
	_bind_loc(_hollow_button, "Add a matching hole inside of the selected solid, open at the top in the base and at the bottom in the lid", "tooltip_text")
	_hollow_button.icon = IconFactory.make_icon(IconFactory.HOLLOW, 14)
	_hollow_button.pressed.connect(func() -> void: _editor.hollow_shape(_controller.get_selected_id()))
	row.add_child(_hollow_button)
	_standoffs_check = EnclosurePanel.make_check("AutoStandoffsCheck", tr("Add the four standoffs of the perfboard to the base"))
	_bind_loc(_standoffs_check, "Add the four standoffs of the perfboard to the base", "tooltip_text")
	_standoffs_check.toggled.connect(func(is_on: bool) -> void: _editor.set_auto_standoffs(is_on))
	var standoffs_row: HBoxContainer = EnclosurePanel.add_row(rows, tr("Auto-Standoffs"))
	_bind_loc(standoffs_row.get_child(0) as Label, "Auto-Standoffs")
	standoffs_row.add_child(_standoffs_check)
	_cutouts_check = EnclosurePanel.make_check("AutoCutoutsCheck", tr("Cut the openings of your parts into base and lid, after all shapes"))
	_bind_loc(_cutouts_check, "Cut the openings of your parts into base and lid, after all shapes", "tooltip_text")
	_cutouts_check.toggled.connect(func(is_on: bool) -> void: _editor.set_auto_cutouts(is_on))
	var cutouts_row: HBoxContainer = EnclosurePanel.add_row(rows, tr("Auto-Cutouts (Circuit)"))
	_bind_loc(cutouts_row.get_child(0) as Label, "Auto-Cutouts (Circuit)")
	cutouts_row.add_child(_cutouts_check)


func _build_rows(document: StudioDocument) -> void:
	for child: Node in _tree.get_children():
		_tree.remove_child(child)
		child.queue_free()
	_rows.clear()
	for layer: String in StudioShape.LAYERS:
		var title: Label = EnclosurePanel.make_label(
			tr("Lid") if layer == StudioShape.LID else tr("Base"), ThemeBuilder.TEXT_MUTED, ThemeBuilder.PANEL_META_FONT_SIZE
		)
		title.name = "LidSection" if layer == StudioShape.LID else "BaseSection"
		title.add_theme_stylebox_override("normal", ThemeBuilder.make_row_box(ThemeBuilder.SURFACE, ThemeBuilder.SURFACE, 0, 10, 3))
		title.tooltip_text = tr("From top to bottom: a hole only cuts the shapes above it")
		title.mouse_filter = Control.MOUSE_FILTER_PASS
		_tree.add_child(title)
		var shapes: Array[StudioShape] = document.get_layer_shapes(layer)
		if shapes.is_empty():
			var empty: Label = EnclosurePanel.make_label(tr("No shapes yet"), ThemeBuilder.TEXT_MUTED)
			empty.add_theme_stylebox_override("normal", ThemeBuilder.make_row_box(Color(ThemeBuilder.SURFACE, 0.0), ThemeBuilder.SURFACE, 0, 10, 5))
			_tree.add_child(empty)
		for i: int in shapes.size():
			var row: PanelContainer = _make_row(shapes[i], i == 0, i == shapes.size() - 1)
			_tree.add_child(row)
			_rows[shapes[i].id] = row
	StudioTheme.apply(_tree, true)


func _make_row(shape: StudioShape, is_first: bool, is_last: bool) -> PanelContainer:
	var id: String = shape.id
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_PASS
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	frame.add_child(row)
	var badge: Label = EnclosurePanel.make_label(
		tr("H") if shape.is_hole() else tr("S"), StudioProxy.HOLE_LINES if shape.is_hole() else ThemeBuilder.TEXT_MUTED
	)
	badge.name = "Badge"
	badge.add_theme_color_override("font_color", ThemeBuilder.ACCENT_TEXT if shape.is_hole() else ThemeBuilder.TEXT_MUTED)
	badge.custom_minimum_size.x = BADGE_WIDTH_PX
	badge.tooltip_text = tr("Hole: takes material away") if shape.is_hole() else tr("Solid: adds material")
	badge.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(badge)
	var select := Button.new()
	select.name = "SelectButton"
	select.text = shape.name
	select.tooltip_text = shape.name
	select.alignment = HORIZONTAL_ALIGNMENT_LEFT
	select.clip_text = true
	select.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	select.focus_mode = Control.FOCUS_NONE
	select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeBuilder.apply_flat_button(select, 4, 2, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	if not shape.visible:
		select.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	select.pressed.connect(func() -> void: _controller.select_shape(id))
	row.add_child(select)
	_add_row_button(
		row, "VisibleButton", IconFactory.EYE if shape.visible else IconFactory.EYE_CLOSED,
		tr("Hide. A hidden shape is not printed") if shape.visible else tr("Show"),
		func() -> void: _editor.set_value(id, "visible", not shape.visible)
	)
	_add_row_button(
		row, "LockButton", IconFactory.LOCK if shape.locked else IconFactory.UNLOCK,
		tr("Unlock") if shape.locked else tr("Lock against changes"), func() -> void: _editor.set_value(id, "locked", not shape.locked),
		shape.locked
	)
	_add_row_button(
		row, "UpButton", IconFactory.ARROW_UP, tr("Move up: the holes below then cut it"), func() -> void: _editor.reorder_shape(id, -1)
	).disabled = is_first
	_add_row_button(
		row, "DownButton", IconFactory.ARROW_DOWN, tr("Move down: a hole then cuts more shapes"),
		func() -> void: _editor.reorder_shape(id, 1)
	).disabled = is_last
	_add_row_button(row, "DeleteButton", IconFactory.TRASH, tr("Delete"), func() -> void: _editor.delete_shape(id)).disabled = shape.locked
	return frame


static func _add_row_button(
	row: HBoxContainer, button_name: String, icon: String, tooltip: String, action: Callable, is_active: bool = false
) -> Button:
	var button := Button.new()
	button.name = button_name
	button.icon = IconFactory.make_icon(icon, ROW_ICON_PX)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.tooltip_text = tooltip
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = ROW_BUTTON_PX
	ThemeBuilder.apply_flat_button(button, 4, 2, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	if is_active:
		button.add_theme_color_override("icon_normal_color", ThemeBuilder.ACCENT_TEXT)
	button.pressed.connect(action)
	row.add_child(button)
	return button


static func _make_button(button_name: String, text: String, tooltip: String) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.tooltip_text = tooltip
	button.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_compact_button(button, 7, 4, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	return button
