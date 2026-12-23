class_name ComponentFactory
extends RefCounted
## Instantiates ComponentInstance Node3D objects from ComponentData.
## Loads realistic .glb/.gltf models when present on disk (normalized to dimensions_mm via Units),
## and falls back cleanly to a procedural real-scale blockout mesh with pin markers and top label.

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
const LABEL_OFFSET_Y_MM: float = 0.18
const LABEL_PADDING_FACTOR: float = 0.84
const MAX_LABEL_HEIGHT_MM: float = 7.5
const MIN_LABEL_HEIGHT_MM: float = 1.2
## The OLED panel sits just above the display glass on the top (+Y) face.
const OLED_SCREEN_OFFSET_Y_MM: float = 0.32
const DISPLAY_GLASS_OFFSET_Z_FACTOR: float = 0.08

## SG90 case, measured up from the bench. The horn sits on top and reaches up to dimensions_mm.y.
const SERVO_BODY_LENGTH_MM: float = 22.8
const SERVO_BODY_HEIGHT_MM: float = 22.2
const SERVO_TAB_BOTTOM_MM: float = 15.9
const SERVO_TAB_HEIGHT_MM: float = 2.5
const SERVO_TAB_HOLE_X_MM: float = 13.9
## 3-pin header on the left tab, out of reach of the horn.
const SERVO_HEADER_SIZE_MM := Vector3(2.54, 2.5, 7.62)
const SERVO_TAB_HOLE_RADIUS_MM: float = 1.0
const SERVO_BOSS_HEIGHT_MM: float = 4.4
const SERVO_SHAFT_X_MM: float = 5.5
const SERVO_SHAFT_RADIUS_MM: float = 2.4
const SERVO_HORN_HUB_RADIUS_MM: float = 3.4
const SERVO_HORN_HUB_HEIGHT_MM: float = 3.2
const SERVO_HORN_ARM_LENGTH_MM: float = 15.0
const SERVO_HORN_ARM_WIDTH_MM: float = 4.0
const SERVO_HORN_ARM_HEIGHT_MM: float = 1.4
const SERVO_HORN_SCREW_HEIGHT_MM: float = 0.4

## HC-SR04 lying on its back: board, two transducer cans facing up, and a 4-pin header at the front.
const HCSR04_PCB_HEIGHT_MM: float = 1.6
const HCSR04_CAN_RADIUS_MM: float = 8.0
const HCSR04_CAN_X_MM: float = 13.0
const HCSR04_MESH_RADIUS_MM: float = 6.6
const HCSR04_MESH_RISE_MM: float = 0.3
const HCSR04_HEADER_SIZE_MM := Vector3(10.16, 2.5, 2.54)
const HCSR04_HEADER_Z_MM: float = 8.4
const HCSR04_CRYSTAL_SIZE_MM := Vector3(8.0, 3.5, 3.2)
const HCSR04_CRYSTAL_Z_MM: float = -5.5
const HCSR04_HOLE_POS_MM := Vector2(21.0, 8.5)
const HCSR04_HOLE_RADIUS_MM: float = 0.8

const PERFBOARD_PAD_OUTER_RADIUS_MM: float = 0.95
const PERFBOARD_PAD_HOLE_RADIUS_MM: float = 0.5
## Rings and markings float this far off the board face so they never z-fight with it.
const PERFBOARD_FACE_OFFSET_MM: float = 0.05
const PERFBOARD_MOUNT_HOLE_RADIUS_MM: float = 1.6
const PERFBOARD_MOUNT_HOLE_INSET_MM: float = 3.5
const PERFBOARD_LABEL_HEIGHT_MM: float = 2.0
const PERFBOARD_TITLE_HEIGHT_MM: float = 3.0
const PERFBOARD_LABEL_GAP_MM: float = 2.6
const PERFBOARD_RING_SEGMENTS: int = 24
const BREADBOARD_HOLE_SIZE_MM: float = 1.0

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
	var sim_nodes: Dictionary = {}
	var loaded_scene: Node3D = _try_load_glb_scene(data.model_path)
	if loaded_scene != null:
		glb_loaded = true
		var normalized: Node3D = _normalize_model_to_dimensions(
			loaded_scene,
			data.model_size_mm if data.model_size_mm != Vector3.ZERO else data.dimensions_mm,
			data.model_rotation_deg
		)
		visual_root.add_child(normalized)
	else:
		var blockout: Node3D = _build_procedural_blockout(data, sim_nodes)
		visual_root.add_child(blockout)

	var ghost_mat: StandardMaterial3D = null
	var selection_outline: Node3D = null
	var pin_colliders: Dictionary = {}
	var pin_highlight: MeshInstance3D = null

	if as_ghost:
		ghost_mat = _make_ghost_material()
		_apply_ghost_override(visual_root, ghost_mat)
	else:
		if data.get_sim_type() in ["led", "rgb_led"]:
			var led_light: OmniLight3D = _build_led_light(data)
			instance.add_child(led_light)
			sim_nodes["led_light"] = led_light
			sim_nodes["led_base_color"] = data.get_sim_color("color", Color(1.0, 0.16, 0.16))
		elif data.get_sim_type() == "buzzer":
			var tone: PiezoTonePlayer = PiezoTonePlayer.create(
				data.get_sim_float("frequency_hz", 2000.0)
			)
			instance.add_child(tone)
			sim_nodes["buzzer_tone"] = tone
		elif data.get_sim_type() == "oled_ssd1306":
			var screen := OledScreen.new()
			screen.position = Units.mm_v3(
				0.0,
				data.dimensions_mm.y + OLED_SCREEN_OFFSET_Y_MM,
				data.dimensions_mm.z * DISPLAY_GLASS_OFFSET_Z_FACTOR
			)
			instance.add_child(screen)
			sim_nodes["oled_screen"] = screen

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
		pin_highlight
	)
	if not as_ghost:
		instance.setup_simulation_visuals(sim_nodes)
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


static func _build_procedural_blockout(data: ComponentData, sim_nodes: Dictionary = {}) -> Node3D:
	var blockout := Node3D.new()
	blockout.name = "ProceduralBlockout"

	if data.has_perfboard_grid():
		_build_perfboard_geometry(blockout, data)
		return blockout

	var dims_mm: Vector3 = data.dimensions_mm
	var sim_type: String = data.get_sim_type()

	if sim_type == "led" or sim_type == "rgb_led":
		_build_led_geometry(blockout, data, sim_nodes)
	elif sim_type == "potentiometer":
		_build_potentiometer_geometry(blockout, data, sim_nodes)
	elif sim_type == "button":
		_build_button_geometry(blockout, data, sim_nodes)
	elif sim_type == "buzzer":
		_build_buzzer_geometry(blockout, data, sim_nodes)
	elif sim_type == "servo":
		_build_servo_geometry(blockout, data, sim_nodes)
	elif sim_type == "hcsr04":
		_build_hcsr04_geometry(blockout, data)
	else:
		var body_size_units: Vector3 = Units.mm_vec(dims_mm)

		# Main physical envelope box sitting flush on Y = 0
		var body_mesh := MeshInstance3D.new()
		body_mesh.name = "BodyMesh"
		var box := BoxMesh.new()
		box.size = body_size_units
		body_mesh.mesh = box
		body_mesh.position = Units.mm_v3(0.0, dims_mm.y * 0.5, 0.0)

		var body_mat := StandardMaterial3D.new()
		body_mat.albedo_color = data.blockout_color
		body_mat.roughness = 0.68 if data.category == "Breadboards" else 0.48
		body_mat.metallic = 0.0 if data.category == "Breadboards" else 0.08
		body_mesh.material_override = body_mat
		blockout.add_child(body_mesh)

		# Subtle category-specific visual cues strictly inside the footprint
		_add_category_accents(blockout, data, sim_nodes)

	if data.has_breadboard_grid():
		blockout.add_child(_build_breadboard_holes(data))
		return blockout

	# Pin header visual cues
	var pin_markers := Node3D.new()
	pin_markers.name = "PinMarkers"
	blockout.add_child(pin_markers)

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
		marker.position = Units.mm_vec(get_pin_local_anchor_mm(pos_mm, dims_mm))
		pin_markers.add_child(marker)

	# Subtle top silkscreen label (skipped where a dome, cap or knob occupies the top face)
	if not (sim_type in ["led", "rgb_led", "button", "potentiometer", "buzzer", "servo", "hcsr04"]):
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
		blockout.add_child(label)

	return blockout


## Double-sided perfboard: FR4 plate, 4 corner mounting holes, silkscreen on both faces and one
## MultiMeshInstance3D of pad rings per face (constant draw calls however many pads there are).
static func _build_perfboard_geometry(parent: Node3D, data: ComponentData) -> void:
	var dims: Vector3 = data.dimensions_mm

	var plate := MeshInstance3D.new()
	plate.name = "BodyMesh"
	var plate_box := BoxMesh.new()
	plate_box.size = Units.mm_vec(dims)
	plate.mesh = plate_box
	plate.position = Units.mm_v3(0.0, dims.y * 0.5, 0.0)
	var plate_mat := StandardMaterial3D.new()
	plate_mat.albedo_color = data.blockout_color
	plate_mat.roughness = 0.45
	plate.material_override = plate_mat
	parent.add_child(plate)

	var copper_mat := StandardMaterial3D.new()
	copper_mat.albedo_color = Color(0.86, 0.56, 0.30)
	copper_mat.metallic = 0.45
	copper_mat.roughness = 0.35
	var hole_mat := StandardMaterial3D.new()
	hole_mat.albedo_color = Color(0.02, 0.025, 0.02)
	hole_mat.roughness = 1.0

	var ring_mesh: ArrayMesh = _build_pad_ring_mesh(copper_mat, hole_mat)
	parent.add_child(_build_perfboard_pads("PadRingsTop", data, ring_mesh, false))
	parent.add_child(_build_perfboard_pads("PadRingsBottom", data, ring_mesh, true))

	# Mounting holes are drawn as dark plugs that show on both faces
	var hole_cyl := CylinderMesh.new()
	hole_cyl.top_radius = Units.mm(PERFBOARD_MOUNT_HOLE_RADIUS_MM)
	hole_cyl.bottom_radius = Units.mm(PERFBOARD_MOUNT_HOLE_RADIUS_MM)
	hole_cyl.height = Units.mm(dims.y + PERFBOARD_FACE_OFFSET_MM * 2.0)
	hole_cyl.radial_segments = PERFBOARD_RING_SEGMENTS
	var hole_x_mm: float = dims.x * 0.5 - PERFBOARD_MOUNT_HOLE_INSET_MM
	var hole_z_mm: float = dims.z * 0.5 - PERFBOARD_MOUNT_HOLE_INSET_MM
	for i: int in range(4):
		var hole := MeshInstance3D.new()
		hole.name = "MountingHole_%d" % (i + 1)
		hole.mesh = hole_cyl
		hole.material_override = hole_mat
		hole.position = Units.mm_v3(
			hole_x_mm if i % 2 == 1 else -hole_x_mm, dims.y * 0.5, hole_z_mm if i >= 2 else -hole_z_mm
		)
		parent.add_child(hole)

	# Silkscreen: title plus the first and last column letter and row number, readable on each face
	var grid: Dictionary = data.perfboard_grid
	var last_col: int = int(grid["cols"]) - 1
	var last_row: int = int(grid["rows"]) - 1
	var first_mm: Vector2 = data.get_perfboard_first_pad_mm()
	var last_mm: Vector2 = first_mm + Vector2(last_col, last_row) * float(grid["pitch_mm"])
	var letters_z_mm: float = first_mm.y - PERFBOARD_LABEL_GAP_MM
	var numbers_x_mm: float = first_mm.x - PERFBOARD_LABEL_GAP_MM
	var title_z_mm: float = (last_mm.y + dims.z * 0.5) * 0.5
	for bottom: bool in [false, true]:
		var title: String = "SOLDER SIDE" if bottom else data.name
		for spec: Array in [
			[title, 0.0, title_z_mm, PERFBOARD_TITLE_HEIGHT_MM],
			[ComponentData.get_perfboard_pad_id(0, 0).left(1), first_mm.x, letters_z_mm, PERFBOARD_LABEL_HEIGHT_MM],
			[ComponentData.get_perfboard_pad_id(last_col, 0).left(1), last_mm.x, letters_z_mm, PERFBOARD_LABEL_HEIGHT_MM],
			["1", numbers_x_mm, first_mm.y, PERFBOARD_LABEL_HEIGHT_MM],
			[str(last_row + 1), numbers_x_mm, last_mm.y, PERFBOARD_LABEL_HEIGHT_MM],
		]:
			var label := Label3D.new()
			label.name = "SilkscreenBottom" if bottom else "SilkscreenTop"
			label.text = spec[0]
			label.shaded = false
			label.double_sided = false
			label.font_size = 48
			label.outline_size = 0
			label.modulate = Color(0.92, 0.95, 0.92)
			label.pixel_size = Units.mm(spec[3]) / float(label.font_size)
			label.rotation_degrees = Vector3(90.0 if bottom else -90.0, 0.0, 0.0)
			label.position = Units.mm_v3(
				spec[1],
				-PERFBOARD_FACE_OFFSET_MM if bottom else dims.y + PERFBOARD_FACE_OFFSET_MM,
				spec[2]
			)
			parent.add_child(label, true)


static func _build_perfboard_pads(
	node_name: String, data: ComponentData, ring_mesh: Mesh, bottom: bool
) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = ring_mesh
	multimesh.instance_count = data.pins.size()
	var facing: Basis = ComponentInstance.BOARD_FLIP_BASIS if bottom else Basis.IDENTITY
	var y_mm: float = (
		-PERFBOARD_FACE_OFFSET_MM if bottom else data.dimensions_mm.y + PERFBOARD_FACE_OFFSET_MM
	)
	for i: int in range(data.pins.size()):
		var pos_mm: Vector3 = data.pins[i]["pos_mm"] as Vector3
		multimesh.set_instance_transform(
			i, Transform3D(facing, Units.mm_v3(pos_mm.x, y_mm, pos_mm.z))
		)
	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## All holes of a breadboard without a model, as one MultiMesh of dark squares.
static func _build_breadboard_holes(data: ComponentData) -> MultiMeshInstance3D:
	var hole_mat := StandardMaterial3D.new()
	hole_mat.albedo_color = Color(0.10, 0.10, 0.11)
	hole_mat.roughness = 1.0
	var hole_mesh := PlaneMesh.new()
	hole_mesh.size = Units.mm_vec2(Vector2.ONE * BREADBOARD_HOLE_SIZE_MM)
	hole_mesh.material = hole_mat
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = hole_mesh
	multimesh.instance_count = data.pins.size()
	for i: int in range(data.pins.size()):
		var pos_mm: Vector3 = data.pins[i]["pos_mm"] as Vector3
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Units.mm_v3(
			pos_mm.x, data.dimensions_mm.y + PERFBOARD_FACE_OFFSET_MM, pos_mm.z
		)))
	var node := MultiMeshInstance3D.new()
	node.name = "BreadboardHoles"
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## One flat pad facing +Y: surface 0 is the copper ring, surface 1 the dark drill hole.
static func _build_pad_ring_mesh(copper: Material, hole: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for spec: Array in [
		[PERFBOARD_PAD_HOLE_RADIUS_MM, PERFBOARD_PAD_OUTER_RADIUS_MM, copper],
		[0.0, PERFBOARD_PAD_HOLE_RADIUS_MM, hole],
	]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(spec[2])
		st.set_normal(Vector3.UP)
		for i: int in range(PERFBOARD_RING_SEGMENTS):
			var dir_a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / PERFBOARD_RING_SEGMENTS)
			var dir_b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / PERFBOARD_RING_SEGMENTS)
			var inner: float = Units.mm(spec[0])
			var outer: float = Units.mm(spec[1])
			# Clockwise seen from above, which is Godot's front face
			for vertex: Vector3 in [
				dir_a * outer, dir_a * inner, dir_b * outer,
				dir_b * outer, dir_a * inner, dir_b * inner,
			]:
				st.add_vertex(vertex)
		st.commit(mesh)
	return mesh


static func _build_led_geometry(parent: Node3D, data: ComponentData, sim_nodes: Dictionary) -> void:
	var dims: Vector3 = data.dimensions_mm
	var base_col: Color = data.get_sim_color("color", data.blockout_color)

	# Flange collar sitting flush on Y = 0
	var collar_h_mm: float = minf(1.0, dims.y * 0.2)
	var collar_r_mm: float = minf(dims.x, dims.z) * 0.5
	var collar := MeshInstance3D.new()
	collar.name = "BodyMesh"
	var collar_cyl := CylinderMesh.new()
	collar_cyl.top_radius = Units.mm(collar_r_mm)
	collar_cyl.bottom_radius = Units.mm(collar_r_mm)
	collar_cyl.height = Units.mm(collar_h_mm)
	collar_cyl.radial_segments = 24
	collar.mesh = collar_cyl
	collar.position = Units.mm_v3(0.0, collar_h_mm * 0.5, 0.0)

	var collar_mat := StandardMaterial3D.new()
	collar_mat.albedo_color = base_col.darkened(0.55)
	collar_mat.roughness = 0.28
	collar_mat.metallic = 0.05
	collar.material_override = collar_mat
	parent.add_child(collar)

	# Hemispherical-top LED bulb capsule (unique material per instance for live glow)
	var bulb_r_mm: float = minf(dims.x, dims.z) * 0.43
	var bulb_h_mm: float = maxf(dims.y - collar_h_mm, bulb_r_mm * 2.0)
	var bulb := MeshInstance3D.new()
	bulb.name = "LEDBulbMesh"
	var capsule := CapsuleMesh.new()
	capsule.radius = Units.mm(bulb_r_mm)
	capsule.height = Units.mm(bulb_h_mm)
	capsule.radial_segments = 24
	capsule.rings = 8
	bulb.mesh = capsule
	bulb.position = Units.mm_v3(0.0, collar_h_mm + bulb_h_mm * 0.5, 0.0)

	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.albedo_color = base_col.darkened(0.45)
	bulb_mat.roughness = 0.14
	bulb_mat.metallic = 0.0
	bulb_mat.emission_enabled = false
	if data.get_sim_type() == "rgb_led":
		bulb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bulb_mat.albedo_color = ComponentInstance.RGB_LED_OFF_COLOR
	bulb.material_override = bulb_mat
	parent.add_child(bulb)

	sim_nodes["led_bulb_material"] = bulb_mat
	sim_nodes["led_base_color"] = base_col


static func _build_led_light(data: ComponentData) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = "LEDLight"
	light.position = Units.mm_v3(0.0, data.dimensions_mm.y * 0.65, 0.0)
	light.light_color = data.get_sim_color("color", Color(1.0, 0.16, 0.16))
	light.light_energy = ComponentInstance.LED_LIGHT_ENERGY
	light.omni_range = Units.mm(ComponentInstance.LED_LIGHT_RANGE_MM)
	light.omni_attenuation = 0.7
	light.shadow_enabled = false
	light.visible = false
	return light


static func _build_button_geometry(parent: Node3D, data: ComponentData, sim_nodes: Dictionary) -> void:
	var dims: Vector3 = data.dimensions_mm
	var housing_h_mm: float = dims.y * 0.66
	var bezel_h_mm: float = 0.3
	var cap_h_mm: float = maxf(dims.y - housing_h_mm, 1.0)
	var cap_r_mm: float = minf(dims.x, dims.z) * 0.29

	# Base housing resting on Y = 0
	var housing := MeshInstance3D.new()
	housing.name = "BodyMesh"
	var hbox := BoxMesh.new()
	hbox.size = Units.mm_v3(dims.x, housing_h_mm, dims.z)
	housing.mesh = hbox
	housing.position = Units.mm_v3(0.0, housing_h_mm * 0.5, 0.0)

	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = data.blockout_color
	hmat.roughness = 0.52
	hmat.metallic = 0.10
	housing.material_override = hmat
	parent.add_child(housing)

	# Metallic retaining bezel on top of housing
	var bezel := MeshInstance3D.new()
	bezel.name = "ButtonBezel"
	var bbox := BoxMesh.new()
	bbox.size = Units.mm_v3(dims.x * 0.86, bezel_h_mm, dims.z * 0.86)
	bezel.mesh = bbox
	bezel.position = Units.mm_v3(0.0, housing_h_mm + bezel_h_mm * 0.5, 0.0)

	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.74, 0.77, 0.82)
	bmat.metallic = 0.80
	bmat.roughness = 0.26
	bezel.material_override = bmat
	parent.add_child(bezel)

	# Interactive round tactile cap (moves down by BUTTON_PRESS_TRAVEL_MM when latched ON)
	var cap_rest_y_mm: float = dims.y - cap_h_mm * 0.5
	var cap := MeshInstance3D.new()
	cap.name = "ButtonCapMesh"
	var cap_cyl := CylinderMesh.new()
	cap_cyl.top_radius = Units.mm(cap_r_mm)
	cap_cyl.bottom_radius = Units.mm(cap_r_mm)
	cap_cyl.height = Units.mm(cap_h_mm)
	cap_cyl.radial_segments = 20
	cap.mesh = cap_cyl
	cap.position = Units.mm_v3(0.0, cap_rest_y_mm, 0.0)

	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = ComponentInstance.BUTTON_CAP_RELEASED_COLOR
	cap_mat.roughness = 0.42
	cap_mat.metallic = 0.06
	cap.material_override = cap_mat
	parent.add_child(cap)

	sim_nodes["button_cap"] = cap
	sim_nodes["button_cap_material"] = cap_mat
	sim_nodes["button_cap_rest_y_mm"] = cap_rest_y_mm


## Rotary potentiometer: square housing, metal bushing and a knob that turns about Y.
## The knob's pointer faces local -Z at the middle of its travel.
static func _build_potentiometer_geometry(
	parent: Node3D, data: ComponentData, sim_nodes: Dictionary
) -> void:
	var dims: Vector3 = data.dimensions_mm
	var pointer_h_mm: float = 0.4
	var housing_h_mm: float = dims.y * 0.45
	var bushing_h_mm: float = dims.y * 0.10
	var knob_h_mm: float = dims.y - housing_h_mm - bushing_h_mm - pointer_h_mm
	var knob_r_mm: float = minf(dims.x, dims.z) * 0.36

	var housing := MeshInstance3D.new()
	housing.name = "BodyMesh"
	var housing_box := BoxMesh.new()
	housing_box.size = Units.mm_v3(dims.x, housing_h_mm, dims.z)
	housing.mesh = housing_box
	housing.position = Units.mm_v3(0.0, housing_h_mm * 0.5, 0.0)
	var housing_mat := StandardMaterial3D.new()
	housing_mat.albedo_color = data.blockout_color
	housing_mat.roughness = 0.50
	housing_mat.metallic = 0.08
	housing.material_override = housing_mat
	parent.add_child(housing)

	var bushing := MeshInstance3D.new()
	bushing.name = "PotBushing"
	var bushing_cyl := CylinderMesh.new()
	bushing_cyl.top_radius = Units.mm(knob_r_mm * 0.72)
	bushing_cyl.bottom_radius = Units.mm(knob_r_mm * 0.72)
	bushing_cyl.height = Units.mm(bushing_h_mm)
	bushing_cyl.radial_segments = 24
	bushing.mesh = bushing_cyl
	bushing.position = Units.mm_v3(0.0, housing_h_mm + bushing_h_mm * 0.5, 0.0)
	var bushing_mat := StandardMaterial3D.new()
	bushing_mat.albedo_color = Color(0.74, 0.77, 0.82)
	bushing_mat.metallic = 0.80
	bushing_mat.roughness = 0.26
	bushing.material_override = bushing_mat
	parent.add_child(bushing)

	var knob := MeshInstance3D.new()
	knob.name = "PotKnobMesh"
	var knob_cyl := CylinderMesh.new()
	knob_cyl.top_radius = Units.mm(knob_r_mm * 0.90)
	knob_cyl.bottom_radius = Units.mm(knob_r_mm)
	knob_cyl.height = Units.mm(knob_h_mm)
	knob_cyl.radial_segments = 24
	knob.mesh = knob_cyl
	knob.position = Units.mm_v3(0.0, housing_h_mm + bushing_h_mm + knob_h_mm * 0.5, 0.0)
	var knob_mat := StandardMaterial3D.new()
	knob_mat.albedo_color = Color(0.12, 0.13, 0.16)
	knob_mat.roughness = 0.46
	knob.material_override = knob_mat
	parent.add_child(knob)

	var pointer := MeshInstance3D.new()
	pointer.name = "PotKnobPointer"
	var pointer_len_mm: float = knob_r_mm * 0.80
	var pointer_box := BoxMesh.new()
	pointer_box.size = Units.mm_v3(1.0, pointer_h_mm, pointer_len_mm)
	pointer.mesh = pointer_box
	pointer.position = Units.mm_v3(0.0, (knob_h_mm + pointer_h_mm) * 0.5, -pointer_len_mm * 0.5)
	var pointer_mat := StandardMaterial3D.new()
	pointer_mat.albedo_color = Color(0.96, 0.97, 0.98)
	pointer_mat.roughness = 0.40
	pointer.material_override = pointer_mat
	knob.add_child(pointer)

	sim_nodes["pot_knob"] = knob


## Round piezo buzzer: cylinder body, top sound hole, "+" mark on the POS side and a thin ring that
## glows while the buzzer sounds.
static func _build_buzzer_geometry(
	parent: Node3D, data: ComponentData, sim_nodes: Dictionary
) -> void:
	var dims: Vector3 = data.dimensions_mm
	var body_r_mm: float = minf(dims.x, dims.z) * 0.5
	var ring_thickness_mm: float = 0.6
	# The ring is half sunk into the lid, so its crest is the highest point of the part
	var body_h_mm: float = dims.y - ring_thickness_mm * 0.5

	var body := MeshInstance3D.new()
	body.name = "BodyMesh"
	var body_cyl := CylinderMesh.new()
	body_cyl.top_radius = Units.mm(body_r_mm)
	body_cyl.bottom_radius = Units.mm(body_r_mm)
	body_cyl.height = Units.mm(body_h_mm)
	body_cyl.radial_segments = 40
	body.mesh = body_cyl
	body.position = Units.mm_v3(0.0, body_h_mm * 0.5, 0.0)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = data.blockout_color
	body_mat.roughness = 0.42
	body.material_override = body_mat
	parent.add_child(body)

	var ring := MeshInstance3D.new()
	ring.name = "BuzzerRing"
	var torus := TorusMesh.new()
	torus.outer_radius = Units.mm(body_r_mm * 0.62)
	torus.inner_radius = Units.mm(body_r_mm * 0.62 - ring_thickness_mm)
	torus.rings = 40
	torus.ring_segments = 10
	ring.mesh = torus
	ring.position = Units.mm_v3(0.0, body_h_mm, 0.0)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = ComponentInstance.BUZZER_RING_IDLE_COLOR
	ring_mat.roughness = 0.35
	ring.material_override = ring_mat
	parent.add_child(ring)

	var hole := MeshInstance3D.new()
	hole.name = "BuzzerSoundHole"
	var hole_cyl := CylinderMesh.new()
	hole_cyl.top_radius = Units.mm(1.3)
	hole_cyl.bottom_radius = Units.mm(1.3)
	hole_cyl.height = Units.mm(0.1)
	hole_cyl.radial_segments = 24
	hole.mesh = hole_cyl
	hole.position = Units.mm_v3(0.0, body_h_mm, 0.0)
	var hole_mat := StandardMaterial3D.new()
	hole_mat.albedo_color = Color(0.003, 0.003, 0.004)
	hole_mat.roughness = 1.0
	hole.material_override = hole_mat
	parent.add_child(hole)

	var mark_mat := StandardMaterial3D.new()
	mark_mat.albedo_color = Color(0.90, 0.91, 0.93)
	mark_mat.roughness = 0.6
	for size_mm: Vector3 in [Vector3(1.4, 0.1, 0.35), Vector3(0.35, 0.1, 1.4)]:
		var bar := MeshInstance3D.new()
		bar.name = "PolarityMark"
		var bar_box := BoxMesh.new()
		bar_box.size = Units.mm_vec(size_mm)
		bar.mesh = bar_box
		bar.position = Units.mm_v3(-body_r_mm * 0.57, body_h_mm, body_r_mm * 0.57)
		bar.material_override = mark_mat
		parent.add_child(bar)

	sim_nodes["buzzer_ring_material"] = ring_mat


## SG90: case with two mounting tabs, gearbox boss, and a one-armed horn on a pivot at the output
## shaft. The arm turns above everything else on the part, so no angle can reach the case or the mat.
static func _build_servo_geometry(
	parent: Node3D, data: ComponentData, sim_nodes: Dictionary
) -> void:
	var dims: Vector3 = data.dimensions_mm
	var case_mat := StandardMaterial3D.new()
	case_mat.albedo_color = data.blockout_color
	case_mat.roughness = 0.38
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.03, 0.04, 0.06)
	dark_mat.roughness = 0.8
	var horn_mat := StandardMaterial3D.new()
	horn_mat.albedo_color = Color(0.93, 0.94, 0.95)
	horn_mat.roughness = 0.45
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.72, 0.75, 0.79)
	metal_mat.metallic = 0.8
	metal_mat.roughness = 0.3

	_add_box(parent, "BodyMesh", case_mat,
		Vector3(SERVO_BODY_LENGTH_MM, SERVO_BODY_HEIGHT_MM, dims.z),
		Vector3(0.0, SERVO_BODY_HEIGHT_MM * 0.5, 0.0))
	var tab_y_mm: float = SERVO_TAB_BOTTOM_MM + SERVO_TAB_HEIGHT_MM * 0.5
	var tab_length_mm: float = (dims.x - SERVO_BODY_LENGTH_MM) * 0.5
	for side: float in [-1.0, 1.0]:
		_add_box(parent, "ServoTab", case_mat,
			Vector3(tab_length_mm, SERVO_TAB_HEIGHT_MM, dims.z),
			Vector3(side * (dims.x - tab_length_mm) * 0.5, tab_y_mm, 0.0))
	_add_cylinder(parent, "ServoTabHole", dark_mat,
		SERVO_TAB_HOLE_RADIUS_MM, SERVO_TAB_HEIGHT_MM + 0.1,
		Vector3(SERVO_TAB_HOLE_X_MM, tab_y_mm, 0.0))
	_add_box(parent, "ServoHeader", dark_mat, SERVO_HEADER_SIZE_MM, Vector3(
		-SERVO_TAB_HOLE_X_MM,
		SERVO_TAB_BOTTOM_MM + SERVO_TAB_HEIGHT_MM + SERVO_HEADER_SIZE_MM.y * 0.5,
		0.0
	))

	# Gearbox boss: the large gear under the shaft and the small one beside it
	var boss_y_mm: float = SERVO_BODY_HEIGHT_MM + SERVO_BOSS_HEIGHT_MM * 0.5
	var boss_radius_mm: float = SERVO_BODY_LENGTH_MM * 0.5 - SERVO_SHAFT_X_MM
	_add_cylinder(parent, "ServoBoss", case_mat, minf(boss_radius_mm, dims.z * 0.5),
		SERVO_BOSS_HEIGHT_MM, Vector3(SERVO_SHAFT_X_MM, boss_y_mm, 0.0))
	_add_cylinder(parent, "ServoSmallBoss", case_mat, dims.z * 0.22,
		SERVO_BOSS_HEIGHT_MM, Vector3(SERVO_SHAFT_X_MM - dims.z * 0.5, boss_y_mm, 0.0))

	var hub_top_mm: float = dims.y - SERVO_HORN_SCREW_HEIGHT_MM
	var boss_top_mm: float = SERVO_BODY_HEIGHT_MM + SERVO_BOSS_HEIGHT_MM
	# The shaft ends inside the hub, so their faces never share a plane
	var shaft_top_mm: float = hub_top_mm - SERVO_HORN_HUB_HEIGHT_MM * 0.5
	_add_cylinder(parent, "ServoShaft", metal_mat, SERVO_SHAFT_RADIUS_MM,
		shaft_top_mm - boss_top_mm,
		Vector3(SERVO_SHAFT_X_MM, (shaft_top_mm + boss_top_mm) * 0.5, 0.0))

	# Everything below turns about the shaft. At 90 degrees the arm points to the rear.
	var pivot := Node3D.new()
	pivot.name = "ServoHornPivot"
	pivot.position = Units.mm_v3(SERVO_SHAFT_X_MM, hub_top_mm, 0.0)
	parent.add_child(pivot)
	_add_cylinder(pivot, "ServoHornHub", horn_mat, SERVO_HORN_HUB_RADIUS_MM,
		SERVO_HORN_HUB_HEIGHT_MM, Vector3(0.0, -SERVO_HORN_HUB_HEIGHT_MM * 0.5, 0.0))
	var arm_y_mm: float = -SERVO_HORN_ARM_HEIGHT_MM * 0.5
	var tip_radius_mm: float = SERVO_HORN_ARM_WIDTH_MM * 0.5
	var tip_z_mm: float = tip_radius_mm - SERVO_HORN_ARM_LENGTH_MM
	_add_box(pivot, "ServoHornArm", horn_mat,
		Vector3(SERVO_HORN_ARM_WIDTH_MM, SERVO_HORN_ARM_HEIGHT_MM, -tip_z_mm),
		Vector3(0.0, arm_y_mm, tip_z_mm * 0.5))
	_add_cylinder(pivot, "ServoHornTip", horn_mat, tip_radius_mm, SERVO_HORN_ARM_HEIGHT_MM,
		Vector3(0.0, arm_y_mm, tip_z_mm))
	for i: int in range(3):
		_add_cylinder(pivot, "ServoHornHole", dark_mat, 0.5, SERVO_HORN_ARM_HEIGHT_MM + 0.1,
			Vector3(0.0, arm_y_mm, tip_z_mm + 2.5 * float(i)))
	_add_cylinder(pivot, "ServoHornScrew", metal_mat, 1.5, SERVO_HORN_SCREW_HEIGHT_MM,
		Vector3(0.0, SERVO_HORN_SCREW_HEIGHT_MM * 0.5, 0.0))
	sim_nodes["servo_horn_pivot"] = pivot


## HC-SR04: blue board with the two ultrasonic transducers (transmitter left, receiver right), the
## crystal between them and the pin header at the front edge.
static func _build_hcsr04_geometry(parent: Node3D, data: ComponentData) -> void:
	var dims: Vector3 = data.dimensions_mm
	var board_mat := StandardMaterial3D.new()
	board_mat.albedo_color = data.blockout_color
	board_mat.roughness = 0.45
	var can_mat := StandardMaterial3D.new()
	can_mat.albedo_color = Color(0.76, 0.78, 0.81)
	can_mat.metallic = 0.8
	can_mat.roughness = 0.3
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.05, 0.06, 0.07)
	dark_mat.roughness = 0.8

	_add_box(parent, "BodyMesh", board_mat, Vector3(dims.x, HCSR04_PCB_HEIGHT_MM, dims.z),
		Vector3(0.0, HCSR04_PCB_HEIGHT_MM * 0.5, 0.0))
	var can_top_mm: float = dims.y - HCSR04_MESH_RISE_MM
	for spec: Array in [["Transmitter", -HCSR04_CAN_X_MM], ["Receiver", HCSR04_CAN_X_MM]]:
		_add_cylinder(parent, spec[0], can_mat, HCSR04_CAN_RADIUS_MM,
			can_top_mm - HCSR04_PCB_HEIGHT_MM,
			Vector3(spec[1], (can_top_mm + HCSR04_PCB_HEIGHT_MM) * 0.5, 0.0))
		_add_cylinder(parent, spec[0] + "Mesh", dark_mat, HCSR04_MESH_RADIUS_MM, HCSR04_MESH_RISE_MM,
			Vector3(spec[1], can_top_mm + HCSR04_MESH_RISE_MM * 0.5, 0.0))
	_add_box(parent, "Crystal", can_mat, HCSR04_CRYSTAL_SIZE_MM,
		Vector3(0.0, HCSR04_PCB_HEIGHT_MM + HCSR04_CRYSTAL_SIZE_MM.y * 0.5, HCSR04_CRYSTAL_Z_MM))
	_add_box(parent, "SensorHeader", dark_mat, HCSR04_HEADER_SIZE_MM,
		Vector3(0.0, HCSR04_PCB_HEIGHT_MM + HCSR04_HEADER_SIZE_MM.y * 0.5, HCSR04_HEADER_Z_MM))
	for side_x: float in [-1.0, 1.0]:
		for side_z: float in [-1.0, 1.0]:
			_add_cylinder(parent, "MountingHole", dark_mat, HCSR04_HOLE_RADIUS_MM, HCSR04_PCB_HEIGHT_MM + 0.1,
				Vector3(side_x * HCSR04_HOLE_POS_MM.x, HCSR04_PCB_HEIGHT_MM * 0.5, side_z * HCSR04_HOLE_POS_MM.y))


static func _add_box(
	parent: Node3D, node_name: String, material: Material, size_mm: Vector3, center_mm: Vector3
) -> void:
	var box := BoxMesh.new()
	box.size = Units.mm_vec(size_mm)
	_add_mesh(parent, node_name, box, material, center_mm)


## An upright cylinder.
static func _add_cylinder(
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


static func _add_category_accents(
	parent: Node3D, data: ComponentData, sim_nodes: Dictionary = {}
) -> void:
	var dims: Vector3 = data.dimensions_mm
	var sim_type: String = data.get_sim_type()

	if sim_type == "resistor":
		var resistance: float = data.get_sim_float("resistance_ohm", 1000.0)
		var band_colors: Array[Color] = []
		if is_equal_approx(resistance, 220.0):
			band_colors = [Color(0.82, 0.14, 0.14), Color(0.82, 0.14, 0.14), Color(0.45, 0.24, 0.10)]
		else:
			band_colors = [Color(0.45, 0.24, 0.10), Color(0.08, 0.08, 0.08), Color(0.92, 0.48, 0.10)]
		var offsets_mm: Array[float] = [-2.2, -0.4, 1.4]
		for i: int in range(band_colors.size()):
			var band := MeshInstance3D.new()
			band.name = "ResistorBand_%d" % i
			var band_box := BoxMesh.new()
			band_box.size = Units.mm_v3(0.9, dims.y + 0.08, dims.z + 0.08)
			band.mesh = band_box
			band.position = Units.mm_v3(offsets_mm[i], dims.y * 0.5, 0.0)
			var band_mat := StandardMaterial3D.new()
			band_mat.albedo_color = band_colors[i]
			band_mat.roughness = 0.45
			band.material_override = band_mat
			parent.add_child(band)

	if data.id == "power_supply_5v":
		var pwr_led := MeshInstance3D.new()
		pwr_led.name = "PowerIndicatorLED"
		var led_cyl := CylinderMesh.new()
		led_cyl.top_radius = Units.mm(1.5)
		led_cyl.bottom_radius = Units.mm(1.5)
		led_cyl.height = Units.mm(0.8)
		led_cyl.radial_segments = 16
		pwr_led.mesh = led_cyl
		pwr_led.position = Units.mm_v3(dims.x * 0.32, dims.y + 0.4, -dims.z * 0.28)
		var pwr_mat := StandardMaterial3D.new()
		pwr_mat.albedo_color = Color(0.18, 0.28, 0.22)
		pwr_mat.roughness = 0.22
		pwr_led.material_override = pwr_mat
		parent.add_child(pwr_led)
		sim_nodes["power_indicator_material"] = pwr_mat
		return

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
	wire_mat.albedo_color = Color(0.22, 0.80, 1.0, 1.0)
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
	shell_box.size = Vector3(sx, sy, sz)
	shell_node.mesh = shell_box
	shell_node.position = Vector3(0.0, sy * 0.5, 0.0)
	var shell_mat := StandardMaterial3D.new()
	shell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell_mat.albedo_color = Color(0.22, 0.76, 1.0, 0.14)
	shell_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shell_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shell_node.material_override = shell_mat
	shell_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outline_root.add_child(shell_node)

	return outline_root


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
