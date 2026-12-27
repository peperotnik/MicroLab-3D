class_name InspectorPanelMount
extends RefCounted
## The "Mount to Enclosure Face" section of the Inspector: on which face of the enclosure the selected part is, with buttons
## to turn it there and to take it off. Only for parts that can be fixed to a face, while the box is shown.

## `face` is one of PanelMount.FACES, or "" for the bench.
signal face_requested(face: String)
signal rotate_requested

## ["" or a face, label]
const PLACES: Array[Array] = [
	["", "Bench (Off)"],
	["top", "Top Lid"],
	["front", "Front Wall"],
	["back", "Back Wall"],
	["left", "Left Wall"],
	["right", "Right Wall"],
]

var section: Control
var selector: OptionButton
var rotate_button: Button
var detach_button: Button

var _part: ComponentInstance = null
var _is_active: bool = false
var _is_locked: bool = false


## `mount_section` is what gets hidden.
func _init(mount_section: Control, face_selector: OptionButton, turn: Button, detach: Button) -> void:
	section = mount_section
	selector = face_selector
	rotate_button = turn
	detach_button = detach
	for place: Array in PLACES:
		selector.add_item(Loc.t(place[1]))
	selector.item_selected.connect(_on_face_selected)
	rotate_button.pressed.connect(func() -> void: rotate_requested.emit())
	detach_button.pressed.connect(func() -> void: face_requested.emit(""))


func retranslate() -> void:
	for i: int in mini(PLACES.size(), selector.item_count):
		selector.set_item_text(i, Loc.t(PLACES[i][1]))


## `is_active` is true while there is a box to fix something to.
func set_enclosure_active(is_active: bool) -> void:
	_is_active = is_active
	_refresh()


func refresh(part: ComponentInstance) -> void:
	_part = part
	_refresh()


func set_locked(locked: bool) -> void:
	_is_locked = locked
	_refresh()


func get_face() -> String:
	return PLACES[selector.selected][0]


func _refresh() -> void:
	var is_mounted: bool = is_instance_valid(_part) and _part.is_panel_mounted()
	# A part that is fixed already can be taken off at any time
	section.visible = (
		is_instance_valid(_part) and _part.component_data.is_panel_mountable() and not _part.is_mounted()
		and (_is_active or is_mounted)
	)
	if not section.visible:
		return
	var face: String = _part.get_panel_mount()["face"]
	for i: int in PLACES.size():
		if PLACES[i][0] == face:
			selector.select(i)
		selector.set_item_disabled(i, i > 0 and not _is_active)
	selector.disabled = _is_locked
	rotate_button.disabled = _is_locked or not _part.is_on_panel()
	detach_button.disabled = _is_locked or not is_mounted


func _on_face_selected(index: int) -> void:
	face_requested.emit(PLACES[index][0])
	# There may be no room on that face
	_refresh()
