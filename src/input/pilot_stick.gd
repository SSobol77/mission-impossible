# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Pilot input of a computer for the segment physics (M8-83, docs/17-flight-physics.md §5): it turns raw positions of
## keys, gamepad sticks and flight sticks into the stick, the pedals and the trim wheel of the aircraft. It knows
## nothing of speed or attitude; how much a deflection does is the business of the physics.
##   flight stick, gamepad   dead zone, expo and a light filter per axis (`StickCurveDef`)
##   keys                    the deflection grows and returns gradually (`StickSmoother`, setting `stick_smoothing`)
## A key knows only full travel. So that every pull does not end in a stall, a key alone pulls just to the edge of the
## buffet; together with a rudder key it pulls all the way, which is also how a spin begins.
class_name PilotStick
extends RefCounted

const FLIGHT_STICK: StickCurveDef = preload("res://content/input/flight_stick.tres")
const GAMEPAD: StickCurveDef = preload("res://content/input/gamepad.tres")
## Most pull of a key, with the trim of the assistant and entirely by hand.
const KEY_PULL: float = 0.9
const KEY_PULL_BY_HAND: float = 0.78
## Way of the trim wheel per second.
const TRIM_RATE: float = 0.4
## Rudder keys move the pedals this much slower than the others the stick.
const KEY_PEDALS: float = 1.17
## The third axis of a flight stick is taken for its twist after it was seen this close to the middle: on some devices
## it is a lever, which would hold the rudder for ever.
const TWIST_REST: float = 0.15
const TWIST_AXIS: JoyAxis = JOY_AXIS_RIGHT_X

var trim: float = 0.0
## The last deflection of pitch, roll and yaw came from a key.
var _keyed: Array[bool] = [true, true, true]
var _smoothers: Array[StickSmoother] = [StickSmoother.new(), StickSmoother.new()]
var _twist_rested: bool = false


## Writes turn, elevator, rudder and trim of this tick into `intent`.
func apply(intent: ControlIntent, delta: float) -> void:
	var sticks: Array[int] = JoystickLayout.connected_sticks()
	var curve: StickCurveDef = GAMEPAD if sticks.is_empty() else FLIGHT_STICK
	var raw: Vector3 = Vector3(
		_axis(InputActions.ALTITUDE_DOWN, InputActions.ALTITUDE_UP),
		_axis(InputActions.STEER_LEFT, InputActions.STEER_RIGHT),
		_axis(InputActions.RUDDER_LEFT, InputActions.RUDDER_RIGHT)
	)
	var keys: Vector3 = Vector3(
		_key_axis(InputActions.ALTITUDE_DOWN, InputActions.ALTITUDE_UP),
		_key_axis(InputActions.STEER_LEFT, InputActions.STEER_RIGHT),
		_key_axis(InputActions.RUDDER_LEFT, InputActions.RUDDER_RIGHT)
	)
	if raw.z == 0.0 and not sticks.is_empty():
		raw.z = _twist(sticks[0])
	var wanted: Vector3 = Vector3.ZERO
	for axis: int in 3:
		if raw[axis] != 0.0:
			_keyed[axis] = keys[axis] != 0.0
	var hand: Vector2 = curve.shape_stick(Vector2(0.0 if _keyed[0] else raw.x, 0.0 if _keyed[1] else raw.y))
	wanted.x = raw.x if _keyed[0] else hand.x
	wanted.y = raw.y if _keyed[1] else hand.y
	wanted.z = raw.z if _keyed[2] else curve.shape_pedals(raw.z)
	if _keyed[0] and wanted.z == 0.0 and not intent.assist:
		wanted.x = minf(wanted.x, KEY_PULL_BY_HAND if intent.by_hand else KEY_PULL)
	_smooth(intent, wanted, curve, delta)
	trim = clampf(trim + _axis(InputActions.TRIM_DOWN, InputActions.TRIM_UP) * TRIM_RATE * delta, -1.0, 1.0)
	intent.trim = trim if intent.by_hand else 0.0


func reset() -> void:
	for smoother: StickSmoother in _smoothers:
		smoother.reset()
	trim = 0.0


func _smooth(intent: ControlIntent, wanted: Vector3, curve: StickCurveDef, delta: float) -> void:
	var setting: float = Settings.get_value(&"controls", &"stick_smoothing")
	var by_key: float = clampf(setting, 0.0, 1.0) * StickSmoother.SLOWEST_S
	var times: Vector3 = Vector3.ZERO
	for axis: int in 3:
		times[axis] = by_key if _keyed[axis] else curve.filter_s[axis]
	if _keyed[2]:
		times.z *= KEY_PEDALS
	var pitch_and_roll: Vector2 = _smoothers[0].follow(Vector2(wanted.y, wanted.x), Vector2(times.y, times.x), delta)
	intent.steer.x = pitch_and_roll.x
	intent.pitch = pitch_and_roll.y
	intent.yaw = _smoothers[1].follow(Vector2(wanted.z, 0.0), Vector2(times.z, 0.0), delta).x


func _twist(device: int) -> float:
	var throttle: StringName = Settings.get_value(&"controls", &"joystick_throttle")
	if throttle == &"axis_3":
		return 0.0
	var value: float = Input.get_joy_axis(device, TWIST_AXIS)
	_twist_rested = _twist_rested or absf(value) < TWIST_REST and value != 0.0
	return value if _twist_rested else 0.0


static func _axis(less: StringName, more: StringName) -> float:
	return Input.get_action_raw_strength(more) - Input.get_action_raw_strength(less)


static func _key_axis(less: StringName, more: StringName) -> float:
	return float(int(_has_key(more)) - int(_has_key(less)))


static func _has_key(action: StringName) -> bool:
	for event: InputEvent in InputMap.action_get_events(action):
		var key: InputEventKey = event as InputEventKey
		if key != null and key.physical_keycode != KEY_NONE and Input.is_physical_key_pressed(key.physical_keycode):
			return true
	return false
