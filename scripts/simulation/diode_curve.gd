class_name DiodeCurve
extends RefCounted
## Current through a PN junction by its voltage, after Shockley: I(v) = I0 * (exp(v / slope_v) - 1), in series with the
## resistance of the part. `forward_v` is the voltage at REFERENCE_A, which says the same as I0 and is what data sheets print.

const REFERENCE_A: float = 0.01
## From this current on the curve goes straight up, so that exp() never overflows. No real part gets there.
const LINEAR_A: float = 10.0
## Volts per factor e of an LED. The forward voltage of an LED here means its whole range of brightness, so its curve is
## steep: 2.0 V at 0.1 mA as well as at 20 mA.
const LED_SLOPE_V: float = 0.0001
const LED_OHM: float = 0.1
## An open junction starts to conduct where it would carry this much.
const START_A: float = 0.000000002

var forward_v: float
var slope_v: float
## Resistance of the material and the leads, in series with the junction.
var ohm: float
## Above this voltage a Newton step may overshoot by any amount, see limit().
var critical_v: float
var start_v: float

var _linear_v: float
var _saturation_a: float


func _init(forward: float, slope: float = LED_SLOPE_V, series_ohm: float = LED_OHM) -> void:
	forward_v = forward
	slope_v = slope
	ohm = series_ohm
	_saturation_a = REFERENCE_A * exp(-forward / slope)
	_linear_v = forward + slope * log(LINEAR_A / REFERENCE_A)
	critical_v = forward + slope * log(slope / (sqrt(2.0) * REFERENCE_A))
	start_v = get_voltage(START_A)


func get_current(volts: float) -> float:
	if volts > _linear_v:
		return LINEAR_A * (1.0 + (volts - _linear_v) / slope_v) - _saturation_a
	return REFERENCE_A * exp((volts - forward_v) / slope_v) - _saturation_a


## Siemens at the point where the junction carries `current_a`.
func get_conductance(current_a: float) -> float:
	return minf(current_a + _saturation_a, LINEAR_A) / slope_v


## The junction voltage for a current above 0.
func get_voltage(current_a: float) -> float:
	var total_a: float = current_a + _saturation_a
	if total_a > LINEAR_A:
		return _linear_v + slope_v * (total_a / LINEAR_A - 1.0)
	return forward_v + slope_v * log(total_a / REFERENCE_A)


## Shortens a Newton step up the steep part of the curve (the "pnjlim" of SPICE): there the current, and not the voltage, tells
## how far to go.
func limit(new_v: float, old_v: float) -> float:
	if new_v <= critical_v or absf(new_v - old_v) <= 2.0 * slope_v:
		return new_v
	if old_v < critical_v:
		return critical_v
	if new_v < old_v:
		return new_v
	return old_v + slope_v * log(1.0 + (new_v - old_v) / slope_v)
