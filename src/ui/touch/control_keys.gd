# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Key names beside the flight controls on a computer (M8-19): the first keyboard key bound to each action, as the
## player's keyboard names it, or the gamepad button while a gamepad is in use.
class_name ControlKeys
extends RefCounted

const PAD: Dictionary[StringName, String] = {
	InputActions.FIRE_PRIMARY: "RT",
	InputActions.FIRE_SECONDARY: "RB",
	InputActions.SPECIAL: "A",
	InputActions.PAUSE: "START",
	InputActions.VIEW: "RS",
}
const BUTTON_ACTIONS: Dictionary[TouchLayout.TouchButton, StringName] = {
	TouchLayout.TouchButton.FIRE: InputActions.FIRE_PRIMARY,
	TouchLayout.TouchButton.SECONDARY: InputActions.FIRE_SECONDARY,
	TouchLayout.TouchButton.SPECIAL: InputActions.SPECIAL,
	TouchLayout.TouchButton.PAUSE: InputActions.PAUSE,
	TouchLayout.TouchButton.VIEW: InputActions.VIEW,
}
## Side of the stick -> action.
const STICK_ACTIONS: Dictionary[Vector2, StringName] = {
	Vector2.LEFT: InputActions.STEER_LEFT,
	Vector2.RIGHT: InputActions.STEER_RIGHT,
	Vector2.UP: InputActions.ALTITUDE_DOWN,
	Vector2.DOWN: InputActions.ALTITUDE_UP,
}
const NAMES: Dictionary[Key, String] = {KEY_ESCAPE: "ESC", KEY_UP: "↑", KEY_DOWN: "↓", KEY_LEFT: "←", KEY_RIGHT: "→"}
const FONT_SHARE: float = 0.15
const FILL: Color = Color(0.05, 0.09, 0.13, 0.88)


## Name of the key for `action` on the active device; "" when it has none.
static func name_of(action: StringName) -> String:
	if InputDevice.is_flight_stick():
		return _stick_name(action)
	if InputDevice.active == InputDevice.Kind.GAMEPAD:
		return PAD.get(action, "")
	if not InputMap.has_action(action):
		return ""
	for event: InputEvent in InputMap.action_get_events(action):
		var key: InputEventKey = event as InputEventKey
		if key == null:
			continue
		var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		return _key_name(code)
	return ""


## Number printed on the button of a flight stick, which counts from 1.
static func _stick_name(action: StringName) -> String:
	for control: Variant in InputActions.STICK.get(action, []):
		if control is int:
			var button: int = control
			return "" if button >= JOY_BUTTON_DPAD_UP else str(button + 1)
	return ""


static func _key_name(code: Key) -> String:
	if code == KEY_SPACE:
		return TranslationServer.translate(&"KEY_SPACE")
	if NAMES.has(code):
		return NAMES[code]
	# The letter on the player's own keyboard layout, where there is a keyboard to ask.
	var label: Key = KEY_NONE
	if DisplayServer.get_name() != "headless":
		label = DisplayServer.keyboard_get_label_from_physical(code)
	return OS.get_keycode_string(label if label != KEY_NONE else code).to_upper()


static func draw(controls: TouchControls, font: Font) -> void:
	var layout: TouchLayout = controls.layout
	var size: int = roundi(layout.radii[TouchLayout.TouchButton.FIRE] * FONT_SHARE)
	for button: TouchLayout.TouchButton in BUTTON_ACTIONS:
		var at: Vector2 = layout.centers[button] + Vector2(0.0, layout.radii[button] * 0.93)
		_cap(controls, font, size, name_of(BUTTON_ACTIONS[button]), at)
	if InputDevice.is_flight_stick():
		return
	if InputDevice.active == InputDevice.Kind.GAMEPAD:
		_cap(controls, font, size, "LS", layout.stick_center + Vector2.LEFT * layout.radar_radius * 0.92)
		_cap(controls, font, size, "RS", layout.stick_center + Vector2.DOWN * layout.radar_radius * 0.92)
		_cap(controls, font, size, "LS", Vector2(layout.lever_rect.get_center().x, layout.lever_rect.end.y))
		return
	for side: Vector2 in STICK_ACTIONS:
		var place: Vector2 = layout.stick_center + side * layout.radar_radius * 0.92
		_cap(controls, font, size, name_of(STICK_ACTIONS[side]), place)
	var slot: Rect2 = layout.lever_rect
	_cap(controls, font, size, name_of(InputActions.THROTTLE_UP), Vector2(slot.get_center().x, slot.position.y))
	_cap(controls, font, size, name_of(InputActions.THROTTLE_DOWN), Vector2(slot.get_center().x, slot.end.y))


## Small dark key cap with a cyan rim around `text`, centred on `at`.
static func _cap(controls: TouchControls, font: Font, size: int, text: String, at: Vector2) -> void:
	if text == "":
		return
	var extent: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var box: Rect2 = Rect2(Vector2.ZERO, Vector2(maxf(extent.x + size * 0.9, size * 1.6), size * 1.5))
	box.position = at - box.size * 0.5
	var alpha: float = controls.opacity
	controls.draw_rect(box, Color(FILL, FILL.a * alpha))
	controls.draw_rect(box, Color(UiFlightTheme.CYAN, 0.75 * alpha), false, maxf(size * 0.08, 1.5))
	var baseline: Vector2 = at + Vector2(-extent.x * 0.5, size * 0.355)
	controls.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(UiFlightTheme.WHITE, alpha))
