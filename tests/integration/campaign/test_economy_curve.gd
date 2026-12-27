# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Credit curve (M7-10): every upgrade of every Blue airframe is affordable by the end of Act IV
## with 70 % of the stars (first completions, expected kills), and not with clearly fewer stars.
extends GdUnitTestSuite

const CAMPAIGN: String = "res://content/campaign/blue_campaign.tres"
const ECONOMY: String = "res://content/campaign/economy.tres"


func _campaign() -> CampaignDef:
	return load(CAMPAIGN) as CampaignDef


func _economy() -> EconomyDef:
	return load(ECONOMY) as EconomyDef


func test_airframes_are_the_nine_blue_aircraft() -> void:
	var ids: PackedStringArray = EconomyCurve.airframes(_campaign())
	assert_int(ids.size()).is_equal(9)
	for id: String in ids:
		assert_str(id).starts_with("blue_")
	# These share the upgrades of another aircraft (M8-29, M8-31).
	for shared: String in ["biplane", "falcon", "goshawk", "stork", "condor"]:
		assert_bool(ids.has("blue_%s_t1" % shared)).is_false()


func test_all_upgrades_need_seventy_percent_of_the_stars() -> void:
	var economy: EconomyDef = _economy()
	var cost: int = EconomyCurve.total_upgrade_cost(economy, EconomyCurve.airframes(_campaign()).size())
	var target: float = economy.target_star_fraction
	assert_float(target).is_equal_approx(0.7, 0.0001)
	var at_target: float = EconomyCurve.income(_campaign(), target, economy.expected_kill_fraction)
	assert_float(at_target).override_failure_message("income %.0f < cost %d" % [at_target, cost]).is_greater_equal(
		float(cost)
	)
	var break_even: float = EconomyCurve.break_even_star_fraction(_campaign(), economy)
	# Affordable from 68-70 % of the stars; below that, something stays unbought.
	assert_float(break_even).is_between(target - 0.02, target + 0.001)
	var below: float = EconomyCurve.income(_campaign(), target - 0.05, economy.expected_kill_fraction)
	assert_float(below).is_less(float(cost))


func test_three_stars_everywhere_leaves_a_surplus_and_zero_stars_cannot_pay() -> void:
	var economy: EconomyDef = _economy()
	var cost: int = EconomyCurve.total_upgrade_cost(economy, 9)
	assert_float(EconomyCurve.income(_campaign(), 1.0, economy.expected_kill_fraction)).is_greater(cost * 1.1)
	assert_float(EconomyCurve.income(_campaign(), 0.0, 1.0)).is_less(float(cost))


func test_income_grows_act_by_act() -> void:
	var previous: float = 0.0
	for act: int in range(1, 5):
		var income: float = EconomyCurve.income(_campaign(), 0.7, 0.6, act)
		assert_float(income).is_greater(previous)
		previous = income


func test_cost_formula() -> void:
	var economy: EconomyDef = EconomyDef.new()
	economy.engine_costs = PackedInt32Array([10, 20, 30])
	economy.armor_costs = PackedInt32Array([10, 20, 30])
	economy.weapons_costs = PackedInt32Array([10, 20, 30])
	assert_int(EconomyCurve.total_upgrade_cost(economy, 2)).is_equal(60 * 3 * 2)
