# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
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


func test_emitter_cap_refuses_bursts_beyond_draw_call_budget() -> void:
	var budget: FxBudget = FxBudget.new(10000, 0.75, 8)
	assert_bool(budget.try_reserve(10, 1.0, 0.0, true, 5)).is_true()
	# Cosmetic bursts stop at the soft cap (6 emitters), essential ones at the hard cap (8).
	assert_bool(budget.try_reserve(10, 1.0, 0.0, false, 2)).is_false()
	assert_bool(budget.try_reserve(10, 1.0, 0.0, true, 3)).is_true()
	assert_bool(budget.try_reserve(10, 1.0, 0.0, true, 1)).is_false()
	assert_int(budget.live_emitters(0.5)).is_equal(8)
	assert_int(budget.emitter_peak).is_equal(8)
	assert_int(budget.dropped).is_equal(2)
	# Expired bursts free their emitters.
	assert_int(budget.live_emitters(1.5)).is_equal(0)
	assert_bool(budget.try_reserve(10, 1.0, 1.5, false, 6)).is_true()


func test_zero_emitter_cap_is_unlimited() -> void:
	var budget: FxBudget = FxBudget.new(10000)
	for i: int in 50:
		assert_bool(budget.try_reserve(10, 1.0, 0.0, true, 4)).is_true()
	assert_int(budget.live_emitters(0.0)).is_equal(200)
