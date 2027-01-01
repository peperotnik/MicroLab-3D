extends SceneTree
## Enclosure panel mount, on example 09 with its display, button, switch and LED on the lid: parts on every face, faces that
## are dragged, corner styles, the face editor, project files, Undo and Redo, and the .stl files of all of it.
## What the app says is compared with the solids themselves and with files that are read back, so that a mistake in the layout
## cannot hide itself.
## Run: godot --headless --path . --script res://tests/test_enclosure_panel_mount.gd
## Exit code 0 = all passed, 1 = failure.

const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const MENU_SCENE: String = "res://scenes/main/main_menu.tscn"
const GADGET: String = "res://data/examples/09_perfboard_oled_enclosure_gadget.microlab.json"
const ROBOT: String = "res://data/examples/10_studio_robo_head_hcsr04.microlab.json"
## The gadget as it was before panel mounting: no corner style, no walls that move, nothing on the lid.
const OLD_GADGET: String = "res://tests/fixtures/flat_gadget.microlab.json"
const WORK_DIR: String = "user://test_enclosure_panel_mount"
const BOARD: String = "perfboard_50x70"
const C3: String = "esp32_c3_supermini"
const OLED: String = "oled_ssd1306_096"
const BUTTON: String = "button_tactile_6mm"
const SWITCH: String = "switch_toggle"
const LED: String = "led_5mm_red"
const POT: String = "potentiometer_10k"
const SONAR: String = "sensor_hcsr04"
const BUZZER: String = "buzzer_piezo_5v"
const SEVEN: Array = [OLED, BUTTON, SWITCH, LED, POT, SONAR, BUZZER]
const ON_LID: Array = [OLED, BUTTON, SWITCH, LED]
const FACES: Array = ["top", "front", "back", "left", "right"]
const OUT: Dictionary = {
	"top": Vector3.UP, "front": Vector3.BACK, "back": Vector3.FORWARD, "left": Vector3.LEFT, "right": Vector3.RIGHT,
}
## Outer size of the box of example 09.
const GADGET_MM := Vector3(58.8, 42.28, 78.8)
const WALL_MM: float = 2.4
const LIFT_MM: float = 45.0
const PLATE_GAP_MM: float = 10.0
## Room for two large parts on every face.
const ROOMY: Dictionary = {
	"expand_left_mm": 40.0, "expand_right_mm": 40.0, "expand_front_mm": 30.0, "expand_back_mm": 30.0, "expand_top_mm": 60.0,
}
const TARGETS: Array = [StlExporter.Target.BASE, StlExporter.Target.LID, StlExporter.Target.PLATE]
const Tool = WorkbenchInteraction.Tool
const Mode = EnclosurePreview.Mode

var _checks: int = 0
var _failures: int = 0
var _started: bool = false
var _log := Log.new()
var _registry := ComponentRegistry.new()
var _workshop: Node3D
var _hud: WorkshopHUD
var _panel: EnclosurePanel
var _cutouts: EnclosureCutoutSection
var _mount: InspectorPanelMount
var _preview: EnclosurePreview
var _gizmo: EnclosureGizmo
var _inter: WorkbenchInteraction
var _camera: Camera3D


## Collects every warning and error that the engine or the game reports.
class Log:
	extends Logger
	var lines: PackedStringArray = []
	var _mutex := Mutex.new()

	func _log_error(
		_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
		_error_type: int, _script_backtraces: Array[ScriptBacktrace]
	) -> void:
		_mutex.lock()
		lines.append("%s:%d %s %s" % [file, line, code, rationale])
		_mutex.unlock()


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run()
	return false


func _run() -> void:
	OS.add_logger(_log)
	_registry.load_from_directory()
	_clear_work_dir()
	DirAccess.make_dir_recursive_absolute(WORK_DIR)
	_test_part_files()
	_test_corner_styles()
	_test_opening_near_corner()
	_open_workshop()
	await _test_gadget()
	await _test_parts_on_faces()
	await _test_live()
	await _test_resize()
	await _test_panel_drag()
	await _test_debounce()
	await _test_face_editor()
	await _test_history()
	await _test_round_trip()
	await _test_old_projects()
	await _test_export()
	_close_workshop()

	_clear_work_dir()
	await _frames()
	_check_eq("No orphan nodes", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	_check_eq("No warnings or errors", _log.lines, PackedStringArray())
	OS.remove_logger(_log)
	if _failures == 0:
		print("=== Enclosure Panel Mount Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Enclosure Panel Mount Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("  FAIL: ", label)


func _check_eq(label: String, actual: Variant, expected: Variant) -> void:
	_check("%s: %s, expected %s" % [label, actual, expected], actual == expected)


func _check_f(label: String, actual: float, expected: float, tolerance: float = 0.003) -> void:
	_check("%s: %f, expected %f" % [label, actual, expected], absf(actual - expected) <= tolerance)


func _frames(count: int = 3) -> void:
	for i: int in count:
		await process_frame


func _clear_work_dir() -> void:
	if DirAccess.dir_exists_absolute(WORK_DIR):
		for file: String in DirAccess.get_files_at(WORK_DIR):
			DirAccess.remove_absolute(WORK_DIR.path_join(file))
		DirAccess.remove_absolute(WORK_DIR)


func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## The layout of a project file in its own box, with other values where they are given.
func _solve(project: Dictionary, values: Dictionary = {}) -> EnclosureLayout:
	var raw: Dictionary = (project["enclosure"]["params"] as Dictionary).duplicate(true)
	raw.merge(values, true)
	return EnclosureLayout.solve(project, _registry, EnclosureParams.from_dict(raw))


## Counts edges by their exact corners, as a slicer does.
static func _inspect(corners: PackedVector3Array) -> Dictionary:
	var ids: Dictionary = {}
	var parents: PackedInt32Array = []
	var edges: Dictionary = {}
	var flat: int = 0
	var volume: float = 0.0
	var box := AABB(corners[0], Vector3.ZERO)
	for i: int in range(0, corners.size(), 3):
		var face: PackedInt32Array = []
		for j: int in 3:
			var corner: Vector3 = corners[i + j]
			if not ids.has(corner):
				ids[corner] = parents.size()
				parents.append(parents.size())
				box = box.expand(corner)
			face.append(ids[corner])
		flat += int((corners[i + 1] - corners[i]).cross(corners[i + 2] - corners[i]).length() < 0.000002)
		volume += corners[i].dot(corners[i + 1].cross(corners[i + 2])) / 6.0
		for j: int in 3:
			var edge := Vector2i(face[j], face[(j + 1) % 3])
			edges[edge] = int(edges.get(edge, 0)) + 1
			parents[_root(parents, edge.x)] = _root(parents, edge.y)
	var open: int = 0
	var bad: int = 0
	for edge: Vector2i in edges:
		var back: int = edges.get(Vector2i(edge.y, edge.x), 0)
		if back == 0 and edges[edge] == 1:
			open += 1
		elif back != 1 or edges[edge] != 1:
			bad += 1
	var shells: int = 0
	for i: int in parents.size():
		shells += int(_root(parents, i) == i)
	return { "faults": [open, bad, flat], "volume": volume, "shells": shells, "box": box }


static func _root(parents: PackedInt32Array, id: int) -> int:
	while parents[id] != id:
		parents[id] = parents[parents[id]]
		id = parents[id]
	return id


## How often a line from outside of the box, straight through a face, meets its solid. 0: there is a hole.
static func _count_hits(corners_mm: PackedVector3Array, face: String, at_mm: Vector3, thickness_mm: float) -> int:
	var out: Vector3 = OUT[face]
	# Beside the exact middle, where edges of triangles can meet
	var from: Vector3 = at_mm + out + Vector3(0.0137, 0.0091, 0.0113) * (Vector3.ONE - out.abs())
	var to: Vector3 = from - out * (thickness_mm + 2.0)
	var hits: int = 0
	for i: int in range(0, corners_mm.size(), 3):
		hits += int(Geometry3D.segment_intersects_triangle(from, to, corners_mm[i], corners_mm[i + 1], corners_mm[i + 2]) != null)
	return hits


func _open_workshop() -> void:
	root.size = Vector2i(1920, 1080)
	_workshop = (load(WORKSHOP_SCENE) as PackedScene).instantiate()
	root.add_child(_workshop)
	_workshop.call("set_projects_dir", WORK_DIR)
	_hud = _workshop.call("get_hud")
	_panel = _hud.get_enclosure_panel()
	_cutouts = _panel.get_cutout_section()
	_mount = _hud.get_inspector_panel().get_panel_mount_section()
	_preview = _workshop.call("get_enclosure_preview")
	_gizmo = _workshop.call("get_enclosure_gizmo")
	_inter = _workshop.call("get_interaction")
	_camera = (_workshop.call("get_camera_rig") as CameraRig).get_camera()


func _close_workshop() -> void:
	root.remove_child(_workshop)
	_workshop.free()


func _load(path: String) -> void:
	var result: Dictionary = _workshop.call("load_project", path)
	_check("%s loads: %s" % [path.get_file(), result.get("error", "")], result["ok"])
	await _frames(2)


func _set_params(values: Dictionary) -> void:
	var raw: Dictionary = _panel.get_settings().to_dict()
	(raw["params"] as Dictionary).merge(values, true)
	_workshop.call("_restore_enclosure_settings", raw)


func _get_params() -> Dictionary:
	return _panel.get_params().to_dict()


func _set_mode(mode: EnclosurePreview.Mode) -> void:
	_panel.get_mode_selector().select(_panel.get_mode_selector().get_item_index(mode))
	_panel.get_mode_selector().item_selected.emit(_panel.get_mode_selector().selected)


func _set_corner(style: String) -> void:
	var index: int = EnclosureParams.CORNER_STYLES.find(style)
	_panel.get_corner_selector().select(index)
	_panel.get_corner_selector().item_selected.emit(index)


func _choose_face(face: String) -> void:
	for i: int in InspectorPanelMount.PLACES.size():
		if InspectorPanelMount.PLACES[i][0] == face:
			_mount.selector.select(i)
			_mount.selector.item_selected.emit(i)


func _part(component_id: String) -> ComponentInstance:
	for part: ComponentInstance in _inter.get_placed_components():
		if part.component_data.id == component_id:
			return part
	return null


func _get_wires(part: ComponentInstance) -> Array[WireInstance]:
	var wires: Array[WireInstance] = []
	for wire: WireInstance in _inter.get_wire_manager().get_wires():
		if part.instance_id in [wire.wire_data.component_a_id, wire.wire_data.component_b_id]:
			wires.append(wire)
	return wires


func _get_bench(part: ComponentInstance) -> Array:
	return [part.get_position_mm(), part.get_rotation_deg()]


## Perfboard, standoffs and everything on the board, in the world.
func _get_circuit() -> Array:
	var circuit: Array = []
	for part: ComponentInstance in _inter.get_placed_components():
		if not part.is_on_panel():
			circuit.append([part.instance_id, part.get_position_mm(), part.global_position])
	for at_mm: Vector2 in _preview.get_layout().standoffs_mm:
		circuit.append(Units.to_mm_v3(_preview.to_global(Units.mm_v3(at_mm.x, 0.0, at_mm.y))).snappedf(0.01))
	return circuit


## Everything that Undo, Redo and project files have to bring back.
func _get_picture() -> Dictionary:
	var picture: Dictionary = {
		"params": _get_params(), "cutouts": _preview.get_layout().cutouts, "size": _preview.get_layout().outer_size_mm,
		"wires": _inter.get_wire_manager().get_wires().map(func(wire: WireInstance) -> Array:
			return [wire.get_endpoint_a_mm().snappedf(0.01), wire.get_endpoint_b_mm().snappedf(0.01)]),
	}
	for part: ComponentInstance in _inter.get_placed_components():
		picture[part.instance_id] = [_get_bench(part), part.get_panel_mount(), part.is_on_panel(),
			Units.to_mm_v3(part.global_position).snappedf(0.01), part.global_basis.get_euler().snappedf(0.001)]
	return picture


func _check_picture(tag: String, expected: Dictionary) -> void:
	var actual: Dictionary = _get_picture()
	for key: String in expected:
		_check_eq("%s, %s" % [tag, key], actual.get(key), expected[key])


func _look_at(face: String, side_deg: float = 25.0, distance_mm: float = 420.0) -> void:
	var rig: CameraRig = _workshop.call("get_camera_rig")
	rig._target_focus = _preview.global_position + Units.mm_v3(0.0, 25.0, 0.0)
	rig._target_yaw = { "top": 0.0, "front": 0.0, "right": PI * 0.5, "back": PI, "left": PI * -0.5 }[face] + deg_to_rad(side_deg)
	rig._target_pitch = deg_to_rad(-60.0 if face == "top" else -20.0)
	rig._target_distance = Units.mm(distance_mm)
	rig.snap_orbit_to_target()
	await physics_frame
	await physics_frame


func _box_to_screen(box_mm: Vector3) -> Vector2:
	return _camera.unproject_position(_preview.to_global(Units.mm_vec(box_mm)))


func _to_screen(face: String, u_mm: float, v_mm: float) -> Vector2:
	var layout: EnclosureLayout = _preview.get_layout()
	return _box_to_screen(layout.to_outer_surface(face, layout.to_face_point(face, u_mm, v_mm)))


## Where the mouse holds a handle after pulling it out by this much.
func _get_handle_px(face: String, by_mm: float = 0.0) -> Vector2:
	return _box_to_screen(_gizmo.get_handle_place_mm(face) + (OUT[face] as Vector3) * (2.5 + by_mm))


func _move_mouse(at: Vector2, mask: int = 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = Vector2(3.0, 2.0)
	event.button_mask = mask
	root.push_input(event, true)


func _press(at: Vector2, pressed: bool, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = at
	event.global_position = at
	root.push_input(event, true)


func _click(at: Vector2) -> void:
	_press(at, true)
	_press(at, false)


func _push_key(code: Key, with_ctrl: bool = false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.ctrl_pressed = with_ctrl
		event.pressed = pressed
		root.push_input(event, true)


## Drags along the screen in steps, and leaves the button down.
func _drag(from: Vector2, to: Vector2, steps: int = 8) -> void:
	_move_mouse(from)
	_press(from, true)
	for i: int in steps:
		_move_mouse(from.lerp(to, float(i + 1) / steps), MOUSE_BUTTON_MASK_LEFT)
		await process_frame


func _step(seconds: float) -> void:
	for i: int in roundi(seconds / 0.02):
		_workshop.call("step_mcu_simulation", 0.02)


func _count_steps() -> int:
	return _inter.get_history().get_undo_count()


## The drawn solids are exactly those of the values in the panel.
func _check_exact(tag: String) -> void:
	var expected: EnclosureMeshBuilder = EnclosureMeshBuilder.build(_workshop.call("_solve_enclosure"))
	_check(tag + ": nothing waits", not _preview.is_rebuild_pending() and not _preview.is_ghost_visible())
	_check(tag + ": the solids are exact", _preview.get_solid().base_triangles_mm == expected.base_triangles_mm
		and _preview.get_solid().lid_triangles_mm == expected.lid_triangles_mm)


# ---------------------------------------------------------------------------
# Data and solids
# ---------------------------------------------------------------------------
func _test_part_files() -> void:
	for id: String in SEVEN:
		_check(id + " can be fixed to a face", _registry.get_component(id).is_panel_mountable())
	for id: String in [LED, "led_5mm_rgb"]:
		_check_f(id + " fits through its opening", _registry.get_component(id).get_panel_cutout().get("through_mm", 0.0), 5.0)
	for id: String in SEVEN.filter(func(other: String) -> bool: return other != LED):
		_check(id + " stays behind its opening", not _registry.get_component(id).get_panel_cutout().has("through_mm"))
	var raw: Dictionary = _read("res://data/components/led_5mm_red.json")
	_check("The LED is valid", ComponentData.from_dict(raw)["errors"].is_empty())
	for wrong: Variant in [0, -1.0, "5", [5.0], true]:
		raw["enclosure_cutouts"][0]["through_mm"] = wrong
		var errors: Array = Array(ComponentData.from_dict(raw)["errors"])
		_check("through_mm %s is refused: %s" % [wrong, errors], errors.any(func(text: String) -> bool: return text.contains("through_mm")))
	_check_eq("Pins of the C3 that can stand beside a perfboard", _registry.get_component(C3).mount["optional_pins"],
		PackedStringArray(["5V", "GND", "GPIO5_MISO", "GPIO6_MOSI"]))


func _check_solid(tag: String, corners: PackedVector3Array, size_mm: Vector3) -> Dictionary:
	var stats: Dictionary = _inspect(corners)
	_check_eq(tag + " [open, non-manifold, flat]", stats["faults"], [0, 0, 0])
	_check_eq(tag + " is one body", stats["shells"], 1)
	_check("%s volume %.1f mm³" % [tag, stats["volume"]], stats["volume"] > 1000.0)
	_check("%s size %s, expected %s" % [tag, stats["box"].size, size_mm], (stats["box"].size as Vector3).distance_to(size_mm) < 0.003)
	return stats


## Corners at a height, as X and Z.
static func _get_corners_at(corners: PackedVector3Array, y_mm: float) -> PackedVector2Array:
	var found: Dictionary = {}
	for corner: Vector3 in corners:
		if absf(corner.y - y_mm) < 0.0005:
			found[Vector2(corner.x, corner.z)] = true
	return PackedVector2Array(found.keys())


## The circuit of the gadget with its parts on the lid, in boxes of all styles and sizes.
func _test_corner_styles() -> void:
	var project: Dictionary = _read(GADGET)
	for style: String in EnclosureParams.CORNER_STYLES:
		for radius_mm: float in [1.0, 3.5, 6.0, 8.0]:
			for lid_style: String in ["snap_lip", "flat_screw"]:
				var tag: String = "%s R%.1f %s" % [style, radius_mm, lid_style]
				var layout: EnclosureLayout = _solve(project, {
					"corner_style": style, "corner_radius_mm": radius_mm, "lid_style": lid_style, "padding_mm": 5.0, "vent_slots": true,
				})
				var solid: EnclosureMeshBuilder = EnclosureMeshBuilder.build(layout)
				var outer: Vector3 = layout.outer_size_mm
				var params: EnclosureParams = layout.params
				_check_f(tag + " has the radius", layout.corner_r_mm, 0.0 if style == "sharp" else radius_mm)
				_check_solid(tag + " base", solid.base_triangles_mm, Vector3(outer.x, outer.y - params.lid_thickness_mm, outer.z))
				_check_solid(tag + " lid", solid.lid_triangles_mm,
					Vector3(outer.x, params.lid_thickness_mm + (params.lid_lip_height_mm if params.has_lid_lip() else 0.0), outer.z))
				# The outline of the lid: how much of the diagonal a corner takes
				var half := Vector2(outer.x, outer.z) * 0.5
				var farthest: float = 0.0
				for corner: Vector2 in _get_corners_at(solid.lid_triangles_mm, outer.y):
					farthest = maxf(farthest, corner.x + corner.y)
				# The strips touch the arc: one on the diagonal, or 8 with one of their edges on it
				var cut_mm: float = { "sharp": 0.0, "chamfer": radius_mm * (2.0 - sqrt(2.0)), "fillet": radius_mm * (2.0 - sqrt(2.0) / cos(deg_to_rad(5.0))) }[style]
				_check_f(tag + " outline at the corner", half.x + half.y - farthest, cut_mm, 0.03)
				if not params.has_lid_lip():
					continue
				# The lip slides into the walls: nowhere closer than the clearance, corners included
				var lip: PackedVector2Array = _get_corners_at(solid.lid_triangles_mm, outer.y - params.lid_thickness_mm - params.lid_lip_height_mm)
				var inner: Vector2 = half - Vector2.ONE * params.wall_thickness_mm
				var cavity: PackedVector2Array = []
				for corner: Vector2 in _get_corners_at(solid.base_triangles_mm, outer.y - params.lid_thickness_mm):
					if Rect2(-inner, inner * 2.0).grow(0.001).has_point(corner):
						cavity.append(corner)
				var ring: PackedVector2Array = Geometry2D.convex_hull(cavity)
				var gap_mm: float = INF
				for corner: Vector2 in lip:
					_check(tag + " lip is inside of the walls at %s" % corner, Geometry2D.is_point_in_polygon(corner, ring))
					for i: int in ring.size() - 1:
						gap_mm = minf(gap_mm, corner.distance_to(Geometry2D.get_closest_point_to_segment(corner, ring[i], ring[i + 1])))
				_check_f(tag + " clearance of the lip", gap_mm, params.clearance_mm, 0.003)


## Of the two areas between round corners, an opening is cut in the one with room for all of it.
func _test_opening_near_corner() -> void:
	var project: Dictionary = _read(GADGET)
	for clearance_mm: float in [0.4, 0.6, 0.8]:
		var layout: EnclosureLayout = _solve(project, { "clearance_mm": clearance_mm })
		var lid: PackedVector3Array = EnclosureMeshBuilder.build(layout).lid_triangles_mm
		for cutout: Dictionary in layout.cutouts:
			if cutout["face"] != "top" or cutout["shape"] != "circle":
				continue
			var middle := Vector2(cutout["pos_mm"].x, cutout["pos_mm"].z)
			var widest: float = 0.0
			for corner: Vector2 in _get_corners_at(lid, layout.outer_size_mm.y):
				if corner.distance_to(middle) < cutout["diameter_mm"]:
					widest = maxf(widest, corner.distance_to(middle) * 2.0)
			_check_f("Clearance %.1f: %s in the solid" % [clearance_mm, cutout["keys"]], widest, cutout["diameter_mm"], 0.08)


# ---------------------------------------------------------------------------
# Example 09
# ---------------------------------------------------------------------------
func _test_gadget() -> void:
	var file: Dictionary = _read(GADGET)
	for entry: Dictionary in file["components"]:
		_check_eq(entry["instance_id"] + " is on the lid", entry.has("panel_mount"), entry["component_id"] in ON_LID)
		if entry.has("panel_mount"):
			_check_eq("Nothing but its place", entry["panel_mount"].keys(), ["face", "u_mm", "v_mm", "rot_deg"])
			_check_eq("On the bench it lies on the mat", entry["pos_mm"][1], 753.0)
	_check("It has solder", str(file).contains("solder"))
	# As a click on it in the menu opens it
	var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate()
	root.add_child(menu)
	_check("The menu queues it", menu.call("open_project_path", GADGET, false))
	root.remove_child(menu)
	menu.free()
	_close_workshop()
	_open_workshop()
	await _frames(5)
	for way: String in ["menu", "Load"]:
		if way == "Load":
			await _load(OLD_GADGET)
			await _load(GADGET)
		var layout: EnclosureLayout = _preview.get_layout()
		_check("%s: size of the box: %s" % [way, layout.outer_size_mm], layout.outer_size_mm.distance_to(GADGET_MM) < 0.003)
		_check_eq(way + ": no warnings", layout.warnings, [] as Array[Dictionary])
		_check(way + ": closed and seated", _preview.get_mode() == Mode.SOLID and _part(BOARD).get_seat_lift_mm() > 7.0)
		_check_eq(way + ": rounded corners", [layout.params.corner_style, layout.corner_r_mm], ["fillet", 6.0])
		_check_exact(way)
		for id: String in ON_LID:
			_check_on_face("%s: %s" % [way, id], _part(id), "top")
		_check(way + ": the LED ends at the outside",
			absf(_preview.to_box_mm(_part(LED).global_position).y + 19.8 - GADGET_MM.y) < 0.01)
		var c3: ComponentInstance = _part(C3)
		_check(way + ": the board is in its holes", c3.is_mounted() and c3.get_mount_host() == _part(BOARD))
		# Its USB connector is close to the wall, and the wall is open there
		var usb: Vector3 = _preview.to_box_mm(c3.to_global(Units.mm_vec(c3.component_data.enclosure_cutouts[0]["pos_mm"])))
		var recess_mm: float = GADGET_MM.x * 0.5 - WALL_MM - usb.x
		_check("%s: the USB port is %.2f mm behind the wall" % [way, recess_mm], recess_mm > 0.0 and recess_mm <= 6.0)
		_check_eq(way + ": a cable gets to it", _count_hits(_preview.get_solid().base_triangles_mm, "right",
			Vector3(GADGET_MM.x * 0.5, usb.y, usb.z), WALL_MM), 0)
		_check_eq(way + ": the wall beside it is closed", _count_hits(_preview.get_solid().base_triangles_mm, "right",
			Vector3(GADGET_MM.x * 0.5, usb.y, usb.z + 9.0), WALL_MM), 2)


# ---------------------------------------------------------------------------
# Seven parts on five faces
# ---------------------------------------------------------------------------
## Example 09 with a knob, a sonar and a buzzer. The knob decides whether the buzzer sounds, and the sketch prints the distance.
func _make_bench_file() -> String:
	var project: Dictionary = _read(GADGET)
	var x_mm: float = 90.0
	for id: String in [POT, SONAR, BUZZER]:
		project["components"].append({ "instance_id": id, "component_id": id, "pos_mm": [x_mm, 753.0, 40.0], "rot_y_deg": 0.0 })
		x_mm += 50.0
	for wire: Array in [
		[POT, "PIN_1", "GND"], [POT, "PIN_3", "3V3"], [POT, "WIPER", "GPIO1_ADC"], [SONAR, "VCC", "3V3"], [SONAR, "GND", "GND"],
		[SONAR, "TRIG", "GPIO4_SCK"], [SONAR, "ECHO", "GPIO2_ADC"], [BUZZER, "POS", "GPIO10"], [BUZZER, "NEG", "GND"],
	]:
		var entry: Dictionary = (project["wires"][-1] as Dictionary).duplicate(true)
		entry.merge({
			"from_instance_id": wire[0], "from_pin_id": wire[1], "to_instance_id": "esp32_c3_supermini_2", "to_pin_id": wire[2],
		}, true)
		if entry.has("wire_id"):
			entry["wire_id"] = "extra_%d" % project["wires"].size()
		project["wires"].append(entry)
	for entry: Dictionary in project["components"]:
		if entry["component_id"] == C3:
			var code: String = entry["firmware_code"]
			_check("The sketch has a place for more", code.contains("  delay(10);\n"))
			entry["firmware_code"] = code.replace("void setup() {\n", "void setup() {\n  pinMode(10, OUTPUT);\n").replace("  delay(10);\n",
				"  digitalWrite(10, analogRead(1) > 2200);\n  if (now % 200 < 10) Serial.println(\"cm \" + String(hcsr04.readCm(4, 2)));\n  delay(10);\n")
	var path: String = WORK_DIR.path_join("bench.microlab.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(project, "\t"))
	file.close()
	return path


## Whether a part is where its face is, looks out of a hole of the solid, and has its wires with it.
func _check_on_face(tag: String, part: ComponentInstance, face: String, lift_mm: float = 0.0) -> void:
	_check(tag + " is on it", part.is_on_panel() and part.get_panel_mount()["face"] == face)
	var outer: Vector3 = _preview.get_layout().outer_size_mm
	var out: Vector3 = OUT[face]
	var to_box: Transform3D = _preview.global_transform.affine_inverse() * part.global_transform
	var surface_mm: float = (outer.y if face == "top" else absf(out.dot(outer)) * 0.5) - (0.0 if part.component_data.id == LED else WALL_MM)
	var solid: EnclosureMeshBuilder = _preview.get_solid()
	for source: Dictionary in part.component_data.enclosure_cutouts:
		_check(tag + " looks out", (to_box.basis * (OUT[source["face"]] as Vector3)).normalized().distance_to(out) < 0.0001)
		var opening: Vector3 = Units.to_mm_v3(to_box * Units.mm_vec(source["pos_mm"])) - Vector3(0.0, lift_mm, 0.0)
		_check_f(tag + " is flush", out.dot(opening), surface_mm, 0.01)
		var outside: Vector3 = opening - out * out.dot(opening) + out * (outer.y if face == "top" else absf(out.dot(outer)) * 0.5)
		var hits: int = _count_hits(solid.lid_triangles_mm if face == "top" else solid.base_triangles_mm, face, outside, WALL_MM)
		_check_eq(tag + " has a hole before it", hits, 0)
	for wire: WireInstance in _get_wires(part):
		for end: Array in [[wire.wire_data.component_a_id, wire.wire_data.pin_a_id, 0], [wire.wire_data.component_b_id, wire.wire_data.pin_b_id, -1]]:
			if end[0] == part.instance_id:
				_check(tag + ": the wire is at its pin", wire.get_path_mm()[end[2]].distance_to(part.get_pin_collider_world_position_mm(end[1])) < 0.01)


func _test_parts_on_faces() -> void:
	await _load(_make_bench_file())
	_set_params(ROOMY)
	for id: String in SEVEN:
		var part: ComponentInstance = _part(id)
		if part.is_panel_mounted():
			_check(id + " comes off the lid", _inter.detach_from_panel(part))
	for id: String in SEVEN:
		var part: ComponentInstance = _part(id)
		# On a face it takes no room in the box: as large as without the part
		var others: Dictionary = (_workshop.call("_get_enclosure_project") as Dictionary).duplicate(true)
		others["components"] = (others["components"] as Array).filter(func(entry: Dictionary) -> bool: return entry["instance_id"] != part.instance_id)
		var size: Vector3 = EnclosureLayout.solve(others, _registry, _panel.get_params()).outer_size_mm
		var bench: Array = _get_bench(part)
		var pose: Transform3D = part.global_transform
		var paths: Array = _get_wires(part).map(func(wire: WireInstance) -> PackedVector3Array: return wire.get_path_mm())
		_check(id + " has wires", not paths.is_empty())
		for face: String in FACES:
			var tag: String = "%s on %s" % [id, face]
			_inter.select_component(part)
			_choose_face(face)
			_preview.flush_rebuild()
			_check_on_face(tag, part, face)
			_check(tag + ": the wires went along", _get_wires(part)[0].get_path_mm() != paths[0])
			_check_eq(tag + ": the box keeps its size", _preview.get_layout().outer_size_mm, size)
			# Lifting the lid takes along what is on it, and nothing else
			var closed: Vector3 = part.global_position
			_set_mode(Mode.EXPLODED)
			var lift_mm: float = LIFT_MM if face == "top" else 0.0
			_check_f(tag + ": lifted with the lid", Units.to_mm(part.global_position.y - closed.y), lift_mm, 0.01)
			_check_on_face(tag + ", exploded", part, face, lift_mm)
			_set_mode(Mode.SOLID)
			_check_eq(tag + ": and back", part.global_position, closed)
			_inter.select_component(part)
			_mount.detach_button.pressed.emit()
			_check_eq(tag + ": its place on the bench", _get_bench(part), bench)
			_check(tag + ": it is drawn there", part.global_transform == pose and not part.is_on_panel())
			_check_eq(tag + ": its wires are as before", _get_wires(part).map(func(wire: WireInstance) -> PackedVector3Array: return wire.get_path_mm()), paths)


func _get_opening_px(part: ComponentInstance) -> Vector2:
	for cutout: Dictionary in _preview.get_layout().cutouts:
		if cutout["instance_ids"].has(part.instance_id):
			return _box_to_screen(cutout["pos_mm"])
	return Vector2.INF


## All seven at once in a closed box. In five rounds each is on every face.
func _test_live() -> void:
	_workshop.set_process(false)
	var sim: CircuitSimulator = _workshop.call("get_simulator")
	var editor: Node = _hud.get_code_editor_panel()
	for turn: int in FACES.size():
		for i: int in SEVEN.size():
			var face: String = FACES[(i + turn) % FACES.size()]
			var u_mm: float = 0.0 if i in [2, 3, 4] else 24.0 if i >= 5 else -24.0
			_check("%s on %s" % [SEVEN[i], face], _inter.attach_to_panel(_part(SEVEN[i]), face, u_mm, 70.0 if face != "top" else 0.0))
		_preview.flush_rebuild()
		_inter.set_wiper_position(_part(POT), 0.5)
		_inter.set_distance_cm(_part(SONAR), 30.0 + turn)
		_push_key(KEY_P)
		_step(0.5)
		var tag: String = "Round %d" % (turn + 1)
		_check(tag + ": closed and running", _workshop.call("is_simulating") and _preview.get_mode() == Mode.SOLID)
		_check(tag + ": no short, no overcurrent", not sim.has_short_circuit() and not sim.has_overcurrent())
		var led: ComponentInstance = _part(LED)
		var screen: OledScreen = _part(OLED).get_oled_screen()
		_check(tag + ": the LED is lit", led.is_led_lit())
		_check(tag + ": its light stays in the box", led.get_led_light().shadow_enabled and led.get_led_light().shadow_caster_mask == EnclosurePreview.SHADOW_LAYER)
		_check(tag + ": the display shows a picture", screen.is_on() and screen.get_frame().count(255) > 500)
		_check("%s: the sonar measures" % tag, editor.call("get_serial_text").contains("cm %d.00" % (30 + turn)))
		_check(tag + ": the buzzer waits", not _part(BUZZER).is_buzzer_active())
		var faces: Dictionary = {}
		for id: String in [BUTTON, SWITCH, POT]:
			faces[id] = _part(id).get_panel_mount()["face"]
		await _look_at(faces[BUTTON], 0.0)
		var button: ComponentInstance = _part(BUTTON)
		_click(_get_opening_px(button))
		_step(0.1)
		_check("%s: a click on %s presses the button and pauses" % [tag, faces[BUTTON]], button.is_button_pressed() and not led.is_led_lit())
		_click(_get_opening_px(button))
		_step(0.1)
		_click(_get_opening_px(button))
		_step(0.1)
		_check(tag + ": another one goes on", led.is_led_lit())
		_click(_get_opening_px(button))
		_step(0.1)
		await _look_at(faces[SWITCH], 0.0)
		var toggle: ToggleSwitchBehavior = _part(SWITCH).get_behavior()
		_click(_get_opening_px(_part(SWITCH)))
		_step(0.1)
		_check("%s: a click on %s turns the switch and the LED off" % [tag, faces[SWITCH]], not toggle.is_on and not led.is_led_lit())
		_click(_get_opening_px(_part(SWITCH)))
		_step(0.1)
		_check(tag + ": and on", toggle.is_on and led.is_led_lit())
		await _look_at(faces[POT], 0.0)
		_click(_get_opening_px(_part(POT)))
		_step(0.1)
		_check("%s: a click on %s turns the knob, to %.2f" % [tag, faces[POT], _part(POT).get_wiper_position()], _part(POT).get_wiper_position() > 0.55)
		_check(tag + ": and the buzzer sounds", _part(BUZZER).is_buzzer_active())
		_check(tag + ": the sketch has no errors", not editor.call("get_serial_text").contains("[ERROR]"))
		_push_key(KEY_P)
		_check(tag + ": it stops", not _workshop.call("is_simulating") and not led.is_led_lit() and not _part(BUZZER).is_buzzer_active())
	_workshop.set_process(true)


# ---------------------------------------------------------------------------
# Handles and dragging
# ---------------------------------------------------------------------------
func _test_resize() -> void:
	await _load(GADGET)
	_inter.set_tool(Tool.SELECT)
	_inter.deselect_component()
	_check("Handles in Select", _gizmo.visible)
	var colliders: int = _workshop.find_children("*", "CollisionObject3D", true, false).size()
	for face: String in FACES:
		await _look_at(face)
		var before: Dictionary = _get_params()
		var circuit: Array = _get_circuit()
		var size: Vector3 = _preview.get_layout().outer_size_mm
		var key: String = "expand_%s_mm" % face
		var steps: int = _count_steps()
		# Found by a ray, not by a collider
		var at: Vector2 = _get_handle_px(face)
		var eye: Vector3 = _camera.project_ray_origin(at)
		var way: Vector3 = _camera.project_ray_normal(at)
		_check_eq(face + ": the ray finds the handle", _gizmo.pick_ray(eye, way).get("face", ""), face)
		var query := PhysicsRayQueryParameters3D.create(eye, _preview.to_global(Units.mm_vec(_gizmo.get_handle_place_mm(face) + (OUT[face] as Vector3) * 2.5)), 0b1111)
		query.collide_with_areas = true
		_check(face + ": physics finds nothing there", _camera.get_world_3d().direct_space_state.intersect_ray(query).is_empty())
		await _drag(at, _get_handle_px(face, 14.0))
		_check(face + " is held", _inter.get_mode() == WorkbenchInteraction.Mode.RESIZING and _count_steps() == steps)
		for node: Node in [_gizmo, _preview]:
			_check(node.name + " has no colliders", node.find_children("*", "CollisionObject3D", true, false).is_empty() and node.find_children("*", "CollisionShape3D", true, false).is_empty())
		_check_eq("None were added anywhere", _workshop.find_children("*", "CollisionObject3D", true, false).size(), colliders)
		_press(at, false)
		var by_mm: float = float(_get_params().get(key, 0.0)) - float(before.get(key, 0.0))
		_check("%s went out by %.1f mm" % [face, by_mm], absf(by_mm - 14.0) <= 1.0)
		_check("%s: the box grew only there" % face, _preview.get_layout().outer_size_mm.is_equal_approx(size + (OUT[face] as Vector3).abs() * by_mm))
		var rest: Dictionary = _get_params()
		rest.erase(key)
		before.erase(key)
		_check_eq(face + ": no other value", rest, before)
		_check_eq(face + ": board and standoffs stay", _get_circuit(), circuit)
		_check_eq(face + ": one step for Undo", _count_steps(), steps + 1)
		_check_exact(face)
		for id: String in ON_LID:
			_check_on_face("%s dragged, %s" % [face, id], _part(id), "top")
		# In as far as it goes: up to the parts
		await _drag(_get_handle_px(face), _get_handle_px(face, -110.0), 12)
		_press(at, false)
		var layout: EnclosureLayout = _preview.get_layout()
		var value_mm: float = _get_params().get(key, 0.0)
		_check("%s stops at %.1f mm, the least is %.2f" % [face, value_mm, layout.least_expand_mm[face]],
			value_mm >= layout.least_expand_mm[face] - 0.003 and value_mm <= layout.least_expand_mm[face] + 0.51)
		_check_eq(face + ": still nothing but the box moved", _get_circuit(), circuit)
		# Esc takes a drag back
		var state: Dictionary = _get_params()
		steps = _count_steps()
		await _drag(_get_handle_px(face), _get_handle_px(face, 12.0))
		_check(face + ": dragged", _get_params() != state)
		_push_key(KEY_ESCAPE)
		_check(face + ": Esc brings it back", _get_params() == state and _count_steps() == steps and not _gizmo.is_dragging() and not _hud.is_pause_open())
		_check_exact(face + " after Esc")
		_press(at, false)
	# Only in Select, and not while it runs
	await _look_at("front")
	var before: Dictionary = _get_params()
	for guard: String in ["Wire", "Solder", "Meter", "Simulate"]:
		var at: Vector2 = _get_handle_px("front")
		var to: Vector2 = _get_handle_px("front", 10.0)
		match guard:
			"Wire":
				_push_key(KEY_2)
			"Solder":
				_push_key(KEY_3)
			"Meter":
				_push_key(KEY_M)
			"Simulate":
				_push_key(KEY_P)
		_check(guard + " has no handles", not _gizmo.visible and _inter.raycast_handle_ray(_camera.project_ray_origin(at), _camera.project_ray_normal(at)).is_empty())
		await _drag(at, to, 3)
		_press(to, false)
		_check(guard + " drags no face", _get_params() == before and not _gizmo.is_dragging())
		_workshop.call("set_simulation_running", false)
		_inter.set_multimeter_active(false)
		_inter.cancel_active_operation()
		_push_key(KEY_1)
		await _look_at("front")
		_check("Back after " + guard, _gizmo.visible)


func _test_panel_drag() -> void:
	for face: String in FACES:
		await _load(GADGET)
		_set_params(ROOMY)
		_inter.set_tool(Tool.SELECT)
		var part: ComponentInstance = _part(BUTTON)
		_check("On " + face, _inter.attach_to_panel(part, face, 20.0, 70.0 if face != "top" else 5.0))
		_preview.flush_rebuild()
		_inter.deselect_component()
		await _look_at(face)
		var before: Dictionary = part.get_panel_mount()
		var bench: Array = _get_bench(part)
		var size: Vector3 = _preview.get_layout().outer_size_mm
		var steps: int = _count_steps()
		await _drag(_get_opening_px(part), _to_screen(face, before["u_mm"] - 30.0, before["v_mm"] - 12.0))
		var held: Dictionary = part.get_panel_mount()
		_check(face + ": it follows the mouse", _inter.get_mode() == WorkbenchInteraction.Mode.PANEL_MOVING and held["u_mm"] < before["u_mm"] - 20.0)
		_push_key(KEY_R)
		_check_eq(face + ": R turns it while it is held", part.get_panel_mount()["rot_deg"], posmod(before["rot_deg"] + 90, 360))
		_check_eq(face + ": not recorded yet", _count_steps(), steps)
		_press(Vector2(960, 540), false)
		var after: Dictionary = part.get_panel_mount()
		_check("%s: it went by %.1f / %.1f" % [face, after["u_mm"] - before["u_mm"], after["v_mm"] - before["v_mm"]],
			absf(after["u_mm"] - before["u_mm"] + 30.0) < 2.0 and absf(after["v_mm"] - before["v_mm"] + 12.0) < 2.0)
		_check_eq(face + ": one step for Undo", _count_steps(), steps + 1)
		_check_exact(face + " part")
		_check_on_face(face + ", dragged", part, face)
		_check_eq(face + ": the bench and the box are as before", [_get_bench(part), _preview.get_layout().outer_size_mm], [bench, size])
		# R alone, all the way around
		_inter.select_component(part)
		var pose: Basis = part.global_basis.orthonormalized()
		for i: int in 4:
			_push_key(KEY_R)
			_preview.flush_rebuild()
			_check(face + ": a quarter turn around the face", part.global_basis.orthonormalized().is_equal_approx(Basis(OUT[face], PI * 0.5 * (i + 1)) * pose))
			_check_on_face("%s at %d°" % [face, part.get_panel_mount()["rot_deg"]], part, face)
		_check_eq(face + ": around once", part.get_panel_mount(), after)
		# Esc
		steps = _count_steps()
		await _drag(_get_opening_px(part), _to_screen(face, 25.0, before["v_mm"]))
		_push_key(KEY_R)
		_push_key(KEY_ESCAPE)
		_check(face + ": Esc brings it back", part.get_panel_mount() == after and _count_steps() == steps)
		_press(Vector2(960, 540), false)
		_check_on_face(face + " after Esc", part, face)


func _test_debounce() -> void:
	await _load(GADGET)
	await _look_at("right")
	var from: Vector2 = _get_handle_px("right")
	var to: Vector2 = _get_handle_px("right", 20.0)
	var builds: int = _preview.get_build_count()
	_press(from, true)
	for i: int in 30:
		_move_mouse(from.lerp(to, (i + 1) / 30.0), MOUSE_BUTTON_MASK_LEFT)
	_check_eq("30 steps of the mouse build nothing", _preview.get_build_count(), builds)
	_check("A light picture is shown", _preview.is_rebuild_pending() and _preview.is_ghost_visible())
	await create_timer(0.16).timeout
	await _frames()
	_check_eq("One build after a rest", _preview.get_build_count(), builds + 1)
	_check_exact("After a rest")
	var rested: PackedVector3Array = _preview.get_solid().base_triangles_mm
	_move_mouse(from, MOUSE_BUTTON_MASK_LEFT)
	_move_mouse(to, MOUSE_BUTTON_MASK_LEFT)
	_press(to, false)
	_check("Letting go builds the same at once", _preview.get_solid().base_triangles_mm == rested)
	_check_exact("Let go")
	_panel.set_open(true)
	for i: int in 6:
		_panel.get_spinbox("padding_mm").value = 3.0 + i * 0.5
		_workshop.call("update_enclosure", EnclosurePreview.Update.SOON)
	_check("A value that is scrubbed waits", _preview.is_rebuild_pending())
	_check("flush_rebuild() builds it at once", _preview.flush_rebuild())
	_check_exact("Flushed")
	_check("And has nothing left to do", not _preview.flush_rebuild())


# ---------------------------------------------------------------------------
# Controls
# ---------------------------------------------------------------------------
func _click_stamp(shape: String) -> void:
	var button: Button = _cutouts.get_stamp_button(shape)
	button.button_pressed = not button.button_pressed
	button.pressed.emit()


func _count_shapes() -> int:
	return _panel.get_params().manual_cutouts.size()


func _test_face_editor() -> void:
	await _load(GADGET)
	_panel.set_open(true)
	await _frames()
	var spin: SpinBox = _panel.get_spinbox("corner_radius_mm")
	_check("The corners of the file", _panel.get_corner_selector().selected == EnclosureParams.CORNER_STYLES.find("fillet") and spin.value == 6.0 and spin.is_visible_in_tree())
	for style: String in ["sharp", "chamfer", "fillet"]:
		_set_corner(style)
		await _frames()
		_check_eq(style + " is applied", [_preview.get_layout().params.corner_style, spin.is_visible_in_tree()], [style, style != "sharp"])
		_check_exact(style)
	spin.value = 4.5
	await _frames()
	_check_f("The radius is applied", _preview.get_layout().corner_r_mm, 4.5)
	# Mount to Face
	_inter.select_component(_part(C3))
	_check("A board has no such section", not _mount.section.is_visible_in_tree())
	_inter.select_component(_part(OLED))
	_check("The display has, and is on the lid", _mount.section.is_visible_in_tree() and _mount.get_face() == "top")
	# Stamps
	_set_params(ROOMY)
	_inter.deselect_component()
	for shape: String in EnclosureCutouts.SHAPES:
		_click_stamp(shape)
		_check(shape + ": stamping", _inter.is_stamping())
		_cutouts.get_size_spinboxes()[0].value = 9.0 if shape != "vent_grid" else 12.0
		_cutouts.get_size_spinboxes()[1].value = 6.0
		for face: String in FACES:
			var tag: String = "%s on %s" % [shape, face]
			var i: int = EnclosureCutouts.SHAPES.find(shape)
			await _look_at(face)
			var at := Vector2(-38.0 + 15.0 * i, 60.0 if face != "top" else 42.0)
			_move_mouse(_to_screen(face, at.x, at.y))
			_check(tag + " can be stamped: " + _inter.get_stamp().get_reason(), _inter.get_stamp().is_valid())
			var before: int = _count_shapes()
			var steps: int = _count_steps()
			_click(_to_screen(face, at.x, at.y))
			_check_eq(tag + " is one more, and one step", [_count_shapes(), _count_steps()], [before + 1, steps + 1])
			var layout: EnclosureLayout = _preview.get_layout()
			var middle: Vector3 = layout.to_outer_surface(face, layout.to_face_point(face, at.x, at.y))
			_check_eq(tag + " is cut through", _count_hits(_preview.get_solid().lid_triangles_mm if face == "top" else _preview.get_solid().base_triangles_mm, face, middle, WALL_MM), 0)
		_push_key(KEY_ESCAPE)
		_check(shape + ": Esc ends it", not _inter.is_stamping() and not _hud.is_pause_open() and _preview.find_child("CutoutStamp", false, false) == null)
	_check_exact("Stamped")
	_click_stamp("circle")
	_push_key(KEY_2)
	_check("Another tool ends it", not _inter.is_stamping() and _inter.get_tool() == Tool.WIRE and not _cutouts.get_stamp_button("circle").button_pressed)
	_push_key(KEY_1)
	# Hiding the opening of a part, and showing it again
	await _load(GADGET)
	_panel.set_open(true)
	await _frames()
	for id: String in ON_LID:
		var part: ComponentInstance = _part(id)
		var key: String = part.instance_id + ":0"
		var at: Vector3 = _preview.to_box_mm(part.to_global(Units.mm_vec(part.component_data.enclosure_cutouts[0]["pos_mm"])))
		at.y = GADGET_MM.y
		for shown: bool in [false, true]:
			_cutouts.get_cutout_check(key).button_pressed = shown
			_preview.flush_rebuild()
			_check_eq("%s: opening shown %s" % [id, shown], _count_hits(_preview.get_solid().lid_triangles_mm, "top", at, WALL_MM), 0 if shown else 2)
	_check_exact("Shown again")
	# A port that a cable cannot reach
	_check_eq("Nothing to warn about", _panel.get_warning_texts(), PackedStringArray())
	for case: Array in [[0.5, false], [2.0, true]]:
		_set_params({ "expand_right_mm": case[0] })
		await _frames()
		var texts: PackedStringArray = _panel.get_warning_texts()
		var recess_mm: float = 5.01 + case[0]
		_check("USB %.2f mm behind the wall: %s" % [recess_mm, texts], texts.size() == int(case[1]) and (not case[1] or texts[0].contains("7.0 mm")))


## Every new action is one step, and all of them go back and forth.
func _test_history() -> void:
	await _load(GADGET)
	_set_params(ROOMY)
	_panel.set_open(true)
	await _frames()
	_inter.get_history().clear()
	var pictures: Array[Dictionary] = [_get_picture()]
	var names: PackedStringArray = ["Start"]
	var note: Callable = func(what: String) -> void:
		_preview.flush_rebuild()
		_check_eq(what + " is one step", _count_steps(), pictures.size())
		_check(what + " changes something", _get_picture() != pictures[-1])
		pictures.append(_get_picture())
		names.append(what)
		_inter.seal_history()
	for i: int in 10:
		_panel.get_spinbox("corner_radius_mm").value = 6.0 - i * 0.3
	note.call("Scrubbing the radius")
	_set_corner("chamfer")
	note.call("Corner style")
	await _look_at("left")
	await _drag(_get_handle_px("left"), _get_handle_px("left", 9.0), 10)
	_press(Vector2(960, 540), false)
	note.call("Dragging a wall")
	var oled: ComponentInstance = _part(OLED)
	_inter.select_component(oled)
	_choose_face("front")
	note.call("Mount to Face")
	_inter.select_component(oled)
	_push_key(KEY_R)
	note.call("R")
	await _look_at("front")
	_inter.deselect_component()
	var mount: Dictionary = oled.get_panel_mount()
	await _drag(_get_opening_px(oled), _to_screen("front", mount["u_mm"] - 20.0, mount["v_mm"] + 4.0), 10)
	_press(Vector2(960, 540), false)
	note.call("Dragging a part")
	_inter.start_stamping(EnclosureCutouts.make_template("circle", Vector2(6, 6)))
	_move_mouse(_to_screen("front", 40.0, 60.0))
	_check("Stamped", _inter.confirm_stamp())
	_inter.stop_stamping()
	note.call("A stamp")
	_cutouts.get_cutout_check("led_5mm_red_6:0").button_pressed = false
	note.call("Hiding an opening")
	_inter.select_component(oled)
	_mount.detach_button.pressed.emit()
	note.call("Taking a part off")
	for turn: int in 2:
		for i: int in range(pictures.size() - 2, -1, -1):
			_check("Undo", _inter.undo())
			_preview.flush_rebuild()
			_check_picture("Undo of %s" % names[i + 1], pictures[i])
		_check("Nothing left to undo", not _inter.undo())
		for i: int in range(1, pictures.size()):
			_check("Redo", _inter.redo())
			_preview.flush_rebuild()
			_check_picture("Redo of %s" % names[i], pictures[i])
	_check_exact("In the end")


# ---------------------------------------------------------------------------
# Project files
# ---------------------------------------------------------------------------
func _test_round_trip() -> void:
	await _load(_make_bench_file())
	_set_params(ROOMY)
	_set_params({ "corner_style": "chamfer", "corner_radius_mm": 5.3, "hidden_cutout_keys": ["led_5mm_red_6:0"] })
	for i: int in SEVEN.size():
		var part: ComponentInstance = _part(SEVEN[i])
		_check("Fixed", _inter.attach_to_panel(part, FACES[i % 5], 24.0 if i > 4 else -24.0, 70.0 if i % 5 != 0 else 10.0, 90 * (i % 4)))
	_preview.flush_rebuild()
	var picture: Dictionary = _get_picture()
	var saved: Dictionary = _workshop.call("save_project", "all_of_it")
	_check("Saved", saved["ok"])
	var file: Dictionary = _read(saved["path"])
	for entry: Dictionary in file["components"]:
		var part: ComponentInstance = _inter.find_placed_component(entry["instance_id"])
		var pos_mm := Vector3(entry["pos_mm"][0], entry["pos_mm"][1], entry["pos_mm"][2])
		_check(entry["instance_id"] + ": the place on the bench is saved", pos_mm.distance_to(part.get_position_mm()) < 0.002 and absf(entry["rot_y_deg"] - part.get_rotation_deg()) < 0.01)
		_check_eq(entry["instance_id"] + ": and its face", entry.has("panel_mount"), entry["component_id"] in SEVEN)
		if entry.has("panel_mount"):
			_check_eq("Only what is needed", entry["panel_mount"].keys(), ["face", "u_mm", "v_mm", "rot_deg"])
	for way: String in ["Load", "Main menu"]:
		if way == "Load":
			await _load(OLD_GADGET)
			await _load(saved["path"])
		else:
			var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate()
			root.add_child(menu)
			_check("The menu queues it", menu.call("open_project_path", saved["path"], false))
			root.remove_child(menu)
			menu.free()
			_close_workshop()
			_open_workshop()
			await _frames()
		_check_picture(way, picture)
		_check(way + ": nothing to undo", not _inter.get_history().can_undo())
		var again: Dictionary = _read(_workshop.call("save_project", "again")["path"])
		for key: String in ["components", "wires", "enclosure"]:
			_check(way + ": saved again it is the same, " + key, again[key] == file[key])
	# The example itself does not change by opening and saving it
	await _load(GADGET)
	var example: Dictionary = _read(GADGET)
	var copy: Dictionary = _read(_workshop.call("save_project", "copy")["path"])
	for key: String in ["components", "wires", "enclosure"]:
		_check("Example 09, " + key, copy[key] == example[key])


func _test_old_projects() -> void:
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_check_eq("Built-in examples", examples.size(), 20)
	var paths: Array = examples.map(func(example: Dictionary) -> String: return example["path"])
	_workshop.set_process(false)
	for path: String in paths + [OLD_GADGET]:
		var tag: String = path.get_file()
		await _load(path)
		var is_new: bool = path in [GADGET, ROBOT] or path.get_file().left(3) in ["11_", "19_", "20_"]
		_check(tag + ": corners as in the file", _panel.get_params().corner_style == ("fillet" if is_new else "sharp"))
		_check(tag + ": parts on the box only in enclosure examples", is_new == _inter.get_placed_components().any(func(part: ComponentInstance) -> bool: return part.is_panel_mounted()))
		_check(tag + ": it starts", _workshop.call("set_simulation_running", true))
		_step(0.6)
		var sim: CircuitSimulator = _workshop.call("get_simulator")
		_check(tag + ": no faults", not sim.has_short_circuit() and not sim.has_overcurrent())
		_check(tag + ": no errors in the sketch", not _hud.get_code_editor_panel().get_serial_text().contains("[ERROR]"))
		_workshop.call("set_simulation_running", false)
	_workshop.set_process(true)
	# A port that is too deep is still said for the old gadget
	_check("10.1 mm", EnclosureLayout.solve(_read(OLD_GADGET), _registry, EnclosureParams.new()).has_warning(&"port_too_deep"))
	# Example 09 without the panel mount keys is a box as before it
	var project: Dictionary = _read(GADGET)
	for key: String in ["corner_style", "corner_radius_mm", "manual_cutouts", "expand_top_mm"]:
		project["enclosure"]["params"].erase(key)
	for entry: Dictionary in project["components"]:
		entry.erase("panel_mount")
	var path: String = WORK_DIR.path_join("older.microlab.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(project, "\t"))
	file.close()
	await _load(path)
	var params: EnclosureParams = _panel.get_params()
	_check_eq("Defaults", [params.corner_style, params.manual_cutouts.size(), params.hidden_cutout_keys.size()], ["sharp", 0, 0])
	for face: String in FACES:
		_check_f("No room was added at " + face, params.get("expand_%s_mm" % face), 0.0)
	_check("Everything is on the bench", ON_LID.all(func(id: String) -> bool: return not _part(id).is_on_panel()) and _preview.get_layout().panel_parts.is_empty())
	_check_exact("Older file")


# ---------------------------------------------------------------------------
# .stl files
# ---------------------------------------------------------------------------
func _test_export() -> void:
	for style: String in ["as it is", "chamfer", "fillet"]:
		await _load(GADGET)
		if style != "as it is":
			_set_params({ "corner_style": style, "corner_radius_mm": 4.0, "expand_left_mm": 7.0, "manual_cutouts": [
				{ "id": "cutout_1", "face": "left", "shape": "circle", "u_mm": 0.0, "v_mm": 26.0, "diameter_mm": 6.0 },
				{ "id": "cutout_2", "face": "front", "shape": "rect", "u_mm": -6.0, "v_mm": 26.0, "width_mm": 12.0, "height_mm": 5.0 },
			] })
		var layout: EnclosureLayout = _workshop.call("_solve_enclosure")
		var outer: Vector3 = layout.outer_size_mm
		var volumes: PackedFloat64Array = []
		for target: StlExporter.Target in TARGETS:
			var tag: String = "%s, %s" % [style, StlExporter.Target.keys()[target]]
			var path: String = WORK_DIR.path_join("box%s" % StlExporter.FILE_SUFFIXES[target])
			var result: Dictionary = _workshop.call("export_enclosure", target, path)
			_check("%s: %s" % [tag, result["error"]], result["ok"])
			var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
			_check_eq(tag + ": size of the file", bytes.size(), 84 + 50 * bytes.decode_u32(80))
			var parsed: Dictionary = StlExporter.parse_binary_stl(bytes)
			_check(tag + ": it can be read", parsed["ok"])
			var corners: PackedVector3Array = parsed["triangles_mm"]
			var stats: Dictionary = _inspect(corners)
			_check_eq(tag + " [open, non-manifold, flat]", stats["faults"], [0, 0, 0])
			_check_eq(tag + ": bodies", stats["shells"], 2 if target == StlExporter.Target.PLATE else 1)
			_check("%s: volume %.1f mm³" % [tag, stats["volume"]], stats["volume"] > 1000.0)
			volumes.append(stats["volume"])
			_check_eq(tag + ": on the print bed", stats["box"].position.z, 0.0)
			var size := Vector3(outer.x, outer.z, outer.y - layout.params.lid_thickness_mm)
			if target == StlExporter.Target.LID:
				size.z = layout.params.lid_thickness_mm + layout.params.lid_lip_height_mm
			elif target == StlExporter.Target.PLATE:
				size.x = outer.x * 2.0 + PLATE_GAP_MM
			_check("%s: 1:1 in mm, %s" % [tag, stats["box"].size], (stats["box"].size as Vector3).distance_to(size) < 0.003)
			var wrong: int = 0
			for i: int in parsed["normals"].size():
				var out: Vector3 = (corners[i * 3 + 1] - corners[i * 3]).cross(corners[i * 3 + 2] - corners[i * 3]).normalized()
				wrong += int((parsed["normals"][i] as Vector3).distance_to(out) > 0.0001)
			_check_eq(tag + ": normals that do not fit", wrong, 0)
			if target == StlExporter.Target.BASE:
				# Not mirrored: the USB port is on the right, and with the box turned up Z is -Y in the file
				var usb: Array = layout.cutouts.filter(func(cutout: Dictionary) -> bool: return cutout["face"] == "right")
				_check_eq(tag + ": one opening on the right", usb.size(), 1)
				var at: Vector3 = usb[0]["pos_mm"]
				var back: PackedVector3Array = []
				for corner: Vector3 in corners:
					back.append(Vector3(corner.x, corner.z, -corner.y))
				_check_eq(tag + ": USB is open", _count_hits(back, "right", at, WALL_MM), 0)
				_check_eq(tag + ": its mirror image is not", _count_hits(back, "right", Vector3(at.x, at.y, -at.z), WALL_MM), 2)
		_check_f(style + ": the plate has both", volumes[2], volumes[0] + volumes[1], 1.0)
