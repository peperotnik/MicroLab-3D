class_name WorkbenchBuilder
extends RefCounted
## Builds the electronics workbench (1400 x 700 x 750 mm) with ESD mat and rear tool shelf.
## All dimensions are defined in millimeters (mm) and converted via Units.

const BENCH_WIDTH_MM: float = 1400.0
const BENCH_DEPTH_MM: float = 700.0
const BENCH_HEIGHT_MM: float = 750.0
const TOP_THICKNESS_MM: float = 40.0
const LEG_SIZE_MM: float = 50.0
const LEG_INSET_MM: float = 40.0
const STRETCHER_HEIGHT_MM: float = 40.0
const STRETCHER_THICKNESS_MM: float = 30.0
const STRETCHER_ELEVATION_MM: float = 160.0
const ESD_MAT_WIDTH_MM: float = 900.0
const ESD_MAT_DEPTH_MM: float = 500.0
const ESD_MAT_THICKNESS_MM: float = 3.0
const ESD_MAT_Z_OFFSET_MM: float = 40.0
const ESD_MAT_TOP_Y_MM: float = BENCH_HEIGHT_MM + ESD_MAT_THICKNESS_MM
const ESD_MAT_GRID_Y_MM: float = ESD_MAT_TOP_Y_MM + 0.2
## Groove pressed into the mat along its edge. It lies above the mat face and below the grid.
const ESD_MAT_BORDER_INSET_MM: float = 9.0
const ESD_MAT_BORDER_WIDTH_MM: float = 3.0
const ESD_MAT_BORDER_Y_MM: float = ESD_MAT_TOP_Y_MM + 0.08
const ESD_MAT_BORDER_SLOPE_DEG: float = 55.0
const DEFAULT_GRID_STEP_MM: float = 2.54
const SURFACE_EDGE_MARGIN_MM: float = 2.0
const SHELF_WIDTH_MM: float = 1400.0
const SHELF_THICKNESS_MM: float = 18.0
const SHELF_DEPTH_MM: float = 180.0
const SHELF_HEIGHT_MM: float = 1050.0
const UPRIGHT_SIZE_MM: float = 30.0
const UPRIGHT_REAR_INSET_MM: float = 10.0

const BENCH_CENTER_MM := Vector3(0.0, BENCH_HEIGHT_MM, 0.0)


static func build() -> Node3D:
	var bench := Node3D.new()
	bench.name = "Workbench"

	var wood_mat: StandardMaterial3D = SurfaceTextures.get_wood_material()
	var steel_mat := _make_material(Color(0.14, 0.15, 0.17), 0.42, 0.65)
	var esd_mat: StandardMaterial3D = SurfaceTextures.get_esd_material()

	# Tabletop: 1400 x 40 x 700 mm, top surface at Y = 750 mm
	bench.add_child(_make_static_box(
		"Tabletop",
		Vector3(BENCH_WIDTH_MM, TOP_THICKNESS_MM, BENCH_DEPTH_MM),
		Vector3(0.0, BENCH_HEIGHT_MM - TOP_THICKNESS_MM * 0.5, 0.0),
		wood_mat
	))

	# 4 powder-coated steel legs (50 x 710 x 50 mm)
	var leg_height_mm: float = BENCH_HEIGHT_MM - TOP_THICKNESS_MM
	var leg_y_mm: float = leg_height_mm * 0.5
	var leg_x_mm: float = BENCH_WIDTH_MM * 0.5 - LEG_INSET_MM - LEG_SIZE_MM * 0.5
	var leg_z_mm: float = BENCH_DEPTH_MM * 0.5 - LEG_INSET_MM - LEG_SIZE_MM * 0.5
	var leg_size_mm := Vector3(LEG_SIZE_MM, leg_height_mm, LEG_SIZE_MM)

	bench.add_child(_make_visual_box("LegFL", leg_size_mm, Vector3(-leg_x_mm, leg_y_mm, leg_z_mm), steel_mat))
	bench.add_child(_make_visual_box("LegFR", leg_size_mm, Vector3(leg_x_mm, leg_y_mm, leg_z_mm), steel_mat))
	bench.add_child(_make_visual_box("LegBL", leg_size_mm, Vector3(-leg_x_mm, leg_y_mm, -leg_z_mm), steel_mat))
	bench.add_child(_make_visual_box("LegBR", leg_size_mm, Vector3(leg_x_mm, leg_y_mm, -leg_z_mm), steel_mat))

	# Lower side and rear stretchers/crossbars
	var side_stretcher_len_mm: float = leg_z_mm * 2.0 - LEG_SIZE_MM
	var rear_stretcher_len_mm: float = leg_x_mm * 2.0 - LEG_SIZE_MM

	bench.add_child(_make_visual_box(
		"StretcherLeft",
		Vector3(STRETCHER_THICKNESS_MM, STRETCHER_HEIGHT_MM, side_stretcher_len_mm),
		Vector3(-leg_x_mm, STRETCHER_ELEVATION_MM, 0.0),
		steel_mat
	))
	bench.add_child(_make_visual_box(
		"StretcherRight",
		Vector3(STRETCHER_THICKNESS_MM, STRETCHER_HEIGHT_MM, side_stretcher_len_mm),
		Vector3(leg_x_mm, STRETCHER_ELEVATION_MM, 0.0),
		steel_mat
	))
	bench.add_child(_make_visual_box(
		"StretcherRear",
		Vector3(rear_stretcher_len_mm, STRETCHER_HEIGHT_MM, STRETCHER_THICKNESS_MM),
		Vector3(0.0, STRETCHER_ELEVATION_MM, -leg_z_mm),
		steel_mat
	))

	# Anti-static ESD mat sitting cleanly on top of tabletop (Y = 750 to 753 mm)
	var esd_mesh: MeshInstance3D = _make_visual_box(
		"ESDMat",
		Vector3(ESD_MAT_WIDTH_MM, ESD_MAT_THICKNESS_MM, ESD_MAT_DEPTH_MM),
		Vector3(0.0, BENCH_HEIGHT_MM + ESD_MAT_THICKNESS_MM * 0.5, ESD_MAT_Z_OFFSET_MM),
		esd_mat
	)
	var esd_body := StaticBody3D.new()
	esd_body.name = "ESDMatCollider"
	esd_body.collision_layer = 1
	esd_body.collision_mask = 0
	var esd_collider := CollisionShape3D.new()
	esd_collider.name = "Collision"
	var esd_shape := BoxShape3D.new()
	esd_shape.size = Units.mm_v3(ESD_MAT_WIDTH_MM, ESD_MAT_THICKNESS_MM, ESD_MAT_DEPTH_MM)
	esd_collider.shape = esd_shape
	esd_body.add_child(esd_collider)
	esd_mesh.add_child(esd_body)
	bench.add_child(esd_mesh)
	bench.add_child(_build_esd_border())

	# Single-mesh procedural grid overlay on top of the ESD mat (Y = 753.2 mm)
	bench.add_child(build_esd_grid_overlay(DEFAULT_GRID_STEP_MM))

	# Rear riser / tool shelf (1400 x 18 x 180 mm at Y = 1050 mm) + 2 steel uprights
	var upright_height_mm: float = SHELF_HEIGHT_MM - SHELF_THICKNESS_MM - BENCH_HEIGHT_MM
	var upright_y_mm: float = BENCH_HEIGHT_MM + upright_height_mm * 0.5
	var upright_x_mm: float = BENCH_WIDTH_MM * 0.5 - LEG_INSET_MM - UPRIGHT_SIZE_MM * 0.5
	var upright_z_mm: float = -BENCH_DEPTH_MM * 0.5 + UPRIGHT_REAR_INSET_MM + UPRIGHT_SIZE_MM * 0.5
	var upright_size_mm := Vector3(UPRIGHT_SIZE_MM, upright_height_mm, UPRIGHT_SIZE_MM)

	bench.add_child(_make_visual_box(
		"UprightLeft",
		upright_size_mm,
		Vector3(-upright_x_mm, upright_y_mm, upright_z_mm),
		steel_mat
	))
	bench.add_child(_make_visual_box(
		"UprightRight",
		upright_size_mm,
		Vector3(upright_x_mm, upright_y_mm, upright_z_mm),
		steel_mat
	))
	bench.add_child(_make_static_box(
		"ToolShelf",
		Vector3(SHELF_WIDTH_MM, SHELF_THICKNESS_MM, SHELF_DEPTH_MM),
		Vector3(0.0, SHELF_HEIGHT_MM - SHELF_THICKNESS_MM * 0.5, -BENCH_DEPTH_MM * 0.5 + SHELF_DEPTH_MM * 0.5),
		wood_mat
	))

	return bench


## Returns true if (x_mm, z_mm) lies on top of the anti-static ESD mat footprint.
static func is_on_esd_mat(x_mm: float, z_mm: float) -> bool:
	var half_w: float = ESD_MAT_WIDTH_MM * 0.5
	var min_z: float = ESD_MAT_Z_OFFSET_MM - ESD_MAT_DEPTH_MM * 0.5
	var max_z: float = ESD_MAT_Z_OFFSET_MM + ESD_MAT_DEPTH_MM * 0.5
	return absf(x_mm) <= half_w and z_mm >= min_z and z_mm <= max_z


## Returns true if (x_mm, z_mm) lies on top of the workbench tabletop footprint.
static func is_on_workbench(x_mm: float, z_mm: float) -> bool:
	return absf(x_mm) <= BENCH_WIDTH_MM * 0.5 and absf(z_mm) <= BENCH_DEPTH_MM * 0.5


## Returns the resting surface elevation in mm: 753 mm on the ESD mat, 750 mm on tabletop.
static func get_surface_y_mm(x_mm: float, z_mm: float) -> float:
	if is_on_esd_mat(x_mm, z_mm):
		return ESD_MAT_TOP_Y_MM
	return BENCH_HEIGHT_MM


## Clamps a component center (x_mm, z_mm) so its footprint stays within the tabletop bounds
## and sets Y to the exact workbench/ESD mat resting surface elevation in mm.
static func clamp_to_workbench_mm(x_mm: float, z_mm: float, footprint_mm: Vector2) -> Vector3:
	var half_x: float = maxf(BENCH_WIDTH_MM * 0.5 - footprint_mm.x * 0.5 - SURFACE_EDGE_MARGIN_MM, 0.0)
	var half_z: float = maxf(BENCH_DEPTH_MM * 0.5 - footprint_mm.y * 0.5 - SURFACE_EDGE_MARGIN_MM, 0.0)
	var cx: float = clampf(x_mm, -half_x, half_x)
	var cz: float = clampf(z_mm, -half_z, half_z)
	return Vector3(cx, get_surface_y_mm(cx, cz), cz)


## Flat frame whose normals lean into a V, so the lamps shade it like a groove.
static func _build_esd_border() -> MeshInstance3D:
	var inward: Array[Vector3] = [Vector3.BACK, Vector3.LEFT, Vector3.FORWARD, Vector3.RIGHT]
	var slope: float = tan(deg_to_rad(ESD_MAT_BORDER_SLOPE_DEG))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for half: int in 2:
		var inset_mm: float = ESD_MAT_BORDER_INSET_MM + ESD_MAT_BORDER_WIDTH_MM * 0.5 * half
		var outer: PackedVector3Array = _esd_corners(inset_mm)
		var inner: PackedVector3Array = _esd_corners(inset_mm + ESD_MAT_BORDER_WIDTH_MM * 0.5)
		for side: int in 4:
			var next: int = (side + 1) % 4
			var first: int = verts.size()
			verts.append_array([outer[side], outer[next], inner[next], inner[side]])
			var lean: Vector3 = inward[side] * (slope if half == 0 else -slope)
			var normal: Vector3 = (Vector3.UP + lean).normalized()
			normals.append_array([normal, normal, normal, normal])
			indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var border := MeshInstance3D.new()
	border.name = "ESDMatBorder"
	border.mesh = mesh
	border.material_override = _make_material(SurfaceTextures.ESD_COLOR.darkened(0.3), 0.9, 0.0)
	border.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	border.position = Units.mm_v3(0.0, ESD_MAT_BORDER_Y_MM, ESD_MAT_Z_OFFSET_MM)
	return border


## Mat corners moved in by inset_mm, clockwise from above, in Godot units.
static func _esd_corners(inset_mm: float) -> PackedVector3Array:
	var x_mm: float = ESD_MAT_WIDTH_MM * 0.5 - inset_mm
	var z_mm: float = ESD_MAT_DEPTH_MM * 0.5 - inset_mm
	return PackedVector3Array([
		Units.mm_v3(-x_mm, 0.0, -z_mm), Units.mm_v3(x_mm, 0.0, -z_mm),
		Units.mm_v3(x_mm, 0.0, z_mm), Units.mm_v3(-x_mm, 0.0, z_mm),
	])


## Builds a single-mesh procedural grid overlay resting at Y = 753.2 mm on the 900 x 500 mm ESD mat.
## Uses a single QuadMesh + ShaderMaterial aligned to world-space mm coordinates (zero extra nodes).
static func build_esd_grid_overlay(step_mm: float = DEFAULT_GRID_STEP_MM) -> MeshInstance3D:
	var grid_mesh := MeshInstance3D.new()
	grid_mesh.name = "ESDMatGrid"
	grid_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var quad := QuadMesh.new()
	quad.orientation = PlaneMesh.FACE_Y
	quad.size = Units.mm_vec2(Vector2(ESD_MAT_WIDTH_MM, ESD_MAT_DEPTH_MM))
	grid_mesh.mesh = quad
	grid_mesh.position = Units.mm_v3(0.0, ESD_MAT_GRID_Y_MM, ESD_MAT_Z_OFFSET_MM)

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float grid_step_mm = 2.54;
uniform float major_every = 5.0;
uniform float units_to_mm = 10.0;
uniform vec4 minor_color : source_color = vec4(0.75, 0.94, 1.0, 0.135);
uniform vec4 major_color : source_color = vec4(0.86, 0.98, 1.0, 0.255);

varying vec2 v_world_mm;

void vertex() {
	vec4 world_pos = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_world_mm = world_pos.xz * units_to_mm;
}

void fragment() {
	float step_mm = max(grid_step_mm, 0.1);
	vec2 coord = v_world_mm / step_mm;
	vec2 deriv = max(fwidth(coord), vec2(0.0001));
	vec2 grid = abs(fract(coord - 0.5) - 0.5) / deriv;
	float minor_line = 1.0 - min(min(grid.x, grid.y), 1.0);
	float minor_fade = 1.0 - smoothstep(0.18, 0.45, max(deriv.x, deriv.y));
	minor_line *= minor_fade;

	float maj_step = step_mm * max(major_every, 1.0);
	vec2 m_coord = v_world_mm / maj_step;
	vec2 m_deriv = max(fwidth(m_coord), vec2(0.0001));
	vec2 m_grid = abs(fract(m_coord - 0.5) - 0.5) / m_deriv;
	float major_line = 1.0 - min(min(m_grid.x, m_grid.y), 1.0);
	float major_fade = 1.0 - smoothstep(0.25, 0.65, max(m_deriv.x, m_deriv.y));
	major_line *= major_fade;

	float alpha = max(minor_line * minor_color.a, major_line * major_color.a);
	if (alpha < 0.005) {
		discard;
	}
	ALBEDO = mix(minor_color.rgb, major_color.rgb, clamp(major_line, 0.0, 1.0));
	ALPHA = alpha;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("units_to_mm", Units.UNITS_TO_MM)
	grid_mesh.material_override = mat

	update_esd_grid_overlay(grid_mesh, true, step_mm)
	return grid_mesh


## Updates visibility and grid spacing uniform (in mm) of the ESD mat visual grid overlay.
static func update_esd_grid_overlay(
	grid_node: MeshInstance3D,
	enabled: bool,
	step_mm: float
) -> void:
	if grid_node == null:
		return
	grid_node.visible = enabled
	var mat: ShaderMaterial = grid_node.material_override as ShaderMaterial
	if mat != null:
		var clean_step: float = maxf(step_mm, 0.1)
		var major_every: float = 10.0 if is_equal_approx(clean_step, 1.0) else 5.0
		mat.set_shader_parameter("grid_step_mm", clean_step)
		mat.set_shader_parameter("major_every", major_every)


static func _make_material(albedo: Color, roughness_val: float, metallic_val: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness_val
	mat.metallic = metallic_val
	return mat


static func _make_visual_box(
	node_name: String,
	size_mm: Vector3,
	pos_mm: Vector3,
	material: StandardMaterial3D
) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var box := BoxMesh.new()
	box.size = Units.mm_vec(size_mm)
	mesh_instance.mesh = box
	mesh_instance.material_override = material
	mesh_instance.position = Units.mm_vec(pos_mm)
	return mesh_instance


static func _make_static_box(
	node_name: String,
	size_mm: Vector3,
	pos_mm: Vector3,
	material: StandardMaterial3D
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = Units.mm_vec(pos_mm)

	var size_units: Vector3 = Units.mm_vec(size_mm)

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	var box := BoxMesh.new()
	box.size = size_units
	mesh_instance.mesh = box
	mesh_instance.material_override = material
	body.add_child(mesh_instance)

	var collider := CollisionShape3D.new()
	collider.name = "Collision"
	var shape := BoxShape3D.new()
	shape.size = size_units
	collider.shape = shape
	body.add_child(collider)

	return body
