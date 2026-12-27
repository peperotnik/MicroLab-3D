class_name ArduinoNanoBehavior
extends McuBoardBehavior
## An Arduino Nano. It adds the look of the board, its power LED, and the L LED on D13.

## Top side of the board, where the wires attach.
const PCB_TOP_MM: float = 1.6
## The header strips below the board. When it is mounted they go on in the strips of MountLeads.
const STRIP_HEIGHT_MM: float = 0.6
const LED_PIN: String = "D13"
const LED_OFF_COLOR := Color(0.32, 0.26, 0.14)
const LED_ON_COLOR := Color(1.0, 0.62, 0.12)
const LED_ENERGY: float = 3.0
const LED_X_MM: float = 10.7
## Z of each LED. TX and RX are not simulated and stay dark.
const LED_Z_MM: Dictionary = { "TX": -3.9, "RX": -1.3, "PWR": 1.3, "L": 3.9 }

const RESET_MM := Vector2(6.0, -1.7)
const RESET_SIZE_MM := Vector2(4.0, 4.0)
## These three names are the widest next to each other, so they get narrower letters to stay apart.
const NARROW_PINS: PackedStringArray = ["D10", "D11", "D12"]
const NARROW_LABEL_WIDTH_MM: float = 1.9


func has_top_label() -> bool:
	return false


## USB at -X, then the microcontroller, crystal, reset button and LEDs, and the ICSP pins at +X.
func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	BoardDetails.add_lens(parent, "PowerIndicatorLED", make_indicator(), LED_X_MM, LED_Z_MM["PWR"], PCB_TOP_MM)
	BoardDetails.add_lens(
		parent, "BuiltinLED", make_led(LED_OFF_COLOR, LED_ON_COLOR, LED_ENERGY), LED_X_MM, LED_Z_MM["L"], PCB_TOP_MM
	)
	add_button(parent, RESET_BUTTON, RESET_MM, PCB_TOP_MM, RESET_SIZE_MM, Color(0.80, 0.80, 0.77))


## Part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var top: float = PCB_TOP_MM
	var ink: Material = PartMaterials.silk()
	body.circuit_board(
		PartMaterials.solder_mask(Color(0.0, 0.31, 0.37), 0.45), PartMaterials.board_edge(),
		Vector3(dims.x, PCB_TOP_MM - STRIP_HEIGHT_MM, dims.z), STRIP_HEIGHT_MM
	)
	# The soldered pins end just above the board, inside of the plug of a wire
	for pin: Dictionary in data.get_mount_pins():
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.header_strip(body, pos_mm.x, 1, pos_mm.z, 0.0, STRIP_HEIGHT_MM)
		BoardDetails.soldered_pin(body, silk, pos_mm)
		var width_mm: float = NARROW_LABEL_WIDTH_MM if NARROW_PINS.has(pin["id"]) else BoardDetails.LABEL_WIDTH_MM
		silk.text(
			ink, String(pin["id"]).get_slice("_", 0), BoardDetails.LABEL_HEIGHT_MM,
			Vector3(pos_mm.x, top, pos_mm.z - signf(pos_mm.z) * 1.78), width_mm
		)

	BoardDetails.usb_socket(body, Vector3(9.0, 3.8, 7.6), -dims.x * 0.5, 0.0, top, 0.9, 1.0)
	# Pin 1 of the TQFP-32 points to a corner, so the package sits at 45 degrees
	body.at = Transform3D(Basis(Vector3.UP, deg_to_rad(45.0)), Vector3(-6.4, 0.0, 0.0))
	silk.at = body.at
	BoardDetails.quad_flat_pack(body, 6.6, 8, 0.8, 0.9, top)
	silk.text(PartMaterials.laser(), "ATMEGA", 0.8, Vector3(0.0, top + 1.5, -0.9))
	silk.text(PartMaterials.laser(), "328P-AU", 0.8, Vector3(0.0, top + 1.5, 0.5))
	body.at = Transform3D.IDENTITY
	silk.at = Transform3D.IDENTITY

	BoardDetails.crystal(body, Vector3(2.9, 2.0, 7.2), 1.2, 0.0, top)
	BoardDetails.button(body, RESET_MM.x, RESET_MM.y, top, RESET_SIZE_MM)
	silk.text(ink, "RESET", 0.95, Vector3(RESET_MM.x, top, 1.75))
	silk.text(ink, "NANO", 1.35, Vector3(6.0, top, 3.7))
	var dark_lens: Material = PartMaterials.make(LED_OFF_COLOR, 0.22)
	for led: String in LED_Z_MM:
		var z: float = LED_Z_MM[led]
		BoardDetails.led_base(body, LED_X_MM, z, top)
		if led == "TX" or led == "RX":
			body.box(dark_lens, Vector3(1.1, 0.45, 0.9), Vector3(LED_X_MM, top + 0.52, z), 0.12)
		silk.text(ink, led, 0.95, Vector3(LED_X_MM + 2.6, top, z))

	# The 2 x 3 programming pins point up, so they take no part in mounting
	for pin: Dictionary in data.pins:
		if not data.is_mount_pin(pin["id"]):
			var pos_mm: Vector3 = pin["pos_mm"]
			BoardDetails.header_strip(body, pos_mm.x, 1, pos_mm.z, top, 1.7)
			BoardDetails.pin(body, PartMaterials.gold(), pos_mm.x, pos_mm.z, top, pos_mm.y)
	silk.disc(ink, 0.3, 0.0, Vector3(15.6, top, -1.75), 12)
	silk.text(ink, "ICSP", 0.8, Vector3(17.6, top, -4.0))
	for spec: Array in [
		[-10.7, -3.9, true, false], [-10.7, 3.9, true, false], [-2.6, -4.2, false, false], [-2.6, 4.2, true, false],
		[20.6, -4.4, false, false],
	]:
		BoardDetails.passive(body, spec[0], spec[1], top, spec[2], spec[3], 1.25)


func get_led_level(solution: CircuitSolution) -> float:
	return clampf(solution.get_pin_voltage(component, LED_PIN) / data.get_logic_v(), 0.0, 1.0)
