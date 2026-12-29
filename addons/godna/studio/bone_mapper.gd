# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends ConfirmationDialog
## Map Bones, from the Import Report: picks which of the character's bones plays each humanoid bone, for skeletons
## GoDNA doesn't recognise by name. Save writes the choices into the .gdna's "bone_map" and reimports it.

const ManifestFile := preload("manifest_file.gd")
const NONE := "(none)"

## Emitted after the map was saved into the .gdna at `path`, so the screen reimports it.
signal saved(path: String)

var _path := ""
var _bones := PackedStringArray() # the character's bones, as the files name them
var _parents := PackedInt32Array()
var _order := PackedInt32Array() # bone indices depth first (each bone right after its parent), as the lists show them
var _rows := {} # humanoid name -> OptionButton
var _initial := {} # humanoid name -> bone it had when the dialog opened ("" for none)
var _user_map := {} # the .gdna's bone_map when it opened
var _required := {} # humanoid name -> true if required
var _list: VBoxContainer
var _show_all: CheckBox
var _note: Label
var _cleared := false # Reset: Save removes the bone map


func _init() -> void:
	title = "Map Bones"
	ok_button_text = "Save and Reimport"
	min_size = Vector2i(560, 520)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var intro := Label.new()
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# A width to wrap at from the start: measured with none, a wrapping label is one word per line, and the dialog
	# grows to that height and stays there.
	intro.custom_minimum_size.x = 400
	intro.text = "Pick which of the character's bones plays each humanoid bone. Animations retarget through these, " \
			+ "so every required bone (bold) needs one. The map is saved in the character's .gdna; the source " \
			+ "files aren't changed."
	column.add_child(intro)
	var bar := HBoxContainer.new()
	column.add_child(bar)
	var guess := Button.new()
	guess.name = "Guess"
	guess.text = "Guess Empty Ones"
	guess.tooltip_text = "Fills the bones that have none from the names of the character's bones (pelvis, spine, " \
			+ "clavicle, forearm, thigh, calf... with left and right). Check the result."
	guess.pressed.connect(_guess)
	bar.add_child(guess)
	var reset := Button.new()
	reset.text = "Reset"
	reset.tooltip_text = "Goes back to GoDNA's own recognition: Save and Reimport removes the bone map."
	reset.pressed.connect(_reset)
	bar.add_child(reset)
	_show_all = CheckBox.new()
	_show_all.text = "Show all"
	_show_all.tooltip_text = "Also list the optional bones: extra spine and neck bones, eyes, jaw, twists, fingers " \
			+ "and toes."
	_show_all.toggled.connect(func(_on): _filter())
	bar.add_child(_show_all)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_note = Label.new()
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 400
	_note.add_theme_color_override("font_color", Color("#ffbf40"))
	column.add_child(_note)
	confirmed.connect(_save)


## Fills the dialog from a character's import report ("godna_report" meta) and shows it.
func open(path: String, report: Dictionary) -> void:
	_path = path
	_bones = report.get("skeleton_bones", PackedStringArray())
	_parents = report.get("skeleton_parents", PackedInt32Array())
	_user_map = report.get("bone_map", {}).duplicate()
	_order = _tree_order()
	title = "Map Bones: %s" % path.get_file().get_basename()
	for child in _list.get_children():
		child.free()
	_rows.clear()
	_initial.clear()
	_required.clear()
	# Required bones first, each group in the profile's order (hips down the spine, then arms, legs).
	var humanoid: Array = report.get("humanoid", [])
	for required in [true, false]:
		for item: Dictionary in humanoid:
			if item.get("required", false) == required:
				_add_row(item.get("name", ""), item.get("bone", ""), required)
	_cleared = false
	_list.get_parent().visible = true
	_show_all.disabled = false
	_show_all.set_pressed_no_signal(false)
	_filter()
	_check()
	size = Vector2i(640, 640) # undoes any growth from an earlier opening
	popup_centered(Vector2i(640, 640))


func _add_row(target: String, bone: String, required: bool) -> void:
	var row := HBoxContainer.new()
	row.set_meta("required", required)
	var label := Label.new()
	label.text = target
	label.custom_minimum_size.x = 200
	label.clip_text = true # a fixed column, so every list starts at the same place
	label.tooltip_text = target
	if required:
		label.add_theme_font_override("font", get_theme_font("bold", "EditorFonts"))
	row.add_child(label)
	var pick := OptionButton.new()
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.fit_to_longest_item = false
	pick.add_item(NONE)
	for item in _order.size():
		var i := _order[item]
		pick.add_item(_bones[i])
		pick.set_item_metadata(item + 1, _bones[i])
		# Indent in the list only: the button shows the bare name.
		pick.get_popup().set_item_indent(item + 1, mini(_depth(i), 24))
	pick.set_item_metadata(0, "")
	_select(pick, bone)
	pick.item_selected.connect(func(_i): _check())
	row.add_child(pick)
	_list.add_child(row)
	_rows[target] = pick
	_initial[target] = bone
	_required[target] = required


func _depth(bone: int) -> int:
	var depth := 0
	var p := _parents[bone] if bone < _parents.size() else -1
	while p >= 0 and depth < 64:
		depth += 1
		p = _parents[p]
	return depth


# The bones depth first, children in skeleton order, so each list reads as the hierarchy.
func _tree_order() -> PackedInt32Array:
	var children := {}
	var roots := PackedInt32Array()
	for i in _bones.size():
		var parent := _parents[i] if i < _parents.size() else -1
		if parent >= 0 and parent < _bones.size():
			if not children.has(parent):
				children[parent] = PackedInt32Array()
			children[parent].append(i)
		else:
			roots.append(i)
	var out := PackedInt32Array()
	var stack: Array[int] = []
	for r in range(roots.size() - 1, -1, -1):
		stack.append(roots[r])
	while not stack.is_empty() and out.size() <= _bones.size():
		var bone: int = stack.pop_back()
		out.append(bone)
		var kids: PackedInt32Array = children.get(bone, PackedInt32Array())
		for k in range(kids.size() - 1, -1, -1):
			stack.append(kids[k])
	return out


func _select(pick: OptionButton, bone: String) -> void:
	var at := _order.find(_bones.find(bone)) if _bones.has(bone) else -1
	pick.select(at + 1 if at >= 0 else 0)


func _value(target: String) -> String:
	var pick: OptionButton = _rows[target]
	return pick.get_item_metadata(pick.selected)


func _filter() -> void:
	for row in _list.get_children():
		row.visible = _show_all.button_pressed or row.get_meta("required", false)


# Notes what's still missing or picked twice; Save is off while a bone plays two parts.
func _check() -> void:
	var missing := PackedStringArray()
	var used := {}
	var twice := PackedStringArray()
	for target in _rows:
		var bone := _value(target)
		if bone.is_empty():
			if _required[target]:
				missing.append(target)
		elif used.has(bone):
			twice.append("%s (%s and %s)" % [bone, used[bone], target])
		else:
			used[bone] = target
	var lines := PackedStringArray()
	if not twice.is_empty():
		lines.append("A bone can only play one part: " + ", ".join(twice) + ".")
	if not missing.is_empty():
		lines.append("Still without a bone: %s. The character imports, but animations won't retarget onto it."
				% ", ".join(missing))
	_note.text = "\n".join(lines)
	get_ok_button().disabled = not twice.is_empty()


# Name heuristics for the usual humanoid bones; fills only rows that have no bone.
func _guess() -> void:
	var keys := {
		"Hips": [["pelvis", "hips", "hip"], ""],
		"Spine": [["spine", "spine1", "spine01", "spine_01"], ""],
		"Neck": [["neck"], ""],
		"Head": [["head"], ""],
	}
	for side in ["Left", "Right"]:
		keys[side + "Shoulder"] = [["clavicle", "shoulder", "collar", "clav"], side]
		keys[side + "UpperArm"] = [["upperarm", "uparm", "arm"], side]
		keys[side + "LowerArm"] = [["forearm", "lowerarm", "elbow"], side]
		keys[side + "Hand"] = [["hand", "wrist"], side]
		keys[side + "UpperLeg"] = [["thigh", "upleg", "upperleg"], side]
		keys[side + "LowerLeg"] = [["calf", "shin", "knee", "lowerleg", "leg"], side]
		keys[side + "Foot"] = [["foot", "ankle"], side]
		keys[side + "Toes"] = [["toe", "toes", "ball"], side]
	var used := {}
	for target in _rows:
		if not _value(target).is_empty():
			used[_value(target)] = true
	for target in keys:
		if not _rows.has(target) or not _value(target).is_empty():
			continue
		var best := -1
		var best_score := 1 << 30
		for i in _bones.size():
			if used.has(_bones[i]):
				continue
			var score := _score(_bones[i], keys[target][0], keys[target][1])
			if score < 0:
				continue
			score = score * 1000 + _depth(i) * 10 + _bones[i].length()
			if score < best_score:
				best_score = score
				best = i
		if best >= 0:
			_select(_rows[target], _bones[best])
			used[_bones[best]] = true
	_check()


# How well `bone` fits: the index of the first keyword it has (lower is better), or -1.
func _score(bone: String, words: Array, side: String) -> int:
	var lower := bone.to_lower()
	for skip in ["twist", "roll", "ik", "end", "nub", "helper", "corrective", "target", "pole", "finger", "thumb",
			"index", "middle", "ring", "pinky", "eye", "jaw", "weapon", "prop"]:
		if lower.contains(skip):
			return -1
	if _side(bone) != side:
		return -1
	# Leave the side marker out so "upperarm_l" and "l_upperarm" both read "upperarm".
	var bare := lower.replace("left", "").replace("right", "")
	for i in words.size():
		var word: String = words[i]
		if bare.contains(word):
			# "arm" alone shouldn't take a forearm, and "leg" a thigh.
			if word == "arm" and (bare.contains("fore") or bare.contains("lower")):
				continue
			if word == "leg" and (bare.contains("up") or bare.contains("thigh")):
				continue
			return i
	return -1


# "Left", "Right" or "" from a bone name's side marker: "left"/"right", a separate "l"/"r" ("thigh_l",
# "Bip01 L Thigh") or an upper-case prefix letter ("LThigh").
func _side(bone: String) -> String:
	var lower := bone.to_lower()
	if lower.contains("left"):
		return "Left"
	if lower.contains("right"):
		return "Right"
	for part in lower.replace(".", "_").replace(" ", "_").replace("-", "_").replace(":", "_").split("_", false):
		if part == "l":
			return "Left"
		if part == "r":
			return "Right"
	if bone.length() > 2 and bone[1] == bone[1].to_upper() and bone[1] != bone[1].to_lower():
		if bone[0] == "L":
			return "Left"
		if bone[0] == "R":
			return "Right"
	return ""


func _reset() -> void:
	_cleared = true
	_list.get_parent().visible = false
	_show_all.disabled = true
	_note.text = "Save and Reimport removes the bone map and goes back to GoDNA's own recognition. Close to keep it."
	get_ok_button().disabled = false


func _save() -> void:
	var map: Dictionary = {} if _cleared else _user_map.duplicate()
	for target in {} if _cleared else _rows:
		var bone := _value(target)
		if bone != _initial[target]:
			map[target] = bone
	if ManifestFile.set_block(_path, "bone_map", map) != OK:
		push_error("GoDNA: couldn't write the bone map into %s. Check that the file is writable." % _path)
		return
	saved.emit(_path)
