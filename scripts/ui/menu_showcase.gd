class_name MenuShowcase
extends Node3D
## The workshop behind the main menu: the same room, bench and lamps, with the circuit of one project on it, running, and a camera
## that sways slowly in front of it. It is only looked at: there are no panels, no input, no sound and no autosave, and it never
## writes a file.
##
## The camera looks past the menu, so that the circuit is in the free part of the window, see set_free_area().

## Shown until the user has a project of their own with something in it.
const FALLBACK_PROJECT: String = "res://data/examples/10_studio_robo_head_hcsr04.microlab.json"

const FOV_DEG: float = 34.0
const PITCH_DEG: float = -25.0
const YAW_DEG: float = -14.0
## The camera sways this far to both sides.
const SWAY_DEG: float = 20.0
const SWAY_SEC: float = 48.0
const BOB_DEG: float = 2.5
## Room around the circuit in the picture.
const MARGIN: float = 1.06
## Wires rise this high above the parts.
const WIRE_ROOM_MM: float = 22.0
## The lamp above the bench leaves the sides of tall parts dark, so a second warm one shines on them from the left of the camera.
## It is weak enough that nothing it lights glows.
const KEY_LIGHT_FROM_MM := Vector3(-420.0, 420.0, 620.0)
const KEY_LIGHT_COLOR := Color(1.0, 0.86, 0.68)
const KEY_LIGHT_ENERGY: float = 7.0
const KEY_LIGHT_RANGE_MM: float = 2400.0
const KEY_LIGHT_ATTENUATION: float = 0.6
const KEY_LIGHT_SPECULAR: float = 0.25
const MIN_DISTANCE_MM: float = 330.0
const MAX_DISTANCE_MM: float = 1800.0

var _project_path: String = ""
var _time_sec: float = 0.0
var _hero_mm := AABB()
## The part of the window that the circuit is shown in, from 0.0 to 1.0.
var _free_area := Rect2(0.36, 0.0, 0.64, 1.0)

var _registry := ComponentRegistry.new()
var _camera := Camera3D.new()
var _lighting: Node3D
var _key_light := OmniLight3D.new()
var _parts_root := Node3D.new()
var _wires := WireManager.new()
var _interaction := WorkbenchInteraction.new()
var _enclosure := EnclosurePreview.new()
var _studio := EnclosureStudioController.new()
var _graph := CircuitGraph.new()
var _simulator := CircuitSimulator.new()
var _mcu: McuSimulation


func _init() -> void:
	name = "MenuShowcase"
	_mcu = McuSimulation.new(_simulator, _evaluate_mcu_pins)
	_registry.load_from_directory()


func _ready() -> void:
	add_child(RoomBuilder.build())
	var bench: Node3D = WorkbenchBuilder.build()
	add_child(bench)
	_lighting = LightingBuilder.build()
	add_child(_lighting)
	LightingBuilder.apply_mode(_lighting, LightingBuilder.Mode.DESK_LAMP)
	_key_light.name = "KeyLight"
	_key_light.light_color = KEY_LIGHT_COLOR
	_key_light.light_energy = KEY_LIGHT_ENERGY
	_key_light.light_specular = KEY_LIGHT_SPECULAR
	_key_light.omni_range = Units.mm(KEY_LIGHT_RANGE_MM)
	_key_light.omni_attenuation = KEY_LIGHT_ATTENUATION
	_parts_root.name = "PlacedComponents"
	_wires.name = "Wires"
	_interaction.name = "WorkbenchInteraction"
	# Only to place parts and to know them. It hears no mouse and no keys
	_interaction.process_mode = Node.PROCESS_MODE_DISABLED
	_interaction.set_input_enabled(false)
	_interaction.setup(_registry, null, _parts_root)
	_interaction.setup_wiring(_wires)
	_studio.visible = false
	_camera.name = "ShowcaseCamera"
	_camera.fov = FOV_DEG
	_camera.near = Units.mm(CameraRig.CAMERA_NEAR_MM)
	_camera.far = Units.mm(CameraRig.CAMERA_FAR_MM)
	for node: Node in [_parts_root, _wires, _interaction, _enclosure, _studio, _key_light, _camera]:
		add_child(node)
	_camera.make_current()
	get_viewport().size_changed.connect(_place_camera)
	_place_camera()


func _process(delta: float) -> void:
	advance(delta)


## Goes on by one frame. `_process` calls it.
func advance(delta: float) -> void:
	_time_sec += delta
	if _simulator.is_running():
		_mcu.advance(delta, McuSimulation.FRAME_BUDGET_USEC)
	_place_camera()


## Shows the project of the user, or FALLBACK_PROJECT when there is none, when it cannot be read, or when its bench is empty.
func show_project(path: String) -> void:
	var wanted: Dictionary = _load(path)
	if wanted.is_empty():
		path = FALLBACK_PROJECT
		wanted = _load(path)
	if path == _project_path:
		return
	_clear()
	_project_path = path
	BenchLoader.place_circuit(wanted, _interaction, _wires)
	_graph.rebuild(get_parts(), _wires.get_wires())
	_show_enclosure(EnclosureSettings.from_dict(wanted.get("enclosure")), wanted)
	_start_simulation()
	_hero_mm = _measure_hero()
	_key_light.position = Units.mm_vec(_hero_mm.get_center() + KEY_LIGHT_FROM_MM)
	_place_camera()


func get_project_path() -> String:
	return _project_path


func get_parts() -> Array[ComponentInstance]:
	return _interaction.get_placed_components()


func get_wire_count() -> int:
	return _wires.get_wires().size()


func get_camera() -> Camera3D:
	return _camera


func get_enclosure() -> EnclosurePreview:
	return _enclosure


func is_running() -> bool:
	return _simulator.is_running()


## The part of the window, from 0.0 to 1.0, whose middle the circuit is in.
func set_free_area(area: Rect2) -> void:
	_free_area = area
	_place_camera()


## The box around everything that the picture is about, in mm.
func get_hero_bounds_mm() -> AABB:
	return _hero_mm


## {} when the file cannot be shown.
func _load(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var loaded: Dictionary = ProjectSerializer.load_project_file(path, _registry)
	if not loaded["ok"] or (loaded["data"]["components"] as Array).is_empty():
		return {}
	return loaded["data"]


func _clear() -> void:
	_mcu.stop()
	if _simulator.is_running():
		_simulator.stop(get_parts())
	_interaction.clear_workbench()
	_enclosure.clear()


## The same as Workshop.update_enclosure(), without the panels and handles.
func _show_enclosure(settings: EnclosureSettings, pdata: Dictionary) -> void:
	_enclosure.set_color_preset(settings.color_preset)
	_enclosure.set_mode(settings.preview_mode)
	if settings.preview_mode == EnclosurePreview.Mode.OFF:
		return
	var layout: EnclosureLayout = EnclosureLayout.solve(pdata, _registry, settings.params)
	if settings.is_studio_mode():
		_studio.set_document(settings.studio)
		_studio.set_layout(layout if layout.eligible else null)
		_enclosure.set_studio(_studio)
	else:
		_enclosure.set_studio(null)
	var board: ComponentInstance = _interaction.find_placed_component(layout.board_id)
	if board == null:
		return
	_enclosure.show_layout(layout, board.get_position_mm())
	_interaction.set_seat_lifts_mm(BenchLoader.get_seat_lifts_mm(layout if settings.board_seated else null, _interaction))
	_interaction.set_panel_poses(BenchLoader.get_panel_poses(layout, _enclosure), layout.board_id)


## Lamps are lit and displays show something. A circuit with a short stays off.
func _start_simulation() -> void:
	if _graph.has_short_circuit():
		return
	for part: ComponentInstance in get_parts():
		if part.get_buzzer_tone_player() != null:
			part.get_buzzer_tone_player().set_held(true)
	_simulator.start(get_parts(), _wires.get_wires(), _graph)
	_mcu.start(get_parts())


func _evaluate_mcu_pins() -> void:
	if not _simulator.evaluate_mcu_pins():
		_simulator.evaluate(get_parts(), _wires.get_wires(), _graph)


func _measure_hero() -> AABB:
	var bounds := AABB()
	for part: ComponentInstance in get_parts():
		var size_mm: Vector3 = part.component_data.dimensions_mm
		var box := AABB(Units.mm_vec(Vector3(-size_mm.x * 0.5, 0.0, -size_mm.z * 0.5)), Units.mm_vec(size_mm))
		bounds = _merge(bounds, part.global_transform * box)
	if _enclosure.visible:
		for solid: MeshInstance3D in [_enclosure.get_base(), _enclosure.get_lid()]:
			if solid.is_visible_in_tree() and solid.mesh != null:
				bounds = _merge(bounds, solid.global_transform * solid.get_aabb())
	var bounds_mm := AABB(Units.to_mm_v3(bounds.position), Units.to_mm_v3(bounds.size))
	if get_wire_count() > 0:
		bounds_mm.size.y += WIRE_ROOM_MM
	return bounds_mm


static func _merge(bounds: AABB, other: AABB) -> AABB:
	return other if bounds.size == Vector3.ZERO else bounds.merge(other)


func _place_camera() -> void:
	if not is_inside_tree():
		return
	var window: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = window.x / maxf(window.y, 1.0)
	var phase: float = TAU * _time_sec / SWAY_SEC
	var yaw: float = deg_to_rad(YAW_DEG + SWAY_DEG * sin(phase))
	var pitch: float = deg_to_rad(PITCH_DEG + BOB_DEG * sin(phase * 0.5))
	var turned := Basis.from_euler(Vector3(pitch, yaw, 0.0))

	# As far away as the whole circuit needs in the free area, from every side that the camera gets to
	var half_height: float = tan(deg_to_rad(FOV_DEG) * 0.5)
	var radius_mm: float = Vector2(_hero_mm.size.x, _hero_mm.size.z).length() * 0.5
	var for_width_mm: float = radius_mm / (half_height * aspect * _free_area.size.x)
	var half_y_mm: float = _hero_mm.size.y * 0.5 * cos(pitch) + radius_mm * absf(sin(pitch))
	var for_height_mm: float = half_y_mm / (half_height * _free_area.size.y)
	var distance_mm: float = clampf(maxf(for_width_mm, for_height_mm) * MARGIN + radius_mm * 0.5, MIN_DISTANCE_MM, MAX_DISTANCE_MM)

	# Sideways and down by as much as the middle of the free area is away from the middle of the window
	var off: Vector2 = (_free_area.get_center() - Vector2(0.5, 0.5)) * 2.0
	var eye_mm: Vector3 = _hero_mm.get_center() + turned * Vector3(
		-off.x * half_height * aspect * distance_mm, off.y * half_height * distance_mm, distance_mm
	)
	_camera.global_transform = Transform3D(turned, Units.mm_vec(eye_mm))
