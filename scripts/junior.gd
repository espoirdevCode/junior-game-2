extends CharacterBody3D

const ANIMATION_CONTROLLER = preload("res://scripts/junior_animation.gd")

@export var walk_speed: float = 1.8
@export var run_speed: float = 4.0
@export var jump_velocity: float = 4.5
@export var acceleration: float = 14.0
@export var rotation_speed: float = 10.0

var touch_direction: Vector2 = Vector2.ZERO
var touch_jump_requested: bool = false
var corps_junior: Node3D
var animation_controller: Node


func _ready() -> void:
	corps_junior = get_node_or_null("CorpsJunior") as Node3D
	if corps_junior == null:
		push_error("Junior : le nœud CorpsJunior est introuvable.")
		set_physics_process(false)
		return

	animation_controller = ANIMATION_CONTROLLER.new()
	animation_controller.name = "AnimationController"
	add_child(animation_controller)
	animation_controller.call("setup", corps_junior)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	var jump_pressed := Input.is_action_just_pressed("ui_accept") or touch_jump_requested
	touch_jump_requested = false
	if jump_pressed and is_on_floor():
		velocity.y = jump_velocity

	var input_direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if touch_direction.length() > 0.1:
		input_direction = touch_direction

	var direction := Vector3(input_direction.x, 0.0, input_direction.y)
	direction = (global_basis * direction).normalized()
	var target_speed := run_speed if Input.is_key_pressed(KEY_SHIFT) else walk_speed

	if direction.length_squared() > 0.001:
		velocity.x = move_toward(velocity.x, direction.x * target_speed, acceleration * delta)
		velocity.z = move_toward(velocity.z, direction.z * target_speed, acceleration * delta)
		var target_angle := atan2(direction.x, direction.z)
		corps_junior.rotation.y = lerp_angle(corps_junior.rotation.y, target_angle, rotation_speed * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)

	move_and_slide()
	if animation_controller != null:
		animation_controller.call("update_motion", Vector2(velocity.x, velocity.z).length(), is_on_floor())


func set_touch_direction(value: Vector2) -> void:
	touch_direction = value.limit_length(1.0)


func request_touch_jump() -> void:
	touch_jump_requested = true


func play_action(animation_name: StringName) -> void:
	if animation_controller != null:
		animation_controller.call("play_action", animation_name)
