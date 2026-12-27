class_name BluePillBehavior
extends McuBoardBehavior
## An STM32F103C8T6 "Blue Pill". It adds the look of the board, its power LED, the LED on PC13, which lights
## while the pin is LOW, and the BOOT0 and BOOT1 jumpers.

const COMPONENT_ID: String = "stm32_bluepill"
## The board stands on its header, see BenchLegs. Wires attach on its top side.
const PCB_TOP_MM: float = 10.1
const PCB_THICKNESS_MM: float = 1.6
const PCB_COLOR := Color(0.045, 0.165, 0.56)
const POWER_LED_MM := Vector2(-18.7, -3.0)
const USER_LED_MM := Vector2(-18.7, 1.2)
const USER_LED_PIN: String = "PC13"
const USER_LED_OFF_COLOR := Color(0.30, 0.42, 0.30)
const USER_LED_ON_COLOR := Color(0.25, 1.0, 0.42)
const USER_LED_ENERGY: float = 2.6
const RESET_MM := Vector2(16.6, 0.0)
const RESET_SIZE_MM := Vector2(4.2, 4.2)

## The values of the two jumpers, in the order of their rows: 0.0 or 1.0.
const JUMPERS: Array[StringName] = [&"boot0", &"boot1"]
## Middle pin of the rows, and the middle between them.
const JUMPER_X_MM: float = -12.6
const JUMPER_Z_MM: float = 0.7
const JUMPER_CAP_MM := Vector3(4.9, 3.0, 2.3)
## Lower side of the caps above the board.
const JUMPER_LIFT_MM: float = 1.7
const JUMPER_SLIDE_SEC: float = 0.09
## Rear and front face of the plastic of the debug header, whose pins lie flat and point to +X.
const DEBUG_STRIP_X_MM := Vector2(20.3, 22.8)
## Where those pins are soldered.
const DEBUG_PAD_X_MM: float = 19.6

var _jumpers: Dictionary = { JUMPERS[0]: 0, JUMPERS[1]: 0 }
var _jumper_caps: Dictionary = {}
var _slide: Tween = null


func has_top_label() -> bool:
	return false


## USB at -X, boot jumpers, the microcontroller in the middle, crystals, reset and the debug pins at +X.
func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	BenchLegs.add(parent, data)
	BoardDetails.add_lens(
		parent, "PowerIndicatorLED", make_indicator(), POWER_LED_MM.x, POWER_LED_MM.y, PCB_TOP_MM
	)
	BoardDetails.add_lens(
		parent, "UserLED", make_led(USER_LED_OFF_COLOR, USER_LED_ON_COLOR, USER_LED_ENERGY),
		USER_LED_MM.x, USER_LED_MM.y, PCB_TOP_MM
	)
	add_button(parent, RESET_BUTTON, RESET_MM, PCB_TOP_MM, RESET_SIZE_MM, Color(0.72, 0.72, 0.70))
	for row: int in JUMPERS.size():
		var cap: MeshInstance3D = PartMesh.add_piece(parent, data, "Boot%dJumper" % row, _draw_jumper_cap)
		cap.position = Units.mm_v3(_get_jumper_x_mm(0), PCB_TOP_MM + JUMPER_LIFT_MM, _get_jumper_z_mm(row))
		_jumper_caps[JUMPERS[row]] = cap


## The LED hangs between 3.3 V and the pin. A pin that nothing drives leaves it dark.
func get_led_level(solution: CircuitSolution) -> float:
	var state: Dictionary = solution.get_pin_state(component.instance_id, USER_LED_PIN)
	if state["state"] == "floating":
		return 0.0
	return clampf(1.0 - float(state["voltage_v"]) / data.get_logic_v(), 0.0, 1.0)


func get_onboard_controls() -> Array[Dictionary]:
	var controls: Array[Dictionary] = super()
	for row: int in JUMPERS.size():
		var key: StringName = JUMPERS[row]
		controls.append({
			"id": key, "is_toggle": true, "size_mm": JUMPER_CAP_MM,
			"center_mm": Vector3(
				_get_jumper_x_mm(_jumpers[key]), PCB_TOP_MM + JUMPER_LIFT_MM + JUMPER_CAP_MM.y * 0.5,
				_get_jumper_z_mm(row)
			),
			"hint": tr("BOOT%d jumper is on %d: click to move it to %d") % [row, _jumpers[key], 1 - _jumpers[key]],
		})
	return controls


func get_boot_message() -> String:
	if _jumpers[JUMPERS[0]] == 0:
		return ""
	if _jumpers[JUMPERS[1]] == 0:
		return tr("[BOOT] BOOT0 is 1: the bootloader runs instead of the sketch. Set BOOT0 to 0 and press RESET.")
	return tr("[BOOT] BOOT0 and BOOT1 are 1: the board starts from RAM, not the sketch. Set BOOT0 to 0 and press RESET.")


## A jumper joins no nets, but "changes_circuit" also brings the Inspector up to date.
func get_value_spec(key: StringName) -> Dictionary:
	if not _jumpers.has(key):
		return super(key)
	return {
		"undo_label": "Move %s Jumper" % String(key).to_upper(), "range": Vector2(0.0, 1.0),
		"changes_circuit": true, "is_toggle": true,
	}


func get_value(key: StringName) -> float:
	return float(_jumpers[key]) if _jumpers.has(key) else super(key)


func set_value(key: StringName, value: float) -> void:
	if _jumpers.has(key):
		_set_jumper(key, 1 if value >= 0.5 else 0)
	else:
		super(key, value)


func format_value(key: StringName) -> String:
	return str(_jumpers[key]) if _jumpers.has(key) else super(key)


func _set_jumper(key: StringName, position: int) -> void:
	if _jumpers[key] == position:
		return
	_jumpers[key] = position
	if _slide != null:
		_slide.kill()
		_slide = null
	var slides: bool = component != null and component.can_animate()
	if slides:
		_slide = component.create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	for cap_key: StringName in _jumper_caps:
		var x: float = Units.mm(_get_jumper_x_mm(_jumpers[cap_key]))
		if slides:
			_slide.tween_property(_jumper_caps[cap_key], "position:x", x, JUMPER_SLIDE_SEC)
		else:
			(_jumper_caps[cap_key] as Node3D).position.x = x


func get_snapshot() -> Dictionary:
	var snapshot: Dictionary = super()
	snapshot.merge(_jumpers)
	return snapshot


func apply_snapshot(snapshot: Dictionary) -> void:
	super(snapshot)
	for key: StringName in JUMPERS:
		_set_jumper(key, snapshot[key])


func write_entry(entry: Dictionary) -> void:
	super(entry)
	for key: StringName in JUMPERS:
		if _jumpers[key] == 1:
			entry[String(key)] = 1


func read_entry(entry: Dictionary) -> void:
	super(entry)
	for key: StringName in JUMPERS:
		_set_jumper(key, int(entry.get(String(key), 0)))


static func validate_entry(entry: Dictionary, part: ComponentData) -> String:
	for key: String in JUMPERS:
		if not entry.has(key):
			continue
		var value: Variant = entry[key]
		if not (value is int or value is float) or not (float(value) in [0.0, 1.0]):
			return Loc.t("has a '%s' that is not 0 or 1.") % key
		if part != null and part.id != COMPONENT_ID:
			return Loc.t("has '%s' but no boot jumpers.") % key
	return ""


## Part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var top: float = PCB_TOP_MM
	var ink: Material = PartMaterials.silk()
	body.circuit_board(
		PartMaterials.solder_mask(PCB_COLOR, 0.32), PartMaterials.board_edge(),
		Vector3(dims.x, PCB_THICKNESS_MM, dims.z), PCB_TOP_MM - PCB_THICKNESS_MM
	)
	_draw_headers(body, silk)

	BoardDetails.usb_socket(body, Vector3(5.4, 2.5, 7.4), -dims.x * 0.5, 0.0, top, 0.7, 0.6)
	BoardDetails.led_base(body, POWER_LED_MM.x, POWER_LED_MM.y, top)
	silk.text(ink, "PWR", 0.85, Vector3(POWER_LED_MM.x, top, POWER_LED_MM.y + 1.35))
	BoardDetails.led_base(body, USER_LED_MM.x, USER_LED_MM.y, top)
	silk.text(ink, "PC13", 0.85, Vector3(USER_LED_MM.x, top, USER_LED_MM.y + 1.35))

	_draw_jumpers(body, silk)

	# Pin 1 points to a corner of the board, so the package sits at 45 degrees
	body.at = Transform3D(Basis(Vector3.UP, deg_to_rad(45.0)), Vector3.ZERO)
	silk.at = body.at
	BoardDetails.quad_flat_pack(body, 7.0, 12, 0.5, 1.0, top)
	silk.text(PartMaterials.laser(), "STM32F103", 0.78, Vector3(0.0, top + 1.5, -1.1))
	silk.text(PartMaterials.laser(), "C8T6", 0.78, Vector3(0.0, top + 1.5, 0.3))
	silk.text(PartMaterials.laser(), "ARM", 0.6, Vector3(0.0, top + 1.5, 1.6))
	body.at = Transform3D.IDENTITY
	silk.at = Transform3D.IDENTITY

	BoardDetails.crystal(body, Vector3(7.4, 2.9, 3.4), 10.6, 2.0, top)
	silk.text(PartMaterials.make(Color(0.16, 0.17, 0.18), 0.8), "8.000", 0.9, Vector3(10.6, top + 2.9, 2.0))
	# The clock crystal is a small can lying on its side
	body.at = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(12.9, top + 0.95, -2.6))
	body.cylinder(PartMaterials.steel(), 0.95, 5.4, Vector3(0.0, 2.7, 0.0), 0.2, 20)
	body.at = Transform3D.IDENTITY
	for z: float in [-2.95, -2.25]:
		body.box(PartMaterials.tin(), Vector3(1.4, 0.2, 0.2), Vector3(13.5, top + 0.5, z))

	BoardDetails.button(body, RESET_MM.x, RESET_MM.y, top, RESET_SIZE_MM)
	silk.text(ink, "RESET", 0.95, Vector3(RESET_MM.x, top, 3.5))
	_draw_debug_header(body, silk)

	for spec: Array in [
		[4.5, 4.6, true, false], [-4.5, 4.6, true, false], [-4.4, -3.6, false, false],
		[-10.2, 4.6, false, false], [-13.8, 4.6, true, false], [6.6, 0.0, true, true],
		[13.0, 4.6, false, false], [10.4, 4.6, true, false], [-20.4, 4.6, false, false],
	]:
		BoardDetails.passive(body, spec[0], spec[1], top, spec[2], spec[3], 1.3)
	silk.text(ink, "STM32 BLUE PILL", 1.05, Vector3(0.0, top, -10.1), 8.4)


## The soldered ends of the two headers, with their names.
func _draw_headers(body: PartMesh, silk: PartMesh) -> void:
	for pin: Dictionary in data.get_mount_pins():
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.soldered_pin(body, silk, pos_mm)
		silk.text(
			PartMaterials.silk(), get_silk_name(pin["id"]), BoardDetails.LABEL_HEIGHT_MM,
			Vector3(pos_mm.x, PCB_TOP_MM, pos_mm.z + 2.0),
			BoardDetails.LABEL_WIDTH_MM
		)


## The name printed beside a pin. The real board leaves out the P of the port.
static func get_silk_name(pin_id: String) -> String:
	var pin_name: String = pin_id.get_slice("_", 0)
	return pin_name.substr(1) if pin_name.begins_with("P") else pin_name


## Two rows of three pins. The yellow cap of each row is a node of its own.
func _draw_jumpers(body: PartMesh, silk: PartMesh) -> void:
	var top: float = PCB_TOP_MM
	for row: int in JUMPERS.size():
		var z: float = _get_jumper_z_mm(row)
		BoardDetails.header_strip(body, JUMPER_X_MM - BoardDetails.PITCH_MM, 3, z, top, 1.6)
		for i: int in 3:
			BoardDetails.pin(
				body, PartMaterials.gold(), JUMPER_X_MM + (i - 1) * BoardDetails.PITCH_MM, z, top, top + 5.0
			)
		silk.text(
			PartMaterials.silk(), "BOOT%d" % row, 0.8, Vector3(JUMPER_X_MM + 5.65, top, z), 2.9
		)
	for position: int in 2:
		silk.text(
			PartMaterials.silk(), str(position), 0.85,
			Vector3(_get_jumper_x_mm(position), top, _get_jumper_z_mm(0) - 1.95)
		)


## Around the middle of its lower side, where the node sits. The two holes in its top show the pins.
func _draw_jumper_cap(piece: PartMesh) -> void:
	piece.box(PartMaterials.make(Color(0.90, 0.66, 0.04), 0.42), JUMPER_CAP_MM, Vector3(0.0, JUMPER_CAP_MM.y * 0.5, 0.0), 0.3)
	for side: float in [-0.5, 0.5]:
		piece.mark(
			PartMaterials.cavity(), Vector2(0.95, 0.95), Vector3(side * BoardDetails.PITCH_MM, JUMPER_CAP_MM.y, 0.0)
		)


static func _get_jumper_z_mm(row: int) -> float:
	return JUMPER_Z_MM + (row - 0.5) * BoardDetails.PITCH_MM


## Middle of a cap: on the right two pins for 0, on the left two for 1.
static func _get_jumper_x_mm(position: int) -> float:
	return JUMPER_X_MM + (0.5 - position) * BoardDetails.PITCH_MM


## The four debug pins, a right-angle header: soldered behind its plastic, and flat over the board up to its
## edge. The names are on the plastic, where no pin or plug hides them.
func _draw_debug_header(body: PartMesh, silk: PartMesh) -> void:
	var gold: Material = PartMaterials.gold()
	var depth_mm: float = DEBUG_STRIP_X_MM.y - DEBUG_STRIP_X_MM.x
	var middle_x: float = (DEBUG_STRIP_X_MM.x + DEBUG_STRIP_X_MM.y) * 0.5
	for pin: Dictionary in data.pins:
		if data.is_mount_pin(pin["id"]):
			continue
		var tip_mm: Vector3 = pin["pos_mm"]
		var strip_top: float = PCB_TOP_MM + BoardDetails.STRIP_HEIGHT_MM
		body.box(
			PartMaterials.black_plastic(), Vector3(depth_mm, BoardDetails.STRIP_HEIGHT_MM, BoardDetails.PITCH_MM - 0.06),
			Vector3(middle_x, (PCB_TOP_MM + strip_top) * 0.5, tip_mm.z), 0.3
		)
		var rear_x: float = DEBUG_PAD_X_MM - BoardDetails.PIN_MM * 0.5
		body.box(
			gold, Vector3(tip_mm.x - rear_x, BoardDetails.PIN_MM, BoardDetails.PIN_MM),
			Vector3((tip_mm.x + rear_x) * 0.5, tip_mm.y, tip_mm.z), 0.14
		)
		BoardDetails.pin(body, gold, DEBUG_PAD_X_MM, tip_mm.z, PCB_TOP_MM, tip_mm.y + BoardDetails.PIN_MM * 0.5)
		BoardDetails.soldered_pin(body, silk, Vector3(DEBUG_PAD_X_MM, PCB_TOP_MM, tip_mm.z))
		silk.text(
			PartMaterials.silk(), String(pin["id"]).trim_prefix("SWD_").trim_prefix("SW"), 0.85,
			Vector3(middle_x, strip_top, tip_mm.z), 1.9
		)
	silk.text(PartMaterials.silk(), "SWD", 0.8, Vector3(24.7, PCB_TOP_MM, -4.4))
