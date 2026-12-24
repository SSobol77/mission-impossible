# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Campaign end sequence (M7-05): the act-complete screen of the last act offers the credits, the
## credits screen shows the epilogue, turns through the credits, and ends on the main menu through Skip,
## Back or the last line.
extends GdUnitTestSuite

const MAP: String = "res://src/ui/campaign/campaign_map.tscn"
const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const PHONE: Vector2 = Vector2(2340, 1080)

var _navigated: Array[String] = []


func before_test() -> void:
	TranslationServer.set_locale("en")
	InputActions.install()
	_navigated = []


func after_test() -> void:
	SceneRouter.current_params = {}


func _credits() -> CreditsScreen:
	var screen: CreditsScreen = (load(CreditsScreen.PATH) as PackedScene).instantiate()
	screen.navigate = false
	screen.navigation_requested.connect(func(path: String) -> void: _navigated.append(path))
	add_child(screen)
	auto_free(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = PHONE
	return screen


func test_last_act_complete_opens_the_credits() -> void:
	SceneRouter.current_params = {CampaignService.PARAM: CampaignService.new()}
	var screen: CampaignMap = (load(MAP) as PackedScene).instantiate()
	screen.navigate = false
	screen.navigation_requested.connect(func(path: String) -> void: _navigated.append(path))
	add_child(screen)
	auto_free(screen)
	await await_idle_frame()
	var last: CampaignActDef = screen.campaign.acts.back()
	var unlocked: Array[StringName] = []
	screen.show_act_complete(last, unlocked)
	var panel: ActCompletePanel = screen.act_complete
	assert_object(panel.next_act).is_null()
	assert_str(panel.continue_button.text).is_equal(tr(&"CAMPAIGN_CREDITS_BUTTON"))
	panel.continue_button.pressed.emit()
	await await_idle_frame()
	assert_array(_navigated).contains_exactly([CreditsScreen.PATH])


func test_an_earlier_act_continues_on_the_map() -> void:
	SceneRouter.current_params = {CampaignService.PARAM: CampaignService.new()}
	var screen: CampaignMap = (load(MAP) as PackedScene).instantiate()
	screen.navigate = false
	screen.navigation_requested.connect(func(path: String) -> void: _navigated.append(path))
	add_child(screen)
	auto_free(screen)
	await await_idle_frame()
	var unlocked: Array[StringName] = []
	screen.show_act_complete(screen.campaign.act(1), unlocked)
	assert_str(screen.act_complete.continue_button.text).is_equal(tr(&"CAMPAIGN_CONTINUE"))
	screen.act_complete.continue_button.pressed.emit()
	await await_idle_frame()
	assert_array(_navigated).is_empty()


func test_credits_show_the_epilogue_and_every_section() -> void:
	var screen: CreditsScreen = _credits()
	await await_idle_frame()
	assert_str(screen.tr(screen.epilogue.text)).is_not_equal("CAMPAIGN_EPILOGUE")
	assert_int(screen.page).is_equal(0)
	assert_str(screen.role.text).is_equal("CREDITS_DESIGN")
	assert_str(screen.person.text).is_equal("Siergej Sobolewski")
	# Every section, with the attributions of the third-party assets, passes over the role plate.
	var texts: PackedStringArray = []
	screen._process(CreditsScreen.HOLD_S - 0.1)
	for i: int in CreditsScreen.pages().size():
		assert_int(screen.page).is_equal(i)
		texts.append(tr(screen.role.text))
		texts.append(tr(screen.person.text))
		if i < CreditsScreen.pages().size() - 1:
			screen._process(CreditsScreen.PAGE_S)
	assert_array(_navigated).is_empty()
	for section: Array in CreditsScreen.SECTIONS:
		var heading: StringName = section[0]
		assert_bool(texts.has(tr(heading))).is_true()
	assert_bool(texts.has("WWII Soviet Plane (Gonzalo Sánchez, CC BY 4.0, modified)")).is_true()
	# No untranslated key is left on screen.
	for text: String in texts:
		assert_bool(text.begins_with("CREDITS_") or text.begins_with("CAMPAIGN_")).is_false()
	assert_object(screen.get_viewport().gui_get_focus_owner()).is_same(screen.skip_button)


func test_report_is_translated_to_polish() -> void:
	for key: StringName in [&"CAMPAIGN_EPILOGUE", &"CAMPAIGN_REPORT", &"CAMPAIGN_COMPLETE"]:
		TranslationServer.set_locale("en")
		var english: String = tr(key)
		TranslationServer.set_locale("pl")
		assert_str(tr(key)).is_not_equal(english)
	TranslationServer.set_locale("en")


func test_skip_leaves_to_the_main_menu_once() -> void:
	var screen: CreditsScreen = _credits()
	await await_idle_frame()
	screen.skip_button.pressed.emit()
	screen.leave()
	assert_array(_navigated).contains_exactly([MAIN_MENU])


func test_back_leaves_to_the_main_menu() -> void:
	var screen: CreditsScreen = _credits()
	await await_idle_frame()
	var event: InputEventAction = InputEventAction.new()
	event.action = &"ui_cancel"
	event.pressed = true
	screen._unhandled_input(event)
	assert_array(_navigated).contains_exactly([MAIN_MENU])


func test_report_ends_on_the_main_menu_after_the_last_line() -> void:
	var screen: CreditsScreen = _credits()
	await await_idle_frame()
	screen._process(CreditsScreen.duration() - 0.5)
	assert_int(screen.page).is_equal(CreditsScreen.pages().size() - 1)
	assert_array(_navigated).is_empty()
	screen._process(0.6)
	assert_array(_navigated).contains_exactly([MAIN_MENU])
