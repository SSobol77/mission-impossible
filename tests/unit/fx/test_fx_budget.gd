# SPDX-License-Identifier: GPL-2.0-only
extends GdUnitTestSuite


func test_reservations_expire_after_lifetime() -> void:
	var budget: FxBudget = FxBudget.new(100)
	assert_bool(budget.try_reserve(40, 1.0, 0.0, true)).is_true()
	assert_bool(budget.try_reserve(30, 2.0, 0.5, true)).is_true()
	assert_int(budget.live(0.9)).is_equal(70)
	assert_int(budget.live(1.0)).is_equal(30)
	assert_int(budget.live(2.5)).is_equal(0)
	assert_int(budget.peak).is_equal(70)


func test_hard_cap_refuses_essential_bursts() -> void:
	var budget: FxBudget = FxBudget.new(100)
	assert_bool(budget.try_reserve(90, 1.0, 0.0, true)).is_true()
	assert_bool(budget.try_reserve(20, 1.0, 0.0, true)).is_false()
	assert_int(budget.dropped).is_equal(1)
	assert_bool(budget.try_reserve(10, 1.0, 0.0, true)).is_true()
	assert_int(budget.live(0.0)).is_equal(100)


func test_cosmetic_bursts_stop_at_soft_cap() -> void:
	var budget: FxBudget = FxBudget.new(100, 0.75)
	assert_bool(budget.try_reserve(70, 1.0, 0.0, false)).is_true()
	assert_bool(budget.try_reserve(10, 1.0, 0.0, false)).is_false()
	# Explosions still fit under the hard cap.
	assert_bool(budget.try_reserve(30, 1.0, 0.0, true)).is_true()


func test_release_frees_a_cut_burst() -> void:
	var budget: FxBudget = FxBudget.new(100)
	budget.try_reserve(60, 1.0, 0.0, true)
	budget.release(60, 1.0)
	assert_int(budget.live(0.1)).is_equal(0)
