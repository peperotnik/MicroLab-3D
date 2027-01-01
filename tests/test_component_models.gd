extends SceneTree
## Headless tests for the detailed models of passives, sensors and actuators: they stay inside the size of the part, leave room
## for the plugs of wires, do not glow while idle, share their meshes, and still show every live state.
## Run: godot --headless --path . --script res://tests/test_component_models.gd
## Exit code 0 = all passed, 1 = failure.

const PARTS: Dictionary = {
	"resistor_220": "ResistorBehavior",
	"resistor_10k": "ResistorBehavior",
	"capacitor_ceramic": "CeramicCapacitorBehavior",
	"capacitor_electrolytic": "ElectrolyticCapacitorBehavior",
	"diode_1n4007": "DiodeBehavior",
	"mosfet_n_irlz44n": "MosfetBehavior",
	"relay_5v_spdt": "RelayBehavior",
	"transistor_npn_2n2222": "NpnTransistorBehavior",
	"led_5mm_red": "LedBehavior",
	"led_5mm_rgb": "RgbLedBehavior",
	"button_tactile_6mm": "ButtonBehavior",
	"potentiometer_10k": "PotentiometerBehavior",
	"switch_toggle": "ToggleSwitchBehavior",
	"buzzer_piezo_5v": "BuzzerBehavior",
	"sensor_ds18b20": "TemperatureSensorBehavior",
	"sensor_hcsr04": "DistanceSensorBehavior",
	"joystick_ky023": "JoystickBehavior",
	"sensor_ldr": "LdrBehavior",
	"sensor_pir_hc_sr501": "PirBehavior",
	"rotary_encoder_ky040": "RotaryEncoderBehavior",
	"keypad_4x4": "Keypad4x4Behavior",
	"sensor_dht22": "Dht22Behavior",
	"sensor_mpu6050": "Mpu6050Behavior",
	"motor_dc_3_6v": "DcMotorBehavior",
	"driver_l298n": "L298nDriverBehavior",
	"driver_uln2003": "Uln2003DriverBehavior",
	"stepper_28byj48": "Stepper28byj48Behavior",
	"ws2812b_strip_8": "Ws2812bBehavior",
	"display_7seg_1digit": "SevenSegmentBehavior",
	"led_matrix_8x8": "LedMatrixBehavior",
	"display_7seg_4digit_tm1637": "Tm1637Behavior",
	"ws2812b_ring_12": "Ws2812bBehavior",
	"lcd_16x2_i2c": "Lcd16x2Behavior",
	"tft_spi_160x128": "TftSpiBehavior",
	"servo_sg90": "ServoBehavior",
	"perfboard_50x70": "PerfboardBehavior",
}
## The pins of these parts are below or against the body, so a plug has always sunk into it. Only their
## moving pieces have to stay clear.
const PINS_AT_BODY: Dictionary = {
	"button_tactile_6mm": ["ButtonCapMesh"],
	"switch_toggle": ["SwitchLever"],
	"buzzer_piezo_5v": ["BuzzerRing"],
}
const TOLERANCE_MM: float = 0.05
const BOARD: String = "perfboard_50x70"
## The solder preview is the widest thing drawn on a pad.
const PAD_CLEARANCE_MM: float = SolderVisuals.BLOB_RADIUS_MM * SolderVisuals.PREVIEW_SCALE

var _failures: int = 0
var _checks: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_all()
	return false


func _run_all() -> void:
	var registry := ComponentRegistry.new()
	registry.load_from_directory()
	for part_id: String in PARTS:
		var data: ComponentData = registry.get_component(part_id)
		var part: ComponentInstance = _create(data)
		_check_eq(part_id + ": behavior", (part.get_behavior().get_script() as Script).get_global_name(), PARTS[part_id])
		for state: int in 3:
			_pose(part, state)
			_test_size(part)
			_test_wire_room(part)
		_test_materials(part)
		_test_colliders(part)
		_test_shared(part, data)
		_test_ghost(data)
		part.free()
	_test_prism()
	_test_resistor(registry)
	_test_red_led(registry)
	_test_rgb_led(registry)
	_test_button(registry)
	_test_potentiometer(registry)
	_test_switch(registry)
	_test_buzzer(registry)
	_test_servo(registry)
	_test_perfboard(registry)

	for i: int in 3:
		await process_frame
	_check_eq("No orphan nodes remain", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0)
	if _failures == 0:
		print("=== Component Model Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Component Model Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("  FAIL: %s" % label)


func _check_eq(label: String, actual: Variant, expected: Variant) -> void:
	_check("%s (got %s, expected %s)" % [label, actual, expected], actual == expected)


func _check_f(label: String, actual: float, expected: float, tolerance: float = 0.0001) -> void:
	_check("%s (got %f, expected %f)" % [label, actual, expected], absf(actual - expected) <= tolerance)


func _create(data: ComponentData, as_ghost: bool = false) -> ComponentInstance:
	var part: ComponentInstance = ComponentFactory.create_instance(data, as_ghost)
	get_root().add_child(part)
	return part


## Moves whatever the part can move: state 0 is one end, 1 the middle, 2 the other end.
func _pose(part: ComponentInstance, state: int) -> void:
	part.set_wiper_position(state * 0.5)
	part.set_servo_angle_deg(state * 90.0)
	part.set_joystick_state(state * 0.5, state * 0.5, state == 2)
	if part.get_behavior() is ToggleSwitchBehavior:
		(part.get_behavior() as ToggleSwitchBehavior).set_on(state == 2)


## The meshes that are part of the look, without the selection outline and the pin highlight.
func _get_meshes(part: ComponentInstance) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for node: Node in part.get_node("VisualRoot").find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).is_visible_in_tree():
			meshes.append(node)
	return meshes


func _find_mesh(part: ComponentInstance, node_name: String) -> MeshInstance3D:
	return part.find_child(node_name, true, false) as MeshInstance3D


func _get_override(part: ComponentInstance, node_name: String) -> StandardMaterial3D:
	return _find_mesh(part, node_name).material_override as StandardMaterial3D


## Corners of all triangles of a node, in mm relative to the origin of the part.
func _get_points_mm(node: MeshInstance3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for point: Vector3 in node.mesh.get_faces():
		points.append(Units.to_mm_v3(node.global_transform * point))
	return points


# ---------------------------------------------------------------------------
# All parts
# ---------------------------------------------------------------------------
func _test_size(part: ComponentInstance) -> void:
	var dims: Vector3 = part.component_data.dimensions_mm
	# The markings on the solder side of the perfboard are the only thing below the origin
	var bottom: float = -TOLERANCE_MM if part.is_perfboard() else -0.001
	for node: MeshInstance3D in _get_meshes(part):
		var low := Vector3.INF
		var high := -Vector3.INF
		var reach: float = 0.0
		for point: Vector3 in _get_points_mm(node):
			low = low.min(point)
			high = high.max(point)
			reach = maxf(reach, Vector2(point.x - ServoBehavior.SHAFT_X_MM, point.z).length())
		var tag: String = "%s/%s: %s to %s" % [part.component_data.id, node.name, low, high]
		_check(tag + " fits in Y", low.y >= bottom and high.y <= dims.y + TOLERANCE_MM)
		if node.name == &"ServoHorn":
			# The arm has always swept past the case, above everything else
			_check(tag + " turns in its circle", reach <= ServoBehavior.HORN_ARM_LENGTH_MM + TOLERANCE_MM)
			continue
		_check(tag + " fits in X", maxf(-low.x, high.x) <= dims.x * 0.5 + TOLERANCE_MM)
		_check(tag + " fits in Z", maxf(-low.z, high.z) <= dims.z * 0.5 + TOLERANCE_MM)


## Lines through the space of a wire's plug above each pin must not hit the model. The leads of a resistor
## or an LED are what its plugs are pushed onto.
func _test_wire_room(part: ComponentInstance) -> void:
	const STEPS: int = 4
	const SOLDER_ROOM_MM: float = 1.3
	var id: String = part.component_data.id
	if part.is_perfboard():
		return
	var shapes: Array[Array] = []
	for node: MeshInstance3D in _get_meshes(part):
		if node.name == &"Leads" or (PINS_AT_BODY.has(id) and not String(node.name) in PINS_AT_BODY[id]):
			continue
		shapes.append([node.mesh.generate_triangle_mesh(), node.global_transform.affine_inverse(), node.name])
	for pin: Dictionary in part.component_data.pins:
		var plug: Dictionary = part.get_pin_plug(pin["id"])
		var pose := Transform3D(plug["basis"], plug["mouth_mm"])
		# A socket goes around its pin, and a plug takes in the solder joint of its pad
		var bottom_mm: float = 0.02 if plug["is_socket"] else SOLDER_ROOM_MM
		var hits: Dictionary = {}
		for ix: int in STEPS + 1:
			for iz: int in STEPS + 1:
				var x: float = (float(ix) / STEPS - 0.5) * WireInstance.SLEEVE_SIZE_MM.x
				var z: float = (float(iz) / STEPS - 0.5) * WireInstance.SLEEVE_SIZE_MM.z
				if plug["is_socket"] and ix == STEPS / 2 and iz == STEPS / 2:
					continue
				var from: Vector3 = Units.mm_vec(pose * Vector3(x, WireInstance.SLEEVE_SIZE_MM.y, z))
				var to: Vector3 = Units.mm_vec(pose * Vector3(x, bottom_mm, z))
				for shape: Array in shapes:
					var inverse: Transform3D = shape[1]
					if not (shape[0] as TriangleMesh).intersect_segment(inverse * from, inverse * to).is_empty():
						hits[shape[2]] = true
		_check("%s: room for a plug on %s (%s)" % [id, pin["id"], hits.keys()], hits.is_empty())


func _test_materials(part: ComponentInstance) -> void:
	var found: Array[Array] = []
	for node: MeshInstance3D in _get_meshes(part):
		for surface: int in node.mesh.get_surface_count():
			found.append(["%s/%d" % [node.name, surface], node.get_active_material(surface)])
	for node: MultiMeshInstance3D in part.find_children("*", "MultiMeshInstance3D", true, false):
		for surface: int in node.multimesh.mesh.get_surface_count():
			found.append(["%s/%d" % [node.name, surface], node.multimesh.mesh.surface_get_material(surface)])
	for entry: Array in found:
		var tag: String = "%s/%s" % [part.component_data.id, entry[0]]
		var material := entry[1] as StandardMaterial3D
		_check(tag + " has a standard material", material != null)
		if material != null:
			_check(tag + " does not glow", not material.emission_enabled)
			_check(tag + " has no asynchronous texture", not material.albedo_texture is NoiseTexture2D)
			_check(tag + " is too rough for glare", material.metallic < 0.2 or material.roughness >= 0.5)


## The look adds no colliders, and the pins are where the JSON has them.
func _test_colliders(part: ComponentInstance) -> void:
	var id: String = part.component_data.id
	_check("%s: the look has no colliders" % id,
		part.get_node("VisualRoot").find_children("*", "CollisionObject3D", true, false).is_empty())
	_check_eq(id + ": the body is on Layer 2", (part.get_node("CollisionBody") as StaticBody3D).collision_layer, 2)
	if part.is_perfboard():
		_check("%s has no pin colliders" % id, part.get_pin_colliders().is_empty())
		return
	for pin: Dictionary in part.component_data.pins:
		var collider: StaticBody3D = part.get_pin_collider(pin["id"])
		_check_eq("%s: %s is on Layer 3" % [id, pin["id"]], collider.collision_layer, 4)
		_check("%s: %s is at its anchor" % [id, pin["id"]], Units.to_mm_v3(collider.position).is_equal_approx(
			ComponentFactory.get_pin_local_anchor_mm(pin["pos_mm"], part.component_data.dimensions_mm)))


func _test_shared(part: ComponentInstance, data: ComponentData) -> void:
	var other: ComponentInstance = _create(data)
	var mine: Array[MeshInstance3D] = _get_meshes(part)
	var theirs: Array[MeshInstance3D] = _get_meshes(other)
	_check_eq(data.id + ": a copy has the same nodes", theirs.size(), mine.size())
	for i: int in mini(mine.size(), theirs.size()):
		if mine[i].mesh is ArrayMesh:
			_check("%s shares its %s" % [data.id, mine[i].name], mine[i].mesh == theirs[i].mesh)
		if mine[i].material_override != null:
			_check("%s: %s has its own material" % [data.id, mine[i].name],
				mine[i].material_override != theirs[i].material_override)
	other.free()


## Every mesh of the placement preview is translucent, and the real part keeps its own materials.
func _test_ghost(data: ComponentData) -> void:
	var ghost: ComponentInstance = _create(data, true)
	for node: MeshInstance3D in _get_meshes(ghost):
		var material := node.material_override as StandardMaterial3D
		_check(
			"%s: ghost of %s" % [data.id, node.name],
			material != null and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
		)
	ghost.free()


## The sides of a prism face outward for either direction of its outline, and its ends are closed.
func _test_prism() -> void:
	for is_reversed: bool in [false, true]:
		var outline: PackedVector2Array = PartMesh.ribbed(5.0, 4.5, 12)
		if is_reversed:
			outline.reverse()
		var piece := PartMesh.new()
		piece.prism(PartMaterials.steel(), outline, 3.0, Vector3.ZERO)
		var arrays: Array = piece.commit().surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var is_outward: bool = true
		var volume: float = 0.0
		for i: int in points.size():
			if absf(normals[i].y) < 0.5:
				is_outward = is_outward and normals[i].dot(Vector3(points[i].x, 0.0, points[i].z)) > 0.0
		for i: int in range(0, points.size(), 3):
			volume -= points[i].dot(points[i + 1].cross(points[i + 2])) / 6.0
		var area: float = 0.0
		for i: int in outline.size():
			area += outline[i].cross(outline[(i + 1) % outline.size()]) * 0.5
		_check("Prism sides face outward", is_outward)
		_check_f("The prism is closed", volume, Units.mm(1.0) ** 3 * absf(area) * 3.0, 0.0001)


# ---------------------------------------------------------------------------
# Live states
# ---------------------------------------------------------------------------
func _test_resistor(registry: ComponentRegistry) -> void:
	var black: Color = ResistorBehavior.DIGIT_COLORS[0]
	var brown: Color = ResistorBehavior.DIGIT_COLORS[1]
	var gold: Color = ResistorBehavior.GOLD_COLOR
	for id: String in ["resistor_220", "resistor_10k"]:
		var part: ComponentInstance = _create(registry.get_component(id))
		var resistor := part.get_behavior() as ResistorBehavior
		for decade: int in 7:
			for digits: float in [1.0, 2.2, 4.7, 9.1]:
				var ohm: float = digits * pow(10.0, decade)
				resistor.set_resistance_ohm(ohm)
				var expected: Array[Color] = ResistorBehavior.get_band_colors(ohm)
				for i: int in 4:
					_check_eq("%s: band %d at %s" % [id, i, ohm],
						_get_override(part, "ResistorBand_%d" % i).albedo_color, expected[i])
		resistor.set_resistance_ohm(1.0)
		_check_eq(id + " at 1 ohm", resistor.get_shown_band_colors(), [brown, black, gold, gold] as Array[Color])
		resistor.set_resistance_ohm(10000000.0)
		_check_eq(id + " at 10 megohm", resistor.get_shown_band_colors(),
			[brown, black, ResistorBehavior.DIGIT_COLORS[6], gold] as Array[Color])

		# Every band is wrapped around the body and lies just outside of it
		var last_end: float = -INF
		for i: int in 4:
			var low: float = INF
			var high: float = -INF
			var gap: float = INF
			for point: Vector3 in _get_points_mm(_find_mesh(part, "ResistorBand_%d" % i)):
				low = minf(low, point.x)
				high = maxf(high, point.x)
				var radius: float = Vector2(point.y - ResistorBehavior.AXIS_HEIGHT_MM, point.z).length()
				gap = minf(gap, radius - ResistorBehavior.get_body_radius_mm(point.x))
			_check("%s: band %d is above the body (%f)" % [id, i, gap], gap > 0.02)
			_check("%s: band %d has a gap to the last one" % [id, i], low > last_end + 0.3)
			last_end = high
		_check(id + " has a waist",
			ResistorBehavior.get_body_radius_mm(0.0) < ResistorBehavior.get_body_radius_mm(2.6) - 0.2)
		part.free()
	_check("The two values have different bodies",
		registry.get_component("resistor_220").blockout_color != registry.get_component("resistor_10k").blockout_color)


func _test_red_led(registry: ComponentRegistry) -> void:
	var part: ComponentInstance = _create(registry.get_component("led_5mm_red"))
	var lens: StandardMaterial3D = part.get_led_bulb_material()
	_check("The lens is a node with that material", _get_override(part, "LEDBulbMesh") == lens)
	_check("The lens is clear", lens.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and lens.albedo_color.a < 0.8)
	_check("The lead frame is inside", _find_mesh(part, "LeadFrame") != null)
	var idle: Color = lens.albedo_color
	part.set_led_state(true)
	_check("Lit", lens.emission_enabled and part.get_led_light().visible)
	_check_eq("Its color", lens.emission, part.component_data.get_sim_color("color", Color.BLACK))
	_check_f("Its glow", lens.emission_energy_multiplier, LightBehavior.EMISSION_ENERGY)
	_check("The lit lens hides the inside", lens.albedo_color.a > 0.9)
	(part.get_behavior() as LedBehavior).set_state(true, false, null, 0.25)
	_check_f("Dimmed glow", lens.emission_energy_multiplier, LightBehavior.EMISSION_ENERGY * 0.25)
	_check_f("Dimmed light", part.get_led_light().light_energy, LightBehavior.LIGHT_ENERGY * 0.25)
	part.set_led_state(true, true)
	_check_f("Overload", lens.emission_energy_multiplier, LightBehavior.OVERCURRENT_EMISSION_ENERGY)
	part.reset_simulation_visuals()
	_check("Dark again", not lens.emission_enabled and not part.get_led_light().visible)
	_check_eq("Clear again", lens.albedo_color, idle)
	# The rim is wider than the barrel, except on its flat side
	var widest := Vector2(INF, -INF)
	for point: Vector3 in _get_points_mm(_find_mesh(part, "LEDBulbMesh")):
		widest = Vector2(minf(widest.x, point.x), maxf(widest.y, point.x))
	_check_f("Rim at the anode", widest.x, -2.9, 0.01)
	_check_f("Flat rim at the cathode", widest.y, LightBehavior.FLAT_X_MM, 0.01)
	part.free()


func _test_rgb_led(registry: ComponentRegistry) -> void:
	var part: ComponentInstance = _create(registry.get_component("led_5mm_rgb"))
	var lens: StandardMaterial3D = part.get_led_bulb_material()
	_check_eq("Frosted while dark", lens.albedo_color, RgbLedBehavior.OFF_COLOR)
	for red: float in [0.0, 0.5, 1.0]:
		for green: float in [0.0, 1.0]:
			for blue: float in [0.0, 0.25, 1.0]:
				var levels := Vector3(red, green, blue)
				part.set_rgb_led_state(levels)
				var peak: float = maxf(red, maxf(green, blue))
				var tag: String = "RGB %s: " % levels
				_check_eq(tag + "lit", lens.emission_enabled, peak > 0.0)
				_check_eq(tag + "light", part.get_led_light().visible, peak > 0.0)
				if peak > 0.0:
					_check(tag + "mix", lens.emission.is_equal_approx(Color(red / peak, green / peak, blue / peak)))
					_check_f(tag + "glow", lens.emission_energy_multiplier, LightBehavior.EMISSION_ENERGY * peak)
	part.reset_simulation_visuals()
	_check("Dark again", not lens.emission_enabled and lens.albedo_color == RgbLedBehavior.OFF_COLOR)
	part.free()


func _test_button(registry: ComponentRegistry) -> void:
	var part: ComponentInstance = _create(registry.get_component("button_tactile_6mm"))
	var cap: MeshInstance3D = part.get_button_cap_mesh()
	var cover_mm: float = ButtonBehavior.BODY_HEIGHT_MM + ButtonBehavior.COVER_HEIGHT_MM
	var rest: float = Units.to_mm((cap.global_transform * cap.get_aabb()).end.y)
	_check_f("The plunger reaches the full height", rest, 5.0, 0.001)
	part.set_button_pressed(true)
	var box: AABB = cap.global_transform * cap.get_aabb()
	_check_f("Pressed", Units.to_mm(box.end.y), rest - ButtonBehavior.PRESS_TRAVEL_MM, 0.001)
	_check("It still stands above the cover", Units.to_mm(box.end.y) > cover_mm + 0.5)
	_check("Its foot stays inside the body", Units.to_mm(box.position.y) > 0.5 and Units.to_mm(box.position.y) < 3.0)
	part.reset_simulation_visuals()
	_check_f("Released", Units.to_mm((cap.global_transform * cap.get_aabb()).end.y), rest, 0.001)
	_check("No glow at rest", not (cap.material_override as StandardMaterial3D).emission_enabled)
	part.free()


func _test_potentiometer(registry: ComponentRegistry) -> void:
	var part: ComponentInstance = _create(registry.get_component("potentiometer_10k"))
	var pointer: MeshInstance3D = _find_mesh(part, "PotKnobPointer")
	for percent: int in range(0, 101, 10):
		part.set_wiper_position(percent / 100.0)
		var box: AABB = pointer.get_aabb()
		var end: Vector3 = pointer.global_transform * Vector3(0.0, 0.0, box.position.z)
		var angle_deg: float = rad_to_deg(atan2(end.x, -end.z))
		_check_f("Pointer at %d %%" % percent, angle_deg, -135.0 + percent * 2.7, 0.01)
		_check("The knob stays level", part.get_pot_knob_mesh().global_basis.y.normalized().is_equal_approx(Vector3.UP))
	part.free()


func _test_switch(registry: ComponentRegistry) -> void:
	var part: ComponentInstance = _create(registry.get_component("switch_toggle"))
	var switch := part.get_behavior() as ToggleSwitchBehavior
	for on: bool in [false, true]:
		switch.set_on(on)
		var tag: String = "Switch %s: " % ("ON" if on else "OFF")
		_check_f(tag + "tilt", switch.lever.rotation_degrees.z, -12.0 if on else 12.0, 0.001)
		var mouth: float = ToggleSwitchBehavior.PIVOT_MM + 0.8
		var widest: float = 0.0
		var top := -Vector3.INF
		for point: Vector3 in _get_points_mm(switch.lever as MeshInstance3D):
			if point.y <= mouth:
				widest = maxf(widest, Vector2(point.x, point.z).length())
			if point.y > top.y:
				top = point
		_check(tag + "the ball fills the bushing without touching it (%f)" % widest,
			widest <= ToggleSwitchBehavior.BALL_RADIUS_MM + 0.001 and widest > ToggleSwitchBehavior.BALL_RADIUS_MM - 0.05)
		_check(tag + "the lever leans to its side", top.x > 1.5 if on else top.x < -1.5)
	part.free()


func _test_buzzer(registry: ComponentRegistry) -> void:
	var part: ComponentInstance = _create(registry.get_component("buzzer_piezo_5v"))
	var ring: StandardMaterial3D = _get_override(part, "BuzzerRing")
	var buzzer := part.get_behavior() as BuzzerBehavior
	_check_eq("Idle ring", ring.albedo_color, BuzzerBehavior.RING_IDLE_COLOR)
	buzzer.set_active(true)
	_check("The ring lights up", ring.emission_enabled and ring.emission == BuzzerBehavior.RING_ACTIVE_COLOR)
	_check_f("Its glow", ring.emission_energy_multiplier, BuzzerBehavior.RING_EMISSION_ENERGY)
	buzzer.set_active(false)
	_check("And goes out", not ring.emission_enabled and ring.albedo_color == BuzzerBehavior.RING_IDLE_COLOR)
	var port: AABB = _find_mesh(part, "BuzzerSoundHole").get_aabb()
	_check("The port is deep", Units.to_mm(port.size.y) > 0.8)
	part.free()


func _test_servo(registry: ComponentRegistry) -> void:
	var part: ComponentInstance = _create(registry.get_component("servo_sg90"))
	var horn: MeshInstance3D = _find_mesh(part, "ServoHorn")
	for angle: float in range(0, 181, 15):
		part.set_servo_angle_deg(angle)
		var far := Vector2.ZERO
		var low: float = INF
		for point: Vector3 in _get_points_mm(horn):
			low = minf(low, point.y)
			var from_shaft := Vector2(point.x - ServoBehavior.SHAFT_X_MM, point.z)
			if from_shaft.length() > far.length():
				far = from_shaft
		_check("%d degrees: above the gearbox (%f)" % [angle, low],
			low > ServoBehavior.BODY_HEIGHT_MM + ServoBehavior.BOSS_HEIGHT_MM)
		_check_f("%d degrees: where the arm points" % angle, rad_to_deg(absf(
			far.angle_to(Vector2.from_angle(-deg_to_rad(angle))))), 0.0, 4.0)
	part.reset_simulation_visuals()
	_check_eq("Stop brings it back to 90", part.get_servo_angle_deg(), 90.0)
	_check_eq("With the horn", part.get_servo_horn_pivot().rotation, Vector3.ZERO)
	var shell := _find_mesh(part, "ServoCase").get_active_material(0) as StandardMaterial3D
	_check("The case is clear", shell.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA)
	part.free()


# ---------------------------------------------------------------------------
# Perfboard
# ---------------------------------------------------------------------------
func _test_perfboard(registry: ComponentRegistry) -> void:
	var data: ComponentData = registry.get_component(BOARD)
	var board: ComponentInstance = _create(data)
	var grids: Array[Node] = board.find_children("*", "MultiMeshInstance3D", true, false)
	_check_eq("One MultiMesh per face", grids.size(), 2)
	_check("Both draw all pads with one mesh", grids.all(func(node: MultiMeshInstance3D) -> bool:
		return node.multimesh.instance_count == 192 and node.multimesh.mesh == (grids[0] as MultiMeshInstance3D).multimesh.mesh))
	_check("The board stays light", board.find_children("*", "", true, false).size() < 20)

	# The printing lies on the two faces, below the pads, and keeps away from all of them
	var on_face: Array[int] = [0, 0]
	var nearest: float = INF
	var is_flat: bool = true
	var first: Vector2 = data.get_perfboard_first_pad_mm()
	for point: Vector3 in _get_points_mm(_find_mesh(board, "Silkscreen")):
		var is_top: bool = point.y > 0.8
		on_face[0 if is_top else 1] += 1
		var rise: float = point.y - data.dimensions_mm.y if is_top else -point.y
		is_flat = is_flat and absf(rise - PartMesh.MARK_OFFSET_MM) < 0.001
		var cell: Vector2 = ((Vector2(point.x, point.z) - first) / 2.54).round().clamp(Vector2.ZERO, Vector2(11.0, 15.0))
		nearest = minf(nearest, (first + cell * 2.54).distance_to(Vector2(point.x, point.z)))
	_check("Printed on both faces %s" % [on_face], on_face[0] > 1000 and on_face[1] > 1000)
	_check("Flat on the face, below the pads", is_flat and PartMesh.MARK_OFFSET_MM < PinGridBehavior.FACE_OFFSET_MM)
	_check("Clear of pads, solder and preview (%.2f mm)" % nearest, nearest > PAD_CLEARANCE_MM)

	# Without a display, a MultiMesh does not keep the transforms of its instances
	var has_display: bool = DisplayServer.get_name() != "headless"
	for flipped: bool in [false, true]:
		board.set_board_flipped(flipped, true)
		var tag: String = "Solder side" if flipped else "Top"
		var up_name: String = "PadRingsBottom" if flipped else "PadRingsTop"
		var rings := board.find_child(up_name, true, false) as MultiMeshInstance3D
		var face_up: Vector3 = Vector3.UP if not flipped else Vector3.DOWN
		_check(tag + ": its face is up", (rings.global_basis * face_up).normalized().is_equal_approx(Vector3.UP))
		var is_picked: bool = true
		var is_drawn_there: bool = true
		for i: int in data.pins.size():
			var id: String = data.pins[i]["id"]
			var pad: Vector3 = Units.mm_vec(board.get_pin_world_position_mm(id))
			for lean: Vector3 in [Vector3.ZERO, Vector3(0.6, 0.0, 0.3), Vector3(-0.4, 0.0, -0.7)]:
				var from: Vector3 = pad + (Vector3.UP + lean) * Units.mm(120.0)
				var pick: Dictionary = board.pick_perfboard_pad(from, from.direction_to(pad))
				is_picked = is_picked and bool(pick["hit"]) and pick["pin_id"] == id
			if has_display:
				var ring: Transform3D = rings.global_transform * rings.multimesh.get_instance_transform(i)
				is_drawn_there = is_drawn_there and Units.to_mm(ring.origin.distance_to(pad)) < 0.06 and ring.basis.y.y > 0.99
		_check(tag + ": every pad is picked from three sides", is_picked)
		if has_display:
			_check(tag + ": every ring is on its pad and faces up", is_drawn_there)

	# Solder on the flipped board
	board.get_solder().solder_pad("C3")
	board.get_solder().add_bridge("C3", "C4")
	(board.get_behavior() as PerfboardBehavior).refresh_solder()
	var middle: Vector3 = Units.mm_vec((board.get_pin_world_position_mm("C3") + board.get_pin_world_position_mm("C4")) * 0.5)
	var bridge: Dictionary = board.pick_solder_bridge(middle + Vector3.UP * Units.mm(50.0), Vector3.DOWN)
	_check("The bridge is picked on the solder side", bridge["hit"] and Array(bridge["pads"]) == ["C3", "C4"])
	_check("Solder has no colliders", board.find_children("*", "CollisionObject3D", true, false).size() == 1)
	board.free()
