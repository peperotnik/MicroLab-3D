class_name BjtModel
extends RefCounted
## An NPN transistor after Ebers and Moll, as two junctions that share the base.
##
## The junction from base to emitter carries the whole emitter current. The share `alpha` = beta / (beta + 1) of it comes in at the
## collector, whatever the voltage there: that is the active region. The junction from base to collector only conducts when
## the collector falls `saturation_v` above the emitter. It takes the base current that is left over then, and that is saturation.

## Volts per factor e of both junctions. Steeper than silicon at room temperature, so that 0.55 V is off (less than 1 uA)
## and 0.7 V holds for 1 mA as well as for 100 mA, which is how data sheets and textbooks tell it.
const SLOPE_V: float = 0.015
## Resistance of the leads and the material on each side.
const EMITTER_OHM: float = 0.05
const COLLECTOR_OHM: float = 0.05

var beta: float
var alpha: float
var saturation_v: float
var emitter: DiodeCurve
var collector: DiodeCurve


func _init(gain: float, forward_v: float, saturated_v: float) -> void:
	beta = gain
	alpha = gain / (gain + 1.0)
	saturation_v = saturated_v
	emitter = DiodeCurve.new(forward_v, SLOPE_V, EMITTER_OHM)
	collector = DiodeCurve.new(forward_v - saturated_v, SLOPE_V, COLLECTOR_OHM)
