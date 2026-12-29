# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends Node3D
## A height ruler that stands next to the character. It measures the rest pose from the soles up, shoes included but
## not hair. Ticks every 10 cm, numbers every 50 cm, and it stays on the camera's right facing the camera.

const TICK := 0.1
const COLOR := Color(1.0, 0.85, 0.35)

var camera: Camera3D
## The character's height in meters (0 when nothing is measured).
var height := 0.0

var _box := AABB()
var _material: StandardMaterial3D


func _init() -> void:
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = COLOR
	visible = false


## Measures the character and rebuilds the ruler. Null clears it.
func measure(character: Node3D) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_box = AABB()
	height = 0.0
	if character == null:
		return
	var first := true
	for mesh: MeshInstance3D in character.find_children("*", "MeshInstance3D", true, false):
		if "Grooms" in str(character.get_path_to(mesh)).split("/"):
			continue
		var part := mesh.global_transform * mesh.get_aabb()
		_box = part if first else _box.merge(part)
		first = false
	if first:
		return
	height = _box.size.y
	_bar(Vector3(0.0, height * 0.5, 0.0), Vector3(0.012, height, 0.012))
	_bar(Vector3(-0.06, height, 0.0), Vector3(0.12, 0.006, 0.006)) # marker at the top of the head
	for i in int(height / TICK + 1e-4) + 1:
		var y := i * TICK
		var major := i % 5 == 0
		var length := 0.06 if major else 0.03
		_bar(Vector3(length * 0.5, y, 0.0), Vector3(length, 0.003, 0.003))
		if major and height - y > 0.08:
			_label("%.1f m" % y, Vector3(0.075, y, 0.0), 20, HORIZONTAL_ALIGNMENT_LEFT)
	var inches := roundi(height / 0.0254)
	_label("%.2f m  (%d' %d\")" % [height, inches / 12, inches % 12], Vector3(0.0, height + 0.05, 0.0), 30,
			HORIZONTAL_ALIGNMENT_CENTER)


func _process(_delta: float) -> void:
	if not visible or height <= 0.0 or not is_instance_valid(camera):
		return
	var right := camera.global_basis.x
	right.y = 0.0
	right = right.normalized() if right.length() > 1e-4 else Vector3.RIGHT
	# Just past the character's side, as seen from the camera.
	var reach := absf(right.x) * _box.size.x * 0.5 + absf(right.z) * _box.size.z * 0.5 + 0.12
	var center := _box.get_center()
	global_position = Vector3(center.x, _box.position.y, center.z) + right * reach
	global_basis = Basis(right, Vector3.UP, right.cross(Vector3.UP))


func _bar(at: Vector3, extent: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = extent
	box.material = _material
	var bar := MeshInstance3D.new()
	bar.mesh = box
	bar.position = at
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bar)


func _label(text: String, at: Vector3, font_size: int, align: HorizontalAlignment) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.font_size = font_size
	label.outline_size = 6
	label.pixel_size = 0.0012
	label.modulate = COLOR
	label.shaded = false
	label.double_sided = true
	label.horizontal_alignment = align
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)
