# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Who flies: the pilot or the autopilot (M8-89, docs/06-controls-ux.md §1). The switch is the pilot's: a key turns it
## on and off, and any movement of the controls turns it off. Pure logic; `DeviceInputSource` feeds it once per tick.
class_name AutopilotSwitch
extends RefCounted

## Deflection of stick or pedals that counts as a hand on the controls.
const TOUCH: float = 0.12

var is_on: bool = false
## The controls were at rest since it was switched on: a key still held at that moment does not switch it off again.
var _is_free: bool = false


func toggle() -> void:
	is_on = not is_on
	_is_free = false


func release() -> void:
	is_on = false


## Takes the controls out of `intent` while the autopilot flies. `moves_lever` = the pilot moves the engine lever.
func apply(intent: ControlIntent, moves_lever: bool) -> void:
	if not is_on:
		return
	var hand: float = maxf(maxf(absf(intent.steer.x), absf(intent.pitch)), absf(intent.yaw))
	if moves_lever or (_is_free and hand > TOUCH):
		release()
		return
	_is_free = _is_free or hand <= TOUCH
	intent.autopilot = true
	intent.steer.x = 0.0
	intent.pitch = 0.0
	intent.yaw = 0.0
