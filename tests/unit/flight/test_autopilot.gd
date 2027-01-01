# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The autopilot of the segment physics (M8-89, docs/17-flight-physics.md §4) for every aircraft of the game.
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0

var _fm: FlightModel
var _intent: ControlIntent
var _worst_stall: float = 0.0


func before() -> void:
	SlimBuild.forces_new_flight = true


func after() -> void:
	SlimBuild.forces_new_flight = false


func _ids() -> Array[String]:
	var out: Array[String] = []
	for file: String in ResourceLoader.list_directory("res://content/aircraft"):
		if file.ends_with(".tres") and (load("res://content/aircraft/" + file) as AircraftDef).airframe != null:
			out.append(file.get_basename())
	return out


func _use(id: String, height: float = 250.0) -> void:
	var def: AircraftDef = load("res://content/aircraft/%s.tres" % id)
	_fm = FlightModel.new(def, load("res://content/flight/altitude_bands.tres") as AltitudeBandsDef)
	_fm.set_piloted(true)
	_fm.guard = false
	_fm.reset(Vector2.ZERO, 90.0, AltitudeBand.Band.HIGH)
	_fm.position.y = height
	_worst_stall = 0.0
	_intent = ControlIntent.new()
	_intent.assist = false
	_intent.by_hand = true


func _plane() -> SegmentDynamics:
	return _fm.airframe as SegmentDynamics


func _fly(seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		_fm.step(_intent, DT)
		_worst_stall = maxf(_worst_stall, maxf(_plane().stall_left, _plane().stall_right))


func _engage() -> void:
	_intent = ControlIntent.new()
	_intent.assist = false
	_intent.by_hand = true
	_intent.autopilot = true
	_fly(DT)


func _course_error() -> float:
	return absf(wrapf(_plane().autopilot.course - _fm.heading, -180.0, 180.0))


func _assert_holds(id: String, what: String) -> void:
	var text: String = (
		"%s %s: course %.1f, height %.1f of %.1f, speed %.1f of %.1f, bank %.1f"
		% [
			id,
			what,
			_course_error(),
			_fm.position.y,
			_fm.anchor_height,
			_fm.felt_speed,
			_plane().autopilot.speed,
			_fm.bank,
		]
	)
	assert_float(_course_error()).override_failure_message(text).is_less(1.0)
	assert_float(absf(_fm.position.y - _fm.anchor_height)).override_failure_message(text).is_less(3.0)
	assert_float(absf(_fm.felt_speed - _plane().autopilot.speed)).override_failure_message(text).is_less(1.5)
	assert_float(absf(_fm.bank)).override_failure_message(text).is_less(2.0)


func test_every_aircraft_holds_course_height_and_speed() -> void:
	assert_int(_ids().size()).is_equal(30)
	for id: String in _ids():
		_use(id)
		_engage()
		assert_float(_fm.anchor_height).is_equal_approx(250.0, 1.0)
		for part: int in 6:
			_fly(10.0)
			_assert_holds(id, "level")
		assert_float(_worst_stall).override_failure_message("%s stalls" % id).is_less(0.05)


func test_every_aircraft_levels_out_of_a_banked_climb() -> void:
	for id: String in _ids():
		_use(id)
		_intent.steer = Vector2(1.0, 1.0)
		while absf(_fm.bank) < 45.0:
			_fly(DT)
		_intent.steer = Vector2(0.0, 1.0)
		_intent.pitch = 0.4
		_fly(1.0)
		_engage()
		_fly(30.0)
		_assert_holds(id, "out of a banked climb")


func test_every_aircraft_levels_out_of_a_dive() -> void:
	for id: String in _ids():
		_use(id, 500.0)
		_intent.pitch = -0.6
		_fly(1.5)
		_engage()
		var held: float = _fm.anchor_height
		var lowest: float = INF
		for i: int in 900:
			_fly(DT)
			lowest = minf(lowest, _fm.position.y)
		assert_float(lowest).override_failure_message("%s falls %.0f m" % [id, held - lowest]).is_greater(held - 90.0)
		_fly(40.0)
		_assert_holds(id, "out of a dive")


func test_the_physics_is_the_same_as_for_the_pilot() -> void:
	# Its controls stay within the travel and the rate that the pilot has.
	for id: String in ["blue_biplane_t1", "blue_fighter_t1", "blue_condor_t1", "red_fighter_t3"]:
		_use(id)
		_intent.steer.x = 1.0
		_fly(0.6)
		_engage()
		var before: Vector3 = _plane()._controls
		for i: int in 600:
			_fly(DT)
			var now: Vector3 = _plane()._controls
			var most: Vector3 = _plane()._control_rate * DT * 1.001
			assert_bool(_within(now - before, most)).is_true()
			assert_float(_plane().plant.power).is_between(0.0, 1.0)
			before = now


static func _within(change: Vector3, most: Vector3) -> bool:
	return absf(change.x) <= most.x and absf(change.y) <= most.y and absf(change.z) <= most.z


func test_with_the_engine_off_it_glides_without_a_stall() -> void:
	for id: String in _ids():
		_use(id, 900.0)
		_intent.engine_switch = true
		_fly(DT)
		_intent.engine_switch = false
		_engage()
		_fly(5.0)
		for i: int in 1200:
			_fly(DT)
			(
				assert_bool(_fm.speed > _fm.def.min_speed)
				. override_failure_message("%s flies %.1f of %.1f" % [id, _fm.speed, _fm.def.min_speed])
				. is_true()
			)
		assert_float(_fm.position.y).override_failure_message("%s stays up" % id).is_less(870.0)
		assert_float(_worst_stall).override_failure_message("%s stalls" % id).is_less(0.05)
		assert_bool(_plane().plant.is_running()).is_false()


func test_the_engine_keeps_its_power_when_the_pilot_takes_over() -> void:
	_use("blue_fighter_t1")
	_fm.speed = _fm.def.max_speed * 0.9
	_engage()
	_fly(20.0)
	var power: float = _plane().plant.power
	assert_float(power).is_greater(_plane().cruise_power() + 0.05)
	var lever: float = _plane().autopilot_lever()
	_intent = ControlIntent.new()
	_intent.assist = false
	_intent.by_hand = true
	_intent.steer.y = lever
	_fly(1.0)
	assert_bool(_plane().autopilot.is_on).is_false()
	assert_bool(is_nan(_plane().autopilot_lever())).is_true()
	assert_float(_plane().plant.power).is_equal_approx(power, 0.02)


func test_lever_and_power_are_inverse() -> void:
	_use("blue_bomber_t2")
	for step: int in 21:
		var share: float = step / 20.0
		assert_float(_plane().lever_power(_plane().lever_of(share))).is_equal_approx(share, 1e-5)


func test_it_climbs_over_a_hill_in_its_way() -> void:
	for id: String in ["blue_biplane_t1", "blue_fighter_t1", "blue_bomber_t1"]:
		_use(id, 60.0)
		_fm.ground = _hill(0.0)
		_fm.terrain = _hill(25.0)
		_engage()
		var top: float = 0.0
		for i: int in 3600:
			_fly(DT)
			top = maxf(top, _fm.position.y)
			assert_float(_fm.impact).override_failure_message("%s touches the hill" % id).is_equal(0.0)
		assert_float(top).is_greater(100.0)


## A ridge of 100 m across the way, 1 km ahead and 800 m wide.
static func _hill(clearance: float) -> TerrainFloorDef:
	var hill: TerrainFloorDef = TerrainFloorDef.new()
	hill.origin = Vector2(-2000.0, -2000.0)
	hill.cell_size = 100.0
	hill.columns = 81
	var heights: PackedFloat32Array = PackedFloat32Array()
	for row: int in 41:
		for column: int in hill.columns:
			var x: float = -2000.0 + column * 100.0
			heights.append(clearance + 100.0 * smoothstep(700.0, 0.0, absf(x - 1700.0)))
	hill.heights = heights
	return hill


func test_it_turns_back_at_the_edge_and_flies_on_inwards() -> void:
	for id: String in ["blue_fighter_t1", "red_scout_t3", "blue_condor_t1"]:
		_use(id)
		_fm.bounds = load("res://content/missions/test_flight/bounds.tres")
		var area: Rect2 = _fm.bounds.rect()
		_fm.reset(Vector2(area.get_center().x, area.position.y + 1500.0), 0.0, AltitudeBand.Band.HIGH)
		_engage()
		var nearest: float = INF
		for i: int in 5400:
			_fly(DT)
			nearest = minf(nearest, _fm.bounds.edge_distance(Vector2(_fm.position.x, _fm.position.z)))
		assert_float(nearest).override_failure_message("%s gets to %.0f m" % [id, nearest]).is_greater(20.0)
		assert_float(_worst_stall).is_less(0.05)


func test_a_restored_flight_goes_on_in_the_same_way() -> void:
	_use("blue_fighter_t2")
	_intent.steer.x = 0.7
	_fly(0.8)
	_engage()
	_fly(1.0)
	var state: AircraftNetState = AircraftNetState.new()
	state.motion = FlightMotion.of(_fm)
	var buffer: StreamPeerBuffer = StreamPeerBuffer.new()
	state.write(buffer)
	assert_int(buffer.get_size()).is_equal(AircraftNetState.size())
	buffer.seek(0)
	var received: AircraftNetState = AircraftNetState.new()
	assert_bool(received.read(buffer)).is_true()
	assert_bool(received.motion.has_autopilot).is_true()
	assert_float(received.motion.held_course).is_equal(state.motion.held_course)
	assert_float(received.motion.held_speed).is_equal(state.motion.held_speed)
	var other: FlightModel = FlightModel.new(_fm.def, _fm.bands)
	other.set_piloted(true)
	other.guard = false
	other.set_motion(received.motion)
	for i: int in 300:
		other.step(_intent, DT)
	_fly(300 * DT)
	assert_float(other.position.distance_to(_fm.position)).is_less(0.5)
	assert_float(other.heading).is_equal_approx(_fm.heading, 0.1)


func test_a_new_life_begins_without_it() -> void:
	_use("blue_fighter_t1")
	_engage()
	assert_bool(_plane().autopilot.is_on).is_true()
	_fm.reset(Vector2.ZERO, 0.0)
	assert_bool(_plane().autopilot.is_on).is_false()
	assert_bool(FlightMotion.of(_fm).has_autopilot).is_false()
