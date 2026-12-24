# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const LogScript := preload("res://src/core/event_log.gd")

var _log: Node


func before_test() -> void:
	_log = auto_free(LogScript.new())
	_log.call("configure", 4)


func _seqs() -> Array[int]:
	var out: Array[int] = []
	var entries: Array[Dictionary] = _log.call("entries")
	for e: Dictionary in entries:
		out.append(e["seq"])
	return out


func test_keeps_order_below_capacity() -> void:
	for i: int in 3:
		_log.call("record", &"test", {"i": i})
	assert_array(_seqs()).is_equal([0, 1, 2])


func test_ring_buffer_overwrites_oldest() -> void:
	for i: int in 6:
		_log.call("record", &"test", {"i": i})
	assert_array(_seqs()).is_equal([2, 3, 4, 5])
	assert_int(_log.call("total_recorded")).is_equal(6)


func test_dump_writes_json_lines() -> void:
	_log.call("record", &"combat", {"event": "kill"})
	var path: String = "user://test_event_log_dump.jsonl"
	assert_int(_log.call("dump_to", path)).is_equal(OK)
	var text: String = FileAccess.get_file_as_string(path)
	assert_str(text).contains('"category":"combat"')
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
