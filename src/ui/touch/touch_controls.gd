# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## On-screen touch controls (UI-HUD-TOUCH): radar-centered flight stick, FIRE, 2ND, SPECIAL,
## throttle lever, pause.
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

## i18n keys of the worded buttons; the others have only their pictogram.
const LABELS: Dictionary[TouchLayout.TouchButton, String] = {
	TouchLayout.TouchButton.FIRE: "TOUCH_FIRE",
	TouchLayout.TouchButton.SECONDARY: "TOUCH_SECONDARY",
	TouchLayout.TouchButton.SPECIAL: "TOUCH_SPECIAL",
	TouchLayout.TouchButton.PAUSE: "",
}
## Pictogram of each button and its look on the round metal plate (M8-17): width and middle of the pictogram,
## middle and size of the word, all as shares of the button radius.
const ICONS: Dictionary[TouchLayout.TouchButton, Array] = {
	TouchLayout.TouchButton.FIRE: ["icon_touch_bullet", 0.96, -0.12, 0.62, 0.25],
	TouchLayout.TouchButton.SECONDARY: ["icon_touch_rocket", 0.8, -0.18, 0.6, 0.33],
	TouchLayout.TouchButton.SPECIAL: ["icon_touch_camera", 0.82, -0.18, 0.6, 0.33],
	TouchLayout.TouchButton.PAUSE: ["icon_touch_pause", 0.5, 0.0, 0.0, 0.0],
}
## Lever picture in picture pixels: body inside the picture, its end caps, knob radius.
const LEVER_BODY: Rect2 = Rect2(32, 10, 213, 569)
const LEVER_CAP: float = 205.0
const KNOB_RADIUS: float = 92.0
const PRESSED_TINT: Color = Color(1.5, 1.6, 1.7, 1.0)
const LEVER_LABEL: String = "TOUCH_THROTTLE"
## Desktop preview: lay out as on a phone whose landscape height is this many dp (typical phones
## are 360-412 dp tall in landscape); real desktop DPI would make the controls tiny.
const PREVIEW_HEIGHT_DP: float = 380.0
## Text size on the lever's knob and largest width of a word as shares of the radius (a long word gets smaller).
const KNOB_TEXT: float = 0.5
const WORD_WIDTH: float = 1.12
const COLOR_FILL: Color = Color(0.106, 0.165, 0.29)  # Blue dark #1B2A4A
const COLOR_EDGE: Color = Color(0.373, 0.827, 0.953)  # Blue accent #5FD3F3
const COLOR_PRESSED: Color = Color(0.176, 0.424, 0.875)  # Blue primary #2D6CDF
const COLOR_WORD: Color = Color(0.74, 0.8, 0.84)

## Lets the mouse act as one finger (desktop testing). Restored when the controls leave the tree.
@export var emulate_with_mouse: bool = false

var state: TouchState
var layout: TouchLayout
var opacity: float = 0.8

var _previous_emulation: bool = false
## Pictures by name; a texture that only `_draw` knows would be freed before the frame is drawn.
var _pictures: Dictionary[String, Texture2D] = {}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for art: String in ["touch_button", "touch_fire", "touch_knob", "touch_lever"]:
		_pictures[art] = UiScreenTheme.picture(art)
	for look: Array in ICONS.values():
		var icon: String = look[0]
		_pictures[icon] = UiScreenTheme.picture(icon)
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
	var font: Font = get_theme_font(&"font", UiDialogTheme.REASON)
	for button: TouchLayout.TouchButton in layout.centers:
		_draw_button(font, button)
	_draw_lever(font)


func _draw_button(font: Font, button: TouchLayout.TouchButton) -> void:
	var center: Vector2 = layout.centers[button]
	var radius: float = layout.radii[button]
	var tint: Color = _tint(state.is_pressed(button))
	var plate: String = "touch_fire" if button == TouchLayout.TouchButton.FIRE else "touch_button"
	draw_texture_rect(_pictures[plate], _square(center, radius), false, tint)
	var look: Array = ICONS[button]
	var picture: Texture2D = _pictures[str(look[0])]
	var icon_width: float = look[1]
	var icon_y: float = look[2]
	var extent: Vector2 = picture.get_size() * (icon_width * radius / picture.get_width())
	draw_texture_rect(picture, Rect2(center + Vector2(0.0, icon_y * radius) - extent * 0.5, extent), false, tint)
	if LABELS[button] != "":
		var text_y: float = look[3]
		var text_size: float = look[4]
		_draw_label(font, tr(LABELS[button]), center + Vector2(0.0, text_y * radius), radius, text_size, WORD_WIDTH)


## Colour factor of the metal parts: the opacity of the settings, brighter under a finger.
func _tint(pressed: bool) -> Color:
	return Color(PRESSED_TINT if pressed else Color.WHITE, opacity)


static func _square(center: Vector2, radius: float) -> Rect2:
	return Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)


func _draw_label(font: Font, text: String, center: Vector2, radius: float, share: float, width_share: float) -> void:
	var font_size: int = label_font_size(font, text, radius, share, width_share)
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size).x
	var baseline: Vector2 = center + Vector2(-width * 0.5, font_size * 0.35)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(COLOR_WORD, opacity))


## Throttle lever: a slot with + at the fast end, - at the slow end and the knob on its notch.
func _draw_lever(font: Font) -> void:
	var slot: Rect2 = layout.lever_rect
	var scaling: float = slot.size.x / LEVER_BODY.size.x
	var picture: Texture2D = _pictures["touch_lever"]
	var extent: Vector2 = picture.get_size()
	var left: float = slot.position.x - LEVER_BODY.position.x * scaling
	var top: float = slot.position.y - LEVER_BODY.position.y * scaling
	var bottom: float = slot.end.y + (extent.y - LEVER_BODY.end.y) * scaling
	# The caps keep their form; only the rails between them follow the length of the slot.
	var cap: float = minf(LEVER_CAP * scaling, (bottom - top) * 0.5)
	var source: PackedFloat32Array = [0.0, LEVER_CAP, extent.y - LEVER_CAP, extent.y]
	var target: PackedFloat32Array = [top, top + cap, bottom - cap, bottom]
	for part: int in 3:
		var to: Rect2 = Rect2(left, target[part], extent.x * scaling, target[part + 1] - target[part])
		var from: Rect2 = Rect2(0.0, source[part], extent.x, source[part + 1] - source[part])
		if to.has_area():
			draw_texture_rect_region(picture, to, from, _tint(false))
	var half: float = slot.size.x * 0.5
	var mark: Vector2 = Vector2(half * 0.31, 0.0)
	var color: Color = Color(COLOR_WORD, opacity)
	for notch: int in [-1, 1]:
		if notch == state.throttle:
			continue
		var at: Vector2 = layout.lever_knob(notch)
		draw_line(at - mark, at + mark, color, half * 0.12)
		if notch > 0:
			draw_line(at - mark.orthogonal(), at + mark.orthogonal(), color, half * 0.12)
	var knob: Vector2 = layout.lever_knob(state.throttle)
	var radius: float = KNOB_RADIUS * scaling
	var held: bool = state.lever_finger != TouchState.NO_FINGER
	draw_texture_rect(_pictures["touch_knob"], _square(knob, radius), false, _tint(held))
	_draw_label(font, tr(LEVER_LABEL), knob, radius, KNOB_TEXT, WORD_WIDTH)


## Font size of a word: `share` of the radius, smaller when it would be wider than `width_share` of it.
static func label_font_size(
	font: Font, text: String, radius: float, share: float = KNOB_TEXT, width_share: float = WORD_WIDTH
) -> int:
	var wanted: int = int(radius * share)
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, wanted).x
	return wanted if width <= radius * width_share else int(wanted * radius * width_share / width)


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
