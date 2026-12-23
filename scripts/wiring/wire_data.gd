class_name WireData
extends RefCounted
## Pure data record for one jumper wire between two component pins.
## All dimensions are in millimeters (mm); convert through Units when building 3D geometry.

const DEFAULT_RADIUS_MM: float = 0.6

## When two pins of different types are joined, the first type in this list wins.
const PIN_TYPE_PRIORITY: Array[String] = ["power", "gnd", "i2c", "spi", "analog", "gpio"]

const WIRE_TYPE_COLORS: Dictionary = {
	"power": Color(0.86, 0.12, 0.12),
	"gnd": Color(0.12, 0.12, 0.14),
	"gpio": Color(0.95, 0.80, 0.15),
	"i2c": Color(0.20, 0.55, 0.95),
	"spi": Color(0.95, 0.50, 0.12),
	"analog": Color(0.25, 0.78, 0.40),
}
const FALLBACK_COLOR: Color = Color(0.70, 0.72, 0.76)

var wire_id: String = ""
var component_a_id: String = ""
var pin_a_id: String = ""
var pin_a_type: String = ""
var component_b_id: String = ""
var pin_b_id: String = ""
var pin_b_type: String = ""
var color: Color = FALLBACK_COLOR
var radius_mm: float = DEFAULT_RADIUS_MM


static func color_for_pin_type(pin_type: String) -> Color:
	return WIRE_TYPE_COLORS.get(pin_type, FALLBACK_COLOR) as Color


## Resolves the effective signal type of a wire from its two pin types.
static func resolve_type(type_a: String, type_b: String) -> String:
	var best_rank: int = PIN_TYPE_PRIORITY.size() + 1
	var best: String = type_a
	for t: String in [type_a, type_b]:
		var rank: int = PIN_TYPE_PRIORITY.find(t)
		if rank >= 0 and rank < best_rank:
			best_rank = rank
			best = t
	return best


static func auto_color(type_a: String, type_b: String) -> Color:
	return color_for_pin_type(resolve_type(type_a, type_b))


## Order-independent key identifying a pin pair (used for duplicate detection).
static func make_pair_key(comp_a: String, pin_a: String, comp_b: String, pin_b: String) -> String:
	var ka: String = "%s:%s" % [comp_a, pin_a]
	var kb: String = "%s:%s" % [comp_b, pin_b]
	if ka <= kb:
		return "%s|%s" % [ka, kb]
	return "%s|%s" % [kb, ka]


func get_pair_key() -> String:
	return make_pair_key(component_a_id, pin_a_id, component_b_id, pin_b_id)


func get_wire_type() -> String:
	return resolve_type(pin_a_type, pin_b_type)


func involves_component(component_id: String) -> bool:
	return component_a_id == component_id or component_b_id == component_id


func connects_pin(component_id: String, pin_id: String) -> bool:
	return (
		(component_a_id == component_id and pin_a_id == pin_id)
		or (component_b_id == component_id and pin_b_id == pin_id)
	)
