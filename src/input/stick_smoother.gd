# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Moves the turn and the elevator of a pilot's intent gradually (M8-72, docs/06-controls-ux.md §1): a key jumps from
## rest to full deflection, a hand on a real stick does not. The deflection follows the wanted one like a critically
## damped spring: it starts softly, never overshoots and comes back faster than it goes out, so a short tap is a small
## correction and a held key still reaches everything the aircraft can do.
## Used by the input sources of people only; AI pilots, replays and the
## intents of a duel opponent stay as they are. Pure logic, advanced once per physics tick.
class_name StickSmoother
extends RefCounted

## Response time at the setting `controls/stick_smoothing` = 1, seconds. 90 % of a push arrive after about twice that.
const SLOWEST_S: float = 0.5
## The way back to the middle takes this share of the time.
const RETURN_SHARE: float = 0.65
## Closer than this to the wanted deflection the stick is there.
const SNAP: float = 0.002

## 0 = direct, 1 = softest.
var amount: float = 0.0
var _value: Vector2 = Vector2.ZERO
var _speed: Vector2 = Vector2.ZERO


## Follows a change in the settings at once, also in a paused mission.
func sync_setting() -> void:
	var stored: float = Settings.get_value(&"controls", &"stick_smoothing")
	amount = clampf(stored, 0.0, 1.0)


## Replaces turn and pitch of `intent` by the smoothed ones.
func apply(intent: ControlIntent) -> void:
	var delta: float = 1.0 / Engine.physics_ticks_per_second
	var turn: Vector2 = _follow(_value.x, _speed.x, intent.steer.x, delta)
	var pull: Vector2 = _follow(_value.y, _speed.y, intent.pitch, delta)
	_value = Vector2(turn.x, pull.x)
	_speed = Vector2(turn.y, pull.y)
	intent.steer.x = _value.x
	intent.pitch = _value.y


## Two axes with response times of their own (`PilotStick`).
func follow(wanted: Vector2, times: Vector2, delta: float) -> Vector2:
	var first: Vector2 = _follow_in(_value.x, _speed.x, wanted.x, times.x, delta)
	var second: Vector2 = _follow_in(_value.y, _speed.y, wanted.y, times.y, delta)
	_value = Vector2(first.x, second.x)
	_speed = Vector2(first.y, second.y)
	return _value


func reset() -> void:
	_value = Vector2.ZERO
	_speed = Vector2.ZERO


## One tick of the spring from `value` moving at `speed` towards `wanted`: [new value, new speed] as x and y.
func _follow(value: float, speed: float, wanted: float, delta: float) -> Vector2:
	return _follow_in(value, speed, wanted, SLOWEST_S * amount, delta)


func _follow_in(value: float, speed: float, wanted: float, time: float, delta: float) -> Vector2:
	if absf(wanted) < absf(value) or wanted * value < 0.0:
		time *= RETURN_SHARE
	if time < delta:
		return Vector2(wanted, 0.0)
	# Exact solution of the critically damped spring, stable at any tick length.
	var omega: float = 2.0 / time
	var offset: float = value - wanted
	var pull: float = (speed + omega * offset) * delta
	var decay: float = exp(-omega * delta)
	var next: float = wanted + (offset + pull) * decay
	var next_speed: float = (speed - omega * pull) * decay
	if absf(next - wanted) < SNAP and absf(next_speed) < SNAP / delta:
		return Vector2(wanted, 0.0)
	return Vector2(clampf(next, -1.0, 1.0), next_speed)
