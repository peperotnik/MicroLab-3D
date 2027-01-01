extends SceneTree
## Enclosure Studio, end to end: from one shape to the .stl file, with example 10 (a robot head) in the running
## app. Solids are measured by counting edges and by rays, without EnclosureMeshValidator, so that a mistake cannot hide itself.
## Run: godot --headless --path . --script res://tests/test_enclosure_studio.gd
## With `-- _test_export`, only that part is run.
## Exit code 0 = all passed, 1 = failure.

const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const MENU_SCENE: String = "res://scenes/main/main_menu.tscn"
const ROBOT: String = "res://data/examples/10_studio_robo_head_hcsr04.microlab.json"
const GADGET: String = "res://data/examples/09_perfboard_oled_enclosure_gadget.microlab.json"
const WORK_DIR: String = "user://test_enclosure_studio"
const EXAMPLE_COUNT: int = 20
const PRIMITIVES: Array = ["box", "rounded_box", "cylinder", "wedge", "tube", "dome"]
const LAYERS: Array = ["base", "lid"]
const OUT: Dictionary = {
	"top": Vector3.UP, "front": Vector3.BACK, "back": Vector3.FORWARD, "left": Vector3.LEFT, "right": Vector3.RIGHT,
}
const BOARD: String = "perfboard_50x70_1"
const C3: String = "esp32_c3_supermini_2"
const SONAR: String = "sensor_hcsr04_3"
const OLED: String = "oled_ssd1306_096_4"
const BUTTON: String = "button_tactile_6mm_5"
const LED: String = "led_5mm_red_7"
const ON_PANELS: Array = [SONAR, OLED, BUTTON, LED]
## Outer size of the robot head in the Studio, ears and antennas included, and of its lid.
const ROBOT_MM := Vector3(76.8, 94.5, 104.6)
const ROBOT_LID_MM := Vector3(63.434, 5.4, 77.434)
const PLATE_GAP_MM: float = 10.0
const TOP_BAR_LIMIT_PX: float = 1600.0
const Target := StlExporter.Target
const Mode := EnclosurePreview.Mode
const MOVE := StudioGizmo.Mode.MOVE
const ROTATE := StudioGizmo.Mode.ROTATE
const SCALE := StudioGizmo.Mode.SCALE

var _checks: int = 0
var _failures: int = 0
var _started: bool = false
var _log := Log.new()
var _registry := ComponentRegistry.new()
var _now_msec: int = 0
var _workshop: Node3D
var _hud: WorkshopHUD
var _inter: WorkbenchInteraction
var _rig: CameraRig
var _studio: EnclosureStudioStage
var _control: EnclosureStudioController
var _gizmo: StudioGizmo
var _editor: StudioEditor
var _bar: StudioBar
var _library: StudioShapePanel
var _panel: EnclosurePanel
var _preview: EnclosurePreview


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
	await _timed(_test_primitives)
	await _timed(_test_order_and_layers)
	await _timed(_test_hollow)
	await _timed(_test_copies)
	await _timed(_test_auto_box)
	await _timed(_test_stress)
	await _timed(_test_random)
	await _timed(_test_robot_file)
	await _timed(_test_menu)
	# The workshop opens what the menu has queued
	if ProjectSerializer.peek_pending_project_path().is_empty():
		ProjectSerializer.request_open_project(ROBOT)
	await _open_workshop()
	await _timed(_test_handoff)
	await _timed(_test_live)
	await _timed(_test_switching)
	await _timed(_test_muted_bench)
	await _timed(_test_handles)
	await _timed(_test_rebuild)
	await _timed(_test_typing)
	await _timed(_test_bars)
	await _timed(_test_history)
	await _timed(_test_undo_border)
	await _timed(_test_round_trip)
	await _timed(_test_all_examples)
	await _timed(_test_export)
	_close(_workshop)

	_clear_work_dir()
	await _frames()
	_check_eq("No orphan nodes", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	_check_eq("No warnings or errors", _log.lines, PackedStringArray())
	OS.remove_logger(_log)
	if _failures == 0:
		print("=== Enclosure Studio Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Enclosure Studio Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
func _timed(test: Callable) -> void:
	if not OS.get_cmdline_user_args().is_empty() and not OS.get_cmdline_user_args().has(String(test.get_method())):
		return
	var from: int = Time.get_ticks_msec()
	await test.call()
	print("  %s: %d ms" % [test.get_method(), Time.get_ticks_msec() - from])


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("  FAIL: ", label)


func _check_eq(label: String, actual: Variant, expected: Variant) -> void:
	_check("%s: %s, expected %s" % [label, str(actual).left(500), str(expected).left(500)], actual == expected)


func _check_f(label: String, actual: float, expected: float, tolerance: float = 0.002) -> void:
	_check("%s: %f, expected %f" % [label, actual, expected], absf(actual - expected) <= tolerance)


func _check_v(label: String, actual: Vector3, expected: Vector3, tolerance: float = 0.002) -> void:
	_check("%s: %s, expected %s" % [label, actual, expected], actual.distance_to(expected) <= tolerance)


func _frames(count: int = 3) -> void:
	for i: int in count:
		await process_frame


func _close(node: Node) -> void:
	node.get_parent().remove_child(node)
	node.free()


func _clear_work_dir() -> void:
	if DirAccess.dir_exists_absolute(WORK_DIR):
		for file: String in DirAccess.get_files_at(WORK_DIR):
			DirAccess.remove_absolute(WORK_DIR.path_join(file))
		DirAccess.remove_absolute(WORK_DIR)


func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


static func _make(
	primitive: String, operation: String, pos: Vector3, size: Vector3, rot := Vector3.ZERO, layer: String = "base"
) -> StudioShape:
	var shape := StudioShape.create(primitive, operation, layer)
	shape.size_mm = size
	shape.pos_mm = pos
	shape.rot_deg = rot
	return shape


static func _make_document(shapes: Array) -> StudioDocument:
	var document := StudioDocument.new()
	for shape: StudioShape in shapes:
		document.add_shape(shape)
	return document


static func _build(shapes: Array) -> CsgEnclosureBuilder:
	return CsgEnclosureBuilder.build(_make_document(shapes))


static func _root_of(parents: PackedInt32Array, id: int) -> int:
	while parents[id] != id:
		id = parents[id]
	return id


## Counts edges by their exact corners, as a slicer does.
static func _inspect(corners: PackedVector3Array) -> Dictionary:
	var ids: Dictionary = {}
	var parents: PackedInt32Array = []
	var edges: Dictionary = {}
	var flat: int = 0
	var volume: float = 0.0
	var box := AABB(corners[0], Vector3.ZERO) if not corners.is_empty() else AABB()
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
			var a: int = _root_of(parents, edge.x)
			var b: int = _root_of(parents, edge.y)
			parents[maxi(a, b)] = mini(a, b)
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
		shells += int(parents[i] == i)
	return { "faults": [open, bad, flat], "volume": volume, "shells": shells, "box": box }


## How often the solid is entered and left on the way from one point to another. The way is moved aside a little, so that it does
## not run along an edge.
static func _count_hits(corners: PackedVector3Array, from: Vector3, to: Vector3) -> int:
	var aside := Vector3(0.00713, 0.00531, 0.00917)
	var hits: int = 0
	for i: int in range(0, corners.size(), 3):
		hits += int(Geometry3D.segment_intersects_triangle(from + aside, to + aside, corners[i], corners[i + 1], corners[i + 2]) != null)
	return hits


## By a majority of three ways out, because one of them can graze an edge.
static func _is_inside(corners: PackedVector3Array, point: Vector3) -> bool:
	var votes: int = 0
	for way: Vector3 in [Vector3(313, 1207, 471), Vector3(-1103, 217, 389), Vector3(271, -331, -1301)]:
		votes += _count_hits(corners, point, point + way) % 2
	return votes >= 2


## Closed, right side out, and the validator of the app says the same.
func _check_solid(tag: String, builder: CsgEnclosureBuilder, layer: String = "base", shells: int = 1) -> PackedVector3Array:
	var corners: PackedVector3Array = builder.get_triangles_mm(layer)
	_check(tag + " has triangles", not corners.is_empty())
	var stats: Dictionary = _inspect(corners)
	_check_eq(tag + " [open, non-manifold, flat]", stats["faults"], [0, 0, 0])
	var report: Dictionary = builder.reports[layer]
	_check_eq(tag + ": the validator", [report["open_edges"], report["non_manifold_edges"], report["degenerate_triangles"], report["watertight"]], [0, 0, 0, true])
	_check("%s has a volume: %.2f mm3" % [tag, stats["volume"]], stats["volume"] > 0.0 and report["signed_volume_mm3"] > 0.0)
	if shells > 0:
		_check_eq(tag + ": bodies", stats["shells"], shells)
	_check(tag + " can be printed", builder.is_printable(layer))
	return corners


func _solve(path: String) -> EnclosureLayout:
	var project: Dictionary = _read(path)
	return EnclosureLayout.solve(project, _registry, EnclosureSettings.from_dict(project["enclosure"]).params)


# ---------------------------------------------------------------------------
# Shapes and solids
# ---------------------------------------------------------------------------
func _test_primitives() -> void:
	_check_eq("Six kinds", Array(StudioShape.PRIMITIVES), PRIMITIVES)
	var round_mm2: float = 16.0 * sin(TAU / 32.0) * 100.0
	var volumes: Dictionary = {
		"box": [8000.0, 0.01], "wedge": [4000.0, 0.01], "cylinder": [round_mm2 * 20.0, 0.5], "tube": [round_mm2 * 20.0 * (1.0 - 0.76 * 0.76), 0.5],
		"dome": [TAU / 3.0 * 1000.0, 40.0],
		"rounded_box": [14.0 ** 3 + 6.0 * 14.0 * 14.0 * 3.0 + 3.0 * 14.0 * PI * 9.0 + 4.0 / 3.0 * PI * 27.0, 10.0],
	}
	for primitive: String in PRIMITIVES:
		for layer: String in LAYERS:
			var shape: StudioShape = StudioShape.create(primitive, "solid", layer)
			var tag: String = "%s in the %s" % [primitive, layer]
			var corners: PackedVector3Array = _check_solid(tag, _build([shape]), layer)
			var stats: Dictionary = _inspect(corners)
			_check_f(tag + ": volume", stats["volume"], volumes[primitive][0], volumes[primitive][1])
			_check_v(tag + ": size in mm", stats["box"].size, shape.size_mm)
			_check_f(tag + ": lies on the bed", stats["box"].position.y, 0.0, 0.0)
			_check_eq(tag + ": survives a file", StudioShape.from_dict(JSON.parse_string(JSON.stringify(shape.to_dict()))).to_dict(), shape.to_dict())
	# The underside of a dome is flat: all of its corners down there are at 0, and it is as wide as the dome
	var dome: PackedVector3Array = _build([StudioShape.create("dome")]).base_triangles_mm
	var under_mm2: float = 0.0
	for i: int in range(0, dome.size(), 3):
		if maxf(dome[i].y, maxf(dome[i + 1].y, dome[i + 2].y)) == 0.0:
			under_mm2 += (dome[i + 1] - dome[i]).cross(dome[i + 2] - dome[i]).length() * 0.5
	_check_f("Flat underside of the dome", under_mm2, round_mm2, 0.1)
	_check("Its middle is solid", _is_inside(dome, Vector3(0, 0.5, 0)) and _is_inside(dome, Vector3(0, 9.5, 0)) and not _is_inside(dome, Vector3(9, 9, 0)))
	# The ramp is high at the back
	var wedge: PackedVector3Array = _build([StudioShape.create("wedge")]).base_triangles_mm
	_check("The ramp goes down to the front", _is_inside(wedge, Vector3(0, 15, -8)) and not _is_inside(wedge, Vector3(0, 15, 8)))
	var tube: PackedVector3Array = _build([StudioShape.create("tube")]).base_triangles_mm
	_check("The tube is open", _count_hits(tube, Vector3(0, -5, 0), Vector3(0, 25, 0)) == 0 and _is_inside(tube, Vector3(9, 10, 0)))


func _test_order_and_layers() -> void:
	var shapes: Array = [
		_make("box", "solid", Vector3(0, 10, 0), Vector3(40, 20, 40)),
		_make("cylinder", "hole", Vector3(0, 10, 0), Vector3(20, 40, 20)),
		_make("box", "solid", Vector3(0, 5, 0), Vector3(6, 10, 60)),
	]
	var document: StudioDocument = _make_document(shapes)
	var at := Vector3(0, 5, 0)
	_check("A bar after the hole stands in it", _is_inside(_check_solid("Bar last", CsgEnclosureBuilder.build(document)), at))
	_check("Up", document.reorder_shape(shapes[2].id, -1) and document.shapes[1] == shapes[2])
	_check("A bar before the hole is cut", not _is_inside(_check_solid("Bar first", CsgEnclosureBuilder.build(document)), at))
	_check("Down again", document.reorder_shape(shapes[2].id, 1) and _is_inside(CsgEnclosureBuilder.build(document).base_triangles_mm, at))
	_check("Not past the end", not document.reorder_shape(shapes[2].id, 1) and not document.reorder_shape(shapes[0].id, -1))
	# A hole only cuts its own layer
	document.add_shape(_make("box", "solid", Vector3(0, 21, 0), Vector3(40, 2, 40), Vector3.ZERO, "lid"))
	var both: CsgEnclosureBuilder = CsgEnclosureBuilder.build(document)
	_check_eq("The lid is whole", _count_hits(_check_solid("Lid", both, "lid"), Vector3(8, 0, 0), Vector3(8, 40, 0)), 2)
	_check_eq("The base is not", _count_hits(_check_solid("Base", both), Vector3(8, -9, 0), Vector3(8, 40, 0)), 0)
	shapes[1].layer = "lid"
	both = CsgEnclosureBuilder.build(document)
	_check("In the other layer it cuts nothing there", _is_inside(_check_solid("Base without a hole", both), Vector3(8, 5, 0)))
	shapes[1].layer = "base"
	shapes[1].visible = false
	_check("A hidden hole cuts nothing", _is_inside(CsgEnclosureBuilder.build(document).base_triangles_mm, Vector3(8, 5, 0)))
	var empty: CsgEnclosureBuilder = _build([_make("box", "hole", Vector3.ZERO, Vector3.ONE * 9.0)])
	_check("Only a hole is nothing", empty.base_triangles_mm.is_empty() and empty.has_warning(&"layer_only_holes", "base") and not empty.is_printable("base"))


## Open upward in the base and downward in the lid, with a floor on the other side.
func _test_hollow() -> void:
	for primitive: String in ["box", "rounded_box", "cylinder"]:
		for layer: String in LAYERS:
			var tag: String = "Hollow %s of the %s" % [primitive, layer]
			var shape: StudioShape = _make(primitive, "solid", Vector3(3, 25, -4), Vector3(50, 30, 44), Vector3.ZERO, layer)
			var hole: StudioShape = StudioDocument.create_hollow_hole(shape, 2.4)
			_check(tag + ": a hole in the same layer", hole.is_hole() and hole.layer == layer)
			var corners: PackedVector3Array = _check_solid(tag, _build([shape, hole]), layer)
			var middle: Vector3 = shape.pos_mm
			var open: Vector3 = Vector3.DOWN if layer == "lid" else Vector3.UP
			_check_eq(tag + ": open", _count_hits(corners, middle, middle + open * 60.0), 0)
			_check_eq(tag + ": closed on the other side", _count_hits(corners, middle, middle - open * 60.0), 2)
			_check_eq(tag + ": with a wall", _count_hits(corners, middle, middle + Vector3.RIGHT * 60.0), 2)
			_check(tag + ": of 2.4 mm", _is_inside(corners, middle - open * 12.8) and not _is_inside(corners, middle - open * 12.4))
	_check("Too small", StudioDocument.create_hollow_hole(_make("box", "solid", Vector3.ZERO, Vector3.ONE * 4.0), 2.4) == null)


func _test_copies() -> void:
	var document: StudioDocument = _make_document([
		_make("wedge", "solid", Vector3(12, 5, 7), Vector3(20, 10, 14), Vector3(0, 30, 0)), _make("box", "hole", Vector3(0, 0, 0), Vector3(4, 90, 4)),
	])
	var first: StudioShape = document.shapes[0]
	first.locked = true
	var copy: StudioShape = document.duplicate_shape(first.id)
	_check("The copy comes right after it", document.shapes[1] == copy and document.shapes.size() == 3 and copy.id != first.id)
	_check_v("A little aside", copy.pos_mm - first.pos_mm, Vector3(5, 0, 5))
	_check("And is not locked", not copy.locked and copy.size_mm == first.size_mm and copy.rot_deg == first.rot_deg)
	for axis: String in ["x", "z"]:
		var flip: Vector3 = Vector3(-1, 1, 1) if axis == "x" else Vector3(1, 1, -1)
		var before: PackedVector3Array = _build([first.duplicate_shape()]).base_triangles_mm
		var count: int = document.shapes.size()
		_check("Mirror %s moves the shape itself" % axis, document.mirror_shape(first.id, axis) == first and document.shapes.size() == count)
		var after: PackedVector3Array = _check_solid("Mirrored " + axis, _build([first.duplicate_shape()]))
		var box: AABB = _inspect(before)["box"]
		_check_v("Mirror %s: the other side" % axis, _inspect(after)["box"].get_center(), box.get_center() * flip, 0.003)
		var same: int = 0
		var random := RandomNumberGenerator.new()
		random.seed = 7
		for i: int in 60:
			var at: Vector3 = box.position + box.size * Vector3(random.randf(), random.randf(), random.randf())
			same += int(_is_inside(before, at) == _is_inside(after, at * flip))
		_check("Mirror %s: %d of 60 points agree" % [axis, same], same >= 59)


func _test_auto_box() -> void:
	var layout: EnclosureLayout = _solve(GADGET)
	var document: StudioDocument = StudioDocument.create_from_auto_box(layout)
	_check_eq("Base, cavity, lid, lip, cavity", document.shapes.map(func(shape: StudioShape) -> String: return shape.layer + " " + shape.operation),
		["base solid", "base hole", "lid solid", "lid solid", "lid hole"])
	var builder: CsgEnclosureBuilder = CsgEnclosureBuilder.build(document, layout)
	var base: PackedVector3Array = _check_solid("Auto box, base", builder)
	_check_solid("Auto box, lid", builder, "lid")
	_check_v("As large as the plain box", _inspect(base)["box"].size, layout.outer_size_mm - Vector3(0, layout.params.lid_thickness_mm, 0), 0.003)
	_check_circuit("Auto box", builder, layout, WALL_REACH_MM)
	document.include_auto_standoffs = false
	document.include_auto_cutouts = false
	builder = CsgEnclosureBuilder.build(document, layout)
	base = _check_solid("Without the circuit", builder)
	_check("No standoffs", not _is_inside(base, _get_post(layout, 0, 2.0)))
	_check_eq("No openings", _count_open(builder, layout, WALL_REACH_MM), 0)


## How far outside of the wall a ray through an opening starts.
const WALL_REACH_MM: float = 5.0


## A point in the plastic of a standoff, beside its screw hole.
func _get_post(layout: EnclosureLayout, index: int, above_floor_mm: float) -> Vector3:
	var post: Vector2 = layout.standoffs_mm[index]
	return Vector3(post.x + 2.0, layout.params.floor_thickness_mm + above_floor_mm, post.y)


## How many openings of the circuit go all the way through, from `reach_mm` outside of the box to its inside.
func _count_open(builder: CsgEnclosureBuilder, layout: EnclosureLayout, reach_mm: float) -> int:
	var open: int = 0
	for cutout: Dictionary in layout.cutouts:
		var out: Vector3 = OUT[cutout["face"]]
		var corners: PackedVector3Array = builder.get_triangles_mm("lid" if cutout["face"] == "top" else "base")
		var half: Vector2 = Vector2.ONE * cutout["diameter_mm"] * 0.34 if cutout.has("diameter_mm") else (cutout["size_mm"] as Vector2) * 0.48
		var side: Vector3 = Vector3.BACK if absf(out.x) > 0.5 else Vector3.RIGHT
		var up: Vector3 = Vector3.BACK if out.y > 0.5 else Vector3.UP
		var hits: int = 0
		# The middle and near all four corners
		for share: Vector2 in [Vector2.ZERO, Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var at: Vector3 = (cutout["pos_mm"] as Vector3) + side * half.x * share.x + up * half.y * share.y
			hits += _count_hits(corners, at + out * reach_mm, at - out * (layout.params.wall_thickness_mm + 1.0))
		open += int(hits == 0)
	return open


func _check_circuit(tag: String, builder: CsgEnclosureBuilder, layout: EnclosureLayout, reach_mm: float) -> void:
	_check_eq(tag + ": every opening goes through", _count_open(builder, layout, reach_mm), layout.cutouts.size())
	var base: PackedVector3Array = builder.base_triangles_mm
	_check_eq(tag + ": four standoffs", layout.standoffs_mm.size(), 4)
	for i: int in layout.standoffs_mm.size():
		var post: Vector2 = layout.standoffs_mm[i]
		var height: float = layout.params.standoff_height_mm
		_check(tag + ": standoff %d" % i, _is_inside(base, _get_post(layout, i, height - 0.1)) and not _is_inside(base, _get_post(layout, i, height + 0.1)))
		_check(tag + ": screw hole %d" % i, not _is_inside(base, Vector3(post.x, layout.params.floor_thickness_mm + 1.0, post.y)) and _is_inside(base, Vector3(post.x, 0.5, post.y)))


## Everything at once, on the circuit of example 09: a ramp, cylinders, a dome, a tube, holes of the user across them, standoffs and openings.
static func _make_stress(layout: EnclosureLayout) -> StudioDocument:
	var document: StudioDocument = StudioDocument.create_from_auto_box(layout)
	var box: Vector3 = layout.outer_size_mm
	var split: float = document.lid_split_y_mm
	for shape: StudioShape in [
		_make("wedge", "solid", Vector3(0, 9, box.z * 0.5 + 10.5), Vector3(box.x, 18, 22)),
		_make("cylinder", "solid", Vector3(-box.x * 0.5 - 3.0, 14, 11), Vector3(17, 28, 17)),
		_make("dome", "solid", Vector3(-box.x * 0.5 - 3.0, 32, 11), Vector3(17, 8, 17)),
		_make("rounded_box", "solid", Vector3(-9, 10.5, -box.z * 0.5 - 5.0), Vector3(26, 21, 13)),
		_make("cylinder", "hole", Vector3(-14, 9, box.z * 0.5 + 10.0), Vector3(9, 60, 9), Vector3(0, 0, 25)),
		_make("cylinder", "hole", Vector3(12, 5, box.z * 0.5 + 12.0), Vector3(5, 90, 5), Vector3(0, 0, 90)),
		_make("tube", "hole", Vector3(-box.x * 0.5 - 3.0, 31, 11), Vector3(11, 50, 11)),
		_make("wedge", "hole", Vector3(-9, 11, -box.z * 0.5 - 7.0), Vector3(12, 9, 12), Vector3(17, 33, 8)),
		_make("dome", "solid", Vector3(-19, box.y + 2.8, 31), Vector3(13, 6, 13), Vector3.ZERO, "lid"),
		_make("cylinder", "hole", Vector3(-19, split, 31), Vector3(4, 40, 4), Vector3(9, 0, 13), "lid"),
	]:
		document.add_shape(shape)
	return document


func _test_stress() -> void:
	var layout: EnclosureLayout = _solve(GADGET)
	var document: StudioDocument = _make_stress(layout)
	var builder: CsgEnclosureBuilder = CsgEnclosureBuilder.build(document, layout)
	_check_eq("No warnings", builder.warnings, [])
	for layer: String in LAYERS:
		var corners: PackedVector3Array = _check_solid("Stress " + layer, builder, layer, 1)
		_check("Stress %s: the same every time" % layer, CsgEnclosureBuilder.build(document, layout).get_triangles_mm(layer) == corners)
		var off_grid: int = 0
		for corner: Vector3 in corners:
			off_grid += int(corner != Vector3((corner * 1000.0).round()) / 1000.0)
		_check_eq("Stress %s: corners beside the grid of 0.001 mm" % layer, off_grid, 0)
	_check_circuit("Stress", builder, layout, 1.0)
	# A solid that is closed because its T-junctions were split
	var repaired: Dictionary = CsgMeshSanitizer.sanitize(_make_t_junction())
	_check("The T-junction is split", repaired["t_junctions"] >= 1)
	var stats: Dictionary = _inspect(repaired["triangles_mm"])
	_check_eq("Closed again", stats["faults"], [0, 0, 0])
	_check_f("The same body", stats["volume"], 1000.0, 0.001)
	_check("It was open before", _inspect(_make_t_junction())["faults"][0] > 0)


## A cube of 10 mm. One of its faces has a corner in the middle of an edge, which the neighbor does not have.
static func _make_t_junction() -> PackedVector3Array:
	var corners: PackedVector3Array = _build([_make("box", "solid", Vector3(0, 5, 0), Vector3.ONE * 10.0)]).base_triangles_mm
	for i: int in range(0, corners.size(), 3):
		for j: int in 3:
			var a: Vector3 = corners[i + j]
			var b: Vector3 = corners[i + (j + 1) % 3]
			# An edge of the cube, not a diagonal
			if is_equal_approx(a.distance_to(b), 10.0):
				var c: Vector3 = corners[i + (j + 2) % 3]
				var middle: Vector3 = (a + b) * 0.5
				return corners.slice(0, i) + PackedVector3Array([a, middle, c, middle, b, c]) + corners.slice(i + 3)
	return corners


func _test_random() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 1166
	var junctions: int = 0
	for run: int in 60:
		var shapes: Array = [_make("rounded_box", "solid", Vector3(0, 15, 0), Vector3(50, 30, 40))]
		for i: int in 7:
			shapes.append(_make(
				PRIMITIVES[random.randi() % 6], "hole" if i % 2 == 1 else "solid",
				Vector3(random.randf_range(-22, 22), random.randf_range(4, 26), random.randf_range(-18, 18)),
				Vector3(random.randf_range(5, 30), random.randf_range(5, 30), random.randf_range(5, 30)),
				Vector3(random.randf_range(-180, 180), random.randf_range(-180, 180), random.randf_range(-180, 180))
			))
		var builder: CsgEnclosureBuilder = _build(shapes)
		_check_solid("Random %d" % run, builder, "base", 0)
		junctions += builder.repairs["base"]["t_junctions"]
	_check("T-junctions came up on the way: %d" % junctions, junctions > 0)


# ---------------------------------------------------------------------------
# Example 10
# ---------------------------------------------------------------------------
func _test_robot_file() -> void:
	var project: Dictionary = _read(ROBOT)
	var settings: EnclosureSettings = EnclosureSettings.from_dict(project["enclosure"])
	_check("Its box is that of the Studio, with the board in it", settings.is_studio_mode() and settings.board_seated)
	_check("With standoffs and openings", settings.studio.include_auto_standoffs and settings.studio.include_auto_cutouts)
	var used: Dictionary = {}
	for shape: StudioShape in settings.studio.shapes:
		used[shape.primitive] = true
		_check("%s is shown, free, and has a name" % shape.name, shape.visible and not shape.locked and not shape.name.is_empty())
	_check_eq("All six kinds are in it", used.size(), 6)
	for layer: String in LAYERS:
		var kinds: Array = settings.studio.get_layer_shapes(layer).map(func(shape: StudioShape) -> bool: return shape.is_hole())
		_check("The %s has solids and holes" % layer, kinds.has(true) and kinds.has(false) and kinds.size() >= 5)
	var layout: EnclosureLayout = _solve(ROBOT)
	_check("There is a box", layout.eligible)
	_check_eq("No warnings of the layout", layout.warnings, [])
	_check_eq("Parts on the lid and the face", layout.panel_parts.size(), ON_PANELS.size())
	_check_eq("Kinds of openings", layout.cutouts.map(func(cutout: Dictionary) -> String: return "%s %s" % [cutout["face"], cutout["kind"]]),
		["right usb", "left sensor", "left sensor", "left display", "top button", "top led"])
	var builder: CsgEnclosureBuilder = CsgEnclosureBuilder.build(settings.studio, layout)
	_check_eq("No warnings of the solids", builder.warnings, [])
	var base: PackedVector3Array = _check_solid("Robot base", builder)
	var lid: PackedVector3Array = _check_solid("Robot lid", builder, "lid")
	# From far outside, so that jaw, brow and rings are not in the way either
	_check_circuit("Robot", builder, layout, 40.0)
	for slot: StudioShape in settings.studio.shapes.filter(func(shape: StudioShape) -> bool: return shape.name.begins_with("Air slot")):
		_check_eq(slot.name + " goes through", _count_hits(base, slot.pos_mm + Vector3.RIGHT * 30.0, slot.pos_mm + Vector3.LEFT * 6.0), 0)
		_check_eq("Beside it there is a wall", _count_hits(base, slot.pos_mm + Vector3(30.0, 3.0, 0.0), slot.pos_mm + Vector3(-6.0, 3.0, 0.0)), 2)
	var box: AABB = _inspect(base)["box"]
	_check_v("Size of the base", box.size, ROBOT_MM)
	_check_v("Size of the lid", _inspect(lid)["box"].size, ROBOT_LID_MM)
	_check("The lid is flat on the outside", _get_flat_mm2(lid, _inspect(lid)["box"].end.y) > 3500.0)
	# No part is inside of the plastic, and the lip of the lid fits into the head
	for part: Dictionary in layout.parts:
		_check("%s is not in the plastic" % part["instance_id"], not _is_inside(base, part["pos_mm"] + Vector3(0.0, 1.0, 0.0)))
	var lip: float = _inspect(lid)["box"].position.y + 1.0
	for out: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var at: Vector3 = out * (Vector3(layout.cavity_size_mm.x, 0, layout.cavity_size_mm.z) * 0.5).dot(out.abs()) + Vector3(0, lip, 0)
		_check("The lip %s is 0.4 mm from the wall" % out, _is_inside(lid, at - out * 0.6) and not _is_inside(lid, at - out * 0.2) and not _is_inside(base, at - out * 0.2) and _is_inside(base, at + out * 0.2))


static func _get_flat_mm2(corners: PackedVector3Array, height: float) -> float:
	var area: float = 0.0
	for i: int in range(0, corners.size(), 3):
		if is_equal_approx(corners[i].y, height) and is_equal_approx(corners[i + 1].y, height) and is_equal_approx(corners[i + 2].y, height):
			area += (corners[i + 1] - corners[i]).cross(corners[i + 2] - corners[i]).length() * 0.5
	return area


func _test_menu() -> void:
	root.size = Vector2i(1920, 1080)
	for i: int in 12:
		_check("Saved project", ProjectSerializer.save_project("mine_%02d" % i, [], [], WORK_DIR)["ok"])
	var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate()
	root.add_child(menu)
	var version: Label = menu.find_child("Version", true, false)
	_check_eq("Version", version.text, "v" + str(ProjectSettings.get_setting("application/config/version")))
	var panel: OpenProjectPanel = menu.call("get_open_project_panel")
	panel.set_projects_dir(WORK_DIR)
	panel.open()
	await _frames()
	_check_eq("Saved and built-in projects", [panel.get_project_count(), panel.get_example_count()], [12, EXAMPLE_COUNT])
	var scroll: ScrollContainer = panel.find_child("ProjectScroll", true, false)
	var section: Control = panel.find_child("ExampleSection", true, false)
	var dialog: Control = panel.get_node("Center/Panel")
	_check("Saved projects come first", panel.get_selected_index() == 0 and scroll.get_global_rect().end.y <= section.get_global_rect().position.y)
	_check("The dialog fits: %s" % dialog.size, panel.get_global_rect().encloses(dialog.get_global_rect()))
	scroll.ensure_control_visible(panel.find_child("ProjectItemButton_11", true, false))
	await _frames()
	_check("The last saved project can be reached", scroll.scroll_vertical > 0
		and scroll.get_global_rect().grow(1.0).encloses((panel.find_child("ProjectItemButton_11", true, false) as Control).get_global_rect()))
	var examples: ScrollContainer = panel.find_child("ExampleScroll", true, false)
	var bottom: float = -INF
	for i: int in EXAMPLE_COUNT:
		var button: Button = panel.find_child("LoadExampleButton_%d" % i, true, false)
		examples.ensure_control_visible(button)
		await _frames()
		_check("Example %d can be clicked" % (i + 1), button.is_visible_in_tree()
			and examples.get_global_rect().encloses(button.get_global_rect()) and button.position.y >= bottom)
		_check("Example %d is number %d" % [i + 1, i + 1], String(panel.get_example_entries()[i]["file_name"]).begins_with("%02d_" % (i + 1)))
		bottom = button.get_rect().end.y
	panel.project_selected.disconnect(Callable(menu, "_on_project_selected"))
	var heard: Array[String] = []
	panel.project_selected.connect(func(path: String) -> void: heard.append(path))
	(panel.find_child("LoadExampleButton_9", true, false) as Button).pressed.emit()
	_check_eq("Load on example 10", heard, [ROBOT] as Array[String])
	_check("The menu queues it", menu.call("open_project_path", ROBOT, false))
	_close(menu)


# ---------------------------------------------------------------------------
# In the app
# ---------------------------------------------------------------------------
func _open_workshop() -> void:
	root.size = Vector2i(1920, 1080)
	_workshop = (load(WORKSHOP_SCENE) as PackedScene).instantiate()
	root.add_child(_workshop)
	_workshop.call("set_projects_dir", WORK_DIR)
	_hud = _workshop.call("get_hud")
	_inter = _workshop.call("get_interaction")
	_rig = _workshop.call("get_camera_rig")
	_studio = _workshop.call("get_studio")
	_control = _studio.get_controller()
	_gizmo = _control.get_gizmo()
	_editor = _workshop.call("get_studio_editor")
	_bar = _hud.get_studio_bar()
	_library = _hud.get_studio_ui().get_shape_panel()
	_panel = _hud.get_enclosure_panel()
	_preview = _workshop.call("get_enclosure_preview")
	# Two changes are one step only when the test says that no time has passed
	_now_msec = 0
	_inter.get_history().clock = func() -> int: return _now_msec
	await _frames(4)


func _load(path: String) -> void:
	var result: Dictionary = _workshop.call("load_project", path)
	_check("%s loads: %s" % [path.get_file(), result.get("error", "")], result["ok"])
	await _frames(3)


func _enter() -> void:
	_check("Studio opens", _workshop.call("enter_studio"))
	await _frames(2)


func _exit() -> void:
	_workshop.call("exit_studio")
	await _frames(2)


func _part(id: String) -> ComponentInstance:
	return _inter.find_placed_component(id)


func _doc() -> StudioDocument:
	return _control.get_document()


func _settings() -> Dictionary:
	return _panel.get_settings().to_dict()


func _steps() -> int:
	return _inter.get_history().get_undo_count()


func _find(shape_name: String) -> StudioShape:
	for shape: StudioShape in _doc().shapes:
		if shape.name == shape_name:
			return shape
	return null


func _step(seconds: float) -> void:
	for i: int in roundi(seconds / 0.02):
		_workshop.call("step_mcu_simulation", 0.02)


func _move_mouse(at: Vector2, mask: int = 0, shift: bool = false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = Vector2(3.0, 2.0)
	event.button_mask = mask
	event.shift_pressed = shift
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


func _push_key(code: Key, with_ctrl: bool = false, pressed_states: Array = [true, false]) -> void:
	for pressed: bool in pressed_states:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.ctrl_pressed = with_ctrl
		event.pressed = pressed
		root.push_input(event, true)


## The project as it would be saved.
func _get_project() -> Dictionary:
	var project: Dictionary = _workshop.call("_get_enclosure_project")
	project["enclosure"] = _settings()
	project = JSON.parse_string(JSON.stringify(project))
	project.erase("saved_at")
	return project


func _get_poses() -> Array:
	return _inter.get_placed_components().map(func(part: ComponentInstance) -> Array:
		return [part.instance_id, part.get_position_mm(), part.get_rotation_deg(), part.get_panel_mount(), part.is_on_panel(), part.global_transform]
	)


func _test_handoff() -> void:
	_check("Nothing is queued any more", ProjectSerializer.peek_pending_project_path().is_empty())
	var file: Dictionary = _read(ROBOT)
	_check_eq("All parts and wires", [_inter.get_placed_components().size(), _inter.get_wire_manager().get_wire_count()], [file["components"].size(), file["wires"].size()])
	_check("The closed box of the Studio", _preview.visible and _preview.is_studio_shown() and _preview.get_mode() == Mode.SOLID)
	_check_eq("No warnings in the panel", _panel.get_warning_texts(), PackedStringArray())
	_check_f("The board is on its standoffs", _part(BOARD).get_seat_lift_mm(), 8.4)
	for id: String in ON_PANELS:
		_check(id + " is on the box", _part(id).is_on_panel())
	for entry: Dictionary in file["components"]:
		var pos_mm := Vector3(entry["pos_mm"][0], entry["pos_mm"][1], entry["pos_mm"][2])
		_check_v(entry["instance_id"] + " keeps its place on the bench", _part(entry["instance_id"]).get_position_mm(), pos_mm)
	# The eyes look at the user
	var out: Vector3 = _part(SONAR).global_basis.orthonormalized() * Vector3.UP
	_check("The face is at the front: %s" % out, out.is_equal_approx(Vector3.BACK))
	_check_eq("Opened without a change", _steps(), 0)
	var project: Dictionary = _get_project()
	for key: String in ["components", "wires", "enclosure"]:
		_check_eq("The same when it is saved, " + key, project[key], file[key])


func _look_at_box(pitch_deg: float) -> void:
	_rig._target_focus = _preview.global_position + Units.mm_v3(0.0, 35.0, 0.0)
	_rig._target_yaw = 0.0
	_rig._target_pitch = deg_to_rad(pitch_deg)
	_rig._target_distance = Units.mm(380.0)
	_rig.snap_orbit_to_target()
	await physics_frame
	await physics_frame


func _get_opening_px(id: String) -> Vector2:
	for cutout: Dictionary in _preview.get_layout().cutouts:
		if cutout["instance_ids"].has(id):
			return root.get_camera_3d().unproject_position(_preview.to_global(Units.mm_vec(cutout["pos_mm"])))
	return Vector2.INF


## Whether a pixel of the display is lit.
func _pixel(x: int, y: int) -> bool:
	return _part(OLED).get_oled_screen().get_frame()[y * 128 + x] == 255


func _count_blinks(seconds: float) -> int:
	var blinks: int = 0
	var was_lit: bool = _part(LED).is_led_lit()
	for i: int in roundi(seconds / 0.02):
		_step(0.02)
		blinks += int(_part(LED).is_led_lit() != was_lit)
		was_lit = _part(LED).is_led_lit()
	return blinks


## P, and then the robot lives in its closed head.
func _test_live() -> void:
	await _load(ROBOT)
	await _look_at_box(-55.0)
	_workshop.set_process(false)
	_push_key(KEY_P)
	_step(0.5)
	_check("Closed and running", _workshop.call("is_simulating") and _preview.get_mode() == Mode.SOLID and _preview.is_studio_shown())
	var sim: CircuitSimulator = _workshop.call("get_simulator")
	_check("No short, no overcurrent", not sim.has_short_circuit() and not sim.has_overcurrent())
	_check("The sketch runs", (_workshop.call("get_mcu_simulation") as McuSimulation).is_board_running(C3))
	_check("The sensor works", sim.get_distance_sensor_state(SONAR)["readable"])
	_check("40 cm: a smile", _part(OLED).is_oled_powered() and _pixel(64, 44) and _pixel(16, 29) and not _pixel(16, 44))
	var slow: int = _count_blinks(2.0)
	_inter.set_distance_cm(_part(SONAR), 100.0)
	_step(0.3)
	_check("100 cm: a straight mouth", _pixel(64, 44) and _pixel(16, 44) and not _pixel(16, 29))
	_inter.set_distance_cm(_part(SONAR), 10.0)
	_step(0.3)
	_check("10 cm: Oh!", _pixel(64, 11) and not _pixel(64, 32) and not _pixel(16, 44))
	var fast: int = _count_blinks(2.0)
	_check("The LED blinks faster when someone is near: %d, then %d" % [slow, fast], slow >= 3 and fast > slow * 2)
	_inter.set_distance_cm(_part(SONAR), 300.0)
	_step(1.0)
	_check("Far away it is dark", _count_blinks(1.0) == 0 and not _part(LED).is_led_lit())
	_check("Its light stays in the box", _part(LED).get_led_light().shadow_caster_mask == EnclosurePreview.SHADOW_LAYER)
	# The button, through the hole in the lid
	_inter.set_distance_cm(_part(SONAR), 50.0)
	_step(0.3)
	_check("The button has an opening", _get_opening_px(BUTTON).is_finite())
	_click(_get_opening_px(BUTTON))
	_step(0.3)
	_check("A click presses it", _part(BUTTON).is_button_pressed())
	_check("The display shows the distance as a bar", _pixel(3, 58) and _pixel(60, 58) and not _pixel(70, 58))
	_click(_get_opening_px(BUTTON))
	_step(0.3)
	_check("Letting go changes nothing", not _part(BUTTON).is_button_pressed() and _pixel(60, 58))
	_click(_get_opening_px(BUTTON))
	_step(0.3)
	_check("The next click brings the mouth back", _pixel(64, 44) and not _pixel(3, 58))
	_click(_get_opening_px(BUTTON))
	_step(0.1)
	var serial: String = _hud.get_code_editor_panel().get_serial_text()
	_check("It talks: " + serial.right(60), serial.contains("Hello, I am a robot") and serial.contains("50 cm") and not serial.contains("[ERROR]"))
	# The eyes can be clicked for their slider
	await _look_at_box(-10.0)
	_click(_get_opening_px(SONAR))
	_check("A click on an eye selects the sensor", _inter.get_selected_component() == _part(SONAR) and _workshop.call("is_simulating"))
	# A visit to the Studio only pauses it
	var runtime: McuRuntime = (_workshop.call("get_mcu_simulation") as McuSimulation).get_runtime(C3)
	_workshop.set_process(true)
	var clock: int = runtime.get_micros()
	await _enter()
	await _frames(10)
	_check("Paused, not stopped", _workshop.call("is_simulation_paused") and _workshop.call("is_simulating"))
	_check("Its clock stands still", runtime.get_micros() - clock < 200000)
	clock = runtime.get_micros()
	await _frames(10)
	_check_eq("And does not go on by itself", runtime.get_micros(), clock)
	await _exit()
	await create_timer(0.1).timeout
	_check("It goes on", not _workshop.call("is_simulation_paused") and runtime.get_micros() > clock)
	_push_key(KEY_P)
	_check("Stopped", not _workshop.call("is_simulating") and not _part(LED).is_led_lit())
	_inter.deselect_component()


# ---------------------------------------------------------------------------
# The bench and the Studio
# ---------------------------------------------------------------------------
func _get_lights(is_studio: bool) -> Array:
	return _workshop.find_children("*", "Light3D", true, false).filter(func(light: Node) -> bool: return _studio.is_ancestor_of(light) == is_studio)


func _get_bench() -> Dictionary:
	var bench: Dictionary = { "project": _get_project(), "poses": _get_poses(), "selected": _inter.get_selected_component(), "tool": _inter.get_tool() }
	for node: Node in _workshop.find_children("*", "Node3D", true, false):
		if node != _studio and not _studio.is_ancestor_of(node):
			bench[_workshop.get_path_to(node)] = [(node as Node3D).visible, (node as Node3D).global_transform]
	bench["camera"] = [_rig.get_mode(), _rig.get_yaw_deg(), _rig.get_pitch_deg(), _rig.get_orbit_distance_mm(), _rig.get_orbit_focus_mm(), root.get_camera_3d() == _rig.get_camera()]
	bench["wires"] = _inter.get_wire_manager().get_wires().map(func(wire: WireInstance) -> Array: return [wire.get_contact_keys(), wire.get_path_mm()])
	return bench


func _check_same(tag: String, before: Dictionary, after: Dictionary) -> void:
	var changed: Array = before.keys().filter(func(key: Variant) -> bool: return not after.has(key) or after[key] != before[key])
	_check("%s: different are %s" % [tag, str(changed).left(400)], changed.is_empty() and before.size() == after.size())


func _count_colliders() -> int:
	return _workshop.find_children("*", "CollisionObject3D", true, false).size() + _workshop.find_children("*", "CollisionShape3D", true, false).size()


func _test_switching() -> void:
	await _load(ROBOT)
	_inter.select_component(_part(C3))
	await _look_at_box(-30.0)
	await _frames(5)
	var is_on: Callable = func(light: Light3D) -> bool: return light.visible
	var is_lit: Callable = func(light: Light3D) -> bool: return light.is_visible_in_tree()
	var before: Dictionary = _get_bench()
	var colliders: int = _count_colliders()
	var room: Array = _get_lights(false).map(is_on)
	for i: int in 2:
		_check("On the bench the Studio is dark", not _get_lights(true).any(is_on) and _get_lights(false).any(is_lit))
		await _enter()
		_check("In the Studio each light of the room is off", _get_lights(true).size() == 3 and _get_lights(true).all(is_lit) and not _get_lights(false).any(is_on))
		_check("With its own camera", root.get_camera_3d() == _studio.get_camera().get_camera())
		_check("No part can be seen", _inter.get_placed_components().all(func(part: ComponentInstance) -> bool: return not part.is_visible_in_tree()))
		_check_eq("The shapes of the file", JSON.parse_string(JSON.stringify(_doc().to_dict())), _read(ROBOT)["enclosure"]["studio"])
		for mode: StudioGizmo.Mode in [MOVE, ROTATE, SCALE]:
			_control.select_shape(_find("Jaw").id)
			_gizmo.set_mode(mode)
			await _frames(1)
			_check_eq("Mode %d adds no collider" % mode, _count_colliders(), colliders)
		for type: String in ["CollisionObject3D", "CollisionShape3D", "CSGShape3D"]:
			_check_eq("No %s in the Studio" % type, _studio.find_children("*", type, true, false).size(), 0)
		# The ghost circuit is where the box has the parts
		var layout: EnclosureLayout = _control.get_layout()
		for part: Dictionary in layout.parts + layout.panel_parts:
			_check_v("Ghost of %s" % part["instance_id"], Units.to_mm_v3(_studio.get_reference().get_part(part["instance_id"]).global_position), part["pos_mm"])
		_control.select_shape("")
		await _exit()
		_check_same("Back on the bench", before, _get_bench())
		_check_eq("The lights of the room", _get_lights(false).map(is_on), room)
	_check_eq("Colliders", _count_colliders(), colliders)
	_check_eq("Looking is not a change", _steps(), 0)
	_inter.deselect_component()


## S is also a key of the bench camera, and so are W, A and D.
func _test_muted_bench() -> void:
	await _load(ROBOT)
	var before: Dictionary = _get_bench()
	await _enter()
	_check("Bench and camera stand still", not _rig.can_process() and not _inter.can_process() and not _inter.is_input_enabled())
	_control.select_shape(_find("Jaw").id)
	var view: Array = [_studio.get_camera().get_angles_deg(), _studio.get_camera().get_focus_mm(), _studio.get_camera().get_distance_mm()]
	for spec: Array in [[KEY_R, ROTATE], [KEY_S, SCALE], [KEY_G, MOVE]]:
		_push_key(spec[0])
		_check_eq("Key %s" % OS.get_keycode_string(spec[0]), _gizmo.get_mode(), spec[1])
	for action: String in ["move_back", "move_forward", "move_left", "move_right"]:
		_check(action + " is a key of the bench", InputMap.has_action(action))
		Input.action_press(action)
	await _frames(8)
	for action: String in ["move_back", "move_forward", "move_left", "move_right"]:
		Input.action_release(action)
	for code: Key in [KEY_W, KEY_A, KEY_D, KEY_P, KEY_F, KEY_1, KEY_2, KEY_3, KEY_M, KEY_K, KEY_TAB]:
		_push_key(code)
	_check_eq("No key moves the camera", [_studio.get_camera().get_angles_deg(), _studio.get_camera().get_focus_mm(), _studio.get_camera().get_distance_mm()], view)
	_check("Nothing was started", not _workshop.call("is_simulating") and _workshop.call("is_studio_active"))
	var at := Vector2(1200.0, 900.0)
	_press(at, true, MOUSE_BUTTON_RIGHT)
	for i: int in 5:
		_move_mouse(at + Vector2(20.0 * i, 0.0), MOUSE_BUTTON_MASK_RIGHT)
	_press(at, false, MOUSE_BUTTON_RIGHT)
	_check("The mouse does", _studio.get_camera().get_angles_deg() != view[0])
	await _exit()
	_check_same("The bench has noticed nothing", before, _get_bench())


# ---------------------------------------------------------------------------
# Handles
# ---------------------------------------------------------------------------
func _to_screen(at_mm: Vector3) -> Vector2:
	return _studio.get_camera().get_camera().unproject_position(Units.mm_vec(at_mm))


## A place on the handle that no other handle covers from here.
func _get_free_grip(axis: int) -> Vector3:
	var eye: Vector3 = Units.to_mm_v3(_studio.get_camera().get_camera().global_position)
	var grip: Vector3 = _gizmo.get_grip_mm(axis)
	if _gizmo.get_mode() == ROTATE:
		var middle: Vector3 = _gizmo.get_middle_mm()
		for i: int in 36:
			var at: Vector3 = middle + (grip - middle).rotated(_gizmo.get_axis_direction(axis), TAU * i / 36.0)
			if _gizmo.pick_ray(eye, (at - eye).normalized())["axis"] == axis:
				return at
	return grip


## All nine handles with the real mouse: snapped, taken back with Esc, and one Undo step.
func _test_handles() -> void:
	await _load(ROBOT)
	await _enter()
	_editor.add_primitive("wedge")
	var shape: StudioShape = _control.get_selected_shape()
	_editor.set_value(shape.id, "size_mm", Vector3(30, 20, 24))
	_editor.set_value(shape.id, "pos_mm", Vector3(-60.3, 10, 60))
	_studio.get_camera().set_view(-35.0, -35.0, 240.0, shape.pos_mm)
	await _frames(2)
	for mode: StudioGizmo.Mode in [MOVE, ROTATE, SCALE]:
		_gizmo.set_mode(mode)
		for axis: int in 3:
			var tag: String = "%s %s" % [StudioGizmo.Mode.keys()[mode], "XYZ"[axis]]
			for is_canceled: bool in [true, false]:
				_now_msec += 5000
				await _frames(1)
				var before: Dictionary = shape.to_dict()
				var old: StudioShape = StudioShape.from_dict(before)
				var steps: int = _steps()
				var builds: int = _control.get_build_count()
				var grip: Vector3 = _get_free_grip(axis)
				var middle: Vector3 = _gizmo.get_middle_mm()
				var along: Vector3 = _gizmo.get_axis_direction(axis)
				var to: Vector3 = middle + (grip - middle).rotated(along, deg_to_rad(32.0)) if mode == ROTATE else grip + along * 7.2
				_press(_to_screen(grip), true)
				_check_eq(tag + ": held", _gizmo.get_dragged_axis(), axis)
				for i: int in range(1, 5):
					_move_mouse(_to_screen(grip.lerp(to, i / 4.0)), MOUSE_BUTTON_MASK_LEFT)
				_check(tag + ": it follows", shape.to_dict() != before and _control.get_build_count() == builds and _control.is_proxy_shown("base"))
				if is_canceled:
					_push_key(KEY_ESCAPE)
					_press(_to_screen(to), false)
					_check(tag + ": Esc takes it back", shape.to_dict() == before and _steps() == steps and not _gizmo.is_dragging() and not _hud.is_pause_open())
					continue
				_press(_to_screen(to), false)
				_check_eq(tag + ": one step", _steps(), steps + 1)
				_check(tag + ": the solids are new", _control.get_build_count() > builds and not _control.is_rebuild_pending())
				if mode == MOVE:
					_check_f(tag + ": 7 whole steps of 1 mm", (shape.pos_mm - old.pos_mm)[axis], 7.0)
					_check_f(tag + ": nowhere else", (shape.pos_mm - old.pos_mm).length(), 7.0)
				elif mode == SCALE:
					_check_f(tag + ": 7 mm larger", (shape.size_mm - old.size_mm)[axis], 7.0)
					_check_f(tag + ": only on the side with the handle", shape.pos_mm.distance_to(old.pos_mm), 3.5)
				else:
					var turned: float = rad_to_deg((shape.get_basis() * old.get_basis().inverse()).get_rotation_quaternion().get_angle())
					_check_f(tag + ": a step of 15 degrees", turned, 30.0, 0.01)
				_check("Undo", _workshop.call("undo"))
				shape = _control.get_selected_shape()
				_check_eq(tag + ": Undo", shape.to_dict(), before)
	# Shift for small steps
	_gizmo.set_mode(MOVE)
	var from_mm: float = shape.pos_mm.y
	var top: Vector3 = _gizmo.get_grip_mm(1)
	_press(_to_screen(top), true)
	_move_mouse(_to_screen(top + Vector3(0.0, 2.3, 0.0)), MOUSE_BUTTON_MASK_LEFT, true)
	_check_f("Shift: 0.25 mm", shape.pos_mm.y - from_mm, 2.25)
	_press(_to_screen(top), true, MOUSE_BUTTON_RIGHT)
	_press(_to_screen(top), false, MOUSE_BUTTON_RIGHT)
	_press(_to_screen(top), false)
	_check_f("The right button takes it back", shape.pos_mm.y, from_mm, 0.0)
	await _exit()


## Late solids are the same as those that are built directly.
func _test_rebuild() -> void:
	await _load(ROBOT)
	await _enter()
	_control.flush_rebuild()
	var builds: int = _control.get_build_count()
	var jaw: StudioShape = _find("Jaw")
	for i: int in 8:
		jaw.pos_mm += Vector3(-0.25, 0, 0)
		_control.document_changed(false)
	_check("Changes in a row wait", _control.is_rebuild_pending() and _control.get_build_count() == builds)
	_check("Until someone needs them", _control.flush_rebuild() and _control.get_build_count() == builds + 1 and not _control.is_rebuild_pending())
	var direct: CsgEnclosureBuilder = CsgEnclosureBuilder.build(_doc(), _control.get_layout())
	_check("Flushed: the same as built directly", _control.get_solid().base_triangles_mm == direct.base_triangles_mm and _control.get_solid().lid_triangles_mm == direct.lid_triangles_mm)
	jaw.pos_mm += Vector3(1.0, 0, 0)
	_control.document_changed(false)
	await create_timer(EnclosureStudioController.REBUILD_DELAY_SEC + 0.15).timeout
	await _frames(2)
	_check("Or for a rest", not _control.is_rebuild_pending() and _control.get_build_count() == builds + 2)
	direct = CsgEnclosureBuilder.build(_doc(), _control.get_layout())
	_check("Rested: the same as built directly", _control.get_solid().base_triangles_mm == direct.base_triangles_mm)
	_check("Nothing left to do", not _control.flush_rebuild())
	await _exit()


# ---------------------------------------------------------------------------
# Controls
# ---------------------------------------------------------------------------
func _test_typing() -> void:
	await _load(ROBOT)
	await _enter()
	_control.select_shape(_find("Brow").id)
	await _frames(2)
	var inspector: StudioInspector = _hud.get_studio_ui().get_inspector()
	for field: LineEdit in [inspector.get_name_field(), inspector.get_axis_spinbox("pos_mm", 0).get_line_edit(), inspector.get_axis_spinbox("size_mm", 2).get_line_edit()]:
		field.grab_focus()
		_check("Typing", _studio.is_text_input_focused() and _inter.is_text_input_focused())
		var before: Array = [_doc().to_dict(), _gizmo.get_mode(), _steps(), _control.get_selected_id()]
		for code: Key in [KEY_G, KEY_R, KEY_S, KEY_P, KEY_DELETE]:
			_push_key(code)
		_push_key(KEY_D, true)
		_check_eq("Keys are letters", [_doc().to_dict(), _gizmo.get_mode(), _steps(), _control.get_selected_id()], before)
		_push_key(KEY_ESCAPE)
		_check("Esc leaves the field and takes it back", not _studio.is_text_input_focused() and _doc().to_dict() == before[0] and not _hud.is_pause_open())
	_push_key(KEY_S)
	_check_eq("Then they are keys again", _gizmo.get_mode(), SCALE)
	var count: int = _doc().shapes.size()
	_push_key(KEY_D, true)
	_check("Ctrl+D copies", _doc().shapes.size() == count + 1 and _control.get_selected_shape().name == "Brow copy")
	_push_key(KEY_DELETE)
	_check("Delete deletes the copy", _doc().shapes.size() == count and _find("Brow copy") == null and _find("Brow") != null)
	await _exit()


func _test_bars() -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1600, 900)]:
		root.size = size
		await _load(ROBOT)
		_workshop.call("set_simulation_running", true)
		await _frames()
		var needed: float = (_hud.find_child("TopBarMargin", true, false) as Control).get_combined_minimum_size().x
		_check("%s: the top bar needs %.0f px" % [size, needed], needed > 0.0 and needed <= TOP_BAR_LIMIT_PX)
		_workshop.call("set_simulation_running", false)
		await _enter()
		needed = _bar.get_combined_minimum_size().x
		_check("%s: the bar of the Studio needs %.0f px" % [size, needed], needed > 0.0 and needed <= TOP_BAR_LIMIT_PX)
		var window: Rect2 = _bar.get_viewport_rect()
		for control: Control in [_bar, _library, _hud.get_studio_ui().get_inspector()]:
			_check("%s: %s is inside of the window" % [size, control.name], control.is_visible_in_tree() and window.grow(0.5).encloses(control.get_global_rect()))
		_check("%s: the panels leave room" % size, _library.get_global_rect().end.x < _hud.get_studio_ui().get_inspector().get_global_rect().position.x)
		await _exit()
	root.size = Vector2i(1920, 1080)
	await _frames()


# ---------------------------------------------------------------------------
# Undo and project files
# ---------------------------------------------------------------------------
## From the plain box to a custom one, every step back and forth, twice.
func _test_history() -> void:
	await _load(GADGET)
	await _enter()
	var states: Array[Dictionary] = [_settings()]
	var id: Callable = func() -> String: return _control.get_selected_id()
	var actions: Dictionary = {
		"Add": func() -> void: _editor.add_primitive("wedge"),
		"Size": func() -> void: _editor.set_value(id.call(), "size_mm", Vector3(40, 14, 22)),
		"Place": func() -> void: _editor.set_value(id.call(), "pos_mm", Vector3(9, 7, 50)),
		"Copy": func() -> void: _push_key(KEY_D, true),
		"Mirror X": func() -> void: _editor.mirror_shape(id.call(), "x"),
		"Mirror Z": func() -> void: _editor.mirror_shape(id.call(), "z"),
		"Up": func() -> void: _editor.reorder_shape(id.call(), -1),
		"Down": func() -> void: _editor.reorder_shape(id.call(), 1),
		"Hollow": func() -> void: _editor.hollow_shape(id.call()),
		"Hole": func() -> void: _editor.set_value(_doc().shapes[0].id, "operation", "hole"),
		"Layer": func() -> void: _editor.set_value(id.call(), "layer", "lid"),
		"Hide": func() -> void: _editor.set_value(id.call(), "visible", false),
		"Standoffs": func() -> void: _library.get_standoffs_check().button_pressed = false,
		"Openings": func() -> void: _library.get_cutouts_check().button_pressed = false,
		"Color": func() -> void: _editor.set_color_preset("signal_amber"),
		"Delete": func() -> void: _push_key(KEY_DELETE),
		"Auto-Box": func() -> void: _editor.start_from_auto_box(),
	}
	for label: String in actions:
		_now_msec += 5000
		var steps: int = _steps()
		actions[label].call()
		_check(label + " changes something", _settings() != states[-1])
		_check_eq(label + " is one step", _steps(), steps + 1)
		states.append(_settings())
	for turn: int in 2:
		for i: int in range(states.size() - 2, -1, -1):
			_push_key(KEY_Z, true)
			_check_eq("Undo to %d" % i, _settings(), states[i])
		_check("As if nothing was built", _panel.get_settings().studio == null and not _panel.get_settings().is_studio_mode())
		for i: int in range(1, states.size()):
			_push_key(KEY_Y, true)
			_check_eq("Redo to %d" % i, _settings(), states[i])
	_control.flush_rebuild()
	for layer: String in LAYERS:
		_check_solid("In the end, " + layer, _control.get_solid(), layer)
	await _exit()


## In the Studio, Undo stops at the last change of the bench. On the bench it goes through everything.
func _test_undo_border() -> void:
	await _load(ROBOT)
	var start: Dictionary = _get_project()
	_now_msec += 5000
	_inter.select_component(_part(LED))
	_push_key(KEY_DELETE)
	await _frames(2)
	_check("The LED is deleted on the bench", _part(LED) == null)
	var parts: int = _inter.get_placed_components().size()
	await _enter()
	_check("Nothing to undo in the Studio", _bar.get_undo_button().disabled and not _workshop.call("undo"))
	var shapes: Dictionary = _doc().to_dict()
	_editor.add_primitive("dome")
	_check("Its own change can be undone", not _bar.get_undo_button().disabled)
	_push_key(KEY_Z, true)
	_push_key(KEY_Z, true)
	_check("Undo ends at the bench", _doc().to_dict() == shapes and _inter.get_placed_components().size() == parts and _bar.get_undo_button().disabled)
	_push_key(KEY_Y, true)
	_check("Redo", _doc().to_dict() != shapes)
	await _exit()
	_check("On the bench: the dome", _workshop.call("undo") and _doc().to_dict() == shapes and _inter.get_placed_components().size() == parts)
	_check("And the LED is back", _workshop.call("undo") and _inter.get_placed_components().size() == parts + 1)
	await _frames(2)
	_check_eq("As it was opened", _sort_parts(_get_project()), _sort_parts(start))


## Parts and wires that came back with Undo are at the end of the list.
static func _sort_parts(project: Dictionary) -> Dictionary:
	for key: String in ["components", "wires"]:
		(project[key] as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return JSON.stringify(a) < JSON.stringify(b))
	return project


func _test_round_trip() -> void:
	await _load(ROBOT)
	await _enter()
	_editor.active_layer = "lid"
	_editor.add_primitive("tube")
	_editor.set_value(_control.get_selected_id(), "pos_mm", Vector3(-15.125, 68.0, 7.333))
	_editor.set_value(_control.get_selected_id(), "size_mm", Vector3(12, 4, 12))
	_editor.active_layer = "base"
	_editor.set_value(_find("Antenna left").id, "locked", true)
	await _exit()
	_control.flush_rebuild()
	var project: Dictionary = _get_project()
	var poses: Array = _get_poses()
	var solids: Array = [_control.get_solid().base_triangles_mm, _control.get_solid().lid_triangles_mm]
	var saved: Dictionary = _workshop.call("save_project", "head")
	_check("Saved", saved["ok"])
	var enclosure: Dictionary = _read(saved["path"])["enclosure"]
	_check_eq("Schema", int(_read(saved["path"])["schema_version"]), 1)
	_check("Mode and shapes are in the file", enclosure["enclosure_mode"] == "studio" and enclosure["studio"]["shapes"].size() == _read(ROBOT)["enclosure"]["studio"]["shapes"].size() + 1)
	for way: String in ["Load", "Main menu"]:
		await _load(GADGET)
		_check("Another project has no shapes", _panel.get_settings().studio == null and _doc().shapes.is_empty() and not _preview.is_studio_shown())
		if way == "Load":
			await _load(saved["path"])
		else:
			var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate()
			root.add_child(menu)
			_check("The menu queues it", menu.call("open_project_path", saved["path"], false))
			_close(menu)
			_close(_workshop)
			await _open_workshop()
		_control.flush_rebuild()
		var again: Dictionary = _get_project()
		for key: String in ["components", "wires", "enclosure"]:
			_check_eq("%s: %s" % [way, key], again[key], project[key])
		_check_eq(way + ": the parts are where they were", _get_poses(), poses)
		_check(way + ": the same solids", [_control.get_solid().base_triangles_mm, _control.get_solid().lid_triangles_mm] == solids)
		_check(way + ": on the bench, nothing to undo", _preview.is_studio_shown() and _preview.visible and _steps() == 0 and not _workshop.call("is_studio_active"))


## 01 to 09 are as they were, with a plain box or none. 10 has its own.
func _test_all_examples() -> void:
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_check_eq("Built-in examples", examples.size(), EXAMPLE_COUNT)
	for example: Dictionary in examples:
		var tag: String = example["file_name"]
		var file: Dictionary = _read(example["path"])
		var is_robot: bool = example["path"] == ROBOT
		await _load(example["path"])
		var settings: EnclosureSettings = _panel.get_settings()
		_check_eq(tag + ": box of the Studio", [settings.is_studio_mode(), settings.studio != null, _preview.is_studio_shown()], [is_robot, is_robot, is_robot])
		_check_eq(tag + ": keys of the Studio in the file", [file.get("enclosure", {}).has("studio"), file.get("enclosure", {}).has("enclosure_mode")], [is_robot, is_robot])
		_check_eq(tag + ": everything is there", [_inter.get_placed_components().size(), _inter.get_wire_manager().get_wire_count()], [file["components"].size(), file["wires"].size()])
		var before: Dictionary = _get_project()
		await _enter()
		await _exit()
		_check_eq(tag + ": a look into the Studio changes nothing", _get_project(), before)
		var again: Dictionary = _read(_workshop.call("save_project", "again")["path"])
		for key: String in ["schema_version", "components", "wires", "enclosure"]:
			_check_eq("%s: %s in the saved file" % [tag, key], again.get(key), file.get(key))
		_workshop.set_process(false)
		_check(tag + ": starts", _workshop.call("set_simulation_running", true))
		_step(0.5)
		var sim: CircuitSimulator = _workshop.call("get_simulator")
		_check(tag + ": no faults", not sim.has_short_circuit() and not sim.has_overcurrent() and not _hud.get_code_editor_panel().get_serial_text().contains("[ERROR]"))
		_workshop.call("set_simulation_running", false)
		_workshop.set_process(true)


# ---------------------------------------------------------------------------
# .stl files
# ---------------------------------------------------------------------------
## Exports one file and reads it back.
func _check_stl(tag: String, target: Target) -> Dictionary:
	var path: String = WORK_DIR.path_join("test%s" % StlExporter.FILE_SUFFIXES[target])
	var result: Dictionary = _workshop.call("export_enclosure", target, path)
	_check("%s: %s" % [tag, result["error"]], result["ok"])
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	_check_eq(tag + ": size of the file", bytes.size(), 84 + 50 * bytes.decode_u32(80))
	var parsed: Dictionary = StlExporter.parse_binary_stl(bytes)
	_check(tag + ": can be read", parsed["ok"] and parsed["triangles"] == result["triangles"])
	var corners: PackedVector3Array = parsed["triangles_mm"]
	var stats: Dictionary = _inspect(corners)
	_check_eq(tag + " [open, non-manifold, flat]", stats["faults"], [0, 0, 0])
	_check_eq(tag + ": bodies", stats["shells"], 2 if target == Target.PLATE else 1)
	_check("%s: volume %.1f mm3" % [tag, stats["volume"]], stats["volume"] > 1000.0)
	_check_eq(tag + ": lies on the bed", stats["box"].position.z, 0.0)
	var wrong: int = 0
	for i: int in parsed["normals"].size():
		var out: Vector3 = (corners[i * 3 + 1] - corners[i * 3]).cross(corners[i * 3 + 2] - corners[i * 3]).normalized()
		wrong += int((parsed["normals"][i] as Vector3).distance_to(out) > 0.001)
	_check_eq(tag + ": normals that do not fit", wrong, 0)
	print("  %s: %d triangles, %s mm, %.1f mm3" % [tag, parsed["triangles"], stats["box"].size, stats["volume"]])
	stats["corners"] = corners
	return stats


func _check_files(tag: String) -> void:
	var files: Dictionary = {}
	for target: Target in [Target.BASE, Target.LID, Target.PLATE]:
		files[target] = _check_stl("%s %s" % [tag, Target.keys()[target]], target)
	var solid: CsgEnclosureBuilder = _control.get_solid()
	var turns: Dictionary = { Target.BASE: "base", Target.LID: "lid" }
	for target: Target in turns:
		var box: AABB = _inspect(solid.get_triangles_mm(turns[target]))["box"]
		_check_v("%s %s: 1:1 in mm" % [tag, turns[target]], files[target]["box"].size, Vector3(box.size.x, box.size.z, box.size.y), 0.0015)
	_check_f(tag + ": the plate has both", files[Target.PLATE]["volume"], files[Target.BASE]["volume"] + files[Target.LID]["volume"], 1.0)
	var plate: PackedVector3Array = files[Target.PLATE]["corners"]
	var count: int = (files[Target.BASE]["corners"] as PackedVector3Array).size()
	var base: AABB = _inspect(plate.slice(0, count))["box"]
	var lid: AABB = _inspect(plate.slice(count))["box"]
	_check_f(tag + ": 10 mm between the two", maxf(lid.position.x - base.end.x, base.position.x - lid.end.x), PLATE_GAP_MM)
	_check(tag + ": both on the bed", base.position.z == 0.0 and lid.position.z == 0.0)
	# Not mirrored: in the file, Z is up and Y is the back
	var back: PackedVector3Array = []
	var shift: AABB = _inspect(solid.base_triangles_mm)["box"]
	var center := Vector3(shift.get_center().x, shift.position.y, shift.get_center().z)
	for corner: Vector3 in files[Target.BASE]["corners"]:
		back.append(Vector3(corner.x, corner.z, -corner.y) + center)
	var hit: int = 0
	for cutout: Dictionary in _control.get_layout().cutouts:
		if cutout["face"] != "top":
			var out: Vector3 = OUT[cutout["face"]]
			hit += _count_hits(back, cutout["pos_mm"] + out, cutout["pos_mm"] - out * 3.4)
	_check_eq(tag + ": the openings are where they belong", hit, 0)


func _test_export() -> void:
	await _load(ROBOT)
	_check_files("Robot")
	_check_v("Robot, on the bed", _check_stl("Robot base again", Target.BASE)["box"].size, Vector3(ROBOT_MM.x, ROBOT_MM.z, ROBOT_MM.y))
	var lid: Dictionary = _check_stl("Robot lid again", Target.LID)
	_check_v("Its lid", lid["box"].size, Vector3(ROBOT_LID_MM.x, ROBOT_LID_MM.z, ROBOT_LID_MM.y))
	# Turned over: the flat outside is on the bed, so it needs no supports
	var on_bed_mm2: float = 0.0
	var corners: PackedVector3Array = lid["corners"]
	for i: int in range(0, corners.size(), 3):
		if maxf(corners[i].z, maxf(corners[i + 1].z, corners[i + 2].z)) == 0.0:
			on_bed_mm2 += (corners[i + 1] - corners[i]).cross(corners[i + 2] - corners[i]).length() * 0.5
	_check("It lies on its flat side: %.0f mm2" % on_bed_mm2, on_bed_mm2 > 3500.0)
	# A change from a moment ago is in the file
	await _enter()
	# Turned by 90 degrees, so that its Z goes to the left
	_find("Jaw").size_mm.z += 3.0
	_find("Jaw").pos_mm.x -= 1.5
	_control.document_changed(false)
	_check("Something waits", _control.is_rebuild_pending())
	_check_f("It is in the file", _check_stl("With a change that waits", Target.BASE)["box"].size.x, ROBOT_MM.x + 3.0)
	await _exit()
	# Everything at once
	var project: Dictionary = _read(GADGET)
	project["enclosure"]["enclosure_mode"] = "studio"
	project["enclosure"]["studio"] = _make_stress(_solve(GADGET)).to_dict()
	var file := FileAccess.open(WORK_DIR.path_join("stress.microlab.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(project))
	file.close()
	await _load(WORK_DIR.path_join("stress.microlab.json"))
	_check_files("Stress")
