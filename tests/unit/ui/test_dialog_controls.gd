# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Controls and contents of the pause, results, cinematics and settings windows (M8-17).
extends GdUnitTestSuite

var _locale: String


func before_test() -> void:
	_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("en")


func after_test() -> void:
	TranslationServer.set_locale(_locale)


func _shown(control: Control, extent: Vector2) -> void:
	auto_free(control)
	add_child(control)
	control.size = extent


func _result(stars: int, error: Error = OK) -> MissionResult:
	var result: MissionResult = MissionResult.new()
	result.stars = stars
	result.kills = 12
	result.time_s = 384.0
	result.credits = 450
	result.campaign_error = error
	return result


func _texts(root: Node) -> String:
	var out: PackedStringArray = []
	for label: Label in root.find_children("*", "Label", true, false):
		out.append(tr(label.text))
	return "\n".join(out)


func test_dialog_button_holds_its_pictograms_and_reports_the_press() -> void:
	var presses: Array[int] = [0]
	var count: Callable = func() -> void: presses[0] += 1
	var button: DialogButton = DialogButton.make(
		"PAUSE_RESUME", count, UiSounds.TAP, UiDialogTheme.GOLD_ROW, "play", "forward"
	)
	_shown(button, Vector2(600, 80))
	assert_object(button.left_icon).is_not_null()
	assert_object(button.right_icon).is_not_null()
	assert_float(button.custom_minimum_size.y).is_greater_equal(UiKit.TOUCH_TARGET)
	button.pressed.emit()
	assert_int(presses[0]).is_equal(1)


func test_switch_stands_at_the_right_end_of_its_row() -> void:
	var row: SwitchButton = SwitchButton.make("SET_AIM_ASSIST", UiDialogTheme.SWITCH)
	_shown(row, Vector2(600, 80))
	assert_float(row.switch_center().x).is_between(500.0, 600.0 - SwitchButton.SWITCH.x * 0.5)
	assert_float(row.switch_center().y).is_equal_approx(row.size.y * 0.5, 0.01)


func test_slider_knob_follows_the_value_inside_the_groove() -> void:
	var slider: TickSlider = TickSlider.new()
	slider.max_value = 1.0
	slider.step = 0.05
	_shown(slider, Vector2(300, 80))
	var last: float = -1.0
	for value: float in [0.0, 0.5, 1.0]:
		slider.value = value
		var x: float = slider.knob_center().x
		assert_float(x).is_greater(last)
		assert_float(x).is_between(0.0, slider.size.x)
		last = x


func test_choice_row_keeps_its_caption_left_of_the_value() -> void:
	var row: ChoiceRow = ChoiceRow.new("SET_LANGUAGE", false)
	row.add_item("English")
	_shown(row, Vector2(700, 80))
	var caption: Label = row.get_node(^"Caption") as Label
	assert_float(caption.position.x).is_equal(ChoiceRow.TEXT_X)
	assert_float(caption.get_rect().end.x).is_less(row.get_theme_stylebox(&"normal").content_margin_left)


func test_results_show_stars_numbers_and_credits() -> void:
	var board: ResultsBoard = ResultsBoard.new(_result(2), false)
	_shown(board, Vector2(700, 500))
	assert_int((board.get_child(0) as ResultsBoard.StarPlate).stars).is_equal(2)
	assert_str(_texts(board)).contains("Kills:").contains("12").contains("06:24").contains("450")


func test_results_say_when_the_progress_was_not_saved() -> void:
	var board: ResultsBoard = ResultsBoard.new(_result(0, ERR_FILE_CANT_WRITE), true)
	_shown(board, Vector2(700, 500))
	assert_str(_texts(board)).contains(tr("RESULT_NOT_SAVED").get_slice("%", 0).strip_edges())
	assert_str(_texts(board)).not_contains("450")


func test_caption_is_the_text_before_the_number() -> void:
	for locale: String in ["en", "pl", "ru", "zh-Hans"]:
		TranslationServer.set_locale(locale)
		for key: String in ["RESULT_KILLS", "RESULT_TIME"]:
			var caption: String = ResultsBoard.caption_of(key)
			assert_str(caption).override_failure_message(locale + key).is_not_empty()
			assert_str(caption).not_contains("%").not_contains(":").not_contains("：")


func test_chosen_film_is_golden_and_shows_its_play_caption() -> void:
	var ids: Array[StringName] = [&"intro", &"act_1"]
	var gallery: CinematicGallery = CinematicGallery.new(ids)
	_shown(gallery, Vector2(1920, 1080))
	await await_idle_frame()
	assert_int(gallery.buttons.size()).is_equal(2)
	assert_that(gallery.buttons[0].theme_type_variation).is_equal(UiDialogTheme.FILM_ON)
	assert_that(gallery.buttons[1].theme_type_variation).is_equal(UiDialogTheme.FILM)
	gallery.buttons[1].grab_focus()
	assert_that(gallery.buttons[0].theme_type_variation).is_equal(UiDialogTheme.FILM)
	assert_that(gallery.buttons[1].theme_type_variation).is_equal(UiDialogTheme.FILM_ON)
	var chosen: Array[StringName] = []
	gallery.chosen.connect(chosen.append)
	gallery.buttons[1].pressed.emit()
	assert_array(chosen).is_equal([&"act_1"])
