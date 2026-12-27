class_name EnclosureCutouts
extends RefCounted
## Openings that the user adds to a box. Checks what comes from a file or the UI, and works out the slots of a vent.
##
## A cutout: { "id": unique String, "face": one of PanelMount.FACES, "shape": one of SHAPES, "u_mm", "v_mm": its middle,
## with the same meaning as in PanelMount } plus the sizes of its shape:
## - "circle": "diameter_mm"
## - "rect": "width_mm" along u, "height_mm" along v
## - "vent_grid": the same, and "slot_count" slots side by side along u, "slot_width_mm" wide and "slot_pitch_mm"
##   apart from middle to middle, each as long as the height

const CIRCLE: String = "circle"
const RECT: String = "rect"
const VENT_GRID: String = "vent_grid"
const SHAPES: PackedStringArray = [CIRCLE, RECT, VENT_GRID]
const SIZE_KEYS: Dictionary = {
	CIRCLE: ["diameter_mm"], RECT: ["width_mm", "height_mm"], VENT_GRID: ["width_mm", "height_mm"],
}
const MIN_SIZE_MM: float = 1.0
const MAX_SIZE_MM: float = 200.0
const MAX_OFFSET_MM: float = 500.0
const DEFAULT_SLOT_COUNT: int = 5
const MAX_SLOT_COUNT: int = 40
const DEFAULT_SLOT_WIDTH_MM: float = 2.0
const DEFAULT_SLOT_PITCH_MM: float = 5.0


## The valid cutouts of a list, limited to the ranges above. Those without an ID of their own, with an unknown face
## or shape, or without a size are left out.
static func clean(raw: Variant) -> Array[Dictionary]:
	var cutouts: Array[Dictionary] = []
	var ids: Dictionary = {}
	if raw is Array:
		for entry: Variant in raw:
			var cutout: Dictionary = _clean_one(entry)
			if not cutout.is_empty() and not ids.has(cutout["id"]):
				ids[cutout["id"]] = true
				cutouts.append(cutout)
	return cutouts


static func _clean_one(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not raw.get("id") is String or (raw["id"] as String).strip_edges().is_empty():
		return {}
	if not raw.get("face") is String or not PanelMount.FACES.has(raw["face"]):
		return {}
	if not raw.get("shape") is String or not SHAPES.has(raw["shape"]):
		return {}
	var cutout: Dictionary = { "id": (raw["id"] as String).strip_edges(), "face": raw["face"], "shape": raw["shape"] }
	for key: String in ["u_mm", "v_mm"]:
		if not _is_number(raw.get(key)):
			return {}
		cutout[key] = clampf(raw[key], -MAX_OFFSET_MM, MAX_OFFSET_MM)
	for key: String in SIZE_KEYS[raw["shape"]]:
		if not _is_number(raw.get(key)) or float(raw[key]) <= 0.0:
			return {}
		cutout[key] = clampf(raw[key], MIN_SIZE_MM, MAX_SIZE_MM)
	if raw["shape"] == VENT_GRID:
		var width_mm: float = _get_number(raw, "slot_width_mm", DEFAULT_SLOT_WIDTH_MM)
		cutout["slot_width_mm"] = clampf(width_mm, MIN_SIZE_MM, cutout["width_mm"])
		cutout["slot_pitch_mm"] = clampf(
			_get_number(raw, "slot_pitch_mm", DEFAULT_SLOT_PITCH_MM),
			float(cutout["slot_width_mm"]) + EnclosureLayout.MIN_WEB_MM, MAX_SIZE_MM
		)
		cutout["slot_count"] = clampi(roundi(_get_number(raw, "slot_count", DEFAULT_SLOT_COUNT)), 1, MAX_SLOT_COUNT)
	return cutout


## The shape and size of a new cutout, without ID, face and place. A vent gets as many slots as fit into its width.
static func make_template(shape: String, size_mm: Vector2) -> Dictionary:
	# A Vector2 has single precision, which would show in project files
	var width_mm: float = snappedf(size_mm.x, 0.001)
	if shape == CIRCLE:
		return { "shape": shape, "diameter_mm": width_mm }
	var template: Dictionary = { "shape": shape, "width_mm": width_mm, "height_mm": snappedf(size_mm.y, 0.001) }
	if shape == VENT_GRID:
		template["slot_width_mm"] = minf(DEFAULT_SLOT_WIDTH_MM, width_mm)
		template["slot_pitch_mm"] = DEFAULT_SLOT_PITCH_MM
		template["slot_count"] = clampi(
			floori((width_mm - template["slot_width_mm"] + EnclosureLayout.TOLERANCE_MM) / DEFAULT_SLOT_PITCH_MM) + 1,
			1, MAX_SLOT_COUNT
		)
	return template


## An ID that no cutout of the list has.
static func make_id(cutouts: Array[Dictionary]) -> String:
	var number: int = cutouts.size() + 1
	while cutouts.any(func(cutout: Dictionary) -> bool: return cutout["id"] == "cutout_%d" % number):
		number += 1
	return "cutout_%d" % number


static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


static func _get_number(raw: Dictionary, key: String, default: float) -> float:
	return raw[key] if _is_number(raw.get(key)) else default


## Size on its face, without any clearance: the user asks for exactly this opening.
static func get_size_mm(cutout: Dictionary) -> Vector2:
	if cutout["shape"] == CIRCLE:
		return Vector2.ONE * float(cutout["diameter_mm"])
	return Vector2(cutout["width_mm"], cutout["height_mm"])


## The slots of a vent in the middle of `area`, as many as fit into its width.
static func get_slots(cutout: Dictionary, area: Rect2) -> Array[Rect2]:
	var width_mm: float = cutout["slot_width_mm"]
	var pitch_mm: float = cutout["slot_pitch_mm"]
	var slots: Array[Rect2] = []
	var fitting: int = floori((area.size.x - width_mm + EnclosureLayout.TOLERANCE_MM) / pitch_mm) + 1
	var count: int = clampi(fitting, 0, cutout["slot_count"])
	var from_mm: float = area.get_center().x - ((count - 1) * pitch_mm + width_mm) * 0.5
	for i: int in count:
		slots.append(Rect2(from_mm + i * pitch_mm, area.position.y, width_mm, area.size.y))
	return slots
