class_name McuRuntime
extends RefCounted
## Runs one Arduino-style sketch on a virtual MCU board without ever blocking.
## Time only moves in step(), so the same sketch, inputs and total time give the same result however
## the time is split into steps. delay() parks the bytecode position until the clock reaches it.
##
## Usage: load_sketch(), then per frame set_input_voltage() for each pin the circuit drives,
## step(delta), and re-evaluate the circuit from get_pin_states() while `state_dirty` is set.
##
## An interrupt function runs between two pieces of the program: while it waits in a delay() or after a pass of
## loop(). It takes no virtual time and no other interrupt can start inside of it.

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
## Bytes sent to the board that the sketch has not read yet. What does not fit is lost.
const MAX_SERIAL_INPUT: int = 4096
## What Serial.read() and peek() return without a byte to read.
const NO_BYTE: int = -1
const DIGIT_0: int = 0x30
const MINUS: int = 0x2D
const POINT: int = 0x2E
## Virtual time between two runs of the same interrupt function. A signal can change once per ms, and an
## interrupt on LOW repeats as long as the pin is LOW.
const INTERRUPT_INTERVAL_US: int = 1000
const OLED_LINE_COUNT: int = 4
const OLED_SIZE := Vector2i(128, 64)
## Drawing coordinates and sizes are limited to the 16-bit range that the Adafruit library uses.
const OLED_MAX_COORDINATE: int = 32767
## random() repeats the same numbers after every reset, like a real board without randomSeed().
const RANDOM_SEED: int = 1
const PWM_MAX: int = 255
## What ds18b20.readTempC() returns without a working sensor on the pin, as in the Arduino library.
const DS18B20_DISCONNECTED_C: float = -127.0
## What hcsr04.readCm() returns without a working sensor on the two pins.
const HCSR04_NO_ECHO_CM: float = -1.0
const SERVO_MAX_ANGLE_DEG: int = 180
## What an EEPROM byte reads that was never written.
const EEPROM_EMPTY: int = 0xFF
## Lowest value that analogWrite() turns into HIGH on a pin without PWM, as in the Arduino core.
const PWM_HIGH_FROM: int = 128
## Servo signal as in the Arduino Servo library: one pulse per 20 ms, 544 us long at 0 degrees and
## 2400 us at 180.
const SERVO_PERIOD_US: float = 20000.0
const SERVO_MIN_PULSE_US: float = 544.0
const SERVO_MAX_PULSE_US: float = 2400.0
## Pulse that an SG90 takes for 0 and 180 degrees after its data sheet. It is what an oscilloscope shows while the sketch only
## commands an angle and says nothing about pulses.
const SG90_MIN_PULSE_US: float = 1000.0
const SG90_MAX_PULSE_US: float = 2000.0
## More readings than this between two calls of take_distance_reads() are forgotten.
const MAX_DISTANCE_READS: int = 64
## Where an attached servo of Servo.h turns when the sketch has not written an angle yet, as with the Arduino
## library.
const SERVO_START_ANGLE_DEG: int = 90
## Full brightness, saturation or value of an Adafruit_NeoPixel.
const STRIP_MAX_LEVEL: int = 255
## Color of the Adafruit library that turns lit pixels off and dark ones on.
const DISPLAY_INVERSE: int = 2
const DISPLAY_MAX_TEXT_SIZE: int = 255
const MAX_DELAY_MS: int = 0xFFFFFFFF
## tone() plays frequencies people can hear and moves others to the nearest one.
const TONE_MIN_HZ: int = 20
const TONE_MAX_HZ: int = 20000
## A tone is a square wave: HIGH half of the time.
const TONE_DUTY: float = 0.5
const US_PER_MS: int = 1000
const US_PER_SEC: float = 1000000.0

## Pin modes as a sketch sees them. UNSET is a pin the sketch has not configured.
const MODE_UNSET: int = -1
const MODE_INPUT: int = 0
const MODE_OUTPUT: int = 1
const MODE_INPUT_PULLUP: int = 2

## When an interrupt fires, with the numbers of the Arduino boards. ON_LOW is as long as the pin is LOW.
const ON_LOW: int = 0
const ON_CHANGE: int = 1
const ON_FALLING: int = 2
const ON_RISING: int = 3


## A Servo object of the sketch.
class ServoState:
	extends RefCounted
	## Component pin ID, or "" while it is not attached.
	var pin_id: String = ""
	var angle_deg: int = SERVO_START_ANGLE_DEG
	## Pulse lengths at 0 and 180 degrees.
	var min_us: int = int(SERVO_MIN_PULSE_US)
	var max_us: int = int(SERVO_MAX_PULSE_US)
	## attach() named the lengths, so they are what the sketch wants on the pin.
	var has_limits: bool = false
	## Length of the pulses now.
	var pulse_us: float = 0.0


## An Adafruit_NeoPixel object of the sketch.
class StripState:
	extends RefCounted
	var pin_id: String = ""
	## 0xRRGGBB of every LED, as the sketch set it.
	var pixels := PackedInt32Array()
	var brightness: int = STRIP_MAX_LEVEL


## What attachInterrupt() set up for one pin.
class PinInterrupt:
	extends RefCounted
	var pin_id: String = ""
	## Index of the function to call.
	var function: int = 0
	## One of the ON_* values.
	var mode: int = ON_CHANGE
	## Level of the pin when it was last looked at. An edge is a difference to it.
	var was_high: bool = false
	## True from an edge until the function runs.
	var is_pending: bool = false
	## The function does not run again before the clock reaches this time.
	var next_us: int = 0


## A UART port (Serial1 or SoftwareSerial) managed by this runtime.
class UartPort:
	extends RefCounted
	var port_id: String = ""
	var rx_pin: String = ""
	var tx_pin: String = ""
	var baud_rate: int = 0
	var rx_buf := PackedByteArray()


## A LedControl (MAX7219) object of the sketch using software SPI on any 3 GPIO pins.
class LedControlState:
	extends RefCounted
	var din_pin: String = ""
	var clk_pin: String = ""
	var cs_pin: String = ""
	var num_devices: int = 1
	## Per-device 8-byte row buffer (row 0..7, bit 7 = col 0 .. bit 0 = col 7).
	var device_rows: Array[PackedByteArray] = []


## A TM1637Display object of the sketch using proprietary 2-wire CLK/DIO (non-I2C).
class Tm1637State:
	extends RefCounted
	var clk_pin: String = ""
	var dio_pin: String = ""
	var brightness: int = 7
	var display_on: bool = true
	var segments := PackedByteArray([0, 0, 0, 0])


## A LiquidCrystal_I2C object of the sketch routed over Wire / BusManager I2C.
class LcdI2cState:
	extends RefCounted
	var address: int = Lcd16x2Behavior.DEFAULT_I2C_ADDRESS
	var cols: int = Lcd16x2Behavior.COLS
	var rows: int = Lcd16x2Behavior.ROWS
	var cursor_col: int = 0
	var cursor_row: int = 0
	var backlight_on: bool = false
	var display_on: bool = true


## An Adafruit_ST7735 / TFT object of the sketch routed over SPI / BusManager.
class TftState:
	extends RefCounted
	var cs_pin: String = ""
	var dc_pin: String = ""
	var rst_pin: String = ""
	var mosi_pin: String = ""
	var sck_pin: String = ""
	var use_sw_spi: bool = false
	var is_tft_alias: bool = false
	var rotation: int = 0
	var cursor_x: int = 0
	var cursor_y: int = 0
	var text_size: int = 1
	var text_fg: int = 0xFFFF
	var text_bg: int = -1
	var text_wrap: bool = true
	var stroke_enabled: bool = true
	var stroke_color: int = 0xFFFF
	var fill_enabled: bool = false
	var fill_color: int = 0x0000


## A Keypad.h object bound to real CircuitTopology matrix pins via BusManager.
class KeypadState:
	extends RefCounted
	const STATE_IDLE: int = 0
	const STATE_PRESSED: int = 1
	const STATE_HOLD: int = 2
	const STATE_RELEASED: int = 3
	var keymap: Array = []
	var rows: int = 0
	var cols: int = 0
	var row_pins := PackedStringArray()
	var col_pins := PackedStringArray()
	var debounce_ms: int = 10
	var hold_ms: int = 500
	var state: int = STATE_IDLE
	var active_key: int = 0
	var last_scan_ms: int = -1000
	var press_start_ms: int = 0


## A DHT.h object bound to real CircuitSimulator DHT22 readings via BusManager.
class DhtState:
	extends RefCounted
	var pin_id: String = ""
	var sensor_type: int = 22


## An MPU6050.h object routed over real Wire / BusManager I2C transactions.
class Mpu6050State:
	extends RefCounted
	var address: int = Mpu6050Behavior.ADDR_LOW


## A Stepper.h object with non-blocking yielding step() execution and 2-pin / 4-pin waveforms.
class StepperState:
	extends RefCounted
	var steps_per_rev: int = 2048
	var pins := PackedStringArray()
	var step_number: int = 0
	var step_delay_us: int = 2929
	var last_step_us: int = 0
	var has_stepped: bool = false


## Set when a pin mode, output level, PWM duty, servo angle, tone or the OLED picture changes, and by a
## reset.
## The reader clears it.
var state_dirty: bool = false
## The tab with the error, the 1-based line in that tab, and what is wrong. The line is 0 without an error.
var error_tab: String = McuPreprocessor.MAIN_TAB
var error_line: int = 0
var error_message: String = ""

## Set when a sketch has changed `eeprom`. The reader clears it.
var eeprom_dirty: bool = false
## Address -> value of every EEPROM byte that is not EEPROM_EMPTY. Whoever owns the board can put its own dictionary here:
## it is changed in place and outlives reset() and the sketch.
var eeprom: Dictionary = {}
## Optional electrical bus layer attached by McuSimulation (null in standalone runtime tests).
var bus_manager: BusManager = null
var board_id: String = ""
## Offset added to _clock_us to obtain simulated time in microseconds for bus timestamps.
var bus_time_offset_us: int = 0
var bus_start_us: int = 0
## Deterministic sub-frame hook attached by McuSimulation to notify CircuitSimulator of settled MCU pin transitions.
var stepper_pin_hook := Callable()
var _pins_changed_for_stepper: bool = false

var _pins: McuPinMap
var _board_name: String = ""
var _eeprom_bytes: int = 0
## Numbers of the pins that can do PWM as in ComponentData.get_pwm_pins(), and their pin IDs as a set. Empty: all can.
var _pwm_numbers: Array = []
var _pwm_pins: Dictionary = {}
## See get_memory().
var _memory: Dictionary = {}
## Hints that take_warnings() has not handed over yet, and what they were about, so that each one comes once.
var _warnings: PackedStringArray = []
var _warned: Dictionary = {}
var _logic_voltage: float = ComponentData.DEFAULT_LOGIC_V
var _adc_max: int = ComponentData.DEFAULT_ADC_MAX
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
## "servo_deg" while the pin sends servo pulses and "tone_hz" while it plays a tone.
var _pin_states: Dictionary = {}
## Component pin ID -> { "start_us", "high_us" } of the pins with servo pulses or a tone, see get_pulse_timing().
var _pulse_timing: Dictionary = {}
## See take_distance_reads().
var _distance_reads: Array[Dictionary] = []
## The one pin that plays a tone, or "", and the clock time at which it stops by itself, or -1.
var _tone_pin: String = ""
var _tone_end_us: int = -1
## Component pin ID -> voltage put on the pin from outside. Missing pins float.
var _input_voltages: Dictionary = {}
## Component pin ID -> temperature of the DS18B20 on that pin. Pins without one are missing.
var _temperatures_c: Dictionary = {}
## Trigger pin ID -> { echo pin ID -> distance } of the HC-SR04 sensors on the board.
var _distances_cm: Dictionary = {}
var _serial_lines: PackedStringArray = []
var _serial_pending: String = ""
## Bytes that the sketch can still read.
var _serial_input := PackedByteArray()
## Interrupt number -> PinInterrupt.
var _interrupts: Dictionary = {}
## False between noInterrupts() and interrupts(). Edges are kept then, one for each pin.
var _interrupts_enabled: bool = true
var _in_interrupt: bool = false
## Where the program goes on after the interrupt function, and at which time.
var _main_ip: int = 0
var _main_wake_us: int = 0
## Pins whose mode changed since the last step(), as a set. See settle_inputs().
var _settling_pins: Dictionary = {}
var _oled_lines: PackedStringArray = []
var _oled_cursor: int = 0
var _oled_used: bool = false
## Pixels the sketch has drawn, one byte each. They become visible with oled.display().
var _oled_buffer := Image.create_empty(OLED_SIZE.x, OLED_SIZE.y, false, Image.FORMAT_L8)
## Pixels (0 or 255, row by row) and text of the last oled.display(). No pixels means text mode: the
## display then shows _oled_lines.
var _oled_frame := PackedByteArray()
var _oled_frame_lines: PackedStringArray = []
var _oled_inverted: bool = false
var _servos: Array[ServoState] = []
var _strips: Array[StripState] = []
## Pin ID -> 0xRRGGBB of every LED, from the last show() since take_pixel_frames().
var _pixel_frames: Dictionary = {}
## The Adafruit_SSD1306 object of the sketch draws on _oled_buffer too. This is what it remembers.
var _display_ready: bool = false
var _text_size: int = 1
var _text_color: int = 1
## Color behind the text, or -1 for none.
var _text_background: int = -1
## Top left pixel of the next character.
var _text_cursor := Vector2i.ZERO
var _random := RandomNumberGenerator.new()

# Bus state: Wire (I2C), SPI, UART (Serial0 baud, Serial1, SoftwareSerial)
var _wire_active: bool = false
var _wire_sda_pin: String = ""
var _wire_scl_pin: String = ""
var _wire_clock_hz: int = BusManager.DEFAULT_I2C_CLOCK_HZ
var _wire_slave_addr: int = -1
var _wire_tx_addr: int = -1
var _wire_tx_buf := PackedByteArray()
var _wire_rx_buf := PackedByteArray()
var _wire_rx_pos: int = 0
var _wire_on_receive_fn: int = -1
var _wire_on_request_fn: int = -1
var _wire_in_request: bool = false
var _wire_slave_tx_buf := PackedByteArray()

var _spi_active: bool = false
var _spi_mosi_pin: String = ""
var _spi_miso_pin: String = ""
var _spi_sck_pin: String = ""
var _spi_ss_pin: String = ""
var _spi_clock_hz: int = BusManager.DEFAULT_SPI_CLOCK_HZ
var _spi_bit_order: int = 1
var _spi_mode: int = 0

var _serial_baud: int = 0
var _serial1_port := UartPort.new()
var _soft_serials: Array[UartPort] = []
var _led_controls: Array[LedControlState] = []
var _tm1637s: Array[Tm1637State] = []
var _lcd_i2cs: Array[LcdI2cState] = []
var _tfts: Array[TftState] = []
var _keypads: Array[KeypadState] = []
var _dhts: Array[DhtState] = []
var _mpu6050s: Array[Mpu6050State] = []
var _steppers: Array[StepperState] = []
var _active_stepper: StepperState = null
var _stepper_steps_left: int = 0
var _stepper_dir: int = 1


# ---------------------------------------------------------------------------
# Control
# ---------------------------------------------------------------------------
## Compiles a sketch and resets the board. Returns false with get_error() set when it cannot run.
## `local_files` are the other files of the sketch, name -> text, see McuPreprocessor.process().
func load_sketch(code: String, board: ComponentData, local_files: Dictionary = {}) -> bool:
	_pins = McuPinMap.new(board)
	_logic_voltage = board.get_logic_v()
	_adc_max = board.get_adc_max()
	_board_name = board.name
	_eeprom_bytes = board.get_eeprom_bytes()
	_pwm_numbers = board.get_pwm_pins()
	_pwm_pins.clear()
	for number: int in _pwm_numbers:
		_pwm_pins[_pins.find_by_value(number)] = true
	_warnings.clear()
	_warned.clear()
	_memory = {}
	_input_voltages.clear()
	_temperatures_c.clear()
	_distances_cm.clear()
	var compiler := McuCompiler.new()
	_program = compiler.compile(code, _pins, local_files)
	if _program != null:
		_memory = McuMemory.measure(_program, board)
	var overflow: String = McuMemory.get_overflow_text(_memory, _board_name)
	if not overflow.is_empty():
		_program = null
	reset()
	if not overflow.is_empty():
		error_message = overflow
		# No tab: the whole sketch is too big, and no line is to blame
		error_tab = ""
		_error = tr("[ERROR] %s") % overflow
	elif _program == null:
		_set_error(compiler.error_message, compiler.error_tab, compiler.error_line)
	return _program != null


## What the sketch takes of the Flash and SRAM of its board, see McuMemory.measure(). Also there when it does not fit,
## and {} when it does not compile or the board does not say how much it has.
func get_memory() -> Dictionary:
	return _memory


## Hints about the sketch since the last call, each one only once until the sketch is loaded again.
func take_warnings() -> PackedStringArray:
	var warnings: PackedStringArray = _warnings
	_warnings = PackedStringArray()
	return warnings


## Restarts the loaded sketch at 0 ms, like the board's reset button. Input voltages, sensor
## readings and the EEPROM stay.
func reset() -> void:
	_error = ""
	error_tab = McuPreprocessor.MAIN_TAB
	error_line = 0
	error_message = ""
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
	_pulse_timing.clear()
	_distance_reads.clear()
	_tone_pin = ""
	_tone_end_us = -1
	_serial_lines.clear()
	_serial_pending = ""
	_serial_input.clear()
	_interrupts.clear()
	_interrupts_enabled = true
	_in_interrupt = false
	_settling_pins.clear()
	_oled_lines.clear()
	_oled_lines.resize(OLED_LINE_COUNT)
	_oled_cursor = 0
	_oled_used = false
	_oled_buffer.fill(Color.BLACK)
	_oled_frame = PackedByteArray()
	_oled_frame_lines = PackedStringArray()
	_oled_inverted = false
	_servos.clear()
	_strips.clear()
	_pixel_frames.clear()
	_reset_display()
	_reset_buses()
	_random.seed = RANDOM_SEED
	_pins_changed_for_stepper = false
	state_dirty = true


## Moves the virtual clock forward and runs everything that is due by then. The work grows with
## delta_sec. With a `deadline_usec` (Time.get_ticks_usec()) it stops there, between two statements;
## is_suspended() is then true and the next call, step(0.0) for example, goes on where it stopped.
func step(delta_sec: float, deadline_usec: int = 0) -> void:
	if not is_running():
		return
	_target_us += roundi(maxf(delta_sec, 0.0) * US_PER_SEC)
	_deadline_usec = deadline_usec
	var is_resuming: bool = _suspended
	_suspended = false
	if not is_resuming:
		_settling_pins.clear()
	for interrupt: PinInterrupt in _interrupts.values():
		_watch_level(interrupt)
	while is_running():
		if not is_resuming or (_active_stepper != null and not _in_interrupt):
			var interrupt: PinInterrupt = _find_due_interrupt()
			var next_us: int = _wake_us if interrupt == null else maxi(interrupt.next_us, _clock_us)
			if next_us > _target_us:
				break
			_clock_us = next_us
			_end_tone_in_time()
			if interrupt != null:
				_enter_interrupt(interrupt)
		is_resuming = false
		if _active_stepper != null and not _in_interrupt:
			_advance_active_stepper()
			if _active_stepper != null:
				if _deadline_usec > 0 and Time.get_ticks_usec() >= _deadline_usec:
					_suspended = true
					return
				continue
		_execute()
		if _suspended:
			return
	if is_running():
		_clock_us = _target_us
		_end_tone_in_time()
	_flush_stepper_pin_hook()


## True while the last step() ran out of time before it was done.
func is_suspended() -> bool:
	return _suspended


## True while a sketch is loaded and has not failed.
func is_running() -> bool:
	return _program != null and _error.is_empty()


func has_error() -> bool:
	return not _error.is_empty()


## "[ERROR] Line N: ...", with the name of the tab in front of the line unless it is the main one, or "".
func get_error() -> String:
	return _error


func get_millis() -> int:
	@warning_ignore("integer_division")
	return _clock_us / US_PER_MS


func get_micros() -> int:
	return _clock_us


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
## A pin that sends servo pulses also has "servo_deg", 0-180, and one that plays a tone "tone_hz".
## The board only drives the pin in MODE_OUTPUT.
func get_pin_state(pin_id: String) -> Dictionary:
	return _pin_states.get(
		pin_id, {"mode": MODE_UNSET, "value": 0, "pwm": -1}
	).duplicate()


## Component pin ID -> state, for every pin the sketch has configured or written.
func get_pin_states() -> Dictionary:
	return _pin_states.duplicate(true)


## What instruments need to draw the pulses of a pin, beyond its state: component pin ID -> { "start_us": clock time of the first
## pulse, "high_us": length of a servo pulse, or 0.0 for a tone }. Pins with PWM are not in it: their timers run since the reset.
func get_pulse_timing() -> Dictionary:
	return _pulse_timing.duplicate(true)


## Every hcsr04.readCm() since the last call: { "time_us", "trig", "echo": pin ID, "cm" }. The sketch gets its result at once and
## in no time. This tells instruments which pulses there would have been on the wires.
func take_distance_reads() -> Array[Dictionary]:
	var reads: Array[Dictionary] = _distance_reads
	_distance_reads = []
	return reads


## What show() of the strips has sent since the last call: pin ID -> 0xRRGGBB of every LED. Only the latest one per pin counts.
func take_pixel_frames() -> Dictionary:
	var frames: Dictionary = _pixel_frames
	_pixel_frames = {}
	return frames


## Part of the time a pin is HIGH while it sends servo pulses for this angle.
static func get_servo_duty(angle_deg: int) -> float:
	return lerpf(
		SERVO_MIN_PULSE_US, SERVO_MAX_PULSE_US, float(angle_deg) / SERVO_MAX_ANGLE_DEG
	) / SERVO_PERIOD_US


## Length of the pulse that turns an SG90 to this angle, see SG90_MIN_PULSE_US.
static func get_sg90_pulse_us(angle_deg: int) -> float:
	return lerpf(SG90_MIN_PULSE_US, SG90_MAX_PULSE_US, float(angle_deg) / SERVO_MAX_ANGLE_DEG)


## Complete serial lines since the last call.
func take_serial_lines() -> PackedStringArray:
	var lines: PackedStringArray = _serial_lines
	_serial_lines = PackedStringArray()
	return lines


## Serial.print() output that has no line end yet.
func get_serial_pending() -> String:
	return _serial_pending


## Text for the sketch to read with Serial.read() and the like. It waits there until the sketch reads it, also
## before Serial.begin(). Returns false when some of it did not fit.
func send_serial(text: String) -> bool:
	var bytes: PackedByteArray = text.to_utf8_buffer()
	var room: int = MAX_SERIAL_INPUT - _serial_input.size()
	var fits: bool = bytes.size() <= room
	if not fits:
		# Not in the middle of a character
		while room > 0 and _continues_character(bytes[room]):
			room -= 1
		bytes = bytes.slice(0, room)
	_serial_input.append_array(bytes)
	return fits


## Call it when the circuit was solved with the pins the sketch has just set up. Their new level, HIGH from a
## pull-up for example, is where their interrupts start from, and no edge.
func settle_inputs() -> void:
	for interrupt: PinInterrupt in _interrupts.values():
		if _settling_pins.has(interrupt.pin_id):
			interrupt.was_high = _is_high(interrupt.pin_id)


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
## Stops the sketch and keeps the first error. Output already printed is not lost. The pins keep their level,
## but a tone ends, because the clock that would end it stands still.
func _fail(message: String, line: int) -> void:
	if has_error():
		return
	if not _tone_pin.is_empty():
		_stop_tone(_tone_pin)
	_set_error(message, _program.source_map.get_tab(line), _program.source_map.get_line(line))
	if not _serial_pending.is_empty():
		_end_serial_line()


func _set_error(message: String, tab: String, line: int) -> void:
	error_message = message
	error_tab = tab
	error_line = line
	if tab == McuPreprocessor.MAIN_TAB:
		_error = tr("[ERROR] Line %d: %s") % [line, message]
	else:
		_error = tr("[ERROR] %s, Line %d: %s") % [tab, line, message]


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
					tr("Stopped after %d steps without a delay(): endless loop?") % MAX_STEPS_PER_TICK,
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
				_flush_stepper_pin_hook()
				_steps = 0
				return
		elif op == Op.CALL:
			_call(arg, _program.lines[at])
		elif op == Op.RETURN:
			_return(_program.lines[at])
		elif op == Op.LOAD_ELEMENT:
			var index: int = _pop_index(at)
			_stack[-1] = _stack[-1][index] if index >= 0 else 0
		elif op == Op.STORE_ELEMENT:
			var value: Variant = _convert(_stack.pop_back(), _program.args2[at], _program.lines[at])
			var index: int = _pop_index(at)
			if index >= 0:
				_stack[-1][index] = value
			_stack[-1] = value
		elif op == Op.DUP_PAIR:
			_stack.append(_stack[-2])
			_stack.append(_stack[-2])
		elif op == Op.PRE_INCREMENT or op == Op.POST_INCREMENT:
			var index: int = _pop_index(at)
			if index >= 0:
				var array: Array = _stack[-1]
				var old: Variant = array[index]
				var line: int = _program.lines[at]
				array[index] = _convert(_binary(Bin.ADD, old, arg, line), _program.args2[at], line)
				_stack[-1] = old if op == Op.POST_INCREMENT else array[index]
		elif op == Op.SWITCH:
			var value: int = _convert(_stack.pop_back(), Type.INT, _program.lines[at])
			_ip = _program.switches[arg].get(value, _program.args2[at])
		elif op == Op.BIT_NOT:
			_stack[-1] = ~(_convert(_stack[-1], Type.INT, _program.lines[at]) as int)
		elif op == Op.TEXT:
			_stack[-1 - arg] = _chars_to_text(_stack[-1 - arg], _program.lines[at])
		elif op == Op.MAKE_ARRAY:
			_stack.append(_make_array(_program.layouts[arg], _program.lines[at]))
		elif op == Op.PASS_BEGIN:
			_steps = 0
			_pass_start_us = _clock_us
		elif op == Op.PASS_END:
			_flush_stepper_pin_hook()
			# A pass that took no time counts as 1 ms, so loop() cannot spin forever in one step
			if _clock_us == _pass_start_us:
				_wake_us = _clock_us + US_PER_MS
			return
		elif op == Op.ISR_END:
			_in_interrupt = false
			_ip = _main_ip
			_wake_us = _main_wake_us
			_steps = 0
			return
		if not _error.is_empty():
			return


func _call(index: int, line: int) -> void:
	var function: McuCompiler.Function = _program.functions[index]
	@warning_ignore("integer_division")
	if _frames.size() / 3 >= MAX_CALL_DEPTH:
		_fail(tr("Too many nested calls of %s()") % function.name, line)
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
			_fail(tr("%s() ended without returning a value") % function.name, line)
			return
		_stack[-1] = _convert(_stack[-1], function.type, line)
	_locals.resize(_base)
	_ip = _frames[top]
	_base = _frames[top + 1]
	_frames.resize(top)


# ---------------------------------------------------------------------------
# Interrupts
# ---------------------------------------------------------------------------
## Call it whenever the level of the pin may have changed.
func _watch_level(interrupt: PinInterrupt) -> void:
	var is_high: bool = _is_high(interrupt.pin_id)
	if is_high == interrupt.was_high:
		return
	interrupt.was_high = is_high
	if interrupt.mode == ON_CHANGE or interrupt.mode == (ON_RISING if is_high else ON_FALLING):
		interrupt.is_pending = true


## The interrupt whose function runs next, if that is not after the program goes on. With several at the same
## time, the one with the lowest number comes first, as on the Arduino boards.
func _find_due_interrupt() -> PinInterrupt:
	if _interrupts.is_empty() or not _interrupts_enabled or _in_interrupt:
		return null
	var numbers: Array = _interrupts.keys()
	numbers.sort()
	var due: PinInterrupt = null
	for number: int in numbers:
		var interrupt: PinInterrupt = _interrupts[number]
		var is_wanted: bool = interrupt.is_pending or (interrupt.mode == ON_LOW and not interrupt.was_high)
		if not is_wanted or interrupt.next_us > _wake_us:
			continue
		if due == null or maxi(interrupt.next_us, _clock_us) < maxi(due.next_us, _clock_us):
			due = interrupt
	return due


## Calls the function from the place where the program waits. Its return leads to Program.isr_exit, and from
## there back to that place.
func _enter_interrupt(interrupt: PinInterrupt) -> void:
	interrupt.is_pending = false
	interrupt.next_us = _clock_us + INTERRUPT_INTERVAL_US
	_in_interrupt = true
	_main_ip = _ip
	_main_wake_us = _wake_us
	_wake_us = _clock_us
	_steps = 0
	_ip = _program.isr_exit
	_call(interrupt.function, _program.lines[_program.functions[interrupt.function].entry])


func _attach_interrupt(values: Array, line: int) -> void:
	var number: int = _convert(values[0], Type.INT, line)
	var mode: int = _convert(values[2], Type.INT, line)
	var pin_id: String = _pins.find_by_interrupt(number)
	if has_error():
		return
	if pin_id.is_empty():
		_fail(_pins.describe_unknown_interrupt(number), line)
	elif mode < ON_LOW or mode > ON_RISING:
		_fail(tr("The mode of attachInterrupt() must be RISING, FALLING, CHANGE or LOW, not %d") % mode, line)
	else:
		var interrupt := PinInterrupt.new()
		interrupt.pin_id = pin_id
		interrupt.function = values[1]
		interrupt.mode = mode
		interrupt.was_high = _is_high(pin_id)
		interrupt.next_us = _clock_us
		_interrupts[number] = interrupt


# ---------------------------------------------------------------------------
# Arrays: lists of values, or lists of rows, that all variables and parameters share
# ---------------------------------------------------------------------------
## Takes the index off the stack, with the array below it. Returns -1 with an error when the array has no
## such element.
func _pop_index(at: int) -> int:
	var index: Variant = _stack.pop_back()
	if not index is int:
		index = _convert(index, Type.INT, _program.lines[at])
		if not _error.is_empty():
			return -1
	var length: int = (_stack[-1] as Array).size()
	if index >= 0 and index < length:
		return index
	_fail(
		tr("Index %d is outside of the array '%s': use 0 to %d")
		% [index, _program.array_names.get(at, ""), length - 1],
		_program.lines[at]
	)
	return -1


## Replaces the given values on the stack by a new array. Missing ones are 0, as in C.
func _make_array(layout: McuCompiler.ArrayLayout, line: int) -> Array:
	var length: int = 1
	for size: int in layout.shape:
		length *= size
	var values: Array = []
	values.resize(length)
	values.fill(McuCompiler.DEFAULTS[layout.type])
	var first: int = _stack.size() - layout.positions.size()
	for i: int in range(layout.positions.size()):
		values[layout.positions[i]] = _convert(_stack[first + i], layout.type, line)
	_stack.resize(first)
	if layout.shape.size() == 1:
		return values
	var rows: Array = []
	for start: int in range(0, length, layout.shape[1]):
		rows.append(values.slice(start, start + layout.shape[1]))
	return rows


## A char as text, or an array of chars up to its first 0.
func _chars_to_text(value: Variant, line: int) -> String:
	var text: String = ""
	for code: int in value if value is Array else [_convert(value, Type.INT, line)]:
		if code == 0:
			break
		text += String.chr(code & 0xFF)
	return text


# ---------------------------------------------------------------------------
# Values: int, float, bool, String, or null for the result of a void function
# ---------------------------------------------------------------------------
func _convert(value: Variant, type: Type, line: int) -> Variant:
	if type == Type.STRING and value != null:
		return _to_text(value)
	if value == null or value is String:
		_fail(
			tr("A number is needed here, not text") if value is String
			else tr("A number is needed here, not a void function"),
			line
		)
		return 0
	match type:
		Type.INT:
			return int(value)
		Type.FLOAT:
			return float(value)
		Type.BOOL:
			return value if value is bool else value != 0
		Type.BYTE, Type.CHAR:
			return McuCompiler.wrap_to_8_bits(int(value), type)
		Type.UINT16, Type.INT16, Type.UINT32, Type.INT32:
			return McuCompiler.wrap_to_size(int(value), type)
		Type.ARRAY, Type.SERVO, Type.DISPLAY, Type.STRIP, Type.SOFT_SERIAL, Type.LED_MATRIX, Type.TM1637, Type.LCD_I2C, Type.TFT, Type.KEYPAD, Type.DHT, Type.MPU6050, Type.STEPPER:
			return value
	return 0


## Text as Serial.print() shows it.
static func _to_text(value: Variant) -> String:
	if value is bool:
		return "1" if value else "0"
	if value is float:
		return "nan" if is_nan(value) else "%.2f" % value
	return str(value)


func _is_true(value: Variant, line: int) -> bool:
	return _convert(value, Type.BOOL, line)


func _binary(op: Bin, left: Variant, right: Variant, line: int) -> Variant:
	if left == null or right == null:
		_fail(tr("A void function has no value"), line)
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
	if op >= Bin.BIT_AND:
		return _bitwise(op, left, right, line)
	if left is float or right is float:
		if op == Bin.MOD:
			_fail(tr("% needs whole numbers"), line)
			return 0
		return float(left) / float(right)
	if right == 0:
		_fail(tr("Division by zero"), line)
		return 0
	@warning_ignore("integer_division")
	return left / right if op == Bin.DIV else left % right


## The compiler has made sure that both sides are whole numbers.
func _bitwise(op: Bin, left: int, right: int, line: int) -> int:
	if op == Bin.BIT_AND:
		return left & right
	if op == Bin.BIT_OR:
		return left | right
	if op == Bin.BIT_XOR:
		return left ^ right
	if right < 0 or right > McuCompiler.MAX_SHIFT:
		_fail(tr("Cannot shift by %d bits: use 0 to %d") % [right, McuCompiler.MAX_SHIFT], line)
		return 0
	if op == Bin.SHIFT_LEFT:
		return McuCompiler.shift_left(left, right)
	return McuCompiler.shift_right(left, right)


func _text_binary(op: Bin, left: Variant, right: Variant, line: int) -> Variant:
	if op == Bin.ADD:
		var joined: String = _to_text(left) + _to_text(right)
		if joined.length() > MAX_TEXT_LENGTH:
			_fail(tr("Text is longer than %d characters") % MAX_TEXT_LENGTH, line)
			return ""
		return joined
	if op in [Bin.SUB, Bin.MUL, Bin.DIV, Bin.MOD]:
		_fail(tr("Text can only be joined with +"), line)
		return 0
	if not (left is String and right is String):
		_fail(tr("Cannot compare text with a number"), line)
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
		Native.MICROS:
			return get_micros()
		Native.DELAY:
			var ms: int = _convert(values[0], Type.INT, line)
			if ms < 0:
				_fail(tr("delay() needs 0 ms or more, not %d") % ms, line)
			elif _in_interrupt and ms > 0:
				_fail(tr("delay() cannot wait inside a function that an interrupt has called"), line)
			else:
				_wake_us = _clock_us + mini(ms, MAX_DELAY_MS) * US_PER_MS
		Native.MAP:
			return _map(values, line)
		Native.SERIAL_BEGIN:
			_serial_begin(_convert(values[0], Type.INT, line))
		Native.SERIAL_PRINT:
			var text: String = _printable(values[0], line)
			_print_serial(text)
			_uart0_transmit(text.to_utf8_buffer())
		Native.SERIAL_PRINTLN:
			var text: String = (_printable(values[0], line) + "\n") if not values.is_empty() else "\n"
			_print_serial(text)
			_uart0_transmit(text.to_utf8_buffer())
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
				_fail(tr("OLED line %d does not exist: use 0 to %d") % [index, OLED_LINE_COUNT - 1], line)
			elif not has_error():
				_set_oled_line(index, text.replace("\n", " "))
				_oled_cursor = index + 1
		Native.OLED_PRINTLN:
			var text: String = _printable(values[0], line)
			if not has_error():
				for part: String in text.split("\n"):
					_print_oled_line(part)
		Native.OLED_DISPLAY:
			_show_oled_buffer()
		Native.MIN, Native.MAX:
			return _pick_smaller_or_larger(native == Native.MIN, values, line)
		Native.CONSTRAIN:
			return _constrain(values, line)
		Native.ABS:
			var number: Variant = values[0]
			return absf(number) if number is float else absi(_convert(number, Type.INT, line))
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
			var distance_cm: float = float(echoes.get(echo_id, HCSR04_NO_ECHO_CM))
			if not has_error():
				if _distance_reads.size() >= MAX_DISTANCE_READS:
					_distance_reads.pop_front()
				_distance_reads.append({ "time_us": _clock_us, "trig": trig_id, "echo": echo_id, "cm": distance_cm })
			return distance_cm
		Native.DIGITAL_PIN_TO_INTERRUPT:
			return _get_interrupt_number(values[0], line)
		Native.ATTACH_INTERRUPT:
			_attach_interrupt(values, line)
		Native.DETACH_INTERRUPT:
			_interrupts.erase(_convert(values[0], Type.INT, line))
		Native.INTERRUPTS:
			_interrupts_enabled = true
		Native.NO_INTERRUPTS:
			_interrupts_enabled = false
		Native.EEPROM_READ, Native.EEPROM_WRITE, Native.EEPROM_UPDATE:
			return _use_eeprom(native, values, line)
		Native.EEPROM_LENGTH:
			return _eeprom_bytes
		Native.EEPROM_BEGIN, Native.EEPROM_COMMIT:
			return _eeprom_bytes > 0
		_:
			if native >= Native.WIRE_BEGIN_TRANSMISSION:
				return _call_bus_native(native, values, line)
			if native >= Native.SERIAL_AVAILABLE:
				if native >= Native.STRIP_NEW:
					return _call_strip_native(native, values, line)
				return _read_serial(native, values, line)
			if native >= Native.DISPLAY_NEW:
				return _call_display_native(native, values, line)
			if native >= Native.WIRE_BEGIN:
				return _call_servo_native(native, values, line)
			return _call_pin_native(native, values, line)
	return null


func _call_pin_native(native: Native, values: Array, line: int) -> Variant:
	var pin_id: String = _find_pin(values[0], line, native == Native.ANALOG_READ)
	var value: int = _convert(values[1], Type.INT, line) if values.size() > 1 else 0
	if has_error():
		return 0
	match native:
		Native.PIN_MODE:
			if not value in [MODE_INPUT, MODE_OUTPUT, MODE_INPUT_PULLUP]:
				_fail(tr("Pin mode must be INPUT, OUTPUT or INPUT_PULLUP, not %d") % value, line)
			elif get_pin_state(pin_id)["mode"] != value:
				_set_pin(pin_id, {"mode": value, "pwm": -1})
		Native.DIGITAL_WRITE:
			_set_pin(pin_id, {"value": int(value != 0), "pwm": -1})
		Native.ANALOG_WRITE:
			# Like the Arduino cores, analogWrite() makes the pin an output by itself
			var duty: int = clampi(value, 0, PWM_MAX)
			var can_pwm: bool = _pwm_pins.is_empty() or _pwm_pins.has(pin_id)
			if not can_pwm:
				_warn("pwm " + pin_id, tr("analogWrite() on %s: this pin of %s has no PWM and only turns fully on or off. PWM pins: %s") % [
					pin_id, _board_name, ", ".join(_pwm_numbers.map(str)),
				])
			_set_pin(pin_id, {
				"mode": MODE_OUTPUT, "value": int(duty >= PWM_HIGH_FROM), "pwm": duty if can_pwm else -1,
			})
		Native.SERVO_WRITE:
			var angle_deg: int = clampi(value, 0, SERVO_MAX_ANGLE_DEG)
			_send_servo_pulses(pin_id, angle_deg, get_sg90_pulse_us(angle_deg))
		Native.TONE:
			_start_tone(pin_id, value, _convert(values[2], Type.INT, line) if values.size() > 2 else 0)
		Native.NO_TONE:
			_stop_tone(pin_id)
		Native.DIGITAL_READ:
			return int(_is_high(pin_id))
		Native.ANALOG_READ:
			return roundi(_read_pin(pin_id) * _adc_max)
		Native.DS18B20_READ_TEMP_C:
			return float(_temperatures_c.get(pin_id, DS18B20_DISCONNECTED_C))
	return null


## Takes the pin over by itself, so no pinMode() is needed.
## An address that the EEPROM does not have reads as empty, and writing to it does nothing.
func _use_eeprom(native: Native, values: Array, line: int) -> int:
	var address: int = _convert(values[0], Type.INT, line)
	var value: int = _convert(values[1], Type.INT, line) & 0xFF if values.size() > 1 else 0
	if has_error():
		return 0
	if address < 0 or address >= _eeprom_bytes:
		if _eeprom_bytes == 0:
			_warn("eeprom", tr("%s has no EEPROM: nothing is stored") % _board_name)
		else:
			_warn("eeprom", tr("EEPROM address %d does not exist: %s has 0 to %d") % [address, _board_name, _eeprom_bytes - 1])
		return EEPROM_EMPTY
	var stored: int = eeprom.get(address, EEPROM_EMPTY)
	if native == Native.EEPROM_READ:
		return stored
	if stored != value:
		if value == EEPROM_EMPTY:
			eeprom.erase(address)
		else:
			eeprom[address] = value
		eeprom_dirty = true
	return 0


func _warn(topic: String, text: String) -> void:
	if not _warned.has(topic):
		_warned[topic] = true
		_warnings.append(tr("[WARNING] %s") % text)


func _send_servo_pulses(pin_id: String, angle_deg: int, pulse_us: float) -> void:
	var old: Dictionary = _pulse_timing.get(pin_id, {})
	_set_pin(pin_id, {"mode": MODE_OUTPUT, "value": 0, "pwm": -1, "servo_deg": angle_deg})
	if has_error():
		return
	# The train goes on through a new angle. Only its pulses get another length
	var goes_on: bool = float(old.get("high_us", 0.0)) > 0.0
	_pulse_timing[pin_id] = { "start_us": old["start_us"] if goes_on else _clock_us, "high_us": pulse_us }
	if not goes_on or old["high_us"] != pulse_us:
		state_dirty = true


## Wire.h and the objects of Servo.h, whose number is the first value.
func _call_servo_native(native: Native, values: Array, line: int) -> Variant:
	if native == Native.WIRE_BEGIN:
		_wire_begin(values, line)
		return null
	if native == Native.WIRE_SET_CLOCK:
		_wire_clock_hz = maxi(_convert(values[0], Type.INT, line), 1000)
		return null
	var number: int = values[0]
	if native == Native.SERVO_NEW:
		if number >= _servos.size():
			_servos.resize(number + 1)
		_servos[number] = ServoState.new()
		return number
	var servo: ServoState = _servos[number]
	match native:
		Native.SERVO_ATTACH:
			_attach_servo(servo, values, line)
			return number
		Native.SERVO_SET_ANGLE:
			var angle_deg: int = clampi(_convert(values[1], Type.INT, line), 0, SERVO_MAX_ANGLE_DEG)
			_turn_servo(servo, angle_deg, _get_servo_pulse_us(servo, angle_deg))
		Native.SERVO_SET_PULSE:
			var pulse_us: int = _convert(values[1], Type.INT, line)
			var fraction: float = inverse_lerp(servo.min_us, servo.max_us, pulse_us)
			_turn_servo(
				servo, roundi(clampf(fraction, 0.0, 1.0) * SERVO_MAX_ANGLE_DEG), clampf(pulse_us, servo.min_us, servo.max_us)
			)
		Native.SERVO_READ:
			return servo.angle_deg
		Native.SERVO_ATTACHED:
			return not servo.pin_id.is_empty()
		Native.SERVO_DETACH:
			_detach_servo(servo)
	return null


## The limits of the pulse are taken as those of the real servo, so 0 to 180 degrees always is the full turn.
func _attach_servo(servo: ServoState, values: Array, line: int) -> void:
	var pin_id: String = _find_pin(values[1], line)
	var min_us: int = _convert(values[2], Type.INT, line) if values.size() > 2 else int(SERVO_MIN_PULSE_US)
	var max_us: int = _convert(values[3], Type.INT, line) if values.size() > 3 else int(SERVO_MAX_PULSE_US)
	if min_us >= max_us:
		_fail(tr("attach() needs a shortest pulse below the longest one, not %d and %d") % [min_us, max_us], line)
	if has_error():
		return
	if servo.pin_id != pin_id:
		_detach_servo(servo)
	servo.pin_id = pin_id
	servo.min_us = min_us
	servo.max_us = max_us
	servo.has_limits = values.size() > 2
	_turn_servo(servo, servo.angle_deg, _get_servo_pulse_us(servo, servo.angle_deg))


static func _get_servo_pulse_us(servo: ServoState, angle_deg: int) -> float:
	return (
		lerpf(servo.min_us, servo.max_us, float(angle_deg) / SERVO_MAX_ANGLE_DEG) if servo.has_limits
		else get_sg90_pulse_us(angle_deg)
	)


## Without a pin, the angle is kept for attach().
func _turn_servo(servo: ServoState, angle_deg: int, pulse_us: float) -> void:
	servo.angle_deg = angle_deg
	servo.pulse_us = pulse_us
	if not servo.pin_id.is_empty() and not has_error():
		_send_servo_pulses(servo.pin_id, servo.angle_deg, servo.pulse_us)


## Lets go of the pin, unless the sketch uses it for something else by now.
func _detach_servo(servo: ServoState) -> void:
	if get_pin_state(servo.pin_id).has("servo_deg"):
		_set_pin(servo.pin_id, {"mode": MODE_INPUT, "value": 0, "pwm": -1})
	servo.pin_id = ""


## The objects of Adafruit_NeoPixel.h, whose number is the first value.
func _call_strip_native(native: Native, values: Array, line: int) -> Variant:
	var number: int = values[0]
	var v := PackedInt64Array()
	for i: int in range(1, values.size()):
		# The pin may be a text, see _find_pin()
		v.append(0 if native == Native.STRIP_NEW and i == 2 else _convert(values[i], Type.INT, line))
	if has_error():
		return 0
	if native == Native.STRIP_COLOR:
		return _pack_color(v[0], v[1], v[2])
	if native == Native.STRIP_COLOR_HSV:
		return get_hsv_color(v[0], v[1] if v.size() > 1 else STRIP_MAX_LEVEL, v[2] if v.size() > 2 else STRIP_MAX_LEVEL)
	if native == Native.STRIP_NEW:
		var added := StripState.new()
		added.pixels.resize(v[0])
		added.pin_id = _find_pin(values[2], line)
		if v.size() > 2 and v[2] & ~int(McuCompiler.CONSTANTS["NEO_KHZ400"]) != McuCompiler.CONSTANTS["NEO_GRB"]:
			_warn("strip type", tr("A WS2812B expects NEO_GRB: with another type the colors of the real LEDs are mixed up"))
		if number >= _strips.size():
			_strips.resize(number + 1)
		_strips[number] = added
		return number
	var strip: StripState = _strips[number]
	match native:
		Native.STRIP_BEGIN:
			_set_pin(strip.pin_id, {"mode": MODE_OUTPUT, "value": 0, "pwm": -1})
		Native.STRIP_SHOW:
			_show_strip(strip)
		Native.STRIP_CLEAR:
			strip.pixels.fill(0)
		Native.STRIP_BRIGHTNESS:
			strip.brightness = v[0] & 0xFF
		Native.STRIP_SET_PIXEL:
			# The library ignores LEDs that do not exist
			var at: int = v[0] & 0xFFFF
			if at < strip.pixels.size():
				strip.pixels[at] = v[1] & 0xFFFFFF if v.size() == 2 else _pack_color(v[1], v[2], v[3])
		Native.STRIP_FILL:
			var first: int = v[1] & 0xFFFF if v.size() > 1 else 0
			var count: int = v[2] & 0xFFFF if v.size() > 2 else 0
			# No count means up to the end
			var end: int = mini(first + count, strip.pixels.size()) if count > 0 else strip.pixels.size()
			for i: int in range(first, end):
				strip.pixels[i] = v[0] & 0xFFFFFF if not v.is_empty() else 0
		Native.STRIP_LENGTH:
			return strip.pixels.size()
	return null


static func _pack_color(red: int, green: int, blue: int) -> int:
	return (red & 0xFF) << 16 | (green & 0xFF) << 8 | (blue & 0xFF)


## ColorHSV() of the library: `hue` goes once around the rainbow in 65536 steps, the other two are 0 to 255.
static func get_hsv_color(hue: int, saturation: int, value: int) -> int:
	const RAMP: int = 255
	const TURN: int = RAMP * 6
	var at: int = ((hue & 0xFFFF) * TURN + 0x8000) >> 16
	var rgb := PackedInt32Array()
	# Each channel rises for one ramp, is full for two, falls for one and is off for two. This is how far each one is ahead
	for ahead: int in [RAMP * 2, 0, RAMP * 4]:
		var turned: int = (at + ahead) % TURN
		var level: int = clampi(mini(turned, RAMP * 4 - turned), 0, RAMP)
		var pale: int = ((level * (1 + (saturation & 0xFF))) >> 8) + RAMP - (saturation & 0xFF)
		rgb.append((pale * (1 + (value & 0xFF))) >> 8)
	return _pack_color(rgb[0], rgb[1], rgb[2])


## Sends the colors down the data line, scaled as the library does it.
func _show_strip(strip: StripState) -> void:
	if int(get_pin_state(strip.pin_id)["mode"]) != MODE_OUTPUT:
		_warn("strip " + strip.pin_id, tr("show() sends nothing on %s: call begin() in setup() first") % strip.pin_id)
		return
	var frame: PackedInt32Array = strip.pixels.duplicate()
	if strip.brightness < STRIP_MAX_LEVEL:
		var scale: int = strip.brightness + 1
		for i: int in range(frame.size()):
			frame[i] = _pack_color(
				((frame[i] >> 16) * scale) >> 8, (((frame[i] >> 8) & 0xFF) * scale) >> 8, ((frame[i] & 0xFF) * scale) >> 8
			)
	_pixel_frames[strip.pin_id] = frame


## Accepts a pin number, a named pin (both ints) or a pin ID as text.
func _find_pin(pin: Variant, line: int, is_analog: bool = false) -> String:
	if pin is String:
		var named: String = _pins.find_by_name(pin)
		if named.is_empty():
			_fail(_pins.describe_unknown("\"%s\"" % pin if pin.is_empty() else pin), line)
		return named
	var value: int = _convert(pin, Type.INT, line)
	var id: String = _pins.find_analog_by_value(value) if is_analog else _pins.find_by_value(value)
	if id.is_empty():
		_fail(_pins.describe_unknown(str(value)), line)
	return id


## Unlike other functions with a pin, it accepts any number: -1 tells the sketch that there is no interrupt.
func _get_interrupt_number(pin: Variant, line: int) -> int:
	var pin_id: String = (
		_pins.find_by_name(pin) if pin is String else _pins.find_by_value(_convert(pin, Type.INT, line))
	)
	return McuPinMap.NO_INTERRUPT if pin_id.is_empty() else _pins.get_interrupt(pin_id)


## Like on an Arduino, only one pin plays at a time: while it does, tone() on another pin does nothing.
## Without a duration, the tone goes on until noTone() or another change of the pin.
func _start_tone(pin_id: String, frequency_hz: int, duration_ms: int) -> void:
	if has_error() or not _tone_pin in ["", pin_id]:
		return
	if frequency_hz <= 0:
		_stop_tone(pin_id)
		return
	var tone_hz: int = clampi(frequency_hz, TONE_MIN_HZ, TONE_MAX_HZ)
	var old: Dictionary = _pulse_timing.get(pin_id, {})
	var goes_on: bool = get_pin_state(pin_id).get("tone_hz") == tone_hz
	# Takes the pin over by itself, so no pinMode() is needed
	_set_pin(pin_id, {
		"mode": MODE_OUTPUT, "value": 0, "pwm": -1,
		"tone_hz": tone_hz,
	})
	_pulse_timing[pin_id] = old if goes_on else { "start_us": _clock_us, "high_us": 0.0 }
	_tone_pin = pin_id
	_tone_end_us = _clock_us + mini(duration_ms, MAX_DELAY_MS) * US_PER_MS if duration_ms > 0 else -1


## Leaves the pin LOW. Does nothing when it plays no tone.
func _stop_tone(pin_id: String) -> void:
	if _tone_pin == pin_id:
		_set_pin(pin_id, {"mode": MODE_OUTPUT, "value": 0, "pwm": -1})


func _end_tone_in_time() -> void:
	if _tone_end_us >= 0 and _clock_us >= _tone_end_us:
		_stop_tone(_tone_pin)


## Every change of a pin also ends its servo pulses or tone, unless it is a new angle or frequency.
func _set_pin(pin_id: String, changes: Dictionary) -> void:
	if pin_id == _tone_pin:
		_tone_pin = ""
		_tone_end_us = -1
	var state: Dictionary = get_pin_state(pin_id)
	state.erase("servo_deg")
	state.erase("tone_hz")
	_pulse_timing.erase(pin_id)
	state.merge(changes, true)
	var old_state: Dictionary = get_pin_state(pin_id)
	if state != old_state:
		state_dirty = true
		_pins_changed_for_stepper = true
	_pin_states[pin_id] = state
	var is_new_mode: bool = state["mode"] != old_state["mode"]
	if is_new_mode:
		_settling_pins[pin_id] = true
	for interrupt: PinInterrupt in _interrupts.values():
		if interrupt.pin_id == pin_id:
			if is_new_mode:
				interrupt.was_high = _is_high(pin_id)
			else:
				_watch_level(interrupt)


func _flush_stepper_pin_hook(pulse_len_sec: float = 0.0) -> void:
	if not _pins_changed_for_stepper:
		return
	_pins_changed_for_stepper = false
	if stepper_pin_hook.is_valid():
		if pulse_len_sec > 0.0:
			stepper_pin_hook.call(board_id, _pin_states, _get_bus_time_sec(), pulse_len_sec)
		else:
			stepper_pin_hook.call(board_id, _pin_states, float(bus_start_us + _clock_us) / US_PER_SEC)


## Pin voltage as a fraction of the logic voltage, 0.0 to 1.0.
func _read_pin(pin_id: String) -> float:
	var state: Dictionary = get_pin_state(pin_id)
	if state["mode"] == MODE_OUTPUT:
		return float(state["value"])
	if _input_voltages.has(pin_id):
		return clampf(float(_input_voltages[pin_id]) / _logic_voltage, 0.0, 1.0)
	return 1.0 if state["mode"] == MODE_INPUT_PULLUP else 0.0


func _is_high(pin_id: String) -> bool:
	return _read_pin(pin_id) >= 0.5


## Arduino's integer map(): the result is truncated and not limited to the output range.
func _map(values: Array, line: int) -> int:
	var v: Array[int] = []
	for value: Variant in values:
		v.append(_convert(value, Type.INT, line))
	if v[2] == v[1]:
		_fail(tr("map() needs two different input limits"), line)
		return 0
	var scaled: Variant = _binary(Bin.DIV, (v[0] - v[1]) * (v[4] - v[3]), v[2] - v[1], line)
	return int(scaled) + v[3]


func _printable(value: Variant, line: int) -> String:
	if value == null:
		_fail(tr("A void function has no value to print"), line)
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


## The functions that read what was sent to the board. They never wait for more: what is there counts, as after
## the timeout of a real board.
func _read_serial(native: Native, values: Array, line: int) -> Variant:
	match native:
		Native.SERIAL_AVAILABLE:
			return _serial_input.size()
		Native.SERIAL_PEEK:
			return _serial_input[0] if not _serial_input.is_empty() else NO_BYTE
		Native.SERIAL_READ:
			return _take_serial(1)[0] if not _serial_input.is_empty() else NO_BYTE
		Native.SERIAL_READ_STRING:
			return _bytes_to_text(_take_serial(_serial_input.size()))
		Native.SERIAL_READ_STRING_UNTIL:
			# The terminator is taken from the buffer too, but does not belong to the text
			var end: int = _serial_input.find((_convert(values[0], Type.INT, line) as int) & 0xFF)
			var bytes: PackedByteArray = _take_serial(end if end >= 0 else _serial_input.size())
			_take_serial(1)
			return _bytes_to_text(bytes)
	return _parse_serial_number(native == Native.SERIAL_PARSE_FLOAT)


## Removes up to `count` bytes from the front of the buffer and returns them.
func _take_serial(count: int) -> PackedByteArray:
	var bytes: PackedByteArray = _serial_input.slice(0, count)
	_serial_input = _serial_input.slice(count)
	return bytes


## Skips all in front of the first digit, minus or, for a fraction, point. Reads as far as the number goes, and
## returns 0 when there is none, like the Arduino library.
func _parse_serial_number(is_float: bool) -> Variant:
	var at: int = 0
	var count: int = _serial_input.size()
	while at < count and not _is_number_part(_serial_input[at], is_float, true):
		at += 1
	var is_negative: bool = false
	var has_point: bool = false
	var number: int = 0
	var fraction: float = 0.0
	var scale: float = 1.0
	var is_first: bool = true
	while at < count and _is_number_part(_serial_input[at], is_float and not has_point, is_first):
		var code: int = _serial_input[at]
		if code == MINUS:
			is_negative = true
		elif code == POINT:
			has_point = true
		elif is_float:
			scale *= 0.1 if has_point else 1.0
			fraction = fraction + (code - DIGIT_0) * scale if has_point else fraction * 10.0 + code - DIGIT_0
		else:
			# A long has 32 bits
			number = wrapi(number * 10 + code - DIGIT_0, -0x80000000, 0x80000000)
		is_first = false
		at += 1
	_take_serial(at)
	if is_float:
		return -fraction if is_negative else fraction
	return -number if is_negative else number


static func _is_number_part(code: int, allows_point: bool, allows_minus: bool) -> bool:
	return (
		(code >= DIGIT_0 and code < DIGIT_0 + 10) or (allows_point and code == POINT)
		or (allows_minus and code == MINUS)
	)


## True for the second and later bytes of a character in UTF-8.
static func _continues_character(byte: int) -> bool:
	return byte & 0xC0 == 0x80


## The buffer holds whole characters, but a sketch can have read or cut off a part of one. That part is left out.
static func _bytes_to_text(bytes: PackedByteArray) -> String:
	var first: int = 0
	while first < bytes.size() and _continues_character(bytes[first]):
		first += 1
	var end: int = bytes.size()
	var last: int = end - 1
	while last > first and _continues_character(bytes[last]):
		last -= 1
	if last >= first and bytes[last] >= 0xC0:
		var length: int = 2 if bytes[last] < 0xE0 else (3 if bytes[last] < 0xF0 else 4)
		if end - last < length:
			end = last
	return bytes.slice(first, end).get_string_from_utf8() if end > first else ""


## The first use replaces whatever the display showed before, even with blank lines.
func _use_oled() -> void:
	if not _oled_used:
		_oled_used = true
		state_dirty = true


func _show_oled_buffer() -> void:
	_use_oled()
	var frame: PackedByteArray = _oled_buffer.get_data()
	if _oled_inverted:
		frame = _invert_pixels(frame)
	if frame != _oled_frame or _oled_lines != _oled_frame_lines:
		_oled_frame = frame
		_oled_frame_lines = _oled_lines.duplicate()
		state_dirty = true
	if bus_manager != null and not board_id.is_empty():
		var sda_pin: String = _wire_sda_pin
		var scl_pin: String = _wire_scl_pin
		if sda_pin.is_empty() or scl_pin.is_empty():
			var defaults: Dictionary = _pins.get_default_i2c_pins() if _pins != null else {}
			sda_pin = String(defaults.get("sda", ""))
			scl_pin = String(defaults.get("scl", ""))
		if not sda_pin.is_empty() and not scl_pin.is_empty():
			# Represent the SSD1306 display flush on the I2C bus (control byte 0x40 + sample payload)
			bus_manager.emit_i2c_display_frame(
				board_id, sda_pin, scl_pin, OledBehavior.DEFAULT_I2C_ADDRESS,
				PackedByteArray([0x40, 0xAF]), _wire_clock_hz, _get_bus_time_sec()
			)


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


## Compares like the C++ macro, and gives a fraction when one of the values is.
func _constrain(values: Array, line: int) -> Variant:
	var type: Type = Type.INT
	for value: Variant in values:
		if value is float:
			type = Type.FLOAT
	var number: Variant = _convert(values[0], type, line)
	var low: Variant = _convert(values[1], type, line)
	var high: Variant = _convert(values[2], type, line)
	if number < low:
		return low
	return high if number > high else number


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
	_draw_shape(native, v, Color.BLACK if v[-1] == 0 else Color.WHITE)


func _draw_shape(native: Native, v: PackedInt64Array, color: Color) -> void:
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


# ---------------------------------------------------------------------------
# Adafruit_SSD1306. It draws on the same hidden buffer as the oled functions, and display() shows it.
# ---------------------------------------------------------------------------
func _reset_display() -> void:
	_display_ready = false
	_text_size = 1
	_text_color = 1
	_text_background = -1
	_text_cursor = Vector2i.ZERO


## The first value is the number of the object, which is always 0.
func _call_display_native(native: Native, values: Array, line: int) -> Variant:
	if native == Native.DISPLAY_PRINT or native == Native.DISPLAY_PRINTLN:
		var text: String = _printable(values[1], line) if values.size() > 1 else ""
		if _need_display(line):
			_print_on_display(text + ("\n" if native == Native.DISPLAY_PRINTLN else ""))
		return null
	var v := PackedInt64Array()
	for value: Variant in values:
		v.append(_convert(value, Type.INT, line))
	if has_error():
		return 0
	match native:
		Native.DISPLAY_NEW:
			if v[0] != OLED_SIZE.x or v[1] != OLED_SIZE.y:
				_fail(tr("The display has %d x %d pixels, not %d x %d") % [
					OLED_SIZE.x, OLED_SIZE.y, v[0], v[1],
				], line)
			_reset_display()
			return 0
		Native.DISPLAY_BEGIN:
			_display_ready = true
			_use_oled()
			_oled_buffer.fill(Color.BLACK)
			return true
		Native.DISPLAY_TEXT_SIZE:
			_text_size = clampi(v[1], 1, DISPLAY_MAX_TEXT_SIZE)
		Native.DISPLAY_TEXT_COLOR:
			_text_color = v[1]
			# As in the library, the same color twice means no background
			_text_background = v[2] if v.size() > 2 and v[2] != v[1] else -1
		Native.DISPLAY_CURSOR:
			_text_cursor = Vector2i(_limit_coordinate(v[1]), _limit_coordinate(v[2]))
		Native.DISPLAY_WIDTH:
			return OLED_SIZE.x
		Native.DISPLAY_HEIGHT:
			return OLED_SIZE.y
		_:
			if _need_display(line):
				_change_display(native, v)
	return null


## False with an error before begin(): a real board has no memory for the picture until then.
func _need_display(line: int) -> bool:
	if not _display_ready:
		_fail(tr("The display is not ready: call its begin() function first"), line)
	return not has_error()


func _change_display(native: Native, v: PackedInt64Array) -> void:
	match native:
		Native.DISPLAY_CLEAR:
			_oled_buffer.fill(Color.BLACK)
		Native.DISPLAY_SHOW:
			_show_oled_buffer()
		Native.DISPLAY_INVERT:
			_set_display_inverted(v[1] != 0)
		Native.DISPLAY_DRAW:
			var shape: Native = v[1] as Native
			v = v.slice(2)
			for i: int in range(v.size()):
				v[i] = _limit_coordinate(v[i])
			_paint(v[-1], func(color: Color) -> void: _draw_shape(shape, v, color))


static func _limit_coordinate(value: int) -> int:
	return clampi(value, -OLED_MAX_COORDINATE, OLED_MAX_COORDINATE)


## The panel itself does this, so it is visible at once and stays for later pictures.
func _set_display_inverted(inverted: bool) -> void:
	if inverted == _oled_inverted:
		return
	_oled_inverted = inverted
	if _oled_frame.is_empty():
		_oled_frame.resize(OLED_SIZE.x * OLED_SIZE.y)
		_oled_frame_lines = _oled_lines.duplicate()
	_oled_frame = _invert_pixels(_oled_frame)
	state_dirty = true


## Calls `draw` with the color to use. For DISPLAY_INVERSE it draws on an empty picture first, so parts of a
## shape that overlap count once.
func _paint(color: int, draw: Callable) -> void:
	if color != DISPLAY_INVERSE:
		draw.call(Color.BLACK if color == 0 else Color.WHITE)
		return
	var picture: Image = _oled_buffer
	_oled_buffer = Image.create_empty(OLED_SIZE.x, OLED_SIZE.y, false, Image.FORMAT_L8)
	draw.call(Color.WHITE)
	_oled_buffer.set_data(
		OLED_SIZE.x, OLED_SIZE.y, false, Image.FORMAT_L8,
		_combine_pixels(picture.get_data(), _oled_buffer.get_data())
	)


static func _invert_pixels(pixels: PackedByteArray) -> PackedByteArray:
	var all := PackedByteArray()
	all.resize(pixels.size())
	all.fill(255)
	return _combine_pixels(pixels, all)


## Pixels that are lit in one of the two pictures but not in both. Works on 8 pixels at a time.
static func _combine_pixels(a: PackedByteArray, b: PackedByteArray) -> PackedByteArray:
	var words: PackedInt64Array = a.to_int64_array()
	var others: PackedInt64Array = b.to_int64_array()
	for i: int in range(words.size()):
		words[i] ^= others[i]
	return words.to_byte_array()


## Moves the cursor like the Adafruit library: a character that does not fit goes to the next row.
func _print_on_display(text: String) -> void:
	var cell: Vector2i = OledFont.CELL * _text_size
	# x, y and code of the characters that reach the display
	var visible: Array[Vector3i] = []
	for i: int in range(text.length()):
		var code: int = text.unicode_at(i)
		if code == 0x0D:
			continue
		if code == 0x0A or _text_cursor.x + cell.x > OLED_SIZE.x:
			_text_cursor = Vector2i(0, mini(_text_cursor.y + cell.y, OLED_MAX_COORDINATE))
		if code == 0x0A:
			continue
		if Rect2i(_text_cursor, cell).intersects(Rect2i(Vector2i.ZERO, OLED_SIZE)):
			visible.append(Vector3i(_text_cursor.x, _text_cursor.y, code))
		_text_cursor.x += cell.x
	if visible.is_empty():
		return
	if _text_background >= 0:
		_paint(_text_background, func(color: Color) -> void:
			for spot: Vector3i in visible:
				_fill_pixels(spot.x, spot.y, cell.x, cell.y, color))
	_paint(_text_color, func(color: Color) -> void:
		for spot: Vector3i in visible:
			_draw_character(spot, _text_size, color))


## Draws each column of the character as its vertical strokes.
func _draw_character(spot: Vector3i, size: int, color: Color) -> void:
	var columns: PackedByteArray = OledFont.get_columns(spot.z)
	for column: int in range(columns.size()):
		var bits: int = columns[column]
		var row: int = 0
		while bits > 0:
			var length: int = 0
			while bits & 1:
				length += 1
				bits >>= 1
			if length > 0:
				_fill_pixels(spot.x + column * size, spot.y + row * size, size, length * size, color)
			row += length + 1
			bits >>= 1


# ---------------------------------------------------------------------------
# Multi-Board Buses: I2C (Wire), SPI, and UART (Serial / Serial1 / SoftwareSerial)
# ---------------------------------------------------------------------------
func _reset_buses() -> void:
	if bus_manager != null and not board_id.is_empty():
		bus_manager.unregister_i2c_slave(board_id)
		bus_manager.unregister_uart_endpoint(board_id, "Serial")
		bus_manager.unregister_uart_endpoint(board_id, "Serial1")
		for port: UartPort in _soft_serials:
			if port != null:
				bus_manager.unregister_uart_endpoint(board_id, port.port_id)
	_wire_active = false
	_wire_sda_pin = ""
	_wire_scl_pin = ""
	_wire_clock_hz = BusManager.DEFAULT_I2C_CLOCK_HZ
	_wire_slave_addr = -1
	_wire_tx_addr = -1
	_wire_tx_buf = PackedByteArray()
	_wire_rx_buf = PackedByteArray()
	_wire_rx_pos = 0
	_wire_on_receive_fn = -1
	_wire_on_request_fn = -1
	_wire_in_request = false
	_wire_slave_tx_buf = PackedByteArray()
	_spi_active = false
	_spi_mosi_pin = ""
	_spi_miso_pin = ""
	_spi_sck_pin = ""
	_spi_ss_pin = ""
	_spi_clock_hz = BusManager.DEFAULT_SPI_CLOCK_HZ
	_spi_bit_order = 1
	_spi_mode = 0
	_serial_baud = 0
	_serial1_port = UartPort.new()
	_serial1_port.port_id = "Serial1"
	_soft_serials.clear()
	_led_controls.clear()
	_tm1637s.clear()
	_lcd_i2cs.clear()
	_tfts.clear()
	_keypads.clear()
	_dhts.clear()
	_mpu6050s.clear()
	_steppers.clear()
	_active_stepper = null
	_stepper_steps_left = 0
	_stepper_dir = 1


func _get_bus_time_sec() -> float:
	return float(maxi(_clock_us + bus_time_offset_us, bus_start_us)) / US_PER_SEC


## Runs a sketch callback (Wire.onReceive / Wire.onRequest) synchronously on this runtime by reusing
## the exact attachInterrupt() VM frame / Op.ISR_END mechanism.
func _invoke_callback(function_idx: int, args: Array) -> void:
	if not is_running() or function_idx < 0 or function_idx >= _program.functions.size():
		return
	if _in_interrupt:
		return
	var saved_ip: int = _ip
	var saved_wake_us: int = _wake_us
	var saved_steps: int = _steps
	var saved_main_ip: int = _main_ip
	var saved_main_wake_us: int = _main_wake_us
	var saved_deadline: int = _deadline_usec
	var saved_suspended: bool = _suspended
	var saved_stack_size: int = _stack.size()

	_in_interrupt = true
	_main_ip = saved_ip
	_main_wake_us = saved_wake_us
	_wake_us = _clock_us
	_steps = 0
	_deadline_usec = 0
	_suspended = false
	for arg: Variant in args:
		_stack.append(arg)
	_ip = _program.isr_exit
	_call(function_idx, _program.lines[_program.functions[function_idx].entry])
	if is_running():
		_execute()

	_in_interrupt = false
	_ip = saved_ip
	_wake_us = saved_wake_us
	_steps = saved_steps
	_main_ip = saved_main_ip
	_main_wake_us = saved_main_wake_us
	_deadline_usec = saved_deadline
	_suspended = saved_suspended
	if _stack.size() > saved_stack_size:
		_stack.resize(saved_stack_size)


## Called by BusManager when a master completes an I2C write to this slave board's address.
func dispatch_wire_receive(data: PackedByteArray) -> void:
	_wire_rx_buf = data.duplicate()
	_wire_rx_pos = 0
	if _wire_on_receive_fn >= 0 and is_running():
		_invoke_callback(_wire_on_receive_fn, [data.size()])


## Called by BusManager when a master issues Wire.requestFrom() to this slave board's address.
func dispatch_wire_request(quantity: int) -> PackedByteArray:
	_wire_slave_tx_buf = PackedByteArray()
	_wire_in_request = true
	if _wire_on_request_fn >= 0 and is_running():
		_invoke_callback(_wire_on_request_fn, [])
	_wire_in_request = false
	if quantity >= 0 and _wire_slave_tx_buf.size() > quantity:
		return _wire_slave_tx_buf.slice(0, quantity)
	return _wire_slave_tx_buf.duplicate()


func _wire_begin(values: Array, line: int) -> void:
	var defaults: Dictionary = _pins.get_default_i2c_pins() if _pins != null else {}
	var sda_pin: String = String(defaults.get("sda", ""))
	var scl_pin: String = String(defaults.get("scl", ""))
	var slave_addr: int = -1
	if values.size() == 1:
		slave_addr = _convert(values[0], Type.INT, line) & 0x7F
	elif values.size() >= 2:
		sda_pin = _find_pin(values[0], line)
		scl_pin = _find_pin(values[1], line)
		if values.size() >= 3:
			_wire_clock_hz = maxi(_convert(values[2], Type.INT, line), 1000)
	if has_error():
		return
	_wire_active = true
	_wire_sda_pin = sda_pin
	_wire_scl_pin = scl_pin
	_wire_slave_addr = slave_addr
	if bus_manager != null and not board_id.is_empty():
		if slave_addr >= 0:
			bus_manager.register_i2c_slave(board_id, slave_addr, sda_pin, scl_pin)
		else:
			bus_manager.unregister_i2c_slave(board_id)
			bus_manager.note_i2c_pins(board_id, sda_pin, scl_pin)


func _ensure_wire_pins() -> void:
	if _wire_sda_pin.is_empty() or _wire_scl_pin.is_empty():
		var defaults: Dictionary = _pins.get_default_i2c_pins() if _pins != null else {}
		if _wire_sda_pin.is_empty():
			_wire_sda_pin = String(defaults.get("sda", ""))
		if _wire_scl_pin.is_empty():
			_wire_scl_pin = String(defaults.get("scl", ""))


func _encode_write_bytes(values: Array, line: int) -> PackedByteArray:
	var out := PackedByteArray()
	if values.is_empty():
		return out
	if values.size() == 2 and values[0] is Array:
		var arr: Array = values[0]
		var length: int = clampi(_convert(values[1], Type.INT, line), 0, arr.size())
		for i: int in range(length):
			out.append(int(arr[i]) & 0xFF)
		return out
	if values[0] is String:
		var bytes: PackedByteArray = (values[0] as String).to_utf8_buffer()
		if values.size() == 2:
			var length: int = clampi(_convert(values[1], Type.INT, line), 0, bytes.size())
			return bytes.slice(0, length)
		return bytes
	out.append(_convert(values[0], Type.INT, line) & 0xFF)
	return out


func _call_bus_native(native: Native, values: Array, line: int) -> Variant:
	if native <= Native.WIRE_END:
		return _call_wire_native(native, values, line)
	if native <= Native.SPI_SETTINGS:
		return _call_spi_native(native, values, line)
	if native <= Native.SERIAL_END:
		return _call_serial_extra_native(native, values, line)
	if native <= Native.SERIAL1_PARSE_FLOAT:
		return _call_serial1_native(native, values, line)
	if native <= Native.SOFT_SERIAL_LISTEN:
		return _call_soft_serial_native(native, values, line)
	if native <= Native.MATRIX_SCAN_LIMIT:
		return _call_led_control_native(native, values, line)
	if native <= Native.TM1637_ENCODE_DIGIT:
		return _call_tm1637_native(native, values, line)
	if native <= Native.LCD_NO_DISPLAY:
		return _call_lcd_i2c_native(native, values, line)
	if native <= Native.TFT_POINT_ALIAS:
		return _call_tft_native(native, values, line)
	if native == Native.ISNAN:
		var v: Variant = values[0]
		if v is float:
			return is_nan(v)
		_convert(v, Type.FLOAT, line)
		return false
	if native <= Native.STRING_FORMAT:
		return _call_string_native(native, values, line)
	if native <= Native.KEYPAD_SET_HOLD_TIME:
		return _call_keypad_native(native, values, line)
	if native <= Native.DHT_HEAT_INDEX:
		return _call_dht_native(native, values, line)
	if native <= Native.MPU_SET_GYRO_RANGE:
		return _call_mpu6050_native(native, values, line)
	return _call_stepper_native(native, values, line)


func _call_wire_native(native: Native, values: Array, line: int) -> Variant:
	match native:
		Native.WIRE_END:
			_wire_active = false
			_wire_slave_addr = -1
			if bus_manager != null and not board_id.is_empty():
				bus_manager.unregister_i2c_slave(board_id)
		Native.WIRE_BEGIN_TRANSMISSION:
			_ensure_wire_pins()
			_wire_tx_addr = _convert(values[0], Type.INT, line) & 0x7F
			_wire_tx_buf = PackedByteArray()
		Native.WIRE_WRITE:
			var bytes: PackedByteArray = _encode_write_bytes(values, line)
			if has_error():
				return 0
			if _wire_in_request:
				_wire_slave_tx_buf.append_array(bytes)
			else:
				_wire_tx_buf.append_array(bytes)
			return bytes.size()
		Native.WIRE_END_TRANSMISSION:
			var send_stop: bool = true if values.is_empty() else _is_true(values[0], line)
			if has_error():
				return BusManager.I2C_NACK_ADDR
			_ensure_wire_pins()
			var addr: int = _wire_tx_addr
			var payload: PackedByteArray = _wire_tx_buf
			_wire_tx_addr = -1
			_wire_tx_buf = PackedByteArray()
			if addr < 0 or bus_manager == null or board_id.is_empty():
				return BusManager.I2C_NACK_ADDR
			return bus_manager.i2c_write(
				board_id, _wire_sda_pin, _wire_scl_pin, addr, payload, send_stop, _wire_clock_hz, _get_bus_time_sec()
			)
		Native.WIRE_REQUEST_FROM:
			var addr: int = _convert(values[0], Type.INT, line) & 0x7F
			var qty: int = clampi(_convert(values[1], Type.INT, line), 0, 256)
			var send_stop: bool = true if values.size() < 3 else _is_true(values[2], line)
			if has_error():
				return 0
			_ensure_wire_pins()
			_wire_rx_buf = PackedByteArray()
			_wire_rx_pos = 0
			if bus_manager == null or board_id.is_empty() or qty <= 0:
				return 0
			_wire_rx_buf = bus_manager.i2c_read(
				board_id, _wire_sda_pin, _wire_scl_pin, addr, qty, send_stop, _wire_clock_hz, _get_bus_time_sec()
			)
			return _wire_rx_buf.size()
		Native.WIRE_AVAILABLE:
			return maxi(_wire_rx_buf.size() - _wire_rx_pos, 0)
		Native.WIRE_READ:
			if _wire_rx_pos >= _wire_rx_buf.size():
				return NO_BYTE
			var b: int = _wire_rx_buf[_wire_rx_pos]
			_wire_rx_pos += 1
			return b
		Native.WIRE_PEEK:
			return _wire_rx_buf[_wire_rx_pos] if _wire_rx_pos < _wire_rx_buf.size() else NO_BYTE
		Native.WIRE_ON_RECEIVE:
			_wire_on_receive_fn = int(values[0])
		Native.WIRE_ON_REQUEST:
			_wire_on_request_fn = int(values[0])
	return null


func _call_spi_native(native: Native, values: Array, line: int) -> Variant:
	match native:
		Native.SPI_SETTINGS:
			var clock_hz: int = _convert(values[0], Type.INT, line) if values.size() >= 1 else BusManager.DEFAULT_SPI_CLOCK_HZ
			var bit_order: int = _convert(values[1], Type.INT, line) if values.size() >= 2 else 1
			var mode: int = _convert(values[2], Type.INT, line) if values.size() >= 3 else 0
			if has_error():
				return 0
			return ((maxi(clock_hz, 1000) & 0xFFFFFFFF) << 8) | ((bit_order & 1) << 4) | (mode & 3) | 0x80
		Native.SPI_BEGIN:
			var defaults: Dictionary = _pins.get_default_spi_pins() if _pins != null else {}
			var mosi_pin: String = String(defaults.get("mosi", ""))
			var miso_pin: String = String(defaults.get("miso", ""))
			var sck_pin: String = String(defaults.get("sck", ""))
			var ss_pin: String = String(defaults.get("ss", ""))
			if values.size() >= 3:
				sck_pin = _find_pin(values[0], line)
				miso_pin = _find_pin(values[1], line)
				mosi_pin = _find_pin(values[2], line)
				if values.size() >= 4:
					ss_pin = _find_pin(values[3], line)
			elif values.size() > 0:
				_fail(tr("SPI.begin() takes 0, 3 or 4 arguments, not %d") % values.size(), line)
			if has_error():
				return null
			_spi_active = true
			_spi_mosi_pin = mosi_pin
			_spi_miso_pin = miso_pin
			_spi_sck_pin = sck_pin
			_spi_ss_pin = ss_pin
			if bus_manager != null and not board_id.is_empty():
				bus_manager.note_spi_pins(board_id, mosi_pin, miso_pin, sck_pin, ss_pin)
		Native.SPI_END:
			_spi_active = false
		Native.SPI_BEGIN_TRANSACTION:
			if values.size() == 1:
				var packed: int = _convert(values[0], Type.INT, line)
				if not has_error() and (packed & 0x80) != 0:
					_spi_clock_hz = maxi((packed >> 8) & 0xFFFFFFFF, 1000)
					_spi_bit_order = (packed >> 4) & 1
					_spi_mode = packed & 3
			elif values.size() == 3:
				_spi_clock_hz = maxi(_convert(values[0], Type.INT, line), 1000)
				_spi_bit_order = _convert(values[1], Type.INT, line) & 1
				_spi_mode = _convert(values[2], Type.INT, line) & 3
		Native.SPI_END_TRANSACTION:
			pass
		Native.SPI_SET_BIT_ORDER:
			_spi_bit_order = _convert(values[0], Type.INT, line) & 1
		Native.SPI_SET_DATA_MODE:
			_spi_mode = _convert(values[0], Type.INT, line) & 3
		Native.SPI_SET_CLOCK_DIVIDER:
			var div: int = maxi(_convert(values[0], Type.INT, line), 2)
			@warning_ignore("integer_division")
			_spi_clock_hz = maxi(16000000 / div, 1000)
		Native.SPI_TRANSFER:
			var tx: int = _convert(values[0], Type.INT, line) & 0xFF
			if has_error():
				return 0xFF
			if not _spi_active:
				_ensure_spi_pins()
			if bus_manager == null or board_id.is_empty():
				return 0xFF
			return bus_manager.spi_transfer(
				board_id, _spi_mosi_pin, _spi_miso_pin, _spi_sck_pin, _spi_ss_pin,
				tx, _spi_clock_hz, _spi_mode, _spi_bit_order, _get_bus_time_sec()
			)
		Native.SPI_TRANSFER16:
			var val16: int = _convert(values[0], Type.INT, line) & 0xFFFF
			if has_error():
				return 0xFFFF
			if not _spi_active:
				_ensure_spi_pins()
			if bus_manager == null or board_id.is_empty():
				return 0xFFFF
			var first_tx: int = (val16 >> 8) & 0xFF if _spi_bit_order != 0 else (val16 & 0xFF)
			var second_tx: int = (val16 & 0xFF) if _spi_bit_order != 0 else ((val16 >> 8) & 0xFF)
			var t_sec: float = _get_bus_time_sec()
			var r0: int = bus_manager.spi_transfer(
				board_id, _spi_mosi_pin, _spi_miso_pin, _spi_sck_pin, _spi_ss_pin,
				first_tx, _spi_clock_hz, _spi_mode, _spi_bit_order, t_sec
			)
			var r1: int = bus_manager.spi_transfer(
				board_id, _spi_mosi_pin, _spi_miso_pin, _spi_sck_pin, _spi_ss_pin,
				second_tx, _spi_clock_hz, _spi_mode, _spi_bit_order, t_sec
			)
			return ((r0 << 8) | r1) if _spi_bit_order != 0 else ((r1 << 8) | r0)
	return null


func _ensure_spi_pins() -> void:
	if _spi_mosi_pin.is_empty() and _pins != null:
		var defaults: Dictionary = _pins.get_default_spi_pins()
		_spi_mosi_pin = String(defaults.get("mosi", ""))
		_spi_miso_pin = String(defaults.get("miso", ""))
		_spi_sck_pin = String(defaults.get("sck", ""))
		_spi_ss_pin = String(defaults.get("ss", ""))


func _serial_begin(baud: int) -> void:
	_serial_baud = maxi(baud, 0)
	if bus_manager == null or board_id.is_empty() or _pins == null or _serial_baud <= 0:
		return
	var pins: Dictionary = _pins.get_default_uart_pins(0)
	if pins.is_empty():
		return
	bus_manager.register_uart_endpoint(
		board_id, "Serial", String(pins["rx"]), String(pins["tx"]), _serial_baud,
		_on_uart0_receive, _on_uart_baud_mismatch.bind("Serial")
	)


func _on_uart0_receive(bytes: PackedByteArray) -> void:
	_serial_input = _append_uart_bytes(_serial_input, bytes)


func _on_uart_baud_mismatch(tx_baud: int, rx_baud: int, port_id: String) -> void:
	_warn(
		"uart_baud_" + port_id,
		tr("UART baud rate mismatch on %s: received at %d baud, expected %d baud") % [port_id, tx_baud, rx_baud]
	)


func _uart0_transmit(bytes: PackedByteArray) -> void:
	if bytes.is_empty() or _serial_baud <= 0 or bus_manager == null or board_id.is_empty() or _pins == null:
		return
	var pins: Dictionary = _pins.get_default_uart_pins(0)
	if pins.is_empty():
		return
	bus_manager.uart_transmit(board_id, "Serial", String(pins["tx"]), bytes, _serial_baud, _get_bus_time_sec())


func _call_serial_extra_native(native: Native, values: Array, line: int) -> Variant:
	if native == Native.SERIAL_END:
		_serial_baud = 0
		if bus_manager != null and not board_id.is_empty():
			bus_manager.unregister_uart_endpoint(board_id, "Serial")
		return null
	# Native.SERIAL_WRITE
	var bytes: PackedByteArray = _encode_write_bytes(values, line)
	if has_error():
		return 0
	var text: String = _bytes_to_text(bytes)
	if not text.is_empty():
		_print_serial(text)
	_uart0_transmit(bytes)
	return bytes.size()


func _call_serial1_native(native: Native, values: Array, line: int) -> Variant:
	if native == Native.SERIAL1_BEGIN:
		var baud: int = maxi(_convert(values[0], Type.INT, line), 0)
		var pins: Dictionary = _pins.get_default_uart_pins(1) if _pins != null else {}
		var rx_pin: String = String(pins.get("rx", ""))
		var tx_pin: String = String(pins.get("tx", ""))
		if values.size() >= 4:
			# Serial1.begin(baud, config, rxPin, txPin)
			_convert(values[1], Type.INT, line)
			rx_pin = _find_pin(values[2], line)
			tx_pin = _find_pin(values[3], line)
		elif values.size() == 2:
			_convert(values[1], Type.INT, line)
		if has_error():
			return null
		if rx_pin.is_empty() or tx_pin.is_empty():
			_fail(tr("%s has no Serial1: use SoftwareSerial.h instead") % _board_name, line)
			return null
		_serial1_port.port_id = "Serial1"
		_serial1_port.rx_pin = rx_pin
		_serial1_port.tx_pin = tx_pin
		_serial1_port.baud_rate = baud
		if bus_manager != null and not board_id.is_empty() and baud > 0:
			bus_manager.register_uart_endpoint(
				board_id, "Serial1", rx_pin, tx_pin, baud,
				func(bytes: PackedByteArray) -> void: _serial1_port.rx_buf = _append_uart_bytes(_serial1_port.rx_buf, bytes),
				_on_uart_baud_mismatch.bind("Serial1")
			)
		return null
	if native == Native.SERIAL1_END:
		_serial1_port.baud_rate = 0
		if bus_manager != null and not board_id.is_empty():
			bus_manager.unregister_uart_endpoint(board_id, "Serial1")
		return null
	return _call_uart_port_op(_serial1_port, native - Native.SERIAL1_PRINT, values, line)


func _call_soft_serial_native(native: Native, values: Array, line: int) -> Variant:
	var number: int = int(values[0])
	if native == Native.SOFT_SERIAL_NEW:
		var rx_pin: String = _find_pin(values[1], line)
		var tx_pin: String = _find_pin(values[2], line)
		if has_error():
			return number
		var port := UartPort.new()
		port.port_id = "SoftwareSerial_%d" % number
		port.rx_pin = rx_pin
		port.tx_pin = tx_pin
		if number >= _soft_serials.size():
			_soft_serials.resize(number + 1)
		_soft_serials[number] = port
		return number
	var port: UartPort = _soft_serials[number]
	var rest: Array = values.slice(1)
	if native == Native.SOFT_SERIAL_BEGIN:
		var baud: int = maxi(_convert(rest[0], Type.INT, line), 0)
		if has_error():
			return null
		port.baud_rate = baud
		if bus_manager != null and not board_id.is_empty() and baud > 0:
			bus_manager.register_uart_endpoint(
				board_id, port.port_id, port.rx_pin, port.tx_pin, baud,
				func(bytes: PackedByteArray) -> void: port.rx_buf = _append_uart_bytes(port.rx_buf, bytes),
				_on_uart_baud_mismatch.bind(port.port_id)
			)
		return null
	if native == Native.SOFT_SERIAL_END:
		port.baud_rate = 0
		if bus_manager != null and not board_id.is_empty():
			bus_manager.unregister_uart_endpoint(board_id, port.port_id)
		return null
	if native == Native.SOFT_SERIAL_LISTEN:
		return true
	return _call_uart_port_op(port, native - Native.SOFT_SERIAL_PRINT, rest, line)


## Shared print/println/write/available/read/peek/readString/readStringUntil/parseInt/parseFloat
## for Serial1 and SoftwareSerial. `op_offset` is 0..9 matching PRINT..PARSE_FLOAT.
func _call_uart_port_op(port: UartPort, op_offset: int, values: Array, line: int) -> Variant:
	match op_offset:
		0:  # PRINT
			var text: String = _printable(values[0], line)
			if not has_error():
				_uart_port_transmit(port, text.to_utf8_buffer())
		1:  # PRINTLN
			var text: String = (_printable(values[0], line) + "\n") if not values.is_empty() else "\n"
			if not has_error():
				_uart_port_transmit(port, text.to_utf8_buffer())
		2:  # WRITE
			var bytes: PackedByteArray = _encode_write_bytes(values, line)
			if has_error():
				return 0
			_uart_port_transmit(port, bytes)
			return bytes.size()
		3:  # AVAILABLE
			return port.rx_buf.size()
		4:  # READ
			if port.rx_buf.is_empty():
				return NO_BYTE
			var b: int = port.rx_buf[0]
			port.rx_buf = port.rx_buf.slice(1)
			return b
		5:  # PEEK
			return port.rx_buf[0] if not port.rx_buf.is_empty() else NO_BYTE
		6:  # READ_STRING
			var all: PackedByteArray = port.rx_buf
			port.rx_buf = PackedByteArray()
			return _bytes_to_text(all)
		7:  # READ_STRING_UNTIL
			var delim: int = (_convert(values[0], Type.INT, line) as int) & 0xFF
			var end: int = port.rx_buf.find(delim)
			var count: int = end if end >= 0 else port.rx_buf.size()
			var bytes: PackedByteArray = port.rx_buf.slice(0, count)
			port.rx_buf = port.rx_buf.slice(mini(count + (1 if end >= 0 else 0), port.rx_buf.size()))
			return _bytes_to_text(bytes)
		8, 9:  # PARSE_INT, PARSE_FLOAT
			return _parse_buffer_number(port, op_offset == 9)
	return null


func _uart_port_transmit(port: UartPort, bytes: PackedByteArray) -> void:
	if bytes.is_empty() or port.baud_rate <= 0 or bus_manager == null or board_id.is_empty() or port.tx_pin.is_empty():
		return
	bus_manager.uart_transmit(board_id, port.port_id, port.tx_pin, bytes, port.baud_rate, _get_bus_time_sec())


func _append_uart_bytes(target_buf: PackedByteArray, bytes: PackedByteArray) -> PackedByteArray:
	var out: PackedByteArray = target_buf
	var room: int = MAX_SERIAL_INPUT - out.size()
	if room <= 0:
		return out
	out.append_array(bytes.slice(0, room) if bytes.size() > room else bytes)
	return out


func _parse_buffer_number(port: UartPort, is_float: bool) -> Variant:
	var at: int = 0
	var count: int = port.rx_buf.size()
	while at < count and not _is_number_part(port.rx_buf[at], is_float, true):
		at += 1
	var is_negative: bool = false
	var has_point: bool = false
	var number: int = 0
	var fraction: float = 0.0
	var scale: float = 1.0
	var is_first: bool = true
	while at < count and _is_number_part(port.rx_buf[at], is_float and not has_point, is_first):
		var code: int = port.rx_buf[at]
		if code == MINUS:
			is_negative = true
		elif code == POINT:
			has_point = true
		elif is_float:
			scale *= 0.1 if has_point else 1.0
			fraction = fraction + (code - DIGIT_0) * scale if has_point else fraction * 10.0 + code - DIGIT_0
		else:
			number = wrapi(number * 10 + code - DIGIT_0, -0x80000000, 0x80000000)
		is_first = false
		at += 1
	port.rx_buf = port.rx_buf.slice(at)
	if is_float:
		return -fraction if is_negative else fraction
	return -number if is_negative else number


# ---------------------------------------------------------------------------
# LedControl.h (MAX7219 8x8 LED Matrix over 3-wire software SPI via BusManager)
# ---------------------------------------------------------------------------
func _call_led_control_native(native: Native, values: Array, line: int) -> Variant:
	var number: int = int(values[0])
	if native == Native.MATRIX_NEW:
		var din_pin: String = _find_pin(values[1], line)
		var clk_pin: String = _find_pin(values[2], line)
		var cs_pin: String = _find_pin(values[3], line)
		var num_dev: int = clampi(_convert(values[4], Type.INT, line), 1, 8) if values.size() >= 5 else 1
		if has_error():
			return number
		var lc := LedControlState.new()
		lc.din_pin = din_pin
		lc.clk_pin = clk_pin
		lc.cs_pin = cs_pin
		lc.num_devices = num_dev
		for _i: int in num_dev:
			lc.device_rows.append(PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0]))
		if number >= _led_controls.size():
			_led_controls.resize(number + 1)
		_led_controls[number] = lc
		_set_pin(din_pin, {"mode": MODE_OUTPUT, "value": 0, "pwm": -1})
		_set_pin(clk_pin, {"mode": MODE_OUTPUT, "value": 0, "pwm": -1})
		_set_pin(cs_pin, {"mode": MODE_OUTPUT, "value": 1, "pwm": -1})
		if bus_manager != null and not board_id.is_empty():
			bus_manager.note_spi_pins(board_id, din_pin, "", clk_pin, cs_pin)
		return number
	if number < 0 or number >= _led_controls.size() or _led_controls[number] == null:
		return null
	var lc: LedControlState = _led_controls[number]
	match native:
		Native.MATRIX_DEVICE_COUNT:
			return lc.num_devices
		Native.MATRIX_SHUTDOWN:
			var addr: int = _convert(values[1], Type.INT, line)
			var status: bool = _is_true(values[2], line)
			if not has_error() and addr >= 0 and addr < lc.num_devices:
				_led_control_transfer(lc, addr, LedMatrixBehavior.REG_SHUTDOWN, 0x00 if status else 0x01)
		Native.MATRIX_INTENSITY:
			var addr: int = _convert(values[1], Type.INT, line)
			var level: int = clampi(_convert(values[2], Type.INT, line), 0, LedMatrixBehavior.MAX_INTENSITY)
			if not has_error() and addr >= 0 and addr < lc.num_devices:
				_led_control_transfer(lc, addr, LedMatrixBehavior.REG_INTENSITY, level)
		Native.MATRIX_SCAN_LIMIT:
			var addr: int = _convert(values[1], Type.INT, line)
			var limit: int = clampi(_convert(values[2], Type.INT, line), 0, 7)
			if not has_error() and addr >= 0 and addr < lc.num_devices:
				_led_control_transfer(lc, addr, LedMatrixBehavior.REG_SCAN_LIMIT, limit)
		Native.MATRIX_CLEAR:
			var addr: int = _convert(values[1], Type.INT, line)
			if not has_error() and addr >= 0 and addr < lc.num_devices:
				lc.device_rows[addr].fill(0)
				for r: int in LedMatrixBehavior.GRID_SIZE:
					_led_control_transfer(lc, addr, LedMatrixBehavior.REG_DIGIT_0 + r, 0x00)
		Native.MATRIX_SET_LED:
			var addr: int = _convert(values[1], Type.INT, line)
			var row: int = _convert(values[2], Type.INT, line)
			var col: int = _convert(values[3], Type.INT, line)
			var on: bool = _is_true(values[4], line)
			if not has_error() and addr >= 0 and addr < lc.num_devices and row >= 0 and row < 8 and col >= 0 and col < 8:
				var mask: int = 0x80 >> col
				var cur: int = int(lc.device_rows[addr][row])
				cur = (cur | mask) if on else (cur & ~mask)
				lc.device_rows[addr][row] = cur & 0xFF
				_led_control_transfer(lc, addr, LedMatrixBehavior.REG_DIGIT_0 + row, cur)
		Native.MATRIX_SET_ROW:
			var addr: int = _convert(values[1], Type.INT, line)
			var row: int = _convert(values[2], Type.INT, line)
			var val: int = _convert(values[3], Type.INT, line) & 0xFF
			if not has_error() and addr >= 0 and addr < lc.num_devices and row >= 0 and row < 8:
				lc.device_rows[addr][row] = val
				_led_control_transfer(lc, addr, LedMatrixBehavior.REG_DIGIT_0 + row, val)
		Native.MATRIX_SET_COL:
			var addr: int = _convert(values[1], Type.INT, line)
			var col: int = _convert(values[2], Type.INT, line)
			var val: int = _convert(values[3], Type.INT, line) & 0xFF
			if not has_error() and addr >= 0 and addr < lc.num_devices and col >= 0 and col < 8:
				var mask: int = 0x80 >> col
				for r: int in LedMatrixBehavior.GRID_SIZE:
					var on: bool = ((val >> (7 - r)) & 1) != 0
					var cur: int = int(lc.device_rows[addr][r])
					cur = (cur | mask) if on else (cur & ~mask)
					lc.device_rows[addr][r] = cur & 0xFF
					_led_control_transfer(lc, addr, LedMatrixBehavior.REG_DIGIT_0 + r, cur)
	return null


## Sends one 16-bit MAX7219 packet [reg, data] over BusManager.spi_transfer() with active-LOW CS,
## so electrical DIN/CLK/CS/GND verification and LiveBusDecoder SPI annotations work identically.
func _led_control_transfer(lc: LedControlState, addr: int, reg: int, val: int) -> void:
	if addr != 0 or bus_manager == null or board_id.is_empty():
		return
	_set_pin(lc.cs_pin, {"mode": MODE_OUTPUT, "value": 0, "pwm": -1})
	var t_sec: float = _get_bus_time_sec()
	bus_manager.spi_transfer(
		board_id, lc.din_pin, "", lc.clk_pin, lc.cs_pin,
		reg & 0xFF, BusManager.DEFAULT_SPI_CLOCK_HZ, 0, 1, t_sec
	)
	bus_manager.spi_transfer(
		board_id, lc.din_pin, "", lc.clk_pin, lc.cs_pin,
		val & 0xFF, BusManager.DEFAULT_SPI_CLOCK_HZ, 0, 1, t_sec
	)
	_set_pin(lc.cs_pin, {"mode": MODE_OUTPUT, "value": 1, "pwm": -1})
	state_dirty = true


# ---------------------------------------------------------------------------
# TM1637Display.h (4-digit 7-segment over proprietary 2-wire CLK/DIO, non-I2C)
# ---------------------------------------------------------------------------
const TM1637_DIGITS: PackedByteArray = [
	0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07,
	0x7F, 0x6F, 0x77, 0x7C, 0x39, 0x5E, 0x79, 0x71,
]
const TM1637_MINUS_SEG: int = 0x40


func _call_tm1637_native(native: Native, values: Array, line: int) -> Variant:
	var number: int = int(values[0])
	if native == Native.TM1637_NEW:
		var clk_pin: String = _find_pin(values[1], line)
		var dio_pin: String = _find_pin(values[2], line)
		if has_error():
			return number
		var tm := Tm1637State.new()
		tm.clk_pin = clk_pin
		tm.dio_pin = dio_pin
		if number >= _tm1637s.size():
			_tm1637s.resize(number + 1)
		_tm1637s[number] = tm
		_set_pin(clk_pin, {"mode": MODE_OUTPUT, "value": 1, "pwm": -1})
		_set_pin(dio_pin, {"mode": MODE_OUTPUT, "value": 1, "pwm": -1})
		return number
	if native == Native.TM1637_ENCODE_DIGIT:
		var digit: int = _convert(values[1], Type.INT, line) & 0x0F
		return int(TM1637_DIGITS[digit])
	if number < 0 or number >= _tm1637s.size() or _tm1637s[number] == null:
		return null
	var tm: Tm1637State = _tm1637s[number]
	match native:
		Native.TM1637_BRIGHTNESS:
			var level: int = clampi(_convert(values[1], Type.INT, line), 0, Tm1637Behavior.MAX_BRIGHTNESS)
			var on: bool = true if values.size() < 3 else _is_true(values[2], line)
			if not has_error():
				tm.brightness = level
				tm.display_on = on
				_tm1637_push(tm)
		Native.TM1637_CLEAR:
			tm.segments = PackedByteArray([0, 0, 0, 0])
			_tm1637_push(tm)
		Native.TM1637_SET_SEGMENTS:
			var raw_arr: Variant = values[1]
			if not raw_arr is Array:
				return null
			var arr: Array = raw_arr
			var length: int = arr.size() if values.size() < 3 else _convert(values[2], Type.INT, line)
			var pos: int = 0 if values.size() < 4 else _convert(values[3], Type.INT, line)
			if has_error():
				return null
			pos = clampi(pos, 0, Tm1637Behavior.DIGIT_COUNT - 1)
			length = clampi(length, 0, mini(arr.size(), Tm1637Behavior.DIGIT_COUNT - pos))
			for i: int in length:
				tm.segments[pos + i] = int(arr[i]) & 0xFF
			_tm1637_push(tm)
		Native.TM1637_SHOW_DEC:
			var num: int = _convert(values[1], Type.INT, line)
			var leading_zero: bool = false if values.size() < 3 else _is_true(values[2], line)
			var length: int = 4 if values.size() < 4 else _convert(values[3], Type.INT, line)
			var pos: int = 0 if values.size() < 5 else _convert(values[4], Type.INT, line)
			if not has_error():
				_tm1637_show_dec(tm, num, 0, leading_zero, length, pos)
		Native.TM1637_SHOW_DEC_EX:
			var num: int = _convert(values[1], Type.INT, line)
			var dots: int = 0 if values.size() < 3 else (_convert(values[2], Type.INT, line) & 0xFF)
			var leading_zero: bool = false if values.size() < 4 else _is_true(values[3], line)
			var length: int = 4 if values.size() < 5 else _convert(values[4], Type.INT, line)
			var pos: int = 0 if values.size() < 6 else _convert(values[5], Type.INT, line)
			if not has_error():
				_tm1637_show_dec(tm, num, dots, leading_zero, length, pos)
	return null


func _tm1637_show_dec(
	tm: Tm1637State, num: int, dots: int, leading_zero: bool, raw_length: int, raw_pos: int
) -> void:
	var pos: int = clampi(raw_pos, 0, Tm1637Behavior.DIGIT_COUNT - 1)
	var length: int = clampi(raw_length, 1, Tm1637Behavior.DIGIT_COUNT - pos)
	var buf := PackedByteArray()
	buf.resize(length)
	buf.fill(0)
	var negative: bool = num < 0
	var n: int = absi(num)
	if n == 0:
		if leading_zero:
			buf.fill(TM1637_DIGITS[0])
		else:
			buf[length - 1] = TM1637_DIGITS[0]
	else:
		var first_non_blank: int = length - 1
		for i: int in range(length - 1, -1, -1):
			if n > 0:
				buf[i] = TM1637_DIGITS[n % 10]
				first_non_blank = i
				@warning_ignore("integer_division")
				n = n / 10
			elif leading_zero:
				buf[i] = TM1637_DIGITS[0]
			else:
				buf[i] = 0x00
		if negative:
			var sign_idx: int = 0 if (leading_zero or first_non_blank == 0) else (first_non_blank - 1)
			buf[sign_idx] = TM1637_MINUS_SEG
	# Apply avishorp/TM1637Display dots bitmask (0x80=d0, 0x40=d1/colon, 0x20=d2, 0x10=d3)
	var dmask: int = dots & 0xFF
	for i: int in length:
		if (dmask & 0x80) != 0:
			buf[i] = int(buf[i]) | 0x80
		dmask = (dmask << 1) & 0xFF
	for i: int in length:
		tm.segments[pos + i] = buf[i]
	_tm1637_push(tm)


func _tm1637_push(tm: Tm1637State) -> void:
	if bus_manager == null or board_id.is_empty():
		return
	bus_manager.tm1637_update(board_id, tm.clk_pin, tm.dio_pin, tm.segments, tm.brightness, tm.display_on)
	state_dirty = true


# ---------------------------------------------------------------------------
# LiquidCrystal_I2C.h (16x2 character LCD routed over real BusManager I2C)
# ---------------------------------------------------------------------------
func _call_lcd_i2c_native(native: Native, values: Array, line: int) -> Variant:
	var number: int = int(values[0])
	if native == Native.LCD_NEW:
		var addr: int = _convert(values[1], Type.INT, line) & 0x7F
		var cols: int = Lcd16x2Behavior.COLS if values.size() < 3 else clampi(_convert(values[2], Type.INT, line), 1, 20)
		var rows: int = Lcd16x2Behavior.ROWS if values.size() < 4 else clampi(_convert(values[3], Type.INT, line), 1, 4)
		if has_error():
			return number
		var lcd := LcdI2cState.new()
		lcd.address = addr
		lcd.cols = cols
		lcd.rows = rows
		if number >= _lcd_i2cs.size():
			_lcd_i2cs.resize(number + 1)
		_lcd_i2cs[number] = lcd
		return number
	if number < 0 or number >= _lcd_i2cs.size() or _lcd_i2cs[number] == null:
		return null
	var lcd: LcdI2cState = _lcd_i2cs[number]
	match native:
		Native.LCD_INIT:
			if values.size() >= 3:
				lcd.cols = clampi(_convert(values[1], Type.INT, line), 1, 20)
				lcd.rows = clampi(_convert(values[2], Type.INT, line), 1, 4)
			lcd.cursor_col = 0
			lcd.cursor_row = 0
			lcd.display_on = true
			_ensure_wire_pins()
			if bus_manager != null and not board_id.is_empty():
				bus_manager.note_i2c_pins(board_id, _wire_sda_pin, _wire_scl_pin)
			_lcd_send_i2c(lcd, PackedByteArray([Lcd16x2Behavior.CMD_PREFIX, Lcd16x2Behavior.CMD_INIT]), true)
		Native.LCD_BACKLIGHT:
			lcd.backlight_on = true
			_lcd_send_i2c(lcd, PackedByteArray([Lcd16x2Behavior.CMD_PREFIX, Lcd16x2Behavior.CMD_BACKLIGHT, 1]), true)
		Native.LCD_NO_BACKLIGHT:
			lcd.backlight_on = false
			_lcd_send_i2c(lcd, PackedByteArray([Lcd16x2Behavior.CMD_PREFIX, Lcd16x2Behavior.CMD_BACKLIGHT, 0]), true)
		Native.LCD_SET_BACKLIGHT:
			var on: bool = _is_true(values[1], line)
			if not has_error():
				lcd.backlight_on = on
				_lcd_send_i2c(lcd, PackedByteArray([Lcd16x2Behavior.CMD_PREFIX, Lcd16x2Behavior.CMD_BACKLIGHT, 1 if on else 0]), true)
		Native.LCD_CLEAR:
			lcd.cursor_col = 0
			lcd.cursor_row = 0
			_lcd_send_i2c(lcd, PackedByteArray([Lcd16x2Behavior.CMD_PREFIX, Lcd16x2Behavior.CMD_CLEAR]), false)
		Native.LCD_HOME:
			lcd.cursor_col = 0
			lcd.cursor_row = 0
			_lcd_send_i2c(lcd, PackedByteArray([Lcd16x2Behavior.CMD_PREFIX, Lcd16x2Behavior.CMD_HOME]), false)
		Native.LCD_SET_CURSOR:
			var col: int = clampi(_convert(values[1], Type.INT, line), 0, Lcd16x2Behavior.COLS - 1)
			var row: int = clampi(_convert(values[2], Type.INT, line), 0, Lcd16x2Behavior.ROWS - 1)
			if not has_error():
				lcd.cursor_col = col
				lcd.cursor_row = row
				_lcd_send_i2c(lcd, PackedByteArray([Lcd16x2Behavior.CMD_PREFIX, Lcd16x2Behavior.CMD_CURSOR, col, row]), false)
		Native.LCD_PRINT, Native.LCD_PRINTLN:
			var text: String = "" if values.size() < 2 else _printable(values[1], line)
			if native == Native.LCD_PRINTLN:
				text += "\n"
			if not has_error():
				var pkt := PackedByteArray([Lcd16x2Behavior.CMD_PREFIX, Lcd16x2Behavior.CMD_PRINT])
				pkt.append_array(text.to_utf8_buffer())
				_lcd_send_i2c(lcd, pkt, false)
		Native.LCD_WRITE:
			var b: int = _convert(values[1], Type.INT, line) & 0xFF
			if not has_error():
				_lcd_send_i2c(lcd, PackedByteArray([Lcd16x2Behavior.CMD_PREFIX, Lcd16x2Behavior.CMD_WRITE, b]), false)
				return 1
			return 0
		Native.LCD_CREATE_CHAR:
			var slot: int = _convert(values[1], Type.INT, line) & 0x07
			var raw_arr: Variant = values[2]
			if not has_error() and raw_arr is Array:
				var arr: Array = raw_arr
				var pkt := PackedByteArray([Lcd16x2Behavior.CMD_PREFIX, Lcd16x2Behavior.CMD_CREATE_CHAR, slot])
				for i: int in 8:
					pkt.append((int(arr[i]) & 0x1F) if i < arr.size() else 0)
				_lcd_send_i2c(lcd, pkt, false)
		Native.LCD_DISPLAY:
			lcd.display_on = true
			_lcd_send_i2c(lcd, PackedByteArray([Lcd16x2Behavior.CMD_PREFIX, Lcd16x2Behavior.CMD_DISPLAY, 1]), false)
		Native.LCD_NO_DISPLAY:
			lcd.display_on = false
			_lcd_send_i2c(lcd, PackedByteArray([Lcd16x2Behavior.CMD_PREFIX, Lcd16x2Behavior.CMD_DISPLAY, 0]), false)
	return null


func _lcd_send_i2c(lcd: LcdI2cState, payload: PackedByteArray, affects_load: bool) -> void:
	if bus_manager == null or board_id.is_empty():
		return
	_ensure_wire_pins()
	bus_manager.i2c_write(
		board_id, _wire_sda_pin, _wire_scl_pin, lcd.address, payload, true, _wire_clock_hz, _get_bus_time_sec()
	)
	if affects_load:
		state_dirty = true


# ---------------------------------------------------------------------------
# Adafruit_ST7735.h / TFT.h (160x128 RGB565 SPI TFT via BusManager.spi_transfer)
# ---------------------------------------------------------------------------
func _call_tft_native(native: Native, values: Array, line: int) -> Variant:
	if native == Native.TFT_COLOR565:
		var r: int = _convert(values[1], Type.INT, line)
		var g: int = _convert(values[2], Type.INT, line)
		var b: int = _convert(values[3], Type.INT, line)
		return TftSpiBehavior.color565(r, g, b) if not has_error() else 0
	var number: int = int(values[0])
	if native == Native.TFT_NEW:
		var is_alias: bool = int(values[1]) != 0
		var cs_pin: String = _find_pin(values[2], line)
		var dc_pin: String = _find_pin(values[3], line)
		var rst_pin: String = ""
		var mosi_pin: String = ""
		var sck_pin: String = ""
		var use_sw: bool = false
		if values.size() == 5:
			var rst_val: Variant = values[4]
			if not ((rst_val is int or rst_val is float) and int(rst_val) < 0):
				rst_pin = _find_pin(rst_val, line)
		elif values.size() == 7:
			use_sw = true
			mosi_pin = _find_pin(values[4], line)
			sck_pin = _find_pin(values[5], line)
			var rst_val: Variant = values[6]
			if not ((rst_val is int or rst_val is float) and int(rst_val) < 0):
				rst_pin = _find_pin(rst_val, line)
		if has_error():
			return number
		var tft := TftState.new()
		tft.cs_pin = cs_pin
		tft.dc_pin = dc_pin
		tft.rst_pin = rst_pin
		tft.mosi_pin = mosi_pin
		tft.sck_pin = sck_pin
		tft.use_sw_spi = use_sw
		tft.is_tft_alias = is_alias
		tft.rotation = 1 if is_alias else 0
		if number >= _tfts.size():
			_tfts.resize(number + 1)
		_tfts[number] = tft
		_set_pin(cs_pin, {"mode": MODE_OUTPUT, "value": 1, "pwm": -1})
		_set_pin(dc_pin, {"mode": MODE_OUTPUT, "value": 1, "pwm": -1})
		if not rst_pin.is_empty():
			_set_pin(rst_pin, {"mode": MODE_OUTPUT, "value": 1, "pwm": -1})
		if use_sw:
			_set_pin(mosi_pin, {"mode": MODE_OUTPUT, "value": 0, "pwm": -1})
			_set_pin(sck_pin, {"mode": MODE_OUTPUT, "value": 0, "pwm": -1})
		return number
	if number < 0 or number >= _tfts.size() or _tfts[number] == null:
		return null
	var tft: TftState = _tfts[number]
	match native:
		Native.TFT_INIT:
			tft.rotation = 1 if tft.is_tft_alias else 0
			tft.cursor_x = 0
			tft.cursor_y = 0
			var mosi_sck: Array[String] = _tft_resolve_spi_pins(tft)
			if bus_manager != null and not board_id.is_empty():
				bus_manager.note_spi_pins(board_id, mosi_sck[0], "", mosi_sck[1], tft.cs_pin)
			_tft_send_spi(tft, 0x11, PackedByteArray([0x29]), { "op": "init", "rotation": tft.rotation })
		Native.TFT_SET_ROTATION:
			var r: int = _convert(values[1], Type.INT, line) & 3
			if not has_error():
				tft.rotation = r
				_tft_send_spi(tft, 0x36, PackedByteArray([r]), { "op": "rotation", "r": r })
		Native.TFT_WIDTH:
			return TftSpiBehavior.NATIVE_H if (tft.rotation & 1) == 1 else TftSpiBehavior.NATIVE_W
		Native.TFT_HEIGHT:
			return TftSpiBehavior.NATIVE_W if (tft.rotation & 1) == 1 else TftSpiBehavior.NATIVE_H
		Native.TFT_INVERT_DISPLAY:
			var inv: bool = _is_true(values[1], line)
			if not has_error():
				_tft_send_spi(tft, 0x21 if inv else 0x20, PackedByteArray(), { "op": "invert", "inv": inv })
		Native.TFT_FILL_SCREEN:
			var col: int = _convert(values[1], Type.INT, line) & 0xFFFF
			if not has_error():
				_tft_send_spi(tft, 0x2C, PackedByteArray([(col >> 8) & 0xFF, col & 0xFF]), { "op": "fill_screen", "color": col })
		Native.TFT_BACKGROUND:
			var col: int = 0
			if values.size() == 2:
				col = _convert(values[1], Type.INT, line) & 0xFFFF
			elif values.size() >= 4:
				col = TftSpiBehavior.color565(
					_convert(values[1], Type.INT, line),
					_convert(values[2], Type.INT, line),
					_convert(values[3], Type.INT, line)
				)
			if not has_error():
				_tft_send_spi(tft, 0x2C, PackedByteArray([(col >> 8) & 0xFF, col & 0xFF]), { "op": "fill_screen", "color": col })
		Native.TFT_DRAW_PIXEL:
			var x: int = _convert(values[1], Type.INT, line)
			var y: int = _convert(values[2], Type.INT, line)
			var col: int = _convert(values[3], Type.INT, line) & 0xFFFF
			if not has_error():
				_tft_send_spi(tft, 0x2C, PackedByteArray([(col >> 8) & 0xFF, col & 0xFF]), { "op": "pixel", "x": x, "y": y, "color": col })
		Native.TFT_DRAW_FAST_HLINE:
			var x: int = _convert(values[1], Type.INT, line)
			var y: int = _convert(values[2], Type.INT, line)
			var w: int = _convert(values[3], Type.INT, line)
			var col: int = _convert(values[4], Type.INT, line) & 0xFFFF
			if not has_error():
				_tft_send_spi(tft, 0x2C, PackedByteArray([(col >> 8) & 0xFF, col & 0xFF]), { "op": "hline", "x": x, "y": y, "w": w, "color": col })
		Native.TFT_DRAW_FAST_VLINE:
			var x: int = _convert(values[1], Type.INT, line)
			var y: int = _convert(values[2], Type.INT, line)
			var h: int = _convert(values[3], Type.INT, line)
			var col: int = _convert(values[4], Type.INT, line) & 0xFFFF
			if not has_error():
				_tft_send_spi(tft, 0x2C, PackedByteArray([(col >> 8) & 0xFF, col & 0xFF]), { "op": "vline", "x": x, "y": y, "h": h, "color": col })
		Native.TFT_DRAW_LINE:
			var x0: int = _convert(values[1], Type.INT, line)
			var y0: int = _convert(values[2], Type.INT, line)
			var x1: int = _convert(values[3], Type.INT, line)
			var y1: int = _convert(values[4], Type.INT, line)
			var col: int = _convert(values[5], Type.INT, line) & 0xFFFF
			if not has_error():
				_tft_send_spi(tft, 0x2C, PackedByteArray([(col >> 8) & 0xFF, col & 0xFF]), { "op": "line", "x0": x0, "y0": y0, "x1": x1, "y1": y1, "color": col })
		Native.TFT_DRAW_RECT, Native.TFT_FILL_RECT:
			var x: int = _convert(values[1], Type.INT, line)
			var y: int = _convert(values[2], Type.INT, line)
			var w: int = _convert(values[3], Type.INT, line)
			var h: int = _convert(values[4], Type.INT, line)
			var col: int = _convert(values[5], Type.INT, line) & 0xFFFF
			if not has_error():
				var op_name: String = "fill_rect" if native == Native.TFT_FILL_RECT else "rect"
				_tft_send_spi(tft, 0x2C, PackedByteArray([(col >> 8) & 0xFF, col & 0xFF]), { "op": op_name, "x": x, "y": y, "w": w, "h": h, "color": col })
		Native.TFT_DRAW_ROUND_RECT, Native.TFT_FILL_ROUND_RECT:
			var x: int = _convert(values[1], Type.INT, line)
			var y: int = _convert(values[2], Type.INT, line)
			var w: int = _convert(values[3], Type.INT, line)
			var h: int = _convert(values[4], Type.INT, line)
			var r: int = _convert(values[5], Type.INT, line)
			var col: int = _convert(values[6], Type.INT, line) & 0xFFFF
			if not has_error():
				var op_name: String = "fill_round_rect" if native == Native.TFT_FILL_ROUND_RECT else "round_rect"
				_tft_send_spi(tft, 0x2C, PackedByteArray([(col >> 8) & 0xFF, col & 0xFF]), { "op": op_name, "x": x, "y": y, "w": w, "h": h, "r": r, "color": col })
		Native.TFT_DRAW_CIRCLE, Native.TFT_FILL_CIRCLE:
			var x: int = _convert(values[1], Type.INT, line)
			var y: int = _convert(values[2], Type.INT, line)
			var r: int = _convert(values[3], Type.INT, line)
			var col: int = _convert(values[4], Type.INT, line) & 0xFFFF
			if not has_error():
				var op_name: String = "fill_circle" if native == Native.TFT_FILL_CIRCLE else "circle"
				_tft_send_spi(tft, 0x2C, PackedByteArray([(col >> 8) & 0xFF, col & 0xFF]), { "op": op_name, "x": x, "y": y, "r": r, "color": col })
		Native.TFT_DRAW_TRIANGLE, Native.TFT_FILL_TRIANGLE:
			var x0: int = _convert(values[1], Type.INT, line)
			var y0: int = _convert(values[2], Type.INT, line)
			var x1: int = _convert(values[3], Type.INT, line)
			var y1: int = _convert(values[4], Type.INT, line)
			var x2: int = _convert(values[5], Type.INT, line)
			var y2: int = _convert(values[6], Type.INT, line)
			var col: int = _convert(values[7], Type.INT, line) & 0xFFFF
			if not has_error():
				var op_name: String = "fill_triangle" if native == Native.TFT_FILL_TRIANGLE else "triangle"
				_tft_send_spi(tft, 0x2C, PackedByteArray([(col >> 8) & 0xFF, col & 0xFF]), {
					"op": op_name, "x0": x0, "y0": y0, "x1": x1, "y1": y1, "x2": x2, "y2": y2, "color": col,
				})
		Native.TFT_SET_CURSOR:
			var x: int = _convert(values[1], Type.INT, line)
			var y: int = _convert(values[2], Type.INT, line)
			if not has_error():
				tft.cursor_x = x
				tft.cursor_y = y
		Native.TFT_SET_TEXT_COLOR:
			var fg: int = _convert(values[1], Type.INT, line) & 0xFFFF
			var bg: int = -1 if values.size() < 3 else (_convert(values[2], Type.INT, line) & 0xFFFF)
			if not has_error():
				tft.text_fg = fg
				tft.text_bg = bg
		Native.TFT_SET_TEXT_SIZE:
			var s: int = _convert(values[1], Type.INT, line)
			if not has_error():
				tft.text_size = maxi(s, 1)
		Native.TFT_SET_TEXT_WRAP:
			var w: bool = _is_true(values[1], line)
			if not has_error():
				tft.text_wrap = w
		Native.TFT_PRINT, Native.TFT_PRINTLN:
			var text: String = "" if values.size() < 2 else _printable(values[1], line)
			if native == Native.TFT_PRINTLN:
				text += "\n"
			if not has_error():
				var sx: int = tft.cursor_x
				var sy: int = tft.cursor_y
				_tft_advance_cursor(tft, text)
				_tft_send_spi(tft, 0x2C, PackedByteArray([(tft.text_fg >> 8) & 0xFF, tft.text_fg & 0xFF]), {
					"op": "text", "text": text, "x": sx, "y": sy,
					"size": tft.text_size, "fg": tft.text_fg, "bg": tft.text_bg, "wrap": tft.text_wrap,
				})
		Native.TFT_STROKE:
			var col: int = TftSpiBehavior.color565(
				_convert(values[1], Type.INT, line), _convert(values[2], Type.INT, line), _convert(values[3], Type.INT, line)
			)
			if not has_error():
				tft.stroke_enabled = true
				tft.stroke_color = col
				tft.text_fg = col
		Native.TFT_NO_STROKE:
			tft.stroke_enabled = false
		Native.TFT_FILL:
			var col: int = TftSpiBehavior.color565(
				_convert(values[1], Type.INT, line), _convert(values[2], Type.INT, line), _convert(values[3], Type.INT, line)
			)
			if not has_error():
				tft.fill_enabled = true
				tft.fill_color = col
		Native.TFT_NO_FILL:
			tft.fill_enabled = false
		Native.TFT_TEXT:
			var txt: String = _printable(values[1], line)
			var x: int = _convert(values[2], Type.INT, line)
			var y: int = _convert(values[3], Type.INT, line)
			if not has_error() and tft.stroke_enabled:
				_tft_send_spi(tft, 0x2C, PackedByteArray([(tft.stroke_color >> 8) & 0xFF, tft.stroke_color & 0xFF]), {
					"op": "text", "text": txt, "x": x, "y": y,
					"size": tft.text_size, "fg": tft.stroke_color, "bg": -1, "wrap": tft.text_wrap,
				})
		Native.TFT_RECT_ALIAS:
			var x: int = _convert(values[1], Type.INT, line)
			var y: int = _convert(values[2], Type.INT, line)
			var w: int = _convert(values[3], Type.INT, line)
			var h: int = _convert(values[4], Type.INT, line)
			if not has_error():
				if tft.fill_enabled:
					_tft_send_spi(tft, 0x2C, PackedByteArray([(tft.fill_color >> 8) & 0xFF, tft.fill_color & 0xFF]), {
						"op": "fill_rect", "x": x, "y": y, "w": w, "h": h, "color": tft.fill_color,
					})
				if tft.stroke_enabled:
					_tft_send_spi(tft, 0x2C, PackedByteArray([(tft.stroke_color >> 8) & 0xFF, tft.stroke_color & 0xFF]), {
						"op": "rect", "x": x, "y": y, "w": w, "h": h, "color": tft.stroke_color,
					})
		Native.TFT_LINE_ALIAS:
			var x0: int = _convert(values[1], Type.INT, line)
			var y0: int = _convert(values[2], Type.INT, line)
			var x1: int = _convert(values[3], Type.INT, line)
			var y1: int = _convert(values[4], Type.INT, line)
			if not has_error() and tft.stroke_enabled:
				_tft_send_spi(tft, 0x2C, PackedByteArray([(tft.stroke_color >> 8) & 0xFF, tft.stroke_color & 0xFF]), {
					"op": "line", "x0": x0, "y0": y0, "x1": x1, "y1": y1, "color": tft.stroke_color,
				})
		Native.TFT_CIRCLE_ALIAS:
			var x: int = _convert(values[1], Type.INT, line)
			var y: int = _convert(values[2], Type.INT, line)
			var r: int = _convert(values[3], Type.INT, line)
			if not has_error():
				if tft.fill_enabled:
					_tft_send_spi(tft, 0x2C, PackedByteArray([(tft.fill_color >> 8) & 0xFF, tft.fill_color & 0xFF]), {
						"op": "fill_circle", "x": x, "y": y, "r": r, "color": tft.fill_color,
					})
				if tft.stroke_enabled:
					_tft_send_spi(tft, 0x2C, PackedByteArray([(tft.stroke_color >> 8) & 0xFF, tft.stroke_color & 0xFF]), {
						"op": "circle", "x": x, "y": y, "r": r, "color": tft.stroke_color,
					})
		Native.TFT_POINT_ALIAS:
			var x: int = _convert(values[1], Type.INT, line)
			var y: int = _convert(values[2], Type.INT, line)
			if not has_error() and tft.stroke_enabled:
				_tft_send_spi(tft, 0x2C, PackedByteArray([(tft.stroke_color >> 8) & 0xFF, tft.stroke_color & 0xFF]), {
					"op": "pixel", "x": x, "y": y, "color": tft.stroke_color,
				})
	return null


func _tft_advance_cursor(tft: TftState, text: String) -> void:
	var step_x: int = OledFont.CELL.x * tft.text_size
	var step_y: int = OledFont.CELL.y * tft.text_size
	var lw: int = TftSpiBehavior.NATIVE_H if (tft.rotation & 1) == 1 else TftSpiBehavior.NATIVE_W
	for i: int in text.length():
		var code: int = text.unicode_at(i)
		if code == 13:
			continue
		if code == 10:
			tft.cursor_x = 0
			tft.cursor_y += step_y
			continue
		if tft.text_wrap and tft.cursor_x + step_x > lw:
			tft.cursor_x = 0
			tft.cursor_y += step_y
		tft.cursor_x += step_x


func _tft_resolve_spi_pins(tft: TftState) -> Array[String]:
	if tft.use_sw_spi:
		return [tft.mosi_pin, tft.sck_pin]
	if not _spi_active:
		_ensure_spi_pins()
	return [_spi_mosi_pin, _spi_sck_pin]


func _tft_send_spi(tft: TftState, opcode: int, param_bytes: PackedByteArray, draw_cmd: Dictionary) -> void:
	if bus_manager == null or board_id.is_empty():
		return
	var mosi_sck: Array[String] = _tft_resolve_spi_pins(tft)
	if mosi_sck[0].is_empty() or mosi_sck[1].is_empty():
		return
	# Temporarily pull CS LOW for the SPI transaction without marking steady-state pin state dirty
	var prev_cs: Variant = _pin_states.get(tft.cs_pin, null)
	_pin_states[tft.cs_pin] = {"mode": MODE_OUTPUT, "value": 0, "pwm": -1}
	bus_manager.tft_dispatch(
		board_id, mosi_sck[0], mosi_sck[1], tft.cs_pin, tft.dc_pin,
		opcode, param_bytes, draw_cmd, _spi_clock_hz, _get_bus_time_sec()
	)
	if prev_cs != null:
		_pin_states[tft.cs_pin] = prev_cs
	else:
		_pin_states[tft.cs_pin] = {"mode": MODE_OUTPUT, "value": 1, "pwm": -1}


# ---------------------------------------------------------------------------
# String Methods & String(num, decimals) Formatting
# ---------------------------------------------------------------------------
func _call_string_native(native: Native, values: Array, line: int) -> Variant:
	if native == Native.STRING_FORMAT:
		return _format_string_2arg(values[0], values[1], line)
	var s: String = str(values[0])
	match native:
		Native.STRING_LENGTH:
			return s.length()
		Native.STRING_CHAR_AT:
			var idx: int = _convert(values[1], Type.INT, line)
			if has_error() or idx < 0 or idx >= s.length():
				return 0
			return McuCompiler.wrap_to_8_bits(s.unicode_at(idx), Type.CHAR)
		Native.STRING_SUBSTRING:
			var length: int = s.length()
			var from_idx: int = clampi(_convert(values[1], Type.INT, line), 0, length)
			var to_idx: int = length if values.size() < 3 else clampi(_convert(values[2], Type.INT, line), 0, length)
			if has_error() or to_idx <= from_idx:
				return ""
			return s.substr(from_idx, to_idx - from_idx)
		Native.STRING_INDEX_OF:
			var needle: String = _to_text(values[1]) if not values[1] is String else str(values[1])
			var from_idx: int = 0 if values.size() < 3 else _convert(values[2], Type.INT, line)
			if has_error() or needle.is_empty():
				return -1
			if from_idx < 0:
				from_idx = 0
			if from_idx >= s.length():
				return -1
			return s.find(needle, from_idx)
		Native.STRING_TRIM:
			return s.strip_edges()
		Native.STRING_TO_INT:
			return _string_to_int(s)
		Native.STRING_TO_FLOAT:
			return _string_to_float(s)
		Native.STRING_EQUALS:
			var other: String = _to_text(values[1]) if not values[1] is String else str(values[1])
			return s == other
	return null


func _format_string_2arg(val: Variant, second: Variant, line: int) -> String:
	var arg2: int = _convert(second, Type.INT, line)
	if has_error():
		return ""
	if val is float:
		if is_nan(val):
			return "nan"
		var dec: int = clampi(arg2, 0, 6)
		var fmt: String = "%%.%df" % dec
		return fmt % float(val)
	var num: int = _convert(val, Type.INT, line)
	if has_error():
		return ""
	if arg2 == 16:
		return "%x" % num
	if arg2 == 8:
		return "%o" % num
	if arg2 == 2:
		if num == 0:
			return "0"
		var u: int = num & 0xFFFFFFFF
		var bits: String = ""
		while u > 0:
			bits = ("1" if (u & 1) != 0 else "0") + bits
			u >>= 1
		return bits
	return str(num)


## Standard C++ / atol leading-integer parsing: skips leading whitespace, reads optional sign
## and consecutive ASCII digits; returns 0 if no numeric prefix exists.
static func _string_to_int(s: String) -> int:
	var trimmed: String = s.strip_edges(true, false)
	if trimmed.is_empty():
		return 0
	var i: int = 0
	var negative: bool = false
	if trimmed[0] == "-":
		negative = true
		i = 1
	elif trimmed[0] == "+":
		i = 1
	var result: int = 0
	var has_digit: bool = false
	while i < trimmed.length():
		var code: int = trimmed.unicode_at(i)
		if code < DIGIT_0 or code > DIGIT_0 + 9:
			break
		has_digit = true
		result = result * 10 + (code - DIGIT_0)
		i += 1
	if not has_digit:
		return 0
	return -result if negative else result


## Standard C++ / atof leading-float parsing: skips leading whitespace, reads optional sign,
## integer/fractional digits, and optional exponent; returns 0.0 if non-numeric.
static func _string_to_float(s: String) -> float:
	var trimmed: String = s.strip_edges(true, false)
	if trimmed.is_empty():
		return 0.0
	var i: int = 0
	var n: int = trimmed.length()
	if trimmed[i] == "+" or trimmed[i] == "-":
		i += 1
	var has_digit: bool = false
	while i < n and trimmed.unicode_at(i) >= DIGIT_0 and trimmed.unicode_at(i) <= DIGIT_0 + 9:
		has_digit = true
		i += 1
	if i < n and trimmed[i] == ".":
		i += 1
		while i < n and trimmed.unicode_at(i) >= DIGIT_0 and trimmed.unicode_at(i) <= DIGIT_0 + 9:
			has_digit = true
			i += 1
	if not has_digit:
		return 0.0
	if i < n and (trimmed[i] == "e" or trimmed[i] == "E"):
		var exp_start: int = i
		i += 1
		if i < n and (trimmed[i] == "+" or trimmed[i] == "-"):
			i += 1
		var has_exp_digit: bool = false
		while i < n and trimmed.unicode_at(i) >= DIGIT_0 and trimmed.unicode_at(i) <= DIGIT_0 + 9:
			has_exp_digit = true
			i += 1
		if not has_exp_digit:
			i = exp_start
	return trimmed.substr(0, i).to_float()


# ---------------------------------------------------------------------------
# Keypad.h (4x4 Matrix Keypad bound to real CircuitTopology via BusManager)
# ---------------------------------------------------------------------------
func _call_keypad_native(native: Native, values: Array, line: int) -> Variant:
	var number: int = int(values[0])
	if native == Native.KEYPAD_NEW:
		var raw_keymap: Variant = values[1]
		var raw_rows: Variant = values[2]
		var raw_cols: Variant = values[3]
		var row_count: int = _convert(values[4], Type.INT, line)
		var col_count: int = _convert(values[5], Type.INT, line)
		if has_error():
			return number
		if not (raw_keymap is Array and raw_rows is Array and raw_cols is Array):
			_fail(tr("Keypad() requires keymap, rowPins, and colPins arrays"), line)
			return number
		var row_arr: Array = raw_rows
		var col_arr: Array = raw_cols
		var kp := KeypadState.new()
		kp.keymap = raw_keymap
		kp.rows = clampi(row_count, 0, row_arr.size())
		kp.cols = clampi(col_count, 0, col_arr.size())
		for r: int in kp.rows:
			kp.row_pins.append(_find_pin(row_arr[r], line))
		for c: int in kp.cols:
			kp.col_pins.append(_find_pin(col_arr[c], line))
		if has_error():
			return number
		if number >= _keypads.size():
			_keypads.resize(number + 1)
		_keypads[number] = kp
		return number
	if number < 0 or number >= _keypads.size() or _keypads[number] == null:
		return 0
	var kp: KeypadState = _keypads[number]
	match native:
		Native.KEYPAD_GET_KEY:
			return _keypad_get_key(kp)
		Native.KEYPAD_GET_STATE:
			return kp.state
		Native.KEYPAD_SET_DEBOUNCE:
			var ms: int = _convert(values[1], Type.INT, line)
			if not has_error():
				kp.debounce_ms = clampi(ms, 0, 10000)
		Native.KEYPAD_SET_HOLD_TIME:
			var ms: int = _convert(values[1], Type.INT, line)
			if not has_error():
				kp.hold_ms = clampi(ms, 10, 60000)
	return null


func _keypad_lookup_char(kp: KeypadState, row: int, col: int) -> int:
	if row < 0 or row >= kp.rows or col < 0 or col >= kp.cols:
		return 0
	if row < kp.keymap.size() and kp.keymap[row] is Array:
		var r_arr: Array = kp.keymap[row]
		if col < r_arr.size():
			return int(r_arr[col]) & 0xFF
		return 0
	var flat_idx: int = row * kp.cols + col
	if flat_idx < kp.keymap.size():
		return int(kp.keymap[flat_idx]) & 0xFF
	return 0


func _keypad_get_key(kp: KeypadState) -> int:
	var now_ms: int = get_millis()
	if now_ms - kp.last_scan_ms < kp.debounce_ms:
		return 0
	kp.last_scan_ms = now_ms
	var pressed_char: int = 0
	if bus_manager != null and not board_id.is_empty():
		var hits: Array[Vector2i] = bus_manager.scan_keypad_matrix(board_id, kp.row_pins, kp.col_pins)
		for pos: Vector2i in hits:
			var ch: int = _keypad_lookup_char(kp, pos.x, pos.y)
			if ch == 0:
				continue
			if ch == kp.active_key:
				pressed_char = ch
				break
			if pressed_char == 0:
				pressed_char = ch
	if kp.state == KeypadState.STATE_IDLE:
		if pressed_char != 0:
			kp.state = KeypadState.STATE_PRESSED
			kp.active_key = pressed_char
			kp.press_start_ms = now_ms
			return pressed_char
		return 0
	if kp.state == KeypadState.STATE_PRESSED:
		if pressed_char == 0:
			kp.state = KeypadState.STATE_RELEASED
			return 0
		if pressed_char != kp.active_key:
			kp.active_key = pressed_char
			kp.press_start_ms = now_ms
			return pressed_char
		if now_ms - kp.press_start_ms >= kp.hold_ms:
			kp.state = KeypadState.STATE_HOLD
		return 0
	if kp.state == KeypadState.STATE_HOLD:
		if pressed_char == 0:
			kp.state = KeypadState.STATE_RELEASED
			return 0
		if pressed_char != kp.active_key:
			kp.state = KeypadState.STATE_PRESSED
			kp.active_key = pressed_char
			kp.press_start_ms = now_ms
			return pressed_char
		return 0
	# STATE_RELEASED
	if pressed_char != 0:
		kp.state = KeypadState.STATE_PRESSED
		kp.active_key = pressed_char
		kp.press_start_ms = now_ms
		return pressed_char
	kp.state = KeypadState.STATE_IDLE
	kp.active_key = 0
	return 0


# ---------------------------------------------------------------------------
# DHT.h (DHT22 Temp & Humidity Sensor bound to CircuitSimulator via BusManager)
# ---------------------------------------------------------------------------
func _call_dht_native(native: Native, values: Array, line: int) -> Variant:
	var number: int = int(values[0])
	if native == Native.DHT_NEW:
		var pin_id: String = _find_pin(values[1], line)
		var sensor_type: int = _convert(values[2], Type.INT, line)
		if has_error():
			return number
		var dht := DhtState.new()
		dht.pin_id = pin_id
		dht.sensor_type = sensor_type
		if number >= _dhts.size():
			_dhts.resize(number + 1)
		_dhts[number] = dht
		return number
	if number < 0 or number >= _dhts.size() or _dhts[number] == null:
		return NAN
	var dht: DhtState = _dhts[number]
	match native:
		Native.DHT_BEGIN:
			if get_pin_state(dht.pin_id)["mode"] == MODE_UNSET:
				_set_pin(dht.pin_id, {"mode": MODE_INPUT, "value": 0, "pwm": -1})
		Native.DHT_READ_TEMP:
			var is_fahrenheit: bool = false if values.size() < 2 else _is_true(values[1], line)
			if has_error() or bus_manager == null or board_id.is_empty():
				return NAN
			var reading: Dictionary = bus_manager.read_dht22(board_id, dht.pin_id)
			if not bool(reading.get("ok", false)):
				return NAN
			var temp_c: float = float(reading["temperature_c"])
			return (temp_c * 1.8 + 32.0) if is_fahrenheit else temp_c
		Native.DHT_READ_HUMIDITY:
			if bus_manager == null or board_id.is_empty():
				return NAN
			var reading: Dictionary = bus_manager.read_dht22(board_id, dht.pin_id)
			if not bool(reading.get("ok", false)):
				return NAN
			return float(reading["humidity_pct"])
		Native.DHT_HEAT_INDEX:
			var temp: float = _convert(values[1], Type.FLOAT, line)
			var hum: float = _convert(values[2], Type.FLOAT, line)
			var is_fahrenheit: bool = true if values.size() < 4 else _is_true(values[3], line)
			if has_error():
				return NAN
			return _compute_heat_index(temp, hum, is_fahrenheit)
	return null


## Standard Rothfusz / Steadman heat index formula matching the DHT library.
static func _compute_heat_index(temp: float, hum: float, is_fahrenheit: bool) -> float:
	if is_nan(temp) or is_nan(hum):
		return NAN
	var t: float = temp if is_fahrenheit else (temp * 1.8 + 32.0)
	var hi: float = 0.5 * (t + 61.0 + ((t - 68.0) * 1.2) + (hum * 0.094))
	if hi > 79.0:
		hi = (
			-42.379
			+ 2.04901523 * t
			+ 10.14333127 * hum
			- 0.22475541 * t * hum
			- 0.00683783 * t * t
			- 0.05481717 * hum * hum
			+ 0.00122874 * t * t * hum
			+ 0.00085282 * t * hum * hum
			- 0.00000199 * t * t * hum * hum
		)
		if hum < 13.0 and t >= 80.0 and t <= 112.0:
			hi -= ((13.0 - hum) * 0.25) * sqrt((17.0 - absf(t - 95.0)) * 0.05882)
		elif hum > 85.0 and t >= 80.0 and t <= 87.0:
			hi += ((hum - 85.0) * 0.1) * ((87.0 - t) * 0.2)
	return hi if is_fahrenheit else ((hi - 32.0) * 0.5555555556)


# ---------------------------------------------------------------------------
# MPU6050.h (6-Axis IMU routed through real Wire / BusManager I2C)
# ---------------------------------------------------------------------------
func _call_mpu6050_native(native: Native, values: Array, line: int) -> Variant:
	var number: int = int(values[0])
	if native == Native.MPU_NEW:
		var addr: int = Mpu6050Behavior.ADDR_LOW if values.size() < 2 else (_convert(values[1], Type.INT, line) & 0x7F)
		if has_error():
			return number
		var mpu := Mpu6050State.new()
		mpu.address = addr
		if number >= _mpu6050s.size():
			_mpu6050s.resize(number + 1)
		_mpu6050s[number] = mpu
		return number
	if number < 0 or number >= _mpu6050s.size() or _mpu6050s[number] == null:
		return 0
	var mpu: Mpu6050State = _mpu6050s[number]
	match native:
		Native.MPU_INITIALIZE:
			_mpu_i2c_write(mpu, PackedByteArray([Mpu6050Behavior.REG_PWR_MGMT_1, 0x00]), true)
		Native.MPU_BEGIN:
			return _mpu_i2c_write(mpu, PackedByteArray([Mpu6050Behavior.REG_PWR_MGMT_1, 0x00]), true) == BusManager.I2C_ACK
		Native.MPU_TEST_CONNECTION:
			var who: PackedByteArray = _mpu_read_regs(mpu, Mpu6050Behavior.REG_WHO_AM_I, 1)
			return who.size() == 1 and int(who[0]) == Mpu6050Behavior.WHO_AM_I_VALUE
		Native.MPU_GET_ACCEL_X:
			return _be_int16(_mpu_read_regs(mpu, Mpu6050Behavior.REG_ACCEL_XOUT_H, 2), 0)
		Native.MPU_GET_ACCEL_Y:
			return _be_int16(_mpu_read_regs(mpu, Mpu6050Behavior.REG_ACCEL_YOUT_H, 2), 0)
		Native.MPU_GET_ACCEL_Z:
			return _be_int16(_mpu_read_regs(mpu, Mpu6050Behavior.REG_ACCEL_ZOUT_H, 2), 0)
		Native.MPU_GET_TEMP:
			return _be_int16(_mpu_read_regs(mpu, Mpu6050Behavior.REG_TEMP_OUT_H, 2), 0)
		Native.MPU_GET_ROT_X:
			return _be_int16(_mpu_read_regs(mpu, Mpu6050Behavior.REG_GYRO_XOUT_H, 2), 0)
		Native.MPU_GET_ROT_Y:
			return _be_int16(_mpu_read_regs(mpu, Mpu6050Behavior.REG_GYRO_YOUT_H, 2), 0)
		Native.MPU_GET_ROT_Z:
			return _be_int16(_mpu_read_regs(mpu, Mpu6050Behavior.REG_GYRO_ZOUT_H, 2), 0)
		Native.MPU_GET_ACCEL:
			var rx: PackedByteArray = _mpu_read_regs(mpu, Mpu6050Behavior.REG_ACCEL_XOUT_H, 6)
			return [_be_int16(rx, 0), _be_int16(rx, 2), _be_int16(rx, 4)]
		Native.MPU_GET_ROTATION:
			var rx: PackedByteArray = _mpu_read_regs(mpu, Mpu6050Behavior.REG_GYRO_XOUT_H, 6)
			return [_be_int16(rx, 0), _be_int16(rx, 2), _be_int16(rx, 4)]
		Native.MPU_GET_MOTION6:
			var rx: PackedByteArray = _mpu_read_regs(mpu, Mpu6050Behavior.REG_ACCEL_XOUT_H, 14)
			return [
				_be_int16(rx, 0), _be_int16(rx, 2), _be_int16(rx, 4),
				_be_int16(rx, 8), _be_int16(rx, 10), _be_int16(rx, 12),
			]
		Native.MPU_SET_ACCEL_RANGE:
			var fs: int = _convert(values[1], Type.INT, line) & 0x03
			if not has_error():
				_mpu_i2c_write(mpu, PackedByteArray([Mpu6050Behavior.REG_ACCEL_CONFIG, fs << 3]), true)
		Native.MPU_SET_GYRO_RANGE:
			var fs: int = _convert(values[1], Type.INT, line) & 0x03
			if not has_error():
				_mpu_i2c_write(mpu, PackedByteArray([Mpu6050Behavior.REG_GYRO_CONFIG, fs << 3]), true)
	return null


func _mpu_i2c_write(mpu: Mpu6050State, payload: PackedByteArray, send_stop: bool) -> int:
	if bus_manager == null or board_id.is_empty():
		return BusManager.I2C_NACK_ADDR
	_ensure_wire_pins()
	bus_manager.note_i2c_pins(board_id, _wire_sda_pin, _wire_scl_pin)
	return bus_manager.i2c_write(
		board_id, _wire_sda_pin, _wire_scl_pin, mpu.address, payload, send_stop, _wire_clock_hz, _get_bus_time_sec()
	)


func _mpu_read_regs(mpu: Mpu6050State, start_reg: int, count: int) -> PackedByteArray:
	if bus_manager == null or board_id.is_empty() or count <= 0:
		return PackedByteArray()
	_ensure_wire_pins()
	bus_manager.note_i2c_pins(board_id, _wire_sda_pin, _wire_scl_pin)
	var ack: int = bus_manager.i2c_write(
		board_id, _wire_sda_pin, _wire_scl_pin, mpu.address,
		PackedByteArray([start_reg & 0xFF]), false, _wire_clock_hz, _get_bus_time_sec()
	)
	if ack != BusManager.I2C_ACK:
		return PackedByteArray()
	return bus_manager.i2c_read(
		board_id, _wire_sda_pin, _wire_scl_pin, mpu.address, count, true, _wire_clock_hz, _get_bus_time_sec()
	)


static func _be_int16(bytes: PackedByteArray, offset: int) -> int:
	if offset + 1 >= bytes.size():
		return 0
	var u16: int = ((int(bytes[offset]) & 0xFF) << 8) | (int(bytes[offset + 1]) & 0xFF)
	return u16 - 0x10000 if (u16 & 0x8000) != 0 else u16


# ---------------------------------------------------------------------------
# Stepper.h (2-pin and 4-pin stepper motor driver with non-blocking yielding step())
# ---------------------------------------------------------------------------
const STEPPER_SEQ_4PIN: Array = [
	[1, 0, 1, 0],
	[0, 1, 1, 0],
	[0, 1, 0, 1],
	[1, 0, 0, 1],
]
const STEPPER_SEQ_2PIN: Array = [
	[0, 1],
	[1, 1],
	[1, 0],
	[0, 0],
]
const STEPPER_VERSION_NUM: int = 5
const STEPPER_US_PER_MIN: int = 60000000


func _call_stepper_native(native: Native, values: Array, line: int) -> Variant:
	var number: int = int(values[0])
	if native == Native.STEPPER_NEW:
		var steps_per_rev: int = maxi(_convert(values[1], Type.INT, line), 1)
		var pins := PackedStringArray()
		for i: int in range(2, values.size()):
			pins.append(_find_pin(values[i], line))
		if has_error():
			return number
		var st := StepperState.new()
		st.steps_per_rev = steps_per_rev
		st.pins = pins
		st.step_number = 0
		@warning_ignore("integer_division")
		st.step_delay_us = maxi(STEPPER_US_PER_MIN / maxi(steps_per_rev * 10, 1), 1)
		st.last_step_us = 0
		st.has_stepped = false
		if number >= _steppers.size():
			_steppers.resize(number + 1)
		_steppers[number] = st
		for pid: String in pins:
			_set_pin(pid, {"mode": MODE_OUTPUT, "value": 0, "pwm": -1})
		return number
	if number < 0 or number >= _steppers.size() or _steppers[number] == null:
		return 0 if native == Native.STEPPER_VERSION else null
	var st: StepperState = _steppers[number]
	if native == Native.STEPPER_VERSION:
		return STEPPER_VERSION_NUM
	if native == Native.STEPPER_SET_SPEED:
		var rpm: int = maxi(_convert(values[1], Type.INT, line), 1)
		if not has_error():
			@warning_ignore("integer_division")
			st.step_delay_us = maxi(STEPPER_US_PER_MIN / maxi(st.steps_per_rev * rpm, 1), 1)
		return null
	if native == Native.STEPPER_STEP:
		var steps_to_move: int = _convert(values[1], Type.INT, line)
		if has_error() or steps_to_move == 0:
			return null
		if _in_interrupt:
			_fail(tr("step() cannot wait inside a function that an interrupt has called"), line)
			return null
		if not st.has_stepped:
			st.has_stepped = true
			_apply_stepper_pins(st)
			_flush_stepper_pin_hook()
		_active_stepper = st
		_stepper_steps_left = absi(steps_to_move)
		_stepper_dir = 1 if steps_to_move > 0 else -1
		_wake_us = _clock_us + st.step_delay_us
		return null
	return null


func _apply_stepper_pins(st: StepperState) -> void:
	var phase: int = st.step_number % 4
	var pattern: Array = STEPPER_SEQ_4PIN[phase] if st.pins.size() == 4 else STEPPER_SEQ_2PIN[phase]
	for i: int in st.pins.size():
		_set_pin(st.pins[i], {"mode": MODE_OUTPUT, "value": int(pattern[i]), "pwm": -1})


func _advance_active_stepper() -> void:
	var st: StepperState = _active_stepper
	if st == null or _stepper_steps_left <= 0:
		_active_stepper = null
		return
	if _stepper_dir > 0:
		st.step_number += 1
		if st.step_number >= st.steps_per_rev:
			st.step_number = 0
	else:
		if st.step_number <= 0:
			st.step_number = st.steps_per_rev
		st.step_number -= 1
	st.last_step_us = _clock_us
	_apply_stepper_pins(st)
	var pulse_len_sec: float = float(st.step_delay_us) / US_PER_SEC if st.step_delay_us < McuSimulation.SLICE_USEC else 0.0
	_flush_stepper_pin_hook(pulse_len_sec)
	_stepper_steps_left -= 1
	if _stepper_steps_left > 0:
		_wake_us = _clock_us + st.step_delay_us
	else:
		_active_stepper = null
		_wake_us = _clock_us
