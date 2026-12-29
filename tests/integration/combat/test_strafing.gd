# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## A pilot's guns fire along the flight path (M8-12): strafing in a dive, tracers in climbs and dives.
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0
const BANDS: String = "res://content/flight/altitude_bands.tres"

var _pool: ProjectilePool
var _aircraft: Aircraft
var _input: HeldInputSource
var _struck: Array[Vector2] = []


func before_test() -> void:
	Rng.seed_mission(5)
	_struck.clear()
	_pool = auto_free(ProjectilePool.new())
	add_child(_pool)
	_pool.set_physics_process(false)
	_pool.ground_struck.connect(func(at: Vector2) -> void: _struck.append(at))
	_aircraft = auto_free((load("res://src/flight/aircraft.tscn") as PackedScene).instantiate())
	_aircraft.definition = load("res://content/aircraft/blue_fighter_t1.tres")
	_aircraft.band_heights = load(BANDS)
	add_child(_aircraft)
	_aircraft.set_physics_process(false)
	_aircraft.projectile_pool = _pool
	_aircraft.primary_gun.follows_path = true
	_input = HeldInputSource.new()
	_aircraft.input_source = _input


func _tank(at: Vector2) -> CombatTarget:
	var health: Health = auto_free(Health.new())
	health.configure(1000.0, 0.0, Team.Faction.RED)
	var tank: CombatTarget = CombatTarget.new(health, 4.0, AltitudeBand.Band.LOW, at)
	tank.is_ground = true
	_pool.register_target(tank)
	return tank


func _fly(ticks: int) -> void:
	for i: int in ticks:
		_aircraft._physics_process(DT)
		_pool.step(DT)


func test_dive_at_a_tank_from_the_mid_band_hits_it_without_aim_assist() -> void:
	var tank: CombatTarget = _tank(Vector2(0, -400))
	_input.intent.fire_primary = true
	for i: int in 150:
		# The pilot keeps the flight path on the tank.
		var flight: FlightModel = _aircraft.flight
		var wanted: float = -flight.position.y / (400.0 + flight.position.z) * flight.speed
		_input.intent.pitch = clampf(wanted / flight.def.climb_rate, -1.0, 1.0)
		_fly(1)
	assert_float(tank.health.hp).is_less(850.0)
	assert_int(_struck.size()).is_greater(0)


func test_level_flight_over_a_tank_does_not_hit_it() -> void:
	var tank: CombatTarget = _tank(Vector2(0, -400))
	_input.intent.fire_primary = true
	_fly(150)
	assert_float(tank.health.hp).is_equal(1000.0)


func test_low_pass_hits_a_tank_ahead_with_aim_assist() -> void:
	_aircraft.place(Vector2.ZERO, 0.0, AltitudeBand.Band.LOW)
	_aircraft.primary_gun.aim_assist_enabled = true
	var tank: CombatTarget = _tank(Vector2(0, -500))
	_input.intent.fire_primary = true
	_fly(120)
	assert_float(tank.health.hp).is_less(900.0)


## Every round leaves along the line on which the aircraft moves, seen from the aircraft.
func test_rounds_leave_along_the_flight_path_in_climb_dive_loop_and_roll() -> void:
	var weapon: WeaponDef = _aircraft.primary_gun.weapon.duplicate()
	weapon.spread_deg = 0.0
	_aircraft.primary_gun.weapon = weapon
	var climb: ControlIntent = ControlIntent.new()
	climb.pitch = 1.0
	var dive: ControlIntent = ControlIntent.new()
	dive.pitch = -1.0
	var loop: ControlIntent = ControlIntent.new()
	loop.assist = false
	loop.pitch = 1.0
	var roll: ControlIntent = ControlIntent.new()
	roll.assist = false
	roll.steer.x = 1.0
	for start: ControlIntent in [climb, dive, loop, roll]:
		_aircraft.place(Vector2.ZERO, 40.0, AltitudeBand.Band.MID)
		start.fire_primary = true
		_input.intent = start
		for i: int in 40:
			var before: int = _pool._rounds_fired
			_aircraft._physics_process(DT)
			if _pool._rounds_fired > before:
				var slot: int = _pool._active[_pool.active_count() - 1]
				var flat: Vector2 = _pool._vel[slot]
				var shot: Vector3 = Vector3(flat.x, _pool._climb[slot], flat.y)
				var path: Vector3 = _aircraft.flight.velocity() + Vector3.UP * _aircraft.flight.vertical_speed
				assert_float(rad_to_deg(shot.angle_to(path))).is_less(0.1)
				assert_float(rad_to_deg(shot.angle_to(-_aircraft._model.global_basis.z))).is_less(1.0)
			_pool.step(DT)
