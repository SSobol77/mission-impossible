# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Scene test: the main menu loads and shows the project version.
extends GdUnitTestSuite

const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"


func test_main_menu_shows_version() -> void:
	var runner: GdUnitSceneRunner = scene_runner(MAIN_MENU)
	await runner.simulate_frames(2)
	var label: Label = runner.find_child("VersionLabel") as Label
	assert_object(label).is_not_null()
	var version: String = str(ProjectSettings.get_setting("application/config/version"))
	assert_str(label.text).contains(version)


func test_game_logo_and_info_navigation() -> void:
	var runner: GdUnitSceneRunner = scene_runner(MAIN_MENU)
	await runner.simulate_frames(2)
	var logo: TextureRect = runner.find_child("Logo") as TextureRect
	assert_str(logo.texture.resource_path).is_equal("res://assets/ui/screens/ui_neu_menu_logo.png")
	assert_vector(logo.texture.get_size()).is_equal(Vector2(1020, 1020))
	# Undistorted, where the design has it (M8-13).
	assert_float(logo.size.x).is_equal_approx(logo.size.y, 0.001)
	var screen: Vector2 = logo.get_viewport_rect().size
	assert_vector(logo.get_global_rect().get_center()).is_equal_approx(screen * MainMenu.LOGO_CENTER, Vector2.ONE)
	var menu: MainMenu = runner.scene() as MainMenu
	var credits: Button = runner.find_child("CreditsButton") as Button
	var help: Button = runner.find_child("HelpButton") as Button
	credits.pressed.emit()
	assert_bool(menu.credits_page.is_visible_in_tree()).is_true()
	var authors: String = "\n".join(menu.credits_page.texts())
	assert_str(authors).contains("© 2027 Glaeron LLC").contains("Siergej Sobolewski")
	# CC BY asks for the name of the model's author.
	assert_str(authors).contains("Gonzalo Sánchez").contains("CC BY 4.0")
	assert_bool(credits.is_visible_in_tree()).is_false()
	menu.credits_page.back_button.pressed.emit()
	assert_bool(menu.credits_page.visible).is_false()
	assert_bool(credits.has_focus()).is_true()
	help.pressed.emit()
	await runner.simulate_frames(2)
	var manual: String = "\n".join(menu.help_page.texts())
	assert_str(manual).contains("+/− engine thrust").contains("C photo")
	assert_str(manual).contains("Down/Up arrow").contains("E flight assistant on/off")
	var page: Rect2 = menu.help_page.get_global_rect()
	assert_bool(menu.get_viewport_rect().encloses(page)).is_true()
	assert_bool(logo.get_global_rect().intersects(page)).is_false()
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_bool(menu.help_page.visible).is_false()
	assert_bool(help.has_focus()).is_true()


func test_polish_help_and_credits_return_to_main_actions() -> void:
	var locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("pl")
	var runner: GdUnitSceneRunner = scene_runner(MAIN_MENU)
	await runner.simulate_frames(2)
	var menu: MainMenu = runner.scene() as MainMenu
	var help: Button = runner.find_child("HelpButton") as Button
	var credits: Button = runner.find_child("CreditsButton") as Button
	help.pressed.emit()
	await runner.simulate_frames(2)
	var text: String = "\n".join(menu.help_page.texts())
	var back: Button = menu.help_page.back_button
	var fits: bool = back.get_viewport_rect().encloses(back.get_global_rect())
	back.pressed.emit()
	credits.pressed.emit()
	var authors: String = "\n".join(menu.credits_page.texts())
	menu.credits_page.back_button.pressed.emit()
	TranslationServer.set_locale(locale)
	assert_str(text).contains("Lokator").contains("Klawiatura").contains("Mysz")
	assert_str(authors).contains("Autor").contains("Siergej Sobolewski")
	assert_bool(fits).is_true()
	assert_bool(help.is_visible_in_tree()).is_true()


func test_background_covers_the_screen_behind_the_menu() -> void:
	var runner: GdUnitSceneRunner = scene_runner(MAIN_MENU)
	await runner.simulate_frames(2)
	var skin: TextureRect = runner.find_child("Skin") as TextureRect
	assert_str(skin.texture.resource_path).is_equal("res://assets/ui/screens/ui_neu_menu_skin.png")
	assert_int(skin.stretch_mode).is_equal(TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	assert_bool(skin.get_global_rect().encloses(skin.get_viewport_rect())).is_true()
	assert_int(skin.get_index()).is_less((runner.find_child("Logo") as TextureRect).get_index())
	# The picture never takes touches or clicks meant for the menu.
	assert_int(skin.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_multiplayer_button_opens_the_multiplayer_screen() -> void:
	var runner: GdUnitSceneRunner = scene_runner(MAIN_MENU)
	await runner.simulate_frames(2)
	var menu: MainMenu = runner.scene() as MainMenu
	menu.navigate = false
	var paths: Array[String] = []
	menu.navigation_requested.connect(paths.append)
	(runner.find_child("MultiplayerButton") as Button).pressed.emit()
	assert_array(paths).is_equal([MultiplayerScreen.PATH])


func test_exit_button_is_last_and_asks_to_leave() -> void:
	var runner: GdUnitSceneRunner = scene_runner(MAIN_MENU)
	await runner.simulate_frames(2)
	var menu: MainMenu = runner.scene() as MainMenu
	menu.navigate = false
	var exits: Array[int] = [0]
	menu.exit_requested.connect(func() -> void: exits[0] += 1)
	var exit_button: Button = runner.find_child("ExitButton") as Button
	assert_bool(exit_button.is_visible_in_tree()).is_true()
	assert_bool(exit_button.get_viewport_rect().encloses(exit_button.get_global_rect())).is_true()
	var credits: Button = runner.find_child("CreditsButton") as Button
	assert_float(exit_button.global_position.y).is_greater(credits.global_position.y)
	exit_button.pressed.emit()
	assert_int(exits[0]).is_equal(1)


func test_back_closes_the_language_choice_first() -> void:
	var runner: GdUnitSceneRunner = scene_runner(MAIN_MENU)
	await runner.simulate_frames(2)
	var menu: MainMenu = runner.scene() as MainMenu
	menu.navigate = false
	menu.language_picker.globe_button.pressed.emit()
	assert_bool(menu.language_picker.is_open()).is_true()
	menu.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_bool(menu.language_picker.is_open()).is_false()


func test_menu_column_follows_the_design() -> void:
	var runner: GdUnitSceneRunner = scene_runner(MAIN_MENU)
	await runner.simulate_frames(2)
	var campaign: Button = runner.find_child("CampaignButton") as Button
	var screen: Vector2 = campaign.get_viewport_rect().size
	assert_float(campaign.get_global_rect().get_center().x).is_equal_approx(screen.x * MainMenu.COLUMN_CENTER_X, 1.0)
	assert_str((runner.find_child("VersionLabel") as Label).text).starts_with("Skies of Clans v")
	var frames: Dictionary[String, String] = {
		"ContinueButton": "gold",
		"CampaignButton": "wide",
		"MultiplayerButton": "wide",
		"DogfightButton": "left",
		"TestFlightButton": "right",
		"HelpButton": "small",
		"SettingsButton": "small",
		"CreditsButton": "small",
		"GlobeButton": "globe",
		"ExitButton": "foot",
	}
	for button_name: String in frames:
		var button: Button = runner.find_child(button_name) as Button
		var frame: FrameStyleBox = button.get_theme_stylebox(&"normal") as FrameStyleBox
		assert_object(frame).override_failure_message(button_name).is_not_null()
		assert_str(frame.texture.resource_path).is_equal(UiTheme.MENU_FRAME_PATH % frames[button_name])
		assert_float(button.custom_minimum_size.y).is_greater_equal(UiKit.TOUCH_TARGET)


func test_wide_pages_never_cover_the_logo() -> void:
	var runner: GdUnitSceneRunner = scene_runner(MAIN_MENU)
	await runner.simulate_frames(2)
	var menu: MainMenu = runner.scene() as MainMenu
	var logo: TextureRect = runner.find_child("Logo") as TextureRect
	var scroll: ScrollContainer = runner.find_child("PagesScroll") as ScrollContainer
	# 16:9 desktop, 20:9 phones of 411 and 360 dp, 4:3 tablet.
	for screen: Vector2 in [Vector2(1920, 1080), Vector2(1457, 672), Vector2(1276, 589), Vector2(1745, 1309)]:
		menu.set_anchors_preset(Control.PRESET_TOP_LEFT)
		menu.size = screen
		menu.open_settings()
		await runner.simulate_frames(2)
		assert_float(logo.get_rect().end.x).is_less_equal(scroll.position.x + 0.5)
		assert_float(scroll.size.x).is_greater_equal(MainMenu.PAGE_WIDTH - 0.5)
		menu._back_to_menu()
		await runner.simulate_frames(2)
		var column: VBoxContainer = runner.find_child("Actions") as VBoxContainer
		# Relative to the menu, which does not start at the window's origin here.
		var column_x: float = column.global_position.x - menu.global_position.x
		assert_float(logo.get_rect().end.x).is_less_equal(column_x)
		assert_float(column_x + column.size.x).is_less_equal(screen.x)
		assert_float(column.size.y).override_failure_message(str(screen)).is_less_equal(screen.y)
