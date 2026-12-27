class_name ThermalModel
extends RefCounted
## How hot the parts get while the simulation runs, and which ones it kills. CircuitSimulator says how much of a limit in
## ComponentData.specs each load uses up. A part below its limits only gets warm. One above them heats up to BURNOUT_C, in about
## a second or faster the worse it is, and is broken from then on until the simulation stops.
##
## A board has a temperature of its own and one per pin, so that a pin can burn out and leave the rest alone.

const AMBIENT_C: float = 25.0
## From here on a part smokes.
const OVERHEAT_C: float = 85.0
const BURNOUT_C: float = 150.0
## How warm a part gets right at its limit, above AMBIENT_C, and how fast it gets there or cools down.
const WARM_RISE_C: float = 35.0
const SETTLE_SEC: float = 0.5
## Seconds from AMBIENT_C to BURNOUT_C just above the limit. At n times the limit it is that by the square root of n.
const SLOWEST_BURN_SEC: float = 1.5
const FASTEST_BURN_SEC: float = 0.25
## A temperature that is this close to BURNOUT_C has arrived.
const SETTLED_C: float = 0.05

enum Stage { NORMAL, OVERHEATING, BURNED_OUT }


## One temperature: a part, or one pin of a board.
class Spot:
	extends RefCounted
	var part_id: String = ""
	var pin_id: String = ""
	var temperature_c: float = AMBIENT_C
	## The worst load as a share of its limit, and what it is.
	var ratio: float = 0.0
	var reason: String = ""
	var is_burned_out: bool = false
	var burnout_reason: String = ""

	func get_target_c() -> float:
		return AMBIENT_C + (WARM_RISE_C * ratio if not is_burned_out else 0.0)

	func is_heating() -> bool:
		return ratio > 1.0 and not is_burned_out

	func get_stage() -> Stage:
		if is_burned_out:
			return Stage.BURNED_OUT
		return Stage.OVERHEATING if temperature_c >= OVERHEAT_C else Stage.NORMAL


## Key -> Spot, see get_key().
var _spots: Dictionary = {}


static func get_key(part_id: String, pin_id: String = "") -> String:
	return part_id if pin_id.is_empty() else CircuitGraph.make_pin_key(part_id, pin_id)


## Seconds that a load of `ratio` times the limit takes from room temperature to the end.
static func get_burn_sec(ratio: float) -> float:
	return clampf(SLOWEST_BURN_SEC / sqrt(maxf(ratio, 1.0)), FASTEST_BURN_SEC, SLOWEST_BURN_SEC)


## Everything is as cold and whole as new.
func reset() -> void:
	_spots.clear()


## Forgets the loads, before add_load() names the present ones.
func clear_loads() -> void:
	for spot: Spot in _spots.values():
		spot.ratio = 0.0


## Forgets parts that are gone.
func keep_parts(part_ids: Dictionary) -> void:
	for key: String in _spots.keys():
		if not part_ids.has((_spots[key] as Spot).part_id):
			_spots.erase(key)


## A load at `ratio` times its limit. `reason` says so in words. The worst one of a part or pin counts.
func add_load(part_id: String, pin_id: String, ratio: float, reason: String) -> void:
	var key: String = get_key(part_id, pin_id)
	var spot: Spot = _spots.get(key)
	if spot == null:
		spot = Spot.new()
		spot.part_id = part_id
		spot.pin_id = pin_id
		_spots[key] = spot
	if ratio > spot.ratio:
		spot.ratio = ratio
		spot.reason = reason


## Seconds until the next part burns out, or INF.
func get_sec_to_burnout() -> float:
	var soonest_sec: float = INF
	for spot: Spot in _spots.values():
		if spot.is_heating():
			soonest_sec = minf(soonest_sec, (BURNOUT_C - spot.temperature_c) / _get_heating_c_per_sec(spot))
	return soonest_sec


static func _get_heating_c_per_sec(spot: Spot) -> float:
	return (BURNOUT_C - AMBIENT_C) / get_burn_sec(spot.ratio)


## Lets the time pass. Returns the spot that burned out, or null. When several would at once it is only the worst one, because
## the others may be saved by the circuit that it opens.
func advance(sec: float) -> Spot:
	var burned: Spot = null
	for spot: Spot in _spots.values():
		if spot.is_heating():
			spot.temperature_c += _get_heating_c_per_sec(spot) * sec
			if spot.temperature_c >= BURNOUT_C - SETTLED_C:
				spot.temperature_c = BURNOUT_C
				if burned == null or spot.ratio > burned.ratio:
					burned = spot
		else:
			var target_c: float = spot.get_target_c()
			spot.temperature_c = target_c + (spot.temperature_c - target_c) * exp(-sec / SETTLE_SEC)
	if burned != null:
		burned.is_burned_out = true
		burned.burnout_reason = burned.reason
	return burned


## True while a part heats up or is hot enough to smoke, so that it is worth showing.
func is_alarming() -> bool:
	return _spots.values().any(func(spot: Spot) -> bool:
		return spot.is_heating() or spot.temperature_c >= OVERHEAT_C)


## True for a part that burned out as a whole, or for this one pin of it.
func is_burned_out(part_id: String, pin_id: String = "") -> bool:
	var spot: Spot = _spots.get(get_key(part_id, pin_id))
	return spot != null and spot.is_burned_out


## All spots that are not NORMAL, the worst first.
func get_hot_spots() -> Array[Spot]:
	var hot: Array[Spot] = []
	for spot: Spot in _spots.values():
		if spot.get_stage() != Stage.NORMAL:
			hot.append(spot)
	hot.sort_custom(func(a: Spot, b: Spot) -> bool:
		return a.get_stage() > b.get_stage() or (a.get_stage() == b.get_stage() and a.temperature_c > b.temperature_c))
	return hot


## { "temperature_c", "overheat_ratio", "is_burned_out", "burnout_reason", "burned_pins": pin IDs, "hot_pins": pin IDs,
## "stage": Stage } of a part: the worst of it and its pins. "is_burned_out" is also true when only pins are.
func get_state(part_id: String) -> Dictionary:
	var state: Dictionary = {
		"temperature_c": AMBIENT_C, "overheat_ratio": 0.0, "is_burned_out": false, "burnout_reason": "",
		"stage": Stage.NORMAL,
	}
	var burned_pins := PackedStringArray()
	var hot_pins := PackedStringArray()
	for spot: Spot in _spots.values():
		if spot.part_id != part_id:
			continue
		state["temperature_c"] = maxf(state["temperature_c"], spot.temperature_c)
		state["overheat_ratio"] = maxf(state["overheat_ratio"], spot.ratio)
		state["stage"] = maxi(state["stage"], spot.get_stage())
		if spot.is_burned_out:
			state["is_burned_out"] = true
			# What killed the whole part says more than what killed a pin
			if state["burnout_reason"].is_empty() or spot.pin_id.is_empty():
				state["burnout_reason"] = spot.burnout_reason
			if not spot.pin_id.is_empty():
				burned_pins.append(spot.pin_id)
		elif not spot.pin_id.is_empty() and spot.get_stage() == Stage.OVERHEATING:
			hot_pins.append(spot.pin_id)
	state["burned_pins"] = burned_pins
	state["hot_pins"] = hot_pins
	return state
