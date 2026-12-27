class_name PartMaterials
extends RefCounted
## Materials shared by the detailed models of parts. None of them is emissive; a live LED has a material of
## its own. Metals stay rather rough, because a sharp highlight of the task lamp on a curved part would pass
## the glow threshold (see LightingBuilder). Never change one after it was made.

const GRAIN_SIZE_PX: int = 128
## Length and width of the brushed streaks.
const BRUSH_PERIOD_MM := Vector3(48.0, 6.0, 6.0)

static var _materials: Dictionary = {}


static func make(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var key: Array = [color, roughness, metallic]
	if not _materials.has(key):
		_materials[key] = _build(color, roughness, metallic)
	return _materials[key]


## Printed white markings.
static func silk() -> StandardMaterial3D:
	return make(Color(0.86, 0.88, 0.88), 0.7)


## The lacquer of a circuit board. It reflects less than plastic, so its color stays visible right under the
## task lamp.
static func solder_mask(color: Color, roughness: float) -> StandardMaterial3D:
	var key: Array = ["mask", color, roughness]
	if not _materials.has(key):
		_materials[key] = _build(color, roughness, 0.0)
		(_materials[key] as StandardMaterial3D).metallic_specular = 0.25
	return _materials[key]


## Cut edges of a circuit board and the walls of its holes.
static func board_edge() -> StandardMaterial3D:
	return make(Color(0.34, 0.31, 0.20), 0.8)


static func gold() -> StandardMaterial3D:
	return make(Color(0.93, 0.68, 0.26), 0.55, 0.5)


## Tinned pins, leads and solder.
static func tin() -> StandardMaterial3D:
	return make(Color(0.76, 0.77, 0.78), 0.6, 0.45)


## Stamped connector shells and button frames.
static func steel() -> StandardMaterial3D:
	return make(Color(0.64, 0.66, 0.69), 0.62, 0.5)


## Polished or plated turned parts: threads, nuts and levers.
static func chrome() -> StandardMaterial3D:
	return make(Color(0.72, 0.73, 0.75), 0.56, 0.55)


## Molded white plastic. White is the first to pass the glow threshold, hence rather gray and rough.
static func white_plastic() -> StandardMaterial3D:
	return make(Color(0.80, 0.81, 0.80), 0.72)


## Epoxy of chip packages.
static func epoxy() -> StandardMaterial3D:
	return make(Color(0.035, 0.036, 0.04), 0.55)


## Marking on chips and metal cans.
static func laser() -> StandardMaterial3D:
	return make(Color(0.42, 0.43, 0.44), 0.8)


static func black_plastic() -> StandardMaterial3D:
	return make(Color(0.022, 0.022, 0.025), 0.62)


## The dark inside of openings.
static func cavity() -> StandardMaterial3D:
	return make(Color(0.008, 0.008, 0.01), 1.0)


## Aluminum with fine streaks along X.
static func brushed() -> StandardMaterial3D:
	if not _materials.has("brushed"):
		var noise := FastNoiseLite.new()
		noise.seed = 41
		noise.frequency = 0.35
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		# Drawn on this thread, see SurfaceTextures
		var image: Image = noise.get_seamless_image(GRAIN_SIZE_PX, GRAIN_SIZE_PX)
		image.adjust_bcs(1.0, 0.35, 1.0)
		image.adjust_bcs(1.55, 1.0, 1.0)
		image.generate_mipmaps()
		var streaks: ImageTexture = ImageTexture.create_from_image(image)
		var material: StandardMaterial3D = _build(Color(0.70, 0.71, 0.73), 0.85, 0.5)
		material.albedo_texture = streaks
		material.roughness_texture = streaks
		material.uv1_triplanar = true
		material.uv1_scale = Vector3.ONE / Units.mm_vec(BRUSH_PERIOD_MM)
		_materials["brushed"] = material
	return _materials["brushed"]


## Tinted clear plastic. Whatever is inside shows through, so give it something to show.
static func translucent(color: Color, roughness: float) -> StandardMaterial3D:
	var key: Array = ["translucent", color, roughness]
	if not _materials.has(key):
		_materials[key] = _build(color, roughness, 0.0)
		(_materials[key] as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return _materials[key]


static func _build(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material
