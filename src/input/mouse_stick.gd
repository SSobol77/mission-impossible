# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Flight with the mouse (M8-24, docs/06-controls-ux.md §1): the aircraft turns and climbs towards the pointer, the
## further it is from the middle of the screen the harder. The wheel moves the throttle between slow, cruise and fast.
##
## The mouse has no effect until it is moved, and lets go again as soon as another device flies (`rest()`), so a
## pointer that lies somewhere on the screen never disturbs keyboard or joystick. Pure logic: the UI feeds the events
## (`FlightPointer`), `DeviceInputSource` reads the result once per tick.
class_name MouseStick
extends RefCounted

## Movement that takes over the flight, and distance of full deflection, as shares of the screen height.
const WAKE: float = 0.012
const FULL: float = 0.36
## Still middle for turn and climb: wider for the climb, so that a level turn holds the height.
const DEAD_ZONE: Vector2 = Vector2(0.05, 0.12)
const EXPONENT: float = 1.4

var enabled: bool = true
var sensitivity: float = 1.0
## Pointer up dives and pointer down climbs, like a stick pulled back.
var inverted: bool = false
## The mouse flies the aircraft now.
var is_active: bool = false
## Pointer relative to the middle of the screen in screen heights.
var offset: Vector2 = Vector2.ZERO
## -1 slow, 0 cruise, +1 fast.
var throttle: int = 0

var _rest_offset: Vector2 = Vector2.INF


## The pointer moved to `at` on a screen of `screen` units.
func point(at: Vector2, screen: Vector2) -> void:
	if not enabled or screen.y <= 0.0:
		return
	offset = (at - screen * 0.5) / screen.y
	if not _rest_offset.is_finite():
		_rest_offset = offset
	if not is_active and offset.distance_to(_rest_offset) >= WAKE:
		is_active = true


## One notch of the wheel: +1 faster, -1 slower.
func scroll(step: int) -> void:
	if enabled:
		throttle = clampi(throttle + step, -1, 1)


## Lets go of the aircraft until the mouse moves again.
func rest() -> void:
	is_active = false
	_rest_offset = offset


func reset() -> void:
	is_active = false
	_rest_offset = Vector2.INF
	throttle = 0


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
