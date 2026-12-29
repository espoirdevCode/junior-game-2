# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
class_name HeadDriver
extends SkeletonModifier3D
## Turns the neck and head by [member GoDNAHuman.head_rotation], on top of the animation. Face capture uses this
## for head movement.
##
## [GoDNAHuman] adds one of these by itself. You only need your own if you want it to run at a different point in
## the skeleton's modifier stack. Directions are relative to the upper chest, so the bones' own axes don't matter.

## Node to read [code]head_rotation[/code] from. Leave empty to use the [GoDNAHuman] above the skeleton.
@export var source: Node
@export var neck_bone: StringName = &"Neck":
	set(value):
		neck_bone = value
		_bones_dirty = true
@export var head_bone: StringName = &"Head":
	set(value):
		head_bone = value
		_bones_dirty = true
## How much of the turn the neck takes. The head does the rest, so it always ends up turned the full amount.
@export_range(0.0, 1.0) var neck_share: float = 0.4

var _bones_dirty := true
var _neck := -1
var _head := -1
var _left_axis := Vector3.RIGHT # skeleton rest space, towards the character's left
var _up_axis := Vector3.UP
var _found_source: Node


func _skeleton_changed(_old: Skeleton3D, _new: Skeleton3D) -> void:
	_bones_dirty = true


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	var src := _source()
	if skeleton == null or src == null:
		return
	if _bones_dirty:
		_find_bones(skeleton)
	var rotation: Vector3 = src.get("head_rotation")
	if _head < 0 or rotation == Vector3.ZERO:
		return
	# Follow the chest's current rotation.
	var top := _neck if _neck >= 0 else _head
	var chest_turn := Basis.IDENTITY
	var parent := skeleton.get_bone_parent(top)
	if parent >= 0:
		chest_turn = skeleton.get_bone_global_pose(parent).basis.orthonormalized() * \
				skeleton.get_bone_global_rest(parent).basis.orthonormalized().inverse()
	var up := (chest_turn * _up_axis).normalized()
	var left := (chest_turn * _left_axis).normalized()
	var forward := left.cross(up).normalized()
	# Roll, then pitch, then yaw.
	var turn := Basis(up, rotation.y) * Basis(-left, rotation.x) * Basis(forward, -rotation.z)
	var head_pose := skeleton.get_bone_global_pose(_head)
	if _neck >= 0 and neck_share > 0.0:
		var neck_pose := skeleton.get_bone_global_pose(_neck)
		var neck_turn := Basis(Quaternion.IDENTITY.slerp(turn.get_rotation_quaternion(), neck_share))
		skeleton.set_bone_global_pose(_neck, Transform3D(neck_turn * neck_pose.basis, neck_pose.origin))
	# The head gets the full turn, from wherever the neck moved it to.
	skeleton.set_bone_global_pose(_head, Transform3D(turn * head_pose.basis, skeleton.get_bone_global_pose(_head).origin))


func _source() -> Node:
	if source:
		return source
	if is_instance_valid(_found_source) and _found_source.is_ancestor_of(self):
		return _found_source
	_found_source = null
	var node := get_parent()
	while node and _found_source == null:
		if "head_rotation" in node:
			_found_source = node
		node = node.get_parent()
	return _found_source


func _find_bones(skeleton: Skeleton3D) -> void:
	_bones_dirty = false
	_neck = skeleton.find_bone(neck_bone)
	_head = skeleton.find_bone(head_bone)
	if _head < 0:
		push_warning("HeadDriver: the skeleton has no bone '%s'. Set the head bone name to the imported character's head bone (Head)." % head_bone)
	var pairs := [[&"LeftEye", &"RightEye"], [&"LeftShoulder", &"RightShoulder"], [&"LeftUpperArm", &"RightUpperArm"]]
	for pair in pairs:
		var l := skeleton.find_bone(pair[0])
		var r := skeleton.find_bone(pair[1])
		if l < 0 or r < 0:
			continue
		var between := skeleton.get_bone_global_rest(l).origin - skeleton.get_bone_global_rest(r).origin
		if between.length() > 1e-6:
			_left_axis = between.normalized()
			_up_axis = (Vector3.UP - _left_axis * _left_axis.dot(Vector3.UP)).normalized()
			break
