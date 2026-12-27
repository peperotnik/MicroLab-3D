class_name ScopeBusDecoder
extends RefCounted
## Something that reads a protocol from channels of the oscilloscope and names what it finds. This is only the interface: a decoder
## overrides the functions here, and Oscilloscope.add_bus_decoder() gives it a lane below the traces.

## What a frame means, which decides its color.
enum Kind { START, ADDRESS, DATA, ACK, NACK, STOP, OTHER }


## A stretch of time with a label. The screen draws it as a pill that is aligned with the traces.
class ScopeBusAnnotation:
	extends RefCounted
	## Simulated time, as the samples of the oscilloscope.
	var start_sec: float = 0.0
	var end_sec: float = 0.0
	var protocol: String = ""
	var label: String = ""
	var kind: Kind = Kind.OTHER
	## False for a frame that is broken, such as one with a wrong stop bit.
	var valid: bool = true

	static func create(
		from_sec: float, to_sec: float, protocol_name: String, text: String, frame_kind: Kind = Kind.DATA, is_valid: bool = true
	) -> ScopeBusAnnotation:
		var annotation := ScopeBusAnnotation.new()
		annotation.start_sec = from_sec
		annotation.end_sec = maxf(from_sec, to_sec)
		annotation.protocol = protocol_name
		annotation.label = text
		annotation.kind = frame_kind
		annotation.valid = is_valid
		return annotation


## Name of the lane, such as "I2C".
func get_protocol() -> String:
	return ""


## Which channel carries which line: name of the line, such as "SDA" -> Oscilloscope.Probe.
func get_channel_bindings() -> Dictionary:
	return {}


## The frames that are at least partly between two times, in the order of their start.
func get_annotations(_start_sec: float, _end_sec: float) -> Array[ScopeBusAnnotation]:
	return []
