# SPDX-License-Identifier: GPL-2.0-only
## Builders for code-built screens (briefing, pause, results, menus) on top of the project theme
## (`UiTheme`, M3-12): looks come only from theme type variations, never from per-control
## overrides. Buttons are focusable so keyboard and gamepad navigate with the built-in `ui_*`
## actions; touch presses arrive as emulated mouse clicks. Buttons play the UI tap sound
## (`UiSounds`); "back" buttons play the back sound.
class_name UiKit
extends RefCounted

const INK: Color = UiTheme.INK
const BACKDROP: Color = UiTheme.BACKDROP
## Touch target: ≥ 48 dp everywhere (docs/assets/14-ui.md §6); menu buttons are larger.
const MIN_BUTTON: Vector2 = Vector2(320, 72)
const MIN_STEPPER: Vector2 = Vector2(96, 72)


## Label with a theme type variation (`UiTheme.TITLE`, `HEADING`, `DIM`, ...; empty = body text).
static func label(text: String, variation: StringName = &"") -> Label:
	var l: Label = Label.new()
	l.text = text
	l.theme_type_variation = variation
	return l


## Menu button; `sound` is the UI sound played on press (`UiSounds.TAP` or `UiSounds.BACK`).
static func button(text: String, on_pressed: Callable, sound: StringName = UiSounds.TAP) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.custom_minimum_size = MIN_BUTTON
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(UiSounds.play.bind(sound))
	b.pressed.connect(on_pressed)
	return b


## Small square stepper button ("<", ">").
static func stepper(text: String, on_pressed: Callable) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.custom_minimum_size = MIN_STEPPER
	b.focus_mode = Control.FOCUS_ALL
	b.theme_type_variation = UiTheme.STEPPER
	b.pressed.connect(UiSounds.play.bind(UiSounds.TAP))
	b.pressed.connect(on_pressed)
	return b


static func vbox(variation: StringName = UiTheme.MENU_BOX) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.theme_type_variation = variation
	return box


static func hbox(variation: StringName = UiTheme.WIDE_ROW) -> HBoxContainer:
	var box: HBoxContainer = HBoxContainer.new()
	box.theme_type_variation = variation
	return box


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
	var box: VBoxContainer = vbox()
	panel.add_child(box)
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
