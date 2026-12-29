# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
extends "slide_drawer.gd"
## The Graphics drawer of the GoDNA tab and the performance test: a quality preset and the settings behind it, applied
## to the view's viewport, the rendering server and the stage's environment, plus Mesh LOD, which forces the
## characters' level of detail, to see how a character looks and performs at lower settings. Its settings go in the
## ConfigFile given to setup().

## Emitted when Mesh LOD changes; give the characters' meshes `lod_bias`.
signal lod_changed

const SECTION := "graphics"
const PRESETS: PackedStringArray = ["Project settings", "Ultra", "High", "Medium", "Low"]
const CUSTOM := "Custom"
const LOD_NAMES: PackedStringArray = ["Auto", "Full detail", "Medium", "Low", "Lowest"]
## GeometryInstance3D.lod_bias per Mesh LOD item: the lower it is, the sooner Godot switches to a coarser LOD.
const LOD_BIAS: PackedFloat32Array = [1.0, 128.0, 0.25, 0.05, 0.001]
const LOD_TIP := "Forces the characters' level of detail. Auto lets Godot pick by distance; the others set every " \
		+ "character mesh's LOD bias so it picks finer or coarser LODs than it would. Hair cards have no LODs."

# Options in the drawer: key, caption, tooltip, item names, item values, and the item each preset after "Project
# settings" picks (Ultra, High, Medium, Low), or [] to leave it out of the presets.
const OPTIONS := [
	["vsync", "V-Sync", "Off lets the frame rate go past the screen's refresh rate, which the test needs.",
		["Off", "On", "Adaptive"],
		[DisplayServer.VSYNC_DISABLED, DisplayServer.VSYNC_ENABLED, DisplayServer.VSYNC_ADAPTIVE], []],
	["max_fps", "Max FPS", "Caps the frame rate. Leave it unlimited for the test.",
		["Unlimited", "30", "60", "120", "144", "240"], [0, 30, 60, 120, 144, 240], []],
	["scale", "Resolution", "The 3D view's render resolution, as a share of the window's. The UI stays sharp.",
		["100%", "85%", "77%", "67%", "59%", "50%"], [1.0, 0.85, 0.77, 0.67, 0.59, 0.5], [0, 0, 2, 4]],
	["scaling", "Upscaler", "How the 3D view is scaled up to the window when Resolution is below 100%.",
		["Bilinear", "FSR 1", "FSR 2"],
		[Viewport.SCALING_3D_MODE_BILINEAR, Viewport.SCALING_3D_MODE_FSR, Viewport.SCALING_3D_MODE_FSR2],
		[0, 0, 1, 1]],
	["msaa", "MSAA", "Multisample antialiasing of edges.", ["Off", "2×", "4×", "8×"],
		[Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_8X], [2, 1, 0, 0]],
	["screen_aa", "Screen AA", "Screen-space antialiasing, a cheap blur along edges.", ["Off", "FXAA", "SMAA"],
		[Viewport.SCREEN_SPACE_AA_DISABLED, Viewport.SCREEN_SPACE_AA_FXAA, Viewport.SCREEN_SPACE_AA_SMAA],
		[0, 0, 1, 0]],
	["taa", "TAA", "Temporal antialiasing: smooths hair cards and fine detail over several frames.", ["Off", "On"],
		[false, true], [1, 1, 0, 0]],
	["shadow_atlas", "Shadow map", "Size of the shadow atlas the studio's spot lights share. Off has no shadows.",
		["8192", "4096", "2048", "1024", "Off"], [8192, 4096, 2048, 1024, 0], [0, 1, 2, 3]],
	["soft_shadows", "Soft shadows", "How many samples soften shadow edges.",
		["Hard", "Very low", "Low", "Medium", "High", "Ultra"],
		[RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
			RenderingServer.SHADOW_QUALITY_SOFT_HIGH, RenderingServer.SHADOW_QUALITY_SOFT_ULTRA], [5, 4, 2, 0]],
	["sss", "Subsurface", "Subsurface scattering quality, which softens light through skin.",
		["Off", "Low", "Medium", "High"],
		[RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_DISABLED, RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_LOW,
			RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_MEDIUM, RenderingServer.SUB_SURFACE_SCATTERING_QUALITY_HIGH],
		[3, 2, 1, 0]],
]
# The stage environment's effects: key, caption, Environment property, and whether each preset (Ultra, High,
# Medium, Low) keeps it. On keeps the stage's setting; off turns it off.
const EFFECTS := [
	["ssao", "Ambient occlusion (SSAO)", "ssao_enabled", [true, true, true, false]],
	["ssil", "Indirect light (SSIL)", "ssil_enabled", [true, true, false, false]],
	["ssr", "Reflections (SSR)", "ssr_enabled", [true, true, false, false]],
	["sdfgi", "Global illumination (SDFGI)", "sdfgi_enabled", [true, false, false, false]],
	["glow", "Glow", "glow_enabled", [true, true, true, false]],
	["fog", "Fog", "fog_enabled", [true, true, true, true]],
	["volumetric_fog", "Volumetric fog", "volumetric_fog_enabled", [true, true, false, false]],
]

## The characters' LOD bias for the Mesh LOD setting.
var lod_bias := 1.0
## Whether the drawer has V-Sync and Max FPS. Set before setup(); the editor keeps its own.
var frame_rate_options := true

var _viewport: Viewport
var _settings: ConfigFile
var _save := Callable()
var _preset: OptionButton
var _lists := {} # option key -> OptionButton
var _project := {} # option key -> item matching the project settings
var _effects := {} # effect key -> CheckBox
var _environment: Environment
var _stage_has := {} # effect key -> whether the stage's environment has it on
var _lod: OptionButton


func _init() -> void:
	super("Graphics", Icons.get_icon(Icons.GRAPHICS, 22), "Graphics", "Show / hide the graphics settings")


## Builds the drawer and applies the saved settings to `viewport`. Call before the stage loads.
func setup(viewport: Viewport, settings: ConfigFile, save: Callable) -> void:
	_viewport = viewport
	_settings = settings
	_save = save
	_build()
	for option in OPTIONS:
		if not option[0] in _lists:
			continue
		# V-Sync and Max FPS start off, so the frame rate isn't capped.
		var item: int = _settings.get_value(SECTION, option[0], 0 if option[5].is_empty() else _project[option[0]])
		_set_item(option, clampi(item, 0, option[3].size() - 1))
	_lod.select(clampi(_settings.get_value(SECTION, "lod", 0), 0, LOD_NAMES.size() - 1))
	lod_bias = LOD_BIAS[_lod.selected]
	_sync_preset()


func _build() -> void:
	var box := column
	_preset = _option_row(box, "Preset", "Sets everything below at once. Project settings is how this project "
			+ "renders by default.", PRESETS)
	_preset.add_item(CUSTOM)
	_preset.set_item_disabled(PRESETS.size(), true)
	_preset.item_selected.connect(apply_preset)
	box.add_child(HSeparator.new())
	var fsr2: bool = ProjectSettings.get_setting("rendering/renderer/rendering_method", "forward_plus") == "forward_plus"
	for option in OPTIONS:
		if option[5].is_empty() and not frame_rate_options:
			continue
		_project[option[0]] = _nearest(option[4], _current(option[0]))
		var list := _option_row(box, option[1], option[2], option[3])
		if option[0] == "scaling" and not fsr2:
			list.set_item_disabled(2, true)
			list.set_item_tooltip(2, "FSR 2 needs the Forward+ renderer.")
		list.item_selected.connect(func(item: int):
			_set_item(option, item)
			_sync_preset())
		_lists[option[0]] = list
	box.add_child(HSeparator.new())
	var label := Label.new()
	label.text = "Stage effects"
	box.add_child(label)
	for effect in EFFECTS:
		var check := CheckBox.new()
		check.text = effect[1]
		check.focus_mode = FOCUS_NONE
		check.button_pressed = _settings.get_value(SECTION, effect[0], true)
		check.toggled.connect(func(_on: bool):
			_apply_effects()
			_sync_preset())
		box.add_child(check)
		_effects[effect[0]] = check
	box.add_child(HSeparator.new())
	_lod = _option_row(box, "Mesh LOD", LOD_TIP, LOD_NAMES)
	_lod.item_selected.connect(func(item: int):
		lod_bias = LOD_BIAS[item]
		_settings.set_value(SECTION, "lod", item)
		_save.call()
		lod_changed.emit())
	add_help(box, ("Presets leave V-Sync, Max FPS and Mesh LOD alone." if frame_rate_options else
			"Presets leave Mesh LOD alone.") + " Stage effects off turn the effect off; on keeps the stage's own "
			+ "setting. Soft shadows and Subsurface are global, so they go back to the project's while this view "
			+ "is hidden.")


## Gives every option and effect the preset's value (an index into PRESETS).
func apply_preset(preset: int) -> void:
	for option in OPTIONS:
		if option[0] in _lists and not option[5].is_empty():
			_set_item(option, _project[option[0]] if preset == 0 else option[5][preset - 1])
	for effect in EFFECTS:
		_effects[effect[0]].set_pressed_no_signal(preset == 0 or effect[3][preset - 1])
	_apply_effects()
	_sync_preset()


## Applies the effect settings to `stage`'s WorldEnvironment. Call whenever a stage loads.
func set_stage(stage: Node) -> void:
	_environment = null
	_stage_has.clear()
	var found: Array = stage.find_children("*", "WorldEnvironment", true, false) if stage else []
	if not found.is_empty() and found[0].environment:
		# A copy, so the stage scene's own Environment (shared with the cached scene) is never changed.
		_environment = found[0].environment.duplicate()
		found[0].environment = _environment
	for effect in EFFECTS:
		var has: bool = _environment != null and _environment.get(effect[2])
		_stage_has[effect[0]] = has
		var check: CheckBox = _effects[effect[0]]
		check.disabled = not has
		check.tooltip_text = "" if has else "This stage doesn't use it."
	_apply_effects()


## The settings as [name, value] pairs, for the results.
func describe() -> Array:
	var out: Array = [["Preset", _preset.get_item_text(_preset.selected)]]
	for option in OPTIONS:
		if option[0] in _lists:
			out.append([option[1], option[3][_lists[option[0]].selected]])
	for effect in EFFECTS:
		var on: bool = _stage_has.get(effect[0], false) and _effects[effect[0]].button_pressed
		out.append([effect[1], "on" if on else "off"])
	out.append(["Mesh LOD", LOD_NAMES[_lod.selected]])
	return out


## Soft shadow and subsurface quality are the rendering server's, shared with everything else the editor draws. Pass
## false when the view is hidden to put them back to the project's, and true to apply the drawer's again.
func set_active(on: bool) -> void:
	for option in OPTIONS:
		if option[0] in ["soft_shadows", "sss"]:
			var item: int = _lists[option[0]].selected if on else _project[option[0]]
			_apply(option[0], option[4][item])


## The preset's name, or "Custom".
func preset_name() -> String:
	return _preset.get_item_text(_preset.selected)


func _option_row(box: Control, caption: String, tip: String, items: PackedStringArray) -> OptionButton:
	var row := HBoxContainer.new()
	row.tooltip_text = tip
	box.add_child(row)
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.mouse_filter = MOUSE_FILTER_PASS
	row.add_child(label)
	var list := OptionButton.new()
	for item in items:
		list.add_item(item)
	list.custom_minimum_size.x = 140
	list.focus_mode = FOCUS_NONE
	list.tooltip_text = tip
	row.add_child(list)
	return list


func _set_item(option: Array, item: int) -> void:
	var key: String = option[0]
	_lists[key].select(item)
	_apply(key, option[4][item])
	_settings.set_value(SECTION, key, item)
	_save.call()


func _apply(key: String, value: Variant) -> void:
	match key:
		"vsync":
			DisplayServer.window_set_vsync_mode(value)
		"max_fps":
			Engine.max_fps = value
		"scale":
			_viewport.scaling_3d_scale = value
		"scaling":
			_viewport.scaling_3d_mode = value
		"msaa":
			_viewport.msaa_3d = value
		"screen_aa":
			_viewport.screen_space_aa = value
		"taa":
			_viewport.use_taa = value
		"shadow_atlas":
			_viewport.positional_shadow_atlas_size = value
		"soft_shadows":
			RenderingServer.positional_soft_shadow_filter_set_quality(value)
			RenderingServer.directional_soft_shadow_filter_set_quality(value)
		"sss":
			RenderingServer.sub_surface_scattering_set_quality(value)


# The current value behind an option, read before anything is changed, so it reflects the project settings.
func _current(key: String) -> Variant:
	match key:
		"vsync":
			return DisplayServer.window_get_vsync_mode()
		"max_fps":
			return Engine.max_fps
		"scale":
			return _viewport.scaling_3d_scale
		"scaling":
			return _viewport.scaling_3d_mode
		"msaa":
			return _viewport.msaa_3d
		"screen_aa":
			return _viewport.screen_space_aa
		"taa":
			return _viewport.use_taa
		"shadow_atlas":
			return _viewport.positional_shadow_atlas_size
		"soft_shadows":
			return ProjectSettings.get_setting(
					"rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality", 2)
		"sss":
			return ProjectSettings.get_setting(
					"rendering/environment/subsurface_scattering/subsurface_scattering_quality", 1)
	return null


# The item whose value is closest to `value`.
static func _nearest(values: Array, value: Variant) -> int:
	var best := 0
	for i in values.size():
		if typeof(values[i]) == TYPE_BOOL:
			if values[i] == value:
				return i
		elif absf(float(values[i]) - float(value)) < absf(float(values[best]) - float(value)):
			best = i
	return best


func _apply_effects() -> void:
	for effect in EFFECTS:
		var on: bool = _effects[effect[0]].button_pressed
		_settings.set_value(SECTION, effect[0], on)
		if _environment:
			_environment.set(effect[2], on and _stage_has[effect[0]])
	_save.call()


# Shows the preset the settings match, or Custom.
func _sync_preset() -> void:
	var match_preset := PRESETS.size()
	for preset in PRESETS.size():
		var same := true
		for option in OPTIONS:
			if not option[5].is_empty():
				var item: int = _lists[option[0]].selected
				same = same and item == (_project[option[0]] if preset == 0 else option[5][preset - 1])
		for effect in EFFECTS:
			same = same and _effects[effect[0]].button_pressed == (preset == 0 or effect[3][preset - 1])
		if same:
			match_preset = preset
			break
	_preset.select(match_preset)
