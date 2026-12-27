extends SceneTree
## Headless tests for the detailed models of boards, power parts and the OLED: they stay inside the size of the part, leave room
## for the plugs of wires, do not glow, and share their meshes.
## Run: godot --headless --path . --script res://tests/test_board_models.gd
## Exit code 0 = all passed, 1 = failure.

const PARTS: Dictionary = {
	"esp32_s3_devkitc": "Esp32S3Behavior",
	"stm32_bluepill": "BluePillBehavior",
	"arduino_nano": "ArduinoNanoBehavior",
	"arduino_uno": "ArduinoUnoBehavior",
	"power_supply_5v": "BenchSupplyBehavior",
	"power_supply_bench": "LabSupplyBehavior",
	"battery_9v": "BatteryBehavior",
	"battery_aa_1v5": "BatteryHolderBehavior",
	"oled_ssd1306_096": "OledBehavior",
}
## Rounding of the models. The glass and the picture of the OLED lie this much above its height.
const SIDE_TOLERANCE_MM: float = 0.05
const TOP_TOLERANCE_MM: float = 0.35

var _failures: int = 0
var _checks: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_all()
	return false


func _run_all() -> void:
	var registry := ComponentRegistry.new()
	registry.load_from_directory()
	for part_id: String in PARTS:
		var data: ComponentData = registry.get_component(part_id)
		var part: ComponentInstance = ComponentFactory.create_instance(data)
		get_root().add_child(part)
		_check_eq(part_id + ": behavior", (part.get_behavior().get_script() as Script).get_global_name(), PARTS[part_id])
		_test_size(part)
		_test_wire_room(part)
		_test_materials(part)
		_test_shared(part, data)
		_test_ghost(data)
		part.free()

	for i: int in 3:
		await process_frame
	_check_eq("No orphan nodes remain", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	if _failures == 0:
		print("=== Board Model Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Board Model Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("  FAIL: %s" % label)


func _check_eq(label: String, actual: Variant, expected: Variant) -> void:
	_check("%s (got %s, expected %s)" % [label, actual, expected], actual == expected)


## The meshes that are part of the look, without the selection outline and the pin highlight.
func _get_meshes(part: ComponentInstance) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for node: Node in part.get_node("VisualRoot").find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).is_visible_in_tree():
			meshes.append(node)
	return meshes


func _test_size(part: ComponentInstance) -> void:
	var dims: Vector3 = part.component_data.dimensions_mm
	for node: MeshInstance3D in _get_meshes(part):
		var box: AABB = node.global_transform * node.get_aabb()
		var low: Vector3 = Units.to_mm_v3(box.position)
		var high: Vector3 = Units.to_mm_v3(box.end)
		var tag: String = "%s/%s: %s to %s" % [part.component_data.id, node.name, low, high]
		_check(tag + " fits in X", maxf(-low.x, high.x) <= dims.x * 0.5 + SIDE_TOLERANCE_MM)
		_check(tag + " fits in Z", maxf(-low.z, high.z) <= dims.z * 0.5 + SIDE_TOLERANCE_MM)
		# Below 0 are the leads of a mounted part and the board that holds them
		_check(tag + " fits in Y", low.y >= -0.001 and high.y <= dims.y + TOP_TOLERANCE_MM)


## Lines through the space of a wire's plug above each pin must not hit the model.
func _test_wire_room(part: ComponentInstance) -> void:
	const STEPS: int = 4
	const SOLDER_ROOM_MM: float = 1.3
	var shapes: Array[Array] = []
	for node: MeshInstance3D in _get_meshes(part):
		shapes.append([node.mesh.generate_triangle_mesh(), node.global_transform.affine_inverse(), node.name])
	for pin: Dictionary in part.component_data.pins:
		var plug: Dictionary = part.get_pin_plug(pin["id"])
		var pose := Transform3D(plug["basis"], plug["mouth_mm"])
		# A socket goes around its pin, and a plug takes in the solder joint of its pad
		var bottom_mm: float = 0.02 if plug["is_socket"] else SOLDER_ROOM_MM
		var hits: Dictionary = {}
		for ix: int in STEPS + 1:
			for iz: int in STEPS + 1:
				var x: float = (float(ix) / STEPS - 0.5) * WireInstance.SLEEVE_SIZE_MM.x
				var z: float = (float(iz) / STEPS - 0.5) * WireInstance.SLEEVE_SIZE_MM.z
				if plug["is_socket"] and ix == STEPS / 2 and iz == STEPS / 2:
					continue
				var from: Vector3 = Units.mm_vec(pose * Vector3(x, WireInstance.SLEEVE_SIZE_MM.y, z))
				var to: Vector3 = Units.mm_vec(pose * Vector3(x, bottom_mm, z))
				for shape: Array in shapes:
					var inverse: Transform3D = shape[1]
					if not (shape[0] as TriangleMesh).intersect_segment(inverse * from, inverse * to).is_empty():
						hits[shape[2]] = true
		_check("%s: room for a plug on %s (%s)" % [part.component_data.id, pin["id"], hits.keys()], hits.is_empty())


func _test_materials(part: ComponentInstance) -> void:
	for node: MeshInstance3D in _get_meshes(part):
		for surface: int in node.mesh.get_surface_count():
			var material := node.get_active_material(surface) as StandardMaterial3D
			var tag: String = "%s/%s/%d" % [part.component_data.id, node.name, surface]
			# The picture of the OLED has a shader and is off without power
			if material != null:
				_check(tag + " does not glow", not material.emission_enabled)
				_check(tag + " has no asynchronous texture", not material.albedo_texture is NoiseTexture2D)


func _test_shared(part: ComponentInstance, data: ComponentData) -> void:
	var other: ComponentInstance = ComponentFactory.create_instance(data)
	get_root().add_child(other)
	for mesh_name: String in ["BodyMesh", "Silkscreen"]:
		var a := part.find_child(mesh_name, true, false) as MeshInstance3D
		var b := other.find_child(mesh_name, true, false) as MeshInstance3D
		_check("%s has a %s" % [data.id, mesh_name], a != null and b != null)
		if a != null and b != null:
			_check("%s shares its %s" % [data.id, mesh_name], a.mesh == b.mesh)
	other.free()


## Every mesh of the placement preview is translucent, and the real part keeps its own materials.
func _test_ghost(data: ComponentData) -> void:
	var ghost: ComponentInstance = ComponentFactory.create_instance(data, true)
	get_root().add_child(ghost)
	for node: MeshInstance3D in _get_meshes(ghost):
		var material := node.material_override as StandardMaterial3D
		_check(
			"%s: ghost of %s" % [data.id, node.name],
			material != null and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
		)
	ghost.free()
