class_name ToggleSwitchBehavior
extends ComponentBehavior
## A toggle switch that joins its two pins while it is ON. Unlike the tactile button it keeps its position:
## Stop does not reset it, and it is saved with the project.

const SWITCH_ON: StringName = &"switch_on"
## Tilt of the lever to either side. ON leans toward pin 2 (+X).
const LEVER_TILT_DEG: float = 12.0
const HOUSING_HEIGHT_MM: float = 9.5
const FLANGE_HEIGHT_MM: float = 0.5
const BUSHING_HEIGHT_MM: float = 7.0
const BUSHING_RADIUS_MM: float = 3.0
## The lever turns about a point just inside the bushing, in the middle of its ball.
const PIVOT_MM: float = HOUSING_HEIGHT_MM + FLANGE_HEIGHT_MM + BUSHING_HEIGHT_MM - 0.8
const BALL_RADIUS_MM: float = 1.9
const LEVER_TIP_RADIUS_MM: float = 1.5

var is_on: bool = false
var lever: Node3D = null


func get_required_pins() -> PackedStringArray:
	return ["1", "2"]


func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	lever = PartMesh.add_piece(parent, data, "SwitchLever", _draw_lever)
	lever.position = Units.mm_v3(0.0, PIVOT_MM, 0.0)
	_update_lever()


## The pins are below the body, where only the leads of a mounted part show.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


## Epoxy body, metal plate with the two positions, and the bushing with washer and nut.
func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var chrome: Material = PartMaterials.chrome()
	var epoxy: Material = PartMaterials.make(data.blockout_color, 0.6)
	body.box(epoxy, Vector3(dims.x, HOUSING_HEIGHT_MM, dims.z), Vector3(0.0, HOUSING_HEIGHT_MM * 0.5, 0.0), 0.3)
	var plate_top: float = HOUSING_HEIGHT_MM + FLANGE_HEIGHT_MM
	body.box(
		PartMaterials.brushed(), Vector3(dims.x, FLANGE_HEIGHT_MM, dims.z),
		Vector3(0.0, plate_top - FLANGE_HEIGHT_MM * 0.5, 0.0), 0.1
	)
	# The plate is folded down over the ends of the body
	for side: float in [-1.0, 1.0]:
		body.box(
			PartMaterials.brushed(), Vector3(0.3, 4.0, 3.2),
			Vector3(side * (dims.x * 0.5 - 0.13), plate_top - 2.1, 0.0), 0.1
		)
	var base := Vector3(0.0, plate_top, 0.0)
	body.cylinder(PartMaterials.steel(), 3.95, 0.3, base + Vector3(0.0, 0.15, 0.0), 0.08, 36)
	BoardDetails.hex_nut(body, chrome, 4.35, 1.7, base + Vector3(0.0, 0.3, 0.0))
	BoardDetails.threaded_bushing(body, chrome, BUSHING_RADIUS_MM, BUSHING_HEIGHT_MM, base, BALL_RADIUS_MM + 0.03)
	for spec: Array in [["OFF", -1.0], ["ON", 1.0]]:
		silk.text(PartMaterials.epoxy(), spec[0], 0.95, base + Vector3(float(spec[1]) * 5.25, 0.0, 2.6), 2.0)


## A ball that fills the mouth of the bushing at any tilt, and a bat handle that gets thicker toward its
## round tip. Upward from the pivot, where the node sits.
func _draw_lever(piece: PartMesh) -> void:
	const NECK_RADIUS_MM: float = 0.95
	const STEPS: int = 6
	var tip: float = data.dimensions_mm.y - PIVOT_MM - LEVER_TIP_RADIUS_MM
	var profile := PackedVector2Array()
	var ball_to: float = acos(NECK_RADIUS_MM / BALL_RADIUS_MM)
	for step: int in STEPS * 2 + 1:
		var angle: float = lerpf(-PI * 0.5, ball_to, float(step) / (STEPS * 2))
		profile.append(Vector2(cos(angle), sin(angle)) * BALL_RADIUS_MM)
	profile.append(Vector2(NECK_RADIUS_MM, BALL_RADIUS_MM + 0.6))
	profile.append(Vector2(LEVER_TIP_RADIUS_MM - 0.12, tip - 2.4))
	for step: int in STEPS + 1:
		var angle: float = PI * 0.5 * step / STEPS
		profile.append(Vector2(0.0, tip) + Vector2(cos(angle), sin(angle)) * LEVER_TIP_RADIUS_MM)
	piece.lathe(PartMaterials.chrome(), profile, Vector3.ZERO, 28)


func set_on(on: bool) -> void:
	is_on = on
	_update_lever()


func _update_lever() -> void:
	if lever != null:
		lever.rotation = Vector3(0.0, 0.0, deg_to_rad(-LEVER_TILT_DEG if is_on else LEVER_TILT_DEG))


func get_value_spec(key: StringName) -> Dictionary:
	if key != SWITCH_ON:
		return {}
	return {
		"undo_label": "Toggle Switch", "range": Vector2(0.0, 1.0), "changes_circuit": true,
		"is_toggle": true, "keeps_examples": true,
	}


func get_value(_key: StringName) -> float:
	return float(is_on)


func set_value(_key: StringName, value: float) -> void:
	set_on(value >= 0.5)


func format_value(_key: StringName) -> String:
	return tr("ON") if is_on else tr("OFF")


func get_click_toggle() -> StringName:
	return SWITCH_ON


func is_live_selectable() -> bool:
	return true


func get_snapshot() -> Dictionary:
	return { SWITCH_ON: is_on }


func apply_snapshot(snapshot: Dictionary) -> void:
	set_on(snapshot[SWITCH_ON])


func write_entry(entry: Dictionary) -> void:
	if is_on:
		entry["switch_on"] = true


func read_entry(entry: Dictionary) -> void:
	set_on(entry.get("switch_on", false))


static func validate_entry(entry: Dictionary, part: ComponentData) -> String:
	if not entry.has("switch_on"):
		return ""
	if not (entry["switch_on"] is bool):
		return Loc.t("has a 'switch_on' that is not true or false.")
	if part != null and part.get_sim_type() != "toggle_switch":
		return Loc.t("has 'switch_on' but is not a toggle switch.")
	return ""


## The position is kept without a running simulation, so nets and the multimeter see it at any time.
func get_joined_pin_groups() -> Array[PackedStringArray]:
	var groups: Array[PackedStringArray] = super()
	if is_on:
		groups.append(PackedStringArray(["1", "2"]))
	return groups


func get_switch_pin_groups() -> Array[PackedStringArray]:
	var pin_ids := PackedStringArray()
	for pin: Dictionary in data.pins:
		pin_ids.append(pin["id"])
	return [pin_ids]
