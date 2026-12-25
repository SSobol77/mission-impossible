# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name CampaignService
extends RefCounted
## A session travels with the campaign scene parameters. Standalone flights have no session.

const PARAM: String = "campaign"
const ECONOMY: EconomyDef = preload("res://content/campaign/economy.tres")
var _state: CampaignState = CampaignState.new()
var _store: SlotStore
var _slot: int = 0
## Sectors the last applied mission result turned Blue (not saved): the campaign map animates them once.
var _last_flipped: Array[StringName] = []
## Aircraft the last applied result unlocked (not saved): shown once on the act-complete screen.
var _last_unlocked: Array[StringName] = []
## Mission the last applied result completed for the first time (not saved), else empty.
var _last_first_completion: StringName = &""


func snapshot() -> CampaignState:
	return CampaignState.from_dict(_state.to_dict())


func open_slot(store: SlotStore, slot: int) -> Error:
	if store == null:
		return ERR_INVALID_PARAMETER
	var data: SaveData = store.load_slot(slot)
	var candidate: CampaignState = CampaignState.new()
	if data != null:
		candidate = CampaignState.from_dict(data.campaign)
		if candidate == null:
			return ERR_INVALID_DATA
	elif store.last_error != ERR_FILE_NOT_FOUND:
		return store.last_error
	_state = candidate
	_store = store
	_slot = slot
	return OK


func _commit(candidate: CampaignState) -> Error:
	if _slot != 0:
		if not is_instance_valid(_store):
			return ERR_UNCONFIGURED
		var err: Error = _store.save_slot(_slot, SaveData.new(candidate.to_dict()))
		if err != OK:
			return err
	_state = candidate
	return OK


func spend_credits(amount: int) -> Error:
	if amount <= 0 or amount > _state.credits:
		return ERR_INVALID_PARAMETER
	var candidate: CampaignState = snapshot()
	candidate.credits -= amount
	return _commit(candidate)


func unlock(aircraft_id: StringName) -> Error:
	var id: String = String(aircraft_id)
	if not CampaignState.valid_id(id):
		return ERR_INVALID_PARAMETER
	if _state.unlocked_aircraft.has(id):
		return ERR_ALREADY_EXISTS
	var candidate: CampaignState = snapshot()
	candidate.unlocked_aircraft.append(id)
	return _commit(candidate)


func _valid_result(result: MissionResult, sectors: Array[StringName]) -> bool:
	if result == null or not CampaignState.valid_id(String(result.mission_id)):
		return false
	if result.credits < 0 or result.kills < 0 or sectors.size() > 2:
		return false
	for sector: StringName in sectors:
		if not CampaignState.valid_id(String(sector)):
			return false
	if result.succeeded():
		return result.stars >= 1 and result.stars <= 3
	return result.outcome == MissionResult.Outcome.FAILURE and result.stars == 0


## Applies a finished mission: credits, best stars, flipped sectors and, on the first success, the
## aircraft in `unlocks` (one save transaction).
func apply_mission_result(
	result: MissionResult, sectors: Array[StringName] = [], unlocks: Array[StringName] = []
) -> Error:
	if not _valid_result(result, sectors):
		return ERR_INVALID_PARAMETER
	for aircraft_id: StringName in unlocks:
		if not CampaignState.valid_id(String(aircraft_id)):
			return ERR_INVALID_PARAMETER
	if result.campaign_credits >= 0:
		return ERR_ALREADY_EXISTS
	var id: String = String(result.mission_id)
	var previous: int = _state.stars.get(id, 0)
	# Odd payouts round down. Keep the director's gross reward intact for replay logs.
	var earned: int = ECONOMY.payout(result.credits, previous > 0)
	if earned > CampaignState.MAX_CREDITS - _state.credits:
		return ERR_PARAMETER_RANGE_ERROR
	var candidate: CampaignState = snapshot()
	candidate.credits += earned
	var flipped: Array[StringName] = []
	var unlocked: Array[StringName] = []
	var first: bool = result.succeeded() and previous == 0
	if result.succeeded():
		candidate.stars[id] = maxi(previous, result.stars)
		for sector: StringName in sectors:
			if candidate.sectors.get(String(sector)) != "blue":
				flipped.append(sector)
			candidate.sectors[String(sector)] = "blue"
	if first:
		for aircraft_id: StringName in unlocks:
			if not candidate.unlocked_aircraft.has(String(aircraft_id)):
				candidate.unlocked_aircraft.append(String(aircraft_id))
				unlocked.append(aircraft_id)
	var err: Error = _commit(candidate)
	if err == OK:
		result.campaign_credits = earned
		_last_flipped = flipped
		_last_unlocked = unlocked
		_last_first_completion = result.mission_id if first else &""
	return err


## Records that the player has seen cinematic `id` (M7-11); seeing it again changes nothing.
func mark_cinematic_seen(id: StringName) -> Error:
	if not CampaignState.valid_id(String(id)):
		return ERR_INVALID_PARAMETER
	if _state.cinematics.has(String(id)):
		return OK
	var candidate: CampaignState = snapshot()
	candidate.cinematics.append(String(id))
	return _commit(candidate)


## Sectors flipped by the last applied result; cleared by the call (the map animates them once).
func take_last_flipped() -> Array[StringName]:
	var out: Array[StringName] = _last_flipped.duplicate()
	_last_flipped.clear()
	return out


## Aircraft unlocked by the last applied result; cleared by the call.
func take_last_unlocked() -> Array[StringName]:
	var out: Array[StringName] = _last_unlocked.duplicate()
	_last_unlocked.clear()
	return out


## Mission completed for the first time by the last applied result (empty if none); cleared by the call.
func take_first_completion() -> StringName:
	var out: StringName = _last_first_completion
	_last_first_completion = &""
	return out


## The clan the player fights for; `HomeSide` reads it from the scene parameters.
func side() -> Team.Faction:
	return _state.side


## Changes the clan and saves the slot. Allowed at any time: progress does not depend on it.
func choose_side(chosen: Team.Faction) -> Error:
	if chosen != Team.Faction.BLUE and chosen != Team.Faction.RED:
		return ERR_INVALID_PARAMETER
	var candidate: CampaignState = snapshot()
	candidate.side = chosen
	return _commit(candidate)


func slot() -> int:
	return _slot


## Debit and level advance are one save transaction.
func buy_upgrade(aircraft: AircraftDef, track: String) -> Error:
	if aircraft == null or aircraft.team != Team.Faction.BLUE or not CampaignState.valid_id(String(aircraft.id)):
		return ERR_INVALID_PARAMETER
	if aircraft.tier > 1 and not _state.unlocked_aircraft.has(String(aircraft.id)):
		return ERR_UNAUTHORIZED
	var cost: int = ECONOMY.price(_state, aircraft.upgrade_id(), track)
	if cost <= 0 or cost > _state.credits:
		return ERR_INVALID_PARAMETER
	var candidate: CampaignState = snapshot()
	candidate.credits -= cost
	candidate.upgrades["%s/%s" % [aircraft.upgrade_id(), track]] = (
		ECONOMY.level(_state, aircraft.upgrade_id(), track) + 1
	)
	return _commit(candidate)


func modified_aircraft(base: AircraftDef) -> AircraftDef:
	return ECONOMY.modified(base, _state)
