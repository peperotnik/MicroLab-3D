extends SceneTree
## Perfboard & soldering: end-to-end verification suite.
## 36-component library, mathematical perfboard pad picking, Flip Board, the Solder tool, the
## electrical chain through solder bridges (simulation, shorts, multimeter) and the save / load
## round trip. Keys and clicks are pushed through the viewport, so the HUD, camera, interaction and
## workshop handle them as they would from a real keyboard and mouse.
## Run: godot --headless --path . --script res://tests/test_perfboard_soldering.gd
## Exit code 0 = all passed, 1 = failure.

const TEST_DIR: String = "user://test_perfboard_soldering"
const BOARD_ID: String = "perfboard_50x70"
const PITCH_MM: float = 2.54
const THICKNESS_MM: float = 1.6
const LIFT_MM: float = 35.0
const POS_EPS_MM: float = 0.002
const TOP_BAR_LIMIT_PX: float = 1600.0
const LAYOUT_FRAMES: int = 3
const COMPONENT_IDS: Array[String] = [
	"arduino_nano", "arduino_uno", "battery_9v", "battery_aa_1v5",
	"breadboard_830", "button_tactile_6mm", "buzzer_piezo_5v", "capacitor_ceramic", "capacitor_electrolytic",
	"diode_1n4007", "esp32_c3_supermini", "esp32_s3_devkitc",
	"esp32_wroom_32", "led_5mm_red", "led_5mm_rgb", "oled_ssd1306_096", "perfboard_50x70",
	"potentiometer_10k", "power_supply_5v", "power_supply_bench", "mosfet_n_irlz44n", "relay_5v_spdt", "transistor_npn_2n2222", "resistor_10k", "resistor_220",
	"joystick_ky023", "sensor_ds18b20", "sensor_hcsr04", "sensor_ldr", "sensor_pir_hc_sr501", "servo_sg90", "stm32_bluepill", "switch_toggle",
	"motor_dc_3_6v", "ws2812b_strip_8", "display_7seg_1digit",
	"led_matrix_8x8", "display_7seg_4digit_tm1637", "ws2812b_ring_12", "lcd_16x2_i2c", "tft_spi_160x128",
	"rotary_encoder_ky040", "keypad_4x4", "sensor_dht22", "sensor_mpu6050", "driver_l298n", "driver_uln2003", "stepper_28byj48",
]
## C5 -> E7 with a turn: the 5 V side of the LED circuit.
const CHAIN: Array = [["C5", "C6"], ["C6", "C7"], ["C7", "D7"], ["D7", "E7"]]
const CHAIN_PADS: Array[String] = ["C5", "C6", "C7", "D7", "E7"]
## E7 -> H7, where a ground wire waits.
const SHORTING_CHAIN: Array = [["E7", "F7"], ["F7", "G7"], ["G7", "H7"]]

var _failures: int = 0
var _checks: int = 0
var _frame: int = 0
var _layout_viewport: SubViewport
var _layout_hud: WorkshopHUD


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 1:
		_test_component_library()
		_test_pad_picking()
		_test_flip_board()
		for flipped: bool in [false, true]:
			_test_solder_tool(flipped)
			_test_solder_escape(flipped)
			_test_solder_simulation_lock(flipped)
			_test_circuit_and_multimeter(flipped)
		_test_round_trip()
		_open_layout_hud()
	if _frame <= LAYOUT_FRAMES:
		return false
	if _frame == LAYOUT_FRAMES + 1:
		_test_top_bar_layout()
		_layout_viewport.queue_free()
		return false
	# One frame later every queued node is gone
	_check_f("No orphan nodes remain", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), 0.0)

	if _failures == 0:
		print("=== Perfboard & Soldering Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Perfboard & Soldering Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)
	return true


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
class Bench:
	extends RefCounted
	var root: Node3D
	var inter: WorkbenchInteraction
	var wm: WireManager
	var hud: WorkshopHUD
	var panel: InspectorPanel
	var sim: CircuitSimulator
	var graph: CircuitGraph
	var meter: Multimeter
	var cam_rig: CameraRig
	var history: CommandHistory
	var board: ComponentInstance

	func close() -> void:
		root.get_parent().remove_child(root)
		root.free()

	func add(component_id: String, x_mm: float, z_mm: float) -> ComponentInstance:
		return inter.place_component_at_mm(component_id, x_mm, z_mm)

	func wire(a: ComponentInstance, pin_a: String, b: ComponentInstance, pin_b: String) -> WireInstance:
		return wm.add_wire(a, pin_a, b, pin_b)

	func simulating() -> bool:
		return root.call("is_simulating")

	func solder() -> SolderData:
		return board.get_solder()

	## (soldered pads, bridges)
	func counts() -> Vector2i:
		return Vector2i(solder().soldered_pads.size(), solder().solder_bridges.size())

	## What the meshes draw, which must always match counts().
	func drawn() -> Vector2i:
		var visuals: SolderVisuals = board.get_solder_visuals()
		if visuals == null:
			return Vector2i.ZERO
		if visuals.get_wick_count() != visuals.get_blob_count():
			return Vector2i(-1, -1)
		return Vector2i(visuals.get_blob_count(), visuals.get_bridge_count())

	## True when the netlist, wire highlights and HUD banner all agree on a short (or on none).
	func shows_short(expected: bool) -> bool:
		var red_wires: int = 0
		for wire_inst: WireInstance in wm.get_wires():
			red_wires += 1 if wire_inst.is_short_circuit else 0
		return (
			graph.has_short_circuit() == expected
			and hud.is_short_circuit_banner_visible() == expected
			and red_wires == graph.get_short_circuit_wire_ids().size()
			and (red_wires > 0) == expected
		)

	func screen(world_mm: Vector3) -> Vector2:
		return cam_rig.get_camera().unproject_position(Units.mm_vec(world_mm))

	func pad_pos(pad_id: String) -> Vector2:
		return screen(board.get_pin_world_position_mm(pad_id))

	func between(pad_a: String, pad_b: String) -> Vector2:
		return screen((
			board.get_pin_world_position_mm(pad_a) + board.get_pin_world_position_mm(pad_b)
		) * 0.5)

	func push(event: InputEvent) -> void:
		root.get_viewport().push_input(event, true)

	func motion(pos: Vector2) -> void:
		var ev := InputEventMouseMotion.new()
		ev.position = pos
		ev.global_position = pos
		ev.relative = Vector2(14.0, 9.0)
		push(ev)

	func mouse(button: MouseButton, pressed: bool, pos: Vector2) -> void:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		push(ev)

	func click_at(pos: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
		mouse(button, true, pos)
		mouse(button, false, pos)

	func click(pad_id: String) -> void:
		click_at(pad_pos(pad_id))

	func right_click(pad_id: String) -> void:
		click_at(pad_pos(pad_id), MOUSE_BUTTON_RIGHT)

	func drag(pad_a: String, pad_b: String) -> void:
		mouse(MOUSE_BUTTON_LEFT, true, pad_pos(pad_a))
		motion(pad_pos(pad_b))
		mouse(MOUSE_BUTTON_LEFT, false, pad_pos(pad_b))

	## A full press and release of a real key.
	func key(code: Key, ctrl: bool = false, shift: bool = false) -> void:
		for pressed: bool in [true, false]:
			var ev := InputEventKey.new()
			ev.keycode = code
			ev.physical_keycode = code
			ev.ctrl_pressed = ctrl
			ev.shift_pressed = shift
			ev.pressed = pressed
			push(ev)

	## Clears the probes and places them again: a pad is clicked, another part's pin is placed directly.
	func probe(red: Variant, black: Variant) -> void:
		meter.clear_probes()
		for end: Variant in [red, black]:
			if end is String:
				click(end)
			else:
				meter.place_probe(end[0], end[1])

	func read(mode: Multimeter.MeterMode) -> String:
		meter.set_mode(mode)
		return meter.get_reading_text()

	func find(component_id: String) -> ComponentInstance:
		for comp: ComponentInstance in inter.get_placed_components():
			if comp.component_data.id == component_id:
				return comp
		return null


func _open_workshop() -> Bench:
	var b := Bench.new()
	b.root = (load("res://scenes/workshop/workshop.tscn") as PackedScene).instantiate() as Node3D
	get_root().add_child(b.root)
	b.inter = b.root.call("get_interaction")
	b.wm = b.root.call("get_wire_manager")
	b.hud = b.root.call("get_hud")
	b.panel = b.hud.get_inspector_panel()
	b.sim = b.root.call("get_simulator")
	b.graph = b.root.call("get_circuit_graph")
	b.meter = b.root.call("get_multimeter")
	b.cam_rig = b.root.call("get_camera_rig")
	b.history = b.inter.get_history()
	return b


## A workshop with one perfboard in the middle and the camera close enough to click single pads.
func _open_bench(flipped: bool = false) -> Bench:
	var b: Bench = _open_workshop()
	b.board = b.add(BOARD_ID, 0.0, 0.0)
	b.cam_rig.zoom_by_factor(0.2)
	b.cam_rig.snap_orbit_to_target()
	if flipped:
		b.inter.select_component(b.board)
		b.key(KEY_F)
	return b


func _side(flipped: bool) -> String:
	return " (solder side up)" if flipped else " (top side up)"


# ---------------------------------------------------------------------------
# 1. Component library
# ---------------------------------------------------------------------------
func _test_component_library() -> void:
	var reg := ComponentRegistry.new()
	_check("Registry loads 48 components", reg.load_from_directory() == 48 and COMPONENT_IDS.size() == 48)
	_check("Registry has zero errors: %s" % str(reg.get_errors()), reg.get_errors().is_empty())

	for id: String in COMPONENT_IDS:
		var data: ComponentData = reg.get_component(id)
		_check("%s is registered" % id, data != null)
		if data == null:
			continue
		var comp: ComponentInstance = ComponentFactory.create_instance(data)
		get_root().add_child(comp)
		var body := comp.get_node_or_null("CollisionBody") as StaticBody3D
		_check("%s has a body collider on Layer 2" % id,
			body != null and body.collision_layer == ComponentFactory.COMPONENT_COLLISION_MASK)
		_check("%s has visible meshes" % id, not comp.find_children("*", "MeshInstance3D", true, false).is_empty())
		if not data.model_path.is_empty() and ResourceLoader.exists(data.model_path):
			_check("%s uses its .glb model" % id, comp.uses_glb_model)
		if id == BOARD_ID:
			_check_perfboard_build(comp)
		elif data.has_pin_grid():
			# Breadboard holes are picked mathematically and must never create physics bodies
			_check("%s has no pin colliders" % id,
				not data.pins.is_empty() and comp.get_pin_colliders().is_empty())
		else:
			var missing: PackedStringArray = []
			for pin: Dictionary in data.pins:
				var collider: StaticBody3D = comp.get_pin_collider(String(pin["id"]))
				if collider == null or collider.collision_layer != ComponentFactory.PIN_COLLISION_MASK:
					missing.append(String(pin["id"]))
			_check("%s has a Layer 3 collider per pin (bad: %s)" % [id, ", ".join(missing)],
				not data.pins.is_empty() and missing.is_empty()
				and comp.get_pin_colliders().size() == data.pins.size())
		comp.free()

	var b: Bench = _open_workshop()
	for i: int in range(COMPONENT_IDS.size()):
		b.add(COMPONENT_IDS[i], -400.0 + 200.0 * float(i % 5), -200.0 + 150.0 * float(i / 5))
	_check("All 48 stand on one bench", b.inter.get_placed_components().size() == 48)
	_check("An unwired bench has no nets or shorts", b.graph.get_net_count() == 0 and b.shows_short(false))
	b.close()


func _check_perfboard_build(board: ComponentInstance) -> void:
	_check("Perfboard has 192 pads", board.component_data.pins.size() == 192)
	var rings: Array[Node] = board.find_children("*", "MultiMeshInstance3D", true, false)
	_check("Pads are one MultiMeshInstance3D per face", rings.size() == 2)
	for node: MultiMeshInstance3D in rings:
		_check("%s draws 192 pads" % node.name, node.multimesh.instance_count == 192)
	_check("Zero per-pad colliders",
		board.get_pin_colliders().is_empty() and board.get_node_or_null("PinColliders") == null)
	_check("Exactly one body and one shape on the whole board",
		board.find_children("*", "CollisionObject3D", true, false).size() == 1
		and board.find_children("*", "CollisionShape3D", true, false).size() == 1)


# ---------------------------------------------------------------------------
# 2. Pad picking and Flip Board
# ---------------------------------------------------------------------------
func _pick(b: Bench, point_mm: Vector3) -> Dictionary:
	return b.inter.raycast_pin_ray(Units.mm_v3(point_mm.x, point_mm.y + 120.0, point_mm.z), Vector3.DOWN)


func _test_pad_picking() -> void:
	var b: Bench = _open_bench()
	b.inter.select_component(b.board)
	var rest_c4: Vector3 = b.board.get_pin_world_position_mm("C4")
	for flipped: bool in [false, true]:
		var side: String = _side(flipped)
		if flipped:
			b.key(KEY_F)
		_check("Board orientation" + side, b.board.is_board_flipped() == flipped)
		var wrong: PackedStringArray = []
		for pin: Dictionary in b.board.component_data.pins:
			var target: Vector3 = b.board.get_pin_world_position_mm(pin["id"])
			var hit: Dictionary = _pick(b, target)
			if not bool(hit["hit"]) or hit["pin_id"] != pin["id"] or hit["component_instance"] != b.board:
				wrong.append(pin["id"])
		_check("All 192 pads pick%s (wrong: %s)" % [side, ", ".join(wrong)], wrong.is_empty())

		var c4: Vector3 = b.board.get_pin_world_position_mm("C4")
		var d4: Vector3 = b.board.get_pin_world_position_mm("D4")
		var c5: Vector3 = b.board.get_pin_world_position_mm("C5")
		_check_f("2.54 mm between columns" + side, c4.distance_to(d4), PITCH_MM, POS_EPS_MM)
		_check_f("2.54 mm between rows" + side, c4.distance_to(c5), PITCH_MM, POS_EPS_MM)
		_check("1.0 mm off center still picks the pad" + side, _pick(b, c4 + (d4 - c4).normalized())["pin_id"] == "C4")
		_check("Past half a pitch picks the neighbor" + side, _pick(b, c4.lerp(d4, 0.6))["pin_id"] == "D4")
		_check("The middle of four pads picks nothing" + side,
			not bool(_pick(b, c4 + (d4 - c4) * 0.5 + (c5 - c4) * 0.5)["hit"]))
		for pad_id: String in ["C4", "F8", "J12"]:
			var hit: Dictionary = b.inter.raycast_pin_from_screen(b.pad_pos(pad_id))
			_check("%s picks from the screen%s" % [pad_id, side], bool(hit["hit"]) and hit["pin_id"] == pad_id)
		b.motion(b.pad_pos("F8"))
		_check("Hover readout" + side, b.hud.get_pin_hover_readout_text() == "Perfboard 50x70 · F8 [analog]")

	var flipped_c4: Vector3 = b.board.get_pin_world_position_mm("C4")
	# The board turns about its local X axis, so rows mirror and columns stay
	_check_v3("Solder side view mirrors and lifts the pads", flipped_c4,
		Vector3(rest_c4.x, rest_c4.y + LIFT_MM, -rest_c4.z))
	b.close()


func _test_flip_board() -> void:
	var b: Bench = _open_bench()
	var psu: ComponentInstance = b.add("power_supply_5v", -90.0, 40.0)
	var wire: WireInstance = b.wire(psu, "5V", b.board, "C4")
	var rest_mm: Vector3 = b.board.get_position_mm()
	b.inter.select_component(b.board)

	b.key(KEY_F)
	_check("F flips the selected board", b.board.is_board_flipped()
		and b.panel.get_perfboard_side_text() == "Bottom (Solder Side)")
	var path: PackedVector3Array = wire.get_path_mm()
	_check_v3("The wire is rebuilt onto the flipped pad",
		path[path.size() - 1], b.board.get_pin_world_position_mm("C4"))

	b.key(KEY_G)
	_check("G cannot move a flipped board", b.inter.get_mode() == WorkbenchInteraction.Mode.IDLE)
	b.key(KEY_R)
	_check("R cannot rotate it", b.board.get_rotation_deg() == 0.0)
	_check("Transform edits are refused", not b.inter.set_selected_transform_mm(40.0, 40.0, 45.0))
	_check("Inspector transform fields are locked", not b.panel.get_pos_x_spinbox().editable
		and not b.panel.get_pos_z_spinbox().editable and not b.panel.get_rot_y_spinbox().editable
		and b.panel.get_rotate_button().disabled)
	_check("The resting pose is untouched", b.board.get_position_mm() == rest_mm)
	_check("Flipping is not an Undo step", not b.history.can_undo())

	# The real Wire tool, on the solder side
	b.key(KEY_2)
	b.click("J2")
	b.click("J8")
	_check("A wire can be drawn on the solder side", b.wm.has_wire_between(b.board, "J2", b.board, "J8"))
	b.key(KEY_1)

	b.inter.select_component(b.board)
	b.key(KEY_F)
	_check("F puts the board back", not b.board.is_board_flipped()
		and b.panel.get_perfboard_side_text() == "Top (Component Side)")
	for attached: WireInstance in b.wm.get_wires():
		path = attached.get_path_mm()
		_check_v3("Attached wires are rebuilt on the way back",
			path[path.size() - 1], b.board.get_pin_world_position_mm(attached.wire_data.pin_b_id))
	b.key(KEY_R)
	_check("R works again", is_equal_approx(b.board.get_rotation_deg(), 90.0))
	b.close()


# ---------------------------------------------------------------------------
# 3. Solder tool
# ---------------------------------------------------------------------------
func _test_solder_tool(flipped: bool) -> void:
	var side: String = _side(flipped)
	var b: Bench = _open_bench(flipped)
	b.key(KEY_3)
	_check("3 selects the Solder tool" + side, b.inter.get_tool() == WorkbenchInteraction.Tool.SOLDER
		and b.hud.get_active_tool_id() == "solder" and b.hud.get_solder_tool_button().button_pressed)
	var camera_before: Transform3D = b.cam_rig.get_camera().global_transform

	b.click("F8")
	_check("LMB solders a pad" + side, b.counts() == Vector2i(1, 0) and b.solder().is_pad_soldered("F8")
		and b.drawn() == b.counts())
	for target: String in ["E8", "G8", "F7", "F9"]:
		b.drag("F8", target)
		_check("Dragging to %s bridges it%s" % [target, side], b.solder().has_bridge("F8", target))
	_check("Four orthogonal bridges" + side, b.counts() == Vector2i(5, 4) and b.drawn() == b.counts())

	var recorded: int = b.history.get_undo_count()
	for target: String in ["E7", "G9", "E10", "H7", "D9"]:
		b.hud.hide_toast()
		b.drag("F8", target)
		_check("F8 - %s is rejected%s" % [target, side], b.counts() == Vector2i(5, 4)
			and b.history.get_undo_count() == recorded and b.hud.is_toast_error())

	if flipped:
		b.click_at(b.between("F8", "G8"), MOUSE_BUTTON_RIGHT)
		_check("RMB on a bridge removes only the bridge", b.counts() == Vector2i(5, 3)
			and not b.solder().has_bridge("F8", "G8"))
		b.key(KEY_Z, true)
		_check("Ctrl+Z restores it", b.counts() == Vector2i(5, 4))
	b.right_click("F8")
	_check("RMB on a pad removes its joint and bridges" + side, b.counts() == Vector2i(4, 0) and b.drawn() == b.counts())

	var total: int = b.history.get_undo_count()
	var full_state: Dictionary = b.board.get_solder_snapshot()
	for i: int in range(total):
		b.key(KEY_Z, true)
	_check("Ctrl+Z undoes every solder edit" + side, b.counts() == Vector2i.ZERO and b.drawn() == Vector2i.ZERO
		and not b.history.can_undo())
	for i: int in range(total):
		if i % 2 == 0:
			b.key(KEY_Y, true)
		else:
			b.key(KEY_Z, true, true)
	_check("Ctrl+Y and Ctrl+Shift+Z redo every one" + side, b.board.get_solder_snapshot() == full_state
		and b.drawn() == b.counts() and not b.history.can_redo())
	_check("Soldering never moves the camera" + side,
		b.cam_rig.get_camera().global_transform.is_equal_approx(camera_before))
	b.close()


func _test_solder_escape(flipped: bool) -> void:
	var side: String = _side(flipped)
	var b: Bench = _open_bench(flipped)
	b.key(KEY_3)
	b.mouse(MOUSE_BUTTON_LEFT, true, b.pad_pos("F8"))
	_check("A stroke is in progress" + side, b.inter.is_solder_bridge_in_progress())
	b.key(KEY_ESCAPE)
	_check("Esc cancels the stroke and keeps the tool" + side, not b.inter.is_solder_bridge_in_progress()
		and b.inter.get_tool() == WorkbenchInteraction.Tool.SOLDER and not b.hud.is_pause_open())
	b.mouse(MOUSE_BUTTON_LEFT, false, b.pad_pos("F8"))
	_check("The late release solders nothing" + side, b.counts() == Vector2i.ZERO)
	b.key(KEY_ESCAPE)
	_check("Esc leaves the tool without opening Pause" + side,
		b.inter.get_tool() == WorkbenchInteraction.Tool.SELECT and not b.hud.is_pause_open()
		and not b.hud.get_solder_tool_button().button_pressed)
	b.key(KEY_ESCAPE)
	_check("Only the next Esc opens Pause" + side, b.hud.is_pause_open())
	b.key(KEY_ESCAPE)
	_check("And closes it again" + side, not b.hud.is_pause_open())
	b.close()


func _test_solder_simulation_lock(flipped: bool) -> void:
	var side: String = _side(flipped)
	var b: Bench = _open_bench(flipped)
	b.key(KEY_3)
	b.drag("F8", "F9")
	b.mouse(MOUSE_BUTTON_LEFT, true, b.pad_pos("F8"))
	b.key(KEY_P)
	_check("P starts the simulation and leaves the tool" + side, b.simulating()
		and b.inter.get_tool() == WorkbenchInteraction.Tool.SELECT and not b.inter.is_solder_bridge_in_progress()
		and b.hud.get_solder_tool_button().disabled)
	b.mouse(MOUSE_BUTTON_LEFT, false, b.pad_pos("F8"))
	b.key(KEY_3)
	_check("3 is locked" + side, b.inter.get_tool() == WorkbenchInteraction.Tool.SELECT)
	b.click("H10")
	b.right_click("F8")
	b.key(KEY_Z, true)
	_check("No click or Ctrl+Z edits solder" + side, b.counts() == Vector2i(2, 1))
	_check("Every solder edit is refused" + side,
		not b.inter.solder_pad(b.board, "A1") and not b.inter.desolder_pad(b.board, "F8")
		and not b.inter.add_solder_bridge(b.board, "A1", "A2")
		and not b.inter.remove_solder_bridge(b.board, "F8", "F9") and not b.inter.clear_solder(b.board))
	b.key(KEY_P)
	b.key(KEY_3)
	_check("P unlocks soldering again" + side, not b.simulating()
		and b.inter.get_tool() == WorkbenchInteraction.Tool.SOLDER and b.counts() == Vector2i(2, 1))
	b.close()


# ---------------------------------------------------------------------------
# 4. Electrical chain: 5V -> bridges -> 220 ohm -> LED -> GND
# ---------------------------------------------------------------------------
## Wires only, without any solder. H7 holds a second ground wire for the short circuit.
func _build_led_circuit(b: Bench) -> Dictionary:
	var parts: Dictionary = {
		"psu": b.add("power_supply_5v", 80.0, -40.0),
		"res": b.add("resistor_220", 80.0, 0.0),
		"led": b.add("led_5mm_red", 80.0, 40.0),
	}
	b.wire(parts["psu"], "5V", b.board, "C5")
	b.wire(b.board, "E7", parts["res"], "LEAD_A")
	b.wire(parts["res"], "LEAD_B", parts["led"], "A")
	b.wire(parts["led"], "K", parts["psu"], "GND")
	b.wire(b.board, "H7", parts["psu"], "GND")
	return parts


func _test_circuit_and_multimeter(flipped: bool) -> void:
	var side: String = _side(flipped)
	var b: Bench = _open_bench(flipped)
	var parts: Dictionary = _build_led_circuit(b)
	var led_id: String = (parts["led"] as ComponentInstance).instance_id
	var ground: Array = [parts["psu"], "GND"]

	b.key(KEY_3)
	for i: int in range(CHAIN.size() - 1):
		b.drag(CHAIN[i][0], CHAIN[i][1])
	b.key(KEY_P)
	_check("LED is dark while the chain is open" + side, not b.sim.get_led_state(led_id)["lit"])
	b.key(KEY_P)
	b.key(KEY_3)
	b.drag(CHAIN[-1][0], CHAIN[-1][1])
	_check("The chain is soldered by dragging" + side, b.counts() == Vector2i(5, 4) and b.shows_short(false))

	b.key(KEY_P)
	_check_lit_circuit(b, led_id, side)

	b.key(KEY_M)
	_check("M opens the multimeter while simulating" + side, b.inter.is_multimeter_active() and b.simulating())
	b.probe("C5", ground)
	_check("V DC from the first pad to ground" + side, b.read(Multimeter.MeterMode.VOLTAGE) == "5.00 V")
	b.probe("E7", ground)
	_check("V DC at the far end of the chain" + side, b.meter.get_reading_text() == "5.00 V")
	b.probe("C5", "E7")
	_check("No voltage drop across the bridges" + side, b.meter.get_reading_text() == "0.00 V")
	_check("0.0 ohm across the bridges" + side, b.read(Multimeter.MeterMode.RESISTANCE) == "0.0 Ω")
	_check("Continuity across the bridges" + side,
		b.read(Multimeter.MeterMode.CONTINUITY) == "ON" and b.meter.has_continuity())
	b.key(KEY_M)
	b.key(KEY_P)

	# Desolder the middle of the chain with the tool, then measure again
	b.key(KEY_3)
	b.right_click("C7")
	_check("RMB desolders C7 and both its bridges" + side, b.counts() == Vector2i(4, 2))
	b.key(KEY_P)
	_check("LED goes dark" + side, not b.sim.get_led_state(led_id)["lit"])
	b.key(KEY_M)
	b.probe("C5", ground)
	_check("V DC before the gap" + side, b.read(Multimeter.MeterMode.VOLTAGE) == "5.00 V")
	b.probe("E7", ground)
	_check("No voltage past the gap" + side, b.meter.get_reading_text() == "---")
	b.probe("C5", "E7")
	_check("OL across the gap" + side, b.read(Multimeter.MeterMode.RESISTANCE) == "OL")
	_check("No continuity across the gap" + side,
		b.read(Multimeter.MeterMode.CONTINUITY) == "OFF" and not b.meter.has_continuity())
	b.key(KEY_M)
	b.key(KEY_P)
	b.key(KEY_Z, true)
	b.key(KEY_M)
	b.probe("C5", "E7")
	_check("Undo restores continuity, simulation off" + side, b.meter.get_reading_text() == "ON")
	_check("And 0.0 ohm" + side, b.read(Multimeter.MeterMode.RESISTANCE) == "0.0 Ω")
	_check("V DC needs the simulation" + side, b.read(Multimeter.MeterMode.VOLTAGE) == "---")
	b.key(KEY_M)

	# Bridge on to the ground pad: power <-> gnd short
	b.key(KEY_3)
	for pair: Array in SHORTING_CHAIN:
		_check("No short before the last bridge" + side, b.shows_short(false))
		b.drag(pair[0], pair[1])
	_check("The last bridge shorts 5V to GND at once" + side, b.shows_short(true))
	_check("Banner text" + side, b.hud.get_short_circuit_banner_text() == CircuitGraph.SHORT_CIRCUIT_WARNING_TEXT)
	b.key(KEY_P)
	_check("The simulation cuts power" + side, b.sim.has_short_circuit()
		and not b.sim.get_led_state(led_id)["lit"]
		and b.sim.get_pin_state_label(b.board.instance_id, "C5") == "SHORT CIRCUIT")
	b.key(KEY_P)

	b.key(KEY_3)
	b.right_click("F7")
	_check("Desoldering a pad on the way resolves the short" + side, b.shows_short(false))
	b.key(KEY_Z, true)
	_check("Undo brings the short back" + side, b.shows_short(true))
	b.key(KEY_Y, true)
	_check("Redo resolves it" + side, b.shows_short(false))
	b.key(KEY_P)
	_check_lit_circuit(b, led_id, side)
	b.key(KEY_P)
	b.close()


func _check_lit_circuit(b: Bench, led_id: String, side: String) -> void:
	var state: Dictionary = b.sim.get_led_state(led_id)
	_check("LED lights through the bridges" + side, state["lit"] and not state["overcurrent"]
		and not b.sim.has_short_circuit())
	_check_f("Current is (5 V - 2 V) / 220 ohm" + side, state["current_a"], 3.0 / 220.0, 0.00005)
	_check_f("Bridges add no resistance" + side, state["series_resistance_ohm"], 220.0)
	for pad_id: String in CHAIN_PADS:
		_check("%s is at 5.0V%s" % [pad_id, side], b.sim.get_pin_state_label(b.board.instance_id, pad_id) == "5.0V")
	_check("A pad next to the chain floats" + side,
		b.sim.get_pin_state_label(b.board.instance_id, "B5") == "Floating")


# ---------------------------------------------------------------------------
# 5. Save / load round trip
# ---------------------------------------------------------------------------
func _snapshot(b: Bench) -> Dictionary:
	var data: Dictionary = ProjectSerializer.serialize_state(
		"snapshot", b.inter.get_placed_components(), b.wm.get_wires())
	data.erase("saved_at")
	return data


func _board_entry(path: String) -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for entry: Dictionary in data["components"]:
		if entry["component_id"] == BOARD_ID:
			return entry
	return {}


func _save(b: Bench, project_name: String) -> String:
	var res: Dictionary = b.root.call("save_project", project_name, TEST_DIR)
	_check("Saving %s works" % project_name, res["ok"])
	return res["path"]


func _test_round_trip() -> void:
	var b: Bench = _open_bench()
	b.inter.select_component(b.board)
	b.inter.set_selected_transform_mm(-60.0, 25.0, 37.0)
	_build_led_circuit(b)
	b.wm.set_wire_color(b.wm.get_wires()[0], Color("#12ab34"))
	for pair: Array in CHAIN:
		b.inter.add_solder_bridge(b.board, pair[0], pair[1])
	b.inter.solder_pad(b.board, "K14")

	var rest_mm: Vector3 = b.board.get_position_mm()
	var solder: Dictionary = b.board.get_solder_snapshot()
	var resting_entry: Dictionary = _board_entry(_save(b, "resting"))
	b.key(KEY_P)
	var led_state: Dictionary = b.sim.get_led_state(b.find("led_5mm_red").instance_id).duplicate()
	_check("The circuit is live before saving", led_state["lit"])

	b.inter.select_component(b.board)
	b.key(KEY_F)
	_check("Flipped while still simulating", b.board.is_board_flipped())
	var path: String = _save(b, "flipped")
	var entry: Dictionary = _board_entry(path)
	_check("A flipped board saves its canonical resting pose", entry == resting_entry
		and entry["pos_mm"] == [-60.0, 753.0, 25.0] and entry["rot_y_deg"] == 37.0)
	_check("solder_pads are saved", entry["solder_pads"] == ["C5", "C6", "C7", "D7", "E7", "K14"])
	_check("solder_bridges are saved", entry["solder_bridges"] == CHAIN)
	_check("The flip is not saved",
		not FileAccess.get_file_as_string(path).replace("\"flipped\"", "").contains("flip"))
	var before: Dictionary = _snapshot(b)
	b.close()

	# Once through load_project, once through the Main Menu's scene handoff
	for via_menu: bool in [false, true]:
		var tag: String = " (opened from the menu)" if via_menu else " (loaded)"
		if via_menu:
			ProjectSerializer.request_open_project(path)
		b = _open_workshop()
		if not via_menu:
			var res: Dictionary = b.root.call("load_project", path)
			_check("Loading works: %s" % res.get("error", ""), res["ok"])
		b.board = b.find(BOARD_ID)
		_check("The board is back" + tag, b.board != null)
		if b.board == null:
			b.close()
			continue
		_check("Parts, poses, solder and wire colors are identical" + tag, _snapshot(b) == before)
		_check("It rests top side up" + tag, not b.board.is_board_flipped()
			and b.board.get_position_mm().distance_to(rest_mm) <= POS_EPS_MM
			and is_equal_approx(b.board.get_rotation_deg(), 37.0))
		_check("Solder is restored and drawn" + tag, b.board.get_solder_snapshot() == solder
			and b.drawn() == Vector2i(6, 4))
		_check("Loading is not undoable" + tag, not b.history.can_undo())

		b.key(KEY_P)
		var state: Dictionary = b.sim.get_led_state(b.find("led_5mm_red").instance_id)
		_check("Live circuit evaluation matches" + tag, state["lit"]
			and is_equal_approx(state["current_a"], led_state["current_a"])
			and b.shows_short(false))
		b.key(KEY_M)
		b.meter.set_mode(Multimeter.MeterMode.RESISTANCE)
		b.meter.place_probe(b.board, "C5")
		b.meter.place_probe(b.board, "E7")
		_check("The loaded chain reads 0.0 ohm" + tag, b.meter.get_reading_text() == "0.0 Ω")
		b.close()

	for file_name: String in DirAccess.get_files_at(TEST_DIR):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/%s" % [TEST_DIR, file_name]))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))
	_check("Test files are removed", not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(TEST_DIR)))


# ---------------------------------------------------------------------------
# 6. HUD top bar
# ---------------------------------------------------------------------------
func _open_layout_hud() -> void:
	_layout_viewport = SubViewport.new()
	_layout_viewport.size = Vector2i(1600, 900)
	get_root().add_child(_layout_viewport)
	_layout_hud = WorkshopHUD.new()
	_layout_viewport.add_child(_layout_hud)
	# Widest state: long project name, First-Person labels, simulation running
	_layout_hud.set_current_project_name("a_very_long_project_name_that_uses_the_whole_sixty_four_letters_")
	_layout_hud.set_camera_mode("First-Person")
	_layout_hud.set_simulation_running(true)


func _test_top_bar_layout() -> void:
	var margin: Control = _layout_hud.find_child("TopBarMargin", true, false)
	var bar: Control = _layout_hud.find_child("TopBar", true, false)
	var needed: float = margin.get_combined_minimum_size().x
	_check("Top bar needs at most 1600 px (%.0f)" % needed, needed <= TOP_BAR_LIMIT_PX)
	_check("The Solder button is in the menu of the dock", _layout_hud.get_tools_flyout().is_ancestor_of(_layout_hud.get_solder_tool_button()))
	for child: Control in bar.get_children():
		var rect: Rect2 = child.get_global_rect()
		_check("%s is inside the window" % child.name, rect.position.x >= 0.0 and rect.end.x <= TOP_BAR_LIMIT_PX)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: %s" % label)


func _check_f(label: String, got: float, expected: float, eps: float = 0.01) -> void:
	_checks += 1
	if not absf(got - expected) <= eps:
		_failures += 1
		printerr("FAIL: %s — got %s, expected %s" % [label, got, expected])


func _check_v3(label: String, got: Vector3, expected: Vector3, eps: float = POS_EPS_MM) -> void:
	_checks += 1
	if not got.distance_to(expected) <= eps:
		_failures += 1
		printerr("FAIL: %s — got %s, expected %s" % [label, got, expected])
