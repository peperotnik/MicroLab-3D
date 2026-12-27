class_name RgbLedBehavior
extends LightBehavior
## An RGB LED with the anodes R, G and B and a common cathode, GND.

const CHANNELS: PackedStringArray = ["R", "G", "B"]
const CHANNEL_COLORS: Dictionary = {
	"R": Color(1.0, 0.0, 0.0),
	"G": Color(0.0, 1.0, 0.0),
	"B": Color(0.0, 0.0, 1.0),
}
const OFF_COLOR := Color(0.90, 0.92, 0.95, 0.55)
const LIT_ALPHA: float = 0.80

## Brightness of the channels, x = R, y = G, z = B, each 0.0-1.0.
var intensities: Vector3 = Vector3.ZERO


func get_required_pins() -> PackedStringArray:
	return ["R", "G", "B", "GND"]


func _get_off_color() -> Color:
	return OFF_COLOR


## The rim is flat next to R, the first lead.
func _get_flat_side() -> float:
	return -1.0


## Inside the lens the four leads lean into one row. The common cathode carries the cup with the three chips.
func _draw_lead_frame(body: PartMesh, _silk: PartMesh) -> void:
	const TOPS_MM: Dictionary = { "R": -1.55, "GND": -0.1, "G": 0.95, "B": 1.75 }
	var tin: Material = PartMaterials.tin()
	var base := Vector3(0.0, FLANGE_MM, 0.0)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		var top_x: float = TOPS_MM[pin["id"]]
		var is_common: bool = pin["type"] == "gnd"
		var row_z: float = 0.0 if is_common else pos_mm.z * 0.3
		body.tube(tin, PackedVector3Array([
			base + Vector3(pos_mm.x, 0.0, pos_mm.z), base + Vector3(pos_mm.x, 0.8, pos_mm.z),
			base + Vector3(top_x, 2.4, row_z), base + Vector3(top_x, 3.2 if is_common else 4.0, row_z),
		]), 0.23, 8)
		if not is_common:
			body.box(tin, Vector3(0.5, 0.35, 0.6), base + Vector3(top_x, 4.1, row_z), 0.08)
	var cup: Vector3 = base + Vector3(-0.1, 3.1, 0.0)
	_draw_cup(body, cup, 0.95)
	for i: int in CHANNELS.size():
		body.box(
			PartMaterials.make((CHANNEL_COLORS[CHANNELS[i]] as Color).lerp(Color.GRAY, 0.55), 0.6),
			Vector3(0.28, 0.16, 0.28), cup + Vector3((i - 1) * 0.36, 0.58, 0.0)
		)


## The active channels are summed into one emissive color and one light color.
func set_state(channel_levels: Vector3, overcurrent: bool = false) -> void:
	intensities = (
		Vector3.ZERO if component.is_ghost else channel_levels.clamp(Vector3.ZERO, Vector3.ONE)
	)
	var peak: float = maxf(intensities.x, maxf(intensities.y, intensities.z))
	is_lit = peak > 0.0
	is_overcurrent = is_lit and overcurrent

	# Hue is carried by the color and overall brightness by the energy multiplier.
	var hue: Color = get_mixed_color()
	if is_lit:
		hue = Color(hue.r / peak, hue.g / peak, hue.b / peak)

	if bulb_material != null:
		bulb_material.emission_enabled = is_lit
		if is_lit:
			var tint: Color = hue.lightened(0.18)
			bulb_material.albedo_color = Color(tint.r, tint.g, tint.b, LIT_ALPHA)
			bulb_material.emission = hue
			bulb_material.emission_energy_multiplier = peak * (
				OVERCURRENT_EMISSION_ENERGY if is_overcurrent else EMISSION_ENERGY
			)
		else:
			bulb_material.albedo_color = OFF_COLOR
			bulb_material.emission = Color.BLACK
			bulb_material.emission_energy_multiplier = 0.0

	if light != null and is_instance_valid(light):
		light.visible = is_lit
		if is_lit:
			light.light_color = hue
			light.light_energy = peak * (
				OVERCURRENT_LIGHT_ENERGY if is_overcurrent else LIGHT_ENERGY
			)
			light.omni_range = Units.mm(
				OVERCURRENT_LIGHT_RANGE_MM if is_overcurrent else LIGHT_RANGE_MM
			)


## Additive blend of the R, G and B channels at their current intensities.
func get_mixed_color() -> Color:
	var mixed := Color(0.0, 0.0, 0.0)
	var weights: Dictionary = {
		"R": intensities.x, "G": intensities.y, "B": intensities.z,
	}
	for channel: String in CHANNEL_COLORS:
		mixed += (CHANNEL_COLORS[channel] as Color) * float(weights[channel])
	return Color(minf(mixed.r, 1.0), minf(mixed.g, 1.0), minf(mixed.b, 1.0))


func reset_visuals() -> void:
	set_state(Vector3.ZERO)


func get_junctions() -> Array[Dictionary]:
	var junctions: Array[Dictionary] = []
	for channel: String in CHANNELS:
		junctions.append({ "anode": channel, "cathode": "GND", "curve": make_curve() })
	return junctions


func evaluate(solution: CircuitSolution) -> void:
	var junctions: Dictionary = solution.junctions.get(component.instance_id, {})
	var any_lit: bool = false
	var any_overcurrent: bool = false
	var levels := Vector3.ZERO
	for i: int in range(CHANNELS.size()):
		var state: Dictionary = junctions.get(CHANNELS[i], {})
		any_lit = any_lit or bool(state.get("lit", false))
		any_overcurrent = any_overcurrent or bool(state.get("overcurrent", false))
		levels[i] = float(state.get("brightness", 0.0))
	set_state(levels, any_overcurrent)
	solution.report(STATE, component, {
		"lit": any_lit, "overcurrent": any_overcurrent, "channels": junctions,
	})


func cut_power(solution: CircuitSolution) -> void:
	set_state(Vector3.ZERO)
	solution.report(STATE, component, { "lit": false, "overcurrent": false, "channels": {} })
