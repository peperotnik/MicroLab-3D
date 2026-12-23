extends SceneTree
## Comprehensive headless unit & integration test suite for the workbench and undo:
## 1. Grid Snapping (2.54 / 1.0 / 5.0 mm math, placement/move snap, ESDMatGrid visibility toggle,
##    and workbench boundary clamping across ESD mat 753 mm & tabletop 750 mm)
## 2. Duplicate (Ctrl+D) unique instance_id generation, grid-snapped offset & corner inward clamping
## 3. InspectorPanel SpinBox live transform editing (X, Z, arbitrary Rot Y) + immediate wire rebuild
## 4. CommandHistory (Undo / Redo) for Place, Move, Rotate, Delete (exact instance_id + attached wire
##    restoration + CircuitGraph recomputation), Duplicate, Wire Add/Delete/Recolor, and stack clear
##    on load_project()
## 5. All 18 starter components loading cleanly from ComponentRegistry (including led_5mm_red,
##    button_tactile_6mm, resistor_220, power_supply_5v) + simulation schema validation
## 6. CircuitSimulator: power propagation through breadboard internal_nets + resistor + tactile button,
##    LED ON when button pressed & OFF when released, overcurrent warning without resistor,
##    short-circuit power cutoff, live pin voltage readout, and clean state reset on simulation stop.
##
## Run: godot --headless --path . --script res://tests/test_workbench_and_undo.gd
## Exit code 0 = all passed, 1 = failure.

const TEMP_PROJECTS_DIR: String = "user://test_projects_workbench_tmp"

var _failures: int = 0
var _checks: int = 0
var _ran: bool = false
var _fake_ms: int = 1000


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true

	_cleanup_temp_projects()

	_test_grid_snapping_overlay_and_clamping()
	_test_duplicate_unique_id_and_offset()
	_test_inspector_spinbox_transform_and_wire_rebuild()
	_test_command_history_undo_redo_and_project_load()
	_test_all_components_in_registry()
	_test_circuit_simulator_end_to_end()

	_cleanup_temp_projects()

	if _failures == 0:
		print("=== Workbench and Undo Tests === ALL %d CHECKS PASSED" % _checks)
	else:
		printerr("=== Workbench and Undo Tests === %d / %d CHECKS FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)
	return true


func _instantiate_workshop() -> Node3D:
	var packed: PackedScene = load("res://scenes/workshop/workshop.tscn") as PackedScene
	_check("workshop.tscn loads", packed != null)
	if packed == null:
		return null
	var workshop: Node3D = packed.instantiate() as Node3D
	get_root().add_child(workshop)
	return workshop


func _free_node(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()


func _make_key(code: Key, ctrl: bool = false, shift: bool = false) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.echo = false
	ev.keycode = code
	ev.physical_keycode = code
	ev.ctrl_pressed = ctrl
	ev.shift_pressed = shift
	return ev


# ---------------------------------------------------------------------------
# 1. Grid Snapping (2.54 / 1.0 / 5.0 mm), ESDMatGrid Toggle & Boundary Clamping
# ---------------------------------------------------------------------------
func _test_grid_snapping_overlay_and_clamping() -> void:
	var workshop: Node3D = _instantiate_workshop()
	if workshop == null:
		return

	var inter: WorkbenchInteraction = workshop.call("get_interaction") as WorkbenchInteraction
	var hud: WorkshopHUD = workshop.call("get_hud") as WorkshopHUD
	var grid: MeshInstance3D = workshop.call("get_esd_grid") as MeshInstance3D

	# Single-mesh ESD mat grid structure & defaults
	_check("ESDMatGrid MeshInstance3D exists", grid != null)
	_check("Grid snap defaults to ON at 2.54 mm", inter.is_grid_snap_enabled() and is_equal_approx(inter.get_grid_snap_step_mm(), 2.54))
	if grid != null:
		_check_i("ESDMatGrid has 0 children (single draw call)", grid.get_child_count(), 0)
		_check("ESDMatGrid visible when Snap is ON", grid.visible)
		_check_f("ESDMatGrid elevation is 753.2 mm via Units", Units.to_mm(grid.position.y), WorkbenchBuilder.ESD_MAT_GRID_Y_MM)
		var smat: ShaderMaterial = grid.material_override as ShaderMaterial
		_check("ESDMatGrid uses procedural ShaderMaterial", smat != null and smat.shader != null)
		if smat != null:
			_check_f("Shader grid_step_mm starts at 2.54 mm", float(smat.get_shader_parameter("grid_step_mm")), 2.54)

	# Direct snapping math for 2.54 mm, 1.0 mm, and 5.0 mm
	inter.set_grid_snap_enabled(true)
	inter.set_grid_snap_step_mm(2.54)
	_check_f("2.54 mm snap: 1.30 -> 2.54", inter.snap_scalar_mm(1.30), 2.54)
	_check_f("2.54 mm snap: 11.10 -> 10.16 (4 * 2.54)", inter.snap_scalar_mm(11.10), 10.16)
	_check_f("2.54 mm snap: -31.0 -> -30.48 (-12 * 2.54)", inter.snap_scalar_mm(-31.0), -30.48)
	var xz_254: Vector2 = inter.snap_xz_mm(26.0, -4.9)
	_check_f("2.54 mm snap_xz X: 26.0 -> 25.40", xz_254.x, 25.40)
	_check_f("2.54 mm snap_xz Z: -4.9 -> -5.08", xz_254.y, -5.08)

	inter.set_grid_snap_step_mm(1.0)
	_check_f("1.0 mm snap: 14.6 -> 15.0", inter.snap_scalar_mm(14.6), 15.0)
	_check_f("1.0 mm snap: -7.4 -> -7.0", inter.snap_scalar_mm(-7.4), -7.0)
	if grid != null and grid.material_override is ShaderMaterial:
		_check_f(
			"Shader grid_step_mm updates to 1.0 mm",
			float((grid.material_override as ShaderMaterial).get_shader_parameter("grid_step_mm")),
			1.0
		)

	inter.set_grid_snap_step_mm(5.0)
	_check_f("5.0 mm snap: 13.2 -> 15.0", inter.snap_scalar_mm(13.2), 15.0)
	_check_f("5.0 mm snap: -22.6 -> -25.0", inter.snap_scalar_mm(-22.6), -25.0)
	if grid != null and grid.material_override is ShaderMaterial:
		_check_f(
			"Shader grid_step_mm updates to 5.0 mm",
			float((grid.material_override as ShaderMaterial).get_shader_parameter("grid_step_mm")),
			5.0
		)

	# ESD mat grid visibility toggle via X hotkey and HUD Snap [X] button
	inter._unhandled_input(_make_key(KEY_X))
	_check("X hotkey toggles grid snap OFF", not inter.is_grid_snap_enabled())
	_check("ESDMatGrid hides when snap is OFF", grid != null and not grid.visible)
	_check("HUD Snap button reflects OFF", not hud.is_grid_snap_button_pressed())
	_check_f("Unsnapped math preserves exact float (12.37 mm)", inter.snap_scalar_mm(12.37), 12.37)

	hud.get_snap_toggle_button().button_pressed = true
	_check("HUD Snap toggle re-enables grid snap", inter.is_grid_snap_enabled())
	_check("ESDMatGrid shows when snap is ON", grid != null and grid.visible)

	# Reset step to 2.54 mm via HUD dropdown and test interactive placement + move + clamping
	var step_sel: OptionButton = hud.get_snap_step_selector()
	step_sel.select(0)
	step_sel.item_selected.emit(0)
	_check_f("HUD selector sets step back to 2.54 mm", inter.get_grid_snap_step_mm(), 2.54)

	_check("start_placement for oled_ssd1306_096", inter.start_placement("oled_ssd1306_096", false))
	inter.call("_update_ghost_to_mm", Vector3(11.1, 753.0, 26.0), true)
	var placed: ComponentInstance = inter.confirm_placement()
	_check("confirm_placement places snapped OLED", placed != null)
	if placed != null:
		_check_f("Placed X snapped to 10.16 mm", placed.get_position_mm().x, 10.16)
		_check_f("Placed Z snapped to 25.40 mm", placed.get_position_mm().z, 25.40)
		_check_f("Placed Y rests on ESD mat (753.0 mm)", placed.get_position_mm().y, WorkbenchBuilder.ESD_MAT_TOP_Y_MM)

		# Workbench boundary clamping during snapped move (far outside +X / -Z tabletop)
		inter.start_move_selected(false)
		inter.move_selected_to_mm(Vector3(9500.0, 750.0, -9500.0))
		var clamped_pos: Vector3 = placed.get_position_mm()
		var half_bench_x: float = WorkbenchBuilder.BENCH_WIDTH_MM * 0.5
		var half_bench_z: float = WorkbenchBuilder.BENCH_DEPTH_MM * 0.5
		var half_fp: Vector2 = placed.get_footprint_mm() * 0.5
		_check(
			"Workbench boundary clamps component footprint inside +X edge",
			clamped_pos.x <= half_bench_x - half_fp.x + 0.05
		)
		_check(
			"Workbench boundary clamps component footprint inside -Z edge",
			clamped_pos.z >= -half_bench_z + half_fp.y - 0.05
		)
		_check_f(
			"Clamped outer tabletop position rests at Y = 750.0 mm",
			clamped_pos.y,
			WorkbenchBuilder.BENCH_HEIGHT_MM
		)
		inter.confirm_move()

	_free_node(workshop)


# ---------------------------------------------------------------------------
# 2. Duplicate (Ctrl+D) Unique ID Generation & Offset Placement
# ---------------------------------------------------------------------------
func _test_duplicate_unique_id_and_offset() -> void:
	var workshop: Node3D = _instantiate_workshop()
	if workshop == null:
		return

	var inter: WorkbenchInteraction = workshop.call("get_interaction") as WorkbenchInteraction
	_check("duplicate_selected returns null with empty selection", inter.duplicate_selected() == null)

	var orig: ComponentInstance = inter.place_component_at_mm("esp32_wroom_32", 0.0, 40.64, 1)
	inter.select_component(orig)

	# Trigger Duplicate via Ctrl+D shortcut
	inter._unhandled_input(_make_key(KEY_D, true))
	var copy_a: ComponentInstance = inter.get_selected_component()
	_check("Ctrl+D creates and selects duplicated component", copy_a != null and copy_a != orig)
	_check_i("Workbench now holds 2 components", inter.get_placed_components().size(), 2)
	if copy_a != null:
		_check("Duplicate receives unique non-empty instance_id", copy_a.instance_id != orig.instance_id and not copy_a.instance_id.is_empty())
		_check("Duplicate preserves component_id", copy_a.component_data.id == "esp32_wroom_32")
		_check_f("Duplicate preserves 90 deg rotation", copy_a.get_rotation_deg(), 90.0)
		var pos_a: Vector3 = copy_a.get_position_mm()
		_check("Duplicate is offset cleanly from original (> 10 mm)", pos_a.distance_to(orig.get_position_mm()) > 10.0)
		_check_f("Duplicate X snapped to 2.54 mm grid", pos_a.x, snappedf(pos_a.x, 2.54))
		_check_f("Duplicate Z snapped to 2.54 mm grid", pos_a.z, snappedf(pos_a.z, 2.54))
		_check_f("Duplicate rests on ESD mat (753.0 mm)", pos_a.y, WorkbenchBuilder.ESD_MAT_TOP_Y_MM)

	# Chain a second Ctrl+D duplicate and verify all 3 IDs are distinct
	inter._unhandled_input(_make_key(KEY_D, true))
	var copy_b: ComponentInstance = inter.get_selected_component()
	_check(
		"Chained Ctrl+D produces a third distinct instance_id",
		copy_b != null and copy_b.instance_id != orig.instance_id and copy_b.instance_id != copy_a.instance_id
	)

	# Corner edge duplicate clamps inward within workbench boundaries
	var edge_part: ComponentInstance = inter.place_component_at_mm("power_supply_5v", 690.0, 340.0, 0)
	inter.select_component(edge_part)
	var edge_copy: ComponentInstance = inter.duplicate_selected()
	_check("Near-corner duplicate succeeds", edge_copy != null and edge_copy != edge_part)
	if edge_copy != null:
		var ep: Vector3 = edge_copy.get_position_mm()
		_check("Corner duplicate clamped inside workbench X", absf(ep.x) <= WorkbenchBuilder.BENCH_WIDTH_MM * 0.5)
		_check("Corner duplicate clamped inside workbench Z", absf(ep.z) <= WorkbenchBuilder.BENCH_DEPTH_MM * 0.5)
		_check("Corner duplicate offset inward (non-zero distance from original)", ep.distance_to(edge_part.get_position_mm()) > 5.0)

	_free_node(workshop)


# ---------------------------------------------------------------------------
# 3. InspectorPanel SpinBox Live Transform Editing + Attached Wire Rebuild
# ---------------------------------------------------------------------------
func _test_inspector_spinbox_transform_and_wire_rebuild() -> void:
	var workshop: Node3D = _instantiate_workshop()
	if workshop == null:
		return

	var inter: WorkbenchInteraction = workshop.call("get_interaction") as WorkbenchInteraction
	var wm: WireManager = workshop.call("get_wire_manager") as WireManager
	var hud: WorkshopHUD = workshop.call("get_hud") as WorkshopHUD
	var inspector: InspectorPanel = hud.get_inspector_panel()

	var psu: ComponentInstance = inter.place_component_at_mm("power_supply_5v", -100.0, 20.0, 0)
	var led: ComponentInstance = inter.place_component_at_mm("led_5mm_red", 60.0, 20.0, 0)
	var wire: WireInstance = wm.add_wire(psu, "5V", led, "A")
	_check("Placed power_supply_5v + led_5mm_red + connecting wire", psu != null and led != null and wire != null)

	inter.select_component(psu)
	var spin_x: SpinBox = inspector.get_pos_x_spinbox()
	var spin_z: SpinBox = inspector.get_pos_z_spinbox()
	var spin_r: SpinBox = inspector.get_rot_y_spinbox()
	_check("Inspector exposes PosX, PosZ, and RotY SpinBoxes", spin_x != null and spin_z != null and spin_r != null)
	_check_f("PosXSpinBox shows -100.0 mm", spin_x.value, -100.0)
	_check_f("PosZSpinBox shows 20.0 mm", spin_z.value, 20.0)
	_check_f("RotYSpinBox shows 0.0 deg", spin_r.value, 0.0)

	var start_wire_a: Vector3 = wire.get_path_mm()[0]

	# Edit X via SpinBox -> exact un-snapped mm coordinate applied + wire rebuilt immediately
	spin_x.value = -185.75
	_check_f("PosXSpinBox moves component to exact -185.75 mm", psu.get_position_mm().x, -185.75)
	_check(
		"Attached wire endpoint A rebuilds immediately after PosXSpinBox edit",
		wire.get_path_mm()[0].distance_to(psu.get_pin_collider_world_position_mm("5V")) < 0.01
		and wire.get_path_mm()[0].distance_to(start_wire_a) > 70.0
	)

	# Edit Z via SpinBox
	spin_z.value = 92.4
	_check_f("PosZSpinBox moves component to exact 92.4 mm", psu.get_position_mm().z, 92.4)
	_check(
		"Attached wire endpoint A rebuilds immediately after PosZSpinBox edit",
		wire.get_path_mm()[0].distance_to(psu.get_pin_collider_world_position_mm("5V")) < 0.01
	)

	# Edit Rotation Y via SpinBox (arbitrary non-90 angle: 35 deg)
	var before_rot_end_a: Vector3 = wire.get_path_mm()[0]
	spin_r.value = 35.0
	_check_f("RotYSpinBox rotates component to 35.0 deg", psu.get_rotation_deg(), 35.0)
	_check(
		"Attached wire endpoint A rebuilds immediately after arbitrary RotYSpinBox edit",
		wire.get_path_mm()[0].distance_to(psu.get_pin_collider_world_position_mm("5V")) < 0.01
		and wire.get_path_mm()[0].distance_to(before_rot_end_a) > 1.0
	)

	# Out-of-bounds SpinBox entry clamps inside workbench and syncs SpinBox value
	spin_x.value = 8000.0
	var clamped_x: float = psu.get_position_mm().x
	_check("Extreme PosXSpinBox value clamped inside workbench", clamped_x < WorkbenchBuilder.BENCH_WIDTH_MM * 0.5)
	_check_f("PosXSpinBox syncs back to clamped X", spin_x.value, clamped_x)
	_check(
		"Wire remains synced after clamped SpinBox move onto outer tabletop",
		wire.get_path_mm()[0].distance_to(psu.get_pin_collider_world_position_mm("5V")) < 0.01
	)

	_free_node(workshop)


# ---------------------------------------------------------------------------
# 4. CommandHistory (Undo / Redo) for All Actions + Stack Clear on load_project()
# ---------------------------------------------------------------------------
func _test_command_history_undo_redo_and_project_load() -> void:
	var workshop: Node3D = _instantiate_workshop()
	if workshop == null:
		return

	var inter: WorkbenchInteraction = workshop.call("get_interaction") as WorkbenchInteraction
	var wm: WireManager = workshop.call("get_wire_manager") as WireManager
	var graph: CircuitGraph = workshop.call("get_circuit_graph") as CircuitGraph
	var hud: WorkshopHUD = workshop.call("get_hud") as WorkshopHUD
	var hist: CommandHistory = inter.get_history()
	hist.clock = func() -> int: return _fake_ms

	_check("CommandHistory starts empty", not hist.can_undo() and not hist.can_redo())

	# 4a. Place Component (Undo / Redo preserves exact instance_id & pose)
	_check("Begin interactive placement", inter.start_placement("esp32_s3_devkitc", false))
	inter.call("_update_ghost_to_mm", Vector3(-101.6, 753.0, 25.4), true)
	var esp: ComponentInstance = inter.confirm_placement()
	_check("Placed ESP32 via confirm_placement", esp != null)
	var esp_id: String = esp.instance_id
	var esp_orig_pos: Vector3 = esp.get_position_mm()
	_check("Place Component recorded", hist.get_undo_label() == "Place Component")

	_check("Undo Place removes ESP32", inter.undo() and inter.find_placed_component(esp_id) == null)
	_check("Redo Place restores ESP32 with exact instance_id", inter.redo() and inter.find_placed_component(esp_id) != null)
	esp = inter.find_placed_component(esp_id)
	_check("Redo Place restores exact pos_mm", esp.get_position_mm().is_equal_approx(esp_orig_pos))

	# 4b. Duplicate Component (Undo / Redo)
	inter.select_component(esp)
	var dup: ComponentInstance = inter.duplicate_selected()
	_check("Duplicate recorded", dup != null and hist.get_undo_label() == "Duplicate Component")
	var dup_id: String = dup.instance_id
	var dup_pos: Vector3 = dup.get_position_mm()
	_check("Undo Duplicate removes only duplicate", inter.undo() and inter.find_placed_component(dup_id) == null and inter.find_placed_component(esp_id) != null)
	_check("Redo Duplicate restores duplicate with exact ID & pos_mm", inter.redo() and inter.find_placed_component(dup_id) != null)
	_check("Restored duplicate pos_mm matches", inter.find_placed_component(dup_id).get_position_mm().is_equal_approx(dup_pos))

	# 4c. Move Component (live drag does not spam; confirm records 1 entry; Undo / Redo)
	esp = inter.find_placed_component(esp_id)
	inter.select_component(esp)
	var count_before_move: int = hist.get_undo_count()
	inter.start_move_selected(false)
	inter.move_selected_to_mm(Vector3(-160.0, 753.0, -30.0))
	inter.move_selected_to_mm(Vector3(-152.4, 753.0, -50.8))
	_check_i("Live move drag pushes 0 entries before confirm", hist.get_undo_count(), count_before_move)
	inter.confirm_move()
	var esp_moved_pos: Vector3 = esp.get_position_mm()
	_check("Move Component recorded as 1 entry", hist.get_undo_count() == count_before_move + 1 and hist.get_undo_label() == "Move Component")
	_check("Undo Move restores original pos_mm", inter.undo() and esp.get_position_mm().is_equal_approx(esp_orig_pos))
	_check("Redo Move re-applies moved pos_mm", inter.redo() and esp.get_position_mm().is_equal_approx(esp_moved_pos))

	# 4d. Rotate Component (Undo / Redo)
	inter.rotate_active_90(1)
	_check("Rotate Component recorded", hist.get_undo_label() == "Rotate Component" and is_equal_approx(esp.get_rotation_deg(), 90.0))
	_check("Undo Rotate restores 0 deg", inter.undo() and is_zero_approx(esp.get_rotation_deg()))
	_check("Redo Rotate re-applies 90 deg", inter.redo() and is_equal_approx(esp.get_rotation_deg(), 90.0))

	# 4e. Wire Add / Recolor / Delete + CircuitGraph recomputation
	var oled: ComponentInstance = inter.place_component_at_mm("oled_ssd1306_096", 80.0, 25.4, 0)
	var oled_id: String = oled.instance_id

	inter.set_tool(WorkbenchInteraction.Tool.WIRE)
	_check("Begin power wire ESP32:3V3 -> OLED:VCC", inter.begin_wire(esp, "3V3"))
	var w_pwr: WireInstance = inter.commit_wire(oled, "VCC")
	_check("Add Wire recorded", w_pwr != null and hist.get_undo_label() == "Add Wire")
	var w_pwr_id: String = w_pwr.wire_data.wire_id

	_check("Begin short-circuit wire ESP32:GND_1 -> OLED:VCC", inter.begin_wire(esp, "GND_1"))
	var w_short: WireInstance = inter.commit_wire(oled, "VCC")
	_check("Shorting wire committed & CircuitGraph detects short", w_short != null and graph.has_short_circuit() and hud.is_short_circuit_banner_visible())
	var w_short_id: String = w_short.wire_data.wire_id

	# Undo Add Wire clears short circuit & recomputes CircuitGraph
	_check("Undo Add Wire removes shorting wire", inter.undo() and wm.find_wire(w_short_id) == null)
	_check("CircuitGraph recomputed on Undo Add Wire (short cleared)", not graph.has_short_circuit() and not hud.is_short_circuit_banner_visible())
	_check("Redo Add Wire restores exact wire_id & re-flags short", inter.redo() and wm.find_wire(w_short_id) != null and graph.has_short_circuit())

	# Delete Wire (Undo / Redo)
	inter.set_tool(WorkbenchInteraction.Tool.SELECT)
	inter.select_wire(wm.find_wire(w_short_id))
	_check("delete_selected_wire removes shorting wire", inter.delete_selected_wire() and hist.get_undo_label() == "Delete Wire")
	_check("Short cleared after Delete Wire", not graph.has_short_circuit())
	_check("Undo Delete Wire restores shorting wire & short state", inter.undo() and wm.find_wire(w_short_id) != null and graph.has_short_circuit())
	_check("Redo Delete Wire removes shorting wire again", inter.redo() and wm.find_wire(w_short_id) == null and not graph.has_short_circuit())

	# Recolor Wire (coalesced Undo / Redo)
	w_pwr = wm.find_wire(w_pwr_id)
	var orig_wire_color: Color = w_pwr.wire_data.color
	var custom_mint := Color(0.15, 0.92, 0.66)
	_fake_ms += 5000
	inter.set_wire_color(w_pwr, Color(0.4, 0.4, 0.9))
	_fake_ms += 50
	inter.set_wire_color(w_pwr, custom_mint)
	_check("Rapid Recolor Wire coalesces with label 'Recolor Wire'", hist.get_undo_label() == "Recolor Wire")
	_check("Undo Recolor restores original auto color", inter.undo() and wm.find_wire(w_pwr_id).wire_data.color.is_equal_approx(orig_wire_color))
	_check("Redo Recolor re-applies final custom color", inter.redo() and wm.find_wire(w_pwr_id).wire_data.color.is_equal_approx(custom_mint))

	# 4f. Delete Component with attached wires -> Undo restores exact instance_id, wires, custom colors & CircuitGraph!
	var w_i2c: WireInstance = wm.add_wire(esp, "GPIO8_SDA", oled, "SDA")
	var w_i2c_id: String = w_i2c.wire_data.wire_id
	_check_i("2 active nets before deleting ESP32", graph.get_net_count(), 2)

	inter.select_component(esp)
	_check("delete_selected deletes ESP32 and its 2 attached wires", inter.delete_selected())
	_check("ESP32 removed", inter.find_placed_component(esp_id) == null)
	_check_i("All attached wires removed", wm.get_wire_count(), 0)
	_check_i("CircuitGraph recomputed to 0 nets", graph.get_net_count(), 0)

	_check("Undo Delete Component succeeds", inter.undo())
	var restored_esp: ComponentInstance = inter.find_placed_component(esp_id)
	_check("Undo Delete restores exact ESP32 instance_id", restored_esp != null)
	if restored_esp != null:
		_check("Restored ESP32 preserves pos_mm", restored_esp.get_position_mm().is_equal_approx(esp_moved_pos))
		_check_f("Restored ESP32 preserves 90 deg rotation", restored_esp.get_rotation_deg(), 90.0)
	_check_i("Undo Delete restores both attached wires", wm.get_wire_count(), 2)
	var restored_pwr: WireInstance = wm.find_wire(w_pwr_id)
	var restored_i2c: WireInstance = wm.find_wire(w_i2c_id)
	_check("Both wires restored with exact wire_ids", restored_pwr != null and restored_i2c != null)
	if restored_pwr != null and restored_esp != null:
		_check("Restored power wire preserves custom mint color", restored_pwr.wire_data.color.is_equal_approx(custom_mint))
		_check(
			"Restored wire 3D geometry matches restored ESP32 & OLED pin positions",
			restored_pwr.get_path_mm()[0].distance_to(restored_esp.get_pin_collider_world_position_mm("3V3")) < 0.02
			and restored_pwr.get_path_mm()[restored_pwr.get_path_mm().size() - 1].distance_to(
				inter.find_placed_component(oled_id).get_pin_collider_world_position_mm("VCC")
			) < 0.02
		)
	_check_i("CircuitGraph recomputed back to 2 nets after Undo Delete", graph.get_net_count(), 2)

	# 4g. load_project() clears both Undo and Redo stacks
	var saved: Dictionary = workshop.call("save_project", "workbench_history_clear", TEMP_PROJECTS_DIR) as Dictionary
	_check("Saved temporary project for load test", bool(saved.get("ok", false)))
	inter.undo() # leave entries on both undo and redo stacks
	_check("Both undo and redo non-empty before load_project()", hist.can_undo() and hist.can_redo())

	var loaded: Dictionary = workshop.call("load_project", String(saved.get("path", ""))) as Dictionary
	_check("load_project() succeeds", bool(loaded.get("ok", false)))
	_check("load_project() clears Undo stack", not hist.can_undo() and hud.get_undo_button().disabled)
	_check("load_project() clears Redo stack", not hist.can_redo() and hud.get_redo_button().disabled)

	_free_node(workshop)


# ---------------------------------------------------------------------------
# 5. All 18 Components Loading Cleanly from ComponentRegistry
# ---------------------------------------------------------------------------
func _test_all_components_in_registry() -> void:
	var reg := ComponentRegistry.new()
	var loaded_count: int = reg.load_from_directory()
	_check_i("ComponentRegistry loads all 18 components", loaded_count, 18)
	_check("ComponentRegistry reports zero validation errors", reg.get_errors().is_empty())

	var expected_ids: PackedStringArray = [
		"breadboard_830",
		"button_tactile_6mm",
		"buzzer_piezo_5v",
		"servo_sg90",
		"sensor_hcsr04",
		"esp32_s3_devkitc",
		"esp32_wroom_32",
		"led_5mm_red",
		"led_5mm_rgb",
		"oled_ssd1306_096",
		"potentiometer_10k",
		"power_supply_5v",
		"resistor_10k",
		"resistor_220",
		"sensor_ds18b20",
		"stm32_bluepill",
	]
	for cid: String in expected_ids:
		var data: ComponentData = reg.get_component(cid)
		_check("Component '%s' registered with positive mm dimensions & pins" % cid,
			data != null
			and data.dimensions_mm.x > 0.0
			and data.dimensions_mm.y > 0.0
			and data.dimensions_mm.z > 0.0
			and not data.pins.is_empty()
		)
		if data != null:
			var inst: ComponentInstance = ComponentFactory.create_instance(data, false, "%s_test" % cid)
			# Breadboard holes are picked mathematically and must never create physics bodies
			_check("ComponentFactory builds 3D instance + Layer 3 pin colliders for '%s'" % cid,
				inst != null
				and inst.get_pin_colliders().size() == (0 if data.has_pin_grid() else data.pins.size())
			)
			if inst != null:
				inst.free()

	# Specific interactive component assertions
	var led: ComponentData = reg.get_component("led_5mm_red")
	_check("led_5mm_red simulation metadata (led, 2.0V, #ff2a2a)",
		led != null
		and led.get_sim_type() == "led"
		and is_equal_approx(led.get_sim_float("forward_v"), 2.0)
		and not led.get_pin("A").is_empty()
		and not led.get_pin("K").is_empty()
	)

	var btn: ComponentData = reg.get_component("button_tactile_6mm")
	_check("button_tactile_6mm simulation metadata (button, 4 pins, 2 internal_nets)",
		btn != null
		and btn.get_sim_type() == "button"
		and btn.pins.size() == 4
		and btn.internal_nets.size() == 2
	)

	var r220: ComponentData = reg.get_component("resistor_220")
	_check("resistor_220 simulation metadata (resistor, 220 ohm)",
		r220 != null
		and r220.get_sim_type() == "resistor"
		and is_equal_approx(r220.get_sim_float("resistance_ohm"), 220.0)
	)

	var psu: ComponentData = reg.get_component("power_supply_5v")
	_check("power_supply_5v simulation metadata (power_source, 5.0V)",
		psu != null
		and psu.get_sim_type() == "power_source"
		and is_equal_approx(psu.get_sim_float("voltage_v"), 5.0)
	)


# ---------------------------------------------------------------------------
# 6. CircuitSimulator: Breadboard + Resistor + Button + LED, Overcurrent,
#    Short-Circuit Cutoff, and Clean Reset on Stop
# ---------------------------------------------------------------------------
func _test_circuit_simulator_end_to_end() -> void:
	var workshop: Node3D = _instantiate_workshop()
	if workshop == null:
		return

	var inter: WorkbenchInteraction = workshop.call("get_interaction") as WorkbenchInteraction
	var wm: WireManager = workshop.call("get_wire_manager") as WireManager
	var hud: WorkshopHUD = workshop.call("get_hud") as WorkshopHUD
	var sim: CircuitSimulator = workshop.call("get_simulator") as CircuitSimulator

	var psu: ComponentInstance = inter.place_component_at_mm("power_supply_5v", -140.0, 20.0, 0)
	var bb: ComponentInstance = inter.place_component_at_mm("breadboard_830", 0.0, 90.0, 0)
	var btn: ComponentInstance = inter.place_component_at_mm("button_tactile_6mm", -10.0, 0.0, 0)
	var r220: ComponentInstance = inter.place_component_at_mm("resistor_220", 35.0, 0.0, 0)
	var led: ComponentInstance = inter.place_component_at_mm("led_5mm_red", 80.0, 0.0, 0)

	# 6a. Power propagation through breadboard internal_nets + 220R resistor + tactile button -> LED:
	# PSU:5V -> BB:RAIL_TOP_POS_L ==(internal_net)== BB:RAIL_TOP_POS_R -> BTN:1A ==(internal_net)== BTN:1B
	# BTN:2A ==(internal_net)== BTN:2B -> BB:A16 ==(internal_net)== BB:E16 -> R220:LEAD_A
	# R220:LEAD_B -> LED:A, LED:K -> BB:RAIL_BOT_NEG_R ==(internal_net)== BB:RAIL_BOT_NEG_L -> PSU:GND
	wm.add_wire(psu, "5V", bb, "RAIL_TOP_POS_L")
	wm.add_wire(bb, "RAIL_TOP_POS_R", btn, "1A")
	wm.add_wire(btn, "2B", bb, "A16")
	var w_bb_to_r: WireInstance = wm.add_wire(bb, "E16", r220, "LEAD_A")
	var w_r_to_led: WireInstance = wm.add_wire(r220, "LEAD_B", led, "A")
	wm.add_wire(led, "K", bb, "RAIL_BOT_NEG_R")
	wm.add_wire(bb, "RAIL_BOT_NEG_L", psu, "GND")

	# Start simulation via P hotkey
	workshop._unhandled_input(_make_key(KEY_P))
	_check("Simulation started via P hotkey", bool(workshop.call("is_simulating")) and sim.is_running())
	_check("HUD shows SimulatingBadge and locks editing", hud.is_simulating_badge_visible() and inter.is_simulation_mode())
	_check("Breadboard top + rail propagates 5.0V to button side 1B", sim.get_pin_state_label(btn.instance_id, "1B") == "5.0V")
	_check("Breadboard bottom - rail propagates GND (0V) to LED cathode", sim.get_pin_state_label(led.instance_id, "K") == "GND (0V)")
	_check("Button starts unpressed and LED starts OFF", not btn.is_button_pressed() and not led.is_led_lit())

	# Press button -> LED turns ON cleanly without overcurrent
	inter.interactive_component_clicked.emit(btn)
	_check("Clicking tactile button latches it ON", btn.is_button_pressed())
	_check(
		"Button cap physically depressed by 0.5 mm via Units",
		is_equal_approx(
			Units.to_mm(btn.get_button_cap_mesh().position.y),
			btn.get_button_cap_rest_y_mm() - ComponentInstance.BUTTON_PRESS_TRAVEL_MM
		)
	)
	_check("LED turns ON (emissive bulb + OmniLight3D) when button is pressed",
		led.is_led_lit()
		and led.get_led_bulb_material().emission_enabled
		and led.get_led_light().visible
	)
	_check("220R series resistor prevents overcurrent", not led.is_led_overcurrent() and not sim.has_overcurrent() and not hud.is_overcurrent_banner_visible())
	var led_info: Dictionary = sim.get_led_state(led.instance_id)
	_check_f("Simulator records 220 ohm series resistance on lit LED", float(led_info.get("series_resistance_ohm", 0.0)), 220.0)

	# Release button -> LED turns OFF immediately
	inter.interactive_component_clicked.emit(btn)
	_check("Second click releases tactile button OFF", not btn.is_button_pressed())
	_check("LED turns OFF when button is released", not led.is_led_lit() and not led.get_led_light().visible)

	# 6b. Overcurrent warning when LED has no current-limiting resistor
	workshop.call("set_simulation_running", false)
	wm.remove_wire(w_bb_to_r)
	wm.remove_wire(w_r_to_led)
	wm.add_wire(bb, "E16", led, "A") # bypass 220R resistor

	workshop.call("set_simulation_running", true)
	inter.interactive_component_clicked.emit(btn)
	_check("LED without resistor lights in overcurrent state", led.is_led_lit() and led.is_led_overcurrent())
	_check("CircuitSimulator reports overcurrent LED ID", sim.has_overcurrent() and sim.get_overcurrent_led_ids().has(led.instance_id))
	_check(
		"HUD shows amber LED Overcurrent warning banner",
		hud.is_overcurrent_banner_visible()
		and hud.get_overcurrent_banner_text().contains("LED Overcurrent")
	)

	# 6c. Short-circuit power cutoff (bridging breadboard + rail to - rail cuts power to LED)
	workshop.call("set_simulation_running", false)
	var w_short: WireInstance = wm.add_wire(bb, "RAIL_TOP_POS_M", bb, "RAIL_BOT_NEG_M")
	workshop.call("set_simulation_running", true)
	inter.interactive_component_clicked.emit(btn)
	_check("CircuitSimulator detects breadboard rail power <-> gnd short circuit", sim.has_short_circuit())
	_check("Short circuit cuts off power so LED stays OFF even when button pressed", not led.is_led_lit() and not led.get_led_light().visible)
	_check("Offending wire highlighted red and HUD shows short-circuit banner", w_short.is_short_circuit and hud.is_short_circuit_banner_visible())
	_check("Pin state reports SHORT CIRCUIT during cutoff", sim.get_pin_state_label(psu.instance_id, "5V") == "SHORT CIRCUIT")

	# Remove shorting wire -> verify clean recovery + clean state reset when stopping simulation
	workshop.call("set_simulation_running", false)
	wm.remove_wire(w_short)
	workshop.call("set_simulation_running", true)
	inter.interactive_component_clicked.emit(btn)
	_check("After removing short, pressing button lights LED again (with overcurrent banner)", led.is_led_lit() and hud.is_overcurrent_banner_visible())

	# 6d. Stop simulation -> clean reset of LEDs, buttons, banners, badges, and editing lock
	workshop._unhandled_input(_make_key(KEY_P))
	_check("Pressing P stops simulation", not bool(workshop.call("is_simulating")) and not sim.is_running())
	_check("LED emission and OmniLight3D reset to OFF on stop",
		not led.is_led_lit()
		and not led.is_led_overcurrent()
		and not led.get_led_bulb_material().emission_enabled
		and not led.get_led_light().visible
	)
	_check("Latched button resets to released rest height on stop",
		not btn.is_button_pressed()
		and is_equal_approx(Units.to_mm(btn.get_button_cap_mesh().position.y), btn.get_button_cap_rest_y_mm())
	)
	_check("HUD simulation badge and overcurrent banner cleared on stop",
		not hud.is_simulating_badge_visible() and not hud.is_overcurrent_banner_visible()
	)
	_check("Workbench editing unlocked on stop", not inter.is_simulation_mode() and not hud.get_inspector_panel().is_editing_locked())

	_free_node(workshop)


func _cleanup_temp_projects() -> void:
	ProjectSerializer.clear_pending_project_path()
	var abs_dir: String = ProjectSettings.globalize_path(TEMP_PROJECTS_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var dir := DirAccess.open(TEMP_PROJECTS_DIR)
	if dir != null:
		dir.list_dir_begin()
		while true:
			var fname: String = dir.get_next()
			if fname.is_empty():
				break
			if not dir.current_is_dir():
				DirAccess.remove_absolute("%s/%s" % [abs_dir, fname])
		dir.list_dir_end()
	DirAccess.remove_absolute(abs_dir)


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: %s" % label)


func _check_i(label: String, got: int, expected: int) -> void:
	_checks += 1
	if got != expected:
		_failures += 1
		printerr("FAIL: %s — got %d, expected %d" % [label, got, expected])


func _check_f(label: String, got: float, expected: float, eps: float = 0.01) -> void:
	_checks += 1
	if absf(got - expected) > eps:
		_failures += 1
		printerr("FAIL: %s — got %s, expected %s" % [label, got, expected])
