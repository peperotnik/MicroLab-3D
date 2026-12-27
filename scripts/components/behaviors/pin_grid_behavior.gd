class_name PinGridBehavior
extends ComponentBehavior
## Shared by the boards whose pads or holes are picked mathematically instead of with pin colliders.

## Rings, holes and markings float this far off the board face so they never z-fight with it.
const FACE_OFFSET_MM: float = 0.05


func has_top_label() -> bool:
	return false


## True while the underside faces up.
func is_flipped() -> bool:
	return false


## Finds the perfboard pad or breadboard hole under a world-space ray without any physics: the ray is
## intersected with the board face that currently points up, and the hit point is rounded to the
## nearest grid cell.
## Returns { "hit", "pin_id", "pin_type", "distance" (Godot units), "pos_mm" }.
func pick_pin(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	var face: Dictionary = intersect_face(ray_origin_units, ray_dir)
	if not bool(face["hit"]):
		return face
	var board_mm: Vector3 = face["board_mm"]
	var pin_id: String = data.find_grid_pin_at_mm(board_mm.x, board_mm.z)
	if pin_id.is_empty():
		return { "hit": false }
	var distance: float = face["distance"]
	return {
		"hit": true,
		"pin_id": pin_id,
		"pin_type": String(data.get_pin(pin_id)["type"]),
		"distance": distance,
		"pos_mm": Units.to_mm_v3(ray_origin_units + ray_dir.normalized() * distance),
	}


## Where a world-space ray meets the face that points up, as { "hit", "board_mm", "distance" }.
func intersect_face(ray_origin_units: Vector3, ray_dir: Vector3) -> Dictionary:
	if component.is_ghost or not component.is_inside_tree():
		return { "hit": false }
	var to_board: Transform3D = (component.global_transform * get_visual_pose()).affine_inverse()
	var origin: Vector3 = to_board * ray_origin_units
	var dir: Vector3 = to_board.basis * ray_dir.normalized()
	var face_sign: float = -1.0 if is_flipped() else 1.0
	if dir.y * face_sign > -0.0001:
		return { "hit": false }
	var face_y: float = 0.0 if is_flipped() else Units.mm(data.dimensions_mm.y)
	var distance: float = (face_y - origin.y) / dir.y
	if distance < 0.0:
		return { "hit": false }
	return {
		"hit": true, "board_mm": Units.to_mm_v3(origin + dir * distance), "distance": distance,
	}
