# Copyright (c) 2026 Daniel Hunter Drury. All rights reserved. GoDNA License Agreement (LICENSE.md).
@tool
extends RefCounted
## Value field helpers. The number next to a slider can be typed into, even past the slider's range, and
## right-clicking a slider, number or colour resets it.

## For the panels' help text.
const HELP := "Click a number to type any value, even past the slider's ends.\nRight-click any field to reset it."


## Hooks up `edit` as the typed-in value for `slider`. Enter or clicking away applies it, and trailing units like the
## "x" in "1.5x" are ignored. Escape or non-numbers keep the old value. Without `refresh`, the caller has to keep
## `edit` up to date, skipping it while it has focus.
static func number(slider: Range, edit: LineEdit, default: Callable, refresh := Callable()) -> void:
	slider.allow_greater = true
	slider.allow_lesser = true
	edit.flat = true
	edit.context_menu_enabled = false
	edit.select_all_on_focus = true
	edit.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	edit.focus_mode = Control.FOCUS_CLICK
	edit.tooltip_text = "Click to type a value. Right-click to reset."
	if slider.tooltip_text.is_empty():
		slider.tooltip_text = "Right-click to reset."
	var state := {"typed": false} # edited since it got focus
	edit.focus_entered.connect(func(): state.typed = false)
	edit.text_changed.connect(func(_text: String): state.typed = true)
	var commit := func():
		if state.typed:
			state.typed = false
			var typed := parse(edit.text)
			if not is_nan(typed):
				slider.value = typed
		if refresh.is_valid():
			refresh.call()
	edit.focus_exited.connect(commit)
	edit.text_submitted.connect(func(_text: String):
		commit.call()
		edit.release_focus())
	edit.gui_input.connect(func(event: InputEvent):
		var key := event as InputEventKey
		if key and key.pressed and key.keycode == KEY_ESCAPE:
			state.typed = false
			edit.release_focus()
			edit.accept_event())
	var reset := func():
		state.typed = false
		slider.value = default.call()
		edit.release_focus()
		if refresh.is_valid():
			refresh.call()
	on_right_click(slider, reset)
	on_right_click(edit, reset)


## Right-clicking `control` resets the colour to `default.call()`. For a ColorPicker this covers all its parts.
static func color(control: Control, default: Callable, apply: Callable) -> void:
	var reset := func():
		var c: Color = default.call()
		control.set(&"color", c)
		apply.call(c)
	var parts: Array[Control] = [control]
	if control is ColorPicker:
		parts.append_array(_descendants(control))
	for part in parts:
		on_right_click(part, reset)
	if control.tooltip_text.is_empty():
		control.tooltip_text = "Right-click to reset."


## Calls `action` when `control` is right-clicked.
static func on_right_click(control: Control, action: Callable) -> void:
	control.gui_input.connect(func(event: InputEvent):
		var button := event as InputEventMouseButton
		if button and button.pressed and button.button_index == MOUSE_BUTTON_RIGHT:
			action.call()
			control.accept_event())


## The number at the start of `text` ("1.5x" -> 1.5, "-20°" -> -20), or NAN.
static func parse(text: String) -> float:
	var found := RegEx.create_from_string("^\\s*[-+]?(\\d+\\.?\\d*|\\.\\d+)([eE][-+]?\\d+)?").search(text.replace(",", "."))
	return found.get_string().to_float() if found else NAN


static func _descendants(node: Node) -> Array[Control]:
	var out: Array[Control] = []
	for child in node.get_children(true):
		if child is Control:
			out.append(child)
		out.append_array(_descendants(child))
	return out
