class_name OscilloscopePanel
extends PanelContainer
## Window of the oscilloscope: the screen, and beside it one row for each channel, a card with the settings and numbers of the selected
## channel, and REF. Time, trigger, cursors and math are below. It can be dragged by its header and folded up to it. It never leaves the
## space that the HUD gives it with set_free_space().
## The settings go straight to the Oscilloscope. Clipping probes and closing are up to the workshop.

## The next click on a pin is for this Oscilloscope.Probe.
signal clip_requested(probe: int)
signal close_requested
## It was folded up or unfolded, or got another row.
signal height_changed

const COLUMN_WIDTH_PX: float = 226.0
## Room for the pin in a row, in the card and beside REF.
const ROW_PIN_WIDTH_PX: float = 86.0
const CARD_PIN_WIDTH_PX: float = 100.0
const PAD_PX: int = 8
const GAP_PX: int = 6
const FONT_SIZE: int = 12
const SMALL_FONT_SIZE: int = 11
const LEVEL_STEP_V: float = 0.05
## The screen follows the samples this often, and the numbers less often, so that they can be read.
const DRAW_INTERVAL_SEC: float = 1.0 / 40.0
const NUMBERS_INTERVAL_SEC: float = 0.12
const NUMBERS_PER_SCREEN: float = 0.025
const NO_VALUE_TEXT: String = "--"
const NOT_CLIPPED_TEXT: String = "not clipped"
const TARGET_TEXT: String = "click a pin…"
const MODE_TEXTS: Dictionary = { Oscilloscope.AUTO: "Auto", Oscilloscope.NORMAL: "Normal", Oscilloscope.SINGLE: "Single" }
const EDGE_TEXTS: Dictionary = { Oscilloscope.RISING: "↗", Oscilloscope.FALLING: "↘" }
## Channel colors that can be read on paper.
const PAPER_COLORS: Array[Color] = [Color("#a86f00"), Color("#0c7a7f"), Color("#b82e58"), Color("#4f7d12"), Color("#23211e")]
const MEASUREMENTS: Array[Array] = [
	["min_v", "Vmin"], ["max_v", "Vmax"], ["vpp_v", "Vpp"], ["avg_v", "Vavg"], ["hz", "Freq"], ["period_sec", "Period"], ["duty", "Duty"],
]


## Row of one channel. A click selects it for the card.
class ChannelRow:
	extends RefCounted
	var select_button: Button = null
	var on_button: Button = null
	var pin_label: Label = null
	var volts_label: Label = null


## Pin and buttons of a probe: of the selected channel or of REF.
class ProbeControls:
	extends RefCounted
	var name_label: Label = null
	var pin_label: Label = null
	var clip_button: Button = null
	var clear_button: Button = null


var _scope: Oscilloscope = null
var _screen := OscilloscopeScreen.new()
var _rows: Array[ChannelRow] = []
var _card: ProbeControls
var _card_box: StyleBoxFlat
var _reference: ProbeControls
var _volts_label: Label
var _volts_minus: Button
var _volts_plus: Button
var _coupling_button: Button
## Key in Oscilloscope.get_measurements() -> Label.
var _values: Dictionary = {}
var _title_label: Label
var _measurement_captions: Array[Array] = []
var _bar_captions: Array[Array] = []
var _status_label: Label
var _run_button: Button
var _auto_button: Button
var _collapse_button: Button
var _close_button: Button
var _body: VBoxContainer
var _header: Control
var _time_label: Label
var _time_minus: Button
var _time_plus: Button
var _source_button: Button
var _edge_button: Button
var _mode_button: Button
var _level_spin: SpinBox
var _time_cursors_button: Button
var _volt_cursors_button: Button
var _math_button: Button
var _bus_toggle_button: Button
var _bus_bar: HBoxContainer
var _bus_protocol_buttons: Dictionary = {}
var _bus_divider: Control
var _bus_channels_row: HBoxContainer
## Role -> Button for active protocol channel selectors ("SDA", "SCL", "SCK", "MOSI", "MISO", "CS", "LINE").
var _bus_channel_buttons: Dictionary = {}
var _bus_baud_button: Button
var _bus_bar_expanded: bool = false

var _is_collapsed: bool = false
## Where the user put it. It goes back there when there is room again.
var _wanted_px := Vector2(HudLayout.MARGIN_PX, HudLayout.PANEL_TOP_PX)
var _free_right_px: float = HudLayout.MARGIN_PX
var _free_bottom_px: float = HudLayout.DOCK_SPACE_PX
var _is_dragging: bool = false
var _drag_offset_px := Vector2.ZERO
var _last_height_px: float = 0.0
var _drawn_revision: int = -1
var _draw_wait_sec: float = 0.0
var _numbers_wait_sec: float = 0.0


func _init() -> void:
	name = "OscilloscopePanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", ThemeBuilder.make_panel_frame())
	var frame := VBoxContainer.new()
	frame.name = "Frame"
	frame.add_theme_constant_override("separation", 0)
	add_child(frame)
	_build_header(frame)

	var margin := MarginContainer.new()
	margin.name = "BodyMargin"
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, PAD_PX)
	frame.add_child(margin)
	_body = VBoxContainer.new()
	_body.name = "Body"
	_body.add_theme_constant_override("separation", GAP_PX)
	margin.add_child(_body)
	var columns := HBoxContainer.new()
	columns.name = "Columns"
	columns.add_theme_constant_override("separation", PAD_PX)
	_body.add_child(columns)
	var bezel := PanelContainer.new()
	bezel.name = "Bezel"
	bezel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	bezel.add_theme_stylebox_override("panel", ThemeBuilder.make_screen_box(3, 3))
	columns.add_child(bezel)
	bezel.add_child(_screen)
	var column := VBoxContainer.new()
	column.name = "Channels"
	column.custom_minimum_size.x = COLUMN_WIDTH_PX
	column.add_theme_constant_override("separation", GAP_PX)
	columns.add_child(column)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.add_theme_constant_override("separation", 3)
	column.add_child(rows)
	for channel: int in range(Oscilloscope.CHANNEL_COUNT):
		_rows.append(_build_row(rows, channel))
	_build_card(column)
	_build_reference(column)
	_build_bar(_body)
	_build_bus_bar(_body)


func _ready() -> void:
	SoundEffects.connect_buttons(self)
	get_viewport().size_changed.connect(func() -> void: _place.call_deferred())
	minimum_size_changed.connect(_on_minimum_size_changed)
	visibility_changed.connect(_on_visibility_changed)
	_place()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _title_label != null:
		retranslate()


func retranslate() -> void:
	if _title_label != null:
		_title_label.text = tr("Oscilloscope")
	if _run_button != null:
		var is_running: bool = _scope.is_running() if _scope != null else (not _run_button.button_pressed)
		_run_button.text = tr("Stop") if is_running else tr("Run")
		_run_button.tooltip_text = tr("Freeze the picture, or start a new recording")
	if _auto_button != null:
		_auto_button.text = tr("Auto")
		_auto_button.tooltip_text = tr("Fit the traces and the trigger level to the signals")
	if _collapse_button != null:
		_collapse_button.tooltip_text = tr("Unfold the window") if _is_collapsed else tr("Fold up the window")
	if _close_button != null:
		_close_button.tooltip_text = tr("Close the oscilloscope. Its probes stay on their pins (O)")
	for row: ChannelRow in _rows:
		row.on_button.tooltip_text = tr("Show or hide the trace")
	for pair: Array in _measurement_captions:
		(pair[0] as Label).text = tr(String(pair[1]))
	for pair: Array in _bar_captions:
		(pair[0] as Label).text = tr(String(pair[1]))
	if _card != null and _card.clip_button != null:
		_card.clip_button.text = tr("Clip")
	if _reference != null and _reference.clip_button != null:
		_reference.clip_button.text = tr("Clip")
	if _coupling_button != null:
		_coupling_button.tooltip_text = tr("DC shows the whole voltage, AC only what moves around its average")
	if _source_button != null:
		_source_button.tooltip_text = tr("Channel that triggers. Click for the next one")
	if _edge_button != null:
		_edge_button.tooltip_text = tr("Trigger on a rising or a falling edge")
	if _mode_button != null:
		_mode_button.tooltip_text = tr(
			"Auto: also runs without a trigger\nNormal: keeps the last triggered picture\nSingle: takes one picture and stops"
		)
	if _level_spin != null:
		_level_spin.tooltip_text = tr("Trigger level")
	if _time_cursors_button != null:
		_time_cursors_button.text = tr("T1 T2")
		_time_cursors_button.tooltip_text = tr("Measure the time between two dashed lines on the screen")
	if _volt_cursors_button != null:
		_volt_cursors_button.text = tr("V1 V2")
		_volt_cursors_button.tooltip_text = tr("Measure the voltage between two dashed lines, on the scale of the selected channel")
	if _math_button != null:
		_math_button.text = tr("Math")
		_math_button.tooltip_text = tr("Show CH1 − CH2 as a trace of its own, on the scale of CH1")
	if _bus_toggle_button != null:
		_bus_toggle_button.tooltip_text = tr("Show or hide the live I2C / SPI / UART bus decoder")
		_refresh_bus_toggle_label()
	for proto: String in _bus_protocol_buttons:
		var btn: Button = _bus_protocol_buttons[proto]
		if proto == LiveBusDecoder.PROTOCOL_OFF:
			btn.text = tr("Off")
			btn.tooltip_text = tr("Disable live bus protocol decoding")
		else:
			btn.tooltip_text = tr("Decode live %s frames on the selected channels") % proto
	for role: String in _bus_channel_buttons:
		(_bus_channel_buttons[role] as Button).tooltip_text = tr("Channel for %s line. Click to cycle CH1–CH4") % role
	if _bus_baud_button != null:
		_bus_baud_button.tooltip_text = tr("UART baud rate for decoding. Click to cycle")
	if _scope != null and visible:
		show_scope(_scope)


## Copies the settings, the probes and the picture onto the window.
func show_scope(scope: Oscilloscope) -> void:
	_scope = scope
	visible = scope.is_open()
	if not visible:
		return
	_run_button.text = tr("Stop") if scope.is_running() else tr("Run")
	_run_button.set_pressed_no_signal(scope.is_running())
	_time_label.text = format_time(scope.get_time_per_div_sec())
	_time_minus.disabled = scope.get_time_per_div_sec() <= Oscilloscope.TIMES_PER_DIV_SEC[0]
	_time_plus.disabled = scope.get_time_per_div_sec() >= Oscilloscope.TIMES_PER_DIV_SEC[-1]
	_source_button.text = Oscilloscope.PROBE_NAMES[scope.get_trigger_source()]
	_edge_button.text = EDGE_TEXTS[scope.get_trigger_edge()]
	_mode_button.text = tr(MODE_TEXTS[scope.get_trigger_mode()])
	if not _level_spin.get_line_edit().has_focus():
		_level_spin.set_value_no_signal(scope.get_trigger_level_v())
	_time_cursors_button.set_pressed_no_signal(scope.has_time_cursors())
	_volt_cursors_button.set_pressed_no_signal(scope.has_volt_cursors())
	_math_button.set_pressed_no_signal(scope.has_math())
	for channel: int in range(Oscilloscope.CHANNEL_COUNT):
		_show_row(channel)
	_show_card()
	_show_probe(_reference, Oscilloscope.Probe.REF)
	_show_bus_bar()
	refresh()


## Draws the newest samples. While the window is open this happens by itself.
func refresh() -> void:
	if _scope == null:
		return
	_drawn_revision = _scope.get_revision()
	_draw_wait_sec = 0.0
	_screen.show_scope(_scope, _get_message())
	_refresh_numbers()


func is_collapsed() -> bool:
	return _is_collapsed


## Leaves only the header.
func set_collapsed(collapsed: bool) -> void:
	if _is_collapsed == collapsed:
		return
	_is_collapsed = collapsed
	(_body.get_parent() as Control).visible = not collapsed
	_collapse_button.icon = IconFactory.make_icon(IconFactory.EXPAND if collapsed else IconFactory.RESTORE, 14)
	_collapse_button.tooltip_text = tr("Unfold the window") if collapsed else tr("Fold up the window")
	_place()
	height_changed.emit()


## Height that it needs above the code editor.
func get_full_height_px() -> float:
	return get_combined_minimum_size().y


## Kept free at the right edge and the bottom of the window, for the side panels, the code editor and the dock.
func set_free_space(right_px: float, bottom_px: float) -> void:
	_free_right_px = right_px
	_free_bottom_px = bottom_px
	_place()


func move_to_px(place_px: Vector2) -> void:
	_wanted_px = place_px
	_place()


func get_screen() -> OscilloscopeScreen:
	return _screen


func get_row(channel: int) -> ChannelRow:
	return _rows[channel]


## Those of the selected channel.
func get_card() -> ProbeControls:
	return _card


func get_reference() -> ProbeControls:
	return _reference


## A number of the selected channel, see MEASUREMENTS.
func get_value_text(key: String) -> String:
	return (_values[key] as Label).text


func get_volts_label() -> Label:
	return _volts_label


## One step down and one up.
func get_volts_buttons() -> Array[Button]:
	return [_volts_minus, _volts_plus]


func get_coupling_button() -> Button:
	return _coupling_button


func get_time_cursors_button() -> Button:
	return _time_cursors_button


func get_volt_cursors_button() -> Button:
	return _volt_cursors_button


func get_math_button() -> Button:
	return _math_button


func get_bus_toggle_button() -> Button:
	return _bus_toggle_button


func get_bus_bar() -> HBoxContainer:
	return _bus_bar


func get_bus_protocol_button(protocol: String) -> Button:
	return _bus_protocol_buttons.get(protocol) as Button


func is_bus_bar_expanded() -> bool:
	return _bus_bar_expanded


func set_bus_bar_expanded(expanded: bool) -> void:
	if _bus_bar_expanded == expanded:
		return
	_bus_bar_expanded = expanded
	if _bus_bar != null:
		_bus_bar.visible = expanded
	if _bus_toggle_button != null:
		_bus_toggle_button.set_pressed_no_signal(expanded)
	_place()
	height_changed.emit()


## Headless inspection getter for live bus decoder state and UI layout state.
func get_bus_decoder_state() -> Dictionary:
	var state: Dictionary = _scope.get_bus_decoder_state() if _scope != null else {
		"protocol": LiveBusDecoder.PROTOCOL_OFF, "active": false, "bindings": {},
		"baud_rate": 0, "event_count": 0, "annotation_count": 0,
		"visible_annotations": [], "all_annotations": [],
	}
	state["expanded"] = _bus_bar_expanded
	return state


func get_header() -> Control:
	return _header


func get_run_button() -> Button:
	return _run_button


func get_auto_button() -> Button:
	return _auto_button


func get_collapse_button() -> Button:
	return _collapse_button


func get_close_button() -> Button:
	return _close_button


## One step down and one up.
func get_time_buttons() -> Array[Button]:
	return [_time_minus, _time_plus]


func get_source_button() -> Button:
	return _source_button


func get_edge_button() -> Button:
	return _edge_button


func get_mode_button() -> Button:
	return _mode_button


func get_level_spin() -> SpinBox:
	return _level_spin


func get_status_text() -> String:
	return _status_label.text


func get_time_text() -> String:
	return _time_label.text


## Such as "200 µs", "50 ms" or "−1.5 ms".
static func format_time(sec: float) -> String:
	if absf(sec) >= 0.9999:
		return "%s s" % _format_number(sec)
	if absf(sec) >= 0.0009999:
		return "%s ms" % _format_number(sec * 1000.0)
	return "%s µs" % _format_number(sec * 1000000.0)


## Such as "490 Hz" or "38 kHz".
static func format_frequency(hz: float) -> String:
	if hz >= 999.95:
		return "%s kHz" % _format_number(hz * 0.001)
	return "%s Hz" % String.num(hz, 1 if hz >= 99.95 else 2).trim_suffix(".0")


## One of the values of ScopeMeter.measure() or Oscilloscope.get_cursor_values(). "--" for one that is missing or NAN.
static func format_measurement(key: String, values: Dictionary) -> String:
	var value: float = values.get(key, NAN)
	if is_nan(value):
		return NO_VALUE_TEXT
	match key:
		"hz":
			return format_frequency(value)
		"period_sec":
			return format_time(value)
		"duty":
			return "%.1f %%" % (value * 100.0)
	return Multimeter.format_voltage(value)


static func _format_number(value: float) -> String:
	return String.num(value, 2).trim_suffix(".0")


# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	if _scope == null or not visible or _is_collapsed:
		return
	_draw_wait_sec += delta
	_numbers_wait_sec += delta
	var is_old: bool = _scope.get_revision() != _drawn_revision or not _scope.get_view().is_complete
	if is_old and _draw_wait_sec >= DRAW_INTERVAL_SEC:
		_drawn_revision = _scope.get_revision()
		_draw_wait_sec = 0.0
		_screen.show_scope(_scope, _get_message())
		# 10,000 samples take a while to add up, and change little
		if _numbers_wait_sec >= maxf(NUMBERS_INTERVAL_SEC, _scope.get_span_sec() * NUMBERS_PER_SCREEN):
			_refresh_numbers()


func _refresh_numbers() -> void:
	_numbers_wait_sec = 0.0
	_status_label.text = _scope.get_status_text()
	var measured: Dictionary = _scope.get_measurements(_scope.get_selected_channel())
	for key: String in _values:
		(_values[key] as Label).text = format_measurement(key, measured)
	_screen.refresh_numbers()


func _show_row(channel: int) -> void:
	var row: ChannelRow = _rows[channel]
	var settings: Oscilloscope.Channel = _scope.channels[channel]
	var is_target: bool = _scope.get_target() == channel
	var pin_text: String = _scope.get_pin_label(channel)
	row.pin_label.text = tr(TARGET_TEXT) if is_target else _shorten(pin_text, row.pin_label, ROW_PIN_WIDTH_PX)
	if pin_text.is_empty() and not is_target:
		row.pin_label.text = tr(NOT_CLIPPED_TEXT)
	row.pin_label.add_theme_color_override("font_color", ThemeBuilder.ACCENT_TEXT if is_target else (
		ThemeBuilder.TEXT_MUTED if pin_text.is_empty() else ThemeBuilder.TEXT_PRIMARY
	))
	row.volts_label.text = "%s V" % _format_number(settings.volts_per_div)
	row.select_button.set_pressed_no_signal(_scope.get_selected_channel() == channel)
	row.select_button.tooltip_text = pin_text if not pin_text.is_empty() else tr("Show the settings of %s") % Oscilloscope.PROBE_NAMES[channel]
	row.on_button.set_pressed_no_signal(settings.enabled)
	row.on_button.text = tr("On") if settings.enabled else tr("Off")


func _show_card() -> void:
	var channel: int = _scope.get_selected_channel()
	var settings: Oscilloscope.Channel = _scope.channels[channel]
	_card_box.border_color = PAPER_COLORS[channel]
	_card.name_label.text = Oscilloscope.PROBE_NAMES[channel]
	_card.name_label.add_theme_color_override("font_color", PAPER_COLORS[channel])
	_show_probe(_card, channel)
	_volts_label.text = tr("%s V/div") % _format_number(settings.volts_per_div)
	_volts_minus.disabled = settings.volts_per_div <= Oscilloscope.VOLTS_PER_DIV[0]
	_volts_plus.disabled = settings.volts_per_div >= Oscilloscope.VOLTS_PER_DIV[-1]
	_coupling_button.text = settings.coupling


func _show_probe(controls: ProbeControls, probe: int) -> void:
	var pin_text: String = _scope.get_pin_label(probe)
	var is_attached: bool = not pin_text.is_empty()
	if not is_attached:
		pin_text = tr("Auto GND") if probe == Oscilloscope.Probe.REF else tr(NOT_CLIPPED_TEXT)
	controls.pin_label.text = _shorten(pin_text, controls.pin_label, CARD_PIN_WIDTH_PX) if is_attached else pin_text
	controls.pin_label.tooltip_text = pin_text
	controls.pin_label.add_theme_color_override("font_color", ThemeBuilder.TEXT_PRIMARY if is_attached else ThemeBuilder.TEXT_MUTED)
	controls.clip_button.set_pressed_no_signal(_scope.get_target() == probe)
	controls.clip_button.tooltip_text = tr("Clip %s to the next pin you click. Again: stop") % Oscilloscope.PROBE_NAMES[probe]
	controls.clear_button.disabled = not is_attached
	controls.clear_button.tooltip_text = tr("Take %s off its pin") % Oscilloscope.PROBE_NAMES[probe]


## Cuts the name of the component, never the pin behind it.
static func _shorten(text: String, label: Label, width_px: float) -> String:
	var font: Font = label.get_theme_font("font")
	var font_size: int = label.get_theme_font_size("font_size")
	var dot: int = text.rfind(".")
	var split: int = dot
	var shorter: String = text
	while split > 1 and font.get_string_size(shorter, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x > width_px:
		split -= 1
		shorter = text.left(split).rstrip(" (") + "…" + text.substr(dot)
	return shorter


## What to do next, while there is nothing to see.
func _get_message() -> String:
	var has_probe: bool = false
	for channel: int in range(Oscilloscope.CHANNEL_COUNT):
		has_probe = has_probe or _scope.is_attached(channel)
	if not has_probe:
		return tr("Click a pin to clip %s to it") % Oscilloscope.PROBE_NAMES[
			_scope.get_target() if _scope.get_target() >= 0 else _scope.get_selected_channel()
		]
	if _scope.get_status_text() == tr("IDLE"):
		return tr("Start the simulation (P) to see a trace")
	if _scope.get_trigger_mode() == Oscilloscope.NORMAL and _scope.is_running():
		return tr("Waiting for a trigger")
	return ""


## Lanes and readouts below the grid make it higher.
func _on_minimum_size_changed() -> void:
	_place()
	if visible and get_full_height_px() != _last_height_px:
		_last_height_px = get_full_height_px()
		height_changed.emit()


func _on_visibility_changed() -> void:
	_is_dragging = false
	_place()


# ---------------------------------------------------------------------------
# Place
# ---------------------------------------------------------------------------
func _place() -> void:
	if not is_inside_tree():
		return
	size = get_combined_minimum_size()
	var end_px: Vector2 = get_viewport_rect().size - Vector2(_free_right_px, _free_bottom_px) - size
	var start_px := Vector2(HudLayout.MARGIN_PX, HudLayout.PANEL_TOP_PX)
	position = _wanted_px.clamp(start_px, end_px.max(start_px)).round()


func _on_header_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed and button.double_click:
			set_collapsed(not _is_collapsed)
		_is_dragging = button.pressed
		_drag_offset_px = button.global_position - position
		_header.accept_event()
		return
	var motion := event as InputEventMouseMotion
	if motion != null and _is_dragging:
		if motion.button_mask & MOUSE_BUTTON_MASK_LEFT == 0:
			# The button was released where nothing told this window
			_is_dragging = false
			return
		move_to_px(motion.global_position - _drag_offset_px)
		# What is outside of the free space does not count, or the way back would seem stuck
		_wanted_px = position
		_header.accept_event()


# ---------------------------------------------------------------------------
# Construction
# ---------------------------------------------------------------------------
func _build_header(frame: VBoxContainer) -> void:
	var row: HBoxContainer = ThemeBuilder.add_panel_header(frame, "ScopeHeader", "ScopeTitle", tr("Oscilloscope"))
	_title_label = row.get_node("ScopeTitle") as Label
	row.add_theme_constant_override("separation", GAP_PX)
	_header = row.get_parent() as Control
	_header.mouse_filter = Control.MOUSE_FILTER_STOP
	_header.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_header.gui_input.connect(_on_header_input)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label = _make_label("StatusLabel", ThemeBuilder.TEXT_MUTED, true)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_status_label)
	_run_button = _make_button("RunButton", tr("Stop"), tr("Freeze the picture, or start a new recording"))
	_run_button.toggle_mode = true
	_run_button.custom_minimum_size.x = 50.0
	_run_button.pressed.connect(func() -> void: _scope.set_running(not _scope.is_running()))
	row.add_child(_run_button)
	_auto_button = _make_button("AutoScaleButton", tr("Auto"), tr("Fit the traces and the trigger level to the signals"))
	_auto_button.pressed.connect(func() -> void: _scope.auto_scale())
	row.add_child(_auto_button)
	_bus_toggle_button = _make_button("BusDecoderButton", tr("Bus"), tr("Show or hide the live I2C / SPI / UART bus decoder"))
	_bus_toggle_button.toggle_mode = true
	_bus_toggle_button.custom_minimum_size.x = 42.0
	_bus_toggle_button.pressed.connect(func() -> void: set_bus_bar_expanded(not _bus_bar_expanded))
	row.add_child(_bus_toggle_button)
	_collapse_button = _make_icon_button("CollapseButton", IconFactory.RESTORE, tr("Fold up the window"))
	_collapse_button.pressed.connect(func() -> void: set_collapsed(not _is_collapsed))
	row.add_child(_collapse_button)
	_close_button = _make_icon_button("CloseButton", IconFactory.CLOSE, tr("Close the oscilloscope. Its probes stay on their pins (O)"))
	_close_button.pressed.connect(func() -> void: close_requested.emit())
	row.add_child(_close_button)


func _build_row(parent: Control, channel: int) -> ChannelRow:
	var row := ChannelRow.new()
	var line: HBoxContainer = _add_row(parent)
	line.name = Oscilloscope.PROBE_NAMES[channel] + "Row"
	line.add_theme_constant_override("separation", 4)
	row.select_button = Button.new()
	row.select_button.name = "SelectButton"
	row.select_button.toggle_mode = true
	row.select_button.focus_mode = Control.FOCUS_NONE
	row.select_button.custom_minimum_size.y = 24.0
	row.select_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var color: Color = PAPER_COLORS[channel]
	for state: Array in [
		["normal", ThemeBuilder.SURFACE], ["hover", ThemeBuilder.SURFACE_HOVER], ["pressed", ThemeBuilder.SURFACE_ACTIVE],
		["hover_pressed", ThemeBuilder.SURFACE_ACTIVE],
	]:
		var box: StyleBoxFlat = ThemeBuilder.make_row_box(state[1], color, 4, 6, 2)
		box.set_corner_radius_all(ThemeBuilder.CORNER_RADIUS_PX)
		row.select_button.add_theme_stylebox_override(state[0], box)
	row.select_button.pressed.connect(func() -> void: _scope.set_selected_channel(channel))
	line.add_child(row.select_button)
	var texts := HBoxContainer.new()
	texts.name = "Texts"
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texts.offset_left = 10.0
	texts.offset_right = -6.0
	texts.add_theme_constant_override("separation", 6)
	row.select_button.add_child(texts)
	var title: Label = _make_label("ProbeName", color, true)
	title.text = Oscilloscope.PROBE_NAMES[channel]
	texts.add_child(title)
	row.pin_label = _make_label("PinLabel", ThemeBuilder.TEXT_MUTED)
	row.pin_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.pin_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	texts.add_child(row.pin_label)
	row.volts_label = _make_label("VoltsLabel", ThemeBuilder.TEXT_MUTED, true)
	row.volts_label.add_theme_font_size_override("font_size", SMALL_FONT_SIZE)
	texts.add_child(row.volts_label)
	row.on_button = _make_button("OnButton", tr("On"), tr("Show or hide the trace"))
	row.on_button.toggle_mode = true
	row.on_button.custom_minimum_size.x = 36.0
	row.on_button.pressed.connect(func() -> void: _scope.set_channel_enabled(channel, not _scope.channels[channel].enabled))
	line.add_child(row.on_button)
	return row


func _build_card(parent: Control) -> void:
	var card := PanelContainer.new()
	card.name = "ChannelCard"
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_box = ThemeBuilder.make_inset_card_box(8, 4)
	_card_box.border_width_left = 4
	card.add_theme_stylebox_override("panel", _card_box)
	parent.add_child(card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 3)
	card.add_child(rows)
	_card = _build_probe_controls(rows, func() -> int: return _scope.get_selected_channel())

	var settings: HBoxContainer = _add_row(rows)
	var stepper: Array = _add_stepper(settings, "VoltsPerDiv", tr("Volts per division"), 66.0, func(direction: int) -> void:
		_scope.step_volts_per_div(_scope.get_selected_channel(), direction)
	)
	_volts_label = stepper[0]
	_volts_minus = stepper[1]
	_volts_plus = stepper[2]
	_volts_label.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coupling_button = _make_button(
		"CouplingButton", Oscilloscope.DC, tr("DC shows the whole voltage, AC only what moves around its average")
	)
	_coupling_button.custom_minimum_size.x = 36.0
	_coupling_button.pressed.connect(func() -> void:
		var channel: int = _scope.get_selected_channel()
		_scope.set_coupling(channel, Oscilloscope.DC if _scope.channels[channel].coupling == Oscilloscope.AC else Oscilloscope.AC)
	)
	settings.add_child(_coupling_button)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 0)
	rows.add_child(grid)
	for measurement: Array in MEASUREMENTS:
		var caption: Label = _make_label("Caption", ThemeBuilder.TEXT_MUTED)
		caption.text = tr(measurement[1])
		caption.add_theme_font_size_override("font_size", SMALL_FONT_SIZE)
		grid.add_child(caption)
		_measurement_captions.append([caption, measurement[1]])
		var value: Label = _make_label(String(measurement[1]) + "Label", ThemeBuilder.TEXT_PRIMARY, true)
		value.text = NO_VALUE_TEXT
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.add_theme_font_size_override("font_size", SMALL_FONT_SIZE)
		grid.add_child(value)
		_values[measurement[0]] = value


func _build_reference(parent: Control) -> void:
	var card := PanelContainer.new()
	card.name = "ReferenceCard"
	var box: StyleBoxFlat = ThemeBuilder.make_inset_card_box(8, 3)
	box.border_width_left = 4
	box.border_color = PAPER_COLORS[Oscilloscope.Probe.REF]
	card.add_theme_stylebox_override("panel", box)
	parent.add_child(card)
	_reference = _build_probe_controls(card, func() -> int: return Oscilloscope.Probe.REF)
	_reference.name_label.text = Oscilloscope.PROBE_NAMES[Oscilloscope.Probe.REF]


## `get_probe` returns the probe that they are for at the moment.
func _build_probe_controls(parent: Control, get_probe: Callable) -> ProbeControls:
	var controls := ProbeControls.new()
	var row: HBoxContainer = _add_row(parent)
	controls.name_label = _make_label("ProbeName", ThemeBuilder.TEXT_PRIMARY, true)
	row.add_child(controls.name_label)
	controls.pin_label = _make_label("PinLabel", ThemeBuilder.TEXT_MUTED)
	controls.pin_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.pin_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	controls.pin_label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(controls.pin_label)
	controls.clip_button = _make_button("ClipButton", tr("Clip"), "")
	controls.clip_button.toggle_mode = true
	controls.clip_button.pressed.connect(func() -> void: clip_requested.emit(get_probe.call()))
	row.add_child(controls.clip_button)
	controls.clear_button = _make_icon_button("ClearButton", IconFactory.CLOSE, "", 11)
	controls.clear_button.pressed.connect(func() -> void: _scope.clear_probe(get_probe.call()))
	row.add_child(controls.clear_button)
	return controls


func _build_bar(parent: Control) -> void:
	var bar: HBoxContainer = _add_row(parent)
	bar.name = "ControlBar"
	bar.add_theme_constant_override("separation", 4)
	_bar_captions.append([_add_caption(bar, tr("Time/div")), "Time/div"])
	var stepper: Array = _add_stepper(
		bar, "TimePerDiv", tr("Time per division"), 48.0, func(direction: int) -> void: _scope.step_time_per_div(direction)
	)
	_time_label = stepper[0]
	_time_minus = stepper[1]
	_time_plus = stepper[2]
	bar.add_child(ThemeBuilder.make_hairline(true))
	_bar_captions.append([_add_caption(bar, tr("Trigger")), "Trigger"])
	_source_button = _make_button("TriggerSourceButton", "CH1", tr("Channel that triggers. Click for the next one"))
	_source_button.pressed.connect(func() -> void:
		_scope.set_trigger_source((_scope.get_trigger_source() + 1) % Oscilloscope.CHANNEL_COUNT)
	)
	bar.add_child(_source_button)
	_edge_button = _make_button("TriggerEdgeButton", EDGE_TEXTS[Oscilloscope.RISING], tr("Trigger on a rising or a falling edge"))
	_edge_button.custom_minimum_size.x = 28.0
	_edge_button.pressed.connect(func() -> void:
		_scope.set_trigger_edge(Oscilloscope.RISING if _scope.get_trigger_edge() == Oscilloscope.FALLING else Oscilloscope.FALLING)
	)
	bar.add_child(_edge_button)
	_mode_button = _make_button("TriggerModeButton", tr("Auto"), tr(
		"Auto: also runs without a trigger\nNormal: keeps the last triggered picture\nSingle: takes one picture and stops"
	))
	_mode_button.custom_minimum_size.x = 54.0
	_mode_button.pressed.connect(func() -> void:
		var modes: Array[String] = Oscilloscope.TRIGGER_MODES
		_scope.set_trigger_mode(modes[(modes.find(_scope.get_trigger_mode()) + 1) % modes.size()])
	)
	bar.add_child(_mode_button)
	_level_spin = SpinBox.new()
	_level_spin.name = "TriggerLevelSpinBox"
	_level_spin.min_value = -Oscilloscope.MAX_TRIGGER_V
	_level_spin.max_value = Oscilloscope.MAX_TRIGGER_V
	_level_spin.step = 0.01
	_level_spin.custom_arrow_step = LEVEL_STEP_V
	_level_spin.suffix = "V"
	_level_spin.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_level_spin.tooltip_text = tr("Trigger level")
	_level_spin.custom_minimum_size = Vector2(74.0, 26.0)
	_level_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var field: LineEdit = _level_spin.get_line_edit()
	field.add_theme_font_override("font", ThemeBuilder.build_monospace_font())
	field.add_theme_font_size_override("font_size", FONT_SIZE)
	field.add_theme_stylebox_override("normal", ThemeBuilder.make_field_box(false, 6, 2))
	field.add_theme_stylebox_override("focus", ThemeBuilder.make_field_box(true, 6, 2))
	field.text_submitted.connect(func(_text: String) -> void: field.release_focus())
	_level_spin.value_changed.connect(func(volts: float) -> void: _scope.set_trigger_level_v(volts))
	bar.add_child(_level_spin)
	bar.add_child(ThemeBuilder.make_hairline(true))
	_time_cursors_button = _add_toggle(bar, "TimeCursorsButton", tr("T1 T2"), tr("Measure the time between two dashed lines on the screen"))
	_time_cursors_button.pressed.connect(func() -> void: _scope.set_time_cursors(not _scope.has_time_cursors()))
	_volt_cursors_button = _add_toggle(
		bar, "VoltCursorsButton", tr("V1 V2"), tr("Measure the voltage between two dashed lines, on the scale of the selected channel")
	)
	_volt_cursors_button.pressed.connect(func() -> void: _scope.set_volt_cursors(not _scope.has_volt_cursors()))
	_math_button = _add_toggle(bar, "MathButton", tr("Math"), tr("Show CH1 − CH2 as a trace of its own, on the scale of CH1"))
	_math_button.pressed.connect(func() -> void: _scope.set_math(not _scope.has_math()))


## Compact collapsible bus decoder row (hidden by default so window stays <= 578x350 when Off).
func _build_bus_bar(parent: Control) -> void:
	_bus_bar = _add_row(parent)
	_bus_bar.name = "BusDecoderBar"
	_bus_bar.add_theme_constant_override("separation", 4)
	_bus_bar.visible = false
	for proto: String in LiveBusDecoder.PROTOCOLS:
		var label_text: String = tr("Off") if proto == LiveBusDecoder.PROTOCOL_OFF else proto
		var tip: String = tr("Disable live bus protocol decoding") if proto == LiveBusDecoder.PROTOCOL_OFF else (
			tr("Decode live %s frames on the selected channels") % proto
		)
		var btn: Button = _add_toggle(_bus_bar, "Bus%sButton" % proto, label_text, tip)
		btn.pressed.connect(_on_bus_protocol_pressed.bind(proto))
		_bus_protocol_buttons[proto] = btn
	_bus_divider = ThemeBuilder.make_hairline(true)
	_bus_divider.visible = false
	_bus_bar.add_child(_bus_divider)
	_bus_channels_row = _add_row(_bus_bar)
	_bus_channels_row.name = "BusChannelsRow"
	_bus_channels_row.add_theme_constant_override("separation", 4)
	_bus_channels_row.visible = false
	for role: String in ["SDA", "SCL", "SCK", "MOSI", "MISO", "CS", "LINE"]:
		var ch_btn: Button = _make_button(
			"BusCh%sButton" % role, "", tr("Channel for %s line. Click to cycle CH1–CH4") % role
		)
		ch_btn.pressed.connect(_on_bus_channel_pressed.bind(role))
		ch_btn.visible = false
		_bus_channels_row.add_child(ch_btn)
		_bus_channel_buttons[role] = ch_btn
	_bus_baud_button = _make_button(
		"BusBaudButton", tr("Auto"), tr("UART baud rate for decoding. Click to cycle")
	)
	_bus_baud_button.pressed.connect(_on_bus_baud_pressed)
	_bus_baud_button.visible = false
	_bus_channels_row.add_child(_bus_baud_button)


func _on_bus_protocol_pressed(protocol: String) -> void:
	if _scope == null:
		return
	_scope.set_bus_decoder_protocol(protocol)


func _on_bus_channel_pressed(role: String) -> void:
	if _scope == null:
		return
	var next_ch: int = (_scope.get_bus_decoder_channel(role) + 1) % Oscilloscope.CHANNEL_COUNT
	_scope.set_bus_decoder_channel(role, next_ch)


func _on_bus_baud_pressed() -> void:
	if _scope == null:
		return
	var presets: Array[int] = LiveBusDecoder.UART_BAUD_PRESETS
	var idx: int = presets.find(_scope.get_bus_decoder_baud())
	var next_baud: int = presets[(idx + 1) % presets.size()]
	_scope.set_bus_decoder_baud(next_baud)


func _refresh_bus_toggle_label() -> void:
	if _bus_toggle_button == null:
		return
	var proto: String = _scope.get_bus_decoder_protocol() if _scope != null else LiveBusDecoder.PROTOCOL_OFF
	_bus_toggle_button.text = tr("Bus") if proto == LiveBusDecoder.PROTOCOL_OFF else proto
	_bus_toggle_button.set_pressed_no_signal(_bus_bar_expanded or proto != LiveBusDecoder.PROTOCOL_OFF)


func _show_bus_bar() -> void:
	if _scope == null or _bus_bar == null:
		return
	var proto: String = _scope.get_bus_decoder_protocol()
	_refresh_bus_toggle_label()
	for p: String in _bus_protocol_buttons:
		(_bus_protocol_buttons[p] as Button).set_pressed_no_signal(p == proto)
	var is_active: bool = proto != LiveBusDecoder.PROTOCOL_OFF
	_bus_divider.visible = is_active
	_bus_channels_row.visible = is_active
	var roles: Array[String] = []
	match proto:
		LiveBusDecoder.PROTOCOL_I2C:
			roles = ["SDA", "SCL"]
		LiveBusDecoder.PROTOCOL_SPI:
			roles = ["SCK", "MOSI", "MISO", "CS"]
		LiveBusDecoder.PROTOCOL_UART:
			roles = ["LINE"]
	for role: String in _bus_channel_buttons:
		var btn: Button = _bus_channel_buttons[role]
		btn.visible = role in roles
		if btn.visible:
			var ch: int = _scope.get_bus_decoder_channel(role)
			var prefix: String = "TX/RX" if role == "LINE" else role
			btn.text = "%s:%s" % [prefix, Oscilloscope.PROBE_NAMES[ch]]
			btn.add_theme_color_override("font_color", PAPER_COLORS[ch])
	_bus_baud_button.visible = proto == LiveBusDecoder.PROTOCOL_UART
	if _bus_baud_button.visible:
		var baud: int = _scope.get_bus_decoder_baud()
		_bus_baud_button.text = tr("Auto") if baud <= 0 else str(baud)


static func _add_toggle(parent: Control, button_name: String, text: String, tip: String) -> Button:
	var button: Button = _make_button(button_name, text, tip)
	button.toggle_mode = true
	parent.add_child(button)
	return button


## "-", the value and "+". Returns [label, minus button, plus button].
func _add_stepper(parent: Control, stepper_name: String, tip: String, width_px: float, on_step: Callable) -> Array:
	var row := HBoxContainer.new()
	row.name = stepper_name
	row.add_theme_constant_override("separation", 2)
	parent.add_child(row)
	var buttons: Array[Button] = []
	for spec: Array in [["Minus", "−", -1], ["Plus", "+", 1]]:
		var button: Button = _make_button(spec[0], spec[1], tip)
		button.custom_minimum_size.x = 24.0
		button.pressed.connect(on_step.bind(spec[2]))
		buttons.append(button)
	var label: Label = _make_label("Value", ThemeBuilder.TEXT_PRIMARY, true)
	label.custom_minimum_size.x = width_px
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.tooltip_text = tip
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	for control: Control in [buttons[0], label, buttons[1]]:
		row.add_child(control)
	return [label, buttons[0], buttons[1]]


static func _add_row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	parent.add_child(row)
	return row


static func _add_caption(parent: Control, text: String) -> Label:
	var caption: Label = _make_label("Caption", ThemeBuilder.TEXT_MUTED)
	caption.text = text
	parent.add_child(caption)
	return caption


static func _make_label(label_name: String, color: Color, is_mono: bool = false) -> Label:
	var label := Label.new()
	label.name = label_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", color)
	if is_mono:
		label.add_theme_font_override("font", ThemeBuilder.build_monospace_font())
	return label


static func _make_button(button_name: String, text: String, tip: String) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.tooltip_text = tip
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ThemeBuilder.apply_compact_button(button, 6, 1, FONT_SIZE)
	return button


static func _make_icon_button(button_name: String, icon_id: String, tip: String, icon_px: int = 14) -> Button:
	var button: Button = _make_button(button_name, "", tip)
	button.icon = IconFactory.make_icon(icon_id, icon_px)
	return button
