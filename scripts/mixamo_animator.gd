# Applique la Universal Animation Library (Quaternius) aux squelettes Mixamo.
# Utilisé par Junior et par les PNJ.
extends AnimationPlayer

const LIBRARY := "res://Godot/AnimationLibrary_Godot_Standard.glb"
const FPS := 30.0
# Posture plus détendue pour la vie de tous les jours (0 = librairie d'origine, 1 = maximum).
const CALM := ["idle", "walk", "talk"]
const RELAX := 0.6

# Os de la librairie -> os Mixamo (sans le préfixe "mixamorig").
const BODY := {
	"hips": "Hips", "spine.001": "Spine", "spine.002": "Spine1", "spine.003": "Spine2",
	"neck": "Neck", "head": "Head",
}
const SIDES := {
	"shoulder": "Shoulder", "upper_arm": "Arm", "forearm": "ForeArm", "hand": "Hand",
	"thigh": "UpLeg", "shin": "Leg", "foot": "Foot", "toe": "ToeBase",
}
const FINGERS := {
	"thumb": "Thumb", "f_index": "Index", "f_middle": "Middle", "f_ring": "Ring", "f_pinky": "Pinky",
}
# Membres à réaligner : os -> os suivant (corrige l'écart entre les poses de repos).
const ALIGN := {
	"Arm": "ForeArm", "ForeArm": "Hand", "Hand": "HandMiddle1", "UpLeg": "Leg", "Leg": "Foot",
	"HandThumb1": "HandThumb2", "HandThumb2": "HandThumb3",
	"HandIndex1": "HandIndex2", "HandIndex2": "HandIndex3",
	"HandMiddle1": "HandMiddle2", "HandMiddle2": "HandMiddle3",
	"HandRing1": "HandRing2", "HandRing2": "HandRing3",
	"HandPinky1": "HandPinky2", "HandPinky2": "HandPinky3",
}

# Une conversion par modèle : les PNJ identiques la partagent.
static var _cache: Dictionary = {}


# sources : {"walk": "Walk_Loop", ...}
func setup(model: Node3D, sources: Dictionary) -> void:
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		push_error("Aucun Skeleton3D dans " + model.name)
		return
	_fix_materials(model)
	model.add_child(self)
	var key := model.scene_file_path + str(sources)
	if not _cache.has(key):
		_cache[key] = _convert(model, skeletons[0], sources)
	add_animation_library("", _cache[key])
	playback_default_blend_time = 0.2
	if has_animation("idle"):
		play("idle")


# Certains FBX sont importés en transparence, ce qui abîme visages, habits et cheveux.
static func _fix_materials(model: Node3D) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if material == null:
				continue
			material = material.duplicate()
			material.albedo_color.a = 1.0
			if material.resource_name.to_lower().contains("hair"):
				# Sans ce mode, le crâne passe à travers les cheveux.
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			else:
				# Découpe nette : corps opaque, cils propres.
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				material.alpha_scissor_threshold = 0.5
			material.cull_mode = BaseMaterial3D.CULL_BACK
			mesh.set_surface_override_material(i, material)


static func _short(bone: String) -> String:
	if bone.begins_with("mixamorig"):
		return bone.substr(maxi(bone.find("_"), bone.find(":")) + 1)
	return bone


static func _key(bone: String) -> String:
	return bone.trim_prefix("DEF-").replace(".", "_").to_lower()


# Jambes et bras moins écartés, doigts moins serrés.
func _relax(global_q: Quaternion, t: int, target: Skeleton3D, dst_xf: Transform3D, parent_q: Quaternion) -> Quaternion:
	var name := _short(target.get_bone_name(t))
	if name.contains("Hand") and not name.ends_with("Hand"):
		# Doigts : on les rapproche de la main ouverte.
		return global_q.slerp(parent_q * _rot(target.get_bone_rest(t)), RELAX)
	var part := name.trim_prefix("Left").trim_prefix("Right")
	if not part in ["UpLeg", "Leg", "Arm", "ForeArm"]:
		return global_q
	var children := target.get_bone_children(t)
	if children.is_empty():
		return global_q
	# Direction actuelle de l'os dans le repère du modèle.
	var dst_q := _rot(dst_xf)
	var local := target.get_bone_rest(children[0]).origin.normalized()
	var direction := dst_q * global_q * local
	# On ramène l'os vers la verticale, sans toucher au mouvement avant/arrière.
	var angle := atan2(direction.x, -direction.y)
	var amount := RELAX if part.ends_with("Leg") else RELAX * 0.5
	var fix := Quaternion(Vector3.BACK, -angle * amount)
	return dst_q.inverse() * fix * dst_q * global_q


# Assis par terre, genoux pliés (pose absente de la librairie).
func _ground(global_q: Quaternion, t: int, target: Skeleton3D, dst_xf: Transform3D) -> Quaternion:
	var name := _short(target.get_bone_name(t))
	var side := 0.2 if name.begins_with("Left") else -0.2
	var wanted := Vector3.ZERO
	if name.ends_with("UpLeg"):
		wanted = Vector3(side, 0.35, 0.92)
	elif name.ends_with("Leg"):
		wanted = Vector3(0, -0.6, 0.8)
	var children := target.get_bone_children(t)
	if wanted == Vector3.ZERO or children.is_empty():
		return global_q
	var q := _rot(dst_xf)
	var direction := q * global_q * target.get_bone_rest(children[0]).origin.normalized()
	return q.inverse() * Quaternion(direction, wanted.normalized()) * q * global_q


static func _bone_map() -> Dictionary:
	var result := {}
	for k in BODY:
		result[_key(k)] = BODY[k]
	for side in [["L", "Left"], ["R", "Right"]]:
		for k in SIDES:
			result[_key("%s.%s" % [k, side[0]])] = side[1] + SIDES[k]
		for k in FINGERS:
			for i in [1, 2, 3]:
				result[_key("%s.0%d.%s" % [k, i, side[0]])] = "%sHand%s%d" % [side[1], FINGERS[k], i]
	return result


# Transformation du squelette par rapport à la racine de son modèle.
static func _to_model(model: Node3D, skeleton: Skeleton3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var node: Node = skeleton
	while node != model:
		if node is Node3D:
			result = (node as Node3D).transform * result
		node = node.get_parent()
	return result


static func _rot(t: Transform3D) -> Quaternion:
	return t.basis.orthonormalized().get_rotation_quaternion()


func _convert(model: Node3D, target: Skeleton3D, sources: Dictionary) -> AnimationLibrary:
	var library := AnimationLibrary.new()
	var root: Node3D = (load(LIBRARY) as PackedScene).instantiate()
	var player: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0]
	var source: Skeleton3D = root.find_children("*", "Skeleton3D", true, false)[0]
	var src_xf := _to_model(root, source)
	var dst_xf := _to_model(model, target)
	var src_q := _rot(src_xf)
	var dst_q := _rot(dst_xf)

	var target_bones := {}
	for i in target.get_bone_count():
		target_bones[_short(target.get_bone_name(i))] = i

	# pairs : indice cible -> indice source
	var pairs := {}
	var map := _bone_map()
	for i in source.get_bone_count():
		var wanted: String = map.get(_key(source.get_bone_name(i)), "")
		if target_bones.has(wanted):
			pairs[target_bones[wanted]] = i
	if not target_bones.has("Hips") or not pairs.has(target_bones["Hips"]):
		push_error("Os des hanches introuvable dans " + model.name)
		root.free()
		return library

	# Correction de la pose de repos, membre par membre.
	var align := {}
	for t: int in pairs:
		var name := _short(target.get_bone_name(t))
		var side := "Left" if name.begins_with("Left") else "Right"
		var part := name.trim_prefix(side)
		var fix := Quaternion.IDENTITY
		if ALIGN.has(part) and target_bones.has(side + ALIGN[part]):
			var child: int = target_bones[side + ALIGN[part]]
			if pairs.has(child):
				var a := dst_xf * target.get_bone_global_rest(child).origin - dst_xf * target.get_bone_global_rest(t).origin
				var b := src_xf * source.get_bone_global_rest(pairs[child]).origin - src_xf * source.get_bone_global_rest(pairs[t]).origin
				fix = Quaternion(a.normalized(), b.normalized())
		elif name.ends_with("3") and align.has(target.get_bone_parent(t)):
			fix = align[target.get_bone_parent(t)]
		align[t] = fix

	var hips: int = target_bones["Hips"]
	var src_hips: int = pairs[hips]
	var src_hips_rest := src_xf * source.get_bone_global_rest(src_hips).origin
	var dst_hips_rest := dst_xf * target.get_bone_global_rest(hips).origin
	var ratio := dst_hips_rest.y / src_hips_rest.y
	var skeleton_path := model.get_path_to(target)

	for alias: String in sources:
		var source_name: String = sources[alias]
		if not player.has_animation(source_name):
			source_name = source_name.trim_suffix("_Loop")  # Godot peut retirer le suffixe
		if not player.has_animation(source_name):
			push_warning("Animation absente de la librairie : " + sources[alias])
			continue
		var anim := player.get_animation(source_name)
		var result := Animation.new()
		result.length = anim.length
		result.loop_mode = Animation.LOOP_LINEAR if String(sources[alias]).ends_with("_Loop") else Animation.LOOP_NONE

		var tracks := {}
		for t: int in pairs:
			tracks[t] = result.add_track(Animation.TYPE_ROTATION_3D)
			result.track_set_path(tracks[t], NodePath("%s:%s" % [skeleton_path, target.get_bone_name(t)]))
		var hips_track := result.add_track(Animation.TYPE_POSITION_3D)
		result.track_set_path(hips_track, NodePath("%s:%s" % [skeleton_path, target.get_bone_name(hips)]))

		var rotations := {}
		var positions := {}
		for t in anim.get_track_count():
			var bone := source.find_bone(String(anim.track_get_path(t).get_concatenated_subnames()))
			if bone < 0:
				continue
			if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				rotations[bone] = t
			elif anim.track_get_type(t) == Animation.TYPE_POSITION_3D:
				positions[bone] = t

		var frames := maxi(1, ceili(anim.length * FPS))
		for f in frames + 1:
			var time := minf(f / FPS, anim.length)
			# 1. Pose de la librairie à cet instant.
			source.reset_bone_poses()
			for bone: int in rotations:
				source.set_bone_pose_rotation(bone, anim.rotation_track_interpolate(rotations[bone], time))
			for bone: int in positions:
				source.set_bone_pose_position(bone, anim.position_track_interpolate(positions[bone], time))
			var poses: Array[Transform3D] = []
			for i in source.get_bone_count():
				var parent := source.get_bone_parent(i)
				poses.append(source.get_bone_pose(i) if parent < 0 else poses[parent] * source.get_bone_pose(i))
			# 2. Report du mouvement sur le squelette Mixamo.
			var globals: Array[Quaternion] = []
			for t in target.get_bone_count():
				var parent := target.get_bone_parent(t)
				var parent_q := Quaternion.IDENTITY if parent < 0 else globals[parent]
				if not pairs.has(t):
					globals.append(parent_q * _rot(target.get_bone_rest(t)))
					continue
				var s: int = pairs[t]
				var delta := (src_q * _rot(poses[s])) * (src_q * _rot(source.get_bone_global_rest(s))).inverse()
				var global_q: Quaternion = dst_q.inverse() * (delta * align[t] * dst_q * _rot(target.get_bone_global_rest(t)))
				if alias in CALM:
					global_q = _relax(global_q, t, target, dst_xf, parent_q)
				if alias == "ground":
					global_q = _ground(global_q, t, target, dst_xf)
				globals.append(global_q)
				result.rotation_track_insert_key(tracks[t], time, (parent_q.inverse() * global_q).normalized())
			var moved := src_xf * poses[src_hips].origin - src_hips_rest
			var position := dst_xf.affine_inverse() * (dst_hips_rest + moved * ratio)
			if alias == "ground":
				position = dst_xf.affine_inverse() * Vector3(dst_hips_rest.x, dst_hips_rest.y * 0.17, dst_hips_rest.z)
			var hips_parent := target.get_bone_parent(hips)
			if hips_parent >= 0:
				position = target.get_bone_global_rest(hips_parent).affine_inverse() * position
			result.position_track_insert_key(hips_track, time, position)
		library.add_animation(alias, result)

	root.free()
	return library
