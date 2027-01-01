class_name Keypad4x4Behavior
extends ComponentBehavior
## 16-key passive 4x4 matrix membrane keypad (1-9, 0, A-D, *, #) with 8 pins (R1-R4, C1-C4).
##
## Electrical model:
## - Each key (r, c) is a genuine switchable resistance between pin R(r+1) and pin C(c+1) in the
##   MNA matrix: ~10 Ohm when closed, 100 MOhm (> 10 MOhm) when open.
## - Authentic row/column MCU scanning (OUTPUT LOW on one row, INPUT_PULLUP on columns, or vice versa)
##   and multimeter continuity measurements work genuinely with zero faked bypass.
##
## Transient live input: key presses are never saved, never add Undo, and clear cleanly on Stop.

const SIM_TYPE: String = "keypad_4x4"
const STATE: StringName = &"keypad_4x4"
const PRESS_KEY_INPUT: StringName = &"keypad_press"
const RELEASE_KEY_INPUT: StringName = &"keypad_release"
const RELEASE_SOFT_INPUT: StringName = &"keypad_release_soft"
const TAP_KEY_INPUT: StringName = &"keypad_tap"

const ROWS: int = 4
const COLS: int = 4
const KEY_COUNT: int = 16
const ROW_PINS: PackedStringArray = ["R1", "R2", "R3", "R4"]
const COL_PINS: PackedStringArray = ["C1", "C2", "C3", "C4"]
const KEY_LABELS: PackedStringArray = [
	"1", "2", "3", "A",
	"4", "5", "6", "B",
	"7", "8", "9", "C",
	"*", "0", "#", "D",
]

const DEFAULT_CONTACT_OHM: float = 10.0
const DEFAULT_OPEN_OHM: float = 100000000.0
## Deterministic click-tap hold window so MCU scanning loops reliably catch every click.
const DEFAULT_TAP_SEC: float = 0.060
const TIME_TOLERANCE_SEC: float = 0.000001

## 3D geometry in millimeters (total footprint 69.0 x 8.0 x 76.0 mm).
const PAD_WIDTH_MM: float = 69.0
const PAD_DEPTH_MM: float = 68.0
const PAD_CENTER_Z_MM: float = -4.0
const PAD_HEIGHT_MM: float = 1.8
const TAIL_WIDTH_MM: float = 22.0
const TAIL_DEPTH_MM: float = 7.4
const TAIL_HEIGHT_MM: float = 0.8
const TAIL_CENTER_Z_MM: float = 33.7
const HEADER_HEIGHT_MM: float = 2.6
const KEY_PITCH_MM: float = 15.4
const KEY_SIZE_MM: float = 12.6
const KEY_HEIGHT_MM: float = 0.8
const KEY_PRESS_TRAVEL_MM: float = 0.35

const DIGIT_IDLE_COLOR := Color(0.10, 0.24, 0.46)
const DIGIT_PRESSED_COLOR := Color(0.24, 0.48, 0.78)
const LETTER_IDLE_COLOR := Color(0.54, 0.14, 0.14)
const LETTER_PRESSED_COLOR := Color(0.78, 0.28, 0.24)
const SYMBOL_IDLE_COLOR := Color(0.18, 0.22, 0.28)
const SYMBOL_PRESSED_COLOR := Color(0.36, 0.44, 0.56)

## Per-key explicit hold flags and timed tap countdowns (indexed 0..15).
var _held := PackedByteArray()
var _tap_sec := PackedFloat64Array()
var _key_nodes: Array[MeshInstance3D] = []
var _key_materials: Array[StandardMaterial3D] = []
var _state_dirty: bool = false


func _init() -> void:
	_held.resize(KEY_COUNT)
	_held.fill(0)
	_tap_sec.resize(KEY_COUNT)
	_tap_sec.fill(0.0)


func get_required_pins() -> PackedStringArray:
	return ["R1", "R2", "R3", "R4", "C1", "C2", "C3", "C4"]


func parse_simulation(sim_raw: Dictionary, sim_clean: Dictionary, errors: PackedStringArray) -> bool:
	var contact_ohm: Variant = sim_raw.get("contact_ohm", DEFAULT_CONTACT_OHM)
	if not is_finite_number(contact_ohm) or float(contact_ohm) <= 0.0:
		errors.append(Loc.t("'simulation.contact_ohm' must be a number > 0."))
		return false
	var open_ohm: Variant = sim_raw.get("open_ohm", DEFAULT_OPEN_OHM)
	if not is_finite_number(open_ohm) or float(open_ohm) <= 1000000.0:
		errors.append(Loc.t("'simulation.open_ohm' must be a number > 1000000."))
		return false
	sim_clean["contact_ohm"] = float(contact_ohm)
	sim_clean["open_ohm"] = float(open_ohm)
	return true


static func key_index(key_label: String) -> int:
	return KEY_LABELS.find(key_label.strip_edges().to_upper())


static func key_center_mm(index: int) -> Vector3:
	@warning_ignore("integer_division")
	var r: int = index / COLS
	var c: int = index % COLS
	return Vector3((float(c) - 1.5) * KEY_PITCH_MM, PAD_HEIGHT_MM, PAD_CENTER_Z_MM + (float(r) - 1.5) * KEY_PITCH_MM)


static func _idle_color_for(index: int) -> Color:
	var label: String = KEY_LABELS[index]
	if label in ["A", "B", "C", "D"]:
		return LETTER_IDLE_COLOR
	if label in ["*", "#"]:
		return SYMBOL_IDLE_COLOR
	return DIGIT_IDLE_COLOR


static func _pressed_color_for(index: int) -> Color:
	var label: String = KEY_LABELS[index]
	if label in ["A", "B", "C", "D"]:
		return LETTER_PRESSED_COLOR
	if label in ["*", "#"]:
		return SYMBOL_PRESSED_COLOR
	return DIGIT_PRESSED_COLOR


# ---------------------------------------------------------------------------
# 3D Procedural Model (shared meshes, matte membrane + 16 distinct raised keys)
# ---------------------------------------------------------------------------
func has_top_label() -> bool:
	return false


func build_model(parent: Node3D) -> void:
	PartMesh.add_model(parent, data, _draw)
	_key_nodes.clear()
	_key_materials.clear()
	for i: int in KEY_COUNT:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = _idle_color_for(i)
		mat.roughness = 0.68
		mat.metallic = 0.0
		mat.emission_enabled = false
		_key_materials.append(mat)
		var key_node: MeshInstance3D = PartMesh.add_piece(parent, data, "KeyPad_%d" % i, _draw_key_cap, mat)
		PartMesh.add_piece(key_node, data, "KeyLabel_%d" % i, _draw_key_label.bind(KEY_LABELS[i]))
		_key_nodes.append(key_node)
		_pose_key(i)


func build_pin_visuals(parent: Node3D) -> void:
	PartMesh.add_piece(parent, data, "PinMarkers", _draw_pins)


func _draw_pins(pins: PartMesh) -> void:
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.pin(pins, PartMaterials.gold(), pos_mm.x, pos_mm.z, HEADER_HEIGHT_MM, pos_mm.y)


func _draw(body: PartMesh, silk: PartMesh) -> void:
	var base_mat: Material = PartMaterials.make(Color(0.045, 0.050, 0.062), 0.76)
	var border_mat: Material = PartMaterials.make(Color(0.14, 0.16, 0.20), 0.72)
	var tail_mat: Material = PartMaterials.make(Color(0.11, 0.13, 0.16), 0.70)
	var white: Material = PartMaterials.silk()

	# Matte dark membrane base pad
	body.box(
		base_mat, Vector3(PAD_WIDTH_MM, PAD_HEIGHT_MM, PAD_DEPTH_MM),
		Vector3(0.0, PAD_HEIGHT_MM * 0.5, PAD_CENTER_Z_MM), 0.35
	)
	# Subtle perimeter outline frame on the membrane face
	var frame_x: float = PAD_WIDTH_MM * 0.5 - 1.6
	var frame_z_top: float = PAD_CENTER_Z_MM - PAD_DEPTH_MM * 0.5 + 1.6
	var frame_z_bot: float = PAD_CENTER_Z_MM + PAD_DEPTH_MM * 0.5 - 1.6
	silk.mark(border_mat, Vector2(PAD_WIDTH_MM - 2.6, 0.6), Vector3(0.0, PAD_HEIGHT_MM, frame_z_top))
	silk.mark(border_mat, Vector2(PAD_WIDTH_MM - 2.6, 0.6), Vector3(0.0, PAD_HEIGHT_MM, frame_z_bot))
	silk.mark(border_mat, Vector2(0.6, PAD_DEPTH_MM - 2.6), Vector3(-frame_x, PAD_HEIGHT_MM, PAD_CENTER_Z_MM))
	silk.mark(border_mat, Vector2(0.6, PAD_DEPTH_MM - 2.6), Vector3(frame_x, PAD_HEIGHT_MM, PAD_CENTER_Z_MM))

	# Compact flex ribbon tail & 8-pin bottom header strip
	body.box(
		tail_mat, Vector3(TAIL_WIDTH_MM, TAIL_HEIGHT_MM, TAIL_DEPTH_MM),
		Vector3(0.0, TAIL_HEIGHT_MM * 0.5, TAIL_CENTER_Z_MM), 0.15
	)
	for pin: Dictionary in data.pins:
		var pos_mm: Vector3 = pin["pos_mm"]
		BoardDetails.header_strip(body, pos_mm.x, 1, pos_mm.z, 0.0, HEADER_HEIGHT_MM)
		silk.text(white, pin["id"], 0.82, Vector3(pos_mm.x, TAIL_HEIGHT_MM, 31.8), 2.1)


func _draw_key_cap(piece: PartMesh) -> void:
	piece.box(
		PartMaterials.black_plastic(), Vector3(KEY_SIZE_MM, KEY_HEIGHT_MM, KEY_SIZE_MM),
		Vector3(0.0, KEY_HEIGHT_MM * 0.5, 0.0), 0.22
	)


func _draw_key_label(piece: PartMesh, label: String) -> void:
	piece.text(PartMaterials.silk(), label, 4.6, Vector3(0.0, KEY_HEIGHT_MM, 0.0), 8.5)


func _pose_key(index: int) -> void:
	if index < 0 or index >= _key_nodes.size():
		return
	var active: bool = is_key_pressed_index(index)
	var center: Vector3 = key_center_mm(index)
	var y_mm: float = center.y - (KEY_PRESS_TRAVEL_MM if active else 0.0)
	_key_nodes[index].position = Units.mm_v3(center.x, y_mm, center.z)
	_key_materials[index].albedo_color = _pressed_color_for(index) if active else _idle_color_for(index)


func _pose_all_keys() -> void:
	for i: int in _key_nodes.size():
		_pose_key(i)


# ---------------------------------------------------------------------------
# Transient Runtime State, Live Inputs & Direct 3D Key Picking
# ---------------------------------------------------------------------------
func is_key_pressed_index(index: int) -> bool:
	return index >= 0 and index < KEY_COUNT and (_held[index] == 1 or _tap_sec[index] > 0.0)


func is_key_pressed(key_label: String) -> bool:
	return is_key_pressed_index(key_index(key_label))


func get_pressed_keys() -> PackedStringArray:
	var result := PackedStringArray()
	for i: int in KEY_COUNT:
		if is_key_pressed_index(i):
			result.append(KEY_LABELS[i])
	return result


func get_keypad_state() -> Dictionary:
	var pressed: PackedStringArray = get_pressed_keys()
	return {
		"pressed_keys": pressed,
		"active_count": pressed.size(),
	}


## Holds a key closed until release_key() is called.
func press_key(key_label: String) -> bool:
	if component != null and component.is_ghost:
		return false
	var idx: int = key_index(key_label)
	if idx < 0:
		return false
	var was_active: bool = is_key_pressed_index(idx)
	_held[idx] = 1
	_pose_key(idx)
	if not was_active:
		_state_dirty = true
		return true
	return false


## Immediately releases a key (or all keys when key_label is ""), clearing both hold and tap timers.
func release_key(key_label: String = "") -> bool:
	if component != null and component.is_ghost:
		return false
	var changed: bool = false
	if key_label.strip_edges().is_empty():
		for i: int in KEY_COUNT:
			if is_key_pressed_index(i):
				changed = true
			_held[i] = 0
			_tap_sec[i] = 0.0
		if changed:
			_state_dirty = true
			_pose_all_keys()
		return changed
	var idx: int = key_index(key_label)
	if idx < 0:
		return false
	var was_active: bool = is_key_pressed_index(idx)
	_held[idx] = 0
	_tap_sec[idx] = 0.0
	_pose_key(idx)
	if was_active:
		_state_dirty = true
		return true
	return false


## Holds a key closed for `duration_sec` simulated seconds, then releases automatically.
func tap_key(key_label: String, duration_sec: float = DEFAULT_TAP_SEC) -> bool:
	if component != null and component.is_ghost:
		return false
	var idx: int = key_index(key_label)
	if idx < 0:
		return false
	var was_active: bool = is_key_pressed_index(idx)
	_tap_sec[idx] = maxf(_tap_sec[idx], maxf(duration_sec, 0.002))
	_pose_key(idx)
	if not was_active:
		_state_dirty = true
	return true


## Releases the explicit hold while preserving any remaining minimum tap window for quick clicks.
func _soft_release_key(key_label: String) -> bool:
	var idx: int = key_index(key_label)
	if idx < 0:
		return false
	var was_active: bool = is_key_pressed_index(idx)
	_held[idx] = 0
	var now_active: bool = is_key_pressed_index(idx)
	_pose_key(idx)
	if was_active != now_active:
		_state_dirty = true
		return true
	return false


func reset_visuals() -> void:
	_held.fill(0)
	_tap_sec.fill(0.0)
	_state_dirty = false
	_pose_all_keys()


func get_live_input(key: StringName) -> float:
	var s: String = String(key)
	if s.begins_with("key_"):
		return 1.0 if is_key_pressed(s.substr(4)) else 0.0
	return float(get_pressed_keys().size())


func set_live_inputs(values: Dictionary) -> bool:
	var changed: bool = false
	if values.has(PRESS_KEY_INPUT):
		var k: String = String(values[PRESS_KEY_INPUT])
		var idx: int = key_index(k)
		if idx >= 0:
			# Ensure even a quick click stays closed for at least DEFAULT_TAP_SEC for MCU scanning loops
			_tap_sec[idx] = maxf(_tap_sec[idx], DEFAULT_TAP_SEC)
		changed = press_key(k) or changed
	if values.has(RELEASE_SOFT_INPUT):
		changed = _soft_release_key(String(values[RELEASE_SOFT_INPUT])) or changed
	if values.has(RELEASE_KEY_INPUT):
		changed = release_key(String(values[RELEASE_KEY_INPUT])) or changed
	if values.has(TAP_KEY_INPUT):
		changed = tap_key(String(values[TAP_KEY_INPUT])) or changed
	# Support direct 3D onboard control trigger clicks ("key_1", "key_A", "key_*", etc.)
	for k_var: Variant in values:
		var k_str: String = String(k_var)
		if k_str.begins_with("key_") and float(values[k_var]) >= 0.5:
			changed = tap_key(k_str.substr(4)) or changed
	return changed


func get_readouts() -> Dictionary:
	var pressed: PackedStringArray = get_pressed_keys()
	return {
		"KeypadActiveLabel": ", ".join(pressed) if not pressed.is_empty() else tr("None"),
	}


func is_live_selectable() -> bool:
	return true


## Exposes all 16 raised keys as collider-free clickable 3D triggers during Simulate [P].
func get_onboard_controls() -> Array[Dictionary]:
	var controls: Array[Dictionary] = []
	for i: int in KEY_COUNT:
		var center: Vector3 = key_center_mm(i)
		var label: String = KEY_LABELS[i]
		controls.append({
			"id": StringName("key_" + label),
			"is_trigger": true,
			"hint": tr("Click key '%s'") % label,
			"center_mm": Vector3(center.x, PAD_HEIGHT_MM + KEY_HEIGHT_MM * 0.5, center.z),
			"size_mm": Vector3(KEY_SIZE_MM, KEY_HEIGHT_MM + 0.4, KEY_SIZE_MM),
		})
	return controls


# ---------------------------------------------------------------------------
# Electrical Model (16 real MNA switchable resistors across R1-R4 x C1-C4)
# ---------------------------------------------------------------------------
func get_resistor_sections() -> Array[Dictionary]:
	var sections: Array[Dictionary] = []
	for r: int in ROWS:
		for c: int in COLS:
			var idx: int = r * COLS + c
			sections.append({
				"a": ROW_PINS[r],
				"b": COL_PINS[c],
				"ohm": get_section_load_ohm(idx),
				"is_load": true,
				"load_key": idx,
				"is_switch": true,
			})
	return sections


func get_section_load_ohm(load_key: Variant) -> float:
	var idx: int = int(load_key)
	var closed_ohm: float = data.get_sim_float("contact_ohm", DEFAULT_CONTACT_OHM) if data != null else DEFAULT_CONTACT_OHM
	var open_ohm: float = data.get_sim_float("open_ohm", DEFAULT_OPEN_OHM) if data != null else DEFAULT_OPEN_OHM
	return closed_ohm if is_key_pressed_index(idx) else open_ohm


func has_timed_state() -> bool:
	return true


func get_sec_to_change() -> float:
	if _state_dirty:
		return 0.0005
	var soonest: float = INF
	for i: int in KEY_COUNT:
		if _tap_sec[i] > 0.0:
			soonest = minf(soonest, _tap_sec[i])
	return soonest


func advance_time(sec: float) -> bool:
	var changed: bool = false
	if _state_dirty:
		_state_dirty = false
		changed = true
	if sec <= 0.0:
		return changed
	for i: int in KEY_COUNT:
		if _tap_sec[i] <= 0.0:
			continue
		var was_active: bool = is_key_pressed_index(i)
		_tap_sec[i] = maxf(0.0, _tap_sec[i] - sec)
		if _tap_sec[i] <= TIME_TOLERANCE_SEC:
			_tap_sec[i] = 0.0
		if was_active != is_key_pressed_index(i):
			_pose_key(i)
			changed = true
	return changed


func evaluate(solution: CircuitSolution) -> void:
	_state_dirty = false
	solution.report(STATE, component, get_keypad_state())


func cut_power(solution: CircuitSolution) -> void:
	_state_dirty = false
	solution.report(STATE, component, get_keypad_state())
