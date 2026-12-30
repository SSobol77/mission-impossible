# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Default InputMap actions for keyboard/mouse and gamepad (docs/06-controls-ux.md §1).
##
## Installed from code rather than project.godot so that the bindings live in one reviewed
## place and later rebinding (M5) can restore defaults. `install()` is idempotent and never
## overwrites the keys of an action that already exists (user rebinding wins).
## Gamepad bindings use device -1 (all devices), so hot-plugged pads work without re-binding. While a flight stick is
## connected each device has bindings of its own (M8-24).
class_name InputActions
extends RefCounted

const STEER_LEFT: StringName = &"steer_left"
const STEER_RIGHT: StringName = &"steer_right"
const THROTTLE_UP: StringName = &"throttle_up"
const THROTTLE_DOWN: StringName = &"throttle_down"
## Keys that move the engine lever (`ThrustLever`), which stays where it is left; THROTTLE_* are the
## spring-loaded sticks.
const THRUST_MORE: StringName = &"thrust_more"
const THRUST_LESS: StringName = &"thrust_less"
const FIRE_PRIMARY: StringName = &"fire_primary"
const FIRE_SECONDARY: StringName = &"fire_secondary"
## Elevator stick: pulled back = climb, pushed forward = dive.
const ALTITUDE_UP: StringName = &"altitude_up"
const ALTITUDE_DOWN: StringName = &"altitude_down"
## Rudder: nose to the left or right.
const RUDDER_LEFT: StringName = &"rudder_left"
const RUDDER_RIGHT: StringName = &"rudder_right"
## Trim wheel of the elevator, for the level "Simulation" (M8-83).
const TRIM_UP: StringName = &"trim_up"
const TRIM_DOWN: StringName = &"trim_down"
## Switches the flight assistant (M8-78).
const ASSIST: StringName = &"flight_assist"
## Switches the engines off and on again (M8-86).
const ENGINE: StringName = &"engine_switch"
## Aims at the next target (M8-79).
const NEXT_TARGET: StringName = &"next_target"
const SPECIAL: StringName = &"special"
## Hold to photograph with the camera of a scout (M8-64); SPECIAL does the same there.
const PHOTO: StringName = &"photo"
const PAUSE: StringName = &"pause"
## Wingman commands (M4-06): HUD commands, not part of the ControlIntent.
const WINGMAN_ATTACK: StringName = &"wingman_attack"
const WINGMAN_COVER: StringName = &"wingman_cover"
const WINGMAN_GROUND: StringName = &"wingman_ground"
## Hangar stop at a friendly airfield (M7-05 finale): opens the aircraft swap overlay; HUD command.
const HANGAR: StringName = &"hangar"
## Switches to the next view of the camera (M8-21, `FlightView`); HUD command.
const VIEW: StringName = &"flight_view"
## Held keys of the camera (M8-91, `CameraHands`): the target closer, the mouse turns the view, and fixed directions.
const ZOOM: StringName = &"camera_zoom"
const LOOK: StringName = &"camera_look"
const LOOK_LEFT: StringName = &"camera_left"
const LOOK_RIGHT: StringName = &"camera_right"
const LOOK_BACK: StringName = &"camera_back"
const LOOK_UP: StringName = &"camera_up"
## Arms the next weapon for FIRE_PRIMARY on a computer (M8-41); HUD command.
const WEAPON: StringName = &"weapon_switch"

## Analog actions keep their own dead zone at 0; DeviceInputSource applies the radial dead zone
## and response curve from Settings to the stick vector instead.
const ANALOG_DEADZONE: float = 0.0
const DIGITAL_DEADZONE: float = 0.5
const ALL_DEVICES: int = -1
const ANALOG: Array[StringName] = [STEER_LEFT, STEER_RIGHT, THROTTLE_UP, THROTTLE_DOWN, ALTITUDE_UP, ALTITUDE_DOWN]

## Like a fighter stick, the Down arrow raises the nose.
const KEYS: Dictionary[StringName, Array] = {
	STEER_LEFT: [KEY_A, KEY_LEFT],
	STEER_RIGHT: [KEY_D, KEY_RIGHT],
	THRUST_MORE: [KEY_EQUAL, KEY_KP_ADD],
	THRUST_LESS: [KEY_MINUS, KEY_KP_SUBTRACT],
	FIRE_PRIMARY: [KEY_SPACE],
	FIRE_SECONDARY: [KEY_F],
	ALTITUDE_UP: [KEY_DOWN],
	ALTITUDE_DOWN: [KEY_UP],
	RUDDER_LEFT: [KEY_Z],
	RUDDER_RIGHT: [KEY_X],
	TRIM_UP: [KEY_PAGEDOWN],
	TRIM_DOWN: [KEY_PAGEUP],
	ASSIST: [KEY_E],
	ENGINE: [KEY_I],
	NEXT_TARGET: [KEY_TAB],
	SPECIAL: [KEY_R],
	PHOTO: [KEY_C],
	PAUSE: [KEY_ESCAPE],
	WINGMAN_ATTACK: [KEY_1],
	WINGMAN_COVER: [KEY_2],
	WINGMAN_GROUND: [KEY_3],
	HANGAR: [KEY_H],
	VIEW: [KEY_V],
	WEAPON: [KEY_Q],
	ZOOM: [KEY_SHIFT],
	LOOK: [KEY_CTRL],
	LOOK_LEFT: [KEY_KP_4, KEY_KP_1],
	LOOK_RIGHT: [KEY_KP_6, KEY_KP_3],
	LOOK_BACK: [KEY_KP_2, KEY_KP_1, KEY_KP_3],
	LOOK_UP: [KEY_KP_8],
}
## Keys found by the sign printed on them: on some keyboards + and - are at other places.
const LABELLED_KEYS: Dictionary[StringName, Array] = {THRUST_MORE: [KEY_PLUS], THRUST_LESS: [KEY_MINUS]}
const MOUSE: Dictionary[StringName, MouseButton] = {
	FIRE_PRIMARY: MOUSE_BUTTON_LEFT,
	FIRE_SECONDARY: MOUSE_BUTTON_RIGHT,
	SPECIAL: MOUSE_BUTTON_MIDDLE,
	NEXT_TARGET: MOUSE_BUTTON_XBUTTON1,
	VIEW: MOUSE_BUTTON_XBUTTON2,
}
## Gamepad: buttons as numbers, axes as Vector2i(axis, direction). The right stick toward the pilot raises the nose.
const PAD: Dictionary[StringName, Array] = {
	STEER_LEFT: [Vector2i(JOY_AXIS_LEFT_X, -1)],
	STEER_RIGHT: [Vector2i(JOY_AXIS_LEFT_X, 1)],
	THROTTLE_UP: [Vector2i(JOY_AXIS_LEFT_Y, -1)],
	THROTTLE_DOWN: [Vector2i(JOY_AXIS_LEFT_Y, 1)],
	FIRE_PRIMARY: [Vector2i(JOY_AXIS_TRIGGER_RIGHT, 1)],
	FIRE_SECONDARY: [JOY_BUTTON_RIGHT_SHOULDER],
	ALTITUDE_UP: [Vector2i(JOY_AXIS_RIGHT_Y, 1), JOY_BUTTON_DPAD_UP],
	ALTITUDE_DOWN: [Vector2i(JOY_AXIS_RIGHT_Y, -1), JOY_BUTTON_DPAD_DOWN],
	ASSIST: [JOY_BUTTON_LEFT_SHOULDER],
	NEXT_TARGET: [JOY_BUTTON_LEFT_STICK],
	SPECIAL: [JOY_BUTTON_A],
	PHOTO: [JOY_BUTTON_A],
	PAUSE: [JOY_BUTTON_START],
	WINGMAN_ATTACK: [JOY_BUTTON_DPAD_LEFT],
	WINGMAN_COVER: [JOY_BUTTON_Y],
	WINGMAN_GROUND: [JOY_BUTTON_DPAD_RIGHT],
	HANGAR: [JOY_BUTTON_BACK],
	VIEW: [JOY_BUTTON_RIGHT_STICK],
	WEAPON: [JOY_BUTTON_X],
	ZOOM: [Vector2i(JOY_AXIS_TRIGGER_LEFT, 1)],
}
## Flight stick: first two axes = stick, button 0 = trigger (printed as 1 on the device), hat = speed and wingman. The
## lever is read by `JoystickLayout.throttle()`, because it stays where it is.
const STICK: Dictionary[StringName, Array] = {
	STEER_LEFT: [Vector2i(0, -1)],
	STEER_RIGHT: [Vector2i(0, 1)],
	ALTITUDE_UP: [Vector2i(1, 1)],
	ALTITUDE_DOWN: [Vector2i(1, -1)],
	FIRE_PRIMARY: [0],
	FIRE_SECONDARY: [1],
	SPECIAL: [2],
	PHOTO: [2],
	ASSIST: [3],
	NEXT_TARGET: [9],
	VIEW: [4],
	WINGMAN_COVER: [5],
	PAUSE: [6],
	HANGAR: [7],
	WEAPON: [8],
	ZOOM: [11],
	THROTTLE_UP: [JOY_BUTTON_DPAD_UP],
	THROTTLE_DOWN: [JOY_BUTTON_DPAD_DOWN],
	WINGMAN_ATTACK: [JOY_BUTTON_DPAD_LEFT],
	WINGMAN_GROUND: [JOY_BUTTON_DPAD_RIGHT],
}


## All gameplay actions in a stable order (used by tests and the rebinding UI).
static func all() -> Array[StringName]:
	return [
		STEER_LEFT,
		STEER_RIGHT,
		THROTTLE_UP,
		THROTTLE_DOWN,
		THRUST_MORE,
		THRUST_LESS,
		FIRE_PRIMARY,
		FIRE_SECONDARY,
		ALTITUDE_UP,
		ALTITUDE_DOWN,
		RUDDER_LEFT,
		RUDDER_RIGHT,
		TRIM_UP,
		TRIM_DOWN,
		ASSIST,
		ENGINE,
		NEXT_TARGET,
		SPECIAL,
		PHOTO,
		PAUSE,
		WINGMAN_ATTACK,
		WINGMAN_COVER,
		WINGMAN_GROUND,
		HANGAR,
		VIEW,
		WEAPON,
		ZOOM,
		LOOK,
		LOOK_LEFT,
		LOOK_RIGHT,
		LOOK_BACK,
		LOOK_UP,
	]


## Adds any missing default action with its keys, then the buttons and axes of the devices that are switched on.
## Returns the number of actions created.
static func install() -> int:
	var created: int = 0
	for action: StringName in all():
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, ANALOG_DEADZONE if action in ANALOG else DIGITAL_DEADZONE)
		for key: Key in KEYS.get(action, []):
			InputMap.action_add_event(action, _key(key))
		for key: Key in LABELLED_KEYS.get(action, []):
			var labelled: InputEventKey = InputEventKey.new()
			labelled.keycode = key
			InputMap.action_add_event(action, labelled)
		created += 1
	# Godot's built-in UI actions carry no face buttons: menus need A = accept, B = cancel.
	_ensure_event(&"ui_accept", _button(JOY_BUTTON_A))
	_ensure_event(&"ui_cancel", _button(JOY_BUTTON_B))
	if created > 0:
		bind_devices()
	return created


## Binds joysticks, gamepads and mouse buttons as the settings and the connected devices ask for (M8-24): each flight
## stick gets the stick layout, everything else the gamepad layout. Pause works even with a joystick switched off.
static func bind_devices() -> void:
	var with_joystick: bool = Settings.get_value(&"controls", &"joystick")
	var with_mouse: bool = Settings.get_value(&"controls", &"mouse_flight")
	var sticks: Array[int] = JoystickLayout.connected_sticks()
	for action: StringName in all():
		for event: InputEvent in InputMap.action_get_events(action):
			if not event is InputEventKey:
				InputMap.action_erase_event(action, event)
		if with_mouse and MOUSE.has(action):
			InputMap.action_add_event(action, _mouse(MOUSE[action]))
		if not with_joystick and action != PAUSE:
			continue
		if sticks.is_empty():
			_bind_joypad(action, PAD, ALL_DEVICES)
			continue
		for id: int in Input.get_connected_joypads():
			_bind_joypad(action, STICK if sticks.has(id) else PAD, id)


static func _bind_joypad(action: StringName, layout: Dictionary, device: int) -> void:
	for control: Variant in layout.get(action, []):
		var event: InputEvent
		if control is Vector2i:
			var axis: Vector2i = control
			event = _axis(axis.x as JoyAxis, float(axis.y))
		else:
			var button: int = control
			event = _button(button as JoyButton)
		event.device = device
		InputMap.action_add_event(action, event)


## Adds `event` to an existing action unless an equal binding is already there.
static func _ensure_event(action: StringName, event: InputEvent) -> void:
	if not InputMap.has_action(action) or InputMap.action_has_event(action, event):
		return
	InputMap.action_add_event(action, event)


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
	e.device = ALL_DEVICES
	e.button_index = button
	return e


static func _axis(axis: JoyAxis, direction: float) -> InputEvent:
	var e: InputEventJoypadMotion = InputEventJoypadMotion.new()
	e.device = ALL_DEVICES
	e.axis = axis
	e.axis_value = direction
	return e
