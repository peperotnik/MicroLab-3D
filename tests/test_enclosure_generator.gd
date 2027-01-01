extends SceneTree
## Enclosure generator, end to end: from the openings in the part files to the .stl files of example 09, and the whole way
## through the app with it. The checks of the solids do not use EnclosureMeshValidator: they read the files back and
## compare corners exactly, as a slicer does.
## Run: godot --headless --path . --script res://tests/test_enclosure_generator.gd
## Exit code 0 = all passed, 1 = failure.

const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const MENU_SCENE: String = "res://scenes/main/main_menu.tscn"
const WORK_DIR: String = "user://test_enclosure_generator"
const GADGET: String = "09_perfboard_oled_enclosure_gadget"
const ROBOT: String = "10_studio_robo_head_hcsr04"
## An older gadget with every part soldered to its perfboard. Its USB port is 10.1 mm behind the wall.
const FLAT_GADGET: String = "res://tests/fixtures/flat_gadget.microlab.json"
const EXAMPLE_COUNT: int = 20
const BOARD: String = "perfboard_50x70"
const C3: String = "esp32_c3_supermini"
const OLED: String = "oled_ssd1306_096"
const BUTTON: String = "button_tactile_6mm"
const LED: String = "led_5mm_red"
const R220: String = "resistor_220"
const SWITCH: String = "switch_toggle"
const MAT_Y_MM: float = 753.0
const TOP_BAR_LIMIT_PX: float = 1600.0
const PLATE_GAP_MM: float = 10.0
const LIP_THICKNESS_MM: float = 1.6
const SCREW_FLOOR_MM: float = 1.2
## The parts of the gadget that are fixed to the lid.
const ON_LID: Array = [OLED, BUTTON, LED, SWITCH]
const PIN_KEYS: Array = [["from_instance_id", "from_pin_id"], ["to_instance_id", "to_pin_id"]]
const TARGETS: Array = [StlExporter.Target.BASE, StlExporter.Target.LID, StlExporter.Target.PLATE]
## Part -> "kind face" of its openings, sorted.
const OPENINGS: Dictionary = {
	"arduino_nano": ["usb left"],
	"arduino_uno": ["mounting bottom", "mounting bottom", "mounting bottom", "mounting bottom", "power_jack left", "usb left"],
	"battery_9v": ["battery bottom"], "battery_aa_1v5": ["battery bottom"], "breadboard_830": [], BUTTON: ["button top"], "buzzer_piezo_5v": ["sound top"],
	"capacitor_ceramic": ["mounting bottom"], "capacitor_electrolytic": ["mounting bottom"], "diode_1n4007": ["mounting bottom"],
	"transistor_npn_2n2222": ["mounting bottom"], "mosfet_n_irlz44n": ["mounting back"], "relay_5v_spdt": ["mounting bottom"],
	C3: ["usb left"], "esp32_s3_devkitc": ["usb left", "usb left"], "esp32_wroom_32": ["usb left"], LED: ["led top"],
	"led_5mm_rgb": ["led top"], OLED: ["display top"], BOARD: [], "potentiometer_10k": ["shaft top"],
	"power_supply_5v": ["power_jack left", "usb left"], "power_supply_bench": [], "resistor_10k": [], R220: [], "sensor_ds18b20": ["sensor top"],
	"sensor_hcsr04": ["sensor top", "sensor top"], "joystick_ky023": ["shaft top"], "sensor_ldr": ["sensor top"], "sensor_pir_hc_sr501": ["sensor top"], "motor_dc_3_6v": ["shaft top"],
	"ws2812b_strip_8": ["display top"], "display_7seg_1digit": ["display top"],
	"led_matrix_8x8": ["display top"], "display_7seg_4digit_tm1637": ["display top"], "ws2812b_ring_12": ["display top"],
	"lcd_16x2_i2c": ["display top"], "tft_spi_160x128": ["display top"],
	"rotary_encoder_ky040": ["shaft top"], "keypad_4x4": ["button top"],
	"sensor_dht22": ["sensor front"], "sensor_mpu6050": [], "driver_l298n": [],
	"driver_uln2003": [], "stepper_28byj48": ["shaft top"],
	"servo_sg90": ["servo top"], "stm32_bluepill": ["usb left"],
	SWITCH: ["switch top"],
}
## Every connection of the gadget. Nothing else may be joined.
const NETS: Array = [
	["%s GND" % C3, "%s GND" % OLED, "%s 2A" % BUTTON, "%s 2B" % BUTTON, "%s K" % LED],
	["%s 3V3" % C3, "%s VCC" % OLED], ["%s GPIO9_SCL" % C3, "%s SCL" % OLED], ["%s GPIO7_CS" % C3, "%s SDA" % OLED],
	["%s GPIO0_ADC" % C3, "%s 1A" % BUTTON, "%s 1B" % BUTTON], ["%s GPIO3_ADC" % C3, "%s LEAD_A" % R220],
	["%s LEAD_B" % R220, "%s 2" % SWITCH], ["%s 1" % SWITCH, "%s A" % LED],
]

var _registry := ComponentRegistry.new()
var _checks: int = 0
var _failures: int = 0
var _started: bool = false
var _log := Log.new()
var _workshop: Node3D
var _hud: WorkshopHUD
var _panel: EnclosurePanel
var _preview: EnclosurePreview
var _inter: WorkbenchInteraction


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
	# Data, layout and solids
	_test_part_files()
	_test_varied_boxes()
	_test_gadget_file()
	_test_gadget_bodies()
	_test_gadget_nets()
	_test_gadget_layout()
	_test_gadget_stl()
	# The app
	await _test_open_project_panel()
	await _test_menu_to_gadget()
	await _test_live()
	await _test_sketch_end()
	await _test_typing()
	await _test_undo()
	await _test_seat_keeps_pose()
	await _test_save_and_menu()
	await _test_breadboard()
	await _test_top_bar()
	await _close_workshop()
	await _test_older_examples()

	_clear_work_dir()
	for i: int in 3:
		await process_frame
	_check_eq("No orphan nodes", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	_check_eq("No warnings or errors", _log.lines, PackedStringArray())
	OS.remove_logger(_log)
	if _failures == 0:
		print("=== Enclosure Generator Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Enclosure Generator Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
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


func _check_f(label: String, actual: float, expected: float, tolerance: float = 0.002) -> void:
	_check("%s: %f, expected %f" % [label, actual, expected], absf(actual - expected) <= tolerance)


func _frames(count: int = 3) -> void:
	for i: int in count:
		await process_frame


func _clear_work_dir() -> void:
	if not DirAccess.dir_exists_absolute(WORK_DIR):
		return
	for file: String in DirAccess.get_files_at(WORK_DIR):
		DirAccess.remove_absolute(WORK_DIR.path_join(file))
	DirAccess.remove_absolute(WORK_DIR)


static func _get_example_path(stem: String) -> String:
	return ProjectSerializer.EXAMPLES_DIR.path_join(stem + ProjectSerializer.FILE_EXTENSION)


func _read_project(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _solve_gadget(values: Dictionary = {}) -> EnclosureLayout:
	var project: Dictionary = _read_project(_get_example_path(GADGET))
	var raw: Dictionary = project["enclosure"]["params"]
	raw.merge(values, true)
	return EnclosureLayout.solve(project, _registry, EnclosureParams.from_dict(raw))


# ---------------------------------------------------------------------------
# Part files
# ---------------------------------------------------------------------------
func _test_part_files() -> void:
	var parts: Array[ComponentData] = _registry.get_all()
	_check_eq("Parts", parts.size(), 48)
	for data: ComponentData in parts:
		_check(data.id + " is in the list", OPENINGS.has(data.id))
		var found: Array = []
		for cutout: Dictionary in data.enclosure_cutouts:
			found.append("%s %s" % [cutout["kind"], cutout["face"]])
			var size_mm: Vector2 = cutout["size_mm"] if cutout["shape"] == "rect" else Vector2.ONE * float(cutout["diameter_mm"])
			_check("%s %s has a size" % [data.id, found[-1]], size_mm.x >= 2.0 and size_mm.y >= 2.0 and size_mm.x <= 80.0)
			var pos_mm: Vector3 = cutout["pos_mm"]
			var half: Vector3 = data.dimensions_mm * 0.5
			_check("%s %s is at the part" % [data.id, found[-1]],
				absf(pos_mm.x) <= half.x + 0.01 and absf(pos_mm.z) <= half.z + 0.01 and pos_mm.y >= 0.0
				and pos_mm.y <= data.dimensions_mm.y + 0.01)
			if cutout["face"] == "left":
				_check_f("%s %s is at its left edge" % [data.id, found[-1]], pos_mm.x, -half.x, 0.7)
		found.sort()
		_check_eq(data.id + " openings", found, OPENINGS.get(data.id))
	var board: ComponentData = _registry.get_component(BOARD)
	_check_eq("Mounting holes", Array(board.mounting_holes["positions_mm"]),
		[Vector2(-21.5, -31.5), Vector2(21.5, -31.5), Vector2(-21.5, 31.5), Vector2(21.5, 31.5)])
	_check_f("Their diameter", board.mounting_holes["diameter_mm"], 3.2, 0.0001)


# ---------------------------------------------------------------------------
# Solids, read back from the files
# ---------------------------------------------------------------------------
## Counts edges by their exact corners. { "open", "bad", "flat", "volume", "shells", "box" }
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
		if (corners[i + 1] - corners[i]).cross(corners[i + 2] - corners[i]).length() < 0.000002:
			flat += 1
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
	return { "open": open, "bad": bad, "flat": flat, "volume": volume, "shells": shells, "box": box }


static func _root(parents: PackedInt32Array, id: int) -> int:
	while parents[id] != id:
		parents[id] = parents[parents[id]]
		id = parents[id]
	return id


## Exports one file, reads it back and checks everything that a slicer needs. Returns the corners.
func _export_and_check(tag: String, layout: EnclosureLayout, target: StlExporter.Target) -> PackedVector3Array:
	var path: String = WORK_DIR.path_join("solid" + StlExporter.FILE_SUFFIXES[target])
	var result: Dictionary = StlExporter.new(layout).export_stl(target, path)
	tag += StlExporter.FILE_SUFFIXES[target]
	_check("%s is written: %s" % [tag, result["error"]], result["ok"])
	if not result["ok"]:
		return PackedVector3Array()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	DirAccess.remove_absolute(path)
	var parsed: Dictionary = StlExporter.parse_binary_stl(bytes)
	_check(tag + " is a binary .stl", parsed["ok"] and bytes.size() == 84 + 50 * bytes.decode_u32(80))
	var corners: PackedVector3Array = parsed["triangles_mm"]
	var normals: PackedVector3Array = parsed["normals"]
	var turned: int = 0
	for i: int in normals.size():
		var out: Vector3 = (corners[i * 3 + 1] - corners[i * 3]).cross(corners[i * 3 + 2] - corners[i * 3]).normalized()
		turned += int(normals[i].distance_to(out) > 0.00001)
	_check_eq(tag + " normals that do not fit their corners", turned, 0)
	var stats: Dictionary = _inspect(corners)
	_check_eq(tag + " [open, non-manifold, flat]", [stats["open"], stats["bad"], stats["flat"]], [0, 0, 0])
	_check_eq(tag + " shells", stats["shells"], 2 if target == StlExporter.Target.PLATE else 1)
	_check("%s volume %.1f mm³" % [tag, stats["volume"]], stats["volume"] > 1000.0)
	var box: AABB = stats["box"]
	_check_eq(tag + " lowest Z", box.position.z, 0.0)
	var lid_mm: float = layout.params.lid_thickness_mm + (layout.params.lid_lip_height_mm if layout.params.has_lid_lip() else 0.0)
	var base_mm: float = layout.outer_size_mm.y - layout.params.lid_thickness_mm
	var size := Vector3(layout.outer_size_mm.x, layout.outer_size_mm.z, lid_mm if target == StlExporter.Target.LID else base_mm)
	if target == StlExporter.Target.PLATE:
		size.x = size.x * 2.0 + PLATE_GAP_MM
	_check("%s size %s, expected %s" % [tag, box.size, size], box.size.distance_to(size) < 0.003)
	return corners


## Openings of a face in the file: the bounds of each ring of corners that is not the outline of the face.
## `axis` is the axis across the face, at `at_mm`. Rects are X / Y, or Y / Z for the left and right.
static func _measure_openings(corners: PackedVector3Array, axis: Vector3.Axis, at_mm: float) -> Array[Rect2]:
	# Edges between a triangle of the face and a wall go around the outline and the openings
	var border: Dictionary = {}
	for i: int in range(0, corners.size(), 3):
		if absf(corners[i][axis] - at_mm) + absf(corners[i + 1][axis] - at_mm) + absf(corners[i + 2][axis] - at_mm) > 0.003:
			continue
		for j: int in 3:
			var from: Vector3 = corners[i + j]
			var to: Vector3 = corners[i + (j + 1) % 3]
			if border.has([to, from]):
				border.erase([to, from])
			else:
				border[[from, to]] = true
	var next: Dictionary = {}
	for edge: Array in border:
		next[edge[0]] = edge[1]
	var rects: Array[Rect2] = []
	while not next.is_empty():
		var at: Vector3 = next.keys()[0]
		var rect := Rect2(_flatten(at, axis), Vector2.ZERO)
		while next.has(at):
			var to: Vector3 = next[at]
			next.erase(at)
			at = to
			rect = rect.expand(_flatten(at, axis))
		rects.append(rect)
	rects.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.get_area() > b.get_area())
	return rects.slice(1)


static func _flatten(point: Vector3, axis: Vector3.Axis) -> Vector2:
	return Vector2(point.y, point.z) if axis == Vector3.AXIS_X else Vector2(point.x, point.y)


## Whether an opening of this size is there, in the coordinates of the file.
static func _has_opening(found: Array[Rect2], middle: Vector2, size: Vector2) -> bool:
	return found.any(func(rect: Rect2) -> bool:
		return rect.get_center().distance_to(middle) < 0.01 and (rect.size - size).abs().length() < 0.01)


## Every opening of the walls and the lid is in the file, where its part has it, and larger by the clearance.
func _check_openings(tag: String, layout: EnclosureLayout, base: PackedVector3Array, lid: PackedVector3Array) -> void:
	var outer: Vector3 = layout.outer_size_mm
	var by_face: Dictionary = {
		"left": _measure_openings(base, Vector3.AXIS_X, outer.x * -0.5), "right": _measure_openings(base, Vector3.AXIS_X, outer.x * 0.5),
	}
	by_face["top"] = _measure_openings(lid, Vector3.AXIS_Z, 0.0)
	for part: Dictionary in layout.panel_parts:
		var source: Dictionary = _registry.get_component(part["component_id"]).enclosure_cutouts[0]
		var at: Vector3 = (source["pos_mm"] as Vector3).rotated(Vector3.UP, deg_to_rad(part["rot_deg"])) + part["pos_mm"]
		var size: Vector2 = source["size_mm"] if source["shape"] == "rect" else Vector2.ONE * float(source["diameter_mm"])
		_check("%s: opening of %s in the lid" % [tag, part["instance_id"]], part["face"] == "top"
			and _has_opening(by_face["top"], Vector2(at.x, at.z), size + Vector2.ONE * 2.0 * layout.params.clearance_mm))
	for part: Dictionary in layout.parts:
		var data: ComponentData = _registry.get_component(part["component_id"])
		for source: Dictionary in data.enclosure_cutouts:
			var turned: Vector3 = (source["pos_mm"] as Vector3).rotated(Vector3.UP, deg_to_rad(part["rot_deg"])) + part["pos_mm"]
			var size: Vector2 = (source["size_mm"] if source["shape"] == "rect" else Vector2.ONE * float(source["diameter_mm"])) + Vector2.ONE * 2.0 * layout.params.clearance_mm
			var label: String = "%s: %s of %s" % [tag, source["kind"], part["instance_id"]]
			if source["face"] == "top":
				if roundi(float(part["rot_deg"]) / 90.0) % 2 == 1:
					size = Vector2(size.y, size.x)
				# On the bed the lid is turned around X, so Z of the box is Y of the file
				_check(label, _has_opening(by_face["top"], Vector2(turned.x, turned.z), size))
			elif source["face"] == "left" and roundi(float(part["rot_deg"]) / 90.0) % 2 == 0:
				var face: String = "left" if roundi(float(part["rot_deg"]) / 180.0) % 2 == 0 else "right"
				_check(label, _has_opening(by_face[face], Vector2(-turned.z, turned.y), size))


## What four round corners take from the area of a rectangle: each has 8 strips that touch the arc, so it turns by 10
## degrees nine times.
static func _get_corner_loss(radius_mm: float) -> float:
	return 4.0 * pow(maxf(radius_mm, 0.0), 2.0) * (1.0 - 9.0 * tan(deg_to_rad(5.0)))


## Area of the lip from below, and of the inside of the walls. Corners get smaller from the outside to the inside.
static func _get_lip_area(layout: EnclosureLayout) -> float:
	var outside := Vector2(layout.cavity_size_mm.x, layout.cavity_size_mm.z) - Vector2.ONE * layout.params.clearance_mm * 2.0
	var inside: Vector2 = outside - Vector2.ONE * LIP_THICKNESS_MM * 2.0
	var radius: float = layout.corner_r_mm - layout.params.wall_thickness_mm - layout.params.clearance_mm
	return outside.x * outside.y - _get_corner_loss(radius) - inside.x * inside.y + _get_corner_loss(radius - LIP_THICKNESS_MM)


## The rim below the lid is one closed ring of the full height and thickness.
func _check_lip(tag: String, layout: EnclosureLayout, lid: PackedVector3Array) -> void:
	var top_mm: float = layout.params.lid_thickness_mm + layout.params.lid_lip_height_mm
	var area_mm2: float = 0.0
	for i: int in range(0, lid.size(), 3):
		if minf(lid[i].z, minf(lid[i + 1].z, lid[i + 2].z)) > top_mm - 0.001:
			area_mm2 += (lid[i + 1] - lid[i]).cross(lid[i + 2] - lid[i]).length() * 0.5
	var outside := Vector2(layout.cavity_size_mm.x, layout.cavity_size_mm.z) - Vector2.ONE * layout.params.clearance_mm * 2.0
	var inside: Vector2 = outside - Vector2.ONE * LIP_THICKNESS_MM * 2.0
	_check_f(tag + " lip is a full ring", area_mm2, _get_lip_area(layout), 0.4)
	var holes: Array[Rect2] = _measure_openings(lid, Vector3.AXIS_Z, top_mm)
	_check(tag + " lip has one hole, its inside", holes.size() == 1 and holes[0].size.distance_to(inside) < 0.01)
	for opening: Rect2 in _measure_openings(lid, Vector3.AXIS_Z, 0.0):
		_check(tag + " openings stay inside of the lip", Rect2(inside * -0.5, inside).encloses(opening))


## A project with parts around a turned perfboard, on the bench at `at_mm`.
func _make_bench(board_deg: float, at_mm: Vector2) -> Dictionary:
	var project: Dictionary = _read_project(FLAT_GADGET)
	for part: Array in [["potentiometer_10k", Vector2(-10.0, -52.0), 0.0], ["sensor_hcsr04", Vector2(5.0, 52.0), 0.0], ["esp32_wroom_32", Vector2(-55.0, 14.0), 0.0]]:
		var beside: Vector3 = Vector3(part[1].x, 0.0, part[1].y).rotated(Vector3.UP, deg_to_rad(board_deg))
		project["components"].append({
			"instance_id": part[0], "component_id": part[0], "pos_mm": [beside.x + at_mm.x, MAT_Y_MM, beside.z + at_mm.y],
			"rot_y_deg": fposmod(board_deg + part[2], 360.0),
		})
	project["components"][0]["pos_mm"] = [at_mm.x, MAT_Y_MM, at_mm.y]
	project["components"][0]["rot_y_deg"] = board_deg
	return project


func _test_varied_boxes() -> void:
	var sizes: Array[Dictionary] = [
		{}, { "wall_thickness_mm": 1.6, "clearance_mm": 0.1, "standoff_height_mm": 3.0 },
		{ "wall_thickness_mm": 5.0, "clearance_mm": 1.2, "standoff_height_mm": 20.0, "vent_slots": true, "padding_mm": 9.0 },
		{ "wall_thickness_mm": 3.3, "clearance_mm": 0.7, "standoff_height_mm": 8.5, "vent_slots": true, "lid_lip_height_mm": 5.0 },
	]
	for i: int in sizes.size():
		var outer: Vector3 = Vector3.ZERO
		for turn: int in 4:
			var tag: String = "Sizes %d at %d°" % [i, turn * 90]
			var layout: EnclosureLayout = EnclosureLayout.solve(
				_make_bench(turn * 90.0, Vector2(37.0 * turn, -21.0 * turn)), _registry, EnclosureParams.from_dict(sizes[i]))
			_check(tag + " fits", layout.eligible and _has_only_usb_warnings(layout, ["esp32_c3_supermini_2", "esp32_wroom_32"] if i == 2 else ["esp32_c3_supermini_2"]))
			if turn == 0:
				outer = layout.outer_size_mm
			_check("%s: the same box %s" % [tag, layout.outer_size_mm], layout.outer_size_mm.distance_to(outer) < 0.01)
			_check_eq(tag + " parts", layout.parts.size(), 9)
			for part: Dictionary in layout.parts:
				var is_beside: bool = part["instance_id"] in ["potentiometer_10k", "sensor_hcsr04", "esp32_wroom_32"]
				_check(tag + ": %s" % part["instance_id"], part["on_board"] != is_beside
					and (not is_beside or is_equal_approx(part["pos_mm"].y, layout.params.floor_thickness_mm)))
			var base: PackedVector3Array = _export_and_check(tag, layout, StlExporter.Target.BASE)
			var lid: PackedVector3Array = _export_and_check(tag, layout, StlExporter.Target.LID)
			_export_and_check(tag, layout, StlExporter.Target.PLATE)
			if base.is_empty() or lid.is_empty():
				continue
			_check_openings(tag, layout, base, lid)
			_check_lip(tag, layout, lid)


# ---------------------------------------------------------------------------
# Example 09
# ---------------------------------------------------------------------------
func _test_gadget_file() -> void:
	var project: Dictionary = _read_project(_get_example_path(GADGET))
	var ids: Array = project["components"].map(func(part: Dictionary) -> String: return part["component_id"])
	_check_eq("Parts of the gadget", ids, [BOARD, C3, OLED, BUTTON, R220, LED, SWITCH])
	var board: Dictionary = project["components"][0]
	_check_eq("The board rests on the mat", float(board["pos_mm"][1]), MAT_Y_MM)
	_check("Solder: %d pads, %d bridges" % [board["solder_pads"].size(), board["solder_bridges"].size()],
		board["solder_pads"].size() > 80 and board["solder_bridges"].size() > 70)
	for part: Dictionary in project["components"].slice(1):
		if part["component_id"] in ON_LID:
			var place: Dictionary = part.get("panel_mount", {})
			_check("%s is on the lid: %s" % [part["component_id"], place], place.get("face") == "top" and not part.has("mount"))
			_check_eq(part["component_id"] + " has nothing else there", place.keys(), ["face", "u_mm", "v_mm", "rot_deg"])
			_check(part["component_id"] + " also has its place on the bench", float(part["pos_mm"][1]) == MAT_Y_MM and absf(float(part["pos_mm"][0])) > 40.0)
			continue
		_check(part["component_id"] + " is on the board", part["mount"]["host_id"] == board["instance_id"] and not part.has("panel_mount"))
		for hole: String in part["mount"]["holes"].values():
			_check("%s is soldered" % hole, board["solder_pads"].has(hole))
	# Ten wires come down from the lid, and one joins the GND pin of the ESP32-C3, which has no pad below it
	_check_eq("Wires", project["wires"].size(), 11)
	var pads: Dictionary = {}
	for wire: Dictionary in project["wires"]:
		_check("%s goes to a soldered pad of its own" % wire["from_pin_id"], wire["to_instance_id"] == board["instance_id"]
			and board["solder_pads"].has(wire["to_pin_id"]) and not pads.has(wire["to_pin_id"]))
		pads[wire["to_pin_id"]] = true
	var settings: EnclosureSettings = EnclosureSettings.from_dict(project["enclosure"])
	_check_eq("The box is closed around the circuit", [settings.preview_mode, settings.board_seated], [EnclosurePreview.Mode.SOLID, true])
	_check_eq("Nothing in the file is changed by the limits", JSON.parse_string(JSON.stringify(settings.to_dict())), project["enclosure"])
	var sketch: String = project["components"][1]["firmware_code"]
	_check("The sketch leaves GPIO8 alone", sketch.contains("#define SDA_PIN 7 ") and sketch.contains("#define SCL_PIN 9\n"))
	_check("And uses the pins that are wired", sketch.contains("#define BUTTON_PIN 0\n") and sketch.contains("#define LED_PIN 3\n"))


## No part is inside of another one, none sticks out of the board, and nothing is in front of the USB port.
func _test_gadget_bodies() -> void:
	var layout: EnclosureLayout = _solve_gadget()
	var areas: Dictionary = {}
	var usb: Rect2
	for part: Dictionary in layout.parts:
		var data: ComponentData = _registry.get_component(part["component_id"])
		var size := Vector2(data.dimensions_mm.x, data.dimensions_mm.z)
		if roundi(float(part["rot_deg"]) / 90.0) % 2 == 1:
			size = Vector2(size.y, size.x)
		areas[data.id] = Rect2(Vector2(part["pos_mm"].x, part["pos_mm"].z) - size * 0.5, size)
		if data.id == C3:
			usb = areas[data.id]
	for id: String in areas:
		_check(id + " is within the board", Rect2(-25.0, -35.0, 50.0, 70.0).encloses(areas[id]))
		_check(id + " is not in front of the port", id == C3 or areas[id].end.x < usb.end.x
			or areas[id].position.y >= usb.end.y or areas[id].end.y <= usb.position.y)
		for other: String in areas:
			_check("%s is clear of %s" % [id, other], id == other or not areas[id].intersects(areas[other]))
	_check_eq("Parts on the board and on the lid", [areas.size(), layout.panel_parts.size()], [2, ON_LID.size()])
	for part: Dictionary in layout.panel_parts:
		_check("%s hangs clear of the board: %.1f of %.1f mm" % [part["instance_id"], part["depth_mm"], part["free_mm"]], part["free_mm"] - part["depth_mm"] > 7.0)
		for other: Dictionary in layout.panel_parts:
			_check("%s is clear of %s" % [part["instance_id"], other["instance_id"]], part == other or not (part["area"] as Rect2).intersects(other["area"]))


func _test_gadget_nets() -> void:
	var project: Dictionary = _read_project(_get_example_path(GADGET))
	# Follows the solder by hand: pad or pin -> name of its net
	var joined: Array = project["components"][0]["solder_bridges"].duplicate()
	var ids: Dictionary = {}
	for part: Dictionary in project["components"]:
		ids[part["instance_id"]] = part["component_id"]
	for wire: Dictionary in project["wires"]:
		joined.append(PIN_KEYS.map(func(end: Array) -> String:
			return wire[end[1]] if ids[wire[end[0]]] == BOARD else "%s %s" % [ids[wire[end[0]]], wire[end[1]]]))
	for part: Dictionary in project["components"].slice(1):
		var data: ComponentData = _registry.get_component(part["component_id"])
		var holes: Dictionary = part.get("mount", {}).get("holes", {})
		for pin: String in holes:
			joined.append(["%s %s" % [data.id, pin], holes[pin]])
		for group: Array in data.internal_nets:
			joined.append(["%s %s" % [data.id, group[0]], "%s %s" % [data.id, group[1]]])
	var net: Dictionary = {}
	for pair: Array in joined:
		var a: String = net.get(pair[0], pair[0])
		var b: String = net.get(pair[1], pair[1])
		net[pair[0]] = a
		net[pair[1]] = b
		for key: String in net:
			if net[key] == b:
				net[key] = a
	var found: Dictionary = {}
	for key: String in net:
		if key.contains(" "):
			if not found.has(net[key]):
				found[net[key]] = []
			found[net[key]].append(key)
	var groups: Array = found.values().filter(func(group: Array) -> bool: return group.size() > 1)
	for group: Array in groups + [[]]:
		group.sort()
	var expected: Array = NETS.duplicate(true)
	for group: Array in expected:
		group.sort()
		_check("Joined by solder and wires: %s" % [group], groups.has(group))
	_check_eq("And nothing else", groups.size(), expected.size())


## The USB ports of these parts are too far behind their wall: that of the ESP32-C3 always, others where the padding is
## more than 6 mm. Nothing else is wrong.
func _has_only_usb_warnings(layout: EnclosureLayout, ids: Array) -> bool:
	var found: Array = []
	for warning: Dictionary in layout.warnings:
		if warning["code"] != EnclosureLayout.PORT_TOO_DEEP:
			return false
		found.append_array(Array(warning["instance_ids"]))
	return found == ids


func _test_gadget_layout() -> void:
	var layout: EnclosureLayout = _solve_gadget()
	_check("The box fits", layout.eligible)
	_check_eq("Without a single warning", layout.warnings, [] as Array[Dictionary])
	_check("Compact: %s" % layout.outer_size_mm, layout.outer_size_mm.x < 60.0 and layout.outer_size_mm.z < 80.0 and layout.outer_size_mm.y < 43.0)
	_check_eq("Round corners as large as asked for", [layout.params.corner_style, layout.corner_r_mm], ["fillet", 6.0])
	var kinds: Dictionary = {}
	for cutout: Dictionary in layout.cutouts:
		kinds[cutout["kind"]] = cutout
	_check_eq("Openings", kinds.keys().size(), 6)
	_check_eq("The vent is in the back", kinds["vent"]["face"], "back")
	for kind: String in ["display", "button", "led", "switch"]:
		_check_eq(kind + " is in the lid", kinds[kind]["face"], "top")
	_check_eq("The port is on the right", kinds["usb"]["face"], "right")
	_check_f("Close behind its opening", kinds["usb"]["setback_mm"], 5.01)
	_check("A plug reaches it", kinds["usb"]["setback_mm"] <= EnclosureLayout.MAX_PORT_RECESS_MM)
	_check_f("At the height of the port", kinds["usb"]["pos_mm"].y, 2.4 + 5.0 + 1.6 + 2.5 + 2.58)


static func _get_circle_area(diameter_mm: float) -> float:
	return 16.0 * pow(diameter_mm * 0.5, 2.0) * sin(TAU / 32.0)


func _test_gadget_stl() -> void:
	for clearance_mm: float in [0.4, 0.8]:
		var layout: EnclosureLayout = _solve_gadget({ "clearance_mm": clearance_mm })
		var tag: String = "Gadget with %.1f mm clearance" % clearance_mm
		var base: PackedVector3Array = _export_and_check(tag, layout, StlExporter.Target.BASE)
		var lid: PackedVector3Array = _export_and_check(tag, layout, StlExporter.Target.LID)
		var plate: PackedVector3Array = _export_and_check(tag, layout, StlExporter.Target.PLATE)
		if base.is_empty() or lid.is_empty() or plate.is_empty():
			return
		_check_openings(tag, layout, base, lid)
		_check_lip(tag, layout, lid)
		_check_eq(tag + " openings in the left wall", _measure_openings(base, Vector3.AXIS_X, layout.outer_size_mm.x * -0.5).size(), 0)
		_check_eq(tag + " openings in the right wall", _measure_openings(base, Vector3.AXIS_X, layout.outer_size_mm.x * 0.5).size(), 1)
		_check_eq(tag + " openings in the lid", _measure_openings(lid, Vector3.AXIS_Z, 0.0).size(), 4)
		_check_volumes(tag, layout, _inspect(base)["volume"], _inspect(lid)["volume"])
		if clearance_mm == 0.4:
			_check_outward(tag + " base", base)
			_check_outward(tag + " lid", lid)
			_check_plate(tag, layout, plate, base.size())
			_check_standoffs(tag, layout, base)


## Volumes worked out from the sizes alone.
func _check_volumes(tag: String, layout: EnclosureLayout, base_mm3: float, lid_mm3: float) -> void:
	var sizes: EnclosureParams = layout.params
	var outer: Vector3 = layout.outer_size_mm
	var cavity: Vector3 = layout.cavity_size_mm
	var c: float = sizes.clearance_mm * 2.0
	var plate: float = outer.x * outer.z - _get_corner_loss(layout.corner_r_mm)
	var base: float = plate * (outer.y - sizes.lid_thickness_mm)
	base -= (cavity.x * cavity.z - _get_corner_loss(layout.corner_r_mm - sizes.wall_thickness_mm)) * cavity.y
	base -= ((10.0 + c) * (4.0 + c) + 7.0 * 2.0 * 8.0) * sizes.wall_thickness_mm
	base += 4.0 * _get_circle_area(sizes.standoff_outer_d_mm) * sizes.standoff_height_mm
	base -= 4.0 * _get_circle_area(sizes.standoff_hole_d_mm) * (sizes.standoff_height_mm + sizes.floor_thickness_mm - SCREW_FLOOR_MM)
	_check("%s base has %.1f mm³, expected %.1f" % [tag, base_mm3, base], absf(base_mm3 - base) < base * 0.0005)
	var holes: float = (22.3 + c) * (11.3 + c) + _get_circle_area(3.5 + c) + _get_circle_area(5.0 + c) + _get_circle_area(6.2 + c)
	var lid: float = (plate - holes) * sizes.lid_thickness_mm + _get_lip_area(layout) * sizes.lid_lip_height_mm
	_check("%s lid has %.1f mm³, expected %.1f" % [tag, lid_mm3, lid], absf(lid_mm3 - lid) < lid * 0.0005)


## From just outside of every triangle a ray leaves through an even number of surfaces, from just inside through an
## odd one. So each triangle faces outward, not only all of them on average.
func _check_outward(tag: String, corners: PackedVector3Array) -> void:
	const STEP_MM: float = 0.02
	var wrong: int = 0
	var along := Vector3(0.36127, 0.21743, 0.90679).normalized()
	for i: int in range(0, corners.size(), 9):
		var middle: Vector3 = (corners[i] + corners[i + 1] + corners[i + 2]) / 3.0
		var out: Vector3 = (corners[i + 1] - corners[i]).cross(corners[i + 2] - corners[i]).normalized()
		for side: int in [1, -1]:
			var crossings: int = 0
			var from: Vector3 = middle + out * STEP_MM * side
			for j: int in range(0, corners.size(), 3):
				crossings += int(Geometry3D.ray_intersects_triangle(from, along, corners[j], corners[j + 1], corners[j + 2]) != null)
			wrong += int(crossings % 2 != (0 if side == 1 else 1))
	_check_eq(tag + " triangles that do not face outward", wrong, 0)


func _check_plate(tag: String, layout: EnclosureLayout, plate: PackedVector3Array, base_corners: int) -> void:
	var base: AABB = _inspect(plate.slice(0, base_corners))["box"]
	var lid: AABB = _inspect(plate.slice(base_corners))["box"]
	_check_f(tag + ": free space between base and lid", lid.position.x - base.end.x, PLATE_GAP_MM)
	_check_eq(tag + ": both stand on the bed", [base.position.z, lid.position.z], [0.0, 0.0])
	# Flat: the closed outer side is on the bed, the lip is on top
	var on_bed_mm2: float = 0.0
	for i: int in range(base_corners, plate.size(), 3):
		if maxf(plate[i].z, maxf(plate[i + 1].z, plate[i + 2].z)) == 0.0:
			on_bed_mm2 += (plate[i + 1] - plate[i]).cross(plate[i + 2] - plate[i]).length() * 0.5
	_check("%s: the lid lies on %.0f mm²" % [tag, on_bed_mm2], on_bed_mm2 > layout.outer_size_mm.x * layout.outer_size_mm.z * 0.9)


## The four posts are where the perfboard has its holes, as high as they should be, with a hole for a screw.
func _check_standoffs(tag: String, layout: EnclosureLayout, base: PackedVector3Array) -> void:
	var top_mm: float = layout.params.floor_thickness_mm + layout.params.standoff_height_mm
	for hole: Vector2 in [Vector2(-21.5, -31.5), Vector2(21.5, -31.5), Vector2(-21.5, 31.5), Vector2(21.5, 31.5)]:
		var post := Vector2(hole.x, -hole.y) + Vector2(layout.board_pos_mm.x, -layout.board_pos_mm.z)
		var reach: Array[float] = [INF, 0.0]
		for corner: Vector3 in base:
			var off: float = Vector2(corner.x, corner.y).distance_to(post)
			if absf(corner.z - top_mm) < 0.001 and off < 5.0:
				reach = [minf(reach[0], off), maxf(reach[1], off)]
		_check("%s: standoff at %s, radius %s" % [tag, hole, reach], absf(reach[0] - 1.2) < 0.002 and absf(reach[1] - 3.0) < 0.002)


# ---------------------------------------------------------------------------
# In the app
# ---------------------------------------------------------------------------
func _close(node: Node) -> void:
	node.get_parent().remove_child(node)
	node.free()


func _test_open_project_panel() -> void:
	root.size = Vector2i(1920, 1080)
	for i: int in 12:
		_check("Saved project", ProjectSerializer.save_project("mine_%02d" % i, [], [], WORK_DIR)["ok"])
	var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate()
	root.add_child(menu)
	var panel: OpenProjectPanel = menu.call("get_open_project_panel")
	panel.set_projects_dir(WORK_DIR)
	panel.open()
	await _frames()
	_check_eq("Saved and built-in projects", [panel.get_project_count(), panel.get_example_count()], [12, EXAMPLE_COUNT])
	var scroll: ScrollContainer = panel.find_child("ProjectScroll", true, false)
	var section: Control = panel.find_child("ExampleSection", true, false)
	_check("Saved projects come first", panel.get_selected_index() == 0 and scroll.get_global_rect().end.y <= section.get_global_rect().position.y)
	_check("The dialog fits: %s" % (panel.get_node("Center/Panel") as Control).size, panel.get_global_rect().encloses((panel.get_node("Center/Panel") as Control).get_global_rect()))
	scroll.ensure_control_visible(panel.find_child("ProjectItemButton_11", true, false))
	await _frames()
	_check("The last saved project can be reached", scroll.scroll_vertical > 0
		and scroll.get_global_rect().grow(1.0).encloses((panel.find_child("ProjectItemButton_11", true, false) as Control).get_global_rect()))
	var examples: ScrollContainer = panel.find_child("ExampleScroll", true, false)
	for i: int in EXAMPLE_COUNT:
		var button: Button = panel.find_child("LoadExampleButton_%d" % i, true, false)
		examples.ensure_control_visible(button)
		await _frames()
		_check("Example %d can be clicked" % (i + 1), examples.get_global_rect().encloses(button.get_global_rect()) and button.is_visible_in_tree())
		_check("Example %d: %s" % [i + 1, panel.get_example_entries()[i]["file_name"]], String(panel.get_example_entries()[i]["file_name"]).begins_with("%02d_" % (i + 1)))
	# One of them, as the menu opens it
	panel.project_selected.disconnect(Callable(menu, "_on_project_selected"))
	var heard: Array[String] = []
	panel.project_selected.connect(func(path: String) -> void: heard.append(path))
	(panel.find_child("LoadExampleButton_9", true, false) as Button).pressed.emit()
	_check_eq("Load on example 10", heard, [_get_example_path(ROBOT)] as Array[String])
	# The rest of the suite is about example 09
	_check("The menu queues it", menu.call("open_project_path", _get_example_path(GADGET), false))
	_close(menu)


## The workshop opens what the menu has queued.
func _open_workshop() -> void:
	root.size = Vector2i(1920, 1080)
	_workshop = (load(WORKSHOP_SCENE) as PackedScene).instantiate()
	root.add_child(_workshop)
	_workshop.call("set_projects_dir", WORK_DIR)
	_hud = _workshop.call("get_hud")
	_panel = _hud.get_enclosure_panel()
	_preview = _workshop.call("get_enclosure_preview")
	_inter = _workshop.call("get_interaction")
	await _wait_for_box()


func _close_workshop() -> void:
	_close(_workshop)
	await _frames()


func _wait_for_box() -> void:
	await create_timer(0.16).timeout
	await _frames()


func _load(path: String) -> void:
	var result: Dictionary = _workshop.call("load_project", path)
	_check("%s loads: %s" % [path.get_file(), result.get("error", "")], result["ok"])
	await _wait_for_box()


func _part(component_id: String) -> ComponentInstance:
	for part: ComponentInstance in _inter.get_placed_components():
		if part.component_data.id == component_id:
			return part
	return null


## Resting poses, as they would be saved.
func _get_rest() -> Dictionary:
	var rest: Dictionary = {}
	for part: ComponentInstance in _inter.get_placed_components():
		rest[part.instance_id] = [part.get_position_mm(), part.get_rotation_deg()]
	return rest


func _check_in_box(tag: String, lift_mm: float = 7.4) -> void:
	_check(tag + ": the box is closed", _preview.visible and _preview.get_mode() == EnclosurePreview.Mode.SOLID and _preview.get_lid().visible)
	_check(tag + ": it has no colliders", _preview.find_children("*", "CollisionObject3D", true, false).is_empty())
	for part: ComponentInstance in _inter.get_placed_components():
		if part.component_data.id in ON_LID:
			_check("%s: %s is on the lid" % [tag, part.instance_id], part.is_on_panel() and part.get_panel_mount()["face"] == "top"
				and Units.to_mm_v3(part.global_position).y > MAT_Y_MM + lift_mm and part.get_position_mm().y == MAT_Y_MM)
			continue
		_check_f("%s: %s is in it" % [tag, part.instance_id], part.get_seat_lift_mm(), lift_mm)
	_check_eq(tag + ": the board rests at 753 mm", _part(BOARD).get_position_mm().y, MAT_Y_MM)
	_check_f(tag + ": and is drawn on the standoffs", Units.to_mm_v3(_part(BOARD).global_position).y, MAT_Y_MM + lift_mm)


func _test_menu_to_gadget() -> void:
	await _open_workshop()
	_check_eq("The gadget is on the bench", _inter.get_placed_components().size(), 7)
	_check_in_box("From the menu")
	_check("Its settings are in the panel", _panel.get_preview_mode() == EnclosurePreview.Mode.SOLID and _panel.get_seat_check().button_pressed)
	_check_f("Padding", _panel.get_spinbox("padding_mm").value, 2.0)
	_panel.set_open(true)
	await _wait_for_box()
	_check_eq("Ready to export, without warnings", _panel.get_warning_texts(), PackedStringArray())
	for target: StlExporter.Target in TARGETS:
		_check("The button is on", not _panel.get_export_button(target).disabled)
		var path: String = WORK_DIR.path_join("app" + StlExporter.FILE_SUFFIXES[target])
		_check("Export in one step", _workshop.call("export_enclosure", target, path)["ok"] and FileAccess.file_exists(path))
	_panel.set_open(false)


func _press_key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func _step(seconds: float) -> void:
	for i: int in roundi(seconds / 0.02):
		_workshop.call("step_mcu_simulation", 0.02)


## A click on the middle of an opening of the drawn lid, from above.
func _click_opening(kind: String) -> void:
	for cutout: Dictionary in (_workshop.call("_solve_enclosure") as EnclosureLayout).cutouts:
		if cutout["kind"] == kind:
			var camera: Camera3D = (_workshop.call("get_camera_rig") as CameraRig).get_camera()
			var at: Vector2 = camera.unproject_position(_preview.to_global(Units.mm_vec(cutout["pos_mm"])))
			for pressed: bool in [true, false]:
				var event := InputEventMouseButton.new()
				event.button_index = MOUSE_BUTTON_LEFT
				event.pressed = pressed
				event.position = at
				event.global_position = at
				root.push_input(event, true)
	await _frames()


func _test_live() -> void:
	_workshop.set_process(false)
	var rig: CameraRig = _workshop.call("get_camera_rig")
	rig._target_focus = _preview.global_position
	rig._target_yaw = 0.0
	rig._target_pitch = deg_to_rad(-89.0)
	rig._target_distance = Units.mm(320.0)
	rig.snap_orbit_to_target()
	_press_key(KEY_P)
	_check("P starts the simulation", _workshop.call("is_simulating"))
	_step(0.5)
	await physics_frame
	await physics_frame
	var led: ComponentInstance = _part(LED)
	var button: ComponentInstance = _part(BUTTON)
	var toggle: ToggleSwitchBehavior = _part(SWITCH).get_behavior()
	var screen: OledScreen = _part(OLED).get_oled_screen()
	var sim: CircuitSimulator = _workshop.call("get_simulator")
	_check("No short and no overcurrent", not sim.has_short_circuit() and not sim.has_overcurrent())
	_check("The LED is lit in the box", led.is_led_lit())
	_check_f("Its current in A", sim.get_led_state(led.instance_id)["current_a"], (3.3 - 2.0) / 220.0, 0.0005)
	_check("Its light stays in the box", led.get_led_light().shadow_enabled
		and led.get_led_light().shadow_caster_mask == EnclosurePreview.SHADOW_LAYER
		and _preview.get_base().layers & EnclosurePreview.SHADOW_LAYER != 0 and _preview.get_lid().layers & EnclosurePreview.SHADOW_LAYER != 0)
	_check("The display shows a picture", screen.is_on() and screen.get_frame().count(255) > 500)
	_check_in_box("While it runs")
	_check("The lens of the LED ends at the outside of the lid", absf(_preview.to_box_mm(led.global_position).y + led.component_data.dimensions_mm.y - _preview.get_layout().outer_size_mm.y) < 0.01)
	var first: PackedByteArray = screen.get_frame()
	_step(1.0)
	_check("The time runs", screen.get_frame() != first)
	# Button
	await _click_opening("button")
	_check("A click through the lid presses the button", button.is_button_pressed())
	_step(0.1)
	_check("The sketch pauses", not led.is_led_lit() and _hud.get_code_editor_panel().get_serial_text().ends_with("paused"))
	var paused: PackedByteArray = screen.get_frame()
	await _click_opening("button")
	_check("The next click releases it", not button.is_button_pressed())
	_step(2.1)
	_check("The time stands still", screen.get_frame() == paused and not led.is_led_lit())
	await _click_opening("button")
	_step(0.1)
	_check("The third one goes on", led.is_led_lit() and _hud.get_code_editor_panel().get_serial_text().ends_with("running"))
	await _click_opening("button")
	# Toggle switch
	_check("The switch is on", toggle.is_on)
	await _click_opening("switch")
	_step(0.1)
	_check("A click through the lid turns it off, and the LED", not toggle.is_on and not led.is_led_lit())
	await _click_opening("switch")
	_step(0.1)
	_check("And on again", toggle.is_on and led.is_led_lit())
	_check("The sketch has no errors", not _hud.get_code_editor_panel().get_serial_text().contains("[ERROR]"))
	_press_key(KEY_P)
	_check("P stops it", not _workshop.call("is_simulating") and not led.is_led_lit())
	_workshop.set_process(true)


## The last seconds of the timer, with a shorter session.
func _test_sketch_end() -> void:
	_workshop.set_process(false)
	var board: ComponentInstance = _part(C3)
	var code: String = board.get_firmware_code()
	board.set_firmware_code(code.replace("SESSION_MS 1500000", "SESSION_MS 2000"))
	_check("Shorter session", board.get_firmware_code() != code)
	_workshop.call("set_simulation_running", true)
	_step(2.5)
	var states: Dictionary = {}
	for i: int in 50:
		_step(0.02)
		states[_part(LED).is_led_lit()] = true
	_check_eq("The LED blinks at the end", states.size(), 2)
	_check("Without errors", (_workshop.call("get_mcu_simulation") as McuSimulation).is_board_running(board.instance_id))
	_workshop.call("set_simulation_running", false)
	board.set_firmware_code(code)
	_workshop.set_process(true)
	await _load(_get_example_path(GADGET))


func _test_typing() -> void:
	_panel.set_open(true)
	await _wait_for_box()
	var rest: Dictionary = _get_rest()
	_inter.select_component(_part(BOARD))
	for spin: SpinBox in _panel.get_spinboxes():
		if not spin.is_visible_in_tree():
			continue
		var field: LineEdit = spin.get_line_edit()
		field.grab_focus()
		for key: Key in [KEY_P, KEY_R, KEY_G, KEY_F, KEY_2, KEY_3, KEY_M, KEY_K, KEY_DELETE]:
			_press_key(key)
		await _frames(2)
		_check(spin.name + " keeps the shortcuts away", not _workshop.call("is_simulating") and _get_rest() == rest
			and _inter.get_tool() == WorkbenchInteraction.Tool.SELECT and not _hud.is_code_editor_open()
			and not _inter.is_multimeter_active() and _inter.get_placed_components().size() == 7)
		field.release_focus()
	_press_key(KEY_P)
	_check("Afterwards P works", _workshop.call("is_simulating"))
	_press_key(KEY_P)
	_inter.deselect_component()


func _test_undo() -> void:
	await _load(_get_example_path(GADGET))
	var history: CommandHistory = _inter.get_history()
	var before: Dictionary = _panel.get_settings().to_dict()
	_check("Nothing to undo after loading", not history.can_undo())
	var builds: int = _preview.get_build_count()
	_panel.get_spinbox("wall_thickness_mm").value = 3.2
	_panel.get_spinbox("standoff_height_mm").value = 8.0
	_panel.get_vent_check().button_pressed = true
	_panel.get_seat_check().button_pressed = false
	await _wait_for_box()
	var after: Dictionary = _panel.get_settings().to_dict()
	_check_eq("Four steps", history.get_undo_count(), 4)
	_check("A new box, the circuit is on the bench", _preview.get_build_count() > builds and _part(BOARD).get_seat_lift_mm() == 0.0)
	for i: int in 4:
		_check("Undo", _workshop.call("undo"))
	await _wait_for_box()
	_check_eq("All as in the example", _panel.get_settings().to_dict(), before)
	_check_in_box("After Undo")
	for i: int in 4:
		_check("Redo", _workshop.call("redo"))
	await _wait_for_box()
	_check_eq("All changes again", _panel.get_settings().to_dict(), after)
	await _load(_get_example_path(GADGET))


func _test_seat_keeps_pose() -> void:
	var rest: Dictionary = _get_rest()
	var selector: OptionButton = _panel.get_mode_selector()
	for i: int in 60:
		selector.item_selected.emit(i % selector.item_count)
		_panel.get_seat_check().button_pressed = i % 3 != 0
	_check_eq("60 changes leave no trace", _get_rest(), rest)
	_check_eq("The board is at 753 mm", _part(BOARD).get_position_mm().y, MAT_Y_MM)
	# Moving and turning the board in its box
	_inter.select_component(_part(BOARD))
	_inter.set_selected_transform_mm(80.0, 30.0, 90.0)
	await _wait_for_box()
	_check_eq("It rests at the new place", _part(BOARD).get_position_mm(), Vector3(80.0, MAT_Y_MM, 30.0))
	_check_f("The box goes with it", _part(BOARD).get_seat_lift_mm(), 0.0 if not _panel.get_settings().board_seated or _panel.get_preview_mode() == EnclosurePreview.Mode.OFF else 7.4)
	_inter.deselect_component()
	await _load(_get_example_path(GADGET))


func _test_save_and_menu() -> void:
	var example: Dictionary = _read_project(_get_example_path(GADGET))
	var result: Dictionary = _workshop.call("save_project", "round_trip")
	_check("Saved", result["ok"])
	var saved: Dictionary = _read_project(result["path"])
	for key: String in ["schema_version", "components", "wires", "enclosure"]:
		_check(key + " is the same as in the example", saved[key] == example[key])
	_panel.get_spinbox("standoff_height_mm").value = 9.0
	var changed: Dictionary = _read_project(_workshop.call("save_project", "round_trip")["path"])
	_check_eq("A change is saved", float(changed["enclosure"]["params"]["standoff_height_mm"]), 9.0)
	_check("And moves no part", changed["components"] == example["components"])
	await _close_workshop()
	var menu: Control = (load(MENU_SCENE) as PackedScene).instantiate()
	root.add_child(menu)
	await _frames()
	_check("The menu queues it", menu.call("open_project_path", WORK_DIR.path_join("round_trip" + ProjectSerializer.FILE_EXTENSION), false))
	_close(menu)
	await _open_workshop()
	_check_in_box("Opened from the menu", 11.4)


func _test_breadboard() -> void:
	await _load(_get_example_path(GADGET))
	_panel.set_open(true)
	var breadboard: ComponentInstance = _inter.place_component_at_mm("breadboard_830", 200.0, 0.0)
	await _wait_for_box()
	_check("A breadboard is refused: %s" % _panel.get_warning_texts(), _panel.get_warning_texts().size() == 1 and _panel.get_warning_texts()[0].contains("breadboard"))
	_check("No box, nothing to export", not _preview.visible and _panel.get_export_button(StlExporter.Target.BASE).disabled)
	_check("The circuit is back on the bench", _part(BOARD).get_seat_lift_mm() == 0.0)
	var path: String = WORK_DIR.path_join("refused.stl")
	_check("Export writes nothing", not _workshop.call("export_enclosure", StlExporter.Target.BASE, path)["ok"] and not FileAccess.file_exists(path))
	_inter.select_component(breadboard)
	_check("Without it", _inter.delete_selected())
	await _wait_for_box()
	_check_in_box("Without the breadboard")
	_panel.set_open(false)


func _test_top_bar() -> void:
	_workshop.call("set_simulation_running", true)
	await _frames()
	var needed: float = (_hud.find_child("TopBarMargin", true, false) as Control).get_combined_minimum_size().x
	_check("The top bar needs %.0f px" % needed, needed > 0.0 and needed <= TOP_BAR_LIMIT_PX)
	_workshop.call("set_simulation_running", false)


func _test_older_examples() -> void:
	await _open_workshop()
	var examples: Array[Dictionary] = ProjectSerializer.list_example_projects()
	_check_eq("Built-in examples", examples.size(), EXAMPLE_COUNT)
	_workshop.set_process(false)
	for example: Dictionary in examples.slice(0, 8):
		var tag: String = example["file_name"]
		# After a project with a box
		_workshop.call("load_project", _get_example_path(GADGET))
		var file: Dictionary = _read_project(example["path"])
		_check(tag + " has no box in its file", not file.has("enclosure"))
		_check(tag + " loads", _workshop.call("load_project", example["path"])["ok"])
		_check(tag + " starts without a box", _panel.get_settings().is_default() and not _preview.visible)
		_check(tag + " is on the bench", _inter.get_placed_components().all(func(part: ComponentInstance) -> bool: return part.get_seat_lift_mm() == 0.0))
		_check_eq(tag + " parts", _inter.get_placed_components().size(), file["components"].size())
		_check(tag + " starts", _workshop.call("set_simulation_running", true))
		_step(1.0)
		var sim: CircuitSimulator = _workshop.call("get_simulator")
		_check(tag + " runs without faults", not sim.has_short_circuit() and not sim.has_overcurrent()
			and not _hud.get_code_editor_panel().get_serial_text().contains("[ERROR]"))
		var mcu: McuSimulation = _workshop.call("get_mcu_simulation")
		for part: ComponentInstance in _inter.get_placed_components():
			if part.is_mcu_board():
				_check(tag + ": its sketch runs", mcu.is_board_running(part.instance_id))
		_workshop.call("set_simulation_running", false)
	await _close_workshop()
