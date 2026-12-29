# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name EconomyDef
extends Resource
## Mission-specific gross rewards come from RewardDef. Settlement and costs live here.

const TRACKS: Array[String] = ["engine", "armor", "weapons"]
## Credits for levels 1, 2 and 3 of each track. The tracks differ in price because they differ in measured value
## (docs/05-campaign-missions.md §7).
@export var engine_costs: PackedInt32Array
@export var armor_costs: PackedInt32Array
@export var weapons_costs: PackedInt32Array
## Gain per level as a share of the aircraft's own value, so that one price buys the same help for a light scout
## and for a heavy bomber.
@export_range(0.0, 1.0, 0.005) var speed_gain: float
## The engine track also makes the aircraft turn faster: speed alone changed no result of a dogfight (docs/05 §7).
@export_range(0.0, 1.0, 0.005) var turn_gain: float
@export_range(0.0, 1.0, 0.005) var hp_gain: float
@export_range(0.0, 1.0, 0.005) var power_gain: float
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


func track_costs(track: String) -> PackedInt32Array:
	match track:
		"engine":
			return engine_costs
		"armor":
			return armor_costs
		"weapons":
			return weapons_costs
	return PackedInt32Array()


func price(state: CampaignState, id: StringName, track: String) -> int:
	var current: int = level(state, id, track)
	var costs: PackedInt32Array = track_costs(track)
	if costs.size() != 3 or current < 0 or current >= 3:
		return -1
	return costs[current]


func modified(base: AircraftDef, state: CampaignState) -> AircraftDef:
	var copy: AircraftDef = base.duplicate()
	copy.max_speed = base.max_speed * (1.0 + speed_gain * level(state, base.upgrade_id(), "engine"))
	copy.max_turn_rate = base.max_turn_rate * (1.0 + turn_gain * level(state, base.upgrade_id(), "engine"))
	copy.max_hp = roundi(base.max_hp * (1.0 + hp_gain * level(state, base.upgrade_id(), "armor")))
	copy.power_scale = base.power_scale * (1.0 + power_gain * level(state, base.upgrade_id(), "weapons"))
	return copy


static func summary(def: AircraftDef) -> String:
	return "%.1f m/s   ·   %d HP   ·   %d%% power" % [def.max_speed, def.max_hp, roundi(def.power_scale * 100)]
