# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Loop and barrel roll with the flight stick alone, the same for keyboard, gamepad and touch: flick
## the stick and push it the same way again (`StickFlick`). Back = loop, sideways = barrel roll.
class_name ManoeuvreStick
extends RefCounted

var _turn: StickFlick = StickFlick.new()
var _pull: StickFlick = StickFlick.new()


## Reads turn and pitch of `intent` and sets its `loop` or `roll` on the tick a gesture completes.
func apply(intent: ControlIntent) -> void:
	var delta: float = 1.0 / Engine.physics_ticks_per_second
	# A stick pushed diagonally counts for the axis it is pushed further along.
	var is_turn: bool = absf(intent.steer.x) >= absf(intent.pitch)
	var roll: int = _turn.update(intent.steer.x if is_turn else 0.0, delta)
	var pull: int = _pull.update(0.0 if is_turn else intent.pitch, delta)
	if pull > 0:
		intent.loop = true
	elif roll != 0:
		intent.roll = roll


func reset() -> void:
	_turn.reset()
	_pull.reset()
