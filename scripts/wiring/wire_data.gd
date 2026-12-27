class_name WireData
extends RefCounted
## Pure data record for one jumper wire between two component pins.
## All dimensions are in millimeters (mm); convert through Units when building 3D geometry.

const DEFAULT_RADIUS_MM: float = 0.6
## Room for bends: the bench area, from a wire lying on the ESD mat up to 200 mm above it.
const BEND_MIN_MM := Vector3(
	-WorkbenchBuilder.BENCH_WIDTH_MM * 0.5, WorkbenchBuilder.ESD_MAT_TOP_Y_MM + DEFAULT_RADIUS_MM,
	-WorkbenchBuilder.BENCH_DEPTH_MM * 0.5
)
const BEND_MAX_MM := Vector3(
	WorkbenchBuilder.BENCH_WIDTH_MM * 0.5, WorkbenchBuilder.ESD_MAT_TOP_Y_MM + 200.0,
	WorkbenchBuilder.BENCH_DEPTH_MM * 0.5
)
const MAX_BENDS: int = 16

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
## Colors that new wires can get by hand, like the ones of a set of DuPont jumpers.
const SWATCH_COLORS: Dictionary = {
	"Red": Color(0.86, 0.12, 0.12),
	"Black": Color(0.12, 0.12, 0.14),
	"Yellow": Color(0.95, 0.80, 0.15),
	"Green": Color(0.25, 0.78, 0.40),
	"Blue": Color(0.20, 0.55, 0.95),
	"Orange": Color(0.95, 0.50, 0.12),
	"White": Color(0.90, 0.90, 0.88),
	"Purple": Color(0.55, 0.32, 0.78),
}

var wire_id: String = ""
var component_a_id: String = ""
var pin_a_id: String = ""
var pin_a_type: String = ""
var component_b_id: String = ""
var pin_b_id: String = ""
var pin_b_type: String = ""
var color: Color = FALLBACK_COLOR
var radius_mm: float = DEFAULT_RADIUS_MM
## Points that the wire passes on its way from pin A to pin B, in the same coordinates as `pos_mm` of a
## part (the mat is at Y 753). Empty for a free arch. They stay where they are when a part moves.
var bends_mm := PackedVector3Array()


## Limits the bends to the room above the bench and to MAX_BENDS.
static func clean_bends_mm(bends: PackedVector3Array) -> PackedVector3Array:
	var clean := PackedVector3Array()
	for bend_mm: Vector3 in bends.slice(0, MAX_BENDS):
		if bend_mm.is_finite():
			clean.append(bend_mm.clamp(BEND_MIN_MM, BEND_MAX_MM))
	return clean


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
