class_name BreadboardBehavior
extends PinGridBehavior
## A solderless breadboard. Its columns and rails are the internal_nets that ComponentData generates.

const HOLE_SIZE_MM: float = 1.0


## All holes of a board without a model, as one MultiMesh of dark squares.
func build_pin_visuals(parent: Node3D) -> void:
	var hole_mat := StandardMaterial3D.new()
	hole_mat.albedo_color = Color(0.10, 0.10, 0.11)
	hole_mat.roughness = 1.0
	var hole_mesh := PlaneMesh.new()
	hole_mesh.size = Units.mm_vec2(Vector2.ONE * HOLE_SIZE_MM)
	hole_mesh.material = hole_mat
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = hole_mesh
	multimesh.instance_count = data.pins.size()
	for i: int in range(data.pins.size()):
		var pos_mm: Vector3 = data.pins[i]["pos_mm"] as Vector3
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Units.mm_v3(
			pos_mm.x, data.dimensions_mm.y + FACE_OFFSET_MM, pos_mm.z
		)))
	var node := MultiMeshInstance3D.new()
	node.name = "BreadboardHoles"
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


func get_readouts() -> Dictionary:
	var grid: Dictionary = data.breadboard_grid
	return {
		"BreadboardHolesLabel": "%d · %.2f mm" % [data.pins.size(), grid["pitch_mm"]],
		"BreadboardStripsLabel": tr("%d × %d holes") % [
			int(grid["cols"]) * (grid["strips"] as Array).size(),
			(grid["strips"][0]["rows"] as String).length(),
		],
		"BreadboardRailsLabel": tr("%d × %d holes") % [
			(grid["rails"] as Array).size(), int(grid["rail_groups"]) * int(grid["rail_group_holes"]),
		],
		"BreadboardPartsLabel": str(component.get_mounted_parts().size()),
	}
