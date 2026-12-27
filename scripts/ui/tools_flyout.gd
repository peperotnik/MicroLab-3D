class_name ToolsFlyout
extends Popover
## Menu above the Tools tile of the dock: the soldering iron and the lab instruments, each with a tile of its own. It opens as soon
## as the mouse is on the Tools tile, and stays open on the whole way from there up to its tiles.

## How long the mouse may be away from it and its tile before it closes.
const CLOSE_DELAY_SEC: float = 0.2
const TILE_GAP_PX: int = 7

var solder_tile: DockTile
var meter_tile: DockTile
var scope_tile: DockTile

## Opened by the mouse on the tile and not clicked since. The first click then only keeps it open.
var _is_hovered_open: bool = false
var _is_mouse_away: bool = false
var _away_sec: float = 0.0


func _init(tools_tile: DockTile) -> void:
	super("ToolsFlyout", tools_tile, SIDE_TOP)
	add_theme_stylebox_override("panel", ThemeBuilder.make_card_box(TactileDock.PAD_X_PX, TactileDock.PAD_Y_PX, TactileDock.RADIUS_PX))
	var row := HBoxContainer.new()
	row.name = "Tools"
	row.set_meta("cascade", true)
	row.add_theme_constant_override("separation", TILE_GAP_PX)
	get_rows().add_child(row)
	solder_tile = _add_tool(row, "SolderToolButton", "solder", ThemeBuilder.COPPER)
	solder_tile.tooltip_text = tr("Solder tool: solder perfboard pads, or drag along a row or column to join them (3)")
	meter_tile = _add_tool(row, "MultimeterButton", "meter", ThemeBuilder.TAPE_BLUE)
	meter_tile.tooltip_text = tr("Measure voltage, resistance and continuity with two probes (M)")
	scope_tile = _add_tool(row, "OscilloscopeButton", "scope", ThemeBuilder.TEAL_SLATE)
	scope_tile.tooltip_text = tr("Oscilloscope: watch two voltages over time (O)")
	set_process(false)
	open_changed.connect(_on_open_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and solder_tile != null:
		retranslate()


func retranslate() -> void:
	solder_tile.text = tr("Solder")
	solder_tile.tooltip_text = tr("Solder tool: solder perfboard pads, or drag along a row or column to join them (3)")
	meter_tile.text = tr("Meter")
	meter_tile.tooltip_text = tr("Measure voltage, resistance and continuity with two probes (M)")
	scope_tile.text = tr("Scope")
	scope_tile.tooltip_text = tr("Oscilloscope: watch two voltages over time (O)")


func get_tiles() -> Array[DockTile]:
	return [solder_tile, meter_tile, scope_tile]


func open_by_hover() -> void:
	if not is_open():
		set_open(true)
		_is_hovered_open = true


## Returns false when this click closed it.
func click() -> bool:
	if is_open() and not _is_hovered_open:
		set_open(false)
		return false
	set_open(true)
	_is_hovered_open = false
	return true


## The menu, its tile, and the gap between them over the whole width of the menu.
func is_on_the_way(point_px: Vector2) -> bool:
	var tile: Rect2 = get_anchor_control().get_global_rect()
	var menu: Rect2 = get_global_rect()
	var bridge := Rect2(menu.position.x, menu.end.y, menu.size.x, maxf(tile.position.y - menu.end.y, 0.0))
	return [tile, menu, bridge].any(func(rect: Rect2) -> bool: return rect.grow(1.0).has_point(point_px))


func _on_open_changed(is_now_open: bool) -> void:
	_is_hovered_open = false
	_is_mouse_away = false
	_away_sec = 0.0
	set_process(is_now_open)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and is_open():
		_is_mouse_away = not is_on_the_way((event as InputEventMouseMotion).position)
		if not _is_mouse_away:
			_away_sec = 0.0


func _process(delta: float) -> void:
	if _is_mouse_away:
		_away_sec += delta
		if _away_sec >= CLOSE_DELAY_SEC:
			set_open(false)


static func _add_tool(row: HBoxContainer, tile_name: String, tool_id: String, color: Color) -> DockTile:
	var face: Array = TactileDock.get_tool_face(tool_id)
	var tile: DockTile = DockTile.create(tile_name, face[0], face[1], face[2], color, face[3])
	tile.toggle_mode = true
	row.add_child(tile)
	return tile
