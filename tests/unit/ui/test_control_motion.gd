# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Animation of the flight controls and the tutorial hints on them (M8-19).
extends GdUnitTestSuite

const FIRE: TouchLayout.TouchButton = TouchLayout.TouchButton.FIRE
const DT: float = 1.0 / 60.0

var _none: Array[TouchLayout.TouchButton] = []
var _fire: Array[TouchLayout.TouchButton] = [FIRE]


func test_resting_controls_need_no_redraw() -> void:
	var motion: ControlMotion = ControlMotion.new()
	assert_bool(motion.advance(DT, Vector2.ZERO, false, 0.0, _none)).is_false()


func test_knob_follows_a_held_stick_and_springs_back() -> void:
	var motion: ControlMotion = ControlMotion.new()
	for i: int in 12:
		motion.advance(DT, Vector2.LEFT, true, 0.0, _none)
	assert_vector(motion.knob).is_equal_approx(Vector2.LEFT, Vector2.ONE * 0.01)
	var past_the_middle: bool = false
	for i: int in 90:
		motion.advance(DT, Vector2.ZERO, false, 0.0, _none)
		past_the_middle = past_the_middle or motion.knob.x > 0.05
		assert_float(motion.knob.length()).is_less_equal(1.0)
	assert_bool(past_the_middle).is_true()
	assert_vector(motion.knob).is_equal(Vector2.ZERO)
	assert_bool(motion.advance(DT, Vector2.ZERO, false, 0.0, _none)).is_false()


func test_spring_stays_stable_at_a_low_frame_rate() -> void:
	var motion: ControlMotion = ControlMotion.new()
	motion.knob = Vector2.UP
	for i: int in 40:
		motion.advance(0.25, Vector2.ZERO, false, 0.0, _none)
		assert_float(motion.knob.length()).is_less_equal(1.0)
	assert_vector(motion.knob).is_equal(Vector2.ZERO)


func test_lever_glides_to_its_notch() -> void:
	var motion: ControlMotion = ControlMotion.new()
	motion.advance(DT, Vector2.ZERO, false, 1.0, _none)
	assert_float(motion.lever).is_between(0.05, 0.95)
	for i: int in 60:
		motion.advance(DT, Vector2.ZERO, false, 1.0, _none)
	assert_float(motion.lever).is_equal(1.0)


func test_press_sends_one_ring_and_turns_the_fire_dashes() -> void:
	var motion: ControlMotion = ControlMotion.new()
	assert_float(motion.ripple_of(FIRE)).is_equal(1.0)
	motion.advance(DT, Vector2.ZERO, false, 0.0, _fire)
	assert_float(motion.ripple_of(FIRE)).is_equal(0.0)
	for i: int in 60:
		motion.advance(DT, Vector2.ZERO, false, 0.0, _fire)
	# Held: pressed in, the ring has faded and no second one started.
	assert_float(motion.press_of(FIRE)).is_equal(1.0)
	assert_float(motion.ripple_of(FIRE)).is_equal(1.0)
	assert_float(motion.ring_speed).is_greater(4.0)
	for i: int in 120:
		motion.advance(DT, Vector2.ZERO, false, 0.0, _none)
	assert_float(motion.press_of(FIRE)).is_equal(0.0)
	assert_float(motion.ring_speed).is_equal(0.0)


func test_hint_points_at_what_the_step_asks_for() -> void:
	var hint: ControlHint = ControlHint.new()
	assert_bool(hint.set_step(null)).is_false()
	assert_bool(hint.set_step(_step(TutorialStepDef.Check.STEER_LEFT))).is_true()
	assert_vector(hint.stick).is_equal(Vector2.LEFT)
	hint.set_step(_step(TutorialStepDef.Check.THROTTLE_DOWN))
	assert_vector(hint.stick).is_equal(Vector2.ZERO)
	assert_int(hint.lever).is_equal(-1)
	hint.set_step(_step(TutorialStepDef.Check.FIRE_PRIMARY))
	assert_int(hint.button).is_equal(FIRE)
	assert_bool(hint.is_active()).is_true()
	hint.set_step(null)
	assert_bool(hint.is_active()).is_false()


func test_band_hint_leads_from_the_present_band() -> void:
	var hint: ControlHint = ControlHint.new()
	var step: TutorialStepDef = _step(TutorialStepDef.Check.REACH_BAND)
	step.band = AltitudeBand.Band.MID
	hint.set_step(step, AltitudeBand.Band.HIGH)
	assert_vector(hint.stick).is_equal(Vector2.UP)
	hint.set_step(step, AltitudeBand.Band.LOW)
	assert_vector(hint.stick).is_equal(Vector2.DOWN)
	hint.set_step(step, AltitudeBand.Band.MID)
	assert_bool(hint.is_active()).is_false()


func test_key_caps_name_the_bound_keys() -> void:
	InputActions.install()
	var before: InputDevice.Kind = InputDevice.active
	InputDevice.active = InputDevice.Kind.KEYBOARD_MOUSE
	assert_str(ControlKeys.name_of(InputActions.THROTTLE_UP)).is_equal("W")
	assert_str(ControlKeys.name_of(InputActions.ALTITUDE_UP)).is_not_empty()
	assert_str(ControlKeys.name_of(&"no_such_action")).is_empty()
	InputDevice.active = InputDevice.Kind.GAMEPAD
	assert_str(ControlKeys.name_of(InputActions.FIRE_PRIMARY)).is_equal("RT")
	InputDevice.active = before


static func _step(check: TutorialStepDef.Check) -> TutorialStepDef:
	var step: TutorialStepDef = TutorialStepDef.new()
	step.check = check
	return step
