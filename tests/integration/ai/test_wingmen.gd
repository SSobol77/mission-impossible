# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Allied AI wingmen (M4-06): formation within 50 m in level flight, commands switch AI states.
extends GdUnitTestSuite

const AIRCRAFT: String = "res://src/flight/aircraft.tscn"
const BLUE_FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"
const RED_FIGHTER: String = "res://content/aircraft/red_fighter_t1.tres"
const AA: String = "res://src/combat/aa_gun.tscn"
const WINGMAN: String = "res://content/ai/wingman.tres"
const DT: float = 1.0 / 60.0

var _pool: ProjectilePool
var _missiles: MissilePool
var _units: Array[Aircraft] = []
var _leader: Aircraft
var _squad: WingmanSquad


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


## Leader flying `steer` (constant stick) for `seconds`, then the squad of `count` wingmen.
func _setup(count: int, steer: Vector2, seconds: float) -> void:
	_leader = _spawn(BLUE_FIGHTER, Vector2.ZERO, 0.0)
	var intents: Array[ControlIntent] = []
	for _i: int in roundi(seconds / DT):
		var c: ControlIntent = ControlIntent.new()
		c.steer = steer
		intents.append(c)
	_leader.input_source = ReplayInputSource.new(intents)
	_squad = auto_free(WingmanSquad.new())
	add_child(_squad)
	_squad.setup(_leader, _leader.definition, load(WINGMAN) as AiProfileDef, count, self, Rng.stream(&"wingmen"))
	for w: Aircraft in _squad.wingmen:
		auto_free(w)
		w.set_physics_process(false)
		w.projectile_pool = _pool
		w.missile_pool = _missiles
		_pool.register_target(w.combat_target)
		_units.append(w)


func _tick() -> void:
	for unit: Aircraft in _units:
		if is_instance_valid(unit):
			unit._physics_process(DT)
	_pool.step(DT)
	_missiles.step(DT)


func test_wingmen_keep_formation_within_50_m_in_level_flight() -> void:
	_setup(2, Vector2.ZERO, 120.0)
	var worst: float = 0.0
	for i: int in 60 * 90:
		_tick()
		if i >= 60 * 10:
			worst = maxf(worst, _squad.max_slot_error())
	for pilot: AiInputSource in _squad.pilots:
		assert_int(pilot.state).is_equal(AiInputSource.State.FORMATION)
	assert_float(worst).override_failure_message("worst slot error %.1f m" % worst).is_less_equal(50.0)
	# Both wingmen stay on their own sides of the leader.
	assert_float(_squad.wingmen[0].combat_target.ground_pos.x).is_greater(_leader.combat_target.ground_pos.x)
	assert_float(_squad.wingmen[1].combat_target.ground_pos.x).is_less(_leader.combat_target.ground_pos.x)


func test_wingmen_rejoin_after_a_gentle_turn() -> void:
	_setup(1, Vector2(0.3, 0.0), 120.0)
	for _i: int in 60 * 30:
		_tick()
	var worst: float = 0.0
	for _i: int in 60 * 30:
		_tick()
		worst = maxf(worst, _squad.max_slot_error())
	# Sustained turn: the outside slot lags a little more than in level flight, but stays close.
	assert_float(worst).override_failure_message("worst slot error %.1f m" % worst).is_less_equal(120.0)


func test_attack_my_target_switches_to_intercept_or_attack() -> void:
	_setup(1, Vector2.ZERO, 60.0)
	var red: Aircraft = _spawn(RED_FIGHTER, Vector2(0, -1200), 180.0)
	red.input_source = NullInputSource.new()
	var pilot: AiInputSource = _squad.pilots[0]
	# Outside the cover radius the wingman holds formation.
	for _i: int in 30:
		_tick()
	assert_int(pilot.state).is_equal(AiInputSource.State.FORMATION)
	assert_object(_squad.player_target()).is_same(red.combat_target)
	assert_int(_squad.command_all(AiInputSource.Command.ATTACK_TARGET)).is_equal(AiInputSource.Command.ATTACK_TARGET)
	for _i: int in 60:
		_tick()
	assert_object(pilot.ordered_target).is_same(red.combat_target)
	assert_array([AiInputSource.State.INTERCEPT, AiInputSource.State.ATTACK]).contains([pilot.state])
	# Target destroyed: the command falls back to COVER and the wingman rejoins.
	red.health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE))
	for _i: int in 60:
		_tick()
	assert_int(pilot.command).is_equal(AiInputSource.Command.COVER)
	assert_int(pilot.state).is_equal(AiInputSource.State.FORMATION)


func test_cover_engages_bandits_near_the_leader() -> void:
	_setup(1, Vector2.ZERO, 60.0)
	var red: Aircraft = _spawn(RED_FIGHTER, Vector2(300, -500), 180.0)
	red.input_source = NullInputSource.new()
	for _i: int in 60:
		_tick()
	var pilot: AiInputSource = _squad.pilots[0]
	assert_int(pilot.command).is_equal(AiInputSource.Command.COVER)
	assert_object(pilot.target).is_same(red.combat_target)
	assert_array([AiInputSource.State.INTERCEPT, AiInputSource.State.ATTACK]).contains([pilot.state])


func test_engage_ground_strafes_hostile_ground_units() -> void:
	_setup(1, Vector2.ZERO, 120.0)
	var gun: AaGun = (load(AA) as PackedScene).instantiate()
	gun.position = Vector3(0, 0, -1000)
	add_child(gun)
	auto_free(gun)
	gun.set_physics_process(false)
	_pool.register_target(gun.combat_target)
	var pilot: AiInputSource = _squad.pilots[0]
	_squad.command_all(AiInputSource.Command.ENGAGE_GROUND)
	var fired: bool = false
	var strafed: bool = false
	var hp_before: float = gun.health.hp
	for _i: int in 60 * 30:
		_tick()
		fired = fired or _squad.wingmen[0].primary_gun.rounds_fired_total > 0
		strafed = strafed or (pilot.state == AiInputSource.State.GROUND_ATTACK and pilot.target == gun.combat_target)
	assert_int(pilot.command).is_equal(AiInputSource.Command.ENGAGE_GROUND)
	assert_bool(strafed).is_true()
	assert_bool(fired).is_true()
	assert_float(gun.health.hp).is_less(hp_before)
	# Ground target destroyed and no other in range: back to formation.
	if gun.health.is_dead():
		assert_int(pilot.state).is_equal(AiInputSource.State.FORMATION)


func test_attack_without_a_target_falls_back_to_cover() -> void:
	_setup(1, Vector2.ZERO, 10.0)
	assert_object(_squad.player_target()).is_null()
	assert_int(_squad.command_all(AiInputSource.Command.ATTACK_TARGET)).is_equal(AiInputSource.Command.COVER)
	assert_int(_squad.alive_count()).is_equal(1)
	_squad.wingmen[0].health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.RED))
	assert_int(_squad.alive_count()).is_equal(0)


## Bombers under escort carry front guns (M8-33), but their peaceful profile never attacks.
func test_escorted_bomber_holds_its_course() -> void:
	var bomber: Aircraft = _spawn("res://content/aircraft/blue_bomber_t1.tres", Vector2.ZERO, 0.0)
	var enemy: Aircraft = _spawn(RED_FIGHTER, Vector2(0.0, -40.0), 0.0)
	var profile: AiProfileDef = load("res://content/ai/red_bomber.tres")
	var pilot: AiInputSource = AiInputSource.new(bomber, profile, Rng.stream(&"escort"))
	pilot.target = enemy.combat_target
	assert_object(bomber.primary_gun).is_not_null()
	assert_float(pilot.score(AiInputSource.State.ATTACK)).is_equal(0.0)
