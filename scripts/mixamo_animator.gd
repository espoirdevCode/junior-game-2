# Animateur commun à Junior et aux PNJ (squelettes Mixamo).
extends AnimationPlayer

const COMMON := "res://assets/characters/animations/common/general_%s.fbx"
const JUNIOR := "res://assets/characters/animations/specific/junior_ado_%s.fbx"
const LOOPED := ["idle", "walk", "run", "talk"]
const IN_PLACE := ["idle", "walk", "run", "jump", "talk", "fight"]

var _skeleton: Skeleton3D
var _skeleton_path: NodePath
var _bones: Dictionary = {}  # "Hips" -> "mixamorig9_Hips"


func setup(model: Node3D, sources: Dictionary) -> void:
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		push_error("Aucun Skeleton3D dans " + model.name)
		return
	_skeleton = found[0]
	for i in _skeleton.get_bone_count():
		var bone := _skeleton.get_bone_name(i)
		_bones[_short(bone)] = bone
	# Le lecteur est ajouté au modèle : les pistes partent de lui.
	model.add_child(self)
	_skeleton_path = model.get_path_to(_skeleton)
	var library := AnimationLibrary.new()
	for alias in sources:
		var animation := _retarget(alias, sources[alias])
		if animation != null:
			library.add_animation(alias, animation)
	add_animation_library("", library)
	playback_default_blend_time = 0.2
	if has_animation("idle"):
		play("idle")


func _short(bone: String) -> String:
	return bone.substr(bone.find("_") + 1) if bone.begins_with("mixamorig") else bone


func _retarget(alias: String, path: String) -> Animation:
	if not ResourceLoader.exists(path):
		push_warning("Animation absente : " + path)
		return null
	var root: Node = (load(path) as PackedScene).instantiate()
	var players := root.find_children("*", "AnimationPlayer", true, false)
	var skeletons := root.find_children("*", "Skeleton3D", true, false)
	if players.is_empty() or skeletons.is_empty() or not players[0].has_animation("mixamo_com"):
		push_warning("Animation mixamo_com introuvable : " + path)
		root.free()
		return null

	var source: Animation = players[0].get_animation("mixamo_com")
	var source_skeleton: Skeleton3D = skeletons[0]
	var result := Animation.new()
	result.length = source.length
	result.loop_mode = Animation.LOOP_LINEAR if alias in LOOPED else Animation.LOOP_NONE

	for t in source.get_track_count():
		var type := source.track_get_type(t)
		var source_bone := String(source.track_get_path(t).get_concatenated_subnames())
		var short := _short(source_bone)
		if not _bones.has(short):
			continue
		var is_hips := short == "Hips"
		if type != Animation.TYPE_ROTATION_3D and not (type == Animation.TYPE_POSITION_3D and is_hips):
			continue
		var track := result.add_track(type)
		result.track_set_path(track, NodePath("%s:%s" % [_skeleton_path, _bones[short]]))

		var source_rest := source_skeleton.get_bone_rest(source_skeleton.find_bone(source_bone))
		var target_rest := _skeleton.get_bone_rest(_skeleton.find_bone(_bones[short]))
		var count := source.track_get_key_count(t)
		for k in count:
			var time := source.track_get_key_time(t, k)
			var value: Variant = source.track_get_key_value(t, k)
			if type == Animation.TYPE_ROTATION_3D:
				result.rotation_track_insert_key(track, time, value)
				continue
			# Position des hanches : mise à l'échelle du personnage cible.
			var ratio := target_rest.origin.y / source_rest.origin.y
			var position: Vector3 = value * ratio
			if alias in IN_PLACE:
				position.x = target_rest.origin.x
				position.z = target_rest.origin.z
			elif alias == "stand":
				# Se relever en partant de l'endroit où l'on s'est assis.
				var last: Vector3 = source.track_get_key_value(t, count - 1) * ratio
				position.x -= last.x
				position.z -= last.z
			result.position_track_insert_key(track, time, position)

	root.free()
	return result
