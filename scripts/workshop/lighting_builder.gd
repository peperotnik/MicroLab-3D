class_name LightingBuilder
extends RefCounted
## Builds workshop environment, overhead ceiling fixture, workbench task lamp, and soft fill light.
## All positions and ranges are defined in millimeters (mm) and converted via Units.

## DAYLIGHT is the bright studio, DESK_LAMP an evening with the task lamp and little else.
enum Mode { DAYLIGHT, DESK_LAMP }

const CEILING_FIXTURE_SIZE_MM := Vector3(1200.0, 45.0, 240.0)
const CEILING_FIXTURE_POS_MM := Vector3(0.0, 2977.5, 0.0)
const CEILING_LIGHT_POS_MM := Vector3(0.0, 2900.0, 0.0)
const CEILING_LIGHT_RANGE_MM: float = 12000.0
const CEILING_LIGHT_ENERGY: float = 14.0
const CEILING_LIGHT_ATTENUATION: float = 0.5

const TASK_LAMP_POS_MM := Vector3(0.0, 1900.0, 40.0)
const TASK_LAMP_RANGE_MM: float = 7000.0
const TASK_LAMP_ENERGY: float = 20.0
const TASK_LAMP_ATTENUATION: float = 0.55

const FILL_LIGHT_POS_MM := Vector3(-1200.0, 1800.0, 1100.0)
const FILL_LIGHT_RANGE_MM: float = 11000.0
const FILL_LIGHT_ENERGY: float = 6.0
const FILL_LIGHT_ATTENUATION: float = 0.5

const AMBIENT_LIGHT_ENERGY: float = 0.55
const BACKGROUND_ENERGY: float = 1.0
const SSAO_RADIUS_MM: float = 180.0

## The exposure keeps even a white breadboard right under the task lamp below GLOW_HDR_THRESHOLD, and
## the white point sits just above it. So lit surfaces neither glow nor clip, only emissive parts do.
const TONEMAP_EXPOSURE: float = 0.62
const TONEMAP_WHITE: float = 2.1
const TASK_LAMP_SPECULAR: float = 0.4

## Only light brighter than the threshold glows. Bloom stays at 0 because any other value would add
## a haze of the whole picture, however dark it is.
const GLOW_HDR_THRESHOLD: float = 1.8
const GLOW_HDR_SCALE: float = 1.0
const GLOW_INTENSITY: float = 0.6
const GLOW_STRENGTH: float = 1.0
const GLOW_BLOOM: float = 0.0
## Weight of each blur level, narrow to wide.
const GLOW_LEVELS: Array[float] = [0.0, 0.6, 1.0, 0.6, 0.2, 0.0, 0.0]

## What differs between the modes. The warm lamp is no brighter than the white one, and with less light around it everything it
## shines on stays below the glow threshold too.
const MODE_VALUES: Dictionary = {
	Mode.DAYLIGHT: {
		"background_color": Color(0.64, 0.68, 0.74), "background_energy": BACKGROUND_ENERGY,
		"ambient_color": Color(0.88, 0.91, 0.96), "ambient_energy": AMBIENT_LIGHT_ENERGY,
		"fixture_energy": 2.2, "ceiling_energy": CEILING_LIGHT_ENERGY,
		"lamp_color": Color(0.98, 0.99, 1.0), "lamp_energy": TASK_LAMP_ENERGY, "lamp_angle": 54.0,
		"fill_color": Color(0.88, 0.93, 1.0), "fill_energy": FILL_LIGHT_ENERGY,
	},
	Mode.DESK_LAMP: {
		"background_color": Color(0.20, 0.17, 0.16), "background_energy": BACKGROUND_ENERGY,
		"ambient_color": Color(1.0, 0.84, 0.70), "ambient_energy": 0.42,
		"fixture_energy": 0.0, "ceiling_energy": 1.6,
		"lamp_color": Color(1.0, 0.80, 0.56), "lamp_energy": TASK_LAMP_ENERGY, "lamp_angle": 42.0,
		"fill_color": Color(1.0, 0.72, 0.48), "fill_energy": 2.6,
	},
}


static func build() -> Node3D:
	var lighting := Node3D.new()
	lighting.name = "Lighting"

	# WorldEnvironment — bright, clean electronics lab ambient lighting
	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = TONEMAP_EXPOSURE
	env.tonemap_white = TONEMAP_WHITE
	env.ssao_enabled = true
	env.ssao_radius = Units.mm(SSAO_RADIUS_MM)
	env.ssao_intensity = 0.85
	apply_glow(env)
	world_env.environment = env
	lighting.add_child(world_env)

	# Overhead ceiling light fixture mesh
	var fixture := MeshInstance3D.new()
	fixture.name = "CeilingFixture"
	var fixture_mesh := BoxMesh.new()
	fixture_mesh.size = Units.mm_vec(CEILING_FIXTURE_SIZE_MM)
	fixture.mesh = fixture_mesh
	var fixture_mat := StandardMaterial3D.new()
	fixture_mat.albedo_color = Color(0.96, 0.97, 0.99)
	fixture_mat.emission_enabled = true
	fixture_mat.emission = Color(1.0, 0.97, 0.92)
	fixture.material_override = fixture_mat
	fixture.position = Units.mm_vec(CEILING_FIXTURE_POS_MM)
	lighting.add_child(fixture)

	# Overhead ceiling OmniLight3D (scaled for 1 unit = 10 mm distances)
	var ceiling_light := OmniLight3D.new()
	ceiling_light.name = "CeilingLight"
	ceiling_light.position = Units.mm_vec(CEILING_LIGHT_POS_MM)
	ceiling_light.light_color = Color(1.0, 0.97, 0.92)
	ceiling_light.omni_range = Units.mm(CEILING_LIGHT_RANGE_MM)
	ceiling_light.omni_attenuation = CEILING_LIGHT_ATTENUATION
	ceiling_light.shadow_enabled = false
	lighting.add_child(ceiling_light)

	# Focused workbench task lamp (5000K crisp light, aimed straight down at ESD mat; warm in the evening)
	var task_lamp := SpotLight3D.new()
	task_lamp.name = "TaskLamp"
	task_lamp.position = Units.mm_vec(TASK_LAMP_POS_MM)
	task_lamp.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	task_lamp.light_specular = TASK_LAMP_SPECULAR
	task_lamp.spot_range = Units.mm(TASK_LAMP_RANGE_MM)
	task_lamp.spot_attenuation = TASK_LAMP_ATTENUATION
	task_lamp.spot_angle_attenuation = 0.65
	task_lamp.shadow_enabled = true
	task_lamp.shadow_blur = 1.5
	lighting.add_child(task_lamp)

	# Soft fill OmniLight3D so walls, floor corners, and bench front remain well-lit
	var fill_light := OmniLight3D.new()
	fill_light.name = "FillLight"
	fill_light.position = Units.mm_vec(FILL_LIGHT_POS_MM)
	fill_light.omni_range = Units.mm(FILL_LIGHT_RANGE_MM)
	fill_light.omni_attenuation = FILL_LIGHT_ATTENUATION
	fill_light.shadow_enabled = false
	lighting.add_child(fill_light)

	apply_mode(lighting, Mode.DAYLIGHT)
	return lighting


## Switches the lights of build().
static func apply_mode(lighting: Node3D, mode: Mode) -> void:
	var values: Dictionary = MODE_VALUES[mode]
	var env: Environment = (lighting.get_node("WorldEnvironment") as WorldEnvironment).environment
	env.background_color = values["background_color"]
	env.background_energy_multiplier = values["background_energy"]
	env.ambient_light_color = values["ambient_color"]
	env.ambient_light_energy = values["ambient_energy"]
	var fixture_mat := (lighting.get_node("CeilingFixture") as MeshInstance3D).material_override as StandardMaterial3D
	fixture_mat.emission_energy_multiplier = values["fixture_energy"]
	(lighting.get_node("CeilingLight") as OmniLight3D).light_energy = values["ceiling_energy"]
	var lamp := lighting.get_node("TaskLamp") as SpotLight3D
	lamp.light_color = values["lamp_color"]
	lamp.light_energy = values["lamp_energy"]
	lamp.spot_angle = values["lamp_angle"]
	var fill := lighting.get_node("FillLight") as OmniLight3D
	fill.light_color = values["fill_color"]
	fill.light_energy = values["fill_energy"]
	lighting.set_meta("mode", mode)


static func get_mode(lighting: Node3D) -> Mode:
	return lighting.get_meta("mode")


## Only emissive parts glow. Also for the Environment of the Enclosure Studio.
static func apply_glow(env: Environment) -> void:
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_normalized = false
	env.glow_hdr_threshold = GLOW_HDR_THRESHOLD
	env.glow_hdr_scale = GLOW_HDR_SCALE
	env.glow_intensity = GLOW_INTENSITY
	env.glow_strength = GLOW_STRENGTH
	env.glow_bloom = GLOW_BLOOM
	for i: int in GLOW_LEVELS.size():
		env.set_glow_level(i, GLOW_LEVELS[i])
