class_name BenchLegs
extends RefCounted
## The header strips and legs that a board stands on at the bench ("legs_mm" in its JSON). They are a node of
## their own, because the legs of MountLeads take their place once the board is plugged in: those go into
## the holes, which are not all straight below.

const NODE_NAME: StringName = &"BenchLegs"
const TOLERANCE_MM: float = 0.02

## Model path -> { mesh of the model: [mesh without the legs, mesh of the legs] }.
static var _split: Dictionary = {}


## Draws the legs of a procedural model: a strip under the board and a gold leg at every pin.
static func add(parent: Node3D, data: ComponentData) -> void:
	PartMesh.add_piece(parent, data, NODE_NAME, func(legs: PartMesh) -> void:
		var strip_mm: float = data.mount["standoff_mm"]
		var strip_bottom_mm: float = data.get_mount_underside_mm() - strip_mm
		for pin: Dictionary in data.get_mount_pins():
			var pos_mm: Vector3 = pin["pos_mm"]
			BoardDetails.header_strip(legs, pos_mm.x, 1, pos_mm.z, strip_bottom_mm, strip_mm)
			BoardDetails.pin(legs, PartMaterials.gold(), pos_mm.x, pos_mm.z, 0.0, strip_bottom_mm + 0.2)
	)


## Moves everything that a model file has below the underside of its board into the node of the legs. `model`
## is already scaled to the part.
static func split_model(model: Node3D, data: ComponentData) -> void:
	if not _split.has(data.model_path):
		_split[data.model_path] = {}
	var known: Dictionary = _split[data.model_path]
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var source: Mesh = node.mesh
		if source == null:
			continue
		if not known.has(source):
			known[source] = _split_mesh(source, _get_transform_in(model, node), data.get_mount_underside_mm())
		var meshes: Array = known[source]
		if (meshes[1] as ArrayMesh).get_surface_count() == 0:
			continue
		node.mesh = meshes[0]
		var legs := MeshInstance3D.new()
		legs.name = NODE_NAME
		legs.mesh = meshes[1]
		legs.transform = node.transform
		node.add_sibling(legs)


static func _get_transform_in(root: Node3D, node: Node3D) -> Transform3D:
	var pose := Transform3D.IDENTITY
	var step: Node = node
	while step != root:
		if step is Node3D:
			pose = (step as Node3D).transform * pose
		step = step.get_parent()
	return pose


## [the mesh above `underside_mm`, the mesh below it].
static func _split_mesh(source: Mesh, pose: Transform3D, underside_mm: float) -> Array:
	var above := ArrayMesh.new()
	var below := ArrayMesh.new()
	var limit: float = Units.mm(underside_mm - TOLERANCE_MM)
	for surface: int in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(surface)
		var points: PackedVector3Array = pose * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var indices := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			indices = arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty():
			indices.resize(points.size())
			for i: int in points.size():
				indices[i] = i
		var kept := PackedInt32Array()
		var cut := PackedInt32Array()
		var stands: bool = false
		for i: int in range(0, indices.size(), 3):
			var lowest: float = minf(points[indices[i]].y, minf(points[indices[i + 1]].y, points[indices[i + 2]].y))
			stands = stands or lowest < Units.mm(TOLERANCE_MM)
			var target: PackedInt32Array = cut if lowest < limit else kept
			target.append(indices[i])
			target.append(indices[i + 1])
			target.append(indices[i + 2])
		var material: Material = source.surface_get_material(surface)
		if cut.is_empty():
			_add_surface(above, arrays, material)
		else:
			_add_surface(above, _take(arrays, kept), material)
			# Legs are gold like those of MountLeads, so a board looks the same after it is plugged in
			_add_surface(below, _take(arrays, cut), PartMaterials.gold() if stands else material)
	return [above, below]


static func _add_surface(mesh: ArrayMesh, arrays: Array, material: Material) -> void:
	if (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		return
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)


## The triangles of `indices` with only the vertices that they use.
static func _take(arrays: Array, indices: PackedInt32Array) -> Array:
	var moved: Dictionary = {}
	var order := PackedInt32Array()
	var new_indices := PackedInt32Array()
	for index: int in indices:
		if not moved.has(index):
			moved[index] = order.size()
			order.append(index)
		new_indices.append(moved[index])
	var taken: Array = []
	taken.resize(Mesh.ARRAY_MAX)
	var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for slot: int in Mesh.ARRAY_MAX:
		if slot == Mesh.ARRAY_INDEX or arrays[slot] == null:
			continue
		# Tangents, for example, have four numbers per vertex
		var values: Variant = arrays[slot]
		@warning_ignore("integer_division")
		var width: int = values.size() / count
		var picked: Variant = values.slice(0, 0)
		for index: int in order:
			for i: int in width:
				picked.append(values[index * width + i])
		taken[slot] = picked
	taken[Mesh.ARRAY_INDEX] = new_indices
	return taken
