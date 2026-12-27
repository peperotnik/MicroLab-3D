class_name PowerSourceBehavior
extends ComponentBehavior
## A supply that holds its power and GND pins at fixed voltages. Batteries and bench supplies, whose specs have an internal
## resistance, are sources between two pins instead and may stand on top of each other, see get_supply().

const MA_PER_A: float = 1000.0

var indicator_material: StandardMaterial3D = null


func build_accents(parent: Node3D) -> void:
	var dims: Vector3 = data.dimensions_mm
	var pwr_led := MeshInstance3D.new()
	pwr_led.name = "PowerIndicatorLED"
	var led_cyl := CylinderMesh.new()
	led_cyl.top_radius = Units.mm(1.5)
	led_cyl.bottom_radius = Units.mm(1.5)
	led_cyl.height = Units.mm(0.8)
	led_cyl.radial_segments = 16
	pwr_led.mesh = led_cyl
	pwr_led.position = Units.mm_v3(dims.x * 0.32, dims.y + 0.4, -dims.z * 0.28)
	pwr_led.material_override = make_indicator()
	parent.add_child(pwr_led)


## A new, unlit material for the power LED, which set_indicator() lights up.
func make_indicator() -> StandardMaterial3D:
	indicator_material = StandardMaterial3D.new()
	indicator_material.roughness = 0.22
	set_indicator(false)
	return indicator_material


func set_indicator(active: bool, shorted: bool = false) -> void:
	if indicator_material == null:
		return
	if not active or component.is_ghost:
		indicator_material.albedo_color = Color(0.18, 0.28, 0.22)
		indicator_material.emission_enabled = false
		indicator_material.emission = Color.BLACK
		indicator_material.emission_energy_multiplier = 0.0
	elif shorted:
		var red_col := Color(1.0, 0.20, 0.18)
		indicator_material.albedo_color = red_col
		indicator_material.emission_enabled = true
		indicator_material.emission = red_col
		indicator_material.emission_energy_multiplier = 3.5
	else:
		var green_col := Color(0.18, 0.92, 0.45)
		indicator_material.albedo_color = green_col
		indicator_material.emission_enabled = true
		indicator_material.emission = green_col
		indicator_material.emission_energy_multiplier = 2.6


func reset_visuals() -> void:
	set_indicator(false)


## simulation.pin_voltages wins. Other power pins carry voltage_v and other GND pins 0 V.
func get_rails() -> Dictionary:
	var pin_voltages: Dictionary = data.simulation.get("pin_voltages", {})
	var rails: Dictionary = {}
	for pin: Dictionary in data.pins:
		var pin_id: String = pin["id"]
		if pin_voltages.has(pin_id):
			rails[pin_id] = maxf(float(pin_voltages[pin_id]), 0.0)
		elif pin["type"] == CircuitGraph.TYPE_POWER:
			rails[pin_id] = data.get_sim_float("voltage_v", 5.0)
		elif pin["type"] == CircuitGraph.TYPE_GND:
			rails[pin_id] = 0.0
	return rails


## The pin with the highest voltage and the one at 0 V.
func get_supply() -> Dictionary:
	if not data.specs.has("r_int_ohm"):
		return {}
	var rails: Dictionary = get_rails()
	var pos: String = ""
	var neg: String = ""
	for pin_id: String in rails:
		if rails[pin_id] <= 0.0:
			neg = pin_id
		elif pos.is_empty() or rails[pin_id] > rails[pos]:
			pos = pin_id
	if pos.is_empty() or neg.is_empty():
		return {}
	return {
		"pos": pos, "neg": neg, "volts": rails[pos], "ohm": data.specs["r_int_ohm"],
		"max_a": float(data.specs.get("max_current_ma", CircuitSource.DEFAULT_MAX_A * MA_PER_A)) / MA_PER_A,
	}


func evaluate(_solution: CircuitSolution) -> void:
	set_indicator(true)


func cut_power(_solution: CircuitSolution) -> void:
	set_indicator(true, true)
