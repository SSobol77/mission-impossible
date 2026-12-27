# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

var session: CampaignService
var store: SlotStore


func before_test() -> void:
	session = CampaignService.new()
	store = auto_free(SlotStore.new())
	store.directory = "user://campaign_test_%d" % store.get_instance_id()
	assert_int(session.open_slot(store, 2)).is_equal(OK)


func after_test() -> void:
	if DirAccess.dir_exists_absolute(store.directory):
		for name: String in DirAccess.get_files_at(store.directory):
			DirAccess.remove_absolute(store.directory.path_join(name))
		DirAccess.remove_absolute(store.directory)


func _result(stars: int, credits: int) -> MissionResult:
	var result: MissionResult = MissionResult.new()
	result.mission_id = &"M01"
	result.credits = credits
	result.stars = stars
	if stars > 0:
		result.outcome = MissionResult.Outcome.SUCCESS
		result.reason = MissionResult.Reason.PRIMARY_COMPLETED
	return result


func test_best_stars_and_replay_after_reload() -> void:
	assert_int(session.apply_mission_result(_result(2, 101), [&"a1"])).is_equal(OK)
	var resumed: CampaignService = CampaignService.new()
	assert_int(resumed.open_slot(store, 2)).is_equal(OK)
	var replay: MissionResult = _result(1, 101)
	assert_int(resumed.apply_mission_result(replay)).is_equal(OK)
	assert_int(resumed.snapshot().credits).is_equal(151)
	assert_int(replay.credits).is_equal(101)
	assert_bool(ResultsScreen.result_lines(replay).has("Credits +50")).is_true()
	assert_that(resumed.snapshot().stars).is_equal({"M01": 2})
	assert_that(resumed.snapshot().sectors).is_equal({"a1": "blue"})
	assert_int(resumed.apply_mission_result(_result(3, 100))).is_equal(OK)
	assert_that(resumed.snapshot().stars).is_equal({"M01": 3})


func test_failure_does_not_complete_or_capture() -> void:
	assert_int(session.apply_mission_result(_result(0, 5), [&"a1"])).is_equal(OK)
	assert_that(session.snapshot().stars).is_equal({})
	assert_that(session.snapshot().sectors).is_equal({})
	assert_int(session.apply_mission_result(_result(1, 100))).is_equal(OK)
	assert_int(session.apply_mission_result(_result(0, 5))).is_equal(OK)
	assert_int(session.snapshot().credits).is_equal(107)


func test_invalid_or_duplicate_result_cannot_pay() -> void:
	var result: MissionResult = _result(1, 9)
	assert_int(session.apply_mission_result(result)).is_equal(OK)
	assert_int(session.apply_mission_result(result)).is_equal(ERR_ALREADY_EXISTS)
	assert_int(session.apply_mission_result(null)).is_equal(ERR_INVALID_PARAMETER)
	assert_int(session.apply_mission_result(_result(4, 1))).is_equal(ERR_INVALID_PARAMETER)
	assert_int(session.apply_mission_result(_result(1, -1))).is_equal(ERR_INVALID_PARAMETER)
	assert_int(session.apply_mission_result(_result(2, 2), [&""])).is_equal(ERR_INVALID_PARAMETER)
	assert_int(session.snapshot().credits).is_equal(9)


func test_spending_and_unlocks_are_persistent_and_isolated() -> void:
	assert_int(session.apply_mission_result(_result(2, 10))).is_equal(OK)
	for amount: int in [-1, 0, 11]:
		assert_int(session.spend_credits(amount)).is_equal(ERR_INVALID_PARAMETER)
	assert_int(session.spend_credits(10)).is_equal(OK)
	assert_int(session.unlock(&" ")).is_equal(ERR_INVALID_PARAMETER)
	assert_int(session.unlock(&"blue_scout_t2")).is_equal(OK)
	assert_int(session.unlock(&"blue_scout_t2")).is_equal(ERR_ALREADY_EXISTS)
	session.snapshot().unlocked_aircraft.clear()
	assert_int(session.snapshot().unlocked_aircraft.size()).is_equal(1)
	assert_int(session.open_slot(store, 1)).is_equal(OK)
	assert_bool(session.snapshot().unlocked_aircraft.is_empty()).is_true()
	assert_int(session.open_slot(store, 2)).is_equal(OK)
	assert_int(session.snapshot().credits).is_equal(0)
	assert_bool(session.snapshot().unlocked_aircraft.has("blue_scout_t2")).is_true()


func test_invalid_save_never_replaces_live_state() -> void:
	assert_int(session.apply_mission_result(_result(1, 12))).is_equal(OK)
	for raw: Dictionary in [
		{"credits": -1},
		{"credits": 2.5},
		{"credits": 5, "stars": {"M00": 4}},
		{"credits": 5, "upgrades": {"engine": -1}},
		{"credits": 5, "sectors": {"a1": "bad"}}
	]:
		assert_int(store.save_slot(1, SaveData.new(raw))).is_equal(OK)
		assert_int(session.open_slot(store, 1)).is_equal(ERR_INVALID_DATA)
	assert_int(session.snapshot().credits).is_equal(12)


func test_failed_commit_can_be_retried_without_duplicate_credit() -> void:
	var result: MissionResult = _result(2, 10)
	var path: String = store.directory
	assert_int(DirAccess.make_dir_recursive_absolute(path)).is_equal(OK)
	store.directory = path.path_join("file")
	var file: FileAccess = FileAccess.open(store.directory, FileAccess.WRITE)
	file.close()
	assert_int(session.apply_mission_result(result)).is_not_equal(OK)
	assert_int(session.snapshot().credits).is_equal(0)
	assert_int(result.campaign_credits).is_equal(-1)
	store.directory = path
	assert_int(session.apply_mission_result(result)).is_equal(OK)
	assert_int(session.snapshot().credits).is_equal(10)


func test_scene_parameters_and_standalone_isolation() -> void:
	var original: Dictionary = SceneRouter.current_params
	var briefing: BriefingScreen = auto_free(BriefingScreen.new())
	var hangar: HangarScreen = auto_free(HangarScreen.new())
	hangar.unlocks = AircraftUnlocks.defaults()
	var controller: MissionController = auto_free(MissionController.new())
	controller.mission = load("res://content/missions/m01/mission.tres")
	SceneRouter.current_params = {CampaignService.PARAM: session}
	SceneRouter.current_params = briefing.hangar_params().duplicate(true)
	SceneRouter.current_params = hangar.launch_params().duplicate(true)
	controller._on_mission_finished(_result(2, 55))
	SceneRouter.current_params = {}
	var standalone: MissionResult = _result(3, 80)
	controller._on_mission_finished(standalone)
	SceneRouter.current_params = original
	assert_int(standalone.campaign_credits).is_equal(-1)
	assert_int(session.snapshot().credits).is_equal(55)
	assert_that(session.snapshot().sectors).is_equal({"sector_a2": "blue"})


func test_cap_and_legacy_levels() -> void:
	var raw: Dictionary = {"credits": CampaignState.MAX_CREDITS, "upgrades": {"engine": 3}, "settings_version": 2}
	assert_int(store.save_slot(2, SaveData.new(raw))).is_equal(OK)
	assert_int(session.open_slot(store, 2)).is_equal(OK)
	assert_int(session.apply_mission_result(_result(1, 1))).is_equal(ERR_PARAMETER_RANGE_ERROR)
	assert_int(session.spend_credits(1)).is_equal(OK)
	assert_int(session.snapshot().credits).is_equal(CampaignState.MAX_CREDITS - 1)
	assert_that(session.snapshot().upgrades).is_equal({"engine": 3})
	assert_int(session.snapshot().settings_version).is_equal(2)


func test_three_levels_and_invalid_purchases() -> void:
	var plane: AircraftDef = load("res://content/aircraft/blue_fighter_t1.tres")
	var other: AircraftDef = load("res://content/aircraft/blue_scout_t1.tres")
	assert_int(session.buy_upgrade(plane, "engine")).is_equal(ERR_INVALID_PARAMETER)
	assert_int(session.apply_mission_result(_result(1, 900))).is_equal(OK)
	assert_int(session.buy_upgrade(plane, "bogus")).is_equal(ERR_INVALID_PARAMETER)
	for i: int in 3:
		assert_int(session.buy_upgrade(plane, "engine")).is_equal(OK)
	assert_int(session.buy_upgrade(plane, "engine")).is_equal(ERR_INVALID_PARAMETER)
	assert_int(session.open_slot(store, 2)).is_equal(OK)
	# 900 minus the three engine levels (economy.tres costs 40 + 65 + 105, M8-60).
	assert_int(session.snapshot().credits).is_equal(690)
	assert_float(session.modified_aircraft(plane).max_speed).is_equal_approx(plane.max_speed * 1.12, 0.001)
	assert_float(session.modified_aircraft(other).max_speed).is_equal(other.max_speed)


func test_last_flipped_reports_new_blue_sectors_once() -> void:
	assert_int(session.apply_mission_result(_result(2, 10), [&"sector_a2"])).is_equal(OK)
	assert_array(session.take_last_flipped()).contains_exactly([&"sector_a2"])
	assert_array(session.take_last_flipped()).is_empty()
	# A replay flips nothing new.
	assert_int(session.apply_mission_result(_result(3, 10), [&"sector_a2"])).is_equal(OK)
	assert_array(session.take_last_flipped()).is_empty()
	assert_int(session.slot()).is_equal(2)


func test_first_success_unlocks_aircraft_once() -> void:
	var unlocks: Array[StringName] = [&"blue_scout_t2", &"blue_fighter_t2"]
	var failed: MissionResult = _result(0, 0)
	failed.outcome = MissionResult.Outcome.FAILURE
	assert_int(session.apply_mission_result(failed, [], unlocks)).is_equal(OK)
	assert_array(session.snapshot().unlocked_aircraft).is_empty()
	assert_str(String(session.take_first_completion())).is_empty()
	assert_int(session.apply_mission_result(_result(1, 10), [], unlocks)).is_equal(OK)
	assert_array(session.snapshot().unlocked_aircraft).contains_exactly(["blue_scout_t2", "blue_fighter_t2"])
	assert_array(session.take_last_unlocked()).contains_exactly(unlocks)
	assert_array(session.take_last_unlocked()).is_empty()
	assert_str(String(session.take_first_completion())).is_equal("M01")
	assert_str(String(session.take_first_completion())).is_empty()
	# A replay is not a first completion and unlocks nothing new; the unlocks survive a reload.
	assert_int(session.apply_mission_result(_result(3, 10), [], unlocks)).is_equal(OK)
	assert_str(String(session.take_first_completion())).is_empty()
	assert_array(session.take_last_unlocked()).is_empty()
	var resumed: CampaignService = CampaignService.new()
	assert_int(resumed.open_slot(store, 2)).is_equal(OK)
	assert_array(resumed.snapshot().unlocked_aircraft).contains_exactly(["blue_scout_t2", "blue_fighter_t2"])


func test_invalid_unlock_id_rejects_the_whole_result() -> void:
	var unlocks: Array[StringName] = [&" bad"]
	assert_int(session.apply_mission_result(_result(1, 10), [], unlocks)).is_equal(ERR_INVALID_PARAMETER)
	assert_int(session.snapshot().credits).is_equal(0)
	assert_dict(session.snapshot().stars).is_empty()
