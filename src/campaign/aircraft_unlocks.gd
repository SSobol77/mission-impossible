# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Which aircraft the player may fly (M4-03 hangar). Every tier-1 aircraft is unlocked (Act I
## unlocks the T1 scout, fighter and bomber, docs/05-campaign-missions.md §1); higher tiers only when
## their id is in `unlocked_ids` (CampaignState.unlocked_aircraft, filled by act finales through
## `RewardDef.unlocks`, M5-08). The hangar receives an instance through the
## `SceneRouter` param `UNLOCKS_KEY` (Array of ids) or uses `defaults()`.
class_name AircraftUnlocks
extends RefCounted

const UNLOCKS_KEY: String = "unlocked_aircraft"
const ROSTER: String = "res://content/campaign/player_roster.tres"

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


## Aircraft the hangar lists for `mission`: first the ones the mission recommends (`allowed_aircraft`, best
## first, locked ones included as a goal), then every other aircraft the player owns (M8-30).
func listed(mission: MissionDef) -> Array[AircraftDef]:
	var out: Array[AircraftDef] = []
	if mission == null:
		return out
	out.append_array(mission.allowed_aircraft)
	for def: AircraftDef in roster().aircraft:
		if is_unlocked(def) and not has_id(out, def.id):
			out.append(def)
	return out


## Aircraft the player may fly in `mission`: everything they own, the recommended ones first.
func selectable(mission: MissionDef) -> Array[AircraftDef]:
	var out: Array[AircraftDef] = []
	for def: AircraftDef in listed(mission):
		if is_unlocked(def):
			out.append(def)
	return out


## The best aircraft for `mission` that the player owns; null when they own none of its recommended ones.
func recommended(mission: MissionDef) -> AircraftDef:
	if mission != null:
		for def: AircraftDef in mission.allowed_aircraft:
			if is_unlocked(def):
				return def
	return null


static func roster() -> PlayerRosterDef:
	return load(ROSTER) as PlayerRosterDef


static func has_id(aircraft: Array[AircraftDef], id: StringName) -> bool:
	return find(aircraft, id) != null


static func find(aircraft: Array[AircraftDef], id: StringName) -> AircraftDef:
	for def: AircraftDef in aircraft:
		if def.id == id:
			return def
	return null
