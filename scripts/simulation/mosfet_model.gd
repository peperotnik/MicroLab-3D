class_name MosfetModel
extends RefCounted
## An N-channel MOSFET: a channel from drain to source that the voltage between gate and source opens, after the square law of
## Shockley. The gate only leaks through GATE_OHM. Every power MOSFET also has a diode from source to drain.

const GATE_OHM: float = 10000000.0
## From this gate voltage on the channel is as wide open as it gets.
const ENHANCED_V: float = 3.0
## How softly the channel opens around the threshold: below 0.1 V less than that nothing flows.
const SOFTNESS_V: float = 0.012
## Part of the on resistance that is in the leads and the material. The channel has the rest.
const LEAD_SHARE: float = 0.5
## By how much more current flows in saturation per volt at the drain.
const SATURATION_SLOPE: float = 0.01
const BODY_DIODE_V: float = 0.7
const BODY_DIODE_SLOPE_V: float = 0.035
const BODY_DIODE_OHM: float = 0.01

var threshold_v: float
var on_ohm: float
var lead_ohm: float
var body: DiodeCurve

## Drive at the gate, see get_drive(), and its slope.
var _full_drive_v: float
var _gain: float


func _init(gate_threshold_v: float, resistance_ohm: float) -> void:
	threshold_v = gate_threshold_v
	on_ohm = resistance_ohm
	lead_ohm = resistance_ohm * LEAD_SHARE
	_full_drive_v = maxf(ENHANCED_V - gate_threshold_v, 0.1)
	_gain = 1.0 / (resistance_ohm * (1.0 - LEAD_SHARE) * _full_drive_v)
	body = DiodeCurve.new(BODY_DIODE_V, BODY_DIODE_SLOPE_V, BODY_DIODE_OHM)


## [volts by which the gate opens the channel, their slope]. They end at the drive of ENHANCED_V.
func get_drive(gate_v: float) -> PackedFloat64Array:
	var over: float = (gate_v - threshold_v) / SOFTNESS_V
	var drive_v: float = 0.0
	var slope: float = 0.0
	if over > 30.0:
		drive_v = gate_v - threshold_v
		slope = 1.0
	elif over > -60.0:
		var growth: float = exp(over)
		drive_v = SOFTNESS_V * log(1.0 + growth)
		slope = growth / (1.0 + growth)
	var part: float = drive_v / _full_drive_v
	if part >= 1.0:
		return [_full_drive_v, 0.0]
	return [drive_v * (2.0 - part), slope * 2.0 * (1.0 - part)]


## [amperes from drain to source, their slope by `channel_v`, their slope by `gate_v`].
func get_channel(channel_v: float, gate_v: float) -> PackedFloat64Array:
	var drive: PackedFloat64Array = get_drive(gate_v)
	var drive_v: float = drive[0]
	if channel_v <= 0.0:
		return [_gain * drive_v * channel_v, _gain * drive_v, _gain * channel_v * drive[1]]
	var stretch: float = 1.0 + SATURATION_SLOPE * channel_v
	if channel_v < drive_v:
		var shape: float = (drive_v - channel_v * 0.5) * channel_v
		return [
			_gain * shape * stretch,
			_gain * ((drive_v - channel_v) * stretch + shape * SATURATION_SLOPE),
			_gain * channel_v * stretch * drive[1],
		]
	var top: float = drive_v * drive_v * 0.5
	return [_gain * top * stretch, _gain * top * SATURATION_SLOPE, _gain * drive_v * stretch * drive[1]]
