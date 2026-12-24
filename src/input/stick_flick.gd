# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Detects "flick, then push again and hold" on one stick axis (docs/06-controls-ux.md §1): the stick
## is pushed to the side and let go, then pushed the same way again and held. That is how a pilot asks
## for a manoeuvre without a button. The hold keeps short correcting taps of a key from counting.
## Pure logic, advanced once per physics tick.
class_name StickFlick
extends RefCounted

enum Phase { REST, FLICK, PAUSE, HOLD, SPENT }

## Deflection that counts as pushed, and below which the stick counts as let go.
const PUSHED: float = 0.7
const LET_GO: float = 0.35
## Longest first push and longest pause before the second one, seconds.
const MAX_FLICK_S: float = 0.3
const MAX_PAUSE_S: float = 0.3
## The second push must last this long.
const HOLD_S: float = 0.1

var _phase: Phase = Phase.REST
var _side: int = 0
var _elapsed: float = 0.0


## One tick with the stick at `value` in [-1, 1]. Returns -1 or +1 on the tick the gesture completes.
func update(value: float, delta: float) -> int:
	_elapsed += delta
	var side: int = signi(roundi(signf(value))) if absf(value) >= PUSHED else 0
	var let_go: bool = absf(value) <= LET_GO
	if side != 0 and side != _side:
		# A push to the other side starts over.
		_enter(Phase.FLICK)
		_side = side
		return 0
	match _phase:
		Phase.FLICK:
			if let_go:
				_enter(Phase.PAUSE if _elapsed <= MAX_FLICK_S else Phase.REST)
		Phase.PAUSE:
			if side != 0:
				_enter(Phase.HOLD)
			elif _elapsed > MAX_PAUSE_S:
				_enter(Phase.REST)
		Phase.HOLD:
			if let_go:
				# Another short tap: it can be the first half of a new gesture.
				_enter(Phase.PAUSE)
			elif _elapsed >= HOLD_S:
				_enter(Phase.SPENT)
				return _side
		Phase.SPENT:
			if let_go:
				_enter(Phase.REST)
	return 0


func reset() -> void:
	_enter(Phase.REST)


func _enter(phase: Phase) -> void:
	_phase = phase
	_elapsed = 0.0
	if phase == Phase.REST:
		_side = 0
