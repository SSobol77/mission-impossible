# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Spawner (M3-04): pooling, scheduling, placement on markers, despawn, counting queries.
extends GdUnitTestSuite

const RED_FIGHTER: String = "res://content/aircraft/red_fighter_t1.tres"
const RED_AA: String = "res://content/units/red_aa_gun.tres"
const AI_PILOT: String = "res://content/ai/fighter_pilot.tres"
const DT: float = 1.0 / 60.0

var _root: Node3D
var _pool: ProjectilePool
var _session: CombatSession
var _spawner: Spawner
var _north: SpawnMarker3D
var _aa_site: SpawnMarker3D
var _area: AreaMarker3D
var _spawned: Array[StringName] = []
var _finished: Array[StringName] = []


func before_test() -> void:
	Rng.seed_mission(77)
	_root = auto_free(Node3D.new())
	add_child(_root)
	_pool = ProjectilePool.new()
	_pool.capacity = 64
	_root.add_child(_pool)
	_pool.set_physics_process(false)
	_session = CombatSession.new()
	_root.add_child(_session)
	_session.set_physics_process(false)
	_north = _marker(SpawnMarker3D.new(), &"spawn_north", Vector3(0, 0, -1000), 180.0) as SpawnMarker3D
	_north.band = AltitudeBand.Band.HIGH
	_aa_site = _marker(SpawnMarker3D.new(), &"aa_site", Vector3(300, 4, -700), 90.0) as SpawnMarker3D
	_aa_site.spread_radius = 60.0
	_area = _marker(AreaMarker3D.new(), &"area_north", Vector3(0, 0, -1000), 0.0) as AreaMarker3D
	_area.radius = 300.0
	_spawner = Spawner.new()
	_spawner.unit_parent = _root
	_spawner.projectile_pool = _pool
	_spawner.combat_session = _session
	_spawner.wreck_time_s = 3.0
	_root.add_child(_spawner)
	_spawner.set_physics_process(false)
	_spawner.setup_markers(_root)
	_spawned.clear()
	_finished.clear()
	_spawner.unit_spawned.connect(func(_unit: Node3D, group_id: StringName) -> void: _spawned.append(group_id))
	_spawner.group_finished.connect(func(group_id: StringName) -> void: _finished.append(group_id))


func _marker(node: MapMarker3D, id: StringName, at: Vector3, yaw_deg: float) -> MapMarker3D:
	node.marker_id = id
	node.position = at
	node.rotation.y = deg_to_rad(yaw_deg)
	_root.add_child(node)
	return node


func _group(id: StringName, unit_path: String, count: int, marker_id: StringName) -> SpawnGroupDef:
	var group: SpawnGroupDef = SpawnGroupDef.new()
	group.id = id
	group.unit = load(unit_path)
	group.count = count
	group.spawn_marker = marker_id
	group.team = Team.Faction.RED
	if group.is_aircraft():
		group.ai_profile = load(AI_PILOT)
	return group


func _kill(node: Node3D) -> void:
	var health: Health = node.get(&"health")
	health.apply_damage(DamageInfo.new(100000.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE, null))


func _advance(seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		_spawner.advance(DT)


func test_prewarm_parks_hidden_silent_instances_sized_by_groups() -> void:
	var fighters: SpawnGroupDef = _group(&"wave_a", RED_FIGHTER, 2, &"spawn_north")
	var more: SpawnGroupDef = _group(&"wave_b", RED_FIGHTER, 3, &"spawn_north")
	var guns: SpawnGroupDef = _group(&"aa", RED_AA, 4, &"aa_site")
	_spawner.prewarm([fighters, more, guns])
	assert_int(_spawner.instances_created).is_equal(9)
	assert_int(_spawner.pooled_count(fighters.unit)).is_equal(5)
	assert_int(_spawner.pooled_count(guns.unit)).is_equal(4)
	assert_int(_spawner.active_count()).is_equal(0)
	assert_int(_pool.target_count()).is_equal(0)
	for child: Node in _root.get_children():
		if child is Aircraft or child is AaGun:
			var unit: Node3D = child
			assert_bool(unit.visible).is_false()
			assert_int(unit.process_mode).is_equal(Node.PROCESS_MODE_DISABLED)
			assert_bool(unit.get(&"active")).is_false()
		if child is Aircraft:
			var shared: AircraftDef = load(RED_FIGHTER)
			assert_float((child as Aircraft).definition.max_speed).is_less(shared.max_speed)
	# A second prewarm with the same groups creates nothing new.
	_spawner.prewarm([fighters, more, guns])
	assert_int(_spawner.instances_created).is_equal(9)


func test_request_without_delay_spawns_all_on_marker_slots() -> void:
	var group: SpawnGroupDef = _group(&"wave", RED_FIGHTER, 3, &"spawn_north")
	_spawner.prewarm([group])
	assert_bool(_spawner.request(group)).is_true()
	assert_int(_spawner.group_spawned(&"wave")).is_equal(3)
	assert_int(_spawner.group_alive(&"wave")).is_equal(3)
	assert_int(_spawner.pending_requests()).is_equal(0)
	assert_array(_finished).contains_exactly([&"wave"])
	assert_int(_pool.target_count()).is_equal(3)
	assert_int(_spawner.pool_misses).is_equal(0)
	var index: int = 0
	for node: Node3D in _spawner.active_units():
		var aircraft: Aircraft = node
		assert_bool(aircraft.visible).is_true()
		assert_bool(aircraft.active).is_true()
		var expected: Vector2 = _north.slot_position(index, 3)
		assert_vector(Vector2(aircraft.flight.position.x, aircraft.flight.position.z)).is_equal_approx(
			expected, Vector2(0.01, 0.01)
		)
		assert_float(aircraft.flight.heading).is_equal_approx(_north.heading(), 0.01)
		assert_int(aircraft.flight.band).is_equal(AltitudeBand.Band.HIGH)
		var ai: AiInputSource = aircraft.input_source as AiInputSource
		assert_object(ai).is_not_null()
		assert_object(ai.profile).is_same(group.ai_profile)
		index += 1


func test_delay_and_interval_schedule_units_in_gameplay_time() -> void:
	var group: SpawnGroupDef = _group(&"late", RED_FIGHTER, 3, &"spawn_north")
	group.delay_s = 2.0
	group.interval_s = 1.0
	_spawner.prewarm([group])
	_spawner.request(group)
	assert_int(_spawner.group_spawned(&"late")).is_equal(0)
	_advance(1.9)
	assert_int(_spawner.group_spawned(&"late")).is_equal(0)
	_advance(0.15)
	assert_int(_spawner.group_spawned(&"late")).is_equal(1)
	_advance(1.0)
	assert_int(_spawner.group_spawned(&"late")).is_equal(2)
	assert_array(_finished).is_empty()
	_advance(1.0)
	assert_int(_spawner.group_spawned(&"late")).is_equal(3)
	assert_array(_finished).contains_exactly([&"late"])
	assert_array(_spawned).contains_exactly([&"late", &"late", &"late"])
	_advance(5.0)
	assert_int(_spawner.group_spawned(&"late")).is_equal(3)


func test_destroyed_aircraft_returns_to_pool_and_is_reused_fresh() -> void:
	var group: SpawnGroupDef = _group(&"wave", RED_FIGHTER, 1, &"spawn_north")
	_spawner.prewarm([group])
	_spawner.request(group)
	var first: Aircraft = _spawner.active_units()[0]
	first.primary_gun.refill()
	_kill(first)
	assert_int(_spawner.group_alive(&"wave")).is_equal(0)
	assert_int(_spawner.active_count()).is_equal(1)
	_advance(2.9)
	assert_int(_spawner.active_count()).is_equal(1)
	_advance(0.2)
	# Wreck time over: back in the pool, no longer a target, counts kept.
	assert_int(_spawner.active_count()).is_equal(0)
	assert_int(_spawner.pooled_count(group.unit)).is_equal(1)
	assert_int(_pool.target_count()).is_equal(0)
	assert_bool(first.visible).is_false()
	assert_int(_spawner.group_spawned(&"wave")).is_equal(1)
	# The next request reuses the same instance, alive at full HP.
	_spawner.request(group)
	assert_int(_spawner.instances_created).is_equal(1)
	assert_object(_spawner.active_units()[0]).is_same(first)
	assert_bool(first.is_destroyed()).is_false()
	assert_float(first.health.hp).is_equal(first.health.max_hp)
	assert_int(_spawner.group_spawned(&"wave")).is_equal(2)
	assert_int(_spawner.group_alive(&"wave")).is_equal(1)


func test_destroyed_ground_unit_stays_as_rubble_and_counts_for_its_marker() -> void:
	var group: SpawnGroupDef = _group(&"aa", RED_AA, 2, &"aa_site")
	_spawner.prewarm([group])
	_spawner.request(group)
	assert_int(_spawner.marker_units_total(&"aa_site")).is_equal(2)
	assert_int(_spawner.marker_units_alive(&"aa_site")).is_equal(2)
	var gun: AaGun = _spawner.active_units()[1]
	assert_vector(gun.global_position).is_equal_approx(
		Vector3(_aa_site.slot_position(1, 2).x, 4.0, _aa_site.slot_position(1, 2).y), Vector3(0.01, 0.01, 0.01)
	)
	assert_float(gun.yaw).is_equal_approx(_aa_site.heading(), 0.01)
	assert_vector(gun.combat_target.ground_pos).is_equal_approx(_aa_site.slot_position(1, 2), Vector2(0.01, 0.01))
	_kill(gun)
	_advance(10.0)
	assert_int(_spawner.marker_units_total(&"aa_site")).is_equal(2)
	assert_int(_spawner.marker_units_alive(&"aa_site")).is_equal(1)
	# Rubble stays: the unit is not despawned.
	assert_int(_spawner.active_count()).is_equal(2)
	assert_bool(gun.visible).is_true()


func test_empty_pool_instantiates_and_counts_a_miss() -> void:
	var group: SpawnGroupDef = _group(&"aa", RED_AA, 2, &"aa_site")
	var small: SpawnGroupDef = _group(&"aa", RED_AA, 1, &"aa_site")
	_spawner.prewarm([small])
	_spawner.request(group)
	assert_int(_spawner.group_spawned(&"aa")).is_equal(2)
	assert_int(_spawner.pool_misses).is_equal(1)
	assert_int(_spawner.instances_created).is_equal(2)


func test_team_and_area_queries() -> void:
	var fighters: SpawnGroupDef = _group(&"wave", RED_FIGHTER, 2, &"spawn_north")
	var guns: SpawnGroupDef = _group(&"aa", RED_AA, 2, &"aa_site")
	_spawner.prewarm([fighters, guns])
	_spawner.request(fighters)
	_spawner.request(guns)
	assert_int(_spawner.team_alive(Team.Faction.RED)).is_equal(4)
	assert_int(_spawner.team_alive(Team.Faction.RED, &"aa")).is_equal(2)
	assert_int(_spawner.team_alive(Team.Faction.BLUE)).is_equal(0)
	assert_int(_spawner.units_in_area(&"area_north")).is_equal(2)
	assert_int(_spawner.units_in_area(&"area_north", Team.Faction.BLUE)).is_equal(0)
	assert_int(_spawner.group_alive_in_area(&"wave", &"area_north")).is_equal(2)
	assert_int(_spawner.group_alive_in_area(&"aa", &"area_north")).is_equal(0)
	_kill(_spawner.active_units()[0])
	assert_int(_spawner.group_alive_in_area(&"wave", &"area_north")).is_equal(1)
	assert_int(_spawner.team_alive(Team.Faction.RED)).is_equal(3)


func test_group_entered_area_counts_distinct_units_also_after_death() -> void:
	var fighters: SpawnGroupDef = _group(&"wave", RED_FIGHTER, 3, &"spawn_north")
	_spawner.prewarm([fighters])
	_spawner.request(fighters)
	var units: Array[Node3D] = _spawner.active_units()
	var outside: Aircraft = units[2] as Aircraft
	outside.place(Vector2(2000, 2000), 0.0, AltitudeBand.Band.HIGH)
	# Two units start inside; repeated queries do not count them twice.
	assert_int(_spawner.group_entered_area(&"wave", &"area_north")).is_equal(2)
	assert_int(_spawner.group_entered_area(&"wave", &"area_north")).is_equal(2)
	_kill(units[0])
	assert_int(_spawner.group_entered_area(&"wave", &"area_north")).is_equal(2)
	assert_int(_spawner.group_alive_in_area(&"wave", &"area_north")).is_equal(1)
	# The third unit flies in later.
	outside.place(Vector2(0, -1000), 0.0, AltitudeBand.Band.HIGH)
	assert_int(_spawner.group_entered_area(&"wave", &"area_north")).is_equal(3)
	assert_int(_spawner.group_entered_area(&"aa", &"area_north")).is_equal(0)
	_spawner.clear()
	assert_int(_spawner.group_entered_area(&"wave", &"area_north")).is_equal(0)


func test_patrol_marker_sets_the_ai_patrol_centre() -> void:
	var fighters: SpawnGroupDef = _group(&"wave", RED_FIGHTER, 1, &"spawn_north")
	fighters.patrol_marker = &"aa_site"
	var plain: SpawnGroupDef = _group(&"plain", RED_FIGHTER, 1, &"spawn_north")
	_spawner.ai_patrol_center = Vector2(-50, 50)
	_spawner.prewarm([fighters, plain])
	_spawner.request(fighters)
	_spawner.request(plain)
	var units: Array[Node3D] = _spawner.active_units()
	var first: AiInputSource = (units[0] as Aircraft).input_source as AiInputSource
	var second: AiInputSource = (units[1] as Aircraft).input_source as AiInputSource
	assert_vector(first.patrol_center).is_equal_approx(Vector2(300, -700), Vector2(0.01, 0.01))
	assert_vector(second.patrol_center).is_equal_approx(Vector2(-50, 50), Vector2(0.01, 0.01))
	assert_bool(fighters.referenced_markers().has(&"aa_site")).is_true()


func test_hunters_go_for_their_group_before_a_nearer_enemy() -> void:
	# M8-58: interceptors of an escort mission attack the bombers and leave a nearer escort alone.
	var escort: SpawnGroupDef = _group(&"escort", "res://content/aircraft/blue_fighter_t1.tres", 1, &"near")
	var bombers: SpawnGroupDef = _group(&"bombers", "res://content/aircraft/blue_bomber_t1.tres", 2, &"far")
	var hunters: SpawnGroupDef = _group(&"hunters", RED_FIGHTER, 1, &"spawn_north")
	escort.team = Team.Faction.BLUE
	bombers.team = Team.Faction.BLUE
	hunters.hunts_group = &"bombers"
	_marker(SpawnMarker3D.new(), &"near", Vector3(0, 0, -800), 0.0)
	_marker(SpawnMarker3D.new(), &"far", Vector3(0, 0, -500), 0.0)
	_spawner.setup_markers(_root)
	var groups: Array[SpawnGroupDef] = [escort, bombers, hunters]
	_spawner.prewarm(groups)
	for group: SpawnGroupDef in groups:
		_spawner.request(group)
	_advance(0.1)
	var prey: Array[CombatTarget] = _spawner.living_targets(&"bombers")
	assert_int(prey.size()).is_equal(2)
	var hunter: Aircraft = null
	for unit: Node3D in _spawner.active_units():
		if _spawner.group_of(unit) == &"hunters":
			hunter = unit as Aircraft
	var pilot: AiInputSource = hunter.input_source as AiInputSource
	assert_bool(prey.has(pilot._select_target())).is_true()
	# With the bombers gone the hunter fights whoever is left.
	for unit: Node3D in _spawner.active_units():
		if _spawner.group_of(unit) == &"bombers":
			var hit: DamageInfo = DamageInfo.new(100000.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.RED, null)
			(unit as Aircraft).health.apply_damage(hit)
	assert_array(_spawner.living_targets(&"bombers")).is_empty()
	assert_object(pilot._nearest_prey(Vector2.ZERO, INF)).is_null()


func test_hunters_see_new_prey_only_inside_the_plain_detection_range() -> void:
	# The preference must not work as a better radar: 1.25 x range holds a target, it never finds one.
	var bombers: SpawnGroupDef = _group(&"bombers", "res://content/aircraft/blue_bomber_t1.tres", 2, &"far")
	var hunters: SpawnGroupDef = _group(&"hunters", RED_FIGHTER, 1, &"spawn_north")
	bombers.team = Team.Faction.BLUE
	hunters.hunts_group = &"bombers"
	_marker(SpawnMarker3D.new(), &"far", Vector3(0, 0, -500), 0.0)
	_spawner.setup_markers(_root)
	var groups: Array[SpawnGroupDef] = [bombers, hunters]
	_spawner.prewarm(groups)
	for group: SpawnGroupDef in groups:
		_spawner.request(group)
	var prey: Array[CombatTarget] = _spawner.living_targets(&"bombers")
	var pilot: AiInputSource
	for unit: Node3D in _spawner.active_units():
		if _spawner.group_of(unit) == &"hunters":
			pilot = (unit as Aircraft).input_source as AiInputSource
	pilot.target = null
	prey[0].ground_pos = Vector2(1100.0, 0.0)
	prey[1].ground_pos = Vector2(1240.0, 0.0)
	assert_object(pilot._nearest_prey(Vector2.ZERO, 1000.0)).is_null()
	prey[0].ground_pos = Vector2(990.0, 0.0)
	assert_object(pilot._nearest_prey(Vector2.ZERO, 1000.0)).is_same(prey[0])
	pilot.target = prey[0]
	prey[0].ground_pos = Vector2(1240.0, 0.0)
	assert_object(pilot._nearest_prey(Vector2.ZERO, 1000.0)).is_same(prey[0])
	# Lost behind 1.25 x range; the other bomber is taken once it is inside the plain range.
	prey[0].ground_pos = Vector2(1260.0, 0.0)
	assert_object(pilot._nearest_prey(Vector2.ZERO, 1000.0)).is_null()
	prey[1].ground_pos = Vector2(900.0, 0.0)
	assert_object(pilot._nearest_prey(Vector2.ZERO, 1000.0)).is_same(prey[1])


func test_deaths_are_reported_to_the_combat_session() -> void:
	var group: SpawnGroupDef = _group(&"aa", RED_AA, 1, &"aa_site")
	_spawner.prewarm([group])
	_spawner.request(group)
	_kill(_spawner.active_units()[0])
	assert_int(_session.kill_feed.size()).is_equal(1)
	assert_str(_session.kill_feed[0]).is_equal("environment>red_aa_gun")


func test_clear_parks_everything_and_resets_counts() -> void:
	var group: SpawnGroupDef = _group(&"wave", RED_FIGHTER, 2, &"spawn_north")
	group.interval_s = 5.0
	_spawner.prewarm([group])
	_spawner.request(group)
	_spawner.clear()
	assert_int(_spawner.active_count()).is_equal(0)
	assert_int(_spawner.pending_requests()).is_equal(0)
	assert_int(_spawner.group_spawned(&"wave")).is_equal(0)
	assert_int(_spawner.pooled_count(group.unit)).is_equal(2)
	assert_int(_pool.target_count()).is_equal(0)


func test_hornets_fly_the_drone_pilot_and_other_drones_the_ai() -> void:
	var hornets: SpawnGroupDef = _group(&"hornets", "res://content/units/drones/red_hornet.tres", 3, &"spawn_north")
	var watcher: SpawnGroupDef = _group(&"watcher", "res://content/units/drones/red_watcher.tres", 1, &"spawn_north")
	_spawner.prewarm([hornets, watcher] as Array[SpawnGroupDef])
	assert_bool(_spawner.request(hornets)).is_true()
	assert_bool(_spawner.request(watcher)).is_true()
	var pilots: Dictionary[StringName, Array] = {&"hornets": [], &"watcher": []}
	for unit: Node3D in _spawner.active_units():
		var aircraft: Aircraft = unit as Aircraft
		pilots[_spawner.group_of(unit)].append(aircraft.input_source)
		assert_object(aircraft.drone).is_not_null()
		assert_object(aircraft.combat_target.drone).is_same(aircraft.definition.drone)
	assert_int(pilots[&"hornets"].size()).is_equal(3)
	for source: InputSource in pilots[&"hornets"]:
		assert_bool(source is DroneInputSource).is_true()
	assert_bool(pilots[&"watcher"][0] is AiInputSource).is_true()
	assert_int(_spawner.pool_misses).is_equal(0)
