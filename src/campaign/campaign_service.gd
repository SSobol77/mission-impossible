# SPDX-License-Identifier: GPL-2.0-only
class_name CampaignService
extends RefCounted
## A session travels with the campaign scene parameters. Standalone flights have no session.

const PARAM: String = "campaign"
var _state: CampaignState = CampaignState.new()
var _store: SlotStore
var _slot: int = 0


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


func apply_mission_result(result: MissionResult, sectors: Array[StringName] = []) -> Error:
	if not _valid_result(result, sectors):
		return ERR_INVALID_PARAMETER
	if result.campaign_credits >= 0:
		return ERR_ALREADY_EXISTS
	var id: String = String(result.mission_id)
	var previous: int = _state.stars.get(id, 0)
	# Odd payouts round down. Keep the director's gross reward intact for replay logs.
	var earned: int = result.credits >> 1 if previous > 0 else result.credits
	if earned > CampaignState.MAX_CREDITS - _state.credits:
		return ERR_PARAMETER_RANGE_ERROR
	var candidate: CampaignState = snapshot()
	candidate.credits += earned
	if result.succeeded():
		candidate.stars[id] = maxi(previous, result.stars)
		for sector: StringName in sectors:
			candidate.sectors[String(sector)] = "blue"
	var err: Error = _commit(candidate)
	if err == OK:
		result.campaign_credits = earned
	return err
