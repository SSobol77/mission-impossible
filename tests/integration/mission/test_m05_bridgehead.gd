# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission M05 "Bridgehead" (M5-08, Act I finale): three Blue bombers take off after 20 s and fly to
## the bridgehead; the escort succeeds when two of them are there and fails when two are lost; the
## first success unlocks the tier-2 aircraft. The full role runs live in
## tools/probe_mission_roles.tscn (PROBE_MISSION=res://content/missions/m05/mission.tres).
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const M05: String = "res://content/missions/m05/mission.tres"
const FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"
const DT: float = 1.0 / 60.0

var _sandbox: FlightSandbox
var _controller: MissionController
var _finished: Array[MissionResult] = []


func after_test() -> void:
	SceneRouter.current_params = {}
	_finished.clear()


func _load() -> void:
	SceneRouter.current_params = {MissionController.PARAMS_KEY: M05, MissionController.AIRCRAFT_KEY: FIGHTER}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	_controller = _sandbox.get_node(^"MissionController")
	_controller.director.set_physics_process(false)
	_controller.spawner.set_physics_process(false)
	_controller.mission_finished.connect(func(r: MissionResult) -> void: _finished.append(r))


func _tick(seconds: float) -> void:
	for i: int in maxi(roundi(seconds / DT), 1):
		_controller.spawner.advance(DT)
		_controller.director.tick(DT)


func _bombers() -> Array[Aircraft]:
	var out: Array[Aircraft] = []
	for node: Node3D in _controller.spawner.active_units():
		var unit: Aircraft = node as Aircraft
		if unit != null and _controller.spawner.group_of(unit) == &"blue_bombers":
			out.append(unit)
	return out


func _area_centre() -> Vector2:
	var area: Node3D = _controller.spawner.marker(&"area_bridgehead") as Node3D
	return Vector2(area.global_position.x, area.global_position.z)


func test_m05_validates_with_the_player_as_only_escort_and_tier_two_unlocks() -> void:
	var mission: MissionDef = load(M05)
	assert_array(Array(mission.validate())).is_empty()
	assert_int(mission.wingmen).is_equal(0)
	assert_int(mission.recommended_role).is_equal(AircraftDef.Role.FIGHTER)
	assert_array(mission.rewards.unlocks).contains_exactly([&"blue_scout_t2", &"blue_fighter_t2", &"blue_bomber_t2"])
	for id: StringName in mission.rewards.unlocks:
		var def: AircraftDef = load(RewardDef.AIRCRAFT_PATH % id)
		assert_int(def.tier).is_equal(2)
		assert_int(def.team).is_equal(Team.Faction.BLUE)


func test_both_fighter_waves_hunt_the_bombers() -> void:
	# M8-58: the mission was won 8 times of 8 without a shot, because every Red fighter chased the player.
	var hunters: int = 0
	for group: SpawnGroupDef in (load(M05) as MissionDef).spawn_groups:
		if group.is_aircraft() and group.team == Team.Faction.RED:
			assert_str(String(group.hunts_group)).is_equal("blue_bombers")
			# They meet the bombers on their track and see them with their own radar only.
			assert_str(String(group.patrol_marker)).is_equal("area_intercept")
			hunters += group.count
	assert_int(hunters).is_equal(5)


func test_bombers_take_off_after_twenty_seconds_as_blue() -> void:
	_load()
	_tick(19.0)
	assert_int(_bombers().size()).is_equal(0)
	_tick(6.0)
	var bombers: Array[Aircraft] = _bombers()
	assert_int(bombers.size()).is_equal(3)
	for bomber: Aircraft in bombers:
		assert_int(bomber.definition.team).is_equal(Team.Faction.BLUE)
		assert_int(bomber.definition.role).is_equal(AircraftDef.Role.BOMBER)


func test_two_bombers_at_the_bridgehead_complete_the_escort() -> void:
	_load()
	_tick(25.0)
	var bombers: Array[Aircraft] = _bombers()
	for i: int in 2:
		bombers[i].place(_area_centre() + Vector2(i * 40.0, 0.0), 0.0)
	_tick(0.2)
	assert_int(_controller.director.objective_state(&"escort")).is_equal(ObjectiveDef.State.COMPLETED)
	assert_int(_finished.size()).is_equal(1)
	assert_bool(_finished[0].succeeded()).is_true()


func test_losing_two_bombers_fails_the_escort() -> void:
	_load()
	_tick(25.0)
	var bombers: Array[Aircraft] = _bombers()
	for i: int in 2:
		bombers[i].health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.RED, null))
	_tick(0.2)
	assert_int(_controller.director.objective_state(&"escort")).is_equal(ObjectiveDef.State.FAILED)
	assert_int(_finished.size()).is_equal(1)
	assert_bool(_finished[0].succeeded()).is_false()
