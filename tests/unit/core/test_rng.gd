# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const RngScript := preload("res://src/core/rng.gd")

var _rng: Node


func before_test() -> void:
	_rng = auto_free(RngScript.new())


func _sequence(stream_name: StringName, count: int) -> Array[int]:
	var out: Array[int] = []
	var gen: RandomNumberGenerator = _rng.call("stream", stream_name)
	for i: int in count:
		out.append(gen.randi())
	return out


func test_same_seed_gives_same_sequence() -> void:
	_rng.call("seed_mission", 42)
	var first: Array[int] = _sequence(&"ai", 16)
	_rng.call("seed_mission", 42)
	var second: Array[int] = _sequence(&"ai", 16)
	assert_array(second).is_equal(first)


func test_different_seed_gives_different_sequence() -> void:
	_rng.call("seed_mission", 42)
	var first: Array[int] = _sequence(&"ai", 16)
	_rng.call("seed_mission", 43)
	var second: Array[int] = _sequence(&"ai", 16)
	assert_array(second).is_not_equal(first)


func test_streams_are_independent() -> void:
	_rng.call("seed_mission", 7)
	var weapons_reference: Array[int] = _sequence(&"weapons", 8)
	_rng.call("seed_mission", 7)
	# Consuming another stream first must not change the weapons sequence.
	_sequence(&"ai", 100)
	var weapons_after: Array[int] = _sequence(&"weapons", 8)
	assert_array(weapons_after).is_equal(weapons_reference)


func test_streams_differ_from_each_other() -> void:
	_rng.call("seed_mission", 7)
	assert_array(_sequence(&"ai", 8)).is_not_equal(_sequence(&"weapons", 8))


func test_derive_seed_is_pure() -> void:
	var a: int = RngScript.derive_seed(1234, &"fx")
	var b: int = RngScript.derive_seed(1234, &"fx")
	assert_int(a).is_equal(b)
	assert_int(RngScript.derive_seed(1235, &"fx")).is_not_equal(a)
