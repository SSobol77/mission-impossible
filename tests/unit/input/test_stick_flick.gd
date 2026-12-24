# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Flick gesture that starts a loop or a barrel roll (M8-12).
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0

var _flick: StickFlick


func before_test() -> void:
	_flick = StickFlick.new()


## Holds each [value, ticks] in turn; returns the tick numbers at which the gesture completed, signed.
func _play(moves: Array[Vector2]) -> Array[int]:
	var found: Array[int] = []
	var tick: int = 0
	for move: Vector2 in moves:
		for i: int in int(move.y):
			tick += 1
			var side: int = _flick.update(move.x, DT)
			if side != 0:
				found.append(side * tick)
	return found


func test_flick_then_hold_counts_once() -> void:
	assert_array(_play([Vector2(1, 6), Vector2(0, 6), Vector2(1, 90)])).has_size(1)
	assert_array(_play([Vector2(0, 30), Vector2(-1, 6), Vector2(0, 6), Vector2(-1, 90)])).has_size(1)


func test_ordinary_flying_never_counts() -> void:
	# Long turn, turn the same way after a long pause, reversal, short correcting taps, soft pushes.
	assert_array(_play([Vector2(1, 60), Vector2(0, 6), Vector2(1, 60)])).is_empty()
	assert_array(_play([Vector2(0, 30), Vector2(1, 6), Vector2(0, 30), Vector2(1, 60)])).is_empty()
	assert_array(_play([Vector2(0, 30), Vector2(1, 6), Vector2(0, 4), Vector2(-1, 60)])).is_empty()
	var taps: Array[Vector2] = [Vector2(0, 30)]
	for i: int in 10:
		taps.append_array([Vector2(1, 4), Vector2(0, 6)])
	assert_array(_play(taps)).is_empty()
	assert_array(_play([Vector2(0, 30), Vector2(0.6, 6), Vector2(0, 6), Vector2(0.6, 60)])).is_empty()


func test_taps_followed_by_a_hold_count() -> void:
	assert_array(_play([Vector2(1, 4), Vector2(0, 5), Vector2(1, 4), Vector2(0, 5), Vector2(1, 30)])).has_size(1)


func test_the_same_side_can_be_asked_for_again() -> void:
	var once: Array[Vector2] = [Vector2(1, 6), Vector2(0, 6), Vector2(1, 30), Vector2(0, 30)]
	var twice: Array[Vector2] = once.duplicate()
	twice.append_array(once)
	assert_array(_play(twice)).has_size(2)
