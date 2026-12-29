# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
## Icons for the GoDNA tab. Buttons draw icons at their native size and our SVGs vary a lot, so each icon is
## rasterized at the size it's shown at.

const FOLDER := "res://addons/godna/icons/"
const TAB := "godna"
const HUMANS := "humans"
const ANIMATION_STUDIO := "film"
const BODY_STUDIO := "person"
const FACE_STUDIO := "head"
const GROOM_STUDIO := "beard"
const OUTFIT_STUDIO := "shirt"
const SKIN_STUDIO := "skin"
const COMBINER := "film_cartridge"
const CHARACTER_ANIMATIONS := "archive_arrow_down"
const LIGHTS := "spotlight"
const PANEL := "gear"
const PLAY := "play"
const PAUSE := "pause"
const TO_START := "reverse"
const CUT := "scissors"
const BAKE := "floppy_disk"
const PACK := "archive_arrow_down"
const UNPACK := "arrow_right_from_bracket"
const VISIBLE := "eye"
const HIDDEN := "eye_closed"
const RECORD := "circle"
const STOP := "square"
const LIVE := "signal"
const FOLDER_PICK := "folder"
const OPEN := "folder_open"
const REFRESH := "arrow_clockwise"
const LOOP := "arrows_clockwise"
const RESET := "arrow_counterclockwise"
const IMPORT := "arrow_down_to_bracket"
const DELETE := "trash_can"
const TWIST := "rotate"
const CUSTOM_COLOR := "palette"
const MATCH_COLOR := "pipette"
const SHADOWS := "circle_half_filled"
const LIGHT_ROTATION := "orbit"
const BRIGHTNESS := "sun"
const CAMERA := "video_camera"
const PERSPECTIVE := "grid_perspective"
const ORTHOGRAPHIC := "grid_fine"
const FIELD_OF_VIEW := "field_of_view"
const FOCUS := "target"
const FOLLOW := "link"
const FOLLOW_VERTICAL := "arrow_double_vertical"
const FOLLOW_LAG := "wave"
const RULER := "ruler"
const TIMELINE := "video_player"
const MIRROR := "mirror_horizontally"
const INVERT_YAW := "arrow_double_horizontal"
const INVERT_PITCH := "arrow_double_vertical"
const INVERT_ROLL := "rotate"
const BACK := "chevron_left"
const OPEN_PAGE := "chevron_right"
const INFLUENCE := "sliders"
const GRAPHICS := "sliders"
const WARNING := "warning"
const DRAW_MODE := "grid_fine"
const SKELETON := "person"
const CLAY := "skin"
const REST_POSE := "pause"
const REPORT := "warning"

static var _cache := {}


## An icon by name at `side` pixels, scaled by the editor scale. Null if it's missing.
static func get_icon(icon_name: String, side := 16) -> Texture2D:
	var scale := 1.0
	if Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		scale = Engine.get_singleton(&"EditorInterface").get_editor_scale()
	var pixels := roundi(side * scale)
	var key := "%s@%d" % [icon_name, pixels]
	if key in _cache:
		return _cache[key]
	var path := FOLDER + icon_name + ".svg"
	var image := _from_svg(path, pixels)
	if image == null:
		# No SVG available (exported project), so scale the imported texture.
		var texture := load(path) as Texture2D if ResourceLoader.exists(path) else null
		image = texture.get_image() if texture else null
		if image == null or image.is_empty():
			push_warning("GoDNA: icon %s is missing; put it back or reimport it." % path)
			return null
		if image.is_compressed():
			image.decompress()
		image.resize(pixels, pixels, Image.INTERPOLATE_LANCZOS)
	_cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]


## Replaces a CheckBox's check mark with icons.
static func use_for_check(check: CheckBox, on_icon: String, off_icon: String, side := 16) -> void:
	var on := get_icon(on_icon, side)
	var off := get_icon(off_icon, side)
	if on == null or off == null:
		return
	for state in ["checked", "checked_disabled"]:
		check.add_theme_icon_override(state, on)
	for state in ["unchecked", "unchecked_disabled"]:
		check.add_theme_icon_override(state, off)


# Rasterizes an SVG so its longer side is `pixels`. Null if it can't be read.
static func _from_svg(path: String, pixels: int) -> Image:
	var source := FileAccess.get_file_as_bytes(path)
	if source.is_empty():
		return null
	var image := Image.new()
	if image.load_svg_from_buffer(source, 1.0) != OK or image.is_empty():
		return null
	var side := maxi(image.get_width(), image.get_height())
	if side != pixels and image.load_svg_from_buffer(source, float(pixels) / side) != OK:
		return null
	return image
