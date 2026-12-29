# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends Control
## A panel that slides out from the right edge, with a heading and a toggle button. The screen lines up the buttons
## and makes sure only one drawer is open, so the drawer just emits toggle_requested. Put content in `column`; the
## static helpers below make the usual rows.

const UiScale := preload("ui_scale.gd")
const Icons := preload("icons.gd")
const Field := preload("field.gd")

signal toggle_requested
## Emitted as the drawer moves. `slide` goes from 0 (hidden) to 1 (out).
signal slid

const WIDTH := 304.0
const TOGGLE := 36.0
const SLIDE_TIME := 0.25

## The drawer's content goes here.
var column: VBoxContainer
## 1 when out, 0 when hidden.
var slide := 0.0
var _panel: PanelContainer
var _scale := 1.0
var _toggle: Button
var _open := false
var _tween: Tween


func _init(heading_text: String, icon: Texture2D, fallback: String, tooltip: String) -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE # let clicks outside the panel reach the view
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.08, 0.1, 0.88)
	style.corner_radius_top_left = 10
	style.corner_radius_bottom_left = 10
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel) # _apply_slide() positions it
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.add_child(column)
	column.minimum_size_changed.connect(func(): _apply_slide(slide))
	var heading := Label.new()
	heading.text = heading_text
	heading.add_theme_font_size_override("font_size", 22)
	column.add_child(heading)

	_toggle = Button.new()
	_toggle.custom_minimum_size = Vector2(TOGGLE, TOGGLE)
	_toggle.icon = icon
	_toggle.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if icon == null:
		_toggle.text = fallback
	_toggle.focus_mode = FOCUS_NONE
	_toggle.tooltip_text = tooltip
	_toggle.pressed.connect(toggle_requested.emit)
	add_child(_toggle)
	resized.connect(func(): _apply_slide(slide))
	_apply_slide(0.0)


func is_open() -> bool:
	return _open


## Slides the drawer out or in, calling `done` when finished.
func set_open(on: bool, done := Callable()) -> void:
	if _tween:
		_tween.kill()
	_open = on
	var target := 1.0 if on else 0.0
	if not is_inside_tree() or slide == target:
		_apply_slide(target)
		if done.is_valid():
			done.call()
		return
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_apply_slide, slide, target, SLIDE_TIME * absf(target - slide))
	if done.is_valid():
		_tween.finished.connect(done)


## Positions the toggle button in the column, `offset` pixels in from the right edge.
func place_toggle(offset: float, index: int) -> void:
	_toggle.position = Vector2(size.x - offset - TOGGLE - 8, 12 + index * (TOGGLE + 8))


## The panel's on-screen width.
func width() -> float:
	return _full_width() * _scale


func _full_width() -> float:
	return maxf(WIDTH, _panel.get_combined_minimum_size().x)


func _apply_slide(value: float) -> void:
	slide = value
	var margins := _panel.get_theme_stylebox("panel").get_minimum_size().y
	_scale = UiScale.of(size, column.get_combined_minimum_size().y + margins)
	var w := _full_width()
	_panel.scale = Vector2(_scale, _scale)
	_panel.size = Vector2(w, size.y / _scale)
	_panel.position = Vector2(size.x - value * w * _scale, 0.0)
	_panel.visible = value > 0.0
	slid.emit()


## A row with an icon and a label.
static func icon_row(box: Control, icon_name: String, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	box.add_child(row)
	var icon := TextureRect.new()
	icon.texture = Icons.get_icon(icon_name)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	row.add_child(icon)
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row


## Slider row with an icon, a label and an editable value. Right-click resets it.
static func add_slider(box: Control, text: String, icon_name: String, from: float, to: float, step: float,
		format: String, default: float, tip: String, setter: Callable) -> HSlider:
	var header := icon_row(box, icon_name, text)
	var value := LineEdit.new()
	value.custom_minimum_size.x = 64
	header.add_child(value)
	var slider := HSlider.new()
	slider.min_value = from
	slider.max_value = to
	slider.step = step
	slider.tooltip_text = tip + "
Right-click to reset."
	slider.focus_mode = Control.FOCUS_NONE
	var show_value := func(): value.text = format % slider.value
	slider.value_changed.connect(func(v: float):
		setter.call(v)
		show_value.call()) # the setter may clamp it
	box.add_child(slider)
	Field.number(slider, value, func(): return default, show_value)
	return slider


## Dimmed help text at the bottom of a drawer.
static func add_help(box: Control, text: String) -> void:
	box.add_child(HSeparator.new())
	var help := Label.new()
	help.text = text
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	box.add_child(help)
