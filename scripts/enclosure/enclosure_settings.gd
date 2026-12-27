class_name EnclosureSettings
extends RefCounted
## Everything that the user can set about the enclosure of a project: its sizes, how it is shown, its color, whether the circuit
## is drawn inside of it, and what was built in the Enclosure Studio. This is what Undo and project files keep.

## EnclosurePreview.Mode -> name in project files.
const MODE_NAMES: Dictionary = {
	EnclosurePreview.Mode.OFF: "off", EnclosurePreview.Mode.TRANSLUCENT: "translucent",
	EnclosurePreview.Mode.BASE_ONLY: "base_only", EnclosurePreview.Mode.EXPLODED: "exploded",
	EnclosurePreview.Mode.SOLID: "solid",
}
## The box that is worked out from `params`.
const PARAMETRIC: String = "parametric"
## The shapes of `studio`.
const STUDIO: String = "studio"

var params := EnclosureParams.new()
var preview_mode: EnclosurePreview.Mode = EnclosurePreview.Mode.OFF
## A key of EnclosurePreview.COLOR_PRESETS. Another value is ignored. Both kinds of box have the same color.
var color_preset: String = EnclosurePreview.DEFAULT_COLOR_PRESET:
	set(value):
		if EnclosurePreview.COLOR_PRESETS.has(value):
			color_preset = value
			if studio != null:
				studio.color_preset = value
## Draw the circuit on the standoffs while the box is shown.
var board_seated: bool = true
## The shapes of the Enclosure Studio once the user has changed something there, else null. A look into the Studio does not count.
var studio: StudioDocument = null
## PARAMETRIC or STUDIO: which of the two is shown on the bench and exported. Always PARAMETRIC without shapes of the Studio.
var enclosure_mode: String = PARAMETRIC:
	set(value):
		if value == PARAMETRIC or value == STUDIO and studio != null:
			enclosure_mode = value


func is_studio_mode() -> bool:
	return enclosure_mode == STUDIO


## What Undo and project files keep. Values that came with v0.6.5 are only there when they are used, see EnclosureParams, and
## "enclosure_mode" and "studio" only when something was built in the Studio.
func to_dict() -> Dictionary:
	var values: Dictionary = {
		"params": params.to_dict(), "preview_mode": MODE_NAMES[preview_mode], "color_preset": color_preset,
		"board_seated": board_seated,
	}
	if studio != null:
		values["enclosure_mode"] = enclosure_mode
		values["studio"] = studio.to_dict()
	return values


## Takes anything, also null. What is missing or makes no sense gets its default, because a circuit must not be
## lost over the color of its box.
static func from_dict(raw: Variant) -> EnclosureSettings:
	var settings := EnclosureSettings.new()
	if not raw is Dictionary:
		return settings
	if raw.get("params") is Dictionary:
		settings.params = EnclosureParams.from_dict(raw["params"])
	if MODE_NAMES.values().has(raw.get("preview_mode")):
		settings.preview_mode = MODE_NAMES.find_key(raw["preview_mode"])
	if raw.get("studio") is Dictionary:
		settings.studio = StudioDocument.from_dict(raw["studio"])
		settings.color_preset = settings.studio.color_preset
	if raw.get("color_preset") is String:
		settings.color_preset = raw["color_preset"]
	if raw.get("board_seated") is bool:
		settings.board_seated = raw["board_seated"]
	if raw.get("enclosure_mode") is String:
		settings.enclosure_mode = raw["enclosure_mode"]
	return settings


## True when there is nothing for a project file.
func is_default() -> bool:
	return to_dict() == EnclosureSettings.new().to_dict()
