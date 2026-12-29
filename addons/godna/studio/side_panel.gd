# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends Control
## Slide-out control panel on the left edge. The gear button (or Tab) hides it, and while it's hidden `mini_text`
## shows next to the button, e.g. "REC 3.2 s". Add controls to `box` with the helpers below. Pages from begin_page()
## replace the panel's contents while they're open.

const Icons := preload("icons.gd")
const Field := preload("field.gd")
const UiScale := preload("ui_scale.gd")
const WIDTH := 400.0 # shrinks on small screens

## The panel's contents, top to bottom.
var box: VBoxContainer
## Pinned below the scrolling area, for things like a Bake button. Hidden while empty.
var footer: VBoxContainer
## Shown next to the gear button while the panel is hidden.
var mini_text := "":
	set(value):
		mini_text = value
		_mini.text = "" if _open else value

var _panel: PanelContainer
var _outer: VBoxContainer # `box` outside the current group
var _scroll: ScrollContainer
var _pages: VBoxContainer # the contents and every page, one shown at a time
var _contents: VBoxContainer # the panel's own contents (the first page)
var _before_page: VBoxContainer # `box` outside the page being built
var _scrolled := {} # page -> saved scroll position
var _toggle: Button
var _mini: Label
var _open := true
var _slide := 1.0 # 1 shown, 0 hidden
var _scale := 1.0
var _tween: Tween


func _init(title: String) -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE # let clicks outside the panel reach the camera
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.08, 0.1, 0.82)
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_right = 10
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel) # _apply_slide() positions it
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	footer = VBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	footer.visible = false
	footer.child_entered_tree.connect(func(_child: Node): footer.visible = true)
	column.add_child(footer)
	_pages = VBoxContainer.new()
	_pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_pages)
	box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	_pages.add_child(box)
	_contents = box
	var heading := Label.new()
	heading.text = title
	heading.add_theme_font_size_override("font_size", 22)
	box.add_child(heading)

	_toggle = Button.new()
	_toggle.custom_minimum_size = Vector2(36, 36)
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.tooltip_text = "Hide / show the controls (Tab)"
	_toggle.pressed.connect(toggle)
	_toggle.icon = Icons.get_icon(Icons.PANEL, 20)
	_toggle.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _toggle.icon == null:
		_toggle.text = "..."
	add_child(_toggle)
	_mini = Label.new()
	_mini.add_theme_font_size_override("font_size", 20)
	add_child(_mini)
	resized.connect(func(): _apply_slide(_slide))
	_apply_slide(_slide)


func is_open() -> bool:
	return _open


## Slides the panel out or back in.
func toggle() -> void:
	_open = not _open
	_mini.text = "" if _open else mini_text
	if _tween:
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_apply_slide, _slide, 1.0 if _open else 0.0, 0.25)


## Adds a captioned row with `control` and returns the row.
func row(caption: String, control: Control) -> HBoxContainer:
	var line := HBoxContainer.new()
	box.add_child(line)
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size.x = 96
	line.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(control)
	return line


## Adds a row of buttons; fill it with button().
func button_row() -> HBoxContainer:
	var line := HBoxContainer.new()
	box.add_child(line)
	return line


func button(line: HBoxContainer, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(action)
	line.add_child(b)
	return b


func check(text: String, on_toggled: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(on_toggled)
	box.add_child(c)
	return c


## A captioned slider row with an editable value at the end. Set the value's text yourself unless it has focus. Typed
## values can go past the slider's range. Right-click resets.
func slider(caption: String, from: float, to: float, step: float, value: float, on_changed: Callable,
		default: float) -> LineEdit:
	var s := HSlider.new()
	s.min_value = from
	s.max_value = to
	s.step = step
	s.allow_greater = true
	s.allow_lesser = true
	s.value = value
	s.focus_mode = Control.FOCUS_NONE
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(on_changed)
	var line := row(caption, s)
	var readout := LineEdit.new()
	readout.custom_minimum_size.x = 56
	line.add_child(readout)
	Field.number(s, readout, func(): return default)
	return readout


func wrapping_label() -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = WIDTH - 52 # minus margins and scroll bar
	box.add_child(label)
	return label


func separator() -> void:
	box.add_child(HSeparator.new())


## A separator and a heading that starts a group of controls.
func section(heading: String) -> void:
	separator()
	var label := Label.new()
	label.text = heading
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	box.add_child(label)


## Starts a group of controls that show and hide together. Everything goes into it until end_group().
func begin_group() -> VBoxContainer:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 8)
	box.add_child(group)
	_outer = box
	box = group
	return group


func end_group() -> void:
	box = _outer


## Starts a page that replaces the panel's contents when shown. Everything goes into it until end_page(). Begin it
## with page_header() so there's a Back button.
func begin_page() -> VBoxContainer:
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 8)
	page.visible = false
	_pages.add_child(page)
	_before_page = box
	box = page
	return page


func end_page() -> void:
	box = _before_page


## Adds a Back button and a title. Returns the title label.
func page_header(title: String, back: Callable) -> Label:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	box.add_child(line)
	var b := Button.new()
	b.text = "Back"
	b.icon = Icons.get_icon(Icons.BACK)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(back)
	line.add_child(b)
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 22)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(label)
	return label


## A full-width button with an arrow, for opening a page.
func page_button(text: String, action: Callable, icon_name := "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if icon_name:
		b.icon = Icons.get_icon(icon_name)
	b.pressed.connect(action)
	box.add_child(b)
	var arrow := TextureRect.new()
	arrow.texture = Icons.get_icon(Icons.OPEN_PAGE)
	arrow.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	arrow.offset_left = -26
	arrow.offset_right = -8
	b.add_child(arrow)
	return b


## A warning box, hidden until set_warning() gives it text. Returns its label.
func warning() -> Label:
	var frame := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1.0, 0.75, 0.25, 0.12)
	style.border_color = Color(1.0, 0.75, 0.25, 0.8)
	style.border_width_left = 3
	style.set_corner_radius_all(4)
	style.set_content_margin_all(8)
	frame.add_theme_stylebox_override("panel", style)
	frame.visible = false
	box.add_child(frame)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	frame.add_child(line)
	var icon := TextureRect.new()
	icon.texture = Icons.get_icon(Icons.WARNING)
	icon.self_modulate = Color(1.0, 0.82, 0.4)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	line.add_child(icon)
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = WIDTH - 52 - 43 # minus margins, scroll bar, padding and icon
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.62))
	line.add_child(label)
	return label


## Sets a warning's text, or hides it for "".
func set_warning(label: Label, text: String) -> void:
	label.text = text
	label.get_parent().get_parent().visible = not text.is_empty()


## Shows a page, or the main contents for null. Pages remember their scroll position.
func show_page(page: Control) -> void:
	var shown: Control = page if page else _contents
	var current := get_page()
	if (current if current else _contents) == shown:
		return
	_scrolled[current if current else _contents] = _scroll.scroll_vertical
	for child in _pages.get_children():
		child.visible = child == shown
	_scroll.scroll_vertical = 0
	var to: int = _scrolled.get(shown, 0)
	if to > 0 and is_inside_tree():
		await get_tree().process_frame # wait for the scroll range to update
		_scroll.scroll_vertical = to


## The page being shown, or null for the main contents.
func get_page() -> Control:
	for child in _pages.get_children():
		if child.visible and child != _contents:
			return child
	return null


## How far the panel currently reaches into the screen, so other UI can sit next to it.
func visible_width() -> float:
	return _slide * WIDTH * _scale


## Dimmed help text at the bottom of the panel.
func keys_help(text: String) -> void:
	separator()
	var keys := wrapping_label()
	keys.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	keys.text = "Tab hides this panel.\n" + text + "\n" + Field.HELP


func _apply_slide(value: float) -> void:
	_slide = value
	_scale = UiScale.of(size)
	_panel.scale = Vector2(_scale, _scale)
	_panel.size = Vector2(WIDTH, size.y / _scale)
	_panel.position = Vector2((value - 1.0) * WIDTH * _scale, 0.0)
	_panel.visible = value > 0.0
	_toggle.position = Vector2(value * WIDTH * _scale + 8, 12)
	_mini.position = _toggle.position + Vector2(46, 4)
