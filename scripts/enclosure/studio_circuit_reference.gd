class_name StudioCircuitReference
extends Node3D
## A see-through picture of the circuit from the bench, standing where it will be in the printed box: the perfboard on its
## standoffs, the parts on and beside it, the parts on the lid and the walls, and the outline of every opening. Shapes can be
## built around it at 1:1.
##
## It is a copy made of the same meshes, at the places of the EnclosureLayout. The parts on the bench are only read. It has no
## colliders and casts no shadows.

## Everything is mixed with this color, so that it is not taken for the box.
const TINT := Color(0.36, 0.62, 0.74)
const TINT_SHARE: float = 0.45
const ALPHA: float = 0.42
const CUTOUT_COLOR := Color(0.24, 0.66, 0.76, 0.95)
## Nodes of a part that belong to the mouse and not to its looks.
const SKIPPED: PackedStringArray = ["SelectionOutline", "PinHighlight", "SolderPreview", "IronTip", "CollisionBody", "PinColliders"]

var _parts := Node3D.new()
var _on_lid := Node3D.new()
var _outlines := MeshInstance3D.new()
var _lid_outlines := MeshInstance3D.new()
## Source material -> see-through one.
var _materials: Dictionary = {}


func _init() -> void:
	name = "CircuitReference"
	_parts.name = "Parts"
	_on_lid.name = "LidParts"
	_outlines.name = "CutoutOutlines"
	_lid_outlines.name = "LidCutoutOutlines"
	add_child(_parts)
	add_child(_on_lid)
	add_child(_outlines)
	_on_lid.add_child(_lid_outlines)
	for outlines: MeshInstance3D in [_outlines, _lid_outlines]:
		outlines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		outlines.material_override = EnclosurePreview.make_line_material(CUTOUT_COLOR)


## `placed` are the parts on the bench. Without a layout, or one without a box, there is nothing to show.
func show_circuit(layout: EnclosureLayout, placed: Array[ComponentInstance]) -> void:
	clear()
	if layout == null or not layout.eligible:
		return
	var by_id: Dictionary = {}
	for part: ComponentInstance in placed:
		by_id[part.instance_id] = part
	_add_part(_parts, by_id.get(layout.board_id), Basis.IDENTITY, layout.board_pos_mm)
	for part: Dictionary in layout.parts:
		var turned := Basis(Vector3.UP, deg_to_rad(part["rot_deg"]))
		_add_part(_parts, by_id.get(part["instance_id"]), turned, part["pos_mm"])
	for part: Dictionary in layout.panel_parts:
		_add_part(
			_on_lid if part["face"] == "top" else _parts, by_id.get(part["instance_id"]), part["basis"], part["pos_mm"]
		)
	var lines: PackedVector3Array = []
	var lid_lines: PackedVector3Array = []
	for cutout: Dictionary in layout.cutouts:
		if cutout["face"] == "top":
			lid_lines.append_array(EnclosureGhost.make_opening_outline(cutout))
		else:
			lines.append_array(EnclosureGhost.make_opening_outline(cutout))
	_outlines.mesh = EnclosureGhost.make_mesh(Mesh.PRIMITIVE_LINES, lines)
	_lid_outlines.mesh = EnclosureGhost.make_mesh(Mesh.PRIMITIVE_LINES, lid_lines)


func clear() -> void:
	for parent: Node3D in [_parts, _on_lid]:
		for child: Node in parent.get_children():
			if child != _lid_outlines:
				parent.remove_child(child)
				child.free()
	_outlines.mesh = null
	_lid_outlines.mesh = null
	_materials.clear()


## Parts and openings of the lid go up with it.
func set_lid_lift_mm(lift_mm: float) -> void:
	_on_lid.position = Units.mm_v3(0.0, lift_mm, 0.0)


## The copy of a part, or null.
func get_part(instance_id: String) -> Node3D:
	for parent: Node3D in [_parts, _on_lid]:
		for child: Node in parent.get_children():
			if child.get_meta(&"instance_id", "") == instance_id:
				return child
	return null


func get_part_count() -> int:
	return _parts.get_child_count() + _on_lid.get_child_count() - 1


## Points of all outlines, two for each line, in Godot units and without the lift of the lid.
func get_outline_points() -> PackedVector3Array:
	var points: PackedVector3Array = []
	for outlines: MeshInstance3D in [_outlines, _lid_outlines]:
		if outlines.mesh != null and outlines.mesh.get_surface_count() > 0:
			points.append_array(outlines.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	return points


func _add_part(parent: Node3D, part: ComponentInstance, turned: Basis, pos_mm: Vector3) -> void:
	if part == null:
		return
	var copy := Node3D.new()
	copy.name = part.instance_id
	copy.set_meta(&"instance_id", part.instance_id)
	copy.transform = Transform3D(turned, Units.mm_vec(pos_mm))
	parent.add_child(copy)
	for child: Node in part.get_children():
		# The root of the visuals carries the flip of a board and the drop of a part that was just placed
		if child.name == &"VisualRoot":
			for visual: Node in child.get_children():
				_copy_visuals(visual, Transform3D.IDENTITY, copy)
		else:
			_copy_visuals(child, Transform3D.IDENTITY, copy)


## Copies all visible meshes below a node. `pose` is that of its parent in the part.
func _copy_visuals(source: Node, pose: Transform3D, copy: Node3D) -> void:
	if not source is Node3D or not (source as Node3D).visible or SKIPPED.has(source.name):
		return
	pose *= (source as Node3D).transform
	var visual: GeometryInstance3D = null
	if source is MeshInstance3D and (source as MeshInstance3D).mesh != null:
		var from: MeshInstance3D = source
		var to := MeshInstance3D.new()
		to.mesh = from.mesh
		for i: int in from.mesh.get_surface_count():
			to.set_surface_override_material(i, _get_ghost_material(from.get_active_material(i)))
		visual = to
	elif source is MultiMeshInstance3D and (source as MultiMeshInstance3D).multimesh != null:
		var from: MultiMeshInstance3D = source
		var to := MultiMeshInstance3D.new()
		to.multimesh = from.multimesh
		var material: Material = from.material_override
		if material == null and from.multimesh.mesh != null and from.multimesh.mesh.get_surface_count() > 0:
			material = from.multimesh.mesh.surface_get_material(0)
		to.material_override = _get_ghost_material(material)
		visual = to
	if visual != null:
		visual.transform = pose
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		copy.add_child(visual)
	for child: Node in source.get_children():
		_copy_visuals(child, pose, copy)


func _get_ghost_material(source: Material) -> StandardMaterial3D:
	if not _materials.has(source):
		var color := TINT
		if source is BaseMaterial3D:
			color = (source as BaseMaterial3D).albedo_color.lerp(TINT, TINT_SHARE)
		_materials[source] = EnclosurePreview.make_material(Color(color, ALPHA), true)
	return _materials[source]
