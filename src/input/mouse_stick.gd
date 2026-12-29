# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Flight with the mouse (M8-24, docs/06-controls-ux.md §1): the aircraft turns and climbs towards the pointer, the
## further it is from the middle of the screen the harder. The wheel moves the `ThrustLever`.
##
## The mouse has no effect until it is moved, and lets go again as soon as another device flies (`rest()`), so a
## pointer that lies somewhere on the screen never disturbs keyboard or joystick. Pure logic: the UI feeds the events
## (`FlightPointer`), `DeviceInputSource` reads the result once per tick.
class_name MouseStick
extends RefCounted

## Movement that takes over the flight, and distance of full deflection, as shares of the screen height.
const WAKE: float = 0.012
## The same while the pilot flies without the assistant: a touch of the mouse must not level the wings.
const WAKE_MANUAL: float = 0.1
const FULL: float = 0.36
## Distance from the middle within which the pointer is taken hold of with `wakes_in_the_middle`.
const MIDDLE: float = 0.08
## Still middle for turn and climb: wider for the climb, so that a level turn holds the height.
const DEAD_ZONE: Vector2 = Vector2(0.05, 0.12)
const EXPONENT: float = 1.4

var enabled: bool = true
var wake: float = WAKE
## The mouse takes over only while the pointer is near the middle. Without the assistant the pointer is the stick: from
## anywhere else the first movement would throw the ailerons over (M8-85).
var wakes_in_the_middle: bool = false
var sensitivity: float = 1.0
## Pointer up dives and pointer down climbs, like a stick pulled back.
var inverted: bool = false
## The mouse flies the aircraft now.
var is_active: bool = false
## Pointer relative to the middle of the screen in screen heights.
var offset: Vector2 = Vector2.ZERO

var _rest_offset: Vector2 = Vector2.INF


## The pointer moved to `at` on a screen of `screen` units.
func point(at: Vector2, screen: Vector2) -> void:
	if not enabled or screen.y <= 0.0:
		return
	offset = (at - screen * 0.5) / screen.y
	if not _rest_offset.is_finite():
		_rest_offset = offset
	var can_wake: bool = not wakes_in_the_middle or offset.length() <= MIDDLE
	if not is_active and can_wake and offset.distance_to(_rest_offset) >= wake:
		is_active = true


## Lets go of the aircraft until the mouse moves again.
func rest() -> void:
	is_active = false
	_rest_offset = offset


func reset() -> void:
	is_active = false
	_rest_offset = Vector2.INF


## Turn (x) and climb (y, up = positive) in [-1, 1].
func deflection() -> Vector2:
	if not enabled or not is_active:
		return Vector2.ZERO
	var pull: Vector2 = offset * sensitivity / FULL
	var climb: float = pull.y if inverted else -pull.y
	return Vector2(_shape(pull.x, DEAD_ZONE.x), _shape(climb, DEAD_ZONE.y))


static func _shape(value: float, zone: float) -> float:
	var share: float = clampf((absf(value) - zone) / (1.0 - zone), 0.0, 1.0)
	return signf(value) * pow(share, EXPONENT)
