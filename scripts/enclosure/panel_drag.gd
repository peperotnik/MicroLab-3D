class_name PanelDrag
extends RefCounted
## Moves a part that is fixed to the lid or a wall along that face with the mouse. It only changes the state of the part,
## see PanelMount. WorkbenchInteraction owns it, and the workshop draws the box and the part after every change.

const STEP_MM: float = 0.5

var part: ComponentInstance
## State of the part before the drag, see ComponentInstance.get_panel_mount().
var before: Dictionary

var _preview: EnclosurePreview
var _face: String
var _rot_deg: int
## Where the mouse wants the part. The face may have no room there.
var _wanted: Vector2
## From the place that was grabbed to the middle of the part. Vector2.INF until the first ray hits the face.
var _grab: Vector2 = Vector2.INF


func _init(dragged: ComponentInstance, preview: EnclosurePreview) -> void:
	part = dragged
	before = part.get_panel_mount()
	_preview = preview
	_face = before["face"]
	_rot_deg = before["rot_deg"]
	_wanted = Vector2(before["u_mm"], before["v_mm"])
	# The state can ask for a place outside of the face. The drag starts where the part is
	for entry: Dictionary in preview.get_layout().panel_parts:
		if entry["instance_id"] == part.instance_id:
			_wanted = Vector2(entry["u_mm"], entry["v_mm"])


## Holds the part by the place that a ray hits, so that it does not jump to the mouse.
func grab(ray_origin_units: Vector3, ray_dir: Vector3) -> void:
	var hit: Dictionary = _preview.intersect_face(_face, ray_origin_units, ray_dir)
	if hit["hit"]:
		_grab = _wanted - Vector2(hit["u_mm"], hit["v_mm"])


## Holds the part by its middle, so that it goes to where the mouse is.
func grab_middle() -> void:
	_grab = Vector2.ZERO


## Returns true when the part moved.
func move_to_ray(ray_origin_units: Vector3, ray_dir: Vector3) -> bool:
	if _grab == Vector2.INF:
		grab(ray_origin_units, ray_dir)
		return false
	var hit: Dictionary = _preview.intersect_face(_face, ray_origin_units, ray_dir)
	if not hit["hit"]:
		return false
	_wanted = Vector2(hit["u_mm"], hit["v_mm"]) + _grab
	return _apply()


## Quarter turns, counter-clockwise from outside.
func turn(steps: int) -> bool:
	_rot_deg = posmod(_rot_deg + steps * 90, 360)
	return _apply()


func restore() -> void:
	part.set_panel_mount(before["face"], before["u_mm"], before["v_mm"], before["rot_deg"])


func _apply() -> bool:
	var layout: EnclosureLayout = _preview.get_layout()
	if layout == null:
		return false
	var last: Dictionary = part.get_panel_mount()
	var place: Vector2 = layout.find_panel_place(part.component_data, _face, _wanted.x, _wanted.y, _rot_deg, STEP_MM)
	part.set_panel_mount(_face, snappedf(place.x, 0.001), snappedf(place.y, 0.001), _rot_deg)
	return part.get_panel_mount() != last
