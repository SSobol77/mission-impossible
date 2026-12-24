# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission rewards (docs/05-campaign-missions.md §4, docs/01-game-design.md): credits for completion,
## per star and per kill, the campaign sectors that flip to Blue on success and the aircraft unlocked
## by the first success (an act finale unlocks the next act's tier, docs/05-campaign-missions.md §1).
class_name RewardDef
extends Resource

const AIRCRAFT_PATH: String = "res://content/aircraft/%s.tres"
## One tier of the three Blue roles.
const MAX_UNLOCKS: int = 3

@export_range(0, 100000) var base_credits: int = 100
@export_range(0, 100000) var per_star_credits: int = 50
@export_range(0, 10000) var per_kill_credits: int = 5
@export var sectors_flipped: Array[StringName] = []
## AircraftDef ids (`content/aircraft/<id>.tres`) added to the campaign's unlocked aircraft.
@export var unlocks: Array[StringName] = []


## Credits for a successful mission with `stars` (0..3) and `kills`.
func credits_for(stars: int, kills: int) -> int:
	return base_credits + per_star_credits * clampi(stars, 0, 3) + per_kill_credits * maxi(kills, 0)


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if base_credits < 0 or per_star_credits < 0 or per_kill_credits < 0:
		errors.append("rewards: credits must be >= 0")
	if sectors_flipped.size() > 2:
		errors.append("rewards: a mission flips at most 2 sectors (got %d)" % sectors_flipped.size())
	if unlocks.size() > MAX_UNLOCKS:
		errors.append("rewards: a mission unlocks at most %d aircraft (got %d)" % [MAX_UNLOCKS, unlocks.size()])
	for id: StringName in unlocks:
		if not ResourceLoader.exists(AIRCRAFT_PATH % id):
			errors.append("rewards: unlocks unknown aircraft %s" % id)
	return errors
