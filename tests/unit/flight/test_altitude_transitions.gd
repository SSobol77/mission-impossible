# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0

var _def: AircraftDef
var _bands: AltitudeBandsDef
var _fm: FlightModel
var _changes: Array[Vector2i] = []
var _rejections: Array[int] = []


func before_test() -> void:
	_def = (load("res://content/aircraft/blue_fighter_t1.tres") as AircraftDef).duplicate()
	_def.band_change_time = 1.0
	_bands = load("res://content/flight/altitude_bands.tres")
	_fm = FlightModel.new(_def, _bands)
	_changes.clear()
	_rejections.clear()
	_fm.band_changed.connect(func(o: AltitudeBand.Band, n: AltitudeBand.Band) -> void: _changes.append(Vector2i(o, n)))
	_fm.band_request_rejected.connect(func(d: int) -> void: _rejections.append(d))


func _alt(request: int) -> ControlIntent:
	var c: ControlIntent = ControlIntent.new()
	c.altitude_request = request
	return c


func _idle(ticks: int) -> void:
	for i: int in ticks:
		_fm.step(ControlIntent.neutral(), DT)


func test_transition_up_takes_band_change_time_and_signals_at_end() -> void:
	_fm.step(_alt(1), DT)
	assert_bool(_fm.is_transitioning()).is_true()
	assert_int(_fm.target_band).is_equal(AltitudeBand.Band.HIGH)
	_idle(57)
	assert_array(_changes).is_empty()
	_idle(3)
	assert_array(_changes).is_equal([Vector2i(AltitudeBand.Band.MID, AltitudeBand.Band.HIGH)])
	assert_int(_fm.band).is_equal(AltitudeBand.Band.HIGH)
	assert_float(_fm.band_transition).is_equal(0.0)
	assert_float(_fm.position.y).is_equal_approx(300.0, 1e-4)
	assert_float(_fm.pitch).is_equal(0.0)


func test_height_is_eased_and_monotonic_with_nose_up_pitch() -> void:
	_fm.step(_alt(1), DT)
	var last: float = _fm.position.y
	var max_pitch: float = 0.0
	for i: int in 58:
		_fm.step(ControlIntent.neutral(), DT)
		assert_float(_fm.position.y).is_greater_equal(last)
		last = _fm.position.y
		max_pitch = maxf(max_pitch, _fm.pitch)
	assert_float(max_pitch).is_greater(5.0)
	assert_float(max_pitch).is_less(90.0)


func test_request_during_transition_is_rejected() -> void:
	_fm.step(_alt(-1), DT)
	_idle(10)
	_fm.step(_alt(-1), DT)
	_fm.step(_alt(1), DT)
	assert_array(_rejections).is_equal([-1, 1])
	assert_int(_fm.target_band).is_equal(AltitudeBand.Band.LOW)
	_idle(60)
	assert_int(_fm.band).is_equal(AltitudeBand.Band.LOW)
	assert_int(_changes.size()).is_equal(1)


func test_effective_band_switches_at_half_transition() -> void:
	_fm.step(_alt(-1), DT)  # progress 1/60
	_idle(28)  # progress 29/60 < 0.5
	assert_int(_fm.effective_band()).is_equal(AltitudeBand.Band.MID)
	_idle(1)  # progress 30/60 = 0.5
	assert_int(_fm.effective_band()).is_equal(AltitudeBand.Band.LOW)
	assert_int(_fm.band).is_equal(AltitudeBand.Band.MID)


func test_clamped_at_low_and_high() -> void:
	_fm.step(_alt(1), DT)
	_idle(61)
	assert_int(_fm.band).is_equal(AltitudeBand.Band.HIGH)
	_fm.step(_alt(1), DT)
	assert_bool(_fm.is_transitioning()).is_false()
	assert_array(_rejections).is_equal([1])
	for i: int in 2:
		_fm.step(_alt(-1), DT)
		_idle(61)
	assert_int(_fm.band).is_equal(AltitudeBand.Band.LOW)
	_fm.step(_alt(-1), DT)
	assert_bool(_fm.is_transitioning()).is_false()
	assert_array(_rejections).is_equal([1, -1])
	assert_float(_fm.position.y).is_equal_approx(30.0, 1e-4)


func test_aircraft_band_limits_are_respected() -> void:
	_def.max_band = AltitudeBand.Band.MID
	_fm.reset(Vector2.ZERO, 0.0)
	_fm.step(_alt(1), DT)
	assert_bool(_fm.is_transitioning()).is_false()
	assert_array(_rejections).is_equal([1])


func test_held_request_is_not_repeated_by_source_contract() -> void:
	# Edge-triggering is the input source's job; a source that holds +1 every tick still only
	# starts one transition at a time, and the next one only after the first completed.
	for i: int in 61:
		_fm.step(_alt(1), DT)
	assert_int(_changes.size()).is_equal(1)
	assert_array(Array(_fm.check_invariants())).is_empty()
