class_name LedBehavior
extends LightBehavior
## A single-color LED between the pins A and K.

const OVERLOAD_TINT := Color(1.0, 0.62, 0.18)
const OFF_ALPHA: float = 0.66
const LIT_ALPHA: float = 0.92


func _get_off_color() -> Color:
	return get_off_color(data.get_sim_color("color", DEFAULT_COLOR))


static func get_off_color(color: Color) -> Color:
	return Color(color.darkened(0.45), OFF_ALPHA)


## The thin end of the anode at -X, and the cathode at +X, which carries the cup with the chip.
func _draw_lead_frame(body: PartMesh, _silk: PartMesh) -> void:
	var tin: Material = PartMaterials.tin()
	var base := Vector3(0.0, FLANGE_MM, 0.0)
	body.box(tin, Vector3(0.5, 3.6, 0.5), base + Vector3(-1.27, 1.8, 0.0))
	body.prism(tin, PackedVector2Array([
		Vector2(-1.52, -0.25), Vector2(-0.75, -0.2), Vector2(-0.75, 0.2), Vector2(-1.52, 0.25),
	]), 0.7, base + Vector3(0.0, 3.6, 0.0))
	body.box(tin, Vector3(0.5, 2.7, 0.5), base + Vector3(1.27, 1.35, 0.0))
	body.box(tin, Vector3(1.75, 1.0, 0.5), base + Vector3(0.645, 3.2, 0.0), 0.1)
	var cup: Vector3 = base + Vector3(0.35, 3.7, 0.0)
	_draw_cup(body, cup, 0.85)
	var chip := cup + Vector3(0.0, 0.6, 0.0)
	body.box(PartMaterials.make(Color(0.30, 0.24, 0.10), 0.6), Vector3(0.4, 0.2, 0.4), chip)
	# The bond wire
	body.tube(PartMaterials.gold(), PackedVector3Array([
		chip, chip + Vector3(-0.35, 0.65, 0.0), base + Vector3(-0.8, 4.85, 0.0),
		base + Vector3(-1.05, 4.3, 0.0),
	]), 0.05, 6)


## `brightness` (0.0-1.0) scales glow and light energy of a normally lit LED.
func set_state(
	lit: bool,
	overcurrent: bool = false,
	custom_color: Variant = null,
	brightness: float = 1.0
) -> void:
	var level: float = clampf(brightness, 0.0, 1.0)
	var active_lit: bool = lit and not component.is_ghost
	is_lit = active_lit
	is_overcurrent = active_lit and overcurrent

	var base_col: Color = data.get_sim_color("color", DEFAULT_COLOR)
	if custom_color is Color:
		base_col = custom_color as Color

	if bulb_material != null:
		if not active_lit:
			bulb_material.albedo_color = get_off_color(base_col)
			bulb_material.emission_enabled = false
			bulb_material.emission = Color.BLACK
			bulb_material.emission_energy_multiplier = 0.0
		elif is_overcurrent:
			var overload_col: Color = base_col.lerp(OVERLOAD_TINT, 0.55)
			bulb_material.albedo_color = Color(overload_col.lightened(0.25), LIT_ALPHA)
			bulb_material.emission_enabled = true
			bulb_material.emission = overload_col
			bulb_material.emission_energy_multiplier = OVERCURRENT_EMISSION_ENERGY
		else:
			bulb_material.albedo_color = Color(base_col.lightened(0.18), LIT_ALPHA)
			bulb_material.emission_enabled = true
			bulb_material.emission = base_col
			bulb_material.emission_energy_multiplier = EMISSION_ENERGY * level

	if light != null and is_instance_valid(light):
		if not active_lit:
			light.visible = false
		elif is_overcurrent:
			var overload_col: Color = base_col.lerp(OVERLOAD_TINT, 0.55)
			light.light_color = overload_col
			light.light_energy = OVERCURRENT_LIGHT_ENERGY
			light.omni_range = Units.mm(OVERCURRENT_LIGHT_RANGE_MM)
			light.visible = true
		else:
			light.light_color = base_col
			light.light_energy = LIGHT_ENERGY * level
			light.omni_range = Units.mm(LIGHT_RANGE_MM)
			light.visible = true


func reset_visuals() -> void:
	set_state(false)


func get_junctions() -> Array[Dictionary]:
	return [{ "anode": "A", "cathode": "K", "curve": make_curve() }]


func evaluate(solution: CircuitSolution) -> void:
	var junctions: Dictionary = solution.junctions.get(component.instance_id, {})
	if not junctions.has("A"):
		set_state(false)
		return
	var state: Dictionary = junctions["A"]
	set_state(
		bool(state["lit"]), bool(state["overcurrent"]), null, float(state["brightness"])
	)
	solution.report(STATE, component, state)


func cut_power(solution: CircuitSolution) -> void:
	set_state(false)
	solution.report(STATE, component, {
		"lit": false,
		"overcurrent": false,
		"anode_v": 0.0,
		"cathode_v": 0.0,
		"series_resistance_ohm": 0.0,
		"current_a": 0.0,
		"brightness": 0.0,
	})
