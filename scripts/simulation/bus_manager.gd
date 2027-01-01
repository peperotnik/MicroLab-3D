class_name BusManager
extends RefCounted
## Electrical multi-board bus layer for I2C (Wire), SPI, and UART (Serial / Serial1 / SoftwareSerial).
## Routes bus transactions across placed programmable boards and bus-capable peripherals using the
## live CircuitTopology supernodes, enforcing electrical net continuity and shared common GND.
## Also records timestamped BusEvents for the Oscilloscope Live Bus Decoder and synthesizes
## aligned digital pulse trains (SignalState.Pulse) when the oscilloscope is recording.

const PROTOCOL_I2C: String = "I2C"
const PROTOCOL_SPI: String = "SPI"
const PROTOCOL_UART: String = "UART"

const I2C_ACK: int = 0
const I2C_NACK_ADDR: int = 2
const DEFAULT_I2C_CLOCK_HZ: int = 100000
const DEFAULT_SPI_CLOCK_HZ: int = 1000000
const DEFAULT_UART_BAUD: int = 9600
## Relative baud-rate tolerance before UART framing errors / garbling occur (5%).
const UART_BAUD_TOLERANCE: float = 0.05
## Maximum bus events kept in the rolling buffer for live oscilloscope decoding.
const MAX_EVENTS: int = 512
## Maximum age of kept bus events in simulated seconds (matches Oscilloscope.KEPT_PULSES_SEC).
const KEPT_EVENTS_SEC: float = 17.0
## Maximum synthesized waveform pulses emitted per single transaction to keep tracing fast.
const MAX_PULSES_PER_EVENT: int = 160
## Cap visual SPI pulse clock so 8-bit frames remain readable at 100 us/div (minimum scope timebase).
const VISUAL_SPI_MAX_HZ: float = 50000.0
const VISUAL_I2C_MAX_HZ: float = 100000.0


## Emitted whenever a bus transaction is recorded.
signal bus_event_recorded(event: BusEvent)


## One completed bus transaction or UART burst, timestamped in simulated seconds.
class BusEvent:
	extends RefCounted
	var protocol: String = ""
	var start_sec: float = 0.0
	var end_sec: float = 0.0
	var valid: bool = true
	var master_id: String = ""
	var logic_v: float = ComponentData.DEFAULT_LOGIC_V
	# I2C
	var sda_root: String = ""
	var scl_root: String = ""
	var address: int = 0
	var is_read: bool = false
	var acked: bool = false
	var send_stop: bool = true
	var clock_hz: int = DEFAULT_I2C_CLOCK_HZ
	# SPI
	var sck_root: String = ""
	var mosi_root: String = ""
	var miso_root: String = ""
	var cs_root: String = ""
	var tx_byte: int = 0
	var rx_byte: int = 0
	var spi_mode: int = 0
	var bit_order: int = 1
	# UART + I2C payload
	var tx_root: String = ""
	var baud_rate: int = DEFAULT_UART_BAUD
	var baud_mismatch: bool = false
	var data := PackedByteArray()


## Registered I2C peripheral or slave board on the electrical netlist.
class I2cDevice:
	extends RefCounted
	var instance_id: String = ""
	var address: int = 0
	var get_address: Callable = Callable()
	var sda_pin: String = ""
	var scl_pin: String = ""
	var gnd_pin: String = ""
	var on_write: Callable = Callable()
	var on_read: Callable = Callable()
	var is_powered: Callable = Callable()
	var is_board: bool = false
	var is_builtin: bool = false


## Registered SPI peripheral (Tasks B-C displays/sensors and unit-test mocks).
class SpiDevice:
	extends RefCounted
	var instance_id: String = ""
	var mosi_pin: String = ""
	var miso_pin: String = ""
	var sck_pin: String = ""
	var cs_pin: String = ""
	var gnd_pin: String = ""
	var on_transfer: Callable = Callable()
	var is_powered: Callable = Callable()
	var is_builtin: bool = false


## Registered UART port (Serial, Serial1, or SoftwareSerial) on a board.
class UartEndpoint:
	extends RefCounted
	var board_id: String = ""
	var port_id: String = ""
	var rx_pin: String = ""
	var tx_pin: String = ""
	var baud_rate: int = 0
	var on_receive: Callable = Callable()
	var on_baud_mismatch: Callable = Callable()


## Live board reference so BusManager can read un-synced pin states (e.g. CS LOW in same ms).
class BoardContext:
	extends RefCounted
	var board_id: String = ""
	var runtime: McuRuntime = null
	var logic_v: float = ComponentData.DEFAULT_LOGIC_V


## Lightweight Union-Find for physical GND plane continuity (including internal GND ties).
class GroundGroups:
	extends RefCounted
	var _parent: Dictionary = {}

	func find(node: String) -> String:
		var cur: String = node
		while _parent.has(cur):
			cur = String(_parent[cur])
		var walk: String = node
		while _parent.has(walk):
			var nxt: String = String(_parent[walk])
			_parent[walk] = cur
			walk = nxt
		return cur

	func join(a: String, b: String) -> void:
		if a.is_empty() or b.is_empty():
			return
		var ra: String = find(a)
		var rb: String = find(b)
		if ra != rb:
			_parent[rb] = ra


var _simulator: CircuitSimulator = null
var _topology: CircuitTopology = null
var _solution: CircuitSolution = null
var _sources: CircuitSimulator.Sources = null
var _gnd_groups := GroundGroups.new()
## instance_id -> primary GND root in _topology.
var _device_grounds: Dictionary = {}
## board_id -> BoardContext.
var _boards: Dictionary = {}
## board_id -> I2cDevice (MCU boards acting as I2C slaves via Wire.begin(addr)).
var _i2c_slaves: Dictionary = {}
## instance_id -> I2cDevice (built-in peripherals like OLED + externally registered devices).
var _i2c_devices: Dictionary = {}
## instance_id -> SpiDevice (built-in peripherals + externally registered devices).
var _spi_devices: Dictionary = {}
## "board_id::port_id" -> UartEndpoint.
var _uart_endpoints: Dictionary = {}
## board_id -> { "sda": pin_id, "scl": pin_id } for active I2C bus idle voltage reporting.
var _active_i2c_pins: Dictionary = {}
## board_id -> { "mosi", "miso", "sck", "cs": pin_id } for active SPI bus idle voltage reporting.
var _active_spi_pins: Dictionary = {}
## Net root -> idle voltage (V) for active bus lines (read by Oscilloscope only).
var _bus_idle_v: Dictionary = {}
## Rolling log of timestamped BusEvents.
var _events: Array[BusEvent] = []
## Bus key -> end_sec of the last scheduled frame so back-to-back calls in one ms never overlap.
var _bus_cursors_sec: Dictionary = {}


# ---------------------------------------------------------------------------
# Lifecycle & Circuit Sync
# ---------------------------------------------------------------------------
func reset() -> void:
	_topology = null
	_solution = null
	_sources = null
	reset_boards()
	# Remove built-in devices; preserve any manually registered test peripherals until unregistered,
	# or clear built-ins on re-sync.
	for dev_id: String in _i2c_devices.keys():
		if (_i2c_devices[dev_id] as I2cDevice).is_builtin:
			_i2c_devices.erase(dev_id)
	for dev_id: String in _spi_devices.keys():
		if (_spi_devices[dev_id] as SpiDevice).is_builtin:
			_spi_devices.erase(dev_id)


## Clears MCU board registrations and bus events while preserving the current circuit topology
## and built-in peripheral hooks (called by McuSimulation.start()/stop() so setup() at t=0 sees peripherals).
func reset_boards() -> void:
	_boards.clear()
	_i2c_slaves.clear()
	_uart_endpoints.clear()
	_active_i2c_pins.clear()
	_active_spi_pins.clear()
	_bus_idle_v.clear()
	_events.clear()
	_bus_cursors_sec.clear()


func clear_all_registrations() -> void:
	reset()
	_i2c_devices.clear()
	_spi_devices.clear()


func clear_events() -> void:
	_events.clear()
	_bus_cursors_sec.clear()


## Synchronizes electrical netlist, ground planes, and built-in peripheral hooks from CircuitSimulator.
func sync_circuit(
	simulator: CircuitSimulator,
	topology: CircuitTopology,
	solution: CircuitSolution,
	sources: CircuitSimulator.Sources
) -> void:
	_simulator = simulator
	var same_topology: bool = (topology != null and topology == _topology)
	_topology = topology
	_solution = solution
	_sources = sources
	if same_topology:
		for dev: I2cDevice in _i2c_devices.values():
			if dev.get_address.is_valid():
				dev.address = int(dev.get_address.call()) & 0x7F
		return
	_gnd_groups = GroundGroups.new()
	_device_grounds.clear()
	if topology == null:
		_bus_idle_v.clear()
		return
	# Join all GND pins of each component into one ground plane, plus explicit solver ties (0 V ties).
	for comp: ComponentInstance in topology.components:
		if comp.get_behavior() is PinGridBehavior:
			continue
		var first_gnd: String = ""
		for pin: Dictionary in comp.component_data.pins:
			if pin["type"] == CircuitGraph.TYPE_GND:
				var root: String = topology.find_pin(comp.instance_id, pin["id"])
				if first_gnd.is_empty():
					first_gnd = root
				else:
					_gnd_groups.join(first_gnd, root)
		if first_gnd.is_empty() and topology.grounds.has(comp.instance_id):
			first_gnd = String(topology.grounds[comp.instance_id])
		if not first_gnd.is_empty():
			_device_grounds[comp.instance_id] = first_gnd
	if sources != null:
		for tie: PackedStringArray in sources.ties:
			if tie.size() >= 2:
				_gnd_groups.join(tie[0], tie[1])
	# Refresh built-in peripheral hooks (e.g. OledBehavior -> 0x3C I2C device, future SPI/I2C modules).
	for dev_id: String in _i2c_devices.keys():
		if (_i2c_devices[dev_id] as I2cDevice).is_builtin:
			_i2c_devices.erase(dev_id)
	for dev_id: String in _spi_devices.keys():
		if (_spi_devices[dev_id] as SpiDevice).is_builtin:
			_spi_devices.erase(dev_id)
	for comp: ComponentInstance in topology.components:
		var behavior: ComponentBehavior = comp.get_behavior()
		if behavior is Mpu6050Behavior:
			(behavior as Mpu6050Behavior).bind_bus_manager(self)
		var i2c_spec: Dictionary = behavior.get_i2c_device()
		if not i2c_spec.is_empty():
			var dev := I2cDevice.new()
			dev.instance_id = comp.instance_id
			dev.address = int(i2c_spec.get("address", 0)) & 0x7F
			dev.get_address = i2c_spec.get("get_address", Callable())
			if dev.get_address.is_valid():
				dev.address = int(dev.get_address.call()) & 0x7F
			dev.sda_pin = String(i2c_spec.get("sda", "SDA"))
			dev.scl_pin = String(i2c_spec.get("scl", "SCL"))
			dev.gnd_pin = String(i2c_spec.get("gnd", "GND"))
			dev.on_write = i2c_spec.get("on_write", Callable())
			dev.on_read = i2c_spec.get("on_read", Callable())
			dev.is_powered = i2c_spec.get("is_powered", Callable())
			dev.is_builtin = true
			_i2c_devices[comp.instance_id] = dev
		var spi_spec: Dictionary = behavior.get_spi_device()
		if not spi_spec.is_empty():
			var sdev := SpiDevice.new()
			sdev.instance_id = comp.instance_id
			sdev.mosi_pin = String(spi_spec.get("mosi", "MOSI"))
			sdev.miso_pin = String(spi_spec.get("miso", ""))
			sdev.sck_pin = String(spi_spec.get("sck", "SCK"))
			sdev.cs_pin = String(spi_spec.get("cs", "CS"))
			sdev.gnd_pin = String(spi_spec.get("gnd", "GND"))
			sdev.on_transfer = spi_spec.get("on_transfer", Callable())
			sdev.is_powered = spi_spec.get("is_powered", Callable())
			sdev.is_builtin = true
			_spi_devices[comp.instance_id] = sdev
	_refresh_bus_idle_voltages()


# ---------------------------------------------------------------------------
# Registration API (MCU Boards & Peripherals — also ready for Tasks B & C)
# ---------------------------------------------------------------------------
func register_board(board_id: String, runtime: McuRuntime, logic_v: float) -> void:
	var ctx := BoardContext.new()
	ctx.board_id = board_id
	ctx.runtime = runtime
	ctx.logic_v = logic_v
	_boards[board_id] = ctx


func unregister_board(board_id: String) -> void:
	_boards.erase(board_id)
	_i2c_slaves.erase(board_id)
	_active_i2c_pins.erase(board_id)
	_active_spi_pins.erase(board_id)
	for key: String in _uart_endpoints.keys():
		if (_uart_endpoints[key] as UartEndpoint).board_id == board_id:
			_uart_endpoints.erase(key)
	_refresh_bus_idle_voltages()


func register_i2c_slave(board_id: String, address: int, sda_pin: String, scl_pin: String) -> void:
	var dev := I2cDevice.new()
	dev.instance_id = board_id
	dev.address = address & 0x7F
	dev.sda_pin = sda_pin
	dev.scl_pin = scl_pin
	dev.is_board = true
	_i2c_slaves[board_id] = dev
	note_i2c_pins(board_id, sda_pin, scl_pin)


func unregister_i2c_slave(board_id: String) -> void:
	_i2c_slaves.erase(board_id)


func note_i2c_pins(board_id: String, sda_pin: String, scl_pin: String) -> void:
	if not sda_pin.is_empty() and not scl_pin.is_empty():
		_active_i2c_pins[board_id] = { "sda": sda_pin, "scl": scl_pin }
		_refresh_bus_idle_voltages()


func note_spi_pins(board_id: String, mosi_pin: String, miso_pin: String, sck_pin: String, cs_pin: String = "") -> void:
	_active_spi_pins[board_id] = { "mosi": mosi_pin, "miso": miso_pin, "sck": sck_pin, "cs": cs_pin }
	_refresh_bus_idle_voltages()


## Registers an external or test I2C peripheral on the bus.
func register_i2c_device(
	instance_id: String,
	address: int,
	sda_pin: String,
	scl_pin: String,
	gnd_pin: String,
	on_write: Callable,
	on_read: Callable = Callable(),
	is_powered: Callable = Callable()
) -> void:
	var dev := I2cDevice.new()
	dev.instance_id = instance_id
	dev.address = address & 0x7F
	dev.sda_pin = sda_pin
	dev.scl_pin = scl_pin
	dev.gnd_pin = gnd_pin
	dev.on_write = on_write
	dev.on_read = on_read
	dev.is_powered = is_powered
	dev.is_builtin = false
	_i2c_devices[instance_id] = dev


func unregister_i2c_device(instance_id: String) -> void:
	_i2c_devices.erase(instance_id)


## Registers an external or test SPI peripheral (used by Tasks B-C SPI displays and unit tests).
func register_spi_device(
	instance_id: String,
	mosi_pin: String,
	miso_pin: String,
	sck_pin: String,
	cs_pin: String,
	gnd_pin: String,
	on_transfer: Callable,
	is_powered: Callable = Callable()
) -> void:
	var dev := SpiDevice.new()
	dev.instance_id = instance_id
	dev.mosi_pin = mosi_pin
	dev.miso_pin = miso_pin
	dev.sck_pin = sck_pin
	dev.cs_pin = cs_pin
	dev.gnd_pin = gnd_pin
	dev.on_transfer = on_transfer
	dev.is_powered = is_powered
	dev.is_builtin = false
	_spi_devices[instance_id] = dev


func unregister_spi_device(instance_id: String) -> void:
	_spi_devices.erase(instance_id)


func register_uart_endpoint(
	board_id: String,
	port_id: String,
	rx_pin: String,
	tx_pin: String,
	baud_rate: int,
	on_receive: Callable,
	on_baud_mismatch: Callable = Callable()
) -> void:
	var ep := UartEndpoint.new()
	ep.board_id = board_id
	ep.port_id = port_id
	ep.rx_pin = rx_pin
	ep.tx_pin = tx_pin
	ep.baud_rate = baud_rate
	ep.on_receive = on_receive
	ep.on_baud_mismatch = on_baud_mismatch
	_uart_endpoints["%s::%s" % [board_id, port_id]] = ep
	_refresh_bus_idle_voltages()


func unregister_uart_endpoint(board_id: String, port_id: String) -> void:
	_uart_endpoints.erase("%s::%s" % [board_id, port_id])
	_refresh_bus_idle_voltages()


# ---------------------------------------------------------------------------
# Electrical Net & Common GND Helpers
# ---------------------------------------------------------------------------
## Net root of a component pin, or "" if topology is absent, pin is unknown, or pin burned out.
func get_pin_root(instance_id: String, pin_id: String) -> String:
	if _topology == null or instance_id.is_empty() or pin_id.is_empty():
		return ""
	var key: String = CircuitGraph.make_pin_key(instance_id, pin_id)
	if not _topology.has_key(key):
		return ""
	if _solution != null and (_solution.dead_pins.has(key) or _solution.dead_parts.has(instance_id)):
		return ""
	return _topology.find(key)


## Net root of any pin key ("instance_id::pin_id"), or "" if unknown.
func get_root_by_key(pin_key: String) -> String:
	if _topology == null or pin_key.is_empty() or not _topology.has_key(pin_key):
		return ""
	return _topology.find(pin_key)


## True when two devices share an electrically continuous GND reference.
func has_common_gnd(comp_a_id: String, comp_b_id: String, gnd_pin_b: String = "") -> bool:
	if comp_a_id == comp_b_id:
		return true
	if _simulator != null and not _simulator.strict_common_ground:
		return true
	if _topology == null:
		return false
	var gnd_a: String = _device_grounds.get(comp_a_id, "")
	var gnd_b: String = ""
	if not gnd_pin_b.is_empty():
		gnd_b = get_pin_root(comp_b_id, gnd_pin_b)
	if gnd_b.is_empty():
		gnd_b = _device_grounds.get(comp_b_id, "")
	if gnd_a.is_empty() or gnd_b.is_empty():
		return false
	return _gnd_groups.find(gnd_a) == _gnd_groups.find(gnd_b)


## Alias for has_common_gnd().
func shares_common_gnd(comp_a_id: String, comp_b_id: String, gnd_pin_b: String = "") -> bool:
	return has_common_gnd(comp_a_id, comp_b_id, gnd_pin_b)


## Routes a TM1637 proprietary 2-wire CLK/DIO display update to any wired, powered Tm1637Behavior
## sharing common GND. Intentionally separate from I2C (TM1637 is NOT an I2C device).
func tm1637_update(
	master_id: String,
	clk_pin: String,
	dio_pin: String,
	segments: PackedByteArray,
	brightness: int,
	display_on: bool
) -> bool:
	if _simulator == null or _simulator.has_short_circuit() or _topology == null:
		return false
	var clk_root: String = get_pin_root(master_id, clk_pin)
	var dio_root: String = get_pin_root(master_id, dio_pin)
	if clk_root.is_empty() or dio_root.is_empty() or clk_root == dio_root:
		return false
	var updated_any: bool = false
	for comp: ComponentInstance in _topology.components:
		var behavior: ComponentBehavior = comp.get_behavior()
		if not behavior is Tm1637Behavior:
			continue
		if not has_common_gnd(master_id, comp.instance_id, "GND"):
			continue
		if get_pin_root(comp.instance_id, "CLK") != clk_root:
			continue
		if get_pin_root(comp.instance_id, "DIO") != dio_root:
			continue
		if (behavior as Tm1637Behavior).apply_tm1637_command(segments, brightness, display_on):
			updated_any = true
	return updated_any


## Traces the real CircuitTopology netlist from an MCU's configured rowPins and colPins to any
## wired Keypad4x4Behavior's R1..R4 and C1..C4 pins (supporting any pin order / breadboard routing).
## Returns logical (row, col) pairs of keys that are both physically pressed AND fully wired.
## Missing row or column wires yield isolated roots and will never register.
func scan_keypad_matrix(
	board_id: String,
	row_pins: PackedStringArray,
	col_pins: PackedStringArray
) -> Array[Vector2i]:
	var hits: Array[Vector2i] = []
	if _simulator == null or _simulator.has_short_circuit() or _topology == null:
		return hits
	if board_id.is_empty() or row_pins.is_empty() or col_pins.is_empty():
		return hits
	var row_roots := PackedStringArray()
	row_roots.resize(row_pins.size())
	for r: int in row_pins.size():
		row_roots[r] = get_pin_root(board_id, row_pins[r])
	var col_roots := PackedStringArray()
	col_roots.resize(col_pins.size())
	for c: int in col_pins.size():
		col_roots[c] = get_pin_root(board_id, col_pins[c])

	for comp: ComponentInstance in _topology.components:
		var behavior: ComponentBehavior = comp.get_behavior()
		if not behavior is Keypad4x4Behavior:
			continue
		if _solution != null and _solution.dead_parts.has(comp.instance_id):
			continue
		var kp := behavior as Keypad4x4Behavior
		var kp_row_roots := PackedStringArray()
		kp_row_roots.resize(Keypad4x4Behavior.ROWS)
		for pr: int in Keypad4x4Behavior.ROWS:
			kp_row_roots[pr] = get_pin_root(comp.instance_id, Keypad4x4Behavior.ROW_PINS[pr])
		var kp_col_roots := PackedStringArray()
		kp_col_roots.resize(Keypad4x4Behavior.COLS)
		for pc: int in Keypad4x4Behavior.COLS:
			kp_col_roots[pc] = get_pin_root(comp.instance_id, Keypad4x4Behavior.COL_PINS[pc])
		for pr: int in Keypad4x4Behavior.ROWS:
			var kr: String = kp_row_roots[pr]
			if kr.is_empty():
				continue
			for pc: int in Keypad4x4Behavior.COLS:
				if not kp.is_key_pressed_index(pr * Keypad4x4Behavior.COLS + pc):
					continue
				var kc: String = kp_col_roots[pc]
				if kc.is_empty() or kr == kc:
					continue
				# Normal orientation: MCU row -> keypad R, MCU col -> keypad C
				for r: int in row_roots.size():
					if row_roots[r] == kr:
						for c: int in col_roots.size():
							if col_roots[c] == kc:
								hits.append(Vector2i(r, c))
				# Transposed orientation (passive switch symmetry): MCU row -> keypad C, MCU col -> keypad R
				for r: int in row_roots.size():
					if row_roots[r] == kc:
						for c: int in col_roots.size():
							if col_roots[c] == kr:
								hits.append(Vector2i(r, c))
	return hits


## Reads a validly powered, common-GND DHT22 sensor wired to `board_id`'s `pin_id`.
## Delegates to CircuitSimulator.get_dht22_reading() and returns NAN values when unavailable.
func read_dht22(board_id: String, pin_id: String) -> Dictionary:
	if _simulator == null:
		return { "ok": false, "temperature_c": NAN, "humidity_pct": NAN, "instance_id": "" }
	return _simulator.get_dht22_reading(board_id, pin_id)


## Live voltage of `pin_id` above `gnd_pin` on `instance_id`, or NAN when floating / isolated.
## Checks live MCU MODE_OUTPUT drivers on the net first (same-ms immediate visibility for GPIO-driven
## address pins like MPU6050 AD0), then falls back to the latest solved MNA voltages in _solution.
func get_pin_voltage_above_gnd(instance_id: String, pin_id: String, gnd_pin: String = "GND") -> float:
	if _topology == null or _solution == null:
		return NAN
	var root: String = get_pin_root(instance_id, pin_id)
	if not root.is_empty():
		for board_id: String in _boards:
			if not _solution.is_board_powered(board_id):
				continue
			if not has_common_gnd(board_id, instance_id, gnd_pin):
				continue
			var ctx: BoardContext = _boards[board_id]
			if ctx.runtime == null:
				continue
			var states: Dictionary = ctx.runtime.get_pin_states()
			for pid: String in states:
				if get_pin_root(board_id, pid) == root:
					var st: Dictionary = states[pid]
					if int(st.get("mode", McuRuntime.MODE_UNSET)) == McuRuntime.MODE_OUTPUT:
						if int(st.get("pwm", -1)) >= 0:
							return ctx.logic_v * (float(st["pwm"]) / float(McuRuntime.PWM_MAX))
						return ctx.logic_v if int(st.get("value", 0)) != 0 else 0.0
	return CircuitSolution.get_difference_v(
		_solution.get_pin_state(instance_id, pin_id),
		_solution.get_pin_state(instance_id, gnd_pin)
	)


## True when a net is actively pulled LOW right now (checking live MCU pin states before solved voltages,
## so digitalWrite(CS, LOW); SPI.transfer(); digitalWrite(CS, HIGH); works inside the same 1 ms slice).
func is_net_low(root: String, ref_board_id: String = "") -> bool:
	if root.is_empty() or _topology == null:
		return false
	# 1. Check live MCU pin outputs on this net first (same-ms immediate visibility).
	var saw_live_driver: bool = false
	for board_id: String in _boards:
		if _solution != null and not _solution.is_board_powered(board_id):
			continue
		if not ref_board_id.is_empty() and not has_common_gnd(ref_board_id, board_id):
			continue
		var ctx: BoardContext = _boards[board_id]
		if ctx.runtime == null:
			continue
		var states: Dictionary = ctx.runtime.get_pin_states()
		for pid: String in states:
			if get_pin_root(board_id, pid) == root:
				var st: Dictionary = states[pid]
				if int(st.get("mode", McuRuntime.MODE_UNSET)) == McuRuntime.MODE_OUTPUT:
					saw_live_driver = true
					if int(st.get("value", 0)) == 0 and int(st.get("pwm", -1)) < 0:
						return true
	if saw_live_driver:
		return false
	# 2. Fall back to the solved circuit state (e.g., CS wired directly to GND or resistor pull-down).
	if _solution != null and _topology.pins.has(root):
		var keys: Array = _topology.pins[root]
		if not keys.is_empty():
			var pin_state: Dictionary = _solution.pin_states.get(keys[0], {})
			if not pin_state.is_empty() and String(pin_state.get("state", "floating")) != "floating":
				var ref_v: float = float(pin_state.get("voltage_v", 0.0))
				return absf(ref_v) < 0.8
	return false


## True when a pin sits on an active bus net (so Oscilloscope shows a clean idle baseline instead of NAN).
func is_bus_line(pin_key: String) -> bool:
	if _bus_idle_v.is_empty() or _topology == null or not _topology.has_key(pin_key):
		return false
	return _bus_idle_v.has(_topology.find(pin_key))


func get_bus_idle_v(pin_key: String) -> float:
	if _topology == null or not _topology.has_key(pin_key):
		return 0.0
	return float(_bus_idle_v.get(_topology.find(pin_key), 0.0))


func _refresh_bus_idle_voltages() -> void:
	_bus_idle_v.clear()
	if _topology == null:
		return
	for board_id: String in _active_i2c_pins:
		var lv: float = _get_board_logic_v(board_id)
		var pins: Dictionary = _active_i2c_pins[board_id]
		for key: String in ["sda", "scl"]:
			var root: String = get_pin_root(board_id, String(pins.get(key, "")))
			if not root.is_empty():
				_bus_idle_v[root] = lv
	for board_id: String in _active_spi_pins:
		var lv: float = _get_board_logic_v(board_id)
		var pins: Dictionary = _active_spi_pins[board_id]
		for key: String in ["mosi", "miso", "sck"]:
			var root: String = get_pin_root(board_id, String(pins.get(key, "")))
			if not root.is_empty() and not _bus_idle_v.has(root):
				_bus_idle_v[root] = 0.0
		var cs_root: String = get_pin_root(board_id, String(pins.get("cs", "")))
		if not cs_root.is_empty() and not _bus_idle_v.has(cs_root):
			_bus_idle_v[cs_root] = lv
	for ep: UartEndpoint in _uart_endpoints.values():
		var lv: float = _get_board_logic_v(ep.board_id)
		for pin_id: String in [ep.tx_pin, ep.rx_pin]:
			var root: String = get_pin_root(ep.board_id, pin_id)
			if not root.is_empty():
				_bus_idle_v[root] = lv


func _get_board_logic_v(board_id: String) -> float:
	if _boards.has(board_id):
		return (_boards[board_id] as BoardContext).logic_v
	return ComponentData.DEFAULT_LOGIC_V


func _is_component_powered(instance_id: String, custom_check: Callable) -> bool:
	if _simulator == null or _simulator.has_short_circuit() or _topology == null or _solution == null:
		return false
	if _solution.dead_parts.has(instance_id):
		return false
	if custom_check.is_valid():
		return bool(custom_check.call())
	for comp: ComponentInstance in _topology.components:
		if comp.instance_id == instance_id:
			if comp.is_mcu_board():
				return _solution.is_board_powered(instance_id)
			return _solution.is_module_powered(comp)
	return false


func _find_i2c_target(master_id: String, sda_root: String, scl_root: String, address: int) -> I2cDevice:
	if sda_root.is_empty() or scl_root.is_empty() or sda_root == scl_root:
		return null
	var addr7: int = address & 0x7F
	# 1. Check slave MCU boards first.
	for slave_id: String in _i2c_slaves:
		if slave_id == master_id:
			continue
		var dev: I2cDevice = _i2c_slaves[slave_id]
		if dev.address != addr7:
			continue
		if _solution == null or not _solution.is_board_powered(slave_id):
			continue
		if not has_common_gnd(master_id, slave_id):
			continue
		if get_pin_root(slave_id, dev.sda_pin) == sda_root and get_pin_root(slave_id, dev.scl_pin) == scl_root:
			return dev
	# 2. Check peripheral I2C devices (OLED, LCD 16x2, future sensors/displays, test mocks).
	for dev: I2cDevice in _i2c_devices.values():
		var dev_addr: int = (int(dev.get_address.call()) & 0x7F) if dev.get_address.is_valid() else dev.address
		if dev_addr != addr7:
			continue
		if not _is_component_powered(dev.instance_id, dev.is_powered):
			continue
		if not has_common_gnd(master_id, dev.instance_id, dev.gnd_pin):
			continue
		if get_pin_root(dev.instance_id, dev.sda_pin) == sda_root and get_pin_root(dev.instance_id, dev.scl_pin) == scl_root:
			return dev
	return null


# ---------------------------------------------------------------------------
# I2C Transactions
# ---------------------------------------------------------------------------
## Executes an I2C master write (Wire.endTransmission). Returns I2C_ACK (0) or I2C_NACK_ADDR (2).
func i2c_write(
	master_id: String,
	sda_pin: String,
	scl_pin: String,
	address: int,
	data: PackedByteArray,
	send_stop: bool,
	clock_hz: int,
	time_sec: float
) -> int:
	if _simulator == null or _simulator.has_short_circuit() or _topology == null:
		return I2C_NACK_ADDR
	var sda_root: String = get_pin_root(master_id, sda_pin)
	var scl_root: String = get_pin_root(master_id, scl_pin)
	if sda_root.is_empty() or scl_root.is_empty() or sda_root == scl_root:
		return I2C_NACK_ADDR
	var target: I2cDevice = _find_i2c_target(master_id, sda_root, scl_root, address)
	var acked: bool = target != null
	if acked:
		if target.is_board and _boards.has(target.instance_id):
			var slave_rt: McuRuntime = (_boards[target.instance_id] as BoardContext).runtime
			if slave_rt != null and slave_rt.is_running():
				slave_rt.dispatch_wire_receive(data)
		elif target.on_write.is_valid():
			target.on_write.call(data)
	_record_i2c_event(master_id, sda_root, scl_root, address & 0x7F, false, acked, data, send_stop, clock_hz, time_sec)
	return I2C_ACK if acked else I2C_NACK_ADDR


## Executes an I2C master read (Wire.requestFrom). Returns received bytes (empty on NACK).
func i2c_read(
	master_id: String,
	sda_pin: String,
	scl_pin: String,
	address: int,
	quantity: int,
	send_stop: bool,
	clock_hz: int,
	time_sec: float
) -> PackedByteArray:
	var result := PackedByteArray()
	if _simulator == null or _simulator.has_short_circuit() or _topology == null or quantity <= 0:
		return result
	var sda_root: String = get_pin_root(master_id, sda_pin)
	var scl_root: String = get_pin_root(master_id, scl_pin)
	if sda_root.is_empty() or scl_root.is_empty() or sda_root == scl_root:
		return result
	var target: I2cDevice = _find_i2c_target(master_id, sda_root, scl_root, address)
	var acked: bool = target != null
	if acked:
		if target.is_board and _boards.has(target.instance_id):
			var slave_rt: McuRuntime = (_boards[target.instance_id] as BoardContext).runtime
			if slave_rt != null and slave_rt.is_running():
				result = slave_rt.dispatch_wire_request(quantity)
		elif target.on_read.is_valid():
			var raw: Variant = target.on_read.call(quantity)
			if raw is PackedByteArray:
				result = (raw as PackedByteArray).slice(0, quantity)
		if result.size() > quantity:
			result = result.slice(0, quantity)
	_record_i2c_event(master_id, sda_root, scl_root, address & 0x7F, true, acked, result, send_stop, clock_hz, time_sec)
	return result


## Emits a real I2C bus event when a display helper (e.g. display.display() / oled.display()) updates
## a wired SSD1306 over I2C so probing SDA/SCL shows live I2C traffic on existing OLED sketches too.
func emit_i2c_display_frame(
	master_id: String,
	sda_pin: String,
	scl_pin: String,
	address: int,
	payload: PackedByteArray,
	clock_hz: int,
	time_sec: float
) -> void:
	if _simulator == null or _simulator.has_short_circuit() or _topology == null:
		return
	var sda_root: String = get_pin_root(master_id, sda_pin)
	var scl_root: String = get_pin_root(master_id, scl_pin)
	if sda_root.is_empty() or scl_root.is_empty() or sda_root == scl_root:
		return
	var target: I2cDevice = _find_i2c_target(master_id, sda_root, scl_root, address)
	if target == null:
		return
	_record_i2c_event(master_id, sda_root, scl_root, address & 0x7F, false, true, payload, true, clock_hz, time_sec)


func _record_i2c_event(
	master_id: String,
	sda_root: String,
	scl_root: String,
	address: int,
	is_read: bool,
	acked: bool,
	data: PackedByteArray,
	send_stop: bool,
	clock_hz: int,
	time_sec: float
) -> void:
	var eff_hz: float = clampf(float(clock_hz if clock_hz > 0 else DEFAULT_I2C_CLOCK_HZ), 10000.0, VISUAL_I2C_MAX_HZ)
	var bit_sec: float = 1.0 / eff_hz
	# START (2 bits visual) + ADDR+RW+ACK (9 bits) + DATA*(9 bits) + STOP (2 bits visual)
	var total_bits: int = 2 + 9 + (data.size() * 9 if acked else 0) + (2 if send_stop else 0)
	var bus_key: String = "I2C|" + sda_root + "|" + scl_root
	var start_sec: float = maxf(time_sec, float(_bus_cursors_sec.get(bus_key, 0.0)))
	var end_sec: float = start_sec + total_bits * bit_sec
	_bus_cursors_sec[bus_key] = end_sec + bit_sec * 2.0

	var ev := BusEvent.new()
	ev.protocol = PROTOCOL_I2C
	ev.start_sec = start_sec
	ev.end_sec = end_sec
	ev.valid = acked
	ev.master_id = master_id
	ev.logic_v = _get_board_logic_v(master_id)
	ev.sda_root = sda_root
	ev.scl_root = scl_root
	ev.address = address
	ev.is_read = is_read
	ev.acked = acked
	ev.send_stop = send_stop
	ev.clock_hz = int(eff_hz)
	ev.data = data.duplicate()
	_append_event(ev)
	_synthesize_i2c_pulses(ev, bit_sec)


# ---------------------------------------------------------------------------
# SPI Transactions
# ---------------------------------------------------------------------------
## Executes one full-duplex SPI byte transfer (SPI.transfer). Supports registered peripherals
## (requiring wired MOSI/SCK + active-LOW CS + shared GND) and direct MOSI <-> MISO electrical loopback.
func spi_transfer(
	master_id: String,
	mosi_pin: String,
	miso_pin: String,
	sck_pin: String,
	ss_pin: String,
	tx_byte: int,
	clock_hz: int,
	spi_mode: int,
	bit_order: int,
	time_sec: float
) -> int:
	var tx: int = tx_byte & 0xFF
	if _simulator == null or _simulator.has_short_circuit() or _topology == null:
		return 0xFF
	var mosi_root: String = get_pin_root(master_id, mosi_pin)
	var miso_root: String = get_pin_root(master_id, miso_pin)
	var sck_root: String = get_pin_root(master_id, sck_pin)
	var cs_root: String = get_pin_root(master_id, ss_pin) if not ss_pin.is_empty() else ""
	if mosi_root.is_empty() or sck_root.is_empty():
		return 0xFF

	var rx: int = 0xFF
	var handled_by_device: bool = false
	var active_cs_root: String = cs_root
	for dev: SpiDevice in _spi_devices.values():
		if not _is_component_powered(dev.instance_id, dev.is_powered):
			continue
		if not has_common_gnd(master_id, dev.instance_id, dev.gnd_pin):
			continue
		if get_pin_root(dev.instance_id, dev.mosi_pin) != mosi_root:
			continue
		if get_pin_root(dev.instance_id, dev.sck_pin) != sck_root:
			continue
		var dev_cs_root: String = get_pin_root(dev.instance_id, dev.cs_pin) if not dev.cs_pin.is_empty() else ""
		if not dev.cs_pin.is_empty():
			if dev_cs_root.is_empty() or not is_net_low(dev_cs_root, master_id):
				continue
			active_cs_root = dev_cs_root
		var dev_rx: int = 0xFF
		if dev.on_transfer.is_valid():
			dev_rx = int(dev.on_transfer.call(tx)) & 0xFF
		handled_by_device = true
		if not dev.miso_pin.is_empty() and not miso_root.is_empty() and get_pin_root(dev.instance_id, dev.miso_pin) == miso_root:
			rx = dev_rx
		break

	if not handled_by_device:
		if not miso_root.is_empty() and mosi_root == miso_root:
			# Electrical MOSI <-> MISO loopback
			rx = tx
		elif not miso_root.is_empty() and is_net_low(miso_root, master_id):
			rx = 0x00
		else:
			rx = 0xFF

	_record_spi_event(master_id, sck_root, mosi_root, miso_root, active_cs_root, tx, rx, clock_hz, spi_mode, bit_order, time_sec)
	return rx


## Routes a streamed SPI TFT command through spi_transfer() (recording real SPI bus events for
## LiveBusDecoder) and dispatches the high-level draw primitive to any wired, powered TftSpiBehavior
## matching MOSI, SCK, active-LOW CS, DC, and shared common GND.
func tft_dispatch(
	master_id: String,
	mosi_pin: String,
	sck_pin: String,
	cs_pin: String,
	dc_pin: String,
	opcode: int,
	param_bytes: PackedByteArray,
	draw_cmd: Dictionary,
	clock_hz: int,
	time_sec: float
) -> bool:
	if _simulator == null or _simulator.has_short_circuit() or _topology == null:
		return false
	var mosi_root: String = get_pin_root(master_id, mosi_pin)
	var sck_root: String = get_pin_root(master_id, sck_pin)
	var cs_root: String = get_pin_root(master_id, cs_pin)
	var dc_root: String = get_pin_root(master_id, dc_pin)
	if mosi_root.is_empty() or sck_root.is_empty() or cs_root.is_empty() or dc_root.is_empty():
		return false
	# Emit real SPI byte transfer(s) so LiveBusDecoder captures authentic ST7735 SPI frames
	spi_transfer(master_id, mosi_pin, "", sck_pin, cs_pin, opcode & 0xFF, clock_hz, 0, 1, time_sec)
	for b: int in param_bytes:
		spi_transfer(master_id, mosi_pin, "", sck_pin, cs_pin, b & 0xFF, clock_hz, 0, 1, time_sec)

	var updated_any: bool = false
	for comp: ComponentInstance in _topology.components:
		var behavior: ComponentBehavior = comp.get_behavior()
		if not behavior is TftSpiBehavior:
			continue
		var tft := behavior as TftSpiBehavior
		if not _is_component_powered(comp.instance_id, tft._is_spi_ready):
			continue
		if not has_common_gnd(master_id, comp.instance_id, "GND"):
			continue
		if get_pin_root(comp.instance_id, "MOSI") != mosi_root:
			continue
		if get_pin_root(comp.instance_id, "SCK") != sck_root:
			continue
		var dev_cs_root: String = get_pin_root(comp.instance_id, "CS")
		if dev_cs_root != cs_root or not is_net_low(dev_cs_root, master_id):
			continue
		if get_pin_root(comp.instance_id, "DC") != dc_root:
			continue
		# If RST is actively held LOW (wired to GND or driven LOW), keep controller held in reset
		var dev_rst_root: String = get_pin_root(comp.instance_id, "RST")
		if not dev_rst_root.is_empty() and (_topology.pins.get(dev_rst_root, []) as Array).size() > 1:
			if is_net_low(dev_rst_root, master_id):
				continue
		tft.apply_draw_command(draw_cmd)
		updated_any = true
	return updated_any


func _record_spi_event(
	master_id: String,
	sck_root: String,
	mosi_root: String,
	miso_root: String,
	cs_root: String,
	tx_byte: int,
	rx_byte: int,
	clock_hz: int,
	spi_mode: int,
	bit_order: int,
	time_sec: float
) -> void:
	var eff_hz: float = clampf(float(clock_hz if clock_hz > 0 else DEFAULT_SPI_CLOCK_HZ), 10000.0, VISUAL_SPI_MAX_HZ)
	var bit_sec: float = 1.0 / eff_hz
	var bus_key: String = "SPI|" + sck_root + "|" + mosi_root
	var start_sec: float = maxf(time_sec, float(_bus_cursors_sec.get(bus_key, 0.0)))
	var end_sec: float = start_sec + 8.0 * bit_sec
	_bus_cursors_sec[bus_key] = end_sec + bit_sec

	var ev := BusEvent.new()
	ev.protocol = PROTOCOL_SPI
	ev.start_sec = start_sec
	ev.end_sec = end_sec
	ev.valid = true
	ev.master_id = master_id
	ev.logic_v = _get_board_logic_v(master_id)
	ev.sck_root = sck_root
	ev.mosi_root = mosi_root
	ev.miso_root = miso_root
	ev.cs_root = cs_root
	ev.tx_byte = tx_byte
	ev.rx_byte = rx_byte
	ev.clock_hz = int(eff_hz)
	ev.spi_mode = spi_mode
	ev.bit_order = bit_order
	_append_event(ev)
	_synthesize_spi_pulses(ev, bit_sec)


# ---------------------------------------------------------------------------
# UART Transactions (Board-to-Board TX -> RX)
# ---------------------------------------------------------------------------
## Transmits bytes from a board's UART TX pin to any wired UART RX endpoints on the same net + common GND.
## Returns true if at least one receiver accepted bytes.
func uart_transmit(
	sender_id: String,
	port_id: String,
	tx_pin: String,
	data: PackedByteArray,
	baud_rate: int,
	time_sec: float
) -> bool:
	if data.is_empty() or baud_rate <= 0 or _simulator == null or _simulator.has_short_circuit() or _topology == null:
		return false
	var tx_root: String = get_pin_root(sender_id, tx_pin)
	if tx_root.is_empty():
		return false

	var delivered_any: bool = false
	var any_mismatch: bool = false
	for ep: UartEndpoint in _uart_endpoints.values():
		if ep.board_id == sender_id and ep.port_id == port_id:
			continue
		if ep.baud_rate <= 0 or ep.rx_pin.is_empty():
			continue
		if _solution == null or not _solution.is_board_powered(ep.board_id):
			continue
		var rx_root: String = get_pin_root(ep.board_id, ep.rx_pin)
		if rx_root != tx_root:
			continue
		if not has_common_gnd(sender_id, ep.board_id):
			continue
		var max_baud: float = float(maxi(baud_rate, ep.baud_rate))
		var mismatch: bool = absf(float(baud_rate - ep.baud_rate)) / max_baud > UART_BAUD_TOLERANCE
		if mismatch:
			any_mismatch = true
			var garbled: PackedByteArray = _garble_uart_bytes(data, baud_rate, ep.baud_rate)
			if ep.on_receive.is_valid():
				ep.on_receive.call(garbled)
			if ep.on_baud_mismatch.is_valid():
				ep.on_baud_mismatch.call(baud_rate, ep.baud_rate)
		else:
			if ep.on_receive.is_valid():
				ep.on_receive.call(data)
		delivered_any = true

	_record_uart_event(sender_id, tx_root, data, baud_rate, any_mismatch, time_sec)
	return delivered_any


static func _garble_uart_bytes(data: PackedByteArray, tx_baud: int, rx_baud: int) -> PackedByteArray:
	var out := PackedByteArray()
	var mask: int = ((tx_baud ^ rx_baud) & 0x7F) | 0x81
	for b: int in data:
		# Deterministic framing corruption that is guaranteed to differ from the original byte.
		var corrupted: int = (((b << 1) | (b >> 7)) ^ mask) & 0xFF
		if corrupted == b:
			corrupted = b ^ 0xFF
		out.append(corrupted)
	return out


func _record_uart_event(
	sender_id: String,
	tx_root: String,
	data: PackedByteArray,
	baud_rate: int,
	baud_mismatch: bool,
	time_sec: float
) -> void:
	var bit_sec: float = 1.0 / clampf(float(baud_rate), 300.0, 250000.0)
	var frame_sec: float = 10.0 * bit_sec  # 1 start + 8 data + 1 stop
	var bus_key: String = "UART|" + tx_root
	var start_sec: float = maxf(time_sec, float(_bus_cursors_sec.get(bus_key, 0.0)))
	var end_sec: float = start_sec + float(data.size()) * frame_sec
	_bus_cursors_sec[bus_key] = end_sec + bit_sec

	var ev := BusEvent.new()
	ev.protocol = PROTOCOL_UART
	ev.start_sec = start_sec
	ev.end_sec = end_sec
	ev.valid = not baud_mismatch
	ev.master_id = sender_id
	ev.logic_v = _get_board_logic_v(sender_id)
	ev.tx_root = tx_root
	ev.baud_rate = baud_rate
	ev.baud_mismatch = baud_mismatch
	ev.data = data.duplicate()
	_append_event(ev)
	_synthesize_uart_pulses(ev, bit_sec)


# ---------------------------------------------------------------------------
# Event Storage & Queries
# ---------------------------------------------------------------------------
func _append_event(ev: BusEvent) -> void:
	_events.append(ev)
	while _events.size() > MAX_EVENTS:
		_events.pop_front()
	var cutoff_sec: float = ev.end_sec - KEPT_EVENTS_SEC
	while not _events.is_empty() and _events[0].end_sec < cutoff_sec:
		_events.pop_front()
	bus_event_recorded.emit(ev)


## Returns all recorded BusEvents overlapping [start_sec, end_sec], optionally filtered by protocol.
func get_events(start_sec: float, end_sec: float, protocol: String = "") -> Array[BusEvent]:
	var result: Array[BusEvent] = []
	for ev: BusEvent in _events:
		if not protocol.is_empty() and ev.protocol != protocol:
			continue
		if ev.end_sec > start_sec and ev.start_sec < end_sec:
			result.append(ev)
	return result


func get_all_events(protocol: String = "") -> Array[BusEvent]:
	if protocol.is_empty():
		return _events.duplicate()
	var result: Array[BusEvent] = []
	for ev: BusEvent in _events:
		if ev.protocol == protocol:
			result.append(ev)
	return result


# ---------------------------------------------------------------------------
# Digital Pulse Synthesis (only active while Oscilloscope is listening)
# ---------------------------------------------------------------------------
func _can_emit_pulses() -> bool:
	return _simulator != null and _simulator.has_step_listener() and _topology != null


func _emit_abs_pulse(start_sec: float, length_sec: float, volts: Dictionary) -> void:
	if length_sec <= 0.0 or volts.is_empty():
		return
	_simulator.add_bus_pulse(start_sec, length_sec, volts)


func _synthesize_i2c_pulses(ev: BusEvent, bit_sec: float) -> void:
	if not _can_emit_pulses():
		return
	var lv: float = ev.logic_v
	var t: float = ev.start_sec
	var emitted: int = 0
	# START: SDA goes LOW while SCL is HIGH, then SCL goes LOW.
	_emit_abs_pulse(t, bit_sec, { ev.sda_root: 0.0, ev.scl_root: lv })
	_emit_abs_pulse(t + bit_sec, bit_sec, { ev.sda_root: 0.0, ev.scl_root: 0.0 })
	t += bit_sec * 2.0
	emitted += 2

	# Bytes to clock out: address byte + data bytes (if ACKed).
	var addr_byte: int = ((ev.address & 0x7F) << 1) | (1 if ev.is_read else 0)
	var bytes_to_send: Array[Array] = [[addr_byte, ev.acked]]
	if ev.acked:
		for b: int in ev.data:
			bytes_to_send.append([b, true])

	for pair: Array in bytes_to_send:
		var byte_val: int = int(pair[0])
		var byte_ack: bool = bool(pair[1])
		for bit_idx: int in range(7, -1, -1):
			if emitted >= MAX_PULSES_PER_EVENT:
				return
			var sda_v: float = lv if ((byte_val >> bit_idx) & 1) != 0 else 0.0
			_emit_abs_pulse(t, bit_sec * 0.45, { ev.sda_root: sda_v, ev.scl_root: 0.0 })
			_emit_abs_pulse(t + bit_sec * 0.45, bit_sec * 0.55, { ev.sda_root: sda_v, ev.scl_root: lv })
			t += bit_sec
			emitted += 2
		# 9th clock: ACK (SDA LOW) or NACK (SDA HIGH)
		var ack_v: float = 0.0 if byte_ack else lv
		_emit_abs_pulse(t, bit_sec * 0.45, { ev.sda_root: ack_v, ev.scl_root: 0.0 })
		_emit_abs_pulse(t + bit_sec * 0.45, bit_sec * 0.55, { ev.sda_root: ack_v, ev.scl_root: lv })
		t += bit_sec
		emitted += 2

	if ev.send_stop and emitted < MAX_PULSES_PER_EVENT:
		# STOP: SDA LOW with SCL LOW -> SCL HIGH -> SDA rises HIGH
		_emit_abs_pulse(t, bit_sec, { ev.sda_root: 0.0, ev.scl_root: 0.0 })
		_emit_abs_pulse(t + bit_sec, bit_sec, { ev.sda_root: 0.0, ev.scl_root: lv })


func _synthesize_spi_pulses(ev: BusEvent, bit_sec: float) -> void:
	if not _can_emit_pulses():
		return
	var lv: float = ev.logic_v
	var cpol_high: bool = (ev.spi_mode & 2) != 0
	var clk_idle: float = lv if cpol_high else 0.0
	var clk_active: float = 0.0 if cpol_high else lv
	var t: float = ev.start_sec
	for i: int in range(8):
		var bit_pos: int = (7 - i) if ev.bit_order != 0 else i
		var mosi_v: float = lv if ((ev.tx_byte >> bit_pos) & 1) != 0 else 0.0
		var miso_v: float = lv if ((ev.rx_byte >> bit_pos) & 1) != 0 else 0.0
		var first_half: Dictionary = { ev.sck_root: clk_idle, ev.mosi_root: mosi_v }
		var second_half: Dictionary = { ev.sck_root: clk_active, ev.mosi_root: mosi_v }
		if not ev.miso_root.is_empty() and ev.miso_root != ev.mosi_root:
			first_half[ev.miso_root] = miso_v
			second_half[ev.miso_root] = miso_v
		if not ev.cs_root.is_empty():
			first_half[ev.cs_root] = 0.0
			second_half[ev.cs_root] = 0.0
		_emit_abs_pulse(t, bit_sec * 0.5, first_half)
		_emit_abs_pulse(t + bit_sec * 0.5, bit_sec * 0.5, second_half)
		t += bit_sec


func _synthesize_uart_pulses(ev: BusEvent, bit_sec: float) -> void:
	if not _can_emit_pulses():
		return
	var lv: float = ev.logic_v
	var t: float = ev.start_sec
	var emitted: int = 0
	for b: int in ev.data:
		if emitted >= MAX_PULSES_PER_EVENT:
			return
		# Start bit (LOW), 8 data bits LSB-first, stop bit (HIGH)
		var run_start: float = t
		var run_v: float = 0.0  # start bit is LOW
		for bit_idx: int in range(1, 10):
			var bit_v: float = lv if bit_idx == 9 else (lv if ((b >> (bit_idx - 1)) & 1) != 0 else 0.0)
			if bit_v != run_v:
				_emit_abs_pulse(run_start, t + bit_idx * bit_sec - run_start, { ev.tx_root: run_v })
				emitted += 1
				run_start = t + bit_idx * bit_sec
				run_v = bit_v
		# Final run (includes stop bit HIGH)
		_emit_abs_pulse(run_start, t + 10.0 * bit_sec - run_start, { ev.tx_root: run_v })
		emitted += 1
		t += 10.0 * bit_sec
