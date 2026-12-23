class_name IconFactory
extends RefCounted
## Original solid monochrome toolbar icons, written as SVG strings and rasterized at runtime.
## Every shape is plain white (#FFFFFF): ThemeBuilder tints it with the Button icon_*_color entries.
## All measurements here are in px (screen space).

const SIZE_PX: int = 18
## Coordinate box the shapes below are drawn in.
const VIEW_BOX: int = 24

const SELECT: String = "select"
const WIRE: String = "wire"
const SOLDER: String = "solder"
const GRID: String = "grid"
const UNDO: String = "undo"
const REDO: String = "redo"
const PLAY: String = "play"
const STOP: String = "stop"
const MULTIMETER: String = "multimeter"
const CAMERA_ORBIT: String = "camera_orbit"
const CAMERA_FIRST_PERSON: String = "camera_first_person"
const SAVE: String = "save"
const MENU: String = "menu"
const CODE: String = "code"
const PAUSE: String = "pause"
const PREVIOUS: String = "previous"
const NEXT: String = "next"

## Solid silhouettes. The even-odd fill rule cuts the holes; the only stroke is the cable of WIRE.
const SHAPES: Dictionary = {
	SELECT: '<path d="M4 1.5 L4 20 L8.8 15.9 L11.8 22.6 L15.6 20.9 L12.6 14.4 L19 14 Z"/>',
	WIRE: '<path d="M2 14 H9 V22 H2 Z M15 2 H22 V10 H15 Z"/>'
		+ '<path fill="none" stroke="#FFFFFF" stroke-width="3.2" d="M5.5 15 C5.5 3 18.5 21 18.5 9"/>',
	SOLDER: '<path transform="rotate(45 12 12)" d="M8.2 -3 H15.8 V9 H8.2 Z M9.4 10.6 H14.6 V13 H9.4 Z'
		+ ' M10.4 13 H13.6 V20 L12 26 L10.4 20 Z"/>',
	GRID: '<path d="M2 2 H7.5 V7.5 H2 Z M9.25 2 H14.75 V7.5 H9.25 Z M16.5 2 H22 V7.5 H16.5 Z'
		+ ' M2 9.25 H7.5 V14.75 H2 Z M9.25 9.25 H14.75 V14.75 H9.25 Z M16.5 9.25 H22 V14.75 H16.5 Z'
		+ ' M2 16.5 H7.5 V22 H2 Z M9.25 16.5 H14.75 V22 H9.25 Z M16.5 16.5 H22 V22 H16.5 Z"/>',
	UNDO: '<path d="%s"/>' % ARROW_PATH,
	REDO: '<path transform="translate(24 0) scale(-1 1)" d="%s"/>' % ARROW_PATH,
	PLAY: '<path d="M5.5 2.5 L21 12 L5.5 21.5 Z"/>',
	STOP: '<path d="M4 4 H20 V20 H4 Z"/>',
	MULTIMETER: '<path d="M4 1.5 H20 V22.5 H4 Z M7 4.5 V9.5 H17 V4.5 Z'
		+ ' M12 11.7 A4.2 4.2 0 1 0 12 20.1 A4.2 4.2 0 1 0 12 11.7 Z M11 12 H13 V16.5 H11 Z"/>',
	CAMERA_ORBIT: '<path d="M12 1.5 L21 6.4 L12 11.3 L3 6.4 Z M2 8.3 L11 13.2 V22.8 L2 17.9 Z'
		+ ' M22 8.3 L13 13.2 V22.8 L22 17.9 Z"/>',
	CAMERA_FIRST_PERSON: '<path d="M0.5 12 C4 6 8 4 12 4 C16 4 20 6 23.5 12 C20 18 16 20 12 20 C8 20 4 18 0.5 12 Z'
		+ ' M12 7 A5 5 0 1 0 12 17 A5 5 0 1 0 12 7 Z M12 9.4 A2.6 2.6 0 1 0 12 14.6 A2.6 2.6 0 1 0 12 9.4 Z"/>',
	SAVE: '<path d="M2.5 2.5 H17.5 L21.5 6.5 V21.5 H2.5 Z M7 4.5 V9 H15.5 V4.5 Z M6.5 13 V19.5 H17.5 V13 Z"/>',
	MENU: '<path d="M2.5 4 H21.5 V7.5 H2.5 Z M2.5 10.25 H21.5 V13.75 H2.5 Z M2.5 16.5 H21.5 V20 H2.5 Z"/>',
	CODE: '<path d="M8 4.5 L0.8 12 L8 19.5 L10.7 16.8 L6.1 12 L10.7 7.2 Z'
		+ ' M16 4.5 L23.2 12 L16 19.5 L13.3 16.8 L17.9 12 L13.3 7.2 Z"/>',
	PAUSE: '<path d="M4.5 3 H10 V21 H4.5 Z M14 3 H19.5 V21 H14 Z"/>',
	PREVIOUS: '<path d="M15.5 3 L6 12 L15.5 21 L18.5 18.1 L12 12 L18.5 5.9 Z"/>',
	NEXT: '<path d="M8.5 3 L18 12 L8.5 21 L5.5 18.1 L12 12 L5.5 5.9 Z"/>',
}
const ARROW_PATH: String = (
	"M10 2.5 L1.5 10 L10 17.5 V13 H13.5 C17 13 18.5 14.8 18.5 18 V21.5 H22.5 V17"
	+ " C22.5 10.8 19 7.2 13.5 7.2 H10 Z"
)


static func get_icon_ids() -> PackedStringArray:
	return PackedStringArray(SHAPES.keys())


## Returns "" for an unknown icon ID.
static func get_svg(icon_id: String, size_px: int = SIZE_PX) -> String:
	if not SHAPES.has(icon_id):
		return ""
	return (
		'<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d"'
		% [size_px, size_px, VIEW_BOX, VIEW_BOX]
		+ ' fill="#FFFFFF" fill-rule="evenodd">'
		+ String(SHAPES[icon_id])
		+ "</svg>"
	)


## Returns null (with an error) for an unknown ID or an SVG that does not rasterize.
static func make_icon(icon_id: String, size_px: int = SIZE_PX) -> ImageTexture:
	var svg: String = get_svg(icon_id, size_px)
	if svg.is_empty():
		push_error("IconFactory: unknown icon '%s'" % icon_id)
		return null
	return render_svg(svg)


## Returns null (with an error) for an SVG that does not rasterize.
static func render_svg(svg: String) -> ImageTexture:
	var image := Image.new()
	var err: Error = image.load_svg_from_string(svg)
	if err != OK:
		push_error("IconFactory: cannot render an icon (%s)" % error_string(err))
		return null
	return ImageTexture.create_from_image(image)
