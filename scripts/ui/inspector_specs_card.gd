class_name InspectorSpecsCard
extends PanelContainer
## Card of the Inspector with what the data sheet of the selected part says: "Hardware Specs" of a board, with how full
## its memory is, or "Specs & Compatibility" of any other part. Below are a note about what the part must not be
## combined with, and what the running simulation has found wrong right now.

signal eeprom_clear_requested(component: ComponentInstance)

const BAR_HEIGHT_PX: float = 7.0

var _part: ComponentInstance = null
var _is_locked: bool = false

var _title: Label
var _rows: VBoxContainer
var _memory_box: VBoxContainer
var _memory_labels: Dictionary = {}
var _memory_bars: Dictionary = {}
var _compatible_title: Label
var _compatible_label: Label
var _notes_label: Label
var _restriction_note: PanelContainer
var _restriction_title: Label
var _restriction_label: Label
var _live_note: PanelContainer
var _live_label: Label
var _clear_eeprom_button: Button


func _init() -> void:
	name = "SpecsCard"
	add_theme_stylebox_override("panel", ThemeBuilder.make_inset_card_box(10, 8))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	add_child(column)

	_title = Label.new()
	_title.name = "SpecsTitle"
	ThemeBuilder.apply_title_font(_title)
	_title.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_NAME_FONT_SIZE)
	column.add_child(_title)

	_live_note = _make_note("LiveWarningNote", ThemeBuilder.DANGER_BG, ThemeBuilder.DANGER)
	_live_label = _make_text(_live_note.get_child(0), "LiveWarningLabel", ThemeBuilder.DANGER_TEXT)
	column.add_child(_live_note)

	_rows = VBoxContainer.new()
	_rows.name = "SpecRows"
	_rows.add_theme_constant_override("separation", 2)
	column.add_child(_rows)

	_memory_box = VBoxContainer.new()
	_memory_box.name = "MemoryBox"
	_memory_box.add_theme_constant_override("separation", 3)
	column.add_child(_memory_box)
	for kind: String in ["Flash", "Sram"]:
		_memory_labels[kind] = _make_text(_memory_box, kind + "UsageLabel", ThemeBuilder.TEXT_PRIMARY)
		var bar := ProgressBar.new()
		bar.name = kind + "UsageBar"
		bar.show_percentage = false
		bar.max_value = 1.0
		bar.step = 0.0
		bar.custom_minimum_size.y = BAR_HEIGHT_PX
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("background", ThemeBuilder.make_bar_box(ThemeBuilder.INSET))
		_memory_box.add_child(bar)
		_memory_bars[kind] = bar

	_compatible_title = _make_text(column, "CompatibleTitle", ThemeBuilder.TEXT_MUTED)
	_compatible_title.text = tr("Compatible Boards")
	_compatible_label = _make_text(column, "CompatibleLabel", ThemeBuilder.TEXT_PRIMARY)
	_notes_label = _make_text(column, "NotesLabel", ThemeBuilder.TEXT_MUTED)

	_restriction_note = _make_note("RestrictionNote", ThemeBuilder.AMBER_BG, ThemeBuilder.AMBER)
	var note_column: Node = _restriction_note.get_child(0)
	_restriction_title = _make_text(note_column, "RestrictionTitle", ThemeBuilder.AMBER_TEXT)
	_restriction_title.text = tr("Incompatible / Restrictions")
	_restriction_title.add_theme_font_override("font", ThemeBuilder.build_title_font())
	_restriction_label = _make_text(note_column, "RestrictionLabel", ThemeBuilder.AMBER_TEXT)
	column.add_child(_restriction_note)

	_clear_eeprom_button = Button.new()
	_clear_eeprom_button.name = "ClearEepromButton"
	_clear_eeprom_button.focus_mode = Control.FOCUS_NONE
	_clear_eeprom_button.custom_minimum_size.y = 26.0
	ThemeBuilder.apply_danger_button(_clear_eeprom_button, 8, 3, ThemeBuilder.PANEL_LABEL_FONT_SIZE)
	_clear_eeprom_button.pressed.connect(func() -> void: eeprom_clear_requested.emit(_part))
	column.add_child(_clear_eeprom_button)


static func _make_note(node_name: String, fill: Color, line: Color) -> PanelContainer:
	var note := PanelContainer.new()
	note.name = node_name
	note.add_theme_stylebox_override("panel", ThemeBuilder.make_row_box(fill, line, 3, 8, 5))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 1)
	note.add_child(column)
	return note


static func _make_text(parent: Node, node_name: String, color: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Without a width of its own, a wrapping label would first ask for the height of one word per line
	label.custom_minimum_size.x = HudLayout.SIDE_PANEL_WIDTH_PX - 90.0
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_META_FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _title != null:
		retranslate()


func retranslate() -> void:
	if _compatible_title != null:
		_compatible_title.text = tr("Compatible Boards")
	if _restriction_title != null:
		_restriction_title.text = tr("Incompatible / Restrictions")
	if is_instance_valid(_part):
		show_part(_part)
		show_memory(_part.get_memory_usage())


## Shows the part, or nothing when it has no specs. Returns whether there is something to show.
func show_part(part: ComponentInstance) -> bool:
	_part = part
	var data: ComponentData = part.component_data
	if data.specs.is_empty():
		return false
	var is_board: bool = part.is_mcu_board()
	_title.text = tr("Hardware Specs") if is_board else tr("Specs & Compatibility")
	for row: Node in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	for entry: Array in _get_board_rows(data) if is_board else _get_part_rows(data):
		_add_row(entry[0], entry[1], entry[2])
	_show_text(_compatible_label, tr(String(data.specs.get("compatible_boards", ""))))
	_compatible_title.visible = _compatible_label.visible
	_show_text(_notes_label, tr(String(data.specs.get("notes", ""))))
	_restriction_label.text = data.get_restrictions()
	_restriction_note.visible = not _restriction_label.text.is_empty()
	refresh_eeprom()
	return true


## [name of the label, title, value]
func _get_board_rows(data: ComponentData) -> Array[Array]:
	var specs: Dictionary = data.specs
	var rows: Array[Array] = []
	if specs.has("mcu"):
		rows.append(["SpecMcu", tr("MCU"), specs["mcu"]])
	if specs.has("arch"):
		rows.append(["SpecArch", tr("Core"), tr(String(specs["arch"]))])
	if specs.has("clock_mhz"):
		rows.append(["SpecClock", tr("Clock"), tr("%d MHz") % specs["clock_mhz"]])
	var memory: PackedStringArray = []
	for key: String in ["flash_kb", "sram_kb"]:
		if specs.has(key):
			memory.append(ComponentData.format_kb(specs[key]))
	if memory.size() == 2:
		rows.append(["SpecMemory", tr("Flash / SRAM"), " / ".join(memory)])
	if data.get_eeprom_bytes() > 0:
		@warning_ignore("integer_division")
		rows.append(["SpecEeprom", tr("EEPROM"), ComponentData.format_kb(data.get_eeprom_bytes() / ComponentData.KB)])
	var logic: String = ComponentData.format_volts(data.get_logic_v())
	if specs.has("adc_bits"):
		logic += " · " + tr("%d-bit ADC") % specs["adc_bits"]
	rows.append(["SpecLogic", tr("Logic"), logic])
	if specs.has("max_pin_ma"):
		var current: String = tr("%d mA/pin") % specs["max_pin_ma"]
		if specs.has("max_total_ma"):
			current += " · " + tr("%d mA total") % specs["max_total_ma"]
		rows.append(["SpecCurrent", tr("Current"), current])
	if not data.get_pwm_pins().is_empty():
		rows.append(["SpecPwm", tr("PWM Pins"), ", ".join(data.get_pwm_pins().map(str))])
	if specs.has("vin_min_v"):
		rows.append(["SpecVin", tr("VIN"), tr("%s–%sV") % [
			ComponentData.format_number(specs["vin_min_v"]), ComponentData.format_number(specs["vin_max_v"]),
		]])
	return rows


func _get_part_rows(data: ComponentData) -> Array[Array]:
	var rows: Array[Array] = []
	if data.specs.has("type"):
		rows.append(["SpecType", tr("Type"), tr(String(data.specs["type"]))])
	if data.specs.has("hfe"):
		rows.append(["SpecGain", tr("Gain (hFE)"), str(data.specs["hfe"])])
	for entry: Array in _get_switching_rows(data.specs):
		rows.append(entry)
	if data.specs.has("voltage_v"):
		rows.append(["SpecSupplyVoltage", tr("Voltage"), ComponentData.format_volts(data.specs["voltage_v"])])
	if data.specs.has("v_range_v"):
		rows.append(["SpecVoltageRange", tr("Voltage"), tr(String(data.specs["v_range_v"]))])
	if data.specs.has("i_limit_range_a"):
		rows.append(["SpecCurrentRange", tr("Current Limit"), tr(String(data.specs["i_limit_range_a"]))])
	if data.specs.has("r_internal_ohm"):
		rows.append(["SpecInternalResistance", tr("Internal Resistance"), tr("%s Ω") % String.num(data.specs["r_internal_ohm"], 2)])
	if data.specs.get("floating_output", false):
		rows.append(["SpecFloating", tr("Output"), tr("Floating (no GND)")])
	if data.specs.get("cc_cv_protection", false):
		rows.append(["SpecProtection", tr("Protection"), tr("Current limit (CC/CV)")])
	if data.specs.has("r_int_ohm"):
		rows.append(["SpecInternalResistance", tr("Internal Resistance"), tr("%s Ω") % String.num(data.specs["r_int_ohm"], 2)])
	if data.specs.has("forward_v"):
		rows.append(["SpecForwardVoltage", tr("Forward Voltage"), ComponentData.format_volts(data.specs["forward_v"])])
	if data.specs.has("max_current_ma"):
		rows.append(["SpecMaxCurrent", tr("Max Current"), tr("%d mA") % data.specs["max_current_ma"]])
	if data.specs.has("v_max_v"):
		rows.append(["SpecMaxVoltage", tr("Max Voltage"), ComponentData.format_volts(data.specs["v_max_v"])])
	if data.specs.has("v_reverse_max_v"):
		rows.append(["SpecReverseVoltage", tr("Max Reverse Voltage"), ComponentData.format_volts(data.specs["v_reverse_max_v"])])
	if data.specs.has("polarized"):
		rows.append(["SpecPolarity", tr("Polarity"), tr("Polarized") if data.specs["polarized"] else tr("None")])
	if data.specs.has("esr_ohm"):
		rows.append(["SpecEsr", tr("Series Resistance (ESR)"), tr("%s Ω") % String.num(data.specs["esr_ohm"], 2)])
	if data.specs.has("vcc_min_v"):
		rows.append(["SpecVoltage", tr("Operating Voltage"), data.get_supply_range_text()])
	if data.specs.has("signal_out_v"):
		rows.append(["SpecSignal", tr("Signal Out"), tr("up to %s") % ComponentData.format_volts(data.specs["signal_out_v"])])
	if data.specs.has("interface"):
		rows.append(["SpecInterface", tr("Interface"), tr(String(data.specs["interface"]))])
	if data.specs.has("sram_overhead_bytes"):
		rows.append(["SpecSram", tr("Board SRAM"), tr("%s bytes") % McuMemory.format_bytes(data.specs["sram_overhead_bytes"])])
	return rows


## Limits and voltages of transistors, MOSFETs and relays. V, mA and so on are the same in every language.
func _get_switching_rows(specs: Dictionary) -> Array[Array]:
	const FORMATS: Dictionary = {
		"v_be_v": ["SpecBaseVoltage", "%s V"], "v_ce_sat_v": ["SpecSaturation", "%s V"],
		"v_gs_th_v": ["SpecThreshold", "%s V"], "r_ds_on_ohm": ["SpecOnResistance", "%s Ω"],
		"coil_v": ["SpecCoilVoltage", "%s V"], "coil_ohm": ["SpecCoilResistance", "%s Ω"],
		"switch_ms": ["SpecSwitchTime", "%s ms"], "max_contact_a": ["SpecMaxContact", "%s A"],
		"max_collector_ma": ["SpecMaxCollector", "%s mA"], "max_drain_a": ["SpecMaxDrain", "%s A"],
		"v_ceo_max_v": ["SpecMaxCollectorVoltage", "%s V"], "v_ds_max_v": ["SpecMaxDrainVoltage", "%s V"],
		"max_power_mw": ["SpecMaxPower", "%s mW"],
	}
	var titles: Dictionary = {
		"v_be_v": tr("Base Voltage (V_BE)"), "v_ce_sat_v": tr("Saturation (V_CE)"), "v_gs_th_v": tr("Gate Threshold"),
		"r_ds_on_ohm": tr("On Resistance"), "coil_v": tr("Coil Voltage"), "coil_ohm": tr("Coil Resistance"),
		"switch_ms": tr("Switching Time"), "max_contact_a": tr("Max Contact Current"), "max_collector_ma": tr("Max Collector Current"),
		"max_drain_a": tr("Max Drain Current"), "v_ceo_max_v": tr("Max Voltage (V_CE)"), "v_ds_max_v": tr("Max Voltage (V_DS)"),
		"max_power_mw": tr("Max Power"),
	}
	var rows: Array[Array] = []
	for key: String in FORMATS:
		if specs.has(key):
			rows.append([FORMATS[key][0], titles[key], tr(FORMATS[key][1]) % String.num(specs[key], 2).trim_suffix(".0")])
	return rows


func _add_row(label_name: String, title: String, value: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_rows.add_child(row)
	var title_label := Label.new()
	title_label.text = title
	title_label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_META_FONT_SIZE)
	title_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_MUTED)
	row.add_child(title_label)
	var label := Label.new()
	label.name = label_name
	label.text = value
	label.tooltip_text = value
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_override("font", ThemeBuilder.build_monospace_font())
	label.add_theme_font_size_override("font_size", ThemeBuilder.PANEL_META_FONT_SIZE)
	row.add_child(label)


static func _show_text(label: Label, text: String) -> void:
	label.text = text
	label.visible = not text.is_empty()


## `usage` comes from McuMemory.measure() and is {} while the sketch has not been compiled since its last change.
func show_memory(usage: Dictionary) -> void:
	_memory_box.visible = not usage.is_empty()
	if usage.is_empty():
		return
	_show_usage("Flash", tr("Flash"), usage["flash_bytes"], usage["flash_max"], false)
	_show_usage("Sram", tr("SRAM"), usage["sram_bytes"], usage["sram_max"], true)


func _show_usage(kind: String, title: String, bytes: int, most: int, warns_early: bool) -> void:
	var ratio: float = float(bytes) / float(most)
	(_memory_labels[kind] as Label).text = tr("%s %d%% · %s of %s bytes") % [
		title, McuMemory.to_percent(ratio), McuMemory.format_bytes(bytes), McuMemory.format_bytes(most),
	]
	var color: Color = ThemeBuilder.SUCCESS
	if ratio > 1.0:
		color = ThemeBuilder.TERRACOTTA
	elif warns_early and ratio > McuMemory.LOW_SRAM_RATIO:
		color = ThemeBuilder.AMBER
	var bar: ProgressBar = _memory_bars[kind]
	bar.value = minf(ratio, 1.0)
	bar.add_theme_stylebox_override("fill", ThemeBuilder.make_bar_box(color))


## What CompatibilityChecker says about this part while the simulation runs.
func show_warnings(warnings: Array[Dictionary]) -> void:
	var lines: Array = warnings.map(func(warning: Dictionary) -> String: return warning["message"])
	var text: String = "\n".join(lines)
	_live_note.visible = not text.is_empty()
	if text != _live_label.text:
		_live_label.text = text


func refresh_eeprom() -> void:
	if not is_instance_valid(_part):
		return
	var count: int = _part.get_eeprom().size()
	_clear_eeprom_button.visible = count > 0
	_clear_eeprom_button.text = tr("Clear EEPROM (%s B)") % McuMemory.format_bytes(count)
	_clear_eeprom_button.disabled = _is_locked
	_clear_eeprom_button.tooltip_text = (
		tr("Stop the simulation (P) to clear the EEPROM") if _is_locked
		else tr("Set every byte back to 255 (Ctrl+Z restores them)")
	)


func set_locked(is_locked: bool) -> void:
	_is_locked = is_locked
	refresh_eeprom()


func get_clear_eeprom_button() -> Button:
	return _clear_eeprom_button
