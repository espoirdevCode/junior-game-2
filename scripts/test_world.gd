@tool
extends EditorScript

const JUNIOR_SCENE_PATH := "res://scenes/characters/junior.tscn"
const OUTPUT_PATH := "res://scenes/world/quartier.tscn"

const GROUND_SIZE := Vector3(120.0, 1.0, 120.0)
const ROAD_COLOR := Color(0.12, 0.13, 0.14)
const SIDEWALK_COLOR := Color(0.48, 0.46, 0.41)
const GROUND_COLOR := Color(0.48, 0.39, 0.27)


func _run() -> void:
	var junior_packed := load(JUNIOR_SCENE_PATH) as PackedScene
	if junior_packed == null:
		push_error("Scène Junior introuvable ou invalide : " + JUNIOR_SCENE_PATH)
		return

	var root := Node3D.new()
	root.name = "Quartier"

	_build_environment(root)
	_build_ground(root)
	_build_roads(root)
	_build_buildings(root)

	var junior := junior_packed.instantiate() as Node3D
	if junior == null:
		root.free()
		push_error("Impossible d'instancier Junior.")
		return

	junior.name = "Junior"
	junior.position = Vector3(0.0, 0.0, 8.0)
	root.add_child(junior)
	junior.owner = root
	_set_owner_recursive(junior, root)

	var packed := PackedScene.new()
	var pack_error := packed.pack(root)
	root.free()
	if pack_error != OK:
		push_error("Préparation de quartier.tscn échouée : " + error_string(pack_error))
		return

	var save_error := ResourceSaver.save(packed, OUTPUT_PATH)
	if save_error != OK:
		push_error("Sauvegarde de quartier.tscn échouée : " + error_string(save_error))
		return

	EditorInterface.get_resource_filesystem().scan()
	print("Quartier généré : ", OUTPUT_PATH)


func _build_environment(root: Node3D) -> void:
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.72, 0.69, 0.62)
	environment.ambient_light_energy = 0.8
	world.environment = environment
	root.add_child(world)
	world.owner = root

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	root.add_child(sun)
	sun.owner = root


func _build_ground(root: Node3D) -> void:
	_add_box(root, "Terrain", GROUND_SIZE, Vector3(0.0, -0.55, 0.0), GROUND_COLOR, true)


func _build_roads(root: Node3D) -> void:
	# Axe principal et rue transversale.
	_add_box(root, "Route_Principale", Vector3(120.0, 0.12, 12.0), Vector3(0.0, 0.02, 0.0), ROAD_COLOR, true)
	_add_box(root, "Route_Transversale", Vector3(12.0, 0.12, 120.0), Vector3(-30.0, 0.025, 0.0), ROAD_COLOR, true)

	# Trottoirs de part et d'autre de la route principale.
	for side in [-1.0, 1.0]:
		_add_box(root, "Trottoir_" + str(side), Vector3(120.0, 0.22, 2.4), Vector3(0.0, 0.14, side * 7.2), SIDEWALK_COLOR, true)

	# Marquages axiaux et passages piétons.
	for x in range(-54, 55, 8):
		_add_box(root, "Ligne_Route_" + str(x), Vector3(3.2, 0.025, 0.16), Vector3(float(x), 0.095, 0.0), Color(0.88, 0.82, 0.65), false)

	for stripe in range(6):
		_add_box(root, "Passage_Pieton_" + str(stripe), Vector3(0.75, 0.03, 5.0), Vector3(-22.0 + float(stripe) * 1.45, 0.105, 0.0), Color(0.88, 0.86, 0.78), false)


func _build_buildings(root: Node3D) -> void:
	var positions: Array[Vector3] = [
		Vector3(-20.0, 0.0, 19.0),
		Vector3(5.0, 0.0, 20.0),
		Vector3(31.0, 0.0, 20.0),
		Vector3(-20.0, 0.0, -20.0),
		Vector3(5.0, 0.0, -20.0),
		Vector3(31.0, 0.0, -20.0),
		Vector3(-49.0, 0.0, 20.0),
		Vector3(-49.0, 0.0, -20.0)
	]
	var colors: Array[Color] = [
		Color(0.68, 0.48, 0.32),
		Color(0.78, 0.68, 0.52),
		Color(0.57, 0.39, 0.29),
		Color(0.72, 0.62, 0.48)
	]

	for i in range(positions.size()):
		var position := positions[i]
		var width := 15.0 if i % 2 == 0 else 18.0
		var depth := 12.0
		var height := 7.0 if i % 3 == 0 else 9.0
		var color := colors[i % colors.size()]
		_build_building(root, "Maison_" + str(i + 1), position, Vector3(width, height, depth), color)


func _build_building(root: Node3D, building_name: String, center: Vector3, size: Vector3, wall_color: Color) -> void:
	var body := StaticBody3D.new()
	body.name = building_name
	body.position = center + Vector3(0.0, size.y * 0.5, 0.0)
	root.add_child(body)
	body.owner = root

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Facade"
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = wall_color
	material.roughness = 0.95
	mesh_instance.material_override = material
	body.add_child(mesh_instance)
	mesh_instance.owner = root

	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	collision.owner = root

	# Porte et fenêtres visibles sur la façade tournée vers la rue.
	_add_detail_box(body, "Porte", Vector3(1.5, 2.5, 0.12), Vector3(0.0, -size.y * 0.5 + 1.25, size.z * 0.5 + 0.07), Color(0.24, 0.15, 0.10))
	for window_index in range(3):
		var window_x := (float(window_index) - 1.0) * (size.x * 0.28)
		_add_detail_box(body, "Fenetre_" + str(window_index + 1), Vector3(2.0, 1.6, 0.12), Vector3(window_x, 0.5, size.z * 0.5 + 0.07), Color(0.16, 0.28, 0.32))


func _add_detail_box(parent: Node3D, node_name: String, size: Vector3, local_position: Vector3, color: Color) -> void:
	var visual := MeshInstance3D.new()
	visual.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	visual.material_override = material
	visual.position = local_position
	parent.add_child(visual)
	visual.owner = parent.owner


func _add_box(parent: Node3D, node_name: String, size: Vector3, position: Vector3, color: Color, with_collision: bool) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = position
	parent.add_child(body)
	body.owner = parent

	var visual := MeshInstance3D.new()
	visual.name = "Visual"
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	visual.material_override = material
	body.add_child(visual)
	visual.owner = parent

	if with_collision:
		var collision := CollisionShape3D.new()
		collision.name = "Collision"
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		body.add_child(collision)
		collision.owner = parent


func _set_owner_recursive(node: Node, scene_root: Node) -> void:
	for child in node.get_children():
		child.owner = scene_root
		_set_owner_recursive(child, scene_root)
