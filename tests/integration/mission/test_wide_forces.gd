# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Military units of the generated land (M8-96): they wake up around the player, their vehicles stand in the camp or
## drive on roads and bridges, and the mission does not count them.
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const MISSION: String = "res://content/missions/m01/mission.tres"
const FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"
const DT: float = 1.0 / 60.0

var _sandbox: FlightSandbox
var _forces: WideForces


func before_test() -> void:
	SlimBuild.forces_new_flight = true
	SceneRouter.current_params = {MissionController.PARAMS_KEY: MISSION, MissionController.AIRCRAFT_KEY: FIGHTER}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	_forces = _sandbox.get_node(^"WideForces") as WideForces
	_forces.set_physics_process(false)
	_forces.spawner.set_physics_process(false)


func after_test() -> void:
	SlimBuild.forces_new_flight = false
	SceneRouter.current_params = {}


func _camp_with_column() -> WideForces.Camp:
	for camp: WideForces.Camp in _forces.camps:
		if camp.place.at.length() < 14000.0 and not _forces._patrol_of(camp.place).is_empty():
			return camp
	return null


func test_the_player_may_fly_on_over_the_whole_land() -> void:
	assert_vector(_sandbox.aircraft.flight.bounds.size).is_equal(Vector2(120000.0, 120000.0))
	assert_object(_sandbox.wide_land).is_not_null()
	assert_int(_sandbox.wide_land.chunk_count()).is_greater(30)
	assert_float(_sandbox.camera_rig.camera.far).is_greater(9000.0)


func test_vehicles_drive_on_roads_only_or_stand_in_the_camp() -> void:
	var camp: WideForces.Camp = _camp_with_column()
	_forces._wake(camp)
	var spawner: Spawner = _forces.spawner
	var moved: Dictionary[Node3D, Vector2] = {}
	var land: WideGround = _sandbox.wide_land.ground
	var way: PackedVector2Array = _forces._patrol_of(camp.place)
	for i: int in int(90.0 / DT):
		spawner.advance(DT)
		for unit: Node3D in spawner.active_units():
			if unit.has_method(&"_physics_process"):
				unit.call(&"_physics_process", DT)
		if i % 60 > 0:
			continue
		for unit: Node3D in spawner.active_units():
			var at: Vector2 = Vector2(unit.global_position.x, unit.global_position.z)
			if not moved.has(unit):
				moved[unit] = at
			if at.distance_to(camp.place.at) < camp.place.radius:
				continue
			var off: float = INF
			for k: int in way.size() - 1:
				off = minf(off, Geometry2D.get_closest_point_to_segment(at, way[k], way[k + 1]).distance_to(at))
			assert_float(off).is_less(2.0)
			assert_float(unit.global_position.y).is_equal_approx(land.road_height(at.x, at.y), 1.5)
	assert_int(moved.size()).is_equal(12)
	var driven: int = 0
	for unit: Node3D in moved:
		driven += 1 if Vector2(unit.global_position.x, unit.global_position.z).distance_to(moved[unit]) > 200.0 else 0
	assert_int(driven).is_equal(WideForces.COLUMN)


func test_the_way_of_a_column_ends_in_its_camp() -> void:
	var seen: int = 0
	for camp: WideForces.Camp in _forces.camps:
		var way: PackedVector2Array = _forces._patrol_of(camp.place)
		if way.is_empty():
			continue
		seen += 1
		assert_float(way[0].distance_to(camp.place.at)).is_less(3.0)
		assert_float(way[-1].distance_to(camp.place.at)).is_less(3.0)
	assert_int(seen).is_greater(10)


func test_what_was_destroyed_stays_destroyed() -> void:
	var camp: WideForces.Camp = _camp_with_column()
	_forces._wake(camp)
	_forces.spawner.advance(DT)
	var depot: Node3D = null
	var before: int = _forces.spawner.active_count()
	for unit: Node3D in _forces.spawner.active_units():
		if String(_forces.spawner.group_of(unit)).ends_with("depot"):
			depot = unit
	var info: DamageInfo = DamageInfo.new(100000.0, DamageInfo.Type.BULLET, Team.Faction.BLUE)
	(depot as GroundSite).health.apply_damage(info)
	_forces._put_to_sleep(camp)
	assert_int(_forces.spawner.active_count()).is_equal(0)
	_forces._wake(camp)
	_forces.spawner.advance(DT)
	assert_int(_forces.spawner.active_count()).is_equal(before - 1)


func test_the_mission_does_not_count_them() -> void:
	var controller: MissionController = _sandbox.get_node(^"MissionController") as MissionController
	var before: int = controller.spawner.team_alive(Team.Faction.RED)
	_forces._wake(_camp_with_column())
	_forces.spawner.advance(DT)
	assert_int(_forces.spawner.active_count()).is_greater(6)
	assert_int(controller.spawner.team_alive(Team.Faction.RED)).is_equal(before)


func test_the_units_of_the_land_do_not_rename_those_of_the_mission() -> void:
	# The names take part in the order of a mission: a clash would make a mission and its replay differ.
	_forces._wake(_camp_with_column())
	for i: int in 120:
		_forces.spawner.advance(DT)
	var units: Array[Node3D] = _forces.spawner.active_units()
	assert_array(units).is_not_empty()
	for unit: Node3D in units:
		assert_bool(_forces.is_ancestor_of(unit)).is_true()
