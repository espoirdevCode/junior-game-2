extends CharacterBody3D

const Animator = preload("res://scripts/mixamo_animator.gd")
const ACTIONS := {KEY_F: "fight", KEY_T: "talk", KEY_C: "sit", KEY_E: "turn_right", KEY_K: "death"}

@export var walk_speed: float = 1.6
@export var run_speed: float = 4.0
@export var jump_velocity: float = 4.5
@export var acceleration: float = 14.0
@export var rotation_speed: float = 10.0

var touch_direction := Vector2.ZERO
var touch_jump_requested := false
var animator: AnimationPlayer
var action := ""  # action en cours (combat, assis...), vide si libre

@onready var body: Node3D = $CorpsJunior


func _ready() -> void:
	_fix_materials()
	animator = Animator.new()
	var sources := {
		"idle": Animator.JUNIOR % "Idle",
		"walk": Animator.JUNIOR % "Walking",
		"run": Animator.JUNIOR % "Running",
		"jump": Animator.JUNIOR % "Running_Jump",
		"turn_right": Animator.JUNIOR % "Right_Turn",
		"talk": Animator.COMMON % "Talking",
		"fight": Animator.COMMON % "Fight",
		"death": Animator.COMMON % "Death",
		"sit": Animator.COMMON % "Stand_To_Sit",
		"stand": Animator.COMMON % "Sit_To_Stand",
	}
	animator.setup(body, sources)
	animator.animation_finished.connect(_on_animation_finished)


# Le FBX de Junior est importé en transparence, ce qui abîme son visage.
func _fix_materials() -> void:
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(i).duplicate() as BaseMaterial3D
			# Les cheveux gardent leur transparence.
			if not material.resource_name.to_lower().contains("hair"):
				material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			mesh.set_surface_override_material(i, material)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or not ACTIONS.has(event.physical_keycode):
		return
	var wanted: String = ACTIONS[event.physical_keycode]
	if action == "sit" and wanted == "sit":
		play_action("stand")
	elif action == "" and is_on_floor():
		play_action(wanted)


func play_action(animation_name: String) -> void:
	if animator.has_animation(animation_name):
		action = animation_name
		animator.play(animation_name)


func _on_animation_finished(finished: StringName) -> void:
	if finished == &"turn_right":
		# L'animation pivote de 90° : on applique ce pivot au modèle.
		body.rotation.y -= PI / 2.0
		animator.play("idle", 0.0)
	if finished != &"sit" and finished != &"death":  # ces poses restent jusqu’à une nouvelle commande
		action = ""


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	var input := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	# Touches physiques : WASD sur QWERTY, ZQSD sur AZERTY.
	var keys := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	if keys != Vector2.ZERO:
		input = keys.normalized()
	if touch_direction.length() > 0.1:
		input = touch_direction

	var jump := Input.is_action_just_pressed("ui_accept") or touch_jump_requested
	touch_jump_requested = false

	# Bouger ou sauter interrompt combat, discussion et mort (pas le fait d'être assis).
	if action in ["fight", "talk", "death", "turn_right"] and (input != Vector2.ZERO or jump):
		action = ""
	if action != "":
		input = Vector2.ZERO
		jump = false

	if jump and is_on_floor():
		velocity.y = jump_velocity

	var direction := Vector3(input.x, 0.0, input.y)
	var speed := run_speed if Input.is_key_pressed(KEY_SHIFT) else walk_speed
	var target := direction * speed
	velocity.x = move_toward(velocity.x, target.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target.z, acceleration * delta)
	if direction != Vector3.ZERO:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(direction.x, direction.z), rotation_speed * delta)

	move_and_slide()
	if action == "":
		_update_motion(Vector2(velocity.x, velocity.z).length())


func _update_motion(speed: float) -> void:
	var wanted := "idle"
	if not is_on_floor():
		wanted = "jump"
	elif speed > 2.4:
		wanted = "run"
	elif speed > 0.15:
		wanted = "walk"
	if animator.assigned_animation != wanted:
		animator.play(wanted)


func set_touch_direction(value: Vector2) -> void:
	touch_direction = value.limit_length(1.0)


func request_touch_jump() -> void:
	touch_jump_requested = true
