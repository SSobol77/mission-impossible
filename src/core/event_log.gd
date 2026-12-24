# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Ring buffer of gameplay events for debugging (autoload `EventLog`). Local only, no network.
##
## Usage: EventLog.record(&"combat", {"event": "kill", "victim": victim.name})
extends Node

const DEFAULT_CAPACITY: int = 1024

var _capacity: int = DEFAULT_CAPACITY
var _entries: Array[Dictionary] = []
var _next_index: int = 0
var _total: int = 0


## Changes capacity and clears the buffer.
func configure(capacity: int) -> void:
	assert(capacity > 0)
	_capacity = maxi(capacity, 1)
	clear()


func clear() -> void:
	_entries.clear()
	_next_index = 0
	_total = 0


## Appends an entry; overwrites the oldest one when the buffer is full.
func record(category: StringName, data: Dictionary = {}) -> void:
	var entry: Dictionary = {
		"seq": _total,
		"time_ms": Time.get_ticks_msec(),
		"category": String(category),
		"data": data,
	}
	if _entries.size() < _capacity:
		_entries.append(entry)
	else:
		_entries[_next_index] = entry
	_next_index = (_next_index + 1) % _capacity
	_total += 1


## Entries oldest → newest.
func entries() -> Array[Dictionary]:
	if _entries.size() < _capacity:
		return _entries.duplicate()
	var ordered: Array[Dictionary] = []
	ordered.append_array(_entries.slice(_next_index))
	ordered.append_array(_entries.slice(0, _next_index))
	return ordered


## Number of entries ever recorded (including overwritten ones).
func total_recorded() -> int:
	return _total


## Writes entries as JSON lines. Returns the error of the file operation.
func dump_to(path: String) -> Error:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	for entry: Dictionary in entries():
		file.store_line(JSON.stringify(entry))
	file.close()
	return OK
