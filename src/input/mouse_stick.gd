# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Flight with the mouse (M8-24, docs/06-controls-ux.md §1): the aircraft turns and climbs towards the pointer, the
## further it is from the middle of the screen the harder. The wheel moves the `ThrustLever`.
##
## In the slim version without helpers (`springs`, M8-109) the mouse is a stick with a spring instead: its movement
## pushes the stick, and each axis goes back to the middle by itself when the hand rests. Nothing has to be found on
## the screen, and a mouse that lies still never turns the aircraft.
##
## The mouse has no effect until it is moved, and lets go again as soon as another device flies (`rest()`), so a
## pointer that lies somewhere on the screen never disturbs keyboard or joystick. Pure logic: the UI feeds the events
## (`FlightPointer`), `DeviceInputSource` reads the result once per tick.
class_name MouseStick
extends RefCounted

## Movement that takes over the flight, and distance of full deflection, as shares of the screen height.
const WAKE: float = 0.012
## The same while the pilot of the full version flies without the assistant: a touch of the mouse must not level the
## wings; and while the autopilot flies.
const WAKE_MANUAL: float = 0.1
const FULL: float = 0.36
## Still middle for turn and climb: wider for the climb, so that a level turn holds the height.
const DEAD_ZONE: Vector2 = Vector2(0.05, 0.12)
const EXPONENT: float = 1.4
## Spring: still middle of both axes, movement (screen heights) that counts as a hand on the mouse, time (s) that the
## stick stays where the hand stopped, and time constant (s) of its way back.
const SPRING_ZONE: Vector2 = Vector2(0.04, 0.04)
const TREMOR: float = 0.003
const STAYS_S: float = 0.3
const RETURN_S: float = 0.12
## Deflection (screen heights) that counts as the middle.
const HOME: float = 0.004

var enabled: bool = true
var wake: float = WAKE
## The mouse is a stick with a spring: `move()` and `follow()` instead of `point()`.
var springs: bool = false
var sensitivity: float = 1.0
## Pointer up dives and pointer down climbs, like a stick pulled back.
var inverted: bool = false
## The mouse flies the aircraft now.
var is_active: bool = false
## Pointer relative to the middle of the screen in screen heights.
var offset: Vector2 = Vector2.ZERO

var _rest_offset: Vector2 = Vector2.INF
## Per axis: movement since the hand was seen last, and time since then.
var _felt: Vector2 = Vector2.ZERO
var _still: Vector2 = Vector2.ZERO


## The pointer moved to `at` on a screen of `screen` units.
func point(at: Vector2, screen: Vector2) -> void:
	if not enabled or springs or screen.y <= 0.0:
		return
	offset = (at - screen * 0.5) / screen.y
	if not _rest_offset.is_finite():
		_rest_offset = offset
	if not is_active and offset.distance_to(_rest_offset) >= wake:
		is_active = true


## The mouse was moved by `way` on a screen of `screen` units: the stick with the spring goes along.
func move(way: Vector2, screen: Vector2) -> void:
	if not enabled or not springs or screen.y <= 0.0:
		return
	var step: Vector2 = way / screen.y
	var most: float = FULL / maxf(sensitivity, 0.01)
	offset = (offset + step).clamp(Vector2.ONE * -most, Vector2.ONE * most)
	_felt += step.abs()
	for axis: int in 2:
		if _felt[axis] >= TREMOR:
			_felt[axis] = 0.0
			_still[axis] = 0.0
	is_active = is_active or offset.length() >= wake


## One tick of the spring.
func follow(delta: float) -> void:
	if not springs:
		return
	for axis: int in 2:
		_still[axis] += delta
		if _still[axis] > STAYS_S:
			offset[axis] *= exp(-delta / RETURN_S)
			_felt[axis] = 0.0
	if offset.length() < HOME and _still.x > STAYS_S and _still.y > STAYS_S:
		offset = Vector2.ZERO
		is_active = false


## Lets go of the aircraft until the mouse moves again.
func rest() -> void:
	is_active = false
	if springs:
		offset = Vector2.ZERO
	_rest_offset = offset


func reset() -> void:
	rest()
	_rest_offset = Vector2.INF


## Turn (x) and climb (y, up = positive) in [-1, 1].
func deflection() -> Vector2:
	if not enabled or not is_active:
		return Vector2.ZERO
	var pull: Vector2 = offset * sensitivity / FULL
	var climb: float = pull.y if inverted else -pull.y
	var zone: Vector2 = SPRING_ZONE if springs else DEAD_ZONE
	return Vector2(_shape(pull.x, zone.x), _shape(climb, zone.y))


static func _shape(value: float, zone: float) -> float:
	var share: float = clampf((absf(value) - zone) / (1.0 - zone), 0.0, 1.0)
	return signf(value) * pow(share, EXPONENT)
