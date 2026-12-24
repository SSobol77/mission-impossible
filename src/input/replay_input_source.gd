# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Plays back a recorded sequence of intents, one per physics tick.
##
## Record `i` is returned for tick `start_tick + i`; ticks before the start or after the end yield
## a neutral intent. Each poll returns a copy, so consumers can never alter the recording.
## Used for deterministic tests, bug reproduction and attract-mode demos.
class_name ReplayInputSource
extends InputSource

var start_tick: int = 0
var _intents: Array[ControlIntent] = []


func _init(intents: Array[ControlIntent] = [], first_tick: int = 0) -> void:
	start_tick = first_tick
	for intent: ControlIntent in intents:
		_intents.append(intent.copy().sanitize())


## Builds a replay from serialized records (`ControlIntent.to_record()` layout).
## Malformed records become neutral intents; their count is reported via `invalid_count`.
static func from_records(records: Array, first_tick: int = 0) -> ReplayInputSource:
	var intents: Array[ControlIntent] = []
	for record: Variant in records:
		var arr: Array = record if record is Array else []
		intents.append(ControlIntent.from_record(arr))
	return ReplayInputSource.new(intents, first_tick)


## Number of records in `records` that `from_records` would replace with neutral input.
static func invalid_count(records: Array) -> int:
	var n: int = 0
	for record: Variant in records:
		var arr: Array = record if record is Array else []
		if not ControlIntent.is_valid_record(arr):
			n += 1
	return n


func poll(tick: int) -> ControlIntent:
	var index: int = tick - start_tick
	if index < 0 or index >= _intents.size():
		return ControlIntent.neutral()
	return _intents[index].copy()


func length() -> int:
	return _intents.size()


## True once every recorded tick has been played (tick is past the last record).
func is_finished(tick: int) -> bool:
	return tick - start_tick >= _intents.size()


## Serialized form, suitable for JSON (`Array` of `ControlIntent.to_record()`).
func to_records() -> Array:
	var out: Array = []
	for intent: ControlIntent in _intents:
		out.append(intent.to_record())
	return out
