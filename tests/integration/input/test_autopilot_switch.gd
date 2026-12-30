# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The key, the plate on the screen and the hand of the pilot switch the autopilot of the slim version (M8-89,
## docs/06-controls-ux.md §1).
extends GdUnitTestSuite

var _src: DeviceInputSource
var _tick: int = 0


func before_test() -> void:
	SlimBuild.forces_new_flight = true
	Settings.set_value(&"controls", &"stick_smoothing", 0.0)
	_src = DeviceInputSource.new()
	_tick = 0


func after_test() -> void:
	SlimBuild.forces_new_flight = false
	Settings.set_value(&"controls", &"stick_smoothing", 0.6)
	for action: StringName in InputActions.all():
		Input.action_release(action)


func _poll(ticks: int = 1) -> ControlIntent:
	var intent: ControlIntent = null
	for i: int in ticks:
		intent = _src.poll(_tick)
		_tick += 1
	return intent


func _press() -> void:
	Input.action_press(InputActions.ASSIST)
	_poll(5)
	Input.action_release(InputActions.ASSIST)
	_poll()


func test_the_key_switches_it_on_and_off() -> void:
	assert_bool(_poll().autopilot).is_false()
	_press()
	var intent: ControlIntent = _poll(30)
	assert_bool(intent.autopilot).is_true()
	assert_bool(intent.assist).is_false()
	assert_bool(intent.by_hand).is_true()
	_press()
	assert_bool(_poll(30).autopilot).is_false()


func test_every_control_gives_the_aircraft_back() -> void:
	for action: StringName in [
		InputActions.STEER_LEFT,
		InputActions.STEER_RIGHT,
		InputActions.ALTITUDE_UP,
		InputActions.ALTITUDE_DOWN,
		InputActions.RUDDER_LEFT,
		InputActions.RUDDER_RIGHT,
		InputActions.THRUST_MORE,
		InputActions.THRUST_LESS,
		InputActions.THROTTLE_UP,
	]:
		_press()
		assert_bool(_poll(5).autopilot).is_true()
		Input.action_press(action)
		assert_bool(_poll(2).autopilot).override_failure_message("%s" % action).is_false()
		Input.action_release(action)
		assert_bool(_poll(60).autopilot).override_failure_message("%s comes back" % action).is_false()


func test_weapons_target_and_engine_key_do_not_disturb_it() -> void:
	_press()
	for action: StringName in [
		InputActions.FIRE_PRIMARY, InputActions.FIRE_SECONDARY, InputActions.NEXT_TARGET, InputActions.ENGINE
	]:
		Input.action_press(action)
		assert_bool(_poll(5).autopilot).override_failure_message("%s" % action).is_true()
		Input.action_release(action)
	Input.action_press(InputActions.FIRE_PRIMARY)
	assert_bool(_poll().fire_primary).is_true()


func test_a_key_still_held_when_it_is_switched_on_does_not_end_it() -> void:
	Input.action_press(InputActions.STEER_LEFT)
	_poll(20)
	_press()
	var intent: ControlIntent = _poll(20)
	assert_bool(intent.autopilot).is_true()
	assert_float(intent.steer.x).is_equal(0.0)
	Input.action_release(InputActions.STEER_LEFT)
	assert_bool(_poll(20).autopilot).is_true()
	Input.action_press(InputActions.STEER_LEFT)
	assert_bool(_poll(3).autopilot).is_false()


func test_the_lever_follows_the_autopilot_and_stays_where_it_was() -> void:
	_press()
	_src.follow_lever(0.37)
	assert_float(_poll().steer.y).is_equal_approx(0.37, 1e-5)
	_src.follow_lever(0.41)
	assert_bool(_poll().autopilot).is_true()
	Input.action_press(InputActions.STEER_RIGHT)
	_poll(2)
	_src.follow_lever(-0.8)
	var intent: ControlIntent = _poll()
	assert_bool(intent.autopilot).is_false()
	assert_float(intent.steer.y).is_equal_approx(0.41, 1e-5)


func test_the_wheel_of_the_mouse_is_the_lever() -> void:
	_press()
	_src.follow_lever(0.3)
	_poll()
	_src.lever.nudge(1)
	assert_bool(_poll().autopilot).is_false()


func test_the_mouse_takes_hold_from_the_middle_only() -> void:
	var screen: Vector2 = Vector2(1920, 1080)
	_src.mouse.point(screen * 0.5, screen)
	_src.mouse.point(Vector2(1900, 540), screen)
	assert_float(_poll().steer.x).is_equal(1.0)
	_press()
	_src.mouse.point(Vector2(1500, 300), screen)
	assert_bool(_poll(5).autopilot).is_true()
	_src.mouse.point(screen * 0.5, screen)
	assert_bool(_poll(5).autopilot).is_true()
	_src.mouse.point(Vector2(1600, 700), screen)
	assert_bool(_poll(5).autopilot).is_false()


func test_a_new_life_begins_with_the_pilot() -> void:
	_press()
	_src.reset()
	assert_bool(_poll().autopilot).is_false()


func test_the_full_version_has_none() -> void:
	SlimBuild.forces_new_flight = false
	_src = DeviceInputSource.new()
	assert_bool(_src.has_autopilot()).is_false()
	_press()
	assert_bool(_poll(5).autopilot).is_false()
	Settings.set_value(&"controls", &"flight_assist", FlightAssist.AUTO)


func test_the_plate_of_the_assistant_is_the_switch_of_the_autopilot() -> void:
	var aircraft: Aircraft = auto_free((load("res://src/flight/aircraft.tscn") as PackedScene).instantiate())
	add_child(aircraft)
	aircraft.set_piloted()
	aircraft.input_source = _src
	aircraft.set_physics_process(false)
	var switches: PilotSwitches = auto_free(PilotSwitches.new())
	switches.aircraft = aircraft
	add_child(switches)
	switches.refresh()
	assert_str(switches.assist_switch.title_key).is_equal("HUD_AUTOPILOT")
	assert_str(switches.assist_switch.value).is_equal(tr("HUD_AUTOPILOT_OFF"))
	assert_bool(switches.assist_switch.is_lit).is_false()
	switches.assist_switch.switched.emit()
	aircraft._physics_process(1.0 / 60.0)
	switches.refresh()
	assert_bool(switches.assist_switch.is_lit).is_true()
	assert_str(switches.assist_switch.value).contains("°")
	Input.action_press(InputActions.ALTITUDE_UP)
	for i: int in 3:
		aircraft._physics_process(1.0 / 60.0)
	switches.refresh()
	assert_bool(switches.assist_switch.is_lit).is_false()
