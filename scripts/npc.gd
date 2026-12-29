# PNJ : attend ou fait des allers-retours, et parle quand Junior s'approche.
extends CharacterBody3D

const Animator = preload("res://scripts/mixamo_animator.gd")

@export var model: PackedScene
@export var height_scale: float = 1.0
@export var walk_distance: float = 0.0  # 0 = reste sur place
@export var walk_axis := Vector3.RIGHT
@export var walk_speed: float = 1.2
@export var talk_distance: float = 2.0

var animator: AnimationPlayer
var body: Node3D
var _start: Vector3
var _direction := 1.0
var _pause := 0.0


func _ready() -> void:
	_start = global_position
	body = model.instantiate()
	body.scale = Vector3.ONE * height_scale
	add_child(body)
	animator = Animator.new()
	animator.setup(body, {
		"idle": Animator.COMMON % "Idle",
		"walk": Animator.COMMON % "Walking",
		"talk": Animator.COMMON % "Talking",
	})


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta
	velocity.x = 0.0
	velocity.z = 0.0
	var wanted := "idle"
	var junior := get_tree().get_first_node_in_group("junior") as Node3D

	if junior != null and global_position.distance_to(junior.global_position) < talk_distance:
		wanted = "talk"
		_face(junior.global_position - global_position, delta)
	elif walk_distance > 0.0:
		_pause -= delta
		if _pause <= 0.0:
			wanted = "walk"
			var heading := walk_axis.normalized() * _direction
			velocity.x = heading.x * walk_speed
			velocity.z = heading.z * walk_speed
			_face(heading, delta)
			if (global_position - _start).dot(heading) >= walk_distance * 0.5:
				_direction = -_direction
				_pause = 2.0

	move_and_slide()
	if animator.assigned_animation != wanted:
		animator.play(wanted)


func _face(direction: Vector3, delta: float) -> void:
	body.rotation.y = lerp_angle(body.rotation.y, atan2(direction.x, direction.z), 8.0 * delta)
