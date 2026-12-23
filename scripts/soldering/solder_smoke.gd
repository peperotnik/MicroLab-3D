class_name SolderSmoke
extends CPUParticles3D
## One short puff of smoke rising from a freshly soldered pad. Frees itself when it is finished.
## Visual only: it has no colliders and casts no shadow.

const WISP_COUNT: int = 5
const WISP_SEC: float = 0.72
## All wisps start within the first part of the puff.
const BURST: float = 0.8
const WISP_SIZE_MM: float = 6.0
const START_SCALE: float = 0.35
const START_RADIUS_MM: float = 0.5
const RISE_SPEED_MIN_MM_S: float = 18.0
const RISE_SPEED_MAX_MM_S: float = 32.0
const LIFT_MM_S2: float = 12.0
const SPREAD_DEG: float = 14.0
const SMOKE_COLOR := Color(0.80, 0.82, 0.86)
const MAX_ALPHA: float = 0.41
## Opacity later in the puff, so that it thins out slowly instead of vanishing.
const LATE_ALPHA: float = 0.24
const TEXTURE_SIZE_PX: int = 32

static var _wisp_mesh: QuadMesh = null


static func create() -> SolderSmoke:
	var smoke := SolderSmoke.new()
	smoke.name = "SolderSmoke"
	# World space: smoke always rises, also from a board that is turned over
	smoke.top_level = true
	smoke.mesh = _get_wisp_mesh()
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.amount = WISP_COUNT
	smoke.lifetime = WISP_SEC
	smoke.explosiveness = BURST
	smoke.one_shot = true
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = Units.mm(START_RADIUS_MM)
	smoke.direction = Vector3.UP
	smoke.spread = SPREAD_DEG
	smoke.initial_velocity_min = Units.mm(RISE_SPEED_MIN_MM_S)
	smoke.initial_velocity_max = Units.mm(RISE_SPEED_MAX_MM_S)
	smoke.gravity = Units.mm_v3(0.0, LIFT_MM_S2, 0.0)
	smoke.angle_max = 360.0

	var growth := Curve.new()
	growth.add_point(Vector2(0.0, START_SCALE))
	growth.add_point(Vector2(1.0, 1.0))
	smoke.scale_amount_curve = growth
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.65, 1.0])
	fade.colors = PackedColorArray([
		Color(SMOKE_COLOR, 0.0), Color(SMOKE_COLOR, MAX_ALPHA),
		Color(SMOKE_COLOR, LATE_ALPHA), Color(SMOKE_COLOR, 0.0),
	])
	smoke.color_ramp = fade
	smoke.finished.connect(smoke.queue_free)
	return smoke


## Camera-facing quad with a soft round spot, shared by all puffs.
static func _get_wisp_mesh() -> QuadMesh:
	if _wisp_mesh != null:
		return _wisp_mesh
	var image := Image.create_empty(TEXTURE_SIZE_PX, TEXTURE_SIZE_PX, false, Image.FORMAT_RGBA8)
	var center: float = (TEXTURE_SIZE_PX - 1) * 0.5
	for y: int in range(TEXTURE_SIZE_PX):
		for x: int in range(TEXTURE_SIZE_PX):
			var edge: float = Vector2(x - center, y - center).length() / center
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, smoothstep(1.0, 0.0, edge)))
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	_wisp_mesh = QuadMesh.new()
	_wisp_mesh.size = Units.mm_vec2(Vector2.ONE * WISP_SIZE_MM)
	_wisp_mesh.material = material
	return _wisp_mesh
