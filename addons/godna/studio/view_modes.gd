# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends Node3D
## The studio view's display aids: a skeleton overlay that follows the animation, bone names under the mouse, and
## looks that swap the character's materials (clay, wireframe, normals, a UV checker, one bone's skin weights). They
## only change what the view shows; nothing is saved to the character, and the studios' material edits are kept
## underneath and come back when the look goes off. Also the pose check: the character held in its rest pose (what
## retargeting maps animations through) or in the pose it was exported in, with the other one drawn over it.

## `pose` values: what the animation plays, the rest pose, the export (bind) pose.
const ANIMATION := ""
const REST := "Rest"
const EXPORT := "Export"
const OTHER_POSE_COLOR := Color(0.25, 0.85, 1.0)
## Limbs compared between the rest and export poses: [bone, the bone its direction points to], an arm then a leg,
## each from the top down.
const LIMBS := [["UpperArm", "LowerArm"], ["LowerArm", "Hand"], ["Hand", "MiddleProximal"], ["UpperLeg", "LowerLeg"],
		["LowerLeg", "Foot"], ["Foot", "Toes"]]
## Degrees a limb may turn between the two poses before the check lists it.
const LIMB_TOLERANCE := 10.0

const BONE_COLOR := Color(1.0, 0.6, 0.2)
const JOINT_COLOR := Color(1.0, 0.95, 0.6)
const PICKED_COLOR := Color(0.3, 1.0, 0.45)
const JOINT_SIZE := 0.008
const CLAY_COLOR := Color(0.62, 0.6, 0.57)
## Mesh meta holding each swapped surface's own override material: {surface index: material or null}.
const STASH := &"godna_view_stash"
## Meta on the view's own materials, so the studios know to read the stash instead.
const VIEW_MATERIAL := &"godna_view_material"
## The looks besides plain and clay (set by the screen's Display list).
const WIREFRAME := "Wireframe"
const NORMALS := "Normals"
const UV_CHECKER := "UV Checker"
const WEIGHTS := "Bone Weights"

const _WIRE_SHADER := """shader_type spatial;
render_mode unshaded, wireframe;
uniform vec4 color : source_color;
void fragment() { ALBEDO = color.rgb; }
"""
# World-space normals as colours (x red, y green, z blue), with the surface's normal map the way Godot applies it,
# so a flipped green channel shows as light and dark swapping on bumps.
const _NORMALS_SHADER := """shader_type spatial;
render_mode unshaded;
uniform sampler2D normal_texture : hint_normal;
uniform bool use_map = false;
uniform bool flip_green = false;
void fragment() {
	vec3 n = NORMAL;
	if (use_map) {
		vec2 xy = texture(normal_texture, UV).xy * 2.0 - 1.0;
		xy.y = flip_green ? -xy.y : xy.y;
		n = normalize(TANGENT * xy.x + BINORMAL * xy.y + NORMAL * sqrt(max(0.0, 1.0 - dot(xy, xy))));
	}
	ALBEDO = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz * 0.5 + 0.5;
}
"""
# Squares tinted by their place in the UV square: stretching shows as rectangles, seams as tints that jump, overlaps
# as the same tint twice.
const _UV_SHADER := """shader_type spatial;
render_mode unshaded;
uniform float squares = 16.0;
void fragment() {
	vec2 uv = UV * squares;
	float check = mod(floor(uv.x) + floor(uv.y), 2.0);
	vec3 tint = vec3(fract(UV.x), fract(UV.y), 1.0 - fract(UV.x) * 0.5);
	vec2 line = abs(fract(uv) - 0.5);
	float edge = step(0.47, max(line.x, line.y));
	ALBEDO = mix(tint * mix(0.35, 0.9, check), vec3(1.0), edge * 0.6);
}
"""
# One bone's weight per vertex: blue none, through green and yellow, to red all. Godot skins on the GPU and doesn't
# hand the material the bone weights, so each surface gets a texture with the bone's weight per vertex, read by
# VERTEX_ID (skinning keeps the vertex order).
const WEIGHTS_WIDTH := 2048
const _WEIGHTS_SHADER := """shader_type spatial;
render_mode unshaded;
uniform sampler2D weights : filter_nearest;
varying float weight;
void vertex() {
	weight = texelFetch(weights, ivec2(VERTEX_ID % WIDTH, VERTEX_ID / WIDTH), 0).r;
}
void fragment() {
	float w = clamp(weight, 0.0, 1.0);
	vec3 c = w < 0.25 ? mix(vec3(0.04, 0.05, 0.25), vec3(0.1, 0.35, 1.0), w / 0.25)
			: w < 0.5 ? mix(vec3(0.1, 0.35, 1.0), vec3(0.1, 0.9, 0.3), (w - 0.25) / 0.25)
			: w < 0.75 ? mix(vec3(0.1, 0.9, 0.3), vec3(1.0, 0.9, 0.1), (w - 0.5) / 0.25)
			: mix(vec3(1.0, 0.9, 0.1), vec3(1.0, 0.1, 0.05), (w - 0.75) / 0.25);
	ALBEDO = c;
}
"""

var show_skeleton := false:
	set(on):
		show_skeleton = on
		_draw_skeleton()
var clay := false:
	set(on):
		clay = on
		_apply_looks()
## "" (as the materials are), or one of WIREFRAME, NORMALS, UV_CHECKER, WEIGHTS.
var look := "":
	set(value):
		look = value
		_apply_looks()
		_apply_weight_bone()
		_draw_skeleton()
## The bone whose weights WEIGHTS shows (index in the character's skeleton, -1 for none).
var weight_bone := -1:
	set(bone):
		weight_bone = bone
		_apply_weight_bone()
		_draw_skeleton()

## ANIMATION, or REST / EXPORT to hold the character in that pose whatever plays (the other pose drawn over it).
var pose := ANIMATION:
	set(value):
		pose = value
		_apply_pose()
		_draw_skeleton()

var _character: Node3D
var _pose_modifier: SkeletonModifier3D
var _export_pose: Array[Transform3D] = [] # per bone, its global transform in the export pose (empty: not worked out)
var _skeleton: Skeleton3D
var _lines := MeshInstance3D.new()
var _mesh := ImmediateMesh.new()
var _clay_material := StandardMaterial3D.new()
var _wire_material := _view_material(_WIRE_SHADER)
var _clay_wire_material := _view_material(_WIRE_SHADER)
var _uv_material := _view_material(_UV_SHADER)
var _weights_shader := Shader.new()
# [instance, surface] -> its Bone Weights material; mesh -> per surface [bones, weights, influences per vertex].
var _weights := {}
var _skin_data := {}
var _normals_shader := Shader.new()
var _normals := {} # source material (or null) -> its Normals material


func _init() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.no_depth_test = true # on top of the mesh, like the editor's skeleton gizmo
	material.render_priority = Material.RENDER_PRIORITY_MAX
	_lines.mesh = _mesh
	_lines.material_override = material
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lines.top_level = true
	_lines.visible = false
	add_child(_lines)
	_clay_material.albedo_color = CLAY_COLOR
	_clay_material.roughness = 0.75
	_clay_material.set_meta(VIEW_MATERIAL, true)
	# Godot's own wireframe (Viewport debug draw) also turns hair cards into lines, and the tiny cards of brows and
	# beards become dark blocks. A wireframe material per surface leaves the hair shaded, like the other see-through
	# surfaces.
	_wire_material.set_shader_parameter(&"color", Color(0.85, 0.85, 0.85))
	_clay_wire_material.set_shader_parameter(&"color", CLAY_COLOR)
	_normals_shader.code = _NORMALS_SHADER
	_weights_shader.code = _WEIGHTS_SHADER.replace("WIDTH", str(WEIGHTS_WIDTH))


static func _view_material(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_meta(VIEW_MATERIAL, true)
	return material


## Follows a newly loaded character (null clears it).
func set_character(character: Node3D) -> void:
	if _skeleton and is_instance_valid(_skeleton) and _skeleton.skeleton_updated.is_connected(_draw_skeleton):
		_skeleton.skeleton_updated.disconnect(_draw_skeleton)
	if character != _character:
		_apply_looks(true) # puts the old character's materials back
		_normals.clear()
		_weights.clear()
		_skin_data.clear()
	_character = character
	_skeleton = null
	if character:
		var found := character.find_children("*", "Skeleton3D", true, false)
		_skeleton = found[0] if found else null
	if _skeleton:
		_skeleton.skeleton_updated.connect(_draw_skeleton)
	_export_pose.clear()
	_apply_pose()
	_apply_looks()
	_apply_weight_bone()
	_draw_skeleton()


## The character's skeleton, or null.
func get_skeleton() -> Skeleton3D:
	return _skeleton if _skeleton and is_instance_valid(_skeleton) else null


## The bone whose joint is nearest `point` (in `camera`'s viewport pixels) within `radius` pixels, or -1.
func bone_at(camera: Camera3D, point: Vector2, radius: float) -> int:
	var skeleton := get_skeleton()
	if skeleton == null or camera == null:
		return -1
	var best := -1
	var best_distance := radius
	for bone in skeleton.get_bone_count():
		var at := skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
		if camera.is_position_behind(at):
			continue
		var distance := camera.unproject_position(at).distance_to(point)
		if distance < best_distance:
			best = bone
			best_distance = distance
	return best


## Where `bone`'s joint is, in world space.
func joint_position(bone: int) -> Vector3:
	var skeleton := get_skeleton()
	if skeleton == null or bone < 0 or bone >= skeleton.get_bone_count():
		return Vector3.ZERO
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin


func _draw_skeleton() -> void:
	_mesh.clear_surfaces()
	var skeleton := get_skeleton()
	var picked := weight_bone if look == WEIGHTS else -1
	_lines.visible = skeleton != null and (show_skeleton or picked >= 0 or pose != ANIMATION)
	if not _lines.visible or skeleton.get_bone_count() == 0:
		return
	_lines.global_transform = skeleton.global_transform
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	if pose != ANIMATION:
		_draw_other_pose(skeleton)
	for bone in skeleton.get_bone_count():
		if not show_skeleton and bone != picked:
			continue
		var at := skeleton.get_bone_global_pose(bone).origin
		var parent := skeleton.get_bone_parent(bone)
		if parent >= 0:
			_mesh.surface_set_color(PICKED_COLOR if bone == picked else BONE_COLOR)
			_mesh.surface_add_vertex(skeleton.get_bone_global_pose(parent).origin)
			_mesh.surface_add_vertex(at)
		_mesh.surface_set_color(PICKED_COLOR if bone == picked else JOINT_COLOR)
		var size := JOINT_SIZE * (2.0 if bone == picked else 1.0)
		for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			_mesh.surface_add_vertex(at - axis * size)
			_mesh.surface_add_vertex(at + axis * size)
	_mesh.surface_end()


## The limbs whose direction differs by more than LIMB_TOLERANCE degrees between the rest pose and the export
## pose, as "LeftFoot 24°": retargeting straightens these out to the rest pose (empty when there are none). A
## segment that only turns along with the one above it (a whole arm raised) isn't listed again.
func pose_differences() -> PackedStringArray:
	var out := PackedStringArray()
	var skeleton := get_skeleton()
	if skeleton == null:
		return out
	var exported := export_pose()
	for side in ["Left", "Right"]:
		var above := 0.0 # the turn of the segment above, in the same arm or leg
		for index in LIMBS.size():
			var limb: Array = LIMBS[index]
			if index % 3 == 0:
				above = 0.0
			var from: String = side + limb[0]
			var a := skeleton.find_bone(from)
			var b := skeleton.find_bone(side + limb[1])
			if a < 0 or b < 0:
				continue
			var rest := skeleton.get_bone_global_rest(b).origin - skeleton.get_bone_global_rest(a).origin
			var bind := exported[b].origin - exported[a].origin
			if rest.length() < 1e-5 or bind.length() < 1e-5:
				continue
			var angle := rad_to_deg(rest.angle_to(bind))
			if angle > LIMB_TOLERANCE and absf(angle - above) > LIMB_TOLERANCE:
				out.append("%s %d°" % [from, roundi(angle)])
			above = angle
	return out


## Per bone, its global transform (in the skeleton's space) in the pose the character was exported in, from the
## meshes' skin binds: posed this way, every mesh shows exactly as exported. Bones no mesh binds follow their parent
## at rest.
func export_pose() -> Array[Transform3D]:
	var skeleton := get_skeleton()
	if skeleton == null:
		return []
	if _export_pose.size() == skeleton.get_bone_count():
		return _export_pose
	var binds := {} # bone -> bind, from the skin with the most binds first (the body), so meshes agree
	var skins: Array[Skin] = []
	for instance in _meshes():
		if instance.skin and not skins.has(instance.skin):
			skins.append(instance.skin)
	skins.sort_custom(func(a: Skin, b: Skin): return a.get_bind_count() > b.get_bind_count())
	for skin in skins:
		for i in skin.get_bind_count():
			var bone := skin.get_bind_bone(i)
			if bone < 0:
				bone = skeleton.find_bone(skin.get_bind_name(i))
			if bone >= 0 and not binds.has(bone):
				binds[bone] = skin.get_bind_pose(i)
	_export_pose.resize(skeleton.get_bone_count())
	for bone in skeleton.get_bone_count(): # parents come before their children
		var parent := skeleton.get_bone_parent(bone)
		if binds.has(bone):
			_export_pose[bone] = (binds[bone] as Transform3D).affine_inverse()
		elif parent >= 0:
			_export_pose[bone] = _export_pose[parent] * skeleton.get_bone_rest(bone)
		else:
			_export_pose[bone] = skeleton.get_bone_rest(bone)
	return _export_pose


# The pose that isn't held (export pose under REST, rest pose under EXPORT), drawn over the character.
func _draw_other_pose(skeleton: Skeleton3D) -> void:
	var exported := export_pose()
	_mesh.surface_set_color(OTHER_POSE_COLOR)
	for bone in skeleton.get_bone_count():
		var parent := skeleton.get_bone_parent(bone)
		if parent < 0:
			continue
		if pose == REST:
			_mesh.surface_add_vertex(exported[parent].origin)
			_mesh.surface_add_vertex(exported[bone].origin)
		else:
			_mesh.surface_add_vertex(skeleton.get_bone_global_rest(parent).origin)
			_mesh.surface_add_vertex(skeleton.get_bone_global_rest(bone).origin)


func _apply_pose() -> void:
	var skeleton := get_skeleton()
	if _pose_modifier and not is_instance_valid(_pose_modifier): # went with the old character
		_pose_modifier = null
	if _pose_modifier and (pose == ANIMATION
			or _pose_modifier.get_parent() != skeleton):
		_pose_modifier.queue_free()
		_pose_modifier = null
	if pose == ANIMATION or skeleton == null:
		return
	if _pose_modifier == null:
		# Last of the skeleton's modifiers, so it overrides the animation and the character's own drivers.
		_pose_modifier = PoseModifier.new()
		_pose_modifier.name = "GoDNAPoseCheck"
		skeleton.add_child(_pose_modifier, false, Node.INTERNAL_MODE_BACK)
	var locals: Array[Transform3D] = []
	if pose == EXPORT:
		var exported := export_pose()
		for bone in skeleton.get_bone_count():
			var parent := skeleton.get_bone_parent(bone)
			locals.append(exported[parent].affine_inverse() * exported[bone] if parent >= 0 else exported[bone])
	(_pose_modifier as PoseModifier).locals = locals


## Holds every bone in a fixed pose after the animation and the other modifiers: `locals` (one local transform per
## bone), or the rest pose when it's empty.
class PoseModifier extends SkeletonModifier3D:
	var locals: Array[Transform3D] = []

	func _process_modification() -> void:
		var skeleton := get_skeleton()
		if skeleton == null:
			return
		var count := skeleton.get_bone_count()
		for bone in count:
			skeleton.set_bone_pose(bone, locals[bone] if locals.size() == count else skeleton.get_bone_rest(bone))


# A studio may swap a surface's material while a look is on, so every frame the new material is stashed and the
# surface swapped again.
func _process(_delta: float) -> void:
	if clay or not look.is_empty():
		_apply_looks()


# The material `instance`'s `surface` shows for the current look (`source` is the surface's own material), or null
# when no look is on.
func _look_material(source: Material, instance: MeshInstance3D, surface: int) -> Material:
	match look:
		WIREFRAME:
			return _clay_wire_material if clay else _wire_material
		NORMALS:
			return _normals_material(source)
		UV_CHECKER:
			return _uv_material
		WEIGHTS:
			return _weights_material(instance, surface)
	return _clay_material if clay else null


# The Normals material for a surface: its normal map (and green flip) when it has one.
func _normals_material(source: Material) -> Material:
	if source in _normals:
		return _normals[source]
	var material := ShaderMaterial.new()
	material.shader = _normals_shader
	material.set_meta(VIEW_MATERIAL, true)
	var map: Texture2D = null
	var flip := false
	if source is StandardMaterial3D and (source as StandardMaterial3D).normal_enabled:
		map = (source as StandardMaterial3D).normal_texture
	elif source is ShaderMaterial:
		var value = (source as ShaderMaterial).get_shader_parameter(&"normal_texture")
		map = value if value is Texture2D else null
		flip = (source as ShaderMaterial).get_shader_parameter(&"flip_normal_green") == true
	material.set_shader_parameter(&"normal_texture", map)
	material.set_shader_parameter(&"use_map", map != null)
	material.set_shader_parameter(&"flip_green", flip)
	_normals[source] = material
	return material


# The looks go on per surface, so a head mesh that also holds lashes and the eye shell changes where it's skin. Each
# swapped surface's own override is kept in the mesh's STASH meta (the studios read it from there) and put back when
# the look goes off. `restore` puts everything back regardless of the settings.
func _apply_looks(restore := false) -> void:
	var on := not restore and (clay or not look.is_empty())
	for instance in _meshes():
		var stash: Dictionary = instance.get_meta(STASH, {})
		# A reimport can replace the old character's mesh in place, leaving it no override slots.
		for surface in mini(instance.mesh.get_surface_count(), instance.get_surface_override_material_count()):
			var current := instance.get_surface_override_material(surface)
			if current and current.has_meta(VIEW_MATERIAL):
				if not on:
					instance.set_surface_override_material(surface, stash.get(surface))
					continue
				var own: Material = stash.get(surface)
				var wanted := _look_material(own if own else instance.mesh.surface_get_material(surface), instance,
						surface)
				if current != wanted:
					instance.set_surface_override_material(surface, wanted)
				continue
			stash.erase(surface)
			var source := current if current else instance.mesh.surface_get_material(surface)
			if on and not _keep(source):
				stash[surface] = current
				instance.set_surface_override_material(surface, _look_material(source, instance, surface))
		if on:
			instance.set_meta(STASH, stash)
		elif instance.has_meta(STASH):
			instance.remove_meta(STASH)


# The Bone Weights material of `instance`'s `surface`, made on first use.
func _weights_material(instance: MeshInstance3D, surface: int) -> Material:
	var key := [instance, surface]
	if not key in _weights:
		var material := ShaderMaterial.new()
		material.shader = _weights_shader
		material.set_meta(VIEW_MATERIAL, true)
		_weights[key] = material
		_fill_weights(instance, surface, material)
	return _weights[key]


# Refills every Bone Weights material for the current bone.
func _apply_weight_bone() -> void:
	if look != WEIGHTS:
		return
	for key: Array in _weights:
		if is_instance_valid(key[0]):
			_fill_weights(key[0], key[1], _weights[key])


# Writes the weight bone's weight per vertex of `instance`'s `surface` into `material`'s texture.
func _fill_weights(instance: MeshInstance3D, surface: int, material: ShaderMaterial) -> void:
	# The mesh's skin numbers its binds itself: find the weight bone's.
	var skeleton := get_skeleton()
	var bind := -1
	if skeleton and instance.skin and weight_bone >= 0 and weight_bone < skeleton.get_bone_count():
		var name := skeleton.get_bone_name(weight_bone)
		for i in instance.skin.get_bind_count():
			var bind_name := instance.skin.get_bind_name(i)
			if bind_name == name or bind_name.is_empty() and instance.skin.get_bind_bone(i) == weight_bone:
				bind = i
				break
	var data := _surface_skin(instance.mesh, surface)
	var bones: PackedInt32Array = data[0]
	var influences: PackedFloat32Array = data[1]
	var count: int = data[2]
	var vertices := bones.size() / count if count > 0 else 0
	var values := PackedFloat32Array()
	values.resize(WEIGHTS_WIDTH * maxi(1, ceili(float(vertices) / WEIGHTS_WIDTH)))
	if bind >= 0:
		for i in bones.size():
			if bones[i] == bind:
				values[i / count] += influences[i]
	var image := Image.create_from_data(WEIGHTS_WIDTH, values.size() / WEIGHTS_WIDTH, false, Image.FORMAT_RF,
			values.to_byte_array())
	var texture: ImageTexture = material.get_shader_parameter(&"weights")
	if texture and texture.get_size() == Vector2(image.get_size()):
		texture.update(image)
	else:
		material.set_shader_parameter(&"weights", ImageTexture.create_from_image(image))


# [bones, weights, influences per vertex] of a mesh surface, read once.
func _surface_skin(mesh: Mesh, surface: int) -> Array:
	if not mesh in _skin_data:
		_skin_data[mesh] = {}
	var surfaces: Dictionary = _skin_data[mesh]
	if not surface in surfaces:
		var arrays := mesh.surface_get_arrays(surface)
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else []
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else []
		var vertices: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		surfaces[surface] = [bones, weights, bones.size() / vertices if vertices > 0 else 0]
	return surfaces[surface]


func _meshes() -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	if _character == null or not is_instance_valid(_character):
		return meshes
	for node in _character.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.mesh and not "Grooms" in str(_character.get_path_to(instance)).split("/"):
			meshes.append(instance)
	return meshes


# Surfaces the looks leave alone: see-through ones (lashes, eye shells, cut-outs), which would turn into solid sheets
# or a mesh of tiny cards, and ones a studio has hidden.
static func _keep(material: Material) -> bool:
	if material == null:
		return false
	if material.has_meta(&"godna_hidden"):
		return true
	if material is BaseMaterial3D:
		return (material as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
	var shader := (material as ShaderMaterial).shader if material is ShaderMaterial else null
	if shader == null:
		return false
	# GoDNA's own see-through shaders by file; others by whether the code writes ALPHA.
	var file := shader.resource_path.get_file()
	if file.begins_with("hair") or file.ends_with("_masked.gdshader") or file.begins_with("eyelash") \
			or file.begins_with("eye_occlusion") or file.begins_with("eye_lacrimal"):
		return true
	if file.begins_with("skin") or file.begins_with("eye") or file.begins_with("cloth") or file.begins_with("teeth"):
		return false
	return "ALPHA" in shader.code
