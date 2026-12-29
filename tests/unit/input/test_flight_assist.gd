# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Choice of the flight assistant (M8-78).
extends GdUnitTestSuite


func after_test() -> void:
	FlightAssist.lesson = FlightAssist.Lesson.NONE
	Settings.set_value(&"controls", &"flight_assist", FlightAssist.AUTO)


func test_automatic_helps_only_on_touch_screens() -> void:
	assert_bool(FlightAssist.is_on(true)).is_true()
	assert_bool(FlightAssist.is_on(false)).is_false()


func test_a_switch_is_kept_in_the_settings() -> void:
	FlightAssist.toggle(true)
	assert_bool(FlightAssist.is_on(true)).is_false()
	assert_that(Settings.get_value(&"controls", &"flight_assist")).is_equal(FlightAssist.OFF)
	FlightAssist.toggle(false)
	assert_bool(FlightAssist.is_on(false)).is_true()
	assert_that(Settings.get_value(&"controls", &"flight_assist")).is_equal(FlightAssist.ON)


func test_a_lesson_wins_without_touching_the_setting() -> void:
	FlightAssist.lesson = FlightAssist.Lesson.OFF
	assert_bool(FlightAssist.is_on(true)).is_false()
	FlightAssist.lesson = FlightAssist.Lesson.ON
	assert_bool(FlightAssist.is_on(false)).is_true()
	assert_that(Settings.get_value(&"controls", &"flight_assist")).is_equal(FlightAssist.AUTO)
