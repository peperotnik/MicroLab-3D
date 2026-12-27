class_name BoardDetails
extends RefCounted
## Things that sit on circuit boards, drawn into a PartMesh. All sizes are in mm. `top_mm` is the height of
## the face they stand on.

const PITCH_MM: float = 2.54
const PIN_MM: float = 0.64
## Opening of a female header.
const SOCKET_MM: float = 1.1
const STRIP_HEIGHT_MM: float = 2.54
const SOLDER_HEIGHT_MM: float = 0.44
## Capitals of the pin names, and the most room that a name has on the pitch.
const LABEL_HEIGHT_MM: float = 0.95
const LABEL_WIDTH_MM: float = 2.15
## Height of a tactile switch, of its button alone, and how far the button goes down.
const BUTTON_HEIGHT_MM: float = 2.45
const BUTTON_CAP_MM: float = 1.4
const BUTTON_TRAVEL_MM: float = 0.4


## A row of single header blocks along X, one per position, so that the notches between them show.
static func header_strip(
	mesh: PartMesh, first_x_mm: float, count: int, z_mm: float, base_mm: float,
	height_mm: float = STRIP_HEIGHT_MM
) -> void:
	for i: int in count:
		mesh.box(
			PartMaterials.black_plastic(), Vector3(PITCH_MM, height_mm, PITCH_MM - 0.06),
			Vector3(first_x_mm + i * PITCH_MM, base_mm + height_mm * 0.5, z_mm), minf(0.3, height_mm * 0.4)
		)


## One position of a female header: a tall black block with a square opening and the metal contact in it. The
## plug of a wire stands on its top face, at `pos_mm`.
static func female_header(mesh: PartMesh, silk: PartMesh, pos_mm: Vector3, base_mm: float) -> void:
	header_strip(mesh, pos_mm.x, 1, pos_mm.z, base_mm, pos_mm.y - base_mm)
	silk.mark(PartMaterials.cavity(), Vector2.ONE * SOCKET_MM, pos_mm)
	for side: float in [-1.0, 1.0]:
		silk.mark(
			PartMaterials.tin(), Vector2(0.16, SOCKET_MM * 0.6),
			pos_mm + Vector3(side * SOCKET_MM * 0.36, PartMesh.MARK_OFFSET_MM, 0.0)
		)


## An upright square pin with a blunt tip.
static func pin(mesh: PartMesh, material: Material, x_mm: float, z_mm: float, from_mm: float, to_mm: float) -> void:
	mesh.box(
		material, Vector3(PIN_MM, to_mm - from_mm, PIN_MM), Vector3(x_mm, (from_mm + to_mm) * 0.5, z_mm), 0.14
	)


## The upper end of a header that goes down from the board: a gold pad, the solder around the pin, and the
## tip of the pin, all under half a millimeter high. `pad_mm` is on the face of the board.
static func soldered_pin(mesh: PartMesh, silk: PartMesh, pad_mm: Vector3) -> void:
	silk.disc(PartMaterials.gold(), 0.95, 0.0, pad_mm)
	mesh.lathe(PartMaterials.tin(), PackedVector2Array([
		Vector2(0.7, 0.0), Vector2(0.42, 0.18), Vector2(0.34, 0.36), Vector2(0.2, SOLDER_HEIGHT_MM),
		Vector2(0.0, SOLDER_HEIGHT_MM),
	]), pad_mm, 14)


## A threaded bushing around the vertical through `base_mm`: ridges, and a chamfer at its mouth. With
## `bore_mm` it is open at the top.
static func threaded_bushing(
	mesh: PartMesh, material: Material, radius_mm: float, height_mm: float, base_mm: Vector3, bore_mm: float = 0.0
) -> void:
	const THREAD_PITCH_MM: float = 0.55
	const THREAD_DEPTH_MM: float = 0.2
	var profile := PackedVector2Array([Vector2(radius_mm - THREAD_DEPTH_MM, 0.0)])
	var turns: int = floori((height_mm - 0.4) / THREAD_PITCH_MM)
	for i: int in turns:
		profile.append(Vector2(radius_mm, (i + 0.4) * THREAD_PITCH_MM))
		profile.append(Vector2(radius_mm, (i + 0.6) * THREAD_PITCH_MM))
		profile.append(Vector2(radius_mm - THREAD_DEPTH_MM, (i + 1.0) * THREAD_PITCH_MM))
	profile.append(Vector2(radius_mm - 0.35, height_mm))
	profile.append(Vector2(bore_mm, height_mm))
	if bore_mm > 0.0:
		profile.append(Vector2(bore_mm, 0.0))
	mesh.lathe(material, profile, base_mm, 32)


## A hexagonal nut with chamfered corners. `radius_mm` goes to its corners, two of which are on the X axis.
static func hex_nut(
	mesh: PartMesh, material: Material, radius_mm: float, height_mm: float, base_mm: Vector3
) -> void:
	mesh.prism(material, PartMesh.circle(radius_mm, Vector2.ZERO, 6), height_mm, base_mm, 0.25)


## A tactile switch: metal frame and plastic body. Its round button is a node of its own, see button_cap().
static func button(mesh: PartMesh, x_mm: float, z_mm: float, top_mm: float, size_mm: Vector2) -> void:
	for side: float in [-1.0, 1.0]:
		for end: float in [-1.0, 1.0]:
			mesh.box(
				PartMaterials.tin(), Vector3(0.7, 0.25, 0.9),
				Vector3(x_mm + end * size_mm.x * 0.3, top_mm + 0.125, z_mm + side * (size_mm.y * 0.5 + 0.2))
			)
	mesh.box(
		PartMaterials.black_plastic(), Vector3(size_mm.x, 1.2, size_mm.y), Vector3(x_mm, top_mm + 0.6, z_mm)
	)
	mesh.box(
		PartMaterials.steel(), Vector3(size_mm.x - 0.1, 0.4, size_mm.y - 0.1), Vector3(x_mm, top_mm + 1.4, z_mm), 0.15
	)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		mesh.cylinder(
			PartMaterials.black_plastic(), 0.22, 0.12,
			Vector3(x_mm + corner.x * (size_mm.x * 0.5 - 0.55), top_mm + 1.64, z_mm + corner.y * (size_mm.y * 0.5 - 0.55)),
			0.0, 10
		)


## The round button of button(), around the middle of its foot. The foot stays inside the frame, pressed or
## not.
static func button_cap(mesh: PartMesh, size_mm: Vector2, cap: Material) -> void:
	mesh.cylinder(
		cap, minf(size_mm.x, size_mm.y) * 0.29, BUTTON_CAP_MM, Vector3(0.0, BUTTON_CAP_MM * 0.5, 0.0), 0.15
	)


## A quad flat pack around the origin of `mesh.at`: gull-wing leads on four sides, a stepped epoxy body and
## the dot at pin 1.
static func quad_flat_pack(
	mesh: PartMesh, body_mm: float, leads: int, pitch_mm: float, lead_mm: float, top_mm: float
) -> void:
	var placed: Transform3D = mesh.at
	var width_mm: float = pitch_mm * 0.5
	for side: int in 4:
		mesh.at = placed * Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.ZERO)
		for i: int in leads:
			var x_mm: float = (i - (leads - 1) * 0.5) * pitch_mm
			var out_mm: float = body_mm * 0.5
			mesh.box(PartMaterials.tin(), Vector3(width_mm, 0.14, 0.5), Vector3(x_mm, top_mm + 0.72, out_mm + 0.1))
			mesh.box(PartMaterials.tin(), Vector3(width_mm, 0.72, 0.14), Vector3(x_mm, top_mm + 0.43, out_mm + 0.35))
			mesh.box(
				PartMaterials.tin(), Vector3(width_mm, 0.14, lead_mm - 0.35),
				Vector3(x_mm, top_mm + 0.1, out_mm + 0.35 + (lead_mm - 0.35) * 0.5)
			)
	mesh.at = placed
	mesh.box(
		PartMaterials.epoxy(), Vector3(body_mm, 1.3, body_mm), Vector3(0.0, top_mm + 0.85, 0.0), 0.22
	)
	var dot_mm: float = body_mm * 0.5 - 1.0
	mesh.disc(PartMaterials.laser(), 0.35, 0.0, Vector3(-dot_mm, top_mm + 1.5, dot_mm), 14)


## A small rectangular chip with leads on both long sides (front and rear), or without any.
static func chip(
	mesh: PartMesh, size_mm: Vector3, x_mm: float, z_mm: float, top_mm: float, leads: int = 0
) -> void:
	for i: int in leads:
		for side: float in [-1.0, 1.0]:
			mesh.box(
				PartMaterials.tin(), Vector3(size_mm.x / leads * 0.5, 0.3, 0.8),
				Vector3(
					x_mm + ((i + 0.5) / leads - 0.5) * size_mm.x, top_mm + 0.15, z_mm + side * (size_mm.z * 0.5 + 0.25)
				)
			)
	mesh.box(
		PartMaterials.epoxy(), size_mm, Vector3(x_mm, top_mm + size_mm.y * 0.5 + 0.05, z_mm), 0.12
	)


## A chip resistor (black) or capacitor (tan) between two solder pads, along X or, turned, along Z.
static func passive(
	mesh: PartMesh, x_mm: float, z_mm: float, top_mm: float, is_capacitor: bool, turned: bool = false,
	length_mm: float = 1.6
) -> void:
	var placed: Transform3D = mesh.at
	mesh.at = placed * Transform3D(Basis(Vector3.UP, PI * 0.5 if turned else 0.0), Vector3(x_mm, top_mm, z_mm))
	var width_mm: float = length_mm * 0.5
	var height_mm: float = 0.75 if is_capacitor else 0.45
	var body: Material = (
		PartMaterials.make(Color(0.50, 0.36, 0.22), 0.6) if is_capacitor else PartMaterials.black_plastic()
	)
	mesh.box(body, Vector3(length_mm * 0.6, height_mm, width_mm), Vector3(0.0, height_mm * 0.5, 0.0))
	for end: float in [-1.0, 1.0]:
		mesh.box(
			PartMaterials.tin(), Vector3(length_mm * 0.24, height_mm + 0.04, width_mm + 0.04),
			Vector3(end * length_mm * 0.4, height_mm * 0.5, 0.0), 0.06
		)
		mesh.box(
			PartMaterials.tin(), Vector3(length_mm * 0.3, 0.12, width_mm + 0.2),
			Vector3(end * length_mm * 0.56, 0.06, 0.0)
		)
	mesh.at = placed


## A USB socket whose opening faces -X. `size_mm` is its depth, height and width; the corners of the shell
## have the given radius, and `tongue_mm` is the thickness of the contact tongue.
static func usb_socket(
	mesh: PartMesh, size_mm: Vector3, front_x_mm: float, z_mm: float, top_mm: float, radius_mm: float,
	tongue_mm: float
) -> void:
	const WALL_MM: float = 0.3
	var placed: Transform3D = mesh.at
	# The outline lies in the Y / Z plane and is extruded toward the opening
	mesh.at = placed * Transform3D(
		Basis(Vector3.BACK, Vector3.LEFT, Vector3.DOWN),
		Vector3(front_x_mm + size_mm.x, top_mm + size_mm.y * 0.5, z_mm)
	)
	var outline := Vector2(size_mm.z, size_mm.y)
	mesh.rounded(PartMaterials.steel(), outline, radius_mm, size_mm.x, Vector3.ZERO, 0.0, WALL_MM)
	# The back wall and the floor of the opening
	mesh.rounded(PartMaterials.steel(), outline - Vector2.ONE * WALL_MM, radius_mm - WALL_MM * 0.5, 0.5, Vector3.ZERO)
	mesh.rounded(
		PartMaterials.cavity(), outline - Vector2.ONE * WALL_MM * 1.9, radius_mm - WALL_MM * 0.95, 0.4,
		Vector3(0.0, size_mm.x * 0.35, 0.0)
	)
	mesh.box(
		PartMaterials.black_plastic(), Vector3(size_mm.z * 0.66, size_mm.x * 0.6 - 0.5, tongue_mm),
		Vector3(0.0, size_mm.x * 0.35 + (size_mm.x * 0.6 - 0.5) * 0.5, 0.0), 0.1
	)
	mesh.at = placed
	# Solder tabs that hold the shell on the board
	for side: float in [-1.0, 1.0]:
		mesh.box(
			PartMaterials.tin(), Vector3(size_mm.x * 0.3, 0.3, 0.8),
			Vector3(front_x_mm + size_mm.x * 0.6, top_mm + 0.15, z_mm + side * (size_mm.z * 0.5 - 0.1)), 0.08
		)


## A metal can crystal with an oval outline, on a flange.
static func crystal(mesh: PartMesh, size_mm: Vector3, x_mm: float, z_mm: float, top_mm: float) -> void:
	var outline := Vector2(size_mm.x, size_mm.z)
	var radius_mm: float = minf(outline.x, outline.y) * 0.5
	mesh.rounded(PartMaterials.steel(), outline, radius_mm, 0.4, Vector3(x_mm, top_mm, z_mm), 0.1)
	mesh.rounded(
		PartMaterials.steel(), outline - Vector2.ONE * 0.7, radius_mm - 0.35, size_mm.y - 0.4,
		Vector3(x_mm, top_mm + 0.4, z_mm), 0.3
	)


## An upright electrolytic capacitor. The stripe marks its negative lead.
static func electrolytic(
	mesh: PartMesh, sleeve: Material, radius_mm: float, height_mm: float, base_mm: Vector3, stripe_deg: float
) -> void:
	# The sleeve is crimped near the foot and folds over the edge of the can
	mesh.lathe(sleeve, PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(radius_mm - 0.25, 0.0), Vector2(radius_mm, 0.35),
		Vector2(radius_mm, height_mm * 0.1), Vector2(radius_mm - 0.2, height_mm * 0.14),
		Vector2(radius_mm, height_mm * 0.18), Vector2(radius_mm, height_mm - 0.4),
		Vector2(radius_mm - 0.4, height_mm), Vector2(radius_mm - 0.6, height_mm),
	]), base_mm, 32)
	var lid_mm: Vector3 = base_mm + Vector3(0.0, height_mm - 0.12, 0.0)
	mesh.lathe(PartMaterials.brushed(), PackedVector2Array([
		Vector2(radius_mm - 0.6, 0.0), Vector2(0.0, 0.0),
	]), lid_mm, 32)
	# The vent is a cross pressed into the lid
	for size_mm: Vector2 in [Vector2(radius_mm * 1.2, 0.16), Vector2(0.16, radius_mm * 1.2)]:
		mesh.mark(PartMaterials.laser(), size_mm, lid_mm)
	const STRIPE_STEPS: int = 5
	const STRIPE_DEG: float = 50.0
	var stripe: Material = PartMaterials.make(Color(0.70, 0.72, 0.74), 0.5)
	for i: int in STRIPE_STEPS:
		var from_rad: float = deg_to_rad(stripe_deg + STRIPE_DEG * (float(i) / STRIPE_STEPS - 0.5))
		var to_rad: float = deg_to_rad(stripe_deg + STRIPE_DEG * (float(i + 1) / STRIPE_STEPS - 0.5))
		var dir_a := Vector3(cos(from_rad), 0.0, sin(from_rad))
		var dir_b := Vector3(cos(to_rad), 0.0, sin(to_rad))
		var a: Vector3 = base_mm + dir_a * (radius_mm + PartMesh.MARK_OFFSET_MM)
		var b: Vector3 = base_mm + dir_b * (radius_mm + PartMesh.MARK_OFFSET_MM)
		var low := Vector3(0.0, height_mm * 0.2, 0.0)
		var high := Vector3(0.0, height_mm - 0.45, 0.0)
		mesh.curved_quad(stripe, a + low, b + low, b + high, a + high, dir_a, dir_b)


## A small LED with solder ends, in the body mesh. Its lens is a node of its own, see add_lens().
static func led_base(mesh: PartMesh, x_mm: float, z_mm: float, top_mm: float) -> void:
	mesh.box(PartMaterials.make(Color(0.80, 0.79, 0.74), 0.6), Vector3(1.1, 0.3, 0.9), Vector3(x_mm, top_mm + 0.15, z_mm))
	for end: float in [-1.0, 1.0]:
		mesh.box(PartMaterials.tin(), Vector3(0.4, 0.34, 0.95), Vector3(x_mm + end * 0.75, top_mm + 0.17, z_mm))


## The lens on led_base(), with the material that the behavior lights up.
static func add_lens(
	parent: Node3D, node_name: String, material: Material, x_mm: float, z_mm: float, top_mm: float
) -> void:
	var lens := PartMesh.new()
	lens.box(material, Vector3(1.1, 0.45, 0.9), Vector3(x_mm, top_mm + 0.52, z_mm), 0.12)
	PartMesh.add_node(parent, node_name, lens.commit())
