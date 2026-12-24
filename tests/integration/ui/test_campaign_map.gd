# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Campaign map screen (M5-04): node states follow prerequisites, Fly opens the briefing of the
## selected mission inside the campaign, mission screens return to the map, and the layout fits
## phone (19.5:9) and tablet (4:3) screens.
extends GdUnitTestSuite

const MAP: String = "res://src/ui/campaign/campaign_map.tscn"
const BRIEFING: String = "res://src/ui/mission/briefing.tscn"
const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const PHONE: Vector2 = Vector2(2340, 1080)
const TABLET: Vector2 = Vector2(2048, 1536)

var _navigated: Array[String] = []


func before_test() -> void:
	TranslationServer.set_locale("en")
	InputActions.install()
	_navigated = []


func after_test() -> void:
	SceneRouter.current_params = {}


func _session(stars: Dictionary, flipped: Array[StringName] = []) -> CampaignService:
	var session: CampaignService = CampaignService.new()
	for id: String in stars:
		var result: MissionResult = MissionResult.new()
		result.mission_id = StringName(id)
		result.stars = stars[id]
		result.outcome = MissionResult.Outcome.SUCCESS
		result.reason = MissionResult.Reason.PRIMARY_COMPLETED
		result.credits = 100
		var sectors: Array[StringName] = []
		if id == stars.keys().back():
			sectors = flipped
		assert_int(session.apply_mission_result(result, sectors)).is_equal(OK)
	return session


func _map(session: CampaignService, screen_size: Vector2 = PHONE) -> CampaignMap:
	SceneRouter.current_params = {CampaignService.PARAM: session}
	var screen: CampaignMap = (load(MAP) as PackedScene).instantiate()
	screen.navigate = false
	screen.navigation_requested.connect(func(path: String) -> void: _navigated.append(path))
	add_child(screen)
	auto_free(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = screen_size
	screen.position = Vector2.ZERO
	return screen


func test_nodes_follow_prerequisites_and_fly_opens_the_briefing() -> void:
	var session: CampaignService = _session({"m00": 2})
	var screen: CampaignMap = _map(session)
	await await_idle_frame()
	assert_str(String(screen.selected)).is_equal("m01")
	assert_bool(screen.fly_button.disabled).is_false()
	assert_object(screen.view.buttons[&"m00"].icon).is_equal(UiScreenTheme.picture("icon_star"))
	assert_object(screen.view.buttons[&"m02"].icon).is_equal(UiScreenTheme.picture("icon_target"))
	screen.select(&"m02")
	assert_bool(screen.fly_button.disabled).is_true()
	assert_str(screen._requires.text).contains("Eyes on the River")
	screen.fly()
	assert_array(_navigated).is_empty()
	screen.view.buttons[&"m01"].pressed.emit()
	assert_str(String(screen.selected)).is_equal("m01")
	assert_bool(screen.fly_button.has_focus()).is_true()
	var params: Dictionary = screen.briefing_params()
	assert_str(params[BriefingScreen.PARAMS_KEY]).is_equal("res://content/missions/m01/mission.tres")
	assert_object(params[CampaignService.PARAM]).is_same(session)
	screen.fly()
	screen.go_back()
	assert_array(_navigated).contains_exactly([BRIEFING, MAIN_MENU])


func test_flipped_sectors_animate_once() -> void:
	var flipped: Array[StringName] = [&"sector_a2"]
	var session: CampaignService = _session({"m00": 1, "m01": 3}, flipped)
	var screen: CampaignMap = _map(session)
	assert_array(screen.view.flipping).contains_exactly(flipped)
	assert_float(screen.view.flip_progress).is_less(1.0)
	await await_millis(int(CampaignMap.FLIP_TIME_S * 1000.0) + 300)
	assert_float(screen.view.flip_progress).is_equal(1.0)
	assert_object(screen.view.owner_colour(&"sector_a2")).is_equal(CampaignMapView.BLUE_LAND)
	assert_array(session.take_last_flipped()).is_empty()


func _assert_fits(screen: CampaignMap) -> void:
	var bounds: Rect2 = screen.get_global_rect()
	assert_vector(bounds.position).is_equal(Vector2.ZERO)
	var panel: Rect2 = screen.panel_rect()
	assert_bool(bounds.encloses(panel)).override_failure_message("panel %s outside %s" % [panel, bounds]).is_true()
	var map: Rect2 = Rect2(screen.view.global_position + screen.view.map_rect().position, screen.view.map_rect().size)
	assert_bool(bounds.encloses(map)).is_true()
	assert_bool(map.intersects(panel)).override_failure_message("map %s overlaps panel %s" % [map, panel]).is_false()
	assert_float(map.size.x).is_greater(screen.size.x * 0.5)
	var rects: Array[Rect2] = []
	for button: Button in screen.view.buttons.values():
		var rect: Rect2 = button.get_global_rect()
		assert_bool(map.encloses(rect)).override_failure_message("node %s outside map" % button.name).is_true()
		for other: Rect2 in rects:
			assert_bool(rect.intersects(other)).override_failure_message("nodes overlap").is_false()
		rects.append(rect)
	# The panel text scrolls on short screens (M6-08); the buttons are pinned below it (QA F3).
	for button: Button in [screen.fly_button, screen.back_button]:
		var rect: Rect2 = button.get_global_rect()
		assert_bool(panel.encloses(rect)).is_true()
		assert_float(button.size.y).is_greater_equal(UiKit.MIN_BUTTON.y)


func test_layout_fits_phone_beside_and_tablet_below() -> void:
	var phone: CampaignMap = _map(_session({}), PHONE)
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(phone.is_stacked()).is_false()
	_assert_fits(phone)
	assert_float(phone.panel_rect().position.x).is_greater(phone.size.x * 0.5)
	var tablet: CampaignMap = _map(_session({}), TABLET)
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(tablet.is_stacked()).is_true()
	_assert_fits(tablet)
	assert_float(tablet.panel_rect().position.y).is_greater(tablet.size.y * 0.5)


func test_mission_screens_return_to_the_map_inside_a_campaign() -> void:
	var session: CampaignService = CampaignService.new()
	var inside: Dictionary = {CampaignService.PARAM: session, BriefingScreen.PARAMS_KEY: "x"}
	assert_str(CampaignMap.exit_path(inside)).is_equal(CampaignMap.PATH)
	assert_object(CampaignMap.exit_params(inside)[CampaignService.PARAM]).is_same(session)
	assert_int(CampaignMap.exit_params(inside).size()).is_equal(1)
	assert_str(CampaignMap.exit_path({})).is_equal(MAIN_MENU)
	assert_dict(CampaignMap.exit_params({})).is_empty()
	SceneRouter.current_params = inside
	var briefing: BriefingScreen = (load(BRIEFING) as PackedScene).instantiate()
	briefing.navigate = false
	briefing.navigation_requested.connect(func(path: String) -> void: _navigated.append(path))
	SceneRouter.current_params[BriefingScreen.PARAMS_KEY] = "res://content/missions/m01/mission.tres"
	add_child(briefing)
	auto_free(briefing)
	briefing.go_back()
	assert_array(_navigated).contains_exactly([CampaignMap.PATH])


func test_act_finale_opens_the_act_complete_screen_once() -> void:
	var session: CampaignService = _session({"m00": 1, "m01": 1, "m02": 1, "m03": 1, "m04": 1})
	var finale: MissionResult = MissionResult.new()
	finale.mission_id = &"m05"
	finale.stars = 2
	finale.outcome = MissionResult.Outcome.SUCCESS
	finale.reason = MissionResult.Reason.PRIMARY_COMPLETED
	finale.credits = 100
	var mission: MissionDef = load("res://content/missions/m05/mission.tres")
	assert_int(session.apply_mission_result(finale, mission.rewards.sectors_flipped, mission.rewards.unlocks)).is_equal(
		OK
	)
	var screen: CampaignMap = _map(session)
	await await_idle_frame()
	var panel: ActCompletePanel = screen.act_complete
	assert_object(panel).is_not_null()
	assert_int(panel.act.number).is_equal(1)
	assert_int(panel.next_act.number).is_equal(2)
	assert_int(panel.unlock_labels.size()).is_equal(3)
	assert_str(panel.unlock_labels[0].text).is_equal(tr(&"AIRCRAFT_BLUE_SCOUT_T2"))
	assert_object(screen.get_viewport().gui_get_focus_owner()).is_same(panel.continue_button)
	# Continue closes it; Back on the map works again.
	panel.continue_button.pressed.emit()
	await await_idle_frame()
	assert_object(screen.act_complete).is_null()
	assert_bool(is_instance_valid(panel)).is_false()
	assert_array(session.snapshot().unlocked_aircraft).contains(["blue_bomber_t2"])
	# Opening the map again does not show it twice.
	var again: CampaignMap = _map(session)
	await await_idle_frame()
	assert_object(again.act_complete).is_null()


func test_fly_and_back_stay_visible_on_a_phone() -> void:
	# QA F3: a 20:9 phone shows about 1500 x 675 units; the panel text is longer than the panel.
	var screen: CampaignMap = _map(_session({"m00": 2}), Vector2(1500, 675))
	await await_idle_frame()
	await await_idle_frame()
	for button: Button in [screen.fly_button, screen.back_button]:
		assert_bool(screen.get_global_rect().encloses(button.get_global_rect())).is_true()


func test_credits_are_visible_without_scrolling_on_a_tablet() -> void:
	# iPad (4:3) in viewport units.
	var screen: CampaignMap = _map(_session({"m00": 2}), Vector2(1675, 1256))
	await await_idle_frame()
	await await_idle_frame()
	assert_bool(screen.is_stacked()).is_true()
	assert_bool(screen.credits_visible()).is_true()
	assert_float(screen.fly_button.global_position.y).is_equal(screen.back_button.global_position.y)
