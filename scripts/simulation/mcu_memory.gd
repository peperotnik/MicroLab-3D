class_name McuMemory
extends RefCounted
## How much Flash and SRAM a compiled sketch would take on the real board, and whether it fits.
##
## The code runs as bytecode here, so Flash is an estimate: what an empty sketch takes on that architecture, the
## libraries in use, and a fixed number of bytes per instruction. SRAM follows the declared types and is exact for the
## variables of the sketch. The same sketch always gives the same numbers.
## Local variables are on the stack and not counted, as in the Arduino IDE.

## Every library that draws on the SSD1306 keeps one bit per pixel in SRAM: 128 x 64 / 8.
const OLED_FRAMEBUFFER_BYTES: int = 1024
## Above this share of the SRAM too little is left for the stack.
const LOW_SRAM_RATIO: float = 0.75

## Architecture -> bytes of an empty sketch, bytes per instruction, sizes of an int and a String object, and whether
## texts and constant arrays stay in Flash. An AVR copies them to SRAM, unless a text is written as F("text").
const CORES: Dictionary = {
	"avr": {
		"flash": 444, "sram": 9, "op": 6, "int": 2, "string": 6, "const_in_flash": false,
	},
	"stm32": {
		"flash": 11000, "sram": 1100, "op": 6, "int": 4, "string": 12, "const_in_flash": true,
	},
	"esp32": {
		"flash": 230000, "sram": 21000, "op": 8, "int": 4, "string": 16, "const_in_flash": true,
	},
}
## Library -> [Flash, SRAM] in bytes on an AVR. The code for the 32-bit chips is about as large.
const LIBRARIES: Dictionary = {
	&"serial": [1100, 175],
	&"display": [10200, 230 + OLED_FRAMEBUFFER_BYTES],
	&"servo": [1500, 50],
	&"onewire": [3400, 40],
	&"ultrasonic": [320, 0],
	&"tone": [1100, 10],
	&"eeprom": [260, 0],
	&"interrupts": [320, 12],
	&"analog": [220, 1],
	&"strip": [2100, 4],
	&"wire": [1100, 160],
	&"spi": [380, 12],
	&"softserial": [1400, 96],
	&"ledcontrol": [620, 24],
	&"tm1637": [540, 12],
	&"lcd_i2c": [1250, 48],
	&"tft_spi": [4800, 96],
	&"keypad": [1350, 36],
	&"dht": [1450, 16],
	&"mpu6050": [1850, 176],
	&"stepper": [850, 0],
}

const Native := McuCompiler.Native


## Bytes that the program takes on this board, or {} when its specs do not give the size of its memory:
## { "flash_bytes", "flash_max", "sram_bytes", "sram_max" }.
static func measure(program: McuCompiler.Program, board: ComponentData) -> Dictionary:
	if not board.specs.has("flash_kb") or not board.specs.has("sram_kb"):
		return {}
	var core: Dictionary = CORES[_get_core(board)]
	var flash: int = core["flash"] + program.ops.size() * int(core["op"])
	var sram: int = core["sram"]

	var libraries: Dictionary = {}
	var texts: Dictionary = {}
	for i: int in range(program.ops.size()):
		if program.ops[i] == McuCompiler.Op.NATIVE:
			libraries[_get_library(program.args[i])] = true
		elif program.ops[i] == McuCompiler.Op.CONST and program.constants[program.args[i]] is String:
			# The compiler keeps equal texts once
			var text: String = program.constants[program.args[i]]
			texts[text] = bool(texts.get(text, true)) and program.flash_texts.has(program.args[i])
	if libraries.has(&"display"):
		libraries.erase(&"wire")
	if libraries.has(&"lcd_i2c"):
		libraries.erase(&"wire")
	if libraries.has(&"tft_spi"):
		libraries.erase(&"spi")
	if libraries.has(&"mpu6050"):
		libraries.erase(&"wire")
	for library: StringName in libraries:
		if LIBRARIES.has(library):
			flash += LIBRARIES[library][0]
			sram += LIBRARIES[library][1]
	for text: String in texts:
		var bytes: int = text.to_utf8_buffer().size() + 1
		flash += bytes
		if not core["const_in_flash"] and not texts[text]:
			sram += bytes

	for global: Dictionary in program.globals:
		var bytes: int = global["count"] * _get_size(global["type"], global["is_long"], core)
		if global["is_const"] and core["const_in_flash"]:
			flash += bytes
		else:
			sram += bytes
	return {
		"flash_bytes": flash, "flash_max": int(board.specs["flash_kb"]) * ComponentData.KB,
		"sram_bytes": sram, "sram_max": int(board.specs["sram_kb"]) * ComponentData.KB,
	}


static func _get_core(board: ComponentData) -> String:
	var arch: String = String(board.specs.get("arch", ""))
	if arch.contains("AVR"):
		return "avr"
	return "stm32" if arch.contains("ARM") else "esp32"


static func _get_size(type: McuCompiler.Type, is_long: bool, core: Dictionary) -> int:
	match type:
		McuCompiler.Type.INT:
			return 4 if is_long else int(core["int"])
		McuCompiler.Type.FLOAT:
			return 4
		McuCompiler.Type.STRING:
			return core["string"]
		McuCompiler.Type.SERVO:
			return 3
		McuCompiler.Type.DISPLAY:
			return 60
		McuCompiler.Type.STRIP:
			return 22
		McuCompiler.Type.SOFT_SERIAL:
			return 32
		McuCompiler.Type.LED_MATRIX:
			return 20
		McuCompiler.Type.TM1637:
			return 12
		McuCompiler.Type.LCD_I2C:
			return 24
		McuCompiler.Type.TFT:
			return 64
		McuCompiler.Type.KEYPAD:
			return 38
		McuCompiler.Type.DHT:
			return 18
		McuCompiler.Type.MPU6050:
			return 16
		McuCompiler.Type.STEPPER:
			return 28
		McuCompiler.Type.UINT16, McuCompiler.Type.INT16:
			return 2
		McuCompiler.Type.UINT32, McuCompiler.Type.INT32:
			return 4
	return 1


static func _get_library(native: Native) -> StringName:
	match native:
		Native.SERIAL_BEGIN, Native.SERIAL_END, Native.SERIAL_PRINT, Native.SERIAL_PRINTLN, Native.SERIAL_WRITE, \
		Native.SERIAL_AVAILABLE, Native.SERIAL_READ, Native.SERIAL_PEEK, Native.SERIAL_READ_STRING, \
		Native.SERIAL_READ_STRING_UNTIL, Native.SERIAL_PARSE_INT, Native.SERIAL_PARSE_FLOAT, \
		Native.SERIAL1_BEGIN, Native.SERIAL1_END, Native.SERIAL1_PRINT, Native.SERIAL1_PRINTLN, Native.SERIAL1_WRITE, \
		Native.SERIAL1_AVAILABLE, Native.SERIAL1_READ, Native.SERIAL1_PEEK, Native.SERIAL1_READ_STRING, \
		Native.SERIAL1_READ_STRING_UNTIL, Native.SERIAL1_PARSE_INT, Native.SERIAL1_PARSE_FLOAT:
			return &"serial"
		Native.DS18B20_READ_TEMP_C:
			return &"onewire"
		Native.HCSR04_READ_CM:
			return &"ultrasonic"
		Native.TONE, Native.NO_TONE:
			return &"tone"
		Native.ATTACH_INTERRUPT:
			return &"interrupts"
		Native.ANALOG_READ, Native.ANALOG_WRITE:
			return &"analog"
		Native.SERVO_WRITE:
			return &"servo"
		Native.OLED_CLEAR, Native.OLED_PRINT, Native.OLED_PRINTLN:
			return &"display"
	if native >= Native.EEPROM_READ and native <= Native.EEPROM_COMMIT:
		return &"eeprom"
	if native >= Native.OLED_DRAW_PIXEL and native <= Native.OLED_DISPLAY:
		return &"display"
	if native >= Native.DISPLAY_NEW and native <= Native.DISPLAY_DRAW:
		return &"display"
	if native >= Native.SERVO_NEW and native <= Native.SERVO_DETACH:
		return &"servo"
	if native >= Native.STRIP_NEW and native <= Native.STRIP_COLOR_HSV:
		return &"strip"
	if native == Native.WIRE_BEGIN or native == Native.WIRE_SET_CLOCK or (
		native >= Native.WIRE_BEGIN_TRANSMISSION and native <= Native.WIRE_END
	):
		return &"wire"
	if native >= Native.SPI_BEGIN and native <= Native.SPI_SETTINGS:
		return &"spi"
	if native >= Native.SOFT_SERIAL_NEW and native <= Native.SOFT_SERIAL_LISTEN:
		return &"softserial"
	if native >= Native.MATRIX_NEW and native <= Native.MATRIX_SCAN_LIMIT:
		return &"ledcontrol"
	if native >= Native.TM1637_NEW and native <= Native.TM1637_ENCODE_DIGIT:
		return &"tm1637"
	if native >= Native.LCD_NEW and native <= Native.LCD_NO_DISPLAY:
		return &"lcd_i2c"
	if native >= Native.TFT_NEW and native <= Native.TFT_POINT_ALIAS:
		return &"tft_spi"
	if native >= Native.KEYPAD_NEW and native <= Native.KEYPAD_SET_HOLD_TIME:
		return &"keypad"
	if native >= Native.DHT_NEW and native <= Native.DHT_HEAT_INDEX:
		return &"dht"
	if native >= Native.MPU_NEW and native <= Native.MPU_SET_GYRO_RANGE:
		return &"mpu6050"
	if native >= Native.STEPPER_NEW and native <= Native.STEPPER_VERSION:
		return &"stepper"
	return &""


static func get_flash_ratio(usage: Dictionary) -> float:
	return float(usage["flash_bytes"]) / float(usage["flash_max"])


static func get_sram_ratio(usage: Dictionary) -> float:
	return float(usage["sram_bytes"]) / float(usage["sram_max"])


## Whole percent, rounded down like in the Arduino IDE.
static func to_percent(ratio: float) -> int:
	return floori(ratio * 100.0)


static func is_low(usage: Dictionary) -> bool:
	return get_sram_ratio(usage) > LOW_SRAM_RATIO


## Why the sketch does not fit on the board, or "".
static func get_overflow_text(usage: Dictionary, board_name: String) -> String:
	if usage.is_empty():
		return ""
	if usage["flash_bytes"] > usage["flash_max"]:
		return Loc.t("The sketch is too big: it needs %s bytes, but %s has %s bytes of Flash") % [
			format_bytes(usage["flash_bytes"]), board_name, format_bytes(usage["flash_max"]),
		]
	if usage["sram_bytes"] > usage["sram_max"]:
		return Loc.t(
			"Not enough memory: global variables need %s bytes, but %s has %s bytes of SRAM."
			+ " Use shorter arrays, byte instead of int, or a board with more SRAM"
		) % [format_bytes(usage["sram_bytes"]), board_name, format_bytes(usage["sram_max"])]
	return ""


## The lines that the Arduino IDE prints after compiling, with a warning when little SRAM is left.
static func get_summary(usage: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = []
	if usage.is_empty():
		return lines
	lines.append(Loc.t("Sketch uses %s bytes (%d%%) of program storage space. Maximum is %s bytes.") % [
		format_bytes(usage["flash_bytes"]), to_percent(get_flash_ratio(usage)), format_bytes(usage["flash_max"]),
	])
	var left: int = usage["sram_max"] - usage["sram_bytes"]
	if left >= 0:
		lines.append(Loc.t(
			"Global variables use %s bytes (%d%%) of dynamic memory, leaving %s bytes for local variables."
			+ " Maximum is %s bytes."
		) % [
			format_bytes(usage["sram_bytes"]), to_percent(get_sram_ratio(usage)), format_bytes(left),
			format_bytes(usage["sram_max"]),
		])
		if is_low(usage):
			lines.append(Loc.t("[WARNING] Low memory available, stability problems may occur."))
	else:
		lines.append(Loc.t("Global variables use %s bytes (%d%%) of dynamic memory. Maximum is %s bytes.") % [
			format_bytes(usage["sram_bytes"]), to_percent(get_sram_ratio(usage)), format_bytes(usage["sram_max"]),
		])
	return lines


## 32768 -> "32,768".
static func format_bytes(bytes: int) -> String:
	var digits: String = str(bytes)
	for i: int in range(digits.length() - 3, 0, -3):
		digits = digits.insert(i, ",")
	return digits
