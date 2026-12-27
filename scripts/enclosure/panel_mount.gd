class_name PanelMount
extends RefCounted
## A part that is fixed to the inside of the lid or of a wall of the enclosure instead of standing on the bench.
## Only the numbers: which face, where on it, and how the part has to be turned so that its opening looks out.
##
## State of a part: { "enabled": bool, "face": one of FACES, "u_mm", "v_mm": float, "rot_deg": 0, 90, 180 or 270 }.
## It says where the middle of the part is, relative to the perfboard, so walls that move do not change it:
## - "top": u along X and v along Z, from the middle of the perfboard
## - "front", "back": u along X from the middle of the perfboard, v is the height above the inner floor
## - "left", "right": the same with u along Z
## rot_deg turns the part counter-clockwise around the outward normal of the face, seen from outside.
##
## A project file has the same without "enabled", see to_entry(). The pose on the bench is not part of it: that is always
## "pos_mm" and "rot_y_deg" of the component.

const FACES: PackedStringArray = ["top", "front", "back", "left", "right"]
const STEP_MM: float = 0.001
const NONE: Dictionary = { "enabled": false, "face": "", "u_mm": 0.0, "v_mm": 0.0, "rot_deg": 0 }
## Outward normal of every side of a box or a part.
const NORMALS: Dictionary = {
	"top": Vector3.UP, "bottom": Vector3.DOWN, "front": Vector3.BACK, "back": Vector3.FORWARD, "left": Vector3.LEFT,
	"right": Vector3.RIGHT,
}


## A state, or NONE when the face does not exist or a number is not finite. Lengths are rounded like in project files, so
## a part is exactly where it was after loading.
static func make(face: String, u_mm: float, v_mm: float, rot_deg: float = 0.0) -> Dictionary:
	if not FACES.has(face) or not is_finite(u_mm) or not is_finite(v_mm) or not is_finite(rot_deg):
		return NONE.duplicate()
	return {
		"enabled": true, "face": face, "u_mm": snappedf(u_mm, STEP_MM), "v_mm": snappedf(v_mm, STEP_MM),
		"rot_deg": posmod(roundi(rot_deg / 90.0), 4) * 90,
	}


## What a project file has of a state.
static func to_entry(state: Dictionary) -> Dictionary:
	return { "face": state["face"], "u_mm": state["u_mm"], "v_mm": state["v_mm"], "rot_deg": state["rot_deg"] }


## Takes anything, a state or the entry of a project file. What is not complete gives NONE.
static func from_variant(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not is_same(raw.get("enabled", true), true) or not raw.get("face") is String:
		return NONE.duplicate()
	for key: String in ["u_mm", "v_mm", "rot_deg"]:
		if not (raw.get(key) is float or raw.get(key) is int):
			return NONE.duplicate()
	return make(raw["face"], raw["u_mm"], raw["v_mm"], raw["rot_deg"])


## X, Y and Z of a face as someone sees it who stands in front of it: to the right, out of it, and down. For the
## top this is the identity, with the front of the box at the bottom.
static func get_face_basis(face: String) -> Basis:
	var out: Vector3 = NORMALS[face]
	var right: Vector3 = Vector3.RIGHT if absf(out.y) > 0.5 else Vector3.UP.cross(out)
	return Basis(right, out, right.cross(out))


## Turns a part so that its side `part_face` looks out of `face`, upright at 0 degrees. Only whole quarter turns, so
## all numbers are exact.
static func get_basis(part_face: String, face: String, rot_deg: int) -> Basis:
	var turned: Basis = (
		Basis(NORMALS[face], deg_to_rad(rot_deg)) * get_face_basis(face) * get_face_basis(part_face).transposed()
	)
	return Basis(turned.x.round(), turned.y.round(), turned.z.round())


## A point as an opening on `face` has it: X (Z on the left and right) by Y (Z on lid and floor).
static func flatten(face: String, point: Vector3) -> Vector2:
	var out: Vector3 = NORMALS[face]
	if absf(out.y) > 0.5:
		return Vector2(point.x, point.z)
	return Vector2(point.z if absf(out.x) > 0.5 else point.x, point.y)


## The shadow of a box on a face, in the same coordinates.
static func flatten_box(face: String, box: AABB) -> Rect2:
	return Rect2(flatten(face, box.position), flatten(face, box.size))


## The outside of a part, relative to its origin.
static func get_body_mm(data: ComponentData) -> AABB:
	var size_mm: Vector3 = data.dimensions_mm
	return AABB(Vector3(size_mm.x * -0.5, 0.0, size_mm.z * -0.5), size_mm)


## The point of a part that comes to u / v on the inner surface: the middle of the part, as far out as its opening.
## So a display or a cap ends at the opening, and what is above it, such as a shaft, goes through. A part that has
## "through_mm" goes farther out, see EnclosureLayout.
static func get_anchor_mm(data: ComponentData) -> Vector3:
	var cutout: Dictionary = data.get_panel_cutout()
	var out: Vector3 = NORMALS[cutout["face"]]
	var middle: Vector3 = get_body_mm(data).get_center()
	return middle + out * out.dot((cutout["pos_mm"] as Vector3) - middle)
