extends Node
## Menu button sounds (registered as Autoload "UiAudio" in project.godot).
## It outlives the scenes, so the click on "New Workshop" is heard while the scene changes.
## Never plays when headless. The music is in scripts/core/music_player.gd.

const HOOKED_META: StringName = &"ui_sounds"

var _sounds: SoundEffects


func _ready() -> void:
	_sounds = SoundEffects.new()
	add_child(_sounds)


## Gives every button below `root` a hover and a click sound. Buttons that have them are skipped, so
## it can be called again after new buttons were added.
func connect_buttons(root: Node) -> void:
	for node: Node in root.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		if button.has_meta(HOOKED_META):
			continue
		button.set_meta(HOOKED_META, true)
		button.pressed.connect(_sounds.play.bind(SoundEffects.Sound.CLICK))
		button.mouse_entered.connect(_on_button_hovered.bind(button))


func get_sounds() -> SoundEffects:
	return _sounds


func _on_button_hovered(button: BaseButton) -> void:
	if not button.disabled:
		_sounds.play(SoundEffects.Sound.HOVER)
