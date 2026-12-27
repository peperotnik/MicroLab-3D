class_name McuBoardBehavior
extends PowerSourceBehavior
## A board that can run a sketch. It feeds the circuit like a supply when its simulation.type is
## "power_source"; McuSimulation drives its signal pins. Without USB power it does neither, unless
## CircuitSimulator finds a supply on the input that the JSON declares as "external_power".

const USB_POWER: StringName = &"usb_powered"

## Buttons on the board, see get_onboard_controls().
const RESET_BUTTON: StringName = &"reset"
const BOOT_BUTTON: StringName = &"boot"
## The pin that the BOOT button of a board connects to GND.
const BOOT_PINS: Dictionary = {
	"esp32_s3_devkitc": "GPIO0", "esp32_wroom_32": "GPIO0", "esp32_c3_supermini": "GPIO9_SCL",
}
## [center, size] in mm of the buttons on boards with a model file, measured on the model.
const MODEL_BUTTONS_MM: Dictionary = {
	"esp32_wroom_32": {
		RESET_BUTTON: [Vector3(-20.8, 11.1, -8.0), Vector3(4.6, 2.3, 3.4)],
		BOOT_BUTTON: [Vector3(-20.8, 11.1, 8.0), Vector3(4.6, 2.3, 3.4)],
	},
	"esp32_c3_supermini": {
		RESET_BUTTON: [Vector3(-2.0, 2.0, -2.8), Vector3(3.0, 2.0, 4.0)],
		BOOT_BUTTON: [Vector3(-2.0, 2.0, 2.8), Vector3(3.0, 2.0, 4.0)],
	},
}

## Arduino sketch, saved with the project. "" while the board has none.
var firmware_code: String = ""
## Extra tabs of the sketch in their order, see SketchTabs. Never hand out this list itself: a board and its
## copy must not share it. Saved with the project.
var firmware_tabs: Array[Dictionary] = []
## Whether a USB cable powers the board. Saved with the project.
var is_usb_powered: bool = true
## EEPROM of the board: address -> value of every byte that is not 255. The running sketch changes it in place. Saved with
## the project.
var eeprom: Dictionary = {}
## Flash and SRAM that the sketch takes, see ComponentInstance.get_memory_usage(). Not saved.
var memory_usage: Dictionary = {}
## How the board is powered, for the Inspector. "" while nothing is simulated.
var _power_text: String = ""
## Material of the LED that a sketch controls, or null when the look has none.
var led_material: StandardMaterial3D = null
var _led_off_color: Color
var _led_on_color: Color
var _led_energy: float = 0.0
## Button -> its cap, on boards that are drawn here.
var _button_caps: Dictionary = {}
## Button -> height of its cap while it is released.
var _button_rest_mm: Dictionary = {}
var _buttons: Array[Dictionary] = []
var _held_buttons: Dictionary = {}


func build_accents(parent: Node3D) -> void:
	ComponentFactory.add_category_accents(parent, data)


## Makes the material of the LED that a sketch controls. It is dark until get_led_level() lights it up.
func make_led(off_color: Color, on_color: Color, energy: float) -> StandardMaterial3D:
	led_material = StandardMaterial3D.new()
	led_material.roughness = 0.22
	_led_off_color = off_color
	_led_on_color = on_color
	_led_energy = energy
	_set_led(0.0)
	return led_material


## Brightness of that LED from 0.0 to 1.0. Only called while the board has power.
func get_led_level(_solution: CircuitSolution) -> float:
	return 0.0


func _set_led(level: float) -> void:
	if led_material == null:
		return
	led_material.albedo_color = _led_off_color.lerp(_led_on_color, level)
	led_material.emission_enabled = level > 0.0
	led_material.emission = _led_on_color
	led_material.emission_energy_multiplier = _led_energy * level


## Adds the cap of a tactile switch that BoardDetails.button() drew, and makes it a button to press.
func add_button(
	parent: Node3D, button: StringName, at_mm: Vector2, top_mm: float, size_mm: Vector2, color: Color
) -> void:
	var cap: MeshInstance3D = PartMesh.add_piece(
		parent, data, "%sButtonCap" % String(button).capitalize(),
		func(piece: PartMesh) -> void: BoardDetails.button_cap(piece, size_mm, PartMaterials.make(color, 0.5))
	)
	var rest_mm: float = top_mm + BoardDetails.BUTTON_HEIGHT_MM - BoardDetails.BUTTON_CAP_MM
	cap.position = Units.mm_v3(at_mm.x, rest_mm, at_mm.y)
	_button_caps[button] = cap
	_button_rest_mm[button] = rest_mm
	_add_button_zone(
		button, Vector3(at_mm.x, top_mm + BoardDetails.BUTTON_HEIGHT_MM * 0.5, at_mm.y),
		Vector3(size_mm.x, BoardDetails.BUTTON_HEIGHT_MM, size_mm.y)
	)


func _add_button_zone(button: StringName, center_mm: Vector3, size_mm: Vector3) -> void:
	_buttons.append({ "id": button, "center_mm": center_mm, "size_mm": size_mm })


func setup(instance: ComponentInstance) -> void:
	super(instance)
	var model_buttons: Dictionary = MODEL_BUTTONS_MM.get(data.id, {})
	for button: StringName in model_buttons:
		_add_button_zone(button, model_buttons[button][0], model_buttons[button][1])


func get_onboard_controls() -> Array[Dictionary]:
	var controls: Array[Dictionary] = []
	for button: Dictionary in _buttons:
		var control: Dictionary = button.duplicate()
		control["hint"] = (
			tr("RESET button: click to restart the sketch") if button["id"] == RESET_BUTTON
			else tr("BOOT button: hold to connect %s to GND") % String(BOOT_PINS[data.id]).get_slice("_", 0)
		)
		controls.append(control)
	return controls


func set_control_held(control_id: StringName, held: bool) -> void:
	if held:
		_held_buttons[control_id] = true
	else:
		_held_buttons.erase(control_id)
	if _button_caps.has(control_id):
		(_button_caps[control_id] as Node3D).position.y = Units.mm(
			float(_button_rest_mm[control_id]) - (BoardDetails.BUTTON_TRAVEL_MM if held else 0.0)
		)


func is_control_held(control_id: StringName) -> bool:
	return _held_buttons.has(control_id)


## The BOOT button is a switch between its pin and GND.
func get_live_pin_groups(_simulator: CircuitSimulator) -> Array[PackedStringArray]:
	if not is_control_held(BOOT_BUTTON):
		return []
	for pin: Dictionary in data.pins:
		if pin["type"] == CircuitGraph.TYPE_GND:
			return [PackedStringArray([BOOT_PINS[data.id], pin["id"]])]
	return []


## Why the board does not run its sketch when it starts or is reset, as a line for the Serial Monitor, or ""
## when it runs it.
func get_boot_message() -> String:
	return ""


func set_firmware_code(code: String) -> void:
	if code == firmware_code:
		return
	firmware_code = code
	set_memory_usage({})
	component.firmware_code_changed.emit(code)


func get_firmware_tabs() -> Array[Dictionary]:
	return firmware_tabs.duplicate(true)


func set_firmware_tabs(tabs: Array) -> void:
	if tabs == firmware_tabs:
		return
	firmware_tabs.assign(tabs.duplicate(true))
	set_memory_usage({})
	component.firmware_tabs_changed.emit()


## Replaces the content of the EEPROM. The dictionary itself stays, because a running sketch uses it.
func set_eeprom(bytes: Dictionary) -> void:
	if bytes == eeprom:
		return
	eeprom.clear()
	eeprom.merge(bytes)
	announce_eeprom()


func announce_eeprom() -> void:
	component.eeprom_changed.emit()


func set_memory_usage(usage: Dictionary) -> void:
	if usage == memory_usage:
		return
	memory_usage = usage
	component.memory_usage_changed.emit()


func get_value_spec(key: StringName) -> Dictionary:
	if key != USB_POWER:
		return {}
	return {
		"undo_label": "Toggle USB Power", "range": Vector2(0.0, 1.0), "changes_circuit": true,
		"is_toggle": true,
	}


func get_value(_key: StringName) -> float:
	return float(is_usb_powered)


func set_value(_key: StringName, value: float) -> void:
	is_usb_powered = value >= 0.5


func format_value(_key: StringName) -> String:
	return tr("ON") if is_usb_powered else tr("OFF")


## Lets a click bring up USB Power while simulating.
func is_live_selectable() -> bool:
	return true


func get_readouts() -> Dictionary:
	var text: String = _power_text
	if text.is_empty():
		text = tr("Not simulating")
	return { "BoardPowerLabel": text }


func get_snapshot() -> Dictionary:
	return {
		"firmware_code": firmware_code, "firmware_tabs": get_firmware_tabs(), USB_POWER: is_usb_powered,
		"eeprom": eeprom.duplicate(),
	}


func apply_snapshot(snapshot: Dictionary) -> void:
	set_firmware_code(String(snapshot["firmware_code"]))
	set_firmware_tabs(snapshot["firmware_tabs"])
	is_usb_powered = snapshot[USB_POWER]
	set_eeprom(snapshot["eeprom"])


## Sketch edits and what a sketch stores are not part of the Undo history, so bringing a board back must not revert them.
func update_snapshot(snapshot: Dictionary) -> void:
	snapshot["firmware_code"] = firmware_code
	snapshot["firmware_tabs"] = get_firmware_tabs()
	snapshot["eeprom"] = eeprom.duplicate()


func write_entry(entry: Dictionary) -> void:
	if not firmware_code.is_empty():
		entry["firmware_code"] = firmware_code
	if not firmware_tabs.is_empty():
		entry["firmware_tabs"] = get_firmware_tabs()
	if not is_usb_powered:
		entry["usb_powered"] = false
	if not eeprom.is_empty():
		# In order of the addresses, so that the same content always gives the same file
		var addresses: Array = eeprom.keys()
		addresses.sort()
		var bytes: Dictionary = {}
		for address: int in addresses:
			bytes[str(address)] = eeprom[address]
		entry["eeprom"] = bytes


func read_entry(entry: Dictionary) -> void:
	set_firmware_code(String(entry.get("firmware_code", "")))
	var tabs: Array[Dictionary] = []
	for tab: Dictionary in entry.get("firmware_tabs", []):
		tabs.append({ "name": tab["name"], "code": tab["code"] })
	set_firmware_tabs(tabs)
	is_usb_powered = entry.get("usb_powered", true)
	var bytes: Dictionary = {}
	var saved: Dictionary = entry.get("eeprom", {})
	for address: String in saved:
		if int(saved[address]) != McuRuntime.EEPROM_EMPTY:
			bytes[address.to_int()] = int(saved[address])
	set_eeprom(bytes)


static func validate_entry(entry: Dictionary, part: ComponentData) -> String:
	if entry.has("firmware_code") and not (entry["firmware_code"] is String):
		return "has a 'firmware_code' that is not text."
	if entry.has("firmware_tabs"):
		var tab_error: String = SketchTabs.validate(entry["firmware_tabs"])
		if not tab_error.is_empty():
			return tab_error
	if entry.has("usb_powered") and not (entry["usb_powered"] is bool):
		return Loc.t("has a 'usb_powered' that is not true or false.")
	if entry.has("eeprom"):
		if part != null and not part.is_mcu_board():
			return Loc.t("has 'eeprom' but is not a programmable board.")
		if not _is_valid_eeprom(entry["eeprom"], part):
			return Loc.t("has an 'eeprom' that is not a list of addresses with values from 0 to 255.")
	if part != null and not part.is_mcu_board():
		if entry.has("firmware_code"):
			return "has 'firmware_code' but is not a programmable board."
		if entry.has("firmware_tabs"):
			return Loc.t("has 'firmware_tabs' but is not a programmable board.")
		if entry.has("usb_powered"):
			return Loc.t("has 'usb_powered' but is not a programmable board.")
	return ""


static func _is_valid_eeprom(raw: Variant, part: ComponentData) -> bool:
	if not (raw is Dictionary):
		return false
	for address: Variant in raw:
		var value: Variant = raw[address]
		if (
			not (address is String) or not (address as String).is_valid_int() or (address as String).to_int() < 0
			or (part != null and (address as String).to_int() >= part.get_eeprom_bytes())
			or not is_finite_number(value) or float(value) != floorf(float(value))
			or float(value) < 0.0 or float(value) > McuRuntime.EEPROM_EMPTY
		):
			return false
	return true


func get_rails() -> Dictionary:
	return super() if data.get_sim_type() == "power_source" else {}


## Its rails count from its own GND pins.
func get_supply() -> Dictionary:
	return {}


func needs_external_power() -> bool:
	return not is_usb_powered


func reset_visuals() -> void:
	super()
	_power_text = ""
	_set_led(0.0)
	for button: StringName in _held_buttons.keys():
		set_control_held(button, false)


func evaluate(solution: CircuitSolution) -> void:
	var powered: bool = solution.is_board_powered(component.instance_id)
	set_indicator(powered)
	_set_led(get_led_level(solution) if powered else 0.0)
	if is_usb_powered:
		_power_text = tr("USB")
	elif powered:
		var pin_id: String = data.get_external_power()["pin"]
		_power_text = "%s %.2f V" % [pin_id, solution.get_pin_voltage(component, pin_id)]
	else:
		_power_text = tr("No power")


func cut_power(solution: CircuitSolution) -> void:
	set_indicator(solution.is_board_powered(component.instance_id), true)
	_set_led(0.0)
	_power_text = tr("Short circuit")
