class_name SurfaceTextures
extends RefCounted
## Procedural PBR materials for the workshop surfaces: wood, ESD mat, concrete floor and lab walls.
## Every map is drawn on the calling thread (FastNoiseLite.get_image() -> ImageTexture) with fixed
## seeds, so the result is always the same and nothing is still running when the engine quits.
## Textures are laid out in mm with triplanar mapping. Materials are kept for the whole session.

## The wood and floor maps cover the whole surface once, so they have no seams or repeats.
const WOOD_SIZE_PX := Vector2i(256, 1024)
const WOOD_PERIOD_MM := Vector3(1400.0, 700.0, 700.0)
## Noise columns stretched along the grain to WOOD_SIZE_PX.x.
const WOOD_GRAIN_COLUMNS_PX: int = 64
const WOOD_RING_COUNT: float = 6.0
const WOOD_DARK_COLOR := Color(0.52, 0.35, 0.20)
const WOOD_LIGHT_COLOR := Color(0.75, 0.56, 0.36)

const FLOOR_SIZE_PX: int = 512
const FLOOR_SLAB_MM: float = 1000.0
const FLOOR_JOINT_TONE := Color(0.62, 0.62, 0.62)
const WALL_MOTTLE_PERIOD_MM: float = 6000.0

## Micro-grain is about one pixel wide, so its repeats show no seam.
const GRAIN_SIZE_PX: int = 256
const ESD_GRAIN_PERIOD_MM: float = 64.0
## Fibers 4 mm long and 0.25 mm wide.
const WOOD_FIBER_PERIOD_MM := Vector3(1024.0, 64.0, 64.0)
const FLOOR_GRAIN_PERIOD_MM: float = 200.0
const WALL_GRAIN_PERIOD_MM: float = 320.0

const ESD_COLOR := Color(0.13, 0.46, 0.52)
const FLOOR_COLOR := Color(0.43, 0.46, 0.50)
const WALL_COLOR := Color(0.76, 0.78, 0.82)

static var _materials: Dictionary = {}


static func get_wood_material() -> StandardMaterial3D:
	return _get_material("wood", _build_wood)


static func get_esd_material() -> StandardMaterial3D:
	return _get_material("esd", _build_esd)


## `room_size_mm` is the floor area covered by the slabs (y is unused).
static func get_floor_material(room_size_mm: Vector3) -> StandardMaterial3D:
	return _get_material("floor", _build_floor.bind(room_size_mm))


static func get_wall_material() -> StandardMaterial3D:
	return _get_material("wall", _build_wall)


static func _get_material(id: String, build: Callable) -> StandardMaterial3D:
	if not _materials.has(id):
		_materials[id] = build.call()
	return _materials[id] as StandardMaterial3D


static func _build_wood() -> StandardMaterial3D:
	var broad: PackedByteArray = _wood_noise(11, 0.006, 3).get_data()
	var fibre: PackedByteArray = _wood_noise(12, 0.30, 2).get_data()

	# Growth rings are the contour lines of the broad noise
	var ring := PackedFloat32Array()
	var colors := PackedByteArray()
	for i: int in 256:
		var level: float = float(i) / 255.0
		ring.append((0.5 + 0.5 * sin(level * TAU * WOOD_RING_COUNT)) * 0.55)
		var color: Color = WOOD_DARK_COLOR.lerp(WOOD_LIGHT_COLOR, level)
		colors.append_array(PackedByteArray([color.r8, color.g8, color.b8]))

	var tone := PackedByteArray()
	tone.resize(broad.size())
	var albedo := PackedByteArray()
	albedo.resize(broad.size() * 3)
	for i: int in broad.size():
		var level: int = int(ring[broad[i]] * 255.0 + fibre[i] * 0.45)
		tone[i] = level
		albedo[i * 3] = colors[level * 3]
		albedo[i * 3 + 1] = colors[level * 3 + 1]
		albedo[i * 3 + 2] = colors[level * 3 + 2]

	var tone_image: Image = Image.create_from_data(
		WOOD_SIZE_PX.x, WOOD_SIZE_PX.y, false, Image.FORMAT_L8, tone
	)
	var mat := _make_material(Color.WHITE, WOOD_PERIOD_MM)
	mat.albedo_texture = _to_texture(Image.create_from_data(
		WOOD_SIZE_PX.x, WOOD_SIZE_PX.y, false, Image.FORMAT_RGB8, albedo
	))
	# Dark grain is open and rougher than the light wood
	mat.roughness_texture = _to_texture(_remap(tone_image, 0.74, 0.54))
	var fiber: Image = _grain(13)
	_set_detail(mat, _remap(fiber, 0.84, 1.0), WOOD_FIBER_PERIOD_MM)
	mat.detail_normal = _to_normal_texture(fiber, 0.25)
	_set_normal(mat, tone_image, 0.8)
	return mat


static func _build_esd() -> StandardMaterial3D:
	var grain: Image = _grain(21)
	var mat := _make_material(ESD_COLOR, Vector3.ONE * ESD_GRAIN_PERIOD_MM)
	mat.albedo_texture = _to_texture(_remap(grain, 0.88, 1.0))
	mat.roughness_texture = _to_texture(_remap(grain, 0.94, 0.80))
	_set_normal(mat, grain, 0.3)
	return mat


static func _build_floor(room_size_mm: Vector3) -> StandardMaterial3D:
	var mottle: Image = _noise(31, 0.012, 5).get_image(FLOOR_SIZE_PX, FLOOR_SIZE_PX)
	var albedo: Image = _remap(mottle, 0.78, 1.0)
	_draw_joints(albedo, room_size_mm)

	var mat := _make_material(
		FLOOR_COLOR, Vector3(room_size_mm.x, room_size_mm.x, room_size_mm.z)
	)
	mat.albedo_texture = _to_texture(albedo)
	mat.roughness_texture = _to_texture(_remap(mottle, 0.84, 0.66))
	var grain: Image = _grain(32)
	_set_detail(mat, _remap(grain, 0.86, 1.0), Vector3.ONE * FLOOR_GRAIN_PERIOD_MM)
	mat.detail_normal = _to_normal_texture(grain, 0.7)
	return mat


static func _build_wall() -> StandardMaterial3D:
	var grain: Image = _grain(41)
	var mat := _make_material(WALL_COLOR, Vector3.ONE * WALL_GRAIN_PERIOD_MM)
	mat.albedo_texture = _to_texture(_remap(grain, 0.95, 1.0))
	mat.roughness_texture = _to_texture(_remap(grain, 0.96, 0.86))
	# The detail layer adds broad, barely visible roller marks
	var mottle: Image = _noise(42, 0.02, 3).get_image(GRAIN_SIZE_PX, GRAIN_SIZE_PX)
	_set_detail(mat, _remap(mottle, 0.94, 1.0), Vector3.ONE * WALL_MOTTLE_PERIOD_MM)
	_set_normal(mat, grain, 0.35)
	return mat


## `period_mm` is the size of one texture repeat along each axis, centered on the mesh.
static func _make_material(color: Color, period_mm: Vector3) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / Units.mm_vec(period_mm)
	mat.uv1_offset = Vector3.ONE * 0.5
	return mat


static func _set_normal(mat: StandardMaterial3D, height: Image, bump: float) -> void:
	mat.normal_enabled = true
	mat.normal_texture = _to_normal_texture(height, bump)


static func _set_detail(mat: StandardMaterial3D, tone: Image, period_mm: Vector3) -> void:
	mat.detail_enabled = true
	mat.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	mat.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	mat.detail_albedo = _to_texture(tone)
	mat.uv2_triplanar = true
	mat.uv2_scale = Vector3.ONE / Units.mm_vec(period_mm)
	mat.uv2_offset = Vector3.ONE * 0.5


static func _noise(noise_seed: int, frequency: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_type = (
		FastNoiseLite.FRACTAL_FBM if octaves > 1 else FastNoiseLite.FRACTAL_NONE
	)
	noise.fractal_octaves = octaves
	return noise


static func _grain(noise_seed: int) -> Image:
	return _noise(noise_seed, 0.35, 1).get_image(GRAIN_SIZE_PX, GRAIN_SIZE_PX)


## Noise stretched along the grain (texture X).
static func _wood_noise(noise_seed: int, frequency: float, octaves: int) -> Image:
	var image: Image = _noise(noise_seed, frequency, octaves).get_image(
		WOOD_GRAIN_COLUMNS_PX, WOOD_SIZE_PX.y
	)
	image.resize(WOOD_SIZE_PX.x, WOOD_SIZE_PX.y, Image.INTERPOLATE_BILINEAR)
	return image


## Greyscale copy with black mapped to `low` and white to `high` (`low` may be the larger one).
static func _remap(source: Image, low: float, high: float) -> Image:
	var table := PackedByteArray()
	for i: int in 256:
		table.append(roundi(lerpf(low, high, float(i) / 255.0) * 255.0))
	var bytes: PackedByteArray = source.get_data()
	for i: int in bytes.size():
		bytes[i] = table[bytes[i]]
	return Image.create_from_data(
		source.get_width(), source.get_height(), false, Image.FORMAT_L8, bytes
	)


## Thin dark control joints every FLOOR_SLAB_MM.
static func _draw_joints(image: Image, room_size_mm: Vector3) -> void:
	var size: Vector2i = image.get_size()
	for i: int in range(1, ceili(room_size_mm.x / FLOOR_SLAB_MM)):
		var x: int = roundi(float(i) * FLOOR_SLAB_MM / room_size_mm.x * size.x)
		image.fill_rect(Rect2i(x, 0, 1, size.y), FLOOR_JOINT_TONE)
	for i: int in range(1, ceili(room_size_mm.z / FLOOR_SLAB_MM)):
		var y: int = roundi(float(i) * FLOOR_SLAB_MM / room_size_mm.z * size.y)
		image.fill_rect(Rect2i(0, y, size.x, 1), FLOOR_JOINT_TONE)


static func _to_texture(image: Image) -> ImageTexture:
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _to_normal_texture(height: Image, bump: float) -> ImageTexture:
	var image: Image = height.duplicate() as Image
	image.bump_map_to_normal_map(bump)
	image.generate_mipmaps(true)
	return ImageTexture.create_from_image(image)
