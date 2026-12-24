# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission M03 "Hold the Ford" (M4-09): the CAS mission flies every role, binds its ground battle to
## the ford, completes when Blue holds the ford, and the scripted ground-attack pilot
## (StrikeInputSource) attacks in passes. The full role runs live in tools/probe_mission_roles.tscn.
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const M03: String = "res://content/missions/m03/mission.tres"
const SCOUT: String = "res://content/aircraft/blue_scout_t1.tres"
const FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"
const BOMBER: String = "res://content/aircraft/blue_bomber_t1.tres"
const DT: float = 1.0 / 60.0

var _sandbox: FlightSandbox
var _controller: MissionController
var _targets: Array[CombatTarget] = []


func after_test() -> void:
	SceneRouter.current_params = {}
	_targets.clear()


func _load(aircraft_path: String) -> void:
	SceneRouter.current_params = {MissionController.PARAMS_KEY: M03, MissionController.AIRCRAFT_KEY: aircraft_path}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	_controller = _sandbox.get_node(^"MissionController")
	_controller.director.set_physics_process(false)
	_controller.spawner.set_physics_process(false)
	_controller.ground_battle.autostep = false


func _tick(seconds: float) -> void:
	for i: int in maxi(roundi(seconds / DT), 1):
		_controller.spawner.advance(DT)
		_controller.director.tick(DT)


## A stationary Red ground target at `at` (not registered anywhere: only the pilot sees it).
func _ground_target(at: Vector2) -> CombatTarget:
	var health: Health = auto_free(Health.new())
	health.configure(100.0, 0.0, Team.Faction.RED)
	var target: CombatTarget = CombatTarget.new(health, 4.0, AltitudeBand.Band.LOW, at)
	target.is_ground = true
	return target


func _provider() -> Array[CombatTarget]:
	return _targets


func test_every_role_flies_m03_with_wingmen_and_ground_battle() -> void:
	for path: String in [SCOUT, FIGHTER, BOMBER]:
		_load(path)
		var expected: AircraftDef = load(path)
		assert_str(String(_sandbox.aircraft.definition.id)).is_equal(String(expected.id))
		assert_int(_controller.wingmen.alive_count()).is_equal(2)
		assert_int(_controller.ground_battle.lane_count()).is_equal(1)
		_sandbox.queue_free()
		await get_tree().process_frame


func test_ford_starts_red_and_holding_it_wins() -> void:
	_load(FIGHTER)
	var battle: GroundBattle = _controller.ground_battle
	var ford: int = battle.point_index(&"capture_ford")
	assert_int(ford).is_greater_equal(0)
	assert_int(_controller.world.capture_owner(&"capture_ford")).is_equal(Team.Faction.RED)
	var finished: Array[MissionResult] = []
	_controller.mission_finished.connect(func(r: MissionResult) -> void: finished.append(r))
	# Blue takes the ford (the battle itself is frozen here): 30 s of holding completes the primary.
	battle._cp_control[ford] = GroundBattle.CONTROL_FULL
	battle._cp_owner[ford] = Team.Faction.BLUE
	assert_int(_controller.world.capture_owner(&"capture_ford")).is_equal(Team.Faction.BLUE)
	_tick(29.0)
	assert_int(_controller.director.objective_state(&"hold_ford")).is_equal(ObjectiveDef.State.ACTIVE)
	assert_int(_controller.director.objective_runtime(&"hold_ford").progress).is_between(28, 29)
	_tick(1.5)
	assert_int(_controller.director.objective_state(&"hold_ford")).is_equal(ObjectiveDef.State.COMPLETED)
	assert_int(finished.size()).is_equal(1)
	assert_bool(finished[0].succeeded()).is_true()


## M5-06: the bonus fighter comes only after the AA falls (120 s later), so the ford is not yet held
## and 3 stars are reachable; a fixed arrival at 180 s came after the usual end of the mission.
func test_red_fighter_scrambles_after_the_aa_falls() -> void:
	_load(FIGHTER)
	_tick(200.0)
	assert_int(_controller.spawner.group_spawned(&"red_fighters")).is_equal(0)
	_controller.director.set_objective_state(&"aa_ford_down", ObjectiveDef.State.COMPLETED)
	_tick(119.0)
	assert_int(_controller.spawner.group_spawned(&"red_fighters")).is_equal(0)
	_tick(2.0)
	assert_int(_controller.spawner.group_spawned(&"red_fighters")).is_equal(1)
	assert_int(_controller.director.objective_state(&"fighters_down")).is_equal(ObjectiveDef.State.ACTIVE)


func test_strike_pilot_fires_guns_only_when_aligned_and_breaks_off() -> void:
	_load(FIGHTER)
	var player: Aircraft = _sandbox.aircraft
	player.place(Vector2(0, 0), 0.0, AltitudeBand.Band.LOW)
	var pilot: StrikeInputSource = StrikeInputSource.new(player, StrikeInputSource.Attack.GUNS, _provider)
	pilot.gun_range_m = 500.0
	# Heading 0 flies towards -Z: a target 400 m ahead is aligned and in range.
	_targets.append(_ground_target(Vector2(0, -400)))
	var intent: ControlIntent = pilot.poll(0)
	assert_object(pilot.target).is_same(_targets[0])
	assert_bool(intent.fire_primary).is_true()
	assert_float(absf(intent.steer.x)).is_less(0.05)
	# Out of range: steer, no fire.
	_targets[0].update(Vector2(0, -900), AltitudeBand.Band.LOW)
	assert_bool(pilot.poll(1).fire_primary).is_false()
	# Off the nose: full stick towards it, no fire.
	_targets[0].update(Vector2(300, -100), AltitudeBand.Band.LOW)
	intent = pilot.poll(2)
	assert_bool(intent.fire_primary).is_false()
	assert_float(intent.steer.x).is_equal(1.0)
	# Inside break-off: no fire and straight on (no egress point) until extend_m away.
	_targets[0].update(Vector2(0, -100), AltitudeBand.Band.LOW)
	pilot.poll(3)
	intent = pilot.poll(4)
	assert_bool(intent.fire_primary).is_false()
	assert_float(intent.steer.x).is_equal(0.0)
	_targets[0].update(Vector2(0, 700), AltitudeBand.Band.LOW)
	pilot.poll(5)
	assert_int(pilot.passes).is_equal(1)
	# The next living target is taken when the current one dies.
	_targets.append(_ground_target(Vector2(0, -300)))
	_targets[0].health.apply_damage(DamageInfo.new(1000.0, DamageInfo.Type.BULLET, Team.Faction.BLUE))
	pilot.poll(6)
	assert_object(pilot.target).is_same(_targets[1])


func test_strike_pilot_releases_one_bomb_per_run() -> void:
	_load(BOMBER)
	var player: Aircraft = _sandbox.aircraft
	player.place(Vector2(0, 0), 0.0, AltitudeBand.Band.MID)
	var pilot: StrikeInputSource = StrikeInputSource.new(player, StrikeInputSource.Attack.BOMBS, _provider)
	assert_int(pilot.attack_band).is_equal(AltitudeBand.Band.MID)
	pilot.egress_point = Vector2(0, 1000)
	var impact: Vector2 = player.bomb_impact_preview()
	_targets.append(_ground_target(impact + Vector2(0, -200)))
	assert_bool(pilot.poll(0).fire_secondary).is_false()
	_targets[0].update(impact, AltitudeBand.Band.LOW)
	assert_bool(pilot.poll(1).fire_secondary).is_true()
	assert_int(pilot.releases).is_equal(1)
	# After the release the pilot turns for the egress point (behind it) and does not release again.
	var intent: ControlIntent = pilot.poll(2)
	assert_bool(intent.fire_secondary).is_false()
	assert_float(absf(intent.steer.x)).is_equal(1.0)


func test_strike_pilot_taps_flares_and_hands_over_to_the_defender() -> void:
	_load(FIGHTER)
	var player: Aircraft = _sandbox.aircraft
	player.place(Vector2(0, 0), 0.0, AltitudeBand.Band.LOW)
	var pilot: StrikeInputSource = StrikeInputSource.new(player, StrikeInputSource.Attack.GUNS, _provider)
	var charges: int = player.flare_charges
	assert_int(charges).is_greater(0)
	player.combat_target.change_threat(0, 1)
	assert_bool(pilot.poll(0).special).is_true()
	assert_int(pilot.flares_used).is_equal(1)
	# The same missile is answered once.
	assert_bool(pilot.poll(1).special).is_false()
	var defender: WaypointInputSource = WaypointInputSource.new(player, PackedVector2Array([Vector2(1000, 0)]), 1)
	var threat: Array[bool] = [true]
	pilot.defender = defender
	pilot.threat_check = func() -> bool: return threat[0]
	var intent: ControlIntent = pilot.poll(2)
	assert_float(intent.steer.x).is_equal(1.0)
	assert_int(pilot.defend_ticks).is_equal(1)
	threat[0] = false
	pilot.poll(3)
	assert_int(pilot.defend_ticks).is_equal(1)
