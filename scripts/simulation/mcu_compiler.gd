class_name McuCompiler
extends RefCounted
## Compiles an Arduino-style C subset to bytecode for McuRuntime in one pass over the tokens of McuLexer.
## Only the first problem is reported, with its tab and its 1-based line there. Until then, and in the bytecode,
## a line is one of the text that McuPreprocessor returns.
## The type of every expression is known here, so the bytecode has no types of its own: a char is an int
## until the compiler turns it into text.

## BYTE and CHAR hold 8 bits, 0 to 255 and -128 to 127. ARRAY only appears in the bytecode: the compiler
## keeps the type of the elements and the size. SERVO, DISPLAY and STRIP are the objects of the built-in
## libraries. At run time an object is only its number. The last four hold 16 or 32 bits on every board.
enum Type { VOID, INT, FLOAT, BOOL, STRING, BYTE, CHAR, ARRAY, SERVO, DISPLAY, STRIP, UINT16, INT16, UINT32, INT32, SOFT_SERIAL, LED_MATRIX, TM1637, LCD_I2C, TFT, KEYPAD, DHT, MPU6050, STEPPER }

enum Op {
	CONST,  ## push constants[arg]
	POP,
	DUP,
	LOAD_GLOBAL,  ## push globals[arg]
	LOAD_LOCAL,
	STORE_GLOBAL,  ## globals[arg] = top as Type arg2; the converted value stays on the stack
	STORE_LOCAL,
	BINARY,  ## arg = Bin
	NEGATE,
	NOT,
	CAST,  ## arg = Type
	JUMP,  ## arg = target
	JUMP_IF_FALSE,
	JUMP_IF_TRUE,
	CALL,  ## arg = function index
	RETURN,
	NATIVE,  ## arg = Native, arg2 = argument count
	STEP,  ## spends one unit of the budget; arg = line of the enclosing loop, or 0
	PASS_BEGIN,  ## around every call of loop()
	PASS_END,
	LOAD_ELEMENT,  ## array, index -> element, which is an array itself for a row
	STORE_ELEMENT,  ## array, index, value -> value as Type arg2
	DUP_PAIR,  ## a, b -> a, b, a, b
	PRE_INCREMENT,  ## array, index -> new value; arg = 1 or -1, arg2 = Type
	POST_INCREMENT,  ## array, index -> old value
	MAKE_ARRAY,  ## the values of layouts[arg] -> array
	SWITCH,  ## value -> ; jumps to switches[arg][value], or to arg2 without such a case
	TEXT,  ## turns the char or char array that is `arg` below the top into text
	BIT_NOT,
	ISR_END,  ## goes on where the interrupt came
}

enum Bin {
	ADD, SUB, MUL, DIV, MOD, EQ, NE, LT, LE, GT, GE,
	BIT_AND, BIT_OR, BIT_XOR, SHIFT_LEFT, SHIFT_RIGHT,
}

enum Native {
	PIN_MODE,
	DIGITAL_WRITE,
	DIGITAL_READ,
	ANALOG_READ,
	ANALOG_WRITE,
	MILLIS,
	DELAY,
	MAP,
	SERIAL_BEGIN,
	SERIAL_PRINT,
	SERIAL_PRINTLN,
	OLED_CLEAR,
	OLED_PRINT,
	OLED_PRINTLN,
	DS18B20_READ_TEMP_C,
	SERVO_WRITE,
	HCSR04_READ_CM,
	OLED_DRAW_PIXEL,
	OLED_DRAW_LINE,
	OLED_DRAW_RECT,
	OLED_FILL_RECT,
	OLED_FILL_ROUND_RECT,
	OLED_DRAW_CIRCLE,
	OLED_FILL_CIRCLE,
	OLED_DISPLAY,
	MIN,
	MAX,
	RANDOM,
	CONSTRAIN,
	ABS,
	MICROS,
	TONE,
	NO_TONE,
	# Functions of the built-in libraries. Those of an object get its number as the first value
	WIRE_BEGIN,
	WIRE_SET_CLOCK,
	SERVO_NEW,
	SERVO_ATTACH,
	SERVO_SET_ANGLE,
	SERVO_SET_PULSE,
	SERVO_READ,
	SERVO_ATTACHED,
	SERVO_DETACH,
	DISPLAY_NEW,
	DISPLAY_BEGIN,
	DISPLAY_CLEAR,
	DISPLAY_SHOW,
	DISPLAY_INVERT,
	DISPLAY_TEXT_SIZE,
	DISPLAY_TEXT_COLOR,
	DISPLAY_CURSOR,
	DISPLAY_PRINT,
	DISPLAY_PRINTLN,
	DISPLAY_WIDTH,
	DISPLAY_HEIGHT,
	DISPLAY_DRAW,  ## the second value is the OLED_* function that draws the same shape
	SERIAL_AVAILABLE,
	SERIAL_READ,
	SERIAL_PEEK,
	SERIAL_READ_STRING,
	SERIAL_READ_STRING_UNTIL,
	SERIAL_PARSE_INT,
	SERIAL_PARSE_FLOAT,
	DIGITAL_PIN_TO_INTERRUPT,
	ATTACH_INTERRUPT,  ## the second value is the index of the function
	DETACH_INTERRUPT,
	INTERRUPTS,
	NO_INTERRUPTS,
	EEPROM_READ,
	EEPROM_WRITE,
	EEPROM_UPDATE,
	EEPROM_LENGTH,
	EEPROM_BEGIN,
	EEPROM_COMMIT,
	STRIP_NEW,
	STRIP_BEGIN,
	STRIP_SHOW,
	STRIP_CLEAR,
	STRIP_BRIGHTNESS,
	STRIP_SET_PIXEL,
	STRIP_FILL,
	STRIP_LENGTH,
	STRIP_COLOR,
	STRIP_COLOR_HSV,
	# Wire (I2C)
	WIRE_BEGIN_TRANSMISSION,
	WIRE_END_TRANSMISSION,
	WIRE_WRITE,
	WIRE_REQUEST_FROM,
	WIRE_AVAILABLE,
	WIRE_READ,
	WIRE_PEEK,
	WIRE_ON_RECEIVE,
	WIRE_ON_REQUEST,
	WIRE_END,
	# SPI
	SPI_BEGIN,
	SPI_END,
	SPI_BEGIN_TRANSACTION,
	SPI_END_TRANSACTION,
	SPI_TRANSFER,
	SPI_TRANSFER16,
	SPI_SET_BIT_ORDER,
	SPI_SET_DATA_MODE,
	SPI_SET_CLOCK_DIVIDER,
	SPI_SETTINGS,
	# Serial extra + Serial1
	SERIAL_WRITE,
	SERIAL_END,
	SERIAL1_BEGIN,
	SERIAL1_END,
	SERIAL1_PRINT,
	SERIAL1_PRINTLN,
	SERIAL1_WRITE,
	SERIAL1_AVAILABLE,
	SERIAL1_READ,
	SERIAL1_PEEK,
	SERIAL1_READ_STRING,
	SERIAL1_READ_STRING_UNTIL,
	SERIAL1_PARSE_INT,
	SERIAL1_PARSE_FLOAT,
	# SoftwareSerial
	SOFT_SERIAL_NEW,
	SOFT_SERIAL_BEGIN,
	SOFT_SERIAL_END,
	SOFT_SERIAL_PRINT,
	SOFT_SERIAL_PRINTLN,
	SOFT_SERIAL_WRITE,
	SOFT_SERIAL_AVAILABLE,
	SOFT_SERIAL_READ,
	SOFT_SERIAL_PEEK,
	SOFT_SERIAL_READ_STRING,
	SOFT_SERIAL_READ_STRING_UNTIL,
	SOFT_SERIAL_PARSE_INT,
	SOFT_SERIAL_PARSE_FLOAT,
	SOFT_SERIAL_LISTEN,
	# LedControl (MAX7219 8x8 LED Matrix over 3-wire software SPI)
	MATRIX_NEW,
	MATRIX_SHUTDOWN,
	MATRIX_INTENSITY,
	MATRIX_CLEAR,
	MATRIX_SET_LED,
	MATRIX_SET_ROW,
	MATRIX_SET_COL,
	MATRIX_DEVICE_COUNT,
	MATRIX_SCAN_LIMIT,
	# TM1637Display (4-digit 7-segment over 2-wire CLK/DIO, non-I2C)
	TM1637_NEW,
	TM1637_BRIGHTNESS,
	TM1637_SHOW_DEC,
	TM1637_SHOW_DEC_EX,
	TM1637_SET_SEGMENTS,
	TM1637_CLEAR,
	TM1637_ENCODE_DIGIT,
	# LiquidCrystal_I2C (16x2 character LCD over I2C)
	LCD_NEW,
	LCD_INIT,
	LCD_BACKLIGHT,
	LCD_NO_BACKLIGHT,
	LCD_SET_BACKLIGHT,
	LCD_CLEAR,
	LCD_HOME,
	LCD_SET_CURSOR,
	LCD_PRINT,
	LCD_PRINTLN,
	LCD_WRITE,
	LCD_CREATE_CHAR,
	LCD_DISPLAY,
	LCD_NO_DISPLAY,
	# Adafruit_ST7735 / TFT (160x128 RGB565 color SPI TFT)
	TFT_NEW,
	TFT_INIT,
	TFT_SET_ROTATION,
	TFT_WIDTH,
	TFT_HEIGHT,
	TFT_FILL_SCREEN,
	TFT_DRAW_PIXEL,
	TFT_DRAW_LINE,
	TFT_DRAW_FAST_HLINE,
	TFT_DRAW_FAST_VLINE,
	TFT_DRAW_RECT,
	TFT_FILL_RECT,
	TFT_DRAW_ROUND_RECT,
	TFT_FILL_ROUND_RECT,
	TFT_DRAW_CIRCLE,
	TFT_FILL_CIRCLE,
	TFT_DRAW_TRIANGLE,
	TFT_FILL_TRIANGLE,
	TFT_SET_CURSOR,
	TFT_SET_TEXT_COLOR,
	TFT_SET_TEXT_SIZE,
	TFT_SET_TEXT_WRAP,
	TFT_PRINT,
	TFT_PRINTLN,
	TFT_COLOR565,
	TFT_INVERT_DISPLAY,
	TFT_BACKGROUND,
	TFT_STROKE,
	TFT_NO_STROKE,
	TFT_FILL,
	TFT_NO_FILL,
	TFT_TEXT,
	TFT_RECT_ALIAS,
	TFT_LINE_ALIAS,
	TFT_CIRCLE_ALIAS,
	TFT_POINT_ALIAS,
	# Float/math & String helpers
	ISNAN,
	STRING_LENGTH,
	STRING_CHAR_AT,
	STRING_SUBSTRING,
	STRING_INDEX_OF,
	STRING_TRIM,
	STRING_TO_INT,
	STRING_TO_FLOAT,
	STRING_EQUALS,
	STRING_FORMAT,
	# Keypad.h (4x4 matrix keypad bound to real CircuitTopology)
	KEYPAD_NEW,
	KEYPAD_GET_KEY,
	KEYPAD_GET_STATE,
	KEYPAD_SET_DEBOUNCE,
	KEYPAD_SET_HOLD_TIME,
	# DHT.h (DHT22 temperature & humidity sensor bound to CircuitSimulator)
	DHT_NEW,
	DHT_BEGIN,
	DHT_READ_TEMP,
	DHT_READ_HUMIDITY,
	DHT_HEAT_INDEX,
	# MPU6050.h (6-axis IMU routed through real Wire / BusManager I2C)
	MPU_NEW,
	MPU_INITIALIZE,
	MPU_BEGIN,
	MPU_TEST_CONNECTION,
	MPU_GET_ACCEL_X,
	MPU_GET_ACCEL_Y,
	MPU_GET_ACCEL_Z,
	MPU_GET_ROT_X,
	MPU_GET_ROT_Y,
	MPU_GET_ROT_Z,
	MPU_GET_TEMP,
	MPU_GET_ACCEL,
	MPU_GET_ROTATION,
	MPU_GET_MOTION6,
	MPU_SET_ACCEL_RANGE,
	MPU_SET_GYRO_RANGE,
	# Stepper.h (2-pin and 4-pin stepper motor driver with non-blocking yielding step())
	STEPPER_NEW,
	STEPPER_SET_SPEED,
	STEPPER_STEP,
	STEPPER_VERSION,
}

## Name -> [Native, fewest arguments, most arguments].
const NATIVES: Dictionary = {
	"pinMode": [Native.PIN_MODE, 2, 2],
	"digitalWrite": [Native.DIGITAL_WRITE, 2, 2],
	"digitalRead": [Native.DIGITAL_READ, 1, 1],
	"analogRead": [Native.ANALOG_READ, 1, 1],
	"analogWrite": [Native.ANALOG_WRITE, 2, 2],
	"millis": [Native.MILLIS, 0, 0],
	"delay": [Native.DELAY, 1, 1],
	"map": [Native.MAP, 5, 5],
	"Serial.begin": [Native.SERIAL_BEGIN, 1, 1],
	"Serial.print": [Native.SERIAL_PRINT, 1, 1],
	"Serial.println": [Native.SERIAL_PRINTLN, 0, 1],
	"oled.clear": [Native.OLED_CLEAR, 0, 0],
	"oled.print": [Native.OLED_PRINT, 2, 2],
	"oled.println": [Native.OLED_PRINTLN, 1, 1],
	"ds18b20.readTempC": [Native.DS18B20_READ_TEMP_C, 1, 1],
	"servo.write": [Native.SERVO_WRITE, 2, 2],
	"hcsr04.readCm": [Native.HCSR04_READ_CM, 2, 2],
	"oled.drawPixel": [Native.OLED_DRAW_PIXEL, 3, 3],
	"oled.drawLine": [Native.OLED_DRAW_LINE, 5, 5],
	"oled.drawRect": [Native.OLED_DRAW_RECT, 5, 5],
	"oled.fillRect": [Native.OLED_FILL_RECT, 5, 5],
	"oled.fillRoundRect": [Native.OLED_FILL_ROUND_RECT, 6, 6],
	"oled.drawCircle": [Native.OLED_DRAW_CIRCLE, 4, 4],
	"oled.fillCircle": [Native.OLED_FILL_CIRCLE, 4, 4],
	"oled.display": [Native.OLED_DISPLAY, 0, 0],
	"min": [Native.MIN, 2, 2],
	"max": [Native.MAX, 2, 2],
	"random": [Native.RANDOM, 1, 2],
	"constrain": [Native.CONSTRAIN, 3, 3],
	"abs": [Native.ABS, 1, 1],
	"micros": [Native.MICROS, 0, 0],
	"tone": [Native.TONE, 2, 3],
	"noTone": [Native.NO_TONE, 1, 1],
	"Wire.begin": [Native.WIRE_BEGIN, 0, 3],
	"Wire.end": [Native.WIRE_END, 0, 0],
	"Wire.setClock": [Native.WIRE_SET_CLOCK, 1, 1],
	"Wire.beginTransmission": [Native.WIRE_BEGIN_TRANSMISSION, 1, 1],
	"Wire.endTransmission": [Native.WIRE_END_TRANSMISSION, 0, 1],
	"Wire.write": [Native.WIRE_WRITE, 1, 2],
	"Wire.requestFrom": [Native.WIRE_REQUEST_FROM, 2, 3],
	"Wire.available": [Native.WIRE_AVAILABLE, 0, 0],
	"Wire.read": [Native.WIRE_READ, 0, 0],
	"Wire.peek": [Native.WIRE_PEEK, 0, 0],
	"Wire.onReceive": [Native.WIRE_ON_RECEIVE, 1, 1],
	"Wire.onRequest": [Native.WIRE_ON_REQUEST, 1, 1],
	"SPI.begin": [Native.SPI_BEGIN, 0, 4],
	"SPI.end": [Native.SPI_END, 0, 0],
	"SPI.beginTransaction": [Native.SPI_BEGIN_TRANSACTION, 0, 3],
	"SPI.endTransaction": [Native.SPI_END_TRANSACTION, 0, 0],
	"SPI.transfer": [Native.SPI_TRANSFER, 1, 1],
	"SPI.transfer16": [Native.SPI_TRANSFER16, 1, 1],
	"SPI.setBitOrder": [Native.SPI_SET_BIT_ORDER, 1, 1],
	"SPI.setDataMode": [Native.SPI_SET_DATA_MODE, 1, 1],
	"SPI.setClockDivider": [Native.SPI_SET_CLOCK_DIVIDER, 1, 1],
	"SPISettings": [Native.SPI_SETTINGS, 0, 3],
	"Serial.write": [Native.SERIAL_WRITE, 1, 2],
	"Serial.end": [Native.SERIAL_END, 0, 0],
	"Serial.available": [Native.SERIAL_AVAILABLE, 0, 0],
	"Serial.read": [Native.SERIAL_READ, 0, 0],
	"Serial.peek": [Native.SERIAL_PEEK, 0, 0],
	"Serial.readString": [Native.SERIAL_READ_STRING, 0, 0],
	"Serial.readStringUntil": [Native.SERIAL_READ_STRING_UNTIL, 1, 1],
	"Serial.parseInt": [Native.SERIAL_PARSE_INT, 0, 0],
	"Serial.parseFloat": [Native.SERIAL_PARSE_FLOAT, 0, 0],
	"Serial1.begin": [Native.SERIAL1_BEGIN, 1, 4],
	"Serial1.end": [Native.SERIAL1_END, 0, 0],
	"Serial1.print": [Native.SERIAL1_PRINT, 1, 1],
	"Serial1.println": [Native.SERIAL1_PRINTLN, 0, 1],
	"Serial1.write": [Native.SERIAL1_WRITE, 1, 2],
	"Serial1.available": [Native.SERIAL1_AVAILABLE, 0, 0],
	"Serial1.read": [Native.SERIAL1_READ, 0, 0],
	"Serial1.peek": [Native.SERIAL1_PEEK, 0, 0],
	"Serial1.readString": [Native.SERIAL1_READ_STRING, 0, 0],
	"Serial1.readStringUntil": [Native.SERIAL1_READ_STRING_UNTIL, 1, 1],
	"Serial1.parseInt": [Native.SERIAL1_PARSE_INT, 0, 0],
	"Serial1.parseFloat": [Native.SERIAL1_PARSE_FLOAT, 0, 0],
	"digitalPinToInterrupt": [Native.DIGITAL_PIN_TO_INTERRUPT, 1, 1],
	"attachInterrupt": [Native.ATTACH_INTERRUPT, 3, 3],
	"detachInterrupt": [Native.DETACH_INTERRUPT, 1, 1],
	"interrupts": [Native.INTERRUPTS, 0, 0],
	"noInterrupts": [Native.NO_INTERRUPTS, 0, 0],
	"EEPROM.read": [Native.EEPROM_READ, 1, 1],
	"EEPROM.write": [Native.EEPROM_WRITE, 2, 2],
	"EEPROM.update": [Native.EEPROM_UPDATE, 2, 2],
	"EEPROM.length": [Native.EEPROM_LENGTH, 0, 0],
	# Only the ESP32 needs these two. The AVR and STM32 write at once, and so does the workshop on every board
	"EEPROM.begin": [Native.EEPROM_BEGIN, 0, 1],
	"EEPROM.commit": [Native.EEPROM_COMMIT, 0, 0],
	"isnan": [Native.ISNAN, 1, 1],
}
## Object without a class of its own -> the header that brings it.
const OBJECT_HEADERS: Dictionary = {
	"Wire": "Wire.h",
	"SPI": "SPI.h",
	"EEPROM": "EEPROM.h",
}
## Standalone built-in function -> the header that brings it.
const FUNCTION_HEADERS: Dictionary = {
	"SPISettings": "SPI.h",
}
## Built-ins that take a callback function name without (): Native -> [argument index, expected param count, caller name].
const CALLBACK_ARGUMENTS: Dictionary = {
	Native.ATTACH_INTERRUPT: [1, 0, "attachInterrupt"],
	Native.WIRE_ON_RECEIVE: [0, 1, "Wire.onReceive"],
	Native.WIRE_ON_REQUEST: [0, 0, "Wire.onRequest"],
}

## Name of a library class -> its type and the header that brings it.
const CLASSES: Dictionary = {
	"Servo": [Type.SERVO, "Servo.h"],
	"Adafruit_SSD1306": [Type.DISPLAY, "Adafruit_SSD1306.h"],
	"Adafruit_NeoPixel": [Type.STRIP, "Adafruit_NeoPixel.h"],
	"SoftwareSerial": [Type.SOFT_SERIAL, "SoftwareSerial.h"],
	"LedControl": [Type.LED_MATRIX, "LedControl.h"],
	"TM1637Display": [Type.TM1637, "TM1637Display.h"],
	"LiquidCrystal_I2C": [Type.LCD_I2C, "LiquidCrystal_I2C.h"],
	"Adafruit_ST7735": [Type.TFT, "Adafruit_ST7735.h"],
	"TFT": [Type.TFT, "TFT.h"],
	"Keypad": [Type.KEYPAD, "Keypad.h"],
	"DHT": [Type.DHT, "DHT.h"],
	"MPU6050": [Type.MPU6050, "MPU6050.h"],
	"Stepper": [Type.STEPPER, "Stepper.h"],
}
## Functions of the objects, as in NATIVES. A fourth entry is passed on as the second value.
const METHODS: Dictionary = {
	Type.SERVO: {
		"attach": [Native.SERVO_ATTACH, 1, 3],
		"write": [Native.SERVO_SET_ANGLE, 1, 1],
		"writeMicroseconds": [Native.SERVO_SET_PULSE, 1, 1],
		"read": [Native.SERVO_READ, 0, 0],
		"attached": [Native.SERVO_ATTACHED, 0, 0],
		"detach": [Native.SERVO_DETACH, 0, 0],
	},
	Type.DISPLAY: {
		"begin": [Native.DISPLAY_BEGIN, 0, 4],
		"clearDisplay": [Native.DISPLAY_CLEAR, 0, 0],
		"display": [Native.DISPLAY_SHOW, 0, 0],
		"invertDisplay": [Native.DISPLAY_INVERT, 1, 1],
		"setTextSize": [Native.DISPLAY_TEXT_SIZE, 1, 1],
		"setTextColor": [Native.DISPLAY_TEXT_COLOR, 1, 2],
		"setCursor": [Native.DISPLAY_CURSOR, 2, 2],
		"print": [Native.DISPLAY_PRINT, 1, 1],
		"println": [Native.DISPLAY_PRINTLN, 0, 1],
		"width": [Native.DISPLAY_WIDTH, 0, 0],
		"height": [Native.DISPLAY_HEIGHT, 0, 0],
		"drawPixel": [Native.DISPLAY_DRAW, 3, 3, Native.OLED_DRAW_PIXEL],
		"drawLine": [Native.DISPLAY_DRAW, 5, 5, Native.OLED_DRAW_LINE],
		"drawRect": [Native.DISPLAY_DRAW, 5, 5, Native.OLED_DRAW_RECT],
		"fillRect": [Native.DISPLAY_DRAW, 5, 5, Native.OLED_FILL_RECT],
		"fillRoundRect": [Native.DISPLAY_DRAW, 6, 6, Native.OLED_FILL_ROUND_RECT],
		"drawCircle": [Native.DISPLAY_DRAW, 4, 4, Native.OLED_DRAW_CIRCLE],
		"fillCircle": [Native.DISPLAY_DRAW, 4, 4, Native.OLED_FILL_CIRCLE],
	},
	Type.STRIP: {
		"begin": [Native.STRIP_BEGIN, 0, 0],
		"show": [Native.STRIP_SHOW, 0, 0],
		"clear": [Native.STRIP_CLEAR, 0, 0],
		"setBrightness": [Native.STRIP_BRIGHTNESS, 1, 1],
		"setPixelColor": [Native.STRIP_SET_PIXEL, 2, 4],
		"fill": [Native.STRIP_FILL, 0, 3],
		"numPixels": [Native.STRIP_LENGTH, 0, 0],
		"Color": [Native.STRIP_COLOR, 3, 3],
		"ColorHSV": [Native.STRIP_COLOR_HSV, 1, 3],
	},
	Type.SOFT_SERIAL: {
		"begin": [Native.SOFT_SERIAL_BEGIN, 1, 1],
		"end": [Native.SOFT_SERIAL_END, 0, 0],
		"print": [Native.SOFT_SERIAL_PRINT, 1, 1],
		"println": [Native.SOFT_SERIAL_PRINTLN, 0, 1],
		"write": [Native.SOFT_SERIAL_WRITE, 1, 2],
		"available": [Native.SOFT_SERIAL_AVAILABLE, 0, 0],
		"read": [Native.SOFT_SERIAL_READ, 0, 0],
		"peek": [Native.SOFT_SERIAL_PEEK, 0, 0],
		"readString": [Native.SOFT_SERIAL_READ_STRING, 0, 0],
		"readStringUntil": [Native.SOFT_SERIAL_READ_STRING_UNTIL, 1, 1],
		"parseInt": [Native.SOFT_SERIAL_PARSE_INT, 0, 0],
		"parseFloat": [Native.SOFT_SERIAL_PARSE_FLOAT, 0, 0],
		"listen": [Native.SOFT_SERIAL_LISTEN, 0, 0],
	},
	Type.LED_MATRIX: {
		"shutdown": [Native.MATRIX_SHUTDOWN, 2, 2],
		"setIntensity": [Native.MATRIX_INTENSITY, 2, 2],
		"clearDisplay": [Native.MATRIX_CLEAR, 1, 1],
		"setLed": [Native.MATRIX_SET_LED, 4, 4],
		"setRow": [Native.MATRIX_SET_ROW, 3, 3],
		"setColumn": [Native.MATRIX_SET_COL, 3, 3],
		"getDeviceCount": [Native.MATRIX_DEVICE_COUNT, 0, 0],
		"setScanLimit": [Native.MATRIX_SCAN_LIMIT, 2, 2],
	},
	Type.TM1637: {
		"setBrightness": [Native.TM1637_BRIGHTNESS, 1, 2],
		"showNumberDec": [Native.TM1637_SHOW_DEC, 1, 4],
		"showNumberDecEx": [Native.TM1637_SHOW_DEC_EX, 1, 5],
		"setSegments": [Native.TM1637_SET_SEGMENTS, 1, 3],
		"clear": [Native.TM1637_CLEAR, 0, 0],
		"encodeDigit": [Native.TM1637_ENCODE_DIGIT, 1, 1],
	},
	Type.LCD_I2C: {
		"init": [Native.LCD_INIT, 0, 0],
		"begin": [Native.LCD_INIT, 0, 2],
		"backlight": [Native.LCD_BACKLIGHT, 0, 0],
		"noBacklight": [Native.LCD_NO_BACKLIGHT, 0, 0],
		"setBacklight": [Native.LCD_SET_BACKLIGHT, 1, 1],
		"clear": [Native.LCD_CLEAR, 0, 0],
		"home": [Native.LCD_HOME, 0, 0],
		"setCursor": [Native.LCD_SET_CURSOR, 2, 2],
		"print": [Native.LCD_PRINT, 1, 1],
		"println": [Native.LCD_PRINTLN, 0, 1],
		"write": [Native.LCD_WRITE, 1, 1],
		"createChar": [Native.LCD_CREATE_CHAR, 2, 2],
		"display": [Native.LCD_DISPLAY, 0, 0],
		"noDisplay": [Native.LCD_NO_DISPLAY, 0, 0],
	},
	Type.TFT: {
		"initR": [Native.TFT_INIT, 0, 1],
		"initB": [Native.TFT_INIT, 0, 0],
		"begin": [Native.TFT_INIT, 0, 1],
		"setRotation": [Native.TFT_SET_ROTATION, 1, 1],
		"width": [Native.TFT_WIDTH, 0, 0],
		"height": [Native.TFT_HEIGHT, 0, 0],
		"fillScreen": [Native.TFT_FILL_SCREEN, 1, 1],
		"drawPixel": [Native.TFT_DRAW_PIXEL, 3, 3],
		"drawLine": [Native.TFT_DRAW_LINE, 5, 5],
		"drawFastHLine": [Native.TFT_DRAW_FAST_HLINE, 4, 4],
		"drawFastVLine": [Native.TFT_DRAW_FAST_VLINE, 4, 4],
		"drawRect": [Native.TFT_DRAW_RECT, 5, 5],
		"fillRect": [Native.TFT_FILL_RECT, 5, 5],
		"drawRoundRect": [Native.TFT_DRAW_ROUND_RECT, 6, 6],
		"fillRoundRect": [Native.TFT_FILL_ROUND_RECT, 6, 6],
		"drawCircle": [Native.TFT_DRAW_CIRCLE, 4, 4],
		"fillCircle": [Native.TFT_FILL_CIRCLE, 4, 4],
		"drawTriangle": [Native.TFT_DRAW_TRIANGLE, 7, 7],
		"fillTriangle": [Native.TFT_FILL_TRIANGLE, 7, 7],
		"setCursor": [Native.TFT_SET_CURSOR, 2, 2],
		"setTextColor": [Native.TFT_SET_TEXT_COLOR, 1, 2],
		"setTextSize": [Native.TFT_SET_TEXT_SIZE, 1, 1],
		"setTextWrap": [Native.TFT_SET_TEXT_WRAP, 1, 1],
		"print": [Native.TFT_PRINT, 1, 1],
		"println": [Native.TFT_PRINTLN, 0, 1],
		"color565": [Native.TFT_COLOR565, 3, 3],
		"invertDisplay": [Native.TFT_INVERT_DISPLAY, 1, 1],
		"background": [Native.TFT_BACKGROUND, 1, 3],
		"stroke": [Native.TFT_STROKE, 3, 3],
		"noStroke": [Native.TFT_NO_STROKE, 0, 0],
		"fill": [Native.TFT_FILL, 3, 3],
		"noFill": [Native.TFT_NO_FILL, 0, 0],
		"text": [Native.TFT_TEXT, 3, 3],
		"rect": [Native.TFT_RECT_ALIAS, 4, 4],
		"line": [Native.TFT_LINE_ALIAS, 4, 4],
		"circle": [Native.TFT_CIRCLE_ALIAS, 3, 3],
		"point": [Native.TFT_POINT_ALIAS, 2, 2],
	},
	Type.KEYPAD: {
		"getKey": [Native.KEYPAD_GET_KEY, 0, 0],
		"getState": [Native.KEYPAD_GET_STATE, 0, 0],
		"setDebounceTime": [Native.KEYPAD_SET_DEBOUNCE, 1, 1],
		"setHoldTime": [Native.KEYPAD_SET_HOLD_TIME, 1, 1],
	},
	Type.DHT: {
		"begin": [Native.DHT_BEGIN, 0, 1],
		"readTemperature": [Native.DHT_READ_TEMP, 0, 2],
		"readHumidity": [Native.DHT_READ_HUMIDITY, 0, 1],
		"computeHeatIndex": [Native.DHT_HEAT_INDEX, 2, 3],
	},
	Type.MPU6050: {
		"initialize": [Native.MPU_INITIALIZE, 0, 0],
		"begin": [Native.MPU_BEGIN, 0, 0],
		"testConnection": [Native.MPU_TEST_CONNECTION, 0, 0],
		"getAccelerationX": [Native.MPU_GET_ACCEL_X, 0, 0],
		"getAccelerationY": [Native.MPU_GET_ACCEL_Y, 0, 0],
		"getAccelerationZ": [Native.MPU_GET_ACCEL_Z, 0, 0],
		"getRotationX": [Native.MPU_GET_ROT_X, 0, 0],
		"getRotationY": [Native.MPU_GET_ROT_Y, 0, 0],
		"getRotationZ": [Native.MPU_GET_ROT_Z, 0, 0],
		"getTemperature": [Native.MPU_GET_TEMP, 0, 0],
		"getAcceleration": [Native.MPU_GET_ACCEL, 3, 3],
		"getRotation": [Native.MPU_GET_ROTATION, 3, 3],
		"getMotion6": [Native.MPU_GET_MOTION6, 6, 6],
		"setFullScaleAccelRange": [Native.MPU_SET_ACCEL_RANGE, 1, 1],
		"setFullScaleGyroRange": [Native.MPU_SET_GYRO_RANGE, 1, 1],
	},
	Type.STEPPER: {
		"setSpeed": [Native.STEPPER_SET_SPEED, 1, 1],
		"step": [Native.STEPPER_STEP, 1, 1],
		"version": [Native.STEPPER_VERSION, 0, 0],
	},
}
## Methods available on String variables and string expressions (separate from library objects).
const STRING_METHODS: Dictionary = {
	"length": [Native.STRING_LENGTH, 0, 0],
	"charAt": [Native.STRING_CHAR_AT, 1, 1],
	"substring": [Native.STRING_SUBSTRING, 1, 2],
	"indexOf": [Native.STRING_INDEX_OF, 1, 2],
	"trim": [Native.STRING_TRIM, 0, 0],
	"toInt": [Native.STRING_TO_INT, 0, 0],
	"toFloat": [Native.STRING_TO_FLOAT, 0, 0],
	"equals": [Native.STRING_EQUALS, 1, 1],
}
## MPU6050 out-parameter methods that accept `&var` arguments ONLY inside these specific calls.
const MPU_OUT_METHODS: Dictionary = {
	Native.MPU_GET_ACCEL: 3,
	Native.MPU_GET_ROTATION: 3,
	Native.MPU_GET_MOTION6: 6,
}
## Those that also work without an object, as in Adafruit_NeoPixel::Color(255, 0, 0).
const STATIC_METHODS: Dictionary = {
	Type.STRIP: ["Color", "ColorHSV"],
	Type.TFT: ["color565"],
}
## Place of the I2C bus among the arguments of an Adafruit_SSD1306: width, height, &Wire, reset pin and two
## bus speeds.
const DISPLAY_WIRE_ARGUMENT: int = 2
const DISPLAY_MAX_ARGUMENTS: int = 6
const MAX_SERVOS: int = 48
## An Adafruit_NeoPixel takes the number of LEDs, the pin and the type of the LEDs.
const STRIP_MIN_ARGUMENTS: int = 2
const STRIP_MAX_ARGUMENTS: int = 3
## Red, green and blue.
const BYTES_PER_PIXEL: int = 3
## What #ifdef finds without a #define, next to LED_BUILTIN on the boards that have one.
const KNOWN_MACROS: PackedStringArray = [
	"ARDUINO", "HIGH", "LOW", "INPUT", "OUTPUT", "INPUT_PULLUP", "RISING", "FALLING", "CHANGE",
]
## Type of the result, for the built-in functions that always have the same one.
const NATIVE_TYPES: Dictionary = {
	Native.DIGITAL_READ: Type.INT,
	Native.ANALOG_READ: Type.INT,
	Native.MILLIS: Type.INT,
	Native.MICROS: Type.INT,
	Native.MAP: Type.INT,
	Native.RANDOM: Type.INT,
	Native.DS18B20_READ_TEMP_C: Type.FLOAT,
	Native.HCSR04_READ_CM: Type.FLOAT,
	Native.SERVO_ATTACH: Type.INT,
	Native.SERVO_READ: Type.INT,
	Native.SERVO_ATTACHED: Type.BOOL,
	Native.DISPLAY_BEGIN: Type.BOOL,
	Native.DISPLAY_WIDTH: Type.INT,
	Native.DISPLAY_HEIGHT: Type.INT,
	Native.SERIAL_AVAILABLE: Type.INT,
	Native.SERIAL_READ: Type.INT,
	Native.SERIAL_PEEK: Type.INT,
	Native.SERIAL_READ_STRING: Type.STRING,
	Native.SERIAL_READ_STRING_UNTIL: Type.STRING,
	Native.SERIAL_PARSE_INT: Type.INT,
	Native.SERIAL_PARSE_FLOAT: Type.FLOAT,
	Native.DIGITAL_PIN_TO_INTERRUPT: Type.INT,
	Native.EEPROM_READ: Type.BYTE,
	Native.EEPROM_LENGTH: Type.INT,
	Native.EEPROM_BEGIN: Type.BOOL,
	Native.EEPROM_COMMIT: Type.BOOL,
	Native.STRIP_LENGTH: Type.INT,
	Native.STRIP_COLOR: Type.INT,
	Native.STRIP_COLOR_HSV: Type.INT,
	Native.WIRE_END_TRANSMISSION: Type.INT,
	Native.WIRE_WRITE: Type.INT,
	Native.WIRE_REQUEST_FROM: Type.INT,
	Native.WIRE_AVAILABLE: Type.INT,
	Native.WIRE_READ: Type.INT,
	Native.WIRE_PEEK: Type.INT,
	Native.SPI_TRANSFER: Type.BYTE,
	Native.SPI_TRANSFER16: Type.UINT16,
	Native.SPI_SETTINGS: Type.INT,
	Native.SERIAL_WRITE: Type.INT,
	Native.SERIAL1_WRITE: Type.INT,
	Native.SERIAL1_AVAILABLE: Type.INT,
	Native.SERIAL1_READ: Type.INT,
	Native.SERIAL1_PEEK: Type.INT,
	Native.SERIAL1_READ_STRING: Type.STRING,
	Native.SERIAL1_READ_STRING_UNTIL: Type.STRING,
	Native.SERIAL1_PARSE_INT: Type.INT,
	Native.SERIAL1_PARSE_FLOAT: Type.FLOAT,
	Native.SOFT_SERIAL_WRITE: Type.INT,
	Native.SOFT_SERIAL_AVAILABLE: Type.INT,
	Native.SOFT_SERIAL_READ: Type.INT,
	Native.SOFT_SERIAL_PEEK: Type.INT,
	Native.SOFT_SERIAL_READ_STRING: Type.STRING,
	Native.SOFT_SERIAL_READ_STRING_UNTIL: Type.STRING,
	Native.SOFT_SERIAL_PARSE_INT: Type.INT,
	Native.SOFT_SERIAL_PARSE_FLOAT: Type.FLOAT,
	Native.SOFT_SERIAL_LISTEN: Type.BOOL,
	Native.MATRIX_DEVICE_COUNT: Type.INT,
	Native.TM1637_ENCODE_DIGIT: Type.BYTE,
	Native.LCD_WRITE: Type.INT,
	Native.TFT_WIDTH: Type.INT,
	Native.TFT_HEIGHT: Type.INT,
	Native.TFT_COLOR565: Type.UINT16,
	Native.ISNAN: Type.BOOL,
	Native.STRING_LENGTH: Type.INT,
	Native.STRING_CHAR_AT: Type.CHAR,
	Native.STRING_SUBSTRING: Type.STRING,
	Native.STRING_INDEX_OF: Type.INT,
	Native.STRING_TO_INT: Type.INT,
	Native.STRING_TO_FLOAT: Type.FLOAT,
	Native.STRING_EQUALS: Type.BOOL,
	Native.STRING_FORMAT: Type.STRING,
	Native.KEYPAD_GET_KEY: Type.CHAR,
	Native.KEYPAD_GET_STATE: Type.INT,
	Native.DHT_READ_TEMP: Type.FLOAT,
	Native.DHT_READ_HUMIDITY: Type.FLOAT,
	Native.DHT_HEAT_INDEX: Type.FLOAT,
	Native.MPU_BEGIN: Type.BOOL,
	Native.MPU_TEST_CONNECTION: Type.BOOL,
	Native.MPU_GET_ACCEL_X: Type.INT16,
	Native.MPU_GET_ACCEL_Y: Type.INT16,
	Native.MPU_GET_ACCEL_Z: Type.INT16,
	Native.MPU_GET_ROT_X: Type.INT16,
	Native.MPU_GET_ROT_Y: Type.INT16,
	Native.MPU_GET_ROT_Z: Type.INT16,
	Native.MPU_GET_TEMP: Type.INT16,
	Native.STEPPER_VERSION: Type.INT,
}
## Position of the argument that is shown as text, where a char is a character and not a number.
const TEXT_ARGUMENTS: Dictionary = {
	Native.SERIAL_PRINT: 0,
	Native.SERIAL_PRINTLN: 0,
	Native.SERIAL1_PRINT: 0,
	Native.SERIAL1_PRINTLN: 0,
	Native.SOFT_SERIAL_PRINT: 0,
	Native.SOFT_SERIAL_PRINTLN: 0,
	Native.OLED_PRINT: 1,
	Native.OLED_PRINTLN: 0,
	Native.DISPLAY_PRINT: 0,
	Native.DISPLAY_PRINTLN: 0,
	Native.LCD_PRINT: 0,
	Native.LCD_PRINTLN: 0,
	Native.TFT_PRINT: 0,
	Native.TFT_PRINTLN: 0,
	Native.TFT_TEXT: 0,
	Native.STRING_INDEX_OF: 0,
	Native.STRING_EQUALS: 0,
}
## Built-in functions with everyday names. A sketch may use these names for its own functions and
## variables, as sketches written before they were built in do.
const REPLACEABLE_NATIVES: PackedStringArray = [
	"min", "max", "random", "constrain", "abs", "micros", "tone", "noTone", "interrupts", "noInterrupts",
]

const CONSTANTS: Dictionary = {
	"true": true,
	"false": false,
	"HIGH": 1,
	"LOW": 0,
	"INPUT": 0,
	"OUTPUT": 1,
	"INPUT_PULLUP": 2,
	# Modes of attachInterrupt(), next to LOW, and the result of digitalPinToInterrupt() for other pins
	"CHANGE": 1,
	"FALLING": 2,
	"RISING": 3,
	"NOT_AN_INTERRUPT": -1,
	# Pixel colors, with the names that Adafruit's SSD1306 library uses
	"BLACK": 0,
	"WHITE": 1,
	"SSD1306_BLACK": 0,
	"SSD1306_WHITE": 1,
	"SSD1306_INVERSE": 2,
	# Supply of the display, for begin()
	"SSD1306_EXTERNALVCC": 1,
	"SSD1306_SWITCHCAPVCC": 2,
	# Order of the colors and speed of the data, for an Adafruit_NeoPixel
	"NEO_RGB": 0x06,
	"NEO_GRB": 0x52,
	"NEO_RGBW": 0xC6,
	"NEO_KHZ800": 0x0000,
	"NEO_KHZ400": 0x0100,
	# SPI bit order, modes and clock dividers
	"MSBFIRST": 1,
	"LSBFIRST": 0,
	"SPI_MODE0": 0,
	"SPI_MODE1": 1,
	"SPI_MODE2": 2,
	"SPI_MODE3": 3,
	"SPI_CLOCK_DIV2": 2,
	"SPI_CLOCK_DIV4": 4,
	"SPI_CLOCK_DIV8": 8,
	"SPI_CLOCK_DIV16": 16,
	"SPI_CLOCK_DIV32": 32,
	"SPI_CLOCK_DIV64": 64,
	"SPI_CLOCK_DIV128": 128,
	# Hardware UART config constant (ESP32 / Arduino Serial1.begin)
	"SERIAL_8N1": 6,
	# TM1637Display 7-segment bitmask constants
	"SEG_A": 0x01,
	"SEG_B": 0x02,
	"SEG_C": 0x04,
	"SEG_D": 0x08,
	"SEG_E": 0x10,
	"SEG_F": 0x20,
	"SEG_G": 0x40,
	"SEG_DP": 0x80,
	# ST7735 / ST77XX RGB565 color & init constants
	"ST77XX_BLACK": 0x0000,
	"ST77XX_WHITE": 0xFFFF,
	"ST77XX_RED": 0xF800,
	"ST77XX_GREEN": 0x07E0,
	"ST77XX_BLUE": 0x001F,
	"ST77XX_CYAN": 0x07FF,
	"ST77XX_MAGENTA": 0xF81F,
	"ST77XX_YELLOW": 0xFFE0,
	"ST77XX_ORANGE": 0xFC00,
	"ST7735_BLACK": 0x0000,
	"ST7735_WHITE": 0xFFFF,
	"ST7735_RED": 0xF800,
	"ST7735_GREEN": 0x07E0,
	"ST7735_BLUE": 0x001F,
	"ST7735_CYAN": 0x07FF,
	"ST7735_MAGENTA": 0xF81F,
	"ST7735_YELLOW": 0xFFE0,
	"ST7735_ORANGE": 0xFC00,
	"INITR_GREENTAB": 0x00,
	"INITR_REDTAB": 0x01,
	"INITR_BLACKTAB": 0x02,
	"INITR_18GREENTAB": 0x00,
	"INITR_18REDTAB": 0x01,
	"INITR_18BLACKTAB": 0x02,
	"INITR_MINI160x80": 0x04,
	# Float NaN constant
	"NAN": NAN,
	# Keypad.h constants
	"NO_KEY": 0,
	"IDLE": 0,
	"PRESSED": 1,
	"HOLD": 2,
	"RELEASED": 3,
	# DHT.h sensor type constants
	"DHT11": 11,
	"DHT22": 22,
	"AM2302": 22,
	# MPU6050.h I2C address & full-scale range constants
	"MPU6050_DEFAULT_ADDRESS": 0x68,
	"MPU6050_ADDRESS_AD0_LOW": 0x68,
	"MPU6050_ADDRESS_AD0_HIGH": 0x69,
	"MPU6050_ACCEL_FS_2": 0,
	"MPU6050_ACCEL_FS_4": 1,
	"MPU6050_ACCEL_FS_8": 2,
	"MPU6050_ACCEL_FS_16": 3,
	"MPU6050_GYRO_FS_250": 0,
	"MPU6050_GYRO_FS_500": 1,
	"MPU6050_GYRO_FS_1000": 2,
	"MPU6050_GYRO_FS_2000": 3,
}

## int and long are 64-bit here. The types with their size in the name wrap around like the real ones.
const TYPES: Dictionary = {
	"void": Type.VOID,
	"int": Type.INT,
	"long": Type.INT,
	"unsigned": Type.INT,
	"float": Type.FLOAT,
	"bool": Type.BOOL,
	"String": Type.STRING,
	"byte": Type.BYTE,
	"uint8_t": Type.BYTE,
	"char": Type.CHAR,
	"uint16_t": Type.UINT16,
	"int16_t": Type.INT16,
	"uint32_t": Type.UINT32,
	"int32_t": Type.INT32,
}
const DEFAULTS: Dictionary = {
	Type.INT: 0, Type.FLOAT: 0.0, Type.BOOL: false, Type.STRING: "", Type.BYTE: 0, Type.CHAR: 0,
	Type.UINT16: 0, Type.INT16: 0, Type.UINT32: 0, Type.INT32: 0,
}
## What sizeof() returns, as on the 32-bit boards.
const SIZES: Dictionary = {
	Type.INT: 4, Type.FLOAT: 4, Type.BOOL: 1, Type.STRING: 12, Type.BYTE: 1, Type.CHAR: 1,
	Type.UINT16: 2, Type.INT16: 2, Type.UINT32: 4, Type.INT32: 4,
}
const TYPE_NAMES: Dictionary = {
	Type.INT: "int", Type.FLOAT: "float", Type.BOOL: "bool", Type.STRING: "String",
	Type.BYTE: "byte", Type.CHAR: "char",
	Type.UINT16: "uint16_t", Type.INT16: "int16_t", Type.UINT32: "uint32_t", Type.INT32: "int32_t",
}
const KEYWORDS: PackedStringArray = [
	"if", "else", "for", "while", "break", "continue", "return", "const", "true", "false",
	"switch", "case", "default", "sizeof", "volatile",
]
const UNSUPPORTED: PackedStringArray = [
	"do", "goto", "static", "struct", "class", "enum", "typedef", "new", "delete", "auto",
]
const PRECEDENCE: Dictionary = {
	"||": 1, "&&": 2, "|": 3, "^": 4, "&": 5, "==": 6, "!=": 6, "<": 7, "<=": 7, ">": 7, ">=": 7,
	"<<": 8, ">>": 8, "+": 9, "-": 9, "*": 10, "/": 10, "%": 10,
}
const BINARY: Dictionary = {
	"+": Bin.ADD, "-": Bin.SUB, "*": Bin.MUL, "/": Bin.DIV, "%": Bin.MOD,
	"==": Bin.EQ, "!=": Bin.NE, "<": Bin.LT, "<=": Bin.LE, ">": Bin.GT, ">=": Bin.GE,
	"&": Bin.BIT_AND, "|": Bin.BIT_OR, "^": Bin.BIT_XOR, "<<": Bin.SHIFT_LEFT, ">>": Bin.SHIFT_RIGHT,
}
const COMPARISONS: PackedStringArray = ["==", "!=", "<", "<=", ">", ">="]
const BITWISE: PackedStringArray = ["&", "|", "^", "<<", ">>"]
const ASSIGNMENTS: PackedStringArray = [
	"=", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>=",
]
## Names of the binary constants in the Arduino core, B0 to B11111111.
const BINARY_NAME_PATTERN: String = "^B[01]{1,8}$"
## Nested blocks and expressions; keeps the parser's own recursion within Godot's limit.
const MAX_NESTING: int = 64
const MAX_DIMENSIONS: int = 2
const MAX_ARRAY_LENGTH: int = 8192
const MAX_SHIFT: int = 63

const Token := McuLexer.Token


class Program:
	extends RefCounted
	var ops := PackedInt32Array()
	var args := PackedInt32Array()
	var args2 := PackedInt32Array()
	var lines := PackedInt32Array()
	var constants: Array = []
	var layouts: Array[ArrayLayout] = []
	## Case value -> address, per switch.
	var switches: Array[Dictionary] = []
	## Address of an instruction that uses an array element -> name of the array, for error messages.
	var array_names: Dictionary = {}
	var global_count: int = 0
	## What takes room in SRAM, for McuMemory: { "type", "is_long", "count": elements, "is_const" } per global variable.
	## A single constant is not among them, because it becomes part of the code.
	var globals: Array[Dictionary] = []
	## Indexes of the constants written as F("text"), as a set.
	var flash_texts: Dictionary = {}
	var functions: Array[Function] = []
	## Tab and line behind each number in `lines`.
	var source_map: McuPreprocessor.SourceMap
	## Where an interrupt function returns to.
	var isr_exit: int = 0


class Function:
	extends RefCounted
	var name: String = ""
	var type: Type = Type.VOID
	## Type of each parameter in the bytecode.
	var params := PackedInt32Array()
	var parameters: Array[Variable] = []
	var local_count: int = 0
	## Address of the first instruction, or -1 while only calls have been seen.
	var entry: int = -1


class Variable:
	extends RefCounted
	var name: String = ""
	## Of the elements when it is an array.
	var type: Type = Type.INT
	## Length per dimension, empty when it is not an array. An array parameter has length 0 at first,
	## because any length can be passed.
	var shape := PackedInt32Array()
	var slot: int = 0
	var is_global: bool = false
	var is_const: bool = false
	## The int behind a constant that is known now, or null.
	var constant: Variant = null

	func get_stored_type() -> Type:
		return type if shape.is_empty() else Type.ARRAY


## What the compiler knows about the value that an expression leaves on the stack.
class Value:
	extends RefCounted
	var type: Type
	## Like Variable.shape.
	var shape := PackedInt32Array()
	## The int it always is, or null.
	var constant: Variant = null
	## The array it is, or is an element of.
	var array: Variable = null
	## Simple non-indexed variable that produced this value (used for in-place String.trim()), or null.
	var variable: Variable = null
	## Address of the LOAD_ELEMENT that put it on the stack, or -1.
	var load_address: int = -1

	func _init(value_type: Type, known: Variant = null) -> void:
		type = value_type
		constant = known

	func is_array() -> bool:
		return not shape.is_empty()

	## True for a char and for a list of chars, which can be used as text.
	func is_char_text() -> bool:
		return type == Type.CHAR and shape.size() < 2


## The values between the braces of an array.
class ArrayLayout:
	extends RefCounted
	var type: Type
	var shape := PackedInt32Array()
	## Place of each given value, counted over all rows. The other elements are 0.
	var positions := PackedInt32Array()


class Loop:
	extends RefCounted
	var line: int = 0
	var break_jumps: Array[int] = []
	var continue_target: int = 0
	## A switch is on the list of loops because `break` leaves it too.
	var is_switch: bool = false


var error_tab: String = McuPreprocessor.MAIN_TAB
var error_line: int = 0
var error_message: String = ""

var _pins: McuPinMap
var _program := Program.new()

var _kinds: Array[Token] = []
var _values: Array = []
var _token_lines := PackedInt32Array()
var _pos: int = 0

var _scopes: Array[Dictionary] = [{}]
var _loops: Array[Loop] = []
var _function: Function
var _function_index: Dictionary = {}
var _next_slot: int = 0
var _nesting: int = 0
## Counts are checked at the end, together with calls of functions that do not exist:
## [function index, argument count, line].
var _calls: Array[Array] = []
## Functions given to attachInterrupt(), which may be defined further below: [function index, line].
var _interrupt_functions: Array[Array] = []
## Names from REPLACEABLE_NATIVES that this sketch defines as functions, as a set.
var _replaced_natives: Dictionary = {}
## Built-in headers that the sketch includes, as a set.
var _headers: Dictionary = {}
var _servo_count: int = 0
var _has_display: bool = false
var _strip_count: int = 0
var _soft_serial_count: int = 0
var _led_matrix_count: int = 0
var _tm1637_count: int = 0
var _lcd_i2c_count: int = 0
var _tft_count: int = 0
var _keypad_count: int = 0
var _dht_count: int = 0
var _mpu6050_count: int = 0
var _stepper_count: int = 0
## True when _parse_type() has just read a type with `long` in it. It only matters for the size in memory.
var _is_long: bool = false


## Returns the program, or null with `error_tab`, `error_line` and `error_message` set. `local_files` are the
## other files of the sketch, name -> text, see McuPreprocessor.process().
func compile(code: String, pins: McuPinMap, local_files: Dictionary = {}) -> Program:
	_pins = pins
	var known_names: PackedStringArray = KNOWN_MACROS.duplicate()
	if not _pins.get_led_builtin().is_empty():
		known_names.append("LED_BUILTIN")
	var preprocessor := McuPreprocessor.new()
	var expanded: String = preprocessor.process(code, local_files, known_names)
	if preprocessor.has_error():
		error_message = preprocessor.error_message
		error_tab = preprocessor.error_tab
		error_line = preprocessor.error_line
		return null
	_program.source_map = preprocessor.source_map
	_headers = preprocessor.headers
	var lexer := McuLexer.new(expanded)
	_kinds = lexer.kinds
	_values = lexer.values
	_token_lines = lexer.lines
	_find_functions()
	while not _at_end():
		_top_level()
	if not has_error():
		_check_functions()
	if has_error():
		error_tab = _program.source_map.get_tab(error_line)
		error_line = _program.source_map.get_line(error_line)
		return null
	_emit(Op.CALL, _get_function_index("setup"))
	_emit(Op.POP)
	var again: int = _emit(Op.PASS_BEGIN)
	_emit(Op.CALL, _get_function_index("loop"))
	_emit(Op.POP)
	_emit(Op.PASS_END)
	_emit(Op.JUMP, again)
	_program.isr_exit = _emit(Op.POP)
	_emit(Op.ISR_END)
	return _program


func has_error() -> bool:
	return not error_message.is_empty()


# ---------------------------------------------------------------------------
# Tokens
# ---------------------------------------------------------------------------
func _at_end() -> bool:
	return _kinds[_pos] == Token.END


## True when the current token is this word or operator (text literals never match).
func _is(text: String, offset: int = 0) -> bool:
	var i: int = mini(_pos + offset, _kinds.size() - 1)
	return (_kinds[i] == Token.WORD or _kinds[i] == Token.OP) and _values[i] == text


func _is_word(offset: int = 0) -> bool:
	return _kinds[mini(_pos + offset, _kinds.size() - 1)] == Token.WORD


func _is_type(offset: int = 0) -> bool:
	return _is_word(offset) and TYPES.has(_values[_pos + offset])


## True where a library object is declared. The name after the class tells it from a sketch's own variable.
func _is_class() -> bool:
	return _is_word() and CLASSES.has(_values[_pos]) and _is_word(1)


func _line() -> int:
	return _token_lines[_pos]


func _advance() -> void:
	_pos = mini(_pos + 1, _kinds.size() - 1)


func _accept(text: String) -> bool:
	if not _is(text):
		return false
	_advance()
	return true


## A missing token is reported on the line it should have ended, not where the next one starts.
func _expect(text: String) -> void:
	if not _accept(text):
		_unexpected(tr("Expected '%s' before %%s") % text, _token_lines[maxi(_pos - 1, 0)])


## Keeps the first error and skips to the end, which stops every parsing loop.
func _fail(message: String, line: int) -> void:
	if not has_error():
		error_message = message
		error_line = line
	_pos = _kinds.size() - 1


## Reports the current token. A token that is wrong by itself explains the problem better.
## Reports the current token. A token that is wrong by itself explains the problem better.
func _unexpected(message: String, line: int = _line()) -> void:
	var value: Variant = _values[_pos]
	if _kinds[_pos] == Token.BAD:
		_fail(value, _line())
	elif _is_word() and UNSUPPORTED.has(value):
		_fail(tr("'%s' is not supported") % value, _line())
	elif _at_end():
		_fail(message % value, line)
	elif _kinds[_pos] == Token.CHAR:
		_fail(message % tr("a character"), line)
	else:
		_fail(message % ("'%s'" % value), line)


func _expect_name() -> String:
	if not _is_word():
		_unexpected(tr("Expected a name before %s"))
		return ""
	var text: String = _values[_pos]
	if KEYWORDS.has(text) or UNSUPPORTED.has(text) or TYPES.has(text):
		_unexpected(tr("%s cannot be used as a name"))
		return ""
	_advance()
	return text


# ---------------------------------------------------------------------------
# Code output
# ---------------------------------------------------------------------------
## Returns the address of the new instruction.
func _emit(op: Op, arg: int = 0, arg2: int = 0, line: int = _line()) -> int:
	_program.ops.append(op)
	_program.args.append(arg)
	_program.args2.append(arg2)
	_program.lines.append(line)
	return _program.ops.size() - 1


func _emit_const(value: Variant, line: int = _line()) -> void:
	_program.constants.append(value)
	_emit(Op.CONST, _program.constants.size() - 1, 0, line)


func _here() -> int:
	return _program.ops.size()


func _patch(jump: int) -> void:
	_program.args[jump] = _here()


func _emit_step(line: int = _line()) -> void:
	_emit(Op.STEP, _loops.back().line if not _loops.is_empty() else 0, 0, line)


## Takes back everything from this address on.
func _discard(address: int) -> void:
	_program.ops.resize(address)
	_program.args.resize(address)
	_program.args2.resize(address)
	_program.lines.resize(address)


func _emit_load(variable: Variable, line: int) -> void:
	_emit(Op.LOAD_GLOBAL if variable.is_global else Op.LOAD_LOCAL, variable.slot, 0, line)


func _emit_store(variable: Variable, line: int) -> void:
	_emit(
		Op.STORE_GLOBAL if variable.is_global else Op.STORE_LOCAL,
		variable.slot, variable.get_stored_type(), line
	)


## An instruction that uses array[index]. Returns its address.
func _emit_element(op: Op, array: Variable, line: int, arg: int = 0) -> int:
	var address: int = _emit(op, arg, array.type, line)
	_program.array_names[address] = array.name
	return address


# ---------------------------------------------------------------------------
# Declarations
# ---------------------------------------------------------------------------
func _top_level() -> void:
	if _accept(";"):
		return
	if _is_class():
		_parse_objects()
		return
	if _is("SPISettings") and _is_word(1):
		_parse_spi_settings_var()
		return
	var is_const: bool = _parse_qualifiers()
	if not _is_type():
		_unexpected_type()
		return
	var type: Type = _parse_type()
	if _is_word() and _is("(", 1):
		_parse_function(type)
	else:
		_parse_variables(type, is_const)


func _unexpected_type() -> void:
	if _is_word() and _is_word(1) and not UNSUPPORTED.has(_values[_pos]):
		_unexpected(tr("Unknown type %s"))
	else:
		_unexpected(tr("Expected a variable or function before %s"))


func _starts_variable() -> bool:
	return _is("const") or _is("volatile") or _is_type()


## Returns whether `const` is among them. Every variable is read anew each time, so `volatile` changes nothing.
func _parse_qualifiers() -> bool:
	var is_const: bool = false
	while _is("const") or _is("volatile"):
		is_const = is_const or _is("const")
		_advance()
	return is_const


func _parse_type() -> Type:
	var text: String = _values[_pos]
	_advance()
	_is_long = text == "long"
	if text == "unsigned" and _accept("char"):
		return Type.BYTE
	if text in ["unsigned", "long"]:
		while _is("long") or _is("int"):
			_is_long = _is_long or _is("long")
			_advance()
	return TYPES[text]


## Everything after the type, up to and including the semicolon.
func _parse_variables(type: Type, is_const: bool) -> void:
	var is_long: bool = _is_long
	while not has_error():
		var line: int = _line()
		var var_name: String = _expect_name()
		if _function != null and _is("("):
			_fail(tr("A function cannot start inside another one: is a '}' missing above?"), line)
		if type == Type.VOID:
			_fail(tr("A variable cannot be void"), line)
		var shape: PackedInt32Array = _parse_dimensions(var_name, true)
		var constant: Variant = null
		if not shape.is_empty():
			shape = _parse_array(var_name, type, shape, is_const, line)
		elif _accept("="):
			var value: Value = _parse_value()
			_fit(value, type, line)
			if is_const:
				constant = _convert_constant(value.constant, type)
		elif is_const:
			_fail(tr("Constant '%s' needs a value") % var_name, line)
		else:
			_emit_const(DEFAULTS.get(type), line)
		var variable: Variable = _declare(var_name, type, shape, line)
		variable.is_const = is_const
		variable.constant = constant
		if constant == null:
			_note_global(variable, is_long)
		_emit_store(variable, line)
		_emit(Op.POP)
		if not _accept(","):
			break
	_expect(";")


## `Servo a, b[2];`, `Adafruit_SSD1306 display(128, 64, &Wire, -1);` or `Adafruit_NeoPixel strip(8, 6);`
func _parse_objects() -> void:
	var line: int = _line()
	var class_text: String = _values[_pos]
	var type: Type = CLASSES[class_text][0]
	var header: String = CLASSES[class_text][1]
	_advance()
	if not _headers.has(header):
		_fail(tr("'%s' needs #include <%s> at the top of the sketch") % [class_text, header], line)
	while not has_error():
		line = _line()
		var object_name: String = _expect_name()
		var shape := PackedInt32Array()
		if type == Type.DISPLAY:
			_make_display(class_text, object_name, line)
		elif type == Type.STRIP:
			_make_strip(class_text, object_name, line)
		elif type == Type.SOFT_SERIAL:
			_make_soft_serial(class_text, object_name, line)
		elif type == Type.LED_MATRIX:
			_make_led_matrix(class_text, object_name, line)
		elif type == Type.TM1637:
			_make_tm1637(class_text, object_name, line)
		elif type == Type.LCD_I2C:
			_make_lcd_i2c(class_text, object_name, line)
		elif type == Type.TFT:
			_make_tft(class_text, object_name, line)
		elif type == Type.KEYPAD:
			_make_keypad(class_text, object_name, line)
		elif type == Type.DHT:
			_make_dht(class_text, object_name, line)
		elif type == Type.MPU6050:
			_make_mpu6050(class_text, object_name, line)
		elif type == Type.STEPPER:
			_make_stepper(class_text, object_name, line)
		else:
			shape = _parse_dimensions(object_name, true)
			_make_servos(object_name, shape, line)
		var variable: Variable = _declare(object_name, type, shape, line)
		_note_global(variable)
		variable.is_const = true
		_emit_store(variable, line)
		_emit(Op.POP)
		if not _accept(","):
			break
	_expect(";")


## Leaves a new servo on the stack, or an array of them.
func _make_servos(object_name: String, shape: PackedInt32Array, line: int) -> void:
	var count: int = 1
	for length: int in shape:
		count *= length
	if count == 0:
		_fail(tr("'%s' needs a size") % object_name, line)
	elif _servo_count + count > MAX_SERVOS:
		_fail(tr("A sketch can use up to %d servos") % MAX_SERVOS, line)
	if has_error():
		return
	for i: int in range(count):
		_emit_const(_servo_count + i, line)
		_emit(Op.NATIVE, Native.SERVO_NEW, 1, line)
	_servo_count += count
	if not shape.is_empty():
		var layout := ArrayLayout.new()
		layout.type = Type.INT
		layout.shape = shape
		layout.positions = PackedInt32Array(range(count))
		_program.layouts.append(layout)
		_emit(Op.MAKE_ARRAY, _program.layouts.size() - 1, 0, line)


## Leaves the display on the stack. The current token is the one after its name.
func _make_display(class_text: String, object_name: String, line: int) -> void:
	if _has_display:
		_fail(tr("A sketch can only use one display"), line)
	_has_display = true
	if _accept("="):
		_expect(class_text)
	var count: int = 0
	if _accept("("):
		var has_more: bool = not _is(")")
		while has_more:
			if count == DISPLAY_WIRE_ARGUMENT:
				_expect("&")
				_expect("Wire")
			else:
				_parse_single()
			count += 1
			has_more = _accept(",")
		_expect(")")
	if count < DISPLAY_WIRE_ARGUMENT or count > DISPLAY_MAX_ARGUMENTS:
		_fail(
			tr("'%s' needs the size of the display and its bus: %s %s(128, 64, &Wire, -1);")
			% [object_name, class_text, object_name],
			line
		)
	# The bus is not on the stack: there is only one
	_emit(Op.NATIVE, Native.DISPLAY_NEW, count - int(count > DISPLAY_WIRE_ARGUMENT), line)


## Leaves an LED strip on the stack. The current token is the one after its name.
func _make_strip(class_text: String, object_name: String, line: int) -> void:
	if _accept("="):
		_expect(class_text)
	_emit_const(_strip_count, line)
	_strip_count += 1
	var count: int = 0
	var length: Variant = null
	if _accept("("):
		var has_more: bool = not _is(")")
		while has_more:
			var value: Value = _parse_single()
			if count == 0:
				length = value.constant
			count += 1
			has_more = _accept(",")
		_expect(")")
	if count < STRIP_MIN_ARGUMENTS or count > STRIP_MAX_ARGUMENTS:
		_fail(
			tr("'%s' needs the number of LEDs and a pin: %s %s(8, 6, NEO_GRB + NEO_KHZ800);")
			% [object_name, class_text, object_name],
			line
		)
	elif length == null:
		_fail(tr("The number of LEDs of '%s' must be a whole number that is known in advance") % object_name, line)
	elif length < 1 or length > MAX_ARRAY_LENGTH:
		_fail(tr("The number of LEDs of '%s' must be 1 to %d, not %d") % [object_name, MAX_ARRAY_LENGTH, length], line)
	if has_error():
		return
	_emit(Op.NATIVE, Native.STRIP_NEW, count + 1, line)
	if _function == null:
		# The buffer that show() sends
		_program.globals.append({
			"type": Type.BYTE, "is_long": false, "count": length * BYTES_PER_PIXEL, "is_const": false,
		})


## Leaves a SoftwareSerial object handle on the stack. Constructor: SoftwareSerial name(rxPin, txPin);
func _make_soft_serial(class_text: String, object_name: String, line: int) -> void:
	if _accept("="):
		_expect(class_text)
	_emit_const(_soft_serial_count, line)
	_soft_serial_count += 1
	var count: int = 0
	if _accept("("):
		var has_more: bool = not _is(")")
		while has_more:
			_parse_single()
			count += 1
			has_more = _accept(",")
		_expect(")")
	if count != 2:
		_fail(
			tr("'%s' needs RX and TX pins: %s %s(rxPin, txPin);") % [object_name, class_text, object_name],
			line
		)
		return
	_emit(Op.NATIVE, Native.SOFT_SERIAL_NEW, count + 1, line)


## Leaves a LedControl handle on the stack. Constructor: LedControl name(dinPin, clkPin, csPin, numDevices);
func _make_led_matrix(class_text: String, object_name: String, line: int) -> void:
	if _accept("="):
		_expect(class_text)
	_emit_const(_led_matrix_count, line)
	_led_matrix_count += 1
	var count: int = 0
	if _accept("("):
		var has_more: bool = not _is(")")
		while has_more:
			_parse_single()
			count += 1
			has_more = _accept(",")
		_expect(")")
	if count < 3 or count > 4:
		_fail(
			tr("'%s' needs DIN, CLK, CS pins and device count: %s %s(dinPin, clkPin, csPin, 1);")
			% [object_name, class_text, object_name],
			line
		)
		return
	_emit(Op.NATIVE, Native.MATRIX_NEW, count + 1, line)


## Leaves a TM1637Display handle on the stack. Constructor: TM1637Display name(clkPin, dioPin);
func _make_tm1637(class_text: String, object_name: String, line: int) -> void:
	if _accept("="):
		_expect(class_text)
	_emit_const(_tm1637_count, line)
	_tm1637_count += 1
	var count: int = 0
	if _accept("("):
		var has_more: bool = not _is(")")
		while has_more:
			_parse_single()
			count += 1
			has_more = _accept(",")
		_expect(")")
	if count != 2:
		_fail(
			tr("'%s' needs CLK and DIO pins: %s %s(clkPin, dioPin);")
			% [object_name, class_text, object_name],
			line
		)
		return
	_emit(Op.NATIVE, Native.TM1637_NEW, count + 1, line)


## Leaves a LiquidCrystal_I2C handle on the stack. Constructor: LiquidCrystal_I2C lcd(0x27, 16, 2);
func _make_lcd_i2c(class_text: String, object_name: String, line: int) -> void:
	if _accept("="):
		_expect(class_text)
	_emit_const(_lcd_i2c_count, line)
	_lcd_i2c_count += 1
	var count: int = 0
	if _accept("("):
		var has_more: bool = not _is(")")
		while has_more:
			_parse_single()
			count += 1
			has_more = _accept(",")
		_expect(")")
	if count < 1 or count > 3:
		_fail(
			tr("'%s' needs an I2C address and dimensions: %s %s(0x27, 16, 2);")
			% [object_name, class_text, object_name],
			line
		)
		return
	_emit(Op.NATIVE, Native.LCD_NEW, count + 1, line)


## Leaves an Adafruit_ST7735 or TFT handle on the stack.
## Constructors: Adafruit_ST7735 tft(cs, dc, rst); or 5-arg software SPI (cs, dc, mosi, sclk, rst);
func _make_tft(class_text: String, object_name: String, line: int) -> void:
	if _accept("="):
		_expect(class_text)
	_emit_const(_tft_count, line)
	_tft_count += 1
	# Pass is_tft_alias flag (1 for TFT.h landscape default, 0 for Adafruit_ST7735 portrait default)
	_emit_const(1 if class_text == "TFT" else 0, line)
	var count: int = 0
	if _accept("("):
		var has_more: bool = not _is(")")
		while has_more:
			_parse_single()
			count += 1
			has_more = _accept(",")
		_expect(")")
	if count < 2 or count > 5 or count == 4:
		_fail(
			tr("'%s' needs CS, DC, RST pins (or CS, DC, MOSI, SCLK, RST): %s %s(10, 9, 8);")
			% [object_name, class_text, object_name],
			line
		)
		return
	_emit(Op.NATIVE, Native.TFT_NEW, count + 2, line)


## Leaves a Keypad handle on the stack.
## Supports both `Keypad kp(makeKeymap(keys), rowPins, colPins, ROWS, COLS);`
## and `Keypad kp = Keypad(makeKeymap(keys), rowPins, colPins, ROWS, COLS);`.
func _make_keypad(class_text: String, object_name: String, line: int) -> void:
	if _accept("="):
		_expect(class_text)
	_emit_const(_keypad_count, line)
	_keypad_count += 1
	var count: int = 0
	if _accept("("):
		var has_more: bool = not _is(")")
		while has_more:
			if count == 0:
				var used_make: bool = _accept("makeKeymap")
				if used_make:
					_expect("(")
				var km: Value = _parse_value()
				if used_make:
					_expect(")")
				if not has_error() and not km.is_array():
					_fail(
						tr("'%s' needs a keymap array: %s %s(makeKeymap(keys), rowPins, colPins, ROWS, COLS);")
						% [object_name, class_text, object_name],
						line
					)
			elif count == 1 or count == 2:
				var pins_arr: Value = _parse_value()
				if not has_error() and (not pins_arr.is_array() or pins_arr.shape.size() != 1):
					_fail(
						tr("'%s' needs row and column pin arrays: %s %s(makeKeymap(keys), rowPins, colPins, ROWS, COLS);")
						% [object_name, class_text, object_name],
						line
					)
			else:
				_parse_single()
			count += 1
			has_more = _accept(",")
		_expect(")")
	if count != 5:
		_fail(
			tr("'%s' needs keymap, rowPins, colPins, rows and cols: %s %s(makeKeymap(keys), rowPins, colPins, ROWS, COLS);")
			% [object_name, class_text, object_name],
			line
		)
		return
	_emit(Op.NATIVE, Native.KEYPAD_NEW, count + 1, line)


## Leaves a DHT handle on the stack. Constructor: `DHT dht(pin, DHT22);`
func _make_dht(class_text: String, object_name: String, line: int) -> void:
	if _accept("="):
		_expect(class_text)
	_emit_const(_dht_count, line)
	_dht_count += 1
	var count: int = 0
	if _accept("("):
		var has_more: bool = not _is(")")
		while has_more:
			_parse_single()
			count += 1
			has_more = _accept(",")
		_expect(")")
	if count < 2 or count > 3:
		_fail(
			tr("'%s' needs a pin and sensor type: %s %s(pin, DHT22);")
			% [object_name, class_text, object_name],
			line
		)
		return
	_emit(Op.NATIVE, Native.DHT_NEW, count + 1, line)


## Leaves an MPU6050 handle on the stack. Constructors: `MPU6050 mpu;` or `MPU6050 mpu(0x69);`
func _make_mpu6050(class_text: String, object_name: String, line: int) -> void:
	if _accept("="):
		_expect(class_text)
	_emit_const(_mpu6050_count, line)
	_mpu6050_count += 1
	var count: int = 0
	if _accept("("):
		var has_more: bool = not _is(")")
		while has_more:
			_parse_single()
			count += 1
			has_more = _accept(",")
		_expect(")")
	if count > 1:
		_fail(
			tr("'%s' takes 0 or 1 I2C address argument: %s %s(0x68);")
			% [object_name, class_text, object_name],
			line
		)
		return
	_emit(Op.NATIVE, Native.MPU_NEW, count + 1, line)


## Leaves a Stepper handle on the stack.
## Constructors: 4-pin `Stepper s(stepsPerRev, p1, p2, p3, p4);` or 2-pin `Stepper s(stepsPerRev, p1, p2);`
func _make_stepper(class_text: String, object_name: String, line: int) -> void:
	if _accept("="):
		_expect(class_text)
	_emit_const(_stepper_count, line)
	_stepper_count += 1
	var count: int = 0
	if _accept("("):
		var has_more: bool = not _is(")")
		while has_more:
			_parse_single()
			count += 1
			has_more = _accept(",")
		_expect(")")
	if count != 3 and count != 5:
		_fail(
			tr("'%s' needs steps per revolution and 2 or 4 pins: %s %s(2048, 8, 10, 9, 11);")
			% [object_name, class_text, object_name],
			line
		)
		return
	_emit(Op.NATIVE, Native.STEPPER_NEW, count + 1, line)


## Supports `SPISettings cfg(1000000, MSBFIRST, SPI_MODE0);` as an int holding packed SPI settings.
func _parse_spi_settings_var() -> void:
	var line: int = _line()
	_advance()
	if not _headers.has("SPI.h"):
		_fail(tr("'%s' needs #include <%s> at the top of the sketch") % ["SPISettings", "SPI.h"], line)
	var var_name: String = _expect_name()
	var count: int = 0
	if _accept("("):
		var has_more: bool = not _is(")")
		while has_more:
			_parse_single()
			count += 1
			has_more = _accept(",")
		_expect(")")
	if count > 3:
		_fail(tr("%s() takes %d to %d arguments, not %d") % ["SPISettings", 0, 3, count], line)
	_emit(Op.NATIVE, Native.SPI_SETTINGS, count, line)
	var variable: Variable = _declare(var_name, Type.INT, PackedInt32Array(), line)
	_note_global(variable)
	_emit_store(variable, line)
	_emit(Op.POP)
	_expect(";")


func _declare(var_name: String, type: Type, shape: PackedInt32Array, line: int) -> Variable:
	var variable := Variable.new()
	variable.name = var_name
	variable.type = type
	variable.shape = shape
	variable.is_global = _function == null
	if _scopes.back().has(var_name) or (variable.is_global and _is_function(var_name)):
		_fail(tr("'%s' is already defined") % var_name, line)
	if variable.is_global:
		variable.slot = _program.global_count
		_program.global_count += 1
	else:
		variable.slot = _next_slot
		_next_slot += 1
		_function.local_count = maxi(_function.local_count, _next_slot)
	_scopes.back()[var_name] = variable
	return variable


func _note_global(variable: Variable, is_long: bool = false) -> void:
	if not variable.is_global:
		return
	var count: int = 1
	for length: int in variable.shape:
		count *= length
	_program.globals.append({
		"type": variable.type, "is_long": is_long, "count": count, "is_const": variable.is_const,
	})


## The lengths in brackets after a name, none when it is not an array. With `may_infer` the first one may be
## missing, which makes it 0 for now.
func _parse_dimensions(array_name: String, may_infer: bool) -> PackedInt32Array:
	var shape := PackedInt32Array()
	while _is("[") and not has_error():
		var line: int = _line()
		_advance()
		if shape.size() == MAX_DIMENSIONS:
			_fail(tr("'%s' has too many dimensions: %d is the most") % [array_name, MAX_DIMENSIONS], line)
		elif _accept("]"):
			if not may_infer or not shape.is_empty():
				_fail(tr("Only the first size of '%s' can be left out") % array_name, line)
			shape.append(0)
		else:
			var length: Variant = _parse_constant()
			if length == null:
				_fail(tr("The size of '%s' must be a whole number that is known in advance") % array_name, line)
			elif length < 1 or length > MAX_ARRAY_LENGTH:
				_fail(tr("The size of '%s' must be 1 to %d, not %d") % [array_name, MAX_ARRAY_LENGTH, length], line)
			shape.append(length if length != null else 1)
			_expect("]")
	if shape.size() == MAX_DIMENSIONS and shape[0] * shape[1] > MAX_ARRAY_LENGTH:
		_fail(tr("'%s' has more than %d elements") % [array_name, MAX_ARRAY_LENGTH], _line())
	return shape


## Leaves a new array on the stack. Returns its shape, with the first length counted when it was left out.
func _parse_array(
	array_name: String, type: Type, shape: PackedInt32Array, is_const: bool, line: int
) -> PackedInt32Array:
	var layout := ArrayLayout.new()
	layout.type = type
	var row_length: int = shape[1] if shape.size() == MAX_DIMENSIONS else 0
	var room: int = shape[0] * maxi(row_length, 1) if shape[0] > 0 else MAX_ARRAY_LENGTH
	if _accept("="):
		var used: int
		if row_length == 0 and type == Type.CHAR and _kinds[_pos] == Token.STRING:
			used = _parse_array_text(array_name, layout, 0, room)
		else:
			used = _parse_list(array_name, layout, 0, room, row_length)
		if shape[0] == 0:
			shape[0] = ceili(float(used) / maxi(row_length, 1))
	elif is_const:
		_fail(tr("Constant '%s' needs a value") % array_name, line)
	if shape[0] == 0:
		_fail(tr("'%s' needs a size or a list of values") % array_name, line)
	layout.shape = shape
	_program.layouts.append(layout)
	_emit(Op.MAKE_ARRAY, _program.layouts.size() - 1, 0, line)
	return shape


## Values between braces for the elements from `next` up to `end`. With a `row_length` they may be grouped in
## braces per row. Returns the position after the last one.
func _parse_list(
	array_name: String, layout: ArrayLayout, next: int, end: int, row_length: int = 0
) -> int:
	_expect("{")
	while not _is("}") and not has_error():
		var line: int = _line()
		if next >= end:
			_fail(tr("There are too many values for '%s'") % array_name, line)
		elif row_length > 0 and (_is("{") or _kinds[_pos] == Token.STRING and layout.type == Type.CHAR):
			if next % row_length != 0:
				_fail(tr("The row of '%s' before this one is not complete") % array_name, line)
			elif _is("{"):
				_parse_list(array_name, layout, next, next + row_length)
			else:
				_parse_array_text(array_name, layout, next, next + row_length)
			next += row_length
		else:
			layout.positions.append(next)
			_fit(_parse_value(), layout.type, line)
			next += 1
		if not _accept(","):
			break
	_expect("}")
	return next


## Text as a list of chars that ends with a 0, as in C.
func _parse_array_text(array_name: String, layout: ArrayLayout, next: int, end: int) -> int:
	var line: int = _line()
	var text: String = _values[_pos]
	_advance()
	if next + text.length() + 1 > end:
		_fail(tr("The text is too long for '%s': it needs %d elements") % [array_name, text.length() + 1], line)
		return next
	for i: int in range(text.length()):
		if text.unicode_at(i) > McuLexer.MAX_ASCII:
			_fail(tr("'%s' is not an ASCII character: use a String") % text[i], line)
			return next
		layout.positions.append(next + i)
		_emit_const(text.unicode_at(i), line)
	return next + text.length() + 1


## Looks for `type name(`, because a function may be defined below its first call.
func _find_functions() -> void:
	for i: int in range(1, _kinds.size() - 1):
		if (
			_kinds[i] != Token.WORD or _kinds[i - 1] != Token.WORD or not TYPES.has(_values[i - 1])
			or TYPES.has(_values[i]) or _kinds[i + 1] != Token.OP or _values[i + 1] != "("
		):
			continue
		var function_name: String = _values[i]
		if REPLACEABLE_NATIVES.has(function_name):
			_replaced_natives[function_name] = true
		_pos = i - 1
		var type: Type = _parse_type()
		if i > 1 and _kinds[i - 2] == Token.WORD and _values[i - 2] == "unsigned" and type == Type.CHAR:
			type = Type.BYTE
		_pos = i + 2
		var parameters: Array[Variable] = _parse_parameters()
		var is_known: bool = _function_index.has(function_name)
		# Problems are reported when the parser gets there. A definition counts more than its prototype
		var function: Function = _program.functions[_get_function_index(function_name)]
		if has_error() and not is_known:
			function.type = type
		elif not has_error() and (not is_known or _is("{")):
			_set_signature(function, type, parameters)
		error_message = ""
		error_line = 0
	_pos = 0


static func _set_signature(function: Function, type: Type, parameters: Array[Variable]) -> void:
	function.type = type
	function.parameters = parameters
	function.params.clear()
	for parameter: Variable in parameters:
		function.params.append(parameter.get_stored_type())


func _is_native(text: String) -> bool:
	return NATIVES.has(text) and not _replaced_natives.has(text)


func _is_function(text: String) -> bool:
	return (
		(NATIVES.has(text) and not REPLACEABLE_NATIVES.has(text))
		or (
			_function_index.has(text)
			and _program.functions[_function_index[text]].entry >= 0
		)
	)


func _get_function_index(text: String) -> int:
	if not _function_index.has(text):
		var function := Function.new()
		function.name = text
		_function_index[text] = _program.functions.size()
		_program.functions.append(function)
	return _function_index[text]


## The current token is the one after the opening parenthesis. Goes past the closing one.
func _parse_parameters() -> Array[Variable]:
	var parameters: Array[Variable] = []
	var has_more: bool = not _is(")")
	while has_more:
		var line: int = _line()
		var parameter := Variable.new()
		parameter.is_const = _parse_qualifiers()
		if not _is_type():
			_unexpected(tr("Expected a parameter type before %s"))
			return parameters
		parameter.type = _parse_type()
		parameter.name = _expect_name()
		if parameter.type == Type.VOID:
			_fail(tr("A parameter cannot be void"), line)
		parameter.shape = _parse_dimensions(parameter.name, true)
		if not parameter.shape.is_empty():
			parameter.shape[0] = 0
		parameters.append(parameter)
		has_more = _accept(",")
	_expect(")")
	return parameters


func _parse_function(type: Type) -> void:
	var line: int = _line()
	var function_name: String = _expect_name()
	_expect("(")
	var parameters: Array[Variable] = _parse_parameters()
	if _accept(";"):
		return  # Prototype: functions may be called before they are defined anyway
	if _is_function(function_name) or _scopes[0].has(function_name):
		_fail(tr("'%s' is already defined") % function_name, line)
	if function_name in ["setup", "loop"] and (type != Type.VOID or not parameters.is_empty()):
		_fail(tr("%s() must be written as void %s()") % [function_name, function_name], line)
	if has_error():
		return

	var skip: int = _emit(Op.JUMP)
	_function = _program.functions[_get_function_index(function_name)]
	_set_signature(_function, type, parameters)
	_function.entry = _here()
	_next_slot = 0
	_scopes.append({})
	for parameter: Variable in parameters:
		var variable: Variable = _declare(parameter.name, parameter.type, parameter.shape, line)
		# An array is the caller's own, while other values are copies that may change
		variable.is_const = parameter.is_const and not parameter.shape.is_empty()
	_parse_block()
	var end_line: int = _token_lines[maxi(_pos - 1, 0)]
	_emit_const(null, end_line)
	_emit(Op.RETURN, 0, 0, end_line)
	_scopes.pop_back()
	_function = null
	_patch(skip)


func _check_functions() -> void:
	for required: String in ["setup", "loop"]:
		if _program.functions[_get_function_index(required)].entry < 0:
			_fail(tr("The sketch needs a void %s() function") % required, 0)
			return
	for call: Array in _calls:
		var function: Function = _program.functions[call[0]]
		var arguments: Array[Value] = call[1]
		if function.entry < 0:
			_fail(tr("Unknown function %s()") % function.name, call[2])
		elif function.params.size() != arguments.size():
			_fail(_describe_count(function.name, function.params.size(), arguments.size()), call[2])
		else:
			for i: int in range(arguments.size()):
				_check_argument(function, function.parameters[i], arguments[i], call[2])
	for used: Array in _interrupt_functions:
		var function: Function = _program.functions[used[0]]
		var expected_params: int = int(used[2]) if used.size() > 2 else 0
		var caller_name: String = String(used[3]) if used.size() > 3 else "attachInterrupt"
		if function.entry < 0:
			_fail(tr("Unknown function %s()") % function.name, used[1])
		elif expected_params == 0 and (function.type != Type.VOID or not function.params.is_empty()):
			if caller_name == "attachInterrupt":
				_fail(tr("An interrupt can only call a function without parameters: void %s()") % function.name, used[1])
			else:
				_fail(tr("%s() needs a function without parameters: void %s()") % [caller_name, function.name], used[1])
		elif expected_params == 1 and (
			function.type != Type.VOID or function.params.size() != 1
			or not function.parameters[0].shape.is_empty()
			or function.parameters[0].type in [Type.FLOAT, Type.STRING]
		):
			_fail(tr("%s() needs a function taking one int: void %s(int count)") % [caller_name, function.name], used[1])


## An array can only be passed for an array of the same kind, because the function works on the original.
func _check_argument(function: Function, parameter: Variable, value: Value, line: int) -> void:
	if parameter.shape.is_empty():
		_need_single(value, line)
	elif (
		value.type != parameter.type or value.shape.size() != parameter.shape.size()
		or value.shape.slice(1) != parameter.shape.slice(1)
	):
		_fail(tr("%s() needs an array like %s for '%s'") % [
			function.name, _describe_array(parameter), parameter.name,
		], line)
	elif value.array.is_const and not parameter.is_const:
		_fail(tr("'%s' is a constant, but %s() could change it: write const before '%s' there") % [
			value.array.name, function.name, parameter.name,
		], line)


static func _describe_array(array: Variable) -> String:
	var text: String = TYPE_NAMES[array.type]
	for length: int in array.shape:
		text += "[%d]" % length if length > 0 else "[]"
	return text


static func _describe_count(function_name: String, wanted: int, given: int) -> String:
	if wanted == 1:
		return Loc.t("%s() takes 1 argument, not %d") % [function_name, given]
	return Loc.t("%s() takes %d arguments, not %d") % [function_name, wanted, given]


# ---------------------------------------------------------------------------
# Statements
# ---------------------------------------------------------------------------
## Statements between braces. The caller opens the scope.
func _parse_block() -> void:
	var open_line: int = _line()
	_expect("{")
	while not _is("}") and not _at_end():
		_statement()
	if _at_end():
		_fail(tr("'{' is never closed: missing '}'"), open_line)
	_advance()


## The body of an if, else or loop always has its own scope.
func _parse_body() -> void:
	_open_scope()
	_statement()
	_close_scope()


func _open_scope() -> void:
	_scopes.append({})


func _close_scope() -> void:
	_next_slot -= _scopes.pop_back().size()


func _enter_nesting() -> bool:
	_nesting += 1
	if _nesting > MAX_NESTING:
		_fail(tr("Code is nested too deeply"), _line())
	return not has_error()


func _statement() -> void:
	if _enter_nesting():
		_parse_statement()
	_nesting -= 1


func _parse_statement() -> void:
	var line: int = _line()
	if _is("{"):
		_open_scope()
		_parse_block()
		_close_scope()
		return
	if _is("while"):
		_parse_while()
		return
	if _is("for"):
		_parse_for()
		return

	_emit_step()
	if _is("if"):
		_parse_if()
	elif _is("switch"):
		_parse_switch()
	elif _is("case") or _is("default"):
		_fail(tr("'%s' is only allowed directly inside a switch") % _values[_pos], line)
	elif _starts_variable():
		var is_const: bool = _parse_qualifiers()
		if _is_type():
			_parse_variables(_parse_type(), is_const)
		else:
			_unexpected_type()
	elif _is("break") or _is("continue"):
		_parse_jump(line)
	elif _accept("return"):
		_parse_return(line)
	elif _is("else"):
		_fail(tr("'else' without a matching 'if'"), line)
	elif _is_class():
		_parse_objects()
	elif _is("SPISettings") and _is_word(1):
		_parse_spi_settings_var()
	elif _is_word() and _is_word(1) and not UNSUPPORTED.has(_values[_pos]):
		_unexpected_type()
	elif not _accept(";"):
		_expression()
		_emit(Op.POP)
		_expect(";")


func _parse_return(line: int) -> void:
	if _is(";"):
		if _function.type != Type.VOID:
			_fail(tr("%s() must return a value") % _function.name, line)
		_emit_const(null, line)
	else:
		if _function.type == Type.VOID:
			_fail(tr("%s() is void and cannot return a value") % _function.name, line)
		_fit(_parse_value(), _function.type, line)
	_emit(Op.RETURN, 0, 0, line)
	_expect(";")


func _parse_condition() -> int:
	var line: int = _line()
	_expect("(")
	_expression()
	_expect(")")
	return _emit(Op.JUMP_IF_FALSE, 0, 0, line)


func _parse_if() -> void:
	_advance()
	var skip: int = _parse_condition()
	_parse_body()
	if _accept("else"):
		var end: int = _emit(Op.JUMP)
		_patch(skip)
		_parse_body()
		_patch(end)
	else:
		_patch(skip)


func _begin_loop(line: int) -> Loop:
	var loop := Loop.new()
	loop.line = line
	loop.continue_target = _here()
	_loops.append(loop)
	return loop


func _end_loop() -> void:
	for jump: int in _loops.pop_back().break_jumps:
		_patch(jump)


## `break` leaves the nearest loop or switch, `continue` goes on with the nearest loop.
func _parse_jump(line: int) -> void:
	var is_break: bool = _is("break")
	var target: Loop = null
	for loop: Loop in _loops:
		if is_break or not loop.is_switch:
			target = loop
	if target == null:
		_fail(
			tr("'break' is only allowed inside a loop or a switch") if is_break
			else tr("'continue' is only allowed inside a loop"),
			line
		)
		return
	_advance()
	if is_break:
		target.break_jumps.append(_emit(Op.JUMP, 0, 0, line))
	else:
		_emit(Op.JUMP, target.continue_target, 0, line)
	_expect(";")


## The statements of all cases follow each other in the bytecode, so a case without `break` runs into the
## next one by itself.
func _parse_switch() -> void:
	var line: int = _line()
	_advance()
	_expect("(")
	var value: Value = _parse_single()
	if value.type in [Type.FLOAT, Type.STRING]:
		_fail(tr("switch needs a whole number or a character, not a %s") % TYPE_NAMES[value.type], line)
	_expect(")")
	var targets: Dictionary = {}
	_program.switches.append(targets)
	var jump: int = _emit(Op.SWITCH, _program.switches.size() - 1, 0, line)
	var step_line: int = _loops.back().line if not _loops.is_empty() else 0
	_begin_loop(step_line).is_switch = true
	_open_scope()

	var open_line: int = _line()
	_expect("{")
	var case_lines: Dictionary = {}
	var default_line: int = 0
	while not _is("}") and not _at_end():
		var label_line: int = _line()
		if _is("case") or _is("default"):
			if not _scopes.back().is_empty():
				_fail(tr("A variable cannot be declared directly in a case: put { } around its statements"), label_line)
		if _accept("case"):
			var constant: Variant = _parse_constant()
			_expect(":")
			if constant == null:
				_fail(tr("The value of a case must be a whole number or character that is known in advance"), label_line)
			elif targets.has(constant):
				_fail(tr("Duplicate case value %d: already used in line %d") % [
					constant, _program.source_map.get_line(case_lines[constant]),
				], label_line)
			else:
				targets[constant] = _here()
				case_lines[constant] = label_line
		elif _accept("default"):
			_expect(":")
			if default_line > 0:
				_fail(
					tr("Duplicate default: already used in line %d") % _program.source_map.get_line(default_line),
					label_line
				)
			default_line = label_line
			_program.args2[jump] = _here()
		elif targets.is_empty() and default_line == 0:
			_unexpected(tr("Expected 'case' before %s"))
		else:
			_statement()
	if _at_end():
		_fail(tr("'{' is never closed: missing '}'"), open_line)
	_advance()
	_close_scope()
	_end_loop()
	if default_line == 0:
		_program.args2[jump] = _here()


func _parse_while() -> void:
	var line: int = _line()
	_advance()
	var loop: Loop = _begin_loop(line)
	_emit_step(line)
	loop.break_jumps.append(_parse_condition())
	_parse_body()
	_emit(Op.JUMP, loop.continue_target, 0, line)
	_end_loop()


func _parse_for() -> void:
	var line: int = _line()
	_advance()
	_open_scope()
	_expect("(")
	if not _accept(";"):
		if _starts_variable():
			var is_const: bool = _parse_qualifiers()
			if _is_type():
				_parse_variables(_parse_type(), is_const)
			else:
				_unexpected_type()
		else:
			_expression()
			_emit(Op.POP)
			_expect(";")

	var loop: Loop = _begin_loop(line)
	var check: int = _here()
	_emit_step(line)
	if not _is(";"):
		_expression()
		loop.break_jumps.append(_emit(Op.JUMP_IF_FALSE, 0, 0, line))
	_expect(";")
	# The increment comes before the body in the source but runs after it
	var to_body: int = _emit(Op.JUMP, 0, 0, line)
	loop.continue_target = _here()
	if not _is(")"):
		_expression()
		_emit(Op.POP)
	_expect(")")
	_emit(Op.JUMP, check, 0, line)
	_patch(to_body)
	_parse_body()
	_emit(Op.JUMP, loop.continue_target, 0, line)
	_end_loop()
	_close_scope()


# ---------------------------------------------------------------------------
# Expressions: each leaves exactly one value on the stack
# ---------------------------------------------------------------------------
## Any expression but an array.
func _parse_single() -> Value:
	var line: int = _line()
	var value: Value = _parse_value()
	_need_single(value, line)
	return value


func _expression() -> void:
	_parse_single()


## Any expression. Only calls, indexes and texts can use the result when it is an array.
func _parse_value() -> Value:
	if _is_word() and _kinds[_pos + 1] == Token.OP and ASSIGNMENTS.has(_values[_pos + 1]):
		return _parse_assignment()
	var value: Value = _parse_conditional()
	if _kinds[_pos] == Token.OP and ASSIGNMENTS.has(_values[_pos]):
		if value.load_address < 0:
			_fail(tr("Only a variable can be assigned a value"), _line())
		else:
			return _parse_element_assignment(value)
	return value


## Ternary conditional operator `cond ? expr_true : expr_false`.
## Higher precedence than assignment, lower than logical OR (`||`), right-associative,
## and strictly short-circuiting so only the chosen branch executes.
func _parse_conditional() -> Value:
	var cond: Value = _parse_binary(1)
	if not _accept("?"):
		return cond
	var line: int = _line()
	_need_single(cond, line)
	var to_false: int = _emit(Op.JUMP_IF_FALSE, 0, 0, line)
	var true_val: Value = _parse_value()
	var to_end: int = _emit(Op.JUMP, 0, 0, line)
	_expect(":")
	_patch(to_false)
	var false_val: Value = _parse_value()

	var is_text: bool = true_val.type == Type.STRING or false_val.type == Type.STRING
	if is_text and true_val.is_char_text():
		_need_single(false_val, line)
		var skip_fix: int = _emit(Op.JUMP, 0, 0, line)
		_patch(to_end)
		_emit(Op.TEXT, 0, 0, line)
		_patch(skip_fix)
	else:
		_need_single(true_val, line)
		if is_text and false_val.is_char_text():
			_emit(Op.TEXT, 0, 0, line)
		else:
			_need_single(false_val, line)
		_patch(to_end)

	var result_type: Type = Type.INT
	if is_text:
		result_type = Type.STRING
	elif true_val.type == Type.FLOAT or false_val.type == Type.FLOAT:
		result_type = Type.FLOAT
	elif true_val.type == false_val.type:
		result_type = true_val.type
	var known: Variant = null
	if cond.constant != null:
		known = true_val.constant if int(cond.constant) != 0 else false_val.constant
	return Value.new(result_type, known)


## The int that the expression always is, or null. Leaves nothing on the stack.
func _parse_constant() -> Variant:
	var address: int = _here()
	var value: Value = _parse_conditional()
	_discard(address)
	return value.constant


func _need_single(value: Value, line: int) -> void:
	if value.is_array():
		_fail(
			tr("'%s' is an array: use one of its elements, like %s[0]") % [value.array.name, value.array.name],
			line
		)


## Prepares the value on the stack for a variable, result or parameter of this type: chars become text for
## a String. The rest of the conversion happens when it is stored.
func _fit(value: Value, type: Type, line: int) -> void:
	if type == Type.STRING and value.is_char_text():
		_emit(Op.TEXT, 0, 0, line)
	else:
		_need_single(value, line)


func _parse_assignment() -> Value:
	var line: int = _line()
	var variable: Variable = _find_writable()
	_advance()
	var op: String = _values[_pos]
	_advance()
	if variable == null:
		return Value.new(Type.INT)
	if op == "=":
		_fit(_parse_value(), variable.type, line)
	else:
		_emit_load(variable, line)
		_parse_operation(op.trim_suffix("="), Value.new(variable.type), line)
	_emit_store(variable, line)
	return Value.new(variable.type)


## The current token is the assignment operator after an element.
func _parse_element_assignment(element: Value) -> Value:
	var line: int = _line()
	var op: String = _values[_pos]
	if not _begin_element_change(element):
		return element
	_advance()
	if op == "=":
		_fit(_parse_value(), element.type, line)
	else:
		_emit(Op.DUP_PAIR, 0, 0, line)
		_emit_element(Op.LOAD_ELEMENT, element.array, line)
		_parse_operation(op.trim_suffix("="), Value.new(element.type), line)
	_emit_element(Op.STORE_ELEMENT, element.array, line)
	return Value.new(element.type)


## Leaves the array and the index on the stack instead of the element. Returns false with an error when the
## element cannot be changed.
func _begin_element_change(element: Value) -> bool:
	_need_single(element, _line())
	if element.array.is_const:
		_fail(tr("'%s' is a constant and cannot be changed") % element.array.name, _line())
	if has_error():
		return false
	_discard(element.load_address)
	return true


## The right side of an operator whose left side is on the stack already, and the operator itself.
func _parse_operation(op: String, left: Value, line: int) -> Value:
	return _emit_operation(op, left, _parse_value(), line)


func _emit_operation(op: String, left: Value, right: Value, line: int) -> Value:
	var is_text: bool = left.type == Type.STRING or right.type == Type.STRING
	if is_text and left.is_char_text():
		_emit(Op.TEXT, 1, 0, line)
	else:
		_need_single(left, line)
	if is_text and right.is_char_text():
		_emit(Op.TEXT, 0, 0, line)
	else:
		_need_single(right, line)
	var is_float: bool = left.type == Type.FLOAT or right.type == Type.FLOAT
	if BITWISE.has(op) and (is_text or is_float):
		_fail(tr("Operator %s needs whole numbers") % op, line)
	_emit(Op.BINARY, BINARY[op], 0, line)
	var type: Type = Type.INT
	if COMPARISONS.has(op):
		type = Type.BOOL
	elif is_text:
		type = Type.STRING
	elif is_float:
		type = Type.FLOAT
	return Value.new(type, _calculate(op, left.constant, right.constant))


func _find_variable(text: String) -> Variable:
	for i: int in range(_scopes.size() - 1, -1, -1):
		if _scopes[i].has(text):
			return _scopes[i][text]
	return null


## The variable named by the current token, or null with an error when it cannot be changed.
func _find_writable() -> Variable:
	if not _is_word():
		_unexpected(tr("Expected a variable before %s"))
		return null
	var text: String = _values[_pos]
	var variable: Variable = _find_variable(text)
	if variable == null:
		if CONSTANTS.has(text) or _resolve_pin(text) >= 0:
			_fail(tr("'%s' is a constant and cannot be changed") % text, _line())
		else:
			_unexpected(tr("Unknown variable %s"))
	elif variable.is_const:
		_fail(tr("'%s' is a constant and cannot be changed") % text, _line())
	elif not variable.shape.is_empty():
		_fail(tr("The array '%s' can only be changed element by element") % text, _line())
	return variable if not has_error() else null


func _parse_binary(min_precedence: int) -> Value:
	var value: Value = _parse_unary()
	while _kinds[_pos] == Token.OP:
		var op: String = _values[_pos]
		var line: int = _line()
		var precedence: int = PRECEDENCE.get(op, 0)
		if precedence < min_precedence:
			break
		_advance()
		if op == "&&" or op == "||":
			value = _parse_logical(op, value, line)
		else:
			value = _emit_operation(op, value, _parse_binary(precedence + 1), line)
	return value


## The right side only runs when the left one has not decided the result.
func _parse_logical(op: String, left: Value, line: int) -> Value:
	_need_single(left, line)
	var jump_op: Op = Op.JUMP_IF_FALSE if op == "&&" else Op.JUMP_IF_TRUE
	var first: int = _emit(jump_op, 0, 0, line)
	var right: Value = _parse_binary(PRECEDENCE[op] + 1)
	_need_single(right, line)
	var second: int = _emit(jump_op, 0, 0, line)
	_emit_const(op == "&&", line)
	var end: int = _emit(Op.JUMP, 0, 0, line)
	_patch(first)
	_patch(second)
	_emit_const(op == "||", line)
	_patch(end)
	return Value.new(Type.BOOL, _calculate(op, left.constant, right.constant))


func _parse_unary() -> Value:
	var value: Value = null
	if _enter_nesting():
		value = _parse_unary_operand()
	_nesting -= 1
	return value if value != null else Value.new(Type.INT)


func _parse_unary_operand() -> Value:
	var line: int = _line()
	for op: String in ["!", "-", "+", "~"]:
		if _accept(op):
			return _parse_sign(op, line)
	if _is("++") or _is("--"):
		var step_op: String = _values[_pos]
		_advance()
		return _parse_increment(step_op)
	if _is("sizeof"):
		return _parse_sizeof()
	if _is("(") and _is_type(1):
		_advance()
		var type: Type = _parse_type()
		_expect(")")
		return _emit_cast(_parse_unary(), type, line)
	return _parse_primary()


func _parse_sign(op: String, line: int) -> Value:
	var value: Value = _parse_unary()
	_need_single(value, line)
	var type: Type = Type.FLOAT if value.type == Type.FLOAT else Type.INT
	match op:
		"!":
			_emit(Op.NOT, 0, 0, line)
			return Value.new(Type.BOOL, _calculate("==", value.constant, 0))
		"-":
			_emit(Op.NEGATE, 0, 0, line)
			return Value.new(type, _calculate("-", 0, value.constant))
		"~":
			if value.type in [Type.FLOAT, Type.STRING]:
				_fail(tr("Operator %s needs whole numbers") % op, line)
			_emit(Op.BIT_NOT, 0, 0, line)
			return Value.new(type, _calculate("-", -1, value.constant))
	return Value.new(value.type if value.type in [Type.FLOAT, Type.STRING] else Type.INT, value.constant)


## `++x` leaves the new value. The current token is the one after the operator.
func _parse_increment(op: String) -> Value:
	if _is_word() and _is("[", 1):
		var element: Value = _parse_name(_values[_pos], _line())
		return _increment_element(element, op, Op.PRE_INCREMENT)
	return _increment_variable(op, false)


## `x++` leaves the old value. The current token is the variable, for `++x` too.
func _increment_variable(op: String, is_postfix: bool) -> Value:
	var line: int = _line()
	var variable: Variable = _find_writable()
	if variable == null:
		return Value.new(Type.INT)
	_need_number(op, variable.type, line)
	_advance()
	_emit_load(variable, line)
	if is_postfix:
		_emit(Op.DUP, 0, 0, line)
	_emit_const(1, line)
	_emit(Op.BINARY, BINARY[op[0]], 0, line)
	_emit_store(variable, line)
	if is_postfix:
		_emit(Op.POP, 0, 0, line)
		_advance()
	return Value.new(variable.type)


func _increment_element(element: Value, op: String, code: Op) -> Value:
	var line: int = _line()
	if element.load_address < 0 or not _begin_element_change(element):
		return element
	_need_number(op, element.type, line)
	_emit_element(code, element.array, line, 1 if op == "++" else -1)
	return Value.new(element.type)


func _need_number(op: String, type: Type, line: int) -> void:
	if type == Type.STRING:
		_fail(tr("'%s' needs a number, not a String") % op, line)


func _emit_cast(value: Value, type: Type, line: int) -> Value:
	if type == Type.VOID:
		_fail(tr("A value cannot be converted to void"), line)
	_fit(value, type, line)
	_emit(Op.CAST, type, 0, line)
	return Value.new(type, _convert_constant(value.constant, type))


## The size in bytes, which is known now. The expression inside never runs, as in C.
func _parse_sizeof() -> Value:
	var line: int = _line()
	_advance()
	var value: Value
	if _is("(") and _is_type(1):
		_advance()
		value = Value.new(_parse_type())
		_expect(")")
	else:
		var address: int = _here()
		value = _parse_unary()
		_discard(address)
	var bytes: int = SIZES.get(value.type, 0)
	if bytes == 0:
		_fail(tr("void has no size"), line)
	for length: int in value.shape:
		if length == 0:
			_fail(
				tr("The size of '%s' is not known inside the function: pass it as another parameter")
				% value.array.name,
				line
			)
		bytes *= length
	_emit_const(bytes, line)
	return Value.new(Type.INT, bytes)


func _parse_primary() -> Value:
	var line: int = _line()
	var value: Variant = _values[_pos]
	if _kinds[_pos] in [Token.NUMBER, Token.CHAR, Token.STRING]:
		var type: Type = Type.INT
		if _kinds[_pos] == Token.CHAR:
			type = Type.CHAR
		elif value is String:
			type = Type.STRING
		elif value is float:
			type = Type.FLOAT
		_advance()
		_emit_const(value, line)
		return _parse_postfix(Value.new(type, value if value is int else null), line)
	if _is("F") and _is("(", 1) and _kinds[_pos + 2] == Token.STRING and not _function_index.has("F"):
		# F("text") keeps text in the flash memory of a real board. Here it is just the text, see McuMemory
		_program.flash_texts[_program.constants.size()] = true
		_advance()
	if _accept("("):
		var inner: Value = _parse_value()
		_expect(")")
		return _parse_postfix(inner, line)
	if _is_type():
		var type: Type = _parse_type()
		_expect("(")
		var inner: Value = _parse_value()
		if type == Type.STRING and _accept(","):
			_need_single(inner, line)
			_parse_single()
			_expect(")")
			_emit(Op.NATIVE, Native.STRING_FORMAT, 2, line)
			return _parse_postfix(Value.new(Type.STRING), line)
		_expect(")")
		return _parse_postfix(_emit_cast(inner, type, line), line)
	if not _is_word() or UNSUPPORTED.has(value) or (KEYWORDS.has(value) and not CONSTANTS.has(value)):
		_unexpected(tr("Expected a value before %s"))
		return Value.new(Type.INT)
	if _is("::", 1):
		return _parse_postfix(_parse_static_call(line), line)
	var variable: Variable = _find_variable(value)
	if variable != null and METHODS.has(variable.type):
		return _parse_postfix(_parse_method_call(value, line), line)
	if variable == null and _is(".", 1):
		_advance()
		_advance()
		return _parse_postfix(_parse_call("%s.%s" % [value, _expect_name()], line), line)
	if _is("(", 1):
		_advance()
		return _parse_postfix(_parse_call(value, line), line)
	if _is("++", 1) or _is("--", 1):
		return _increment_variable(_values[_pos + 1], true)
	var named: Value = _parse_name(value, line)
	if named.load_address >= 0 and (_is("++") or _is("--")):
		named = _increment_element(named, _values[_pos], Op.POST_INCREMENT)
		_advance()
	return _parse_postfix(named, line)


## Handles chained `.method(...)` calls on String variables and string expressions.
func _parse_postfix(value: Value, line: int) -> Value:
	while not has_error() and value.type == Type.STRING and not value.is_array() and _is("."):
		var dot_line: int = _line()
		_advance()
		var method: String = _expect_name()
		if has_error():
			return Value.new(Type.INT)
		var native: Array = STRING_METHODS.get(method, [])
		if native.is_empty():
			var label: String = value.variable.name if value.variable != null else "String"
			_fail(tr("Unknown function %s()") % ("%s.%s" % [label, method]), dot_line)
			return Value.new(Type.INT)
		if native[0] == Native.STRING_TRIM:
			var trim_args: Array[Value] = _parse_arguments(native, [], dot_line)
			if not trim_args.is_empty():
				_fail(_describe_count("String.trim", 0, trim_args.size()), dot_line)
				return Value.new(Type.VOID)
			if value.variable != null:
				if value.variable.is_const:
					_fail(tr("'%s' is a constant and cannot be changed") % value.variable.name, dot_line)
					return Value.new(Type.VOID)
				_emit(Op.NATIVE, Native.STRING_TRIM, 1, dot_line)
				_emit_store(value.variable, dot_line)
				_emit(Op.POP, 0, 0, dot_line)
				_emit_const(null, dot_line)
			elif value.load_address >= 0:
				if _begin_element_change(value):
					_emit(Op.DUP_PAIR, 0, 0, dot_line)
					_emit_element(Op.LOAD_ELEMENT, value.array, dot_line)
					_emit(Op.NATIVE, Native.STRING_TRIM, 1, dot_line)
					_emit_element(Op.STORE_ELEMENT, value.array, dot_line)
					_emit(Op.POP, 0, 0, dot_line)
					_emit_const(null, dot_line)
			else:
				_emit(Op.NATIVE, Native.STRING_TRIM, 1, dot_line)
				_emit(Op.POP, 0, 0, dot_line)
				_emit_const(null, dot_line)
			value = Value.new(Type.VOID)
		else:
			var arguments: Array[Value] = _parse_arguments(native, [], dot_line)
			if has_error():
				return Value.new(Type.INT)
			value = _emit_native("String.%s" % method, native, arguments, dot_line, 1)
	return value


## A variable with its indexes, a constant or a pin.
func _parse_name(text: String, line: int) -> Value:
	var variable: Variable = _find_variable(text)
	var value := Value.new(Type.INT)
	if variable != null:
		_emit_load(variable, line)
		value = Value.new(variable.type, variable.constant)
		value.shape = variable.shape
		value.array = variable
		if variable.shape.is_empty():
			value.variable = variable
	elif CONSTANTS.has(text):
		var constant: Variant = CONSTANTS[text]
		_emit_const(constant, line)
		if constant is bool:
			value = Value.new(Type.BOOL, int(constant))
		elif constant is float:
			value = Value.new(Type.FLOAT, null)
		else:
			value = Value.new(Type.INT, int(constant))
	elif _resolve_pin(text) >= 0:
		_emit_const(_resolve_pin(text), line)
		value.constant = _resolve_pin(text)
	elif RegEx.create_from_string(BINARY_NAME_PATTERN).search(text) != null:
		var port_pin: String = _pins.find_by_name("P" + text)
		if not port_pin.is_empty():
			_fail(tr("%s could be a pin or a binary number: write P%s or 0b%s") % [
				text, text, text.substr(1),
			], line)
		value.constant = text.substr(1).bin_to_int()
		_emit_const(value.constant, line)
	elif text == "LED_BUILTIN":
		_fail(tr("%s has no LED_BUILTIN") % _pins.get_board_name(), line)
	elif RegEx.create_from_string("^(GPIO|IO|D|P[A-K])\\d+(_\\w+)?$").search(text) != null:
		_fail(_pins.describe_unknown(text), line)
	else:
		_fail(tr("Unknown name '%s'") % text, line)
	_advance()
	return _parse_indexes(value, text)


## The brackets after an array, if there are any.
func _parse_indexes(value: Value, text: String) -> Value:
	while _is("[") and not has_error():
		var line: int = _line()
		if not value.is_array():
			_fail(
				tr("'%s' is not an array") % text if value.load_address < 0
				else tr("There are too many indexes after '%s'") % text,
				line
			)
			break
		_advance()
		if _parse_single().type in [Type.FLOAT, Type.STRING]:
			_fail(tr("The index of '%s' must be a whole number") % text, line)
		_expect("]")
		var element := Value.new(value.type)
		element.shape = value.shape.slice(1)
		element.array = value.array
		element.load_address = _emit_element(Op.LOAD_ELEMENT, value.array, line)
		value = element
	return value


## The int a sketch uses for a named pin, or -1.
func _resolve_pin(text: String) -> int:
	if text == "LED_BUILTIN":
		return _pins.get_value(_pins.get_led_builtin())
	return _pins.get_value(_pins.find_by_name(text))


## The current token is the opening parenthesis.
func _parse_call(function_name: String, line: int) -> Value:
	var native: Array = NATIVES[function_name] if _is_native(function_name) else []
	var parameters: Array[Variable] = []
	if native.is_empty() and _function_index.has(function_name):
		parameters = _program.functions[_function_index[function_name]].parameters
	var arguments: Array[Value] = _parse_arguments(native, parameters, line)
	if has_error():
		return Value.new(Type.INT)
	var object_name: String = function_name.get_slice(".", 0) if function_name.contains(".") else ""
	var header: String = OBJECT_HEADERS.get(object_name, FUNCTION_HEADERS.get(function_name, ""))
	if not header.is_empty() and not _headers.has(header):
		_fail(tr("'%s' needs #include <%s> at the top of the sketch") % [object_name if not object_name.is_empty() else function_name, header], line)
	if not native.is_empty():
		return _emit_native(function_name, native, arguments, line)
	if function_name.contains("."):
		_fail(tr("Unknown function %s()") % function_name, line)
		return Value.new(Type.INT)
	var index: int = _get_function_index(function_name)
	_calls.append([index, arguments, line])
	_emit(Op.CALL, index, 0, line)
	return Value.new(_program.functions[index].type)


## A function of a library object. The current token is the name of the object.
func _parse_method_call(object_name: String, line: int) -> Value:
	var object: Value = _parse_name(object_name, line)
	_need_single(object, line)
	if not _is("."):
		_unexpected(tr("Expected a '.' and a function of '%s' before %%s") % object_name)
		return Value.new(Type.INT)
	_advance()
	var function_name: String = "%s.%s" % [object_name, _expect_name()]
	var native: Array = METHODS[object.type].get(function_name.get_slice(".", 1), [])
	if native.is_empty():
		_fail(tr("Unknown function %s()") % function_name, line)
		return Value.new(Type.INT)
	if MPU_OUT_METHODS.has(native[0]):
		return _parse_mpu_out_call(function_name, native[0], int(MPU_OUT_METHODS[native[0]]), line)
	var hidden: int = 1
	if native.size() > 3:
		_emit_const(native[3], line)
		hidden += 1
	var arguments: Array[Value] = _parse_arguments(native, [], line)
	if has_error():
		return Value.new(Type.INT)
	return _emit_native(function_name, native, arguments, line, hidden)


## Parses MPU6050 out-parameter calls like `mpu.getMotion6(&ax, &ay, &az, &gx, &gy, &gz)`.
## Strictly confines `&var` syntax to these MPU6050 wrapper methods without relaxing the general pointer ban.
func _parse_mpu_out_call(
	function_name: String, native_op: Native, expected_count: int, line: int
) -> Value:
	var out_vars: Array[Variable] = []
	_expect("(")
	var has_more: bool = not _is(")")
	while has_more and not has_error():
		var arg_line: int = _line()
		_expect("&")
		var variable: Variable = _find_writable()
		if variable != null:
			if variable.type in [Type.STRING, Type.VOID]:
				_fail(tr("%s() needs numeric variables for its output arguments") % function_name, arg_line)
			_advance()
			out_vars.append(variable)
		has_more = _accept(",")
	_expect(")")
	if has_error():
		return Value.new(Type.VOID)
	if out_vars.size() != expected_count:
		_fail(_describe_count(function_name, expected_count, out_vars.size()), line)
		return Value.new(Type.VOID)
	# Perform the real I2C burst read, leaving a result array [v0, v1, ...] on the stack.
	_emit(Op.NATIVE, native_op, 1, line)
	for i: int in range(out_vars.size()):
		if i < out_vars.size() - 1:
			_emit(Op.DUP, 0, 0, line)
		_emit_const(i, line)
		_emit(Op.LOAD_ELEMENT, 0, Type.INT, line)
		_emit_store(out_vars[i], line)
		_emit(Op.POP, 0, 0, line)
	_emit_const(null, line)
	return Value.new(Type.VOID)


## `Adafruit_NeoPixel::Color(255, 0, 0)`. The current token is the name of the class.
func _parse_static_call(line: int) -> Value:
	var class_text: String = _values[_pos]
	_advance()
	_advance()
	var method: String = _expect_name()
	if has_error():
		return Value.new(Type.INT)
	var function_name: String = "%s::%s" % [class_text, method]
	if not CLASSES.has(class_text) or not method in STATIC_METHODS.get(CLASSES[class_text][0], []):
		_fail(tr("Unknown function %s()") % function_name, line)
		return Value.new(Type.INT)
	var header: String = CLASSES[class_text][1]
	if not _headers.has(header):
		_fail(tr("'%s' needs #include <%s> at the top of the sketch") % [class_text, header], line)
	# In place of the object, which these functions do not look at
	_emit_const(0, line)
	var native: Array = METHODS[CLASSES[class_text][0]][method]
	var arguments: Array[Value] = _parse_arguments(native, [], line)
	if has_error():
		return Value.new(Type.INT)
	return _emit_native(function_name, native, arguments, line, 1)


## Everything in the parentheses of a call. `native` is the entry of a built-in function, or empty, and
## `parameters` are those of a function of the sketch.
func _parse_arguments(native: Array, parameters: Array[Variable], line: int) -> Array[Value]:
	var arguments: Array[Value] = []
	_expect("(")
	var has_more: bool = not _is(")")
	while has_more:
		var i: int = arguments.size()
		var cb_spec: Array = CALLBACK_ARGUMENTS.get(native[0], []) if not native.is_empty() else []
		var is_function: bool = not cb_spec.is_empty() and i == int(cb_spec[0])
		var value: Value = _parse_function_name(int(cb_spec[1]), String(cb_spec[2])) if is_function else _parse_value()
		var is_text: bool = (
			TEXT_ARGUMENTS.get(native[0], -1) == i if not native.is_empty()
			else i < parameters.size() and parameters[i].get_stored_type() == Type.STRING
		)
		if is_text and value.is_char_text():
			_emit(Op.TEXT, 0, 0, line)
			value = Value.new(Type.STRING)
		arguments.append(value)
		has_more = _accept(",")
	_expect(")")
	return arguments


## `onPress` or `&onPress` in attachInterrupt(), Wire.onReceive(), or Wire.onRequest(). Leaves the function index on stack.
func _parse_function_name(expected_params: int = 0, caller_name: String = "attachInterrupt") -> Value:
	_accept("&")
	var line: int = _line()
	var function_name: String = _values[_pos] if _is_word() else ""
	if function_name.is_empty() or KEYWORDS.has(function_name) or TYPES.has(function_name):
		_unexpected(tr("Expected the name of a function before %s"))
	elif _find_variable(function_name) != null:
		if caller_name == "attachInterrupt":
			_fail(tr("'%s' is a variable: attachInterrupt() needs the name of a function") % function_name, line)
		else:
			_fail(tr("'%s' is a variable: %s() needs the name of a function") % [function_name, caller_name], line)
	elif not _function_index.has(function_name):
		_fail(tr("Unknown function %s()") % function_name, line)
	elif _is("(", 1):
		if caller_name == "attachInterrupt":
			_fail(tr("attachInterrupt() needs only the name of the function: write %s without ()") % function_name, line)
		else:
			_fail(tr("%s() needs only the name of the function: write %s without ()") % [caller_name, function_name], line)
	else:
		_interrupt_functions.append([_function_index[function_name], line, expected_params, caller_name])
		_emit_const(_function_index[function_name], line)
		_advance()
	return Value.new(Type.INT)


## The call itself. `hidden` values are on the stack below the arguments.
func _emit_native(
	function_name: String, native: Array, arguments: Array[Value], line: int, hidden: int = 0
) -> Value:
	var allow_buffer_0: bool = (
		(
			arguments.size() == 2
			and native[0] in [Native.WIRE_WRITE, Native.SERIAL_WRITE, Native.SERIAL1_WRITE, Native.SOFT_SERIAL_WRITE]
		)
		or (arguments.size() >= 1 and native[0] == Native.TM1637_SET_SEGMENTS)
	) and arguments[0].is_array() and arguments[0].shape.size() == 1
	var allow_buffer_1: bool = (
		arguments.size() == 2
		and native[0] == Native.LCD_CREATE_CHAR
		and arguments[1].is_array()
		and arguments[1].shape.size() == 1
	)
	for i: int in range(arguments.size()):
		if (allow_buffer_0 and i == 0) or (allow_buffer_1 and i == 1):
			continue
		_need_single(arguments[i], line)
	var count: int = arguments.size()
	var fewest: int = native[1]
	var most: int = native[2]
	# attach() takes a pin, or a pin with both limits of the pulse
	var is_attach: bool = native[0] == Native.SERVO_ATTACH
	if count < fewest or count > most or (is_attach and count == 2):
		var text: String = _describe_count(function_name, most, count)
		if most - fewest > 1 and not is_attach:
			text = tr("%s() takes %d to %d arguments, not %d") % [function_name, fewest, most, count]
		elif fewest > 0 and fewest < most:
			text = tr("%s() takes %d or %d arguments, not %d") % [function_name, fewest, most, count]
		_fail(text, line)
	elif native[0] == Native.STRIP_SET_PIXEL and count == 3:
		_fail(tr("%s() takes the number of the LED and one color, or red, green and blue") % function_name, line)
	_emit(Op.NATIVE, native[0], count + hidden, line)
	return Value.new(_get_native_type(native[0], arguments))


## min(), max(), constrain() and abs() keep the type of their arguments, like the macros of Arduino.
static func _get_native_type(native: Native, arguments: Array[Value]) -> Type:
	if not native in [Native.MIN, Native.MAX, Native.CONSTRAIN, Native.ABS]:
		return NATIVE_TYPES.get(native, Type.VOID)
	var types: Array = arguments.map(func(value: Value) -> Type: return value.type)
	if types.has(Type.FLOAT):
		return Type.FLOAT
	if native != Native.ABS and types.count(Type.CHAR) == types.size():
		return Type.CHAR
	return Type.INT


# ---------------------------------------------------------------------------
# Constants, for array sizes and cases
# ---------------------------------------------------------------------------
## The int that an operator gives for two constants, or null when it is not known or has no result.
static func _calculate(op: String, left: Variant, right: Variant) -> Variant:
	if left == null or right == null:
		return null
	var a: int = left
	var b: int = right
	match op:
		"+":
			return a + b
		"-":
			return a - b
		"*":
			return a * b
		"/":
			# Dividing by -1 can overflow, which stops the processor
			@warning_ignore("integer_division")
			return null if b == 0 else -a if b == -1 else a / b
		"%":
			return null if b == 0 else 0 if b == -1 else a % b
		"==":
			return int(a == b)
		"!=":
			return int(a != b)
		"<":
			return int(a < b)
		"<=":
			return int(a <= b)
		">":
			return int(a > b)
		">=":
			return int(a >= b)
		"&&":
			return int(a != 0 and b != 0)
		"||":
			return int(a != 0 or b != 0)
		"&":
			return a & b
		"|":
			return a | b
		"^":
			return a ^ b
		"<<":
			return shift_left(a, b) if b >= 0 and b <= MAX_SHIFT else null
		">>":
			return shift_right(a, b) if b >= 0 and b <= MAX_SHIFT else null
	return null


## The constant after it is stored in a variable of this type, or null when that is not a whole number.
static func _convert_constant(constant: Variant, type: Type) -> Variant:
	if constant == null or type in [Type.VOID, Type.FLOAT, Type.STRING]:
		return null
	if type == Type.BOOL:
		return int(constant != 0)
	if type in [Type.UINT16, Type.INT16, Type.UINT32, Type.INT32]:
		return wrap_to_size(constant, type)
	return constant if type == Type.INT else wrap_to_8_bits(constant, type)


## What is left of a number in a byte (0 to 255) or a char (-128 to 127).
static func wrap_to_8_bits(value: int, type: Type) -> int:
	return value & 0xFF if type == Type.BYTE else ((value & 0xFF) ^ 0x80) - 0x80


## The same for the types with 16 and 32 bits.
static func wrap_to_size(value: int, type: Type) -> int:
	match type:
		Type.UINT16:
			return value & 0xFFFF
		Type.INT16:
			return ((value & 0xFFFF) ^ 0x8000) - 0x8000
		Type.UINT32:
			return value & 0xFFFFFFFF
	return ((value & 0xFFFFFFFF) ^ 0x80000000) - 0x80000000


## GDScript refuses to shift negative numbers. These follow C, where the sign stays. `bits` is 0 to 63.
static func shift_left(value: int, bits: int) -> int:
	return value << bits if value >= 0 else value * (1 << bits)


static func shift_right(value: int, bits: int) -> int:
	return value >> bits if value >= 0 else ~(~value >> bits)
