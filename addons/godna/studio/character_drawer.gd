# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends "slide_drawer.gd"
## The Characters drawer. Shows each character as a tile with a preview; click to load it, use the reimport button to
## import it again, or the trash button to delete it. The Import button sits under the list, or in the middle when there
## are no characters yet.

signal character_selected(path: String)
signal import_requested
signal reimport_requested(path: String)
signal delete_requested(path: String)
signal report_requested(path: String)

const TILE := Vector2(126, 152)
const ICON := 104
## Longer names are cut to this many characters and end in "...".
const MAX_NAME := 11
## Name hints for the shader badge: surfaces on Godot's standard material whose name suggests one of our shaders.
## Hair matches anywhere in the name ("Eyelashes"), and goes first so lashes and brows don't count as eyes. Eye and
## skin match whole words of the name (split at "_", digits and capitals; a plural "s" is fine), so "Armor",
## "Leggings" and "Eyewear" don't match.
const HAIR_WORDS := ["lash", "hair", "brow", "beard", "mustache", "moustache", "fur"]
const EYE_WORDS := ["eye", "eyeball", "iris", "sclera", "cornea"]
const SKIN_WORDS := ["skin", "head", "face", "body", "arm", "hand", "leg", "torso", "neck", "foot", "feet"]
## A name with one of these words is gear, not skin or an eye ("HeadGear", "Face_Mask", "Eye_Patch").
const GEAR_WORDS := ["gear", "armor", "armour", "mask", "glove", "suit", "wear", "patch", "band", "guard", "pad",
		"strap", "helmet", "cap", "hat", "sleeve", "cover", "plate", "glass", "lens"]
## Clothing surfaces with these words aren't suggested for the cloth shader.
const NOT_CLOTH := ["gun", "pistol", "rifle", "weapon", "knife", "metal", "glass"]

var _scroll: ScrollContainer
var _tiles: HFlowContainer
var _empty: CenterContainer
var _import_below: Button
var _status: Label
var _group := ButtonGroup.new()
var _paths := PackedStringArray()
var _tiles_by_path := {} # path -> Button
var _placeholder: Texture2D
var _hints := {} # path -> [modified time, tooltip]
var _issues := {} # path -> things to look at in its import report (known once it has been loaded)
var _ready := {} # path -> false while it's importing
var _current := ""
var _report: Button


func _init() -> void:
	super("Characters", Icons.get_icon(Icons.HUMANS, 22), "Characters", "Show / hide the characters in this project")
	_group.allow_unpress = false
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.32, 0.33, 0.36))
	gradient.set_color(1, Color(0.16, 0.17, 0.19))
	var placeholder := GradientTexture2D.new()
	placeholder.gradient = gradient
	placeholder.fill = GradientTexture2D.FILL_RADIAL
	placeholder.fill_from = Vector2(0.5, 0.45)
	placeholder.fill_to = Vector2(0.5, 1.0)
	placeholder.width = ICON
	placeholder.height = ICON
	_placeholder = placeholder

	# The list, or "No Imported Characters" and the button in its middle.
	var area := Control.new()
	area.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(area)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	area.add_child(_scroll)
	_tiles = HFlowContainer.new()
	_tiles.size_flags_horizontal = SIZE_EXPAND_FILL
	_tiles.add_theme_constant_override("h_separation", 8)
	_tiles.add_theme_constant_override("v_separation", 8)
	_scroll.add_child(_tiles)
	_empty = CenterContainer.new()
	_empty.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	area.add_child(_empty)
	var empty_box := VBoxContainer.new()
	empty_box.add_theme_constant_override("separation", 12)
	_empty.add_child(empty_box)
	var none := Label.new()
	none.text = "No Imported Characters"
	none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	none.add_theme_font_size_override("font_size", 17)
	empty_box.add_child(none)
	empty_box.add_child(_import_button())
	_import_below = _import_button()
	column.add_child(_import_below)
	_report = Button.new()
	_report.text = "Import Report"
	_report.icon = Icons.get_icon(Icons.REPORT)
	_report.focus_mode = FOCUS_NONE
	_report.size_flags_horizontal = SIZE_SHRINK_CENTER
	_report.tooltip_text = "What the importer built for the loaded character, whether animations retarget onto " \
			+ "it, and what to fix."
	_report.pressed.connect(func(): report_requested.emit(_current))
	_report.visible = false
	column.add_child(_report)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = WIDTH - 28
	_status.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	column.add_child(_status)
	set_characters(PackedStringArray(), [])


## Shows a tile per character. `ready[i]` is false while that one is still importing.
func set_characters(paths: PackedStringArray, ready: Array) -> void:
	if paths != _paths:
		_paths = paths
		for tile in _tiles_by_path.values():
			tile.queue_free()
		_tiles_by_path.clear()
		for path in paths:
			var tile := _tile(path)
			_tiles.add_child(tile)
			_tiles_by_path[path] = tile
	for i in paths.size():
		var tile: Button = _tiles_by_path[paths[i]]
		tile.disabled = not ready[i]
		tile.tooltip_text = paths[i] if ready[i] else "%s\n(Godot is still importing it)" % paths[i]
		_ready[paths[i]] = ready[i]
		_update_badge(paths[i])
	var empty := paths.is_empty()
	_empty.visible = empty
	_scroll.visible = not empty
	_import_below.visible = not empty


## How many things the import report of the character at `path` has to look at (the screen tells once it's loaded).
func set_issues(path: String, count: int) -> void:
	_issues[path] = count
	_update_badge(path)


## The note on surfaces of the character at `path` that could use GoDNA's shaders ("" if none).
func shader_hint(path: String) -> String:
	return _shader_hint(path) if FileAccess.file_exists(path) else ""


# The warning badge: shown when surfaces could use our shaders, or the import report has something to look at.
func _update_badge(path: String) -> void:
	if not path in _tiles_by_path:
		return
	var badge: Button = (_tiles_by_path[path] as Button).get_node("Shaders")
	var lines := PackedStringArray()
	if _ready.get(path, true):
		var count: int = _issues.get(path, 0)
		if count > 0:
			lines.append("The import report has %d thing%s to look at." % [count, "" if count == 1 else "s"])
		var hint := _shader_hint(path)
		if not hint.is_empty():
			lines.append(hint)
	badge.tooltip_text = "\n\n".join(lines) + ("\n\nClick for the import report." if lines else "")
	badge.visible = not lines.is_empty()


## Highlights the loaded character's tile.
func set_current(path: String) -> void:
	_current = path
	_report.visible = not path.is_empty()
	for p in _tiles_by_path:
		(_tiles_by_path[p] as Button).set_pressed_no_signal(p == path)


## Shows `texture` as the preview of the character at `path`.
func set_preview(path: String, texture: Texture2D) -> void:
	if path in _tiles_by_path:
		(_tiles_by_path[path].get_node("Box/Icon") as TextureRect).texture = texture


## Status text under the list, like import progress. "" hides it.
func set_status(text: String) -> void:
	_status.text = text
	_status.visible = not text.is_empty()


## Truncates a name to MAX_NAME characters.
static func short_name(name: String) -> String:
	return name if name.length() <= MAX_NAME else name.left(MAX_NAME) + "..."


func _import_button() -> Button:
	var button := Button.new()
	button.text = "Import Character..."
	button.icon = Icons.get_icon(Icons.IMPORT)
	button.focus_mode = FOCUS_NONE
	button.size_flags_horizontal = SIZE_SHRINK_CENTER
	button.tooltip_text = "Pick the .gdna in a folder written by the Unreal exporter (GoDNA Human Exporter), " \
			+ "or a Character Creator FBX (with its .json and textures folder next to it). " \
			+ "The character is copied into the humans folder and imported."
	button.pressed.connect(import_requested.emit)
	return button


func _tile(path: String) -> Button:
	var tile := Button.new()
	tile.toggle_mode = true
	tile.button_group = _group
	tile.custom_minimum_size = TILE
	tile.focus_mode = FOCUS_NONE
	tile.pressed.connect(func(): character_selected.emit(path))
	var box := VBoxContainer.new()
	box.name = "Box"
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 8)
	box.add_theme_constant_override("separation", 6)
	tile.add_child(box)
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.custom_minimum_size = Vector2(ICON, ICON)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = SIZE_SHRINK_CENTER
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.texture = _placeholder
	box.add_child(icon)
	var label := Label.new()
	label.text = short_name(path.get_file().get_basename())
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(label)
	# Reimport in the top-left corner over the preview, delete in the top-right.
	var reimport := _corner_button(Icons.REFRESH, "R", Color(0.6, 0.85, 1),
			"Reimport this character, e.g. after updating GoDNA or replacing its FBX files")
	reimport.set_anchors_and_offsets_preset(PRESET_TOP_LEFT, PRESET_MODE_MINSIZE, 4)
	reimport.pressed.connect(func(): reimport_requested.emit(path))
	tile.add_child(reimport)
	var delete := _corner_button(Icons.DELETE, "x", Color(1, 0.55, 0.5),
			"Delete this character from the project (moves its folder to the system trash)")
	delete.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT, PRESET_MODE_MINSIZE, 4)
	delete.pressed.connect(func(): delete_requested.emit(path))
	tile.add_child(delete)
	# Under the delete button: a warning when surfaces could use our shaders but don't, or the import report has
	# something to look at (shown by _update_badge).
	var badge := _corner_button(Icons.WARNING, "!", Color(1, 0.8, 0.3), "")
	badge.name = "Shaders"
	badge.self_modulate = Color(1, 0.75, 0.25)
	badge.visible = false
	badge.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT, PRESET_MODE_MINSIZE, 4)
	badge.offset_top += 28
	badge.offset_bottom += 28
	badge.pressed.connect(func(): report_requested.emit(path))
	tile.add_child(badge)
	return tile


## The badge's tooltip for the character at `path`: its surfaces on Godot's standard material that could use one of
## GoDNA's shaders, and where to switch them. "" when there are none (MetaHumans get our shaders already).
## A name-based hint only: nothing switches until the user picks the shader. Cached until the .gdna changes.
func _shader_hint(path: String) -> String:
	var modified := FileAccess.get_modified_time(path)
	if path in _hints and _hints[path][0] == modified:
		return _hints[path][1]
	var manifest = JSON.parse_string(FileAccess.get_file_as_string(path))
	var text := _hint_text(manifest) if manifest is Dictionary else ""
	_hints[path] = [modified, text]
	return text


static func _hint_text(manifest: Dictionary) -> String:
	var materials: Dictionary = manifest.get("materials") if manifest.get("materials") is Dictionary else {}
	var overrides: Dictionary = manifest.get("overrides") if manifest.get("overrides") is Dictionary else {}
	var parts := [] # [entry, studio, is clothing]
	for key in ["body", "head"]:
		if manifest.get(key) is Dictionary:
			parts.append([manifest[key], "Skin Studio", false])
	for group in [["clothes", "Outfit Studio", true], ["grooms", "Groom Studio", false]]:
		if manifest.get(group[0]) is Array:
			for entry in manifest[group[0]]:
				if entry is Dictionary:
					parts.append([entry, group[1], group[2]])
	var lines := PackedStringArray()
	for part in parts:
		var entry: Dictionary = part[0]
		var changed = overrides.get(String(entry.get("file", "")).get_file(), {})
		for surface in entry.get("surfaces", []):
			if not surface is Dictionary:
				continue
			var material = materials.get(surface.get("material", ""), {})
			var own = changed.get(str(int(surface.get("index", -1))), {}) if changed is Dictionary else {}
			if not material is Dictionary or material.get("kind") != "standard" \
					or own is Dictionary and (own.has("shader") or own.get("visible", true) == false):
				continue
			var graph = material.get("graph", {})
			var opaque: bool = not graph is Dictionary or graph.get("blend", "opaque") == "opaque"
			var name := String(surface.get("slot", ""))
			var material_name := String(surface.get("material", "")).get_extension()
			if name.is_empty():
				name = material_name
			var text := (name + " " + material_name).to_lower()
			var words := _words(name + " " + material_name)
			var gear := GEAR_WORDS.any(func(w): return _has_word(words, w))
			# What the Shader dropdown offers (material_studio.gd SHADERS): hair on see-through surfaces, eye and
			# cloth on opaque ones, skin on any (cut out by its alpha). Eyes only on the body and head meshes.
			var shader := ""
			if not opaque and HAIR_WORDS.any(func(w): return w in text):
				shader = "Hair"
			elif opaque and not part[2] and not gear and EYE_WORDS.any(func(w): return _has_word(words, w)):
				shader = "Eye"
			elif not gear and SKIN_WORDS.any(func(w): return _has_word(words, w)):
				shader = "Skin"
			elif part[2] and opaque and NOT_CLOTH.all(func(w): return not w in text):
				shader = "Cloth"
			var line := "  %s: %s shader (%s)" % [name, shader, part[1]]
			if not shader.is_empty() and not line in lines:
				lines.append(line)
	if lines.is_empty():
		return ""
	return "Not a MetaHuman, so these surfaces came in with Godot's standard material.\n" \
			+ "They look compatible with GoDNA's shaders:\n" + "\n".join(lines) \
			+ "\nTo switch one, open its studio, pick the shader under Shader in the surface's section and Bake."


## A flat icon button for a tile's corner, tinted `hover` under the mouse. Shows `fallback` if the icon is missing.
func _corner_button(icon_name: String, fallback: String, hover: Color, tooltip: String) -> Button:
	var button := Button.new()
	button.flat = true
	button.focus_mode = FOCUS_NONE
	button.icon = Icons.get_icon(icon_name)
	if button.icon == null:
		button.text = fallback
	button.tooltip_text = tooltip
	button.modulate = Color(1, 1, 1, 0.6)
	button.mouse_entered.connect(func(): button.modulate = hover)
	button.mouse_exited.connect(func(): button.modulate = Color(1, 1, 1, 0.6))
	return button



# The lowercase words of a name: split at anything but letters and before capitals ("M_HeadGear01" → m, head, gear).
static func _words(name: String) -> PackedStringArray:
	var split := RegEx.create_from_string("([a-z])([A-Z])").sub(name, "$1 $2", true)
	return RegEx.create_from_string("[^a-z]+").sub(split.to_lower(), " ", true).split(" ", false)


# Whether `words` has `word`, or its plural.
static func _has_word(words: PackedStringArray, word: String) -> bool:
	return word in words or word + "s" in words or word + "es" in words
