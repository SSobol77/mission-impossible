# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite
## InterceptInputSource (M8-37): goes for the listed targets before nearer ones, leaves a turning fight without a
## result and breaks away from a tail gunner's fire.

const AIRCRAFT: String = "res://src/flight/aircraft.tscn"
const BLUE_FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"
const RED_FIGHTER: String = "res://content/aircraft/red_fighter_t1.tres"
const RED_BOMBER: String = "res://content/aircraft/red_bomber_t1.tres"
const PILOT: String = "res://content/ai/fighter_pilot.tres"
const DT: float = 1.0 / 60.0

var _pool: ProjectilePool
var _wanted: Array[CombatTarget] = []


func before_test() -> void:
	Rng.seed_mission(2026)
	_wanted = []
	_pool = auto_free(ProjectilePool.new())
	_pool.capacity = 256
	_pool.band_heights = load("res://content/flight/altitude_bands.tres")
	add_child(_pool)
	_pool.set_physics_process(false)


func _spawn(definition_path: String, pos: Vector2, heading: float) -> Aircraft:
	var aircraft: Aircraft = (load(AIRCRAFT) as PackedScene).instantiate()
	aircraft.definition = load(definition_path)
	add_child(aircraft)
	auto_free(aircraft)
	aircraft.set_physics_process(false)
	aircraft.place(pos, heading)
	aircraft.projectile_pool = _pool
	_pool.register_target(aircraft.combat_target)
	return aircraft


func _pilot(aircraft: Aircraft) -> InterceptInputSource:
	var pilot: InterceptInputSource = InterceptInputSource.new(
		aircraft, load(PILOT) as AiProfileDef, Rng.stream(&"intercept_test")
	)
	pilot.priority_provider = func() -> Array[CombatTarget]: return _wanted
	return pilot


func _poll(pilot: InterceptInputSource, seconds: float) -> ControlIntent:
	var intent: ControlIntent = null
	for i: int in ceili(seconds / DT):
		intent = pilot.poll(i)
	return intent


func test_a_listed_bomber_comes_before_a_nearer_fighter() -> void:
	var pilot: InterceptInputSource = _pilot(_spawn(BLUE_FIGHTER, Vector2.ZERO, 0.0))
	var fighter: Aircraft = _spawn(RED_FIGHTER, Vector2(0.0, -400.0), 180.0)
	var bomber: Aircraft = _spawn(RED_BOMBER, Vector2(0.0, -3000.0), 180.0)
	_wanted = [bomber.combat_target]
	_poll(pilot, 1.0)
	assert_object(pilot.target).is_same(bomber.combat_target)
	# Without a living entry it picks the nearest hostile like any other AI pilot.
	_wanted = []
	pilot.target = null
	_poll(pilot, 1.0)
	assert_object(pilot.target).is_same(fighter.combat_target)


func test_a_turning_fight_without_a_shot_is_left() -> void:
	var pilot: InterceptInputSource = _pilot(_spawn(BLUE_FIGHTER, Vector2.ZERO, 0.0))
	# Behind the pilot and never in front of the guns, because neither aircraft moves in this test.
	var fighter: Aircraft = _spawn(RED_FIGHTER, Vector2(0.0, 80.0), 0.0)
	_wanted = [fighter.combat_target]
	_poll(pilot, InterceptInputSource.STALEMATE_S - 1.0)
	assert_int(pilot.stalemates).is_equal(0)
	var intent: ControlIntent = _poll(pilot, 2.5)
	assert_int(pilot.stalemates).is_equal(1)
	assert_vector(intent.steer).is_equal(Vector2(0.0, 1.0))


func test_hits_make_the_pilot_turn_away_from_the_target() -> void:
	var blue: Aircraft = _spawn(BLUE_FIGHTER, Vector2.ZERO, 0.0)
	var pilot: InterceptInputSource = _pilot(blue)
	var bomber: Aircraft = _spawn(RED_BOMBER, Vector2(60.0, -300.0), 0.0)
	_wanted = [bomber.combat_target]
	_poll(pilot, 1.0)
	blue.health.apply_damage(
		DamageInfo.new(InterceptInputSource.BREAK_HP + 10.0, DamageInfo.Type.BULLET, Team.Faction.RED, bomber)
	)
	var intent: ControlIntent = _poll(pilot, 0.2)
	assert_float(intent.steer.x).is_equal(-1.0)
	# It comes back for another attack afterwards.
	intent = _poll(pilot, InterceptInputSource.BREAK_S + 0.5)
	assert_float(intent.steer.x).is_greater(0.0)
