class_name Esp32S3Behavior
extends McuBoardBehavior
## An ESP32-S3-DevKitC-1. It adds the look of the board, its power LED, and the RGB LED on GPIO48. A real
## one takes a serial color code; here the level or PWM duty of the pin sets the brightness of white light.

## The board stands on its header, see BenchLegs. Wires attach on its top side.
const PCB_TOP_MM: float = 10.1
const PCB_THICKNESS_MM: float = 1.6
const HOLE_POS_MM := Vector2(29.2, 10.9)
const HOLE_RADIUS_MM: float = 1.05
const LABEL_Z_MM: float = 8.95
const MODULE_TOP_MM: float = PCB_TOP_MM + 0.6
const MODULE_Z_MM: float = 0.65
const POWER_LED_MM := Vector2(1.4, -4.6)
const RGB_LED_MM := Vector2(1.4, 4.0)
const RGB_LED_PIN: String = "GPIO48"
const RGB_OFF_COLOR := Color(0.46, 0.49, 0.48)
const RGB_ON_COLOR := Color(0.86, 0.90, 1.0)
const RGB_ENERGY: float = 1.2
const RESET_MM := Vector2(-17.6, -4.9)
const BOOT_MM := Vector2(-17.6, 4.1)
const BUTTON_SIZE_MM := Vector2(4.4, 3.4)
const BUTTON_COLOR := Color(0.62, 0.63, 0.62)
## Short names as they are printed on the board. All others are the GPIO number.
const SILK_NAMES: Dictionary = { "GPIO43_TX": "TX", "GPIO44_RX": "RX" }


func has_top_label() -> bool:
	return false


## USB sockets at -X, the radio module with its antenna at +X, one header below each long edge.
func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	BenchLegs.add(parent, data)
	BoardDetails.add_lens(
		parent, "PowerIndicatorLED", make_indicator(), POWER_LED_MM.x, POWER_LED_MM.y, PCB_TOP_MM
	)
	var lens: MeshInstance3D = PartMesh.add_piece(
		parent, data, "RgbLED",
		func(piece: PartMesh) -> void: piece.cylinder(PartMaterials.silk(), 1.25, 0.12, Vector3.ZERO, 0.05),
		make_led(RGB_OFF_COLOR, RGB_ON_COLOR, RGB_ENERGY)
	)
	lens.position = Units.mm_v3(RGB_LED_MM.x, PCB_TOP_MM + 1.35, RGB_LED_MM.y)
	add_button(parent, RESET_BUTTON, RESET_MM, PCB_TOP_MM, BUTTON_SIZE_MM, BUTTON_COLOR)
	add_button(parent, BOOT_BUTTON, BOOT_MM, PCB_TOP_MM, BUTTON_SIZE_MM, BUTTON_COLOR)


func get_led_level(solution: CircuitSolution) -> float:
	return clampf(solution.get_pin_voltage(component, RGB_LED_PIN) / data.get_logic_v(), 0.0, 1.0)


## Part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var top: float = PCB_TOP_MM
	var ink: Material = PartMaterials.silk()
	body.circuit_board(
		PartMaterials.solder_mask(Color(0.030, 0.032, 0.036), 0.72), PartMaterials.board_edge(),
		Vector3(dims.x, PCB_THICKNESS_MM, dims.z), PCB_TOP_MM - PCB_THICKNESS_MM, HOLE_POS_MM, HOLE_RADIUS_MM
	)
	for x: float in [-HOLE_POS_MM.x, HOLE_POS_MM.x]:
		for z: float in [-HOLE_POS_MM.y, HOLE_POS_MM.y]:
			silk.disc(PartMaterials.gold(), HOLE_RADIUS_MM + 0.5, HOLE_RADIUS_MM, Vector3(x, top, z))

	_draw_headers(body, silk)
	_draw_module(body, silk)

	for spec: Array in [["USB", -3.3], ["UART", 4.5]]:
		BoardDetails.usb_socket(body, Vector3(6.8, 2.8, 7.6), -dims.x * 0.5, spec[1], top, 1.35, 0.7)
		silk.text(ink, spec[0], 0.95, Vector3(-22.6, top, spec[1] + 2.2))
	BoardDetails.button(body, RESET_MM.x, RESET_MM.y, top, BUTTON_SIZE_MM)
	BoardDetails.button(body, BOOT_MM.x, BOOT_MM.y, top, BUTTON_SIZE_MM)
	silk.text(ink, "RST", 1.1, Vector3(-17.6, top, -2.0))
	silk.text(ink, "BOOT", 1.1, Vector3(-17.6, top, 7.0))

	# USB bridge and voltage regulator
	BoardDetails.chip(body, Vector3(4.6, 0.85, 4.6), -10.6, 4.3, top)
	body.text(PartMaterials.laser(), "CP2102N", 0.62, Vector3(-10.6, top + 0.9, 4.3))
	body.disc(PartMaterials.laser(), 0.22, 0.0, Vector3(-12.4, top + 0.9, 6.1), 12)
	BoardDetails.chip(body, Vector3(6.2, 1.6, 3.4), -9.6, -4.6, top)
	body.box(PartMaterials.tin(), Vector3(3.0, 0.3, 1.5), Vector3(-9.6, top + 0.15, -6.9), 0.08)
	for i: int in 3:
		body.box(PartMaterials.tin(), Vector3(0.75, 0.3, 1.5), Vector3(-11.9 + i * 2.3, top + 0.15, -2.4), 0.08)
	body.text(PartMaterials.laser(), "AMS1117", 0.75, Vector3(-9.6, top + 1.65, -4.6))
	for spec: Array in [
		[-14.0, 5.6, true, true], [-14.0, 2.9, false, true], [-7.2, 6.0, true, true], [-7.2, 3.2, false, true],
		[-4.4, -5.8, true, true], [-4.4, -3.2, true, true], [-3.6, 5.4, false, true], [-3.6, 3.0, false, true],
		[4.4, -4.4, false, true], [4.4, 1.0, true, true], [-1.6, -6.4, false, false],
	]:
		BoardDetails.passive(body, spec[0], spec[1], top, spec[2], spec[3])
	silk.text(ink, "ESP32-S3-DevKitC-1", 1.15, Vector3(-6.2, top, 0.2))

	BoardDetails.led_base(body, POWER_LED_MM.x, POWER_LED_MM.y, top)
	silk.text(ink, "PWR", 0.95, Vector3(POWER_LED_MM.x, top, POWER_LED_MM.y + 1.7))
	var rgb := Vector3(RGB_LED_MM.x, top, RGB_LED_MM.y)
	body.box(PartMaterials.make(Color(0.70, 0.71, 0.70), 0.75), Vector3(3.4, 1.3, 3.4), rgb + Vector3(0.0, 0.65, 0.0), 0.18)
	for dot: Array in [[-0.45, Color(0.45, 0.10, 0.08)], [0.0, Color(0.08, 0.34, 0.12)], [0.45, Color(0.08, 0.14, 0.45)]]:
		body.mark(PartMaterials.make(dot[1], 0.6), Vector2(0.3, 0.3), rgb + Vector3(dot[0], 1.41, 0.0))
	silk.text(ink, "RGB", 0.95, rgb + Vector3(0.0, 0.0, 2.7))


## The soldered ends of the two headers, with their names.
func _draw_headers(body: PartMesh, silk: PartMesh) -> void:
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.soldered_pin(body, silk, pos_mm)
		silk.text(
			PartMaterials.silk(), get_silk_name(pin["id"]), BoardDetails.LABEL_HEIGHT_MM,
			Vector3(pos_mm.x, PCB_TOP_MM, signf(pos_mm.z) * LABEL_Z_MM), BoardDetails.LABEL_WIDTH_MM
		)


## The name printed beside a pin.
static func get_silk_name(pin_id: String) -> String:
	if SILK_NAMES.has(pin_id):
		return SILK_NAMES[pin_id]
	return pin_id.get_slice("_", 0).trim_prefix("GPIO")


## ESP32-S3-WROOM-1: a board of its own with solder pads on its edges, a brushed metal shield, and the
## antenna trace on the part that the shield leaves free.
func _draw_module(body: PartMesh, silk: PartMesh) -> void:
	var size := Vector3(24.4, MODULE_TOP_MM - PCB_TOP_MM, 15.0)
	var left: float = 6.4
	var gold: Material = PartMaterials.gold()
	body.box(
		PartMaterials.make(Color(0.018, 0.019, 0.022), 0.5), size,
		Vector3(left + size.x * 0.5, PCB_TOP_MM + size.y * 0.5, MODULE_Z_MM)
	)
	for i: int in 13:
		for side: float in [-1.0, 1.0]:
			body.box(
				gold, Vector3(0.8, size.y + 0.06, 0.5),
				Vector3(left + 1.1 + i * 1.27, PCB_TOP_MM + size.y * 0.5, MODULE_Z_MM + side * (size.z * 0.5 - 0.15))
			)
	var shield := Vector3(16.2, 2.0, 13.6)
	var middle := Vector3(left + 0.6 + shield.x * 0.5, MODULE_TOP_MM, MODULE_Z_MM)
	body.box(PartMaterials.brushed(), Vector3(shield.x, 0.5, shield.z), middle + Vector3(0.0, 0.25, 0.0), 0.1)
	body.box(
		PartMaterials.brushed(), Vector3(shield.x - 0.5, shield.y, shield.z - 0.5),
		middle + Vector3(0.0, shield.y * 0.5, 0.0), 0.35
	)
	var engraving: Material = PartMaterials.make(Color(0.16, 0.17, 0.18), 0.8)
	var lid: Vector3 = middle + Vector3(0.0, shield.y, 0.0)
	silk.text(engraving, "ESP32-S3-WROOM-1", 1.25, lid + Vector3(0.0, 0.0, -1.6), 13.4)
	silk.text(engraving, "2.4 GHz Wi-Fi + BLE", 0.95, lid + Vector3(0.0, 0.0, 1.2))
	silk.disc(engraving, 0.4, 0.0, lid + Vector3(-shield.x * 0.5 + 1.4, 0.0, shield.z * 0.5 - 1.4), 16)

	# Meandering antenna
	var first_x: float = left + 18.4
	var step: float = 1.05
	var reach: float = 5.6
	for i: int in 6:
		silk.mark(gold, Vector2(0.45, reach * 2.0), Vector3(first_x + i * step, MODULE_TOP_MM, MODULE_Z_MM))
		if i > 0:
			silk.mark(
				gold, Vector2(step - 0.45, 0.45),
				Vector3(first_x + (i - 0.5) * step, MODULE_TOP_MM, MODULE_Z_MM + (reach - 0.225) * (1.0 if i % 2 == 0 else -1.0))
			)
	silk.mark(gold, Vector2(1.2, 0.45), Vector3(first_x - 0.8, MODULE_TOP_MM, MODULE_Z_MM + reach - 0.225))
