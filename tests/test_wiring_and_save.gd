extends SceneTree
## Comprehensive headless unit & integration tests for wiring and saving:
## 1. Pin colliders (Layer 3), metadata, Layer 3 > Layer 2 priority raycast, hover readout & InspectorPanel
## 2. 3D Wire creation (Layer 4), auto/custom colors, duplicate & self-connect rejection
## 3. Dynamic wire updates on component move, Esc move-cancel, 90-deg rotate, and component delete
## 4. CircuitGraph Union-Find netlist & power <-> gnd short-circuit detection + HUD/wire visuals
## 5. ProjectSerializer schema/validation, Save/Load round-trip, WorkshopHUD Save modal + toast,
##    and MainMenu Open Project modal + scene handoff into workshop.tscn.
##
## Run: godot --headless --path . --script res://tests/test_wiring_and_save.gd
## Exit code 0 = all passed, 1 = failure.

const TEMP_PROJECTS_DIR: String = "user://test_projects_wiring_tmp"
const DEFAULT_DIR_TEST_NAME: String = "__wiring_autotest_default_dir__"

var _failures: int = 0
var _checks: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true

	_cleanup_temp_projects()

	_test_pin_colliders_metadata_and_priority()
	_test_wire_creation_and_rejection()
	_test_dynamic_wire_updates_move_rotate_delete()
	_test_circuit_graph_netlist_and_short_circuits()
	_test_project_serializer_schema_and_validation()
	_test_save_load_roundtrip_and_ui_handoff()

	_cleanup_temp_projects()

	if _failures == 0:
		print("=== Wiring and Save Tests === ALL %d CHECKS PASSED" % _checks)
	else:
		printerr("=== Wiring and Save Tests === %d / %d CHECKS FAILED" % [_failures, _checks])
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


func _free_node(n: Node) -> void:
	if n == null or not is_instance_valid(n):
		return
	if n.get_parent() != null:
		n.get_parent().remove_child(n)
	n.free()


func _first_pin(comp: ComponentInstance, pin_type: String, skip: String = "") -> String:
	for pin: Dictionary in comp.component_data.pins:
		var pid: String = String(pin.get("id", ""))
		if String(pin.get("type", "")) == pin_type and pid != skip:
			return pid
	return ""


# ---------------------------------------------------------------------------
# 1. Pin colliders, metadata, priority raycast & Inspector
# ---------------------------------------------------------------------------
func _test_pin_colliders_metadata_and_priority() -> void:
	_check_i("Layer 1 = surfaces", ComponentFactory.SURFACE_COLLISION_LAYER, 1)
	_check_i("Layer 2 = components", ComponentFactory.COMPONENT_COLLISION_LAYER, 2)
	_check_i("Layer 3 = pins", ComponentFactory.PIN_COLLISION_LAYER, 3)
	_check_i("Layer 4 = wires", ComponentFactory.WIRE_COLLISION_LAYER, 4)

	var workshop: Node3D = _instantiate_workshop()
	if workshop == null:
		return

	var inter: WorkbenchInteraction = workshop.call("get_interaction") as WorkbenchInteraction
	var hud: WorkshopHUD = workshop.call("get_hud") as WorkshopHUD
	var reg: ComponentRegistry = workshop.call("get_component_registry") as ComponentRegistry

	# Ghost instances must NOT build pin colliders
	var ghost: ComponentInstance = ComponentFactory.create_instance(
		reg.get_component("oled_ssd1306_096"), true
	)
	_check("ghost has 0 pin colliders", ghost != null and ghost.get_pin_colliders().is_empty())
	if ghost != null:
		ghost.free()

	var esp: ComponentInstance = inter.place_component_at_mm("esp32_s3_devkitc", -100.0, 20.0, 0)
	var oled: ComponentInstance = inter.place_component_at_mm("oled_ssd1306_096", 80.0, 20.0, 0)
	_check("placed ESP32 and OLED", esp != null and oled != null)

	_check_i(
		"ESP32 pin collider count matches declared pins",
		esp.get_pin_colliders().size(),
		esp.component_data.pins.size()
	)
	_check_i(
		"OLED pin collider count matches declared pins",
		oled.get_pin_colliders().size(),
		oled.component_data.pins.size()
	)

	var pwr_pin: String = _first_pin(esp, "power")
	var pin_body: StaticBody3D = esp.get_pin_collider(pwr_pin)
	_check("ESP32 power pin collider exists", pin_body != null)
	if pin_body != null:
		_check_i(
			"pin collider strictly on Layer 3 (mask 4)",
			pin_body.collision_layer,
			ComponentFactory.PIN_COLLISION_MASK
		)
		_check_i("pin collider collision_mask is 0", pin_body.collision_mask, 0)
		_check(
			"pin collider has component_instance metadata",
			pin_body.get_meta("component_instance", null) == esp
		)
		_check(
			"pin collider has matching pin_id metadata",
			String(pin_body.get_meta("pin_id", "")) == pwr_pin
		)
		_check(
			"pin collider has matching pin_type metadata",
			String(pin_body.get_meta("pin_type", "")) == "power"
		)
		var shape_node: CollisionShape3D = pin_body.get_node_or_null("CollisionShape") as CollisionShape3D
		var sphere: SphereShape3D = shape_node.shape as SphereShape3D if shape_node != null else null
		_check("pin collider uses SphereShape3D", sphere != null)
		if sphere != null:
			_check_f(
				"pin collider sphere radius matches PIN_COLLIDER_RADIUS_MM via Units",
				sphere.radius,
				Units.mm(ComponentFactory.PIN_COLLIDER_RADIUS_MM)
			)

	# Layer 3 > Layer 2 priority raycast directly down through a pin (which lies inside component AABB)
	var pin_world_mm: Vector3 = esp.get_pin_collider_world_position_mm(pwr_pin)
	var ray_origin_units: Vector3 = Units.mm_v3(pin_world_mm.x, pin_world_mm.y + 300.0, pin_world_mm.z)
	var hit: Dictionary = inter.raycast_interactive_ray(ray_origin_units, Vector3.DOWN)
	_check(
		"priority raycast hits pin (Layer 3) over component body (Layer 2)",
		String(hit.get("hit_type", "")) == "pin"
		and hit.get("component_instance", null) == esp
		and String(hit.get("pin_id", "")) == pwr_pin
	)

	# Pin hover visual + HUD readout
	var hover_info: Dictionary = inter.update_pin_hover_from_ray(ray_origin_units, Vector3.DOWN)
	_check("pin hover activates on ray hit", not hover_info.is_empty())
	_check("component tracks hovered pin id", esp.get_hovered_pin_id() == pwr_pin)
	_check(
		"HUD shows formatted pin hover readout",
		hud.is_pin_hover_visible()
		and hud.get_pin_hover_readout_text()
			== WorkbenchInteraction.format_pin_readout(esp.component_data.name, pwr_pin, "power")
	)
	inter.clear_pin_hover()
	_check("clear_pin_hover hides HUD readout", not hud.is_pin_hover_visible())

	_free_node(workshop)


# ---------------------------------------------------------------------------
# 2. Wire creation, auto/custom colors, duplicate & self-connect rejection
# ---------------------------------------------------------------------------
func _test_wire_creation_and_rejection() -> void:
	var workshop: Node3D = _instantiate_workshop()
	if workshop == null:
		return

	var inter: WorkbenchInteraction = workshop.call("get_interaction") as WorkbenchInteraction
	var wires: WireManager = workshop.call("get_wire_manager") as WireManager
	var hud: WorkshopHUD = workshop.call("get_hud") as WorkshopHUD

	var esp: ComponentInstance = inter.place_component_at_mm("esp32_s3_devkitc", -120.0, 30.0, 0)
	var oled: ComponentInstance = inter.place_component_at_mm("oled_ssd1306_096", 100.0, 30.0, 0)
	var esp_pwr: String = _first_pin(esp, "power")
	var esp_sda: String = _first_pin(esp, "i2c")
	var oled_pwr: String = _first_pin(oled, "power")
	var oled_sda: String = _first_pin(oled, "i2c")

	# Tool switching
	inter.set_tool(WorkbenchInteraction.Tool.WIRE)
	_check("HUD reflects wire tool", hud.get_active_tool_id() == "wire")

	# Self-connection rejected
	_check(
		"self-connection validation fails",
		not wires.validate_connection(esp, esp_pwr, esp, esp_pwr).is_empty()
	)
	_check("begin_wire starts preview", inter.begin_wire(esp, esp_pwr) and inter.is_wire_in_progress())
	var self_wire: WireInstance = inter.commit_wire(esp, esp_pwr)
	_check("self-connect commit returns null and keeps preview", self_wire == null and inter.is_wire_in_progress())

	# Valid commit creates arched Bezier tube mesh + Layer 4 trimesh collider
	var w1: WireInstance = inter.commit_wire(oled, oled_pwr)
	_check("valid commit creates WireInstance and ends preview", w1 != null and not inter.is_wire_in_progress())
	if w1 != null:
		_check_i(
			"wire body strictly on Layer 4 (mask 8)",
			w1.get_body().collision_layer,
			ComponentFactory.WIRE_COLLISION_MASK
		)
		_check("wire mesh has triangle surface", w1.get_mesh_instance().mesh.get_surface_count() > 0)
		var end_max_y: float = maxf(w1.get_endpoint_a_mm().y, w1.get_endpoint_b_mm().y)
		_check("Bezier wire arches upward above endpoints", w1.get_max_height_mm() > end_max_y + 4.0)
		_check(
			"power wire auto-colored as power red",
			w1.wire_data.color.is_equal_approx(WireData.color_for_pin_type("power"))
		)

	# Duplicate connection rejected in both directions
	var dup_fwd: WireInstance = wires.add_wire(esp, esp_pwr, oled, oled_pwr)
	var dup_rev: WireInstance = wires.add_wire(oled, oled_pwr, esp, esp_pwr)
	_check("duplicate wire rejected forward", dup_fwd == null)
	_check("duplicate wire rejected reverse", dup_rev == null)
	_check_i("wire count remains 1 after duplicate attempts", wires.get_wire_count(), 1)

	# Second wire + custom color
	var custom_purple := Color(0.62, 0.28, 0.94)
	var w2: WireInstance = wires.add_wire(esp, esp_sda, oled, oled_sda)
	_check("second wire (I2C) created", w2 != null)
	if w2 != null:
		wires.set_wire_color(w2, custom_purple)
		_check("set_wire_color updates wire_data.color", w2.wire_data.color.is_equal_approx(custom_purple))

	_free_node(workshop)


# ---------------------------------------------------------------------------
# 3. Dynamic wire updates on component move, cancel, rotate, and delete
# ---------------------------------------------------------------------------
func _test_dynamic_wire_updates_move_rotate_delete() -> void:
	var workshop: Node3D = _instantiate_workshop()
	if workshop == null:
		return

	var inter: WorkbenchInteraction = workshop.call("get_interaction") as WorkbenchInteraction
	var wires: WireManager = workshop.call("get_wire_manager") as WireManager
	var hud: WorkshopHUD = workshop.call("get_hud") as WorkshopHUD

	var esp: ComponentInstance = inter.place_component_at_mm("esp32_s3_devkitc", -140.0, 20.0, 0)
	var oled: ComponentInstance = inter.place_component_at_mm("oled_ssd1306_096", 90.0, 20.0, 0)
	var sensor: ComponentInstance = inter.place_component_at_mm("sensor_ds18b20", 220.0, 90.0, 0)

	var esp_pwr: String = _first_pin(esp, "power")
	var oled_pwr: String = _first_pin(oled, "power")
	var sensor_pwr: String = _first_pin(sensor, "power")

	var w_eo: WireInstance = wires.add_wire(esp, esp_pwr, oled, oled_pwr)
	var w_os: WireInstance = wires.add_wire(oled, oled_pwr, sensor, sensor_pwr)
	_check("created 2 test wires", w_eo != null and w_os != null)

	var orig_end_a: Vector3 = w_eo.get_path_mm()[0]

	# Move + Esc cancel snaps wire back
	inter.select_component(esp)
	_check("start_move_selected enters MOVING", inter.start_move_selected(false))
	_check("move_selected_to_mm moves component", inter.move_selected_to_mm(Vector3(-260.0, 753.0, -70.0)))
	var moved_pin_mm: Vector3 = esp.get_pin_collider_world_position_mm(esp_pwr)
	_check(
		"wire endpoint A tracks moved pin immediately",
		w_eo.get_path_mm()[0].distance_to(moved_pin_mm) < 0.01
		and w_eo.get_path_mm()[0].distance_to(orig_end_a) > 50.0
	)

	inter.cancel_move()
	_check(
		"cancel_move restores wire endpoint A to original pin position",
		w_eo.get_path_mm()[0].distance_to(orig_end_a) < 0.01
	)

	# Confirmed move + 90-degree rotation
	inter.start_move_selected(false)
	inter.move_selected_to_mm(Vector3(-220.0, 753.0, 60.0))
	inter.confirm_move()
	var after_move_pin: Vector3 = esp.get_pin_collider_world_position_mm(esp_pwr)
	_check("confirmed move keeps wire synced", w_eo.get_path_mm()[0].distance_to(after_move_pin) < 0.01)

	_check("rotate_active_90 rotates selected ESP32", inter.rotate_active_90(1))
	var rotated_pin_mm: Vector3 = esp.get_pin_collider_world_position_mm(esp_pwr)
	_check(
		"wire endpoint A immediately tracks 90-deg rotated pin",
		w_eo.get_path_mm()[0].distance_to(rotated_pin_mm) < 0.01
		and rotated_pin_mm.distance_to(after_move_pin) > 1.0
	)

	# Deleting ESP32 removes w_eo, preserves unrelated w_os, and clears Inspector
	_check("delete_selected deletes ESP32", inter.delete_selected())
	_check_i("only unrelated wire remains after component delete", wires.get_wire_count(), 1)
	_check("unrelated wire w_os is still alive", wires.get_wires()[0] == w_os)
	_check(
		"InspectorPanel resets to empty state on component delete",
		hud.get_inspector_panel().get_selected_component() == null
	)

	_free_node(workshop)


# ---------------------------------------------------------------------------
# 4. CircuitGraph netlist & short-circuit detection
# ---------------------------------------------------------------------------
func _test_circuit_graph_netlist_and_short_circuits() -> void:
	var workshop: Node3D = _instantiate_workshop()
	if workshop == null:
		return

	var inter: WorkbenchInteraction = workshop.call("get_interaction") as WorkbenchInteraction
	var wires: WireManager = workshop.call("get_wire_manager") as WireManager
	var graph: CircuitGraph = workshop.call("get_circuit_graph") as CircuitGraph
	var hud: WorkshopHUD = workshop.call("get_hud") as WorkshopHUD

	var esp: ComponentInstance = inter.place_component_at_mm("esp32_s3_devkitc", -150.0, 20.0, 0)
	var oled: ComponentInstance = inter.place_component_at_mm("oled_ssd1306_096", 40.0, 20.0, 0)
	var sensor: ComponentInstance = inter.place_component_at_mm("sensor_ds18b20", 200.0, 20.0, 0)

	var esp_pwr: String = _first_pin(esp, "power")
	var esp_gnd: String = _first_pin(esp, "gnd")
	var esp_sda: String = _first_pin(esp, "i2c")
	var oled_pwr: String = _first_pin(oled, "power")
	var oled_gnd: String = _first_pin(oled, "gnd")
	var oled_sda: String = _first_pin(oled, "i2c")
	var sensor_pwr: String = _first_pin(sensor, "power")

	# Build 3 clean nets: multi-hop power net (2 wires), ground net (1 wire), I2C net (1 wire)
	var w_pwr1: WireInstance = wires.add_wire(esp, esp_pwr, oled, oled_pwr)
	var w_pwr2: WireInstance = wires.add_wire(oled, oled_pwr, sensor, sensor_pwr)
	var w_gnd1: WireInstance = wires.add_wire(esp, esp_gnd, oled, oled_gnd)
	var w_sda1: WireInstance = wires.add_wire(esp, esp_sda, oled, oled_sda)
	_check("4 clean wires created", w_pwr1 != null and w_pwr2 != null and w_gnd1 != null and w_sda1 != null)

	var custom_teal := Color(0.12, 0.85, 0.78)
	wires.set_wire_color(w_pwr1, custom_teal)

	_check_i("CircuitGraph counts 3 components", graph.get_component_count(), 3)
	_check_i("CircuitGraph counts 4 wires", graph.get_wire_count(), 4)
	_check_i("CircuitGraph builds 3 distinct nets", graph.get_net_count(), 3)
	_check("no short circuit on valid wiring", not graph.has_short_circuit() and graph.get_warning_count() == 0)
	_check("HUD short-circuit banner hidden", not hud.is_short_circuit_banner_visible())

	var pwr_net: Dictionary = graph.get_net_for_pin(esp.instance_id, esp_pwr)
	var sensor_net: Dictionary = graph.get_net_for_pin(sensor.instance_id, sensor_pwr)
	_check(
		"multi-hop power pins share same net ID",
		not pwr_net.is_empty() and String(pwr_net.get("id", "")) == String(sensor_net.get("id", ""))
	)

	# Bridge sensor power pin to OLED ground pin -> multi-hop power <-> gnd short across 4 wires!
	var w_short: WireInstance = wires.add_wire(sensor, sensor_pwr, oled, oled_gnd)
	_check("short-circuit bridge wire added", w_short != null)
	_check("CircuitGraph detects short circuit", graph.has_short_circuit() and graph.get_warning_count() == 1)
	_check_i("power and gnd nets merged into 2 total nets", graph.get_net_count(), 2)
	_check_i("all 4 wires in shorted net flagged", graph.get_short_circuit_wire_ids().size(), 4)
	_check("w_pwr1 highlighted as shorted", w_pwr1.is_short_circuit)
	_check("w_pwr1 preserves custom wire_data.color while shorted", w_pwr1.wire_data.color.is_equal_approx(custom_teal))
	_check("unrelated I2C wire is NOT flagged shorted", not w_sda1.is_short_circuit)
	_check(
		"HUD displays red short-circuit banner",
		hud.is_short_circuit_banner_visible()
		and hud.get_short_circuit_banner_text().contains("SHORT CIRCUIT")
	)

	# Removing bridge wire resolves short and restores custom wire color
	wires.remove_wire(w_short)
	_check("removing bridge wire clears short circuit", not graph.has_short_circuit())
	_check("w_pwr1 reverts from short highlight to custom color", not w_pwr1.is_short_circuit and w_pwr1.get_material().albedo_color.is_equal_approx(custom_teal))
	_check("HUD hides short-circuit banner on resolution", not hud.is_short_circuit_banner_visible())

	_free_node(workshop)


# ---------------------------------------------------------------------------
# 5. ProjectSerializer schema, sanitization & validation
# ---------------------------------------------------------------------------
func _test_project_serializer_schema_and_validation() -> void:
	_check_i("SCHEMA_VERSION == 1", ProjectSerializer.SCHEMA_VERSION, 1)
	_check(
		"sanitize_project_name cleans spaces and extension",
		ProjectSerializer.sanitize_project_name("  My ESP32 Demo.microlab.json ") == "My_ESP32_Demo"
	)
	_check(
		"sanitize_project_name strips unsafe path chars",
		ProjectSerializer.sanitize_project_name("test/bad:name*?") == "test_bad_name"
	)
	_check(
		"sanitize_project_name rejects whitespace-only or punctuation-only names",
		ProjectSerializer.sanitize_project_name("   ...   ").is_empty()
	)
	_check(
		"sanitize_project_name guards Windows reserved device names",
		ProjectSerializer.sanitize_project_name("CON") == "project_CON"
	)
	_check(
		"make_project_path uses .microlab.json suffix",
		ProjectSerializer.make_project_path("bench_1", TEMP_PROJECTS_DIR)
			== "%s/bench_1.microlab.json" % TEMP_PROJECTS_DIR
	)

	var reg := ComponentRegistry.new()
	reg.load_from_directory()

	# Reject missing/wrong schema_version
	_check(
		"rejects missing schema_version",
		not bool(ProjectSerializer.validate_project_dict({"components": [], "wires": []}, reg).get("ok", true))
	)
	_check(
		"rejects unsupported schema_version 999",
		not bool(ProjectSerializer.validate_project_dict(
			{"schema_version": 999, "components": [], "wires": []}, reg
		).get("ok", true))
	)

	# Reject duplicate instance_id
	var dup_id_doc: Dictionary = {
		"schema_version": 1,
		"components": [
			{"instance_id": "dup_1", "component_id": "resistor_10k", "pos_mm": [0.0, 753.0, 0.0], "rot_y_deg": 0.0},
			{"instance_id": "dup_1", "component_id": "resistor_10k", "pos_mm": [20.0, 753.0, 0.0], "rot_y_deg": 0.0},
		],
		"wires": [],
	}
	_check(
		"rejects duplicate component instance_id",
		not bool(ProjectSerializer.validate_project_dict(dup_id_doc, reg).get("ok", true))
	)

	# Reject unknown component_id
	var bad_comp_doc: Dictionary = {
		"schema_version": 1,
		"components": [
			{"instance_id": "ghost_chip_1", "component_id": "nonexistent_mcu_9000", "pos_mm": [0.0, 753.0, 0.0], "rot_y_deg": 0.0},
		],
		"wires": [],
	}
	_check(
		"rejects unknown component_id against registry",
		not bool(ProjectSerializer.validate_project_dict(bad_comp_doc, reg).get("ok", true))
	)

	# Reject wire referencing nonexistent instance_id or nonexistent pin
	var bad_wire_doc: Dictionary = {
		"schema_version": 1,
		"components": [
			{"instance_id": "r_1", "component_id": "resistor_10k", "pos_mm": [0.0, 753.0, 0.0], "rot_y_deg": 0.0},
		],
		"wires": [
			{
				"from_instance_id": "r_1",
				"from_pin_id": "NO_SUCH_PIN",
				"to_instance_id": "missing_comp",
				"to_pin_id": "GND",
				"color": "#ff0000",
			}
		],
	}
	_check(
		"rejects wire with invalid endpoint instance/pin",
		not bool(ProjectSerializer.validate_project_dict(bad_wire_doc, reg).get("ok", true))
	)


# ---------------------------------------------------------------------------
# 6. Full Save/Load Round-Trip, HUD Save Modal + Toast, MainMenu Open Modal + Handoff
# ---------------------------------------------------------------------------
func _test_save_load_roundtrip_and_ui_handoff() -> void:
	# Step A: Build circuit in Workshop A and save via WorkshopHUD modal
	var workshop_a: Node3D = _instantiate_workshop()
	if workshop_a == null:
		return
	workshop_a.call("set_projects_dir", TEMP_PROJECTS_DIR)

	var inter_a: WorkbenchInteraction = workshop_a.call("get_interaction") as WorkbenchInteraction
	var wires_a: WireManager = workshop_a.call("get_wire_manager") as WireManager
	var hud_a: WorkshopHUD = workshop_a.call("get_hud") as WorkshopHUD

	# Place 3 components across ESD mat (753 mm) and wooden tabletop (750 mm) with varied rotations
	var esp_a: ComponentInstance = inter_a.place_component_at_mm("esp32_s3_devkitc", -110.0, 40.0, 1) # 90 deg, ESD mat
	var oled_a: ComponentInstance = inter_a.place_component_at_mm("oled_ssd1306_096", 120.0, -20.0, 2) # 180 deg, ESD mat
	var sensor_a: ComponentInstance = inter_a.place_component_at_mm("sensor_ds18b20", -580.0, 0.0, 3) # 270 deg, tabletop (750 mm)
	_check("placed 3 varied components in Workshop A", esp_a != null and oled_a != null and sensor_a != null)

	# Delete an extra temporary component so instance IDs have a gap (tests exact instance_id preservation!)
	var temp_r: ComponentInstance = inter_a.place_component_at_mm("resistor_10k", 0.0, 0.0, 0)
	var after_gap_r: ComponentInstance = inter_a.place_component_at_mm("resistor_10k", 10.0, 140.0, 0)
	inter_a.select_component(temp_r)
	inter_a.delete_selected()
	_check("after_gap_r has instance_id resistor_10k_5", after_gap_r != null and after_gap_r.instance_id == "resistor_10k_5")

	var esp_pwr: String = _first_pin(esp_a, "power")
	var esp_gnd: String = _first_pin(esp_a, "gnd")
	var esp_sda: String = _first_pin(esp_a, "i2c")
	var oled_pwr: String = _first_pin(oled_a, "power")
	var oled_gnd: String = _first_pin(oled_a, "gnd")
	var oled_sda: String = _first_pin(oled_a, "i2c")
	var sensor_pwr: String = _first_pin(sensor_a, "power")

	var w1_a: WireInstance = wires_a.add_wire(esp_a, esp_pwr, oled_a, oled_pwr)
	var w2_a: WireInstance = wires_a.add_wire(esp_a, esp_gnd, oled_a, oled_gnd)
	var w3_a: WireInstance = wires_a.add_wire(esp_a, esp_sda, oled_a, oled_sda)
	var w4_a: WireInstance = wires_a.add_wire(oled_a, oled_pwr, sensor_a, sensor_pwr)
	_check("created 4 wires in Workshop A", w1_a != null and w2_a != null and w3_a != null and w4_a != null)

	var custom_orange := Color.html("#f07824")
	wires_a.set_wire_color(w3_a, custom_orange)

	# Record exact expected state before save
	var expected_esp_pos: Vector3 = esp_a.get_position_mm()
	var expected_sensor_pos: Vector3 = sensor_a.get_position_mm()
	_check_f("ESP32 rests on ESD mat (753 mm)", expected_esp_pos.y, WorkbenchBuilder.ESD_MAT_TOP_Y_MM)
	_check_f("Sensor rests on tabletop (750 mm)", expected_sensor_pos.y, WorkbenchBuilder.BENCH_HEIGHT_MM)

	# Verify HUD Save Project buttons exist on both top bar and PauseOverlay
	var top_save_btn: Button = hud_a.find_child("SaveProjectButton", true, false) as Button
	var pause_save_btn: Button = hud_a.find_child("PauseSaveProjectButton", true, false) as Button
	_check("Top bar SaveProjectButton exists and enabled", top_save_btn != null and not top_save_btn.disabled)
	_check("PauseOverlay PauseSaveProjectButton exists and enabled", pause_save_btn != null and not pause_save_btn.disabled)

	# Open Save Modal from Pause Overlay, verify Esc closes Save Modal before closing Pause
	hud_a.open_pause()
	pause_save_btn.pressed.emit()
	_check("PauseSaveProjectButton opens SaveProjectModal", hud_a.is_save_modal_open())
	var esc_res: String = String(workshop_a.call("handle_escape"))
	_check(
		"Esc closes SaveProjectModal while keeping PauseOverlay open",
		esc_res == "closed_save_modal" and not hud_a.is_save_modal_open() and hud_a.is_pause_open()
	)
	workshop_a.call("_on_resume_requested")
	_check("Resume closes PauseOverlay", not hud_a.is_pause_open())

	# Open Save Modal from top bar, test empty name rejection, then save valid project
	top_save_btn.pressed.emit()
	_check("Top SaveProjectButton opens SaveProjectModal", hud_a.is_save_modal_open())
	hud_a.set_save_name_text("   ")
	hud_a.submit_save_modal()
	_check(
		"Empty project name keeps modal open and shows error + error toast",
		hud_a.is_save_modal_open()
		and not hud_a.get_save_modal_error().is_empty()
		and hud_a.is_toast_visible()
		and hud_a.is_toast_error()
	)

	hud_a.set_save_name_text("Wiring Roundtrip Demo")
	hud_a.submit_save_modal()
	_check("Valid save closes SaveProjectModal", not hud_a.is_save_modal_open())
	_check(
		"Valid save displays success toast with .microlab.json filename",
		hud_a.is_toast_visible()
		and not hud_a.is_toast_error()
		and hud_a.get_toast_text().contains("Wiring_Roundtrip_Demo.microlab.json")
	)

	var saved_path: String = "%s/Wiring_Roundtrip_Demo.microlab.json" % TEMP_PROJECTS_DIR
	_check("Saved .microlab.json file exists on disk", FileAccess.file_exists(saved_path))

	# Verify raw JSON schema fields directly
	var raw_loaded: Dictionary = ProjectSerializer.load_project_file(saved_path)
	_check("Saved file parses and validates cleanly", bool(raw_loaded.get("ok", false)))
	var doc: Dictionary = raw_loaded.get("data", {}) as Dictionary
	_check_i("JSON has schema_version == 1", int(doc.get("schema_version", 0)), 1)
	var json_comps: Array = doc.get("components", []) as Array
	var json_wires: Array = doc.get("wires", []) as Array
	_check_i("JSON has 4 saved components", json_comps.size(), 4)
	_check_i("JSON has 4 saved wires", json_wires.size(), 4)
	if not json_comps.is_empty():
		var c0: Dictionary = json_comps[0] as Dictionary
		_check(
			"JSON component has instance_id, component_id, pos_mm, rot_y_deg",
			c0.has("instance_id") and c0.has("component_id") and c0.has("pos_mm") and c0.has("rot_y_deg")
		)
	if not json_wires.is_empty():
		var w0: Dictionary = json_wires[0] as Dictionary
		_check(
			"JSON wire has from_instance_id, from_pin_id, to_instance_id, to_pin_id, color",
			w0.has("from_instance_id")
			and w0.has("from_pin_id")
			and w0.has("to_instance_id")
			and w0.has("to_pin_id")
			and w0.has("color")
		)

	# Also verify default user://projects/<name>.microlab.json path explicitly
	var def_save: Dictionary = ProjectSerializer.save_project(
		DEFAULT_DIR_TEST_NAME,
		inter_a.get_placed_components(),
		wires_a.get_wires()
	)
	var expected_default_path: String = "user://projects/%s.microlab.json" % DEFAULT_DIR_TEST_NAME
	_check(
		"Default save path writes to user://projects/<name>.microlab.json",
		bool(def_save.get("ok", false))
		and String(def_save.get("path", "")) == expected_default_path
		and FileAccess.file_exists(expected_default_path)
	)
	ProjectSerializer.delete_project_file(expected_default_path)

	_free_node(workshop_a)

	# Step B: Open MainMenu -> Open Project modal -> select saved project -> handoff to Workshop B
	var menu_packed: PackedScene = load("res://scenes/main/main_menu.tscn") as PackedScene
	_check("main_menu.tscn loads", menu_packed != null)
	if menu_packed == null:
		return
	var menu: Control = menu_packed.instantiate() as Control
	get_root().add_child(menu)

	var open_btn: Button = menu.find_child("OpenProjectButton", true, false) as Button
	_check(
		"MainMenu OpenProjectButton is enabled and labelled 'Open Project'",
		open_btn != null and not open_btn.disabled and open_btn.text == "Open Project"
	)
	var open_panel: OpenProjectPanel = menu.call("get_open_project_panel") as OpenProjectPanel
	_check("MainMenu owns OpenProjectPanel", open_panel != null and not open_panel.visible)

	open_panel.set_projects_dir(TEMP_PROJECTS_DIR)
	open_btn.pressed.emit()
	_check("Clicking OpenProjectButton opens OpenProjectPanel", open_panel.visible)
	_check_i("OpenProjectPanel lists 1 saved project", open_panel.get_project_count(), 1)
	_check(
		"OpenProjectPanel auto-selects saved project path",
		open_panel.get_selected_project_path() == saved_path
	)

	# Queue project via MainMenu.open_project_path(..., false) so we can deterministically inspect Workshop B
	_check("MainMenu.open_project_path queues scene handoff", bool(menu.call("open_project_path", saved_path, false)))
	_check("OpenProjectPanel closes after selection", not open_panel.visible)
	_check(
		"ProjectSerializer holds pending project path",
		ProjectSerializer.peek_pending_project_path() == saved_path
	)
	_free_node(menu)

	# Step C: Instantiate Workshop B — _ready() consumes pending path and restores entire workbench!
	var workshop_b: Node3D = _instantiate_workshop()
	_check("Pending path consumed on Workshop B startup", ProjectSerializer.peek_pending_project_path().is_empty())

	var inter_b: WorkbenchInteraction = workshop_b.call("get_interaction") as WorkbenchInteraction
	var wires_b: WireManager = workshop_b.call("get_wire_manager") as WireManager
	var graph_b: CircuitGraph = workshop_b.call("get_circuit_graph") as CircuitGraph
	var hud_b: WorkshopHUD = workshop_b.call("get_hud") as WorkshopHUD

	_check(
		"Workshop B shows loaded project toast",
		hud_b.is_toast_visible() and hud_b.get_toast_text().contains("Wiring_Roundtrip_Demo")
	)
	_check_i("Workshop B restored 4 components", inter_b.get_placed_components().size(), 4)
	_check_i("Workshop B restored 4 wires", wires_b.get_wire_count(), 4)
	_check_i("Workshop B rebuilt 3 CircuitGraph nets", graph_b.get_net_count(), 3)
	_check("Workshop B has 0 short-circuit warnings", not graph_b.has_short_circuit())

	var esp_b: ComponentInstance = inter_b.find_placed_component("esp32_s3_devkitc_1")
	var oled_b: ComponentInstance = inter_b.find_placed_component("oled_ssd1306_096_2")
	var sensor_b: ComponentInstance = inter_b.find_placed_component("sensor_ds18b20_3")
	var gap_r_b: ComponentInstance = inter_b.find_placed_component("resistor_10k_5")
	_check(
		"All exact instance_ids preserved across round-trip (including gap ID _5)",
		esp_b != null and oled_b != null and sensor_b != null and gap_r_b != null
	)
	if esp_b != null:
		_check(
			"ESP32 pos_mm preserved in mm",
			esp_b.get_position_mm().distance_to(expected_esp_pos) < 0.05
		)
		_check_f("ESP32 rot_y_deg preserved (90 deg)", esp_b.get_rotation_deg(), 90.0)
	if oled_b != null:
		_check_f("OLED rot_y_deg preserved (180 deg)", oled_b.get_rotation_deg(), 180.0)
	if sensor_b != null:
		_check(
			"Tabletop sensor pos_mm (Y = 750 mm) preserved",
			sensor_b.get_position_mm().distance_to(expected_sensor_pos) < 0.05
		)
		_check_f("Sensor rot_y_deg preserved (270 deg)", sensor_b.get_rotation_deg(), 270.0)

	# Check custom wire color & 3D Bezier endpoints on restored I2C wire
	var restored_i2c: WireInstance = null
	for w: WireInstance in wires_b.get_wires():
		if w.wire_data.pin_a_id == esp_sda and w.wire_data.pin_b_id == oled_sda:
			restored_i2c = w
			break
	_check("Restored I2C wire found", restored_i2c != null)
	if restored_i2c != null and esp_b != null and oled_b != null:
		_check(
			"Restored I2C wire preserved custom hex color (#f07824)",
			restored_i2c.wire_data.color.to_html(false) == custom_orange.to_html(false)
		)
		_check(
			"Restored wire 3D path matches restored component pin colliders",
			restored_i2c.get_path_mm()[0].distance_to(esp_b.get_pin_collider_world_position_mm(esp_sda)) < 0.02
			and restored_i2c.get_path_mm()[restored_i2c.get_path_mm().size() - 1].distance_to(
				oled_b.get_pin_collider_world_position_mm(oled_sda)
			) < 0.02
		)

	# Placing a new component after load must never collide with existing instance_ids
	var new_r: ComponentInstance = inter_b.place_component_at_mm("resistor_10k", 30.0, 140.0, 0)
	_check(
		"Newly placed component after load gets non-colliding instance_id (> _5)",
		new_r != null and new_r.instance_id == "resistor_10k_6"
	)

	_free_node(workshop_b)


func _cleanup_temp_projects() -> void:
	ProjectSerializer.clear_pending_project_path()
	for tmp_stem: String in [DEFAULT_DIR_TEST_NAME, "__wiring_autotest_default_dir"]:
		var def_path: String = "user://projects/%s.microlab.json" % tmp_stem
		if FileAccess.file_exists(def_path):
			ProjectSerializer.delete_project_file(def_path)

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


func _check_f(label: String, got: float, expected: float) -> void:
	_checks += 1
	if not is_equal_approx(got, expected):
		_failures += 1
		printerr("FAIL: %s — got %s, expected %s" % [label, got, expected])
