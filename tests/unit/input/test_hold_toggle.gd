# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Hold-to-toggle (M7-09): with the option on, a press latches fire/special until the next press;
## altitude steps are untouched; with it off the raw hold passes through.
extends GdUnitTestSuite


func _intent(fire: bool, special: bool = false, secondary: bool = false) -> ControlIntent:
	var intent: ControlIntent = ControlIntent.new()
	intent.fire_primary = fire
	intent.special = special
	intent.fire_secondary = secondary
	intent.altitude_request = 1
	return intent


func _run(toggle: HoldToggle, fire: bool, special: bool = false, secondary: bool = false) -> ControlIntent:
	var intent: ControlIntent = _intent(fire, special, secondary)
	toggle.apply(intent)
	return intent


func test_disabled_passes_holds_through() -> void:
	var toggle: HoldToggle = HoldToggle.new()
	assert_bool(_run(toggle, true).fire_primary).is_true()
	assert_bool(_run(toggle, false).fire_primary).is_false()


func test_press_latches_until_the_next_press() -> void:
	var toggle: HoldToggle = HoldToggle.new()
	toggle.enabled = true
	assert_bool(_run(toggle, true).fire_primary).is_true()
	# Released: stays on.
	for i: int in 30:
		assert_bool(_run(toggle, false).fire_primary).is_true()
	# Holding the button down does not flicker.
	assert_bool(_run(toggle, true).fire_primary).is_false()
	assert_bool(_run(toggle, true).fire_primary).is_false()
	assert_bool(_run(toggle, false).fire_primary).is_false()


func test_actions_latch_independently_and_altitude_is_untouched() -> void:
	var toggle: HoldToggle = HoldToggle.new()
	toggle.enabled = true
	var first: ControlIntent = _run(toggle, false, true)
	assert_bool(first.special).is_true()
	assert_int(first.altitude_request).is_equal(1)
	var second: ControlIntent = _run(toggle, false, false, true)
	assert_bool(second.special).is_true()
	assert_bool(second.fire_secondary).is_true()
	assert_bool(second.fire_primary).is_false()
	assert_bool(toggle.is_latched(&"special")).is_true()


func test_disabling_releases_every_latch() -> void:
	var toggle: HoldToggle = HoldToggle.new()
	toggle.enabled = true
	_run(toggle, true)
	toggle.enabled = false
	assert_bool(_run(toggle, false).fire_primary).is_false()
	toggle.enabled = true
	assert_bool(_run(toggle, false).fire_primary).is_false()
