extends SceneTree
## Headless unit tests for components (Component Data/Registry, Factory + GLB normalization,
## Component Library UI, Workbench Placement, Selection, Move, Rotate & Delete).
## Run: godot --headless --path . --script res://tests/test_components.gd
## Exit code 0 = all passed, 1 = failure.

var _failures: int = 0
var _checks: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true

	_test_registry_and_validation()
	_test_factory_blockout_and_normalization()
	_test_component_library_ui()
	_test_workbench_placement_and_manipulation()

	if _failures == 0:
		print("=== Component Tests === ALL %d CHECKS PASSED" % _checks)
	else:
		printerr("=== Component Tests === %d / %d CHECKS FAILED" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)
	return true


func _test_registry_and_validation() -> void:
	var reg := ComponentRegistry.new()
	var count: int = reg.load_from_directory()
	_check_bool("Registry loads 18 starter components", count == 18)
	_check_bool("Registry has zero load errors", reg.get_errors().is_empty())

	var expected_ids: PackedStringArray = [
		"esp32_s3_devkitc",
		"esp32_wroom_32",
		"stm32_bluepill",
		"power_supply_5v",
		"breadboard_830",
		"oled_ssd1306_096",
		"sensor_ds18b20",
		"resistor_10k",
		"resistor_220",
		"led_5mm_red",
		"button_tactile_6mm",
		"buzzer_piezo_5v",
		"servo_sg90",
		"sensor_hcsr04",
	]
	for cid: String in expected_ids:
		_check_bool("Registry contains '%s'" % cid, reg.has_component(cid))
		var data: ComponentData = reg.get_component(cid)
		if data != null:
			_check_bool("'%s' has positive mm dimensions" % cid,
				data.dimensions_mm.x > 0.0 and data.dimensions_mm.y > 0.0 and data.dimensions_mm.z > 0.0)
			_check_bool("'%s' has valid category" % cid, ComponentData.VALID_CATEGORIES.has(data.category))
			_check_bool("'%s' has starter pins" % cid, data.pins.size() >= 2)

	# Verify specific real-world mm dimensions
	var esp: ComponentData = reg.get_component("esp32_s3_devkitc")
	if esp != null:
		_check_f("ESP32-S3 width is 62.7 mm", esp.dimensions_mm.x, 62.7)
		_check_f("ESP32-S3 depth is 25.4 mm", esp.dimensions_mm.z, 25.4)
		_check_bool("ESP32-S3 has 3V3 pin", not esp.get_pin("3V3").is_empty())

	var bb: ComponentData = reg.get_component("breadboard_830")
	if bb != null:
		_check_f("Breadboard length is 165 mm", bb.dimensions_mm.x, 165.0)
		_check_f("Breadboard width is 55 mm", bb.dimensions_mm.z, 55.0)

	# Filtering & search
	_check_bool("Filter category 'Boards' returns 5 items", reg.filter_components("", "Boards").size() == 5)
	_check_bool("Filter category 'Breadboards' returns 2 items", reg.filter_components("", "Breadboards").size() == 2)
	_check_bool("Filter category 'Passives' returns 8 items", reg.filter_components("", "Passives").size() == 8)
	_check_bool("Filter category 'Sensors' returns 2 items", reg.filter_components("", "Sensors").size() == 2)
	_check_bool("Search 'oled' matches SSD1306", reg.filter_components("oled", "All").size() == 1)
	_check_bool("Search '10k' matches resistor and potentiometer", reg.filter_components("10k", "All").size() == 2)
	_check_bool("Search 'nonexistent_xyz' returns 0", reg.filter_components("nonexistent_xyz", "All").size() == 0)

	# Validation failure cases
	var val_reg := ComponentRegistry.new()
	_check_bool("Rejects malformed JSON", not val_reg.register_from_json_text("{bad json", "bad.json"))
	_check_bool("Rejects invalid category", not val_reg.register_from_json_text(JSON.stringify({
		"id": "x1",
		"name": "Bad Cat",
		"category": "Furniture",
		"description": "Invalid category",
		"dimensions_mm": { "x": 10, "y": 5, "z": 10 },
		"blockout_color": "#112233",
		"pins": []
	}), "bad_cat.json"))
	_check_bool("Rejects non-positive dimensions", not val_reg.register_from_json_text(JSON.stringify({
		"id": "x2",
		"name": "Zero Dim",
		"category": "Passives",
		"description": "Zero height",
		"dimensions_mm": { "x": 10, "y": 0, "z": 10 },
		"blockout_color": "#112233",
		"pins": []
	}), "zero_dim.json"))
	_check_bool("Rejects invalid pin type", not val_reg.register_from_json_text(JSON.stringify({
		"id": "x3",
		"name": "Bad Pin",
		"category": "Sensors",
		"description": "Bad pin type",
		"dimensions_mm": { "x": 10, "y": 5, "z": 10 },
		"blockout_color": "#112233",
		"pins": [{ "id": "P1", "pos_mm": [0, 5, 0], "type": "laser" }]
	}), "bad_pin.json"))
	_check_bool("Rejects invalid hex color", not val_reg.register_from_json_text(JSON.stringify({
		"id": "x4",
		"name": "Bad Color",
		"category": "Sensors",
		"description": "Bad hex",
		"dimensions_mm": { "x": 10, "y": 5, "z": 10 },
		"blockout_color": "not-a-color",
		"pins": []
	}), "bad_color.json"))
	_check_bool("Rejects non-glb model_path", not val_reg.register_from_json_text(JSON.stringify({
		"id": "x5",
		"name": "Bad Model",
		"category": "Boards",
		"description": "Wrong model ext",
		"dimensions_mm": { "x": 10, "y": 5, "z": 10 },
		"model_path": "res://assets/models/boards/test.obj",
		"blockout_color": "#112233",
		"pins": []
	}), "bad_model.json"))
	_check_bool("Validation errors were recorded", val_reg.get_errors().size() >= 6)

	# Reject duplicate component IDs
	var valid_json: String = JSON.stringify({
		"id": "dup_test",
		"name": "Dup Test",
		"category": "Passives",
		"description": "Valid entry",
		"dimensions_mm": { "x": 10, "y": 4, "z": 3 },
		"blockout_color": "#334455",
		"pins": [{ "id": "A", "pos_mm": [-4, 0, 0], "type": "analog" }]
	})
	_check_bool("Valid custom component registers", val_reg.register_from_json_text(valid_json, "dup1.json"))
	_check_bool("Duplicate component id is rejected", not val_reg.register_from_json_text(valid_json, "dup2.json"))


func _test_factory_blockout_and_normalization() -> void:
	var reg := ComponentRegistry.new()
	reg.load_from_directory()
	var esp: ComponentData = reg.get_component("esp32_s3_devkitc")
	_check_bool("ESP32 data exists for factory test", esp != null)
	if esp == null:
		return

	# Placed instance using deterministic missing-model copy to test procedural blockout fallback
	var blockout_data: ComponentData = ComponentData.from_dict({
		"id": esp.id,
		"name": esp.name,
		"category": esp.category,
		"description": esp.description,
		"dimensions_mm": {
			"x": esp.dimensions_mm.x,
			"y": esp.dimensions_mm.y,
			"z": esp.dimensions_mm.z,
		},
		"model_path": "res://assets/models/boards/__missing_blockout_test__.glb",
		"blockout_color": esp.blockout_color_hex,
		"pins": [
			{ "id": "3V3", "pos_mm": [-25.4, 12.0, -11.43], "type": "power" },
			{ "id": "GND", "pos_mm": [-20.32, 12.0, -11.43], "type": "gnd" },
		],
	}).get("data") as ComponentData

	var inst: ComponentInstance = ComponentFactory.create_instance(blockout_data, false, "esp_test_1")
	_check_bool("ComponentFactory creates ComponentInstance", inst != null)
	if inst != null:
		_check_bool("Falls back to procedural blockout when .glb missing", not inst.uses_glb_model)
		_check_bool("Placed instance is not ghost", not inst.is_ghost)

		var body_mesh: MeshInstance3D = inst.find_child("BodyMesh", true, false) as MeshInstance3D
		_check_bool("Blockout has BodyMesh", body_mesh != null)
		if body_mesh != null:
			var box: BoxMesh = body_mesh.mesh as BoxMesh
			_check_bool("BodyMesh uses BoxMesh", box != null)
			if box != null:
				_check_f("BodyMesh X matches Units.mm(62.7)", box.size.x, Units.mm(blockout_data.dimensions_mm.x))
				_check_f("BodyMesh Y matches Units.mm(12.0)", box.size.y, Units.mm(blockout_data.dimensions_mm.y))
				_check_f("BodyMesh Z matches Units.mm(25.4)", box.size.z, Units.mm(blockout_data.dimensions_mm.z))
				var bottom_y: float = body_mesh.position.y - box.size.y * 0.5
				_check_f("BodyMesh bottom rests at local Y = 0", bottom_y, 0.0)

		var pin_markers: Node3D = inst.find_child("PinMarkers", true, false) as Node3D
		_check_bool(
			"PinMarkers contains all starter pins",
			pin_markers != null and pin_markers.get_child_count() == blockout_data.pins.size()
		)
		_check_bool("Blockout has ComponentLabel", inst.find_child("ComponentLabel", true, false) != null)

		var outline: Node3D = inst.get_node_or_null("SelectionOutline") as Node3D
		_check_bool("Placed instance has SelectionOutline (initially hidden)", outline != null and not outline.visible)
		inst.set_selected(true)
		_check_bool("set_selected(true) shows SelectionOutline", outline != null and outline.visible and inst.is_selected)
		inst.set_selected(false)
		_check_bool("set_selected(false) hides SelectionOutline", outline != null and not outline.visible and not inst.is_selected)

		var col_body: StaticBody3D = inst.get_node_or_null("CollisionBody") as StaticBody3D
		_check_bool(
			"Placed instance has CollisionBody on COMPONENT_COLLISION_LAYER",
			col_body != null and col_body.collision_layer == ComponentFactory.COMPONENT_COLLISION_LAYER
		)
		inst.free()

	# Ghost preview instance
	var ghost: ComponentInstance = ComponentFactory.create_instance(blockout_data, true)
	_check_bool("ComponentFactory creates ghost instance", ghost != null and ghost.is_ghost)
	if ghost != null:
		_check_bool("Ghost has no CollisionBody", ghost.get_node_or_null("CollisionBody") == null)
		var ghost_body: MeshInstance3D = ghost.find_child("BodyMesh", true, false) as MeshInstance3D
		var ghost_mat: StandardMaterial3D = ghost_body.material_override as StandardMaterial3D if ghost_body != null else null
		_check_bool(
			"Ghost uses translucent alpha material",
			ghost_mat != null and ghost_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
		)
		ghost.set_ghost_valid(false)
		_check_bool(
			"Ghost turns red when invalid",
			ghost_mat != null and ghost_mat.albedo_color.r > ghost_mat.albedo_color.b
		)
		ghost.free()

	# Verify GLB normalization math scales & aligns bottom-center to (0, 0, 0)
	var mock_glb := Node3D.new()
	var mock_mi := MeshInstance3D.new()
	var mock_box := BoxMesh.new()
	mock_box.size = Vector3(2.0, 4.0, 2.0)
	mock_mi.mesh = mock_box
	mock_mi.position = Vector3(5.0, 3.0, -2.0)
	mock_glb.add_child(mock_mi)

	var target_mm := Vector3(50.0, 10.0, 20.0)
	var normalized: Node3D = ComponentFactory._normalize_model_to_dimensions(mock_glb, target_mm)
	var norm_bounds: Dictionary = ComponentFactory._compute_hierarchy_aabb(normalized, Transform3D.IDENTITY)
	_check_bool("Normalized mock GLB has valid AABB", bool(norm_bounds.get("valid", false)))
	if bool(norm_bounds.get("valid", false)):
		var aabb: AABB = norm_bounds.get("aabb", AABB()) as AABB
		_check_f("Normalized GLB size X == Units.mm(50)", aabb.size.x, Units.mm(50.0))
		_check_f("Normalized GLB size Y == Units.mm(10)", aabb.size.y, Units.mm(10.0))
		_check_f("Normalized GLB size Z == Units.mm(20)", aabb.size.z, Units.mm(20.0))
		_check_f("Normalized GLB bottom Y == 0", aabb.position.y, 0.0)
		_check_f("Normalized GLB center X == 0", aabb.position.x + aabb.size.x * 0.5, 0.0)
		_check_f("Normalized GLB center Z == 0", aabb.position.z + aabb.size.z * 0.5, 0.0)
	normalized.free()


func _test_component_library_ui() -> void:
	var reg := ComponentRegistry.new()
	reg.load_from_directory()

	var lib := ComponentLibrary.new()
	root.add_child(lib)
	lib.set_registry(reg)

	_check_bool("Library shows all 18 components initially", lib.get_visible_component_ids().size() == 18)

	# Search filtering
	lib.set_search_text("stm32")
	_check_bool("Library search 'stm32' narrows to 1 item", lib.get_visible_component_ids().size() == 1)
	lib.set_search_text("")
	_check_bool("Clearing search restores all 18 items", lib.get_visible_component_ids().size() == 18)

	# Category dropdown filtering
	lib.set_category_filter("Boards")
	_check_bool("Category 'Boards' shows 5 items", lib.get_visible_component_ids().size() == 5)
	lib.set_category_filter("All")
	_check_bool("Category 'All' restores 18 items", lib.get_visible_component_ids().size() == 18)

	# Collapse / expand
	var panel: Control = lib.get_node_or_null("LibraryPanel") as Control
	var reopen_btn: Button = lib.get_node_or_null("ExpandLibraryButton") as Button
	_check_bool("LibraryPanel starts visible", panel != null and panel.visible)
	_check_bool("ExpandLibraryButton starts hidden", reopen_btn != null and not reopen_btn.visible)
	lib.set_collapsed(true)
	_check_bool("Collapsing hides LibraryPanel and shows ExpandLibraryButton",
		lib.is_collapsed() and not panel.visible and reopen_btn.visible)
	lib.set_collapsed(false)
	_check_bool("Expanding restores LibraryPanel", not lib.is_collapsed() and panel.visible and not reopen_btn.visible)

	# Clicking item emits component_selected_for_placement
	var emitted: Array[String] = []
	lib.component_selected_for_placement.connect(func(cid: String) -> void: emitted.append(cid))
	var esp_btn: Button = lib.find_child("Item_esp32_s3_devkitc", true, false) as Button
	_check_bool("Library creates Item_esp32_s3_devkitc button", esp_btn != null)
	if esp_btn != null:
		esp_btn.pressed.emit()
		_check_bool("Clicking component card emits its id", emitted.size() == 1 and emitted[0] == "esp32_s3_devkitc")

	root.remove_child(lib)
	lib.free()


func _test_workbench_placement_and_manipulation() -> void:
	var packed: PackedScene = load("res://scenes/workshop/workshop.tscn") as PackedScene
	_check_bool("workshop.tscn loads for component test", packed != null)
	if packed == null:
		return

	var workshop: Node3D = packed.instantiate() as Node3D
	root.add_child(workshop)

	var interaction: WorkbenchInteraction = workshop.call("get_interaction") as WorkbenchInteraction
	var hud: WorkshopHUD = workshop.get_node_or_null("WorkshopHUD") as WorkshopHUD
	var cam_rig: CameraRig = workshop.call("get_camera_rig") as CameraRig
	_check_bool("Workshop creates WorkbenchInteraction", interaction != null)
	_check_bool("WorkshopHUD embeds ComponentLibrary", hud != null and hud.get_component_library() != null)

	if interaction != null and cam_rig != null:
		# Tree order: WorkbenchInteraction must be after CameraRig so its _unhandled_input runs first
		_check_bool(
			"WorkbenchInteraction runs _unhandled_input before CameraRig",
			interaction.get_index() > cam_rig.get_index()
		)

		# 1. Surface elevation raycast checks (753 mm on ESD mat vs 750 mm on tabletop)
		var ray_esd: Dictionary = interaction.raycast_workbench_ray(
			Units.mm_v3(0.0, 1400.0, 40.0),
			Vector3(0.0, -1.0, 0.0)
		)
		_check_bool("Raycast onto ESD mat hits", bool(ray_esd.get("hit", false)))
		_check_bool("Raycast onto ESD mat reports on_esd_mat", bool(ray_esd.get("on_esd_mat", false)))
		_check_f("ESD mat surface elevation is 753 mm", (ray_esd.get("pos_mm", Vector3.ZERO) as Vector3).y, 753.0)

		var ray_table: Dictionary = interaction.raycast_workbench_ray(
			Units.mm_v3(580.0, 1400.0, 0.0),
			Vector3(0.0, -1.0, 0.0)
		)
		_check_bool("Raycast onto outer tabletop hits", bool(ray_table.get("hit", false)))
		_check_bool("Outer tabletop hit is not on ESD mat", not bool(ray_table.get("on_esd_mat", true)))
		_check_f("Tabletop surface elevation is 750 mm", (ray_table.get("pos_mm", Vector3.ZERO) as Vector3).y, 750.0)

		var ray_miss: Dictionary = interaction.raycast_workbench_ray(
			Units.mm_v3(1200.0, 1400.0, 0.0),
			Vector3(0.0, -1.0, 0.0)
		)
		_check_bool("Raycast outside workbench misses", not bool(ray_miss.get("hit", true)))

		# 2. Clicking a component in HUD ComponentLibrary enters Placement Mode
		var esp_btn: Button = hud.get_component_library().find_child("Item_esp32_s3_devkitc", true, false) as Button
		if esp_btn != null:
			esp_btn.pressed.emit()
		_check_bool("Clicking library card enters PLACING mode", interaction.get_mode() == WorkbenchInteraction.Mode.PLACING)
		var ghost: ComponentInstance = interaction.get_ghost_component()
		_check_bool("Placement mode creates visible ghost preview", ghost != null and ghost.is_ghost)

		# Rotate ghost 90 deg with R
		var fp_before: Vector2 = ghost.get_footprint_mm()
		interaction.rotate_active_90(1)
		_check_f("Ghost rotates to 90 deg", ghost.get_rotation_deg(), 90.0)
		var fp_after: Vector2 = ghost.get_footprint_mm()
		_check_f("90 deg rotation swaps footprint X -> old Z", fp_after.x, fp_before.y)
		_check_f("90 deg rotation swaps footprint Z -> old X", fp_after.y, fp_before.x)

		# Esc cancels placement WITHOUT opening pause overlay
		var esc_res: String = workshop.call("handle_escape")
		_check_bool("Esc cancels active placement instead of pausing",
			esc_res == "cancelled_interaction"
			and interaction.get_mode() == WorkbenchInteraction.Mode.IDLE
			and not hud.is_pause_open())

		# 3. Direct placement on ESD mat vs tabletop + bounds clamping
		var comp_mat: ComponentInstance = interaction.place_component_at_mm("breadboard_830", 0.0, 40.0, 0)
		_check_bool("Placed breadboard on ESD mat", comp_mat != null)
		if comp_mat != null:
			var pos_mat: Vector3 = comp_mat.get_position_mm()
			_check_f("Component on ESD mat sits at Y = 753 mm", pos_mat.y, 753.0)
			_check_f("Component X matches 0 mm", pos_mat.x, 0.0)
			_check_f("Component Z matches 40 mm", pos_mat.z, 40.0)

		var comp_table: ComponentInstance = interaction.place_component_at_mm("oled_ssd1306_096", 580.0, 0.0, 0)
		_check_bool("Placed OLED on outer tabletop", comp_table != null)
		if comp_table != null:
			var pos_tbl: Vector3 = comp_table.get_position_mm()
			_check_f("Component on tabletop sits at Y = 750 mm", pos_tbl.y, 750.0)

		# Out-of-bounds placement clamps cleanly inside workbench edges
		var comp_clamped: ComponentInstance = interaction.place_component_at_mm("resistor_10k", 5000.0, -5000.0, 0)
		if comp_clamped != null:
			var pos_c: Vector3 = comp_clamped.get_position_mm()
			_check_bool("Clamped component stays within workbench X bounds",
				absf(pos_c.x) <= WorkbenchBuilder.BENCH_WIDTH_MM * 0.5)
			_check_bool("Clamped component stays within workbench Z bounds",
				absf(pos_c.z) <= WorkbenchBuilder.BENCH_DEPTH_MM * 0.5)

		# 4. Selection via 3D raycast
		var picked: ComponentInstance = interaction.raycast_component_ray(
			Units.mm_v3(0.0, 1200.0, 40.0),
			Vector3(0.0, -1.0, 0.0)
		)
		_check_bool("Raycast picks placed breadboard on ESD mat", picked == comp_mat)
		interaction.select_component(picked)
		_check_bool("Selecting component highlights it",
			interaction.get_selected_component() == comp_mat and comp_mat.is_selected)

		# 5. Rotation on selected component updates rotation and pin world coordinates
		var pin_before_mm: Vector3 = comp_mat.get_pin_world_position_mm("A1")
		interaction.rotate_active_90(1)
		_check_f("Selected component rotated to 90 deg", comp_mat.get_rotation_deg(), 90.0)
		var pin_after_mm: Vector3 = comp_mat.get_pin_world_position_mm("A1")
		_check_bool("Pin world mm position updates with 90 deg rotation",
			pin_before_mm.distance_to(pin_after_mm) > 10.0)
		interaction.rotate_active_90(3)
		_check_f("Rotating 3 more steps wraps cleanly back to 0 deg", comp_mat.get_rotation_deg(), 0.0)

		# 6. Move (G) + Cancel restores original position, then Confirm keeps new position
		var orig_pos_mm: Vector3 = comp_mat.get_position_mm()
		_check_bool("start_move_selected enters MOVING mode", interaction.start_move_selected(false))
		comp_mat.set_position_mm(Vector3(120.0, 753.0, 60.0))
		var esc_move: String = workshop.call("handle_escape")
		_check_bool("Esc cancels move and restores original position",
			esc_move == "cancelled_interaction"
			and interaction.get_mode() == WorkbenchInteraction.Mode.IDLE
			and comp_mat.get_position_mm().distance_to(orig_pos_mm) < 0.01)

		interaction.start_move_selected(false)
		comp_mat.set_position_mm(Vector3(100.0, 753.0, 80.0))
		interaction.confirm_move()
		_check_bool("confirm_move keeps updated position",
			interaction.get_mode() == WorkbenchInteraction.Mode.IDLE
			and comp_mat.get_position_mm().distance_to(Vector3(100.0, 753.0, 80.0)) < 0.01)

		# 7. Deletion removes selected component
		var count_before_del: int = interaction.get_placed_components().size()
		var removed_ids: Array[String] = []
		interaction.component_removed.connect(func(rid: String) -> void: removed_ids.append(rid))
		_check_bool("delete_selected returns true", interaction.delete_selected())
		_check_bool("Selection cleared after delete", interaction.get_selected_component() == null)
		_check_bool("Placed component count decremented",
			interaction.get_placed_components().size() == count_before_del - 1)
		_check_bool("component_removed signal fired", removed_ids.size() == 1)

	root.remove_child(workshop)
	workshop.free()


func _check_bool(label: String, condition: bool) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: %s" % label)


func _check_f(label: String, got: float, expected: float) -> void:
	_checks += 1
	if not is_equal_approx(got, expected):
		_failures += 1
		printerr("FAIL: %s — got %s, expected %s" % [label, got, expected])
