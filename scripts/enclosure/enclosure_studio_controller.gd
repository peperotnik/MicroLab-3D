class_name EnclosureStudioController
extends Node3D
## Shows a StudioDocument and lets the user select, move, turn and resize its shapes.
##
## The closed solids of CsgEnclosureBuilder take 1 to 60 ms, too long for every frame of a drag. So while something changes, a
## StudioProxy stands in for each solid shape of the layer that is being changed, uncut, and only its place or its own mesh is
## new. The solids are built when the handle is let go, or REBUILD_DELAY_SEC after the last change by other means.
##
## No colliders and no scene input: EnclosureStudioStage hands over mouse and keys. Rays are in mm, in the coordinates of the
## document.

signal selection_changed(shape_id: String)
## Once for each drag, before anything changes, and with the values before and after when something did. Both dictionaries are
## StudioShape.to_dict(). Together they are what an Undo command needs.
signal transform_drag_started(shape_id: String, mode: StudioGizmo.Mode, axis: int)
signal transform_drag_committed(shape_id: String, before: Dictionary, after: Dictionary)
signal transform_drag_canceled(shape_id: String)
## Size or place of the selected shape during a drag, and "" after it.
signal readout_changed(text: String)
## The solids are those of the document again.
signal rebuilt
## The document was replaced or edited, or a shape is being dragged.
signal document_updated
signal display_mode_changed(mode: String)

const MODE_BOTH: String = "both"
const MODE_BASE_ONLY: String = "base_only"
const MODE_LID_ONLY: String = "lid_only"
const MODE_EXPLODED_LID: String = "exploded_lid"
const MODE_TRANSLUCENT: String = "translucent"
const DISPLAY_MODES: PackedStringArray = [MODE_BOTH, MODE_BASE_ONLY, MODE_LID_ONLY, MODE_EXPLODED_LID, MODE_TRANSLUCENT]

const REBUILD_DELAY_SEC: float = 0.15
## A click that moves farther than this turns the camera and selects nothing.
const CLICK_RANGE_PX: float = 4.0
## Clicking the same place again selects the next shape behind it.
const SAME_PLACE_PX: float = 6.0
## Of a solid and a hole whose surfaces are this close to each other, the hole is selected.
const HOLE_FIRST_MM: float = 0.5

var _document := StudioDocument.new()
var _layout: EnclosureLayout = null
## What counts of `_layout` for the solids.
var _layout_shape: Array = []
var _display_mode: String = MODE_BOTH
var _is_shown: bool = false
var _selected_id: String = ""

var _base := MeshInstance3D.new()
var _lid := MeshInstance3D.new()
var _base_edges := MeshInstance3D.new()
var _lid_edges := MeshInstance3D.new()
var _proxy_root := Node3D.new()
## Shape ID -> StudioProxy.
var _proxies: Dictionary = {}
var _gizmo := StudioGizmo.new()

var _solid: CsgEnclosureBuilder = null
var _build_count: int = 0
## Layers whose solid is older than the document. Their shapes are drawn instead.
var _stale: Dictionary = {}
var _rebuild_in_sec: float = 0.0
## Whether the solid was built since the document or the circuit was last replaced as a whole.
var _is_built: bool = false

## Materials of the current colors.
var _solid_materials: Dictionary = {}
var _hole_fill: StandardMaterial3D = EnclosurePreview.make_material(StudioProxy.HOLE_FILL, true)
var _hole_lines: StandardMaterial3D = StudioProxy.make_overlay_line_material(StudioProxy.HOLE_LINES)
var _selected_hole_lines: StandardMaterial3D = StudioProxy.make_overlay_line_material(StudioProxy.SELECTED_HOLE)
var _selected_solid_lines: StandardMaterial3D = StudioProxy.make_overlay_line_material(StudioProxy.SELECTED_SOLID)

## Where the left button went down, or INF.
var _press_px: Vector2 = Vector2.INF
var _last_click_px: Vector2 = Vector2.INF


func _init() -> void:
	name = "EnclosureStudioController"
	_base.name = "Base"
	_lid.name = "Lid"
	_base_edges.name = "BaseEdges"
	_lid_edges.name = "LidEdges"
	_proxy_root.name = "Proxies"
	_base.add_child(_base_edges)
	_lid.add_child(_lid_edges)
	for edges: MeshInstance3D in [_base_edges, _lid_edges]:
		edges.material_override = EnclosurePreview.make_line_material(EnclosurePreview.EDGE_COLOR)
		edges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child: Node3D in [_base, _lid, _proxy_root, _gizmo]:
		add_child(child)
	_gizmo.drag_started.connect(
		func(id: String, mode: StudioGizmo.Mode, axis: int) -> void: transform_drag_started.emit(id, mode, axis)
	)
	_gizmo.shape_dragged.connect(_on_shape_dragged)
	_gizmo.drag_committed.connect(_on_drag_committed)
	_gizmo.drag_canceled.connect(_on_drag_canceled)
	_gizmo.drag_ended.connect(func() -> void: readout_changed.emit(""))
	set_process(false)
	_update_materials()


func _process(delta: float) -> void:
	# Not in the middle of a drag, where the solid would be out of date again at once
	if _gizmo.is_dragging():
		return
	_rebuild_in_sec -= delta
	if _rebuild_in_sec <= 0.0:
		flush_rebuild()


# ---------------------------------------------------------------------------
# Document
# ---------------------------------------------------------------------------
func get_document() -> StudioDocument:
	return _document


## Shows another document. The selection stays when it has a shape with the same ID.
func set_document(document: StudioDocument) -> void:
	_gizmo.cancel_drag()
	_document = document
	_is_built = false
	document_changed()


## The box of the circuit, for standoffs and openings, or null. One that makes no difference to the solids costs nothing.
func set_layout(layout: EnclosureLayout) -> void:
	_layout = layout
	var layout_shape: Array = EnclosurePreview.get_layout_shape(layout) if layout != null else []
	if layout_shape != _layout_shape:
		_layout_shape = layout_shape
		_is_built = false
		request_rebuild(true)


func get_layout() -> EnclosureLayout:
	return _layout


## Everything that the solids are made from. The same values give the same solids.
func get_build_key() -> Array:
	var values: Dictionary = _document.to_dict()
	values.erase("color_preset")
	return [values, _layout_shape]


## Whether anybody looks. Nothing is built while nobody does.
func set_shown(is_shown: bool) -> void:
	_is_shown = is_shown
	if not is_shown:
		_gizmo.cancel_drag()
		_gizmo.set_ctrl_held(false)
		_press_px = Vector2.INF
		set_process(false)
	else:
		# The color may have been changed on the bench
		_update_materials()
		if is_rebuild_pending():
			request_rebuild(true)
		else:
			_refresh_looks()


## Call it after changing the document from outside: shapes were added, removed, sorted or edited. With `now` the solid is
## built at once, for single changes. Without it after a short pause, for values that change many times a second.
func document_changed(now: bool = true) -> void:
	if not _selected_id.is_empty() and _document.find_shape(_selected_id) == null:
		select_shape("")
	_update_materials()
	_sync_proxies()
	_show_gizmo()
	request_rebuild(now)
	document_updated.emit()


## `layer` is the only one that has changed, if that is known.
func request_rebuild(now: bool = false, layer: String = "") -> void:
	for changed: String in StudioShape.LAYERS:
		if layer.is_empty() or layer == changed:
			_stale[changed] = true
	_rebuild_in_sec = REBUILD_DELAY_SEC
	if now and _is_shown:
		flush_rebuild()
	else:
		set_process(_is_shown)
		_refresh_looks()


## Builds the solids now if they are out of date, also when nobody looks. For tests, and before anything is exported. Returns
## true when it did.
func flush_rebuild() -> bool:
	if not is_rebuild_pending():
		return false
	_solid = CsgEnclosureBuilder.build(_document, _layout)
	_build_count += 1
	_is_built = true
	_stale.clear()
	set_process(false)
	_base.mesh = EnclosureMeshBuilder.to_array_mesh(_solid.base_triangles_mm)
	_lid.mesh = EnclosureMeshBuilder.to_array_mesh(_solid.lid_triangles_mm)
	_base_edges.mesh = null
	_lid_edges.mesh = null
	_refresh_looks()
	rebuilt.emit()
	return true


## True while get_solid() is older than the document.
func is_rebuild_pending() -> bool:
	return not _is_built or not _stale.is_empty()


## The solids with their reports and warnings, or null before the first build.
func get_solid() -> CsgEnclosureBuilder:
	return _solid


## How many times the solids were built.
func get_build_count() -> int:
	return _build_count


## The box around everything that is printed, with the lid in its place. While something changes it is worked out from the
## shapes themselves. Without a size when there is nothing.
func get_outer_bounds_mm() -> AABB:
	var bodies: Array[AABB] = []
	if is_rebuild_pending():
		for shape: StudioShape in _document.shapes:
			if shape.visible and not shape.is_hole():
				bodies.append(shape.get_bounds_mm())
	else:
		for layer: String in StudioShape.LAYERS:
			if int(_solid.reports[layer]["triangles"]) > 0:
				bodies.append(_solid.reports[layer]["bounds_mm"])
	return bodies.reduce(func(sum: AABB, body: AABB) -> AABB: return sum.merge(body), bodies[0]) if not bodies.is_empty() else AABB()


# ---------------------------------------------------------------------------
# Selection
# ---------------------------------------------------------------------------
func get_selected_id() -> String:
	return _selected_id


func get_selected_shape() -> StudioShape:
	return _document.find_shape(_selected_id)


## "" selects nothing.
func select_shape(shape_id: String) -> void:
	if shape_id == _selected_id:
		return
	_gizmo.cancel_drag()
	_selected_id = shape_id if _document.find_shape(shape_id) != null else ""
	_show_gizmo()
	_refresh_looks()
	selection_changed.emit(_selected_id)


## All shapes that a ray meets and that can be seen, the nearest first: { "id", "distance_mm" }.
func pick_shapes(origin_mm: Vector3, direction: Vector3) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	for shape: StudioShape in _document.shapes:
		if not _is_shape_shown(shape):
			continue
		var lift := Vector3(0.0, get_layer_lift_mm(shape.layer), 0.0)
		var distance_mm: float = StudioRay.hit_shape(shape, origin_mm - lift, direction)
		if is_finite(distance_mm):
			hits.append({
				"id": shape.id, "distance_mm": distance_mm, "order": distance_mm - (HOLE_FIRST_MM if shape.is_hole() else 0.0),
			})
	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["order"] < b["order"])
	return hits


## The shape that a click along a ray selects, or "".
func pick_shape(origin_mm: Vector3, direction: Vector3) -> String:
	var hits: Array[Dictionary] = pick_shapes(origin_mm, direction)
	return "" if hits.is_empty() else String(hits[0]["id"])


## Selects what a ray meets. With `goes_deeper` it is the next one behind the selected shape, then the first one again.
func click_ray(origin_mm: Vector3, direction: Vector3, goes_deeper: bool = false) -> void:
	var hits: Array[Dictionary] = pick_shapes(origin_mm, direction)
	var next: int = 0
	if goes_deeper:
		next = hits.find_custom(func(hit: Dictionary) -> bool: return hit["id"] == _selected_id) + 1
	select_shape("" if hits.is_empty() else String(hits[next % hits.size()]["id"]))


# ---------------------------------------------------------------------------
# Handles
# ---------------------------------------------------------------------------
func get_gizmo() -> StudioGizmo:
	return _gizmo


func is_dragging() -> bool:
	return _gizmo.is_dragging()


## Puts the shape back to where it was before the drag. False when nothing was dragged.
func cancel_drag() -> bool:
	return _gizmo.cancel_drag()


func _show_gizmo() -> void:
	var shape: StudioShape = get_selected_shape()
	if shape != null and not _is_shape_shown(shape):
		shape = null
	_gizmo.set_shape(shape, get_layer_lift_mm(shape.layer) if shape != null else 0.0)


func _on_shape_dragged(shape: StudioShape) -> void:
	(_proxies[shape.id] as StudioProxy).show_shape(shape, get_layer_lift_mm(shape.layer))
	request_rebuild(false, shape.layer)
	readout_changed.emit(_gizmo.get_readout_text())
	document_updated.emit()


func _on_drag_committed(shape_id: String, before: Dictionary, after: Dictionary) -> void:
	flush_rebuild()
	transform_drag_committed.emit(shape_id, before, after)


## The document is what it was before the drag, but it is not known whether the solid was up to date then.
func _on_drag_canceled(shape_id: String) -> void:
	flush_rebuild()
	document_updated.emit()
	transform_drag_canceled.emit(shape_id)


# ---------------------------------------------------------------------------
# Mouse and keys
# ---------------------------------------------------------------------------
static func get_mouse_ray(camera: Camera3D, at_px: Vector2) -> Array[Vector3]:
	return [Units.to_mm_v3(camera.project_ray_origin(at_px)), camera.project_ray_normal(at_px)]


## True when the event is used up. Everything else is for the camera.
func handle_input(event: InputEvent, camera: Camera3D) -> bool:
	if event is InputEventKey:
		return _handle_key(event)
	if event is InputEventMouse:
		_gizmo.set_ctrl_held(event.ctrl_pressed)
	if event is InputEventMouseMotion:
		var ray: Array[Vector3] = get_mouse_ray(camera, event.position)
		if _gizmo.is_dragging():
			_gizmo.drag_to_ray(ray[0], ray[1], event.shift_pressed)
			return true
		if event.button_mask == 0:
			_gizmo.set_hovered_axis(_gizmo.pick_ray(ray[0], ray[1])["axis"])
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT and _gizmo.is_dragging():
			_press_px = Vector2.INF
			_gizmo.cancel_drag()
			return true
		if event.button_index == MOUSE_BUTTON_LEFT:
			var ray: Array[Vector3] = get_mouse_ray(camera, event.position)
			if _gizmo.begin_drag(_gizmo.pick_ray(ray[0], ray[1])["axis"], ray[0], ray[1]):
				_press_px = Vector2.INF
				return true
			# A click or the start of a turn: only the way of the mouse will tell
			_press_px = event.position if not event.shift_pressed else Vector2.INF
	return false


func _handle_key(event: InputEventKey) -> bool:
	if event.keycode == KEY_CTRL or event.physical_keycode == KEY_CTRL:
		# The handles show at once what Ctrl does, before the mouse moves
		_gizmo.set_ctrl_held(event.pressed)
		return false
	if not event.pressed or event.echo or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return false
	match event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode:
		KEY_G:
			_gizmo.set_mode(StudioGizmo.Mode.MOVE)
		KEY_R:
			_gizmo.set_mode(StudioGizmo.Mode.ROTATE)
		KEY_S:
			_gizmo.set_mode(StudioGizmo.Mode.SCALE)
		_:
			return false
	return true


## The left button was let go, wherever the mouse is by now.
func release_mouse(at_px: Vector2, camera: Camera3D) -> void:
	if _gizmo.is_dragging():
		_gizmo.commit_drag()
	elif _press_px.is_finite() and _press_px.distance_to(at_px) <= CLICK_RANGE_PX:
		var ray: Array[Vector3] = get_mouse_ray(camera, at_px)
		var is_same_place: bool = _last_click_px.is_finite() and _last_click_px.distance_to(at_px) <= SAME_PLACE_PX
		click_ray(ray[0], ray[1], is_same_place and not _selected_id.is_empty())
		_last_click_px = at_px
	_press_px = Vector2.INF


## The mouse is over a panel.
func leave() -> void:
	if not _gizmo.is_dragging():
		_gizmo.set_ctrl_held(false)
		_gizmo.set_hovered_axis(StudioGizmo.NO_AXIS)


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------
func get_display_mode() -> String:
	return _display_mode


## One of DISPLAY_MODES. Another value is ignored.
func set_display_mode(mode: String) -> void:
	if not DISPLAY_MODES.has(mode) or mode == _display_mode:
		return
	_gizmo.cancel_drag()
	_display_mode = mode
	_update_materials()
	_sync_proxies()
	_show_gizmo()
	_refresh_looks()
	display_mode_changed.emit(mode)


func is_layer_shown(layer: String) -> bool:
	return _display_mode != (MODE_LID_ONLY if layer == StudioShape.BASE else MODE_BASE_ONLY)


## How much higher than its place a layer is drawn.
func get_layer_lift_mm(layer: String) -> float:
	return EnclosurePreview.EXPLODED_LIFT_MM if layer == StudioShape.LID and _display_mode == MODE_EXPLODED_LID else 0.0


func get_base() -> MeshInstance3D:
	return _base


func get_lid() -> MeshInstance3D:
	return _lid


func get_edges(layer: String) -> MeshInstance3D:
	return _lid_edges if layer == StudioShape.LID else _base_edges


func get_proxy(shape_id: String) -> StudioProxy:
	return _proxies.get(shape_id)


## True while the shapes of a layer are drawn instead of its solid.
func is_proxy_shown(layer: String) -> bool:
	return is_layer_shown(layer) and _stale.has(layer)


func _is_shape_shown(shape: StudioShape) -> bool:
	return shape.visible and is_layer_shown(shape.layer)


## One proxy for each shape of the document, where the shape is.
func _sync_proxies() -> void:
	for id: String in _proxies.keys():
		if _document.find_shape(id) == null:
			_proxy_root.remove_child(_proxies[id])
			(_proxies[id] as StudioProxy).free()
			_proxies.erase(id)
	for shape: StudioShape in _document.shapes:
		if not _proxies.has(shape.id):
			var proxy := StudioProxy.new()
			proxy.name = shape.id
			_proxies[shape.id] = proxy
			_proxy_root.add_child(proxy)
		(_proxies[shape.id] as StudioProxy).show_shape(shape, get_layer_lift_mm(shape.layer))


func _update_materials() -> void:
	var colors: Array = EnclosurePreview.COLOR_PRESETS[_document.color_preset]
	var is_translucent: bool = _display_mode == MODE_TRANSLUCENT
	_solid_materials = {
		StudioShape.BASE: EnclosurePreview.make_material(Color(colors[1], EnclosurePreview.TRANSLUCENT_ALPHA), is_translucent),
		StudioShape.LID: EnclosurePreview.make_material(Color(colors[2], EnclosurePreview.TRANSLUCENT_ALPHA), is_translucent),
	}


func _refresh_looks() -> void:
	var is_translucent: bool = _display_mode == MODE_TRANSLUCENT
	for layer: String in StudioShape.LAYERS:
		var body: MeshInstance3D = _lid if layer == StudioShape.LID else _base
		var edges: MeshInstance3D = get_edges(layer)
		body.visible = is_layer_shown(layer) and not _stale.has(layer)
		body.position = Units.mm_v3(0.0, get_layer_lift_mm(layer), 0.0)
		body.material_override = _solid_materials[layer]
		body.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if is_translucent else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		)
		edges.visible = is_translucent
		if is_translucent and body.visible and edges.mesh == null and _solid != null:
			edges.mesh = EnclosureMeshBuilder.to_edge_mesh(_solid.get_triangles_mm(layer))
	for shape: StudioShape in _document.shapes:
		var proxy: StudioProxy = _proxies.get(shape.id)
		if proxy == null:
			continue
		proxy.visible = _is_shape_shown(shape)
		var is_selected: bool = shape.id == _selected_id
		if shape.is_hole():
			proxy.set_look(_hole_fill, _selected_hole_lines if is_selected else _hole_lines, false)
		else:
			proxy.set_look(
				_solid_materials[shape.layer] if _stale.has(shape.layer) else null,
				_selected_solid_lines if is_selected else null, not is_translucent
			)
