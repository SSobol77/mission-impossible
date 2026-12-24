# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Cinematic screen and campaign hooks (M7-11): queued cinematics play in order, hold-to-skip
## needs a full second (a tap never skips), touch skips too, every played or skipped cinematic is
## saved as seen, then the next screen opens; the campaign map plays the intro once and replays.
extends GdUnitTestSuite

const MAP: String = "res://src/ui/campaign/campaign_map.tscn"

var _navigated: Array[String] = []


func before_test() -> void:
	TranslationServer.set_locale("en")
	InputActions.install()
	_navigated = []


func after_test() -> void:
	SceneRouter.current_params = {}


func _screen(ids: Array, session: CampaignService = null) -> CinematicScreen:
	var params: Dictionary = {CinematicScreen.QUEUE_KEY: ids, CinematicScreen.NEXT_KEY: MAP}
	if session != null:
		params[CampaignService.PARAM] = session
	SceneRouter.current_params = params
	var screen: CinematicScreen = (load(CinematicScreen.PATH) as PackedScene).instantiate()
	screen.navigate = false
	screen.navigation_requested.connect(func(path: String) -> void: _navigated.append(path))
	add_child(screen)
	auto_free(screen)
	return screen


func test_hold_skips_after_one_second_and_a_tap_does_not() -> void:
	var session: CampaignService = CampaignService.new()
	var screen: CinematicScreen = _screen(["act_end_1", "act_end_2"], session)
	assert_str(String(screen.player.def.id)).is_equal("act_end_1")
	screen.update_skip(0.6, true)
	screen.update_skip(0.1, false)
	screen.update_skip(0.6, true)
	assert_bool(screen.player.done).is_false()
	assert_float(screen.skip_hint.modulate.a).is_greater(0.0)
	screen.update_skip(0.5, true)
	await await_idle_frame()
	assert_array(screen.played).contains_exactly([&"act_end_1"])
	assert_str(String(screen.player.def.id)).is_equal("act_end_2")
	assert_array(session.snapshot().cinematics).contains_exactly(["act_end_1"])
	screen.update_skip(0.1, false)
	screen.update_skip(1.1, true)
	await await_idle_frame()
	assert_array(screen.played).contains_exactly([&"act_end_1", &"act_end_2"])
	assert_array(_navigated).contains_exactly([MAP])
	assert_array(session.snapshot().cinematics).contains_exactly(["act_end_1", "act_end_2"])


func test_touch_and_keyboard_hold_count_as_skip_input() -> void:
	var screen: CinematicScreen = _screen(["act_end_3"])
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.pressed = true
	screen._gui_input(touch)
	assert_bool(screen._held()).is_true()
	touch.pressed = false
	screen._gui_input(touch)
	assert_bool(screen._held()).is_false()
	Input.action_press(&"ui_cancel")
	assert_bool(screen._held()).is_true()
	Input.action_release(&"ui_cancel")
	Input.action_press(InputActions.PAUSE)
	assert_bool(screen._held()).is_true()
	Input.action_release(InputActions.PAUSE)


func test_subtitles_show_the_translated_line_and_speaker() -> void:
	var screen: CinematicScreen = _screen(["intro"])
	screen.show_line(&"CIN_INTRO_L3", &"RADIO_SPEAKER_COMMAND", CinematicLineDef.Style.SUBTITLE)
	assert_str(screen.subtitle.text).is_equal(tr("CIN_INTRO_L3"))
	assert_str(screen.speaker.text).is_equal("Command")
	screen.show_line(&"CIN_INTRO_TITLE", &"", CinematicLineDef.Style.TITLE)
	assert_str(screen.title_card.text).is_equal("Skies of Clans")
	screen.show_line(&"", &"", CinematicLineDef.Style.SUBTITLE)
	assert_str(screen.subtitle.text).is_empty()
	assert_str(screen.title_card.text).is_empty()


func test_unknown_cinematic_is_skipped_and_the_screen_moves_on() -> void:
	var screen: CinematicScreen = _screen(["no_such_cinematic"])
	await await_idle_frame()
	assert_object(screen.player).is_null()
	assert_array(_navigated).contains_exactly([MAP])


func _map(session: CampaignService, play: bool) -> CampaignMap:
	SceneRouter.current_params = {CampaignService.PARAM: session}
	var map: CampaignMap = (load(MAP) as PackedScene).instantiate()
	map.navigate = false
	map.play_cinematics = play
	map.navigation_requested.connect(func(path: String) -> void: _navigated.append(path))
	add_child(map)
	auto_free(map)
	return map


func test_new_campaign_map_opens_the_intro_once_and_offers_replays() -> void:
	var session: CampaignService = CampaignService.new()
	var map: CampaignMap = _map(session, true)
	await await_idle_frame()
	assert_array(_navigated).contains_exactly([CampaignMap.CINEMATIC])
	assert_bool(map.cinematics_button.visible).is_false()
	assert_int(session.mark_cinematic_seen(&"intro")).is_equal(OK)
	assert_int(session.mark_cinematic_seen(&"act_1")).is_equal(OK)
	_navigated.clear()
	var again: CampaignMap = _map(session, true)
	await await_idle_frame()
	assert_array(_navigated).is_empty()
	assert_bool(again.cinematics_button.visible).is_true()
	again.show_gallery()
	assert_int(again.gallery.buttons.size()).is_equal(2)
	assert_str(again.gallery.buttons[0].text).is_equal("Skies of Clans")
	again.gallery.buttons[1].pressed.emit()
	assert_array(_navigated).contains_exactly([CampaignMap.CINEMATIC])


func test_headless_default_keeps_the_map_flow_without_cinematics() -> void:
	var map: CampaignMap = _map(CampaignService.new(), false)
	await await_idle_frame()
	assert_array(_navigated).is_empty()
	assert_bool(map.play_cinematics).is_false()
