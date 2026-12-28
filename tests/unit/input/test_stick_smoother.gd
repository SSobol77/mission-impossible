# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The stick of a pilot moves gradually (M8-72).
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0

var _smoother: StickSmoother


func before_test() -> void:
	_smoother = StickSmoother.new()
	_smoother.amount = 0.6


func after_test() -> void:
	Settings.set_value(&"controls", &"stick_smoothing", 0.6)
	for action: StringName in InputActions.all():
		Input.action_release(action)


## Turn after `seconds` with the stick held at `turn`; every value on the way goes to `path`.
func _hold(turn: float, seconds: float, path: Array[float] = []) -> float:
	var intent: ControlIntent = ControlIntent.new()
	for i: int in roundi(seconds / DT):
		intent = ControlIntent.new()
		intent.steer.x = turn
		_smoother.apply(intent)
		path.append(intent.steer.x)
	return intent.steer.x


func test_a_key_moves_the_stick_without_a_jump_and_never_past_its_place() -> void:
	var path: Array[float] = []
	assert_float(_hold(1.0, 1.5, path)).is_equal(1.0)
	var before: float = 0.0
	for value: float in path:
		assert_float(value).is_between(before, 1.0)
		assert_float(value - before).is_less(0.06)
		before = value
	# Soft at the beginning: the first tick hardly moves the stick.
	assert_float(path[0]).is_less(0.02)
	assert_float(path[roundi(0.6 / DT)]).is_greater(0.85)


func test_a_short_tap_is_a_small_correction() -> void:
	var peak: float = _hold(1.0, 0.1)
	var path: Array[float] = []
	assert_float(_hold(0.0, 1.0, path)).is_equal(0.0)
	var highest: float = path.max()
	assert_float(maxf(peak, highest)).is_less(0.35)


func test_the_stick_returns_faster_than_it_goes_out() -> void:
	var out: Array[float] = []
	_hold(1.0, 1.5, out)
	var back: Array[float] = []
	_hold(0.0, 1.5, back)
	var halfway_out: int = out.find_custom(func(v: float) -> bool: return v >= 0.5)
	var halfway_back: int = back.find_custom(func(v: float) -> bool: return v <= 0.5)
	assert_int(halfway_back).is_less(halfway_out)


func test_setting_zero_is_the_direct_stick() -> void:
	_smoother.amount = 0.0
	assert_float(_hold(1.0, DT)).is_equal(1.0)
	assert_float(_hold(-1.0, DT)).is_equal(-1.0)
	assert_float(_hold(0.0, DT)).is_equal(0.0)


func test_throttle_and_triggers_stay_untouched() -> void:
	var intent: ControlIntent = ControlIntent.new()
	intent.steer = Vector2(1.0, 1.0)
	intent.fire_primary = true
	_smoother.apply(intent)
	assert_float(intent.steer.y).is_equal(1.0)
	assert_bool(intent.fire_primary).is_true()


func test_loop_gesture_works_with_smooth_controls() -> void:
	Settings.set_value(&"controls", &"stick_smoothing", 1.0)
	var source: DeviceInputSource = DeviceInputSource.new()
	var loops: int = 0
	for phase: Array in [[true, 6], [false, 6], [true, 12]]:
		var is_held: bool = phase[0]
		var ticks: int = phase[1]
		if is_held:
			Input.action_press(InputActions.ALTITUDE_UP)
		else:
			Input.action_release(InputActions.ALTITUDE_UP)
		for i: int in ticks:
			loops += int(source.poll(i).loop)
	assert_int(loops).is_equal(1)
