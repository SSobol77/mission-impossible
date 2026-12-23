# SPDX-License-Identifier: GPL-2.0-only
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
	assert_vector(logo.texture.get_size()).is_equal(Vector2(1024, 1024))
	# Deliberately narrowed by one factor, and at most the planned share of the screen.
	var narrowing: float = (
		(load("res://src/ui/main_menu/main_menu.gd") as GDScript).get_script_constant_map()["LOGO_X_SCALE"]
	)
	assert_float(logo.size.x / logo.size.y).is_equal_approx(narrowing, 0.001)
	assert_float(logo.size.x).is_less_equal(logo.get_viewport_rect().size.x * 0.38 + 0.5)
	var credits: Button = runner.find_child("CreditsButton") as Button
	var help: Button = runner.find_child("HelpButton") as Button
	var info: PanelContainer = runner.find_child("Info") as PanelContainer
	var body: Label = runner.find_child("InfoBody") as Label
	var back: Button = runner.find_child("BackButton") as Button
	credits.pressed.emit()
	assert_bool(info.is_visible_in_tree()).is_true()
	assert_str(body.text).contains("© 2027 Siergej Sobolewski")
	assert_bool(credits.is_visible_in_tree()).is_false()
	back.pressed.emit()
	assert_bool(info.visible).is_false()
	assert_bool(credits.has_focus()).is_true()
	help.pressed.emit()
	await runner.simulate_frames(2)
	assert_str(body.text).contains("W/S").contains("Q/E")
	assert_bool(info.get_viewport_rect().encloses(info.get_global_rect())).is_true()
	assert_bool(logo.get_global_rect().intersects(info.get_global_rect())).is_false()
	runner.scene().notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_bool(info.visible).is_false()
	assert_bool(help.has_focus()).is_true()


func test_polish_help_and_credits_return_to_main_actions() -> void:
	var locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("pl")
	var runner: GdUnitSceneRunner = scene_runner(MAIN_MENU)
	await runner.simulate_frames(2)
	var help: Button = runner.find_child("HelpButton") as Button
	var back: Button = runner.find_child("BackButton") as Button
	var body: Label = runner.find_child("InfoBody") as Label
	var credits: Button = runner.find_child("CreditsButton") as Button
	help.pressed.emit()
	await runner.simulate_frames(2)
	var text: String = body.text
	var fits: bool = back.get_viewport_rect().encloses(back.get_global_rect())
	back.pressed.emit()
	credits.pressed.emit()
	var authors: String = body.text
	back.pressed.emit()
	TranslationServer.set_locale(locale)
	assert_str(text).contains("Lokator").contains("Dotyk")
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


func test_multiplayer_notice_opens_and_returns_to_its_button() -> void:
	var runner: GdUnitSceneRunner = scene_runner(MAIN_MENU)
	await runner.simulate_frames(2)
	var multiplayer_button: Button = runner.find_child("MultiplayerButton") as Button
	var info: PanelContainer = runner.find_child("Info") as PanelContainer
	multiplayer_button.pressed.emit()
	assert_bool(info.is_visible_in_tree()).is_true()
	assert_str((runner.find_child("InfoBody") as Label).text).is_equal(tr("MULTIPLAYER_SOON"))
	(runner.find_child("BackButton") as Button).pressed.emit()
	assert_bool(info.visible).is_false()
	assert_bool(multiplayer_button.has_focus()).is_true()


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
