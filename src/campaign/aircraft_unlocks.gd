# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Which aircraft the player may fly (M4-03 hangar). Every tier-1 aircraft is unlocked (Act I
## unlocks the T1 scout, fighter and bomber, docs/05-campaign-missions.md §1); higher tiers only when
## their id is in `unlocked_ids` (CampaignState.unlocked_aircraft, filled by act finales through
## `RewardDef.unlocks`, M5-08). The hangar receives an instance through the
## `SceneRouter` param `UNLOCKS_KEY` (Array of ids) or uses `defaults()`.
class_name AircraftUnlocks
extends RefCounted

const UNLOCKS_KEY: String = "unlocked_aircraft"

var unlocked_ids: Dictionary[StringName, bool] = {}


static func defaults() -> AircraftUnlocks:
	return AircraftUnlocks.new()


## From a router param: an Array of ids (String or StringName); anything else = defaults.
static func from_param(value: Variant) -> AircraftUnlocks:
	var unlocks: AircraftUnlocks = AircraftUnlocks.new()
	if value is Array:
		var ids: Array = value
		for id: Variant in ids:
			if id is String or id is StringName:
				unlocks.unlock(StringName(str(id)))
	return unlocks


func unlock(aircraft_id: StringName) -> void:
	unlocked_ids[aircraft_id] = true


func is_unlocked(def: AircraftDef) -> bool:
	return def != null and (def.tier <= 1 or unlocked_ids.has(def.id))


## Allowed aircraft of `mission` the player may pick, in mission order.
func selectable(mission: MissionDef) -> Array[AircraftDef]:
	var out: Array[AircraftDef] = []
	if mission == null:
		return out
	for def: AircraftDef in mission.allowed_aircraft:
		if is_unlocked(def):
			out.append(def)
	return out
