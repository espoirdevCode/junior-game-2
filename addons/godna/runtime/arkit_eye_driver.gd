# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
class_name ARKitEyeDriver
extends SkeletonModifier3D
## Turns the eyeballs from a [GoDNAHuman]'s eyeLook weights.
##
## [GoDNAHuman] adds one of these by itself. You only need your own if you want it to run at a different point in
## the skeleton's modifier stack. The eyeLook blend shapes just move the eyelids; this rotates the eye bones on top of
## the animation. Directions are relative to the head, so the eye bones' own axes don't matter.

## Node to read the eyeLook weights from (anything with [code]get_face_weight(name)[/code]). Leave empty to use
## the [GoDNAHuman] above the skeleton.
@export var source: Node
@export var left_eye_bone: StringName = &"LeftEye":
	set(value):
		left_eye_bone = value
		_bones_dirty = true
@export var right_eye_bone: StringName = &"RightEye":
	set(value):
		right_eye_bone = value
		_bones_dirty = true
## Eye turn at eyeLookIn / eyeLookOut = 1.
@export_range(0, 60, 0.1, "radians_as_degrees") var max_horizontal: float = deg_to_rad(30.0)
## Eye turn at eyeLookUp = 1.
@export_range(0, 60, 0.1, "radians_as_degrees") var max_up: float = deg_to_rad(25.0)
## Eye turn at eyeLookDown = 1.
@export_range(0, 60, 0.1, "radians_as_degrees") var max_down: float = deg_to_rad(30.0)

var _bones_dirty := true
var _eyes := PackedInt32Array() # left, right; -1 when missing
var _left_axis := Vector3.RIGHT # skeleton rest space, towards the character's left
var _up_axis := Vector3.UP
var _found_source: Node


func _skeleton_changed(_old: Skeleton3D, _new: Skeleton3D) -> void:
	_bones_dirty = true


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	var weights := _source()
	if skeleton == null or weights == null:
		return
	if _bones_dirty:
		_find_bones(skeleton)
	var w := func(n: String) -> float: return weights.get_face_weight(n)
	var pitch_l: float = w.call("eyeLookUpLeft") * max_up - w.call("eyeLookDownLeft") * max_down
	var pitch_r: float = w.call("eyeLookUpRight") * max_up - w.call("eyeLookDownRight") * max_down
	# Positive yaw looks towards the character's left: outwards for the left eye, inwards for the right.
	var yaw_l: float = (w.call("eyeLookOutLeft") - w.call("eyeLookInLeft")) * max_horizontal
	var yaw_r: float = (w.call("eyeLookInRight") - w.call("eyeLookOutRight")) * max_horizontal
	_turn(skeleton, _eyes[0], yaw_l, pitch_l)
	_turn(skeleton, _eyes[1], yaw_r, pitch_r)


func _source() -> Node:
	if source:
		return source
	if is_instance_valid(_found_source) and _found_source.is_ancestor_of(self):
		return _found_source
	_found_source = null
	var node := get_parent()
	while node and _found_source == null:
		if node.has_method("get_face_weight"):
			_found_source = node
		node = node.get_parent()
	return _found_source


func _find_bones(skeleton: Skeleton3D) -> void:
	_bones_dirty = false
	_eyes = PackedInt32Array([skeleton.find_bone(left_eye_bone), skeleton.find_bone(right_eye_bone)])
	# A character without eye bones (no face rig) has nothing to turn; only a half-found pair means a wrong name.
	for i in 2:
		if _eyes[i] < 0 and _eyes[1 - i] >= 0:
			push_warning("ARKitEyeDriver: the skeleton has no bone '%s'. Set the eye bone names to the imported character's eye bones (LeftEye / RightEye)." % [left_eye_bone, right_eye_bone][i])
	if _eyes[0] >= 0 and _eyes[1] >= 0:
		var between := skeleton.get_bone_global_rest(_eyes[0]).origin - skeleton.get_bone_global_rest(_eyes[1]).origin
		if between.length() > 1e-6:
			_left_axis = between.normalized()
			_up_axis = (Vector3.UP - _left_axis * _left_axis.dot(Vector3.UP)).normalized()


# Turns one eye by yaw and pitch around the head's axes.
func _turn(skeleton: Skeleton3D, eye: int, yaw: float, pitch: float) -> void:
	if eye < 0 or (yaw == 0.0 and pitch == 0.0):
		return
	# Follow the head's current rotation.
	var head_turn := Basis.IDENTITY
	var parent := skeleton.get_bone_parent(eye)
	if parent >= 0:
		head_turn = skeleton.get_bone_global_pose(parent).basis.orthonormalized() * \
				skeleton.get_bone_global_rest(parent).basis.orthonormalized().inverse()
	var up := (head_turn * _up_axis).normalized()
	var right := -(head_turn * _left_axis).normalized()
	# Pitch first, then yaw.
	var turn := Basis(up, yaw) * Basis(right, pitch)
	var pose := skeleton.get_bone_global_pose(eye)
	skeleton.set_bone_global_pose(eye, Transform3D(turn * pose.basis, pose.origin))
