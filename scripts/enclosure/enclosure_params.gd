class_name EnclosureParams
extends RefCounted
## What the user can choose about a printed enclosure. All lengths are in mm. Every value is limited to its
## range when it is set, so the solver and the mesh builder never see an impossible one.

const LID_SNAP_LIP: String = "snap_lip"
const LID_FLAT_SCREW: String = "flat_screw"
const LID_STYLES: PackedStringArray = [LID_SNAP_LIP, LID_FLAT_SCREW]

const CORNER_SHARP: String = "sharp"
const CORNER_CHAMFER: String = "chamfer"
const CORNER_FILLET: String = "fillet"
const CORNER_STYLES: PackedStringArray = [CORNER_SHARP, CORNER_CHAMFER, CORNER_FILLET]

## How far a single wall or the lid can be moved. EnclosureLayout never moves one closer to the parts than the lowest
## padding.
const MIN_EXPAND_MM: float = -18.0
const MAX_EXPAND_MM: float = 150.0

## Length -> [default, lowest, highest]. The outer diameter of a standoff comes before its hole, which must
## leave a wall around it.
const RANGES_MM: Dictionary = {
	"wall_thickness_mm": [2.4, 1.6, 5.0],
	"floor_thickness_mm": [2.4, 1.6, 5.0],
	"lid_thickness_mm": [2.4, 1.6, 5.0],
	"padding_mm": [4.0, 2.0, 20.0],
	"clearance_mm": [0.4, 0.1, 1.2],
	"standoff_height_mm": [6.0, 3.0, 20.0],
	"standoff_outer_d_mm": [6.0, 4.0, 10.0],
	"standoff_hole_d_mm": [2.4, 1.6, 4.0],
	"lid_lip_height_mm": [3.0, 1.5, 6.0],
}
## The same for what boxes from before v0.6.5 do not have. to_dict() only has those values that are not the default, so a
## box that uses none of them looks as it always did.
const SHAPE_RANGES_MM: Dictionary = {
	"corner_radius_mm": [3.0, 1.0, 8.0],
	"expand_left_mm": [0.0, MIN_EXPAND_MM, MAX_EXPAND_MM],
	"expand_right_mm": [0.0, MIN_EXPAND_MM, MAX_EXPAND_MM],
	"expand_front_mm": [0.0, MIN_EXPAND_MM, MAX_EXPAND_MM],
	"expand_back_mm": [0.0, MIN_EXPAND_MM, MAX_EXPAND_MM],
	"expand_top_mm": [0.0, MIN_EXPAND_MM, MAX_EXPAND_MM],
}
## All values that came with v0.6.5.
const NEW_KEYS: PackedStringArray = [
	"corner_style", "corner_radius_mm", "expand_left_mm", "expand_right_mm", "expand_front_mm", "expand_back_mm",
	"expand_top_mm", "manual_cutouts", "hidden_cutout_keys",
]
const MIN_STANDOFF_WALL_MM: float = 0.8
## Thickness of the rim below a snap-on lid, which goes into the box along its walls.
const LID_LIP_THICKNESS_MM: float = 1.6

var wall_thickness_mm: float = RANGES_MM["wall_thickness_mm"][0]:
	set(value): wall_thickness_mm = _limit("wall_thickness_mm", value, wall_thickness_mm)
var floor_thickness_mm: float = RANGES_MM["floor_thickness_mm"][0]:
	set(value): floor_thickness_mm = _limit("floor_thickness_mm", value, floor_thickness_mm)
var lid_thickness_mm: float = RANGES_MM["lid_thickness_mm"][0]:
	set(value): lid_thickness_mm = _limit("lid_thickness_mm", value, lid_thickness_mm)
## Space between the parts and the walls, and between the highest part and the lid.
var padding_mm: float = RANGES_MM["padding_mm"][0]:
	set(value): padding_mm = _limit("padding_mm", value, padding_mm)
## Printing tolerance, added on every side of an opening and around the lip of the lid.
var clearance_mm: float = RANGES_MM["clearance_mm"][0]:
	set(value): clearance_mm = _limit("clearance_mm", value, clearance_mm)
## Space below the perfboard for solder joints and the ends of the leads.
var standoff_height_mm: float = RANGES_MM["standoff_height_mm"][0]:
	set(value): standoff_height_mm = _limit("standoff_height_mm", value, standoff_height_mm)
var standoff_outer_d_mm: float = RANGES_MM["standoff_outer_d_mm"][0]:
	set(value):
		standoff_outer_d_mm = _limit("standoff_outer_d_mm", value, standoff_outer_d_mm)
		standoff_hole_d_mm = standoff_hole_d_mm
var standoff_hole_d_mm: float = RANGES_MM["standoff_hole_d_mm"][0]:
	set(value):
		standoff_hole_d_mm = minf(
			_limit("standoff_hole_d_mm", value, standoff_hole_d_mm), standoff_outer_d_mm - MIN_STANDOFF_WALL_MM * 2.0
		)
var lid_lip_height_mm: float = RANGES_MM["lid_lip_height_mm"][0]:
	set(value): lid_lip_height_mm = _limit("lid_lip_height_mm", value, lid_lip_height_mm)
## One of LID_STYLES. Another value is ignored.
var lid_style: String = LID_SNAP_LIP:
	set(value):
		if LID_STYLES.has(value):
			lid_style = value
var vent_slots: bool = false
## One of CORNER_STYLES. Another value is ignored.
var corner_style: String = CORNER_SHARP:
	set(value):
		if CORNER_STYLES.has(value):
			corner_style = value
## Size of the four upright corners when they are chamfers or fillets, see EnclosureLayout.corner_r_mm. Sharp ones do not
## use it.
var corner_radius_mm: float = SHAPE_RANGES_MM["corner_radius_mm"][0]:
	set(value): corner_radius_mm = _limit("corner_radius_mm", value, corner_radius_mm)
## Moves one wall or the lid outward, or inward when negative. Everything else stays where it is.
var expand_left_mm: float = 0.0:
	set(value): expand_left_mm = _limit("expand_left_mm", value, expand_left_mm)
var expand_right_mm: float = 0.0:
	set(value): expand_right_mm = _limit("expand_right_mm", value, expand_right_mm)
var expand_front_mm: float = 0.0:
	set(value): expand_front_mm = _limit("expand_front_mm", value, expand_front_mm)
var expand_back_mm: float = 0.0:
	set(value): expand_back_mm = _limit("expand_back_mm", value, expand_back_mm)
var expand_top_mm: float = 0.0:
	set(value): expand_top_mm = _limit("expand_top_mm", value, expand_top_mm)
## Openings that the user added, see EnclosureCutouts. Set a new list to change it: invalid ones are left out then.
var manual_cutouts: Array[Dictionary] = []:
	set(value): manual_cutouts = EnclosureCutouts.clean(value)
## Keys of openings of parts that are not cut, see EnclosureLayout.auto_cutouts.
var hidden_cutout_keys: PackedStringArray = []:
	set(value): hidden_cutout_keys = _clean_keys(value)


## `value` inside its range, or `current` when it is not a real number.
static func _limit(key: String, value: float, current: float) -> float:
	var limits: Array = RANGES_MM[key] if RANGES_MM.has(key) else SHAPE_RANGES_MM[key]
	return clampf(value, limits[1], limits[2]) if is_finite(value) else current


## True when the lid has a rim that goes into the box.
func has_lid_lip() -> bool:
	return lid_style == LID_SNAP_LIP


static func _clean_keys(raw: Variant) -> PackedStringArray:
	var keys: PackedStringArray = []
	if raw is Array or raw is PackedStringArray:
		for key: Variant in raw:
			if key is String and not key.is_empty() and not keys.has(key):
				keys.append(key)
	return keys


func to_dict() -> Dictionary:
	var values: Dictionary = {}
	for key: String in RANGES_MM:
		values[key] = get(key)
	values["lid_style"] = lid_style
	values["vent_slots"] = vent_slots
	for key: String in SHAPE_RANGES_MM:
		if get(key) != SHAPE_RANGES_MM[key][0]:
			values[key] = get(key)
	if corner_style != CORNER_SHARP:
		values["corner_style"] = corner_style
	if not manual_cutouts.is_empty():
		values["manual_cutouts"] = manual_cutouts.duplicate(true)
	if not hidden_cutout_keys.is_empty():
		values["hidden_cutout_keys"] = Array(hidden_cutout_keys)
	return values


## Missing values and values of a wrong type become the default, others are limited to their range.
static func from_dict(raw: Dictionary) -> EnclosureParams:
	var params := EnclosureParams.new()
	for key: String in RANGES_MM.keys() + SHAPE_RANGES_MM.keys():
		var value: Variant = raw.get(key)
		if value is int or value is float:
			params.set(key, float(value))
	if raw.get("lid_style") is String:
		params.lid_style = raw["lid_style"]
	if raw.get("vent_slots") is bool:
		params.vent_slots = raw["vent_slots"]
	if raw.get("corner_style") is String:
		params.corner_style = raw["corner_style"]
	params.manual_cutouts = EnclosureCutouts.clean(raw.get("manual_cutouts"))
	params.hidden_cutout_keys = _clean_keys(raw.get("hidden_cutout_keys"))
	return params
