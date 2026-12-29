# Régénère scenes/world/test_world.tscn (écrase tes modifications de cette scène).
# Usage : godot --headless -s tools/build_test_world.gd
extends SceneTree

var world: Node3D


func _init() -> void:
	world = Node3D.new()
	world.name = "TestWorld"

	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.72, 0.86, 1)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.65, 0.65, 0.65, 1)
	_add(env, "WorldEnvironment")
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	_add(sun, "Sun")

	_box("Sol", Vector3(40, 0.2, 40), Vector3(0, -0.1, 0), Color(0.62, 0.42, 0.28))
	# Murets et caisses à franchir en sautant.
	_box("Muret_1", Vector3(2.5, 0.4, 0.3), Vector3(0, 0.2, -4), Color(0.55, 0.52, 0.48))
	_box("Muret_2", Vector3(2.5, 0.6, 0.3), Vector3(0, 0.3, -7), Color(0.55, 0.52, 0.48))
	_box("Caisse_1", Vector3(0.7, 0.7, 0.7), Vector3(-3, 0.35, -3), Color(0.45, 0.28, 0.12))
	_box("Caisse_2", Vector3(0.9, 0.9, 0.9), Vector3(-3.9, 0.45, -3.2), Color(0.5, 0.32, 0.14))
	# Escalier : marches visibles, collision en pente pour monter sans accroc.
	for i in 5:
		_visual(world, "Marche_%d" % i, Vector3(2, 0.2 * (i + 1), 0.4), Vector3(4, 0.1 * (i + 1), -2.2 - 0.4 * i), Color(0.6, 0.58, 0.54))
	var angle := atan2(1.0, 2.0)
	var stairs := _body("Escalier_Collision", Vector3(4, 0.5, -3.0), Vector3(angle, 0, 0))
	_shape(stairs, Vector3(2, 0.2, sqrt(5.0)), Vector3(0, -0.09, 0))
	_box("Plateforme", Vector3(2, 1, 2), Vector3(4, 0.5, -5.0), Color(0.6, 0.58, 0.54))
	_box("Rampe", Vector3(2, 0.2, 3.2), Vector3(7, 0.45, -5.0), Color(0.5, 0.48, 0.44), Vector3(0, 0, -0.3))
	_box("Mur", Vector3(0.4, 2.5, 6), Vector3(-7, 1.25, -5), Color(0.75, 0.62, 0.42))

	var junior: Node = load("res://scenes/characters/junior.tscn").instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	_add(junior, "Junior")

	_npc("Kevin", "res://assets/characters/models/friends/kevin.fbx", 0.96, Vector3(-2.2, 0, -0.5), 0.0)
	_npc("Remy", "res://assets/characters/models/friends/remy.fbx", 0.455, Vector3(2.5, 0, 1.2), 5.0)
	var old_man := "res://assets/characters/models/npc/old_man.fbx"
	if ResourceLoader.exists(old_man):
		_npc("Old_Man", old_man, 1.0, Vector3(-4.5, 0, 1.5), 3.0)

	var packed := PackedScene.new()
	packed.pack(world)
	print("Sauvegarde : ", error_string(ResourceSaver.save(packed, "res://scenes/world/test_world.tscn")))
	world.free()
	quit()


func _add(node: Node, node_name: String, parent: Node = world) -> void:
	node.name = node_name
	parent.add_child(node)
	node.owner = world


func _npc(node_name: String, path: String, size: float, position: Vector3, distance: float) -> void:
	var npc: Node3D = load("res://scenes/characters/npc.tscn").instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	npc.position = position
	npc.set("model", load(path))
	npc.set("height_scale", size)
	npc.set("walk_distance", distance)
	_add(npc, node_name)


func _body(node_name: String, position: Vector3, rotation: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = position
	body.rotation = rotation
	_add(body, node_name)
	return body


func _shape(body: StaticBody3D, size: Vector3, offset := Vector3.ZERO) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = BoxShape3D.new()
	collision.shape.size = size
	collision.position = offset
	_add(collision, "Collision", body)


func _visual(parent: Node, node_name: String, size: Vector3, position: Vector3, color: Color) -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = BoxMesh.new()
	visual.mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	visual.material_override = material
	visual.position = position
	_add(visual, node_name, parent)


func _box(node_name: String, size: Vector3, position: Vector3, color: Color, rotation := Vector3.ZERO) -> void:
	var body := _body(node_name, position, rotation)
	_visual(body, "Visuel", size, Vector3.ZERO, color)
	_shape(body, size)
