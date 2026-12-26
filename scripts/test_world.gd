@tool
extends EditorScript

const JUNIOR_MODEL := "res://assets/characters/models/junior/junior-ado.fbx"
const JUNIOR_SCRIPT := "res://scripts/junior.gd"
const JUNIOR_SCENE_PATH := "res://scenes/characters/junior.tscn"
const TEST_WORLD_PATH := "res://scenes/world/test_world.tscn"


func _run() -> void:
	if not ResourceLoader.exists(JUNIOR_MODEL):
		push_error("Modèle Junior introuvable : " + JUNIOR_MODEL)
		return

	_make_directory("res://scenes/characters")
	_make_directory("res://scenes/world")

	var junior_scene := _build_junior_scene()
	if junior_scene == null:
		return
	var junior_error := ResourceSaver.save(junior_scene, JUNIOR_SCENE_PATH)
	if junior_error != OK:
		push_error("Sauvegarde de Junior échouée : " + error_string(junior_error))
		return

	var world_scene := _build_test_world(junior_scene)
	var world_error := ResourceSaver.save(world_scene, TEST_WORLD_PATH)
	if world_error != OK:
		push_error("Sauvegarde du monde échouée : " + error_string(world_error))
		return

	EditorInterface.get_resource_filesystem().scan()
	print("Scènes générées : ", JUNIOR_SCENE_PATH, " et ", TEST_WORLD_PATH)


func _build_junior_scene() -> PackedScene:
	var root := CharacterBody3D.new()
	root.name = "Junior"
	root.set_script(load(JUNIOR_SCRIPT))
	root.position = Vector3(0.0, 0.75, 0.0)
	root.floor_max_angle = deg_to_rad(50.0)

	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.25
	capsule.height = 1.4
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = capsule
	root.add_child(collision)
	collision.owner = root

	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.position = Vector3(0.0, 2.2, 4.5)
	camera.rotation_degrees.x = -20.0
	camera.current = true
	root.add_child(camera)
	camera.owner = root

	var model_scene := load(JUNIOR_MODEL) as PackedScene
	if model_scene == null:
		root.free()
		push_error("Le FBX Junior n'est pas importé comme PackedScene.")
		return null
	var model := model_scene.instantiate() as Node3D
	if model == null:
		root.free()
		push_error("Impossible d'instancier le modèle Junior.")
		return null

	model.name = "CorpsJunior"
	model.position = Vector3(0.0, -0.7, 0.0)
	model.rotation_degrees.y = 180.0
	model.scale = Vector3.ONE * 0.5
	root.add_child(model)
	model.owner = root
	_set_owner_recursive(model, root)

	var packed := PackedScene.new()
	var pack_error := packed.pack(root)
	root.free()
	if pack_error != OK:
		push_error("Préparation de junior.tscn échouée : " + error_string(pack_error))
		return null
	return packed


func _build_test_world(junior_scene: PackedScene) -> PackedScene:
	var root := Node3D.new()
	root.name = "TestWorld"

	var environment_node := WorldEnvironment.new()
	environment_node.name = "WorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.55, 0.72, 0.86)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.65, 0.65, 0.65)
	environment_node.environment = environment
	root.add_child(environment_node)
	environment_node.owner = root

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	sun.shadow_enabled = true
	root.add_child(sun)
	sun.owner = root

	var ground := StaticBody3D.new()
	ground.name = "Ground"
	root.add_child(ground)
	ground.owner = root

	var ground_mesh := MeshInstance3D.new()
	ground_mesh.name = "GroundVisual"
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(40.0, 0.2, 40.0)
	ground_mesh.mesh = box_mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.34, 0.42, 0.31)
	ground_mesh.material_override = material
	ground_mesh.position.y = -0.1
	ground.add_child(ground_mesh)
	ground_mesh.owner = root

	var ground_collision := CollisionShape3D.new()
	ground_collision.name = "GroundCollision"
	var ground_shape := BoxShape3D.new()
	ground_shape.size = Vector3(40.0, 0.2, 40.0)
	ground_collision.shape = ground_shape
	ground_collision.position.y = -0.1
	ground.add_child(ground_collision)
	ground_collision.owner = root

	var junior := junior_scene.instantiate()
	junior.name = "Junior"
	junior.position = Vector3(0.0, 0.75, 0.0)
	root.add_child(junior)
	_set_owner_recursive(junior, root)

	var packed := PackedScene.new()
	var pack_error := packed.pack(root)
	root.free()
	if pack_error != OK:
		push_error("Préparation de test_world.tscn échouée : " + error_string(pack_error))
		return null
	return packed


func _make_directory(path: String) -> void:
	var absolute_path := ProjectSettings.globalize_path(path)
	var error := DirAccess.make_dir_recursive_absolute(absolute_path)
	if error != OK and error != ERR_ALREADY_EXISTS:
		push_error("Création du dossier impossible " + path + " : " + error_string(error))


func _set_owner_recursive(node: Node, scene_root: Node) -> void:
	for child in node.get_children():
		child.owner = scene_root
		_set_owner_recursive(child, scene_root)
