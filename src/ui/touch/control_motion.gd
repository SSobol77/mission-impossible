# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Animation state of the flight controls (M8-19): the picture follows the real input smoothly. Presentation
## only; the game reads the unsmoothed TouchState.
##
## - Knob: follows a held stick at once, springs back past the middle when it is let go.
## - Lever knob glides between its notches; its brackets follow it.
## - Buttons sink in under a finger; every press sends one ring of light outwards.
## - Fire: the ring of dashes turns while the guns are asked to fire and runs out afterwards.
## - Hint (tutorial): a clock for the arrow and the waves that show what to do.
## `advance()` tells whether anything still moves, so resting controls are not drawn again.
class_name ControlMotion
extends RefCounted

const FOLLOW_RATE: float = 45.0
const SPRING: float = 24.0
const SPRING_DAMPING: float = 0.5
const LEVER_RATE: float = 16.0
const PRESS_RATE: float = 30.0
const RELEASE_RATE: float = 9.0
const GLOW_RATE: float = 10.0
## Seconds that a ring of light needs to fade, and turn rate of the dashes (rad/s).
const RIPPLE_S: float = 0.45
const SPIN: float = 5.0
const SPIN_RATE: float = 6.0
const REST: float = 0.002
const MAX_STEP: float = 0.05

## Shown deflection of the stick, length <= about 1, screen orientation.
var knob: Vector2 = Vector2.ZERO
## Shown place of the lever, -1 .. +1.
var lever: float = 0.0
## 0 = stick at rest, 1 = in use.
var glow: float = 0.0
## Turn of the fire dashes (rad) and its speed.
var ring_angle: float = 0.0
var ring_speed: float = 0.0
## Seconds since the hint started; 0 without one.
var hint_time: float = 0.0

var _knob_speed: Vector2 = Vector2.ZERO
var _press: Dictionary[TouchLayout.TouchButton, float] = {}
var _ripple: Dictionary[TouchLayout.TouchButton, float] = {}
var _was_pressed: Dictionary[TouchLayout.TouchButton, bool] = {}


## One frame. `target` = real deflection, `held` = somebody holds the stick, `throttle` = real lever place,
## `pressed` = buttons held now, `hint` = a tutorial hint is shown.
func advance(
	delta: float,
	target: Vector2,
	held: bool,
	throttle: float,
	pressed: Array[TouchLayout.TouchButton],
	hint: bool = false
) -> bool:
	var step: float = minf(delta, MAX_STEP)
	var moving: bool = _move_knob(step, target, held)
	var old_lever: float = lever
	lever = _toward(lever, throttle, LEVER_RATE * step)
	var old_glow: float = glow
	glow = _toward(glow, 1.0 if held else 0.0, GLOW_RATE * step)
	moving = moving or old_lever != lever or old_glow != glow
	for button: TouchLayout.TouchButton in TouchLayout.RADIUS_DP:
		moving = _move_button(button, pressed.has(button), step) or moving
	var spin: float = SPIN if pressed.has(TouchLayout.TouchButton.FIRE) else 0.0
	ring_speed = _toward(ring_speed, spin, SPIN_RATE * step)
	ring_angle = fmod(ring_angle + ring_speed * step, TAU)
	hint_time = hint_time + delta if hint else 0.0
	return moving or ring_speed > 0.0 or hint


## How far `button` is pressed in, 0 .. 1.
func press_of(button: TouchLayout.TouchButton) -> float:
	return _press.get(button, 0.0)


## Progress 0 .. 1 of the ring of light of `button`; 1 = none.
func ripple_of(button: TouchLayout.TouchButton) -> float:
	return _ripple.get(button, 1.0)


func _move_knob(step: float, target: Vector2, held: bool) -> bool:
	var before: Vector2 = knob
	if held:
		knob = knob.lerp(target, 1.0 - exp(-FOLLOW_RATE * step))
		_knob_speed = Vector2.ZERO
		if knob.distance_to(target) < REST:
			knob = target
		return knob != before
	# Damped spring, in small steps so that it stays stable at low frame rates.
	var left: float = step
	while left > 0.0:
		var part: float = minf(left, 0.01)
		_knob_speed += (-knob * SPRING * SPRING - _knob_speed * 2.0 * SPRING_DAMPING * SPRING) * part
		knob += _knob_speed * part
		left -= part
	if knob.length() < REST and _knob_speed.length() < REST * SPRING:
		knob = Vector2.ZERO
		_knob_speed = Vector2.ZERO
	return knob != before


func _move_button(button: TouchLayout.TouchButton, is_pressed: bool, step: float) -> bool:
	var press: float = press_of(button)
	_press[button] = _toward(press, 1.0 if is_pressed else 0.0, (PRESS_RATE if is_pressed else RELEASE_RATE) * step)
	var ripple: float = ripple_of(button)
	if is_pressed and not _was_pressed.get(button, false):
		_ripple[button] = 0.0
	elif ripple < 1.0:
		_ripple[button] = minf(ripple + step / RIPPLE_S, 1.0)
	_was_pressed[button] = is_pressed
	return _press[button] != press or ripple_of(button) != ripple


## `from` moved towards `to` by the share that `amount` stands for; exact once it is close.
static func _toward(from: float, to: float, amount: float) -> float:
	var out: float = lerpf(from, to, 1.0 - exp(-amount))
	return to if absf(out - to) < REST else out
