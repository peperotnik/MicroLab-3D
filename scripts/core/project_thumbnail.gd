class_name ProjectThumbnail
extends SubViewport
## Takes a small picture of what the camera shows, without any UI, and saves it next to the project file. It looks at the same
## 3D world as the main window through a camera of its own, so nothing on the screen changes.
##
## Without a screen (--headless) there are no pictures, and capture() does nothing.

const SIZE_PX := Vector2i(320, 180)
## Drawn larger and scaled down, so that wires and pins stay sharp.
const OVERSAMPLING: int = 2
## A viewport has no shadows of lamps unless it gets room for them.
const SHADOW_ATLAS_PX: int = 2048

var _camera := Camera3D.new()
## Where the next picture goes, or "".
var _path: String = ""


func _init() -> void:
	name = "ProjectThumbnail"
	size = SIZE_PX * OVERSAMPLING
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	positional_shadow_atlas_size = SHADOW_ATLAS_PX
	msaa_3d = Viewport.MSAA_4X
	gui_disable_input = true
	add_child(_camera)


static func is_available() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_rendering_device() != null


## Takes the picture for a project file. Usually with the next frame; with `now` before this returns, for when the workshop is
## about to close.
func capture(project_path: String, now: bool = false) -> void:
	var source: Camera3D = get_parent().get_viewport().get_camera_3d()
	if not is_available() or source == null:
		return
	var is_waiting: bool = not _path.is_empty()
	_path = ProjectSerializer.get_thumbnail_path(project_path)
	for property: StringName in [&"fov", &"near", &"far", &"keep_aspect", &"cull_mask", &"environment", &"attributes"]:
		_camera.set(property, source.get(property))
	_camera.set_cull_mask_value(StudioGizmo.VISUAL_LAYER, false)
	_camera.global_transform = source.global_transform
	_camera.force_update_transform()
	_camera.make_current()
	render_target_update_mode = SubViewport.UPDATE_ONCE
	if now:
		RenderingServer.force_draw(false)
		_store()
	elif not is_waiting:
		RenderingServer.frame_post_draw.connect(_store, CONNECT_ONE_SHOT)


func _store() -> void:
	if _path.is_empty():
		return
	var path: String = _path
	_path = ""
	var picture: Image = get_texture().get_image()
	if picture == null or picture.is_empty():
		return
	picture.convert(Image.FORMAT_RGB8)
	picture.resize(SIZE_PX.x, SIZE_PX.y, Image.INTERPOLATE_LANCZOS)
	# Only a picture: the project itself is safe without it
	picture.save_png(path)
