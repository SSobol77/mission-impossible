# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Tells flight sticks from gamepads and holds their controls (M8-24, docs/06-controls-ux.md §1).
##
## A gamepad has two small sticks; a flight stick has one large one, a trigger and often a throttle lever. `auto`
## goes by the name of the device, and takes a device that the engine has no gamepad mapping for as a flight stick.
class_name JoystickLayout
extends RefCounted

const AUTO: StringName = &"auto"
const STICK: StringName = &"stick"
const GAMEPAD: StringName = &"gamepad"
## Values of `controls/joystick_throttle`: the axis of the lever, counted from 1 as calibration programs do.
const LEVER_AXES: Dictionary[StringName, int] = {&"axis_3": 2, &"axis_4": 3, &"off": -1}
## Parts of the names of flight sticks, in lower case, and of controllers for other games that share them.
const STICK_NAMES: PackedStringArray = [
	"joystick",
	"flight",
	"hotas",
	"extreme 3d",
	"t.16000",
	"t16000",
	"warthog",
	"sidewinder",
	"saitek",
	"x52",
	"x56",
	"gladiator",
	"gunfighter",
	"attack 3",
	"force 3d",
	"freedom 2.4"
]
const OTHER_NAMES: PackedStringArray = ["arcade", "fight stick", "fighting", "gamepad", "wheel"]
## Lever positions beyond this count as fast (pushed forward) or slow, between them the aircraft cruises.
const LEVER_NOTCH: float = 0.35


## Whether a device with this name is a flight stick; `is_mapped` = the engine knows it as a gamepad.
static func is_flight_stick(device_name: String, is_mapped: bool, setting: StringName) -> bool:
	if setting == STICK or setting == GAMEPAD:
		return setting == STICK
	var name: String = device_name.to_lower()
	for part: String in OTHER_NAMES:
		if name.contains(part):
			return false
	for part: String in STICK_NAMES:
		if name.contains(part):
			return true
	return not is_mapped


## Whether the connected device `id` is flown as a flight stick.
static func is_stick(id: int) -> bool:
	if not Input.get_connected_joypads().has(id):
		return false
	var setting: StringName = Settings.get_value(&"controls", &"joystick_layout")
	return is_flight_stick(Input.get_joy_name(id), Input.is_joy_known(id), setting)


static func connected_sticks() -> Array[int]:
	var out: Array[int] = []
	for id: int in Input.get_connected_joypads():
		if is_stick(id):
			out.append(id)
	return out


## Throttle (-1, 0, +1) for a lever axis at `value`: pushed forward is negative and means fast.
static func lever_notch(value: float) -> float:
	return 0.0 if absf(value) < LEVER_NOTCH else -signf(value)


## Throttle set by the lever of the first flight stick; 0 without one.
static func throttle() -> float:
	var setting: StringName = Settings.get_value(&"controls", &"joystick_throttle")
	var axis: int = LEVER_AXES.get(setting, -1)
	var sticks: Array[int] = connected_sticks()
	if axis < 0 or sticks.is_empty():
		return 0.0
	return lever_notch(Input.get_joy_axis(sticks[0], axis as JoyAxis))
