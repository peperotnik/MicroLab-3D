class_name AxialLeads
extends RefCounted
## The two bent leads of a part that lies flat on the board, such as a resistor or a diode. Its body is turned around the axis at
## AXIS_HEIGHT_MM.

const AXIS_HEIGHT_MM: float = 1.6
const LEAD_RADIUS_MM: float = 0.25
const LEAD_BEND_MM: float = 0.8


## Each lead leaves the body along its axis and bends down. Its outside ends at the edge of the part, which
## is the middle of the hole.
static func draw(leads: PartMesh, width_mm: float, body_half_length_mm: float) -> void:
	const BEND_STEPS: int = 6
	for side: float in [-1.0, 1.0]:
		var down_x: float = width_mm * 0.5 - LEAD_RADIUS_MM
		var path := PackedVector3Array([Vector3(side * (body_half_length_mm - 0.1), AXIS_HEIGHT_MM, 0.0)])
		for step: int in BEND_STEPS + 1:
			var angle: float = PI * 0.5 * step / BEND_STEPS
			path.append(Vector3(
				side * (down_x - LEAD_BEND_MM * (1.0 - sin(angle))),
				AXIS_HEIGHT_MM - LEAD_BEND_MM * (1.0 - cos(angle)), 0.0
			))
		path.append(Vector3(side * down_x, 0.0, 0.0))
		leads.tube(PartMaterials.tin(), path, LEAD_RADIUS_MM, 12)


## For PartMesh.at: turns what is built upright so that it lies along +X.
static func get_axis() -> Transform3D:
	return Transform3D(Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK), Vector3(0.0, AXIS_HEIGHT_MM, 0.0))
