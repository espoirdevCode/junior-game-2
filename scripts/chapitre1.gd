# Chapitre 1 : « Le réveil ». Réutilise le décor de niveau.gd.
extends "res://scripts/niveau.gd"

# Positions des personnages et des objets.
const POINTS := {
	"Chemise": [Vector3(3.2, 0.66, -1.9), Color("9fd3e6")],
	"Maman": [Vector3(-2.5, 0, -2), Color("e8c21f")],
	"Seau": [Vector3(-4, 0.2, 2), Color("3a6ea5")],
	"Sarah": [Vector3(2.8, 0, 1.8), Color("d6548a")],
	"Papa": [Vector3(-0.3, 0, -2.8), Color("4f5d3a")],
}
# [objectif, cible, répliques]
const ETAPES := [
	["Mets ta chemise", "Chemise", ["Maman : Junior ! Debout, ou je viens avec le seau d’eau !", "Junior : Je suis debout !"]],
	["Va voir Maman", "Maman", ["Maman : Ta chemise est à l’envers, monsieur le savant.", "Junior : C’est la mode, Maman.", "Maman : La mode va aller me chercher de l’eau."]],
	["Prends le seau", "Seau", ["Junior : Toujours moi…"]],
	["Rapporte l’eau à Maman", "Maman", ["Maman : Merci, mon fils. Va voir ta sœur, elle t’attend."]],
	["Parle à Sarah", "Sarah", ["Sarah : Grand frère, regarde ! C’est nous quatre.", "Junior : Pourquoi je suis si grand ?", "Sarah : Parce que tu es mon grand frère. Tu m’aides ce soir ?", "Junior : Promis."]],
	["Parle à Papa avant de partir", "Papa", ["Papa : Tiens, pour le transport.", "Junior : Merci, Papa.", "Papa : Choisis bien tes amis."]],
]

var _etape := 0
var _ligne := -1  # -1 : aucun dialogue ouvert
var _objectif: Label
var _dialogue: Label
var _fleche: Label3D


var _objets := {}
var _main: BoneAttachment3D
var _cinema := true
var _passer := false
var _camera: Camera3D


func _ready() -> void:
	_ciel_et_lumiere()
	_maison_interieur()
	_personnages()
	_aide()
	_cinematique()


func _maison_interieur() -> void:
	_bloc(Vector3(0, -0.2, 0), Vector3(11, 0.2, 8), Color("8a5a3c"))
	_bloc(Vector3(0, 0, -4), Vector3(11, 2.8, 0.2), Color("d9a566"))
	for x in [-5.5, 5.5]:
		_bloc(Vector3(x, 0, 0), Vector3(0.2, 2.8, 8), Color("c98f5a"))
	var devant := StaticBody3D.new()  # mur invisible côté caméra
	devant.position = Vector3(0, 1.4, 4)
	add_child(devant)
	_forme(devant, Vector3(11, 2.8, 0.2))
	var lit := Node3D.new()
	lit.name = "LitJunior"
	lit.position = Vector3(3.8, 0, -2.7)
	lit.add_to_group("lit")
	add_child(lit)
	_bloc(Vector3.ZERO, Vector3(2, 0.5, 2.2), Color("6b4a32"), lit)
	_visuel(lit, Vector3(0, 0.56, 0), Vector3(1.9, 0.12, 2.1), Color("e9e2d0"))
	_visuel(self, Vector3(1.6, 1.6, -3.88), Vector3(1.2, 0.9, 0.05), Color("8cc4e8"))  # fenêtre
	_visuel(self, Vector3(-3.8, 1.05, -3.88), Vector3(1.1, 2.1, 0.05), Color("4a2d18"))  # porte
	_bloc(Vector3(0.2, 0, -0.6), Vector3(1.4, 0.75, 0.8), Color("7a4a24"))  # table
	_visuel(self, Vector3(0.5, 0.87, -0.6), Vector3(0.4, 0.24, 0.18), Color("333333"))  # radio
	_chaise(Vector3(-1, 0, -0.6), PI / 2)
	_chaise(Vector3(1.4, 0, -0.6), -PI / 2)


func _chaise(place: Vector3, angle: float) -> void:
	var chaise := Node3D.new()
	chaise.position = place
	chaise.rotation.y = angle
	chaise.add_to_group("chaise")
	add_child(chaise)
	_visuel(chaise, Vector3(0, 0.42, 0), Vector3(0.45, 0.07, 0.45), Color("a9713d"))
	_visuel(chaise, Vector3(0, 0.75, -0.2), Vector3(0.45, 0.6, 0.06), Color("a9713d"))
	for x in [-0.18, 0.18]:
		for z in [-0.18, 0.18]:
			_visuel(chaise, Vector3(x, 0.2, z), Vector3(0.06, 0.4, 0.06), Color("6b4a32"))


func _objet(taille: Vector3, couleur: Color, place: Vector3) -> Node3D:
	var objet := Node3D.new()
	objet.position = place
	add_child(objet)
	_visuel(objet, Vector3.ZERO, taille, couleur)
	return objet


func _personnages() -> void:
	_junior = load("res://scenes/characters/junior.tscn").instantiate()
	add_child(_junior)
	var squelette: Skeleton3D = _junior.body.find_children("*", "Skeleton3D", true, false)[0]
	_main = BoneAttachment3D.new()
	squelette.add_child(_main)
	for i in squelette.get_bone_count():
		if squelette.get_bone_name(i).ends_with("_RightHand"):
			_main.bone_name = squelette.get_bone_name(i)
	for nom: String in POINTS:
		var base: Vector3 = POINTS[nom][0]
		var couleur: Color = POINTS[nom][1]
		if nom == "Chemise":
			_objets[nom] = _objet(Vector3(0.45, 0.08, 0.35), couleur, base)
		elif nom == "Seau":
			_objets[nom] = _objet(Vector3(0.28, 0.32, 0.28), couleur, base)
		else:
			# Silhouette provisoire, en attendant le vrai modèle.
			var capsule := CapsuleMesh.new()
			capsule.radius = 0.25
			capsule.height = 1.1 if nom == "Sarah" else 1.7
			_visuel(self, base + Vector3(0, capsule.height / 2, 0), Vector3.ONE, couleur, capsule)
			var etiquette := Label3D.new()
			etiquette.text = nom
			etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			etiquette.position = base + Vector3(0, capsule.height + 0.2, 0)
			add_child(etiquette)


func _prendre(objet: Node3D) -> void:
	objet.reparent(_main)
	objet.position = Vector3.ZERO


func _attendre(secondes: float) -> void:
	var fin := Time.get_ticks_msec() + int(secondes * 1000)
	while Time.get_ticks_msec() < fin and not _passer:
		await get_tree().process_frame


func _plan(de: Vector3, vers: Vector3, regard: Vector3, replique: String, duree: float) -> void:
	_dialogue.text = replique
	_camera.position = de
	_camera.look_at(regard)
	create_tween().tween_property(_camera, "position", vers, duree)
	await _attendre(duree)


func _cinematique() -> void:
	_bloquer(true)
	_fleche.hide()
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.make_current()
	var anim: AnimationPlayer = _junior.animator
	_junior.position = Vector3(3.8, 0.62, -2.4)
	anim.play("death", 0.0)  # fin de l'animation : allongé
	anim.seek(anim.current_animation_length, true)
	anim.pause()
	_objectif.text = "Brazzaville, 6 h du matin   (Entrée : passer)"
	await _plan(Vector3(-4, 2.6, 3.5), Vector3(-2, 2.2, 2.5), Vector3(0, 0.8, -1.5), "Le coq chante. La maison s’éveille.", 4.0)
	await _plan(Vector3(-0.5, 1.6, 0), Vector3(-1.2, 1.5, -0.4), Vector3(-2.5, 1.2, -2), "Maman : Junior ! Debout, ou je viens avec le seau d’eau !", 4.0)
	anim.play_backwards("death")
	await _plan(Vector3(1.2, 1.8, -0.2), Vector3(2, 1.7, -0.8), Vector3(3.8, 0.9, -2.4), "Junior : Je suis debout, je suis debout…", 3.5)
	_junior.position = Vector3(2.6, 0, -1.2)
	_junior.body.rotation.y = 0.0
	anim.play("idle")
	_cinema = false
	_dialogue.text = ""
	(_junior.get_node("Camera3D") as Camera3D).make_current()
	_bloquer(false)
	_fleche.show()


func _aide() -> void:
	var calque := CanvasLayer.new()
	add_child(calque)
	_objectif = _texte(calque, Control.PRESET_TOP_WIDE)
	_dialogue = _texte(calque, Control.PRESET_BOTTOM_WIDE)
	var boutons := HBoxContainer.new()  # pour le téléphone
	calque.add_child(boutons)
	for b in [["Action (E)", _interagir], ["S’asseoir (C)", func(): if not _cinema and _ligne < 0: _junior._asseoir()], ["Dormir (L)", func(): if not _cinema and _ligne < 0: _junior._dormir()]]:
		var bouton := Button.new()
		bouton.text = b[0]
		bouton.focus_mode = Control.FOCUS_NONE
		bouton.custom_minimum_size = Vector2(140, 64)
		bouton.pressed.connect(b[1])
		boutons.add_child(bouton)
	boutons.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_fleche = Label3D.new()
	_fleche.text = "▼"
	_fleche.font_size = 96
	_fleche.modulate = Color.YELLOW
	_fleche.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(_fleche)


func _texte(calque: CanvasLayer, place: Control.LayoutPreset) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 26)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	calque.add_child(label)
	label.set_anchors_and_offsets_preset(place, Control.PRESET_MODE_MINSIZE, 24)
	if place == Control.PRESET_BOTTOM_WIDE:
		label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return label


func _pres_de_la_cible() -> bool:
	var ecart: Vector3 = _junior.position - POINTS[ETAPES[_etape][1]][0]
	return Vector2(ecart.x, ecart.z).length() < 1.6


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	if _cinema and event.physical_keycode == KEY_ENTER:
		_passer = true
	elif event.physical_keycode in [KEY_E, KEY_ENTER]:
		_interagir()


func _interagir() -> void:
	if _cinema or _junior.action in ["sit", "ground", "turn"] or _etape >= ETAPES.size() or (_ligne < 0 and not _pres_de_la_cible()):
		return
	var repliques: Array = ETAPES[_etape][2]
	_ligne += 1
	if _ligne == 0:
		_bloquer(true)
		_geste(_etape)
	if _ligne < repliques.size():
		_dialogue.text = repliques[_ligne] + "  ▶"
		return
	_ligne = -1
	if _etape == 0:
		_objets["Chemise"].hide()  # Junior l'a enfilée
	_etape += 1
	_dialogue.text = ""
	_bloquer(false)


# Le geste qui accompagne chaque étape.
func _geste(etape: int) -> void:
	if etape in [0, 2]:
		_junior.play_action("pickup")
		await get_tree().create_timer(0.4).timeout
		_prendre(_objets[ETAPES[etape][1]])
	elif etape == 3:
		_junior.play_action("interact")
		await get_tree().create_timer(0.4).timeout
		_objets["Seau"].reparent(self)
		_objets["Seau"].position = POINTS["Maman"][0] + Vector3(0.45, 0.16, 0)
	elif etape in [4, 5]:
		# Sarah donne le dessin, Papa donne le billet.
		var cadeau := _objet(Vector3(0.22, 0.01, 0.16), Color("f5f1e3") if etape == 4 else Color("6fae6a"), Vector3.ZERO)
		_junior.play_action("interact")
		await get_tree().create_timer(0.4).timeout
		_prendre(cadeau)
		await get_tree().create_timer(2.0).timeout
		cadeau.queue_free()  # rangé dans la poche


# Junior ne bouge pas pendant qu'on parle.
func _bloquer(oui: bool) -> void:
	_junior.velocity = Vector3.ZERO
	_junior.set_physics_process(not oui)
	_junior.set_process_unhandled_key_input(not oui)
	_junior.action = ""
	if oui:
		_junior.animator.play("idle")


func _process(_delta: float) -> void:
	if _cinema:
		return
	if _etape >= ETAPES.size():
		_fleche.hide()
		_objectif.text = "Fin du chapitre 1\n« Choisis bien tes amis. »"
	else:
		_fleche.position = POINTS[ETAPES[_etape][1]][0] + Vector3(0, 2.2, 0)
		_objectif.text = "Objectif : " + ETAPES[_etape][0]
	if _ligne >= 0:
		return
	if _etape < ETAPES.size() and _pres_de_la_cible():
		_dialogue.text = "Appuie sur E"
	elif _junior.action in ["sit", "ground"]:
		_dialogue.text = "C : se relever"
	elif _junior.lit_proche() != null:
		_dialogue.text = "L : s’allonger / se réveiller"
	elif _junior.chaise_proche() != null:
		_dialogue.text = "C : s’asseoir sur la chaise"
	else:
		_dialogue.text = ""
