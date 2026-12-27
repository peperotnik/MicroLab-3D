class_name StudioGizmo
extends Node3D
## Handles that move, turn and resize one shape of the Enclosure Studio along X (red), Y (green) and Z (blue). Only meshes and
## math: a handle has no collider, StudioRay finds it.
##
## EnclosureStudioController hands over rays and decides when. Everything is in mm, in the coordinates of the document.
##
## - Move and rotate use the axes of the print bed, so up is always up. Scale uses those of the shape, because these are the
##   ones that its size is measured along.
## - Each step of a drag starts from the shape as it was when it was grabbed. So nothing adds up, and a cancelled drag puts
##   back exactly what was there.
## - Scaling moves only the side with the handle. The opposite one stays, so what stands on the bed goes on standing on it.
## - Ctrl changes what a drag does for as long as it is held, also in the middle of one. An arrow stretches the shape like the
##   cube of a scale handle would, and a cube moves the opposite side as well, so that the middle stays where it is.
##
## For Undo: drag_committed has everything that a command needs, once per drag.

## The keys G, R and S.
signal mode_changed(mode: Mode)
signal drag_started(shape_id: String, mode: Mode, axis: int)
## The shape has other values now. Also once when a drag that changed something is cancelled.
signal shape_dragged(shape: StudioShape)
## The handle was let go and something is different. Both are StudioShape.to_dict().
signal drag_committed(shape_id: String, before: Dictionary, after: Dictionary)
signal drag_canceled(shape_id: String)
## After every drag, also a cancelled one and one that changed nothing.
signal drag_ended

enum Mode { MOVE, ROTATE, SCALE }

const NO_AXIS: int = -1
const AXES: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const AXIS_NAMES: PackedStringArray = ["X", "Y", "Z"]
## All ways to give the three sides of a shape to the three arrows.
const SIDE_ORDERS: Array[Array] = [[0, 1, 2], [0, 2, 1], [2, 1, 0], [1, 0, 2], [1, 2, 0], [2, 0, 1]]
## No channel is above 0.8: like the filaments, nothing of it can reach the glow threshold.
const AXIS_COLORS: Array[Color] = [Color(0.76, 0.13, 0.12), Color(0.22, 0.56, 0.12), Color(0.12, 0.30, 0.78)]
const ACTIVE_COLOR := Color(0.80, 0.60, 0.14)
const LINE_ALPHA: float = 0.55
const ROUGHNESS: float = 0.7

const MOVE_STEP_MM: float = 1.0
const MOVE_FINE_STEP_MM: float = 0.25
const ROTATE_STEP_DEG: float = 15.0
const ROTATE_FINE_STEP_DEG: float = 1.0

## Sizes at a scale of 1. The handles grow with the distance of the camera, so they always look the same.
const SCALE_PER_MM: float = 0.0050
const SHAFT_FROM_MM: float = 5.0
const SHAFT_TO_MM: float = 28.0
const SHAFT_RADIUS_MM: float = 0.38
const TIP_LENGTH_MM: float = 6.0
const TIP_RADIUS_MM: float = 1.6
const CUBE_HALF_MM: float = 1.7
const RING_RADIUS_MM: float = 26.0
const RING_TUBE_MM: float = 0.42
## What can be hit is a little thicker than what is drawn.
const PICK_RADIUS_MM: float = 1.9
const PICK_CUBE_HALF_MM: float = 2.6
const PICK_TUBE_MM: float = 1.7
## Visual layer of the handles. Every camera has it on, but pictures of the project leave it out.
const VISUAL_LAYER: int = 20
## The line through the middle of the shape that shows along which axis it is about to change.
const GUIDE_LENGTH_MM: float = 600.0
const GUIDE_RADIUS_MM: float = 0.16
## Seen from a flatter angle, a ring is turned along its tangent instead of in its plane.
const FLAT_RING_COS: float = 0.2

## Drawn above everything else by coming half way to the camera in the depth buffer, where nothing else is that close. The
## handles still cover each other as they should, which they would not without a depth test. It is lit like all others.
const SHADER: String = """
shader_type spatial;
render_mode depth_draw_always, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(1.0);
uniform float roughness = 0.7;

void fragment() {
	ALBEDO = color.rgb;
	ALPHA = color.a;
	ROUGHNESS = roughness;
	SPECULAR = 0.2;
	DEPTH = 0.5 + 0.5 * FRAGCOORD.z;
}
"""

var _mode: Mode = Mode.MOVE
var _shape: StudioShape = null
## How much higher than its place the shape is drawn, for a lid that is lifted off.
var _lift_mm: float = 0.0
var _eye_mm: Vector3 = Vector3(0.0, 0.0, 200.0)
var _handles: Array[MeshInstance3D] = []
var _guide := MeshInstance3D.new()
var _meshes: Dictionary = {}
## A cube at both ends, while Ctrl scales both sides.
var _both_sides_mesh: ArrayMesh
var _hovered: int = NO_AXIS
var _is_ctrl_held: bool = false

## The axis that is being dragged, or NO_AXIS.
var _dragged: int = NO_AXIS
var _before: StudioShape = null
## The line or the ring that is dragged along, as it was when the handle was grabbed.
var _middle_mm: Vector3 = Vector3.ZERO
var _axis: Vector3 = Vector3.RIGHT
## Side of the shape that a drag resizes: 0 to 2 for X, Y and Z of its size.
var _side: int = 0
## Where it was grabbed: mm along the axis, or an angle.
var _grab: float = NAN
## The rays of the start and of the last step. With them, a drag can go on differently when Ctrl is pressed or let go.
var _first_ray: Array[Vector3] = []
var _last_ray: Array[Vector3] = []
var _is_last_fine: bool = false
var _ring_arm: Vector3 = Vector3.ZERO
var _uses_tangent: bool = false
## Angle of the mouse without jumps at half a turn.
var _angle: float = 0.0
## mm or degrees since the start, on whole steps.
var _moved: float = 0.0


func _init() -> void:
	name = "StudioGizmo"
	visible = false
	_meshes = {
		Mode.MOVE: _make_arrow_mesh(false), Mode.ROTATE: _make_ring_mesh(), Mode.SCALE: _make_arrow_mesh(true),
	}
	_both_sides_mesh = _make_arrow_mesh(true, true)
	var shader := Shader.new()
	shader.code = SHADER
	for axis: int in 3:
		var handle := MeshInstance3D.new()
		handle.name = "Handle" + AXIS_NAMES[axis]
		_handles.append(handle)
	_guide.name = "AxisGuide"
	var line := CylinderMesh.new()
	line.top_radius = Units.mm(GUIDE_RADIUS_MM)
	line.bottom_radius = line.top_radius
	line.height = Units.mm(GUIDE_LENGTH_MM)
	line.radial_segments = 6
	line.rings = 0
	_guide.mesh = line
	for part: MeshInstance3D in _handles + [_guide]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.layers = 1 << (VISUAL_LAYER - 1)
		var material := ShaderMaterial.new()
		material.shader = shader
		material.render_priority = 10
		material.set_shader_parameter("roughness", ROUGHNESS)
		part.material_override = material
		add_child(part)


# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------
func get_mode() -> Mode:
	return _mode


## Ignored during a drag.
func set_mode(mode: Mode) -> void:
	if mode != _mode and not is_dragging():
		_mode = mode
		_hovered = NO_AXIS
		refresh()
		mode_changed.emit(mode)


func is_ctrl_held() -> bool:
	return _is_ctrl_held


## Arrows become stretch handles, and scale handles work on both sides. A drag goes on in the other way at once, from the shape
## as it was at the start.
func set_ctrl_held(is_held: bool) -> void:
	if is_held == _is_ctrl_held:
		return
	_is_ctrl_held = is_held
	if is_dragging() and _mode != Mode.ROTATE:
		_start_measuring()
		_moved = NAN
		drag_to_ray(_last_ray[0], _last_ray[1], _is_last_fine)
	refresh()


## True while an arrow resizes the shape instead of moving it.
func is_stretching() -> bool:
	return _mode == Mode.MOVE and _is_ctrl_held


## True while a scale handle moves both sides.
func is_symmetric() -> bool:
	return _mode == Mode.SCALE and _is_ctrl_held


func get_shape() -> StudioShape:
	return _shape


## The shape to change, drawn `lift_mm` higher than it is, or null for none.
func set_shape(shape: StudioShape, lift_mm: float = 0.0) -> void:
	if shape != _shape:
		cancel_drag()
		_hovered = NO_AXIS
	_shape = shape
	_lift_mm = lift_mm
	refresh()


func get_hovered_axis() -> int:
	return _hovered


func set_hovered_axis(axis: int) -> void:
	if axis != _hovered:
		_hovered = axis
		refresh()


func get_handle(axis: int) -> MeshInstance3D:
	return _handles[axis]


func get_guide() -> MeshInstance3D:
	return _guide


## Middle of the shape as it is drawn.
func get_middle_mm() -> Vector3:
	return _shape.pos_mm + Vector3(0.0, _lift_mm, 0.0)


## Direction of a handle.
func get_axis_direction(axis: int) -> Vector3:
	if is_stretching():
		var side: Vector3 = _shape.get_basis() * AXES[get_stretched_side(axis)]
		return side if side.dot(AXES[axis]) >= 0.0 else -side
	return _shape.get_basis() * AXES[axis] if _mode == Mode.SCALE else AXES[axis]


## Which side of the shape an arrow stretches: 0 to 2 for X, Y and Z of its size. For a turned shape it is the side that points
## most along the arrow. Each arrow has another one, also when two sides are as good.
func get_stretched_side(axis: int) -> int:
	var basis_mm: Basis = _shape.get_basis()
	var best: Array = SIDE_ORDERS[0]
	var best_fit: float = -1.0
	for order: Array in SIDE_ORDERS:
		var fit: float = 0.0
		for i: int in 3:
			fit += absf(basis_mm[order[i]][i])
		if fit > best_fit + 0.0001:
			best = order
			best_fit = fit
	return best[axis]


## Where the tip of a handle is, for a ring a point on it that is on no other ring.
func get_grip_mm(axis: int) -> Vector3:
	var size: float = get_handle_scale(_eye_mm)
	if _mode == Mode.ROTATE:
		return get_middle_mm() + _get_ring_zero(AXES[axis]).rotated(AXES[axis], PI * 0.25) * RING_RADIUS_MM * size
	return get_middle_mm() + get_axis_direction(axis) * SHAFT_TO_MM * size


func get_handle_scale(eye_mm: Vector3) -> float:
	return maxf(eye_mm.distance_to(get_middle_mm()) * SCALE_PER_MM, 0.01)


## Where the camera is. Keeps the handles at the same size on the screen.
func set_eye_mm(eye_mm: Vector3) -> void:
	if eye_mm != _eye_mm:
		_eye_mm = eye_mm
		if visible:
			refresh()


# ---------------------------------------------------------------------------
# Picking
# ---------------------------------------------------------------------------
## The handle that a ray from the camera meets first: { "axis", "distance_mm" }, with NO_AXIS when there is none.
func pick_ray(origin_mm: Vector3, direction: Vector3) -> Dictionary:
	var best: Dictionary = { "axis": NO_AXIS, "distance_mm": INF }
	if _shape == null:
		return best
	var size: float = get_handle_scale(origin_mm)
	var middle: Vector3 = get_middle_mm()
	for axis: int in 3:
		var along: Vector3 = get_axis_direction(axis)
		var distance_mm: float = INF
		if _mode == Mode.ROTATE:
			distance_mm = StudioRay.hit_torus(
				origin_mm, direction, middle, along, RING_RADIUS_MM * size, PICK_TUBE_MM * size
			)
		else:
			distance_mm = StudioRay.hit_segment(
				origin_mm, direction, middle + along * SHAFT_FROM_MM * size, middle + along * SHAFT_TO_MM * size,
				PICK_RADIUS_MM * size
			)
			if _mode == Mode.SCALE or _is_ctrl_held:
				var cube := Transform3D(_get_pose(along), middle + along * SHAFT_TO_MM * size)
				distance_mm = minf(distance_mm, StudioRay.hit_box(
					origin_mm, direction, cube, Vector3.ONE * PICK_CUBE_HALF_MM * size
				))
		if distance_mm < best["distance_mm"]:
			best = { "axis": axis, "distance_mm": distance_mm }
	return best


# ---------------------------------------------------------------------------
# Dragging
# ---------------------------------------------------------------------------
func is_dragging() -> bool:
	return _dragged != NO_AXIS


func get_dragged_axis() -> int:
	return _dragged


## True when the drag has changed something so far.
func has_moved() -> bool:
	return is_dragging() and _shape.to_dict() != _before.to_dict()


func begin_drag(axis: int, origin_mm: Vector3, direction: Vector3) -> bool:
	if _shape == null or _shape.locked or is_dragging() or axis < 0 or axis > 2:
		return false
	_middle_mm = get_middle_mm()
	_before = _shape.duplicate_shape()
	_moved = 0.0
	_angle = 0.0
	_dragged = axis
	_first_ray = [origin_mm, direction]
	_last_ray = _first_ray
	_is_last_fine = false
	_start_measuring()
	refresh()
	drag_started.emit(_shape.id, _mode, axis)
	return true


## The line or the ring of the drag, and where the first ray meets it.
func _start_measuring() -> void:
	_axis = get_axis_direction(_dragged)
	_side = get_stretched_side(_dragged) if is_stretching() else _dragged
	if _mode == Mode.ROTATE:
		_uses_tangent = absf(_first_ray[1].dot(_axis)) < FLAT_RING_COS
		_ring_arm = _get_ring_point(_first_ray[0], _first_ray[1])
	_grab = _measure(_first_ray[0], _first_ray[1])


## Changes the shape to where a ray points. `is_fine` is for small steps.
func drag_to_ray(origin_mm: Vector3, direction: Vector3, is_fine: bool = false) -> void:
	if not is_dragging():
		return
	_last_ray = [origin_mm, direction]
	_is_last_fine = is_fine
	var at: float = _measure(origin_mm, direction)
	if is_nan(at):
		return
	if is_nan(_grab):
		_grab = at
	if _mode == Mode.ROTATE:
		if _uses_tangent:
			_angle = at - _grab
		else:
			_angle += wrapf(at - _grab - _angle, -PI, PI)
		_apply(snappedf(rad_to_deg(_angle), ROTATE_FINE_STEP_DEG if is_fine else ROTATE_STEP_DEG))
	else:
		_apply(snappedf(at - _grab, MOVE_FINE_STEP_MM if is_fine else MOVE_STEP_MM))


func commit_drag() -> void:
	if not is_dragging():
		return
	var before: Dictionary = _before.to_dict()
	var after: Dictionary = _shape.to_dict()
	_end_drag()
	if after != before:
		drag_committed.emit(_shape.id, before, after)
	drag_ended.emit()


## Puts back everything as it was. False when nothing was dragged.
func cancel_drag() -> bool:
	if not is_dragging():
		return false
	if has_moved():
		_restore()
		shape_dragged.emit(_shape)
	_end_drag()
	drag_canceled.emit(_shape.id)
	drag_ended.emit()
	return true


func _end_drag() -> void:
	_dragged = NO_AXIS
	_before = null
	_moved = 0.0
	refresh()


func _restore() -> void:
	_shape.size_mm = _before.size_mm
	_shape.corner_radius_mm = _before.corner_radius_mm
	_shape.wall_thickness_mm = _before.wall_thickness_mm
	_shape.pos_mm = _before.pos_mm
	_shape.rot_deg = _before.rot_deg


func _apply(moved: float) -> void:
	if moved == _moved:
		return
	_moved = moved
	var old: Dictionary = _shape.to_dict()
	_restore()
	if _mode == Mode.ROTATE:
		_shape.rot_deg = turn(_before.rot_deg, _dragged, moved)
	elif _mode == Mode.MOVE and not is_stretching():
		_shape.pos_mm = _before.pos_mm + _axis * moved
	else:
		# Radius and wall come from the shape as it was, so they grow back when the size does
		var size: Vector3 = _before.size_mm
		size[_side] += moved * (2.0 if is_symmetric() else 1.0)
		_shape.size_mm = size
		if not is_symmetric():
			_shape.pos_mm = _before.pos_mm + _axis * (_shape.size_mm[_side] - _before.size_mm[_side]) * 0.5
	refresh()
	if _shape.to_dict() != old:
		shape_dragged.emit(_shape)


## Turns StudioShape.rot_deg by an angle around an axis of the print bed. Where this is the same as adding to one of the three
## angles, that is what it does, so usual turns have no rounding errors and 90 + 15 is 105, not 75 seen from behind.
static func turn(rot_deg: Vector3, axis: int, angle_deg: float) -> Vector3:
	var turned: Vector3 = rot_deg
	if (
		axis == Vector3.AXIS_Y or axis == Vector3.AXIS_X and rot_deg.y == 0.0
		or axis == Vector3.AXIS_Z and rot_deg.x == 0.0 and rot_deg.y == 0.0
	):
		turned[axis] += angle_deg
		return turned
	var old := Basis.from_euler(rot_deg * (PI / 180.0))
	var euler: Vector3 = (Basis(AXES[axis], deg_to_rad(angle_deg)) * old).orthonormalized().get_euler() * (180.0 / PI)
	# The same turn has two sets of angles. The one nearer to the old one is easier to read
	var other := Vector3(180.0 - euler.x, euler.y + 180.0, euler.z + 180.0)
	turned = euler if _get_change(rot_deg, euler) <= _get_change(rot_deg, other) else other
	for i: int in 3:
		var whole: float = roundf(turned[i])
		turned[i] = whole if absf(turned[i] - whole) < 0.005 else turned[i]
	return turned


static func _get_change(from: Vector3, to: Vector3) -> float:
	var change: float = 0.0
	for i: int in 3:
		change += absf(wrapf(to[i] - from[i], -180.0, 180.0))
	return change


## Where a ray points: mm along the axis, or radians around it. NAN when that cannot be told.
func _measure(origin_mm: Vector3, direction: Vector3) -> float:
	if _mode != Mode.ROTATE:
		return StudioRay.project_on_axis(origin_mm, direction, _middle_mm, _axis)
	if _uses_tangent:
		return StudioRay.project_on_axis(
			origin_mm, direction, _middle_mm + _ring_arm, _axis.cross(_ring_arm).normalized()
		) / _ring_arm.length()
	return StudioRay.get_angle_on_plane(origin_mm, direction, _middle_mm, _axis, _get_ring_zero(_axis))


## Where a ray meets the ring of the drag, from its middle.
func _get_ring_point(origin_mm: Vector3, direction: Vector3) -> Vector3:
	var size: float = get_handle_scale(origin_mm)
	var at_mm: float = StudioRay.hit_torus(
		origin_mm, direction, _middle_mm, _axis, RING_RADIUS_MM * size, PICK_TUBE_MM * size
	)
	if is_finite(at_mm):
		var arm: Vector3 = origin_mm + direction * at_mm - _middle_mm
		return arm - _axis * arm.dot(_axis)
	return _get_ring_zero(_axis) * RING_RADIUS_MM * size


## Any direction across an axis, always the same one.
static func _get_ring_zero(axis: Vector3) -> Vector3:
	return axis.cross(Vector3.BACK if absf(axis.y) > 0.5 else Vector3.UP).normalized()


## "Move X +12.00 mm", "Rotate Y +15°", "Scale Z 42.00 mm", with Ctrl "Stretch X 42.00 mm" or "Scale Z both sides 42.00 mm", and
## "" without a drag.
func get_readout_text() -> String:
	if not is_dragging():
		return ""
	match _mode:
		Mode.ROTATE:
			return tr("Rotate %s %s°") % [AXIS_NAMES[_dragged], "%+d" % roundi(_moved)]
		Mode.SCALE:
			var text: String = tr("Scale %s both sides %s mm") if is_symmetric() else tr("Scale %s %s mm")
			return text % [AXIS_NAMES[_dragged], "%.2f" % _shape.size_mm[_dragged]]
	if is_stretching():
		return tr("Stretch %s %s mm") % [AXIS_NAMES[_dragged], "%.2f" % _shape.size_mm[_side]]
	var moved_mm: float = _shape.pos_mm[_dragged] - _before.pos_mm[_dragged]
	return tr("Move %s %s mm") % [AXIS_NAMES[_dragged], "%+.2f" % moved_mm]


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------
## Puts the handles where the shape is.
func refresh() -> void:
	visible = _shape != null and not _shape.locked
	if not visible:
		return
	position = Units.mm_vec(get_middle_mm())
	var size: float = get_handle_scale(_eye_mm)
	var active: int = _dragged if is_dragging() else _hovered
	for axis: int in 3:
		var handle: MeshInstance3D = _handles[axis]
		handle.mesh = _both_sides_mesh if is_symmetric() else _meshes[Mode.SCALE if is_stretching() else _mode]
		handle.basis = _get_pose(get_axis_direction(axis)).scaled(Vector3.ONE * size)
		# During a drag, the other two are only in the way
		handle.visible = not is_dragging() or axis == _dragged
		_set_color(handle, ACTIVE_COLOR if axis == active else AXIS_COLORS[axis])
	_guide.visible = active != NO_AXIS
	if active != NO_AXIS:
		var pose: Basis = _get_pose(get_axis_direction(active))
		_guide.basis = Basis(pose.x * size, pose.y, pose.z * size)
		_set_color(_guide, Color(AXIS_COLORS[active], LINE_ALPHA))


static func _set_color(part: MeshInstance3D, color: Color) -> void:
	(part.material_override as ShaderMaterial).set_shader_parameter("color", color)


## Brings +Y, which all meshes point along, to a direction.
static func _get_pose(along: Vector3) -> Basis:
	var side: Vector3 = _get_ring_zero(along)
	return Basis(side, along, side.cross(along))


## With `is_double`, the same again on the other side.
static func _make_arrow_mesh(has_cube: bool, is_double: bool = false) -> ArrayMesh:
	var shaft := CylinderMesh.new()
	shaft.top_radius = Units.mm(SHAFT_RADIUS_MM)
	shaft.bottom_radius = shaft.top_radius
	shaft.height = Units.mm(SHAFT_TO_MM - SHAFT_FROM_MM)
	shaft.radial_segments = 16
	shaft.rings = 0
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.append_from(shaft, 0, _lift((SHAFT_FROM_MM + SHAFT_TO_MM) * 0.5))
	if has_cube:
		var cube := BoxMesh.new()
		cube.size = Units.mm_vec(Vector3.ONE * CUBE_HALF_MM * 2.0)
		surface.append_from(cube, 0, _lift(SHAFT_TO_MM))
		if is_double:
			surface.append_from(shaft, 0, _lift((SHAFT_FROM_MM + SHAFT_TO_MM) * -0.5))
			surface.append_from(cube, 0, _lift(-SHAFT_TO_MM))
	else:
		var tip := CylinderMesh.new()
		tip.top_radius = 0.0
		tip.bottom_radius = Units.mm(TIP_RADIUS_MM)
		tip.height = Units.mm(TIP_LENGTH_MM)
		tip.radial_segments = 24
		tip.rings = 0
		surface.append_from(tip, 0, _lift(SHAFT_TO_MM - TIP_LENGTH_MM * 0.5 + 1.0))
	return surface.commit()


static func _make_ring_mesh() -> TorusMesh:
	var ring := TorusMesh.new()
	ring.inner_radius = Units.mm(RING_RADIUS_MM - RING_TUBE_MM)
	ring.outer_radius = Units.mm(RING_RADIUS_MM + RING_TUBE_MM)
	ring.rings = 72
	ring.ring_segments = 10
	return ring


static func _lift(y_mm: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Units.mm_v3(0.0, y_mm, 0.0))
