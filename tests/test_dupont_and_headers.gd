extends SceneTree
## DuPont connectors & pin headers: the ESP32-WROOM-32 on a breadboard and a perfboard, the
## headers of the Blue Pill and the ESP32-S3 that point down, and connectors that sit on their pins and pads
## without a gap.
## Run: godot --headless --path . --script res://tests/test_dupont_and_headers.gd
## Exit code 0 = all passed, 1 = failure.

const TEST_DIR: String = "user://test_dupont_and_headers"
const WORKSHOP_SCENE: String = "res://scenes/workshop/workshop.tscn"
const WROOM: String = "esp32_wroom_32"
const S3: String = "esp32_s3_devkitc"
const BLUE_PILL: String = "stm32_bluepill"
const NANO: String = "arduino_nano"
const BREADBOARD: String = "breadboard_830"
const PERFBOARD: String = "perfboard_50x70"
const RED_LED: String = "led_5mm_red"
const RESISTOR: String = "resistor_220"
const PITCH_MM: float = 2.54
const MAT_Y_MM: float = 753.0
const GAP_MM: float = 0.01
const BLINK: String = "void setup() { pinMode(4, OUTPUT); digitalWrite(4, HIGH); }\nvoid loop() { delay(10); }"
## Part -> its pins that stick out, and the axis that they point along.
const MALE_PINS: Dictionary = {
	"arduino_nano": [["ICSP_MISO", "ICSP_5V", "ICSP_SCK", "ICSP_MOSI", "ICSP_RST", "ICSP_GND"], Vector3.UP],
	"arduino_uno": [["ICSP_MISO", "ICSP_5V", "ICSP_SCK", "ICSP_MOSI", "ICSP_RST", "ICSP_GND"], Vector3.UP],
	"stm32_bluepill": [["SWD_3V3", "SWDIO", "SWCLK", "SWD_GND"], Vector3.RIGHT],
	"oled_ssd1306_096": [["GND", "VCC", "SCL", "SDA"], Vector3.UP],
	"sensor_hcsr04": [["VCC", "TRIG", "ECHO", "GND"], Vector3.UP],
	"sensor_ds18b20": [["GND", "VCC", "DQ"], Vector3.UP],
	"joystick_ky023": [["GND", "VCC", "VRX", "VRY", "SW"], Vector3.UP],
	"sensor_pir_hc_sr501": [["VCC", "OUT", "GND"], Vector3.UP],
	"rotary_encoder_ky040": [["CLK", "DT", "SW", "VCC", "GND"], Vector3.UP],
	"keypad_4x4": [["R1", "R2", "R3", "R4", "C1", "C2", "C3", "C4"], Vector3.UP],
	"sensor_mpu6050": [["VCC", "GND", "SCL", "SDA", "XDA", "XCL", "AD0", "INT"], Vector3.UP],
	"motor_dc_3_6v": [["POS", "NEG"], Vector3.UP],
	"driver_l298n": [["VMS", "GND", "5V", "OUT1", "OUT2", "OUT3", "OUT4", "ENA", "IN1", "IN2", "IN3", "IN4", "ENB"], Vector3.UP],
	"driver_uln2003": [["IN1", "IN2", "IN3", "IN4", "VCC", "GND", "OUT1", "OUT2", "OUT3", "OUT4", "COM"], Vector3.UP],
	"stepper_28byj48": [["COIL1", "COIL2", "COIL3", "COIL4", "COM"], Vector3.UP],
	"ws2812b_strip_8": [["VCC", "GND", "DIN"], Vector3.UP],
	"ws2812b_ring_12": [["VCC", "GND", "DIN", "DOUT"], Vector3.UP],
	"display_7seg_4digit_tm1637": [["CLK", "DIO", "VCC", "GND"], Vector3.UP],
	"led_matrix_8x8": [["VCC", "GND", "DIN", "CS", "CLK"], Vector3.BACK],
	"lcd_16x2_i2c": [["GND", "VCC", "SDA", "SCL"], Vector3.LEFT],
	"tft_spi_160x128": [["VCC", "GND", "CS", "RST", "DC", "MOSI", "SCK", "BL"], Vector3.UP],
	"servo_sg90": [["GND", "VCC", "PWM"], Vector3.UP],
}
## Boards whose top pads take the tip of a plug.
const PAD_BOARDS: PackedStringArray = [WROOM, S3, BLUE_PILL, NANO, "esp32_c3_supermini"]

## Part -> TriangleMesh of everything that is drawn of it, for _is_hit().
var _shapes: Dictionary = {}
var _failures: int = 0
var _checks: int = 0
var _started: bool = false


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run()
	return false


func _run() -> void:
	_remove_test_dir()
	_test_schema()
	# ESP32-WROOM-32
	_test_wroom_data()
	_test_wroom_on_breadboard()
	_test_wroom_on_perfboard()
	_test_wroom_picking_on_perfboard()
	_test_wroom_undo_and_save()
	# Headers that point down
	for id: String in [BLUE_PILL, S3]:
		_test_headers_down(id)
	for id: String in [WROOM, BLUE_PILL, S3]:
		_test_legs_go_into_the_board(id)
	# Connectors
	_test_male_pins()
	_test_flat_pads()
	_test_holes()
	_test_horizontal_header()
	_test_preview()
	_test_turned_over()
	_test_live_edits()
	_test_no_component_ids()
	_remove_test_dir()

	for i: int in 3:
		await process_frame
	_check_eq("No orphan nodes remain", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	if _failures == 0:
		print("=== DuPont & Pin Header Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== DuPont & Pin Header Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
class Bench:
	extends RefCounted
	var root: Node3D
	var inter: WorkbenchInteraction
	var wm: WireManager
	var sim: CircuitSimulator

	func _init(workshop: Node3D) -> void:
		root = workshop
		inter = root.call("get_interaction")
		wm = root.call("get_wire_manager")
		sim = root.call("get_simulator")

	func add(id: String, x_mm: float, z_mm: float = 0.0, steps: int = 0) -> ComponentInstance:
		return inter.place_component_at_mm(id, x_mm, z_mm, steps)

	func wire(a: ComponentInstance, pin_a: String, b: ComponentInstance, pin_b: String) -> WireInstance:
		return wm.add_wire(a, pin_a, b, pin_b)

	## Places a part with the mouse path, near `offset_mm` from the middle of the board, where it snaps in.
	func mount(id: String, board: ComponentInstance, steps: int, offset_mm := Vector3.ZERO) -> ComponentInstance:
		for i: int in 25:
			@warning_ignore("integer_division")
			var shift := Vector3((i % 5 - 2) * 1.27, 0.0, (i / 5 - 2) * 1.27)
			inter.start_placement(id)
			if steps != 0:
				inter.rotate_active_90(steps)
			inter._update_ghost_to_mm(board.get_position_mm() + offset_mm + shift, true)
			var part: ComponentInstance = inter.confirm_placement()
			inter.cancel_placement()
			if part != null and part.is_mounted():
				return part
		return null

	func run(on: bool = true) -> void:
		root.call("set_simulation_running", on)
		if on:
			root.call("step_mcu_simulation", 0.01)

	func close() -> void:
		root.get_parent().remove_child(root)
		root.free()


func _open_bench() -> Bench:
	_shapes.clear()
	var workshop: Node3D = (load(WORKSHOP_SCENE) as PackedScene).instantiate() as Node3D
	get_root().add_child(workshop)
	workshop.set_process(false)
	return Bench.new(workshop)


func _registry() -> ComponentRegistry:
	var registry := ComponentRegistry.new()
	registry.load_from_directory()
	return registry


func _raw(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/components/%s.json" % id))


func _remove_test_dir() -> void:
	if DirAccess.dir_exists_absolute(TEST_DIR):
		for file: String in DirAccess.get_files_at(TEST_DIR):
			DirAccess.remove_absolute(TEST_DIR.path_join(file))
		DirAccess.remove_absolute(TEST_DIR)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("  FAIL: %s" % label)


func _check_eq(label: String, actual: Variant, expected: Variant) -> void:
	_check("%s (got %s, expected %s)" % [label, actual, expected], actual == expected)


func _check_f(label: String, actual: float, expected: float, tolerance: float = 0.01) -> void:
	_check("%s (got %f, expected %f)" % [label, actual, expected], absf(actual - expected) <= tolerance)


func _get_meshes(part: ComponentInstance) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for node: MeshInstance3D in part.get_node("VisualRoot").find_children("*", "MeshInstance3D", true, false):
		if node.is_visible_in_tree() and node.mesh != null:
			meshes.append(node)
	return meshes


func _find_mesh(part: ComponentInstance, node_name: String) -> MeshInstance3D:
	for node: MeshInstance3D in part.find_children(node_name, "MeshInstance3D", true, false):
		return node
	return null


## The box around a node in mm of the bench.
func _get_box_mm(node: MeshInstance3D) -> AABB:
	var box: AABB = node.global_transform * node.get_aabb()
	return AABB(Units.to_mm_v3(box.position), Units.to_mm_v3(box.size))


## Whether anything of the part is on this line, in mm of the bench.
func _is_hit(part: ComponentInstance, from_mm: Vector3, to_mm: Vector3) -> bool:
	# In mm of the part, because model files can have units that are too large for the epsilon of TriangleMesh
	if not _shapes.has(part):
		var faces := PackedVector3Array()
		for node: MeshInstance3D in _get_meshes(part):
			var to_part: Transform3D = part.global_transform.affine_inverse() * node.global_transform
			for point: Vector3 in to_part * node.mesh.get_faces():
				faces.append(Units.to_mm_v3(point))
		var shape := TriangleMesh.new()
		shape.create_from_faces(faces)
		_shapes[part] = shape
	var inverse: Transform3D = part.global_transform.affine_inverse()
	return not (_shapes[part] as TriangleMesh).intersect_segment(
		Units.to_mm_v3(inverse * Units.mm_vec(from_mm)), Units.to_mm_v3(inverse * Units.mm_vec(to_mm))
	).is_empty()


# ---------------------------------------------------------------------------
# Schema
# ---------------------------------------------------------------------------
func _test_schema() -> void:
	for bad: Variant in [
		"long", {}, { "length_mm": -1.0 }, { "length_mm": "2" }, { "length_mm": 1.0, "axis": [0, 0, 0] },
		{ "length_mm": 1.0, "axis": [1, 0] }, { "length_mm": 1.0, "axis": "up" },
	]:
		var raw: Dictionary = _raw(NANO)
		raw["pins"][0]["male_pin"] = bad
		var result: Dictionary = ComponentData.from_dict(raw)
		_check("Refused male_pin %s" % [bad], not result["ok"] and " ".join(result["errors"]).contains("male_pin"))
	for bad: Dictionary in [
		{ "legs_mm": -1.0 }, { "legs_mm": "6" }, { "legs_mm": 6.0, "leads": "wire" }, { "optional_pins": "5V" },
		{ "optional_pins": null }, { "optional_pins": ["NOPE"] }, { "optional_pins": ["5V", "5V"] }, { "optional_pins": [5] },
	]:
		var raw: Dictionary = _raw(WROOM)
		(raw["mount"] as Dictionary).merge(bad, true)
		var result: Dictionary = ComponentData.from_dict(raw)
		_check("Refused mount %s" % [bad], not result["ok"] and " ".join(result["errors"]).contains("mount"))
	var data: ComponentData = _registry().get_component(BLUE_PILL)
	_check("Only pins that stick out have male_pin", not data.get_pin("PB12").has("male_pin"))
	_check_eq("Axis of the SWD header", data.get_pin("SWCLK")["male_pin"]["axis"], Vector3.RIGHT)


# ---------------------------------------------------------------------------
# ESP32-WROOM-32
# ---------------------------------------------------------------------------
func _test_wroom_data() -> void:
	var data: ComponentData = _registry().get_component(WROOM)
	var rows: Dictionary = {}
	for pin: Dictionary in data.get_mount_pins():
		(rows.get_or_add(pin["pos_mm"].z, []) as Array).append(pin["pos_mm"].x)
	_check_eq("Two rows", rows.size(), 2)
	_check_eq("38 pins", data.pins.size(), 38)
	var zs: Array = rows.keys()
	_check_f("The rows are 10 grid steps apart", absf(zs[0] - zs[1]), PITCH_MM * 10.0)
	for xs: Array in rows.values():
		xs.sort()
		_check_eq("19 pins in a row", xs.size(), 19)
		for i: int in range(1, xs.size()):
			_check_f("Pitch", xs[i] - xs[i - 1], PITCH_MM, 0.001)
	_check_eq("15 pins per side always have a pad", data.pins.size() - data.mount["optional_pins"].size(), 30)
	# The legs of the model are where the pins are
	var b: Bench = _open_bench()
	var part: ComponentInstance = b.add(WROOM, 0.0)
	for pin: Dictionary in part.component_data.pins:
		var at_mm: Vector3 = part.get_pin_world_position_mm(pin["id"])
		var low := Vector3(at_mm.x, MAT_Y_MM + 3.0, at_mm.z)
		_check("%s has a leg of the model" % pin["id"], _is_hit(part, low + Vector3(1.0, 0.0, 0.0), low))
	var legs: MeshInstance3D = _find_mesh(part, BenchLegs.NODE_NAME)
	_check_f("It stands on its legs", _get_box_mm(legs).position.y, MAT_Y_MM, 0.02)
	b.close()


func _test_wroom_on_breadboard() -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(BREADBOARD, 0.0)
	var part: ComponentInstance = b.mount(WROOM, board, 0)
	_check("It snaps into the breadboard", part != null)
	if part == null:
		b.close()
		return
	var holes: Dictionary = part.get_mount()["holes"]
	_check_eq("All 38 pins are in holes", holes.size(), 38)
	var sides: Dictionary = {}
	for pin_id: String in holes:
		sides[String(holes[pin_id]).left(1)] = true
		_check(pin_id + " has contact at once", part.has_pin_contact(pin_id))
		var pin_mm: Vector3 = part.get_pin_world_position_mm(pin_id)
		var hole_mm: Vector3 = board.get_pin_world_position_mm(holes[pin_id])
		_check(pin_id + " is over its hole",
			Vector2(pin_mm.x - hole_mm.x, pin_mm.z - hole_mm.z).length() <= PinMounting.MAX_LEAD_BEND_MM * sqrt(2.0) + 0.01)
	var letters: Array = sides.keys()
	letters.sort()
	_check("One row on each side of the trench: %s" % [letters], letters.size() == 2 and letters[0] <= "E" and letters[1] >= "F")

	# GPIO4 drives an LED through a free hole of its column
	part.set_firmware_code(BLINK)
	var led: ComponentInstance = b.add(RED_LED, 0.0, 80.0)
	var resistor: ComponentInstance = b.add(RESISTOR, 30.0, 80.0)
	b.wire(board, _get_free_hole(board, holes["GPIO4"]), resistor, "LEAD_A")
	b.wire(resistor, "LEAD_B", led, "A")
	b.wire(led, "K", board, _get_free_hole(board, holes["GND_2"]))
	b.run()
	_check("The circuit through the breadboard works", led.is_led_lit())
	b.run(false)
	b.close()


## Another hole on the same clip.
func _get_free_hole(board: ComponentInstance, hole: String) -> String:
	for letter: String in ("ABCDE" if hole.left(1) <= "E" else "FGHIJ").split(""):
		if letter != hole.left(1) and not board.component_data.get_pin(letter + hole.substr(1)).is_empty():
			return letter + hole.substr(1)
	return ""


func _test_wroom_on_perfboard() -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(PERFBOARD, 0.0)
	var part: ComponentInstance = b.mount(WROOM, board, 1)
	_check("It snaps into the perfboard", part != null)
	if part == null:
		b.close()
		return
	var data: ComponentData = part.component_data
	var holes: Dictionary = part.get_mount()["holes"]
	for pin: Dictionary in data.pins:
		if not pin["id"] in data.mount["optional_pins"]:
			_check(pin["id"] + " has a pad", holes.has(pin["id"]))
		if holes.has(pin["id"]):
			_check(pin["id"] + " is not soldered yet", not board.has_pin_contact(holes[pin["id"]]))
	_check("No two pins share a pad", holes.values().size() == 30 + holes.keys().filter(
		func(id: String) -> bool: return id in data.mount["optional_pins"]).size())

	# Its legs come out of the solder side
	var legs: MeshInstance3D = _find_mesh(part, "MountLeads")
	_check_f("Legs below the board", _get_box_mm(legs).position.y,
		board.get_position_mm().y - PinMounting.PERFBOARD_PROTRUSION_MM, 0.05)
	b.inter.set_board_flipped(board, true, true)
	var top_mm: float = board.get_pin_world_position_mm("A1").y
	_check_f("Flipped, the legs stick out on top", _get_box_mm(legs).end.y, top_mm + PinMounting.PERFBOARD_PROTRUSION_MM, 0.1)
	for node: MeshInstance3D in _get_meshes(part):
		_check("Flipped, %s stays above the mat" % node.name, _get_box_mm(node).position.y > MAT_Y_MM)
	b.inter.set_board_flipped(board, false, true)

	# Solder is what connects
	part.set_firmware_code(BLINK)
	var led: ComponentInstance = b.add(RED_LED, 80.0)
	var resistor: ComponentInstance = b.add(RESISTOR, 100.0)
	b.wire(board, holes["GPIO4"], resistor, "LEAD_A")
	b.wire(resistor, "LEAD_B", led, "A")
	b.wire(led, "K", board, holes["GND_2"])
	b.run()
	_check("Unsoldered: dark", not led.is_led_lit())
	b.run(false)
	b.inter.solder_pad(board, holes["GPIO4"])
	b.run()
	_check("One of two pads: dark", not led.is_led_lit())
	b.run(false)
	b.inter.solder_pad(board, holes["GND_2"])
	_check("Soldered pads have contact", board.has_pin_contact(holes["GPIO4"]) and board.has_pin_contact(holes["GND_2"]))
	b.run()
	_check("Soldered: lit", led.is_led_lit())
	b.run(false)
	b.inter.undo()
	b.run()
	_check("Undo takes the solder away", not led.is_led_lit())
	b.run(false)
	b.inter.redo()
	b.run()
	_check("Redo brings it back", led.is_led_lit())
	b.run(false)
	b.close()


func _test_wroom_picking_on_perfboard() -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(PERFBOARD, 0.0)
	var part: ComponentInstance = b.mount(WROOM, board, 1)
	b.inter.set_board_flipped(board, true, true)
	b.inter.set_tool(WorkbenchInteraction.Tool.SOLDER)
	for pin_id: String in part.get_mount()["holes"]:
		var pad: String = part.get_mount()["holes"][pin_id]
		var pad_mm: Vector3 = board.get_pin_world_position_mm(pad)
		for tilt: Vector3 in [Vector3.ZERO, Vector3(120.0, 0.0, 60.0), Vector3(-90.0, 0.0, 150.0)]:
			var from: Vector3 = Units.mm_vec(pad_mm + Vector3(0.0, 200.0, 0.0) + tilt)
			var hit: Dictionary = b.inter.raycast_solder_ray(from, (Units.mm_vec(pad_mm) - from).normalized())
			_check("The iron finds pad %s" % pad, bool(hit["hit"]) and hit["board"] == board and hit["pad_id"] == pad)
	b.close()


func _get_state(b: Bench) -> Dictionary:
	var state: Dictionary = {}
	for comp: ComponentInstance in b.inter.get_placed_components():
		state[comp.instance_id] = [
			comp.component_data.id, comp.get_position_mm().snapped(Vector3.ONE * 0.001), snappedf(comp.get_rotation_deg(), 0.001),
			comp.get_mount(), comp.is_board_flipped(), comp.get_solder_snapshot() if comp.is_perfboard() else {},
		]
	return state


func _test_wroom_undo_and_save() -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(PERFBOARD, 0.0)
	var breadboard: ComponentInstance = b.add(BREADBOARD, -160.0)
	b.inter.get_history().clear()
	var empty: Dictionary = _get_state(b)
	var part: ComponentInstance = b.mount(WROOM, board, 1)
	var mounted: Dictionary = _get_state(b)
	b.inter.undo()
	_check_eq("Undo removes the part", _get_state(b), empty)
	b.inter.redo()
	_check_eq("Redo mounts it again", _get_state(b), mounted)
	part = board.get_mounted_parts()[0]
	b.inter.solder_pad(board, part.get_mount()["holes"]["3V3"])
	_check("Second board on the breadboard", b.mount(WROOM, breadboard, 0) != null)
	var before: Dictionary = _get_state(b)
	var saved: Dictionary = b.root.call("save_project", "wroom", TEST_DIR)
	_check("Saved", saved["ok"])
	b.inter.clear_workbench()
	var loaded: Dictionary = b.root.call("load_project", saved["path"])
	_check("Loaded: %s" % loaded["error"], loaded["ok"])
	_check_eq("Same bench", _get_state(b), before)
	b.close()


# ---------------------------------------------------------------------------
# Headers that point down
# ---------------------------------------------------------------------------
func _test_headers_down(id: String) -> void:
	var b: Bench = _open_bench()
	var part: ComponentInstance = b.add(id, 0.0)
	var data: ComponentData = part.component_data
	var pcb_top_mm: float = part.get_position_mm().y + float(data.get_mount_pins()[0]["pos_mm"].y)
	var legs_mm: float = data.mount["legs_mm"]
	_check("%s: legs of 6 to 8 mm (%.1f)" % [id, legs_mm], legs_mm >= 6.0 and legs_mm <= 8.0)
	_check_f(id + ": it stands on its pins", _get_box_mm(_find_mesh(part, BenchLegs.NODE_NAME)).position.y, MAT_Y_MM)
	for pin: Dictionary in data.get_mount_pins():
		var at_mm: Vector3 = part.get_pin_world_position_mm(pin["id"])
		_check_f("%s: %s is on the top pad" % [id, pin["id"]], at_mm.y, pcb_top_mm)
		# Nothing taller than a solder joint, over the whole pad
		for side: Vector2 in [Vector2.ZERO, Vector2(0.25, 0.25), Vector2(-0.25, 0.25), Vector2(0.6, 0.0), Vector2(0.0, -0.6)]:
			var foot: Vector3 = at_mm + Vector3(side.x, 1.0, side.y)
			_check("%s: no spike on %s" % [id, pin["id"]], not _is_hit(part, foot + Vector3(0.0, 15.0, 0.0), foot))
		_check("%s: solder on %s" % [id, pin["id"]], _is_hit(part, at_mm + Vector3(0.0, 1.0, 0.0), at_mm + Vector3(0.0, 0.1, 0.0)))
		var low := Vector3(at_mm.x, MAT_Y_MM + legs_mm * 0.5, at_mm.z)
		_check("%s: leg under %s" % [id, pin["id"]], _is_hit(part, low + Vector3(1.0, 0.0, 0.0), low))
	b.close()


func _test_legs_go_into_the_board(id: String) -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(BREADBOARD, 0.0)
	var loose: ComponentInstance = b.add(id, 0.0, 120.0)
	var bench_legs: MeshInstance3D = _find_mesh(loose, BenchLegs.NODE_NAME)
	_check(id + ": legs on the mat", bench_legs != null and bench_legs.visible)
	var part: ComponentInstance = b.mount(id, board, 0)
	_check(id + ": mounts", part != null)
	if part == null:
		b.close()
		return
	var top_mm: float = board.get_position_mm().y + board.component_data.dimensions_mm.y
	_check(id + ": the straight legs are hidden", not _find_mesh(part, BenchLegs.NODE_NAME).visible)
	_check_f(id + ": the legs reach into the clips", _get_box_mm(_find_mesh(part, "MountLeads")).position.y,
		top_mm - PinMounting.BREADBOARD_DEPTH_MM, 0.05)
	var lowest: float = INF
	for node: MeshInstance3D in _get_meshes(part):
		if node.name != &"MountLeads":
			lowest = minf(lowest, _get_box_mm(node).position.y)
	_check_f(id + ": the board rests on its strips", lowest, top_mm + float(part.component_data.mount["standoff_mm"]), 0.05)
	_check(id + ": about 2.5 mm above the breadboard", absf(lowest - top_mm - 2.5) <= 0.25)
	# Taken off again it stands on its own legs
	b.inter.select_component(part)
	b.inter.start_move_selected(true)
	b.inter.move_selected_to_mm(Vector3(0.0, MAT_Y_MM, -120.0))
	b.inter.confirm_move()
	_check(id + ": legs again after it is taken off", not part.is_mounted() and _find_mesh(part, BenchLegs.NODE_NAME).visible)
	_check_f(id + ": it stands on the mat", _get_box_mm(_find_mesh(part, BenchLegs.NODE_NAME)).position.y, MAT_Y_MM, 0.02)
	b.close()


# ---------------------------------------------------------------------------
# Connectors
# ---------------------------------------------------------------------------
## The housing starts at the mouth, points along the axis, and the wire leaves it at the back.
func _check_seated(tag: String, wire: WireInstance, index: int, mouth_mm: Vector3, axis: Vector3, is_socket: bool) -> void:
	var sleeve: MeshInstance3D = wire.get_sleeves()[index]
	_check("%s: no gap at the mouth" % tag, Units.to_mm_v3(sleeve.global_position).distance_to(mouth_mm) <= GAP_MM)
	_check("%s: along the axis" % tag, sleeve.global_basis.y.normalized().is_equal_approx(axis))
	_check("%s: %s" % [tag, "socket" if is_socket else "plug"], sleeve.mesh == WireInstance.get_sleeve_mesh(is_socket))
	var path: PackedVector3Array = wire.get_path_mm()
	if index == 1:
		path.reverse()
	var back_mm: Vector3 = mouth_mm + axis * WireInstance.SLEEVE_SIZE_MM.y
	_check("%s: the wire comes out of the back" % tag, path[1].distance_to(back_mm) <= GAP_MM)
	_check("%s: and goes on that way" % tag, back_mm.direction_to(path[2]).dot(axis) > 0.9)


func _test_male_pins() -> void:
	for id: String in MALE_PINS:
		for steps: int in [0, 1]:
			var b: Bench = _open_bench()
			var part: ComponentInstance = b.add(id, 0.0, 0.0, steps)
			var board: ComponentInstance = b.add(BREADBOARD, 0.0, 100.0)
			var axis: Vector3 = (MALE_PINS[id][1] as Vector3).rotated(Vector3.UP, deg_to_rad(part.get_rotation_deg()))
			for i: int in MALE_PINS[id][0].size():
				var pin_id: String = MALE_PINS[id][0][i]
				var tag: String = "%s %s" % [id, pin_id]
				var length_mm: float = part.component_data.get_pin(pin_id)["male_pin"]["length_mm"]
				var tip_mm: Vector3 = part.get_pin_world_position_mm(pin_id)
				var foot_mm: Vector3 = tip_mm - axis * length_mm
				_check_seated(tag, b.wire(part, pin_id, board, "A%d" % (i * 3 + 5)), 0, foot_mm, axis, true)
				_check(tag + ": the socket takes in the whole pin", length_mm > 0.0 and length_mm < WireInstance.SLEEVE_SIZE_MM.y)
				# The plastic of the header ends where the housing starts: there, but not above it
				var side: Vector3 = axis.cross(Vector3.UP if absf(axis.y) < 0.5 else Vector3.RIGHT) * 0.75
				_check(tag + ": the housing touches the plastic",
					_is_hit(part, foot_mm + side + axis * 0.05, foot_mm + side - axis * 0.12))
				_check(tag + ": the plastic is not inside the housing",
					not _is_hit(part, foot_mm + side + axis * 6.0, foot_mm + side + axis * 0.02))
			b.close()


func _test_flat_pads() -> void:
	for id: String in PAD_BOARDS:
		var b: Bench = _open_bench()
		var part: ComponentInstance = b.add(id, 0.0)
		var board: ComponentInstance = b.add(BREADBOARD, 0.0, 100.0)
		for i: int in 4:
			var pin: Dictionary = part.component_data.get_mount_pins()[i * 4]
			_check_seated("%s %s" % [id, pin["id"]], b.wire(part, pin["id"], board, "A%d" % (i * 3 + 5)), 0,
				part.get_pin_world_position_mm(pin["id"]), Vector3.UP, false)
			# The surface of the board is right below the housing, beside the solder joint
			var edge: Vector3 = part.get_pin_world_position_mm(pin["id"]) + Vector3(0.0, 0.0, -signf(pin["pos_mm"].z) * 1.15)
			_check("%s %s: the housing is on the board" % [id, pin["id"]],
				_is_hit(part, edge + Vector3(0.0, 0.25, 0.0), edge - Vector3(0.0, 0.25, 0.0)))
		b.close()


func _test_holes() -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(BREADBOARD, 0.0)
	var perfboard: ComponentInstance = b.add(PERFBOARD, 140.0)
	var tops: Array[float] = []
	for host: ComponentInstance in [board, perfboard]:
		tops.append(host.get_position_mm().y + host.component_data.dimensions_mm.y)
	for i: int in 4:
		var hole: String = "%s%d" % ["ADFJ"[i], 5 + i * 3]
		var wire: WireInstance = b.wire(board, hole, perfboard, "%s%d" % ["ADFJ"[i], 2 + i * 3])
		for end: int in 2:
			var at_mm: Vector3 = wire.get_endpoint_a_mm() if end == 0 else wire.get_endpoint_b_mm()
			_check_seated("Hole %s, end %d" % [hole, end], wire, end, at_mm, Vector3.UP, false)
			_check_f("Hole %s, end %d is flush with the board" % [hole, end], at_mm.y, tops[end], 0.05)
			var tip_mm: float = tops[end] - _get_box_mm(wire.get_sleeves()[end]).position.y
			_check("Hole %s, end %d: the tip is in the hole (%.2f mm)" % [hole, end, tip_mm], tip_mm >= 0.95 and tip_mm <= 1.55)
	b.close()


func _test_horizontal_header() -> void:
	var b: Bench = _open_bench()
	var part: ComponentInstance = b.add(BLUE_PILL, 0.0)
	var board: ComponentInstance = b.add(BREADBOARD, 0.0, 80.0)
	var top_mm: float = part.get_pin_world_position_mm("PB12").y
	for pin_id: String in MALE_PINS[BLUE_PILL][0]:
		var wire: WireInstance = b.wire(part, pin_id, board, "A%d" % (20 + b.wm.get_wire_count() * 3))
		var box: AABB = _get_box_mm(wire.get_sleeves()[0])
		_check("%s: the socket is above the board" % pin_id, box.position.y > top_mm)
		_check("%s: the wire leaves past the edge" % pin_id,
			wire.get_path_mm()[1].x > part.get_position_mm().x + part.component_data.dimensions_mm.x * 0.5)
		var lowest: float = INF
		for point: Vector3 in wire.get_path_mm():
			lowest = minf(lowest, point.y)
		_check("%s: the wire turns up, not into the board" % pin_id, lowest > MAT_Y_MM)
		wire.set_bends_mm(PackedVector3Array([Vector3(60.0, 775.0, 30.0)]))
		_check_seated("%s with a bend" % pin_id, wire, 0,
			part.get_pin_world_position_mm(pin_id) - Vector3.RIGHT * part.component_data.get_pin(pin_id)["male_pin"]["length_mm"],
			Vector3.RIGHT, true)
	b.close()


## The preview runs like the wire that it becomes, and has no connectors.
func _test_preview() -> void:
	var b: Bench = _open_bench()
	var part: ComponentInstance = b.add(BLUE_PILL, 0.0)
	var nano: ComponentInstance = b.add(NANO, 0.0, 60.0)
	for link: Array in [["SWCLK", "ICSP_SCK"], ["PB12", "D9"]]:
		b.wm.begin_preview(part, link[0])
		b.wm.update_preview(nano.get_pin_collider_world_position_mm(link[1]), nano, link[1])
		var preview: MeshInstance3D = b.wm.get_preview_mesh_instance()
		var box: AABB = preview.mesh.get_aabb()
		_check("%s: no connectors on the preview" % link[0], preview.get_child_count() == 0)
		var wire: WireInstance = b.wm.commit_preview(nano, link[1])
		_check("%s: the wire looks like its preview" % link[0], box.is_equal_approx(wire.get_mesh_instance().mesh.get_aabb()))
	b.close()


## On a board that is turned over, connectors hang from its parts, and the ones in its pads stand on top.
func _test_turned_over() -> void:
	var b: Bench = _open_bench()
	var board: ComponentInstance = b.add(PERFBOARD, 0.0)
	var nano: ComponentInstance = b.mount(NANO, board, 1)
	var other: ComponentInstance = b.add(BREADBOARD, 0.0, 110.0)
	var wires: Array[WireInstance] = [
		b.wire(nano, "D4", other, "A10"), b.wire(nano, "ICSP_SCK", other, "A14"), b.wire(board, "L16", other, "A18"),
	]
	b.inter.set_board_flipped(board, true, true)
	b.wm.refresh_all_wires()
	var male_mm: float = nano.component_data.get_pin("ICSP_SCK")["male_pin"]["length_mm"]
	_check_seated("Pad", wires[0], 0, nano.get_pin_collider_world_position_mm("D4"), Vector3.DOWN, false)
	_check_seated("ICSP", wires[1], 0, nano.get_pin_collider_world_position_mm("ICSP_SCK") + Vector3.UP * male_mm, Vector3.DOWN, true)
	_check_seated("Solder side", wires[2], 0, board.get_pin_world_position_mm("L16"), Vector3.UP, false)
	for wire: WireInstance in wires:
		for point: Vector3 in wire.get_path_mm():
			if point.y < MAT_Y_MM + WireData.DEFAULT_RADIUS_MM:
				_check("%s: the wire stays above the mat (%s)" % [wire.wire_data.pin_a_id, point], false)
	b.inter.set_board_flipped(board, false, true)
	b.wm.refresh_all_wires()
	_check_seated("Turned back", wires[0], 0, nano.get_pin_collider_world_position_mm("D4"), Vector3.UP, false)
	b.close()


func _test_live_edits() -> void:
	var b: Bench = _open_bench()
	var part: ComponentInstance = b.add(BLUE_PILL, 0.0)
	var board: ComponentInstance = b.add(BREADBOARD, 0.0, 100.0)
	var wire: WireInstance = b.wire(part, "SWDIO", board, "A20")
	var length_mm: float = part.component_data.get_pin("SWDIO")["male_pin"]["length_mm"]
	for turn_deg: float in [90.0, 180.0, 37.0]:
		part.set_rotation_deg(turn_deg)
		part.set_position_mm(part.get_position_mm() + Vector3(7.0, 0.0, -4.0))
		_check("%d°: the wire notices" % int(turn_deg), wire.refresh_geometry())
		var axis: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(turn_deg))
		_check_seated("%d°" % int(turn_deg), wire, 0, part.get_pin_world_position_mm("SWDIO") - axis * length_mm, axis, true)
	_check("Nothing to do without a change", not wire.refresh_geometry())
	var bodies: Array[Node] = wire.find_children("*", "CollisionObject3D", true, false)
	_check("One body, on the wire layer", bodies.size() == 1 and (bodies[0] as StaticBody3D).collision_layer == ComponentFactory.WIRE_COLLISION_MASK)
	var before: Transform3D = wire.get_sleeves()[0].transform
	wire.set_short_circuit(true)
	_check("A short circuit leaves the connector alone",
		wire.get_sleeves()[0].transform == before and wire.get_sleeves()[0].material_override == null)
	wire.set_short_circuit(false)
	b.close()


## Which connector a pin gets comes from its data.
func _test_no_component_ids() -> void:
	var source: String = FileAccess.get_file_as_string("res://scripts/wiring/wire_instance.gd")
	for data: ComponentData in _registry().get_all():
		_check("WireInstance does not name " + data.id, not source.contains(data.id))
