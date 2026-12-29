class_name LiveBusDecoder
extends ScopeBusDecoder
## Live protocol decoder (I2C, SPI, UART) backed by BusManager events and routed through
## Oscilloscope's probed channels. Matches electrical net roots so probes on any point of a
## bus wire (board pin, breadboard rail, or peripheral pin) decode live traffic accurately.

const PROTOCOL_OFF: String = "OFF"
const PROTOCOL_I2C: String = BusManager.PROTOCOL_I2C
const PROTOCOL_SPI: String = BusManager.PROTOCOL_SPI
const PROTOCOL_UART: String = BusManager.PROTOCOL_UART
const PROTOCOLS: Array[String] = [PROTOCOL_OFF, PROTOCOL_I2C, PROTOCOL_SPI, PROTOCOL_UART]
## Baud options for the UART decoder bar (0 = Auto-detect from transmitter baud).
const UART_BAUD_PRESETS: Array[int] = [0, 9600, 19200, 38400, 57600, 115200]

var _scope: Oscilloscope = null
var _protocol: String = PROTOCOL_OFF
## Protocol -> { role_name -> Oscilloscope.Probe (CH1..CH4) }.
var _bindings: Dictionary = {
	PROTOCOL_I2C: { "SDA": Oscilloscope.Probe.CH1, "SCL": Oscilloscope.Probe.CH2 },
	PROTOCOL_SPI: {
		"SCK": Oscilloscope.Probe.CH1, "MOSI": Oscilloscope.Probe.CH2,
		"MISO": Oscilloscope.Probe.CH3, "CS": Oscilloscope.Probe.CH4,
	},
	PROTOCOL_UART: { "LINE": Oscilloscope.Probe.CH1 },
}
## 0 = Auto (accept any baud); >0 flags frames whose baud differs by more than 5% as invalid.
var _uart_baud: int = 0


func setup(scope: Oscilloscope) -> void:
	_scope = scope


func set_protocol(protocol: String) -> void:
	_protocol = protocol if protocol in PROTOCOLS else PROTOCOL_OFF


func get_protocol_mode() -> String:
	return _protocol


func is_active() -> bool:
	return _protocol != PROTOCOL_OFF


func set_channel(role: String, channel: int, protocol: String = "") -> void:
	var target: String = _protocol if protocol.is_empty() else protocol
	if not _bindings.has(target):
		return
	var map: Dictionary = _bindings[target]
	if map.has(role):
		map[role] = clampi(channel, 0, Oscilloscope.CHANNEL_COUNT - 1)


func get_channel(role: String, protocol: String = "") -> int:
	var target: String = _protocol if protocol.is_empty() else protocol
	if not _bindings.has(target):
		return Oscilloscope.Probe.CH1
	return int((_bindings[target] as Dictionary).get(role, Oscilloscope.Probe.CH1))


func set_uart_baud(baud: int) -> void:
	_uart_baud = maxi(baud, 0)


func get_uart_baud() -> int:
	return _uart_baud


# ---------------------------------------------------------------------------
# ScopeBusDecoder interface
# ---------------------------------------------------------------------------
func get_protocol() -> String:
	return "" if _protocol == PROTOCOL_OFF else _protocol


func get_channel_bindings() -> Dictionary:
	if not _bindings.has(_protocol):
		return {}
	return (_bindings[_protocol] as Dictionary).duplicate()


func get_annotations(start_sec: float, end_sec: float) -> Array[ScopeBusAnnotation]:
	var annotations: Array[ScopeBusAnnotation] = []
	if _protocol == PROTOCOL_OFF or _scope == null:
		return annotations
	var bus: BusManager = _get_bus_manager()
	if bus == null:
		return annotations
	for ev: BusManager.BusEvent in bus.get_events(start_sec, end_sec, _protocol):
		if _matches_event(bus, ev):
			_append_event_annotations(annotations, ev, start_sec, end_sec)
	annotations.sort_custom(func(a: ScopeBusAnnotation, b: ScopeBusAnnotation) -> bool: return a.start_sec < b.start_sec)
	return annotations


## All decoded annotations currently in the BusManager buffer that match the active probe bindings.
func get_all_matching_annotations() -> Array[ScopeBusAnnotation]:
	var annotations: Array[ScopeBusAnnotation] = []
	if _protocol == PROTOCOL_OFF or _scope == null:
		return annotations
	var bus: BusManager = _get_bus_manager()
	if bus == null:
		return annotations
	for ev: BusManager.BusEvent in bus.get_all_events(_protocol):
		if _matches_event(bus, ev):
			_append_event_annotations(annotations, ev, -INF, INF)
	annotations.sort_custom(func(a: ScopeBusAnnotation, b: ScopeBusAnnotation) -> bool: return a.start_sec < b.start_sec)
	return annotations


func get_matching_event_count() -> int:
	if _protocol == PROTOCOL_OFF or _scope == null:
		return 0
	var bus: BusManager = _get_bus_manager()
	if bus == null:
		return 0
	var count: int = 0
	for ev: BusManager.BusEvent in bus.get_all_events(_protocol):
		if _matches_event(bus, ev):
			count += 1
	return count


## Headless state snapshot for tests and tooling (requires no GPU readback).
func to_state_dict(view: Oscilloscope.View = null) -> Dictionary:
	var all_list: Array[ScopeBusAnnotation] = get_all_matching_annotations()
	var visible_list: Array[ScopeBusAnnotation] = []
	if view != null and view.span_sec > 0.0:
		visible_list = get_annotations(view.start_sec, view.start_sec + view.span_sec)
	return {
		"protocol": _protocol,
		"active": is_active(),
		"bindings": get_channel_bindings(),
		"baud_rate": _uart_baud,
		"event_count": get_matching_event_count(),
		"annotation_count": all_list.size(),
		"visible_annotations": _serialize_annotations(visible_list),
		"all_annotations": _serialize_annotations(all_list),
	}


static func _serialize_annotations(list: Array[ScopeBusAnnotation]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: ScopeBusAnnotation in list:
		out.append({
			"start_sec": item.start_sec,
			"end_sec": item.end_sec,
			"protocol": item.protocol,
			"label": item.label,
			"kind": item.kind,
			"valid": item.valid,
		})
	return out


func _get_bus_manager() -> BusManager:
	var sim: CircuitSimulator = _scope.get_simulator()
	return sim.get_bus_manager() if sim != null else null


func _probe_root(bus: BusManager, role: String) -> String:
	var ch: int = get_channel(role)
	var key: String = _scope.get_pin_key(ch)
	return bus.get_root_by_key(key) if not key.is_empty() else ""


func _matches_event(bus: BusManager, ev: BusManager.BusEvent) -> bool:
	match _protocol:
		PROTOCOL_I2C:
			var sda_root: String = _probe_root(bus, "SDA")
			var scl_root: String = _probe_root(bus, "SCL")
			return not sda_root.is_empty() and not scl_root.is_empty() and sda_root == ev.sda_root and scl_root == ev.scl_root
		PROTOCOL_SPI:
			var sck_root: String = _probe_root(bus, "SCK")
			if sck_root.is_empty() or sck_root != ev.sck_root:
				return false
			var mosi_root: String = _probe_root(bus, "MOSI")
			var miso_root: String = _probe_root(bus, "MISO")
			var data_match: bool = (
				(not mosi_root.is_empty() and mosi_root == ev.mosi_root)
				or (not miso_root.is_empty() and not ev.miso_root.is_empty() and miso_root == ev.miso_root)
			)
			if not data_match:
				return false
			var cs_root: String = _probe_root(bus, "CS")
			if not cs_root.is_empty() and not ev.cs_root.is_empty() and cs_root != ev.cs_root:
				return false
			return true
		PROTOCOL_UART:
			var line_root: String = _probe_root(bus, "LINE")
			return not line_root.is_empty() and line_root == ev.tx_root
	return false


func _append_event_annotations(
	out: Array[ScopeBusAnnotation], ev: BusManager.BusEvent, start_sec: float, end_sec: float
) -> void:
	match ev.protocol:
		PROTOCOL_I2C:
			var bit_sec: float = 1.0 / maxf(float(ev.clock_hz), 1000.0)
			var t: float = ev.start_sec
			_push_if_visible(out, ScopeBusAnnotation.create(t, t + bit_sec * 2.0, PROTOCOL_I2C, "S", Kind.START, true), start_sec, end_sec)
			t += bit_sec * 2.0
			var rw: String = "R" if ev.is_read else "W"
			var ack_txt: String = "ACK" if ev.acked else "NACK"
			var addr_label: String = "0x%02X %s %s" % [ev.address, rw, ack_txt]
			_push_if_visible(
				out,
				ScopeBusAnnotation.create(t, t + bit_sec * 9.0, PROTOCOL_I2C, addr_label, Kind.ADDRESS if ev.acked else Kind.NACK, ev.acked),
				start_sec, end_sec
			)
			t += bit_sec * 9.0
			if ev.acked:
				for b: int in ev.data:
					_push_if_visible(
						out,
						ScopeBusAnnotation.create(t, t + bit_sec * 9.0, PROTOCOL_I2C, "0x%02X" % b, Kind.DATA, true),
						start_sec, end_sec
					)
					t += bit_sec * 9.0
			if ev.send_stop:
				_push_if_visible(out, ScopeBusAnnotation.create(t, t + bit_sec * 2.0, PROTOCOL_I2C, "P", Kind.STOP, true), start_sec, end_sec)
		PROTOCOL_SPI:
			var label: String = "TX:0x%02X / RX:0x%02X" % [ev.tx_byte, ev.rx_byte]
			_push_if_visible(out, ScopeBusAnnotation.create(ev.start_sec, ev.end_sec, PROTOCOL_SPI, label, Kind.DATA, ev.valid), start_sec, end_sec)
		PROTOCOL_UART:
			var bit_sec: float = 1.0 / clampf(float(ev.baud_rate), 300.0, 250000.0)
			var frame_sec: float = bit_sec * 10.0
			var baud_ok: bool = ev.valid
			if _uart_baud > 0:
				var max_b: float = float(maxi(_uart_baud, ev.baud_rate))
				baud_ok = baud_ok and (absf(float(_uart_baud - ev.baud_rate)) / max_b <= BusManager.UART_BAUD_TOLERANCE)
			var t: float = ev.start_sec
			for b: int in ev.data:
				var label: String = "'%s' 0x%02X" % [String.chr(b), b] if (b >= 0x20 and b <= 0x7E) else "0x%02X" % b
				_push_if_visible(out, ScopeBusAnnotation.create(t, t + frame_sec, PROTOCOL_UART, label, Kind.DATA, baud_ok), start_sec, end_sec)
				t += frame_sec


static func _push_if_visible(
	out: Array[ScopeBusAnnotation], item: ScopeBusAnnotation, start_sec: float, end_sec: float
) -> void:
	if item.end_sec > start_sec and item.start_sec < end_sec:
		out.append(item)
