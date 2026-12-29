# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends Camera3D
## Orbit camera for the studios. Left or right drag orbits, scroll or pinch zooms, middle drag or Shift + drag pans,
## and F resets the view. Panning is kept inside `bounds` so you can't lose the character.
## The camera orbits the vertical axis through the world center, following only the target's height. Pass false to
## frame() for limb close-ups that orbit the target itself.
## Studios call frame() to set up a view and can move `target` every frame to follow a bone.

## Studio views are framed by distance, as a 20° perspective camera would see them (the studios' framing was tuned
## that way); `size` is the height such a camera sees at the orbit point.
const FOV := 20.0
## Distance of the orthographic camera from the orbit point. It just has to stay inside the dome.
const STANDOFF := 3.0
## Furthest the perspective camera can get from the center by default, so zooming out stops before it goes through
## the dome.
const ROOM_RADIUS := 4.6
const HELP := "drag: orbit    wheel: zoom    middle / Shift+drag: pan    F: reset view"
## Pan limits when there's no character: a person-sized box standing on the origin.
const DEFAULT_BOUNDS := AABB(Vector3(-1.0, 0.0, -1.0), Vector3(2.0, 2.0, 2.0))

## Radians per pixel dragged.
@export var orbit_speed := 0.006
## Size factor per wheel step.
@export var zoom_step := 1.12
## Smallest and largest view height in meters.
@export var min_size := 0.03
@export var max_size := 7.0
## Furthest the perspective camera can get from the center. Scale it with the stage.
var room_radius := ROOM_RADIUS
## A node that turns with the camera's orbit, like the studio lights. `follower_yaw` is the orbit yaw where it has no
## rotation, and `follower_offset` is added on top.
var follower: Node3D
var follower_yaw := 0.0
var follower_offset := 0.0

## Panning stays inside this box, usually the character's bounds.
var bounds := DEFAULT_BOUNDS

## The point the camera orbits around, before panning. Only its height is used while centered.
var target := Vector3.ZERO
## Whether the orbit point is kept on the vertical axis through the world center.
var centered := true
## Whether the view follows `target` as it moves.
var follow := true
## Whether following includes up and down movement. Turn off so walks don't bob the camera.
var follow_vertical := true
## How far the view trails the target, in seconds. 0 sticks to it.
var follow_lag := 0.0

var _shown := Vector3.ZERO # where the view actually is, after follow settings
var _yaw := 0.0
var _pitch := 0.0
var _lift := 0.0 # pan up (meters)
var _pan := 0.0 # pan to the camera's right (meters)
var _home_from := Vector3.BACK


func _init() -> void:
	projection = PROJECTION_ORTHOGONAL
	fov = 30.0
	near = 0.05
	far = 100.0


## Switches between perspective and orthographic without changing the zoom.
func use_perspective(on: bool, degrees := fov) -> void:
	projection = PROJECTION_PERSPECTIVE if on else PROJECTION_ORTHOGONAL
	fov = clampf(degrees, 1.0, 170.0)
	near = 0.05
	_zoom(1.0) # within the room
	_apply()


func is_perspective() -> bool:
	return projection == PROJECTION_PERSPECTIVE


## Looks at `new_target` from `from` and resets orbit, zoom and pan. With `on_center` it orbits the center axis at
## the target's height instead.
func frame(new_target: Vector3, from: Vector3, on_center := true) -> void:
	centered = on_center
	target = new_target
	_shown = new_target
	_home_from = from - _center()
	var offset := _home_from if _home_from.length() > 1e-4 else Vector3.BACK
	_yaw = atan2(offset.x, offset.z)
	_pitch = asin(clampf(offset.y / offset.length(), -1.0, 1.0))
	_lift = 0.0
	_pan = 0.0
	size = 2.0 * offset.length() * tan(deg_to_rad(FOV) * 0.5)
	_zoom(1.0)
	_apply()


## Resets to the studio's view (F).
func reset_view() -> void:
	var center := Vector3(0.0, target.y, 0.0) if centered else target
	frame(target, center + _home_from, centered)


## Turns the orbit by `radians` around the vertical axis, as dragging does.
func orbit(radians: float) -> void:
	_yaw += radians


## The orbit yaw in radians (0 = looking from +Z).
func get_yaw() -> float:
	return _yaw


func _process(delta: float) -> void:
	if follow:
		var goal := target if follow_vertical else Vector3(target.x, _shown.y, target.z)
		_shown = goal if follow_lag <= 0.0 else _shown.lerp(goal, 1.0 - exp(-delta / follow_lag))
	_apply()


func _center() -> Vector3:
	return Vector3(0.0, _shown.y, 0.0) if centered else _shown


func _direction() -> Vector3:
	return Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))


func _apply() -> void:
	_pitch = clampf(_pitch, -1.5, 1.5) # look_at breaks when looking straight up or down
	var center := _center()
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	_clamp_pan(center, right)
	center += Vector3.UP * _lift + right * _pan
	var dir := _direction()
	var distance := STANDOFF
	if is_perspective():
		distance = minf(size / (2.0 * tan(deg_to_rad(fov) * 0.5)), _room_distance(center, dir))
		near = clampf(distance * 0.2, 0.005, 0.05) # so close-ups don't clip
	look_at_from_position(center + dir * distance, center)
	if is_instance_valid(follower):
		follower.rotation = Vector3(0.0, _yaw - follower_yaw + follower_offset, 0.0)


# How far the camera can back off along `dir` before leaving room_radius.
func _room_distance(center: Vector3, dir: Vector3) -> float:
	var b := center.dot(dir)
	var c := center.length_squared() - room_radius * room_radius
	return maxf(-b + sqrt(maxf(b * b - c, 0.0)), 0.1)


# Keeps the panned view point inside `bounds`. If it's already outside, panning can only move it back in.
func _clamp_pan(center: Vector3, right: Vector3) -> void:
	_lift = clampf(_lift, minf(bounds.position.y - center.y, 0.0), maxf(bounds.end.y - center.y, 0.0))
	# Work out the range of sideways pan that stays over the box, seen from above.
	var low := -INF
	var high := INF
	for axis in [Vector3.AXIS_X, Vector3.AXIS_Z]:
		var lo: float = bounds.position[axis] - center[axis]
		var hi: float = bounds.end[axis] - center[axis]
		if absf(right[axis]) < 1e-6:
			if lo > 0.0 or hi < 0.0:
				low = 0.0 # can't reach the box on this axis
				high = 0.0
			continue
		var a := lo / right[axis]
		var b := hi / right[axis]
		low = maxf(low, minf(a, b))
		high = minf(high, maxf(a, b))
	_pan = clampf(_pan, minf(low, 0.0), maxf(high, 0.0))


func _pan_by(pixels: Vector2) -> void:
	# Pan so the view moves with the cursor.
	var meters := size / maxf(get_viewport().get_visible_rect().size.y, 1.0)
	_lift += pixels.y * meters
	_pan -= pixels.x * meters


# In perspective, zooming out stops at the edge of the room.
func _zoom(factor: float) -> void:
	var largest := max_size
	if is_perspective():
		var center := _center() + Vector3.UP * _lift
		largest = minf(largest, 2.0 * _room_distance(center, _direction()) * tan(deg_to_rad(fov) * 0.5))
	size = clampf(size * factor, min_size, maxf(largest, min_size))


func _unhandled_input(event: InputEvent) -> void:
	if handle_input(event):
		get_viewport().set_input_as_handled()


## Handles mouse, gesture and F key input. Returns true if it used the event. The GoDNA screen calls this directly
## since SubViewports get no input in the editor.
func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		var mask: int = event.button_mask
		if mask & MOUSE_BUTTON_MASK_MIDDLE or (mask & MOUSE_BUTTON_MASK_LEFT and event.shift_pressed):
			_pan_by(event.relative)
		elif mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
			_yaw -= event.relative.x * orbit_speed
			_pitch += event.relative.y * orbit_speed
		else:
			return false
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_zoom(1.0 / zoom_step)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom(zoom_step)
			_:
				return false
	elif event is InputEventMagnifyGesture:
		_zoom(1.0 / event.factor)
	elif event is InputEventPanGesture:
		# Two-finger trackpad scroll orbits, like dragging.
		_yaw -= event.delta.x * orbit_speed * 8.0
		_pitch += event.delta.y * orbit_speed * 8.0
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F:
		reset_view()
	else:
		return false
	return true
