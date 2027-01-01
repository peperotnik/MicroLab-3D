class_name ComponentBehavior
extends RefCounted
## What one kind of part does: its look, its state, and its role in the circuit. The base class is a
## part without any of that; each kind overrides only the hooks it needs.
##
## Every ComponentInstance owns one, made by ComponentBehaviors. The callers never ask what kind a
## part is: they call the hooks. To add a kind, subclass this and register it in ComponentBehaviors.

var data: ComponentData
## The part this belongs to. Null while only the JSON is checked or the model is built.
var component: ComponentInstance


# ---------------------------------------------------------------------------
# Component JSON
# ---------------------------------------------------------------------------
## Pins the JSON must declare, so that the simulation can address them.
func get_required_pins() -> PackedStringArray:
	return PackedStringArray()


## Checks the fields of "simulation" that only this kind has and writes them, with defaults, to
## `sim_clean`. Adds to `errors` and returns false when one is wrong.
func parse_simulation(
	_sim_raw: Dictionary, _sim_clean: Dictionary, _errors: PackedStringArray
) -> bool:
	return true


# ---------------------------------------------------------------------------
# Look
# ---------------------------------------------------------------------------
## Builds the procedural model, used while there is no model file. Runs before setup().
func build_model(parent: Node3D) -> void:
	ComponentFactory.build_box_body(parent, data)
	build_accents(parent)


## Details on top of the plain box body.
func build_accents(parent: Node3D) -> void:
	ComponentFactory.add_category_accents(parent, data)


func build_pin_visuals(parent: Node3D) -> void:
	ComponentFactory.add_pin_markers(parent, data)


## False where a dome, cap or knob takes up the top face.
func has_top_label() -> bool:
	return true


## Adds nodes that a placed part needs with or without a model file, such as a light. Not for ghosts.
func attach_nodes(_instance: ComponentInstance) -> void:
	pass


## Links the behavior to its part. Overrides call super first and may then set up the default state.
func setup(instance: ComponentInstance) -> void:
	component = instance


## Back to the unpowered look. What the user has set, such as a wiper, stays.
func reset_visuals() -> void:
	pass


## Where the visuals and pins are drawn relative to the part, in Godot units.
func get_visual_pose() -> Transform3D:
	return Transform3D.IDENTITY


## Where the selection outline starts, seen from the lower face of the part. Below 0 it also clears that face.
func get_outline_bottom_mm() -> float:
	return 0.0


## How far the visuals are lifted off the bench.
func get_lift_mm() -> float:
	return 0.0


## Drawn position of a pin, given its position from the JSON.
func pose_pin_mm(local_mm: Vector3) -> Vector3:
	return local_mm


# ---------------------------------------------------------------------------
# State that the user sets
# ---------------------------------------------------------------------------
## Describes a value that the Inspector can change with Undo, or {} when this kind does not have it:
## { "undo_label", "range": Vector2, "changes_circuit": true when the circuit must be solved again }.
## "is_toggle": true marks an on / off value (1.0 / 0.0). Each of its changes is an Undo step of its own.
## "keeps_examples": true lets it change in a running built-in example without Undo, so that no copy of the example is made.
func get_value_spec(_key: StringName) -> Dictionary:
	return {}


func get_value(_key: StringName) -> float:
	return 0.0


func set_value(_key: StringName, _value: float) -> void:
	pass


## The value as the Inspector shows it.
func format_value(_key: StringName) -> String:
	return ""


## Live inputs: what a hand does to the part while it is simulated, such as tilting a joystick. Unlike a value it is no user data:
## no Undo, nothing in the project file, and reset_visuals() ends it. Values are 0.0 to 1.0, on / off ones 1.0 / 0.0.
func get_live_input(_key: StringName) -> float:
	return 0.0


## Changes some of them at once. Returns true when the circuit has to be solved again.
func set_live_inputs(_values: Dictionary) -> bool:
	return false


## Inspector texts by label name, see InspectorReadoutSection.
func get_readouts() -> Dictionary:
	return {}


## True for parts with live controls or readings, which a click selects while simulating.
func is_live_selectable() -> bool:
	return false


## The on / off value that a click on the part flips while simulating, or "".
func get_click_toggle() -> StringName:
	return &""


## Where the board is black after this pin burned out.
func get_burn_mark_mm(pin_id: String) -> Vector3:
	return data.get_pin(pin_id)["pos_mm"]


## How far from its middle a wire must be before it may rise, in mm, for parts whose body is above their
## pins or stands tall beside them. 0.0 lets wires go straight up. See WireInstance.find_exit_mm().
func get_wire_exit_radius_mm() -> float:
	return 0.0


## Buttons and jumpers on the part itself. They have no colliders: ComponentInstance.pick_onboard_control()
## tests a ray against these boxes. Each is { "id": StringName, "center_mm", "size_mm": Vector3, "hint" }.
## An optional "facing" (direction) lets the part hide the control from behind.
## With "is_toggle" a click flips the value `id`, see get_value_spec(). Without it the control is a button
## that is held while simulating, see set_control_held(). With "is_trigger" a click while simulating selects the part and sets
## the live input `id` to 1.0.
func get_onboard_controls() -> Array[Dictionary]:
	return []


## Presses or releases a button of get_onboard_controls().
func set_control_held(_control_id: StringName, _held: bool) -> void:
	pass


## Everything that Undo and Duplicate must bring back. Never holds nodes.
func get_snapshot() -> Dictionary:
	return {}


func apply_snapshot(_snapshot: Dictionary) -> void:
	pass


## Takes over what changed outside the Undo history since the snapshot was made.
func update_snapshot(_snapshot: Dictionary) -> void:
	pass


## Adds the saved fields to the part's entry in a project file.
func write_entry(_entry: Dictionary) -> void:
	pass


## Reads them back. Fields missing in older files get their default. The entry was checked by
## ComponentBehaviors.validate_entry().
func read_entry(_entry: Dictionary) -> void:
	pass


# ---------------------------------------------------------------------------
# Circuit
# ---------------------------------------------------------------------------
## Groups of pins joined with zero resistance whether or not the simulation runs.
func get_joined_pin_groups() -> Array[PackedStringArray]:
	return data.internal_nets.duplicate()


## Groups that are joined only by what `simulator` knows or by a control, such as a pressed button.
func get_live_pin_groups(_simulator: CircuitSimulator) -> Array[PackedStringArray]:
	return []


## True when a wire plugged into this pin touches its metal.
func has_pin_contact(_pin_id: String) -> bool:
	return true


## Resistances between two pins: { "a": pin ID, "b": pin ID, "ohm" }. With "is_load": true the simulation asks get_load_ohm() for the
## present resistance, and "ohm" is only the one at rest.
func get_resistor_sections() -> Array[Dictionary]:
	return []


## What the section with "is_load" has now.
func get_load_ohm() -> float:
	return INF


## What one dynamic section identified by `load_key` has now (see get_resistor_sections()).
func get_section_load_ohm(_load_key: Variant) -> float:
	return get_load_ohm()


## True when the simulator should step advance_time() / get_sec_to_change() even without get_signal_output().
func has_timed_state() -> bool:
	return false


## Runs whenever the circuit is solved, as part of it. `supply_v` is the voltage of "a" above "b" with the present load, or 0.0
## without a supply. `frame` has the colors that a sketch has just sent to the node of link(), as 0xRRGGBB, and is empty most of the
## time. Returns true when get_load_ohm() has changed, for then the circuit is solved once more.
func update_load(_supply_v: float, _frame: PackedInt32Array) -> bool:
	return false


## False when these colors would change nothing, so that nothing has to be solved for them.
func wants_frame(_frame: PackedInt32Array) -> bool:
	return false


## True for a part that turns and needs advance_motion().
func has_motion() -> bool:
	return false


## Lets this much simulated time pass for something that moves without any effect on the circuit. Returns true when get_readouts()
## have changed.
func advance_motion(_sec: float) -> bool:
	return false


## Diodes and LEDs: { "anode": pin ID, "cathode": pin ID, "curve": DiodeCurve }.
func get_junctions() -> Array[Dictionary]:
	return []


## The part as a capacitor: { "a", "b": pin ID, "farad", "ohm": series resistance }. {} for all other parts.
func get_capacitor() -> Dictionary:
	return {}


## The part as a transistor: { "a": pin ID of the collector or drain, "b": of the base or gate, "c": of the emitter or source,
## "model": BjtModel or MosfetModel }. {} for all other parts.
func get_transistor() -> Dictionary:
	return {}


## The contacts of a relay: { "coil_a", "coil_b", "com", "no", "nc": pin ID, "contact_ohm", "open_ohm", "pull_in_v", "drop_out_v",
## "delay_sec" }. The coil is one of get_resistor_sections(). {} for all other parts.
func get_relay() -> Dictionary:
	return {}


## Active H-bridge motor driver descriptor (e.g. L298N), or {} for all other parts.
func get_h_bridge() -> Dictionary:
	return {}


## Active open-collector Darlington stepper driver descriptor (e.g. ULN2003), or {} for all other parts.
func get_uln2003_driver() -> Dictionary:
	return {}


## The output of a module that sends a signal by itself: { "pin": pin ID, "volts": what it gives while it is HIGH, "ohm": resistance
## behind it, > 0 }. It counts from the return pin of the part and is LOW without a supply of at least "min_v". {} for all other
## parts.
func get_signal_output() -> Dictionary:
	return {}


## What get_signal_output() does now, as long as the part has a supply.
func is_signal_high() -> bool:
	return false


## Simulated time until is_signal_high() may change by itself, or INF.
func get_sec_to_change() -> float:
	return INF


## Lets this much simulated time pass for that. Returns true when it changed.
func advance_time(_sec: float) -> bool:
	return false


## Groups of pins that a switch on this part can join, whatever it does now.
func get_switch_pin_groups() -> Array[PackedStringArray]:
	return []


## Pin ID -> voltage of every pin that this part holds at a fixed voltage, GND included.
func get_rails() -> Dictionary:
	return {}


## The part as a supply between two of its pins that does not care about any ground, such as a battery: { "pos", "neg": pin ID,
## "volts", "ohm": internal resistance, "max_a" }. Then get_rails() does not count. {} for all other parts. With "limit_a" it never
## delivers more than that and takes nothing back, so nothing about it is a short circuit.
func get_supply() -> Dictionary:
	return {}


## True for a board that only works while the circuit feeds its supply input, see
## ComponentData.get_external_power(). Until then its rails and signal pins are off.
func needs_external_power() -> bool:
	return false


## Two pins, [positive, negative], whose highest voltage within a PWM period evaluate() needs.
func get_peak_pins() -> PackedStringArray:
	return PackedStringArray()


## Optional I2C peripheral descriptor for BusManager: { "address": 0x3C, "sda": "SDA", "scl": "SCL", "gnd": "GND",
## "on_write": Callable, "on_read": Callable }. {} for parts that are not I2C peripherals.
func get_i2c_device() -> Dictionary:
	return {}


## Optional SPI peripheral descriptor for BusManager: { "mosi": "MOSI", "miso": "MISO", "sck": "SCK", "cs": "CS",
## "gnd": "GND", "on_transfer": Callable }. {} for parts that are not SPI peripherals.
func get_spi_device() -> Dictionary:
	return {}


## Finds the nodes evaluate() will look at. Kept in CircuitTopology.links until the wiring changes.
func link(_topology: CircuitTopology) -> Variant:
	return null


## Runs before the circuit is read, on every full evaluation.
func sync_controls(_simulator: CircuitSimulator) -> void:
	pass


## Reacts to the solved circuit: updates the visuals and reports a state.
func evaluate(_solution: CircuitSolution) -> void:
	pass


## Like evaluate(), but after a short circuit has cut the supply.
func cut_power(_solution: CircuitSolution) -> void:
	pass


static func is_finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
