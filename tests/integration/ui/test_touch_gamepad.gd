# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M6-09: the touch controls hide while a gamepad is the active device and come back on touch.
extends GdUnitTestSuite

var _controls: TouchControls
var _saved_kind: InputDevice.Kind


func before_test() -> void:
	_saved_kind = InputDevice.active
	InputDevice.active = InputDevice.Kind.TOUCH
	_controls = auto_free(TouchControls.new())
	add_child(_controls)
	# The headless window is 64 px high: no screen on which the controls have room.
	_controls.layout = TouchLayout.new(Vector2(1920.0, 1080.0), Rect2(), 2.6)
	_controls.state.set_layout(_controls.layout)


func after_test() -> void:
	InputDevice.active = _saved_kind


func _touch(pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e: InputEventScreenTouch = InputEventScreenTouch.new()
	e.index = 0
	e.position = pos
	e.pressed = pressed
	return e


func _pad_button() -> InputEventJoypadButton:
	var e: InputEventJoypadButton = InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_A
	e.pressed = true
	return e


func test_controls_start_hidden_when_gamepad_already_active() -> void:
	InputDevice.active = InputDevice.Kind.GAMEPAD
	var late: TouchControls = auto_free(TouchControls.new())
	add_child(late)
	assert_bool(late.visible).is_false()


func test_gamepad_hides_controls_and_releases_fingers() -> void:
	_controls._input(_touch(_controls.layout.stick_center, true))
	assert_bool(_controls.state.is_stick_active()).is_true()
	assert_bool(_controls.visible).is_true()
	_controls._input(_pad_button())
	assert_int(InputDevice.active).is_equal(InputDevice.Kind.GAMEPAD)
	assert_bool(_controls.visible).is_false()
	assert_bool(_controls.state.is_stick_active()).is_false()


func test_next_touch_shows_controls_again() -> void:
	_controls._input(_pad_button())
	assert_bool(_controls.visible).is_false()
	_controls._input(_touch(_controls.layout.stick_center, true))
	assert_bool(_controls.visible).is_true()
	assert_bool(_controls.state.is_stick_active()).is_true()


func test_button_labels_are_translated_and_fit_the_circle() -> void:
	var font: Font = ThemeDB.get_project_theme().default_font
	for locale: String in TranslationServer.get_loaded_locales():
		TranslationServer.set_locale(locale)
		var keys: Array[String] = TouchControls.LABELS.values()
		keys.append(TouchControls.LEVER_LABEL)
		for key: String in keys:
			var text: String = TranslationServer.translate(key)
			if key.begins_with("TOUCH_"):
				assert_str(text).override_failure_message("%s: %s" % [locale, key]).is_not_equal(key)
			var size: int = TouchControls.label_font_size(font, text, 60.0)
			var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, size).x
			var widest: float = 60.0 * TouchControls.WORD_WIDTH + 1.0
			assert_float(width).override_failure_message("%s: %s" % [locale, text]).is_less_equal(widest)
			assert_int(size).override_failure_message("%s: %s" % [locale, text]).is_greater_equal(16)
	TranslationServer.set_locale("en")
