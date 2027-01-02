# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Finds in a running flight what a pilot calls a shake or a dead stick (M8-105). Pure logic for `FlightRecorder`; every
## answer is a list of [what, how much]:
##   swing      the nose went up and down by itself: SWINGS turns of the pitch rate (size in deg/s) in SWING_S seconds
##   no_answer  the stick was held pulled or pushed for ANSWER_S and the nose still goes the other way (deg/s)
##   stall      the airframe shakes because the flow separates (`AirframeDynamics.buffet`)
##   hitch      a frame took longer than HITCH_MS
class_name FlightWatch
extends RefCounted

const SWINGS: int = 4
const SWING_S: float = 4.0
## Smallest turn of the pitch rate that counts, deg/s, and the movement of the stick that explains one.
const SWING_RATE: float = 5.0
const STICK_MOVES: float = 0.02
const STICK: float = 0.15
const ANSWER_S: float = 0.3
const WRONG_RATE: float = 0.5
const SHAKE: float = 0.3
const HITCH_MS: float = 50.0
## The same thing is told again after this time, s.
const AGAIN_S: float = 3.0

var _told: Dictionary[String, float] = {}
## Last pitch rate at which its course turned round, and whether it grows since then.
var _turned: float = 0.0
var _grows: bool = true
var _turns: PackedFloat64Array = []
var _stick: float = 0.0
var _held_s: float = 0.0
var _last: float = 0.0


## `state` = `SegmentDynamics.pack()`.
func tick(time: float, intent: ControlIntent, state: PackedFloat32Array, buffet: float) -> Array[Array]:
	var found: Array[Array] = []
	var rate: float = rad_to_deg(state[3])
	var delta: float = clampf(time - _last, 0.0, 0.1)
	_last = time
	if absf(intent.pitch - _stick) > STICK_MOVES or absf(intent.steer.x) > STICK:
		# The pilot moves the nose.
		_turns.clear()
		_turned = rate
	elif _has_turned(rate):
		_turns.append(time)
		while time - _turns[0] > SWING_S:
			_turns.remove_at(0)
		if _turns.size() >= SWINGS:
			_tell(found, time, "swing", absf(rate))
	# A stick on its way back lets the nose come to rest.
	var is_same: bool = absf(intent.pitch) > STICK and absf(intent.pitch) >= absf(_stick) - 0.001
	is_same = is_same and intent.pitch * _stick > 0.0
	_held_s = _held_s + delta if is_same else 0.0
	_stick = intent.pitch
	if _held_s > ANSWER_S and rate * signf(intent.pitch) < -WRONG_RATE:
		_tell(found, time, "no_answer", rate)
	if buffet > SHAKE:
		_tell(found, time, "stall", buffet)
	return found


func frame(time: float, delta: float) -> Array[Array]:
	var found: Array[Array] = []
	if delta * 1000.0 > HITCH_MS:
		_tell(found, time, "hitch", delta * 1000.0)
	return found


## True when the pitch rate has come back from its last extreme by SWING_RATE.
func _has_turned(rate: float) -> bool:
	if (rate > _turned) == _grows:
		_turned = rate
		return false
	if absf(rate - _turned) < SWING_RATE:
		return false
	_turned = rate
	_grows = not _grows
	return true


func _tell(found: Array[Array], time: float, what: String, amount: float) -> void:
	if time - _told.get(what, -INF) < AGAIN_S:
		return
	_told[what] = time
	found.append([what, amount])
