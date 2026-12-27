class_name CapacitorBehavior
extends ComponentBehavior
## A capacitor between its first two pins: what all kinds share. The user sets its value; the JSON gives the default. The simulator
## keeps the charge, so the part itself is empty again after every stop.

const CAPACITANCE: StringName = &"capacitance_f"
const SIM_TYPES: PackedStringArray = ["capacitor_electrolytic", "capacitor_ceramic"]
## From the smallest ceramic one to the largest electrolytic one.
const ANY_RANGE_F := Vector2(ComponentBehaviors.PICOFARAD * 10.0, ComponentBehaviors.MICROFARAD * 10000.0)
const DEFAULT_ESR_OHM: float = 0.5
## [symbol, farads per unit], the largest last.
const UNITS: Array[Array] = [
	["pF", ComponentBehaviors.PICOFARAD], ["nF", ComponentBehaviors.NANOFARAD], ["µF", ComponentBehaviors.MICROFARAD],
]

## Underside of the body. As under an LED, the leads leave room for the plug of a wire and its turn.
const BODY_BOTTOM_MM: float = LightBehavior.FLANGE_MM
const LEAD_RADIUS_MM: float = 0.25

var capacitance_f: float = 0.0

## See CircuitSimulator.get_capacitor_state(). {} while nothing is simulated.
var _state: Dictionary = {}


func setup(instance: ComponentInstance) -> void:
	super(instance)
	set_capacitance_f(get_default_f())


## Smallest and largest value of this kind.
func get_range_f() -> Vector2:
	return ANY_RANGE_F


## Values that shops have in stock.
func get_presets_f() -> Array[float]:
	return []


func get_default_f() -> float:
	var limits_f: Vector2 = get_range_f()
	return clampf(data.get_sim_float("capacitance_f", limits_f.x), limits_f.x, limits_f.y)


func get_capacitance_f() -> float:
	return capacitance_f


## Limited to get_range_f().
func set_capacitance_f(farad: float) -> void:
	if is_finite(farad):
		capacitance_f = clampf(farad, get_range_f().x, get_range_f().y)


## A name printed on top would contradict a changed value.
func has_top_label() -> bool:
	return false


func get_wire_exit_radius_mm() -> float:
	return data.dimensions_mm.x * 0.5 + LightBehavior.WIRE_EXIT_RADIUS_MM - LightBehavior.LENS_RADIUS_MM


## The leads are part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


## Straight leads from the bench up into the body.
func _draw_leads(leads: PartMesh) -> void:
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		leads.tube(PartMaterials.tin(), PackedVector3Array([
			Vector3(pos_mm.x, 0.0, pos_mm.z), Vector3(pos_mm.x, BODY_BOTTOM_MM + 0.2, pos_mm.z),
		]), LEAD_RADIUS_MM, 12)


# ---------------------------------------------------------------------------
# Value
# ---------------------------------------------------------------------------
## "10 pF", "4.7 nF" or "100 µF", with as many decimals as the value has, up to three.
static func format_farad(farad: float) -> String:
	var unit: Array = get_unit(farad)
	return "%s %s" % [String.num(farad / float(unit[1]), 3).trim_suffix(".0"), unit[0]]


## The entry of UNITS that a capacitance is written in.
static func get_unit(farad: float) -> Array:
	# 1 µF may be stored a hair below a millionth
	for i: int in range(UNITS.size() - 1, 0, -1):
		if farad >= float(UNITS[i][1]) * (1.0 - CommandHistory.SAME_SHARE):
			return UNITS[i]
	return UNITS[0]


func get_value_spec(key: StringName) -> Dictionary:
	if key != CAPACITANCE:
		return {}
	return {
		"undo_label": "Change Capacitance", "range": get_range_f(), "changes_circuit": true, "presets": get_presets_f(),
	}


func get_value(_key: StringName) -> float:
	return capacitance_f


func set_value(_key: StringName, value: float) -> void:
	set_capacitance_f(value)


func format_value(_key: StringName) -> String:
	return format_farad(capacitance_f)


## Lets a click bring up its value and voltage while simulating.
func is_live_selectable() -> bool:
	return true


func get_snapshot() -> Dictionary:
	return { CAPACITANCE: capacitance_f }


func apply_snapshot(snapshot: Dictionary) -> void:
	set_capacitance_f(snapshot[CAPACITANCE])


func write_entry(entry: Dictionary) -> void:
	if not CommandHistory.is_same_number(capacitance_f, get_default_f()):
		entry["capacitance_f"] = capacitance_f


func read_entry(entry: Dictionary) -> void:
	set_capacitance_f(float(entry.get("capacitance_f", get_default_f())))


static func validate_entry(entry: Dictionary, part: ComponentData) -> String:
	if not entry.has("capacitance_f"):
		return ""
	if part != null and not SIM_TYPES.has(part.get_sim_type()):
		return Loc.t("has 'capacitance_f' but is not a capacitor.")
	var limits_f: Vector2 = ANY_RANGE_F
	if part != null:
		limits_f = (ComponentBehaviors.create(part) as CapacitorBehavior).get_range_f()
	var farad: Variant = entry["capacitance_f"]
	# Vector2 has less digits than the number in the file
	if (
		not is_finite_number(farad) or float(farad) < limits_f.x * (1.0 - CommandHistory.SAME_SHARE)
		or float(farad) > limits_f.y * (1.0 + CommandHistory.SAME_SHARE)
	):
		return Loc.t("has a 'capacitance_f' that is not from %s to %s.") % [format_farad(limits_f.x), format_farad(limits_f.y)]
	return ""


# ---------------------------------------------------------------------------
# Circuit
# ---------------------------------------------------------------------------
func get_capacitor() -> Dictionary:
	if data.pins.size() < 2:
		return {}
	return {
		"a": data.pins[0]["id"], "b": data.pins[1]["id"], "farad": capacitance_f,
		"ohm": float(data.specs.get("esr_ohm", DEFAULT_ESR_OHM)),
	}


func evaluate(solution: CircuitSolution) -> void:
	_state = solution.capacitors.get(component.instance_id, {})


func reset_visuals() -> void:
	_state = {}


## The voltage it has stored, while simulating.
func get_readouts() -> Dictionary:
	if _state.is_empty():
		return {}
	var volts: float = _state["voltage_v"]
	# Never "-0.00 V"
	return { "CapacitorVoltageLabel": "%.2f V" % (volts if absf(volts) >= 0.005 else 0.0) }
