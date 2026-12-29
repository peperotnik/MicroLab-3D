class_name McuPinMap
extends RefCounted
## Maps the pins a sketch names to component pin IDs of one MCU board.
## In a sketch every pin is an int, so `const int LED = PC13;` works: a numbered GPIO is its own
## number and other pins (STM32) get a handle from HANDLE_BASE upwards.

const HANDLE_BASE: int = 0x10000
## Header pins whose ID does not carry their number. On an Arduino, A0 is also pin 14, and so on.
const NUMBER_ALIASES: Dictionary = {
	"TX0": 1, "RX0": 3,
	"D0_RX": 0, "D1_TX": 1,
	"A0": 14, "A1": 15, "A2": 16, "A3": 17, "A4_SDA": 18, "A5_SCL": 19, "A6": 20, "A7": 21,
	"A4": 18, "A5": 19,
}
## Second header pins of the Arduino Uno -> the pin of the chip they are wired to.
const SAME_PINS: Dictionary = {"SDA": "A4", "SCL": "A5"}
## Typed as signals in the board data, but not reachable from a sketch.
const NOT_PROGRAMMABLE: PackedStringArray = [
	"EN", "VIN", "AREF", "RST", "RST_2", "RESET", "VBAT", "SWDIO", "SWCLK",
	"ICSP_MISO", "ICSP_SCK", "ICSP_MOSI", "ICSP_RST",
]
## Boards where only some pins have an interrupt, in the order of the interrupt numbers. On the others, every
## pin has one, with the number that the pin has in a sketch.
const INTERRUPT_PINS: Dictionary = {
	"arduino_nano": ["D2", "D3"],
	"arduino_uno": ["D2", "D3"],
}
const NO_INTERRUPT: int = -1

## Default hardware I2C pins per board: { "sda", "scl" }.
const DEFAULT_I2C_PINS: Dictionary = {
	"arduino_uno": { "sda": "A4", "scl": "A5" },
	"arduino_nano": { "sda": "A4_SDA", "scl": "A5_SCL" },
	"esp32_c3_supermini": { "sda": "GPIO8", "scl": "GPIO9_SCL" },
	"esp32_s3_devkitc": { "sda": "GPIO8_SDA", "scl": "GPIO9_SCL" },
	"esp32_wroom_32": { "sda": "GPIO21_SDA", "scl": "GPIO22_SCL" },
	"stm32_bluepill": { "sda": "PB7_SDA", "scl": "PB6_SCL" },
}
## Default hardware SPI pins per board: { "mosi", "miso", "sck", "ss" }.
const DEFAULT_SPI_PINS: Dictionary = {
	"arduino_uno": { "mosi": "D11", "miso": "D12", "sck": "D13", "ss": "D10" },
	"arduino_nano": { "mosi": "D11", "miso": "D12", "sck": "D13", "ss": "D10" },
	"esp32_c3_supermini": { "mosi": "GPIO6_MOSI", "miso": "GPIO5_MISO", "sck": "GPIO4_SCK", "ss": "GPIO7_CS" },
	"esp32_s3_devkitc": { "mosi": "GPIO11_MOSI", "miso": "GPIO13_MISO", "sck": "GPIO12_SCK", "ss": "GPIO10_CS" },
	"esp32_wroom_32": { "mosi": "GPIO23_MOSI", "miso": "GPIO19_MISO", "sck": "GPIO18_SCK", "ss": "GPIO5_CS" },
	"stm32_bluepill": { "mosi": "PA7_MOSI", "miso": "PA6_MISO", "sck": "PA5_SCK", "ss": "PA4_NSS" },
}
## Default hardware UART0 (Serial) pins per board: { "tx", "rx" }.
const DEFAULT_UART0_PINS: Dictionary = {
	"arduino_uno": { "tx": "D1", "rx": "D0" },
	"arduino_nano": { "tx": "D1_TX", "rx": "D0_RX" },
	"esp32_c3_supermini": { "tx": "GPIO21_TX", "rx": "GPIO20_RX" },
	"esp32_s3_devkitc": { "tx": "GPIO43_TX", "rx": "GPIO44_RX" },
	"esp32_wroom_32": { "tx": "TX0", "rx": "RX0" },
	"stm32_bluepill": { "tx": "PA9_TX", "rx": "PA10_RX" },
}
## Default hardware UART1 (Serial1) pins on multi-UART boards: { "tx", "rx" }. Empty on AVR Uno/Nano.
const DEFAULT_UART1_PINS: Dictionary = {
	"esp32_c3_supermini": { "tx": "GPIO21_TX", "rx": "GPIO20_RX" },
	"esp32_s3_devkitc": { "tx": "GPIO17", "rx": "GPIO18" },
	"esp32_wroom_32": { "tx": "GPIO17_TX2", "rx": "GPIO16_RX2" },
	"stm32_bluepill": { "tx": "PA2", "rx": "PA3" },
}

var _board: ComponentData
## Sketch value -> component pin ID.
var _id_by_value: Dictionary = {}
var _value_by_id: Dictionary = {}
## Part of an ID that only one pin has ("PC13", "SDA") -> component pin ID.
var _id_by_part: Dictionary = {}
## Part names shared by multiple pins on this board (e.g. "MOSI" on ESP32-WROOM-32 HSPI + VSPI).
var _ambiguous_parts: Dictionary = {}
var _numbered_name: RegEx = RegEx.create_from_string("^(?:GPIO|IO|D)(\\d{1,3})$")


func _init(board: ComponentData) -> void:
	_board = board
	var gpio_part: RegEx = RegEx.create_from_string("GPIO(\\d+)")
	var part_counts: Dictionary = {}
	for pin: Dictionary in board.pins:
		var id: String = pin["id"]
		if pin["type"] in ["power", "gnd"] or NOT_PROGRAMMABLE.has(id):
			continue
		if SAME_PINS.has(id) and not board.get_pin(SAME_PINS[id]).is_empty():
			_id_by_part[id] = SAME_PINS[id]
			continue
		var found: RegExMatch = gpio_part.search(id)
		if found == null:
			found = _numbered_name.search(id)
		var value: int = HANDLE_BASE + _value_by_id.size()
		if found != null:
			value = found.get_string(1).to_int()
		elif NUMBER_ALIASES.has(id):
			value = NUMBER_ALIASES[id]
		_id_by_value[value] = id
		_value_by_id[id] = value
		for part: String in id.split("_", false):
			part_counts[part] = int(part_counts.get(part, 0)) + 1
			_id_by_part[part] = id
	for part: String in part_counts:
		if part_counts[part] > 1:
			_id_by_part.erase(part)
			_ambiguous_parts[part] = true


func has_pin(pin_id: String) -> bool:
	return _value_by_id.has(pin_id)


## The int a sketch uses for a component pin ID, or -1.
func get_value(pin_id: String) -> int:
	return _value_by_id.get(pin_id, -1)


## Component pin ID for a pin number or handle, or "".
func find_by_value(value: int) -> String:
	return _id_by_value.get(value, "")


## Like find_by_value(), but on boards with pins named A0, A1 and so on, analogRead(0) means A0.
func find_analog_by_value(value: int) -> String:
	var channel_id: String = _id_by_part.get("A%d" % value, "")
	return channel_id if not channel_id.is_empty() else find_by_value(value)


## Component pin ID for a name in a sketch, or "". GPIO numbers come before parts of an ID:
## on the ESP32-WROOM-32, D2 is GPIO2 and not the flash pin D2_GPIO9.
func find_by_name(pin_name: String) -> String:
	if has_pin(pin_name):
		return pin_name
	var numbered: RegExMatch = _numbered_name.search(pin_name)
	if numbered != null:
		var id: String = find_by_value(numbered.get_string(1).to_int())
		if not id.is_empty():
			return id
	if _id_by_part.has(pin_name):
		return _id_by_part[pin_name]
	if _ambiguous_parts.has(pin_name):
		return ""
	# Standard Arduino bus pin aliases (SDA, SCL, MOSI, MISO, SCK, SS) when not ambiguous on this board
	var i2c: Dictionary = get_default_i2c_pins()
	if pin_name == "SDA" and i2c.has("sda"):
		return i2c["sda"]
	if pin_name == "SCL" and i2c.has("scl"):
		return i2c["scl"]
	var spi: Dictionary = get_default_spi_pins()
	match pin_name:
		"MOSI":
			return spi.get("mosi", "")
		"MISO":
			return spi.get("miso", "")
		"SCK":
			return spi.get("sck", "")
		"SS":
			return spi.get("ss", "")
	return ""


## Default hardware I2C pins { "sda", "scl" } for this board, or {}.
func get_default_i2c_pins() -> Dictionary:
	if DEFAULT_I2C_PINS.has(_board.id):
		return (DEFAULT_I2C_PINS[_board.id] as Dictionary).duplicate()
	var sda: String = ""
	var scl: String = ""
	for pin: Dictionary in _board.pins:
		var pid: String = String(pin["id"])
		if pid.contains("SDA") and sda.is_empty():
			sda = pid
		elif pid.contains("SCL") and scl.is_empty():
			scl = pid
	return { "sda": sda, "scl": scl } if not sda.is_empty() and not scl.is_empty() else {}


## Default hardware SPI pins { "mosi", "miso", "sck", "ss" } for this board, or {}.
func get_default_spi_pins() -> Dictionary:
	if DEFAULT_SPI_PINS.has(_board.id):
		return (DEFAULT_SPI_PINS[_board.id] as Dictionary).duplicate()
	return {}


## Default hardware UART pins { "tx", "rx" } for port 0 (Serial) or 1 (Serial1), or {}.
func get_default_uart_pins(port: int = 0) -> Dictionary:
	var table: Dictionary = DEFAULT_UART0_PINS if port == 0 else DEFAULT_UART1_PINS
	if table.has(_board.id):
		return (table[_board.id] as Dictionary).duplicate()
	return {}


## What digitalPinToInterrupt() gives for a component pin ID.
func get_interrupt(pin_id: String) -> int:
	if INTERRUPT_PINS.has(_board.id):
		return (INTERRUPT_PINS[_board.id] as Array).find(pin_id)
	return get_value(pin_id)


## Component pin ID for the number of an interrupt, or "".
func find_by_interrupt(interrupt: int) -> String:
	if INTERRUPT_PINS.has(_board.id):
		var pin_ids: Array = INTERRUPT_PINS[_board.id]
		return pin_ids[interrupt] if interrupt >= 0 and interrupt < pin_ids.size() else ""
	return find_by_value(interrupt)


## Error text for attachInterrupt() with a number that find_by_interrupt() does not know.
func describe_unknown_interrupt(interrupt: int) -> String:
	if INTERRUPT_PINS.has(_board.id):
		var numbers: Array = (INTERRUPT_PINS[_board.id] as Array).map(get_value)
		return tr("On %s only these pins have an interrupt: %s. Use digitalPinToInterrupt() with one of them") % [
			_board.name, ", ".join(numbers.map(str)),
		]
	return tr("There is no interrupt %d on %s: use digitalPinToInterrupt() with a pin of the board") % [
		interrupt, _board.name,
	]


## Component pin ID behind LED_BUILTIN, or "" when the board has none on record.
func get_led_builtin() -> String:
	var roles: Dictionary = FirmwarePresets.BOARD_PINS.get(_board.id, {})
	return find_by_name(roles.get("builtin_led", ""))


func get_board_name() -> String:
	return _board.name


func describe_unknown(pin_text: String) -> String:
	if not _board.get_pin(pin_text).is_empty():
		return tr("Pin %s on %s cannot be used by a sketch") % [pin_text, _board.name]
	return tr("Unknown pin %s on %s") % [pin_text, _board.name]
