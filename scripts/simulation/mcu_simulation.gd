class_name McuSimulation
extends RefCounted
## Runs the sketches of all placed MCU boards against one CircuitSimulator.
## Virtual time moves in slices of 1 ms. After each slice the circuit is solved again if a sketch
## changed a pin or its display, and the solved voltages go back into the boards. So a sketch sees
## the effect of its own outputs from the next millisecond on. The solve also turns servo horns.
## The clock stands still while a short circuit has cut the supply.

## Serial.print() output as it comes, with "\n" at the end of each line.
signal serial_text(text: String)
## A compile or runtime error, always a line of its own.
signal serial_line(text: String)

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
	## Characters of the unfinished serial line that were already sent.
	var sent_chars: int = 0
	var error_sent: bool = false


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
		for pin: Dictionary in comp.component_data.pins:
			if not pin["type"] in [CircuitGraph.TYPE_POWER, CircuitGraph.TYPE_GND]:
				board.pin_keys[pin["id"]] = CircuitGraph.make_pin_key(board.id, pin["id"])
		if board.runtime.load_sketch(comp.get_firmware_code(), comp.component_data):
			_boards.append(board)
		else:
			_send_error(board)
	if _boards.is_empty() or _simulator.has_short_circuit():
		return
	read_circuit()
	for board: Board in _boards:
		_step_board(board, 0.0)
	_sync_circuit()
	_flush_serial()


func stop() -> void:
	_flush_serial()
	_boards.clear()
	_next_board = 0
	_pending_usec = 0
	_line_owner = null


func get_board_count() -> int:
	return _boards.size()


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
	var changed: bool = false
	_pending_usec += roundi(maxf(delta_sec, 0.0) * USEC_PER_SEC)
	if budget_usec > 0:
		_pending_usec = mini(_pending_usec, MAX_BACKLOG_USEC)
	while _pending_usec >= SLICE_USEC:
		if _simulator.has_short_circuit():
			_pending_usec = 0
			break
		var board: Board = _boards[_next_board]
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
		if budget_usec > 0 and Time.get_ticks_usec() >= deadline_usec:
			break
	if budget_usec == 0 or Time.get_ticks_usec() - _serial_sent_usec >= SERIAL_INTERVAL_USEC:
		_flush_serial()
	return changed


## Gives the sketches the solved voltages and what the sensors on their pins measure. Call it after every
## solve that advance() did not do, and when a temperature or distance changed.
func read_circuit() -> void:
	for board: Board in _boards:
		var temperatures_c: Dictionary = {}
		for pin_id: String in board.pin_keys:
			var sensor: ComponentInstance = _simulator.get_sensor_by_key(board.pin_keys[pin_id])
			if sensor != null:
				temperatures_c[pin_id] = sensor.get_temperature_c()
		board.runtime.set_temperatures(temperatures_c)
		# Trigger pin -> { echo pin -> sensor }, turned into distances
		var distances_cm: Dictionary = _simulator.get_distance_sensors(board.pin_keys)
		for echoes: Dictionary in distances_cm.values():
			for echo_pin: String in echoes:
				echoes[echo_pin] = (echoes[echo_pin] as ComponentInstance).get_distance_cm()
		board.runtime.set_distances(distances_cm)
	if _simulator.has_short_circuit():
		return
	for board: Board in _boards:
		for pin_id: String in board.pin_keys:
			var volts: float = _simulator.get_voltage_by_key(board.pin_keys[pin_id])
			if is_nan(volts):
				board.runtime.clear_input_voltage(pin_id)
			else:
				board.runtime.set_input_voltage(pin_id, snappedf(volts, VOLTAGE_STEP_V))


func _step_board(board: Board, delta_sec: float, deadline_usec: int = 0) -> void:
	board.runtime.step(delta_sec, deadline_usec)
	_send_serial(board)
	if board.runtime.has_error() and not board.error_sent:
		_send_error(board)


## Solves the circuit again if any sketch changed something the circuit can see.
func _sync_circuit() -> bool:
	var dirty: bool = false
	for board: Board in _boards:
		if board.runtime.state_dirty:
			dirty = true
			board.runtime.state_dirty = false
			_simulator.set_mcu_state(
				board.id,
				board.runtime.get_pin_states(),
				board.runtime.get_oled_lines()
				if board.runtime.has_oled_output()
				else PackedStringArray(),
				board.runtime.get_oled_frame()
			)
	if dirty:
		_evaluate.call()
		read_circuit()
	return dirty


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
	_flush_serial()
	board.error_sent = true
	_line_owner = null
	serial_line.emit(
		("[%s] " % board.id if _label_lines else "") + board.runtime.get_error()
	)
