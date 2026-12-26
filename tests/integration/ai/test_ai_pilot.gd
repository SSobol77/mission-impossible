# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const AIRCRAFT: String = "res://src/flight/aircraft.tscn"
const RED_FIGHTER: String = "res://content/aircraft/red_fighter_t1.tres"
const PILOT: String = "res://content/ai/fighter_pilot.tres"
const DT: float = 1.0 / 60.0

var _pool: ProjectilePool
var _missiles: MissilePool
var _units: Array[Aircraft] = []


func before_test() -> void:
	Rng.seed_mission(2026)
	_units = []
	_pool = auto_free(ProjectilePool.new())
	_pool.capacity = 512
	_pool.band_heights = load("res://content/flight/altitude_bands.tres")
	add_child(_pool)
	_pool.set_physics_process(false)
	_missiles = auto_free(MissilePool.new())
	_missiles.band_heights = _pool.band_heights
	add_child(_missiles)
	_missiles.set_physics_process(false)


func _spawn(definition_path: String, pos: Vector2, heading: float) -> Aircraft:
	var aircraft: Aircraft = (load(AIRCRAFT) as PackedScene).instantiate()
	if definition_path != "":
		aircraft.definition = load(definition_path)
	add_child(aircraft)
	auto_free(aircraft)
	aircraft.set_physics_process(false)
	aircraft.place(pos, heading)
	aircraft.projectile_pool = _pool
	aircraft.missile_pool = _missiles
	_pool.register_target(aircraft.combat_target)
	_units.append(aircraft)
	return aircraft


## A Blue dummy flying a steady circle (stick 0.5 right) at cruise speed.
func _circling_dummy(pos: Vector2) -> Aircraft:
	var dummy: Aircraft = _spawn("", pos, 90.0)
	var intents: Array[ControlIntent] = []
	for i: int in 60 * 90:
		var c: ControlIntent = ControlIntent.new()
		c.steer = Vector2(0.5, 0.0)
		intents.append(c)
	dummy.input_source = ReplayInputSource.new(intents)
	return dummy


func _ai(pos: Vector2, heading: float, profile_path: String = PILOT) -> AiInputSource:
	var red: Aircraft = _spawn(RED_FIGHTER, pos, heading)
	var profile: AiProfileDef = load(profile_path)
	var ai: AiInputSource = AiInputSource.new(red, profile, Rng.stream(&"ai_test"))
	red.input_source = ai
	return ai


func _tick() -> void:
	for unit: Aircraft in _units:
		unit._physics_process(DT)
	_pool.step(DT)
	_missiles.step(DT)


func test_ai_engages_and_damages_circling_dummy_within_60_s() -> void:
	var dummy: Aircraft = _circling_dummy(Vector2.ZERO)
	var ai: AiInputSource = _ai(Vector2(0, 700), 0.0)
	var seen_states: Dictionary[int, bool] = {}
	var damaged_at: float = -1.0
	for i: int in 60 * 60:
		_tick()
		seen_states[ai.state] = true
		if dummy.health.hp < dummy.health.max_hp:
			damaged_at = i * DT
			break
	assert_float(damaged_at).is_greater(0.0)
	assert_float(damaged_at).is_less(60.0)
	assert_bool(seen_states.has(AiInputSource.State.ATTACK)).is_true()


func test_ai_without_targets_patrols_its_home() -> void:
	var ai: AiInputSource = _ai(Vector2(0, 0), 0.0)
	for i: int in 60 * 20:
		_tick()
	assert_int(ai.state).is_equal(AiInputSource.State.PATROL)
	var pos: Vector2 = ai.aircraft.combat_target.ground_pos
	assert_float(pos.distance_to(ai.home)).is_less(ai.profile.patrol_radius * 2.0)


func test_ai_evades_incoming_missile_after_reaction_time() -> void:
	var ai: AiInputSource = _ai(Vector2(0, 0), 0.0)
	for i: int in 30:
		_tick()
	var switched_at: Array[float] = [-1.0]
	var tick: Array[int] = [0]
	ai.state_changed.connect(
		func(_old: AiInputSource.State, new_state: AiInputSource.State) -> void:
			if new_state == AiInputSource.State.EVADE and switched_at[0] < 0.0:
				switched_at[0] = tick[0] * DT
	)
	ai.aircraft.combat_target.change_threat(0, 1)
	for i: int in 120:
		tick[0] = i
		_tick()
	assert_float(switched_at[0]).is_greater_equal(ai.profile.reaction_time - DT)
	assert_float(switched_at[0]).is_less(ai.profile.reaction_time + AiInputSource.DECISION_INTERVAL + 0.05)


func test_ai_returns_to_base_when_badly_damaged() -> void:
	_circling_dummy(Vector2(0, -300))
	var ai: AiInputSource = _ai(Vector2(0, 300), 180.0)
	ai.aircraft.health.apply_damage(DamageInfo.new(ai.aircraft.health.max_hp * 0.85))
	for i: int in 90:
		_tick()
	assert_int(ai.state).is_equal(AiInputSource.State.RTB)


func test_ai_is_deterministic_for_a_seed() -> void:
	var first: Vector2 = _run_duel_position(5)
	for unit: Aircraft in _units:
		_pool.unregister_target(unit.combat_target)
	_units = []
	var second: Vector2 = _run_duel_position(5)
	assert_vector(second).is_equal(first)


func _run_duel_position(seed_value: int) -> Vector2:
	Rng.seed_mission(seed_value)
	_circling_dummy(Vector2.ZERO)
	var ai: AiInputSource = _ai(Vector2(0, 700), 0.0)
	for i: int in 600:
		_tick()
	return ai.aircraft.combat_target.ground_pos


func test_radar_reveal_extends_ai_detection() -> void:
	var ai: AiInputSource = _ai(Vector2(0, 0), 0.0)
	var detection: float = ai.aircraft.definition.radar_range * ai.profile.detection_factor
	var blue: Aircraft = _spawn("", Vector2(0, -(detection + 300.0)), 180.0)
	assert_object(ai._select_target()).is_null()
	# A Red radar station tracks the Blue aircraft (M4-05): beyond own range, within reveal range.
	blue.combat_target.change_radar_track(Team.Faction.RED, 1)
	assert_float(detection * ai.profile.radar_reveal_factor).is_greater(detection + 300.0)
	assert_object(ai._select_target()).is_same(blue.combat_target)
	blue.combat_target.change_radar_track(Team.Faction.RED, -1)
	ai.target = null
	assert_object(ai._select_target()).is_null()


## Flies a Red fighter against the player for `seconds`; every shot as (distance, seconds on the radar).
func _attack_player(ai: AiInputSource, player: Aircraft, seconds: float) -> Array[Vector2]:
	var shots: Array[Vector2] = []
	var on_radar_s: float = 0.0
	for i: int in int(seconds / DT):
		var fired: int = ai.aircraft.primary_gun.rounds_fired_total + _missiles.active_count()
		var dist: float = player.combat_target.ground_pos.distance_to(ai.aircraft.combat_target.ground_pos)
		on_radar_s = on_radar_s + DT if dist <= player.combat_target.radar_range else 0.0
		_tick()
		if ai.aircraft.primary_gun.rounds_fired_total + _missiles.active_count() > fired:
			shots.append(Vector2(dist, on_radar_s))
		player.health.revive()
	return shots


func test_player_sees_an_enemy_on_the_radar_before_it_fires() -> void:
	var player: Aircraft = _circling_dummy(Vector2.ZERO)
	player.combat_target.is_player = true
	player.combat_target.radar_range = 500.0
	var ai: AiInputSource = _ai(Vector2(0, 900), 0.0)
	var shots: Array[Vector2] = _attack_player(ai, player, 60.0)
	assert_int(shots.size()).is_greater(0)
	for shot: Vector2 in shots:
		assert_float(shot.x).is_less_equal(500.0 * CombatTarget.FAIR_RADAR_SHARE + 5.0)
		assert_float(shot.y).is_greater_equal(ai.profile.radar_warning_s - 2.0 * DT)


func test_bad_weather_shortens_the_distance_an_enemy_may_fire_from() -> void:
	var target: CombatTarget = _circling_dummy(Vector2.ZERO).combat_target
	assert_bool(target.is_fair_from(5000.0)).is_true()
	target.is_player = true
	target.radar_range = 1000.0
	assert_bool(target.is_fair_from(790.0)).is_true()
	assert_bool(target.is_fair_from(810.0)).is_false()
	var storm: WeatherDef = WeatherState.calm()
	storm.radar_range_factor = 0.5
	WeatherState.active = WeatherState.new(storm)
	assert_bool(target.is_fair_from(410.0)).is_false()
	WeatherState.active = null
