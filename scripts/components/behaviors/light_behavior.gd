class_name LightBehavior
extends ComponentBehavior
## Shared by the LEDs: a glowing bulb and the light it casts.

## Key of the LED states in CircuitSolution.
const STATE: StringName = &"led"
const DEFAULT_COLOR := Color(1.0, 0.16, 0.16)
const DEFAULT_FORWARD_V: float = 2.0
const LIGHT_RANGE_MM: float = 120.0
const OVERCURRENT_LIGHT_RANGE_MM: float = 160.0
const EMISSION_ENERGY: float = 4.5
const OVERCURRENT_EMISSION_ENERGY: float = 8.5
const LIGHT_ENERGY: float = 2.8
const OVERCURRENT_LIGHT_ENERGY: float = 5.0

const LENS_RADIUS_MM: float = 2.5
const LENS_ROUGHNESS: float = 0.42
const LENS_SPECULAR: float = 0.35
const RIM_HEIGHT_MM: float = 1.0
## Underside of the lens. The leads below it are long enough for the plug of a wire and the wire's turn.
const FLANGE_MM: float = 11.2
const LEAD_WIDTH_MM: float = 0.5
const WIRE_EXIT_RADIUS_MM: float = 4.8
## Distance of the flat side of the rim from the middle.
const FLAT_X_MM: float = 2.55

var bulb_material: StandardMaterial3D = null
var light: OmniLight3D = null
var is_lit: bool = false
var is_overcurrent: bool = false


func has_top_label() -> bool:
	return false


func get_wire_exit_radius_mm() -> float:
	return WIRE_EXIT_RADIUS_MM


## A clear lens on long leads, over the lead frame, which shows through it. The lens glows, so each LED has
## its own material.
func build_model(parent: Node3D) -> void:
	PartMesh.add_piece(parent, data, "Leads", _draw_leads)
	PartMesh.add_model(parent, data, _draw_lead_frame, "LeadFrame")
	bulb_material = StandardMaterial3D.new()
	bulb_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bulb_material.albedo_color = _get_off_color()
	bulb_material.roughness = LENS_ROUGHNESS
	bulb_material.metallic_specular = LENS_SPECULAR
	PartMesh.add_piece(parent, data, "LEDBulbMesh", _draw_lens, bulb_material)


## The leads are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


## The junction of one LED chip.
func make_curve() -> DiodeCurve:
	return DiodeCurve.new(data.get_sim_float("forward_v", DEFAULT_FORWARD_V))


## The lens while the LED is dark.
func _get_off_color() -> Color:
	return data.get_sim_color("color", DEFAULT_COLOR)


## On which side the rim of the lens is cut flat: 1.0 = +X, -1.0 = -X.
func _get_flat_side() -> float:
	return 1.0


## Straight leads from the bench up to the lens.
func _draw_leads(leads: PartMesh) -> void:
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		leads.box(
			PartMaterials.tin(), Vector3(LEAD_WIDTH_MM, FLANGE_MM, LEAD_WIDTH_MM),
			Vector3(pos_mm.x, FLANGE_MM * 0.5, pos_mm.z)
		)


## What is inside the lens. Its heights count from FLANGE_MM.
func _draw_lead_frame(_body: PartMesh, _silk: PartMesh) -> void:
	pass


## Only the outside of the lens: a rim with a flat side, a barrel and a dome. Faces inside would show.
func _draw_lens(lens: PartMesh) -> void:
	const SIDES: int = 48
	var paint: Material = PartMaterials.silk()
	var radius: float = LENS_RADIUS_MM
	var base := Vector3(0.0, FLANGE_MM, 0.0)
	var barrel_top: float = data.dimensions_mm.y - FLANGE_MM - radius
	var rim: float = data.dimensions_mm.x * 0.5
	var edge: float = 0.15
	lens.lathe(paint, PackedVector2Array([
		Vector2(radius, RIM_HEIGHT_MM), Vector2(radius, barrel_top),
	]), base, SIDES)
	lens.dome(paint, radius, base + Vector3(0.0, barrel_top, 0.0), SIDES, 14)
	var flat: float = _get_flat_side()
	for i: int in SIDES:
		var corners: Array[Array] = []
		for step: int in 2:
			var dir := Vector3(cos(TAU * (i + step) / SIDES), 0.0, sin(TAU * (i + step) / SIDES))
			var out: Vector3 = dir * rim
			var normal: Vector3 = dir
			if out.x * flat > FLAT_X_MM:
				out.x = FLAT_X_MM * flat
				normal = Vector3(flat, 0.0, 0.0)
			corners.append([base + out, normal, base + dir * radius])
		var a: Vector3 = corners[0][0]
		var b: Vector3 = corners[1][0]
		var normal_a: Vector3 = corners[0][1]
		var normal_b: Vector3 = corners[1][1]
		var side := Vector3(0.0, RIM_HEIGHT_MM - edge, 0.0)
		var top := Vector3(0.0, RIM_HEIGHT_MM, 0.0)
		lens.curved_quad(paint, a, b, b + side, a + side, normal_a, normal_b)
		lens.curved_quad(
			paint, a + side, b + side, b - normal_b * edge + top, a - normal_a * edge + top,
			(normal_a + Vector3.UP).normalized(), (normal_b + Vector3.UP).normalized()
		)
		lens.curved_quad(
			paint, a - normal_a * edge + top, b - normal_b * edge + top, (corners[1][2] as Vector3) + top,
			(corners[0][2] as Vector3) + top, Vector3.UP, Vector3.UP
		)
		lens.curved_quad(paint, a, b, base, base, Vector3.DOWN, Vector3.DOWN)


## The cup that holds the chips and throws their light up, on top of a lead.
func _draw_cup(body: PartMesh, base_mm: Vector3, radius_mm: float) -> void:
	body.lathe(PartMaterials.tin(), PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(radius_mm * 0.7, 0.0), Vector2(radius_mm, 0.35), Vector2(radius_mm, 1.0),
		Vector2(radius_mm - 0.12, 1.0), Vector2(radius_mm * 0.55, 0.5), Vector2(0.0, 0.5),
	]), base_mm, 20)


func attach_nodes(instance: ComponentInstance) -> void:
	light = OmniLight3D.new()
	light.name = "LEDLight"
	light.position = Units.mm_v3(0.0, lerpf(FLANGE_MM, data.dimensions_mm.y, 0.65), 0.0)
	light.light_color = data.get_sim_color("color", DEFAULT_COLOR)
	light.light_energy = LIGHT_ENERGY
	light.omni_range = Units.mm(LIGHT_RANGE_MM)
	light.omni_attenuation = 0.7
	light.shadow_enabled = false
	light.shadow_caster_mask = EnclosurePreview.SHADOW_LAYER
	light.visible = false
	instance.add_child(light)
