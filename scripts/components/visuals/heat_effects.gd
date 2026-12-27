class_name HeatEffects
extends Node3D
## What too much current does to the look of a part: thin smoke while it overheats, then one dark puff, and black burn marks that
## stay until the simulation stops. A board that only lost a pin is charred around that pin. Nothing of it is saved, and the
## materials of the part are never touched: the soot lies over them.

const SMOKE_COUNT: int = 9
const SMOKE_SEC: float = 1.5
const BURST_COUNT: int = 16
const BURST_SEC: float = 1.7
const RISE_MIN_MM_S: float = 14.0
const RISE_MAX_MM_S: float = 26.0
const LIFT_MM_S2: float = 8.0
const SPREAD_DEG: float = 12.0
const BURST_SPREAD_DEG: float = 38.0
const BURST_SPEED_SHARE: float = 1.9
const START_SCALE: float = 0.3
const END_SCALE: float = 1.35
const BURST_SCALE: float = 2.1
## How far apart the wisps start, as a share of the width of the part.
const SOURCE_SHARE: float = 0.22
const MAX_SOURCE_MM: float = 6.0
const PIN_SOURCE_MM: float = 0.8
const SMOKE_COLOR := Color(0.62, 0.62, 0.64, 0.30)
const BURST_COLOR := Color(0.16, 0.15, 0.15, 0.62)
const SOOT_COLOR := Color(0.022, 0.018, 0.016, 0.82)
## The edge is so soft that only the middle half looks black. That has to show around the plug of a wire.
const SCORCH_SIZE_MM: float = 10.0
## As much of it has to lie on the board, as a share of its size.
const SCORCH_ON_BOARD_SHARE: float = 0.33
const SCORCH_LIFT_MM: float = 0.12

static var _soot: StandardMaterial3D = null
static var _scorch_mesh: QuadMesh = null

var smoke: CPUParticles3D
var burst: CPUParticles3D
var is_charred: bool = false

var _part: ComponentInstance
var _sooted: Array[GeometryInstance3D] = []
## Burned pin -> its mark.
var _scorches: Dictionary = {}


static func create(part: ComponentInstance) -> HeatEffects:
	var effects := HeatEffects.new()
	effects.name = "HeatEffects"
	effects._part = part
	effects.smoke = _make_smoke("Smoke", SMOKE_COUNT, SMOKE_SEC, SMOKE_COLOR, END_SCALE)
	effects.burst = _make_smoke("Burst", BURST_COUNT, BURST_SEC, BURST_COLOR, BURST_SCALE)
	effects.burst.one_shot = true
	effects.burst.explosiveness = 0.85
	effects.burst.spread = BURST_SPREAD_DEG
	effects.burst.initial_velocity_max *= BURST_SPEED_SHARE
	effects.add_child(effects.smoke)
	effects.add_child(effects.burst)
	return effects


static func _make_smoke(node_name: String, count: int, sec: float, color: Color, end_scale: float) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.name = node_name
	# World space: smoke always rises, also from a board that is turned over
	particles.top_level = true
	particles.emitting = false
	particles.mesh = SolderSmoke.get_wisp_mesh()
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.amount = count
	particles.lifetime = sec
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.direction = Vector3.UP
	particles.spread = SPREAD_DEG
	particles.initial_velocity_min = Units.mm(RISE_MIN_MM_S)
	particles.initial_velocity_max = Units.mm(RISE_MAX_MM_S)
	particles.gravity = Units.mm_v3(0.0, LIFT_MM_S2, 0.0)
	particles.angle_max = 360.0
	var growth := Curve.new()
	growth.max_value = maxf(end_scale, 1.0)
	growth.add_point(Vector2(0.0, START_SCALE))
	growth.add_point(Vector2(1.0, end_scale))
	particles.scale_amount_curve = growth
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.6, 1.0])
	fade.colors = PackedColorArray([
		Color(color, 0.0), color, Color(color, color.a * 0.5), Color(color, 0.0),
	])
	particles.color_ramp = fade
	return particles


## `state` comes from ThermalModel.get_state().
func show_state(state: Dictionary) -> void:
	var stage: ThermalModel.Stage = state["stage"]
	var burned_pins: PackedStringArray = state["burned_pins"]
	var is_pin_only: bool = not burned_pins.is_empty() or not (state["hot_pins"] as PackedStringArray).is_empty()
	_place_smoke(burned_pins + (state["hot_pins"] as PackedStringArray) if is_pin_only else PackedStringArray())
	smoke.emitting = float(state["temperature_c"]) >= ThermalModel.OVERHEAT_C
	if stage != ThermalModel.Stage.BURNED_OUT:
		return
	for pin_id: String in burned_pins:
		if not _scorches.has(pin_id):
			_add_scorch(pin_id)
			burst.restart()
	if burned_pins.is_empty() and not is_charred:
		_char_part()
		burst.restart()


## Above the last of these pins, or in the middle of the part.
func _place_smoke(pin_ids: PackedStringArray) -> void:
	var data: ComponentData = _part.component_data
	var at_mm := Vector3(0.0, data.dimensions_mm.y, 0.0)
	var radius_mm: float = minf(minf(data.dimensions_mm.x, data.dimensions_mm.z) * SOURCE_SHARE, MAX_SOURCE_MM)
	if not pin_ids.is_empty():
		at_mm = data.get_pin(pin_ids[-1])["pos_mm"]
		radius_mm = PIN_SOURCE_MM
	var root: Node3D = _part.get_node("VisualRoot")
	for particles: CPUParticles3D in [smoke, burst]:
		particles.global_transform = Transform3D(Basis.IDENTITY, root.global_transform * Units.mm_vec(at_mm))
		particles.emission_sphere_radius = Units.mm(radius_mm)


## Soot over every mesh of the part.
func _char_part() -> void:
	is_charred = true
	for node: Node in _part.get_node("VisualRoot").find_children("*", "GeometryInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh != null and mesh.material_overlay == null:
			mesh.material_overlay = _get_soot()
			_sooted.append(mesh)


func _add_scorch(pin_id: String) -> void:
	var mark := MeshInstance3D.new()
	mark.name = "Scorch"
	mark.mesh = _get_scorch_mesh()
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pos_mm: Vector3 = _part.get_behavior().get_burn_mark_mm(pin_id)
	var size_mm: Vector3 = _part.component_data.dimensions_mm
	var room_mm: Vector2 = (Vector2(size_mm.x, size_mm.z) * 0.5 - Vector2.ONE * SCORCH_SIZE_MM * SCORCH_ON_BOARD_SHARE).maxf(0.0)
	pos_mm.x = clampf(pos_mm.x, -room_mm.x, room_mm.x)
	pos_mm.z = clampf(pos_mm.z, -room_mm.y, room_mm.y)
	mark.position = Units.mm_vec(pos_mm + Vector3(0.0, SCORCH_LIFT_MM, 0.0))
	_part.get_node("VisualRoot").add_child(mark)
	_scorches[pin_id] = mark


## As new again. Call it before this node goes.
func restore() -> void:
	smoke.emitting = false
	burst.emitting = false
	for mesh: GeometryInstance3D in _sooted:
		if is_instance_valid(mesh):
			mesh.material_overlay = null
	_sooted.clear()
	for mark: MeshInstance3D in _scorches.values():
		if is_instance_valid(mark):
			mark.queue_free()
	_scorches.clear()
	is_charred = false


static func _get_soot() -> StandardMaterial3D:
	if _soot == null:
		_soot = StandardMaterial3D.new()
		_soot.albedo_color = SOOT_COLOR
		_soot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_soot.roughness = 1.0
		_soot.metallic_specular = 0.05
		# Over a clear lens too, which is drawn in the same pass
		_soot.render_priority = 1
	return _soot


## A black spot with a soft edge that lies on the board.
static func _get_scorch_mesh() -> QuadMesh:
	if _scorch_mesh == null:
		var material: StandardMaterial3D = _get_soot().duplicate()
		material.albedo_texture = (SolderSmoke.get_wisp_mesh().material as StandardMaterial3D).albedo_texture
		material.albedo_color = Color(SOOT_COLOR, 1.0)
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_scorch_mesh = QuadMesh.new()
		_scorch_mesh.orientation = PlaneMesh.FACE_Y
		_scorch_mesh.size = Units.mm_vec2(Vector2.ONE * SCORCH_SIZE_MM)
		_scorch_mesh.material = material
	return _scorch_mesh
