class_name TemperatureSensorBehavior
extends SensorBehavior
## A DS18B20 temperature sensor, read over its DQ line.

const TEMPERATURE: StringName = &"temperature_c"
const STATE: StringName = &"temperature_sensor"

## A small board with the header at -X and the sensor in its TO-92 package, whose three leads stand in line
## with the header pins.
const PCB_HEIGHT_MM: float = 1.6
const HEADER_HEIGHT_MM: float = 2.5
const PACKAGE_X_MM: float = 2.0
const PACKAGE_BOTTOM_MM: float = 3.7
const PACKAGE_HEIGHT_MM: float = 4.6
const PACKAGE_RADIUS_MM: float = 2.4
## Distance of the flat face from the middle of the round back.
const PACKAGE_FLAT_MM: float = 1.35


func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)


## The header is part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var top: float = PCB_HEIGHT_MM
	var tin: Material = PartMaterials.tin()
	var gold: Material = PartMaterials.gold()
	var white: Material = PartMaterials.silk()
	var mask := Color(0.016, 0.115, 0.215)
	body.circuit_board(
		PartMaterials.solder_mask(mask, 0.55), PartMaterials.board_edge(), Vector3(dims.x, top, dims.z), 0.0
	)
	var copper: Material = PartMaterials.solder_mask(mask.lightened(0.16), 0.55)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.header_strip(body, pos_mm.x, 1, pos_mm.z, top, HEADER_HEIGHT_MM)
		BoardDetails.pin(body, gold, pos_mm.x, pos_mm.z, top + HEADER_HEIGHT_MM, pos_mm.y)
		silk.text(white, pin["id"], 1.15, Vector3(pos_mm.x + 3.0, top, pos_mm.z), 2.6)
		# A trace runs from the header to the lead in the same row
		var from_x: float = pos_mm.x + 4.9
		silk.mark(copper, Vector2(PACKAGE_X_MM - from_x - 0.8, 0.45), Vector3((PACKAGE_X_MM + from_x - 0.8) * 0.5, top, pos_mm.z))
		silk.disc(gold, 0.8, 0.0, Vector3(PACKAGE_X_MM, top, pos_mm.z), 20)
		body.dome(tin, 0.45, Vector3(PACKAGE_X_MM, top, pos_mm.z), 14)
		# The leads leave the package side by side and spread to the pitch of the holes
		var close_z: float = pos_mm.z * 0.5
		body.tube(tin, PackedVector3Array([
			Vector3(PACKAGE_X_MM, PACKAGE_BOTTOM_MM + 0.2, close_z), Vector3(PACKAGE_X_MM, PACKAGE_BOTTOM_MM - 0.35, close_z),
			Vector3(PACKAGE_X_MM, top + 0.75, pos_mm.z), Vector3(PACKAGE_X_MM, top, pos_mm.z),
		]), 0.23, 10)
	_draw_package(body, silk)

	silk.text(white, "DS18B20", 1.5, Vector3(9.0, top, 0.0), 7.0)
	silk.text(white, "TEMP SENSOR", 0.8, Vector3(9.0, top, 2.2), 7.0)
	BoardDetails.passive(body, -2.2, -4.6, top, false)
	BoardDetails.passive(body, 1.2, -4.6, top, true)
	silk.text(white, "4K7", 0.8, Vector3(-4.6, top, -4.6))
	silk.frame(white, Vector2(dims.x - 0.9, dims.z - 0.9), Vector3(0.0, top, 0.0), 0.12)


## Epoxy with a round back and one flat face, which carries the marking and looks toward +X.
func _draw_package(body: PartMesh, silk: PartMesh) -> void:
	var cut_deg: float = rad_to_deg(acos(PACKAGE_FLAT_MM / PACKAGE_RADIUS_MM))
	var base := Vector3(PACKAGE_X_MM, PACKAGE_BOTTOM_MM, 0.0)
	body.prism(
		PartMaterials.epoxy(), PartMesh.arc(PACKAGE_RADIUS_MM, cut_deg, 360.0 - cut_deg, 36), PACKAGE_HEIGHT_MM, base, 0.18
	)
	var ink: Material = PartMaterials.make(Color(0.62, 0.63, 0.64), 0.8)
	silk.at = Transform3D(Basis(Vector3.UP, PI * 0.5), base + Vector3(PACKAGE_FLAT_MM, 0.0, 0.0))
	silk.text(ink, "DS18B20", 0.85, Vector3(0.0, PACKAGE_HEIGHT_MM * 0.62, 0.0), 3.3, true)
	silk.text(ink, "1-WIRE", 0.6, Vector3(0.0, PACKAGE_HEIGHT_MM * 0.34, 0.0), 2.4, true)
	silk.at = Transform3D.IDENTITY


func get_required_pins() -> PackedStringArray:
	return ["GND", "VCC", "DQ"]


func get_key() -> StringName:
	return TEMPERATURE


func get_quantity() -> String:
	return "temp_c"


func get_state_key() -> StringName:
	return STATE


func get_rated_range() -> Vector3:
	return Vector3(
		ComponentData.DS18B20_MIN_TEMP_C, ComponentData.DS18B20_MAX_TEMP_C,
		ComponentData.DS18B20_DEFAULT_TEMP_C
	)


func get_rated_min_v() -> float:
	return ComponentData.DS18B20_MIN_V


func _announce_reading() -> void:
	component.temperature_changed.emit(reading)


func get_value_spec(key: StringName) -> Dictionary:
	if key != TEMPERATURE:
		return {}
	return {
		"undo_label": "Adjust Temperature", "range": get_reading_range(), "changes_circuit": false, "keeps_examples": true,
	}


func format_value(_key: StringName) -> String:
	return "%.1f °C" % reading


static func validate_entry(entry: Dictionary, part: ComponentData) -> String:
	if part != null and part.get_sim_type() == Dht22Behavior.SIM_TYPE:
		return ""
	return validate_reading(
		entry, part, TemperatureSensorBehavior.new(), "ds18b20", "temperature sensor"
	)


## Node of the DQ pin.
func link(topology: CircuitTopology) -> Variant:
	return topology.find_pin(component.instance_id, "DQ")


## The sensor is readable while it is powered and nothing else holds its line. The first one placed
## answers when several share a line.
func evaluate(solution: CircuitSolution) -> void:
	var root: String = solution.topology.links[component.instance_id]
	var powered: bool = solution.is_module_powered(component)
	var readable: bool = powered and not solution.held_roots.has(root)
	_report(solution, powered, solution.get_pin_voltage(component, "VCC"), readable)
	if readable and not solution.sensors_by_root.has(root):
		solution.sensors_by_root[root] = component
