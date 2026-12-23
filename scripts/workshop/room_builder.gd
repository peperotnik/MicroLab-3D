class_name RoomBuilder
extends RefCounted
## Builds the enclosed 5 m x 4 m x 3 m electronics workshop room.
## All dimensions are defined in millimeters (mm) and converted via Units.

const ROOM_WIDTH_MM: float = 5000.0
const ROOM_DEPTH_MM: float = 4000.0
const ROOM_HEIGHT_MM: float = 3000.0
const WALL_THICKNESS_MM: float = 120.0
const FLOOR_THICKNESS_MM: float = 120.0
const CEILING_THICKNESS_MM: float = 120.0
const BASEBOARD_HEIGHT_MM: float = 80.0
const BASEBOARD_DEPTH_MM: float = 18.0


static func build() -> Node3D:
	var room := Node3D.new()
	room.name = "Room"

	var floor_mat: StandardMaterial3D = SurfaceTextures.get_floor_material(
		Vector3(ROOM_WIDTH_MM, FLOOR_THICKNESS_MM, ROOM_DEPTH_MM)
	)
	var ceiling_mat := _make_material(Color(0.88, 0.90, 0.92), 0.90)
	var wall_mat: StandardMaterial3D = SurfaceTextures.get_wall_material()
	var baseboard_mat := _make_material(Color(0.22, 0.24, 0.28), 0.70)

	# Floor: top surface at Y = 0 mm
	room.add_child(_make_static_box(
		"Floor",
		Vector3(ROOM_WIDTH_MM, FLOOR_THICKNESS_MM, ROOM_DEPTH_MM),
		Vector3(0.0, -FLOOR_THICKNESS_MM * 0.5, 0.0),
		floor_mat
	))

	# Ceiling: bottom surface at Y = ROOM_HEIGHT_MM
	room.add_child(_make_visual_box(
		"Ceiling",
		Vector3(ROOM_WIDTH_MM, CEILING_THICKNESS_MM, ROOM_DEPTH_MM),
		Vector3(0.0, ROOM_HEIGHT_MM + CEILING_THICKNESS_MM * 0.5, 0.0),
		ceiling_mat
	))

	var half_w: float = ROOM_WIDTH_MM * 0.5
	var half_d: float = ROOM_DEPTH_MM * 0.5
	var half_h: float = ROOM_HEIGHT_MM * 0.5
	var half_wall: float = WALL_THICKNESS_MM * 0.5
	var outer_w: float = ROOM_WIDTH_MM + WALL_THICKNESS_MM * 2.0

	# 4 walls with collision
	room.add_child(_make_static_box(
		"WallNorth",
		Vector3(outer_w, ROOM_HEIGHT_MM, WALL_THICKNESS_MM),
		Vector3(0.0, half_h, -half_d - half_wall),
		wall_mat
	))
	room.add_child(_make_static_box(
		"WallSouth",
		Vector3(outer_w, ROOM_HEIGHT_MM, WALL_THICKNESS_MM),
		Vector3(0.0, half_h, half_d + half_wall),
		wall_mat
	))
	room.add_child(_make_static_box(
		"WallWest",
		Vector3(WALL_THICKNESS_MM, ROOM_HEIGHT_MM, ROOM_DEPTH_MM),
		Vector3(-half_w - half_wall, half_h, 0.0),
		wall_mat
	))
	room.add_child(_make_static_box(
		"WallEast",
		Vector3(WALL_THICKNESS_MM, ROOM_HEIGHT_MM, ROOM_DEPTH_MM),
		Vector3(half_w + half_wall, half_h, 0.0),
		wall_mat
	))

	# Baseboards along bottom of all 4 walls for depth perception
	var bb_y: float = BASEBOARD_HEIGHT_MM * 0.5
	var bb_half_d: float = BASEBOARD_DEPTH_MM * 0.5
	var side_bb_len: float = ROOM_DEPTH_MM - BASEBOARD_DEPTH_MM * 2.0

	room.add_child(_make_visual_box(
		"BaseboardNorth",
		Vector3(ROOM_WIDTH_MM, BASEBOARD_HEIGHT_MM, BASEBOARD_DEPTH_MM),
		Vector3(0.0, bb_y, -half_d + bb_half_d),
		baseboard_mat
	))
	room.add_child(_make_visual_box(
		"BaseboardSouth",
		Vector3(ROOM_WIDTH_MM, BASEBOARD_HEIGHT_MM, BASEBOARD_DEPTH_MM),
		Vector3(0.0, bb_y, half_d - bb_half_d),
		baseboard_mat
	))
	room.add_child(_make_visual_box(
		"BaseboardWest",
		Vector3(BASEBOARD_DEPTH_MM, BASEBOARD_HEIGHT_MM, side_bb_len),
		Vector3(-half_w + bb_half_d, bb_y, 0.0),
		baseboard_mat
	))
	room.add_child(_make_visual_box(
		"BaseboardEast",
		Vector3(BASEBOARD_DEPTH_MM, BASEBOARD_HEIGHT_MM, side_bb_len),
		Vector3(half_w - bb_half_d, bb_y, 0.0),
		baseboard_mat
	))

	return room


static func _make_material(albedo: Color, roughness_val: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness_val
	return mat


static func _make_visual_box(
	node_name: String,
	size_mm: Vector3,
	pos_mm: Vector3,
	material: StandardMaterial3D
) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var box := BoxMesh.new()
	box.size = Units.mm_vec(size_mm)
	mesh_instance.mesh = box
	mesh_instance.material_override = material
	mesh_instance.position = Units.mm_vec(pos_mm)
	return mesh_instance


static func _make_static_box(
	node_name: String,
	size_mm: Vector3,
	pos_mm: Vector3,
	material: StandardMaterial3D
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = Units.mm_vec(pos_mm)

	var size_units: Vector3 = Units.mm_vec(size_mm)

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	var box := BoxMesh.new()
	box.size = size_units
	mesh_instance.mesh = box
	mesh_instance.material_override = material
	body.add_child(mesh_instance)

	var collider := CollisionShape3D.new()
	collider.name = "Collision"
	var shape := BoxShape3D.new()
	shape.size = size_units
	collider.shape = shape
	body.add_child(collider)

	return body
