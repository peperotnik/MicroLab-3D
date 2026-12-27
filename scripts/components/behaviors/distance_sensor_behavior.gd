class_name DistanceSensorBehavior
extends SensorBehavior
## An HC-SR04 ultrasonic distance sensor, read over TRIG and ECHO.

const DISTANCE: StringName = &"distance_cm"
const STATE: StringName = &"distance_sensor"

## The part lies on its back: board, two transducer cans facing up, and a 4-pin header at the front. The
## board is raised by the chips and the header strip on its back.
const PCB_BOTTOM_MM: float = 1.4
const PCB_TOP_MM: float = 2.8
const CAN_RADIUS_MM: float = 8.0
const CAN_X_MM: float = 13.0
const CAN_WALL_MM: float = 0.7
const CAN_BEVEL_MM: float = 0.3
## How deep the mesh and the dark membrane below it lie inside the can.
const MESH_DEPTH_MM: float = 0.9
const MEMBRANE_DEPTH_MM: float = 2.2
const CRYSTAL_SIZE_MM := Vector3(8.4, 3.5, 3.4)
const CRYSTAL_Z_MM: float = -1.0
const HOLE_POS_MM := Vector2(21.0, 8.5)
const HOLE_RADIUS_MM: float = 0.8


func get_required_pins() -> PackedStringArray:
	return ["VCC", "TRIG", "ECHO", "GND"]


func get_key() -> StringName:
	return DISTANCE


func get_quantity() -> String:
	return "distance_cm"


func get_state_key() -> StringName:
	return STATE


func get_rated_range() -> Vector3:
	return Vector3(
		ComponentData.HCSR04_MIN_DISTANCE_CM, ComponentData.HCSR04_MAX_DISTANCE_CM,
		ComponentData.HCSR04_DEFAULT_DISTANCE_CM
	)


func get_rated_min_v() -> float:
	return ComponentData.HCSR04_MIN_V


func _announce_reading() -> void:
	component.distance_changed.emit(reading)


func has_top_label() -> bool:
	return false


## Blue board with the two ultrasonic transducers (transmitter left, receiver right), the crystal
## between them and the pin header at the front edge.
func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	var height_mm: float = data.dimensions_mm.y - CAN_BEVEL_MM - PCB_TOP_MM
	for spec: Array in [["Transmitter", -CAN_X_MM], ["Receiver", CAN_X_MM]]:
		var can := CylinderMesh.new()
		can.top_radius = Units.mm(CAN_RADIUS_MM)
		can.bottom_radius = Units.mm(CAN_RADIUS_MM)
		can.height = Units.mm(height_mm)
		can.radial_segments = 48
		can.cap_top = false
		can.material = PartMaterials.brushed()
		PartMesh.add_node(parent, spec[0], can).position = Units.mm_v3(spec[1], PCB_TOP_MM + height_mm * 0.5, 0.0)


func build_pin_visuals(parent: Node3D) -> void:
	PartMesh.add_piece(parent, data, "PinMarkers", _draw_pins)


func _draw_pins(pins: PartMesh) -> void:
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.pin(pins, PartMaterials.gold(), pos_mm.x, pos_mm.z, PCB_TOP_MM, pos_mm.y + 0.4)


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var top: float = PCB_TOP_MM
	var white: Material = PartMaterials.silk()
	body.circuit_board(
		PartMaterials.solder_mask(Color(0.010, 0.085, 0.34), 0.55), PartMaterials.board_edge(),
		Vector3(dims.x, PCB_TOP_MM - PCB_BOTTOM_MM, dims.z), PCB_BOTTOM_MM, HOLE_POS_MM, HOLE_RADIUS_MM
	)
	for x: float in [-HOLE_POS_MM.x, HOLE_POS_MM.x]:
		for z: float in [-HOLE_POS_MM.y, HOLE_POS_MM.y]:
			silk.disc(PartMaterials.gold(), HOLE_RADIUS_MM + 0.45, HOLE_RADIUS_MM, Vector3(x, top, z))
	for x: float in [-CAN_X_MM, CAN_X_MM]:
		_draw_can_inside(body, x)
		silk.disc(white, CAN_RADIUS_MM + 0.45, CAN_RADIUS_MM + 0.2, Vector3(x, top, 0.0), 48)
	BoardDetails.crystal(body, CRYSTAL_SIZE_MM, 0.0, CRYSTAL_Z_MM, top)
	silk.text(PartMaterials.epoxy(), "4.000", 1.0, Vector3(0.0, top + CRYSTAL_SIZE_MM.y, CRYSTAL_Z_MM))

	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.header_strip(body, pos_mm.x, 1, pos_mm.z, 0.0, PCB_BOTTOM_MM)
		BoardDetails.header_strip(body, pos_mm.x, 1, pos_mm.z, top, 0.9)
		silk.text(white, pin["id"], 1.1, Vector3(pos_mm.x, top, pos_mm.z - 2.3), BoardDetails.LABEL_WIDTH_MM)
	silk.text(white, "HC-SR04", 1.6, Vector3(0.0, top, -7.4))
	silk.text(white, "T", 1.8, Vector3(-4.1, top, 3.6))
	silk.text(white, "R", 1.8, Vector3(4.1, top, 3.6))

	# Back side: the amplifier, the driver, the controller and their passives
	body.at = Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0.0, PCB_BOTTOM_MM, 0.0))
	for x: float in [-12.5, 0.0, 12.5]:
		BoardDetails.chip(body, Vector3(7.6, 1.15, 3.6), x, 1.0, 0.0, 7)
	for spec: Array in [
		[-18.6, 1.0, false], [-6.4, 0.0, true], [-6.4, 2.0, false], [6.2, 0.0, false], [6.2, 2.0, true],
		[18.6, 1.0, false], [-12.5, 6.0, true], [-9.5, 6.0, false], [9.5, 6.0, false], [12.5, 6.0, true],
	]:
		BoardDetails.passive(body, spec[0], spec[1], 0.0, spec[2])
	body.at = Transform3D.IDENTITY


## The rolled rim, the inside wall, the membrane at the bottom, and the mesh of crossed wires above it.
func _draw_can_inside(body: PartMesh, x_mm: float) -> void:
	const WIRE_MM: float = 0.24
	const WIRE_STEP_MM: float = 1.1
	var steel: Material = PartMaterials.steel()
	var wire: Material = PartMaterials.make(Color(0.17, 0.175, 0.185), 0.7, 0.3)
	var rim: float = data.dimensions_mm.y
	var inner: float = CAN_RADIUS_MM - CAN_WALL_MM
	body.lathe(steel, PackedVector2Array([
		Vector2(CAN_RADIUS_MM, rim - CAN_BEVEL_MM), Vector2(CAN_RADIUS_MM - CAN_BEVEL_MM, rim),
		Vector2(inner + 0.12, rim), Vector2(inner, rim - 0.12), Vector2(inner, rim - MESH_DEPTH_MM - 0.25),
	]), Vector3(x_mm, 0.0, 0.0), 48)
	body.lathe(PartMaterials.cavity(), PackedVector2Array([
		Vector2(inner, rim - MESH_DEPTH_MM - 0.25), Vector2(inner, rim - MEMBRANE_DEPTH_MM),
		Vector2(2.2, rim - MEMBRANE_DEPTH_MM), Vector2(1.6, rim - MEMBRANE_DEPTH_MM + 0.5),
		Vector2(0.0, rim - MEMBRANE_DEPTH_MM + 0.5),
	]), Vector3(x_mm, 0.0, 0.0), 48)
	var level: float = rim - MESH_DEPTH_MM
	for radius: float in [inner - 0.25, inner * 0.62, inner * 0.3]:
		body.ring(wire, radius + WIRE_MM * 0.6, radius - WIRE_MM * 0.6, 0.2, Vector3(x_mm, level - 0.08, 0.0), 40)
	var wires: int = floori(inner / WIRE_STEP_MM)
	for i: int in range(-wires, wires + 1):
		var offset: float = i * WIRE_STEP_MM
		var length: float = sqrt(inner * inner - offset * offset) * 2.0
		body.box(wire, Vector3(length, 0.14, WIRE_MM), Vector3(x_mm, level, offset))
		body.box(wire, Vector3(WIRE_MM, 0.14, length), Vector3(x_mm + offset, level - 0.05, 0.0))


func get_value_spec(key: StringName) -> Dictionary:
	if key != DISTANCE:
		return {}
	return {
		"undo_label": "Adjust Distance", "range": get_reading_range(), "changes_circuit": false,
	}


func format_value(_key: StringName) -> String:
	return "%.1f cm" % reading


static func validate_entry(entry: Dictionary, part: ComponentData) -> String:
	return validate_reading(entry, part, DistanceSensorBehavior.new(), "hcsr04", "distance sensor")


## [TRIG node, ECHO node].
func link(topology: CircuitTopology) -> Variant:
	return [
		topology.find_pin(component.instance_id, "TRIG"),
		topology.find_pin(component.instance_id, "ECHO"),
	]


## Sketches may drive TRIG with the pin they read it from, as most real ones do.
func evaluate(solution: CircuitSolution) -> void:
	var powered: bool = solution.is_module_powered(component)
	var roots: Array = solution.topology.links[component.instance_id]
	var trig_drivers: Array = solution.drivers.get(roots[0], [])
	var readable: bool = (
		powered and roots[0] != roots[1] and not solution.drivers.has(roots[1])
		and (trig_drivers.is_empty() or (trig_drivers.size() == 1 and trig_drivers[0] != ""))
	)
	_report(solution, powered, solution.get_pin_voltage(component, "VCC"), readable)
	if readable:
		solution.distance_links.append({
			"sensor": component, "trig_root": roots[0], "echo_root": roots[1],
			"trig_driver": "" if trig_drivers.is_empty() else trig_drivers[0],
		})
