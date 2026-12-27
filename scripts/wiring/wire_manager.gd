class_name WireManager
extends Node3D
## Owns all committed WireInstances plus the live in-progress preview wire.
## Validates connections (no self-connection, no duplicate pin pairs) and auto-colors by pin type.

signal wire_added(wire: WireInstance)
signal wire_removed(wire_id: String)
signal wire_color_changed(wire: WireInstance)
signal wire_bends_changed(wire: WireInstance)
signal preview_changed(active: bool)

const PREVIEW_ALPHA: float = 0.75
const PREVIEW_INVALID_COLOR: Color = Color(1.0, 0.25, 0.25)

var _wires: Array[WireInstance] = []
var _wire_counter: int = 0
var _last_error: String = ""

var _preview_mesh: MeshInstance3D
var _preview_material: StandardMaterial3D
var _preview_comp: ComponentInstance = null
var _preview_pin_id: String = ""
var _preview_pin_type: String = ""
var _preview_end_mm: Vector3 = Vector3.ZERO
var _preview_target_error: String = ""
var _preview_snapped: bool = false
## Color for the wires that are drawn by hand, or null for the colors of their pins.
var _default_color: Variant = null


func _process(_delta: float) -> void:
	# Prune wires whose components were freed; cancel previews whose start pin vanished.
	var stale: Array[WireInstance] = []
	for wire: WireInstance in _wires:
		if not is_instance_valid(wire) or not wire.endpoints_valid():
			stale.append(wire)
	for wire: WireInstance in stale:
		remove_wire(wire)
	if is_previewing() and not _comp_alive(_preview_comp):
		cancel_preview()


func get_wires() -> Array[WireInstance]:
	return _wires.duplicate()


func get_wire_count() -> int:
	return _wires.size()


func get_last_error() -> String:
	return _last_error


func find_wire(wire_id: String) -> WireInstance:
	for wire: WireInstance in _wires:
		if is_instance_valid(wire) and wire.wire_data.wire_id == wire_id:
			return wire
	return null


func has_wire_between(
	comp_a: ComponentInstance, pin_a: String, comp_b: ComponentInstance, pin_b: String
) -> bool:
	if comp_a == null or comp_b == null:
		return false
	var key: String = WireData.make_pair_key(comp_a.instance_id, pin_a, comp_b.instance_id, pin_b)
	for wire: WireInstance in _wires:
		if is_instance_valid(wire) and wire.wire_data.get_pair_key() == key:
			return true
	return false


func get_wires_for_pin(comp: ComponentInstance, pin_id: String) -> Array[WireInstance]:
	var result: Array[WireInstance] = []
	if comp == null:
		return result
	for wire: WireInstance in _wires:
		if is_instance_valid(wire) and wire.wire_data.connects_pin(comp.instance_id, pin_id):
			result.append(wire)
	return result


func get_wires_for_component(component_id: String) -> Array[WireInstance]:
	var result: Array[WireInstance] = []
	if component_id.is_empty():
		return result
	for wire: WireInstance in _wires:
		if is_instance_valid(wire) and wire.wire_data != null and wire.wire_data.involves_component(component_id):
			result.append(wire)
	return result


## Immediately rebuilds 3D wire geometry & colliders for every wire attached to component_id.
## Returns the number of wires whose geometry was rebuilt.
func refresh_wires_for_component(component_id: String, force: bool = false) -> int:
	if component_id.is_empty():
		return 0
	var rebuilt: int = 0
	for wire: WireInstance in _wires:
		if (
			is_instance_valid(wire)
			and wire.wire_data != null
			and wire.wire_data.involves_component(component_id)
			and wire.endpoints_valid()
		):
			if wire.refresh_geometry(force):
				rebuilt += 1
	if is_previewing() and _comp_alive(_preview_comp) and _preview_comp.instance_id == component_id:
		update_preview(_preview_end_mm)
	return rebuilt


## Immediately rebuilds 3D wire geometry & colliders for all valid wires.
func refresh_all_wires(force: bool = false) -> int:
	var rebuilt: int = 0
	for wire: WireInstance in _wires:
		if is_instance_valid(wire) and wire.endpoints_valid():
			if wire.refresh_geometry(force):
				rebuilt += 1
	return rebuilt


## Highlights every wire whose ID is in short_wire_ids in bright emissive red,
## and cleanly reverts all other wires back to their normal color/state.
func apply_short_circuit_highlights(short_wire_ids: PackedStringArray) -> void:
	var short_set: Dictionary = {}
	for wid: String in short_wire_ids:
		short_set[wid] = true
	for wire: WireInstance in _wires:
		if is_instance_valid(wire) and wire.wire_data != null:
			wire.set_short_circuit(short_set.has(wire.wire_data.wire_id))


## Returns an empty string when the connection is allowed, otherwise a human-readable reason.
func validate_connection(
	comp_a: ComponentInstance, pin_a: String, comp_b: ComponentInstance, pin_b: String
) -> String:
	if not _comp_alive(comp_a) or not _comp_alive(comp_b):
		return tr("Invalid component")
	if comp_a.is_ghost or comp_b.is_ghost:
		return tr("Invalid component")
	if comp_a.component_data == null or comp_b.component_data == null:
		return tr("Invalid component")
	if comp_a.component_data.get_pin(pin_a).is_empty() or comp_b.component_data.get_pin(pin_b).is_empty():
		return tr("Unknown pin")
	if comp_a == comp_b and pin_a == pin_b:
		return tr("Cannot connect a pin to itself")
	if has_wire_between(comp_a, pin_a, comp_b, pin_b):
		return tr("A wire already connects these two pins")
	return ""


## Creates and commits a wire. Returns null (and sets get_last_error()) if invalid.
## custom_color overrides the pin-type auto color when it is a Color.
func add_wire(
	comp_a: ComponentInstance,
	pin_a: String,
	comp_b: ComponentInstance,
	pin_b: String,
	custom_color: Variant = null,
	explicit_wire_id: String = ""
) -> WireInstance:
	var err: String = validate_connection(comp_a, pin_a, comp_b, pin_b)
	if not err.is_empty():
		_last_error = err
		return null
	if not explicit_wire_id.is_empty() and find_wire(explicit_wire_id) != null:
		_last_error = tr("Wire id already in use")
		return null

	var type_a: String = _pin_type(comp_a, pin_a)
	var type_b: String = _pin_type(comp_b, pin_b)
	var data := WireData.new()
	if explicit_wire_id.is_empty():
		_wire_counter += 1
		data.wire_id = "wire_%d" % _wire_counter
	else:
		# Undo/redo restore: keep the exact wire_id and make sure fresh wires never collide with it.
		data.wire_id = explicit_wire_id
		var sep_idx: int = explicit_wire_id.rfind("_")
		if sep_idx >= 0 and explicit_wire_id.substr(sep_idx + 1).is_valid_int():
			_wire_counter = maxi(_wire_counter, explicit_wire_id.substr(sep_idx + 1).to_int())
	data.component_a_id = comp_a.instance_id
	data.pin_a_id = pin_a
	data.pin_a_type = type_a
	data.component_b_id = comp_b.instance_id
	data.pin_b_id = pin_b
	data.pin_b_type = type_b
	data.radius_mm = WireData.DEFAULT_RADIUS_MM
	data.color = custom_color as Color if custom_color is Color else WireData.auto_color(type_a, type_b)

	var wire := WireInstance.new()
	wire.setup(data, comp_a, comp_b)
	add_child(wire)
	wire.refresh_geometry(true)
	_wires.append(wire)
	_last_error = ""
	wire_added.emit(wire)
	return wire


func remove_wire(wire: WireInstance) -> bool:
	if wire == null:
		return false
	var idx: int = _wires.find(wire)
	if idx < 0:
		return false
	_wires.remove_at(idx)
	var wire_id: String = wire.wire_data.wire_id if wire.wire_data != null else ""
	if is_instance_valid(wire):
		wire.set_process(false)
		wire.queue_free()
	wire_removed.emit(wire_id)
	return true


func remove_wires_for_component(component_id: String) -> int:
	if is_previewing() and _preview_comp != null and (not is_instance_valid(_preview_comp) or _preview_comp.instance_id == component_id):
		cancel_preview()
	var doomed: Array[WireInstance] = []
	var doomed_ids: PackedStringArray = PackedStringArray()
	var kept: Array[WireInstance] = []
	for wire: WireInstance in _wires:
		if is_instance_valid(wire) and wire.wire_data != null and wire.wire_data.involves_component(component_id):
			doomed.append(wire)
			doomed_ids.append(wire.wire_data.wire_id)
		else:
			kept.append(wire)
	if doomed.is_empty():
		return 0
	_wires = kept
	for wire: WireInstance in doomed:
		if is_instance_valid(wire):
			wire.set_process(false)
			wire.queue_free()
	for wire_id: String in doomed_ids:
		wire_removed.emit(wire_id)
	return doomed.size()


func set_wire_color(wire: WireInstance, color: Color) -> void:
	if wire == null or not is_instance_valid(wire):
		return
	wire.set_color(color)
	wire_color_changed.emit(wire)


func set_wire_bends_mm(wire: WireInstance, bends_mm: PackedVector3Array) -> void:
	if wire == null or not is_instance_valid(wire):
		return
	wire.set_bends_mm(bends_mm)
	wire_bends_changed.emit(wire)


## Removes and frees all committed wires and cancels any active preview immediately.
func clear_all_wires() -> void:
	cancel_preview()
	var old_wires: Array[WireInstance] = _wires.duplicate()
	var old_ids: PackedStringArray = PackedStringArray()
	for wire: WireInstance in old_wires:
		if is_instance_valid(wire) and wire.wire_data != null:
			old_ids.append(wire.wire_data.wire_id)
	_wires.clear()
	_wire_counter = 0
	_last_error = ""
	for wire: WireInstance in old_wires:
		if is_instance_valid(wire):
			wire.set_process(false)
			if wire.get_parent() == self:
				remove_child(wire)
			wire.queue_free()
	for wid: String in old_ids:
		wire_removed.emit(wid)


# ---------------------------------------------------------------- preview

func is_previewing() -> bool:
	return _preview_comp != null


func get_preview_component() -> ComponentInstance:
	return _preview_comp if _comp_alive(_preview_comp) else null


func get_preview_pin_id() -> String:
	return _preview_pin_id


func get_preview_mesh_instance() -> MeshInstance3D:
	return _preview_mesh


func get_preview_end_mm() -> Vector3:
	return _preview_end_mm


func is_preview_snapped() -> bool:
	return _preview_snapped


func get_preview_target_error() -> String:
	return _preview_target_error


## null: by the types of the pins.
func set_default_color(color: Variant) -> void:
	_default_color = color
	if is_previewing():
		update_preview(_preview_end_mm)


func get_default_color() -> Variant:
	return _default_color


func get_preview_color() -> Color:
	return _preview_material.albedo_color if _preview_material != null else Color.WHITE


## Starts a live preview wire from Pin A.
func begin_preview(comp: ComponentInstance, pin_id: String) -> bool:
	if not _comp_alive(comp) or comp.is_ghost or comp.component_data == null:
		return false
	if comp.component_data.get_pin(pin_id).is_empty():
		return false
	cancel_preview()
	_preview_comp = comp
	_preview_pin_id = pin_id
	_preview_pin_type = _pin_type(comp, pin_id)

	if _preview_mesh == null:
		_preview_material = StandardMaterial3D.new()
		_preview_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_preview_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_preview_material.roughness = 0.6
		_preview_mesh = MeshInstance3D.new()
		_preview_mesh.name = "WirePreview"
		_preview_mesh.material_override = _preview_material
		_preview_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_preview_mesh)
	_preview_mesh.visible = true
	update_preview(comp.get_pin_collider_world_position_mm(pin_id))
	preview_changed.emit(true)
	return true


## Moves the free end of the preview to end_mm; pass target_comp/target_pin when snapped to a pin.
func update_preview(
	end_mm: Vector3, target_comp: ComponentInstance = null, target_pin: String = ""
) -> void:
	if not is_previewing() or not _comp_alive(_preview_comp):
		return
	_preview_end_mm = end_mm
	_preview_snapped = target_comp != null and not target_pin.is_empty()
	_preview_target_error = ""
	var color: Color = WireData.color_for_pin_type(_preview_pin_type)
	if _preview_snapped:
		_preview_target_error = validate_connection(
			_preview_comp, _preview_pin_id, target_comp, target_pin
		)
		if _preview_target_error.is_empty():
			color = WireData.auto_color(_preview_pin_type, _pin_type(target_comp, target_pin))
		else:
			color = PREVIEW_INVALID_COLOR
	if _default_color is Color and _preview_target_error.is_empty():
		color = _default_color
	color.a = PREVIEW_ALPHA
	_preview_material.albedo_color = color

	var ends: Array[WireInstance.End] = WireInstance.make_ends(
		_preview_comp, _preview_pin_id, target_comp if _preview_snapped else null, target_pin, end_mm
	)
	_preview_mesh.mesh = WireInstance.build_tube_mesh(
		WireInstance.compute_path_between_mm(ends[0], ends[1], PackedVector3Array()),
		WireData.DEFAULT_RADIUS_MM
	)


func cancel_preview() -> void:
	if _preview_comp == null:
		return
	_preview_comp = null
	_preview_pin_id = ""
	_preview_pin_type = ""
	_preview_snapped = false
	_preview_target_error = ""
	if _preview_mesh != null:
		_preview_mesh.visible = false
		_preview_mesh.mesh = null
	preview_changed.emit(false)


## Commits the preview to Pin B. Returns null (preview kept) if the connection is invalid.
func commit_preview(target_comp: ComponentInstance, target_pin: String) -> WireInstance:
	if not is_previewing():
		_last_error = tr("No wire in progress")
		return null
	var wire: WireInstance = add_wire(_preview_comp, _preview_pin_id, target_comp, target_pin, _default_color)
	if wire == null:
		return null
	cancel_preview()
	return wire


static func _comp_alive(comp: ComponentInstance) -> bool:
	return comp != null and is_instance_valid(comp) and not comp.is_queued_for_deletion()


static func _pin_type(comp: ComponentInstance, pin_id: String) -> String:
	if comp == null or comp.component_data == null:
		return "gpio"
	return String(comp.component_data.get_pin(pin_id).get("type", "gpio"))
