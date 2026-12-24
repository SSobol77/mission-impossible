# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## When campaign cinematics play (M7-11): intro + act 1 on a new campaign, each act intro once,
## outro (+ finale) after an act, replay list in story order, seen ids saved with the campaign.
extends GdUnitTestSuite

const CAMPAIGN: String = "res://content/campaign/blue_campaign.tres"

var _campaign: CampaignDef


func before() -> void:
	_campaign = load(CAMPAIGN)


func _state(stars: Dictionary, seen: Array[String] = []) -> CampaignState:
	var state: CampaignState = CampaignState.new()
	state.stars = stars.duplicate()
	state.cinematics = seen.duplicate()
	return state


func _ids(values: Array[StringName]) -> PackedStringArray:
	var out: PackedStringArray = []
	for id: StringName in values:
		out.append(String(id))
	return out


func test_new_campaign_plays_intro_then_act_one() -> void:
	assert_array(_ids(CinematicSchedule.on_map(_campaign, _state({})))).contains_exactly(["intro", "act_1"])


func test_seen_cinematics_do_not_play_again() -> void:
	var seen: Array[String] = ["intro", "act_1"]
	assert_array(CinematicSchedule.on_map(_campaign, _state({}, seen))).is_empty()
	assert_array(CinematicSchedule.on_map(_campaign, _state({"m00": 3}, seen))).is_empty()


func test_old_save_in_a_later_act_gets_that_acts_intro_only() -> void:
	var stars: Dictionary = {}
	for node: CampaignMissionDef in _campaign.missions:
		if node.act == 1:
			stars[String(node.id)] = 2
	assert_int(_campaign.current_act(_state(stars))).is_equal(2)
	assert_array(_ids(CinematicSchedule.on_map(_campaign, _state(stars)))).contains_exactly(["act_2"])


func test_after_an_act_comes_its_outro_and_after_the_last_the_finale() -> void:
	assert_array(_ids(CinematicSchedule.after_act(_campaign, 1))).contains_exactly(["act_end_1"])
	assert_array(_ids(CinematicSchedule.after_act(_campaign, 4))).contains_exactly(["act_end_4", "finale"])


func test_replay_list_is_in_story_order() -> void:
	var seen: Array[String] = ["finale", "act_1", "intro", "act_end_1"]
	assert_array(_ids(CinematicSchedule.replayable(_state({}, seen)))).contains_exactly(
		["intro", "act_1", "act_end_1", "finale"]
	)
	assert_int(CinematicSchedule.story_order().size()).is_equal(10)


func test_seen_ids_survive_a_save_and_bad_ids_are_rejected() -> void:
	var session: CampaignService = CampaignService.new()
	assert_int(session.mark_cinematic_seen(&"intro")).is_equal(OK)
	assert_int(session.mark_cinematic_seen(&"intro")).is_equal(OK)
	assert_int(session.mark_cinematic_seen(&" bad")).is_equal(ERR_INVALID_PARAMETER)
	var saved: Dictionary = session.snapshot().to_dict()
	assert_array(saved["cinematics"]).contains_exactly(["intro"])
	assert_array(CampaignState.from_dict(saved).cinematics).contains_exactly(["intro"])
	var old: Dictionary = saved.duplicate()
	old.erase("cinematics")
	assert_array(CampaignState.from_dict(old).cinematics).is_empty()
	var broken: Dictionary = saved.duplicate()
	broken["cinematics"] = ["intro", "intro"]
	assert_object(CampaignState.from_dict(broken)).is_null()
	broken["cinematics"] = "intro"
	assert_object(CampaignState.from_dict(broken)).is_null()
