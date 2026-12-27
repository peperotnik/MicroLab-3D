class_name LoadingVignette
extends CanvasLayer
## Small workshop scene that covers the window while another place is opened: pins being soldered, jumper wires being plugged in, or
## a 3D printer at work. It hangs below the root of the tree, so it outlives the scene that is changed under it.
##
## The motion is played first and `action` runs behind its last picture, because opening the workshop takes longer than one frame and
## would tear a hole into any motion. Then the cover fades away.
##
## Without a screen (--headless) `action` runs before play() returns and nothing is shown, unless a test sets `animate_headless`.
## The picture depends on nothing but the kind and the progress, see VignetteStage.
## UI measurements are in px (screen space).

signal finished

const PIN_HEADER_SOLDER: String = "pin_header_solder"
const DUPONT_WIRE_DANCE: String = "dupont_wire_dance"
const PRINTER_NOZZLE_TRACE: String = "printer_nozzle_trace"
const KINDS: PackedStringArray = [PIN_HEADER_SOLDER, DUPONT_WIRE_DANCE, PRINTER_NOZZLE_TRACE]

const PLAY_SEC: float = 0.78
const FADE_IN_SEC: float = 0.09
const FADE_OUT_SEC: float = 0.12
## A slow frame moves the picture by no more than this.
const MAX_STEP_SEC: float = 1.0 / 30.0
const LAYER: int = 120
const CAPTION_FONT_PX: int = 24
const CAPTION_GAP_PX: float = 34.0

## Tests can run the motions without a screen.
static var animate_headless: bool = false
## Kinds that were not shown yet since all of them were.
static var _bag: PackedStringArray = []
static var _last_kind: String = ""
static var _current: LoadingVignette = null

var _kind: String
var _action: Callable
var _elapsed_sec: float = 0.0
var _has_acted: bool = false
var _root := Control.new()
var _stage: VignetteStage
var _caption := Label.new()


func _init(kind: String, action: Callable = Callable()) -> void:
	name = "LoadingVignette"
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_kind = kind
	_action = action
	_stage = VignetteStage.new(kind)
	_build_ui()


func _ready() -> void:
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _exit_tree() -> void:
	if _current == self:
		_current = null


## The window is covered, so nothing below may hear the mouse or the keys.
func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	advance(delta)


static func can_play() -> bool:
	return animate_headless or DisplayServer.get_name() != "headless"


static func is_playing() -> bool:
	return _current != null


static func get_current() -> LoadingVignette:
	return _current


## Shows a vignette and runs `action` behind it. Returns null where nothing is shown: `action` has run already then. While one is
## playing, another call does nothing, as for the second click of a double-click.
static func play(tree: SceneTree, action: Callable, kind: String = "") -> LoadingVignette:
	if _current != null:
		return null
	if not can_play():
		action.call()
		return null
	if kind.is_empty():
		kind = pick_kind()
	_last_kind = kind
	_current = LoadingVignette.new(kind, action)
	tree.root.add_child(_current)
	return _current


## The next kind in a random order. All of them have their turn before one comes again, and never the same twice in a row.
static func pick_kind() -> String:
	if _bag.is_empty() or _bag == PackedStringArray([_last_kind]):
		_bag = KINDS.duplicate()
	var choices: Array = Array(_bag).filter(func(kind: String) -> bool: return kind != _last_kind)
	_last_kind = choices.pick_random()
	_bag.remove_at(_bag.find(_last_kind))
	return _last_kind


static func get_captions(kind: String) -> PackedStringArray:
	match kind:
		PIN_HEADER_SOLDER:
			return [Loc.t("Soldering the headers…"), Loc.t("Warming up the iron…"), Loc.t("One pin at a time…")]
		DUPONT_WIRE_DANCE:
			return [Loc.t("Plugging in the jumpers…"), Loc.t("Red to plus, black to ground…"), Loc.t("Waking up the LED…")]
		PRINTER_NOZZLE_TRACE:
			return [Loc.t("Printing the next layer…"), Loc.t("Heating the nozzle…"), Loc.t("Laying down filament…")]
	return []


func get_kind() -> String:
	return _kind


func get_caption() -> String:
	return _caption.text


func get_stage() -> VignetteStage:
	return _stage


func has_acted() -> bool:
	return _has_acted


## Goes on by one frame. `_process` calls it.
func advance(delta: float) -> void:
	if _has_acted:
		return
	_elapsed_sec += minf(delta, MAX_STEP_SEC)
	_root.modulate.a = clampf(_elapsed_sec / FADE_IN_SEC, 0.0, 1.0)
	_stage.set_progress(_elapsed_sec / PLAY_SEC)
	if _stage.get_progress() < 1.0:
		return
	_has_acted = true
	if _action.is_valid():
		_action.call()
	_leave.call_deferred()


## A changed scene is built at the end of the frame. The cover has to wait for the first picture of it.
func _leave() -> void:
	for i: int in 2:
		await get_tree().process_frame
	var tween: Tween = create_tween()
	tween.tween_property(_root, "modulate:a", 0.0, FADE_OUT_SEC)
	await tween.finished
	finished.emit()
	queue_free()


func _build_ui() -> void:
	_root.name = "Cover"
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = ThemeBuilder.build_tactile_theme()
	_root.modulate.a = 0.0
	add_child(_root)

	var paper := ColorRect.new()
	paper.name = "Paper"
	paper.color = ThemeBuilder.PANEL_BG
	_root.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.name = "Center"
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(CAPTION_GAP_PX))
	center.add_child(column)
	column.add_child(_stage)

	_caption.name = "Caption"
	_caption.text = Array(get_captions(_kind)).pick_random()
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_override("font", ThemeBuilder.build_title_font())
	_caption.add_theme_font_size_override("font_size", CAPTION_FONT_PX)
	column.add_child(_caption)
