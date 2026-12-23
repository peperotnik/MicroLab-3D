class_name SolderVisuals
extends Node3D
## Draws one perfboard's solder: fillets and bridges on the solder (bottom) side, and a thin wick
## ring around each soldered hole on the top side. Each kind is one MultiMeshInstance3D.
## Also shows the Solder tool's translucent preview and iron tip.
##
## This node lives in board space under the board's VisualRoot, so it follows every move, rotation
## and flip. It never has physics colliders, so it cannot block pad picking.

const SOLDER_COLOR := Color("#D4D8DC")
const SOLDER_METALLIC: float = 0.9
const SOLDER_ROUGHNESS: float = 0.22
const PREVIEW_COLOR := Color(1.0, 0.66, 0.22, 0.5)
## Previews are slightly larger than real solder, so they stay visible on top of it.
const PREVIEW_SCALE: float = 1.1

const BLOB_RADIUS_MM: float = 1.0
const BLOB_HEIGHT_MM: float = 0.8
const BRIDGE_HALF_WIDTH_MM: float = 0.54
const BRIDGE_HEIGHT_MM: float = 0.42
## How much thinner a bridge is at its middle and ends than between them.
const BRIDGE_WAIST_MM: float = 0.08
const WICK_INNER_RADIUS_MM: float = 0.44
const WICK_OUTER_RADIUS_MM: float = 0.78
const WICK_HEIGHT_MM: float = 0.14

const TIP_LENGTH_MM: float = 5.0
const TIP_POINT_RADIUS_MM: float = 0.15
const TIP_BASE_RADIUS_MM: float = 0.6
const SHAFT_LENGTH_MM: float = 7.0
const SHAFT_RADIUS_MM: float = 0.8
const TIP_LEAN_DEG: float = 38.0

const ROUND_SEGMENTS: int = 20
const BLOB_RINGS: int = 8
const BRIDGE_LENGTH_STEPS: int = 12
const BRIDGE_ARC_STEPS: int = 10

var _solder: SolderData
var _thickness_mm: float = 0.0
var _blobs: MultiMeshInstance3D
var _bridges: MultiMeshInstance3D
var _wicks: MultiMeshInstance3D

var _preview: Node3D
var _preview_pads: MultiMeshInstance3D
var _preview_bridges: MultiMeshInstance3D
var _tip: Node3D


static func create(board_data: ComponentData, solder: SolderData) -> SolderVisuals:
	var visuals := SolderVisuals.new()
	visuals.name = "SolderVisuals"
	visuals._solder = solder
	visuals._thickness_mm = board_data.dimensions_mm.y
	visuals._build(float(board_data.perfboard_grid["pitch_mm"]))
	return visuals


## Redraws all solder from the current SolderData.
func refresh() -> void:
	var pads: PackedStringArray = _solder.get_pads()
	var bridges: Array[PackedStringArray] = _solder.get_bridges()
	_blobs.multimesh.instance_count = pads.size()
	_wicks.multimesh.instance_count = pads.size()
	for i: int in range(pads.size()):
		_blobs.multimesh.set_instance_transform(i, get_pad_transform(pads[i], true))
		_wicks.multimesh.set_instance_transform(i, get_pad_transform(pads[i], false))
	_bridges.multimesh.instance_count = bridges.size()
	for i: int in range(bridges.size()):
		_bridges.multimesh.set_instance_transform(
			i, get_bridge_transform(bridges[i][0], bridges[i][1], true)
		)


## Placement on one face of the board, in board space and Godot units. Local +Y points off the face.
func get_pad_transform(pad_id: String, bottom: bool) -> Transform3D:
	return _face_transform(_solder.get_pad_xz_mm(pad_id), bottom)


func get_bridge_transform(pad_a: String, pad_b: String, bottom: bool) -> Transform3D:
	var a_mm: Vector2 = _solder.get_pad_xz_mm(pad_a)
	var b_mm: Vector2 = _solder.get_pad_xz_mm(pad_b)
	var pose: Transform3D = _face_transform((a_mm + b_mm) * 0.5, bottom)
	if absf(b_mm.y - a_mm.y) > absf(b_mm.x - a_mm.x):
		pose.basis = pose.basis * Basis(Vector3.UP, PI * 0.5)
	return pose


## Shows where solder would go on the face that points up. `from_pad` is the start of a stroke in
## progress ("" when there is none) and `to_pad` the hovered pad ("" when there is none). Pads on one
## row or column show the whole line between them.
func show_preview(from_pad: String, to_pad: String, bottom: bool) -> void:
	var tip_pad: String = to_pad if not to_pad.is_empty() else from_pad
	if tip_pad.is_empty():
		clear_preview()
		return
	if _preview == null:
		_build_preview()
	var pads: PackedStringArray = _solder.get_line(from_pad, to_pad)
	if pads.is_empty():
		pads.append(to_pad if from_pad.is_empty() else from_pad)
	_preview.visible = true
	_preview_pads.multimesh.instance_count = pads.size()
	_preview_bridges.multimesh.instance_count = pads.size() - 1
	for i: int in range(pads.size()):
		_preview_pads.multimesh.set_instance_transform(
			i, _enlarged(get_pad_transform(pads[i], bottom))
		)
		if i > 0:
			_preview_bridges.multimesh.set_instance_transform(
				i - 1, _enlarged(get_bridge_transform(pads[i - 1], pads[i], bottom))
			)
	var tip_pose: Transform3D = get_pad_transform(tip_pad, bottom)
	_tip.transform = tip_pose.translated_local(Units.mm_v3(0.0, BLOB_HEIGHT_MM, 0.0))


func clear_preview() -> void:
	if _preview != null:
		_preview.visible = false


func is_preview_visible() -> bool:
	return _preview != null and _preview.visible


func is_bridge_preview_visible() -> bool:
	return get_preview_bridge_count() > 0


## Pads and bridge segments in the visible preview.
func get_preview_pad_count() -> int:
	return _preview_pads.multimesh.instance_count if is_preview_visible() else 0


func get_preview_bridge_count() -> int:
	return _preview_bridges.multimesh.instance_count if is_preview_visible() else 0


## Puffs of smoke over freshly soldered pads, on the face that points up. They free themselves.
func spawn_smoke(pads: PackedStringArray, bottom: bool) -> void:
	if not is_inside_tree():
		return
	for pad_id: String in pads:
		var smoke: SolderSmoke = SolderSmoke.create()
		add_child(smoke, true)
		smoke.global_position = global_transform * get_pad_transform(pad_id, bottom).origin
		smoke.emitting = true


func get_blob_count() -> int:
	return _blobs.multimesh.instance_count


func get_wick_count() -> int:
	return _wicks.multimesh.instance_count


func get_bridge_count() -> int:
	return _bridges.multimesh.instance_count


func _face_transform(xz_mm: Vector2, bottom: bool) -> Transform3D:
	var offset_mm: float = ComponentFactory.PERFBOARD_FACE_OFFSET_MM
	return Transform3D(
		ComponentInstance.BOARD_FLIP_BASIS if bottom else Basis.IDENTITY,
		Units.mm_v3(xz_mm.x, -offset_mm if bottom else _thickness_mm + offset_mm, xz_mm.y)
	)


static func _enlarged(pose: Transform3D) -> Transform3D:
	return pose.scaled_local(Vector3.ONE * PREVIEW_SCALE)


func _build(pitch_mm: float) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = SOLDER_COLOR
	material.metallic = SOLDER_METALLIC
	material.roughness = SOLDER_ROUGHNESS
	_blobs = _add_multimesh(self, "SolderBlobs", _build_blob_mesh(), material)
	_bridges = _add_multimesh(self, "SolderBridges", _build_bridge_mesh(pitch_mm), material)
	_wicks = _add_multimesh(self, "SolderWicks", _build_wick_mesh(), material)


static func _add_multimesh(
	parent: Node3D, node_name: String, mesh: Mesh, material: Material
) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = multimesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _build_preview() -> void:
	_preview = Node3D.new()
	_preview.name = "SolderPreview"
	add_child(_preview)
	var ghost := StandardMaterial3D.new()
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost.albedo_color = PREVIEW_COLOR
	_preview_pads = _add_multimesh(_preview, "PreviewPads", _blobs.multimesh.mesh, ghost)
	_preview_bridges = _add_multimesh(_preview, "PreviewBridges", _bridges.multimesh.mesh, ghost)

	_tip = Node3D.new()
	_tip.name = "IronTip"
	_preview.add_child(_tip)
	var lean := Node3D.new()
	lean.rotation_degrees = Vector3(0.0, 0.0, -TIP_LEAN_DEG)
	_tip.add_child(lean)
	var y_mm: float = 0.0
	for part: Array in [
		["Tip", TIP_LENGTH_MM, TIP_POINT_RADIUS_MM, TIP_BASE_RADIUS_MM, Color(0.72, 0.55, 0.38)],
		["Shaft", SHAFT_LENGTH_MM, SHAFT_RADIUS_MM, SHAFT_RADIUS_MM, Color(0.62, 0.65, 0.70)],
	]:
		var mesh := CylinderMesh.new()
		mesh.height = Units.mm(part[1])
		mesh.bottom_radius = Units.mm(part[2])
		mesh.top_radius = Units.mm(part[3])
		mesh.radial_segments = ROUND_SEGMENTS
		mesh.rings = 1
		var metal := StandardMaterial3D.new()
		metal.albedo_color = part[4]
		metal.metallic = 0.7
		metal.roughness = 0.35
		_add_mesh(lean, part[0], mesh, metal).position = Units.mm_v3(0.0, y_mm + part[1] * 0.5, 0.0)
		y_mm += part[1]


static func _add_mesh(
	parent: Node3D, node_name: String, mesh: Mesh, material: Material
) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


## Fillet: a rounded peak that flattens out toward the rim of the pad.
static func _build_blob_mesh() -> ArrayMesh:
	var profile := PackedVector2Array()
	for i: int in range(BLOB_RINGS + 1):
		var t: float = 1.0 - float(i) / BLOB_RINGS
		profile.append(Vector2(BLOB_RADIUS_MM * t, BLOB_HEIGHT_MM * 0.5 * (1.0 + cos(PI * t))))
	return _build_lathe_mesh(profile)


## Low half-round ring that leaves the drill hole open.
static func _build_wick_mesh() -> ArrayMesh:
	var profile := PackedVector2Array()
	for i: int in range(BLOB_RINGS + 1):
		var t: float = float(i) / BLOB_RINGS
		profile.append(Vector2(
			lerpf(WICK_OUTER_RADIUS_MM, WICK_INNER_RADIUS_MM, t), WICK_HEIGHT_MM * sin(PI * t)
		))
	return _build_lathe_mesh(profile)


## Turns an (r, y) profile in mm, listed from the outside in, around the Y axis.
static func _build_lathe_mesh(profile_mm: PackedVector2Array) -> ArrayMesh:
	var rows: Array[PackedVector3Array] = []
	for point: Vector2 in profile_mm:
		var row := PackedVector3Array()
		for i: int in range(ROUND_SEGMENTS + 1):
			var angle: float = TAU * (i % ROUND_SEGMENTS) / ROUND_SEGMENTS
			row.append(Units.mm_v3(point.x * cos(angle), point.y, -point.x * sin(angle)))
		rows.append(row)
	return _build_surface_mesh(rows)


## Half-round bar along X between two pad centers. Its ends are hidden inside the pads' fillets.
static func _build_bridge_mesh(pitch_mm: float) -> ArrayMesh:
	var rows: Array[PackedVector3Array] = []
	for i: int in range(BRIDGE_ARC_STEPS + 1):
		var angle: float = PI * i / BRIDGE_ARC_STEPS
		var row := PackedVector3Array()
		for j: int in range(BRIDGE_LENGTH_STEPS + 1):
			var t: float = 2.0 * j / BRIDGE_LENGTH_STEPS - 1.0
			var waist_mm: float = BRIDGE_WAIST_MM * cos(TAU * t)
			row.append(Units.mm_v3(
				pitch_mm * 0.5 * t,
				(BRIDGE_HEIGHT_MM - waist_mm) * sin(angle),
				(BRIDGE_HALF_WIDTH_MM - waist_mm) * cos(angle)
			))
		rows.append(row)
	return _build_surface_mesh(rows)


## Smooth surface through a grid of vertices. Rows run counterclockwise seen from outside and each
## next row lies to their left, which gives the clockwise triangles Godot draws as front faces.
static func _build_surface_mesh(rows: Array[PackedVector3Array]) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(rows.size() - 1):
		for j: int in range(rows[i].size() - 1):
			var a: Vector3 = rows[i][j]
			var b: Vector3 = rows[i][j + 1]
			var c: Vector3 = rows[i + 1][j]
			var d: Vector3 = rows[i + 1][j + 1]
			for triangle: Array in [[a, c, b], [b, c, d]]:
				# The peak of a fillet collapses to one point, which leaves empty triangles there
				if triangle[0] == triangle[1] or triangle[1] == triangle[2] or triangle[0] == triangle[2]:
					continue
				for vertex: Vector3 in triangle:
					st.add_vertex(vertex)
	st.generate_normals()
	return st.commit()
