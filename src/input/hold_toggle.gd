# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Hold-to-toggle (M7-09, docs/06-controls-ux.md §4): when `accessibility/hold_to_toggle` is on,
## every hold action (primary fire, secondary fire, special) latches: one press turns it on, the
## next press turns it off, so nothing has to be held down. Altitude and edge-triggered actions
## (flares, next target) are unaffected. Device and touch sources run their raw intent through `apply()`.
## A scout's special keeps its meaning: switching it on is the press (Mark) and the hold (camera)
## lasts until the next press.
class_name HoldToggle
extends RefCounted

var enabled: bool = false

var _was_down: Dictionary[StringName, bool] = {}
var _latched: Dictionary[StringName, bool] = {}


## Rewrites the hold fields of `intent` in place. Call once per poll (physics tick).
func apply(intent: ControlIntent) -> void:
	if not enabled:
		reset()
		return
	intent.fire_primary = _latch(&"fire_primary", intent.fire_primary)
	intent.fire_secondary = _latch(&"fire_secondary", intent.fire_secondary)
	intent.special = _latch(&"special", intent.special)


## Reads the setting (cheap; done every poll so a change in the pause menu applies at once).
func sync_setting() -> void:
	var on: bool = Settings.get_value(&"accessibility", &"hold_to_toggle")
	enabled = on


func reset() -> void:
	_was_down.clear()
	_latched.clear()


func is_latched(action: StringName) -> bool:
	return _latched.get(action, false)


func _latch(action: StringName, down: bool) -> bool:
	var was: bool = _was_down.get(action, false)
	if down and not was:
		_latched[action] = not _latched.get(action, false)
	_was_down[action] = down
	return _latched.get(action, false)
