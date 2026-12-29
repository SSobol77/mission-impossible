# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## A piloted aircraft over real maps (M8-36): crashes, grazes, the warning in time, the automatic pull-up.
extends GdUnitTestSuite

const SANDBOX: String = "res://src/flight/flight_sandbox.tscn"
const RIDGES: String = "res://content/maps/death_valley/map.tscn"
const BUILDINGS: String = "res://content/missions/m03/map.tscn"
const DELTA: float = 1.0 / 60.0

var _sandbox: FlightSandbox
var _pilot: Pilot
var _killers: Array[Node] = []


## A person who holds the stick; `pulls_up` makes the pilot obey the warning.
class Pilot:
	extends InputSource
	var stick: float = 0.0
	var pulls_up: bool = false
	var aircraft: Aircraft
	## Tick of the first warning, -1 = none yet.
	var warned_at: int = -1

	func is_human() -> bool:
		return true

	func poll(tick: int) -> ControlIntent:
		if warned_at < 0 and aircraft.must_pull_up():
			warned_at = tick
		var intent: ControlIntent = ControlIntent.new()
		intent.pitch = 1.0 if pulls_up and warned_at >= 0 else stick
		return intent


func after_test() -> void:
	Settings.set_value(&"controls", &"ground_assist", false)


func _fly_over(map: String) -> Aircraft:
	_killers = []
	_sandbox = (load(SANDBOX) as PackedScene).instantiate()
	_sandbox.map_scene = load(map)
	_pilot = Pilot.new()
	_sandbox.set_input_source(_pilot)
	add_child(_sandbox)
	auto_free(_sandbox)
	_sandbox.process_mode = Node.PROCESS_MODE_DISABLED
	_pilot.aircraft = _sandbox.aircraft
	_sandbox.aircraft.destroyed.connect(_killers.append)
	return _sandbox.aircraft


func _run(aircraft: Aircraft, seconds: float) -> void:
	for i: int in roundi(seconds / DELTA):
		aircraft._physics_process(DELTA)


## Index of the tallest obstacle inside the mission area.
func _tallest(solid: CollisionMapDef) -> int:
	var best: int = 0
	var height: float = 0.0
	for i: int in solid.obstacle_count():
		var at: int = i * CollisionMapDef.FLOATS_PER_OBSTACLE
		var top: float = solid.shapes[int(solid.obstacles[at + 5])].top * solid.obstacles[at + 4]
		if top > height:
			height = top
			best = at
	return best


func test_a_dive_destroys_the_aircraft_after_a_warning() -> void:
	var aircraft: Aircraft = _fly_over(BUILDINGS)
	var lives: int = _sandbox.combat_session.lives_left
	_pilot.stick = -1.0
	_run(aircraft, 10.0)
	assert_bool(aircraft.is_destroyed()).is_true()
	assert_array(_killers).is_equal([null])
	assert_int(_pilot.warned_at).is_greater(0)
	# The tick counter stops with the crash.
	assert_float((aircraft.tick - _pilot.warned_at) * DELTA).is_greater(0.7)
	assert_int(lives - _sandbox.combat_session.lives_left).is_equal(1)


func test_a_pilot_who_obeys_the_warning_survives_the_steepest_dive() -> void:
	for map: String in [BUILDINGS, RIDGES]:
		for start: AltitudeBand.Band in [AltitudeBand.Band.MID, AltitudeBand.Band.HIGH]:
			var aircraft: Aircraft = _fly_over(map)
			aircraft.place(Vector2(0.0, 600.0), 0.0, start)
			_pilot.stick = -1.0
			_pilot.pulls_up = true
			_run(aircraft, 8.0)
			assert_int(_pilot.warned_at).override_failure_message(map).is_greater(0)
			assert_float(aircraft.health.ratio()).override_failure_message(map).is_equal(1.0)


func test_level_flight_into_a_building_destroys_the_aircraft() -> void:
	var aircraft: Aircraft = _fly_over(BUILDINGS)
	var solid: CollisionMapDef = CollisionMapDef.of_map(_sandbox.map)
	var at: int = _tallest(solid)
	var shape: ObstacleShapeDef = solid.shapes[int(solid.obstacles[at + 5])]
	var tower: int = 0
	for cell: int in shape.high.size():
		if shape.high[cell] > shape.high[tower]:
			tower = cell
	var place: Vector2 = Vector2(solid.obstacles[at], solid.obstacles[at + 2]) + shape.origin
	place += Vector2(tower % shape.columns + 0.5, tower / shape.columns + 0.5) * shape.cell_size
	aircraft.place(place + Vector2(0.0, 500.0), 0.0)
	aircraft.flight.position.y = solid.obstacles[at + 1] + shape.high[tower] - 3.0
	_run(aircraft, 10.0)
	assert_bool(aircraft.is_destroyed()).is_true()
	assert_float(aircraft.flight.position.z).is_between(place.y - 5.0, place.y + 60.0)
	assert_float((aircraft.tick - _pilot.warned_at) * DELTA).is_greater(1.0)


func test_a_wing_tip_in_a_tree_costs_health_only_once() -> void:
	var aircraft: Aircraft = _fly_over(BUILDINGS)
	# A thin mast exactly on the way of the right wing tip, thicker than the way flown in one tick.
	var shape: ObstacleShapeDef = ObstacleShapeDef.new()
	shape.origin = Vector2(-1.0, -1.0)
	shape.cell_size = 2.0
	shape.columns = 1
	shape.low = PackedFloat32Array([0.0])
	shape.high = PackedFloat32Array([200.0])
	shape.top = 200.0
	shape.reach = 0.8
	var map: CollisionMapDef = CollisionMapDef.new()
	map.shapes = [shape]
	var aside: float = aircraft.definition.collision_radius * CrashDetector.WING_SHARE
	map.obstacles = PackedFloat32Array([aside, 0.0, 300.0, 0.0, 1.0, 0.0])
	aircraft.set_collisions(ObstacleField.new(map))
	aircraft.place(Vector2(0.0, 500.0), 0.0)
	_run(aircraft, 6.0)
	assert_float(aircraft.health.ratio()).is_equal_approx(1.0 - CrashDetector.WING_DAMAGE, 0.01)


func test_ground_units_are_solid_until_they_are_destroyed() -> void:
	_fly_over(BUILDINGS)
	var site: GroundSite = (load("res://src/combat/structure_site.tscn") as PackedScene).instantiate()
	site.definition = load("res://content/units/red_factory.tres")
	site.position = Vector3(400.0, 0.0, 400.0)
	add_child(site)
	auto_free(site)
	var field: ObstacleField = ObstacleField.new()
	field.add_site(site)
	var inside: Vector3 = site.position + Vector3.UP * 3.0
	assert_bool(field.hits(inside, 1.0)).is_true()
	assert_bool(field.hits(inside + Vector3.RIGHT * 200.0, 1.0)).is_false()
	site.health.apply_damage(DamageInfo.new(100000.0))
	assert_bool(field.hits(inside, 1.0)).is_false()


func test_the_automatic_pull_up_keeps_the_aircraft_clear() -> void:
	Settings.set_value(&"controls", &"ground_assist", true)
	var aircraft: Aircraft = _fly_over(RIDGES)
	assert_object(aircraft.crash).is_null()
	_pilot.stick = -1.0
	_run(aircraft, 30.0)
	assert_float(aircraft.health.ratio()).is_equal(1.0)
	Settings.set_value(&"controls", &"ground_assist", false)
	_sandbox.update_collisions()
	assert_object(aircraft.crash).is_not_null()
	_run(aircraft, 10.0)
	assert_bool(aircraft.is_destroyed()).is_true()


func test_scripted_flights_keep_clear_by_themselves() -> void:
	var aircraft: Aircraft = _fly_over(RIDGES)
	_sandbox.set_input_source(NullInputSource.new())
	assert_object(aircraft.crash).is_null()
	assert_bool(aircraft.flight.guard).is_true()


func test_a_new_aircraft_type_keeps_the_map_and_the_rule() -> void:
	var aircraft: Aircraft = _fly_over(RIDGES)
	var ground: TerrainFloorDef = aircraft.flight.ground
	aircraft.swap_definition(load("res://content/aircraft/blue_bomber_t2.tres") as AircraftDef)
	assert_object(aircraft.flight.ground).is_same(ground)
	assert_bool(aircraft.flight.guard).is_false()
	assert_object(aircraft.flight.bounds).is_not_null()


## Owner report on M03: with the automatic pull-up on, the keys did nothing at the lowest height (M8-80).
func test_the_keys_fly_the_aircraft_at_the_lowest_height_with_the_automatic_pull_up() -> void:
	Settings.set_value(&"controls", &"ground_assist", true)
	var aircraft: Aircraft = _fly_over("res://content/missions/m03/map.tscn")
	var keys: DeviceInputSource = auto_free(DeviceInputSource.new())
	_sandbox.set_input_source(keys)
	aircraft.flight.reset(Vector2.ZERO, 0.0, AltitudeBand.Band.LOW)
	_run(aircraft, 2.0)
	# Down to the floor, as low as this setting lets the pilot fly.
	Input.action_press(InputActions.ALTITUDE_DOWN)
	_run(aircraft, 1.0)
	Input.action_release(InputActions.ALTITUDE_DOWN)
	_run(aircraft, 2.0)
	assert_float(aircraft.flight.position.y - aircraft.flight.floor_height()).is_less(15.0)
	var motion: FlightMotion = FlightMotion.of(aircraft.flight)
	assert_bool(aircraft.last_intent.assist).is_false()
	Input.action_press(InputActions.STEER_RIGHT)
	_run(aircraft, 1.0)
	Input.action_release(InputActions.STEER_RIGHT)
	assert_float(absf(aircraft.flight.bank)).is_greater(40.0)
	aircraft.flight.set_motion(motion)
	Input.action_press(InputActions.ALTITUDE_UP)
	_run(aircraft, 1.5)
	Input.action_release(InputActions.ALTITUDE_UP)
	assert_float(aircraft.flight.position.y).is_greater(motion.height + 10.0)
