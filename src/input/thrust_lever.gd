# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Engine lever of a computer without a real one (M8-64): the keys + and - and the mouse wheel move it, and it stays
## where it was left. -1 = slowest, 0 = cruise, +1 = full thrust. A tap or a click of the wheel is one step; a key held
## longer keeps moving it.
class_name ThrustLever
extends RefCounted

const STEP: float = 0.2
const HOLD_DELAY_S: float = 0.3
## Way per second while a key is held, and the grid on which the lever stops when it is released.
const RATE: float = 1.2
const REST_STEP: float = 0.1
## The lever of an aircraft that answers with real engine power (M8-88): pushed through at once, as a hand does.
const BRISK_DELAY_S: float = 0.12
const BRISK_RATE: float = 4.0

var value: float = 0.0
var is_brisk: bool = false

var _direction: int = 0
var _held_s: float = 0.0


func nudge(steps: int) -> void:
	value = clampf(snappedf(value + steps * STEP, REST_STEP), -1.0, 1.0)


## One tick with a key held toward `direction` (+1 = more, -1 = less, 0 = no key or both).
func drive(direction: int, delta: float) -> void:
	if direction != _direction:
		_direction = direction
		_held_s = 0.0
		value = snappedf(value, REST_STEP)
		nudge(direction)
		return
	if direction == 0:
		return
	_held_s += delta
	if _held_s >= (BRISK_DELAY_S if is_brisk else HOLD_DELAY_S):
		value = clampf(value + direction * (BRISK_RATE if is_brisk else RATE) * delta, -1.0, 1.0)


func reset() -> void:
	value = 0.0
	_direction = 0
	_held_s = 0.0
