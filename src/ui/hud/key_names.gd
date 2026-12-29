# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Name of the key, gamepad button or joystick button that triggers an action on the device in use (M8-41), as the
## player's own keyboard names it.
class_name KeyNames
extends RefCounted

const PAD: Dictionary[StringName, String] = {
	InputActions.VIEW: "RS",
	InputActions.WEAPON: "X",
	InputActions.PHOTO: "A",
	InputActions.ASSIST: "LB",
}
## Signs shown instead of the names of their keys.
const SIGNS: Dictionary[Key, String] = {KEY_EQUAL: "+", KEY_MINUS: "−"}


## "" when the active device has none.
static func of(action: StringName) -> String:
	if InputDevice.is_flight_stick():
		return _stick_name(action)
	if InputDevice.active == InputDevice.Kind.GAMEPAD:
		return PAD.get(action, "")
	if not InputMap.has_action(action):
		return ""
	for event: InputEvent in InputMap.action_get_events(action):
		var key: InputEventKey = event as InputEventKey
		if key != null:
			return _key_name(key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)
	return ""


## Number printed on the button of a flight stick, which counts from 1.
static func _stick_name(action: StringName) -> String:
	for control: Variant in InputActions.STICK.get(action, []):
		if control is int:
			var button: int = control
			return str(button + 1)
	return ""


static func _key_name(code: Key) -> String:
	if SIGNS.has(code):
		return SIGNS[code]
	var label: Key = KEY_NONE
	if DisplayServer.get_name() != "headless":
		label = DisplayServer.keyboard_get_label_from_physical(code)
	return OS.get_keycode_string(label if label != KEY_NONE else code).to_upper()
