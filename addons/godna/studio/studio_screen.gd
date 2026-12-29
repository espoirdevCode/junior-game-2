# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends VBoxContainer
## The GoDNA main screen. A top bar picks the studio, and below it is a 3D view of the character with the active
## studio's panel and timeline on top. Drawers on the right hold the character list, the lights and the camera.
## [br]SubViewports don't get input in the editor, so the overlay catches mouse and keys and passes them on to the
## studio and camera. Click the view to give it focus.
## [br]The editions differ by which studio files they have (tools/package_editions.py): GoDNA Pro has them all,
## GoDNA Standard has only Animations and Materials, and GoDNA Lite none (the view and the drawers). So the studios, the preview timeline and
## the copy-out of a character's own animation are loaded by path when their files are there, never preloaded.

const HeightRuler := preload("height_ruler.gd")
const ViewModes := preload("view_modes.gd")
const ImportReport := preload("import_report.gd")
const BoneMapper := preload("bone_mapper.gd")
const ManifestFile := preload("manifest_file.gd")
const OrbitCamera := preload("orbit_camera.gd")
const CharacterDrawer := preload("character_drawer.gd")
const SlideDrawer := preload("slide_drawer.gd")
const StudioLights := preload("studio_lights.gd")
const GraphicsDrawer := preload("graphics_drawer.gd")
const Icons := preload("icons.gd")
const PreviewRenderer := preload("preview_renderer.gd")
const Field := preload("field.gd")
const SETTINGS := "user://godna_studio.cfg"
## Studio indices. Body, Face, the Combiner and Character Animations share the Animation Studio tab.
const BODY := 0
const FACE := 1
const GROOM := 2
const OUTFIT := 3
const SKIN := 4
const COMBINER := 5
const CHARACTER := 6
## GoDNA Standard's simplified material tab, in place of Groom, Outfit and Skin Studio.
const MATERIALS := 7
## GoDNA Standard's simplified Character Animations, in place of the Animation Studio tab.
const ANIMATIONS := 8
const STUDIO_NAMES: PackedStringArray = ["Body", "Face", "Groom Studio", "Outfit Studio", "Skin Studio",
		"Animation Combiner", "Character Animations", "Materials", "Animations"]
const STUDIO_ICONS: PackedStringArray = [Icons.BODY_STUDIO, Icons.FACE_STUDIO, Icons.GROOM_STUDIO, Icons.OUTFIT_STUDIO,
		Icons.SKIN_STUDIO, Icons.COMBINER, Icons.CHARACTER_ANIMATIONS, Icons.CUSTOM_COLOR, Icons.ANIMATION_STUDIO]
## Each studio's script, next to this one. A studio whose file is missing isn't in this edition.
const STUDIO_FILES: PackedStringArray = ["body_studio.gd", "face_studio.gd", "groom_studio.gd", "outfit_studio.gd",
		"skin_studio.gd", "animation_combiner.gd", "character_animations.gd", "basic_material_studio.gd",
		"basic_animation_studio.gd"]
## GoDNA Pro only: the preview timeline, and copying a character's own animation out as a body clip and face take.
const PREVIEW_TIMELINE_FILE := "preview_timeline.gd"
const CHARACTER_MOTION_FILE := "character_motion.gd"
## The Animation Studio tab's menu, in order.
const ANIMATION_STUDIOS: PackedInt32Array = [FACE, BODY, COMBINER, CHARACTER]
## The studios that share the preview timeline.
const PREVIEW_STUDIOS: PackedInt32Array = [GROOM, OUTFIT, SKIN]
## Seconds a timeline takes to slide down or up.
const TIMELINE_SLIDE_TIME := 0.25
## Folders the plugin creates: one for characters, and default folders for body clips, face takes and combined
## animations.
const HUMANS_FOLDER := "res://GoDNA/humans"
const BODY_ANIMATIONS_FOLDER := "res://GoDNA/animations/body"
const FACE_ANIMATIONS_FOLDER := "res://GoDNA/animations/face"
const COMBINED_ANIMATIONS_FOLDER := "res://GoDNA/animations/combined"
# The Camera drawer's Display list: [caption, Viewport debug draw].
## The Pose list in the Camera drawer: [caption, view_modes.gd's pose].
const POSES := [["Animation", ""], ["Rest Pose", "Rest"], ["Export Pose", "Export"]]
## The Display list: [name, the viewport's debug draw, view_modes.gd's look]. Wireframe is view_modes.gd's own.
const DRAW_MODES := [
	["Lit", Viewport.DEBUG_DRAW_DISABLED, ""],
	["Unshaded", Viewport.DEBUG_DRAW_UNSHADED, ""],
	["Wireframe", Viewport.DEBUG_DRAW_DISABLED, ViewModes.WIREFRAME],
	["Lighting Only", Viewport.DEBUG_DRAW_LIGHTING, ""],
	["Normals", Viewport.DEBUG_DRAW_DISABLED, ViewModes.NORMALS],
	["UV Checker", Viewport.DEBUG_DRAW_DISABLED, ViewModes.UV_CHECKER],
	["Bone Weights", Viewport.DEBUG_DRAW_DISABLED, ViewModes.WEIGHTS],
]
## How close (pixels) the mouse has to be to a joint to name it or pick it.
const JOINT_PICK_RADIUS := 10.0

## The character in the view (null if none is loaded).
var character: GoDNAHuman
var character_path := ""
var camera: OrbitCamera
## Root of the 3D scene. Studios put their helpers (IK markers and such) here.
var world: Node3D
## Full-size Control over the 3D view; studios add their UI here.
var overlay: Control
## Preview timeline for Groom, Outfit and Skin Studio (preview_timeline.gd). Hidden until pulled up. Null in the
## editions without it.
var preview: Control
## Settings for the screen and all the studios.
var settings := ConfigFile.new()
## Where characters are listed from and imported to.
var humans_folder := HUMANS_FOLDER

var _studios: Array[Node] = [] # by studio index, null for a studio this edition doesn't have
var _studio := -1
var _tabs: Array[Button] = [] # tab button per studio
var _animation_tab: Button
var _animation_menu: PopupMenu
var _name: Label
var _drawer: CharacterDrawer
var _lights_drawer: StudioLights
var _graphics_drawer: GraphicsDrawer
var _drawers: Array[SlideDrawer] = [] # only one is open at a time
var _previews: PreviewRenderer
var _import_dialog: FileDialog
var _replace_dialog: ConfirmationDialog
var _replace_source := ""
var _discard_dialog: ConfirmationDialog
var _delete_dialog: ConfirmationDialog
var _delete_path := "" # the .gdna the delete dialog asks about
var _discard_action := Callable() # what to do once the user agrees to lose the unbaked changes
var _importing := false
var _pending := "" # imported character to show once Godot has imported it
var _paths := PackedStringArray() # .gdna files in the humans folder, in drawer order
var _viewport: SubViewport
var _camera_drawer: SlideDrawer
var _perspective: Button
var _orthographic: Button
var _fov_box: VBoxContainer # the field of view slider, shown in perspective
var _fov: HSlider
var _focus_list: OptionButton
var _follow: CheckBox
var _follow_vertical: CheckBox
var _follow_lag: HSlider
var _ruler_button: Button
var _ruler: HeightRuler
var _view_modes: ViewModes
var _draw_mode: OptionButton
var _skeleton_check: CheckBox
var _clay_check: CheckBox
var _pose_list: OptionButton
var _pose_note: Label
var _weight_bone: OptionButton
var _bone_label: Label
var _report_dialog: AcceptDialog
var _map_bones: Button
var _bone_mapper: ConfirmationDialog
var _report_text: RichTextLabel
var _timeline_button: Button # slides the active studio's timeline down and up
var _timeline_slide := 1.0 # 1 up, 0 down
var _timeline_tween: Tween
var _message: Label
var _built := false
var _shown := false
const TOOLTIP_WIDTH := 64 # characters per tooltip line
var _stale := false # project files changed while hidden


func _init() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	size_flags_vertical = SIZE_EXPAND_FILL
	visible = false


## Called by the editor when the tab is shown or left. Builds the screen the first time. While hidden nothing runs,
## and Face Studio lets go of its UDP port so a running game can have it.
func set_shown(on: bool) -> void:
	visible = on
	process_mode = PROCESS_MODE_INHERIT if on else PROCESS_MODE_DISABLED
	if on == _shown:
		return
	_shown = on
	if _built:
		_graphics_drawer.set_active(on)
	if not _built:
		_build()
		return
	if on and _stale:
		refresh()
	if _studio >= 0:
		_studios[_studio].set_active(on)


## Switches to a studio (BODY, FACE, GROOM, OUTFIT, SKIN, COMBINER or CHARACTER).
func show_studio(index: int) -> void:
	if not has_studio(index):
		return
	if index == _studio:
		_sync_tabs() # a press on the active tab doesn't release it
		return
	if _studio >= 0 and _shown:
		_studios[_studio].set_active(false)
	if preview and not index in PREVIEW_STUDIOS:
		preview.stop() # puts the character back for the next studio
	_studio = index
	if _timeline_tween:
		_timeline_tween.kill()
	_timeline_slide = 1.0 if _timeline_up() else 0.0
	if index in ANIMATION_STUDIOS:
		_animation_tab.text = "Animation Studio: " + STUDIO_NAMES[index]
		for i in _animation_menu.item_count:
			_animation_menu.set_item_checked(i, _animation_menu.get_item_id(i) == index)
	_sync_tabs()
	if _shown:
		_studios[index].set_active(true)
	sync_camera_focus()
	settings.set_value("screen", "studio", index)
	save_settings()


func get_studio(index: int) -> Node:
	return _studios[index] if index >= 0 and index < _studios.size() else null


func has_studio(index: int) -> bool:
	return get_studio(index) != null


## Whether this is GoDNA Pro (it has Face Studio).
static func is_pro() -> bool:
	return FileAccess.file_exists(_here(STUDIO_FILES[FACE]))


## The main screen tab's name, after the edition: "GoDNA Pro" (Face Studio), "GoDNA Standard" (the Animations or
## Materials tab) or "GoDNA Lite" (neither).
static func tab_name() -> String:
	if is_pro():
		return "GoDNA Pro"
	if FileAccess.file_exists(_here(STUDIO_FILES[ANIMATIONS])) or FileAccess.file_exists(_here(STUDIO_FILES[MATERIALS])):
		return "GoDNA Standard"
	return "GoDNA Lite"


# A file next to this script.
static func _here(file: String) -> String:
	return (Icons as Script).resource_path.get_base_dir().path_join(file)


# The studios this edition has.
func _present() -> Array[Node]:
	var out: Array[Node] = []
	for studio in _studios:
		if studio:
			out.append(studio)
	return out


## Whether files can be listed in Character Animations: the tab is built and has a character.
func can_offer_animations() -> bool:
	return _built and not character_path.is_empty() and has_studio(CHARACTER)


## Opens Character Animations with the files or folder listed to pack (the FileSystem dock's menu).
func offer_animations(paths: PackedStringArray) -> void:
	if not has_studio(CHARACTER):
		return
	EditorInterface.set_main_screen_editor(tab_name())
	show_studio(CHARACTER)
	_studios[CHARACTER].offer_paths(paths)


## Loads a .gdna character into the studios. Unbaked changes are dropped, so anything the user triggers should go
## through confirm_discard() first.
func load_character(path: String) -> void:
	var active := _shown and _studio >= 0
	if active:
		_studios[_studio].set_active(false)
	for studio in _present():
		studio.set_character(null)
	if character:
		world.remove_child(character)
		character.queue_free()
		character = null
	character_path = path
	_message.text = ""
	if path.is_empty():
		_message.text = _no_character_message()
		open_drawer(_drawer)
	else:
		# Replace the cached scene so a reimport shows up.
		var scene := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
		var node := scene.instantiate() if scene else null
		if node is GoDNAHuman:
			character = node
			world.add_child(character)
			_apply_lod()
			_copy_out_motion()
		else:
			if node:
				node.free()
			_message.text = "%s didn't import as a GoDNAHuman character. Reimport it with the current plugin " % path \
					+ "(FileSystem dock: right-click > Reimport) and check the Output panel."
	camera.bounds = _bounds(character) if character else OrbitCamera.DEFAULT_BOUNDS
	_ruler.measure(character)
	_view_modes.set_character(character)
	_update_pose_note()
	_fill_weight_bones()
	if character:
		_drawer.set_issues(path, ImportReport.issues(character))
	if _report_dialog and _report_dialog.visible:
		_report_text.text = ImportReport.text(character, _drawer.shader_hint(path))
		_map_bones.visible = ImportReport.can_map_bones(character)
	_ruler_button.disabled = _ruler.height <= 0.0
	for studio in _present():
		studio.set_character(character)
	if preview:
		preview.set_character(character)
	_drawer.set_current(path)
	_name.text = path.get_file().get_basename()
	settings.set_value("screen", "character", path)
	save_settings()
	if active:
		_studios[_studio].set_active(true)
	elif character and _studio < 0:
		_frame_full_body() # no studio frames it (GoDNA Lite)
	sync_camera_focus()


# The character file's own animation (an iClone motion) as a body clip and a face take, so the studios list it.
func _copy_out_motion() -> void:
	if not FileAccess.file_exists(_here(CHARACTER_MOTION_FILE)):
		return # GoDNA Pro only: there's no Body or Face Studio to list them
	var written: PackedStringArray = load(_here(CHARACTER_MOTION_FILE)).copy_out(character, character_path, BODY_ANIMATIONS_FOLDER, FACE_ANIMATIONS_FOLDER)
	if written.is_empty():
		return
	for path in written:
		file_saved(path)
	for studio in _present():
		studio.refresh()
	_drawer.set_status("%s's own animation is in Body Studio (%s) and Face Studio." 			% [character_path.get_file().get_basename(), BODY_ANIMATIONS_FOLDER.path_join(character_path.get_file().get_basename())])


func _exit_tree() -> void:
	if _built and _shown:
		_graphics_drawer.set_active(false) # the editor's shadows and subsurface back to the project's


# Mesh LOD from the Graphics drawer on every mesh of the character.
func _apply_lod() -> void:
	if character:
		for mesh in character.find_children("*", "GeometryInstance3D", true, false):
			(mesh as GeometryInstance3D).lod_bias = _graphics_drawer.lod_bias


# A slightly padded box around the character, used to limit camera panning.
# The whole character from the front, as the studios' Full body view.
func _frame_full_body() -> void:
	var at := camera.bounds.get_center()
	camera.frame(at, at + Vector3(0.0, 0.2, 6.6), true)


static func _bounds(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var part := mesh.global_transform * mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return OrbitCamera.DEFAULT_BOUNDS if first else box.grow(0.1)


func _no_character_message() -> String:
	if _paths.is_empty():
		return "No characters in %s yet. Open the Characters panel on the right and press Import." % humans_folder
	return "Pick a character in the panel on the right."


## Runs `action` straight away if nothing is unbaked, otherwise asks the user first.
func confirm_discard(action: Callable) -> void:
	var unbaked := PackedStringArray()
	for i in _studios.size():
		if _studios[i] and _studios[i].has_method(&"has_unbaked_changes") and _studios[i].has_unbaked_changes():
			unbaked.append(STUDIO_NAMES[i])
	if unbaked.is_empty():
		action.call()
		return
	_discard_action = action
	_discard_dialog.dialog_text = ("%s has changes in %s that aren't baked.\nThey won't be saved if you continue. " \
			+ "Cancel and press Bake to keep them.") % [character_path.get_file().get_basename(), " and ".join(unbaked)]
	_discard_dialog.popup_centered()


## Saves every studio's changes into the .gdna and reimports it. It's all done in one go because the reimport
## reloads the character and anything not saved would be lost. Returns an error message, or "" on success.
func bake_character() -> String:
	var data := ManifestFile.read(character_path)
	if data.is_empty():
		return "Couldn't read %s. Check that it's still there (Reload the character)." % character_path
	for studio in _present():
		if studio.has_method(&"bake_into"):
			studio.bake_into(data)
	var error := ManifestFile.write(character_path, data)
	if error != OK:
		return "Couldn't write %s (%s). Check that the file isn't read-only or open in another program." \
				% [character_path, error_string(error)]
	for studio in _present():
		if studio.has_method(&"baked"):
			studio.baked(data)
	reimport_character()
	return ""


## Reimports the character's .gdna. It reloads here when done.
func reimport_character() -> void:
	reimport(character_path)


## Reimports the .gdna at `path` (_on_reimported updates its preview, and reloads it if it's the loaded one).
func reimport(path: String) -> void:
	var editor := _editor()
	if editor and not path.is_empty():
		editor.get_resource_filesystem().reimport_files(PackedStringArray([path]))


## Rescans characters, clips and takes.
func refresh() -> void:
	_stale = false
	_paths = find_files(PackedStringArray(["gdna"]), humans_folder)
	var ready := []
	for path in _paths:
		ready.append(ResourceLoader.exists(path))
	_drawer.set_characters(_paths, ready)
	_drawer.set_current(character_path)
	if character_path.is_empty():
		_message.text = _no_character_message() # e.g. the last one was deleted
	for path in _paths:
		_previews.request(path)
	if _pending in _paths and ResourceLoader.exists(_pending):
		var path := _pending
		_pending = ""
		_drawer.set_status("")
		load_character(path)
	for studio in _present():
		studio.refresh()
	if preview:
		preview.refresh()


## Creates any missing plugin folders. Returns true if it made one.
static func make_folders() -> bool:
	var made := false
	for folder in [HUMANS_FOLDER, BODY_ANIMATIONS_FOLDER, FACE_ANIMATIONS_FOLDER, COMBINED_ANIMATIONS_FOLDER]:
		if not DirAccess.dir_exists_absolute(folder):
			DirAccess.make_dir_recursive_absolute(folder)
			made = true
	return made


## Copies an exported character into <humans_folder>/<name>/ and shows it once Godot has imported it. If the
## character already exists we ask first, unless `replace` is set. A replaced character keeps its studio overrides,
## tracking influence and packed animations (unless the new export has its own), and files only the old manifest
## used are removed.
func import_character(manifest: String, replace := false) -> void:
	if _importing:
		return
	if manifest.get_extension().to_lower() == "fbx":
		import_fbx_character(manifest, replace)
		return
	var source := ProjectSettings.globalize_path(manifest.get_base_dir()).simplify_path()
	var character_name := manifest.get_file().get_basename()
	var target := humans_folder.path_join(character_name)
	var shown := target.path_join(manifest.get_file())
	if source == ProjectSettings.globalize_path(target).simplify_path():
		_show_when_imported(shown) # already in place
		return
	if DirAccess.dir_exists_absolute(target) and not replace:
		_replace_source = manifest
		_replace_dialog.dialog_text = "%s is already in %s.\nReplace its files with the ones from %s?" \
				% [character_name, humans_folder, source] \
				+ ("\nIts baked Groom / Outfit / Skin Studio changes are kept." if ManifestFile.read(shown).has("overrides") else "") \
				+ ("\nIts baked Face Studio tracking influence is kept." if ManifestFile.read(shown).has("tracking_influence") else "") \
				+ ("\nIts packed animations are kept." if ManifestFile.read(shown).has("animations") else "") \
				+ ("\nIts bone map (Map Bones) is kept." if ManifestFile.read(shown).has("bone_map") else "")
		_replace_dialog.popup_centered()
		return
	var files := manifest_files(manifest)
	if files.is_empty():
		_drawer.set_status("%s isn't a .gdna manifest. Pick the .gdna in a folder written by the Unreal exporter." \
				% manifest.get_file())
		return
	var overrides: Dictionary = ManifestFile.read(shown).get("overrides", {})
	var tracking_influence: Dictionary = ManifestFile.read(shown).get("tracking_influence", {})
	var animations := ManifestFile.get_animations(shown)
	var bone_map: Dictionary = ManifestFile.read(shown).get("bone_map", {})
	var old_files := manifest_files(shown) if FileAccess.file_exists(shown) else PackedStringArray()
	_importing = true
	for i in files.size():
		_drawer.set_status("Copying %s (%d / %d)..." % [files[i], i + 1, files.size()])
		await get_tree().process_frame # let the editor draw between files
		var to := target.path_join(files[i])
		DirAccess.make_dir_recursive_absolute(to.get_base_dir())
		var error := DirAccess.copy_absolute(source.path_join(files[i]), to)
		if error != OK:
			_importing = false
			_drawer.set_status("Couldn't copy %s to %s (%s). Check the free disk space and that the file isn't open elsewhere." \
					% [files[i], target, error_string(error)])
			return
	_importing = false
	for file in old_files:
		if not file in files:
			for stale in [target.path_join(file), target.path_join(file + ".import")]:
				if FileAccess.file_exists(stale):
					DirAccess.remove_absolute(stale)
	if not overrides.is_empty() and not ManifestFile.read(shown).has("overrides"):
		ManifestFile.set_overrides(shown, overrides)
	if not tracking_influence.is_empty() and not ManifestFile.read(shown).has("tracking_influence"):
		ManifestFile.set_block(shown, "tracking_influence", tracking_influence)
	if not animations.is_empty() and not ManifestFile.read(shown).has("animations"):
		ManifestFile.set_animations(shown, animations)
	if not bone_map.is_empty() and not ManifestFile.read(shown).has("bone_map"):
		ManifestFile.set_block(shown, "bone_map", bone_map)
	_show_when_imported(shown)


## Imports a character exported as one FBX, like Character Creator's (with its .json and textures folder next to
## it): copies the FBX and JSON into <humans_folder>/<name>/meshes/ (which Godot doesn't import on its own) and the
## textures folder into <name>/textures/, writes a .gdna for it, and has the importer fill in its materials from
## the JSON. A replaced character keeps its .gdna, so its baked studio changes stay.
func import_fbx_character(fbx: String, replace := false) -> void:
	var character_name := fbx.get_file().get_basename()
	var target := humans_folder.path_join(character_name)
	var shown := target.path_join(character_name + ".gdna")
	if DirAccess.dir_exists_absolute(target) and not replace:
		_replace_source = fbx
		_replace_dialog.dialog_text = ("%s is already in %s.\nReplace its FBX and textures with the ones from %s?" \
				+ "\nIts baked studio changes are kept.") % [character_name, humans_folder, fbx.get_base_dir()]
		_replace_dialog.popup_centered()
		return
	if not ClassDB.class_has_method(&"HumanImporter", &"setup_character_creator"):
		_drawer.set_status("The GoDNA importer (GDExtension) isn't loaded, so FBX characters can't be set up. " \
				+ "Check the Output panel for why addons/godna/godna.gdextension failed to load.")
		return
	# What to copy: from -> to.
	var copies := {fbx: target.path_join("meshes").path_join(fbx.get_file())}
	var json := fbx.get_basename() + ".json"
	if FileAccess.file_exists(json):
		copies[json] = target.path_join("meshes").path_join(json.get_file())
	var textures := fbx.get_base_dir().path_join("textures")
	for file in _files_under(textures):
		copies[textures.path_join(file)] = target.path_join("textures").path_join(file)
	_importing = true
	var i := 0
	for from: String in copies:
		i += 1
		_drawer.set_status("Copying %s (%d / %d)..." % [from.get_file(), i, copies.size()])
		await get_tree().process_frame # let the editor draw between files
		var to: String = copies[from]
		DirAccess.make_dir_recursive_absolute(to.get_base_dir())
		var error := DirAccess.copy_absolute(from, to)
		if error != OK:
			_importing = false
			_drawer.set_status("Couldn't copy %s to %s (%s). Check the free disk space and that the file isn't open elsewhere." \
					% [from, to, error_string(error)])
			return
	var ignore := FileAccess.open(target.path_join("meshes/.gdignore"), FileAccess.WRITE)
	if ignore:
		ignore.close()
	if not FileAccess.file_exists(shown):
		var file := FileAccess.open(shown, FileAccess.WRITE)
		if file == null:
			_importing = false
			_drawer.set_status("Couldn't write %s (%s)." % [shown, error_string(FileAccess.get_open_error())])
			return
		file.store_string(JSON.stringify({
			"format_version": 1, "metahuman_version": "5.8", "name": character_name,
			"body": {"file": "meshes/" + fbx.get_file(), "component": "Body", "surfaces": []},
			"head": null, "arkit_poses": null, "clothes": [], "grooms": [], "materials": {}, "textures": {},
		}, "  "))
		file.close()
	_drawer.set_status("Setting up the materials of %s..." % character_name)
	await get_tree().process_frame
	var result: Dictionary = ClassDB.class_call_static(&"HumanImporter", &"setup_character_creator",
			ProjectSettings.globalize_path(shown))
	_importing = false
	if not String(result.get("error", "")).is_empty():
		_drawer.set_status(result.error)
		return
	for warning: String in result.get("warnings", PackedStringArray()):
		push_warning("GoDNA: %s: %s" % [character_name, warning])
	_show_when_imported(shown)


## Files under `dir`, recursively, as paths relative to it. Empty if there's no such folder.
static func _files_under(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for file in DirAccess.get_files_at(dir):
		out.append(file)
	for sub in DirAccess.get_directories_at(dir):
		for file in _files_under(dir.path_join(sub)):
			out.append(sub.path_join(file))
	return out


## Moves a character to the system trash: its whole folder, or just its files if it isn't in a subfolder.
func delete_character(path: String) -> void:
	if path == character_path:
		load_character("")
	_previews.forget(path)
	var targets := PackedStringArray([_delete_target(path)])
	if targets[0] == humans_folder:
		targets = PackedStringArray()
		for file in manifest_files(path):
			for each in [path.get_base_dir().path_join(file), path.get_base_dir().path_join(file + ".import")]:
				if FileAccess.file_exists(each):
					targets.append(each)
	for target in targets:
		var error := OS.move_to_trash(ProjectSettings.globalize_path(target))
		if error != OK:
			_drawer.set_status("Couldn't move %s to the trash (%s). Close any program that has its files open, or delete it in the FileSystem dock." \
					% [target, error_string(error)])
			break
	var editor := _editor()
	if editor:
		editor.get_resource_filesystem().scan()
	else:
		refresh()


# The folder that deleting this character removes.
func _delete_target(path: String) -> String:
	var folder := path.get_base_dir()
	var inside := folder.simplify_path().trim_suffix("/") != humans_folder.simplify_path().trim_suffix("/")
	return folder if inside and folder.begins_with(humans_folder) else humans_folder


## Every file that belongs to a manifest, relative to it: the manifest, the files it lists, the export log, and the
## .gdignore files. The .gdignore files come first so Godot never tries to import the FBX files. Empty if it isn't a
## manifest.
static func manifest_files(manifest: String) -> PackedStringArray:
	var data = JSON.parse_string(FileAccess.get_file_as_string(manifest))
	if not (data is Dictionary and data.has("format_version")):
		return PackedStringArray()
	var folder := manifest.get_base_dir()
	var named := PackedStringArray([manifest.get_file()])
	_collect_files(data, folder, named)
	for log_file in ["meshes/export_log.txt", "export_log.txt"]:
		if FileAccess.file_exists(folder.path_join(log_file)):
			named.append(log_file)
	var files := PackedStringArray()
	for file: String in named:
		var ignore :=file.get_base_dir().path_join(".gdignore")
		if file.contains("/") and not ignore in files and FileAccess.file_exists(folder.path_join(ignore)):
			files.append(ignore)
	files.append_array(named)
	return files


static func _collect_files(value: Variant, folder: String, files: PackedStringArray) -> void:
	if value is Dictionary:
		for key in value:
			_collect_files(key, folder, files)
			_collect_files(value[key], folder, files)
	elif value is Array:
		for item in value:
			_collect_files(item, folder, files)
	elif value is String:
		var path: String = value.replace("\\", "/")
		if path.is_empty() or path.is_absolute_path() or path.contains(":") or ".." in path.split("/"):
			return
		if not path in files and FileAccess.file_exists(folder.path_join(path)):
			files.append(path)


# Shows `path` once Godot has imported it (right away if it already has).
func _show_when_imported(path: String) -> void:
	_pending = path
	var editor := _editor()
	if editor:
		_drawer.set_status("Godot is importing %s. It shows up here when it's done." % path.get_file().get_basename())
		editor.get_resource_filesystem().scan()
	else:
		refresh()


## Shows a message in the middle of the view. Pass "" to hide it.
func set_message(text: String) -> void:
	_message.text = text


func save_settings() -> void:
	settings.save(SETTINGS)


## Tells the editor about a file a studio saved, so it shows up in the FileSystem dock.
func file_saved(path: String) -> void:
	var editor := _editor()
	if editor == null or not path.begins_with("res://"):
		return
	var filesystem: Object = editor.get_resource_filesystem()
	if filesystem.get_filesystem_path(path.get_base_dir()):
		filesystem.update_file(path)
	else:
		filesystem.scan() # a new folder


## Finds files with the given extensions, skipping hidden and .gdignore'd folders.
static func find_files(extensions: PackedStringArray, folder := "res://") -> PackedStringArray:
	var out := PackedStringArray()
	if not DirAccess.dir_exists_absolute(folder):
		return out
	for file in DirAccess.get_files_at(folder):
		if file.get_extension().to_lower() in extensions:
			out.append(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		var path := folder.path_join(sub)
		if not sub.begins_with(".") and not FileAccess.file_exists(path.path_join(".gdignore")):
			out.append_array(find_files(extensions, path))
	return out


# EditorInterface, or null outside the editor. Looked up by name so the script still loads in tests.
static func _editor() -> Object:
	if Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		return Engine.get_singleton(&"EditorInterface")
	return null


func _build() -> void:
	_built = true
	settings.load(SETTINGS)

	# Top bar: the studios on the left, the character on the right.
	var bar := HBoxContainer.new()
	add_child(bar)
	_tabs.resize(STUDIO_NAMES.size())
	_studios.resize(STUDIO_NAMES.size())
	var scripts := []
	for file in STUDIO_FILES:
		scripts.append(load(_here(file)) if FileAccess.file_exists(_here(file)) else null)
	if is_pro():
		scripts[MATERIALS] = null # Groom, Outfit and Skin Studio cover it (a dev checkout has both)
		scripts[ANIMATIONS] = null # Character Animations covers it
	if Array(ANIMATION_STUDIOS).all(func(i: int): return scripts[i] != null):
		_build_animation_tab(bar)
	for i in [ANIMATIONS, GROOM, OUTFIT, SKIN, MATERIALS]:
		if scripts[i]:
			var tab := _add_tab(bar, STUDIO_NAMES[i], STUDIO_ICONS[i])
			tab.pressed.connect(show_studio.bind(i))
			_tabs[i] = tab
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.add_child(spacer)
	_name = Label.new()
	_name.tooltip_text = "The character in the view. Pick another in the Characters panel on the right."
	_name.mouse_filter = MOUSE_FILTER_PASS
	bar.add_child(_name)
	var reload := Button.new()
	reload.text = "Reload"
	reload.icon = Icons.get_icon(Icons.REFRESH)
	reload.tooltip_text = "Load the character again, e.g. after changing its import settings."
	reload.focus_mode = FOCUS_NONE
	reload.pressed.connect(func(): confirm_discard(func(): load_character(character_path)))
	bar.add_child(reload)
	_lights_drawer = StudioLights.new()
	_graphics_drawer = GraphicsDrawer.new()
	_graphics_drawer.frame_rate_options = false # the editor's own settings
	_build_camera_drawer()

	# The 3D view, with the overlay on top.
	var view := Control.new()
	view.size_flags_vertical = SIZE_EXPAND_FILL
	view.clip_contents = true
	add_child(view)
	var container := SubViewportContainer.new()
	container.stretch = true
	container.mouse_filter = MOUSE_FILTER_IGNORE
	container.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	view.add_child(container)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.audio_listener_enable_3d = false
	# SubViewports ignore the project's quality settings, so copy them over.
	_viewport.msaa_3d = ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 0)
	_viewport.screen_space_aa = ProjectSettings.get_setting("rendering/anti_aliasing/quality/screen_space_aa", 0)
	_viewport.use_taa = ProjectSettings.get_setting("rendering/anti_aliasing/quality/use_taa", false)
	_viewport.positional_shadow_atlas_size = ProjectSettings.get_setting(
			"rendering/lights_and_shadows/positional_shadow/atlas_size", 4096)
	container.add_child(_viewport)
	world = Node3D.new()
	world.name = "World"
	_viewport.add_child(world)
	camera = OrbitCamera.new()
	world.add_child(camera)
	camera.current = true
	_ruler = HeightRuler.new()
	_ruler.camera = camera
	world.add_child(_ruler)
	_view_modes = ViewModes.new()
	world.add_child(_view_modes)
	_setup_camera()
	_graphics_drawer.setup(_viewport, settings, save_settings)
	_graphics_drawer.lod_changed.connect(_apply_lod)
	_lights_drawer.stage_changed.connect(_graphics_drawer.set_stage)
	_lights_drawer.setup(world, camera, settings, save_settings)
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	overlay.focus_mode = FOCUS_ALL
	overlay.gui_input.connect(_on_overlay_input)
	overlay.mouse_exited.connect(func(): _bone_label.visible = false)
	overlay.set_drag_forwarding(Callable(), _can_drop, _drop)
	view.add_child(overlay)
	_bone_label = Label.new()
	_bone_label.mouse_filter = MOUSE_FILTER_IGNORE
	_bone_label.visible = false
	_bone_label.add_theme_color_override("font_color", ViewModes.JOINT_COLOR)
	_bone_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_bone_label.add_theme_constant_override("outline_size", 5)
	overlay.add_child(_bone_label)

	# The preview timeline first: the studios look for it in setup().
	if FileAccess.file_exists(_here(PREVIEW_TIMELINE_FILE)):
		preview = load(_here(PREVIEW_TIMELINE_FILE)).new()
		preview.visible = false
		preview.slide = 0.0
		overlay.add_child(preview)
	for i in scripts.size():
		if scripts[i]:
			var studio: Node = scripts[i].new()
			add_child(studio)
			studio.setup(self)
			_studios[i] = studio
	if preview:
		preview.setup(self)
		preview.stopped.connect(func():
			if _studio >= 0 and _studios[_studio].has_method(&"restore_pose"):
				_studios[_studio].restore_pose())
	_timeline_button = Button.new()
	_timeline_button.custom_minimum_size = Vector2(SlideDrawer.TOGGLE, SlideDrawer.TOGGLE)
	_timeline_button.icon = Icons.get_icon(Icons.TIMELINE, 20)
	_timeline_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _timeline_button.icon == null:
		_timeline_button.text = "Timeline"
	_timeline_button.focus_mode = FOCUS_NONE
	_timeline_button.tooltip_text = "Show / hide the timeline"
	_timeline_button.visible = false
	_timeline_button.pressed.connect(toggle_timeline)
	overlay.add_child(_timeline_button)
	_message = Label.new()
	_message.set_anchors_and_offsets_preset(PRESET_CENTER)
	_message.grow_horizontal = GROW_DIRECTION_BOTH
	_message.grow_vertical = GROW_DIRECTION_BOTH
	_message.custom_minimum_size.x = 520
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.add_theme_font_size_override("font_size", 18)
	overlay.add_child(_message)

	# The Characters drawer, its previews and the import dialogs.
	_drawer = CharacterDrawer.new()
	_drawer.character_selected.connect(func(path: String): confirm_discard(load_character.bind(path)))
	_drawer.report_requested.connect(show_report)
	_drawer.delete_requested.connect(func(path: String):
		_delete_path = path
		_delete_dialog.dialog_text = ("Delete %s?\n%s is moved to the system trash, with its FBX files, textures and " \
				+ "baked Studio changes.\nThe export in Unreal's Saved folder isn't touched.") \
				% [path.get_file().get_basename(), _delete_target(path)]
		_delete_dialog.popup_centered())
	_drawer.reimport_requested.connect(func(path: String):
		# Reimporting the loaded character reloads it, so unbaked studio changes would be lost.
		if path == character_path:
			confirm_discard(reimport_character)
		else:
			reimport(path))
	_drawer.import_requested.connect(func():
		_import_dialog.current_dir = settings.get_value("screen", "import_folder", "")
		_import_dialog.popup_centered_ratio(0.6))
	_add_drawer(_drawer)
	_add_drawer(_lights_drawer)
	_add_drawer(_graphics_drawer)
	_add_drawer(_camera_drawer)
	_previews = PreviewRenderer.new()
	_previews.rendered.connect(_drawer.set_preview)
	add_child(_previews)
	_import_dialog = FileDialog.new()
	_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_import_dialog.filters = PackedStringArray(["*.gdna, *.fbx ; GoDNA character or Character Creator FBX",
			"*.gdna ; GoDNA character", "*.fbx ; Character Creator FBX"])
	_import_dialog.title = "Import a character: the .gdna in its export folder, or a Character Creator FBX"
	_import_dialog.file_selected.connect(func(path: String):
		settings.set_value("screen", "import_folder", path.get_base_dir())
		save_settings()
		confirm_discard(import_character.bind(path)))
	add_child(_import_dialog)
	_replace_dialog = ConfirmationDialog.new()
	_replace_dialog.title = "Replace character?"
	_replace_dialog.ok_button_text = "Replace"
	_replace_dialog.confirmed.connect(func(): import_character(_replace_source, true))
	add_child(_replace_dialog)
	_discard_dialog = ConfirmationDialog.new()
	_discard_dialog.title = "Unbaked changes"
	_discard_dialog.ok_button_text = "Continue without saving"
	_discard_dialog.confirmed.connect(func(): _discard_action.call())
	_discard_dialog.canceled.connect(func(): _drawer.set_current(character_path))
	add_child(_discard_dialog)
	_delete_dialog = ConfirmationDialog.new()
	_delete_dialog.title = "Delete character?"
	_delete_dialog.ok_button_text = "Delete"
	_delete_dialog.confirmed.connect(func(): delete_character(_delete_path))
	add_child(_delete_dialog)

	var editor := _editor()
	if editor:
		var filesystem: Object = editor.get_resource_filesystem()
		filesystem.filesystem_changed.connect(_on_filesystem_changed)
		filesystem.resources_reimported.connect(_on_reimported)
	refresh()
	var wanted: String = settings.get_value("screen", "character", "")
	load_character(wanted if wanted in _paths else (_paths[0] if not _paths.is_empty() else ""))
	var first := _studios.find_custom(func(studio: Node): return studio != null)
	if first >= 0:
		var wanted_studio: int = settings.get_value("screen", "studio", first)
		show_studio(wanted_studio if has_studio(wanted_studio) else first)


# The Animation Studio tab: a dropdown of Face, Body, the Combiner and Character Animations.
func _build_animation_tab(bar: HBoxContainer) -> void:
	_animation_tab = _add_tab(bar, "Animation Studio", Icons.ANIMATION_STUDIO)
	_animation_tab.tooltip_text = "Face and Body animation, and the Animation Combiner that bakes a body clip and a " \
			+ "face take into one animation, and Character Animations: the animations packed into the character."
	# Dropdown arrow so the tab looks like a menu.
	var arrow := TextureRect.new()
	arrow.texture = get_theme_icon(&"arrow", &"OptionButton")
	var room := (arrow.texture.get_width() if arrow.texture else 12) + 6
	arrow.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	arrow.mouse_filter = MOUSE_FILTER_IGNORE
	arrow.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	arrow.offset_left = -room
	arrow.offset_right = -4
	_animation_tab.add_child(arrow)
	for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
		var style := _animation_tab.get_theme_stylebox(state, &"Button").duplicate() as StyleBox
		if style:
			style.content_margin_right = style.get_margin(SIDE_RIGHT) + room
			_animation_tab.add_theme_stylebox_override(state, style)
	_animation_menu = PopupMenu.new()
	for i in ANIMATION_STUDIOS:
		_animation_menu.add_icon_radio_check_item(Icons.get_icon(STUDIO_ICONS[i]), STUDIO_NAMES[i], i)
	_animation_menu.id_pressed.connect(show_studio)
	_animation_menu.popup_hide.connect(_sync_tabs)
	_animation_tab.add_child(_animation_menu)
	_animation_tab.pressed.connect(func():
		_sync_tabs()
		_animation_menu.reset_size()
		var at := _animation_tab.get_screen_transform() * Vector2(0.0, _animation_tab.size.y)
		_animation_menu.popup(Rect2i(Vector2i(at), Vector2i(roundi(_animation_tab.size.x), 0))))
	for i in ANIMATION_STUDIOS:
		_tabs[i] = _animation_tab


func _add_tab(bar: HBoxContainer, text: String, icon: String) -> Button:
	var tab := Button.new()
	tab.text = text
	tab.icon = Icons.get_icon(icon)
	tab.toggle_mode = true
	tab.flat = true
	tab.focus_mode = FOCUS_NONE
	bar.add_child(tab)
	return tab


# Not a ButtonGroup, because the Animation Studio tab just opens a menu when pressed.
func _sync_tabs() -> void:
	for tab in _tabs:
		if tab:
			tab.set_pressed_no_signal(false)
	if _studio >= 0:
		_tabs[_studio].set_pressed_no_signal(true)


# --- Timeline button ---

## Slides the active studio's timeline down or back up. Each studio remembers its own state.
func toggle_timeline() -> void:
	var up := not _timeline_up()
	settings.set_value("screen", _timeline_setting(), up)
	save_settings()
	if _timeline_tween:
		_timeline_tween.kill()
	var target := 1.0 if up else 0.0
	_timeline_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_timeline_tween.tween_property(self, ^"_timeline_slide", target,
			TIMELINE_SLIDE_TIME * absf(target - _timeline_slide))


func _timeline_up() -> bool:
	return settings.get_value("screen", _timeline_setting(), not _studio in PREVIEW_STUDIOS)


func _timeline_setting() -> String:
	return "timeline_preview" if _studio in PREVIEW_STUDIOS else "timeline_%d" % _studio


# Animates the timeline slide and keeps the button sitting on top of it.
func _process(_delta: float) -> void:
	if not _built:
		return
	_wrap_hovered_tooltip()
	var timelines: Array = _studios[_studio].get_timelines() \
			if _studio >= 0 and _studios[_studio].has_method(&"get_timelines") else []
	if preview:
		preview.visible = preview in timelines
	_timeline_button.visible = not timelines.is_empty()
	var shown: Control
	for timeline in timelines:
		if timeline.slide != _timeline_slide:
			timeline.slide = _timeline_slide
		if timeline.visible:
			shown = timeline
	if shown:
		var drawer := 0.0
		for d in _drawers:
			drawer = maxf(drawer, d.slide * d.width())
		_timeline_button.position = Vector2(overlay.size.x - drawer - SlideDrawer.TOGGLE - 8.0,
				overlay.size.y - shown.size.y * _timeline_slide - SlideDrawer.TOGGLE - 8.0)
	# Center the view in what the timeline leaves free, so it doesn't cover the character's legs.
	var covered := shown.size.y * _timeline_slide / overlay.size.y if shown and overlay.size.y > 0.0 else 0.0
	camera.v_offset = -0.5 * covered * camera.size


# Godot shows a tooltip on one line however long it is. Before it shows, wrap the hovered control's tooltip
# (they're often set again as things change, so it's done here rather than once when the UI is built).
func _wrap_hovered_tooltip() -> void:
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered == null or hovered.tooltip_text.is_empty() or not is_ancestor_of(hovered):
		return
	var wrapped := wrap_tooltip(hovered.tooltip_text)
	if wrapped != hovered.tooltip_text:
		hovered.tooltip_text = wrapped


## Breaks text into lines of at most TOOLTIP_WIDTH characters at spaces, keeping its own line breaks.
static func wrap_tooltip(text: String) -> String:
	var lines := PackedStringArray()
	for paragraph in text.split("
"):
		var line := ""
		for word in paragraph.split(" ", false):
			if line and line.length() + 1 + word.length() > TOOLTIP_WIDTH:
				lines.append(line)
				line = word
			else:
				line = word if line.is_empty() else line + " " + word
		lines.append(line)
	return "
".join(lines)


# The slide-out drawers on the right edge.
func _add_drawer(drawer: SlideDrawer) -> void:
	_drawers.append(drawer)
	overlay.add_child(drawer)
	drawer.toggle_requested.connect(func(): open_drawer(null if drawer.is_open() else drawer))
	drawer.slid.connect(_place_drawer_toggles)
	_place_drawer_toggles()


## Opens a drawer and closes the others. Pass null to close them all.
func open_drawer(drawer: SlideDrawer) -> void:
	for other in _drawers:
		if other != drawer and (other.is_open() or other.slide > 0.0):
			other.set_open(false, open_drawer.bind(drawer))
			return
	if drawer:
		drawer.set_open(true)


# The drawers' buttons stay in one column, next to whichever drawer is out.
func _place_drawer_toggles() -> void:
	var offset := 0.0
	for drawer in _drawers:
		offset = maxf(offset, drawer.slide * drawer.width())
	for i in _drawers.size():
		_drawers[i].place_toggle(offset, i)


# Camera drawer: projection, field of view, focus, follow settings and the height ruler, with the camera keys
# listed at the bottom.
func _build_camera_drawer() -> void:
	_camera_drawer = SlideDrawer.new("Camera", Icons.get_icon(Icons.CAMERA, 22), "Camera", "Show / hide the camera")
	var box := _camera_drawer.column
	var projection := HBoxContainer.new()
	box.add_child(projection)
	var group := ButtonGroup.new()
	_perspective = _camera_button(projection, "Perspective", Icons.PERSPECTIVE,
			"Like a real camera: closer things look bigger.", func(): set_camera_perspective(true))
	_orthographic = _camera_button(projection, "Orthographic", Icons.ORTHOGRAPHIC,
			"No perspective: sizes and proportions read true from any distance.", func(): set_camera_perspective(false))
	for button in [_perspective, _orthographic]:
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = SIZE_EXPAND_FILL
	_fov_box = VBoxContainer.new()
	box.add_child(_fov_box)
	_fov = SlideDrawer.add_slider(_fov_box, "Field of View", Icons.FIELD_OF_VIEW, 10.0, 90.0, 1.0, "%.0f°", 30.0,
			"How wide the perspective camera sees (degrees, top to bottom). The zoom keeps the character's size.",
			set_camera_fov)
	box.add_child(HSeparator.new())

	SlideDrawer.icon_row(box, Icons.FOCUS, "Focus (C)")
	_focus_list = OptionButton.new()
	_focus_list.focus_mode = FOCUS_NONE
	_focus_list.fit_to_longest_item = false
	_focus_list.tooltip_text = "What the camera looks at; the choices come from the studio that's open. C picks the " \
			+ "next one."
	_focus_list.item_selected.connect(func(index: int):
		if _studio >= 0 and _studios[_studio].has_method(&"set_view"):
			_studios[_studio].set_view(index))
	box.add_child(_focus_list)
	_follow = _camera_check(box, "Follow the focus", Icons.FOLLOW,
			"Moves the camera with what it looks at while it animates. Off, it stays where the focus was framed.",
			set_camera_follow)
	_follow_vertical = _camera_check(box, "Follow up and down", Icons.FOLLOW_VERTICAL,
			"Off, the camera only follows sideways, so a walk or a jump doesn't bob the view.",
			set_camera_follow_vertical)
	_follow_lag = SlideDrawer.add_slider(box, "Follow Smoothing", Icons.FOLLOW_LAG, 0.0, 1.0, 0.01, "%.2f s", 0.0,
			"How far behind the camera trails what it follows (seconds); 0 sticks to it.", set_camera_follow_lag)
	box.add_child(HSeparator.new())

	var tools := HBoxContainer.new()
	box.add_child(tools)
	_camera_button(tools, "Reset View (F)", Icons.RESET, "Back to the focus' framing: clears your orbit, zoom and pan.",
			func(): camera.reset_view())
	_ruler_button = _camera_button(tools, "Ruler", Icons.RULER,
			"Shows a ruler next to the character with its height in the game (rest pose, without hair).",
			func(): set_camera_ruler(_ruler_button.button_pressed))
	_ruler_button.toggle_mode = true
	box.add_child(HSeparator.new())

	SlideDrawer.icon_row(box, Icons.DRAW_MODE, "Display")
	_draw_mode = OptionButton.new()
	for mode in DRAW_MODES:
		_draw_mode.add_item(mode[0])
	_draw_mode.focus_mode = FOCUS_NONE
	_draw_mode.tooltip_text = "How the view draws the scene. Only for looking: nothing here changes the character."
	_draw_mode.item_selected.connect(set_draw_mode)
	box.add_child(_draw_mode)
	_weight_bone = OptionButton.new()
	_weight_bone.focus_mode = FOCUS_NONE
	_weight_bone.fit_to_longest_item = false
	_weight_bone.tooltip_text = "The bone whose skin weights Bone Weights shows, from blue (none) to red (all). " \
			+ "Or click a joint in the view."
	_weight_bone.item_selected.connect(set_weight_bone)
	_weight_bone.visible = false
	box.add_child(_weight_bone)
	_skeleton_check = _camera_check(box, "Skeleton", Icons.SKELETON,
			"Draws the bones on top of the character, following the animation. Point at a joint for its name.",
			set_show_skeleton)
	_clay_check = _camera_check(box, "Clay", Icons.CLAY,
			"Plain grey materials, to judge shape and deformation. Hair and other see-through surfaces keep their "
			+ "look. Only the view changes: studio edits are kept and show again when it's off.", set_clay)
	SlideDrawer.icon_row(box, Icons.REST_POSE, "Pose")
	_pose_list = OptionButton.new()
	for item in POSES:
		_pose_list.add_item(item[0])
	_pose_list.focus_mode = FOCUS_NONE
	_pose_list.tooltip_text = "Animation: as it plays.\nRest Pose: the pose animations are retargeted through.\n" \
			+ "Export Pose: the mesh exactly as it was exported.\nWhile one is held, the other is drawn in blue: " \
			+ "arms, legs, hands and feet that turn between them are listed below. Only the view changes."
	_pose_list.item_selected.connect(func(index: int): set_pose(POSES[index][1]))
	box.add_child(_pose_list)
	_pose_note = Label.new()
	_pose_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pose_note.add_theme_color_override("font_color", Color("#ffbf40"))
	_pose_note.visible = false
	box.add_child(_pose_note)
	SlideDrawer.add_help(box, "Click the view, then:\n" + OrbitCamera.HELP.replace("    ", "\n") + "\nC: next focus\n" \
			+ "Click a number to type any value.\nRight-click any field to reset it.")


func _camera_button(row: Control, text: String, icon_name: String, tip: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.icon = Icons.get_icon(icon_name)
	button.tooltip_text = tip
	button.focus_mode = FOCUS_NONE
	button.pressed.connect(action)
	row.add_child(button)
	return button


func _camera_check(box: Control, text: String, icon_name: String, tip: String, setter: Callable) -> CheckBox:
	var check := CheckBox.new()
	check.text = text
	check.icon = Icons.get_icon(icon_name)
	check.tooltip_text = tip
	check.focus_mode = FOCUS_NONE
	check.toggled.connect(setter)
	box.add_child(check)
	return check


# Applies the saved camera settings.
func _setup_camera() -> void:
	_fov.set_value_no_signal(settings.get_value("screen", "camera_fov", 30.0))
	_fov.value_changed.emit(_fov.value)
	set_camera_perspective(settings.get_value("screen", "camera_perspective", false))
	set_camera_follow(settings.get_value("screen", "camera_follow", true))
	set_camera_follow_vertical(settings.get_value("screen", "camera_follow_vertical", true))
	_follow_lag.set_value_no_signal(settings.get_value("screen", "camera_follow_lag", 0.0))
	_follow_lag.value_changed.emit(_follow_lag.value)
	set_camera_ruler(settings.get_value("screen", "camera_ruler", false))
	set_draw_mode(settings.get_value("screen", "draw_mode", 0))
	set_show_skeleton(settings.get_value("screen", "show_skeleton", false))
	set_clay(settings.get_value("screen", "clay", false))
	set_pose(settings.get_value("screen", "pose", ViewModes.ANIMATION))


## Switches between perspective and orthographic, keeping the zoom.
func set_camera_perspective(on: bool) -> void:
	camera.use_perspective(on, _fov.value)
	(_perspective if on else _orthographic).set_pressed_no_signal(true)
	_fov_box.visible = on
	settings.set_value("screen", "camera_perspective", on)
	save_settings()


## The perspective camera's vertical field of view in degrees.
func set_camera_fov(degrees: float) -> void:
	degrees = clampf(degrees, 1.0, 170.0)
	_fov.set_value_no_signal(degrees)
	if camera.is_perspective():
		camera.use_perspective(true, degrees)
	settings.set_value("screen", "camera_fov", degrees)
	save_settings()


## Whether the camera moves with the focus while it animates.
func set_camera_follow(on: bool) -> void:
	camera.follow = on
	_follow.set_pressed_no_signal(on)
	_follow_vertical.disabled = not on
	_follow_lag.editable = on
	settings.set_value("screen", "camera_follow", on)
	save_settings()


## Whether following also moves the camera up and down.
func set_camera_follow_vertical(on: bool) -> void:
	camera.follow_vertical = on
	_follow_vertical.set_pressed_no_signal(on)
	settings.set_value("screen", "camera_follow_vertical", on)
	save_settings()


## Seconds the camera trails what it follows.
func set_camera_follow_lag(seconds: float) -> void:
	seconds = maxf(seconds, 0.0)
	camera.follow_lag = seconds
	_follow_lag.set_value_no_signal(seconds)
	settings.set_value("screen", "camera_follow_lag", seconds)
	save_settings()


## Shows or hides the height ruler next to the character.
func set_camera_ruler(on: bool) -> void:
	_ruler.visible = on
	_ruler_button.set_pressed_no_signal(on)
	settings.set_value("screen", "camera_ruler", on)
	save_settings()


## Draws the view as DRAW_MODES[index]: lit, unshaded, wireframe, lighting only, normals, a UV checker or one bone's
## skin weights. View only, never saved to the character.
func set_draw_mode(index: int) -> void:
	index = clampi(index, 0, DRAW_MODES.size() - 1)
	_viewport.debug_draw = DRAW_MODES[index][1]
	_view_modes.look = DRAW_MODES[index][2]
	_weight_bone.visible = _view_modes.look == ViewModes.WEIGHTS
	_draw_mode.select(index)
	settings.set_value("screen", "draw_mode", index)
	save_settings()


## Shows the skin weights of bone `index` (in the character's skeleton) in Bone Weights.
func set_weight_bone(index: int) -> void:
	_view_modes.weight_bone = index
	_weight_bone.select(index)
	var skeleton := _view_modes.get_skeleton()
	if skeleton and index >= 0 and index < skeleton.get_bone_count():
		settings.set_value("screen", "weight_bone", skeleton.get_bone_name(index))
		save_settings()


# Lists the loaded character's bones for Bone Weights, keeping the bone picked last.
func _fill_weight_bones() -> void:
	_weight_bone.clear()
	var skeleton := _view_modes.get_skeleton()
	if skeleton == null:
		_view_modes.weight_bone = -1
		return
	for bone in skeleton.get_bone_count():
		_weight_bone.add_item(skeleton.get_bone_name(bone))
	var bone := skeleton.find_bone(settings.get_value("screen", "weight_bone", "Head"))
	set_weight_bone(bone if bone >= 0 else 0)


# The bone whose joint is under `point` (overlay pixels), or -1. Only while the joints show: with the skeleton
# overlay, or in Bone Weights.
func _bone_under(point: Vector2) -> int:
	if not (_view_modes.show_skeleton or _view_modes.look == ViewModes.WEIGHTS) or overlay.size.x <= 0.0:
		return -1
	var scale := Vector2(_viewport.size) / overlay.size
	return _view_modes.bone_at(camera, point * scale, JOINT_PICK_RADIUS * scale.x)


# Names the joint under the mouse next to it.
func _hover_joint(point: Vector2) -> void:
	var bone := _bone_under(point)
	_bone_label.visible = bone >= 0
	if bone >= 0:
		_bone_label.text = _view_modes.get_skeleton().get_bone_name(bone)
		_bone_label.position = point + Vector2(14, 8)


## Opens the import report of the character at `path`, loading it first if it isn't loaded.
func show_report(path: String) -> void:
	if path.is_empty():
		return
	if path != character_path:
		confirm_discard(func():
			load_character(path)
			show_report(path))
		return
	if _report_dialog == null:
		_report_dialog = AcceptDialog.new()
		_report_dialog.title = "Import Report"
		_report_dialog.min_size = Vector2i(640, 480)
		_report_text = RichTextLabel.new()
		_report_text.bbcode_enabled = true
		_report_text.selection_enabled = true
		_report_text.context_menu_enabled = true
		_report_dialog.add_child(_report_text)
		_map_bones = _report_dialog.add_button("Map Bones...", true, "map_bones")
		_map_bones.tooltip_text = "Pick which of the character's bones plays each humanoid bone, for skeletons " \
				+ "GoDNA doesn't recognise by name. Saved in the .gdna."
		_report_dialog.custom_action.connect(func(action: StringName):
			if action == &"map_bones":
				show_bone_mapper(character_path))
		add_child(_report_dialog)
	_report_dialog.title = "Import Report: %s" % path.get_file().get_basename()
	_report_text.text = ImportReport.text(character, _drawer.shader_hint(path))
	_map_bones.visible = ImportReport.can_map_bones(character)
	_report_dialog.popup_centered(Vector2i(720, 560))


## Opens Map Bones for the loaded character at `path` (from its import report).
func show_bone_mapper(path: String) -> void:
	if character == null or path != character_path:
		return
	if _bone_mapper == null:
		_bone_mapper = BoneMapper.new()
		_bone_mapper.saved.connect(func(saved_path: String):
			if _report_dialog:
				_report_dialog.hide()
			reimport(saved_path))
		add_child(_bone_mapper)
	if _report_dialog:
		_report_dialog.hide()
	_bone_mapper.open(path, character.get_meta(ImportReport.REPORT_META, {}))


## Shows or hides the skeleton overlay.
func set_show_skeleton(on: bool) -> void:
	_view_modes.show_skeleton = on
	_skeleton_check.set_pressed_no_signal(on)
	settings.set_value("screen", "show_skeleton", on)
	save_settings()


## Turns the clay look on or off.
func set_clay(on: bool) -> void:
	_view_modes.clay = on
	_clay_check.set_pressed_no_signal(on)
	settings.set_value("screen", "clay", on)
	save_settings()


## Holds the character in a pose (ViewModes.REST or EXPORT), or lets it animate again (ANIMATION).
func set_pose(value: String) -> void:
	_view_modes.pose = value
	for index in POSES.size():
		if POSES[index][1] == value:
			_pose_list.select(index)
	settings.set_value("screen", "pose", value)
	save_settings()
	_update_pose_note()


func _update_pose_note() -> void:
	if _pose_note == null:
		return
	_pose_note.visible = _view_modes.pose != ViewModes.ANIMATION and _view_modes.get_skeleton() != null
	if not _pose_note.visible:
		return
	var differences := _view_modes.pose_differences()
	_pose_note.text = "The rest pose matches the export pose." if differences.is_empty() else \
			("Turned between the export and rest poses: %s. Animations play from the rest pose; if those limbs "
			+ "look twisted, check Map Bones in the Import Report.") % ", ".join(differences)


## Updates the Focus list in the Camera drawer. Studios call this when their view changes.
func sync_camera_focus() -> void:
	if _focus_list == null:
		return
	_focus_list.clear()
	var studio: Node = _studios[_studio] if _studio >= 0 else null
	var views: PackedStringArray = studio.get_views() if studio and studio.has_method(&"get_views") else []
	for view in views:
		_focus_list.add_item(view)
	_focus_list.disabled = views.size() < 2
	if not views.is_empty():
		_focus_list.select(clampi(studio.get_view(), 0, views.size() - 1))


func _on_filesystem_changed() -> void:
	if _shown:
		refresh()
	else:
		_stale = true


func _on_reimported(paths: PackedStringArray) -> void:
	var ours := false
	for path in paths:
		if path in _paths or path == _pending:
			_previews.forget(path)
			ours = true
	if ours:
		refresh()
	if character_path in paths:
		load_character(character_path)


func _on_overlay_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		overlay.grab_focus() # so keys come here
	if event is InputEventMouseMotion:
		_hover_joint(event.position if event.button_mask == 0 else Vector2(-1e6, -1e6))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and _view_modes.look == ViewModes.WEIGHTS:
		var bone := _bone_under(event.position)
		if bone >= 0:
			set_weight_bone(bone) # the camera still gets the click; it only orbits on a drag
	var used := false
	if event is InputEventKey:
		# Undo and redo in the material studios; other Ctrl / Cmd / Alt shortcuts are left to the editor.
		if event.pressed and _studio >= 0 and _studios[_studio].has_method(&"shortcut") \
				and _studios[_studio].shortcut(event):
			overlay.accept_event()
			return
		if event.is_command_or_control_pressed() or event.alt_pressed:
			return
		used = event.pressed and _studio >= 0 and _studios[_studio].key(event)
	if not used and camera:
		used = camera.handle_input(event)
	if used:
		overlay.accept_event()


# Drag and drop from the FileSystem dock: a .gdna loads the character, clips and takes go to their studio.
func _can_drop(_at: Vector2, data: Variant) -> bool:
	return not _dropped_file(data).is_empty()


func _drop(_at: Vector2, data: Variant) -> void:
	var path := _dropped_file(data)
	if path.get_extension().to_lower() == "gdna":
		confirm_discard(load_character.bind(path) if path in _paths else import_character.bind(path))
		return
	# Try the active studio first, so a clip dropped on the Combiner stays there.
	var order := range(_studios.size())
	if _studio >= 0:
		order.erase(_studio)
		order.push_front(_studio)
	for i in order:
		if _studios[i] and _studios[i].can_open(path):
			show_studio(i)
			_studios[i].open(path)
			return


func _dropped_file(data: Variant) -> String:
	if not (data is Dictionary and data.get("type") == "files"):
		return ""
	for path: String in data.get("files", []):
		if path.get_extension().to_lower() == "gdna" or _present().any(func(s: Node): return s.can_open(path)):
			return path
	return ""
