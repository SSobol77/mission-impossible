# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name CampaignState
extends RefCounted
## A completed mission is represented by its best nonzero star count.

const MAX_CREDITS: int = 9007199254740991
var credits: int = 0
var stars: Dictionary = {}
var unlocked_aircraft: Array[String] = []
var upgrades: Dictionary = {}
var sectors: Dictionary = {}
## Cinematic ids the player has seen (M7-11): they play once and can be replayed from the map.
var cinematics: Array[String] = []
var settings_version: int = 1
## The clan the player fights for (M8-35). It changes only how the campaign looks and reads: the rules, the
## sectors and the aircraft ids are those of the Blue campaign ("blue" = the player's own clan).
var side: Team.Faction = Team.Faction.BLUE


func to_dict() -> Dictionary:
	return {
		"credits": credits,
		"stars": stars.duplicate(),
		"unlocked_aircraft": unlocked_aircraft.duplicate(),
		"upgrades": upgrades.duplicate(),
		"sectors": sectors.duplicate(),
		"cinematics": cinematics.duplicate(),
		"settings_version": settings_version,
		"side": Team.name_of(side),
	}


static func valid_id(value: Variant) -> bool:
	return value is String and not str(value).strip_edges().is_empty() and str(value) == str(value).strip_edges()


static func _integer(value: Variant, low: int, high: int) -> bool:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	var number: float = value
	return is_finite(number) and number >= low and number <= high and number == floorf(number)


static func _levels(raw: Variant, target: Dictionary, minimum: int) -> bool:
	if not raw is Dictionary:
		return false
	var values: Dictionary = raw
	for key: Variant in values:
		if not valid_id(key) or not _integer(values[key], minimum, 3):
			return false
		var level: int = values[key]
		target[key] = level
	return true


func _read_roster(raw: Variant, owners: Variant) -> bool:
	if not raw is Array or not owners is Dictionary:
		return false
	var ids: Array = raw
	for id: Variant in ids:
		if not valid_id(id) or unlocked_aircraft.has(str(id)):
			return false
		unlocked_aircraft.append(str(id))
	var ownership: Dictionary = owners
	for sector: Variant in ownership:
		if not valid_id(sector) or ownership[sector] not in ["blue", "red", "neutral"]:
			return false
		sectors[sector] = ownership[sector]
	return true


## Seen cinematic ids (saves from before M7-11 have none).
func _read_cinematics(raw: Variant) -> bool:
	if not raw is Array:
		return false
	var ids: Array = raw
	for id: Variant in ids:
		if not valid_id(id) or cinematics.has(str(id)):
			return false
		cinematics.append(str(id))
	return true


static func from_dict(raw: Dictionary) -> CampaignState:
	var state: CampaignState = CampaignState.new()
	if not _integer(raw.get("credits"), 0, MAX_CREDITS) or not _integer(raw.get("settings_version", 1), 1, MAX_CREDITS):
		return null
	if not _levels(raw.get("stars", {}), state.stars, 1) or not _levels(raw.get("upgrades", {}), state.upgrades, 0):
		return null
	if not state._read_roster(raw.get("unlocked_aircraft", []), raw.get("sectors", {})):
		return null
	if not state._read_cinematics(raw.get("cinematics", [])):
		return null
	# Saves from before M8-35 have no side and are Blue.
	var side_name: Variant = raw.get("side", Team.name_of(Team.Faction.BLUE))
	if side_name is not String or str(side_name) not in ["blue", "red"]:
		return null
	state.side = Team.side_of(str(side_name))
	state.credits = raw["credits"]
	state.settings_version = raw.get("settings_version", 1)
	return state
