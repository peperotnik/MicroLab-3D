class_name BuzzerBehavior
extends ComponentBehavior
## An active piezo buzzer between POS and NEG. It plays its own frequency on a steady or PWM voltage, and that of
## tone() when a sketch drives it with one.

const STATE: StringName = &"buzzer"
const RING_IDLE_COLOR := Color(0.07, 0.074, 0.082)
const RING_ACTIVE_COLOR := Color(1.0, 0.45, 0.06)
const RING_EMISSION_ENERGY: float = 0.8

const WALL_HEIGHT_MM: float = 8.5
const LID_HEIGHT_MM: float = 9.2
const PORT_RADIUS_MM: float = 1.5
const DIAPHRAGM_HEIGHT_MM: float = 8.1
const RING_RADIUS_MM: float = 3.1

var is_active: bool = false
var tone: PiezoTonePlayer = null
var ring_material: StandardMaterial3D = null


func get_required_pins() -> PackedStringArray:
	return ["POS", "NEG"]


func has_top_label() -> bool:
	return false


## A black can whose lid has a sound port over the metal diaphragm, a "+" on the POS side and a thin ring that
## glows while the buzzer sounds.
func build_model(parent: Node3D) -> void:
	var dims: Vector3 = data.dimensions_mm
	var radius_mm: float = minf(dims.x, dims.z) * 0.5
	var wall := CylinderMesh.new()
	wall.top_radius = Units.mm(radius_mm)
	wall.bottom_radius = Units.mm(radius_mm)
	wall.height = Units.mm(WALL_HEIGHT_MM)
	wall.radial_segments = 48
	wall.cap_top = false
	wall.material = _get_plastic()
	PartMesh.add_node(parent, "BodyMesh", wall).position = Units.mm_v3(0.0, WALL_HEIGHT_MM * 0.5, 0.0)
	PartMesh.add_model(parent, data, _draw, "BuzzerLid")
	PartMesh.add_piece(parent, data, "BuzzerSoundHole", _draw_port)
	PartMesh.add_piece(parent, data, "Leads", _draw_leads)

	ring_material = StandardMaterial3D.new()
	ring_material.albedo_color = RING_IDLE_COLOR
	ring_material.roughness = 0.5
	PartMesh.add_piece(parent, data, "BuzzerRing", _draw_ring, ring_material)


## The leads are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


static func _get_plastic() -> Material:
	return PartMaterials.make(Color(0.024, 0.025, 0.028), 0.78)


## The upper edge and the lid, open around the port.
func _draw(body: PartMesh, silk: PartMesh) -> void:
	var radius: float = minf(data.dimensions_mm.x, data.dimensions_mm.z) * 0.5
	body.lathe(_get_plastic(), PackedVector2Array([
		Vector2(radius, WALL_HEIGHT_MM), Vector2(radius - 0.2, LID_HEIGHT_MM - 0.25),
		Vector2(radius - 0.55, LID_HEIGHT_MM), Vector2(PORT_RADIUS_MM + 0.15, LID_HEIGHT_MM),
		Vector2(PORT_RADIUS_MM, LID_HEIGHT_MM - 0.15),
	]), Vector3.ZERO, 48)
	# Clear of the space above the pin, next to the edge
	var mark := Vector3(-3.75, LID_HEIGHT_MM, 2.65)
	silk.mark(PartMaterials.silk(), Vector2(1.3, 0.32), mark)
	silk.mark(PartMaterials.silk(), Vector2(0.32, 1.3), mark)


## The walls of the port and the brass diaphragm at its bottom.
func _draw_port(port: PartMesh) -> void:
	port.lathe(PartMaterials.cavity(), PackedVector2Array([
		Vector2(PORT_RADIUS_MM, LID_HEIGHT_MM - 0.15), Vector2(PORT_RADIUS_MM, DIAPHRAGM_HEIGHT_MM),
		Vector2(PORT_RADIUS_MM - 0.3, DIAPHRAGM_HEIGHT_MM),
	]), Vector3.ZERO, 32)
	port.lathe(PartMaterials.make(Color(0.62, 0.47, 0.22), 0.6, 0.45), PackedVector2Array([
		Vector2(PORT_RADIUS_MM - 0.3, DIAPHRAGM_HEIGHT_MM), Vector2(0.6, DIAPHRAGM_HEIGHT_MM + 0.12),
		Vector2(0.0, DIAPHRAGM_HEIGHT_MM + 0.12),
	]), Vector3.ZERO, 32)


## Half sunk into the lid. Its crest is the highest point of the part.
func _draw_ring(ring: PartMesh) -> void:
	const STEPS: int = 6
	var half: float = data.dimensions_mm.y - LID_HEIGHT_MM
	var profile := PackedVector2Array()
	for step: int in STEPS + 1:
		var angle: float = PI * step / STEPS
		profile.append(Vector2(RING_RADIUS_MM + cos(angle) * half, LID_HEIGHT_MM + sin(angle) * half))
	ring.lathe(PartMaterials.black_plastic(), profile, Vector3.ZERO, 48)


## The pins are just outside of the can, so each lead steps out below its edge.
func _draw_leads(leads: PartMesh) -> void:
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		var inside := Vector3(pos_mm.x, 0.0, pos_mm.z) * 0.8
		leads.tube(PartMaterials.tin(), PackedVector3Array([
			inside + Vector3(0.0, pos_mm.y, 0.0), pos_mm - Vector3(pos_mm.x, 0.0, pos_mm.z).normalized() * 0.2,
			pos_mm - Vector3(0.0, 0.2, 0.0), Vector3(pos_mm.x, 0.0, pos_mm.z),
		]), 0.25, 10)


func attach_nodes(instance: ComponentInstance) -> void:
	tone = PiezoTonePlayer.create(_get_own_frequency_hz())
	instance.add_child(tone)


func _get_own_frequency_hz() -> float:
	return data.get_sim_float("frequency_hz", 2000.0)


## Sounds or silences the buzzer and lights its ring. Without a `tone_hz` it plays its own frequency. When
## headless only the state changes.
func set_active(active: bool, tone_hz: float = 0.0) -> void:
	is_active = active and not component.is_ghost
	# A buzzer that stops keeps its pitch, so it cannot chirp while it fades out
	if tone != null and is_active:
		tone.set_frequency_hz(tone_hz if tone_hz > 0.0 else _get_own_frequency_hz())
	if ring_material != null:
		ring_material.albedo_color = (
			RING_ACTIVE_COLOR if is_active else RING_IDLE_COLOR
		)
		ring_material.emission_enabled = is_active
		ring_material.emission = (
			RING_ACTIVE_COLOR if is_active else Color.BLACK
		)
		ring_material.emission_energy_multiplier = (
			RING_EMISSION_ENERGY if is_active else 0.0
		)
	if tone != null:
		tone.set_sounding(is_active)


func reset_visuals() -> void:
	set_active(false)


func get_peak_pins() -> PackedStringArray:
	return ["POS", "NEG"]


## A buzzer draws no current in this model: it sounds when POS is at least min_v above NEG. A
## floating pin, or two pins in separate circuits, have no voltage to compare and keep the buzzer silent. The pulses of PWM and tone()
## count with their peak voltage, so 3.3 V boards can drive it too; the reported voltage is the average.
func evaluate(solution: CircuitSolution) -> void:
	var pos: Dictionary = solution.get_pin_state(component.instance_id, "POS")
	var neg: Dictionary = solution.get_pin_state(component.instance_id, "NEG")
	var volts: float = 0.0
	var active: bool = false
	var difference_v: float = CircuitSolution.get_difference_v(pos, neg)
	if not is_nan(difference_v):
		volts = difference_v
		active = (
			float(solution.peaks_v[component.instance_id])
			>= data.get_sim_float("min_v", 2.0) - CircuitSolution.MIN_V_TOLERANCE_V
		)
	var tone_hz: float = _find_tone_hz(solution) if active else 0.0
	set_active(active, tone_hz)
	solution.report(STATE, component, {
		"active": active,
		"voltage_v": volts,
		"frequency_hz": (tone_hz if tone_hz > 0.0 else _get_own_frequency_hz()) if active else 0.0,
	})


## The tone on either pin, or 0.0. On NEG it sounds as well, while POS is on a supply.
func _find_tone_hz(solution: CircuitSolution) -> float:
	for pin_id: String in get_peak_pins():
		var root: String = solution.topology.find_pin(component.instance_id, pin_id)
		if solution.tones_hz.has(root):
			return solution.tones_hz[root]
	return 0.0


func cut_power(solution: CircuitSolution) -> void:
	set_active(false)
	solution.report(STATE, component, { "active": false, "voltage_v": 0.0, "frequency_hz": 0.0 })
