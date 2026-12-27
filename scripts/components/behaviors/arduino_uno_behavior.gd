class_name ArduinoUnoBehavior
extends McuBoardBehavior
## An Arduino Uno R3. It adds the look of the board, its power LED, and the L LED on D13. Wires plug into its
## female headers. The USB and barrel connectors are only drawn: power comes from the USB Power switch of the
## Inspector or from VIN.

## The board rests on the ends of its solder joints.
const PCB_BOTTOM_MM: float = 0.9
const PCB_TOP_MM: float = 2.5
const PCB_COLOR := Color(0.0, 0.36, 0.42)
## Outline of the real board, with the step at its right end.
const OUTLINE_MM: Array[Vector2] = [
	Vector2(-34.29, -26.67), Vector2(30.226, -26.67), Vector2(31.75, -25.146), Vector2(31.75, -13.716),
	Vector2(34.29, -11.176), Vector2(34.29, 21.59), Vector2(31.75, 24.13), Vector2(31.75, 26.67),
	Vector2(-34.29, 26.67),
]
const HOLES_MM: Array[Vector2] = [
	Vector2(-20.32, 24.13), Vector2(-19.05, -24.13), Vector2(31.75, 19.05), Vector2(31.75, -8.89),
]
const HOLE_RADIUS_MM: float = 1.6
## Distance of the pin names from the pins.
const LABEL_OFFSET_MM: float = 2.35
const PWM_PINS: PackedStringArray = ["D3", "D5", "D6", "D9", "D10", "D11"]
## Names on the board where they differ from the pin ID.
const SILK_NAMES: Dictionary = { "RESET": "RST" }
## IOREF and RST are long names side by side: smaller capitals. IOREF also spreads toward the unused position.
const TIGHT_PINS: PackedStringArray = ["IOREF", "RESET"]
const TIGHT_LABEL_HEIGHT_MM: float = 0.82
const IOREF_SHIFT_X_MM: float = -0.6
const IOREF_WIDTH_MM: float = 2.6
## The position of the power header that is not connected, so it has no opening.
const UNUSED_POSITION_MM := Vector3(-6.35, 11.0, 24.13)

const LED_PIN: String = "D13"
const LED_OFF_COLOR := Color(0.32, 0.26, 0.14)
const LED_ON_COLOR := Color(1.0, 0.62, 0.12)
const LED_ENERGY: float = 3.0
## TX and RX are not simulated and stay dark.
const LEDS_MM: Dictionary = {
	"L": Vector2(-6.4, -16.6), "TX": Vector2(-6.4, -13.2), "RX": Vector2(-6.4, -11.2), "ON": Vector2(23.4, -13.2),
}
const RESET_MM := Vector2(-28.4, -21.9)
const RESET_SIZE_MM := Vector2(5.2, 5.2)

const USB_SIZE_MM := Vector3(12.0, 10.9, 12.0)
const USB_Z_MM: float = -11.43
const JACK_SIZE_MM := Vector3(12.2, 10.9, 9.0)
const JACK_Z_MM: float = 19.05
const DIP_MM := Vector2(11.4, 12.2)


## The pins are in tall black headers, where nobody would see it, so it is on the board next to them.
func get_burn_mark_mm(pin_id: String) -> Vector3:
	var pos_mm: Vector3 = super(pin_id)
	return Vector3(pos_mm.x, PCB_TOP_MM, pos_mm.z - signf(pos_mm.z) * LABEL_OFFSET_MM)


func has_top_label() -> bool:
	return false


## USB and barrel connector at -X, the digital pins at the rear, power and analog pins at the front, and the
## ICSP pins at +X.
func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	var on_mm: Vector2 = LEDS_MM["ON"]
	var l_mm: Vector2 = LEDS_MM["L"]
	BoardDetails.add_lens(parent, "PowerIndicatorLED", make_indicator(), on_mm.x, on_mm.y, PCB_TOP_MM)
	BoardDetails.add_lens(
		parent, "BuiltinLED", make_led(LED_OFF_COLOR, LED_ON_COLOR, LED_ENERGY), l_mm.x, l_mm.y, PCB_TOP_MM
	)
	add_button(parent, RESET_BUTTON, RESET_MM, PCB_TOP_MM, RESET_SIZE_MM, Color(0.62, 0.10, 0.09))


## Part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func get_led_level(solution: CircuitSolution) -> float:
	return clampf(solution.get_pin_voltage(component, LED_PIN) / data.get_logic_v(), 0.0, 1.0)


func _draw(body: PartMesh, silk: PartMesh) -> void:
	body.drilled_board(
		PartMaterials.solder_mask(PCB_COLOR, 0.45), PartMaterials.board_edge(), PackedVector2Array(OUTLINE_MM),
		PCB_TOP_MM - PCB_BOTTOM_MM, PCB_BOTTOM_MM, PackedVector2Array(HOLES_MM), HOLE_RADIUS_MM
	)
	_draw_headers(body, silk)
	_draw_connectors(body, silk)
	_draw_microcontroller(body, silk)
	_draw_small_parts(body, silk)


func _draw_headers(body: PartMesh, silk: PartMesh) -> void:
	var ink: Material = PartMaterials.silk()
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.pin(body, PartMaterials.tin(), pos_mm.x, pos_mm.z, 0.0, PCB_BOTTOM_MM)
		if pin.has("male_pin"):
			BoardDetails.header_strip(body, pos_mm.x, 1, pos_mm.z, PCB_TOP_MM)
			BoardDetails.pin(body, PartMaterials.gold(), pos_mm.x, pos_mm.z, PCB_TOP_MM, pos_mm.y)
			continue
		BoardDetails.female_header(body, silk, pos_mm, PCB_TOP_MM)
		var height_mm: float = TIGHT_LABEL_HEIGHT_MM if TIGHT_PINS.has(pin["id"]) else BoardDetails.LABEL_HEIGHT_MM
		var x_mm: float = pos_mm.x
		var width_mm: float = BoardDetails.LABEL_WIDTH_MM
		if pin["id"] == "IOREF":
			x_mm += IOREF_SHIFT_X_MM
			width_mm = IOREF_WIDTH_MM
		silk.text(
			ink, get_silk_name(pin["id"]), height_mm,
			Vector3(x_mm, PCB_TOP_MM, pos_mm.z - signf(pos_mm.z) * LABEL_OFFSET_MM), width_mm
		)
	BoardDetails.header_strip(
		body, UNUSED_POSITION_MM.x, 1, UNUSED_POSITION_MM.z, PCB_TOP_MM, UNUSED_POSITION_MM.y - PCB_TOP_MM
	)
	silk.text(ink, "DIGITAL (PWM~)", 1.15, Vector3(16.5, PCB_TOP_MM, -19.6))
	silk.text(ink, "TX", 1.0, Vector3(26.67, PCB_TOP_MM, -20.1))
	silk.text(ink, "RX", 1.0, Vector3(29.21, PCB_TOP_MM, -20.1))
	silk.text(ink, "POWER", 1.15, Vector3(3.8, PCB_TOP_MM, 20.1))
	silk.text(ink, "ANALOG IN", 1.15, Vector3(22.9, PCB_TOP_MM, 20.1))
	silk.text(ink, "ICSP", 1.0, Vector3(30.6, PCB_TOP_MM, 3.6))
	silk.disc(ink, 0.35, 0.0, Vector3(27.4, PCB_TOP_MM, -3.81), 12)


## The name printed beside a pin: digital pins by their number, with ~ for PWM.
static func get_silk_name(pin_id: String) -> String:
	if SILK_NAMES.has(pin_id):
		return SILK_NAMES[pin_id]
	if pin_id.begins_with("D"):
		return ("~" if PWM_PINS.has(pin_id) else "") + pin_id.trim_prefix("D")
	return pin_id.get_slice("_", 0)


func _draw_connectors(body: PartMesh, silk: PartMesh) -> void:
	var left: float = OUTLINE_MM[0].x
	BoardDetails.usb_socket(body, USB_SIZE_MM, left, USB_Z_MM, PCB_TOP_MM, 0.9, 5.4)
	# The barrel jack: a block with a round opening toward -X, and the pin in the middle of it
	const LIP_MM: float = 0.7
	const BARREL_MM: float = 4.2
	const OPENING_MM: float = 3.15
	var middle := Vector3(left + LIP_MM, PCB_TOP_MM + JACK_SIZE_MM.y * 0.5, JACK_Z_MM)
	body.box(
		PartMaterials.black_plastic(), JACK_SIZE_MM - Vector3(LIP_MM, 0.0, 0.0),
		middle + Vector3((JACK_SIZE_MM.x - LIP_MM) * 0.5, 0.0, 0.0), 0.35
	)
	body.at = Transform3D(Basis(Vector3.BACK, Vector3.LEFT, Vector3.DOWN), middle)
	body.ring(PartMaterials.black_plastic(), BARREL_MM, OPENING_MM, LIP_MM, Vector3.ZERO, 32)
	body.disc(PartMaterials.cavity(), OPENING_MM, 0.0, Vector3.ZERO, 32)
	body.cylinder(PartMaterials.tin(), 1.0, LIP_MM - 0.1, Vector3(0.0, (LIP_MM - 0.1) * 0.5, 0.0), 0.2, 16)
	body.at = Transform3D.IDENTITY
	silk.frame(
		PartMaterials.silk(), Vector2(JACK_SIZE_MM.x, JACK_SIZE_MM.z + 0.8),
		Vector3(left + JACK_SIZE_MM.x * 0.5 + 0.3, PCB_TOP_MM, JACK_Z_MM)
	)


## An ATmega328P in its socket.
func _draw_microcontroller(body: PartMesh, silk: PartMesh) -> void:
	const LEADS_PER_SIDE: int = 14
	const SOCKET_HEIGHT_MM: float = 4.0
	const ROW_MM: float = 3.81
	var chip := Vector3(34.8, 3.3, 6.6)
	var middle := Vector3(DIP_MM.x, PCB_TOP_MM, DIP_MM.y)
	for side: float in [-1.0, 1.0]:
		body.box(
			PartMaterials.black_plastic(), Vector3(35.6, SOCKET_HEIGHT_MM, 2.5),
			middle + Vector3(0.0, SOCKET_HEIGHT_MM * 0.5, side * ROW_MM), 0.2
		)
		for i: int in LEADS_PER_SIDE:
			var x_mm: float = (i - (LEADS_PER_SIDE - 1) * 0.5) * BoardDetails.PITCH_MM
			body.box(
				PartMaterials.tin(), Vector3(1.4, 1.7, 0.26), middle + Vector3(x_mm, SOCKET_HEIGHT_MM + 0.85, side * ROW_MM), 0.05
			)
			body.box(
				PartMaterials.tin(), Vector3(1.4, 0.26, 0.7),
				middle + Vector3(x_mm, SOCKET_HEIGHT_MM + 1.6, side * (ROW_MM - 0.3))
			)
	for x_mm: float in [-16.6, 0.0, 16.6]:
		body.box(
			PartMaterials.black_plastic(), Vector3(2.2, 2.6, 5.4), middle + Vector3(x_mm, SOCKET_HEIGHT_MM * 0.5, 0.0)
		)
	body.box(
		PartMaterials.epoxy(), chip, middle + Vector3(0.0, SOCKET_HEIGHT_MM + 0.1 + chip.y * 0.5, 0.0), 0.35
	)
	var lid: Vector3 = middle + Vector3(0.0, SOCKET_HEIGHT_MM + 0.1 + chip.y, 0.0)
	# Pin 1 is at the notch
	silk.disc(PartMaterials.cavity(), 1.1, 0.0, lid + Vector3(-chip.x * 0.5 + 1.7, 0.0, 0.0), 20)
	silk.disc(PartMaterials.laser(), 0.4, 0.0, lid + Vector3(-chip.x * 0.5 + 1.5, 0.0, 2.1), 14)
	silk.text(PartMaterials.laser(), "ATMEGA328P-PU", 1.5, lid + Vector3(0.6, 0.0, -1.0))


func _draw_small_parts(body: PartMesh, silk: PartMesh) -> void:
	var top: float = PCB_TOP_MM
	var ink: Material = PartMaterials.silk()
	BoardDetails.button(body, RESET_MM.x, RESET_MM.y, top, RESET_SIZE_MM)
	silk.text(ink, "RESET", 1.0, Vector3(RESET_MM.x + 5.0, top, RESET_MM.y))

	var dark_lens: Material = PartMaterials.make(LED_OFF_COLOR, 0.22)
	for led: String in LEDS_MM:
		var at_mm: Vector2 = LEDS_MM[led]
		BoardDetails.led_base(body, at_mm.x, at_mm.y, top)
		if led == "TX" or led == "RX":
			body.box(dark_lens, Vector3(1.1, 0.45, 0.9), Vector3(at_mm.x, top + 0.52, at_mm.y), 0.12)
		silk.text(ink, led, 1.05, Vector3(at_mm.x - 2.3, top, at_mm.y))

	silk.text(ink, "UNO", 4.2, Vector3(8.4, top, -12.6))
	silk.text(ink, "REV3", 1.9, Vector3(8.4, top, -8.2))

	# The USB chip with the 16 MHz crystal, and the resonator of the microcontroller
	body.at = Transform3D(Basis.IDENTITY, Vector3(-14.8, 0.0, -13.6))
	silk.at = body.at
	BoardDetails.quad_flat_pack(body, 5.0, 8, 0.5, 0.7, top)
	silk.text(PartMaterials.laser(), "16U2", 0.9, Vector3(0.0, top + 1.5, 0.0))
	body.at = Transform3D.IDENTITY
	silk.at = body.at
	BoardDetails.crystal(body, Vector3(11.0, 3.4, 4.4), -14.2, -4.8, top)
	silk.text(PartMaterials.make(Color(0.24, 0.25, 0.26), 0.7), "16.000", 1.1, Vector3(-14.2, top + 3.4, -4.8))
	body.box(PartMaterials.make(Color(0.55, 0.40, 0.24), 0.6), Vector3(3.2, 0.9, 1.3), Vector3(-1.6, top + 0.45, 4.2), 0.12)

	# 5 V regulator and the capacitors behind the barrel jack
	BoardDetails.chip(body, Vector3(6.5, 1.6, 3.5), -28.6, 7.2, top)
	body.box(PartMaterials.tin(), Vector3(3.0, 0.3, 1.5), Vector3(-28.6, top + 0.15, 4.9), 0.08)
	for i: int in 3:
		body.box(PartMaterials.tin(), Vector3(0.75, 0.3, 1.5), Vector3(-30.9 + i * 2.3, top + 0.15, 9.5), 0.08)
	silk.text(PartMaterials.laser(), "5.0", 0.9, Vector3(-28.6, top + 1.65, 7.2))
	for z: float in [9.4, 17.0]:
		_draw_capacitor(body, silk, Vector3(-17.0, top, z))
	for spec: Array in [
		[-21.0, -4.6, true, true], [-21.0, -1.6, true, true],
		[-2.6, -16.6, false, false], [-2.6, -13.2, false, false], [-2.6, -11.2, false, false], [-8.6, 0.8, true, false],
		[-23.2, 2.0, true, false], [-22.6, 8.6, true, true], [1.8, 4.2, false, false], [24.8, -6.4, true, true],
		[24.8, 0.6, true, true], [26.4, -16.0, false, false], [-9.4, 7.4, false, true], [-9.4, 11.6, true, true],
	]:
		BoardDetails.passive(body, spec[0], spec[1], top, spec[2], spec[3])


## A surface-mount electrolytic capacitor on its square base. The black segment marks the negative side.
func _draw_capacitor(body: PartMesh, silk: PartMesh, base_mm: Vector3) -> void:
	const RADIUS_MM: float = 3.1
	const HEIGHT_MM: float = 5.4
	body.box(PartMaterials.black_plastic(), Vector3(6.6, 0.8, 6.6), base_mm + Vector3(0.0, 0.4, 0.0), 0.2)
	body.cylinder(
		PartMaterials.brushed(), RADIUS_MM, HEIGHT_MM - 0.8, base_mm + Vector3(0.0, 0.4 + HEIGHT_MM * 0.5, 0.0), 0.3, 32
	)
	var lid: Vector3 = base_mm + Vector3(0.0, HEIGHT_MM, 0.0)
	body.prism(
		PartMaterials.black_plastic(), PartMesh.arc(RADIUS_MM - 0.32, 120.0, 240.0, 12), PartMesh.MARK_OFFSET_MM, lid
	)
	silk.text(PartMaterials.make(Color(0.16, 0.17, 0.18), 0.8), "47", 1.1, lid + Vector3(0.7, 0.0, -0.7))
	silk.text(PartMaterials.make(Color(0.16, 0.17, 0.18), 0.8), "25V", 1.1, lid + Vector3(0.7, 0.0, 1.0))
