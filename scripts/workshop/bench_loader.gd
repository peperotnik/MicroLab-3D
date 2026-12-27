class_name BenchLoader
extends RefCounted
## Puts the circuit of a project file on a workbench, and into its enclosure. The workshop and the scene behind the main menu
## (MenuShowcase) both do it this way, so a project looks the same in both. All positions are in mm.


## Places the parts and wires of `pdata`, the "data" of ProjectSerializer.load_project_file(), on an empty bench. Returns
## { "component_count", "wire_count" }: how many of them are there now.
static func place_circuit(pdata: Dictionary, interaction: WorkbenchInteraction, wires: WireManager) -> Dictionary:
	var comp_entries: Array = pdata.get("components", [])
	var placed_by_id: Dictionary = {}
	for entry: Dictionary in comp_entries:
		var inst_id: String = String(entry.get("instance_id", "")).strip_edges()
		var comp_id: String = String(entry.get("component_id", "")).strip_edges()
		var pos_mm: Vector3 = ProjectSerializer.parse_pos_mm(entry.get("pos_mm"))["pos_mm"]
		var rot_deg: float = float(entry.get("rot_y_deg", 0.0))
		var rot_step: int = posmod(int(round(rot_deg / 90.0)), 4)
		var placed: ComponentInstance = interaction.place_component_with_id_mm(comp_id, inst_id, pos_mm.x, pos_mm.z, rot_step)
		if placed == null:
			continue
		if not is_equal_approx(placed.get_rotation_deg(), fposmod(rot_deg, 360.0)):
			placed.set_rotation_deg(rot_deg)
			placed.set_position_mm(WorkbenchBuilder.clamp_to_workbench_mm(pos_mm.x, pos_mm.z, placed.get_footprint_mm()))
		placed.get_behavior().read_entry(entry)
		placed_by_id[inst_id] = placed
	# A part can come before its board in the file
	for entry: Dictionary in comp_entries:
		var part: ComponentInstance = placed_by_id.get(String(entry.get("instance_id", "")).strip_edges())
		if part == null:
			continue
		var mount: Variant = entry.get("mount")
		if mount != null:
			part.mount_on(placed_by_id[mount["host_id"]], mount["holes"])
		# Like the rest of the enclosure this never rejects a file: a part with a bad entry stays on the bench
		var panel: Dictionary = PanelMount.from_variant(entry.get("panel_mount"))
		if panel["enabled"]:
			part.set_panel_mount(panel["face"], panel["u_mm"], panel["v_mm"], panel["rot_deg"])

	var wire_count: int = 0
	for entry: Dictionary in pdata.get("wires", []):
		var comp_a: ComponentInstance = placed_by_id.get(String(entry.get("from_instance_id", "")).strip_edges())
		var comp_b: ComponentInstance = placed_by_id.get(String(entry.get("to_instance_id", "")).strip_edges())
		if comp_a == null or comp_b == null:
			continue
		var custom_color: Variant = null
		if entry.has("color"):
			var parsed: Dictionary = ProjectSerializer.parse_wire_color(entry["color"])
			if parsed["ok"]:
				custom_color = parsed["color"]
		var wire: WireInstance = wires.add_wire(
			comp_a, String(entry.get("from_pin_id", "")).strip_edges(), comp_b, String(entry.get("to_pin_id", "")).strip_edges(),
			custom_color
		)
		if wire != null:
			wire_count += 1
			if entry.has("bends_mm"):
				wire.set_bends_mm(ProjectSerializer.parse_wire_bends(entry["bends_mm"])["bends_mm"])
	return { "component_count": placed_by_id.size(), "wire_count": wire_count }


## How much higher the parts of a circuit are drawn while it stands in its enclosure: the perfboard with everything on it on the
## standoffs, and the parts beside it on the inner floor. For WorkbenchInteraction.set_seat_lifts_mm(). null, or a layout without
## a box, leaves all of them on the bench.
static func get_seat_lifts_mm(layout: EnclosureLayout, interaction: WorkbenchInteraction) -> Dictionary:
	var lifts_mm: Dictionary = {}
	if layout == null or not layout.eligible:
		return lifts_mm
	# The box stands where the board rests. A part beside it may rest on the other surface, 3 mm off
	var bench_mm: float = interaction.find_placed_component(layout.board_id).get_position_mm().y
	lifts_mm[layout.board_id] = layout.get_board_y_mm()
	for part: Dictionary in layout.parts:
		var id: String = part["instance_id"]
		var lift_mm: float = layout.get_board_y_mm()
		if not part["on_board"]:
			var rest_mm: float = interaction.find_placed_component(id).get_position_mm().y
			lift_mm = snappedf(bench_mm + layout.get_floor_y_mm() - rest_mm, 0.001)
		lifts_mm[id] = lift_mm
	return lifts_mm


## Where the parts are drawn that are fixed to the lid or a wall of the box. For WorkbenchInteraction.set_panel_poses().
static func get_panel_poses(layout: EnclosureLayout, enclosure: EnclosurePreview) -> Dictionary:
	var poses: Dictionary = {}
	if layout != null:
		for part: Dictionary in layout.panel_parts:
			poses[part["instance_id"]] = enclosure.get_panel_pose(part)
	return poses
