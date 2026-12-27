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

var _board: ComponentData
## Sketch value -> component pin ID.
var _id_by_value: Dictionary = {}
var _value_by_id: Dictionary = {}
## Part of an ID that only one pin has ("PC13", "SDA") -> component pin ID.
var _id_by_part: Dictionary = {}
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
	return _id_by_part.get(pin_name, "")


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
