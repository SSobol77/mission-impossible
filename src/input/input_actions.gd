# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Default InputMap actions for keyboard/mouse and gamepad (docs/06-controls-ux.md §1).
##
## Installed from code rather than project.godot so that the bindings live in one reviewed
## place and later rebinding (M5) can restore defaults. `install()` is idempotent and never
## overwrites an action that already exists (user rebinding wins).
## Gamepad bindings use device -1 (all devices), so hot-plugged pads work without re-binding.
class_name InputActions
extends RefCounted

const STEER_LEFT: StringName = &"steer_left"
const STEER_RIGHT: StringName = &"steer_right"
const THROTTLE_UP: StringName = &"throttle_up"
const THROTTLE_DOWN: StringName = &"throttle_down"
const FIRE_PRIMARY: StringName = &"fire_primary"
const FIRE_SECONDARY: StringName = &"fire_secondary"
## Elevator stick: pulled back = climb, pushed forward = dive.
const ALTITUDE_UP: StringName = &"altitude_up"
const ALTITUDE_DOWN: StringName = &"altitude_down"
const LOOP: StringName = &"loop"
const SPECIAL: StringName = &"special"
const PAUSE: StringName = &"pause"
## Wingman commands (M4-06): HUD commands, not part of the ControlIntent.
const WINGMAN_ATTACK: StringName = &"wingman_attack"
const WINGMAN_COVER: StringName = &"wingman_cover"
const WINGMAN_GROUND: StringName = &"wingman_ground"
## Hangar stop at a friendly airfield (M7-05 finale): opens the aircraft swap overlay; HUD command.
const HANGAR: StringName = &"hangar"
## Switches between the view behind the aircraft and the view from above (M8-21); HUD command.
const VIEW: StringName = &"flight_view"

## Analog actions keep their own dead zone at 0; DeviceInputSource applies the radial dead zone
## and response curve from Settings to the stick vector instead.
const ANALOG_DEADZONE: float = 0.0
const DIGITAL_DEADZONE: float = 0.5


## All gameplay actions in a stable order (used by tests and the rebinding UI).
static func all() -> Array[StringName]:
	return [
		STEER_LEFT,
		STEER_RIGHT,
		THROTTLE_UP,
		THROTTLE_DOWN,
		FIRE_PRIMARY,
		FIRE_SECONDARY,
		ALTITUDE_UP,
		ALTITUDE_DOWN,
		LOOP,
		SPECIAL,
		PAUSE,
		WINGMAN_ATTACK,
		WINGMAN_COVER,
		WINGMAN_GROUND,
		HANGAR,
		VIEW,
	]


## Adds any missing default action. Returns the number of actions created.
static func install() -> int:
	var created: int = 0
	created += _ensure(STEER_LEFT, ANALOG_DEADZONE, [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)])
	created += _ensure(STEER_RIGHT, ANALOG_DEADZONE, [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)])
	created += _ensure(THROTTLE_UP, ANALOG_DEADZONE, [_key(KEY_W), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	created += _ensure(THROTTLE_DOWN, ANALOG_DEADZONE, [_key(KEY_S), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	created += _ensure(
		FIRE_PRIMARY, DIGITAL_DEADZONE, [_key(KEY_SPACE), _mouse(MOUSE_BUTTON_LEFT), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)]
	)
	created += _ensure(
		FIRE_SECONDARY, DIGITAL_DEADZONE, [_key(KEY_F), _mouse(MOUSE_BUTTON_RIGHT), _button(JOY_BUTTON_RIGHT_SHOULDER)]
	)
	# Like a fighter stick: Down arrow and right stick toward the pilot raise the nose.
	created += _ensure(
		ALTITUDE_UP, ANALOG_DEADZONE, [_key(KEY_DOWN), _axis(JOY_AXIS_RIGHT_Y, 1.0), _button(JOY_BUTTON_DPAD_UP)]
	)
	created += _ensure(
		ALTITUDE_DOWN, ANALOG_DEADZONE, [_key(KEY_UP), _axis(JOY_AXIS_RIGHT_Y, -1.0), _button(JOY_BUTTON_DPAD_DOWN)]
	)
	created += _ensure(LOOP, DIGITAL_DEADZONE, [_key(KEY_E), _button(JOY_BUTTON_LEFT_SHOULDER)])
	created += _ensure(SPECIAL, DIGITAL_DEADZONE, [_key(KEY_R), _button(JOY_BUTTON_A)])
	created += _ensure(PAUSE, DIGITAL_DEADZONE, [_key(KEY_ESCAPE), _button(JOY_BUTTON_START)])
	created += _ensure(WINGMAN_ATTACK, DIGITAL_DEADZONE, [_key(KEY_1), _button(JOY_BUTTON_DPAD_LEFT)])
	created += _ensure(WINGMAN_COVER, DIGITAL_DEADZONE, [_key(KEY_2), _button(JOY_BUTTON_Y)])
	created += _ensure(WINGMAN_GROUND, DIGITAL_DEADZONE, [_key(KEY_3), _button(JOY_BUTTON_DPAD_RIGHT)])
	created += _ensure(HANGAR, DIGITAL_DEADZONE, [_key(KEY_H), _button(JOY_BUTTON_BACK)])
	created += _ensure(VIEW, DIGITAL_DEADZONE, [_key(KEY_V), _button(JOY_BUTTON_RIGHT_STICK)])
	# Godot's built-in UI actions carry no face buttons: menus need A = accept, B = cancel.
	_ensure_event(&"ui_accept", _button(JOY_BUTTON_A))
	_ensure_event(&"ui_cancel", _button(JOY_BUTTON_B))
	return created


## Adds `event` to an existing action unless an equal binding is already there.
static func _ensure_event(action: StringName, event: InputEvent) -> void:
	if not InputMap.has_action(action) or InputMap.action_has_event(action, event):
		return
	InputMap.action_add_event(action, event)


static func _ensure(action: StringName, deadzone: float, events: Array[InputEvent]) -> int:
	if InputMap.has_action(action):
		return 0
	InputMap.add_action(action, deadzone)
	for event: InputEvent in events:
		InputMap.action_add_event(action, event)
	return 1


static func _key(keycode: Key) -> InputEvent:
	var e: InputEventKey = InputEventKey.new()
	# Physical keys keep WASD in the same place on AZERTY/QWERTZ layouts.
	e.physical_keycode = keycode
	return e


static func _mouse(button: MouseButton) -> InputEvent:
	var e: InputEventMouseButton = InputEventMouseButton.new()
	e.button_index = button
	return e


static func _button(button: JoyButton) -> InputEvent:
	var e: InputEventJoypadButton = InputEventJoypadButton.new()
	e.device = -1
	e.button_index = button
	return e


static func _axis(axis: JoyAxis, direction: float) -> InputEvent:
	var e: InputEventJoypadMotion = InputEventJoypadMotion.new()
	e.device = -1
	e.axis = axis
	e.axis_value = direction
	return e
