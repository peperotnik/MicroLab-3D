class_name EnclosureStudioUI
extends Control
## Everything on the screen of the Enclosure Studio: the StudioBar on top, the StudioShapePanel on the left and the StudioInspector
## on the right, all in the dark look of StudioTheme. It connects them with the stage and the StudioEditor and lets the mouse through everywhere else.

## Kept free between the bar and the panels.
const GAP_PX: float = 8.0
const PANELS_TOP_PX: float = HudLayout.PANEL_TOP_PX + StudioBar.HEIGHT_PX + GAP_PX

var _bar := StudioBar.new()
var _shape_panel := StudioShapePanel.new()
var _inspector := StudioInspector.new()
var _controller: EnclosureStudioController = null


func _init() -> void:
	name = "EnclosureStudioUI"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for part: Control in [_bar, _shape_panel, _inspector]:
		add_child(part)
	_shape_panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_shape_panel.offset_left = StudioBar.MARGIN_PX
	_shape_panel.offset_right = StudioBar.MARGIN_PX + StudioShapePanel.PANEL_WIDTH_PX
	_inspector.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_inspector.offset_left = -StudioBar.MARGIN_PX - StudioInspector.PANEL_WIDTH_PX
	_inspector.offset_right = -StudioBar.MARGIN_PX
	for panel: Control in [_shape_panel, _inspector]:
		panel.offset_top = PANELS_TOP_PX
		panel.offset_bottom = -HudLayout.HINT_SPACE_PX
	theme = StudioTheme.build()
	StudioTheme.apply(self, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and visible and _controller != null:
		_refresh_state()


func setup(stage: EnclosureStudioStage, editor: StudioEditor) -> void:
	_controller = stage.get_controller()
	_shape_panel.setup(_controller, editor)
	_inspector.setup(_controller, editor)
	_bar.mode_requested.connect(_controller.get_gizmo().set_mode)
	_controller.get_gizmo().mode_changed.connect(_bar.set_mode)
	_bar.display_mode_requested.connect(func(mode: String) -> void:
		stage.set_display_mode(mode)
		_bar.set_display_mode(_controller.get_display_mode())
	)
	_controller.display_mode_changed.connect(_bar.set_display_mode)
	_bar.circuit_toggled.connect(func(is_on: bool) -> void: stage.show_circuit_reference = is_on)
	stage.circuit_reference_toggled.connect(_bar.set_circuit_shown)
	stage.duplicate_requested.connect(func() -> void: editor.duplicate_shape(_controller.get_selected_id()))
	stage.delete_requested.connect(func() -> void: editor.delete_shape(_controller.get_selected_id()))
	_controller.document_updated.connect(_refresh)
	_controller.rebuilt.connect(_refresh_state)
	_bar.set_mode(_controller.get_gizmo().get_mode())
	_bar.set_display_mode(_controller.get_display_mode())
	_bar.set_circuit_shown(stage.show_circuit_reference)


func set_active(is_active: bool) -> void:
	visible = is_active
	_bar.visible = is_active
	if is_active:
		_refresh()
	else:
		_store_typed_text()


func get_bar() -> StudioBar:
	return _bar


func get_shape_panel() -> StudioShapePanel:
	return _shape_panel


func get_inspector() -> StudioInspector:
	return _inspector


func _refresh() -> void:
	if not visible:
		return
	_shape_panel.refresh()
	_inspector.refresh()
	_refresh_state()


func _refresh_state() -> void:
	if visible:
		_bar.show_size(_controller.get_outer_bounds_mm().size)
		_bar.show_solid(_controller.get_solid() if not _controller.is_rebuild_pending() else null)


## A field stores its text when it loses the focus.
func _store_typed_text() -> void:
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()
