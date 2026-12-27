class_name BenchSupplyBehavior
extends PowerSourceBehavior
## The 5 V supply module. In the circuit it is a supply like any other; only the look differs.

const COMPONENT_ID: String = "power_supply_5v"
const TRAY_HEIGHT_MM: float = 3.0
const PCB_TOP_MM: float = 4.6
const LED_MM := Vector2(12.6, 7.8)
const LED_RADIUS_MM: float = 1.5


func has_top_label() -> bool:
	return false


## Barrel jack and USB input at -X, filter capacitors at the rear, regulator at +X, and the output
## terminals in front.
func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	var lens := PartMesh.new()
	lens.lathe(make_indicator(), PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(LED_RADIUS_MM + 0.3, 0.0), Vector2(LED_RADIUS_MM + 0.3, 0.5),
		Vector2(LED_RADIUS_MM, 0.5), Vector2(LED_RADIUS_MM, 2.0),
	]), Vector3(LED_MM.x, PCB_TOP_MM, LED_MM.y), 24)
	lens.dome(indicator_material, LED_RADIUS_MM, Vector3(LED_MM.x, PCB_TOP_MM + 2.0, LED_MM.y))
	PartMesh.add_node(parent, "PowerIndicatorLED", lens.commit())


## Part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var top: float = PCB_TOP_MM
	var ink: Material = PartMaterials.silk()
	var graphite: Material = PartMaterials.make(Color(0.060, 0.066, 0.076), 0.6)
	body.rounded(graphite, Vector2(dims.x, dims.z), 1.6, TRAY_HEIGHT_MM, Vector3.ZERO, 0.4)
	body.circuit_board(
		PartMaterials.solder_mask(Color(0.030, 0.034, 0.042), 0.6), PartMaterials.board_edge(),
		Vector3(dims.x - 1.2, PCB_TOP_MM - TRAY_HEIGHT_MM, dims.z - 1.2), TRAY_HEIGHT_MM
	)
	_draw_terminals(body, silk)
	_draw_barrel_jack(body, Vector3(-8.7, top, -6.3))
	silk.text(ink, "7-12V", 0.95, Vector3(-12.4, top, -1.2))
	BoardDetails.usb_socket(body, Vector3(5.6, 2.7, 7.6), -15.4, 5.7, top, 0.7, 0.6)
	silk.text(ink, "USB", 0.95, Vector3(-12.6, top, 10.5))

	var sleeve: Material = PartMaterials.make(Color(0.030, 0.050, 0.11), 0.38)
	BoardDetails.electrolytic(body, sleeve, 3.15, 8.4, Vector3(2.4, top, -7.4), 60.0)
	BoardDetails.electrolytic(body, sleeve, 3.15, 8.4, Vector3(9.4, top, -7.4), 60.0)

	# Regulator lying on its tab
	var chip := Vector3(11.6, top, 0.9)
	body.box(PartMaterials.brushed(), Vector3(7.0, 0.6, 7.6), chip + Vector3(0.0, 0.3, -1.4), 0.1)
	body.box(PartMaterials.epoxy(), Vector3(6.6, 2.4, 5.2), chip + Vector3(0.0, 1.55, 0.0), 0.3)
	for i: int in 3:
		var x: float = (i - 1) * 2.0
		body.box(PartMaterials.tin(), Vector3(0.8, 0.3, 1.0), chip + Vector3(x, 1.3, 2.9))
		body.box(PartMaterials.tin(), Vector3(0.8, 1.45, 0.3), chip + Vector3(x, 0.72, 3.4))
		body.box(PartMaterials.tin(), Vector3(0.8, 0.25, 1.1), chip + Vector3(x, 0.13, 4.0))
	silk.text(PartMaterials.laser(), "LM7805", 1.1, chip + Vector3(0.0, 2.75, 0.0))

	silk.text(ink, "PWR", 0.95, Vector3(LED_MM.x, top, 10.5))
	BoardDetails.passive(body, -1.4, -2.6, top, true)
	BoardDetails.passive(body, 1.6, -2.6, top, true)
	BoardDetails.passive(body, 5.0, -2.6, top, false)


## A two-pole screw terminal block. The wires attach at its screws, which are the pins of the part.
func _draw_terminals(body: PartMesh, silk: PartMesh) -> void:
	const POLE_MM: float = 8.2
	const DEPTH_MM: float = 7.0
	var top: float = PCB_TOP_MM
	var green: Material = PartMaterials.make(Color(0.030, 0.20, 0.10), 0.5)
	var ink: Material = PartMaterials.silk()
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		var height: float = pos_mm.y - top - 1.0
		var middle := Vector3(pos_mm.x, top + height * 0.5, pos_mm.z - 0.4)
		var front_mm: float = middle.z + DEPTH_MM * 0.5
		body.box(green, Vector3(POLE_MM, height, DEPTH_MM), middle, 0.5)
		# Collar around the screw
		body.ring(green, 3.0, 2.35, 0.5, Vector3(pos_mm.x, top + height, pos_mm.z), 28)
		body.disc(PartMaterials.cavity(), 2.35, 0.0, Vector3(pos_mm.x, top + height, pos_mm.z), 28)
		body.cylinder(
			PartMaterials.tin(), 2.05, 0.95, Vector3(pos_mm.x, top + height + 0.525, pos_mm.z), 0.25, 28
		)
		for turned: bool in [false, true]:
			silk.mark(
				PartMaterials.cavity(), Vector2(0.55, 2.7) if turned else Vector2(2.7, 0.55),
				Vector3(pos_mm.x, pos_mm.y - 0.03, pos_mm.z)
			)
		# Wire entry with its clamp, and the name above it
		body.box(PartMaterials.cavity(), Vector3(4.0, 3.2, 0.1), Vector3(pos_mm.x, top + 2.4, front_mm))
		body.box(PartMaterials.tin(), Vector3(3.2, 0.7, 0.2), Vector3(pos_mm.x, top + 1.3, front_mm), 0.05)
		silk.text(ink, pin["id"], 2.3, Vector3(pos_mm.x, top + 6.1, front_mm), 7.0, true)
		silk.text(ink, "+" if pin["type"] == "power" else "\u2212", 1.5,
			Vector3(pos_mm.x + signf(pos_mm.x) * 2.85, top + height, pos_mm.z + 2.1))
	# The poles are joined by a web between them
	body.box(green, Vector3(1.6, 6.5, DEPTH_MM - 1.0), Vector3(0.0, top + 3.25, 7.6))


## A DC jack with its opening at -X.
func _draw_barrel_jack(body: PartMesh, center_mm: Vector3) -> void:
	const WIDTH_MM: float = 8.8
	const HEIGHT_MM: float = 9.0
	var front_mm: float = -data.dimensions_mm.x * 0.5 + 0.2
	var plastic: Material = PartMaterials.black_plastic()
	var axis_mm: float = center_mm.y + 4.9
	body.box(
		plastic, Vector3(3.0, HEIGHT_MM, WIDTH_MM), Vector3(front_mm + 1.5, center_mm.y + HEIGHT_MM * 0.5, center_mm.z), 0.4
	)
	body.box(
		plastic, Vector3(9.5, 4.9, WIDTH_MM - 0.4), Vector3(front_mm + 7.6, center_mm.y + 2.45, center_mm.z), 0.3
	)
	# The barrel runs along X, turned from the vertical
	body.at = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(front_mm, axis_mm, center_mm.z))
	body.cylinder(PartMaterials.steel(), 3.9, 9.4, Vector3(0.0, -7.6, 0.0), 0.0, 32)
	body.ring(PartMaterials.steel(), 3.5, 2.9, 0.15, Vector3.ZERO, 32)
	body.disc(PartMaterials.cavity(), 2.9, 0.0, Vector3.ZERO, 32)
	body.cylinder(PartMaterials.gold(), 0.9, 0.16, Vector3(0.0, 0.08, 0.0), 0.0, 16)
	body.at = Transform3D.IDENTITY
	body.box(PartMaterials.tin(), Vector3(0.4, 3.0, 2.4), Vector3(front_mm + 12.6, center_mm.y + 1.5, center_mm.z))
