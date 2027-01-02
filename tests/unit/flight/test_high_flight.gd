# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## AI aircraft above the height bands, and what weapons reach there (M8-101, docs/17-flight-physics.md §10).
extends GdUnitTestSuite

const DT: float = 1.0 / 60.0
const BANDS: AltitudeBandsDef = preload("res://content/flight/altitude_bands.tres")


func before() -> void:
	SlimBuild.forces_new_flight = true


func after() -> void:
	SlimBuild.forces_new_flight = false


func _flight(id: String) -> FlightModel:
	var def: AircraftDef = load("res://content/aircraft/%s.tres" % id)
	return FlightModel.new(def, BANDS)


func test_below_the_bands_top_nothing_is_lifted() -> void:
	var flight: FlightModel = _flight("red_fighter_t1")
	var plain: FlightModel = _flight("red_fighter_t1")
	for i: int in 600:
		flight.high.follow(280.0, 5.0)
		var intent: ControlIntent = ControlIntent.new()
		intent.steer = Vector2(sin(i * 0.01), 0.5)
		flight.step(intent, DT)
		plain.step(intent, DT)
	assert_vector(flight.position).is_equal(plain.position)
	assert_float(flight.speed).is_equal(plain.speed)


func test_an_enemy_climbs_after_the_player_and_comes_down_again() -> void:
	var flight: FlightModel = _flight("red_fighter_t1")
	var last: float = flight.position.y
	for i: int in 60 * 300:
		flight.high.follow(5000.0, 0.0)
		flight.step(ControlIntent.new(), DT)
		assert_float(absf(flight.position.y - last)).is_less(3.0)
		last = flight.position.y
	assert_float(flight.position.y).is_between(4700.0, 5010.0)
	assert_float(flight.true_speed).is_greater(flight.speed * 1.2)
	assert_int(flight.shown_band).is_equal(AltitudeBand.Band.HIGH)
	for i: int in 60 * 180:
		flight.high.follow(0.0, 0.0)
		flight.step(ControlIntent.new(), DT)
	assert_float(flight.high.rise).is_equal(0.0)
	assert_float(flight.high.pace).is_equal(1.0)


func test_nobody_follows_above_the_own_ceiling() -> void:
	var flight: FlightModel = _flight("red_kestrel_t1")
	assert_float(flight.high.start_at(12000.0, 150.0)).is_less_equal(7300.0)


func test_start_at_a_height_with_the_speed_of_that_height() -> void:
	var flight: FlightModel = _flight("blue_goshawk_t1")
	flight.airframe = AirframeDynamics.create(flight.def)
	flight.reset(Vector2.ZERO, 0.0)
	flight.start_at(6000.0)
	assert_float(flight.position.y).is_equal(6000.0)
	assert_float(flight.speed).is_greater(flight.def.cruise_speed * 1.2)
	assert_int(flight.band).is_equal(AltitudeBand.Band.HIGH)


func test_every_map_has_a_fight_at_the_heights_of_the_war() -> void:
	var duel: DuelDef = load("res://content/multiplayer/duel.tres")
	var heights: Dictionary[float, bool] = {}
	for map: SkirmishMapDef in duel.maps:
		assert_float(map.start_height()).is_between(1500.0, 9000.0)
		heights[map.start_height()] = true
	assert_int(heights.size()).is_equal(3)
	SlimBuild.forces_new_flight = false
	for map: SkirmishMapDef in duel.maps:
		assert_float(map.start_height()).is_equal(0.0)
	SlimBuild.forces_new_flight = true


func test_a_missile_from_the_ground_does_not_reach_the_high_sky() -> void:
	var sam: WeaponDef = load("res://content/weapons/sam_missile.tres")
	assert_bool(sam.reaches_up(300.0)).is_true()
	assert_bool(sam.reaches_up(3000.0)).is_false()
	assert_bool(sam.reaches_up(NAN)).is_true()
	assert_float(MissilePool.speed_at(sam, 300.0)).is_equal(sam.projectile_speed)
	assert_float(MissilePool.speed_at(sam, 6000.0)).is_between(sam.projectile_speed * 1.3, sam.projectile_speed * 1.45)


## Two aircraft above each other are no hit, even when the missile passes exactly below.
func test_a_missile_hits_high_up_only_at_the_height_of_its_target() -> void:
	for gap: float in [0.0, 2000.0]:
		var pool: MissilePool = auto_free(MissilePool.new())
		pool.trails_enabled = false
		pool.band_heights = BANDS
		var health: Health = auto_free(Health.new())
		health.configure(100.0, 0.0, Team.Faction.RED)
		var target: CombatTarget = CombatTarget.new(health, 6.0, AltitudeBand.Band.HIGH, Vector2(0.0, -400.0))
		target.reset(Vector2(0.0, -400.0), AltitudeBand.Band.HIGH, 5000.0 + gap)
		var muzzle: MuzzleState = MuzzleState.new()
		muzzle.team = Team.Faction.BLUE
		muzzle.band = AltitudeBand.Band.HIGH
		muzzle.height = 5000.0
		muzzle.forward = Vector2(0.0, -1.0)
		var weapon: WeaponDef = load("res://content/weapons/ir_missile.tres")
		pool.fire(weapon, muzzle, target)
		for i: int in 60 * 3:
			pool.step(DT)
		assert_bool(health.hp < 100.0).is_equal(gap == 0.0)
