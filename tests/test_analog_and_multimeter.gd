extends SceneTree
## Analog parts & multimeter: end-to-end verification suite.
## Component library, potentiometer divider, RGB LED, multimeter, piezo buzzer, OLED SSD1306
## and the save / load round trip (including wiper_position).
## Run: godot --headless --path . --script res://tests/test_analog_and_multimeter.gd
## Exit code 0 = all passed, 1 = failure.

const TEST_DIR: String = "user://test_analog_and_multimeter"
const TOP_BAR_LIMIT_PX: float = 1600.0
const LAYOUT_FRAMES: int = 3
const I2C_ON: String = "SDA/SCL: CONNECTED"
const I2C_OFF: String = "I2C: IDLE"
const COMPONENT_IDS: Array[String] = [
	"arduino_nano", "arduino_uno", "battery_9v", "battery_aa_1v5",
	"breadboard_830", "button_tactile_6mm", "buzzer_piezo_5v", "capacitor_ceramic", "capacitor_electrolytic",
	"diode_1n4007", "esp32_c3_supermini", "esp32_s3_devkitc",
	"esp32_wroom_32", "led_5mm_red", "led_5mm_rgb", "oled_ssd1306_096",
	"potentiometer_10k", "power_supply_5v", "power_supply_bench", "mosfet_n_irlz44n", "relay_5v_spdt", "transistor_npn_2n2222", "resistor_10k", "resistor_220",
	"joystick_ky023", "sensor_ds18b20", "sensor_hcsr04", "sensor_ldr", "sensor_pir_hc_sr501", "servo_sg90", "stm32_bluepill", "switch_toggle",
	"motor_dc_3_6v", "ws2812b_strip_8", "display_7seg_1digit",
	"led_matrix_8x8", "display_7seg_4digit_tm1637", "ws2812b_ring_12", "lcd_16x2_i2c", "tft_spi_160x128",
	"rotary_encoder_ky040", "keypad_4x4", "sensor_dht22", "sensor_mpu6050", "driver_l298n", "driver_uln2003", "stepper_28byj48",
]

var _failures: int = 0
var _checks: int = 0
var _frame: int = 0
var _layout_viewport: SubViewport
var _layout_hud: WorkshopHUD


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 1:
		_test_component_library()
		_test_potentiometer()
		_test_rgb_led()
		_test_multimeter_voltage()
		_test_multimeter_resistance()
		_test_multimeter_continuity()
		_test_buzzer()
		_test_oled()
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
		print("=== Analog Parts & Multimeter Tests: ALL %d CHECKS PASSED ===" % _checks)
	else:
		printerr("=== Analog Parts & Multimeter Tests: %d / %d CHECKS FAILED ===" % [_failures, _checks])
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
	var sim: CircuitSimulator
	var meter: Multimeter
	var count: int = 0

	## Places parts on a 6-column grid so they never stack or leave the bench.
	func add(component_id: String) -> ComponentInstance:
		var x_mm: float = -250.0 + 90.0 * float(count % 6)
		var z_mm: float = -150.0 + 70.0 * float(count / 6)
		count += 1
		return inter.place_component_at_mm(component_id, x_mm, z_mm, 0)

	func wire(a: ComponentInstance, pin_a: String, b: ComponentInstance, pin_b: String) -> WireInstance:
		return wm.add_wire(a, pin_a, b, pin_b)

	func run(on: bool = true) -> void:
		root.call("set_simulation_running", on)

	func press(button: ComponentInstance) -> void:
		inter.interactive_component_clicked.emit(button)

	func volts(comp: ComponentInstance, pin_id: String) -> float:
		return float(sim.get_pin_state(comp.instance_id, pin_id).get("voltage_v", -1.0))

	func label(comp: ComponentInstance, pin_id: String) -> String:
		return sim.get_pin_state_label(comp.instance_id, pin_id)

	func hover_readout(comp: ComponentInstance, pin_id: String) -> String:
		var p: Vector3 = comp.get_pin_collider_world_position_mm(pin_id)
		inter.update_pin_hover_from_ray(Units.mm_v3(p.x, p.y + 80.0, p.z), Vector3.DOWN)
		return hud.get_pin_hover_readout_text()

	func probe(red: ComponentInstance, red_pin: String, black: ComponentInstance, black_pin: String) -> String:
		inter.set_multimeter_active(true)
		meter.clear_probes()
		meter.place_probe(red, red_pin)
		meter.place_probe(black, black_pin)
		return meter.get_reading_text()

	func close() -> void:
		root.get_parent().remove_child(root)
		root.free()


func _open_bench() -> Bench:
	var b := Bench.new()
	b.root = (load("res://scenes/workshop/workshop.tscn") as PackedScene).instantiate() as Node3D
	get_root().add_child(b.root)
	b.inter = b.root.call("get_interaction")
	b.wm = b.root.call("get_wire_manager")
	b.hud = b.root.call("get_hud")
	b.sim = b.root.call("get_simulator")
	b.meter = b.root.call("get_multimeter")
	return b


# ---------------------------------------------------------------------------
# 1. Component library
# ---------------------------------------------------------------------------
func _test_component_library() -> void:
	var reg := ComponentRegistry.new()
	# The parts below plus perfboard_50x70, which tests/test_perfboard_soldering.gd covers
	_check("Registry loads 36 components", reg.load_from_directory() == COMPONENT_IDS.size() + 1)
	_check("Registry has zero errors: %s" % str(reg.get_errors()), reg.get_errors().is_empty())

	for id: String in COMPONENT_IDS:
		var data: ComponentData = reg.get_component(id)
		_check("%s is registered" % id, data != null)
		if data == null:
			continue
		var comp: ComponentInstance = ComponentFactory.create_instance(data)
		get_root().add_child(comp)
		_check("%s has a body collider on Layer 2" % id,
			(comp.get_node("CollisionBody") as StaticBody3D).collision_layer == ComponentFactory.COMPONENT_COLLISION_MASK)
		if data.has_pin_grid():
			# Breadboard holes are picked mathematically and must never create physics bodies
			_check("%s has no pin colliders" % id,
				not data.pins.is_empty() and comp.get_pin_colliders().is_empty())
			_check("%s uses its .glb model" % id, comp.uses_glb_model)
			comp.free()
			continue
		_check("%s has one collider per pin" % id,
			not data.pins.is_empty() and comp.get_pin_colliders().size() == data.pins.size())
		var bad: PackedStringArray = []
		for pin: Dictionary in data.pins:
			var body: StaticBody3D = comp.get_pin_collider(String(pin["id"]))
			if (body == null or body.collision_layer != ComponentFactory.PIN_COLLISION_MASK
					or not body.get_collision_layer_value(ComponentFactory.PIN_COLLISION_LAYER)
					or body.find_children("*", "CollisionShape3D", true, false).is_empty()):
				bad.append(String(pin["id"]))
		_check("%s pin colliders are all on Layer 3 (bad: %s)" % [id, ", ".join(bad)], bad.is_empty())
		if not data.model_path.is_empty() and ResourceLoader.exists(data.model_path):
			_check("%s uses its .glb model" % id, comp.uses_glb_model)
		comp.free()


# ---------------------------------------------------------------------------
# 2. Potentiometer voltage divider
# ---------------------------------------------------------------------------
func _test_potentiometer() -> void:
	var b: Bench = _open_bench()
	var psu: ComponentInstance = b.add("power_supply_5v")
	var pot: ComponentInstance = b.add("potentiometer_10k")
	var dimmer: ComponentInstance = b.add("potentiometer_10k")
	var r220: ComponentInstance = b.add("resistor_220")
	var led: ComponentInstance = b.add("led_5mm_red")
	# `pot` is an unloaded divider, `dimmer` drives the LED
	for p: ComponentInstance in [pot, dimmer]:
		b.wire(psu, "5V", p, "PIN_1")
		b.wire(p, "PIN_3", psu, "GND")
	b.wire(dimmer, "WIPER", r220, "LEAD_A")
	b.wire(r220, "LEAD_B", led, "A")
	b.wire(led, "K", psu, "GND")
	b.inter.select_component(pot)
	b.run()

	var panel: InspectorPanel = b.hud.get_inspector_panel()
	var slider: HSlider = panel.get_wiper_slider()
	_check("Inspector shows a live wiper slider while simulating",
		panel.is_wiper_control_visible() and slider.editable)
	_check("Other Inspector controls stay locked",
		not panel.get_pos_x_spinbox().editable and panel.get_delete_button().disabled)

	b.hover_readout(pot, "WIPER")
	var readouts: Dictionary = { 0: "5.0V", 50: "2.50V", 100: "GND (0V)" }
	var brightness: Array[float] = []
	var energy: Array[float] = []
	for percent: int in readouts:
		var pos: float = float(percent) / 100.0
		slider.value = percent
		_check_f("Slider sets the wiper to %d%%" % percent, pot.get_wiper_position(), pos)
		_check_f("Divider voltage at %d%%" % percent, b.volts(pot, "WIPER"), 5.0 * (1.0 - pos), 0.001)
		_check("Pin label at %d%%" % percent, b.label(pot, "WIPER") == readouts[percent])
		_check("Hovered pin readout is live at %d%%" % percent,
			b.hud.get_pin_hover_readout_text().ends_with(" · %s" % readouts[percent]))

		b.inter.set_wiper_position(dimmer, pos)
		var st: Dictionary = b.sim.get_led_state(led.instance_id)
		# Thevenin source seen by the LED: 5(1-p) volts behind 10k * p(1-p), plus 220 ohm
		var source_v: float = 5.0 * (1.0 - pos)
		var source_ohm: float = 10000.0 * pos * (1.0 - pos) + 220.0
		var current_a: float = maxf(source_v - 2.0, 0.0) / source_ohm
		_check_f("LED current (mA) at %d%%" % percent, float(st["current_a"]) * 1000.0, current_a * 1000.0, 0.01)
		_check_f("LED brightness follows current at %d%%" % percent,
			float(st["brightness"]), minf(sqrt(current_a / 0.013), 1.0), 0.001)
		brightness.append(float(st["brightness"]))
		energy.append(led.get_led_light().light_energy if led.get_led_light().visible else 0.0)
	_check("LED dims from 0% to 50% and is dark at 100%",
		brightness[0] > brightness[1] and brightness[1] > brightness[2] and brightness[2] == 0.0
		and not led.is_led_lit())
	_check("LED light energy follows", energy[0] > energy[1] and energy[1] > energy[2])
	_check("No short at the end stops", not b.sim.has_short_circuit())
	b.run(false)
	_check_f("Stop keeps the wiper position", pot.get_wiper_position(), 1.0)
	b.close()


# ---------------------------------------------------------------------------
# 3. RGB LED
# ---------------------------------------------------------------------------
func _test_rgb_led() -> void:
	var b: Bench = _open_bench()
	var psu: ComponentInstance = b.add("power_supply_5v")
	var rgb: ComponentInstance = b.add("led_5mm_rgb")
	var buttons: Array[ComponentInstance] = []
	for channel: String in ["R", "G", "B"]:
		var btn: ComponentInstance = b.add("button_tactile_6mm")
		var res: ComponentInstance = b.add("resistor_220")
		b.wire(psu, "5V", btn, "1A")
		b.wire(btn, "2A", res, "LEAD_A")
		b.wire(res, "LEAD_B", rgb, channel)
		buttons.append(btn)
	b.wire(rgb, "GND", psu, "GND")
	b.run()
	_check("RGB LED starts dark", not rgb.is_led_lit())

	var mat: StandardMaterial3D = rgb.get_led_bulb_material()
	var pressed: Array[bool] = [false, false, false]
	# Gray-code order so each step toggles exactly one channel
	for mask: int in [1, 3, 2, 6, 7, 5, 4, 0]:
		for i: int in range(3):
			var want: bool = (mask & (1 << i)) != 0
			if want != pressed[i]:
				b.press(buttons[i])
				pressed[i] = want
		var expected := Vector3(float(mask & 1), float((mask >> 1) & 1), float((mask >> 2) & 1))
		var mix: Vector3 = rgb.get_rgb_intensities()
		_check("Only the pressed channels light (mask %d)" % mask,
			(mix.x > 0.0) == pressed[0] and (mix.y > 0.0) == pressed[1] and (mix.z > 0.0) == pressed[2])
		if mask == 0:
			_check("All released turns the LED off", not rgb.is_led_lit() and not rgb.get_led_light().visible)
			continue
		_check("Color blends correctly (mask %d)" % mask,
			mat.emission.is_equal_approx(Color(expected.x, expected.y, expected.z))
			and rgb.get_led_light().light_color.is_equal_approx(mat.emission))
	_check("Resistors prevent overcurrent", not b.hud.is_overcurrent_banner_visible())
	b.close()


# ---------------------------------------------------------------------------
# 4. Multimeter
# ---------------------------------------------------------------------------
func _test_multimeter_voltage() -> void:
	var b: Bench = _open_bench()
	var psu: ComponentInstance = b.add("power_supply_5v")
	var pot: ComponentInstance = b.add("potentiometer_10k")
	b.wire(psu, "5V", pot, "PIN_1")
	b.wire(pot, "PIN_3", psu, "GND")
	b.inter.select_component(pot)
	b.meter.set_mode(Multimeter.MeterMode.VOLTAGE)
	_check("No voltage with the simulation off", b.probe(psu, "5V", psu, "GND") == "---")
	b.run()
	_check("Positive DC voltage", b.probe(psu, "5V", psu, "GND") == "5.00 V")
	_check("Reversed probes read negative", b.probe(psu, "GND", psu, "5V") == "-5.00 V")
	_check("Divider voltage", b.probe(pot, "WIPER", psu, "GND") == "2.50 V")
	_check("Simulation stays on while measuring", bool(b.root.call("is_simulating")))

	var start_mm: Vector3 = pot.get_position_mm()
	_check("Move is locked", not b.inter.start_move_selected())
	_check("Rotate is locked", not b.inter.rotate_active_90())
	_check("Delete is locked", not b.inter.delete_selected())
	_check("Duplicate is locked", b.inter.duplicate_selected() == null)
	_check("Placement is locked", not b.inter.start_placement("resistor_220"))
	_check("Wiring is locked", not b.inter.begin_wire(psu, "5V"))
	_check("Locked edits change nothing", pot.get_position_mm().is_equal_approx(start_mm))

	_check("Probes are shown", b.meter.get_red_probe().visible and b.meter.get_black_probe().visible)
	for type: String in ["CollisionObject3D", "CollisionShape3D", "CollisionPolygon3D"]:
		_check("Probes have no %s" % type, b.meter.find_children("*", type, true, false).is_empty())
	b.close()


func _test_multimeter_resistance() -> void:
	var b: Bench = _open_bench()
	b.meter.set_mode(Multimeter.MeterMode.RESISTANCE)
	var r220: ComponentInstance = b.add("resistor_220")
	var r10k: ComponentInstance = b.add("resistor_10k")
	_check("Ohm reading", b.probe(r220, "LEAD_A", r220, "LEAD_B") == "220.0 Ω")
	_check("Kilohm reading", b.probe(r10k, "LEAD_A", r10k, "LEAD_B") == "10.00 kΩ")
	_check("Open circuit reads OL", b.probe(r220, "LEAD_A", r10k, "LEAD_A") == "OL")
	b.wire(r220, "LEAD_B", r10k, "LEAD_A")
	_check("Series resistance", b.probe(r220, "LEAD_A", r10k, "LEAD_B") == "10.22 kΩ")
	b.close()


func _test_multimeter_continuity() -> void:
	var b: Bench = _open_bench()
	b.meter.set_mode(Multimeter.MeterMode.CONTINUITY)
	var board: ComponentInstance = b.inter.place_component_at_mm("breadboard_830", 0.0, 150.0)
	var btn: ComponentInstance = b.add("button_tactile_6mm")
	var nets: Array = board.component_data.internal_nets
	_check("Breadboard declares internal nets", nets.size() == 130)
	var joined: int = 0
	for net: PackedStringArray in nets:
		if b.probe(board, net[0], board, net[net.size() - 1]) == "ON":
			joined += 1
	_check("Every breadboard internal net has continuity", joined == nets.size())
	_check("Separate nets are open", b.probe(board, nets[0][0], board, nets[1][0]) == "OFF")
	_check("Button same side is joined", b.probe(btn, "1A", btn, "1B") == "ON")
	_check("Released button is open", b.probe(btn, "1A", btn, "2A") == "OFF")
	b.run()
	b.press(btn)
	_check("Pressed button has continuity", b.meter.get_reading_text() == "ON" and b.meter.has_continuity())
	b.press(btn)
	_check("Released button opens again", b.meter.get_reading_text() == "OFF")
	b.close()


# ---------------------------------------------------------------------------
# 5. Piezo buzzer
# ---------------------------------------------------------------------------
func _test_buzzer() -> void:
	var b: Bench = _open_bench()
	var psu: ComponentInstance = b.add("power_supply_5v")
	var btn: ComponentInstance = b.add("button_tactile_6mm")
	var buzzer: ComponentInstance = b.add("buzzer_piezo_5v")
	var reversed: ComponentInstance = b.add("buzzer_piezo_5v")
	b.wire(psu, "5V", btn, "1A")
	b.wire(btn, "2A", buzzer, "POS")
	b.wire(buzzer, "NEG", psu, "GND")
	b.wire(psu, "5V", reversed, "NEG")
	b.wire(reversed, "POS", psu, "GND")
	var graph: CircuitGraph = b.root.call("get_circuit_graph")
	_check("Reversed buzzer is not a CircuitGraph short", not graph.has_short_circuit())
	b.run()
	_check("No short while simulating", not b.sim.has_short_circuit())
	_check("Silent with the button open", not buzzer.is_buzzer_active())
	_check("Reversed buzzer is silent", not reversed.is_buzzer_active())
	b.press(btn)
	var ring := buzzer.find_child("BuzzerRing", true, false) as MeshInstance3D
	var ring_mat := ring.material_override as StandardMaterial3D
	_check("Buzzer sounds when powered", buzzer.is_buzzer_active() and ring_mat.emission_enabled)
	_check("Headless never plays audio", not buzzer.get_buzzer_tone_player().playing)
	b.press(btn)
	_check("Releasing silences it", not buzzer.is_buzzer_active() and not ring_mat.emission_enabled)
	b.press(btn)
	b.run(false)
	_check("Stopping silences it", not buzzer.is_buzzer_active())
	b.close()


# ---------------------------------------------------------------------------
# 6. OLED SSD1306
# ---------------------------------------------------------------------------
func _test_oled() -> void:
	var b: Bench = _open_bench()
	var esp: ComponentInstance = b.add("esp32_s3_devkitc")
	var oled: ComponentInstance = b.add("oled_ssd1306_096")
	var btn: ComponentInstance = b.add("button_tactile_6mm")
	b.wire(esp, "3V3", oled, "VCC")
	b.wire(esp, "GND_1", oled, "GND")
	b.wire(esp, "3V3", btn, "1A")
	b.wire(btn, "2A", esp, "GND_2")
	_check("Unpowered OLED is off", not oled.is_oled_powered() and oled.get_oled_display_lines().is_empty())
	b.run()
	_check("Powered OLED is on", oled.is_oled_powered())
	_check("Telemetry without I2C",
		oled.get_oled_display_lines() == PackedStringArray(["MicroLab 3D", "VCC: 3.3V", I2C_OFF]))
	b.run(false)
	b.wire(oled, "SDA", esp, "GPIO8_SDA")
	b.wire(oled, "SCL", esp, "GPIO9_SCL")
	b.run()
	_check("I2C link is detected",
		oled.get_oled_display_lines() == PackedStringArray(["MicroLab 3D", "VCC: 3.3V", I2C_ON]))
	var screen: OledScreen = oled.get_oled_screen()
	_check("Screen faces +Y", (screen.mesh as PlaneMesh).orientation == PlaneMesh.FACE_Y)
	_check("Screen is fed by its SubViewport",
		(screen.material_override as StandardMaterial3D).albedo_texture is ViewportTexture)
	b.press(btn)
	_check("A short circuit cuts the OLED",
		b.sim.has_short_circuit() and not oled.is_oled_powered() and oled.get_oled_display_lines().is_empty())
	b.press(btn)
	_check("Clearing the short restores it", oled.is_oled_powered())
	b.run(false)
	_check("Stopping turns it off", not oled.is_oled_powered() and oled.get_oled_display_lines().is_empty())
	b.close()


# ---------------------------------------------------------------------------
# 7. Save / load round trip
# ---------------------------------------------------------------------------
func _test_round_trip() -> void:
	var b: Bench = _open_bench()
	var esp: ComponentInstance = b.add("esp32_s3_devkitc")
	var pot: ComponentInstance = b.add("potentiometer_10k")
	var r220: ComponentInstance = b.add("resistor_220")
	var rgb: ComponentInstance = b.add("led_5mm_rgb")
	var buzzer: ComponentInstance = b.add("buzzer_piezo_5v")
	var oled: ComponentInstance = b.add("oled_ssd1306_096")
	b.wire(esp, "5V", pot, "PIN_1")
	b.wire(pot, "PIN_3", esp, "GND_1")
	b.wire(pot, "WIPER", buzzer, "POS")
	b.wire(buzzer, "NEG", esp, "GND_1")
	b.wire(esp, "3V3", r220, "LEAD_A")
	b.wire(r220, "LEAD_B", rgb, "G")
	b.wire(rgb, "GND", esp, "GND_2")
	b.wire(esp, "3V3", oled, "VCC")
	b.wire(esp, "GND_2", oled, "GND")
	b.wire(oled, "SDA", esp, "GPIO8_SDA")
	var scl: WireInstance = b.wire(oled, "SCL", esp, "GPIO9_SCL")
	b.wm.set_wire_color(scl, Color("#12ab34"))
	b.inter.select_component(pot)
	b.inter.set_selected_transform_mm(37.5, 62.25, 35.0)
	b.inter.set_wiper_position(pot, 0.23)

	var before: Dictionary = _snapshot(b)
	var saved: Dictionary = b.root.call("save_project", "analog_round_trip", TEST_DIR)
	_check("Project saves", bool(saved["ok"]))
	var on_disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(String(saved["path"])))
	var saved_wipers: Array[float] = []
	for entry: Dictionary in on_disk["components"]:
		if entry.has("wiper_position"):
			_check("Only the potentiometer stores wiper_position", entry["component_id"] == "potentiometer_10k")
			saved_wipers.append(float(entry["wiper_position"]))
	_check("Saved file holds the wiper position", saved_wipers.size() == 1 and is_equal_approx(saved_wipers[0], 0.23))

	b.run()
	var live: Dictionary = _live_state(b, pot, rgb, buzzer, oled)
	_check("Circuit is live before saving",
		bool(live["buzzer"]) and (live["rgb"] as Vector3).y > 0.0 and (live["oled"] as PackedStringArray).size() == 3)
	b.close()

	# Fresh workshop, so nothing survives from the saved session
	b = _open_bench()
	_check("Project loads", bool((b.root.call("load_project", saved["path"]) as Dictionary)["ok"]))
	_check("Parts, poses, wiper and wires are identical", _snapshot(b) == before)
	rgb = _find_type(b, "led_5mm_rgb")
	buzzer = _find_type(b, "buzzer_piezo_5v")
	oled = _find_type(b, "oled_ssd1306_096")
	pot = _find_type(b, "potentiometer_10k")
	_check_f("wiper_position is restored", pot.get_wiper_position(), 0.23, 0.0001)
	_check_f("Knob matches the restored wiper", pot.get_knob_angle_deg(), (0.23 - 0.5) * 270.0)
	b.run()
	_check("Simulation gives the same results after loading", _live_state(b, pot, rgb, buzzer, oled) == live)
	b.close()

	ProjectSerializer.delete_project_file(String(saved["path"]))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_DIR))


func _snapshot(b: Bench) -> Dictionary:
	var data: Dictionary = ProjectSerializer.serialize_state(
		"snapshot", b.inter.get_placed_components(), b.wm.get_wires())
	data.erase("saved_at")
	return data


func _live_state(
	b: Bench, pot: ComponentInstance, rgb: ComponentInstance, buzzer: ComponentInstance, oled: ComponentInstance
) -> Dictionary:
	return {
		"wiper_v": snappedf(b.volts(pot, "WIPER"), 0.0001),
		"rgb": rgb.get_rgb_intensities(),
		"buzzer": buzzer.is_buzzer_active(),
		"oled": oled.get_oled_display_lines(),
	}


func _find_type(b: Bench, component_id: String) -> ComponentInstance:
	for comp: ComponentInstance in b.inter.get_placed_components():
		if comp.component_data.id == component_id:
			return comp
	return null


# ---------------------------------------------------------------------------
# 8. HUD top bar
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
