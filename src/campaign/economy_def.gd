# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name EconomyDef
extends Resource
## Mission-specific gross rewards come from RewardDef. Settlement and costs live here.

const TRACKS: Array[String] = ["engine", "armor", "weapons"]
@export var costs: PackedInt32Array
@export var speed_gain: float
@export var hp_gain: int
@export var power_gain: float
@export_range(0, 100) var replay_percent: int = 50
## M7-10 credit curve target: every upgrade of every Blue airframe is affordable by the end of Act IV
## with this share of the stars (first completions only), and not below it (EconomyCurve).
@export_range(0.0, 1.0) var target_star_fraction: float = 0.7
## Share of each mission's Red units an average player destroys (kill credits in the curve).
@export_range(0.0, 1.0) var expected_kill_fraction: float = 0.6


func payout(gross: int, replay: bool) -> int:
	if not replay:
		return gross
	# Split before multiplying to avoid overflow on large awards.
	@warning_ignore("integer_division")
	return (gross / 100) * replay_percent + ((gross % 100) * replay_percent) / 100


func level(state: CampaignState, id: StringName, track: String) -> int:
	return state.upgrades.get("%s/%s" % [id, track], 0)


func price(state: CampaignState, id: StringName, track: String) -> int:
	var current: int = level(state, id, track)
	if track not in TRACKS or costs.size() != 3 or current < 0 or current >= 3:
		return -1
	return costs[current]


func modified(base: AircraftDef, state: CampaignState) -> AircraftDef:
	var copy: AircraftDef = base.duplicate()
	copy.max_speed += speed_gain * level(state, base.upgrade_id(), "engine")
	copy.max_hp += hp_gain * level(state, base.upgrade_id(), "armor")
	copy.power_scale = base.power_scale * (1.0 + power_gain * level(state, base.upgrade_id(), "weapons"))
	return copy


static func summary(def: AircraftDef) -> String:
	return "%.1f m/s   ·   %d HP   ·   %d%% power" % [def.max_speed, def.max_hp, roundi(def.power_scale * 100)]
