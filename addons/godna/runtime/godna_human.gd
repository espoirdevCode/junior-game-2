# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
@icon("res://addons/godna/icons/godna3d.svg")
class_name GoDNAHuman
extends Node3D
## An imported MetaHuman character. All of its runtime controls live here.
##
## The importer puts this script on the character's root. When it enters the tree it finds the skeleton and face
## meshes and adds a [TwistModifier], [HeadDriver] and [ARKitEyeDriver] to the skeleton. These are internal nodes
## that run after any modifiers you add, so your IK or look-at runs first. If you need one of them somewhere else in
## the order, add it to the skeleton yourself and this node will use yours.
##
## [b]Face.[/b] Every ARKit shape is a property ([code]jawOpen[/code], [code]eyeBlinkLeft[/code] and so on), so you
## can set it in the Inspector or key it in an AnimationPlayer ([code]Ada:jawOpen[/code]). From code, use
## [method set_face_weight] or [method set_face_weights]. Weights go to every mesh that has the shapes: head, teeth,
## eyelashes and face-bound hair. MetaHumans have no [code]mouthClose[/code], so that one does nothing.
## [br][b]Head.[/b] [member head_rotation] turns the neck and head on top of the animation.
## [br][b]Eyes.[/b] The eyeLook weights turn the eye bones. The blend shapes only move the eyelids.
## [br][b]Twist.[/b] Twist bones spread out wrist and limb roll so forearms and legs don't pinch.

## Emitted after any face weight changes.
signal face_weights_changed

## The 52 ARKit blend shape names in Apple's order.
const ARKIT_SHAPES: PackedStringArray = [
	"eyeBlinkLeft", "eyeLookDownLeft", "eyeLookInLeft", "eyeLookOutLeft", "eyeLookUpLeft", "eyeSquintLeft",
	"eyeWideLeft", "eyeBlinkRight", "eyeLookDownRight", "eyeLookInRight", "eyeLookOutRight", "eyeLookUpRight",
	"eyeSquintRight", "eyeWideRight", "jawForward", "jawLeft", "jawRight", "jawOpen", "mouthClose",
	"mouthFunnel", "mouthPucker", "mouthLeft", "mouthRight", "mouthSmileLeft", "mouthSmileRight",
	"mouthFrownLeft", "mouthFrownRight", "mouthDimpleLeft", "mouthDimpleRight", "mouthStretchLeft",
	"mouthStretchRight", "mouthRollLower", "mouthRollUpper", "mouthShrugLower", "mouthShrugUpper",
	"mouthPressLeft", "mouthPressRight", "mouthLowerDownLeft", "mouthLowerDownRight", "mouthUpperUpLeft",
	"mouthUpperUpRight", "browDownLeft", "browDownRight", "browInnerUp", "browOuterUpLeft",
	"browOuterUpRight", "cheekPuff", "cheekSquintLeft", "cheekSquintRight", "noseSneerLeft",
	"noseSneerRight", "tongueOut",
]

const _TwistModifierScript := preload("twist_modifier.gd")
const _EyeDriverScript := preload("arkit_eye_driver.gd")
const _HeadDriverScript := preload("head_driver.gd")

@export_group("Face")
## Multiplies every face weight before it reaches the meshes (0 = neutral face, 1 = full expression).
@export_range(0.0, 1.0) var face_intensity: float = 1.0:
	set(value):
		face_intensity = value
		_apply_all()
## Per-shape calibration for face tracking, set up in Face Studio. Maps a shape name to
## [code]Vector3(in_min, in_max, out_max)[/code]: tracked weights below in_min give 0, above in_max give out_max,
## and anything in between is scaled linearly. Only tracking uses this; weights you set yourself are left alone.
@export var tracking_influence: Dictionary = {}

@export_group("Head")
## Extra head turn in radians, added on top of the animation. x is pitch (up is positive), y is yaw (towards the
## character's left), z is roll (top of the head towards the character's left).
@export var head_rotation := Vector3.ZERO
## Apply [member head_rotation].
@export var head_enabled := true:
	set(value):
		head_enabled = value
		_configure()
## Share of the head turn the neck takes; the head takes the rest.
@export_range(0.0, 1.0) var head_neck_share: float = 0.4:
	set(value):
		head_neck_share = value
		_configure()

@export_group("Eyes")
## Turn the eye bones from the eyeLook weights. Off, eyeLook only moves the eyelids.
@export var eyes_enabled := true:
	set(value):
		eyes_enabled = value
		_configure()
## Eye turn at eyeLookIn / eyeLookOut = 1.
@export_range(0, 60, 0.1, "radians_as_degrees") var eye_max_horizontal: float = deg_to_rad(30.0):
	set(value):
		eye_max_horizontal = value
		_configure()
## Eye turn at eyeLookUp = 1.
@export_range(0, 60, 0.1, "radians_as_degrees") var eye_max_up: float = deg_to_rad(25.0):
	set(value):
		eye_max_up = value
		_configure()
## Eye turn at eyeLookDown = 1.
@export_range(0, 60, 0.1, "radians_as_degrees") var eye_max_down: float = deg_to_rad(30.0):
	set(value):
		eye_max_down = value
		_configure()

@export_group("Twist")
## Spread limb roll over the twist bones. Turn off for clips that already animate the twist bones (UE clips do).
@export var twist_enabled := true:
	set(value):
		twist_enabled = value
		_configure()
## Scales every twist bone's share (0 = twist bones follow their parent as if twist were off).
@export_range(0.0, 1.0) var twist_strength: float = 1.0:
	set(value):
		twist_strength = value
		_configure()

var _weights: Dictionary = {} # shape name -> float
# [mesh, blend shape index for each ARKIT_SHAPES entry or -1]
var _targets: Array = []
var _targets_dirty := true
var _skeleton: Skeleton3D
var _twist: SkeletonModifier3D
var _head: SkeletonModifier3D
var _eyes: SkeletonModifier3D


func _ready() -> void:
	_skeleton = _find_skeleton()
	if _skeleton == null:
		push_warning("GoDNAHuman '%s': no Skeleton3D below this node, so head, eyes and twist do nothing. GoDNAHuman belongs on the root of an imported .gdna scene." % name)
	else:
		_twist = _modifier(_TwistModifierScript, "Twist")
		_head = _modifier(_HeadDriverScript, "Head")
		_head.source = self
		_eyes = _modifier(_EyeDriverScript, "Eyes")
		_eyes.source = self
		_configure()
	_targets_dirty = true
	_apply_all()


## The character's Skeleton3D (null before the node enters the tree).
func get_skeleton() -> Skeleton3D:
	return _skeleton if is_instance_valid(_skeleton) else _find_skeleton()


## Returns the weight of ARKit shape [param shape_name] (0 if never set).
func get_face_weight(shape_name: StringName) -> float:
	return _weights.get(String(shape_name), 0.0)


## Runs a tracked weight through the shape's [member tracking_influence] entry, if it has one.
func apply_tracking_influence(shape_name: StringName, weight: float) -> float:
	var influence = tracking_influence.get(String(shape_name))
	return apply_influence(weight, influence) if influence is Vector3 else weight


## Applies one [member tracking_influence] entry to [param weight].
static func apply_influence(weight: float, influence: Vector3) -> float:
	if influence.y <= influence.x: # no input span: a step at in_min
		return influence.z if weight > influence.x else 0.0
	return clampf((weight - influence.x) / (influence.y - influence.x), 0.0, 1.0) * influence.z


## Sets ARKit shape [param shape_name] to [param weight] (clamped to 0..1). Unknown names are an error.
func set_face_weight(shape_name: StringName, weight: float) -> void:
	var i := ARKIT_SHAPES.find(String(shape_name))
	if i < 0:
		push_error("GoDNAHuman: '%s' is not an ARKit blend shape name. Use one of GoDNAHuman.ARKIT_SHAPES (e.g. 'jawOpen')." % shape_name)
		return
	_weights[ARKIT_SHAPES[i]] = clampf(weight, 0.0, 1.0)
	_apply(i)
	face_weights_changed.emit()


## Sets several weights from a {name: weight} dictionary. Names not listed keep their value.
func set_face_weights(weights: Dictionary) -> void:
	for key in weights:
		var i := ARKIT_SHAPES.find(String(key))
		if i < 0:
			push_error("GoDNAHuman: '%s' is not an ARKit blend shape name. Use one of GoDNAHuman.ARKIT_SHAPES (e.g. 'jawOpen')." % key)
			continue
		_weights[ARKIT_SHAPES[i]] = clampf(float(weights[key]), 0.0, 1.0)
	_apply_all()
	face_weights_changed.emit()


## Returns every face weight as a {name: weight} dictionary in ARKit order.
func get_face_weights() -> Dictionary:
	var out := {}
	for n in ARKIT_SHAPES:
		out[n] = get_face_weight(n)
	return out


## Resets the face to neutral and the head to straight ahead.
func reset_face() -> void:
	_weights.clear()
	head_rotation = Vector3.ZERO
	_apply_all()
	face_weights_changed.emit()


## Returns the MeshInstance3D nodes the face weights are applied to.
func get_face_meshes() -> Array[MeshInstance3D]:
	_update_targets()
	var out: Array[MeshInstance3D] = []
	for t in _targets:
		out.append(t[0])
	return out


## Finds the face meshes again and applies the weights to them. Call it after changing a mesh's mesh resource or
## adding a face-following mesh (Groom Studio's preview swaps groom cards).
func refresh_face_meshes() -> void:
	_targets_dirty = true
	_apply_all()


## Names of ARKit shapes that no face mesh has (on MetaHumans: mouthClose).
func get_missing_face_shapes() -> PackedStringArray:
	_update_targets()
	var out := PackedStringArray()
	for i in ARKIT_SHAPES.size():
		var found := false
		for t in _targets:
			found = found or (t[1] as PackedInt32Array)[i] >= 0
		if not found:
			out.append(ARKIT_SHAPES[i])
	return out


func _get_property_list() -> Array[Dictionary]:
	var props: Array[Dictionary] = [{ name = "ARKit Weights", type = TYPE_NIL, usage = PROPERTY_USAGE_GROUP }]
	for n in ARKIT_SHAPES:
		props.append({ name = n, type = TYPE_FLOAT, hint = PROPERTY_HINT_RANGE, hint_string = "0,1,0.001",
			usage = PROPERTY_USAGE_DEFAULT })
	return props


func _set(property: StringName, value: Variant) -> bool:
	if ARKIT_SHAPES.has(String(property)):
		set_face_weight(property, value)
		return true
	return false


func _get(property: StringName) -> Variant:
	if ARKIT_SHAPES.has(String(property)):
		return get_face_weight(property)
	return null


func _property_can_revert(property: StringName) -> bool:
	return ARKIT_SHAPES.has(String(property))


func _property_get_revert(property: StringName) -> Variant:
	return 0.0 if ARKIT_SHAPES.has(String(property)) else null


func _find_skeleton() -> Skeleton3D:
	var found := find_children("*", "Skeleton3D", true, false)
	return found[0] if not found.is_empty() else null


# Finds the user's modifier with this script, or adds our own at the end.
func _modifier(script: Script, label: String) -> SkeletonModifier3D:
	for child in _skeleton.get_children(true):
		if child.get_script() == script:
			return child
	var node: SkeletonModifier3D = script.new()
	node.name = "GoDNA" + label
	_skeleton.add_child(node, false, Node.INTERNAL_MODE_BACK)
	return node


# Pushes the head, eye and twist settings to their modifiers.
func _configure() -> void:
	if is_instance_valid(_head):
		_head.active = head_enabled
		_head.neck_share = head_neck_share
	if is_instance_valid(_eyes):
		_eyes.active = eyes_enabled
		_eyes.max_horizontal = eye_max_horizontal
		_eyes.max_up = eye_max_up
		_eyes.max_down = eye_max_down
	if is_instance_valid(_twist):
		_twist.active = twist_enabled
		_twist.strength = twist_strength


func _update_targets() -> void:
	if not _targets_dirty:
		return
	_targets_dirty = false
	_targets.clear()
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node
		if mi.mesh == null:
			continue
		var indices := PackedInt32Array()
		var any := false
		for n in ARKIT_SHAPES:
			var b := mi.find_blend_shape_by_name(n)
			indices.append(b)
			any = any or b >= 0
		if any:
			_targets.append([mi, indices])


func _apply(i: int) -> void:
	if not is_inside_tree():
		return # applied from _ready, once the face meshes exist
	_update_targets()
	var w: float = get_face_weight(ARKIT_SHAPES[i]) * face_intensity
	for t in _targets:
		var b: int = (t[1] as PackedInt32Array)[i]
		if b >= 0 and is_instance_valid(t[0]):
			(t[0] as MeshInstance3D).set_blend_shape_value(b, w)


func _apply_all() -> void:
	if not is_inside_tree():
		return
	for i in ARKIT_SHAPES.size():
		_apply(i)
