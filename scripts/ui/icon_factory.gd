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
const CLOSE: String = "close"
const ENCLOSURE: String = "enclosure"
const CUTOUT_CIRCLE: String = "cutout_circle"
const CUTOUT_RECT: String = "cutout_rect"
const CUTOUT_VENT: String = "cutout_vent"
const ROTATE: String = "rotate"
const DETACH: String = "detach"
const SHAPE_BOX: String = "shape_box"
const SHAPE_ROUNDED_BOX: String = "shape_rounded_box"
const SHAPE_CYLINDER: String = "shape_cylinder"
const SHAPE_WEDGE: String = "shape_wedge"
const SHAPE_TUBE: String = "shape_tube"
const SHAPE_DOME: String = "shape_dome"
const HOLLOW: String = "hollow"
const EYE: String = "eye"
const EYE_CLOSED: String = "eye_closed"
const LOCK: String = "lock"
const UNLOCK: String = "unlock"
const ARROW_UP: String = "arrow_up"
const ARROW_DOWN: String = "arrow_down"
const TRASH: String = "trash"
const PARTS: String = "parts"
const PIN: String = "pin"
const SETTINGS: String = "settings"
const DAYLIGHT: String = "daylight"
const DESK_LAMP: String = "desk_lamp"
## States, for a StateBadge.
const DOT: String = "dot"
const RING: String = "ring"
const RING_DOT: String = "ring_dot"
const CHECK_CIRCLE: String = "check_circle"
const SHIELD_CHECK: String = "shield_check"
const ALERT: String = "alert"
## Two parts that make up ENCLOSURE, and what flies off the soldering iron.
const ENCLOSURE_BOX: String = "enclosure_box"
const ENCLOSURE_LID: String = "enclosure_lid"
const SPARK: String = "spark"
const EXPAND: String = "expand"
const RESTORE: String = "restore"
const PLUS: String = "plus"
const FOLDER: String = "folder"
const EXIT: String = "exit"
const TOOLS: String = "tools"
const OSCILLOSCOPE: String = "oscilloscope"
const CHEVRON_UP: String = "chevron_up"

## Solid silhouettes. The even-odd fill rule cuts the holes; the only strokes are the cable of WIRE and the trace of OSCILLOSCOPE.
const SHAPES: Dictionary = {
	# A screwdriver across an open-ended wrench
	TOOLS: '<path transform="rotate(45 12 12)" d="M9.6 -4 H14.4 V8 H9.6 Z M10.9 9.4 H13.1 V22 L14 26.5 H10 L10.9 22 Z"/>'
		+ '<path transform="rotate(-45 12 12)" d="M10.2 10 V20.5 A4.6 4.6 0 0 0 9 28.6 V24.6 H15 V28.6 A4.6 4.6 0 0 0 13.8 20.5 V10 Z'
		+ ' M10.2 7.4 V2.5 A4.6 4.6 0 1 1 13.8 2.5 V7.4 Z"/>',
	OSCILLOSCOPE: '<path d="M1.5 3 H22.5 V21 H1.5 Z M4 5.5 V18.5 H20 V5.5 Z"/>'
		+ '<path fill="none" stroke="#FFFFFF" stroke-width="2.4" stroke-linejoin="round" d="M4 12 H7 L9.6 7.6 L14 16.4 L16.8 12 H20"/>',
	CHEVRON_UP: '<path d="M12 6 L21.5 17.5 H2.5 Z"/>',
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
	CLOSE: '<path d="M5.4 2.5 L12 9.1 L18.6 2.5 L21.5 5.4 L14.9 12 L21.5 18.6 L18.6 21.5 L12 14.9 L5.4 21.5'
		+ ' L2.5 18.6 L9.1 12 L2.5 5.4 Z"/>',
	## A box with its lid lifted and a port in the wall
	ENCLOSURE: '<path d="M1.5 2.5 H22.5 V7 H1.5 Z M3 9.5 H21 V21.5 H3 Z M8 13.5 V17.5 H16 V13.5 Z"/>',
	## A plate with a round hole, a square hole and slots
	CUTOUT_CIRCLE: '<path d="M1.5 1.5 H22.5 V22.5 H1.5 Z M12 6 A6 6 0 1 0 12 18 A6 6 0 1 0 12 6 Z"/>',
	CUTOUT_RECT: '<path d="M1.5 1.5 H22.5 V22.5 H1.5 Z M5.5 8 V16 H18.5 V8 Z"/>',
	CUTOUT_VENT: '<path d="M1.5 1.5 H22.5 V22.5 H1.5 Z M5 5.5 V18.5 H8 V5.5 Z M10.5 5.5 V18.5 H13.5 V5.5 Z'
		+ ' M16 5.5 V18.5 H19 V5.5 Z"/>',
	ROTATE: '<path d="M12 3 A9 9 0 1 0 21 12 H17.4 A5.4 5.4 0 1 1 12 6.6 V10.5 L19.5 4.8 L12 -0.8 Z"/>',
	## An arrow down onto the bench
	DETACH: '<path d="M9.5 1.5 H14.5 V9 H20 L12 17 L4 9 H9.5 Z M2 19 H22 V22.5 H2 Z"/>',
	SHAPE_BOX: '<path d="M3 3.5 H21 V20.5 H3 Z"/>',
	SHAPE_ROUNDED_BOX: '<path d="M8 3.5 H16 A6 6 0 0 1 22 9.5 V14.5 A6 6 0 0 1 16 20.5 H8 A6 6 0 0 1 2 14.5 V9.5 A6 6 0 0 1 8 3.5 Z"/>',
	SHAPE_CYLINDER: '<path d="M4 5.5 A8 3.6 0 0 1 20 5.5 V18.5 A8 3.6 0 0 1 4 18.5 Z M6.5 5.7 A5.5 1.7 0 0 0 17.5 5.7 A5.5 1.7 0 0 0 6.5 5.7 Z"/>',
	SHAPE_WEDGE: '<path d="M2 20.5 V4 L22.5 20.5 Z"/>',
	SHAPE_TUBE: '<path d="M12 2 A10 10 0 1 0 12 22 A10 10 0 1 0 12 2 Z M12 7 A5 5 0 1 0 12 17 A5 5 0 1 0 12 7 Z"/>',
	SHAPE_DOME: '<path d="M2 18 A10 12 0 0 1 22 18 V20.5 H2 Z"/>',
	## A box that is open at the top
	HOLLOW: '<path d="M2 3 H7 V16 H17 V3 H22 V21 H2 Z"/>',
	EYE: '<path d="M0.5 12 C4 6 8 4 12 4 C16 4 20 6 23.5 12 C20 18 16 20 12 20 C8 20 4 18 0.5 12 Z M12 7.5 A4.5 4.5 0 1 0 12 16.5 A4.5 4.5 0 1 0 12 7.5 Z"/>',
	EYE_CLOSED: '<path d="M1 9.5 L3.6 7.6 C8 13.6 16 13.6 20.4 7.6 L23 9.5 C17.6 17 6.4 17 1 9.5 Z"/>',
	LOCK: '<path d="M4 10.5 H20 V22 H4 Z M6.5 10.5 V7.5 A5.5 5.5 0 0 1 17.5 7.5 V10.5 H14.7 V7.5 A2.7 2.7 0 0 0 9.3 7.5 V10.5 Z"/>',
	UNLOCK: '<path d="M4 10.5 H20 V22 H4 Z M6.5 10.5 V6.5 A5.5 5.5 0 0 1 17.5 6.5 H14.7 A2.7 2.7 0 0 0 9.3 6.5 V10.5 Z"/>',
	ARROW_UP: '<path d="M12 3 L21.5 14 H15 V21 H9 V14 H2.5 Z"/>',
	ARROW_DOWN: '<path d="M12 21 L21.5 10 H15 V3 H9 V10 H2.5 Z"/>',
	TRASH: '<path d="M3 4.5 H8.5 V2 H15.5 V4.5 H21 V7.5 H3 Z M4.5 9 H19.5 L18.5 22.5 H5.5 Z"/>',
	## A chip with its legs
	PARTS: '<path d="M6 3 H18 V21 H6 Z M9 6 A1.5 1.5 0 1 0 12 6 A1.5 1.5 0 1 0 9 6 Z M1 5 H4.5 V8 H1 Z M1 10.5 H4.5 V13.5 H1 Z'
		+ ' M1 16 H4.5 V19 H1 Z M19.5 5 H23 V8 H19.5 Z M19.5 10.5 H23 V13.5 H19.5 Z M19.5 16 H23 V19 H19.5 Z"/>',
	PIN: '<path d="M7 1.5 H17 V4.5 H15.8 V10.5 L19.5 14.5 V16.5 H13.4 V22.5 H10.6 V16.5 H4.5 V14.5 L8.2 10.5 V4.5 H7 Z"/>',
	SETTINGS: '<path d="%s"/>' % GEAR_PATH,
	DAYLIGHT: '<path d="M12 6.5 A5.5 5.5 0 1 0 12 17.5 A5.5 5.5 0 1 0 12 6.5 Z M10.7 0.5 H13.3 V4.5 H10.7 Z M10.7 19.5 H13.3 V23.5 H10.7 Z'
		+ ' M0.5 10.7 H4.5 V13.3 H0.5 Z M19.5 10.7 H23.5 V13.3 H19.5 Z"/>'
		+ '<path transform="rotate(45 12 12)" d="M10.7 0.5 H13.3 V4.5 H10.7 Z M10.7 19.5 H13.3 V23.5 H10.7 Z'
		+ ' M0.5 10.7 H4.5 V13.3 H0.5 Z M19.5 10.7 H23.5 V13.3 H19.5 Z"/>',
	DESK_LAMP: '<path d="M7.5 2 H16.5 L22 13 H2 Z M10.7 13 H13.3 V19 H18 V22 H6 V19 H10.7 Z"/>',
	DOT: '<path d="M12 5 A7 7 0 1 0 12 19 A7 7 0 1 0 12 5 Z"/>',
	RING: '<path d="M12 2.5 A9.5 9.5 0 1 0 12 21.5 A9.5 9.5 0 1 0 12 2.5 Z M12 6 A6 6 0 1 1 12 18 A6 6 0 1 1 12 6 Z"/>',
	RING_DOT: '<path d="M12 1.5 A10.5 10.5 0 1 0 12 22.5 A10.5 10.5 0 1 0 12 1.5 Z M12 4.7 A7.3 7.3 0 1 1 12 19.3 A7.3 7.3 0 1 1 12 4.7 Z'
		+ ' M12 8 A4 4 0 1 0 12 16 A4 4 0 1 0 12 8 Z"/>',
	CHECK_CIRCLE: '<path d="M12 1 A11 11 0 1 0 12 23 A11 11 0 1 0 12 1 Z M10.4 17.4 L5.4 12.5 L7.6 10.3 L10.4 13 L16.4 6.9 L18.6 9.1 Z"/>',
	SHIELD_CHECK: '<path d="M12 0.8 L21.8 4.2 V11.5 C21.8 17.2 17.8 21.2 12 23.4 C6.2 21.2 2.2 17.2 2.2 11.5 V4.2 Z M10.4 17.4 L5.4 12.5 L7.6 10.3 L10.4 13 L16.4 6.9 L18.6 9.1 Z"/>',
	ALERT: '<path d="M12 1.2 L23.6 22 H0.4 Z M10.6 8.5 H13.4 V15.2 H10.6 Z M10.6 16.8 H13.4 V19.4 H10.6 Z"/>',
	ENCLOSURE_BOX: '<path d="M3 9.5 H21 V21.5 H3 Z M8 13.5 V17.5 H16 V13.5 Z"/>',
	ENCLOSURE_LID: '<path d="M1.5 2.5 H22.5 V7 H1.5 Z"/>',
	SPARK: '<path d="M12 0.5 L14.6 9.4 L23.5 12 L14.6 14.6 L12 23.5 L9.4 14.6 L0.5 12 L9.4 9.4 Z"/>',
	## Arrows apart, and towards a line
	EXPAND: '<path d="M12 1 L19 8.5 H14 V15.5 H19 L12 23 L5 15.5 H10 V8.5 H5 Z"/>',
	PLUS: '<path d="M9.6 2 H14.4 V9.6 H22 V14.4 H14.4 V22 H9.6 V14.4 H2 V9.6 H9.6 Z"/>',
	FOLDER: '<path d="M1.5 4 H9.5 L12 7 H22.5 V9 H1.5 Z M1.5 10.8 H22.5 V20.5 H1.5 Z"/>',
	## A door with an arrow that leads out
	EXIT: '<path d="M2 2 H13 V6 H6 V18 H13 V22 H2 Z M9 10.2 H15.5 V6 L23 12 L15.5 18 V13.8 H9 Z"/>',
	RESTORE: '<path d="M10.4 0.5 H13.6 V4 H18 L12 9.6 L6 4 H10.4 Z M2.5 10.8 H21.5 V13.2 H2.5 Z M10.4 23.5 H13.6 V20 H18 L12 14.4 L6 20 H10.4 Z"/>',
}
const ARROW_PATH: String = (
	"M10 2.5 L1.5 10 L10 17.5 V13 H13.5 C17 13 18.5 14.8 18.5 18 V21.5 H22.5 V17"
	+ " C22.5 10.8 19 7.2 13.5 7.2 H10 Z"
)


## Eight teeth around a ring.
const GEAR_PATH: String = (
	"M10 1 H14 L14.6 4 L17 5 L19.6 3.4 L22.4 6.2 L20.8 8.8 L21.8 11.2 L24 11.8 V13.4 L21.6 14.6 L20.6 17 L21.8 19.8 L19.2 22.2"
	+ " L16.6 20.6 L14.4 21.4 L13.6 24 H10.4 L9.6 21.4 L7.4 20.6 L4.6 22 L2.2 19.4 L3.6 16.8 L2.6 14.4 L0 13.6 V10.4 L2.6 9.6"
	+ " L3.4 7.4 L2 4.8 L4.6 2.2 L7.2 3.6 L9.4 2.8 Z M12 7.6 A4.6 4.6 0 1 0 12 16.8 A4.6 4.6 0 1 0 12 7.6 Z"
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
