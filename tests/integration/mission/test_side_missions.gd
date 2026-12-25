# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Side missions M21-M24 on Green Plateau and Death Valley (M8-34): they validate, every aircraft gets the hills of
## the map, ground units stand on the slopes, and the objectives can be completed. Full scripted runs live in
## tools/probe_mission_roles.tscn (M21, M23) and tools/probe_mission_route.tscn (M24).
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const PATH: String = "res://content/missions/%s/mission.tres"
const DT: float = 1.0 / 60.0

var _sandbox: FlightSandbox
var _controller: MissionController
var _finished: Array[MissionResult] = []


func after_test() -> void:
	SceneRouter.current_params = {}
	GameClock.set_paused(false)
	_finished.clear()


func _load(id: String, aircraft_path: String = "") -> void:
	SceneRouter.current_params = {
		MissionController.PARAMS_KEY: PATH % id, MissionController.AIRCRAFT_KEY: aircraft_path
	}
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


func _units(group_id: StringName) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for node: Node3D in _controller.spawner.active_units():
		if _controller.spawner.group_of(node) == group_id:
			out.append(node)
	return out


func _destroy(group_id: StringName) -> void:
	for node: Node3D in _units(group_id):
		var health: Health = (node as GroundSite).health if node is GroundSite else (node as Aircraft).health
		health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE, null))
	_tick(0.1)


func _state(objective_id: StringName) -> ObjectiveDef.State:
	return _controller.director.objective_runtime(objective_id).state


## Highest distance between a ground unit and the ground under it.
func _worst_gap() -> float:
	var relief: TerrainFloorDef = _sandbox.projectile_pool.relief
	var worst: float = 0.0
	for node: Node3D in _controller.spawner.active_units():
		var site: GroundSite = node as GroundSite
		if site == null:
			continue
		var at: Vector3 = site.global_position
		worst = maxf(worst, absf(at.y - relief.height_at(at.x, at.z)))
		assert_float(site.combat_target.ground_height).is_equal_approx(at.y, 0.01)
	return worst


func test_side_missions_are_valid_and_use_the_maps_with_hills() -> void:
	var campaign: CampaignDef = load("res://content/campaign/blue_campaign.tres")
	var biomes: Dictionary[String, int] = {}
	for id: String in ["m21", "m22", "m23", "m24"]:
		var mission: MissionDef = load(PATH % id)
		assert_array(Array(mission.validate())).override_failure_message(id).is_empty()
		assert_bool(campaign.mission(mission.id).optional).is_true()
		var map: Node = mission.map_scene.instantiate()
		assert_object(TerrainFloorDef.of_map(map, &"flight_floor")).override_failure_message(id).is_not_null()
		assert_object(TerrainFloorDef.of_map(map, &"relief")).override_failure_message(id).is_not_null()
		var biome: String = str(map.get_meta(&"biome"))
		var seen: int = biomes.get(biome, 0)
		biomes[biome] = seen + 1
		map.free()
	assert_dict(biomes).is_equal({"green_plateau": 2, "death_valley": 2})


func test_m21_sites_stand_on_the_ground_and_the_depots_win() -> void:
	_load("m21")
	_tick(1.0)
	assert_int(_units(&"depots").size()).is_equal(2)
	# Guns on the rim of the plateau, the depots in the lowland.
	assert_float(_units(&"aa_rim")[0].global_position.y).is_greater(60.0)
	assert_float(_units(&"depots")[0].global_position.y).is_less(30.0)
	assert_float(_worst_gap()).is_less(0.01)
	_destroy(&"aa_rim")
	assert_int(_state(&"rim_down")).is_equal(ObjectiveDef.State.COMPLETED)
	_destroy(&"depots")
	assert_int(_finished.size()).is_equal(1)
	assert_int(_finished[0].outcome).is_equal(MissionResult.Outcome.SUCCESS)


func test_m22_enemies_and_wingmen_fly_over_the_hills() -> void:
	_load("m22")
	_tick(16.0)
	var floor_grid: TerrainFloorDef = _sandbox.aircraft.flight.terrain
	assert_object(floor_grid).is_not_null()
	for wingman: Aircraft in _controller.wingmen.wingmen:
		assert_object(wingman.flight.terrain).is_same(floor_grid)
	var bombers: Array[Node3D] = _units(&"raid_north")
	assert_int(bombers.size()).is_greater_equal(1)
	for bomber: Node3D in bombers:
		assert_object((bomber as Aircraft).flight.terrain).is_same(floor_grid)


func test_m23_convoy_follows_the_ground_and_is_hit_where_it_drives() -> void:
	_load("m23")
	_tick(2.0)
	var truck: ConvoyVehicle = _units(&"trucks_a")[0] as ConvoyVehicle
	var before: Vector3 = truck.global_position
	var relief: TerrainFloorDef = _sandbox.projectile_pool.relief
	for i: int in 1200:
		truck._physics_process(DT)
		var at: Vector3 = truck.global_position
		assert_float(absf(at.y - relief.height_at(at.x, at.z))).is_less(2.0)
		assert_float(truck.combat_target.ground_height).is_equal_approx(at.y, 0.01)
	assert_float(truck.global_position.distance_to(before)).is_greater(150.0)


func test_m24_photos_complete_the_mission() -> void:
	# The camera pod of other aircraft records by itself (M8-30); a scout would have to hold the camera button.
	_load("m24", "res://content/aircraft/blue_fighter_t2.tres")
	_tick(0.5)
	assert_float(_worst_gap()).is_less(0.01)
	for target: StringName in [&"target_camp", &"target_depot", &"target_fuel", &"target_radar"]:
		assert_int(_finished.size()).is_equal(0)
		_sandbox.aircraft.place(_controller.world.marker_position(target), 0.0, AltitudeBand.Band.HIGH)
		_tick(3.0)
	assert_int(_finished.size()).is_equal(1)
	assert_int(_finished[0].outcome).is_equal(MissionResult.Outcome.SUCCESS)
