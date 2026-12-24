# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M7-03 convoy vehicles: the Spawner places trucks and tanks of a spawn group at the start of the
## group's lane (`patrol_marker`), they drive it at the definition's speed, are LOW ground targets
## that move with them, stop at the lane end and count for an exit area; destroyed ones stop.
extends GdUnitTestSuite

const RED_TRUCK: String = "res://content/units/red_truck.tres"
const RED_TANK: String = "res://content/units/red_heavy_tank.tres"
const DT: float = 1.0 / 60.0

var _root: Node3D
var _pool: ProjectilePool
var _spawner: Spawner
var _lane: LanePath3D


func before_test() -> void:
	Rng.seed_mission(5)
	_root = auto_free(Node3D.new())
	add_child(_root)
	_pool = ProjectilePool.new()
	_pool.capacity = 16
	_root.add_child(_pool)
	_pool.set_physics_process(false)
	var start: SpawnMarker3D = SpawnMarker3D.new()
	start.marker_id = &"convoy_start"
	start.position = Vector3(0, 0, 0)
	_root.add_child(start)
	var exit_area: AreaMarker3D = AreaMarker3D.new()
	exit_area.marker_id = &"area_exit"
	exit_area.position = Vector3(-400, 0, 0)
	exit_area.radius = 60.0
	_root.add_child(exit_area)
	_lane = LanePath3D.new()
	_lane.marker_id = &"lane_convoy"
	var curve: Curve3D = Curve3D.new()
	curve.add_point(Vector3(0, 2, 0))
	curve.add_point(Vector3(-200, 2, 0))
	curve.add_point(Vector3(-200, 2, -200))
	curve.add_point(Vector3(-400, 2, -200))
	curve.add_point(Vector3(-400, 2, 0))
	_lane.curve = curve
	_root.add_child(_lane)
	_spawner = Spawner.new()
	_spawner.unit_parent = _root
	_spawner.projectile_pool = _pool
	_root.add_child(_spawner)
	_spawner.set_physics_process(false)
	_spawner.setup_markers(_root)


func _group(unit_path: String, count: int, interval_s: float, patrol: StringName) -> SpawnGroupDef:
	var group: SpawnGroupDef = SpawnGroupDef.new()
	group.id = &"convoy"
	group.unit = load(unit_path)
	group.count = count
	group.spawn_marker = &"convoy_start"
	group.patrol_marker = patrol
	group.interval_s = interval_s
	group.team = Team.Faction.RED
	return group


func _vehicles() -> Array[ConvoyVehicle]:
	var out: Array[ConvoyVehicle] = []
	for node: Node3D in _spawner.active_units():
		out.append(node as ConvoyVehicle)
	return out


func _tick(seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		_spawner.advance(DT)
		for vehicle: ConvoyVehicle in _vehicles():
			vehicle._physics_process(DT)
		_spawner.group_entered_area(&"convoy", &"area_exit")


func test_vehicles_need_a_lane() -> void:
	var group: SpawnGroupDef = _group(RED_TRUCK, 1, 0.0, &"convoy_start")
	assert_bool(_spawner.request(group)).is_false()
	assert_int(_spawner.active_count()).is_equal(0)


func test_truck_drives_the_lane_as_a_moving_ground_target() -> void:
	var group: SpawnGroupDef = _group(RED_TRUCK, 1, 0.0, &"lane_convoy")
	_spawner.prewarm([group])
	assert_bool(_spawner.request(group)).is_true()
	var truck: ConvoyVehicle = _vehicles()[0]
	assert_object(truck).is_not_null()
	assert_vector(truck.global_position).is_equal_approx(Vector3(0, 2, 0), Vector3(0.01, 0.01, 0.01))
	assert_bool(truck.combat_target.is_ground).is_true()
	assert_int(truck.combat_target.band).is_equal(AltitudeBand.Band.LOW)
	# Heading west (-X): 270 degrees in the FlightModel convention.
	assert_float(truck.yaw).is_equal_approx(270.0, 0.5)
	var speed: float = truck.definition.move_speed
	_tick(10.0)
	assert_float(truck.distance_m).is_equal_approx(speed * 10.0, 0.01)
	assert_vector(truck.combat_target.ground_pos).is_equal_approx(Vector2(-speed * 10.0, 0.0), Vector2(0.05, 0.05))
	assert_vector(truck.combat_target.velocity).is_equal_approx(Vector2(-speed, 0.0), Vector2(0.05, 0.05))
	assert_float(truck.global_position.x).is_equal_approx(truck.combat_target.ground_pos.x, 1e-3)


func test_vehicles_stop_at_the_lane_end_and_count_as_escaped() -> void:
	var group: SpawnGroupDef = _group(RED_TRUCK, 2, 5.0, &"lane_convoy")
	_spawner.prewarm([group])
	_spawner.request(group)
	assert_int(_spawner.active_count()).is_equal(1)
	_tick(5.0)
	assert_int(_spawner.active_count()).is_equal(2)
	var length: float = _lane.length()
	var speed: float = (load(RED_TRUCK) as GroundUnitDef).move_speed
	_tick(length / speed + 6.0)
	for truck: ConvoyVehicle in _vehicles():
		assert_bool(truck.arrived).is_true()
		assert_vector(truck.combat_target.ground_pos).is_equal_approx(Vector2(-400, 0), Vector2(0.05, 0.05))
		assert_vector(truck.combat_target.velocity).is_equal(Vector2.ZERO)
	assert_int(_spawner.group_entered_area(&"convoy", &"area_exit")).is_equal(2)


func test_destroyed_vehicle_stops_and_shows_rubble() -> void:
	var group: SpawnGroupDef = _group(RED_TANK, 1, 0.0, &"lane_convoy")
	_spawner.prewarm([group])
	_spawner.request(group)
	var tank: ConvoyVehicle = _vehicles()[0]
	_tick(2.0)
	tank.health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE, null))
	var stopped_at: float = tank.distance_m
	_tick(2.0)
	assert_float(tank.distance_m).is_equal(stopped_at)
	assert_bool(tank.health.is_dead()).is_true()
	assert_bool((tank.get_node(^"Rubble") as Node3D).visible).is_true()
	assert_int((tank.get_node(^"Rubble") as Node3D).get_child_count()).is_equal(1)
	assert_int(_spawner.group_alive(&"convoy")).is_equal(0)


func test_pooled_vehicle_restarts_from_the_lane_start() -> void:
	var group: SpawnGroupDef = _group(RED_TRUCK, 1, 0.0, &"lane_convoy")
	_spawner.prewarm([group])
	_spawner.request(group)
	var truck: ConvoyVehicle = _vehicles()[0]
	_tick(3.0)
	_spawner.clear()
	assert_object(truck.lane()).is_null()
	_spawner.request(group)
	assert_object(_vehicles()[0]).is_same(truck)
	assert_float(truck.distance_m).is_equal(0.0)
	assert_vector(truck.combat_target.ground_pos).is_equal_approx(Vector2.ZERO, Vector2(0.01, 0.01))
