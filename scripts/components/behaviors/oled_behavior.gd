class_name OledBehavior
extends ComponentBehavior
## An SSD1306 OLED on I2C. It shows what a linked board's sketch draws, or live telemetry.

const STATE: StringName = &"oled"
const DEFAULT_I2C_ADDRESS: int = 0x3C
const TITLE_TEXT: String = "MicroLab 3D"
const I2C_CONNECTED_TEXT: String = "SDA/SCL: CONNECTED"
const I2C_IDLE_TEXT: String = "I2C: IDLE"
## The panel sits just above the display glass on the top (+Y) face.
const SCREEN_OFFSET_Y_MM: float = 0.32

## The board is raised by the parts and the header strip on its back.
const PCB_BOTTOM_MM: float = 1.4
const PCB_TOP_MM: float = 3.0
const HOLE_POS_MM := Vector2(11.4, 11.8)
const HOLE_RADIUS_MM: float = 1.1
## Top of the glass above the top of the part, just below the screen.
const GLASS_RISE_MM: float = 0.25

var screen: OledScreen = null


func get_required_pins() -> PackedStringArray:
	return ["GND", "VCC", "SCL", "SDA"]


func has_top_label() -> bool:
	return false


## The glass is a node of its own because the screen has to stay just above it.
func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	var glass := PartMesh.new()
	var top_mm: float = data.dimensions_mm.y + GLASS_RISE_MM
	glass.box(
		PartMaterials.make(Color(0.010, 0.012, 0.018), 0.34), Vector3(25.8, top_mm - 3.7, 13.6),
		Vector3(0.0, (top_mm + 3.7) * 0.5, _get_screen_z_mm() - 0.72), 0.12
	)
	PartMesh.add_node(parent, "DisplayGlass", glass.commit())


## Part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


## Pin header at the rear, the display in front of it, and the ribbon cable at the front edge.
func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var top: float = PCB_TOP_MM
	var gold: Material = PartMaterials.gold()
	body.circuit_board(
		PartMaterials.solder_mask(Color(0.010, 0.050, 0.21), 0.55), PartMaterials.board_edge(),
		Vector3(dims.x, PCB_TOP_MM - PCB_BOTTOM_MM, dims.z), PCB_BOTTOM_MM, HOLE_POS_MM, HOLE_RADIUS_MM
	)
	for x: float in [-HOLE_POS_MM.x, HOLE_POS_MM.x]:
		for z: float in [-HOLE_POS_MM.y, HOLE_POS_MM.y]:
			silk.disc(gold, HOLE_RADIUS_MM + 0.55, HOLE_RADIUS_MM, Vector3(x, top, z))

	# The strip goes through to the back, where the strip of MountLeads continues it
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.header_strip(body, pos_mm.x, 1, pos_mm.z, 0.0, PCB_BOTTOM_MM)
		BoardDetails.header_strip(body, pos_mm.x, 1, pos_mm.z, top, 0.9)
		BoardDetails.pin(body, gold, pos_mm.x, pos_mm.z, top, pos_mm.y)
		silk.text(PartMaterials.silk(), pin["id"], 1.15, Vector3(pos_mm.x, top, pos_mm.z + 2.45),
			BoardDetails.LABEL_WIDTH_MM)

	# The lower glass carries the display driver on a ledge in front of the upper one
	var screen_z: float = _get_screen_z_mm()
	var ledge_mm: float = 3.9
	var glass_front: float = screen_z + 7.6
	body.box(PartMaterials.black_plastic(), Vector3(25.6, 0.3, 14.85), Vector3(0.0, top + 0.15, glass_front - 7.675))
	body.box(
		PartMaterials.make(Color(0.045, 0.055, 0.065), 0.34), Vector3(26.0, ledge_mm - top - 0.3, 15.3),
		Vector3(0.0, (ledge_mm + top + 0.3) * 0.5, glass_front - 7.65), 0.08
	)
	body.box(PartMaterials.epoxy(), Vector3(9.0, 0.3, 0.7), Vector3(0.0, ledge_mm + 0.15, glass_front - 0.72), 0.05)
	_draw_ribbon(body, silk, glass_front, ledge_mm)

	# Back side
	body.at = Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0.0, PCB_BOTTOM_MM, 0.0))
	for spec: Array in [
		[-7.5, 2.0, true, false], [-4.8, 2.0, true, false], [-2.0, 2.0, false, false], [0.8, 2.0, false, false],
		[3.6, 2.0, true, false], [-7.5, -1.0, false, true], [-5.0, -1.0, false, true], [6.8, 1.0, true, true],
	]:
		BoardDetails.passive(body, spec[0], spec[1], 0.0, spec[2], spec[3], 1.4)
	BoardDetails.chip(body, Vector3(2.9, 1.0, 1.5), 1.0, -1.6, 0.0, 3)
	body.at = Transform3D.IDENTITY


## The flat cable leaves the ledge of the glass, folds down over its edge and returns below it.
func _draw_ribbon(body: PartMesh, silk: PartMesh, glass_front_mm: float, ledge_mm: float) -> void:
	const HALF_WIDTH_MM: float = 6.2
	const FOLD_STEPS: int = 6
	var amber: Material = PartMaterials.make(Color(0.74, 0.38, 0.06), 0.55, 0.2)
	var trace: Material = PartMaterials.make(Color(0.50, 0.22, 0.04), 0.55, 0.2)
	var high: float = ledge_mm + 0.1
	var low: float = PCB_TOP_MM + 0.05
	var radius: float = (high - low) * 0.5
	var fold_z: float = glass_front_mm + 0.75
	var path := PackedVector2Array([Vector2(glass_front_mm - 0.7, high)])
	for step: int in FOLD_STEPS + 1:
		var angle: float = PI * (0.5 - float(step) / FOLD_STEPS)
		path.append(Vector2(fold_z + cos(angle) * radius, (high + low) * 0.5 + sin(angle) * radius))
	path.append(Vector2(glass_front_mm - 0.2, low))
	for i: int in path.size() - 1:
		var along: Vector2 = (path[i + 1] - path[i]).normalized()
		var out := Vector3(0.0, along.x, -along.y)
		if i > 0 and i <= FOLD_STEPS:
			out = Vector3(0.0, out.y, out.z).normalized()
		for spec: Array in _get_ribbon_strips(HALF_WIDTH_MM, amber, trace):
			var lift: Vector3 = out * float(spec[3])
			var a := Vector3(spec[1], path[i].y, path[i].x) + lift
			var b := Vector3(spec[1], path[i + 1].y, path[i + 1].x) + lift
			var across := Vector3(float(spec[2]) - float(spec[1]), 0.0, 0.0)
			var target: PartMesh = body if spec[0] == amber else silk
			target.curved_quad(spec[0], a, a + across, b + across, b, out, out)
			if spec[0] == amber:
				target.curved_quad(spec[0], a, a + across, b + across, b, -out, -out)


## [material, from X, to X, height above the cable] of the cable and of the copper traces in it.
static func _get_ribbon_strips(half_width_mm: float, amber: Material, trace: Material) -> Array:
	const TRACES: int = 13
	var strips: Array = [[amber, -half_width_mm, half_width_mm, 0.0]]
	for i: int in TRACES:
		var x: float = lerpf(-half_width_mm + 0.6, half_width_mm - 0.6, float(i) / (TRACES - 1))
		strips.append([trace, x - 0.14, x + 0.14, 0.03])
	return strips


func _get_screen_z_mm() -> float:
	return data.dimensions_mm.z * ComponentFactory.DISPLAY_GLASS_OFFSET_Z_FACTOR


func attach_nodes(instance: ComponentInstance) -> void:
	screen = OledScreen.new()
	screen.position = Units.mm_v3(
		0.0,
		data.dimensions_mm.y + SCREEN_OFFSET_Y_MM,
		data.dimensions_mm.z * ComponentFactory.DISPLAY_GLASS_OFFSET_Z_FACTOR
	)
	instance.add_child(screen)


## Turns the OLED on, or off (dark panel, no text). It shows `firmware_lines` and the pixels of
## `firmware_frame` (see OledScreen.set_content()) when a sketch draws on it, else live telemetry.
func set_state(
	powered: bool,
	vcc_v: float = 0.0,
	i2c_connected: bool = false,
	firmware_lines: PackedStringArray = PackedStringArray(),
	firmware_frame: PackedByteArray = PackedByteArray()
) -> void:
	if screen == null:
		return
	var lines := PackedStringArray()
	var frame := PackedByteArray()
	if powered and not firmware_lines.is_empty():
		lines = firmware_lines
		frame = firmware_frame
	elif powered:
		lines.append(TITLE_TEXT)
		lines.append("VCC: %.1fV" % vcc_v)
		lines.append(I2C_CONNECTED_TEXT if i2c_connected else I2C_IDLE_TEXT)
	screen.set_content(lines, frame)


func reset_visuals() -> void:
	set_state(false)


## Registers the SSD1306 display at its default 7-bit I2C address (0x3C) on BusManager so I2C scanners
## and Wire transactions see a real ACK when VCC/GND/SDA/SCL are wired with shared common GND.
func get_i2c_device() -> Dictionary:
	return {
		"address": DEFAULT_I2C_ADDRESS,
		"sda": "SDA",
		"scl": "SCL",
		"gnd": "GND",
	}


## IDs of the MCU boards on which SDA and SCL reach two separate signal pins. Dedicated I2C pins must
## match (SDA to SDA), other signal pins are accepted for either line. Returns the two nodes as well.
func link(topology: CircuitTopology) -> Variant:
	var linked := PackedStringArray()
	var sda: String = topology.find_pin(component.instance_id, "SDA")
	var scl: String = topology.find_pin(component.instance_id, "SCL")
	if sda == scl:
		return { "sda": sda, "scl": scl, "boards": linked }
	for board: ComponentInstance in topology.components:
		if board.component_data == null or board.component_data.category != "Boards":
			continue
		# Only boards with I2C pins count as MCUs, which leaves out the bench power supply
		var is_mcu: bool = false
		var has_sda: bool = false
		var has_scl: bool = false
		for pin: Dictionary in board.component_data.pins:
			var pin_id: String = String(pin["id"])
			var pin_type: String = String(pin["type"])
			if pin_type == CircuitGraph.TYPE_POWER or pin_type == CircuitGraph.TYPE_GND:
				continue
			var dedicated: bool = pin_type == "i2c"
			is_mcu = is_mcu or dedicated
			var root: String = topology.find_pin(board.instance_id, pin_id)
			if root == sda and (not dedicated or pin_id.contains("SDA")):
				has_sda = true
			elif root == scl and (not dedicated or pin_id.contains("SCL")):
				has_scl = true
		if is_mcu and has_sda and has_scl:
			linked.append(board.instance_id)
	return { "sda": sda, "scl": scl, "boards": linked }


## An OLED turns on when VCC reaches min_v and its GND pin sits at 0 V. It shows the text and
## pixels of the first linked board whose sketch has used the display.
func evaluate(solution: CircuitSolution) -> void:
	var lines: Dictionary = solution.topology.links[component.instance_id]
	var linked_boards: PackedStringArray = (lines["boards"] as PackedStringArray).duplicate()
	if solution.held_roots.has(lines["sda"]) or solution.held_roots.has(lines["scl"]):
		linked_boards = PackedStringArray()
	for i: int in range(linked_boards.size() - 1, -1, -1):
		if solution.is_line_dead(linked_boards[i], lines["sda"]) or solution.is_line_dead(linked_boards[i], lines["scl"]):
			linked_boards.remove_at(i)
	var i2c_linked: bool = not linked_boards.is_empty()
	var firmware_lines := PackedStringArray()
	var firmware_frame := PackedByteArray()
	for board_id: String in linked_boards:
		if firmware_lines.is_empty() and solution.mcu_boards.has(board_id):
			firmware_lines = (solution.mcu_boards[board_id] as Dictionary)["oled_lines"]
			firmware_frame = (solution.mcu_boards[board_id] as Dictionary)["oled_frame"]
	var vcc_v: float = solution.get_pin_voltage(component, "VCC")
	var powered: bool = solution.is_module_powered(component)
	solution.report(STATE, component, {
		"powered": powered, "vcc_v": vcc_v, "i2c_connected": powered and i2c_linked,
	})
	set_state(powered, vcc_v, i2c_linked, firmware_lines, firmware_frame)


func cut_power(solution: CircuitSolution) -> void:
	set_state(false)
	solution.report(STATE, component, {
		"powered": false, "vcc_v": 0.0, "i2c_connected": false,
	})
