class_name ButtonBehavior
extends ComponentBehavior
## A tactile button. While simulating, a click latches it and joins all its pins.

const PRESS_TRAVEL_MM: float = 0.5
const CAP_RELEASED_COLOR := Color(0.030, 0.031, 0.036)
const CAP_PRESSED_COLOR := Color(0.16, 0.68, 0.48)

const BODY_HEIGHT_MM: float = 3.3
const COVER_HEIGHT_MM: float = 0.3
const CAP_RADIUS_MM: float = 1.72
## Its foot stays inside the body, pressed or not.
const CAP_HEIGHT_MM: float = 2.0
const LEG_THICKNESS_MM: float = 0.25

var is_pressed: bool = false
var cap: MeshInstance3D = null
var cap_material: StandardMaterial3D = null
var cap_rest_y_mm: float = 0.0


func has_top_label() -> bool:
	return false


## Black body, metal cover held by four rivets, the round plunger on a node of its own, and four legs that
## come out of the front and rear sides.
func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	cap_rest_y_mm = data.dimensions_mm.y - CAP_HEIGHT_MM * 0.5
	cap_material = StandardMaterial3D.new()
	cap_material.albedo_color = CAP_RELEASED_COLOR
	cap_material.roughness = 0.55
	cap = PartMesh.add_piece(parent, data, "ButtonCapMesh", _draw_cap, cap_material)
	cap.position = Units.mm_v3(0.0, cap_rest_y_mm, 0.0)


## The legs are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var black: Material = PartMaterials.black_plastic()
	var depth: float = dims.z - LEG_THICKNESS_MM * 2.0
	body.box(black, Vector3(dims.x, 0.5, depth), Vector3(0.0, 0.25, 0.0))
	body.box(black, Vector3(dims.x, BODY_HEIGHT_MM - 0.3, depth), Vector3(0.0, (BODY_HEIGHT_MM + 0.3) * 0.5, 0.0), 0.12)
	var cover := Vector2(dims.x - 0.3, depth - 0.1)
	body.rounded(
		PartMaterials.brushed(), cover, 0.4, COVER_HEIGHT_MM, Vector3(0.0, BODY_HEIGHT_MM, 0.0), 0.08
	)
	var cover_top: float = BODY_HEIGHT_MM + COVER_HEIGHT_MM
	# The plunger goes through a hole in the cover
	silk.disc(PartMaterials.cavity(), CAP_RADIUS_MM + 0.18, 0.0, Vector3(0.0, cover_top, 0.0), 32)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			body.cylinder(
				black, 0.42, 0.24, Vector3(x * (cover.x * 0.5 - 0.62), cover_top + 0.12, z * (cover.y * 0.5 - 0.62)),
				0.12, 14
			)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		var outer: float = signf(pos_mm.z) * dims.z * 0.5
		var tin: Material = PartMaterials.tin()
		body.box(
			tin, Vector3(0.7, pos_mm.y + 0.3, LEG_THICKNESS_MM),
			Vector3(pos_mm.x, (pos_mm.y + 0.3) * 0.5, outer - signf(outer) * LEG_THICKNESS_MM * 0.5), 0.08
		)


## Around its middle, because that is where the node sits.
func _draw_cap(piece: PartMesh) -> void:
	piece.cylinder(PartMaterials.black_plastic(), CAP_RADIUS_MM, CAP_HEIGHT_MM, Vector3.ZERO, 0.14, 32)


func set_pressed(pressed: bool) -> void:
	is_pressed = pressed and not component.is_ghost
	if cap != null:
		cap.position.y = Units.mm(cap_rest_y_mm - PRESS_TRAVEL_MM if is_pressed else cap_rest_y_mm)
	if cap_material != null:
		if is_pressed:
			cap_material.albedo_color = CAP_PRESSED_COLOR
			cap_material.emission_enabled = true
			cap_material.emission = Color(0.18, 0.85, 0.58)
			cap_material.emission_energy_multiplier = 0.7
		else:
			cap_material.albedo_color = CAP_RELEASED_COLOR
			cap_material.emission_enabled = false
			cap_material.emission = Color.BLACK
			cap_material.emission_energy_multiplier = 0.0


func reset_visuals() -> void:
	set_pressed(false)


func sync_controls(simulator: CircuitSimulator) -> void:
	set_pressed(simulator.is_button_pressed(component.instance_id))


## The two sides are internal_nets; pressing the button joins them.
func get_live_pin_groups(simulator: CircuitSimulator) -> Array[PackedStringArray]:
	if not simulator.is_button_pressed(component.instance_id):
		return []
	var pin_ids := PackedStringArray()
	for pin: Dictionary in data.pins:
		pin_ids.append(pin["id"])
	return [pin_ids]


func get_switch_pin_groups() -> Array[PackedStringArray]:
	var pin_ids := PackedStringArray()
	for pin: Dictionary in data.pins:
		pin_ids.append(pin["id"])
	return [pin_ids]
