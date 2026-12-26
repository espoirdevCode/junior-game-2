extends Node

const COMMON := "res://assets/characters/animations/common/"
const SPECIFIC := "res://assets/characters/animations/specific/"

var animation_player: AnimationPlayer
var skeleton: Skeleton3D
var animation_names: Dictionary = {}


func setup(character_model: Node3D) -> void:
	skeleton = _find_skeleton(character_model)
	if skeleton == null:
		push_error("Animations Junior : aucun Skeleton3D trouvé dans CorpsJunior.")
		return

	var character := get_parent() as Node3D
	if character == null:
		push_error("Animations Junior : contrôleur sans personnage parent.")
		return

	animation_player = AnimationPlayer.new()
	animation_player.name = "AnimationPlayer"
	character.add_child(animation_player)
	animation_player.root_node = NodePath("..")

	var skeleton_path := character.get_path_to(skeleton)
	_load_preferred("idle", SPECIFIC + "junior_ado_Idle.fbx", COMMON + "general_Idle.fbx", skeleton_path)
	_load_preferred("walk", SPECIFIC + "junior_ado_Walking.fbx", COMMON + "general_Walking.fbx", skeleton_path)
	_load_preferred("run", SPECIFIC + "junior_ado_Running.fbx", COMMON + "general_Running.fbx", skeleton_path)
	_load_preferred("jump", SPECIFIC + "junior_ado_Running_Jump.fbx", COMMON + "general_Running_Jump.fbx", skeleton_path)
	_load_common("talk", "general_Talking.fbx", skeleton_path)
	_load_common("fight", "general_Fight.fbx", skeleton_path)
	_load_common("death", "general_Death.fbx", skeleton_path)
	_load_common("sit", "general_Stand_To_Sit.fbx", skeleton_path)
	_load_common("stand", "general_Sit_To_Stand.fbx", skeleton_path)

	if animation_player.has_animation("idle"):
		animation_player.play("idle")


func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for child in root.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _load_preferred(alias: String, specific_path: String, common_path: String, skeleton_path: NodePath) -> void:
	if not _load_animation(alias, specific_path, skeleton_path):
		_load_animation(alias, common_path, skeleton_path)


func _load_common(alias: String, filename: String, skeleton_path: NodePath) -> void:
	_load_animation(alias, COMMON + filename, skeleton_path)


func _load_animation(alias: String, source_path: String, skeleton_path: NodePath) -> bool:
	if not ResourceLoader.exists(source_path):
		push_warning("Animation absente, ignorée : " + source_path)
		return false

	var packed := load(source_path) as PackedScene
	if packed == null:
		push_warning("Ressource d'animation non PackedScene : " + source_path)
		return false

	var source_root := packed.instantiate()
	var source_player := _find_animation_player(source_root)
	if source_player == null:
		source_root.free()
		push_warning("AnimationPlayer introuvable : " + source_path)
		return false

	var source_animation: Animation
	for animation_key in source_player.get_animation_list():
		var candidate := source_player.get_animation(animation_key)
		if candidate != null and String(animation_key) != "RESET":
			source_animation = candidate
			break

	if source_animation == null:
		source_root.free()
		push_warning("Aucune animation exploitable : " + source_path)
		return false

	var animation := source_animation.duplicate() as Animation
	var linked_tracks := 0
	for track_index in range(animation.get_track_count()):
		var track_path := animation.track_get_path(track_index)
		var bone_name := String(track_path.get_concatenated_subnames())
		if bone_name.is_empty() or skeleton.find_bone(bone_name) == -1:
			continue
		animation.track_set_path(track_index, NodePath(String(skeleton_path) + ":" + bone_name))
		linked_tracks += 1

	source_root.free()
	if linked_tracks == 0:
		push_warning("Aucune piste osseuse reliée pour " + alias + " depuis " + source_path)
		return false

	animation.loop_mode = Animation.LOOP_LINEAR if alias in ["idle", "walk", "run", "talk", "fight"] else Animation.LOOP_NONE
	if alias in ["walk", "run"]:
		_remove_root_motion(animation)

	var library := _get_default_library()
	if library == null:
		return false
	if library.has_animation(alias):
		library.remove_animation(alias)

	var error := library.add_animation(alias, animation)
	if error != OK:
		push_warning("Enregistrement impossible pour " + alias + " : " + error_string(error))
		return false

	animation_names[alias] = true
	print("Animation ", alias, " chargée — ", linked_tracks, " pistes osseuses.")
	return true


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _get_default_library() -> AnimationLibrary:
	if animation_player == null:
		return null
	if animation_player.has_animation_library(""):
		return animation_player.get_animation_library("")
	var library := AnimationLibrary.new()
	var error := animation_player.add_animation_library("", library)
	if error != OK:
		push_error("Création de la bibliothèque impossible : " + error_string(error))
		return null
	return library


func _remove_root_motion(animation: Animation) -> void:
	for track_index in range(animation.get_track_count()):
		if animation.track_get_type(track_index) != Animation.TYPE_POSITION_3D:
			continue
		var track_path := String(animation.track_get_path(track_index))
		if not track_path.ends_with(":Hips") and not track_path.ends_with(":mixamorig:Hips"):
			continue
		if animation.track_get_key_count(track_index) == 0:
			continue
		var first_position: Vector3 = animation.track_get_key_value(track_index, 0)
		for key_index in range(animation.track_get_key_count(track_index)):
			var position: Vector3 = animation.track_get_key_value(track_index, key_index)
			animation.track_set_key_value(track_index, key_index, Vector3(first_position.x, position.y, first_position.z))


func update_motion(horizontal_speed: float, on_floor: bool) -> void:
	if animation_player == null:
		return
	var target := "idle"
	if not on_floor and animation_names.has("jump"):
		target = "jump"
	elif horizontal_speed > 2.4 and animation_names.has("run"):
		target = "run"
	elif horizontal_speed > 0.15 and animation_names.has("walk"):
		target = "walk"
	_play_if_available(target)


func play_action(animation_name: StringName) -> void:
	if animation_player == null:
		return
	var key := String(animation_name)
	if animation_names.has(key):
		animation_player.play(key)
	else:
		push_warning("Animation non disponible : " + key)


func _play_if_available(animation_name: String) -> void:
	if animation_names.has(animation_name) and animation_player.current_animation != animation_name:
		animation_player.play(animation_name)
