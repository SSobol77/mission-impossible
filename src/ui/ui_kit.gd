# SPDX-License-Identifier: GPL-2.0-only
## Small builders for code-built placeholder screens (briefing, pause, results) until the UI kit
## and theme of M3-12 replace them. Buttons are focusable so keyboard and gamepad navigate with the
## built-in `ui_*` actions; touch presses arrive as emulated mouse clicks.
class_name UiKit
extends RefCounted

const INK: Color = Color(0.0549, 0.0902, 0.149, 1)
const BACKDROP: Color = Color(0.0549, 0.0902, 0.149, 0.82)
const MIN_BUTTON: Vector2 = Vector2(320, 72)


static func label(text: String, font_size: int = 24) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", font_size)
	l.add_theme_color_override(&"font_outline_color", INK)
	l.add_theme_constant_override(&"outline_size", 4)
	return l


static func button(text: String, on_pressed: Callable, font_size: int = 28) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.custom_minimum_size = MIN_BUTTON
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override(&"font_size", font_size)
	b.pressed.connect(on_pressed)
	return b


## Full-screen dimmed backdrop with a centred panel; returns the panel's VBox for content.
static func centered_panel(parent: Node, name: String, min_width: float = 640.0) -> VBoxContainer:
	var backdrop: ColorRect = ColorRect.new()
	backdrop.name = name
	backdrop.color = BACKDROP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(backdrop)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(min_width, 0)
	center.add_child(panel)
	var margin: MarginContainer = MarginContainer.new()
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		margin.add_theme_constant_override(side, 32)
	panel.add_child(margin)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 16)
	margin.add_child(box)
	return box


## Links the buttons into a vertical focus loop (gamepad/keyboard) and focuses the first one.
static func focus_chain(buttons: Array[Button]) -> void:
	for i: int in buttons.size():
		var b: Button = buttons[i]
		var prev: Button = buttons[(i - 1 + buttons.size()) % buttons.size()]
		var next: Button = buttons[(i + 1) % buttons.size()]
		b.focus_neighbor_top = b.get_path_to(prev)
		b.focus_neighbor_bottom = b.get_path_to(next)
		b.focus_neighbor_left = b.get_path_to(prev)
		b.focus_neighbor_right = b.get_path_to(next)
	if not buttons.is_empty() and buttons[0].is_inside_tree():
		buttons[0].grab_focus()
