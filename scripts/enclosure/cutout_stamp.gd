class_name CutoutStamp
extends Node3D
## The opening that follows the cursor over the outside of the enclosure in Stamp Mode: green where it can be cut, red where
## it cannot. A child of the EnclosurePreview, so it moves with the box. It has no colliders: the preview works out where a
## ray meets a face.
##
## WorkbenchInteraction owns it and only exists while stamping.

const STEP_MM: float = 0.5
const VALID_COLOR := Color(0.20, 0.72, 0.36, 0.95)
const INVALID_COLOR := Color(0.80, 0.20, 0.17, 0.95)
const FILL_ALPHA: float = 0.38
const LINE_MM: float = 0.7
const CIRCLE_SIDES: int = 40
## In front of the face, and of the outlines that EnclosureGhost draws there.
const GAP_MM: float = 0.3

var _preview: EnclosurePreview
## A cutout without ID, face and place.
var _template: Dictionary = {}
var _face: String = ""
var _at := Vector2.ZERO
var _reason: String = ""
var _fill := MeshInstance3D.new()
var _outline := MeshInstance3D.new()


func _init(preview: EnclosurePreview) -> void:
	name = "CutoutStamp"
	_preview = preview
	for part: MeshInstance3D in [_fill, _outline]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
	visible = false


func get_template() -> Dictionary:
	return _template.duplicate()


func set_template(template: Dictionary) -> void:
	_template = template.duplicate()
	refresh()


## Follows a ray of the world to the nearest face, on a grid of STEP_MM. Hidden beside the box.
func move_to_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> void:
	var hit: Dictionary = _preview.pick_face(ray_origin_units, ray_dir)
	if not hit["hit"]:
		leave()
		return
	var at: Vector2 = Vector2(hit["u_mm"], hit["v_mm"]).snappedf(STEP_MM)
	if hit["face"] != _face or at != _at:
		_face = hit["face"]
		_at = at
		refresh()


## The cursor is not over the box any more.
func leave() -> void:
	_face = ""
	visible = false


func is_on_face() -> bool:
	return not _face.is_empty()


func is_valid() -> bool:
	return is_on_face() and _reason.is_empty()


## Why the opening cannot be here, or "".
func get_reason() -> String:
	return _reason


## The opening as an entry for EnclosureParams.manual_cutouts, but without an ID.
func get_cutout() -> Dictionary:
	var cutout: Dictionary = _template.duplicate()
	cutout.merge({ "face": _face, "u_mm": _at.x, "v_mm": _at.y })
	return cutout


## Checks the place again and draws the opening there.
func refresh() -> void:
	var layout: EnclosureLayout = _preview.get_layout()
	if layout == null or not is_on_face() or _face == "top" and not _preview.is_lid_shown():
		leave()
		return
	var cutout: Dictionary = get_cutout()
	_reason = layout.check_manual_cutout(cutout)
	visible = true
	var lift_mm: float = _preview.get_lid_lift_mm() if _face == "top" else 0.0
	var basis: Basis = PanelMount.get_face_basis(_face)
	position = Units.mm_vec(
		layout.to_outer_surface(_face, layout.to_face_point(_face, _at.x, _at.y)) + basis.y * GAP_MM + Vector3(0.0, lift_mm, 0.0)
	)
	transform.basis = basis
	_draw(cutout)
	var color: Color = VALID_COLOR if is_valid() else INVALID_COLOR
	_fill.material_override = EnclosurePreview.make_line_material(Color(color, FILL_ALPHA))
	_outline.material_override = EnclosurePreview.make_line_material(color)


func _draw(cutout: Dictionary) -> void:
	var fill := SurfaceTool.new()
	var outline := SurfaceTool.new()
	for tool: SurfaceTool in [fill, outline]:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
	var size_mm: Vector2 = EnclosureCutouts.get_size_mm(cutout)
	var line_mm: float = minf(LINE_MM, minf(size_mm.x, size_mm.y) * 0.3)
	if cutout["shape"] == EnclosureCutouts.CIRCLE:
		_add_shape(fill, outline, _make_circle(size_mm.x * 0.5), _make_circle(size_mm.x * 0.5 - line_mm))
	else:
		var area := Rect2(size_mm * -0.5, size_mm)
		var is_vent: bool = cutout["shape"] == EnclosureCutouts.VENT_GRID
		for rect: Rect2 in (EnclosureCutouts.get_slots(cutout, area) if is_vent else [area] as Array[Rect2]):
			_add_shape(fill, outline, _make_rect(rect), _make_rect(rect.grow(-line_mm)))
	_fill.mesh = fill.commit()
	_outline.mesh = outline.commit()


static func _make_circle(radius_mm: float) -> PackedVector2Array:
	var ring: PackedVector2Array = []
	for i: int in CIRCLE_SIDES:
		ring.append(Vector2.from_angle(TAU * i / CIRCLE_SIDES) * radius_mm)
	return ring


static func _make_rect(area: Rect2) -> PackedVector2Array:
	return [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]


## Fills a ring, and draws a line between it and the one inside of it. Clockwise from outside, as Godot draws triangles.
static func _add_shape(
	fill: SurfaceTool, outline: SurfaceTool, ring: PackedVector2Array, inner: PackedVector2Array
) -> void:
	var middle: Vector2 = (ring[0] + ring[ring.size() >> 1]) * 0.5
	for i: int in ring.size():
		var j: int = (i + 1) % ring.size()
		_add_triangle(fill, middle, ring[i], ring[j])
		_add_triangle(outline, inner[i], ring[i], ring[j])
		_add_triangle(outline, inner[i], ring[j], inner[j])


static func _add_triangle(tool: SurfaceTool, a: Vector2, b: Vector2, c: Vector2) -> void:
	for point: Vector2 in [a, b, c]:
		tool.add_vertex(Units.mm_v3(point.x, 0.0, point.y))
