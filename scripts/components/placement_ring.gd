class_name PlacementRing
extends MeshInstance3D
## Soft ring that spreads on the surface where a part was put down, and is gone after a moment. It has no collider, casts no
## shadow and is no brighter than paper, so it never glows.

const LIFT_MM: float = 0.5
const MIN_BAND_MM: float = 4.0
const BAND_RATIO: float = 0.14
## How far the ring starts inside and ends outside the circle around the part.
const START_RATIO: float = 0.72
const END_RATIO: float = 1.25
const MIN_RADIUS_MM: float = 6.0
const SPREAD_SEC: float = 0.28
const SEGMENTS: int = 64
const COLOR := Color(0.96, 0.92, 0.82)
const START_ALPHA: float = 0.75

var _material := StandardMaterial3D.new()
var _radius_mm: float = MIN_RADIUS_MM


## Puts a ring under the part. It starts after delay_sec and frees itself. Null where nothing is animated.
static func spawn(comp: ComponentInstance, delay_sec: float) -> PlacementRing:
	if comp == null or comp.is_ghost or not comp.can_animate():
		return null
	var ring := PlacementRing.new()
	var size_mm: Vector3 = comp.component_data.dimensions_mm
	ring._radius_mm = maxf(MIN_RADIUS_MM, Vector2(size_mm.x, size_mm.z).length() * 0.5)
	comp.add_child(ring)
	ring._play(delay_sec)
	return ring


func _init() -> void:
	name = "PlacementRing"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	position = Units.mm_v3(0.0, LIFT_MM, 0.0)
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.vertex_color_use_as_albedo = true
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = _material


func _play(delay_sec: float) -> void:
	_set_progress(0.0)
	visible = false
	var tween: Tween = create_tween()
	tween.tween_interval(delay_sec)
	tween.tween_callback(show)
	tween.tween_method(_set_progress, 0.0, 1.0, SPREAD_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(queue_free)


func _set_progress(progress: float) -> void:
	_material.albedo_color = Color(COLOR, START_ALPHA * (1.0 - progress))
	mesh = _build_mesh(_radius_mm * lerpf(START_RATIO, END_RATIO, progress), maxf(MIN_BAND_MM, _radius_mm * BAND_RATIO))


## Flat band that fades out toward both of its edges.
static func _build_mesh(radius_mm: float, band_mm: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for i: int in SEGMENTS + 1:
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / SEGMENTS)
		for edge: int in 3:
			verts.append(Units.mm_vec(out * (radius_mm + band_mm * (edge - 1) * 0.5)))
			colors.append(Color(1.0, 1.0, 1.0, 1.0 if edge == 1 else 0.0))
		if i < SEGMENTS:
			for edge: int in 2:
				var a: int = i * 3 + edge
				indices.append_array(PackedInt32Array([a, a + 3, a + 1, a + 1, a + 3, a + 4]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var ring := ArrayMesh.new()
	ring.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return ring
