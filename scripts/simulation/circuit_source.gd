class_name CircuitSource
extends RefCounted
## Something that holds a voltage between two nodes of a CircuitTopology: a supply, a rail of a board, or a pin that a
## sketch drives.

## Most that a supply delivers when its part does not say.
const DEFAULT_MAX_A: float = 2.0
## Most that flows between a pin driven by a sketch and another source before it counts as a short circuit.
const DRIVEN_MAX_A: float = 0.1
## See give_way().
const DIODE_OHM: float = 0.001

var pos: String = ""
var neg: String = ""
## The supply or board it belongs to, and the pin of the board when a sketch drives it.
var part_id: String = ""
var pin_id: String = ""
## What a PWM pin gives on average, see get_level().
var volts: float = 0.0
## Internal resistance. Rails and pins of boards have none.
var ohm: float = 0.0
var max_a: float = DEFAULT_MAX_A
## Above 0.0 for a source that delivers no more than this and takes nothing back, see MnaSolver.add_limited_source(). It cannot be
## part of a short circuit.
var limit_a: float = 0.0
## True for everything on a board that runs a sketch. Any other voltage on its node is a short circuit, while the rail of an
## idle board gives way to a higher one, as behind a diode.
var is_driven: bool = false
## Part of the PWM period that the pin is HIGH, and its voltage then. A steady source has a duty of 1.0.
var duty: float = 1.0
var high_v: float = 0.0
## Real timing of the pulses, which only instruments need: how long one period is, when one began in simulated time, and how long the
## pin is HIGH in it. 0.0 for a steady source.
var period_sec: float = 0.0
var start_sec: float = 0.0
var high_sec: float = 0.0
## True while other sources already do its work, see SupplyLoops.
var is_idle: bool = false


static func create(pos_node: String, neg_node: String, high: float, pwm_duty: float = 1.0) -> CircuitSource:
	var source := CircuitSource.new()
	source.pos = pos_node
	source.neg = neg_node
	source.high_v = high
	source.duty = clampf(pwm_duty, 0.0, 1.0)
	source.volts = high * source.duty
	return source


func has_limit() -> bool:
	return limit_a > 0.0


## Lets a stronger bench supply on the same two nodes take over from this rail, which goes on as if behind a diode.
func give_way() -> void:
	ohm = DIODE_OHM
	limit_a = INF


func has_pulses() -> bool:
	return duty > 0.0 and duty < 1.0


## Voltage in the part of the PWM period that begins at `start` (0.0 to 1.0). All pins go HIGH together at 0.0.
func get_level(start: float) -> float:
	return high_v if duty > start else 0.0


func set_timing(period: float, start: float, high: float) -> void:
	period_sec = period
	start_sec = start
	high_sec = clampf(high, 0.0, period)


## True while instruments have edges to draw.
func is_pulsing() -> bool:
	return high_sec > 0.0 and high_sec < period_sec
