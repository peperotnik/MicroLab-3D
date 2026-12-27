class_name ComponentFactory
extends RefCounted
## Instantiates ComponentInstance Node3D objects from ComponentData.
## Loads realistic .glb/.gltf models when present on disk (normalized to dimensions_mm via Units),
## and falls back cleanly to a procedural real-scale blockout mesh with pin markers and top label.
## The look of each kind of part is up to its ComponentBehavior; the shared pieces are here.

## 1-based Godot physics layer numbers (strictly separated):
## Layer 1 = room/workbench/ESD mat surfaces (do not modify)
## Layer 2 = placed ComponentInstance collision bodies (do not modify)
## Layer 3 = interactive pin colliders
## Layer 4 = reserved for wires
const SURFACE_COLLISION_LAYER: int = 1
const COMPONENT_COLLISION_LAYER: int = 2
const PIN_COLLISION_LAYER: int = 3
const WIRE_COLLISION_LAYER: int = 4

## Godot collision_layer / collision_mask bitmasks derived from 1-based layer numbers.
const SURFACE_COLLISION_MASK: int = 1 << (SURFACE_COLLISION_LAYER - 1)
const COMPONENT_COLLISION_MASK: int = 1 << (COMPONENT_COLLISION_LAYER - 1)
const PIN_COLLISION_MASK: int = 1 << (PIN_COLLISION_LAYER - 1)
const WIRE_COLLISION_MASK: int = 1 << (WIRE_COLLISION_LAYER - 1)

const PIN_WIDTH_MM: float = 0.75
const PIN_HEIGHT_MM: float = 1.4
const PIN_COLLIDER_RADIUS_MM: float = 1.1
const PIN_HIGHLIGHT_RADIUS_MM: float = 1.35
const OUTLINE_PADDING_MM: float = 1.2
## The shell of a part on the bench ends this far below its surface. On it, the two would flicker.
const OUTLINE_SUNK_MM: float = 0.3
const LABEL_OFFSET_Y_MM: float = 0.18
const LABEL_PADDING_FACTOR: float = 0.84
const MAX_LABEL_HEIGHT_MM: float = 7.5
const MIN_LABEL_HEIGHT_MM: float = 1.2
const OUTLINE_COLOR := Color(0.22, 0.80, 1.0, 1.0)
const SHELL_COLOR := Color(0.22, 0.76, 1.0, 0.14)
const INVALID_OUTLINE_COLOR := Color(1.0, 0.25, 0.25, 1.0)
const INVALID_SHELL_COLOR := Color(1.0, 0.20, 0.20, 0.38)
const DISPLAY_GLASS_OFFSET_Z_FACTOR: float = 0.08
const PERFBOARD_PAD_OUTER_RADIUS_MM: float = PerfboardBehavior.PAD_OUTER_RADIUS_MM
const PERFBOARD_FACE_OFFSET_MM: float = PerfboardBehavior.PAD_OFFSET_MM

const PIN_TYPE_COLORS: Dictionary = {
	"power": Color(0.88, 0.22, 0.22),
	"gnd": Color(0.16, 0.18, 0.22),
	"gpio": Color(0.86, 0.72, 0.24),
	"i2c": Color(0.24, 0.76, 0.96),
	"spi": Color(0.94, 0.56, 0.20),
	"analog": Color(0.32, 0.80, 0.44),
}


static func create_instance(
	data: ComponentData,
	as_ghost: bool = false,
	instance_name: String = ""
) -> ComponentInstance:
	if data == null:
		return null

	var instance := ComponentInstance.new()
	var resolved_name: String = instance_name
	if resolved_name.is_empty():
		resolved_name = "%s_ghost" % data.id if as_ghost else data.id
	instance.name = resolved_name

	var visual_root := Node3D.new()
	visual_root.name = "VisualRoot"
	instance.add_child(visual_root)

	var glb_loaded: bool = false
	var behavior: ComponentBehavior = ComponentBehaviors.create(data)
	var loaded_scene: Node3D = _try_load_glb_scene(data.model_path)
	if loaded_scene != null:
		glb_loaded = true
		var normalized: Node3D = _normalize_model_to_dimensions(
			loaded_scene,
			data.model_size_mm if data.model_size_mm != Vector3.ZERO else data.dimensions_mm,
			data.model_rotation_deg
		)
		if data.is_mountable() and data.get_mount_underside_mm() > 0.0:
			BenchLegs.split_model(normalized, data)
		visual_root.add_child(normalized)
	else:
		visual_root.add_child(_build_procedural_blockout(data, behavior))

	var ghost_mat: StandardMaterial3D = null
	var selection_outline: Node3D = null
	var pin_colliders: Dictionary = {}
	var pin_highlight: MeshInstance3D = null

	if as_ghost:
		ghost_mat = _make_ghost_material()
		_apply_ghost_override(visual_root, ghost_mat)
	else:
		behavior.attach_nodes(instance)

		selection_outline = _build_selection_outline(data.dimensions_mm)
		instance.add_child(selection_outline)

		var collision_body: StaticBody3D = _build_collision_body(data.dimensions_mm, instance)
		instance.add_child(collision_body)

		# Perfboard pads and breadboard holes are picked mathematically (ComponentInstance.pick_grid_pin)
		if not data.has_pin_grid():
			var pin_col_result: Dictionary = _build_pin_colliders(data, instance)
			var pin_col_root: Node3D = pin_col_result.get("root", null) as Node3D
			if pin_col_root != null:
				instance.add_child(pin_col_root)
			pin_colliders = pin_col_result.get("colliders", {}) as Dictionary

		pin_highlight = _build_pin_highlight()
		instance.add_child(pin_highlight)

	instance.setup(
		data,
		resolved_name,
		as_ghost,
		glb_loaded,
		selection_outline,
		ghost_mat,
		pin_colliders,
		pin_highlight,
		behavior
	)
	return instance


static func _try_load_glb_scene(model_path: String) -> Node3D:
	if model_path.is_empty():
		return null

	# Path 1: imported scene via Godot ResourceLoader
	if ResourceLoader.exists(model_path):
		var res: Resource = ResourceLoader.load(model_path)
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			if inst is Node3D:
				return inst as Node3D
			if inst != null:
				inst.free()

	# Path 2: runtime raw .glb/.gltf dropped on disk without editor re-import
	if FileAccess.file_exists(model_path):
		var abs_path: String = ProjectSettings.globalize_path(model_path)
		var gltf_doc := GLTFDocument.new()
		var gltf_state := GLTFState.new()
		var err: Error = gltf_doc.append_from_file(abs_path, gltf_state)
		if err == OK:
			var gen_node: Node = gltf_doc.generate_scene(gltf_state)
			if gen_node is Node3D:
				return gen_node as Node3D
			if gen_node != null:
				gen_node.free()

	return null


## Turns the model if its file is not Y-up, stretches it to the declared size and puts its bottom center
## on the origin.
static func _normalize_model_to_dimensions(
	model_root: Node3D, dims_mm: Vector3, rotation_deg: Vector3 = Vector3.ZERO
) -> Node3D:
	var wrapper := Node3D.new()
	wrapper.name = "GLBModel"
	if rotation_deg != Vector3.ZERO:
		# On its own node, so that the scale below applies to the turned axes
		var turned := Node3D.new()
		turned.name = "TurnedModel"
		var turn := Vector3(deg_to_rad(rotation_deg.x), deg_to_rad(rotation_deg.y), deg_to_rad(rotation_deg.z))
		model_root.transform = Transform3D(Basis.from_euler(turn), Vector3.ZERO) * model_root.transform
		turned.add_child(model_root)
		model_root = turned
	wrapper.add_child(model_root)

	var bounds_info: Dictionary = _compute_hierarchy_aabb(model_root, Transform3D.IDENTITY)
	if not bool(bounds_info.get("valid", false)):
		return wrapper

	var raw_aabb: AABB = bounds_info.get("aabb", AABB()) as AABB
	var target_units: Vector3 = Units.mm_vec(dims_mm)

	var sx: float = target_units.x / raw_aabb.size.x if raw_aabb.size.x > 0.00001 else 1.0
	var sy: float = target_units.y / raw_aabb.size.y if raw_aabb.size.y > 0.00001 else 1.0
	var sz: float = target_units.z / raw_aabb.size.z if raw_aabb.size.z > 0.00001 else 1.0
	model_root.scale = Vector3(sx, sy, sz)

	# Align scaled AABB bottom-center to local (0, 0, 0).
	var center_xz_x: float = (raw_aabb.position.x + raw_aabb.size.x * 0.5) * sx
	var min_y: float = raw_aabb.position.y * sy
	var center_xz_z: float = (raw_aabb.position.z + raw_aabb.size.z * 0.5) * sz
	model_root.position = Vector3(-center_xz_x, -min_y, -center_xz_z)

	return wrapper


static func _compute_hierarchy_aabb(node: Node, parent_xform: Transform3D) -> Dictionary:
	var local_xform: Transform3D = parent_xform
	if node is Node3D:
		local_xform = parent_xform * (node as Node3D).transform

	var has_aabb: bool = false
	var merged := AABB()

	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			var mesh_aabb: AABB = mi.mesh.get_aabb()
			var xformed: AABB = _transform_aabb(mesh_aabb, local_xform)
			merged = xformed
			has_aabb = true

	for child: Node in node.get_children():
		var child_res: Dictionary = _compute_hierarchy_aabb(child, local_xform)
		if bool(child_res.get("valid", false)):
			var child_aabb: AABB = child_res.get("aabb", AABB()) as AABB
			if has_aabb:
				merged = merged.merge(child_aabb)
			else:
				merged = child_aabb
				has_aabb = true

	return { "valid": has_aabb, "aabb": merged }


static func _transform_aabb(aabb: AABB, xform: Transform3D) -> AABB:
	var first := true
	var out := AABB()
	for i: int in range(8):
		var corner: Vector3 = xform * aabb.get_endpoint(i)
		if first:
			out = AABB(corner, Vector3.ZERO)
			first = false
		else:
			out = out.expand(corner)
	return out


static func _build_procedural_blockout(data: ComponentData, behavior: ComponentBehavior) -> Node3D:
	var blockout := Node3D.new()
	blockout.name = "ProceduralBlockout"
	behavior.build_model(blockout)
	behavior.build_pin_visuals(blockout)
	if behavior.has_top_label():
		_add_top_label(blockout, data)
	return blockout


## Main physical envelope box sitting flush on Y = 0.
static func build_box_body(parent: Node3D, data: ComponentData) -> void:
	var body_mesh := MeshInstance3D.new()
	body_mesh.name = "BodyMesh"
	var box := BoxMesh.new()
	box.size = Units.mm_vec(data.dimensions_mm)
	body_mesh.mesh = box
	body_mesh.position = Units.mm_v3(0.0, data.dimensions_mm.y * 0.5, 0.0)

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = data.blockout_color
	body_mat.roughness = 0.68 if data.category == "Breadboards" else 0.48
	body_mat.metallic = 0.0 if data.category == "Breadboards" else 0.08
	body_mesh.material_override = body_mat
	parent.add_child(body_mesh)


## Pin header visual cues.
static func add_pin_markers(parent: Node3D, data: ComponentData) -> void:
	var pin_markers := Node3D.new()
	pin_markers.name = "PinMarkers"
	parent.add_child(pin_markers)

	var pin_box := BoxMesh.new()
	pin_box.size = Units.mm_v3(PIN_WIDTH_MM, PIN_HEIGHT_MM, PIN_WIDTH_MM)

	var type_materials: Dictionary = {}
	for pin: Dictionary in data.pins:
		var pin_id: String = String(pin.get("id", "PIN"))
		var pos_mm: Vector3 = pin.get("pos_mm", Vector3.ZERO) as Vector3
		var pin_type: String = String(pin.get("type", "gpio"))

		if not type_materials.has(pin_type):
			var pmat := StandardMaterial3D.new()
			pmat.albedo_color = PIN_TYPE_COLORS.get(pin_type, Color(0.85, 0.72, 0.25)) as Color
			pmat.metallic = 0.55
			pmat.roughness = 0.32
			type_materials[pin_type] = pmat

		var marker := MeshInstance3D.new()
		marker.name = "Pin_%s" % pin_id
		marker.mesh = pin_box
		marker.material_override = type_materials[pin_type] as StandardMaterial3D
		# Place pin cue cleanly near its declared pos_mm (resting visibly on top/edge of blockout)
		marker.position = Units.mm_vec(get_pin_local_anchor_mm(pos_mm, data.dimensions_mm))
		pin_markers.add_child(marker)


## Subtle top silkscreen label.
static func _add_top_label(parent: Node3D, data: ComponentData) -> void:
	var dims_mm: Vector3 = data.dimensions_mm
	var label := Label3D.new()
	label.name = "ComponentLabel"
	label.text = data.name
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.no_depth_test = false
	label.shaded = false
	label.double_sided = false
	label.font_size = 48
	label.outline_size = 6
	label.outline_modulate = Color(0.05, 0.06, 0.08, 0.92)
	label.modulate = (
		Color(0.14, 0.17, 0.22)
		if data.blockout_color.get_luminance() > 0.55
		else Color(0.92, 0.95, 0.98)
	)
	label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	label.position = Units.mm_v3(0.0, dims_mm.y + LABEL_OFFSET_Y_MM, 0.0)

	# Fit label cleanly inside component's top footprint
	var approx_chars: float = maxf(float(data.name.length()), 4.0)
	var max_w_mm: float = dims_mm.x * LABEL_PADDING_FACTOR
	var max_h_mm: float = clampf(dims_mm.z * 0.38, MIN_LABEL_HEIGHT_MM, MAX_LABEL_HEIGHT_MM)
	var char_fit_h_mm: float = max_w_mm / (approx_chars * 0.62)
	var target_text_h_mm: float = minf(max_h_mm, char_fit_h_mm)
	label.pixel_size = Units.mm(target_text_h_mm) / float(label.font_size)
	parent.add_child(label)


static func add_box(
	parent: Node3D, node_name: String, material: Material, size_mm: Vector3, center_mm: Vector3
) -> void:
	var box := BoxMesh.new()
	box.size = Units.mm_vec(size_mm)
	_add_mesh(parent, node_name, box, material, center_mm)


## An upright cylinder.
static func add_cylinder(
	parent: Node3D, node_name: String, material: Material,
	radius_mm: float, height_mm: float, center_mm: Vector3
) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = Units.mm(radius_mm)
	cylinder.bottom_radius = Units.mm(radius_mm)
	cylinder.height = Units.mm(height_mm)
	cylinder.radial_segments = 32
	_add_mesh(parent, node_name, cylinder, material, center_mm)


static func _add_mesh(
	parent: Node3D, node_name: String, mesh: Mesh, material: Material, center_mm: Vector3
) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = Units.mm_vec(center_mm)
	parent.add_child(instance)


## Subtle category-specific visual cues strictly inside the footprint.
static func add_category_accents(parent: Node3D, data: ComponentData) -> void:
	var dims: Vector3 = data.dimensions_mm
	match data.category:
		"Displays":
			# Glossy black active OLED glass inset on top face
			var screen := MeshInstance3D.new()
			screen.name = "DisplayGlass"
			var sbox := BoxMesh.new()
			sbox.size = Units.mm_v3(dims.x * 0.86, 0.4, dims.z * 0.56)
			screen.mesh = sbox
			screen.position = Units.mm_v3(
				0.0, dims.y + 0.05, dims.z * DISPLAY_GLASS_OFFSET_Z_FACTOR
			)
			var smat := StandardMaterial3D.new()
			smat.albedo_color = Color(0.04, 0.06, 0.09)
			smat.roughness = 0.12
			smat.metallic = 0.15
			screen.material_override = smat
			parent.add_child(screen)
		"Breadboards":
			# Center DIP trough groove + subtle red/blue power rail strips
			var groove := MeshInstance3D.new()
			groove.name = "CenterChannel"
			var gbox := BoxMesh.new()
			gbox.size = Units.mm_v3(dims.x * 0.96, 0.2, 3.0)
			groove.mesh = gbox
			groove.position = Units.mm_v3(0.0, dims.y + 0.04, 0.0)
			var gmat := StandardMaterial3D.new()
			gmat.albedo_color = Color(0.72, 0.71, 0.68)
			gmat.roughness = 0.85
			groove.material_override = gmat
			parent.add_child(groove)

			var red_mat := StandardMaterial3D.new()
			red_mat.albedo_color = Color(0.82, 0.22, 0.22)
			var blue_mat := StandardMaterial3D.new()
			blue_mat.albedo_color = Color(0.18, 0.42, 0.82)
			var stripe_box := BoxMesh.new()
			stripe_box.size = Units.mm_v3(dims.x * 0.90, 0.15, 0.7)

			for spec: Array in [
				["RailStripeTopPos", -dims.z * 0.44, red_mat],
				["RailStripeTopNeg", -dims.z * 0.34, blue_mat],
				["RailStripeBotPos", dims.z * 0.34, red_mat],
				["RailStripeBotNeg", dims.z * 0.44, blue_mat],
			]:
				var stripe := MeshInstance3D.new()
				stripe.name = String(spec[0])
				stripe.mesh = stripe_box
				stripe.material_override = spec[2] as StandardMaterial3D
				stripe.position = Units.mm_v3(0.0, dims.y + 0.05, float(spec[1]))
				parent.add_child(stripe)
		"Boards":
			# Subtle metallic RF shield / MCU package cue on top
			var mcu := MeshInstance3D.new()
			mcu.name = "BoardModuleCue"
			var mbox := BoxMesh.new()
			mbox.size = Units.mm_v3(minf(dims.x * 0.28, 18.0), 0.6, minf(dims.z * 0.56, 14.0))
			mcu.mesh = mbox
			mcu.position = Units.mm_v3(dims.x * 0.16, dims.y + 0.05, 0.0)
			var mmat := StandardMaterial3D.new()
			mmat.albedo_color = Color(0.72, 0.75, 0.79)
			mmat.metallic = 0.78
			mmat.roughness = 0.28
			mcu.material_override = mmat
			parent.add_child(mcu)


static func _make_ghost_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = ComponentInstance.GHOST_COLOR_VALID
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	return mat


static func _apply_ghost_override(node: Node, ghost_mat: StandardMaterial3D) -> void:
	if node is MeshInstance3D or node is MultiMeshInstance3D:
		(node as GeometryInstance3D).material_override = ghost_mat
	elif node is Label3D:
		(node as Label3D).modulate = Color(0.85, 0.96, 1.0, 0.72)

	for child: Node in node.get_children():
		_apply_ghost_override(child, ghost_mat)


static func _build_selection_outline(dims_mm: Vector3) -> Node3D:
	var outline_root := Node3D.new()
	outline_root.name = "SelectionOutline"
	outline_root.visible = false

	var pad: float = OUTLINE_PADDING_MM
	var sx: float = Units.mm(dims_mm.x + pad * 2.0)
	var sy: float = Units.mm(dims_mm.y + pad)
	var sz: float = Units.mm(dims_mm.z + pad * 2.0)
	var hx: float = sx * 0.5
	var hz: float = sz * 0.5
	var y0: float = Units.mm(0.1)
	var y1: float = sy

	# 12 wireframe edges of bounding box
	var c0 := Vector3(-hx, y0, -hz)
	var c1 := Vector3(hx, y0, -hz)
	var c2 := Vector3(hx, y0, hz)
	var c3 := Vector3(-hx, y0, hz)
	var c4 := Vector3(-hx, y1, -hz)
	var c5 := Vector3(hx, y1, -hz)
	var c6 := Vector3(hx, y1, hz)
	var c7 := Vector3(-hx, y1, hz)

	var verts := PackedVector3Array([
		c0, c1, c1, c2, c2, c3, c3, c0,
		c4, c5, c5, c6, c6, c7, c7, c4,
		c0, c4, c1, c5, c2, c6, c3, c7,
	])

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts

	var wire_mesh := ArrayMesh.new()
	wire_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)

	var wire_mat := StandardMaterial3D.new()
	wire_mat.albedo_color = OUTLINE_COLOR
	wire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wire_mat.no_depth_test = false

	var wire_node := MeshInstance3D.new()
	wire_node.name = "SelectionWireframe"
	wire_node.mesh = wire_mesh
	wire_node.material_override = wire_mat
	wire_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outline_root.add_child(wire_node)

	# Subtle translucent highlight shell
	var shell_node := MeshInstance3D.new()
	shell_node.name = "SelectionShell"
	var shell_box := BoxMesh.new()
	var sunk: float = Units.mm(OUTLINE_SUNK_MM)
	shell_box.size = Vector3(sx, sy + sunk, sz)
	shell_node.mesh = shell_box
	shell_node.position = Vector3(0.0, (sy - sunk) * 0.5, 0.0)
	var shell_mat := StandardMaterial3D.new()
	shell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell_mat.albedo_color = SHELL_COLOR
	shell_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shell_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shell_node.material_override = shell_mat
	shell_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outline_root.add_child(shell_node)

	return outline_root


## Lets the outline of a part start `bottom_mm` above its origin instead of at the bench. `pose` is where the part is drawn.
static func fit_selection_outline(outline: Node3D, dims_mm: Vector3, bottom_mm: float, pose: Transform3D) -> void:
	var height_mm: float = dims_mm.y + OUTLINE_PADDING_MM
	outline.transform = pose * Transform3D(
		Basis.from_scale(Vector3(1.0, (height_mm - bottom_mm) / height_mm, 1.0)), Units.mm_v3(0.0, bottom_mm, 0.0)
	)


## Turns the outline of a part red while it is held where it cannot be put down.
static func tint_selection_outline(outline: Node3D, valid: bool) -> void:
	for spec: Array in [
		["SelectionWireframe", OUTLINE_COLOR if valid else INVALID_OUTLINE_COLOR],
		["SelectionShell", SHELL_COLOR if valid else INVALID_SHELL_COLOR],
	]:
		var mesh := outline.get_node(NodePath(spec[0])) as MeshInstance3D
		(mesh.material_override as StandardMaterial3D).albedo_color = spec[1]


static func get_pin_local_anchor_mm(pos_mm: Vector3, dims_mm: Vector3) -> Vector3:
	var anchor_y_mm: float = clampf(pos_mm.y, PIN_HEIGHT_MM * 0.5, dims_mm.y + PIN_HEIGHT_MM * 0.35)
	return Vector3(pos_mm.x, anchor_y_mm, pos_mm.z)


static func _build_collision_body(dims_mm: Vector3, owner_instance: ComponentInstance) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "CollisionBody"
	body.collision_layer = COMPONENT_COLLISION_MASK
	body.collision_mask = 0
	body.position = Units.mm_v3(0.0, dims_mm.y * 0.5, 0.0)
	body.set_meta("component_instance", owner_instance)

	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape"
	var shape := BoxShape3D.new()
	shape.size = Units.mm_vec(dims_mm)
	collider.shape = shape
	body.add_child(collider)

	return body


## Lets the body of a part start `bottom_mm` above its origin instead of at the bench.
static func fit_collision_body(body: StaticBody3D, dims_mm: Vector3, bottom_mm: float) -> void:
	var shape := (body.get_node("CollisionShape") as CollisionShape3D).shape as BoxShape3D
	shape.size = Units.mm_v3(dims_mm.x, dims_mm.y - bottom_mm, dims_mm.z)
	body.position = Units.mm_v3(0.0, (dims_mm.y + bottom_mm) * 0.5, 0.0)


static func _build_pin_colliders(data: ComponentData, owner_instance: ComponentInstance) -> Dictionary:
	var root := Node3D.new()
	root.name = "PinColliders"

	var colliders: Dictionary = {}
	var shared_shape := SphereShape3D.new()
	shared_shape.radius = Units.mm(PIN_COLLIDER_RADIUS_MM)

	for pin: Dictionary in data.pins:
		var pin_id: String = String(pin.get("id", "PIN"))
		var pin_type: String = String(pin.get("type", "gpio"))
		var pos_mm: Vector3 = pin.get("pos_mm", Vector3.ZERO) as Vector3
		var anchor_mm: Vector3 = get_pin_local_anchor_mm(pos_mm, data.dimensions_mm)

		var pin_body := StaticBody3D.new()
		pin_body.name = "PinCollider_%s" % pin_id
		pin_body.collision_layer = 0
		pin_body.set_collision_layer_value(PIN_COLLISION_LAYER, true)
		pin_body.collision_mask = 0
		pin_body.position = Units.mm_vec(anchor_mm)
		pin_body.set_meta("component_instance", owner_instance)
		pin_body.set_meta("pin_id", pin_id)
		pin_body.set_meta("pin_type", pin_type)

		var col_shape := CollisionShape3D.new()
		col_shape.name = "CollisionShape"
		col_shape.shape = shared_shape
		pin_body.add_child(col_shape)

		root.add_child(pin_body)
		colliders[pin_id] = pin_body

	return {
		"root": root,
		"colliders": colliders,
	}


static func _build_pin_highlight() -> MeshInstance3D:
	var highlight := MeshInstance3D.new()
	highlight.name = "PinHighlight"
	highlight.visible = false
	highlight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var sphere := SphereMesh.new()
	sphere.radius = Units.mm(PIN_HIGHLIGHT_RADIUS_MM)
	sphere.height = Units.mm(PIN_HIGHLIGHT_RADIUS_MM * 2.0)
	sphere.radial_segments = 16
	sphere.rings = 8
	highlight.mesh = sphere

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.24, 0.88, 1.0, 0.72)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	highlight.material_override = mat

	return highlight
