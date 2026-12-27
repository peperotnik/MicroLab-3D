class_name TactileDock
extends PanelContainer
## The row of colored tiles at the bottom center of the workshop, from which everything on the bench is started. The HUD connects
## the tiles and tells them what is on. The Tools tile stands for the soldering iron and the instruments in its ToolsFlyout, and
## shows the one in use.

const PAD_X_PX: int = 12
const PAD_Y_PX: int = 8
const RADIUS_PX: int = 22
const TILE_GAP_PX: int = 7
## Between tiles that belong together and the next ones.
const GROUP_GAP_PX: float = 6.0

var parts_tile: DockTile
var select_tile: DockTile
var wire_tile: DockTile
var tools_tile: DockTile
var simulate_tile: DockTile
var code_tile: DockTile
var enclosure_tile: DockTile
## Those in the menu of the Tools tile, see set_flyout().
var solder_tile: DockTile
var meter_tile: DockTile
var scope_tile: DockTile

## Shows the color of the next wire on the Wire tile.
var _wire_swatch := Panel.new()
## Select, Wire and Solder switch each other off.
var _tool_group := ButtonGroup.new()
## What the Tools tile shows, or "".
var _shown_tool: String = ""


func _init() -> void:
	name = "TactileDock"
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", ThemeBuilder.make_card_box(PAD_X_PX, PAD_Y_PX, RADIUS_PX))
	var row := HBoxContainer.new()
	row.name = "DockRow"
	row.add_theme_constant_override("separation", TILE_GAP_PX)
	add_child(row)

	parts_tile = _add_tile(row, "PartsTile", IconFactory.PARTS, tr("Parts"), "", ThemeBuilder.SOLDER_MASK_GREEN, DockIcon.Motion.HOP)
	parts_tile.tooltip_text = tr("Parts: click or drag one onto the bench")
	_add_gap(row)
	select_tile = _add_tile(row, "SelectToolButton", IconFactory.SELECT, tr("Select"), "1", ThemeBuilder.PANEL_BG, DockIcon.Motion.NUDGE)
	select_tile.tooltip_text = tr("Select tool: select, move and delete parts and wires (1)")
	wire_tile = _add_tile(row, "WireToolButton", IconFactory.WIRE, tr("Wire"), "2", ThemeBuilder.COPPER, DockIcon.Motion.WAVE)
	wire_tile.tooltip_text = tr("Wire tool: draw jumper wires between pins (2 / C toggles). Click again for the color")
	for tile: DockTile in [select_tile, wire_tile]:
		tile.button_group = _tool_group
	select_tile.set_on(true)
	var idle: Array = get_tool_face("")
	tools_tile = _add_tile(row, "ToolsTile", idle[0], idle[1], idle[2], ThemeBuilder.TAPE_BLUE, idle[3])
	tools_tile.tooltip_text = tr("Tools: soldering iron, multimeter and oscilloscope")
	tools_tile.add_chevron()
	_add_gap(row)
	simulate_tile = _add_tile(row, "SimulateButton", IconFactory.PLAY, tr("Simulate"), "P", ThemeBuilder.BAKELITE_RED, DockIcon.Motion.FORWARD)
	_add_gap(row)
	code_tile = _add_tile(row, "CodeButton", IconFactory.CODE, tr("Code"), "K", ThemeBuilder.TAPE_BLUE, DockIcon.Motion.STRETCH)
	code_tile.tooltip_text = tr("Open the code editor and serial monitor (K)")
	_add_gap(row)
	enclosure_tile = _add_tile(row, "EnclosureButton", IconFactory.ENCLOSURE, tr("Enclosure"), "", ThemeBuilder.TEAL_SLATE, DockIcon.Motion.LID)
	enclosure_tile.tooltip_text = tr("Enclosure: a box for the perfboard to print, and the way into the Studio")

	_wire_swatch.name = "WireSwatch"
	_wire_swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wire_tile.get_node("Overlay").add_child(_wire_swatch)
	_wire_swatch.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_wire_swatch.offset_left = -21.0
	_wire_swatch.offset_right = -8.0
	_wire_swatch.offset_top = 20.0
	_wire_swatch.offset_bottom = 33.0
	set_wire_swatch(null)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and parts_tile != null:
		retranslate()


func retranslate() -> void:
	parts_tile.text = tr("Parts")
	parts_tile.tooltip_text = tr("Parts: click or drag one onto the bench")
	select_tile.text = tr("Select")
	select_tile.tooltip_text = tr("Select tool: select, move and delete parts and wires (1)")
	wire_tile.text = tr("Wire")
	wire_tile.tooltip_text = tr("Wire tool: draw jumper wires between pins (2 / C toggles). Click again for the color")
	var face: Array = get_tool_face(_shown_tool)
	tools_tile.show_face(face[0], face[1], face[2], face[3])
	tools_tile.tooltip_text = tr("Tools: soldering iron, multimeter and oscilloscope")
	code_tile.text = tr("Code")
	code_tile.tooltip_text = tr("Open the code editor and serial monitor (K)")
	enclosure_tile.text = tr("Enclosure")
	enclosure_tile.tooltip_text = tr("Enclosure: a box for the perfboard to print, and the way into the Studio")


func get_tiles() -> Array[DockTile]:
	return [parts_tile, select_tile, wire_tile, tools_tile, simulate_tile, code_tile, enclosure_tile]


func set_flyout(flyout: ToolsFlyout) -> void:
	solder_tile = flyout.solder_tile
	meter_tile = flyout.meter_tile
	scope_tile = flyout.scope_tile
	solder_tile.button_group = _tool_group


## [icon, name, hotkey, motion] of "solder", "meter" or "scope", and of the Tools tile while none of them is in use.
static func get_tool_face(tool_id: String) -> Array:
	match tool_id:
		"solder":
			return [IconFactory.SOLDER, Loc.t("Solder"), "3", DockIcon.Motion.DAB]
		"meter":
			return [IconFactory.MULTIMETER, Loc.t("Meter"), "M", DockIcon.Motion.TICK]
		"scope":
			return [IconFactory.OSCILLOSCOPE, Loc.t("Scope"), "O", DockIcon.Motion.SWEEP]
	return [IconFactory.TOOLS, Loc.t("Tools"), "", DockIcon.Motion.RATTLE]


## Puts the tool in use on the Tools tile, or takes it off for any other ID.
func show_tool(tool_id: String) -> void:
	if not tool_id in ["solder", "meter", "scope"]:
		tool_id = ""
	if tool_id != _shown_tool:
		_shown_tool = tool_id
		var face: Array = get_tool_face(tool_id)
		tools_tile.show_face(face[0], face[1], face[2], face[3])
		if not tool_id.is_empty():
			tools_tile.get_icon_view().play_click()
	tools_tile.set_on(not tool_id.is_empty(), false)


## "solder", "meter", "scope" or "".
func get_shown_tool() -> String:
	return _shown_tool


## null while every wire gets the color of its pins.
func set_wire_swatch(color: Variant) -> void:
	_wire_swatch.visible = color is Color
	if color is Color:
		_wire_swatch.add_theme_stylebox_override("panel", ThemeBuilder._make_box(color, ThemeBuilder.SURFACE, 2, 0, 0, 4))


func _add_tile(
	parent: Control, tile_name: String, icon_id: String, title: String, key: String, color: Color, motion: DockIcon.Motion
) -> DockTile:
	var tile: DockTile = DockTile.create(tile_name, icon_id, title, key, color, motion)
	tile.toggle_mode = true
	parent.add_child(tile)
	return tile


static func _add_gap(row: HBoxContainer) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.x = GROUP_GAP_PX
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
