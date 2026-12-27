class_name EnclosurePreview
extends Node3D
## Draws the printed box around the perfboard on the bench. Only meshes: it has no colliders, so parts, pins and
## wires inside of it are picked as before.
##
## The box stands on the bench below the perfboard and turns with it. The workshop draws the circuit inside of it,
## see WorkbenchInteraction.set_seat_lifts_mm(), and parts on its lid and walls, see get_panel_pose().
##
## Building the closed solids takes longer than a frame. So while sizes change quickly, everything that is cheap follows at
## once (place of the box, parts on it, an EnclosureGhost instead of the solids), and the solids are built after a short
## pause, see Update.
##
## Instead of the classic box it can show the solids of the Enclosure Studio around the same circuit, see set_studio(). Then
## there is no ghost: the old solids stay until the new ones are there.

enum Mode { OFF, TRANSLUCENT, BASE_ONLY, EXPLODED, SOLID }
## When a new shape is built. NOW: at once. SOON: after REBUILD_DELAY_SEC without another change; the old solids stay for a
## single change, and the ghost takes over when more follow. DRAG: the same, but with the ghost from the start.
enum Update { NOW, SOON, DRAG }

const REBUILD_DELAY_SEC: float = 0.075

const EXPLODED_LIFT_MM: float = 45.0
## Render layer of the walls and the lid, on top of the usual one. LEDs inside of the box cast the shadows of this
## layer only, so that their light stays in it, see LightBehavior.
const SHADOW_LAYER: int = 1 << 10
## Filaments: name in project files -> [label, base, lid]. The lid is a little darker, so that the joint can be seen.
## All of them stay below the glow threshold right under the task lamp, see LightingBuilder.
const COLOR_PRESETS: Dictionary = {
	"matte_charcoal": ["Matte Charcoal", Color(0.17, 0.18, 0.20), Color(0.13, 0.14, 0.155)],
	"lab_white": ["Lab White", Color(0.78, 0.79, 0.78), Color(0.70, 0.71, 0.70)],
	"signal_amber": ["Signal Amber", Color(0.80, 0.42, 0.08), Color(0.70, 0.35, 0.06)],
	"deep_slate": ["Deep Slate", Color(0.45, 0.51, 0.57), Color(0.37, 0.44, 0.51)],
}
const DEFAULT_COLOR_PRESET: String = "deep_slate"
const TRANSLUCENT_ALPHA: float = 0.42
## Edges in the translucent preview, so that openings and standoffs can be told from the walls.
const EDGE_COLOR := Color(0.80, 0.86, 0.90, 0.55)
const ROUGHNESS: float = 0.78
## A ray that is nearly parallel to a face would move a part on it by any distance.
const MIN_FACE_COS: float = 0.03
const SPECULAR: float = 0.25

var _mode: Mode = Mode.OFF
var _color_preset: String = DEFAULT_COLOR_PRESET
var _base: MeshInstance3D
var _lid: MeshInstance3D
var _base_edges: MeshInstance3D
var _lid_edges: MeshInstance3D
## The classic box, or null.
var _solid: EnclosureMeshBuilder
## Where the solids come from instead of EnclosureMeshBuilder, or null.
var _studio: EnclosureStudioController = null
## What is drawn, from either of them.
var _base_mm: PackedVector3Array = []
var _lid_mm: PackedVector3Array = []
var _has_solids: bool = false
## What the current meshes were built from.
var _built_from: Array = []
var _build_count: int = 0
## The last layout that was shown.
var _layout: EnclosureLayout = null
## A shape that is not built yet, or [], and the time until it is.
var _pending_shape: Array = []
var _rebuild_in_sec: float = 0.0
var _ghost: EnclosureGhost = null
## Middle of the perfboard in the box of the current meshes.
var _built_board_mm: Vector3 = Vector3.ZERO


func _init() -> void:
	name = "EnclosurePreview"
	visible = false
	_base = _add_part(self, "Base")
	_lid = _add_part(self, "Lid")
	_base_edges = _add_part(_base, "BaseEdges")
	_lid_edges = _add_part(_lid, "LidEdges")
	for part: MeshInstance3D in [_base, _lid]:
		part.layers |= SHADOW_LAYER
	for edges: MeshInstance3D in [_base_edges, _lid_edges]:
		edges.material_override = make_line_material(EDGE_COLOR)
		edges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_process(false)
	_apply_mode()


func _process(delta: float) -> void:
	_rebuild_in_sec -= delta
	if _rebuild_in_sec <= 0.0:
		flush_rebuild()


func get_mode() -> Mode:
	return _mode


func set_mode(mode: Mode) -> void:
	_mode = mode
	flush_rebuild()
	_apply_mode()


func get_color_preset() -> String:
	return _color_preset


## A key of COLOR_PRESETS. Only the materials change, never the meshes.
func set_color_preset(preset: String) -> void:
	if COLOR_PRESETS.has(preset) and preset != _color_preset:
		_color_preset = preset
		_apply_mode()


## Shows the solids of the Studio from now on, or the classic box again with null. Call show_layout() afterwards.
func set_studio(studio: EnclosureStudioController) -> void:
	if studio == _studio:
		return
	_studio = studio
	_built_from = []
	_end_pending()


func is_studio_shown() -> bool:
	return _studio != null


## Everything of a layout that the solids depend on.
static func get_layout_shape(layout: EnclosureLayout) -> Array:
	return [
		layout.outer_size_mm, layout.params.to_dict(), layout.cutouts.duplicate(true), layout.standoffs_mm.duplicate(),
		layout.corner_r_mm,
	]


## Shows the box of a layout around a perfboard at this place on the bench. The meshes are only built again when
## the shape has changed, so moving the board costs nothing. `active_id` is the part that is being dragged, if any.
## `layout` must not change afterwards.
func show_layout(
	layout: EnclosureLayout, board_pos_mm: Vector3, update: Update = Update.NOW, active_id: String = ""
) -> void:
	if not layout.eligible:
		clear()
		return
	_layout = layout
	var shape: Array = _studio.get_build_key() if _studio != null else get_layout_shape(layout)
	rotation = Vector3(0.0, deg_to_rad(layout.board_rotation_deg), 0.0)
	position = Units.mm_vec(board_pos_mm - basis * _get_board_mm(layout))
	if shape == _built_from:
		_end_pending()
	elif update == Update.NOW or not _has_solids:
		_pending_shape = shape
		flush_rebuild()
	elif shape != _pending_shape:
		var is_first: bool = _pending_shape.is_empty()
		_pending_shape = shape
		_rebuild_in_sec = REBUILD_DELAY_SEC
		set_process(true)
		if _studio == null and (update == Update.DRAG or not is_first):
			_show_ghost(active_id)
	_place_solids()


## Builds the solids of the last layout now if they are still waiting. Returns true when it did.
func flush_rebuild() -> bool:
	if _pending_shape.is_empty():
		return false
	_built_from = _pending_shape
	_built_board_mm = _get_board_mm(_layout)
	_build_count += 1
	if _studio != null:
		_studio.flush_rebuild()
		_solid = null
		_base_mm = _studio.get_solid().base_triangles_mm
		_lid_mm = _studio.get_solid().lid_triangles_mm
	else:
		_solid = EnclosureMeshBuilder.build(_layout)
		_base_mm = _solid.base_triangles_mm
		_lid_mm = _solid.lid_triangles_mm
	_has_solids = true
	_base.mesh = EnclosureMeshBuilder.to_array_mesh(_base_mm)
	_lid.mesh = EnclosureMeshBuilder.to_array_mesh(_lid_mm)
	_base_edges.mesh = null
	_lid_edges.mesh = null
	_end_pending()
	_apply_mode()
	return true


## True while get_solid() is older than the last layout.
func is_rebuild_pending() -> bool:
	return not _pending_shape.is_empty()


func is_ghost_visible() -> bool:
	return _ghost != null and is_visible_in_tree()


## The last layout that was shown, or null without a box.
func get_layout() -> EnclosureLayout:
	return _layout


func _end_pending() -> void:
	_pending_shape = []
	set_process(false)
	if _ghost != null:
		remove_child(_ghost)
		_ghost.free()
		_ghost = null
		_apply_mode()
	_place_solids()


func _show_ghost(active_id: String) -> void:
	if _ghost == null:
		_ghost = EnclosureGhost.new()
		add_child(_ghost)
		_apply_mode()
	_ghost.show_layout(_layout, active_id)


static func _get_board_mm(layout: EnclosureLayout) -> Vector3:
	return Vector3(layout.board_pos_mm.x, 0.0, layout.board_pos_mm.z)


## The middle of the box moves with every wall. Solids of an older layout stay where they were around the board.
func _place_solids() -> void:
	var offset := Vector3.ZERO
	if not _pending_shape.is_empty():
		offset = Units.mm_vec(_get_board_mm(_layout) - _built_board_mm)
	_base.position = offset
	_lid.position = offset + Vector3(0.0, Units.mm(get_lid_lift_mm()), 0.0)


## How far the lid is above its place.
func get_lid_lift_mm() -> float:
	return EXPLODED_LIFT_MM if _mode == Mode.EXPLODED else 0.0


func is_lid_shown() -> bool:
	return _mode != Mode.OFF and _mode != Mode.BASE_ONLY


# ---------------------------------------------------------------------------
# Rays
# ---------------------------------------------------------------------------
## A point and a direction of the world as mm in the coordinates of the layout.
func to_box_mm(point_units: Vector3) -> Vector3:
	return Units.to_mm_v3(transform.affine_inverse() * point_units)


func to_box_direction(direction: Vector3) -> Vector3:
	return (transform.basis.inverse() * direction).normalized()


## Where a ray meets the plane of the outside of a face: { "hit": bool, "u_mm", "v_mm" }, with the meaning of PanelMount.
## From both sides, but not from its edge.
func intersect_face(face: String, ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	if _layout == null:
		return { "hit": false }
	var out: Vector3 = PanelMount.NORMALS[face]
	var origin_mm: Vector3 = to_box_mm(ray_origin_units)
	var direction: Vector3 = to_box_direction(ray_dir)
	if absf(direction.dot(out)) < MIN_FACE_COS:
		return { "hit": false }
	var surface_mm: float = _layout.outer_size_mm.y + get_lid_lift_mm() if face == "top" else absf(out.dot(_layout.outer_size_mm)) * 0.5
	var distance_mm: float = (surface_mm - origin_mm.dot(out)) / direction.dot(out)
	if distance_mm <= 0.0:
		return { "hit": false }
	var at: Vector2 = _layout.to_panel_point(face, PanelMount.flatten(face, origin_mm + direction * distance_mm))
	return { "hit": true, "u_mm": at.x, "v_mm": at.y, "distance_mm": distance_mm }


## The outside of the box that someone sees along a ray: { "hit": bool, "face", "u_mm", "v_mm" }. Without the floor, and
## without the lid while that is hidden.
func pick_face(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	var best: Dictionary = { "hit": false }
	if _layout == null or _mode == Mode.OFF:
		return best
	var direction: Vector3 = to_box_direction(ray_dir)
	# A lid that is lifted off is not part of the walls any more
	var wall_mm: float = _layout.outer_size_mm.y if _mode != Mode.EXPLODED and is_lid_shown() else _layout.get_rim_y_mm()
	var walls := AABB(
		Vector3(_layout.outer_size_mm.x * -0.5, 0.0, _layout.outer_size_mm.z * -0.5),
		Vector3(_layout.outer_size_mm.x, wall_mm, _layout.outer_size_mm.z)
	)
	for face: String in PanelMount.FACES:
		if face == "top" and not is_lid_shown() or direction.dot(PanelMount.NORMALS[face]) >= 0.0:
			continue
		var hit: Dictionary = intersect_face(face, ray_origin_units, ray_dir)
		if not hit["hit"] or hit["distance_mm"] >= best.get("distance_mm", INF):
			continue
		var at_mm: Vector2 = _layout.to_face_point(face, hit["u_mm"], hit["v_mm"])
		if PanelMount.flatten_box(face, walls).has_point(at_mm):
			best = hit
			best["face"] = face
	return best


## How far away a ray meets the box, in mm, or INF. Only while it cannot be seen through.
func get_blocking_distance_mm(ray_origin_units: Vector3, ray_dir: Vector3) -> float:
	if not visible or _layout == null or _mode == Mode.TRANSLUCENT or _ghost != null:
		return INF
	var size: Vector3 = _layout.outer_size_mm
	var rim_mm: float = _layout.get_rim_y_mm()
	var solids: Array[AABB] = [AABB(Vector3(size.x * -0.5, 0.0, size.z * -0.5), Vector3(size.x, rim_mm, size.z))]
	if _mode != Mode.BASE_ONLY:
		solids.append(AABB(Vector3(size.x * -0.5, rim_mm + get_lid_lift_mm(), size.z * -0.5), Vector3(size.x, size.y - rim_mm, size.z)))
	var origin_mm: Vector3 = to_box_mm(ray_origin_units)
	var nearest_mm: float = INF
	for solid: AABB in solids:
		var hit: Variant = solid.intersects_ray(origin_mm, to_box_direction(ray_dir))
		if hit != null:
			nearest_mm = minf(nearest_mm, origin_mm.distance_to(hit))
	return nearest_mm


## Where an entry of EnclosureLayout.panel_parts is in the world. Those on the lid move up with it.
func get_panel_pose(panel_part: Dictionary) -> Transform3D:
	var pos_mm: Vector3 = panel_part["pos_mm"]
	if panel_part["face"] == "top":
		pos_mm.y += get_lid_lift_mm()
	return transform * Transform3D(panel_part["basis"], Units.mm_vec(pos_mm))


## There is no box for this project.
func clear() -> void:
	_built_from = []
	_layout = null
	_solid = null
	_has_solids = false
	_base_mm = []
	_lid_mm = []
	_end_pending()
	_base.mesh = null
	_lid.mesh = null
	_base_edges.mesh = null
	_lid_edges.mesh = null
	_apply_mode()


## The classic box that is shown, in mm, or null. That of the Studio is EnclosureStudioController.get_solid().
func get_solid() -> EnclosureMeshBuilder:
	return _solid


func get_base() -> MeshInstance3D:
	return _base


func get_lid() -> MeshInstance3D:
	return _lid


## How many times the meshes were built.
func get_build_count() -> int:
	return _build_count


## Matte printed plastic. It never glows. The alpha of `color` only counts for a translucent one.
static func make_material(color: Color, translucent: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color if translucent else Color(color, 1.0)
	material.roughness = ROUGHNESS
	material.metallic_specular = SPECULAR
	material.emission_enabled = false
	if translucent:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


## Lines that look the same in any light. They stay far below the glow threshold.
static func make_line_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = make_material(color, true)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


static func _add_part(parent: Node3D, part_name: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	parent.add_child(part)
	return part


func _apply_mode() -> void:
	visible = _mode != Mode.OFF and _has_solids
	var translucent: bool = _mode == Mode.TRANSLUCENT
	var colors: Array = COLOR_PRESETS[_color_preset]
	_base.material_override = make_material(Color(colors[1], TRANSLUCENT_ALPHA), translucent)
	_lid.material_override = make_material(Color(colors[2], TRANSLUCENT_ALPHA), translucent)
	# Nothing is above the lid. The shadow map of the task lamp is too coarse for it: at some heights, a closed lid would be
	# in its own shadow, with a bright rim
	(_lid.material_override as StandardMaterial3D).disable_receive_shadows = not translucent
	for part: MeshInstance3D in [_base, _lid]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if translucent:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif _ghost != null:
			# The light of an LED stays in the box until the new solids are there
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_base_edges.visible = translucent
	_lid_edges.visible = translucent
	if translucent and _has_solids and _base_edges.mesh == null:
		_base_edges.mesh = EnclosureMeshBuilder.to_edge_mesh(_base_mm)
		_lid_edges.mesh = EnclosureMeshBuilder.to_edge_mesh(_lid_mm)
	var has_ghost_instead: bool = translucent and _ghost != null
	_base.visible = not has_ghost_instead
	_lid.visible = _mode != Mode.BASE_ONLY and not has_ghost_instead
	if _ghost != null:
		_ghost.set_look(
			Color(colors[1], TRANSLUCENT_ALPHA), Color(colors[2], TRANSLUCENT_ALPHA), _mode != Mode.BASE_ONLY, get_lid_lift_mm()
		)
	_place_solids()
