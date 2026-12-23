class_name McuRuntime
extends RefCounted
## Runs one Arduino-style sketch on a virtual MCU board without ever blocking.
## Time only moves in step(), so the same sketch, inputs and total time give the same result however
## the time is split into steps. delay() parks the bytecode position until the clock reaches it.
##
## Usage: load_sketch(), then per frame set_input_voltage() for each pin the circuit drives,
## step(delta), and re-evaluate the circuit from get_pin_states() while `state_dirty` is set.

const Op := McuCompiler.Op
const Bin := McuCompiler.Bin
const Native := McuCompiler.Native
const Type := McuCompiler.Type

## Statements and loop checks allowed without the virtual clock moving. A tick ends when a delay()
## of at least 1 ms or a pass of loop() ends.
const MAX_STEPS_PER_TICK: int = 2000
const MAX_CALL_DEPTH: int = 64
const MAX_TEXT_LENGTH: int = 4096
## Unread serial lines kept; the oldest are dropped.
const MAX_SERIAL_LINES: int = 1000
const OLED_LINE_COUNT: int = 4
const OLED_SIZE := Vector2i(128, 64)
## Drawing coordinates and sizes are limited to the 16-bit range that the Adafruit library uses.
const OLED_MAX_COORDINATE: int = 32767
## random() repeats the same numbers after every reset, like a real board without randomSeed().
const RANDOM_SEED: int = 1
const ADC_MAX: int = 4095
const PWM_MAX: int = 255
## What ds18b20.readTempC() returns without a working sensor on the pin, as in the Arduino library.
const DS18B20_DISCONNECTED_C: float = -127.0
## What hcsr04.readCm() returns without a working sensor on the two pins.
const HCSR04_NO_ECHO_CM: float = -1.0
const SERVO_MAX_ANGLE_DEG: int = 180
## Servo signal as in the Arduino Servo library: one pulse per 20 ms, 544 us long at 0 degrees and
## 2400 us at 180.
const SERVO_PERIOD_US: float = 20000.0
const SERVO_MIN_PULSE_US: float = 544.0
const SERVO_MAX_PULSE_US: float = 2400.0
const MAX_DELAY_MS: int = 0xFFFFFFFF
const US_PER_MS: int = 1000
const US_PER_SEC: float = 1000000.0

## Pin modes as a sketch sees them. UNSET is a pin the sketch has not configured.
const MODE_UNSET: int = -1
const MODE_INPUT: int = 0
const MODE_OUTPUT: int = 1
const MODE_INPUT_PULLUP: int = 2

## Set when a pin mode, output level, PWM duty, servo angle or the OLED picture changes, and by a
## reset.
## The reader clears it.
var state_dirty: bool = false

var _pins: McuPinMap
var _logic_voltage: float = 3.3
var _program: McuCompiler.Program
var _error: String = ""

var _clock_us: int = 0
## The program continues once the clock reaches this time.
var _wake_us: int = 0
var _pass_start_us: int = 0
var _steps: int = 0
## Virtual time that step() was asked to reach.
var _target_us: int = 0
## Wall-clock time (Time.get_ticks_usec()) at which step() has to return, or 0.
var _deadline_usec: int = 0
var _suspended: bool = false

var _ip: int = 0
var _stack: Array = []
var _globals: Array = []
var _locals: Array = []
## Start of the current function's variables in _locals.
var _base: int = 0
## Per active call: return address, caller's _base, function index.
var _frames := PackedInt32Array()

## Component pin ID -> { "mode", "value", "pwm" } for every pin the sketch has touched, plus
## "servo_deg" while the pin sends servo pulses.
var _pin_states: Dictionary = {}
## Component pin ID -> voltage put on the pin from outside. Missing pins float.
var _input_voltages: Dictionary = {}
## Component pin ID -> temperature of the DS18B20 on that pin. Pins without one are missing.
var _temperatures_c: Dictionary = {}
## Trigger pin ID -> { echo pin ID -> distance } of the HC-SR04 sensors on the board.
var _distances_cm: Dictionary = {}
var _serial_lines: PackedStringArray = []
var _serial_pending: String = ""
var _oled_lines: PackedStringArray = []
var _oled_cursor: int = 0
var _oled_used: bool = false
## Pixels the sketch has drawn, one byte each. They become visible with oled.display().
var _oled_buffer := Image.create_empty(OLED_SIZE.x, OLED_SIZE.y, false, Image.FORMAT_L8)
## Pixels (0 or 255, row by row) and text of the last oled.display(). No pixels means text mode: the
## display then shows _oled_lines.
var _oled_frame := PackedByteArray()
var _oled_frame_lines: PackedStringArray = []
var _random := RandomNumberGenerator.new()


# ---------------------------------------------------------------------------
# Control
# ---------------------------------------------------------------------------
## Compiles a sketch and resets the board. Returns false with get_error() set when it cannot run.
func load_sketch(code: String, board: ComponentData) -> bool:
	_pins = McuPinMap.new(board)
	_logic_voltage = board.get_sim_float("voltage_v", 3.3)
	_input_voltages.clear()
	_temperatures_c.clear()
	_distances_cm.clear()
	var compiler := McuCompiler.new()
	_program = compiler.compile(code, _pins)
	reset()
	if _program == null:
		_fail(compiler.error_message, compiler.error_line)
	return _program != null


## Restarts the loaded sketch at 0 ms, like the board's reset button. Input voltages and sensor
## readings stay.
func reset() -> void:
	_error = ""
	_clock_us = 0
	_wake_us = 0
	_pass_start_us = 0
	_steps = 0
	_target_us = 0
	_suspended = false
	_ip = 0
	_base = 0
	_stack.clear()
	_locals.clear()
	_frames.clear()
	_globals.clear()
	if _program != null:
		_globals.resize(_program.global_count)
	_pin_states.clear()
	_serial_lines.clear()
	_serial_pending = ""
	_oled_lines.clear()
	_oled_lines.resize(OLED_LINE_COUNT)
	_oled_cursor = 0
	_oled_used = false
	_oled_buffer.fill(Color.BLACK)
	_oled_frame = PackedByteArray()
	_oled_frame_lines = PackedStringArray()
	_random.seed = RANDOM_SEED
	state_dirty = true


## Moves the virtual clock forward and runs everything that is due by then. The work grows with
## delta_sec. With a `deadline_usec` (Time.get_ticks_usec()) it stops there, between two statements;
## is_suspended() is then true and the next call, step(0.0) for example, goes on where it stopped.
func step(delta_sec: float, deadline_usec: int = 0) -> void:
	if not is_running():
		return
	_target_us += roundi(maxf(delta_sec, 0.0) * US_PER_SEC)
	_deadline_usec = deadline_usec
	_suspended = false
	while is_running() and _wake_us <= _target_us:
		_clock_us = _wake_us
		_execute()
		if _suspended:
			return
	if is_running():
		_clock_us = _target_us


## True while the last step() ran out of time before it was done.
func is_suspended() -> bool:
	return _suspended


## True while a sketch is loaded and has not failed.
func is_running() -> bool:
	return _program != null and _error.is_empty()


func has_error() -> bool:
	return not _error.is_empty()


## "[ERROR] Line N: ..." or "".
func get_error() -> String:
	return _error


func get_millis() -> int:
	@warning_ignore("integer_division")
	return _clock_us / US_PER_MS


# ---------------------------------------------------------------------------
# Pins, serial & OLED
# ---------------------------------------------------------------------------
## Puts an outside voltage on a pin. Returns false when a sketch cannot use that pin.
func set_input_voltage(pin_id: String, voltage_v: float) -> bool:
	if _pins == null or not _pins.has_pin(pin_id):
		return false
	_input_voltages[pin_id] = voltage_v
	return true


## Leaves the pin floating: it reads LOW, or HIGH with INPUT_PULLUP.
func clear_input_voltage(pin_id: String) -> void:
	_input_voltages.erase(pin_id)


## What the working DS18B20 sensors on the board's pins measure now: component pin ID -> degrees Celsius.
func set_temperatures(temperatures_c: Dictionary) -> void:
	_temperatures_c = temperatures_c


## What the working HC-SR04 sensors on the board measure now: trigger pin ID -> { echo pin ID -> cm }.
func set_distances(distances_cm: Dictionary) -> void:
	_distances_cm = distances_cm


## { "mode": MODE_*, "value": 0 or 1, "pwm": 0-255 or -1 when the pin is not in PWM mode }.
## A pin that sends servo pulses also has "servo_deg", 0-180.
## The board only drives the pin in MODE_OUTPUT.
func get_pin_state(pin_id: String) -> Dictionary:
	return _pin_states.get(
		pin_id, {"mode": MODE_UNSET, "value": 0, "pwm": -1}
	).duplicate()


## Component pin ID -> state, for every pin the sketch has configured or written.
func get_pin_states() -> Dictionary:
	return _pin_states.duplicate(true)


## Part of the time a pin is HIGH while it sends servo pulses for this angle.
static func get_servo_duty(angle_deg: int) -> float:
	return lerpf(
		SERVO_MIN_PULSE_US, SERVO_MAX_PULSE_US, float(angle_deg) / SERVO_MAX_ANGLE_DEG
	) / SERVO_PERIOD_US


## Complete serial lines since the last call.
func take_serial_lines() -> PackedStringArray:
	var lines: PackedStringArray = _serial_lines
	_serial_lines = PackedStringArray()
	return lines


## Serial.print() output that has no line end yet.
func get_serial_pending() -> String:
	return _serial_pending


## The OLED_LINE_COUNT lines of text on the display.
func get_oled_lines() -> PackedStringArray:
	return (_oled_lines if _oled_frame.is_empty() else _oled_frame_lines).duplicate()


## The pixels on the display, 0 or 255, row by row. Empty while it shows text only.
func get_oled_frame() -> PackedByteArray:
	return _oled_frame


## True once the sketch has used the display, also when it only cleared it.
func has_oled_output() -> bool:
	return _oled_used


# ---------------------------------------------------------------------------
# Bytecode
# ---------------------------------------------------------------------------
## Stops the sketch and keeps the first error. Output already printed is not lost.
func _fail(message: String, line: int) -> void:
	if has_error():
		return
	_error = "[ERROR] Line %d: %s" % [line, message]
	if not _serial_pending.is_empty():
		_end_serial_line()


## Runs until a delay(), the end of a loop() pass or an error.
## The hot path: if / elif on a typed int is several times faster here than match.
func _execute() -> void:
	var ops: PackedInt32Array = _program.ops
	var args: PackedInt32Array = _program.args
	while true:
		var at: int = _ip
		var arg: int = args[at]
		var op: int = ops[at]
		_ip += 1
		if op == Op.CONST:
			_stack.append(_program.constants[arg])
		elif op == Op.LOAD_LOCAL:
			_stack.append(_locals[_base + arg])
		elif op == Op.LOAD_GLOBAL:
			_stack.append(_globals[arg])
		elif op == Op.BINARY:
			var right: Variant = _stack.pop_back()
			_stack[-1] = _binary(arg, _stack[-1], right, _program.lines[at])
		elif op == Op.STEP:
			_steps += 1
			if _steps > MAX_STEPS_PER_TICK:
				_fail(
					"Stopped after %d steps without a delay(): endless loop?" % MAX_STEPS_PER_TICK,
					arg if arg > 0 else _program.lines[at]
				)
			elif _deadline_usec > 0 and Time.get_ticks_usec() >= _deadline_usec:
				_suspended = true
				return
		elif op == Op.JUMP:
			_ip = arg
		elif op == Op.JUMP_IF_FALSE:
			if not _is_true(_stack.pop_back(), _program.lines[at]):
				_ip = arg
		elif op == Op.JUMP_IF_TRUE:
			if _is_true(_stack.pop_back(), _program.lines[at]):
				_ip = arg
		elif op == Op.STORE_LOCAL:
			_stack[-1] = _convert(_stack[-1], _program.args2[at], _program.lines[at])
			_locals[_base + arg] = _stack[-1]
		elif op == Op.STORE_GLOBAL:
			_stack[-1] = _convert(_stack[-1], _program.args2[at], _program.lines[at])
			_globals[arg] = _stack[-1]
		elif op == Op.POP:
			_stack.pop_back()
		elif op == Op.DUP:
			_stack.append(_stack[-1])
		elif op == Op.NOT:
			_stack[-1] = not _is_true(_stack[-1], _program.lines[at])
		elif op == Op.NEGATE:
			_stack[-1] = _binary(Bin.SUB, 0, _stack[-1], _program.lines[at])
		elif op == Op.CAST:
			_stack[-1] = _convert(_stack[-1], arg, _program.lines[at])
		elif op == Op.NATIVE:
			var count: int = _program.args2[at]
			var values: Array = _stack.slice(_stack.size() - count)
			_stack.resize(_stack.size() - count)
			_stack.append(_call_native(arg, values, _program.lines[at]))
			if _wake_us > _clock_us:
				_steps = 0
				return
		elif op == Op.CALL:
			_call(arg, _program.lines[at])
		elif op == Op.RETURN:
			_return(_program.lines[at])
		elif op == Op.PASS_BEGIN:
			_steps = 0
			_pass_start_us = _clock_us
		elif op == Op.PASS_END:
			# A pass that took no time counts as 1 ms, so loop() cannot spin forever in one step
			if _clock_us == _pass_start_us:
				_wake_us = _clock_us + US_PER_MS
			return
		if not _error.is_empty():
			return


func _call(index: int, line: int) -> void:
	var function: McuCompiler.Function = _program.functions[index]
	@warning_ignore("integer_division")
	if _frames.size() / 3 >= MAX_CALL_DEPTH:
		_fail("Too many nested calls of %s()" % function.name, line)
		return
	_frames.append_array(PackedInt32Array([_ip, _base, index]))
	_base = _locals.size()
	_locals.resize(_base + function.local_count)
	for i: int in range(function.params.size() - 1, -1, -1):
		_locals[_base + i] = _convert(_stack.pop_back(), function.params[i], line)
	_ip = function.entry


func _return(line: int) -> void:
	var top: int = _frames.size() - 3
	var function: McuCompiler.Function = _program.functions[_frames[top + 2]]
	if function.type != Type.VOID:
		if _stack[-1] == null:
			_fail("%s() ended without returning a value" % function.name, line)
			return
		_stack[-1] = _convert(_stack[-1], function.type, line)
	_locals.resize(_base)
	_ip = _frames[top]
	_base = _frames[top + 1]
	_frames.resize(top)


# ---------------------------------------------------------------------------
# Values: int, float, bool, String, or null for the result of a void function
# ---------------------------------------------------------------------------
func _convert(value: Variant, type: Type, line: int) -> Variant:
	if type == Type.STRING and value != null:
		return _to_text(value)
	if value == null or value is String:
		_fail("A number is needed here, not %s" % ("text" if value is String else "a void function"), line)
		return 0
	match type:
		Type.INT:
			return int(value)
		Type.FLOAT:
			return float(value)
		Type.BOOL:
			return value if value is bool else value != 0
	return 0


## Text as Serial.print() shows it.
static func _to_text(value: Variant) -> String:
	if value is bool:
		return "1" if value else "0"
	if value is float:
		return "%.2f" % value
	return str(value)


func _is_true(value: Variant, line: int) -> bool:
	return _convert(value, Type.BOOL, line)


func _binary(op: Bin, left: Variant, right: Variant, line: int) -> Variant:
	if left == null or right == null:
		_fail("A void function has no value", line)
		return 0
	if left is String or right is String:
		return _text_binary(op, left, right, line)
	if left is bool:
		left = int(left)
	if right is bool:
		right = int(right)
	if op == Bin.ADD:
		return left + right
	if op == Bin.SUB:
		return left - right
	if op == Bin.MUL:
		return left * right
	if op == Bin.EQ:
		return left == right
	if op == Bin.NE:
		return left != right
	if op == Bin.LT:
		return left < right
	if op == Bin.LE:
		return left <= right
	if op == Bin.GT:
		return left > right
	if op == Bin.GE:
		return left >= right
	if left is float or right is float:
		if op == Bin.MOD:
			_fail("% needs whole numbers", line)
			return 0
		return float(left) / float(right)
	if right == 0:
		_fail("Division by zero", line)
		return 0
	@warning_ignore("integer_division")
	return left / right if op == Bin.DIV else left % right


func _text_binary(op: Bin, left: Variant, right: Variant, line: int) -> Variant:
	if op == Bin.ADD:
		var joined: String = _to_text(left) + _to_text(right)
		if joined.length() > MAX_TEXT_LENGTH:
			_fail("Text is longer than %d characters" % MAX_TEXT_LENGTH, line)
			return ""
		return joined
	if op in [Bin.SUB, Bin.MUL, Bin.DIV, Bin.MOD]:
		_fail("Text can only be joined with +", line)
		return 0
	if not (left is String and right is String):
		_fail("Cannot compare text with a number", line)
		return false
	match op:
		Bin.EQ:
			return left == right
		Bin.NE:
			return left != right
		Bin.LT:
			return left < right
		Bin.LE:
			return left <= right
		Bin.GT:
			return left > right
	return left >= right


# ---------------------------------------------------------------------------
# Built-in functions
# ---------------------------------------------------------------------------
func _call_native(native: Native, values: Array, line: int) -> Variant:
	match native:
		Native.MILLIS:
			return get_millis()
		Native.DELAY:
			var ms: int = _convert(values[0], Type.INT, line)
			if ms < 0:
				_fail("delay() needs 0 ms or more, not %d" % ms, line)
			else:
				_wake_us = _clock_us + mini(ms, MAX_DELAY_MS) * US_PER_MS
		Native.MAP:
			return _map(values, line)
		Native.SERIAL_BEGIN:
			_convert(values[0], Type.INT, line)
		Native.SERIAL_PRINT:
			_print_serial(_printable(values[0], line))
		Native.SERIAL_PRINTLN:
			_print_serial(_printable(values[0], line) + "\n" if not values.is_empty() else "\n")
		Native.OLED_CLEAR:
			_use_oled()
			_oled_cursor = 0
			_oled_buffer.fill(Color.BLACK)
			if _oled_frame.is_empty():
				for i: int in range(OLED_LINE_COUNT):
					_set_oled_line(i, "")
			else:
				# A picture stays visible until the next oled.display(), so animations do not flicker
				_oled_lines.fill("")
		Native.OLED_PRINT:
			var index: int = _convert(values[0], Type.INT, line)
			var text: String = _printable(values[1], line)
			if index < 0 or index >= OLED_LINE_COUNT:
				_fail("OLED line %d does not exist: use 0 to %d" % [index, OLED_LINE_COUNT - 1], line)
			elif not has_error():
				_set_oled_line(index, text.replace("\n", " "))
				_oled_cursor = index + 1
		Native.OLED_PRINTLN:
			var text: String = _printable(values[0], line)
			if not has_error():
				for part: String in text.split("\n"):
					_print_oled_line(part)
		Native.OLED_DISPLAY:
			_use_oled()
			var frame: PackedByteArray = _oled_buffer.get_data()
			if frame != _oled_frame or _oled_lines != _oled_frame_lines:
				_oled_frame = frame
				_oled_frame_lines = _oled_lines.duplicate()
				state_dirty = true
		Native.MIN, Native.MAX:
			return _pick_smaller_or_larger(native == Native.MIN, values, line)
		Native.RANDOM:
			var low: int = _convert(values[0], Type.INT, line) if values.size() > 1 else 0
			var high: int = _convert(values[-1], Type.INT, line)
			return low + _random.randi() % (high - low) if high > low else low
		Native.OLED_DRAW_PIXEL, Native.OLED_DRAW_LINE, Native.OLED_DRAW_RECT, \
		Native.OLED_FILL_RECT, Native.OLED_FILL_ROUND_RECT, Native.OLED_DRAW_CIRCLE, \
		Native.OLED_FILL_CIRCLE:
			_draw_oled(native, values, line)
		Native.HCSR04_READ_CM:
			var trig_id: String = _find_pin(values[0], line)
			var echo_id: String = _find_pin(values[1], line)
			var echoes: Dictionary = _distances_cm.get(trig_id, {})
			return float(echoes.get(echo_id, HCSR04_NO_ECHO_CM))
		_:
			return _call_pin_native(native, values, line)
	return null


func _call_pin_native(native: Native, values: Array, line: int) -> Variant:
	var pin_id: String = _find_pin(values[0], line)
	var value: int = _convert(values[1], Type.INT, line) if values.size() > 1 else 0
	if has_error():
		return 0
	match native:
		Native.PIN_MODE:
			if not value in [MODE_INPUT, MODE_OUTPUT, MODE_INPUT_PULLUP]:
				_fail("Pin mode must be INPUT, OUTPUT or INPUT_PULLUP, not %d" % value, line)
			elif get_pin_state(pin_id)["mode"] != value:
				_set_pin(pin_id, {"mode": value, "pwm": -1})
		Native.DIGITAL_WRITE:
			_set_pin(pin_id, {"value": int(value != 0), "pwm": -1})
		Native.ANALOG_WRITE:
			# Like the Arduino cores, analogWrite() makes the pin an output by itself
			var duty: int = clampi(value, 0, PWM_MAX)
			_set_pin(pin_id, {
				"mode": MODE_OUTPUT, "value": int(duty * 2 > PWM_MAX), "pwm": duty,
			})
		Native.SERVO_WRITE:
			# Takes the pin over by itself, so no pinMode() is needed
			_set_pin(pin_id, {
				"mode": MODE_OUTPUT, "value": 0, "pwm": -1,
				"servo_deg": clampi(value, 0, SERVO_MAX_ANGLE_DEG),
			})
		Native.DIGITAL_READ:
			return int(_read_pin(pin_id) >= 0.5)
		Native.ANALOG_READ:
			return roundi(_read_pin(pin_id) * ADC_MAX)
		Native.DS18B20_READ_TEMP_C:
			return float(_temperatures_c.get(pin_id, DS18B20_DISCONNECTED_C))
	return null


## Accepts a pin number, a named pin (both ints) or a pin ID as text.
func _find_pin(pin: Variant, line: int) -> String:
	if pin is String:
		var named: String = _pins.find_by_name(pin)
		if named.is_empty():
			_fail(_pins.describe_unknown("\"%s\"" % pin if pin.is_empty() else pin), line)
		return named
	var value: int = _convert(pin, Type.INT, line)
	var id: String = _pins.find_by_value(value)
	if id.is_empty():
		_fail(_pins.describe_unknown(str(value)), line)
	return id


## Every change of a pin also ends its servo pulses, unless it is a new servo angle.
func _set_pin(pin_id: String, changes: Dictionary) -> void:
	var state: Dictionary = get_pin_state(pin_id)
	state.erase("servo_deg")
	state.merge(changes, true)
	if state != get_pin_state(pin_id):
		state_dirty = true
	_pin_states[pin_id] = state


## Pin voltage as a fraction of the logic voltage, 0.0 to 1.0.
func _read_pin(pin_id: String) -> float:
	var state: Dictionary = get_pin_state(pin_id)
	if state["mode"] == MODE_OUTPUT:
		return float(state["value"])
	if _input_voltages.has(pin_id):
		return clampf(float(_input_voltages[pin_id]) / _logic_voltage, 0.0, 1.0)
	return 1.0 if state["mode"] == MODE_INPUT_PULLUP else 0.0


## Arduino's integer map(): the result is truncated and not limited to the output range.
func _map(values: Array, line: int) -> int:
	var v: Array[int] = []
	for value: Variant in values:
		v.append(_convert(value, Type.INT, line))
	if v[2] == v[1]:
		_fail("map() needs two different input limits", line)
		return 0
	var scaled: Variant = _binary(Bin.DIV, (v[0] - v[1]) * (v[4] - v[3]), v[2] - v[1], line)
	return int(scaled) + v[3]


func _printable(value: Variant, line: int) -> String:
	if value == null:
		_fail("A void function has no value to print", line)
		return ""
	return _to_text(value)


func _print_serial(text: String) -> void:
	var parts: PackedStringArray = text.replace("\r", "").split("\n")
	for i: int in range(parts.size()):
		if i > 0:
			_end_serial_line()
		_serial_pending += parts[i]
		if _serial_pending.length() > MAX_TEXT_LENGTH:
			_end_serial_line()


func _end_serial_line() -> void:
	_serial_lines.append(_serial_pending)
	_serial_pending = ""
	if _serial_lines.size() > MAX_SERIAL_LINES:
		_serial_lines.remove_at(0)


## The first use replaces whatever the display showed before, even with blank lines.
func _use_oled() -> void:
	if not _oled_used:
		_oled_used = true
		state_dirty = true


## Text becomes visible at once, so it also ends a picture. oled.display() shows both together.
func _set_oled_line(index: int, text: String) -> void:
	_use_oled()
	if not _oled_frame.is_empty():
		_oled_frame = PackedByteArray()
		state_dirty = true
	if _oled_lines[index] != text:
		_oled_lines[index] = text
		state_dirty = true


## Writes below the last line written. A full screen scrolls up by one line.
func _print_oled_line(text: String) -> void:
	if _oled_cursor == OLED_LINE_COUNT:
		for i: int in range(OLED_LINE_COUNT - 1):
			_set_oled_line(i, _oled_lines[i + 1])
		_oled_cursor -= 1
	_set_oled_line(_oled_cursor, text)
	_oled_cursor += 1


## A whole number when both values are, as with the C++ macros.
func _pick_smaller_or_larger(smaller: bool, values: Array, line: int) -> Variant:
	if values[0] is float or values[1] is float:
		var a: float = _convert(values[0], Type.FLOAT, line)
		var b: float = _convert(values[1], Type.FLOAT, line)
		return minf(a, b) if smaller else maxf(a, b)
	var c: int = _convert(values[0], Type.INT, line)
	var d: int = _convert(values[1], Type.INT, line)
	return mini(c, d) if smaller else maxi(c, d)


# ---------------------------------------------------------------------------
# OLED pixel graphics. The last argument is the color, 0 = off. Pixels outside the display are
# skipped, and no shape costs more than one pass over the rows and columns of the display.
# ---------------------------------------------------------------------------
func _draw_oled(native: Native, values: Array, line: int) -> void:
	var v := PackedInt64Array()
	for value: Variant in values:
		v.append(clampi(_convert(value, Type.INT, line), -OLED_MAX_COORDINATE, OLED_MAX_COORDINATE))
	if has_error():
		return
	_use_oled()
	var color: Color = Color.BLACK if v[-1] == 0 else Color.WHITE
	match native:
		Native.OLED_DRAW_PIXEL:
			_fill_pixels(v[0], v[1], 1, 1, color)
		Native.OLED_DRAW_LINE:
			_draw_line(Vector2i(v[0], v[1]), Vector2i(v[2], v[3]), color)
		Native.OLED_DRAW_RECT:
			if v[2] > 0 and v[3] > 0:
				_fill_pixels(v[0], v[1], v[2], 1, color)
				_fill_pixels(v[0], v[1] + v[3] - 1, v[2], 1, color)
				_fill_pixels(v[0], v[1], 1, v[3], color)
				_fill_pixels(v[0] + v[2] - 1, v[1], 1, v[3], color)
		Native.OLED_FILL_RECT:
			_fill_pixels(v[0], v[1], v[2], v[3], color)
		Native.OLED_FILL_ROUND_RECT:
			_fill_round_rect(v[0], v[1], v[2], v[3], v[4], color)
		Native.OLED_DRAW_CIRCLE:
			_draw_circle(v[0], v[1], v[2], color)
		Native.OLED_FILL_CIRCLE:
			# A circle is a round rectangle without straight sides
			if v[2] >= 0:
				_fill_round_rect(v[0] - v[2], v[1] - v[2], v[2] * 2 + 1, v[2] * 2 + 1, v[2], color)


func _fill_pixels(x: int, y: int, width: int, height: int, color: Color) -> void:
	var area: Rect2i = Rect2i(x, y, maxi(width, 0), maxi(height, 0)).intersection(
		Rect2i(Vector2i.ZERO, OLED_SIZE)
	)
	if area.has_area():
		_oled_buffer.fill_rect(area, color)


func _draw_line(from: Vector2i, to: Vector2i, color: Color) -> void:
	var is_steep: bool = absi(to.y - from.y) > absi(to.x - from.x)
	# One pixel for every step along the longer axis, only where the display is
	var axis: int = Vector2i.AXIS_Y if is_steep else Vector2i.AXIS_X
	if from[axis] > to[axis]:
		var start: Vector2i = from
		from = to
		to = start
	var length: int = maxi(to[axis] - from[axis], 1)
	var slope: float = float(to[1 - axis] - from[1 - axis]) / length
	for i: int in range(maxi(from[axis], 0), mini(to[axis], OLED_SIZE[axis] - 1) + 1):
		var across: int = from[1 - axis] + roundi((i - from[axis]) * slope)
		if is_steep:
			_fill_pixels(across, i, 1, 1, color)
		else:
			_fill_pixels(i, across, 1, 1, color)


func _draw_circle(center_x: int, center_y: int, radius: int, color: Color) -> void:
	# The steep left and right parts have one pixel per row, the flat top and bottom one per column
	for y: int in range(maxi(center_y - radius, 0), mini(center_y + radius, OLED_SIZE.y - 1) + 1):
		var dy: int = absi(y - center_y)
		var dx: int = roundi(sqrt(radius * radius - dy * dy))
		if dx >= dy:
			_fill_pixels(center_x - dx, y, 1, 1, color)
			_fill_pixels(center_x + dx, y, 1, 1, color)
	for x: int in range(maxi(center_x - radius, 0), mini(center_x + radius, OLED_SIZE.x - 1) + 1):
		var dx: int = absi(x - center_x)
		var dy: int = roundi(sqrt(radius * radius - dx * dx))
		if dy >= dx:
			_fill_pixels(x, center_y - dy, 1, 1, color)
			_fill_pixels(x, center_y + dy, 1, 1, color)


func _fill_round_rect(
	x: int, y: int, width: int, height: int, radius: int, color: Color
) -> void:
	@warning_ignore("integer_division")
	radius = clampi(radius, 0, maxi(mini(width, height), 0) / 2)
	for row: int in range(maxi(y, 0), mini(y + height, OLED_SIZE.y)):
		# Rows above or below the center of the corner circles are shorter
		var dy: int = maxi(y + radius - row, row - (y + height - radius - 1))
		var inset: int = radius - _get_circle_half_width(radius, dy) if dy > 0 else 0
		_fill_pixels(x + inset, row, width - inset * 2, 1, color)


## Pixels from the center column to the edge that _draw_circle() draws, `dy` rows off the center.
static func _get_circle_half_width(radius: int, dy: int) -> int:
	var half_width: int = roundi(sqrt(radius * radius - dy * dy))
	if half_width >= dy:
		return half_width
	# In the flat part this is the last column that rounds to this row
	return mini(floori(sqrt(radius * radius - (dy - 0.5) * (dy - 0.5))), dy)
