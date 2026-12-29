# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
class_name TwistModifier
extends SkeletonModifier3D
## Spreads twist along the arms and legs so they don't pinch like a candy wrapper when a hand, foot or limb rolls.
##
## [GoDNAHuman] adds one of these by itself, after your other modifiers. If you want your own, it has to come after
## anything that moves the limbs, like IK. Twist bones are found by name ([code]LeftLowerArmTwist01[/code] and so on)
## and each one turns by how far along the limb it sits, so a bone a third of the way down the forearm turns a third
## as much as the hand. The lower arm and leg follow the hand and foot; the upper arm and leg undo their own roll
## towards the shoulder and hip.
## [br]This overwrites the twist bones' animation. Turn it off for clips that already animate them, like UE clips.

## limb -> [end bone, twist taken from the end bone (true) or from the limb itself (false)]
const LIMBS := {
	"UpperArm": ["LowerArm", false],
	"LowerArm": ["Hand", true],
	"UpperLeg": ["LowerLeg", false],
	"LowerLeg": ["Foot", true],
}

## Scales every twist bone's share (0 = twist bones follow their parent as if this modifier were off).
@export_range(0.0, 1.0) var strength: float = 1.0

var _dirty := true
# One dictionary per twist bone. axis is the limb direction in the start bone's rest frame.
var _twists: Array[Dictionary] = []


func _skeleton_changed(_old: Skeleton3D, _new: Skeleton3D) -> void:
	_dirty = true


## Bone names this modifier drives, with their share of the twist (for checking the setup).
func get_twist_bones() -> Dictionary:
	var skeleton := get_skeleton()
	if skeleton and _dirty:
		_setup(skeleton)
	var out := {}
	for t in _twists:
		out[skeleton.get_bone_name(t.bone)] = t.share
	return out


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if _dirty:
		_setup(skeleton)
	for t in _twists:
		var angle: float
		if t.from_end:
			# How far the hand or foot has turned from rest, seen from the start of the limb.
			var rest_rel := skeleton.get_bone_global_rest(t.start).affine_inverse() * skeleton.get_bone_global_rest(t.end)
			var pose_rel := skeleton.get_bone_global_pose(t.start).affine_inverse() * skeleton.get_bone_global_pose(t.end)
			angle = _twist_angle(pose_rel.basis.get_rotation_quaternion() * rest_rel.basis.get_rotation_quaternion().inverse(), t.axis)
			angle *= t.share * strength
		else:
			# The limb's own roll, undone towards the shoulder or hip.
			var rel: Quaternion = skeleton.get_bone_pose_rotation(t.start) * \
					skeleton.get_bone_rest(t.start).basis.get_rotation_quaternion().inverse()
			angle = -_twist_angle(rel, t.parent_axis) * (1.0 - t.share) * strength
		var rest_rot := skeleton.get_bone_rest(t.bone).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(t.bone, Quaternion(t.axis, angle) * rest_rot)


func _setup(skeleton: Skeleton3D) -> void:
	_dirty = false
	_twists.clear()
	for side in ["Left", "Right"]:
		for limb in LIMBS:
			var start := skeleton.find_bone(side + limb)
			var end := skeleton.find_bone(side + LIMBS[limb][0])
			if start < 0 or end < 0:
				continue
			var a := skeleton.get_bone_global_rest(start)
			var b := skeleton.get_bone_global_rest(end)
			var span := b.origin - a.origin
			if span.length() < 1e-6:
				continue
			var dir := span.normalized()
			var axis := (a.basis.orthonormalized().inverse() * dir).normalized()
			var parent_axis := (skeleton.get_bone_rest(start).basis.orthonormalized() * axis).normalized()
			for i in range(1, 10):
				var bone := skeleton.find_bone("%s%sTwist%02d" % [side, limb, i])
				if bone < 0:
					break
				if skeleton.get_bone_parent(bone) != start:
					push_warning("TwistModifier: %s's parent is %s, not %s; skipped. The modifier only drives twist bones parented to their limb bone." % [
						skeleton.get_bone_name(bone), skeleton.get_bone_name(skeleton.get_bone_parent(bone)), side + limb])
					continue
				var share := clampf((skeleton.get_bone_global_rest(bone).origin - a.origin).dot(dir) / span.length(), 0.0, 1.0)
				_twists.append({ bone = bone, start = start, end = end, from_end = LIMBS[limb][1], axis = axis,
					parent_axis = parent_axis, share = share })


# Angle of the twist part of `q` about unit `axis` (swing-twist decomposition), in (-PI, PI].
static func _twist_angle(q: Quaternion, axis: Vector3) -> float:
	var d := Vector3(q.x, q.y, q.z).dot(axis)
	return wrapf(2.0 * atan2(d, q.w), -PI, PI)
