class_name Ws2812bBehavior
extends ComponentBehavior
## Addressable WS2812B RGB LEDs on one data line (linear strip or circular ring with optional DOUT cascade).
## The chips keep the last colors that a sketch sent for as long as they have a supply, and shine only with
## enough of it. What they draw depends on these colors, see get_load_ohm().

const STATE: StringName = &"ws2812b"
const DEFAULT_LED_COUNT: int = 8
const MAX_LED_COUNT: int = 64
const DEFAULT_MIN_V: float = 3.0
const LAYOUT_STRIP: String = "strip"
const LAYOUT_RING: String = "ring"
## At NOMINAL_V: all dark, and what one LED takes on top of that in full white.
const NOMINAL_V: float = 5.0
const QUIESCENT_A: float = 0.002
const FULL_WHITE_A: float = 0.060
## With less than this the chips forget their colors.
const FORGET_V: float = 0.05
const CHANNEL_MAX: float = 255.0
const CHANNEL_COUNT: float = 3.0

const PCB_TOP_MM: float = 1.6
const FIRST_LED_X_MM: float = -17.55
const LED_PITCH_MM: float = 5.7
const PACKAGE_MM: float = 5.0
const PACKAGE_TOP_MM: float = 3.1
const LENS_RADIUS_MM: float = 1.95
const LENS_HEIGHT_MM: float = 0.22

## Circular ring geometry (37 mm outer diameter, 23 mm inner hole, 12 evenly spaced 5050 SMD LEDs).
const RING_OUTER_RADIUS_MM: float = 18.5
const RING_INNER_RADIUS_MM: float = 11.5
const RING_LED_RADIUS_MM: float = 15.6
const RING_PACKAGE_MM: float = 4.0
const RING_PACKAGE_TOP_MM: float = 3.0
const RING_LENS_RADIUS_MM: float = 1.55
const RING_CAP_RADIUS_MM: float = 12.6
const RING_START_ANGLE_DEG: float = 195.0

const PCB_COLOR := Color(0.012, 0.013, 0.017)
## The milky silicone over the dark chips.
const OFF_COLOR := Color(0.34, 0.33, 0.27)
const LENS_ROUGHNESS: float = 0.6
## Enough for a halo. With more, the tone mapping bleaches the colors.
const EMISSION_ENERGY: float = 4.0
## Light of the room that a lit LED throws back in its own color. More of it would make the color pale.
const LIT_ALBEDO: float = 0.2
## Eyes respond roughly to the square root of light output, so dim colors stay visible.
const BRIGHTNESS_POWER: float = 0.5

var is_powered: bool = false
var vcc_v: float = 0.0
## 0xRRGGBB of every LED as the chips have it, lit or not. Empty while nothing arrived since they got their supply.
var latched := PackedInt32Array()

var _lenses: Array[StandardMaterial3D] = []


func get_required_pins() -> PackedStringArray:
	return ["VCC", "GND", "DIN"]


func parse_simulation(sim_raw: Dictionary, sim_clean: Dictionary, errors: PackedStringArray) -> bool:
	var count: Variant = sim_raw.get("led_count", DEFAULT_LED_COUNT)
	if not is_finite_number(count) or float(count) != floorf(float(count)) or float(count) < 1.0 or float(count) > MAX_LED_COUNT:
		errors.append(Loc.t("'simulation.led_count' must be a whole number from 1 to %d.") % MAX_LED_COUNT)
		return false
	var layout: Variant = sim_raw.get("layout", LAYOUT_STRIP)
	if not (layout is String) or not String(layout) in [LAYOUT_STRIP, LAYOUT_RING]:
		errors.append(Loc.t("'simulation.layout' must be \"strip\" or \"ring\"."))
		return false
	sim_clean["led_count"] = int(count)
	sim_clean["min_v"] = sim_clean.get("min_v", DEFAULT_MIN_V)
	sim_clean["layout"] = String(layout)
	return true


func get_led_count() -> int:
	return int(data.simulation.get("led_count", DEFAULT_LED_COUNT))


func is_ring_layout() -> bool:
	return String(data.simulation.get("layout", LAYOUT_STRIP)) == LAYOUT_RING


func has_dout() -> bool:
	return data != null and not data.get_pin("DOUT").is_empty()


## Pixels passed downstream on DOUT (pixels led_count..N-1) when chained to another ring or strip.
func get_cascade_frame(frame: PackedInt32Array) -> PackedInt32Array:
	var count: int = get_led_count()
	if not has_dout() or frame.size() <= count:
		return PackedInt32Array()
	return frame.slice(count)


# ---------------------------------------------------------------------------
# Look
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw_ring if is_ring_layout() else _draw)
	var base_lens := StandardMaterial3D.new()
	base_lens.roughness = LENS_ROUGHNESS
	base_lens.metallic = 0.0
	base_lens.emission_enabled = false
	for i: int in get_led_count():
		var material := base_lens.duplicate() as StandardMaterial3D
		_lenses.append(material)
		PartMesh.add_piece(
			parent, data, "PixelLens%d" % i,
			_draw_ring_lens.bind(i) if is_ring_layout() else _draw_lens.bind(i),
			material
		)
	_show_colors()


func build_pin_visuals(parent: Node3D) -> void:
	PartMesh.add_piece(parent, data, "PinMarkers", _draw_pins)


func _draw_pins(pins: PartMesh) -> void:
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.pin(pins, PartMaterials.gold(), pos_mm.x, pos_mm.z, 0.0, pos_mm.y)


static func _get_led_x_mm(index: int) -> float:
	return FIRST_LED_X_MM + index * LED_PITCH_MM


func _get_ring_led_angle_rad(index: int) -> float:
	return deg_to_rad(RING_START_ANGLE_DEG + float(index) * 360.0 / float(get_led_count()))


func _get_ring_led_pos_mm(index: int) -> Vector2:
	var angle: float = _get_ring_led_angle_rad(index)
	return Vector2(cos(angle), sin(angle)) * RING_LED_RADIUS_MM


## A black board with eight white packages. The chip and its bond wires are under the lens of each.
func _draw(body: PartMesh, silk: PartMesh) -> void:
	var dims: Vector3 = data.dimensions_mm
	var ink: Material = PartMaterials.silk()
	var package: Material = PartMaterials.make(Color(0.58, 0.58, 0.56), 0.8)
	body.circuit_board(
		PartMaterials.solder_mask(PCB_COLOR, 0.75), PartMaterials.board_edge(), Vector3(dims.x, PCB_TOP_MM, dims.z), 0.0
	)
	for i: int in get_led_count():
		var x: float = _get_led_x_mm(i)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			body.box(
				PartMaterials.tin(), Vector3(0.5, 0.5, 0.9),
				Vector3(x + corner.x * (PACKAGE_MM * 0.5 - 0.1), PCB_TOP_MM + 0.25, corner.y * 1.6)
			)
		body.box(
			package, Vector3(PACKAGE_MM, PACKAGE_TOP_MM - PCB_TOP_MM, PACKAGE_MM),
			Vector3(x, (PACKAGE_TOP_MM + PCB_TOP_MM) * 0.5, 0.0), 0.15
		)
		# The notch at pin 1, and a decoupling capacitor below
		silk.disc(PartMaterials.make(Color(0.16, 0.16, 0.16), 0.9), 0.3, 0.0, Vector3(x - 2.0, PACKAGE_TOP_MM, 2.0), 12)
		if i < get_led_count() - 1:
			BoardDetails.passive(body, x + LED_PITCH_MM * 0.5, -3.7, PCB_TOP_MM, false)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		silk.disc(PartMaterials.gold(), 0.95, 0.0, Vector3(pos_mm.x, PCB_TOP_MM, pos_mm.z))
		silk.text(ink, pin["id"], 0.75, Vector3(pos_mm.x + 2.15, PCB_TOP_MM, pos_mm.z), 1.9)
	silk.text(ink, "WS2812B  8 x RGB  5V", 0.95, Vector3(2.4, PCB_TOP_MM, 3.75), 30.0)


func _draw_lens(piece: PartMesh, index: int) -> void:
	piece.cylinder(
		PartMaterials.silk(), LENS_RADIUS_MM, LENS_HEIGHT_MM,
		Vector3(_get_led_x_mm(index), PACKAGE_TOP_MM + LENS_HEIGHT_MM * 0.5, 0.0), 0.1, 28
	)


## Circular matte black PCB ring with 12 evenly spaced 5050 SMD RGB LEDs and 4 cardinal header pads.
func _draw_ring(body: PartMesh, silk: PartMesh) -> void:
	var ink: Material = PartMaterials.silk()
	var package: Material = PartMaterials.make(Color(0.58, 0.58, 0.56), 0.8)
	var notch_mat: Material = PartMaterials.make(Color(0.16, 0.16, 0.16), 0.9)
	body.drilled_board(
		PartMaterials.solder_mask(PCB_COLOR, 0.75), PartMaterials.board_edge(),
		PartMesh.circle(RING_OUTER_RADIUS_MM, Vector2.ZERO, 48), PCB_TOP_MM, 0.0,
		PackedVector2Array([Vector2.ZERO]), RING_INNER_RADIUS_MM
	)
	var count: int = get_led_count()
	for i: int in count:
		var angle: float = _get_ring_led_angle_rad(i)
		var pos2: Vector2 = _get_ring_led_pos_mm(i)
		var led_xf := Transform3D(Basis(Vector3.UP, -angle), Vector3(pos2.x, 0.0, pos2.y))
		body.at = led_xf
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			body.box(
				PartMaterials.tin(), Vector3(0.4, 0.45, 0.7),
				Vector3(corner.x * (RING_PACKAGE_MM * 0.5 - 0.15), PCB_TOP_MM + 0.225, corner.y * 1.15)
			)
		body.box(
			package, Vector3(RING_PACKAGE_MM, RING_PACKAGE_TOP_MM - PCB_TOP_MM, RING_PACKAGE_MM),
			Vector3(0.0, (RING_PACKAGE_TOP_MM + PCB_TOP_MM) * 0.5, 0.0), 0.14
		)
		silk.at = led_xf
		silk.disc(notch_mat, 0.26, 0.0, Vector3(-1.5, RING_PACKAGE_TOP_MM, 1.5), 10)
		# Small decoupling capacitor along the inner track
		var cap_pos := Vector2(cos(angle), sin(angle)) * RING_CAP_RADIUS_MM
		body.at = Transform3D(Basis(Vector3.UP, -angle + PI * 0.5), Vector3(cap_pos.x, 0.0, cap_pos.y))
		BoardDetails.passive(body, 0.0, 0.0, PCB_TOP_MM, true, false, 1.3)
	body.at = Transform3D.IDENTITY
	silk.at = Transform3D.IDENTITY

	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		silk.disc(PartMaterials.gold(), 0.95, 0.0, Vector3(pos_mm.x, PCB_TOP_MM, pos_mm.z))
		var radial := Vector2(pos_mm.x, pos_mm.z).normalized()
		var label_pos: Vector2 = radial * (RING_OUTER_RADIUS_MM - 1.9)
		silk.text(ink, pin["id"], 0.85, Vector3(label_pos.x, PCB_TOP_MM, label_pos.y), 3.4)


func _draw_ring_lens(piece: PartMesh, index: int) -> void:
	var pos2: Vector2 = _get_ring_led_pos_mm(index)
	piece.cylinder(
		PartMaterials.silk(), RING_LENS_RADIUS_MM, LENS_HEIGHT_MM,
		Vector3(pos2.x, RING_PACKAGE_TOP_MM + LENS_HEIGHT_MM * 0.5, pos2.y), 0.08, 24
	)


## What every LED shows now: black without a supply.
func get_colors() -> Array[Color]:
	var colors: Array[Color] = []
	for i: int in get_led_count():
		colors.append(Color.hex(((latched[i] if is_powered and i < latched.size() else 0) << 8) | 0xFF))
	return colors


## A dark LED does not shine at all. A lit one carries its hue in the color and its brightness in the energy.
func _show_colors() -> void:
	var colors: Array[Color] = get_colors()
	for i: int in _lenses.size():
		var color: Color = colors[i]
		var peak: float = maxf(color.r, maxf(color.g, color.b))
		var hue := Color(color.r / peak, color.g / peak, color.b / peak) if peak > 0.0 else Color.BLACK
		_lenses[i].albedo_color = Color(hue * LIT_ALBEDO, 1.0) if peak > 0.0 else OFF_COLOR
		_lenses[i].emission_enabled = peak > 0.0
		_lenses[i].emission = hue
		_lenses[i].emission_energy_multiplier = EMISSION_ENERGY * pow(peak, BRIGHTNESS_POWER)


# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------
func reset_visuals() -> void:
	latched.clear()
	_set_power(false, 0.0)


func _set_power(powered: bool, supply_v: float) -> void:
	is_powered = powered
	vcc_v = supply_v
	_show_colors()


# ---------------------------------------------------------------------------
# Circuit
# ---------------------------------------------------------------------------
func get_resistor_sections() -> Array[Dictionary]:
	return [{ "a": "VCC", "b": "GND", "ohm": NOMINAL_V / QUIESCENT_A, "is_load": true }]


## Amperes at NOMINAL_V with the colors that the chips have.
func get_nominal_a() -> float:
	var total: int = 0
	for packed: int in latched:
		total += ((packed >> 16) & 0xFF) + ((packed >> 8) & 0xFF) + (packed & 0xFF)
	return QUIESCENT_A + FULL_WHITE_A * total / (CHANNEL_MAX * CHANNEL_COUNT)


func get_load_ohm() -> float:
	return NOMINAL_V / get_nominal_a()


## Data for the first LEDs only leaves the others as they are.
func _merge(frame: PackedInt32Array) -> PackedInt32Array:
	var merged: PackedInt32Array = latched.duplicate()
	merged.resize(get_led_count())
	for i: int in mini(frame.size(), merged.size()):
		merged[i] = frame[i]
	return merged


## The chips listen while they have enough voltage, and also while only the light of their own LEDs has pulled it down. Otherwise a
## strip that is too bright for its supply could never get darker again.
func _is_listening(supply_v: float) -> bool:
	return (
		supply_v >= data.get_sim_float("min_v", DEFAULT_MIN_V) - CircuitSolution.MIN_V_TOLERANCE_V
		or (supply_v > FORGET_V and get_nominal_a() > QUIESCENT_A)
	)


func wants_frame(frame: PackedInt32Array) -> bool:
	return _is_listening(vcc_v) and _merge(frame) != latched


func update_load(supply_v: float, frame: PackedInt32Array) -> bool:
	var before_a: float = get_nominal_a()
	if supply_v <= FORGET_V:
		latched.clear()
	elif not frame.is_empty() and _is_listening(supply_v):
		latched = _merge(frame)
	return get_nominal_a() != before_a


## Node of the data line.
func link(topology: CircuitTopology) -> Variant:
	return topology.find_pin(component.instance_id, "DIN")


func evaluate(solution: CircuitSolution) -> void:
	var volts: float = CircuitSolution.get_difference_v(
		solution.get_pin_state(component.instance_id, "VCC"), solution.get_pin_state(component.instance_id, "GND")
	)
	_set_power(solution.is_module_powered(component), volts if is_finite(volts) else 0.0)
	_report(solution)


func cut_power(solution: CircuitSolution) -> void:
	latched.clear()
	_set_power(false, 0.0)
	_report(solution)


func _report(solution: CircuitSolution) -> void:
	solution.report(STATE, component, {
		"powered": is_powered, "vcc_v": vcc_v, "current_a": maxf(vcc_v, 0.0) / get_load_ohm(), "colors": get_colors(),
	})
