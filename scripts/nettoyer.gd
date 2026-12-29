# À lancer dans l'éditeur Godot : Fichier > Exécuter (Ctrl+Maj+X).
# Envoie à la corbeille les anciens fichiers devenus inutiles.
@tool
extends EditorScript

const UNUSED := [
	"res://assets/characters/animations",
	"res://scripts/junior_animation.gd",
	"res://scripts/junior_animation.gd.uid",
	"res://Unity",
	"res://Unreal Engine",
	"res://Preview.png",
	"res://Preview.png.import",
	"res://Unity_Setup.png",
	"res://Unity_Setup.png.import",
	"res://UnrealEngine_Setup.png",
	"res://UnrealEngine_Setup.png.import",
]


func _run() -> void:
	for path: String in UNUSED:
		var full := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(full) or DirAccess.dir_exists_absolute(full):
			var error := OS.move_to_trash(full)
			print(path, " : ", error_string(error))
	EditorInterface.get_resource_filesystem().scan()
