# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The slim version flies without any helper (M8-85, docs/17-flight-physics.md §4): whatever settings, training, mouse
## or the ground say, only the pilot moves the controls.
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0
const SCREEN: Vector2 = Vector2(1920, 1080)
const AIRCRAFT: Array[String] = [
	"blue_biplane_t1", "blue_scout_t1", "blue_fighter_t1", "blue_bomber_t2", "red_fighter_t3"
]

var _src: DeviceInputSource
var _fm: FlightModel


func before_test() -> void:
	SlimBuild.forces_new_flight = true
	Settings.set_value(&"controls", &"flight_assist", FlightAssist.ON)
	Settings.set_value(&"controls", &"ground_assist", true)
	Settings.set_value(&"controls", &"stick_smoothing", 0.0)
	_src = DeviceInputSource.new()
	_use("blue_fighter_t1")


func after_test() -> void:
	SlimBuild.forces_new_flight = false
	FlightAssist.lesson = FlightAssist.Lesson.NONE
	Settings.set_value(&"controls", &"flight_assist", FlightAssist.AUTO)
	Settings.set_value(&"controls", &"ground_assist", false)
	Settings.set_value(&"controls", &"stick_smoothing", 0.6)
	for action: StringName in InputActions.all():
		Input.action_release(action)


func _use(id: String) -> void:
	var def: AircraftDef = load("res://content/aircraft/%s.tres" % id)
	_fm = FlightModel.new(def, load("res://content/flight/altitude_bands.tres") as AltitudeBandsDef)
	_fm.set_piloted(true)
	_fm.reset(Vector2.ZERO, 0.0, AltitudeBand.Band.HIGH)


func _fly(seconds: float, roll: float = 0.0, pull: float = 0.0, throttle: float = 0.0) -> void:
	var intent: ControlIntent = ControlIntent.new()
	intent.assist = false
	intent.by_hand = true
	intent.steer = Vector2(roll, throttle)
	intent.pitch = pull
	for i: int in roundi(seconds / DT):
		_fm.step(intent, DT)
		assert_bool(_fm.airframe.is_automatic).is_false()


func _assert_by_hand(intent: ControlIntent) -> void:
	assert_bool(intent.assist).is_false()
	assert_bool(intent.by_hand).is_true()


func test_no_setting_key_or_lesson_brings_a_helper_back() -> void:
	for setting: StringName in [FlightAssist.AUTO, FlightAssist.ON, FlightAssist.OFF, FlightAssist.BY_HAND]:
		Settings.set_value(&"controls", &"flight_assist", setting)
		for lesson: FlightAssist.Lesson in FlightAssist.Lesson.values():
			FlightAssist.lesson = lesson
			Input.action_press(InputActions.ASSIST)
			_assert_by_hand(_src.poll(0))
			Input.action_release(InputActions.ASSIST)
			_assert_by_hand(_src.poll(1))
			assert_bool(FlightAssist.is_on(true)).is_false()
		var stored: StringName = Settings.get_value(&"controls", &"flight_assist")
		assert_that(stored).is_equal(setting)
	assert_bool(FlightAssist.pulls_up()).is_false()


func test_the_full_version_keeps_its_helpers() -> void:
	SlimBuild.forces_new_flight = false
	assert_bool(SlimBuild.has_flight_aids()).is_true()
	assert_bool(FlightAssist.is_on(false)).is_true()
	assert_bool(FlightAssist.pulls_up()).is_true()
	assert_int(NetCodec.version()).is_equal(NetCodec.PROTOCOL_VERSION)


func test_games_with_and_without_helpers_refuse_each_other() -> void:
	var alone: int = NetCodec.version()
	SlimBuild.offers_flight_aids = true
	var helped: int = NetCodec.version()
	SlimBuild.offers_flight_aids = false
	assert_int(alone).is_not_equal(helped)
	assert_int(alone).is_between(0, 255)


func test_the_mouse_is_a_stick_with_a_spring() -> void:
	_src.mouse.reset()
	_src.poll(0)
	# The place of the pointer means nothing, only the movement does (M8-109).
	_src.mouse.point(Vector2(1900, 540), SCREEN)
	assert_float(_src.poll(1).steer.x).is_equal(0.0)
	_src.mouse.move(Vector2(-500, 0), SCREEN)
	var intent: ControlIntent = _src.poll(2)
	_assert_by_hand(intent)
	assert_float(intent.steer.x).is_equal(-1.0)
	assert_float(intent.pitch).is_equal(0.0)
	for tick: int in 60:
		intent = _src.poll(3 + tick)
	assert_float(intent.steer.x).is_equal(0.0)
	assert_bool(_src.mouse.is_active).is_false()


func test_hands_off_it_flies_straight_on() -> void:
	for id: String in AIRCRAFT:
		_use(id)
		var height: float = _fm.position.y
		_fly(30.0)
		assert_float(absf(_fm.bank)).override_failure_message("%s bank %.1f" % [id, _fm.bank]).is_less(6.0)
		var drift: float = _fm.position.y - height
		assert_float(absf(drift)).override_failure_message("%s height %.1f" % [id, drift]).is_less(40.0)


func test_ailerons_answer_at_once_and_the_roll_ends_with_the_stick() -> void:
	for id: String in AIRCRAFT:
		_use(id)
		_fly(1.0, 1.0)
		assert_float(_fm.airframe.roll_rate).override_failure_message("%s rolls" % id).is_greater(
			_fm.def.roll_rate * 0.5
		)
		_fly(1.0)
		assert_float(absf(_fm.airframe.roll_rate)).override_failure_message("%s stops" % id).is_less(12.0)


func test_a_held_key_flies_a_loop_without_a_stall() -> void:
	for id: String in AIRCRAFT:
		if id == "blue_bomber_t2":
			continue
		_use(id)
		_fm.position.y = 120.0
		_fm.speed = _fm.def.max_speed
		_fly(0.5, 0.0, 0.0, 1.0)
		for i: int in 1500:
			_fly(DT, 0.0, ControlIntent.PULL_BY_HAND, 1.0)
			assert_bool(_fm.airframe.is_stalled(_fm)).is_false()
			if _fm.airframe.loops_flown > 0:
				break
		assert_int(_fm.airframe.loops_flown).override_failure_message("%s loops" % id).is_equal(1)


func test_no_lid_pushes_the_nose_down_in_a_steep_climb() -> void:
	for id: String in AIRCRAFT:
		_use(id)
		_fly(3.0, 0.0, 0.0, 1.0)
		_fly(0.9, 0.0, 0.6, 1.0)
		var last: float = _fm.pitch
		for i: int in 840:
			_fly(DT, 0.0, 0.0, 1.0)
			assert_float(absf(_fm.pitch - last)).override_failure_message("%s jumps" % id).is_less(4.0)
			last = _fm.pitch
		assert_float(_fm.position.y).is_less(_fm.highest_point - 100.0)


func test_a_dive_is_not_pulled_out() -> void:
	_fm.guard = true
	_fly(1.5, 0.0, -1.0)
	var steep: float = _fm.pitch
	assert_float(steep).is_less(-20.0)
	_fly(0.3, 0.0, -1.0)
	assert_float(_fm.pitch).is_less(steep)


func test_the_edge_of_the_area_warns_but_does_not_steer() -> void:
	_fm.bounds = load("res://content/missions/test_flight/bounds.tres")
	var area: Rect2 = _fm.bounds.rect()
	_fm.reset(Vector2(area.get_center().x, area.position.y + 260.0), 0.0, AltitudeBand.Band.HIGH)
	var heading: float = _fm.heading
	var warned: bool = false
	for i: int in 600:
		_fly(DT)
		warned = warned or _fm.in_warning_zone
	assert_bool(warned).is_true()
	assert_float(absf(rad_to_deg(angle_difference(deg_to_rad(heading), deg_to_rad(_fm.heading))))).is_less(8.0)


func test_settings_hide_what_has_no_effect() -> void:
	var panel: SettingsPanel = auto_free(SettingsPanel.new())
	add_child(panel)
	for key: StringName in SettingsPanel.FLIGHT_AIDS:
		var line: Control = panel.control_for(&"controls", key)
		while line != null and line.visible:
			line = line.get_parent() as Control
		assert_object(line).override_failure_message("%s is shown" % key).is_not_equal(panel)
		assert_bool(line != null and panel.is_ancestor_of(line)).is_true()


func test_the_engine_key_switches_once_for_every_press() -> void:
	var switched: int = 0
	for press: int in 3:
		Input.action_press(InputActions.ENGINE)
		for i: int in 20:
			switched += int(_src.poll(i).engine_switch)
		Input.action_release(InputActions.ENGINE)
		switched += int(_src.poll(20).engine_switch)
	assert_int(switched).is_equal(3)
	Input.action_press(InputActions.ENGINE)
	SlimBuild.forces_new_flight = false
	assert_bool(DeviceInputSource.new().poll(0).engine_switch).is_false()


func test_a_full_pull_leaves_the_last_part_of_the_way_to_the_pedals() -> void:
	assert_float(ControlIntent.pull_by_hand(1.0, 0.0)).is_equal(ControlIntent.PULL_BY_HAND)
	assert_float(ControlIntent.pull_by_hand(1.0, -1.0)).is_equal(1.0)
	assert_float(ControlIntent.pull_by_hand(-1.0, 0.0)).is_equal(-1.0)
