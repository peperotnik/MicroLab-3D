class_name MultimeterPanel
extends PanelContainer
## Compact multimeter readout: mode selector, large reading, probe pins and Clear Probes.
## Display only; it reports user choices through signals.

signal mode_selected(mode: Multimeter.MeterMode)
signal clear_requested

const PANEL_WIDTH_PX: float = 400.0
const READOUT_COLOR := Color(0.99, 0.86, 0.56)
const CONTINUITY_COLOR := Color(0.32, 0.98, 0.56)
const RED_SWATCH := Color(0.95, 0.24, 0.22)
const BLACK_SWATCH := Color(0.02, 0.02, 0.03)
const NOT_PLACED_TEXT: String = "not placed"

var _title_label: Label
var _mode_buttons: Dictionary = {}
var _readout_label: Label
var _detail_label: Label
var _red_label: Label
var _black_label: Label
var _clear_button: Button
var _last_meter: Multimeter = null


func _init() -> void:
	name = "MultimeterPanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(PANEL_WIDTH_PX, 0.0)
	add_theme_stylebox_override(
		"panel", ThemeBuilder.make_card_box(14, 12)
	)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	add_child(rows)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	rows.add_child(header)
	var title := Label.new()
	title.text = tr("Multimeter")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 15)
	_title_label = title
	header.add_child(title)

	var group := ButtonGroup.new()
	_add_mode_button(header, group, Multimeter.MeterMode.VOLTAGE, tr("V DC"), tr("DC voltage: red minus black (simulation must be running)"))
	_add_mode_button(header, group, Multimeter.MeterMode.RESISTANCE, "Ω", tr("Resistance between the probes"))
	_add_mode_button(header, group, Multimeter.MeterMode.CONTINUITY, tr("CONT"), tr("Continuity: ON at 50 Ω or less"))

	var display := PanelContainer.new()
	display.add_theme_stylebox_override(
		"panel", ThemeBuilder.make_screen_box(12, 6)
	)
	rows.add_child(display)
	var display_rows := VBoxContainer.new()
	display_rows.add_theme_constant_override("separation", 0)
	display.add_child(display_rows)

	_readout_label = Label.new()
	_readout_label.name = "MultimeterReadout"
	_readout_label.text = Multimeter.TEXT_NO_READING
	_readout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_readout_label.add_theme_font_override("font", ThemeBuilder.build_monospace_font())
	_readout_label.add_theme_font_size_override("font_size", 38)
	display_rows.add_child(_readout_label)
	_detail_label = Label.new()
	_detail_label.name = "MultimeterDetail"
	_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_detail_label.add_theme_font_size_override("font_size", 13)
	_detail_label.add_theme_color_override("font_color", ThemeBuilder.SCREEN_MUTED)
	display_rows.add_child(_detail_label)

	_red_label = _add_probe_row(rows, "RedProbeLabel", RED_SWATCH)
	_black_label = _add_probe_row(rows, "BlackProbeLabel", BLACK_SWATCH)

	_clear_button = _make_button(tr("Clear Probes"), tr("Remove both probes (right-click or Esc)"))
	_clear_button.name = "ClearProbesButton"
	_clear_button.pressed.connect(func() -> void: clear_requested.emit())
	rows.add_child(_clear_button)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _title_label != null:
		retranslate()


func retranslate() -> void:
	if _title_label != null:
		_title_label.text = tr("Multimeter")
	var v_btn := _mode_buttons.get(Multimeter.MeterMode.VOLTAGE) as Button
	if v_btn != null:
		v_btn.text = tr("V DC")
		v_btn.tooltip_text = tr("DC voltage: red minus black (simulation must be running)")
	var r_btn := _mode_buttons.get(Multimeter.MeterMode.RESISTANCE) as Button
	if r_btn != null:
		r_btn.tooltip_text = tr("Resistance between the probes")
	var c_btn := _mode_buttons.get(Multimeter.MeterMode.CONTINUITY) as Button
	if c_btn != null:
		c_btn.text = tr("CONT")
		c_btn.tooltip_text = tr("Continuity: ON at 50 Ω or less")
	if _clear_button != null:
		_clear_button.text = tr("Clear Probes")
		_clear_button.tooltip_text = tr("Remove both probes (right-click or Esc)")
	if _last_meter != null:
		_last_meter.refresh()
		show_meter(_last_meter)


## Copies the meter's current state onto the panel.
func show_meter(meter: Multimeter) -> void:
	_last_meter = meter
	visible = meter.is_active()
	(_mode_buttons[meter.get_mode()] as Button).set_pressed_no_signal(true)
	for mode: Multimeter.MeterMode in _mode_buttons:
		if mode != meter.get_mode():
			(_mode_buttons[mode] as Button).set_pressed_no_signal(false)
	_readout_label.text = meter.get_reading_text()
	_readout_label.add_theme_color_override(
		"font_color", CONTINUITY_COLOR if meter.has_continuity() else READOUT_COLOR
	)
	_detail_label.text = meter.get_detail_text()
	_set_probe_text(_red_label, tr("Red (+)"), meter.get_red_label())
	_set_probe_text(_black_label, tr("Black (-)"), meter.get_black_label())
	_clear_button.disabled = not meter.has_red_probe() and not meter.has_black_probe()


func get_readout_text() -> String:
	return _readout_label.text


func get_red_text() -> String:
	return _red_label.text


func get_black_text() -> String:
	return _black_label.text


func get_mode_button(mode: Multimeter.MeterMode) -> Button:
	return _mode_buttons[mode] as Button


func get_clear_button() -> Button:
	return _clear_button


func _add_mode_button(
	parent: Control, group: ButtonGroup, mode: Multimeter.MeterMode, text: String, tip: String
) -> void:
	var btn: Button = _make_button(text, tip)
	btn.toggle_mode = true
	btn.button_group = group
	btn.pressed.connect(func() -> void: mode_selected.emit(mode))
	parent.add_child(btn)
	_mode_buttons[mode] = btn


static func _make_button(text: String, tip: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.tooltip_text = tip
	btn.focus_mode = Control.FOCUS_NONE
	ThemeBuilder.apply_compact_button(btn, 10, 5, 14)
	return btn


static func _add_probe_row(parent: Control, label_name: String, swatch: Color) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(12.0, 12.0)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.add_theme_stylebox_override(
		"panel", ThemeBuilder._make_box(swatch, ThemeBuilder.TEXT_MUTED, 1, 0, 0)
	)
	row.add_child(dot)
	var label := Label.new()
	label.name = label_name
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", 14)
	row.add_child(label)
	return label


static func _set_probe_text(label: Label, probe: String, pin_text: String) -> void:
	label.text = "%s: %s" % [probe, Loc.t(NOT_PLACED_TEXT) if pin_text.is_empty() else pin_text]
	label.add_theme_color_override(
		"font_color", ThemeBuilder.TEXT_MUTED if pin_text.is_empty() else ThemeBuilder.TEXT_PRIMARY
	)
