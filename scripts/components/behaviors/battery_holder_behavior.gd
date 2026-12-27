class_name BatteryHolderBehavior
extends PowerSourceBehavior
## An AA cell in an open holder. In the circuit it is a supply between POS and NEG that stands on nothing, so several of them
## add up in a row.

const SIM_TYPE: String = "battery_cell"

const FLOOR_MM: float = 1.8
const END_WALL_MM := Vector2(2.7, 14.4)
const SIDE_WALL_MM := Vector2(0.45, 6.4)
const CELL_RADIUS_MM: float = 6.85
## The can of the cell along X. The button of the positive end stands out by NUB_MM.
const CELL_FROM_MM: float = -24.2
const CELL_TO_MM: float = 24.2
const NUB_MM: float = 1.1
const SEAM_MM: float = 9.0
const LUG_MM := Vector2(0.5, 3.2)

const HOLDER_COLOR := Color(0.026, 0.027, 0.031)
const JACKET_COLOR := Color(0.020, 0.021, 0.024)
const COPPER_COLOR := Color(0.74, 0.37, 0.13)


func get_required_pins() -> PackedStringArray:
	return ["POS", "NEG"]


func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)


## Part of the model.
func build_pin_visuals(_parent: Node3D) -> void:
	pass


## A battery has no power LED.
func build_accents(_parent: Node3D) -> void:
	pass


func _draw(body: PartMesh, silk: PartMesh) -> void:
	_draw_holder(body)
	_draw_cell(body)
	_draw_spring(body)
	for pin: Dictionary in data.pins:
		_draw_contact(body, silk, pin)

	var top: float = FLOOR_MM + CELL_RADIUS_MM * 2.0
	var ink: Material = PartMaterials.silk()
	silk.text(ink, "MicroLab", 2.2, Vector3(-16.0, top, 0.0))
	silk.text(PartMaterials.make(COPPER_COLOR, 0.65), "AA 1.5V", 2.8, Vector3(1.0, top, 0.0))
	silk.text(PartMaterials.make(JACKET_COLOR, 0.65), "+", 4.2, Vector3(19.0, top, 0.0))


## A tray that is open at the top, with low sides and a wall at each end.
func _draw_holder(body: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var plastic: Material = PartMaterials.make(HOLDER_COLOR, 0.78)
	body.box(plastic, Vector3(dims.x, FLOOR_MM, dims.z), Vector3(0.0, FLOOR_MM * 0.5, 0.0), 0.3)
	for side: float in [-1.0, 1.0]:
		body.box(
			plastic, Vector3(END_WALL_MM.x, END_WALL_MM.y, dims.z),
			Vector3(side * (dims.x - END_WALL_MM.x) * 0.5, END_WALL_MM.y * 0.5, 0.0), 0.35
		)
		body.box(
			plastic, Vector3(dims.x - 1.0, SIDE_WALL_MM.y, SIDE_WALL_MM.x),
			Vector3(0.0, SIDE_WALL_MM.y * 0.5, side * (dims.z - SIDE_WALL_MM.x) * 0.5), 0.1
		)


## Black jacket with a copper top at the positive end, crimped over the rims of the steel can.
func _draw_cell(body: PartMesh) -> void:
	const SIDES: int = 40
	var steel: Material = PartMaterials.steel()
	var black: Material = PartMaterials.make(JACKET_COLOR, 0.6)
	var copper: Material = PartMaterials.make(COPPER_COLOR, 0.62, 0.35)
	var radius: float = CELL_RADIUS_MM
	var length: float = CELL_TO_MM - CELL_FROM_MM
	var seam: float = SEAM_MM - CELL_FROM_MM
	body.at = PartMesh.along_x(Vector3(CELL_FROM_MM, FLOOR_MM + radius, 0.0))
	# Bottom of the can, a shallow dish
	body.lathe(steel, PackedVector2Array([
		Vector2(0.0, 0.25), Vector2(4.6, 0.25), Vector2(5.2, 0.0), Vector2(radius - 0.55, 0.0), Vector2(radius - 0.25, 0.5),
	]), Vector3.ZERO, SIDES)
	body.lathe(black, PackedVector2Array([
		Vector2(radius - 0.35, 0.35), Vector2(radius, 0.75), Vector2(radius, seam),
	]), Vector3.ZERO, SIDES)
	body.lathe(copper, PackedVector2Array([
		Vector2(radius, seam), Vector2(radius, length - 0.75), Vector2(radius - 0.4, length - 0.3),
		Vector2(radius - 1.1, length - 0.3),
	]), Vector3.ZERO, SIDES)
	body.lathe(PartMaterials.black_plastic(), PackedVector2Array([
		Vector2(radius - 1.1, length - 0.3), Vector2(radius - 1.3, length - 0.5), Vector2(3.6, length - 0.5),
	]), Vector3.ZERO, SIDES)
	body.lathe(steel, PackedVector2Array([
		Vector2(3.6, length - 0.5), Vector2(3.4, length - 0.2), Vector2(2.75, length - 0.1), Vector2(2.75, length + NUB_MM - 0.25),
		Vector2(2.5, length + NUB_MM), Vector2(0.0, length + NUB_MM),
	]), Vector3.ZERO, SIDES)
	body.at = Transform3D.IDENTITY


## The coil that presses against the negative end.
func _draw_spring(body: PartMesh) -> void:
	const TURNS: float = 2.5
	const STEPS: int = 50
	const WIRE_RADIUS_MM: float = 0.3
	var from: float = -data.dimensions_mm.x * 0.5 + END_WALL_MM.x + WIRE_RADIUS_MM
	var to: float = CELL_FROM_MM - WIRE_RADIUS_MM
	var path := PackedVector3Array()
	for step: int in STEPS + 1:
		var share: float = float(step) / STEPS
		var radius: float = lerpf(4.6, 2.6, share)
		var angle: float = TAU * TURNS * share
		path.append(Vector3(
			lerpf(from, to, share), FLOOR_MM + CELL_RADIUS_MM + sin(angle) * radius, cos(angle) * radius
		))
	body.tube(PartMaterials.steel(), path, WIRE_RADIUS_MM, 8)


## The solder lug of one end, up through its wall to where the wire attaches, and the plate that touches the cell.
func _draw_contact(body: PartMesh, silk: PartMesh, pin: Dictionary) -> void:
	const PLATE_MM := Vector3(0.45, 8.4, 8.4)
	var pos_mm: Vector3 = pin["pos_mm"]
	var side: float = signf(pos_mm.x)
	var axis_y: float = FLOOR_MM + CELL_RADIUS_MM
	var tin: Material = PartMaterials.tin()
	body.box(
		tin, Vector3(LUG_MM.x, pos_mm.y - axis_y, LUG_MM.y), Vector3(pos_mm.x, (pos_mm.y + axis_y) * 0.5, pos_mm.z), 0.12
	)
	var wall: float = data.dimensions_mm.x * 0.5 - END_WALL_MM.x
	body.box(tin, PLATE_MM, Vector3(side * (wall - PLATE_MM.x * 0.4), axis_y, 0.0), 0.12)
	silk.text(
		PartMaterials.silk(), "+" if side > 0.0 else "\u2212", 2.6, Vector3(side * (wall + END_WALL_MM.x * 0.5), END_WALL_MM.y, 4.6)
	)
