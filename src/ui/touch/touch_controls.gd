# SPDX-License-Identifier: GPL-2.0-only
## On-screen touch controls (UI-HUD-TOUCH): radar-centered stick, FIRE, 2ND, altitude ▲/▼, SPECIAL, pause.
##
## UI layer only: receives screen-touch events, feeds them into a TouchState (read by
## TouchInputSource each physics tick) and draws the controls. Layout comes from TouchLayout with
## the safe area, screen density and the user's size / opacity / handedness settings; it is rebuilt
## on resize and settings change. On desktop the controls can be tried with the mouse
## (`emulate_with_mouse`, one finger) — start the game with `-- --touch` to enable them.
## Gamepad on mobile (M6-09): while a gamepad is the active input device (`InputDevice`) the controls
## are hidden and release every finger; the next touch shows them again. The radar stays in the HUD.
class_name TouchControls
extends Control

signal pause_requested
signal layout_changed

## i18n keys of the worded buttons and symbols of the others (the same in every language).
const LABELS: Dictionary[TouchLayout.TouchButton, String] = {
	TouchLayout.TouchButton.FIRE: "TOUCH_FIRE",
	TouchLayout.TouchButton.SECONDARY: "TOUCH_SECONDARY",
	TouchLayout.TouchButton.ALTITUDE_UP: "▲",
	TouchLayout.TouchButton.ALTITUDE_DOWN: "▼",
	TouchLayout.TouchButton.SPECIAL: "TOUCH_SPECIAL",
	TouchLayout.TouchButton.PAUSE: "II",
}
## Desktop preview: lay out as on a phone whose landscape height is this many dp (typical phones
## are 360-412 dp tall in landscape); real desktop DPI would make the controls tiny.
const PREVIEW_HEIGHT_DP: float = 380.0
## Text size and largest text width as shares of the button radius (a long word gets smaller).
const LABEL_SIZE: float = 0.55
const LABEL_WIDTH: float = 1.6
const COLOR_FILL: Color = Color(0.106, 0.165, 0.29)  # Blue dark #1B2A4A
const COLOR_EDGE: Color = Color(0.373, 0.827, 0.953)  # Blue accent #5FD3F3
const COLOR_PRESSED: Color = Color(0.176, 0.424, 0.875)  # Blue primary #2D6CDF
const COLOR_TEXT: Color = Color(0.902, 0.933, 0.949)  # Snow #E6EEF2

## Lets the mouse act as one finger (desktop testing). Restored when the controls leave the tree.
@export var emulate_with_mouse: bool = false

var state: TouchState
var layout: TouchLayout
var opacity: float = 0.8

var _previous_emulation: bool = false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	state = TouchState.new(TouchLayout.new(Vector2(1920.0, 1080.0), Rect2(), 1.0))


func _ready() -> void:
	update_visibility_for(InputDevice.active)
	rebuild_layout()
	get_viewport().size_changed.connect(rebuild_layout)
	SafeArea.notifier().insets_changed.connect(rebuild_layout)
	Settings.settings_changed.connect(_on_settings_changed)
	state.button_pressed.connect(_on_button_pressed)
	_previous_emulation = Input.emulate_touch_from_mouse
	if emulate_with_mouse:
		Input.emulate_touch_from_mouse = true


func _exit_tree() -> void:
	if emulate_with_mouse:
		Input.emulate_touch_from_mouse = _previous_emulation


## True on touch devices, mobile exports, or when the user passed `--touch` after `--`.
static func touch_mode_requested() -> bool:
	return (
		DisplayServer.is_touchscreen_available()
		or OS.has_feature("mobile")
		or OS.get_cmdline_user_args().has("--touch")
	)


## Recomputes the layout for the current viewport, safe area, density and settings.
func rebuild_layout() -> void:
	var vp_size: Vector2 = get_viewport_rect().size
	var window_size: Vector2 = Vector2(DisplayServer.window_get_size())
	var density: float = TouchLayout.density(DisplayServer.screen_get_dpi(), window_size.y, vp_size.y)
	if emulate_with_mouse:
		density = vp_size.y / PREVIEW_HEIGHT_DP
	var user_scale: float = Settings.get_value(&"controls", &"touch_scale")
	var mirror: bool = Settings.get_value(&"controls", &"left_handed")
	var user_opacity: float = Settings.get_value(&"controls", &"touch_opacity")
	opacity = clampf(user_opacity, 0.3, 1.0)
	layout = TouchLayout.new(vp_size, safe_area_in_viewport(vp_size, window_size), density, user_scale, mirror)
	state.set_layout(layout)
	queue_redraw()
	layout_changed.emit()


## Display safe area (notch, cut-outs, rounded corners) converted to viewport coordinates.
static func safe_area_in_viewport(vp_size: Vector2, window_size: Vector2) -> Rect2:
	return SafeArea.rect_in(vp_size, window_size)


func _input(event: InputEvent) -> void:
	InputDevice.observe(event)
	if update_visibility_for(InputDevice.active):
		return
	if state.handle_event(event):
		get_viewport().set_input_as_handled()
		queue_redraw()


## Hides the controls while `device` is a gamepad. Returns true when they are hidden (the event is
## then not a touch-control event). Hiding releases held fingers so no intent sticks.
func update_visibility_for(device: InputDevice.Kind) -> bool:
	var hide_controls: bool = device == InputDevice.Kind.GAMEPAD
	if hide_controls and visible:
		state.release_all()
	visible = not hide_controls
	return hide_controls


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		state.release_all()
		queue_redraw()


func _draw() -> void:
	if layout == null:
		return
	_draw_stick()
	var font: Font = get_theme_default_font()
	for button: TouchLayout.TouchButton in layout.centers:
		var center: Vector2 = layout.centers[button]
		var radius: float = layout.radii[button]
		var pressed: bool = state.is_pressed(button)
		var fill: Color = (COLOR_PRESSED if pressed else COLOR_FILL) * Color(1, 1, 1, opacity * 0.75)
		draw_circle(center, radius, fill)
		draw_arc(center, radius, 0.0, TAU, 48, COLOR_EDGE * Color(1, 1, 1, opacity), maxf(2.0, radius * 0.06), true)
		var text: String = tr(LABELS[button])
		var size: int = label_font_size(font, text, radius)
		var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, size)
		var baseline: Vector2 = center + Vector2(-text_size.x * 0.5, size * 0.35)
		draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, COLOR_TEXT * Color(1, 1, 1, opacity))


## Font size of a button label: `LABEL_SIZE` of the radius, smaller when the word would not fit.
static func label_font_size(font: Font, text: String, radius: float) -> int:
	var wanted: int = int(radius * LABEL_SIZE)
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, wanted).x
	return wanted if width <= radius * LABEL_WIDTH else int(wanted * radius * LABEL_WIDTH / width)


func _draw_stick() -> void:
	var alpha: float = opacity * (0.9 if state.is_stick_active() else 0.35)
	var origin: Vector2 = layout.stick_center
	draw_circle(origin, layout.stick_radius, COLOR_FILL * Color(1, 1, 1, alpha * 0.18))
	draw_arc(origin, layout.stick_radius, 0.0, TAU, 64, COLOR_EDGE * Color(1, 1, 1, alpha), 3.0, true)
	var knob: Vector2 = origin + state.stick_vector * layout.stick_radius
	draw_circle(knob, layout.stick_radius * 0.42, COLOR_PRESSED * Color(1, 1, 1, alpha))


func _on_button_pressed(button: TouchLayout.TouchButton) -> void:
	if button == TouchLayout.TouchButton.PAUSE:
		pause_requested.emit()


func _on_settings_changed(section: StringName, _key: StringName, _value: Variant) -> void:
	if section == &"controls":
		rebuild_layout()
