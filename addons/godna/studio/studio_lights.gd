# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends "slide_drawer.gd"
## The Studio Lights drawer: the stage, the light rig's rotation, shadows, the front lights' color and brightness, and
## the overhead light. It loads the stage into the world and has the light rig turn with the camera. The GoDNA screen
## and the benchmark scene share it; its settings go in the ConfigFile given to setup().

## Emitted after a stage is loaded, e.g. to apply graphics settings to its environment.
signal stage_changed(stage: Node)

## Stages: the dome, the dark photo studio used for the renders, and a mid-gray cyclorama with soft, even light.
const STAGES: PackedStringArray = ["studio", "showcase", "neutral"]
const STAGE_NAMES: PackedStringArray = ["Studio", "Showcase", "Neutral"]
const STAGE_SCENES: PackedStringArray = ["res://addons/godna/studio/environment/studio.tscn",
		"res://addons/godna/studio/environment/showcase.tscn", "res://addons/godna/studio/environment/neutral.tscn"]
## The stage until the user picks one: the closest to how the MetaHuman editor shows a character.
const DEFAULT_STAGE := "neutral"
const SECTION := "screen"
const OVERHEAD_ENERGY := 0.5 # the overhead light's energy at brightness 0
const OVERHEAD_TIP := "A soft light above the character, like a studio's ceiling softbox."

## The stage scene in the world (one of STAGE_SCENES).
var stage: Node
## Stages are scaled up by this as they load, lights and all, for scenes with more room than one character needs.
var stage_scale := 1.0

var _world: Node3D
var _camera: Camera3D # an OrbitCamera
var _settings: ConfigFile
var _save := Callable()
var _stage_list: OptionButton
var _lights: Array[Light3D] = [] # the stage's front lights (every light but the overhead one)
var _light_tint: Array[Color] = [] # colors from the stage scene
var _light_energy: Array[float] = [] # energies from the stage scene
var _light_shadowed: Array[bool] = [] # shadow settings from the stage scene
var _light_rotation: HSlider
var _light_brightness: HSlider
var _light_shadows: CheckBox
var _light_color: ColorPicker
var _light_default_color := Color.WHITE # right-click on the picker resets to this
var _overhead: Light3D # the dome's area light above the character; off by default
var _overhead_shadowed := false
var _overhead_on: CheckButton
var _overhead_brightness: HSlider
var _overhead_own_color: CheckBox
var _overhead_color: ColorPickerButton


func _init() -> void:
	super("Studio Lights", Icons.get_icon(Icons.LIGHTS, 22), "Lights", "Show / hide the studio lights")
	_build()


## Loads the saved stage into `world` and turns its light rig with `camera`. `save` is called after each change.
func setup(world: Node3D, camera: Camera3D, settings: ConfigFile, save: Callable) -> void:
	_world = world
	_camera = camera
	_settings = settings
	_save = save
	set_stage(settings.get_value(SECTION, "stage", DEFAULT_STAGE))


func _build() -> void:
	var box := column
	var row := icon_row(box, Icons.LIGHTS, "Stage")
	_stage_list = OptionButton.new()
	for stage_name in STAGE_NAMES:
		_stage_list.add_item(stage_name)
	_stage_list.focus_mode = FOCUS_NONE
	_stage_list.tooltip_text = ("Studio: the bright studio dome.
Showcase: the dark photo studio GoDNA's renders were "
			+ "made in, with a key, a fill, two rim lights and a background light.
Neutral: a mid-gray cyclorama "
			+ "with soft, even light and no color grading, for judging skin and hair as authored.")
	_stage_list.item_selected.connect(func(index: int): set_stage(STAGES[index]))
	row.add_child(_stage_list)
	box.add_child(HSeparator.new())
	_light_rotation = add_slider(box, "Light Rig Rotation", Icons.LIGHT_ROTATION, -180.0, 180.0, 1.0, "%.0f°", 0.0,
			"Turns the lights around the character (degrees); they still follow the camera.", set_light_rotation)
	_light_shadows = CheckBox.new()
	_light_shadows.text = "Cast shadows"
	_light_shadows.icon = Icons.get_icon(Icons.SHADOWS)
	_light_shadows.focus_mode = FOCUS_NONE
	_light_shadows.toggled.connect(set_light_shadows)
	box.add_child(_light_shadows)
	box.add_child(HSeparator.new())

	icon_row(box, Icons.LIGHTS, "Front Lights")
	_light_brightness = add_slider(box, "Brightness", Icons.BRIGHTNESS, -1.0, 1.0, 0.01, "%.2f", 0.0,
			"-1 turns the front lights off, 0 is the studio's brightness, 1 doubles it.", set_light_brightness)
	_light_color = ColorPicker.new()
	_light_color.edit_alpha = false
	_light_color.picker_shape = ColorPicker.SHAPE_HSV_WHEEL
	_light_color.sliders_visible = false
	_light_color.color_modes_visible = false
	_light_color.sampler_visible = false
	_light_color.hex_visible = false
	_light_color.presets_visible = false
	_light_color.can_add_swatches = false
	_light_color.color_changed.connect(set_light_color)
	box.add_child(_light_color)
	Field.color(_light_color, func(): return _light_default_color, set_light_color)
	box.add_child(HSeparator.new())

	var overhead := icon_row(box, Icons.LIGHTS, "Overhead Light")
	_overhead_on = CheckButton.new()
	_overhead_on.focus_mode = FOCUS_NONE
	_overhead_on.tooltip_text = OVERHEAD_TIP
	_overhead_on.toggled.connect(set_overhead_light)
	overhead.add_child(_overhead_on)
	_overhead_brightness = add_slider(box, "Brightness", Icons.BRIGHTNESS, -1.0, 1.0, 0.01, "%.2f", 0.0,
			"-1 turns the overhead light off, 0 is the studio's brightness, 1 doubles it.", set_overhead_brightness)
	var color_row := HBoxContainer.new()
	box.add_child(color_row)
	_overhead_own_color = CheckBox.new()
	_overhead_own_color.text = "Separate color"
	_overhead_own_color.icon = Icons.get_icon(Icons.CUSTOM_COLOR)
	_overhead_own_color.focus_mode = FOCUS_NONE
	_overhead_own_color.tooltip_text = "Off, the overhead light has the front lights' color."
	_overhead_own_color.toggled.connect(set_overhead_own_color)
	color_row.add_child(_overhead_own_color)
	_overhead_color = ColorPickerButton.new()
	_overhead_color.edit_alpha = false
	_overhead_color.size_flags_horizontal = SIZE_EXPAND_FILL
	_overhead_color.focus_mode = FOCUS_NONE
	var picker := _overhead_color.get_picker()
	picker.picker_shape = ColorPicker.SHAPE_HSV_WHEEL
	picker.sliders_visible = false
	picker.color_modes_visible = false
	picker.sampler_visible = false
	picker.presets_visible = false
	picker.can_add_swatches = false
	_overhead_color.color_changed.connect(set_overhead_color)
	color_row.add_child(_overhead_color)
	Field.color(_overhead_color, func(): return _light_default_color, set_overhead_color)
	add_help(box, "Click a number to type any value.\nRight-click any field to reset it.")


## Switches the stage. Unknown names fall back to the dome. Light settings carry over.
func set_stage(stage_name: String) -> void:
	var index := maxi(STAGES.find(stage_name), 0)
	_settings.set_value(SECTION, "stage", STAGES[index])
	if is_instance_valid(stage):
		_world.remove_child(stage)
		stage.queue_free()
	stage = null
	_lights.clear()
	_light_energy.clear()
	_light_shadowed.clear()
	_light_tint.clear()
	_overhead = null
	_overhead_shadowed = false
	_camera.follower = null
	var scene := load(STAGE_SCENES[index]) as PackedScene
	if scene:
		stage = scene.instantiate()
		if stage_scale != 1.0:
			_scale_stage(stage, stage_scale)
		_world.add_child(stage)
		_setup_lights(stage, stage.get_node_or_null("LightOrbit") as Node3D)
	_stage_list.select(index)
	_save.call()
	if stage:
		stage_changed.emit(stage)


# Scales a stage by `k` around the origin: meshes and decals grow, and lights and probes move out and reach as far
# again. Spot and omni lights fade as distance^attenuation, so their energy goes up to light things as before.
static func _scale_stage(node: Node, k: float) -> void:
	if node is WorldEnvironment and node.environment:
		var environment: Environment = node.environment.duplicate()
		environment.fog_depth_begin *= k
		environment.fog_depth_end *= k
		node.environment = environment
	for child in node.get_children():
		var spatial := child as Node3D
		if spatial == null:
			_scale_stage(child, k)
			continue
		spatial.position *= k
		if child is GeometryInstance3D or child is Decal:
			spatial.scale *= k # its children grow with it
			continue
		if child is SpotLight3D:
			child.spot_range *= k
			child.light_energy *= pow(k, child.spot_attenuation)
		elif child is OmniLight3D:
			child.omni_range *= k
			child.light_energy *= pow(k, child.omni_attenuation)
		elif child.is_class("AreaLight3D"): # only exists from Godot 4.7
			child.set(&"area_range", child.get(&"area_range") * k)
		elif child is ReflectionProbe:
			child.size *= k
			child.origin_offset *= k
		_scale_stage(child, k)


# The LightOrbit turns with the camera so the front lights stay on either side of it. The dome's area light is the
# overhead light; the others are front lights and share the color and brightness settings.
func _setup_lights(studio: Node, orbit: Node3D) -> void:
	var front := orbit.get_node_or_null("FrontLighting") as Node3D if orbit else null
	for light in studio.find_children("*", "Light3D", true, false):
		# Checked by name because AreaLight3D only exists from Godot 4.7.
		if _overhead == null and light.is_class("AreaLight3D"):
			_overhead = light
			_overhead_shadowed = _overhead.shadow_enabled
			continue
		_lights.append(light)
		_light_tint.append((light as Light3D).light_color)
		_light_energy.append((light as Light3D).light_energy)
		_light_shadowed.append((light as Light3D).shadow_enabled)
	_light_rotation.editable = front != null
	if front:
		# The scene's orbit rotation puts the camera halfway between the front lights.
		var middle := Vector3.ZERO
		for light in front.find_children("*", "Light3D", true, false):
			middle += orbit.transform * front.transform * (light as Light3D).position
		_camera.follower = orbit
		_camera.follower_yaw = atan2(middle.x, middle.z) - orbit.rotation.y
	_light_rotation.set_value_no_signal(_settings.get_value(SECTION, "light_rotation", 0.0))
	_light_rotation.value_changed.emit(_light_rotation.value)
	_light_brightness.set_value_no_signal(_settings.get_value(SECTION, "light_brightness", 0.0))
	_light_brightness.value_changed.emit(_light_brightness.value)
	set_light_shadows(_settings.get_value(SECTION, "light_shadows", true))
	_overhead_color.color = _settings.get_value(SECTION, "overhead_color", _light_default_color)
	_overhead_own_color.set_pressed_no_signal(_settings.get_value(SECTION, "overhead_own_color", false))
	set_light_color(_settings.get_value(SECTION, "light_color", _light_default_color))
	_overhead_brightness.set_value_no_signal(_settings.get_value(SECTION, "overhead_brightness", 0.0))
	_overhead_brightness.value_changed.emit(_overhead_brightness.value)
	set_overhead_light(_settings.get_value(SECTION, "overhead_light", false))
	_overhead_on.disabled = _overhead == null
	if _overhead:
		_overhead_on.tooltip_text = OVERHEAD_TIP
	elif _settings.get_value(SECTION, "stage", DEFAULT_STAGE) != STAGES[0]:
		_overhead_on.tooltip_text = "This stage has no overhead light."
	else:
		_overhead_on.tooltip_text = "This studio scene has no overhead (area) light; it needs Godot 4.7 or later."


## Turns the light rig around the character by `degrees` on top of following the camera.
func set_light_rotation(degrees: float) -> void:
	_camera.follower_offset = deg_to_rad(degrees)
	_light_rotation.set_value_no_signal(degrees)
	_settings.set_value(SECTION, "light_rotation", degrees)
	_save.call()


## Front light brightness: -1 is off, 0 is as authored, 1 is double.
func set_light_brightness(brightness: float) -> void:
	brightness = maxf(brightness, -1.0)
	for i in _lights.size():
		_lights[i].light_energy = _light_energy[i] * (1.0 + brightness)
	_light_brightness.set_value_no_signal(brightness)
	_settings.set_value(SECTION, "light_brightness", brightness)
	_save.call()


## Turns shadows on or off.
func set_light_shadows(on: bool) -> void:
	for i in _lights.size():
		_lights[i].shadow_enabled = on and _light_shadowed[i]
	if _overhead:
		_overhead.shadow_enabled = on and _overhead_shadowed
	_light_shadows.set_pressed_no_signal(on)
	_settings.set_value(SECTION, "light_shadows", on)
	_save.call()


## Sets the color of the front lights, and of the overhead light unless it has its own.
func set_light_color(color: Color) -> void:
	for i in _lights.size():
		_lights[i].light_color = _light_tint[i] * color
	# Don't write back to the picker, or its hue ring snaps back when the color is grey.
	if _light_color.color != color:
		_light_color.color = color
	_apply_overhead_color()
	_settings.set_value(SECTION, "light_color", color)
	_save.call()


## Turns the overhead light on or off (off by default).
func set_overhead_light(on: bool) -> void:
	on = on and _overhead != null
	if _overhead:
		_overhead.visible = on
	_overhead_on.set_pressed_no_signal(on)
	_overhead_brightness.editable = on
	_overhead_own_color.disabled = not on
	_overhead_color.disabled = not on or not _overhead_own_color.button_pressed
	if _overhead: # not every stage has one
		_settings.set_value(SECTION, "overhead_light", on)
		_save.call()


## Sets the overhead light's energy to OVERHEAD_ENERGY × (1 + `brightness`), like the front lights' brightness.
func set_overhead_brightness(brightness: float) -> void:
	brightness = maxf(brightness, -1.0)
	if _overhead:
		_overhead.light_energy = OVERHEAD_ENERGY * (1.0 + brightness)
	_overhead_brightness.set_value_no_signal(brightness)
	_settings.set_value(SECTION, "overhead_brightness", brightness)
	_save.call()


## Whether the overhead light uses its own color or the front lights' color.
func set_overhead_own_color(on: bool) -> void:
	_overhead_own_color.set_pressed_no_signal(on)
	_overhead_color.disabled = not on or not _overhead_on.button_pressed
	_apply_overhead_color()
	_settings.set_value(SECTION, "overhead_own_color", on)
	_save.call()


## The overhead light's own color, used when Separate color is on.
func set_overhead_color(color: Color) -> void:
	if _overhead_color.color != color:
		_overhead_color.color = color
	_apply_overhead_color()
	_settings.set_value(SECTION, "overhead_color", color)
	_save.call()


func _apply_overhead_color() -> void:
	if _overhead:
		_overhead.light_color = _overhead_color.color if _overhead_own_color.button_pressed else _light_color.color
