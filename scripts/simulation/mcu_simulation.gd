class_name McuSimulation
extends RefCounted
## Runs the sketches of all placed MCU boards against one CircuitSimulator.
## Virtual time moves in slices of 1 ms. After each slice the circuit is solved again if a sketch
## changed a pin or its display, and the solved voltages go back into the boards. So a sketch sees
## the effect of its own outputs from the next millisecond on. The solve also turns servo horns. Capacitors charge in the same
## slices, so a sketch reads their curves as they are, however long a frame takes.
## The clock stands still while a short circuit has cut the supply. A board without power is halted, and its
## sketch starts over at setup() as soon as the solved circuit powers it again. The reset button does the same.
## A board whose jumpers select its bootloader has power but does not run its sketch until the next start.

## Serial.print() output as it comes, with "\n" at the end of each line.
signal serial_text(text: String)
## A compile or runtime error, a reset or a bootloader start, always a line of its own.
signal serial_line(text: String)
## The sketch of a board compiled without an error, or stopped with one. `line` counts from 1 in that tab.
signal sketch_compiled(instance_id: String)
signal sketch_failed(instance_id: String, tab: String, line: int, message: String)
## What a sketch takes of its board, see McuMemory.measure(), and the same as text. Comes before sketch_compiled, and also
## before sketch_failed when the sketch does not fit.
signal sketch_measured(instance_id: String, usage: Dictionary, summary: PackedStringArray)

const SLICE_USEC: int = 1000
## Wall-clock time the sketches of all boards may use per frame, including solving the circuit.
## Sketches stop in the middle of a slice when it is used up; only a solve can run over it.
const FRAME_BUDGET_USEC: int = 4000
## Most virtual time that later frames catch up after a slow one. The rest is skipped.
const MAX_BACKLOG_USEC: int = 100000
## Shortest wall-clock time between two updates of the serial monitor while frames run.
const SERIAL_INTERVAL_USEC: int = 50000
const USEC_PER_SEC: float = 1000000.0
## Solved voltages carry a tiny solver leak, which would turn exactly half the supply into LOW.
const VOLTAGE_STEP_V: float = 0.00001


class Board:
	extends RefCounted
	var id: String
	var runtime := McuRuntime.new()
	## Pin ID -> pin key in CircuitSimulator.
	var pin_keys: Dictionary = {}
	## Pin key of the GND that its inputs are measured against, or "".
	var ground_key: String = ""
	## Characters of the unfinished serial line that were already sent.
	var sent_chars: int = 0
	var error_sent: bool = false
	var is_powered: bool = false
	var behavior: McuBoardBehavior
	## True from a start with the jumpers on the bootloader until the next one without.
	var in_bootloader: bool = false
	## Simulated time when the sketch started, and what to add to the clock of the board to get simulated time.
	var start_usec: int = 0
	var clock_offset_usec: int = 0

	func get_time_sec(clock_us: int) -> float:
		return maxi(clock_us + clock_offset_usec, start_usec) / USEC_PER_SEC


var _simulator: CircuitSimulator
## Solves the circuit again with the current pin states.
var _evaluate: Callable
var _boards: Array[Board] = []
var _next_board: int = 0
var _pending_usec: int = 0
## With several boards, each serial line starts with the name of its board.
var _label_lines: bool = false
var _line_owner: Board = null
## Output not sent yet. It is collected, because each update of a full monitor takes several ms.
var _serial_parts: PackedStringArray = []
var _serial_sent_usec: int = 0


func _init(simulator: CircuitSimulator, evaluate: Callable) -> void:
	_simulator = simulator
	_evaluate = evaluate


static func has_sketch(comp: ComponentInstance) -> bool:
	return comp.is_mcu_board() and not comp.get_firmware_code().strip_edges().is_empty()


## Compiles the sketch of every board that has one, then runs setup() and the first pass of loop().
## Call it with the simulator running. A board whose sketch does not compile stays unprogrammed.
func start(components: Array[ComponentInstance]) -> void:
	stop()
	var programmed: Array[ComponentInstance] = components.filter(has_sketch)
	_label_lines = programmed.size() > 1
	for comp: ComponentInstance in programmed:
		var board := Board.new()
		board.id = comp.instance_id
		board.behavior = comp.get_behavior()
		for pin: Dictionary in comp.component_data.pins:
			if not pin["type"] in [CircuitGraph.TYPE_POWER, CircuitGraph.TYPE_GND]:
				board.pin_keys[pin["id"]] = CircuitGraph.make_pin_key(board.id, pin["id"])
			elif pin["type"] == CircuitGraph.TYPE_GND and board.ground_key.is_empty():
				board.ground_key = CircuitGraph.make_pin_key(board.id, pin["id"])
		board.runtime.eeprom = board.behavior.eeprom
		board.runtime.bus_manager = _simulator.get_bus_manager()
		board.runtime.board_id = board.id
		board.runtime.stepper_pin_hook = _simulator.notify_mcu_stepper_pins
		var is_loaded: bool = board.runtime.load_sketch(
			comp.get_firmware_code(), comp.component_data, comp.get_firmware_files()
		)
		var usage: Dictionary = board.runtime.get_memory()
		if not usage.is_empty():
			var summary: PackedStringArray = McuMemory.get_summary(usage)
			for i: int in range(summary.size() if _label_lines else 0):
				summary[i] = "[%s] %s" % [board.id, summary[i]]
			board.behavior.component.set_memory_usage(usage)
			sketch_measured.emit(board.id, usage, summary)
		if is_loaded:
			_simulator.get_bus_manager().register_board(
				board.id, board.runtime, board.behavior.data.get_logic_v()
			)
			_boards.append(board)
			sketch_compiled.emit(board.id)
		else:
			_send_error(board)
	if _boards.is_empty() or _simulator.has_short_circuit():
		return
	read_circuit()
	_flush_serial()


func stop() -> void:
	_flush_serial()
	for board: Board in _boards:
		board.runtime.stepper_pin_hook = Callable()
	if _simulator != null:
		_simulator.get_bus_manager().reset_boards()
	_boards.clear()
	_next_board = 0
	_pending_usec = 0
	_line_owner = null


func get_board_count() -> int:
	return _boards.size()


## True while the sketch of a board is loaded and the board has power and is not in its bootloader.
func is_board_running(instance_id: String) -> bool:
	return _boards.any(func(board: Board) -> bool:
		return board.id == instance_id and board.is_powered and not board.in_bootloader)


## True while a board has power but its jumpers made it start its bootloader instead of the sketch.
func is_board_in_bootloader(instance_id: String) -> bool:
	return _boards.any(func(board: Board) -> bool:
		return board.id == instance_id and board.is_powered and board.in_bootloader)


## The reset button of one board: its variables, pins and clock start over, and setup() runs again. The other
## boards go on. Returns false when it has no loaded sketch or no power.
func reset_board(instance_id: String) -> bool:
	if _simulator.has_short_circuit():
		return false
	for board: Board in _boards:
		if board.id == instance_id and board.is_powered:
			_halt_board(board)
			_send_line(board, Loc.t("[RST] Reset button pressed"))
			# setup() must not read back what the sketch drove before
			_evaluate.call()
			_read_pins()
			_start_board(board)
			_flush_serial()
			_sync_circuit()
			return true
	return false


## Text from the serial monitor for the sketch of a board. Returns false while that board runs no sketch.
func send_serial(instance_id: String, text: String) -> bool:
	if not is_board_running(instance_id):
		return false
	for board: Board in _boards:
		if board.id == instance_id and not board.runtime.has_error():
			_send_line(board, "> " + text.rstrip("\r\n"))
			if not board.runtime.send_serial(text):
				_send_line(board, tr("The input buffer of the board is full: the sketch does not read it"))
			return true
	return false


## The runtime of a board, or null while its sketch is not loaded.
func get_runtime(instance_id: String) -> McuRuntime:
	for board: Board in _boards:
		if board.id == instance_id:
			return board.runtime
	return null


## Moves virtual time forward and returns true when the circuit was solved again. When
## `budget_usec` (0 = no limit) is used up, the rest waits for the next call, up to
## MAX_BACKLOG_USEC. A sketch that always needs more runs slower than real time, but its results
## stay the same.
func advance(delta_sec: float, budget_usec: int = 0) -> bool:
	if _boards.is_empty():
		return false
	var deadline_usec: int = Time.get_ticks_usec() + budget_usec if budget_usec > 0 else 0
	var changed: bool = _simulator.step_circuit(0.0)
	_pending_usec += roundi(maxf(delta_sec, 0.0) * USEC_PER_SEC)
	if budget_usec > 0:
		_pending_usec = mini(_pending_usec, MAX_BACKLOG_USEC)
	if _update_power():
		changed = true
	while _pending_usec >= SLICE_USEC:
		if _simulator.has_short_circuit():
			changed = _simulator.step_circuit(_pending_usec / USEC_PER_SEC) or changed
			_pending_usec = 0
			break
		var board: Board = _boards[_next_board]
		if board.is_powered and not board.in_bootloader:
			_step_board(
				board, 0.0 if board.runtime.is_suspended() else SLICE_USEC / USEC_PER_SEC, deadline_usec
			)
			if board.runtime.is_suspended():
				break
		_next_board += 1
		if _next_board == _boards.size():
			_next_board = 0
			_pending_usec -= SLICE_USEC
			changed = _sync_circuit() or changed
			if _simulator.step_pins():
				_read_voltages()
				changed = _update_power() or changed
		if budget_usec > 0 and Time.get_ticks_usec() >= deadline_usec:
			break
	if _simulator.refresh_parts():
		read_circuit()
		changed = true
	if budget_usec == 0 or Time.get_ticks_usec() - _serial_sent_usec >= SERIAL_INTERVAL_USEC:
		_flush_serial()
	return changed


## Gives the sketches the solved voltages and what the sensors on their pins measure, and halts or starts the
## boards whose power changed. Call it after every solve that advance() did not do, and when a temperature
## or distance changed.
func read_circuit() -> void:
	_read_pins()
	_update_power()


## Halts the boards that lost their supply and runs setup() and the first pass of loop() on those that got
## one. Returns true when the circuit was solved again for them. A short circuit leaves all as it is.
func _update_power() -> bool:
	if _simulator.has_short_circuit():
		return false
	var has_started: bool = false
	for board: Board in _boards:
		var powered: bool = _simulator.is_board_powered(board.id)
		if powered == board.is_powered:
			continue
		board.is_powered = powered
		if powered:
			has_started = true
			_start_board(board)
		else:
			_halt_board(board)
	if has_started:
		_flush_serial()
	return has_started and _sync_circuit()


## What a board does when it gets power or is reset.
func _start_board(board: Board) -> void:
	board.start_usec = roundi(_simulator.get_time_sec() * USEC_PER_SEC)
	# The first slice brings the clock to 1 ms and ends in the step that comes next
	board.clock_offset_usec = board.start_usec - SLICE_USEC
	board.runtime.bus_start_us = board.start_usec
	board.runtime.bus_time_offset_us = board.clock_offset_usec
	var boot_message: String = board.behavior.get_boot_message()
	board.in_bootloader = not boot_message.is_empty()
	if board.in_bootloader:
		_send_line(board, boot_message)
	else:
		_step_board(board, 0.0)


func _halt_board(board: Board) -> void:
	board.runtime.reset()
	_simulator.clear_mcu_state(board.id)
	if board.sent_chars > 0:
		_serial_parts.append("\n")
	if _line_owner == board:
		_line_owner = null
	board.sent_chars = 0
	board.error_sent = false


func _read_pins() -> void:
	for board: Board in _boards:
		var temperatures_c: Dictionary = {}
		for pin_id: String in board.pin_keys:
			var sensor: ComponentInstance = _simulator.get_sensor_by_key(board.pin_keys[pin_id])
			if sensor != null:
				temperatures_c[pin_id] = sensor.get_temperature_c()
		board.runtime.set_temperatures(temperatures_c)
		# Trigger pin -> { echo pin -> sensor }, turned into distances
		var distances_cm: Dictionary = _simulator.get_distance_sensors(
			board.pin_keys, board.behavior.data.get_logic_v()
		)
		for echoes: Dictionary in distances_cm.values():
			for echo_pin: String in echoes:
				echoes[echo_pin] = (echoes[echo_pin] as ComponentInstance).get_distance_cm()
		board.runtime.set_distances(distances_cm)
	_read_voltages()


func _read_voltages() -> void:
	if _simulator.has_short_circuit():
		return
	for board: Board in _boards:
		for pin_id: String in board.pin_keys:
			var volts: float = _simulator.get_input_voltage(board.pin_keys[pin_id], board.ground_key)
			if is_nan(volts):
				board.runtime.clear_input_voltage(pin_id)
			else:
				board.runtime.set_input_voltage(pin_id, snappedf(volts, VOLTAGE_STEP_V))


func _step_board(board: Board, delta_sec: float, deadline_usec: int = 0) -> void:
	board.runtime.step(delta_sec, deadline_usec)
	for read: Dictionary in board.runtime.take_distance_reads():
		_simulator.add_distance_read(
			board.pin_keys.get(read["trig"], ""), board.behavior.data.get_logic_v(), board.get_time_sec(read["time_us"])
		)
	_collect_board_outputs(board)
	# Bus callbacks (e.g. I2C slave onReceive/onRequest) may emit serial/warnings/errors on peer boards.
	for peer: Board in _boards:
		if peer != board and peer.is_powered:
			_collect_board_outputs(peer)


func _collect_board_outputs(board: Board) -> void:
	_send_serial(board)
	for warning: String in board.runtime.take_warnings():
		_send_line(board, warning)
	if board.runtime.eeprom_dirty:
		board.runtime.eeprom_dirty = false
		board.behavior.announce_eeprom()
	if board.runtime.has_error() and not board.error_sent:
		_send_error(board)


## Solves the circuit again if any sketch changed something the circuit can see.
func _sync_circuit() -> bool:
	var dirty: bool = false
	for board: Board in _boards:
		var frames: Dictionary = board.runtime.take_pixel_frames()
		if board.is_powered and (board.runtime.state_dirty or _simulator.takes_frames(board.id, frames)):
			dirty = true
			board.runtime.state_dirty = false
			_simulator.set_mcu_state(
				board.id,
				board.runtime.get_pin_states(),
				board.runtime.get_oled_lines()
				if board.runtime.has_oled_output()
				else PackedStringArray(),
				board.runtime.get_oled_frame(),
				_get_timing(board),
				frames
			)
	if dirty:
		_evaluate.call()
		_read_pins()
		for board: Board in _boards:
			board.runtime.settle_inputs()
		_update_power()
	return dirty


## McuRuntime.get_pulse_timing() in simulated time. All timers of a board run since its reset.
static func _get_timing(board: Board) -> Dictionary:
	var timing: Dictionary = {}
	var pulses: Dictionary = board.runtime.get_pulse_timing()
	for pin_id: String in board.runtime.get_pin_states():
		var pulse: Dictionary = pulses.get(pin_id, {})
		var start: Dictionary = { "start_sec": (int(pulse.get("start_us", 0)) + board.clock_offset_usec) / USEC_PER_SEC }
		if float(pulse.get("high_us", 0.0)) > 0.0:
			start["high_sec"] = float(pulse["high_us"]) / USEC_PER_SEC
		timing[pin_id] = start
	return timing


func _send_serial(board: Board) -> void:
	var lines: PackedStringArray = board.runtime.take_serial_lines()
	var unfinished: String = board.runtime.get_serial_pending()
	if lines.is_empty() and unfinished.length() == board.sent_chars:
		return
	lines.append(unfinished)
	var text: String = "\n".join(lines).substr(board.sent_chars)
	var continues_line: bool = board.sent_chars > 0
	board.sent_chars = unfinished.length()
	if _label_lines:
		text = _label_text(board, text, continues_line)
	_serial_parts.append(text)


## Names the board at the start of each line, also when another board wrote in between.
func _label_text(board: Board, text: String, continues_line: bool) -> String:
	var label: String = "[%s] " % board.id
	var starts_line: bool = not continues_line or _line_owner != board
	var labeled: String = "\n" if _line_owner != null and _line_owner != board else ""
	var parts: PackedStringArray = text.split("\n")
	for i: int in range(parts.size()):
		if i > 0:
			labeled += "\n"
			starts_line = true
		if not parts[i].is_empty():
			labeled += (label if starts_line else "") + parts[i]
	_line_owner = board if board.sent_chars > 0 else null
	return labeled


func _flush_serial() -> void:
	if not _serial_parts.is_empty():
		serial_text.emit("".join(_serial_parts))
		_serial_parts.clear()
		_serial_sent_usec = Time.get_ticks_usec()


func _send_error(board: Board) -> void:
	board.error_sent = true
	_send_line(board, board.runtime.get_error())
	sketch_failed.emit(
		board.id, board.runtime.error_tab, board.runtime.error_line, board.runtime.error_message
	)


## Sends a line that does not come from the sketch.
func _send_line(board: Board, text: String) -> void:
	_flush_serial()
	_line_owner = null
	serial_line.emit(("[%s] " % board.id if _label_lines else "") + text)
