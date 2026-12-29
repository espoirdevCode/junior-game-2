# Tout le décor et les personnages se règlent ici.
# Position : Vector3(gauche/droite, hauteur, avant/arrière). Négatif en z = devant Junior.
@tool
extends Node3D

# [nom, modèle, taille, position, distance de marche (0 = immobile)]
const PERSONNAGES := [
	["Kevin", "res://assets/characters/models/friends/kevin.fbx", 0.96, Vector3(-2.2, 0, -0.5), 0.0],
	["Remy", "res://assets/characters/models/friends/remy.fbx", 0.455, Vector3(2.5, 0, 1.2), 5.0],
]
# [position, taille (largeur, hauteur, profondeur), couleur des murs, orientation en degrés]
const MAISONS := [
	[Vector3(-6, 0, -13), Vector3(5, 3, 4), Color("d9a566"), 0.0],
	[Vector3(2, 0, -14), Vector3(6, 3, 4), Color("7fa7a0"), 0.0],
	[Vector3(-11, 0, -3), Vector3(5, 3, 4), Color("c9775a"), 90.0],
	[Vector3(12, 0, -5), Vector3(5, 3, 4), Color("e3cf8f"), -90.0],
]
# [position du bas, taille, couleur]
const OBSTACLES := [
	[Vector3(0, 0, -4), Vector3(2.5, 0.4, 0.3), Color("8c857a")],
	[Vector3(0, 0, -7), Vector3(2.5, 0.6, 0.3), Color("8c857a")],
	[Vector3(-3, 0, -3), Vector3(0.7, 0.7, 0.7), Color("73471f")],
	[Vector3(-3.9, 0, -3.2), Vector3(0.9, 0.9, 0.9), Color("805224")],
	[Vector3(4, 0, -5), Vector3(2, 1, 2), Color("99948a")],  # plateforme
	[Vector3(-7, 0, -7), Vector3(0.3, 1.6, 5), Color("bf9e6b")],  # clôture
]
const COMMANDES := "ZQSD / flèches : marcher\nMaj + direction : courir\nEspace : sauter\nF : combattre    T : parler\nC : s’asseoir / se relever\nK : tomber    R : réparer\nG : ramasser    V : danser"

var _junior: CharacterBody3D
var _info: Label


func _ready() -> void:
	_ciel_et_lumiere()
	_bloc(Vector3(0, -0.2, 0), Vector3(40, 0.2, 40), Color("9e6b47"))
	for m in MAISONS:
		_maison(m[0], m[1], m[2], m[3])
	for o in OBSTACLES:
		_bloc(o[0], o[1], o[2])
	_escalier(Vector3(4, 0, -2))
	_personnages()
	if not Engine.is_editor_hint():
		_aide()


func _ciel_et_lumiere() -> void:
	var monde := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("8cb8db")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("a6a6a6")
	monde.environment = e
	add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50, -30, 0)
	soleil.shadow_enabled = true
	add_child(soleil)


# Un bloc solide posé sur sa base.
func _bloc(base: Vector3, taille: Vector3, couleur: Color, parent: Node3D = self) -> void:
	var corps := StaticBody3D.new()
	corps.position = base + Vector3(0, taille.y / 2, 0)
	parent.add_child(corps)
	_forme(corps, taille)
	_visuel(corps, Vector3.ZERO, taille, couleur)


func _forme(corps: StaticBody3D, taille: Vector3, position_locale := Vector3.ZERO) -> void:
	var collision := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	collision.shape = boite
	collision.position = position_locale
	corps.add_child(collision)


func _visuel(parent: Node3D, position_locale: Vector3, taille: Vector3, couleur: Color, mesh: PrimitiveMesh = null) -> void:
	var visuel := MeshInstance3D.new()
	if mesh == null:
		mesh = BoxMesh.new()
		mesh.size = taille
	visuel.mesh = mesh
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = couleur
	visuel.material_override = matiere
	visuel.position = position_locale
	parent.add_child(visuel)


func _maison(base: Vector3, taille: Vector3, couleur: Color, angle: float) -> void:
	var maison := Node3D.new()
	maison.position = base
	maison.rotation_degrees.y = angle
	add_child(maison)
	_bloc(Vector3.ZERO, taille, couleur, maison)
	var toit := PrismMesh.new()  # toit en tôle
	toit.size = Vector3(taille.x + 0.6, 1.3, taille.z + 0.6)
	_visuel(maison, Vector3(0, taille.y + 0.65, 0), toit.size, Color("8a3b2e"), toit)
	var facade := taille.z / 2 + 0.03
	_visuel(maison, Vector3(0, 1.05, facade), Vector3(1.1, 2.1, 0.06), Color("4a2d18"))
	for cote in [-1.0, 1.0]:
		_visuel(maison, Vector3(cote * taille.x * 0.3, 1.6, facade), Vector3(1.0, 0.9, 0.06), Color("2b4a57"))


func _escalier(pied: Vector3) -> void:
	for i in 5:
		var hauteur := 0.2 * (i + 1)
		_visuel(self, pied + Vector3(0, hauteur / 2, -0.2 - 0.4 * i), Vector3(2, hauteur, 0.4), Color("99948a"))
	# Collision en pente : Junior monte sans buter sur les marches.
	var pente := StaticBody3D.new()
	pente.position = pied + Vector3(0, 0.5, -1.0)
	pente.rotation.x = atan2(1.0, 2.0)
	add_child(pente)
	_forme(pente, Vector3(2, 0.2, sqrt(5.0)), Vector3(0, -0.09, 0))


func _personnages() -> void:
	_junior = load("res://scenes/characters/junior.tscn").instantiate()
	add_child(_junior)
	for p in PERSONNAGES:
		var personnage: Node3D
		if Engine.is_editor_hint():
			# Aperçu immobile dans l’éditeur.
			personnage = load(p[1]).instantiate()
			personnage.scale = Vector3.ONE * p[2]
		else:
			personnage = load("res://scenes/characters/npc.tscn").instantiate()
			personnage.model = load(p[1])
			personnage.height_scale = p[2]
			personnage.walk_distance = p[4]
		personnage.name = p[0]
		personnage.position = p[3]
		add_child(personnage)
		var etiquette := Label3D.new()
		etiquette.text = p[0]
		etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		etiquette.position.y = 2.05 / personnage.scale.y
		etiquette.scale = Vector3.ONE / personnage.scale.y
		personnage.add_child(etiquette)


func _aide() -> void:
	var calque := CanvasLayer.new()
	add_child(calque)
	_info = Label.new()
	_info.position = Vector2(16, 12)
	_info.add_theme_color_override("font_outline_color", Color.BLACK)
	_info.add_theme_constant_override("outline_size", 6)
	calque.add_child(_info)


func _process(_delta: float) -> void:
	if _info != null:
		_info.text = COMMANDES + "\n\nAnimation : " + _junior.animator.assigned_animation
