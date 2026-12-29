# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends SubViewport
## Renders the head-and-shoulders previews for the Characters drawer, off screen and one at a time. They're cached as
## PNGs under .godot/editor and redone when the character is reimported.

signal rendered(path: String, texture: Texture2D)

const SIZE := 208
## Distance from the camera to the face, in meters.
const DISTANCE := 0.95

var _queue := PackedStringArray()
var _busy := false
var _failed := {} # not retried until forget()
var _world: Node3D
var _camera: Camera3D


func _init() -> void:
	size = Vector2i(SIZE, SIZE)
	own_world_3d = true
	msaa_3d = Viewport.MSAA_4X
	audio_listener_enable_3d = false
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_world = Node3D.new()
	add_child(_world)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.15, 0.16, 0.18)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.6, 0.62, 0.66)
	environment.ambient_light_energy = 0.5
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	_world.add_child(world_environment)
	# Characters face +Z; a light shines along its own -Z.
	for light in [[Vector3(-25, 30, 0), 1.6], [Vector3(-10, -45, 0), 0.5], [Vector3(-20, 160, 0), 1.0]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = light[0]
		sun.light_energy = light[1]
		_world.add_child(sun)
	_camera = Camera3D.new()
	_camera.fov = 20
	_world.add_child(_camera)
	_camera.current = true


## Requests a preview. `rendered` fires when it's ready, straight away if cached. Does nothing headless or before the
## character has been imported.
func request(path: String) -> void:
	var imported := _imported_time(path)
	if imported == 0 or DisplayServer.get_name() == "headless" or path in _queue or path in _failed:
		return
	var png := _png(path)
	if FileAccess.file_exists(png) and FileAccess.get_modified_time(png) >= imported:
		var image := Image.load_from_file(png)
		if image:
			rendered.emit(path, ImageTexture.create_from_image(image))
			return
	_queue.append(path)
	if not _busy:
		_next()


## Allows a failed preview to be retried.
func forget(path: String) -> void:
	_failed.erase(path)


func _next() -> void:
	if _queue.is_empty() or not is_inside_tree():
		_busy = false
		return
	_busy = true
	var path := _queue[0]
	_queue.remove_at(0)
	# Load on a thread so big characters don't stall the editor.
	var texture: Texture2D = null
	if ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
			if not is_inside_tree():
				_busy = false
				return
		var scene := ResourceLoader.load_threaded_get(path) as PackedScene
		if scene:
			texture = await _render(scene, _png(path))
	if texture:
		rendered.emit(path, texture)
	else:
		_failed[path] = true
	_next()


func _render(scene: PackedScene, png: String) -> Texture2D:
	var character := scene.instantiate()
	if not character is GoDNAHuman:
		character.free()
		return null
	_world.add_child(character)
	var skeleton: Skeleton3D = character.get_skeleton()
	var frame := _face_frame(character, skeleton) if skeleton else []
	if frame.is_empty():
		character.queue_free()
		return null
	var eyes: Vector3 = frame[0]
	var left: Vector3 = frame[1]
	var target := skeleton.global_transform * (eyes + Vector3.DOWN * 0.05)
	var forward := skeleton.global_transform.basis * left.cross(Vector3.UP).normalized()
	_camera.look_at_from_position(target + forward * DISTANCE, target)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 4: # give modifiers and materials a few frames to settle
		await get_tree().process_frame
	var image := get_texture().get_image() if is_inside_tree() else null
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	character.queue_free()
	if image == null or image.is_empty():
		return null
	DirAccess.make_dir_recursive_absolute(png.get_base_dir())
	image.save_png(png)
	return ImageTexture.create_from_image(image)


# [eye height point, character's left] in skeleton space, or [] if there's no head to frame. Uses the eye bones when
# there are any; characters without them (Mixamo, most game characters) get a point 40 % of the way from the Head bone
# to the top of the meshes, which lands near the eyes.
static func _face_frame(character: Node, skeleton: Skeleton3D) -> Array:
	var l := skeleton.find_bone("LeftEye")
	var r := skeleton.find_bone("RightEye")
	if l >= 0 and r >= 0:
		var a := skeleton.get_bone_global_rest(l).origin
		var b := skeleton.get_bone_global_rest(r).origin
		return [(a + b) * 0.5, (a - b).normalized()]
	var head := skeleton.find_bone("Head")
	var la := skeleton.find_bone("LeftUpperArm")
	var ra := skeleton.find_bone("RightUpperArm")
	if head < 0:
		return []
	var left := Vector3.RIGHT
	if la >= 0 and ra >= 0:
		var side := (skeleton.get_bone_global_rest(la).origin - skeleton.get_bone_global_rest(ra).origin) * Vector3(1, 0, 1)
		if side.length() > 1e-4:
			left = side.normalized()
	var origin := skeleton.get_bone_global_rest(head).origin
	var top := origin.y + 0.2
	var to_skeleton := skeleton.global_transform.affine_inverse()
	for node in character.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node
		if mesh.mesh and mesh.visible:
			var box := to_skeleton * mesh.global_transform * mesh.get_aabb()
			# Only meshes around the head count (a raised weapon or a tall prop shouldn't move the framing).
			if box.end.y > origin.y and box.end.y < origin.y + 0.5:
				top = maxf(top, box.end.y)
	return [Vector3(origin.x, lerpf(origin.y, top, 0.4), origin.z), left]


static func _png(path: String) -> String:
	var folder := "user://godna_previews"
	if Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		folder = Engine.get_singleton(&"EditorInterface").get_editor_paths().get_project_settings_dir() \
				.path_join("godna_previews")
	return folder.path_join(path.md5_text() + ".png")


# When the imported scene was last modified, or 0 if not imported yet.
static func _imported_time(path: String) -> int:
	var config := ConfigFile.new()
	if config.load(path + ".import") != OK:
		return 0
	var imported: String = config.get_value("remap", "path", "")
	return FileAccess.get_modified_time(imported) if imported and FileAccess.file_exists(imported) else 0
