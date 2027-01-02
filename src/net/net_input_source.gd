# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Host side of the guest's controls: jitter buffer over received InputFrames
## (docs/12-multiplayer.md §3.1).
##
## The host calls `advance()` once per tick; it normally consumes exactly one guest tick, so the
## guest can predict its aircraft exactly. When the next guest tick is not there yet, the last
## steering is repeated and nothing is consumed, which also makes the buffer one tick deeper. A
## buffer that stays deeper than needed is shortened again, so delay does not pile up.
class_name NetInputSource
extends HeldInputSource

## Ticks collected before the match starts to move.
const START_DEPTH: int = 4
## More spare ticks than this are dropped at once (after a burst of late packets).
const MAX_SPARE: int = 12
const SPARE_AFTER_DROP: int = 6
## One tick is dropped when this many spare ticks were never needed during a window.
const UNUSED_SPARE: int = 3
const WINDOW_TICKS: int = 180
## After this many ticks without input the aircraft flies on with neutral controls.
const NEUTRAL_AFTER_TICKS: int = 15
## A frame further ahead than this is ignored: a hostile guest must not make the host loop.
const MAX_AHEAD: int = 240

## Newest guest tick already consumed; sent back to the guest as the acknowledgement.
var acked_tick: int = 0
var missed_ticks: int = 0
var skipped_ticks: int = 0

var _pending: Dictionary[int, ControlIntent] = {}
var _newest: int = 0
var _missing_run: int = 0
var _window_min_spare: int = MAX_AHEAD
var _window_left: int = WINDOW_TICKS


func receive(frame: NetMessage.InputFrame) -> void:
	if frame.newest_tick > acked_tick + MAX_AHEAD:
		return
	var first: int = frame.newest_tick - frame.intents.size() + 1
	for i: int in frame.intents.size():
		if first + i > acked_tick:
			_pending[first + i] = frame.intents[i]
	_newest = maxi(_newest, frame.newest_tick)


## True when enough input is buffered to start the simulation.
func is_primed() -> bool:
	return _newest >= START_DEPTH


func advance() -> void:
	if _newest <= acked_tick:
		_missing_run += 1
		missed_ticks += 1
		_window_min_spare = 0
		intent = intent.copy() if _missing_run <= NEUTRAL_AFTER_TICKS else ControlIntent.neutral()
		_drop_edges(intent)
		return
	_missing_run = 0
	_consume()
	var spare: int = _newest - acked_tick
	_window_min_spare = mini(_window_min_spare, spare)
	_window_left -= 1
	if spare > MAX_SPARE:
		_skip(spare - SPARE_AFTER_DROP)
	elif _window_left <= 0 and _window_min_spare >= UNUSED_SPARE:
		_skip(1)
	if _window_left <= 0 or spare > MAX_SPARE:
		_window_left = WINDOW_TICKS
		_window_min_spare = MAX_AHEAD


## Takes the next guest tick; one that was lost in every packet repeats the last steering.
func _consume() -> void:
	acked_tick += 1
	var next: ControlIntent = _pending.get(acked_tick)
	_pending.erase(acked_tick)
	if next == null:
		next = intent.copy()
		_drop_edges(next)
	intent = next


## A repeated intent must not repeat requests that count once.
static func _drop_edges(repeated: ControlIntent) -> void:
	repeated.altitude_request = 0
	repeated.next_target = false
	repeated.engine_switch = false


## Consumes `count` ticks at once without losing a button press, a change of the target or an altitude request.
func _skip(count: int) -> void:
	for i: int in count:
		var before: ControlIntent = intent
		_consume()
		intent.fire_secondary = intent.fire_secondary or before.fire_secondary
		intent.special = intent.special or before.special
		intent.next_target = intent.next_target or before.next_target
		# Two presses cancel each other.
		intent.engine_switch = intent.engine_switch != before.engine_switch
		if intent.altitude_request == 0:
			intent.altitude_request = before.altitude_request
	skipped_ticks += count
