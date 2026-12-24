# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission M04 "Fuel Depot" (M5-07): the strike mission spawns its depot structures (StructureSite)
## and AA, the stars follow the order the groups fall in (the mission ends with the primary), and the
## scripted bomber transits high and descends only for the run. The full role runs live in
## tools/probe_mission_roles.tscn (PROBE_MISSION=res://content/missions/m04/mission.tres).
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const M04: String = "res://content/missions/m04/mission.tres"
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
	SceneRouter.current_params = {MissionController.PARAMS_KEY: M04, MissionController.AIRCRAFT_KEY: aircraft_path}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	_controller = _sandbox.get_node(^"MissionController")
	_controller.director.set_physics_process(false)
	_controller.spawner.set_physics_process(false)


func _tick(seconds: float) -> void:
	for i: int in maxi(roundi(seconds / DT), 1):
		_controller.spawner.advance(DT)
		_controller.director.tick(DT)


func _sites(group_id: StringName) -> Array[GroundSite]:
	var out: Array[GroundSite] = []
	for node: Node3D in _controller.spawner.active_units():
		var site: GroundSite = node as GroundSite
		if site != null and _controller.spawner.group_of(site) == group_id:
			out.append(site)
	return out


func _destroy(group_id: StringName) -> void:
	for site: GroundSite in _sites(group_id):
		site.health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE, null))
	_tick(0.1)


func _finish_order(order: Array[StringName]) -> MissionResult:
	_load(BOMBER)
	var finished: Array[MissionResult] = []
	_controller.mission_finished.connect(func(r: MissionResult) -> void: finished.append(r))
	_tick(0.5)
	for group_id: StringName in order:
		_destroy(group_id)
	assert_int(finished.size()).is_equal(1)
	return finished[0]


func test_m04_validates_and_offers_bomber_and_fighter() -> void:
	var mission: MissionDef = load(M04)
	assert_array(Array(mission.validate())).is_empty()
	assert_int(mission.recommended_role).is_equal(AircraftDef.Role.BOMBER)
	var roles: Array[int] = []
	for def: AircraftDef in mission.allowed_aircraft:
		roles.append(def.role)
	# The T1 fighter and, since M8-29, the biplane.
	assert_array(roles).contains_exactly([AircraftDef.Role.BOMBER, AircraftDef.Role.FIGHTER, AircraftDef.Role.FIGHTER])


func test_depot_spawns_structure_sites_with_model_and_rubble() -> void:
	_load(BOMBER)
	_tick(0.5)
	var tanks: Array[GroundSite] = _sites(&"depot_tanks")
	assert_int(tanks.size()).is_equal(5)
	assert_int(_sites(&"aa_ring").size()).is_equal(3)
	assert_int(_sites(&"flak_line").size()).is_equal(2)
	var tank: StructureSite = tanks[0] as StructureSite
	assert_object(tank).is_not_null()
	assert_bool(tank.is_in_group(StructureSite.GROUP)).is_true()
	var model: Node3D = tank.get_node(^"Model")
	var rubble: Node3D = tank.get_node(^"Rubble")
	assert_int(model.get_child_count()).is_equal(1)
	assert_int(rubble.get_child_count()).is_equal(1)
	assert_bool(rubble.visible).is_false()
	assert_bool(tank.combat_target.is_ground).is_true()
	tank.health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE, null))
	assert_bool(model.visible).is_false()
	assert_bool(rubble.visible).is_true()


func test_guns_first_then_depot_earns_three_stars() -> void:
	var result: MissionResult = _finish_order([&"flak_line", &"aa_ring", &"depot_tanks"])
	assert_bool(result.succeeded()).is_true()
	assert_int(result.stars).is_equal(3)


func test_depot_first_ends_the_mission_with_one_star() -> void:
	var result: MissionResult = _finish_order([&"depot_tanks"])
	assert_bool(result.succeeded()).is_true()
	assert_int(result.stars).is_equal(1)


func test_bomber_pilot_transits_high_and_descends_for_the_run() -> void:
	_load(BOMBER)
	var player: Aircraft = _sandbox.aircraft
	player.place(Vector2(0, 0), 0.0, AltitudeBand.Band.MID)
	var pilot: StrikeInputSource = StrikeInputSource.new(player, StrikeInputSource.Attack.BOMBS, _provider)
	pilot.transit_band = AltitudeBand.Band.HIGH
	pilot.run_in_m = 450.0
	var health: Health = auto_free(Health.new())
	health.configure(100.0, 0.0, Team.Faction.RED)
	var target: CombatTarget = CombatTarget.new(health, 6.0, AltitudeBand.Band.LOW, Vector2(0, -1500))
	target.is_ground = true
	_targets.append(target)
	# Far from the target: climb to the transit band.
	assert_int(pilot.poll(0).altitude_request).is_equal(1)
	# Within the run-in distance: descend to the bomb band.
	player.place(Vector2(0, -1200), 0.0, AltitudeBand.Band.HIGH)
	assert_int(pilot.poll(1).altitude_request).is_equal(-1)
	# Without a transit band the pilot stays in the attack band.
	pilot.transit_band = -1
	player.place(Vector2(0, 0), 0.0, AltitudeBand.Band.MID)
	assert_int(pilot.poll(2).altitude_request).is_equal(0)


func _provider() -> Array[CombatTarget]:
	return _targets
