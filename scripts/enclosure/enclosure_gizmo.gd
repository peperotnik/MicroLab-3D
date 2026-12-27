class_name EnclosureGizmo
extends Node3D
## Five handles on the outside of the enclosure that move its walls and its lid. Only meshes and math: a handle has no
## collider, a ray finds it by itself, so parts, pins and wires are picked as before.
##
## WorkbenchInteraction decides when the handles can be used and hands over the rays. The gizmo works out the new value of
## one of the expand_*_mm of EnclosureParams, and the workshop applies it and shows the new layout. The perfboard stays
## where it is, because the values are counted from there.
##
## For Undo: resize_drag_committed has everything that a command needs, once per drag.

## A handle was grabbed.
signal resize_drag_started(face: String)
## The value of this drag changed: a key of EnclosureParams and its new value. Also emitted once by a cancelled drag, with
## the value from before.
signal resize_requested(key: String, value_mm: float)
## The handle was let go at another place. Both are EnclosureParams.to_dict(), and they differ in one value.
signal resize_drag_committed(before_params: Dictionary, after_params: Dictionary)
## After every drag, also a cancelled one and one that changed nothing.
signal resize_drag_ended

const FACES: PackedStringArray = PanelMount.FACES
const KEYS: Dictionary = {
	"top": "expand_top_mm", "front": "expand_front_mm", "back": "expand_back_mm", "left": "expand_left_mm", "right": "expand_right_mm",
}
const STEP_MM: float = 0.5
## Sizes of a handle that is drawn at a scale of 1: a flat foot and an arrow on it. The ball around both can be grabbed.
const FOOT_RADIUS_MM: float = 2.4
const FOOT_HEIGHT_MM: float = 0.7
const ARROW_RADIUS_MM: float = 1.7
const ARROW_HEIGHT_MM: float = 3.2
const GAP_MM: float = 0.4
const PICK_RADIUS_MM: float = 3.4
const PICK_HEIGHT_MM: float = 2.2
## Handles grow with the distance of the camera, so that they can still be hit, but not beyond the box.
const SCALE_PER_MM: float = 0.0045
const MIN_SCALE: float = 1.0
const MAX_SCALE: float = 2.6
const HOVER_SCALE: float = 1.2
## A handle is in the middle of its face. Where a part is there, it moves beside it, this far from the part and the edge.
const ROOM_MM: float = 5.0
const SEARCH_STEP_MM: float = 1.0
## No channel is above 0.8: like the filaments, nothing of it reaches the glow threshold below the task lamp.
const IDLE_COLOR := Color(0.60, 0.44, 0.17)
const HOVER_COLOR := Color(0.80, 0.55, 0.14)
const ROUGHNESS: float = 0.6
## Looking along the axis of a drag, the smallest motion of the mouse would be a long way.
const MIN_AXIS_SIN2: float = 0.004

var _layout: EnclosureLayout = null
var _lid_lift_mm: float = 0.0
var _is_active: bool = false
var _hovered: String = ""
var _handles: Dictionary = {}
## Face -> how far its handle is from the middle, as a vector on the face.
var _offsets_mm: Dictionary = {}

## The face that is being dragged, or "".
var _dragged: String = ""
var _before: Dictionary = {}
## Value in the parameters before the drag, and how far the face really was out.
var _start_value_mm: float = 0.0
var _start_mm: float = 0.0
var _value_mm: float = 0.0
## The line that the handle moves on, in the world, and where on it the drag began.
var _axis_mm: Vector3 = Vector3.ZERO
var _axis_out: Vector3 = Vector3.UP
var _grab_mm: float = NAN


func _init() -> void:
	name = "EnclosureGizmo"
	visible = false
	var mesh: ArrayMesh = _make_handle_mesh()
	for face: String in FACES:
		var handle := MeshInstance3D.new()
		handle.name = "Handle" + face.capitalize()
		handle.mesh = mesh
		handle.material_override = _make_material(IDLE_COLOR)
		handle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		handle.layers = 1 << (StudioGizmo.VISUAL_LAYER - 1)
		add_child(handle)
		_handles[face] = handle


## Keeps the handles at about the same size on the screen.
func _process(_delta: float) -> void:
	if visible and is_inside_tree():
		var camera: Camera3D = get_viewport().get_camera_3d()
		if camera != null:
			update_scales(camera.global_position)


## Puts the handles on a box, `box` being the transform of its EnclosurePreview. null takes them away.
func show_layout(layout: EnclosureLayout, box: Transform3D = Transform3D.IDENTITY, lid_lift_mm: float = 0.0) -> void:
	_layout = layout if layout != null and layout.eligible else null
	_lid_lift_mm = lid_lift_mm
	transform = box
	if _layout == null:
		cancel_drag()
		_hovered = ""
	else:
		for face: String in FACES:
			# A handle must not jump out of the hand
			if not is_dragging():
				_offsets_mm[face] = _find_offset_mm(face)
			# +Y of the mesh points out of the face
			(_handles[face] as MeshInstance3D).transform = Transform3D(
				PanelMount.get_face_basis(face), Units.mm_vec(get_handle_place_mm(face))
			)
	_refresh()


## Whether the handles are shown and can be hit. Turning it off does not end a drag.
func set_active(is_active: bool) -> void:
	if is_active != _is_active:
		_is_active = is_active
		if not is_active:
			_hovered = ""
		_refresh()


func is_usable() -> bool:
	return _is_active and _layout != null


func get_hovered_face() -> String:
	return _hovered


func set_hovered_face(face: String) -> void:
	if face != _hovered:
		_hovered = face
		_refresh()


func get_handle(face: String) -> MeshInstance3D:
	return _handles[face]


## Middle of the outside of a face, in the coordinates of the layout.
func get_face_middle_mm(face: String) -> Vector3:
	var size: Vector3 = _layout.outer_size_mm
	if face == "top":
		return Vector3(0.0, size.y + _lid_lift_mm, 0.0)
	return (PanelMount.NORMALS[face] as Vector3) * size * 0.5 + Vector3(0.0, size.y * 0.5, 0.0)


func get_handle_place_mm(face: String) -> Vector3:
	return get_face_middle_mm(face) + (_offsets_mm.get(face, Vector3.ZERO) as Vector3)


## The shortest way along the face to a place where the handle does not cover a part, or zero when there is none.
func _find_offset_mm(face: String) -> Vector3:
	var taken: Array[Rect2] = []
	for part: Dictionary in _layout.panel_parts:
		if part["face"] == face:
			taken.append((part["area"] as Rect2).grow(ROOM_MM))
	var middle: Vector2 = PanelMount.flatten(face, get_face_middle_mm(face))
	var half: Vector2 = PanelMount.flatten(face, _layout.outer_size_mm) * 0.5 - Vector2.ONE * ROOM_MM
	var basis_mm: Basis = PanelMount.get_face_basis(face)
	var is_free: Callable = func(offset: Vector2) -> bool:
		return not taken.any(func(area: Rect2) -> bool: return area.has_point(middle + offset))
	for step: int in ceili(maxf(half.x, half.y) / SEARCH_STEP_MM):
		for direction: Vector2 in [Vector2.DOWN, Vector2.UP, Vector2.RIGHT, Vector2.LEFT]:
			var offset: Vector2 = direction * step * SEARCH_STEP_MM
			if absf(offset.x) <= half.x and absf(offset.y) <= half.y and is_free.call(offset):
				var along: Vector3 = basis_mm.x.abs() * offset.x
				return along + (Vector3.BACK if face == "top" else Vector3.UP) * offset.y
	return Vector3.ZERO


# ---------------------------------------------------------------------------
# Picking
# ---------------------------------------------------------------------------
## The handle that a ray hits first: { "face": String, "distance_mm": float }, with "" when there is none.
func pick_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	var best: Dictionary = { "face": "", "distance_mm": INF }
	if not is_usable():
		return best
	var origin_mm: Vector3 = Units.to_mm_v3(transform.affine_inverse() * ray_origin_units)
	var direction: Vector3 = (transform.basis.inverse() * ray_dir).normalized()
	for face: String in FACES:
		var handle_scale: float = get_handle_scale(face, origin_mm)
		var middle_mm: Vector3 = get_handle_place_mm(face) + (PanelMount.NORMALS[face] as Vector3) * PICK_HEIGHT_MM * handle_scale
		var distance_mm: float = _intersect_ball(origin_mm, direction, middle_mm, PICK_RADIUS_MM * handle_scale)
		if distance_mm < best["distance_mm"]:
			best = { "face": face, "distance_mm": distance_mm }
	return best


## `eye_mm` is the place of the camera in the coordinates of the layout.
func get_handle_scale(face: String, eye_mm: Vector3) -> float:
	return clampf(eye_mm.distance_to(get_handle_place_mm(face)) * SCALE_PER_MM, MIN_SCALE, MAX_SCALE)


func update_scales(eye_units: Vector3) -> void:
	if _layout == null:
		return
	var eye_mm: Vector3 = Units.to_mm_v3(transform.affine_inverse() * eye_units)
	for face: String in FACES:
		var is_lit: bool = face == _dragged or _dragged.is_empty() and face == _hovered
		var handle_scale: float = get_handle_scale(face, eye_mm) * (HOVER_SCALE if is_lit else 1.0)
		(_handles[face] as MeshInstance3D).basis = PanelMount.get_face_basis(face).scaled(Vector3.ONE * handle_scale)


## Distance to a ball, or INF. 0.0 from inside of it.
static func _intersect_ball(origin: Vector3, direction: Vector3, middle: Vector3, radius: float) -> float:
	var to_middle: Vector3 = middle - origin
	var along: float = to_middle.dot(direction)
	var spare: float = radius * radius - to_middle.cross(direction).length_squared()
	if spare < 0.0 or along + sqrt(spare) < 0.0:
		return INF
	return maxf(along - sqrt(spare), 0.0)


# ---------------------------------------------------------------------------
# Dragging
# ---------------------------------------------------------------------------
func is_dragging() -> bool:
	return not _dragged.is_empty()


func get_dragged_face() -> String:
	return _dragged


## Grabs a handle with a ray of the world.
func begin_drag(face: String, ray_origin_units: Vector3, ray_dir: Vector3) -> bool:
	if not is_usable() or is_dragging() or not KEYS.has(face):
		return false
	_dragged = face
	_before = _layout.params.to_dict()
	_start_value_mm = _layout.params.get(KEYS[face])
	_start_mm = _layout.applied_expand_mm[face]
	_value_mm = _start_value_mm
	_axis_mm = Units.to_mm_v3(transform * Units.mm_vec(get_handle_place_mm(face)))
	_axis_out = (transform.basis * (PanelMount.NORMALS[face] as Vector3)).normalized()
	_grab_mm = _project_on_axis(ray_origin_units, ray_dir)
	_refresh()
	resize_drag_started.emit(face)
	return true


## Moves the face to where a ray of the world passes its axis.
func drag_to_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> void:
	if not is_dragging():
		return
	var at_mm: float = _project_on_axis(ray_origin_units, ray_dir)
	if is_nan(at_mm):
		return
	if is_nan(_grab_mm):
		_grab_mm = at_mm
	var moved_mm: float = at_mm - _grab_mm
	# A click, or a drag back to where it began, changes nothing
	_request(_start_value_mm if absf(moved_mm) < STEP_MM * 0.5 else _limit_mm(snappedf(_start_mm + moved_mm, STEP_MM)))


func commit_drag() -> void:
	if not is_dragging():
		return
	var before: Dictionary = _before
	var after: Dictionary = _layout.params.to_dict() if _layout != null else before
	_end_drag()
	if after != before:
		resize_drag_committed.emit(before, after)


## Puts the face back to where it was.
func cancel_drag() -> void:
	if is_dragging():
		_request(_start_value_mm)
		_end_drag()


func _end_drag() -> void:
	_dragged = ""
	_before = {}
	_refresh()
	resize_drag_ended.emit()


func _request(value_mm: float) -> void:
	if value_mm != _value_mm:
		_value_mm = value_mm
		resize_requested.emit(KEYS[_dragged], value_mm)


## Not so far in that the face would run into something, on whole steps. A face that is already there may stay.
func _limit_mm(value_mm: float) -> float:
	var least_mm: float = ceilf((_layout.least_expand_mm[_dragged] - EnclosureLayout.TOLERANCE_MM) / STEP_MM) * STEP_MM
	return clampf(value_mm, minf(least_mm, _start_mm), EnclosureParams.MAX_EXPAND_MM)


## The place on the axis of the drag that is nearest to a ray, in mm, or NAN when both run the same way.
func _project_on_axis(ray_origin_units: Vector3, ray_dir: Vector3) -> float:
	var direction: Vector3 = ray_dir.normalized()
	var slope: float = direction.dot(_axis_out)
	var spread: float = 1.0 - slope * slope
	if spread < MIN_AXIS_SIN2:
		return NAN
	var from_axis: Vector3 = Units.to_mm_v3(ray_origin_units) - _axis_mm
	return (from_axis.dot(_axis_out) - slope * from_axis.dot(direction)) / spread


## "70.0 × 43.5 × 90.5 mm · Right +3.5 mm": the outer size, and how far the face was dragged. "" without a drag.
func get_readout_text() -> String:
	if not is_dragging() or _layout == null:
		return ""
	var names: Dictionary = {
		"top": tr("Lid"), "front": tr("Front"), "back": tr("Back"), "left": tr("Left"), "right": tr("Right"),
	}
	var moved_mm: float = _layout.applied_expand_mm[_dragged] - _start_mm
	return tr("%s · %s %s mm") % [
		EnclosurePanel.format_size_mm(_layout.outer_size_mm), names[_dragged],
		"%+.1f" % (0.0 if is_zero_approx(moved_mm) else moved_mm),
	]


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------
func _refresh() -> void:
	visible = is_usable()
	for face: String in FACES:
		var is_lit: bool = face == _dragged or _dragged.is_empty() and face == _hovered
		var material: StandardMaterial3D = (_handles[face] as MeshInstance3D).material_override
		material.albedo_color = HOVER_COLOR if is_lit else IDLE_COLOR
	if visible:
		_process(0.0)


static func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = ROUGHNESS
	material.metallic_specular = EnclosurePreview.SPECULAR
	material.emission_enabled = false
	return material


static func _make_handle_mesh() -> ArrayMesh:
	var foot := CylinderMesh.new()
	foot.top_radius = Units.mm(FOOT_RADIUS_MM)
	foot.bottom_radius = foot.top_radius
	foot.height = Units.mm(FOOT_HEIGHT_MM)
	var arrow := CylinderMesh.new()
	arrow.top_radius = 0.0
	arrow.bottom_radius = Units.mm(ARROW_RADIUS_MM)
	arrow.height = Units.mm(ARROW_HEIGHT_MM)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var height_mm: float = GAP_MM
	for part: CylinderMesh in [foot, arrow]:
		part.radial_segments = 24
		part.rings = 0
		var part_mm: float = Units.to_mm(part.height)
		surface.append_from(part, 0, Transform3D(Basis.IDENTITY, Units.mm_v3(0.0, height_mm + part_mm * 0.5, 0.0)))
		height_mm += part_mm
	return surface.commit()
