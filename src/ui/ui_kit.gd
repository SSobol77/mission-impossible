# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Builders for code-built screens (briefing, pause, results, menus) on top of the project theme
## (`UiTheme`, M3-12): looks come only from theme type variations, never from per-control
## overrides. Buttons are focusable so keyboard and gamepad navigate with the built-in `ui_*`
## actions; touch presses arrive as emulated mouse clicks. Buttons play the UI tap sound
## (`UiSounds`); "back" buttons play the back sound.
class_name UiKit
extends RefCounted

const INK: Color = UiTheme.INK
const BACKDROP: Color = UiTheme.BACKDROP
## Smallest side of a touch target in viewport units: ≥ 48 dp on every supported screen once UiScale
## has scaled the UI (phones 360-411 dp tall, tablets; docs/assets/14-ui.md §6, M6-08).
const TOUCH_TARGET: float = 80.0
const MIN_BUTTON: Vector2 = Vector2(320, TOUCH_TARGET)
const MIN_STEPPER: Vector2 = Vector2(96, TOUCH_TARGET)


## Label with a theme type variation (`UiTheme.TITLE`, `HEADING`, `DIM`, ...; empty = body text).
static func label(text: String, variation: StringName = &"") -> Label:
	var l: Label = Label.new()
	l.text = text
	l.theme_type_variation = variation
	if variation == UiTheme.TITLE or variation == UiTheme.HEADING:
		# Large text (long translations, 150 % text scale) wraps inside its column (M7-09).
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Menu button; `sound` is the UI sound played on press (`UiSounds.TAP` or `UiSounds.BACK`).
static func button(text: String, on_pressed: Callable, sound: StringName = UiSounds.TAP) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.custom_minimum_size = MIN_BUTTON
	# Long translations (Russian, pseudolocalised +35 %) wrap instead of widening the screen (M7-08).
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	var scroll: ScrollContainer = scroll_area()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(scroll)
	var center: CenterContainer = CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(min_width, 0)
	center.add_child(panel)
	var box: VBoxContainer = vbox()
	panel.add_child(box)
	return box


## Vertical-only scroll area that follows the focused control (gamepad, keyboard) and scrolls by
## dragging on touch screens. A child with SIZE_EXPAND_FILL fills it when it is smaller (M6-08:
## phone screens are ~600 units tall after UiScale, so long pages scroll instead of overflowing).
static func scroll_area() -> ScrollContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return scroll


## Column with `content` in a scroll area and `actions` pinned below it, so the main buttons of a
## page stay visible on short (phone) screens however long the content is.
static func pinned_column(content: Control, actions: Control) -> VBoxContainer:
	var column: VBoxContainer = vbox()
	var scroll: ScrollContainer = scroll_area()
	scroll.add_child(content)
	column.add_child(scroll)
	column.add_child(actions)
	return column


## Links the buttons into a vertical focus loop (gamepad/keyboard) and focuses the first one.
## With `quiet` its focus ring stays hidden until a key or the gamepad moves the focus.
static func focus_chain(buttons: Array[Button], quiet: bool = false) -> void:
	for i: int in buttons.size():
		var b: Button = buttons[i]
		var prev: Button = buttons[(i - 1 + buttons.size()) % buttons.size()]
		var next: Button = buttons[(i + 1) % buttons.size()]
		b.focus_neighbor_top = b.get_path_to(prev)
		b.focus_neighbor_bottom = b.get_path_to(next)
		b.focus_neighbor_left = b.get_path_to(prev)
		b.focus_neighbor_right = b.get_path_to(next)
	if not buttons.is_empty() and buttons[0].is_inside_tree():
		buttons[0].grab_focus(quiet)
