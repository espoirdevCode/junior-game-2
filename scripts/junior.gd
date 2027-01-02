extends CharacterBody3D

const Animator = preload("res://scripts/mixamo_animator.gd")
const ACTIONS := {KEY_F: "fight", KEY_T: "talk", KEY_C: "sit", KEY_K: "death", KEY_L: "sleep", KEY_R: "fix", KEY_G: "pickup", KEY_V: "dance", KEY_X: "roll", KEY_H: "hit", KEY_P: "push", KEY_J: "jab"}

const RECUL := 0.35  # distance entre Junior et le centre de la chaise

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
@onready var collision: CollisionShape3D = $CollisionShape3D


func _ready() -> void:
	animator = Animator.new()
	var sources := {
		"idle": "Idle_Loop",
		"walk": "Walk_Formal_Loop",
		"run": "Jog_Fwd_Loop",
		"jump": "Jump_Loop",
		"talk": "Idle_Talking_Loop",
		"fight": "Punch_Cross",
		"death": "Death01",
		"sit": "Sitting_Enter",
		"sit_idle": "Sitting_Idle_Loop",
		"stand": "Sitting_Exit",
		"fix": "Fixing_Kneeling",
		"pickup": "PickUp_Table",
		"dance": "Dance_Loop",
		"ground": "Sitting_Idle_Loop",
		"crouch": "Crouch_Idle_Loop",
		"crouch_walk": "Crouch_Fwd_Loop",
		"sprint": "Sprint_Loop",
		"roll": "Roll",
		"hit": "Hit_Chest",
		"jab": "Punch_Jab",
		"push": "Push_Loop",
		"interact": "Interact",
		"sit_talk": "Sitting_Talking_Loop",
	}
	animator.setup(body, sources)
	animator.animation_finished.connect(_on_animation_finished)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or not ACTIONS.has(event.physical_keycode):
		return
	var wanted: String = ACTIONS[event.physical_keycode]
	if wanted == "sit":
		_asseoir()
	elif wanted == "sleep":
		_dormir()
	elif action in ["sit", "ground"]:
		if wanted == "talk" and action == "sit":
			animator.play("sit_talk")
	elif action == "" and is_on_floor():
		play_action(wanted)


# Chaise la plus proche (groupe "chaise", son axe Z indique l'avant).
func chaise_proche() -> Node3D:
	for chaise: Node3D in get_tree().get_nodes_in_group("chaise"):
		if Vector2(chaise.global_position.x - global_position.x, chaise.global_position.z - global_position.z).length() < 1.1:
			return chaise
	return null


func _asseoir() -> void:
	if action == "sit":
		play_action("stand")
	elif action == "ground":
		action = ""
	elif action == "" and is_on_floor():
		var chaise := chaise_proche()
		if chaise == null:
			action = "ground"
			animator.play("ground", 0.6)
			return
		# Junior se place devant le siège, se tourne, puis s'assoit.
		action = "turn"
		velocity = Vector3.ZERO
		var avant := chaise.global_basis.z
		var tween := create_tween().set_parallel()
		tween.tween_property(self, "global_position", chaise.global_position + avant * RECUL, 0.4)
		tween.tween_property(body, "rotation:y", lerp_angle(body.rotation.y, atan2(avant.x, avant.z), 1.0), 0.4)
		animator.play("walk")
		tween.chain().tween_callback(play_action.bind("sit"))


# Le lit est un objet du décor (groupe "lit"). L'animation Death01 est réutilisée provisoirement : sa pose finale est allongée.
func lit_proche() -> Node3D:
	for lit: Node3D in get_tree().get_nodes_in_group("lit"):
		if Vector2(lit.global_position.x - global_position.x, lit.global_position.z - global_position.z).length() < 1.5:
			return lit
	return null


func _dormir() -> void:
	if action == "sleep":
		action = "waking"
		animator.play_backwards("death")
		return
	if action != "" or not is_on_floor():
		return
	var lit := lit_proche()
	if lit == null:
		return
	velocity = Vector3.ZERO
	global_position = lit.global_position + Vector3(0, 0.62, 0.3)
	body.rotation.y = lit.global_rotation.y
	collision.set_deferred("disabled", true)
	set_physics_process(false)
	action = "sleep"
	animator.play("death")


func play_action(animation_name: String) -> void:
	if animator.has_animation(animation_name):
		action = animation_name
		animator.play(animation_name)


func _on_animation_finished(finished: StringName) -> void:
	if finished == &"death" and action == "sleep":
		animator.pause()
	elif finished == &"death" and action == "waking":
		action = ""
		collision.set_deferred("disabled", false)
		set_physics_process(true)
		animator.play("idle")
	elif finished == &"sit":
		animator.play("sit_idle")  # reste assis jusqu'à la touche C
	elif finished != &"death":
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
	if action in ["fight", "jab", "talk", "death", "fix", "pickup", "dance", "push", "interact"] and (input != Vector2.ZERO or jump):
		action = ""
	if action != "":
		input = Vector2.ZERO
		jump = false

	if jump and is_on_floor():
		velocity.y = jump_velocity

	var direction := Vector3(input.x, 0.0, input.y)
	var speed := run_speed if Input.is_key_pressed(KEY_SHIFT) else walk_speed
	if Input.is_physical_key_pressed(KEY_B):
		speed = run_speed * 1.5
	if Input.is_physical_key_pressed(KEY_CTRL):
		speed = walk_speed * 0.6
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
	elif Input.is_physical_key_pressed(KEY_CTRL):
		wanted = "crouch_walk" if speed > 0.15 else "crouch"
	elif speed > 4.6:
		wanted = "sprint"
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
