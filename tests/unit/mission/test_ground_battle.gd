# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Lane ground battle (M4-04): stalemate of a symmetric battle over 20 seeds, determinism, capture by
## presence, rock-paper-scissors, unit cap, truck losses, aircraft damage path and presentation.
extends GdUnitTestSuite

const BATTLE: String = "res://content/ground/battle_standard.tres"
const BLUE_TANK: String = "res://content/units/blue_light_tank.tres"
const RED_TANK: String = "res://content/units/red_heavy_tank.tres"
const BLUE_TRUCK: String = "res://content/units/blue_truck.tres"
const DT: float = 1.0 / 60.0
const LANE_X: Array[float] = [-300.0, 300.0]


func _symmetric_def() -> GroundBattleDef:
	var def: GroundBattleDef = (load(BATTLE) as GroundBattleDef).duplicate()
	def.red_wave = def.blue_wave.duplicate()
	return def


## Two mirrored lanes from z = +1200 (Blue) to z = -1200 (Red), each with a Blue home point, a
## neutral middle point and a Red home point.
func _battle(def: GroundBattleDef, battle_seed: int, with_points: bool = true, managed: bool = true) -> GroundBattle:
	var gb: GroundBattle = GroundBattle.new()
	if managed:
		auto_free(gb)
	add_child(gb)
	gb.setup(def, battle_seed)
	for x: float in LANE_X:
		gb.add_lane(PackedVector3Array([Vector3(x, 0, 1200), Vector3(x * 0.5, 0, 0), Vector3(x, 0, -1200)]))
	if with_points:
		for lane: int in LANE_X.size():
			var x: float = LANE_X[lane]
			gb.add_capture_point(Vector3(x, 0, 900), 80.0, 20.0, Team.Faction.BLUE, lane)
			gb.add_capture_point(Vector3(x * 0.5, 0, 0), 80.0, 20.0, Team.Faction.NEUTRAL, lane)
			gb.add_capture_point(Vector3(x, 0, -900), 80.0, 20.0, Team.Faction.RED, lane)
	return gb


func _run(gb: GroundBattle, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		gb.step(DT)


func test_symmetric_battle_is_a_stalemate_over_20_seeds() -> void:
	var def: GroundBattleDef = _symmetric_def()
	var averages: PackedFloat32Array = PackedFloat32Array()
	for s: int in 20:
		var gb: GroundBattle = _battle(def, 1000 + s, true, false)
		gb.start()
		var sum: float = 0.0
		var samples: int = 0
		for _second: int in 300:
			gb.step(1.0)
			sum += gb.front_balance()
			samples += 1
			# Unit cap holds throughout.
			assert_int(gb.unit_count(Team.Faction.BLUE)).is_less_equal(def.max_units_per_side)
			assert_int(gb.unit_count(Team.Faction.RED)).is_less_equal(def.max_units_per_side)
		var average: float = sum / float(samples)
		averages.append(average)
		# Stalemate ±10 %: the time-averaged front over 5 min stays within 0.4..0.6 for every seed.
		assert_float(average).override_failure_message("seed %d: front %.3f" % [1000 + s, average]).is_between(0.4, 0.6)
		gb.free()
	var mean: float = 0.0
	for a: float in averages:
		mean += a / float(averages.size())
	assert_float(mean).is_between(0.45, 0.55)


func test_battle_is_deterministic_per_seed() -> void:
	var def: GroundBattleDef = _symmetric_def()
	var states: Array[String] = []
	for _run_index: int in 2:
		var gb: GroundBattle = _battle(def, 77, true, false)
		gb.start()
		_run(gb, 90.0)
		var state: String = "%d/%d" % [gb.unit_count(Team.Faction.BLUE), gb.unit_count(Team.Faction.RED)]
		for i: int in gb.point_count():
			state += "|%.3f" % gb.control(i)
		for slot: int in gb.active_slots():
			state += "|%d:%.2f" % [slot, gb.slot_health(slot).hp]
		states.append(state)
		gb.free()
	assert_str(states[0]).is_equal(states[1])


func test_presence_captures_a_neutral_point_in_capture_time() -> void:
	var gb: GroundBattle = _battle(_symmetric_def(), 1)
	var changes: Array[int] = []
	gb.point_owner_changed.connect(func(index: int, team: Team.Faction) -> void: changes.append(index * 10 + team))
	gb.start(false)
	var mid: float = gb._cp_dist[1]
	assert_int(gb.spawn_unit(load(BLUE_TANK) as GroundUnitDef, Team.Faction.BLUE, 0, mid)).is_greater_equal(0)
	_run(gb, 10.0)
	assert_float(gb.control(1)).is_equal_approx(50.0, 1.0)
	assert_int(gb.owner_of(1)).is_equal(Team.Faction.NEUTRAL)
	_run(gb, 10.5)
	assert_float(gb.ownership(1, Team.Faction.BLUE)).is_equal(100.0)
	assert_int(gb.owner_of(1)).is_equal(Team.Faction.BLUE)
	assert_array(changes).contains([1 * 10 + Team.Faction.BLUE])


func test_contested_point_does_not_change() -> void:
	var gb: GroundBattle = _battle(_symmetric_def(), 2)
	gb.start(false)
	var mid: float = gb._cp_dist[1]
	var truck: GroundUnitDef = load(BLUE_TRUCK)
	gb.spawn_unit(truck, Team.Faction.BLUE, 0, mid)
	gb.spawn_unit(truck, Team.Faction.RED, 0, mid)
	_run(gb, 5.0)
	assert_float(gb.control(1)).is_equal(0.0)


func test_tanks_beat_trucks() -> void:
	var gb: GroundBattle = _battle(_symmetric_def(), 3, false)
	gb.start(false)
	var destroyed: Array[int] = []
	gb.unit_destroyed.connect(
		func(_slot: int, team: Team.Faction, kind: GroundUnitDef.Kind) -> void: destroyed.append(team * 10 + kind)
	)
	var tank: GroundUnitDef = load(RED_TANK)
	tank = tank.duplicate()
	tank.ground_accuracy = 1.0
	gb.spawn_unit(tank, Team.Faction.RED, 0, 1300.0)
	gb.spawn_unit(load(BLUE_TRUCK) as GroundUnitDef, Team.Faction.BLUE, 0, 1100.0)
	_run(gb, tank.reaction_time + tank.ground_fire_interval_s + 0.2)
	# 48 × 2.0 (tank vs truck) × (1 ± 0.15) > 40 HP: one shot.
	assert_array(destroyed).is_equal([Team.Faction.BLUE * 10 + GroundUnitDef.Kind.TRUCK])
	assert_int(gb.unit_count(Team.Faction.BLUE)).is_equal(0)


func test_units_advance_along_their_lane_and_hold_enemy_points() -> void:
	var gb: GroundBattle = _battle(_symmetric_def(), 4)
	gb.start(false)
	var slot: int = gb.spawn_unit(load(BLUE_TANK) as GroundUnitDef, Team.Faction.BLUE, 0, 0.0)
	var start: Vector3 = gb.slot_position(slot)
	_run(gb, 5.0)
	assert_float(gb.slot_position(slot).z).is_less(start.z - 30.0)
	# It stops at the neutral middle point until it owns it, then moves on to the Red home point.
	_run(gb, 335.0)
	assert_int(gb.owner_of(1)).is_equal(Team.Faction.BLUE)
	assert_int(gb.owner_of(2)).is_equal(Team.Faction.BLUE)


func test_unit_cap_and_slot_reuse() -> void:
	var def: GroundBattleDef = _symmetric_def()
	def.max_units_per_side = 3
	var gb: GroundBattle = _battle(def, 5, false)
	gb.start(false)
	var tank: GroundUnitDef = load(BLUE_TANK)
	for i: int in 3:
		assert_int(gb.spawn_unit(tank, Team.Faction.BLUE, 0, float(i))).is_greater_equal(0)
	assert_int(gb.spawn_unit(tank, Team.Faction.BLUE, 0, 5.0)).is_equal(-1)
	assert_int(gb.spawn_unit(tank, Team.Faction.RED, 0, 2000.0)).is_greater_equal(0)
	var victim: int = gb.active_slots()[0]
	gb.slot_health(victim).apply_damage(DamageInfo.new(10000.0, DamageInfo.Type.MISSILE, Team.Faction.RED))
	gb.step(1.0 / 20.0)
	assert_int(gb.unit_count(Team.Faction.BLUE)).is_equal(2)
	assert_int(gb.spawn_unit(tank, Team.Faction.BLUE, 0, 0.0)).is_equal(victim)


func test_truck_loss_delays_next_wave() -> void:
	var def: GroundBattleDef = _symmetric_def()
	var gb: GroundBattle = _battle(def, 6, false)
	gb.start()
	var before: float = gb._next_wave_s[Team.Faction.BLUE]
	for slot: int in gb.active_slots():
		if gb.slot_team(slot) == Team.Faction.BLUE and gb.slot_def(slot).kind == GroundUnitDef.Kind.TRUCK:
			gb.slot_health(slot).apply_damage(DamageInfo.new(1000.0, DamageInfo.Type.BULLET, Team.Faction.RED))
			break
	gb.step(1.0 / 20.0)
	assert_float(gb._next_wave_s[Team.Faction.BLUE]).is_equal_approx(before + def.truck_loss_delay_s, 0.001)


func test_aircraft_weapons_reach_ground_units_through_the_pool() -> void:
	var pool: ProjectilePool = auto_free(ProjectilePool.new())
	add_child(pool)
	pool.set_physics_process(false)
	var gb: GroundBattle = auto_free(GroundBattle.new())
	gb.projectile_pool = pool
	add_child(gb)
	gb.setup(_symmetric_def(), 7)
	gb.add_lane(PackedVector3Array([Vector3(0, 0, 500), Vector3(0, 0, -500)]))
	gb.start()
	var count: int = gb.unit_count(Team.Faction.BLUE) + gb.unit_count(Team.Faction.RED)
	assert_int(pool.target_count()).is_equal(count)
	var slot: int = gb.active_slots()[0]
	var target: CombatTarget = gb.slot_combat_target(slot)
	assert_bool(target.is_ground).is_true()
	assert_int(target.band).is_equal(AltitudeBand.Band.LOW)
	target.health.apply_damage(DamageInfo.new(10000.0, DamageInfo.Type.MISSILE, Team.Faction.RED))
	target.health.apply_damage(DamageInfo.new(10000.0, DamageInfo.Type.MISSILE, Team.Faction.BLUE))
	gb.step(1.0 / 20.0)
	assert_int(pool.target_count()).is_equal(gb.unit_count(Team.Faction.BLUE) + gb.unit_count(Team.Faction.RED))
	assert_bool(pool.targets().has(target)).is_false()


func test_bind_markers_builds_lanes_and_points() -> void:
	var root: Node3D = auto_free(Node3D.new())
	add_child(root)
	var lane: LanePath3D = LanePath3D.new()
	lane.marker_id = &"lane_main"
	lane.curve = Curve3D.new()
	lane.curve.add_point(Vector3(0, 0, 800))
	lane.curve.add_point(Vector3(0, 0, -800))
	root.add_child(lane)
	var other: LanePath3D = LanePath3D.new()
	other.marker_id = &"lane_convoy"
	other.curve = Curve3D.new()
	other.curve.add_point(Vector3(2000, 0, 0))
	other.curve.add_point(Vector3(2000, 0, -100))
	root.add_child(other)
	var near: CapturePoint3D = CapturePoint3D.new()
	near.marker_id = &"cp_mid"
	near.radius = 90.0
	near.position = Vector3(40, 0, 0)
	root.add_child(near)
	var far: CapturePoint3D = CapturePoint3D.new()
	far.marker_id = &"cp_far"
	far.position = Vector3(900, 0, 0)
	root.add_child(far)
	var gb: GroundBattle = auto_free(GroundBattle.new())
	add_child(gb)
	gb.setup(_symmetric_def(), 8)
	assert_int(gb.bind_markers(root, [&"lane_main"])).is_equal(1)
	assert_int(gb.lane_count()).is_equal(1)
	assert_int(gb.point_count()).is_equal(1)
	assert_float(gb._cp_dist[0]).is_equal_approx(800.0, 1.0)
	assert_float(gb.lane_length(0)).is_equal_approx(1600.0, 1.0)
	# Points keep their marker id (HoldPoint objectives, M4-09); unbound or unknown ids give -1.
	assert_int(gb.point_index(&"cp_mid")).is_equal(0)
	assert_int(gb.point_index(&"cp_far")).is_equal(-1)
	assert_int(gb.point_index(&"")).is_equal(-1)


func test_view_draws_and_culls_units() -> void:
	var gb: GroundBattle = _battle(_symmetric_def(), 9, false)
	gb.start()
	var view: GroundBattleView = auto_free(GroundBattleView.new())
	add_child(view)
	view.set_process(false)
	view.bind(gb)
	view.refresh(1.0, Vector3.INF)
	assert_int(view.drawn_count).is_equal(gb.active_slots().size())
	# Blue starts at z = +1200, Red at z = -1200: an eye far behind Blue sees only Blue.
	gb.definition.draw_distance_m = 800.0
	view.refresh(1.0, Vector3(0, 100, 1600))
	assert_int(view.drawn_count).is_equal(gb.unit_count(Team.Faction.BLUE))


func test_view_draws_faction_models_and_falls_back_to_boxes() -> void:
	var gb: GroundBattle = _battle(load(BATTLE) as GroundBattleDef, 3, false)
	var view: GroundBattleView = auto_free(GroundBattleView.new())
	add_child(view)
	view.set_process(false)
	view.bind(gb)
	# Standard content: every layer draws its side's model (M4-07), baked into one mesh, on the ground.
	for layer_name: String in ["Blue_Tank", "Blue_Truck", "Red_Tank", "Red_Truck"]:
		var layer: MultiMeshInstance3D = view.get_node(layer_name) as MultiMeshInstance3D
		assert_object(layer.multimesh.mesh).is_instanceof(ArrayMesh)
		assert_float(layer.multimesh.mesh.get_aabb().position.y).is_equal_approx(0.0, 0.06)
	var red_tank: Mesh = (view.get_node("Red_Tank") as MultiMeshInstance3D).multimesh.mesh
	var blue_tank: Mesh = (view.get_node("Blue_Tank") as MultiMeshInstance3D).multimesh.mesh
	# Heavy tank with its long gun is longer than the light tank; both keep the palette material.
	assert_float(red_tank.get_aabb().size.z).is_greater(blue_tank.get_aabb().size.z + 1.0)
	assert_object(red_tank.surface_get_material(0)).is_not_null()
	# A unit without a model is drawn as a box hull lifted to stand on the ground.
	var def: GroundBattleDef = (load(BATTLE) as GroundBattleDef).duplicate()
	var bare: GroundUnitDef = (load(BLUE_TANK) as GroundUnitDef).duplicate()
	bare.model = null
	var bare_wave: Array[GroundUnitDef] = [bare]
	def.blue_wave = bare_wave
	var gb2: GroundBattle = _battle(def, 3, false)
	gb2.start()
	view.bind(gb2)
	assert_object((view.get_node("Blue_Tank") as MultiMeshInstance3D).multimesh.mesh).is_instanceof(BoxMesh)
	# (Instance transforms are not readable under the headless dummy renderer; check the lift.)
	assert_float(view.layer_lift(Team.Faction.BLUE, bare)).is_equal_approx(
		GroundBattleView.HULL_SIZE[GroundUnitDef.Kind.TANK].y * 0.5, 0.001
	)
	assert_float(view.layer_lift(Team.Faction.RED, load(RED_TANK) as GroundUnitDef)).is_equal(0.0)


func test_view_draws_every_unit_type_of_a_wave_with_its_own_model() -> void:
	# M8-59: heavy tanks and armoured carriers are both of the kind TANK and fight in one wave.
	var gb: GroundBattle = _battle(load("res://content/ground/battle_beach.tres") as GroundBattleDef, 3, false)
	gb.start()
	var view: GroundBattleView = auto_free(GroundBattleView.new())
	add_child(view)
	view.set_process(false)
	view.bind(gb)
	view.refresh(1.0, Vector3.INF)
	assert_int(view.drawn_count).is_equal(gb.active_slots().size())
	var tank: GroundUnitDef = load("res://content/units/red_beach_tank.tres") as GroundUnitDef
	var carrier: GroundUnitDef = load("res://content/units/red_apc.tres") as GroundUnitDef
	var waves: int = gb.lane_count() * gb.definition.initial_waves
	assert_int(view.drawn_of(Team.Faction.RED, tank)).is_equal(waves)
	assert_int(view.drawn_of(Team.Faction.RED, carrier)).is_equal(2 * waves)
	var first: Mesh = (view.get_node("Red_Tank") as MultiMeshInstance3D).multimesh.mesh
	var second: Mesh = (view.get_node("Red_Tank2") as MultiMeshInstance3D).multimesh.mesh
	assert_vector(first.get_aabb().size).is_not_equal(second.get_aabb().size)


func test_view_shows_every_model_of_a_type_and_lighter_ones_far_away() -> void:
	# M8-65: a column of one unit type consists of different vehicles.
	var gb: GroundBattle = _battle(_symmetric_def(), 9, false)
	gb.start(false)
	var tank: GroundUnitDef = load(RED_TANK) as GroundUnitDef
	assert_int(tank.look_count()).is_equal(7)
	assert_object(tank.model_of(7)).is_same(tank.model)
	gb.definition.red_wave = [tank]
	for i: int in tank.look_count():
		assert_int(gb.spawn_unit(tank, Team.Faction.RED, 0, 1000.0 + 20.0 * i)).is_greater_equal(0)
	var view: GroundBattleView = auto_free(GroundBattleView.new())
	add_child(view)
	view.set_process(false)
	view.bind(gb)
	var eye: Vector3 = gb.slot_position(gb.active_slots()[2]) + Vector3.UP * 50.0
	for far: bool in [false, true]:
		view.refresh(1.0, eye + Vector3.UP * (GroundBattleView.FAR_M if far else 0.0))
		assert_int(view.drawn_of(Team.Faction.RED, tank)).is_equal(7)
		for look: int in tank.look_count():
			var title: String = "Red_Tank" + ("" if look == 0 else "_%d" % (look + 1))
			var near_layer: MultiMesh = (view.get_node(title) as MultiMeshInstance3D).multimesh
			var far_layer: MultiMesh = (view.get_node(title + "_Far") as MultiMeshInstance3D).multimesh
			assert_int(near_layer.visible_instance_count).is_equal(0 if far else 1)
			assert_int(far_layer.visible_instance_count).is_equal(1 if far else 0)
			assert_object(near_layer.mesh.surface_get_material(0)).is_same(VehiclePaint.RED)


func test_definitions_validate() -> void:
	assert_array((load(BATTLE) as GroundBattleDef).validate()).is_empty()
	for path: String in [BLUE_TANK, RED_TANK, BLUE_TRUCK]:
		assert_array((load(path) as GroundUnitDef).validate()).is_empty()
	var bad: GroundBattleDef = (load(BATTLE) as GroundBattleDef).duplicate()
	var aa_only: Array[GroundUnitDef] = [load("res://content/units/red_aa_gun.tres") as GroundUnitDef]
	bad.red_wave = aa_only
	assert_str(", ".join(bad.validate())).contains("not a lane unit")
	var tank: GroundUnitDef = (load(BLUE_TANK) as GroundUnitDef).duplicate()
	tank.ground_damage = 0.0
	tank.move_speed = 0.0
	var errors: String = ", ".join(tank.validate())
	assert_str(errors).contains("tank needs ground_damage")
	assert_str(errors).contains("lane unit needs move_speed")


func test_external_death_is_reaped_before_any_unit_actions() -> void:
	var gb: GroundBattle = _battle(_symmetric_def(), 13, false)
	gb.start(false)
	var a: int = gb.spawn_unit(load(BLUE_TANK) as GroundUnitDef, Team.Faction.BLUE, 0, 100.0)
	var b: int = gb.spawn_unit(load(RED_TANK) as GroundUnitDef, Team.Faction.RED, 0, 105.0)
	gb._reload[a] = 0.0
	var before: float = gb.slot_health(b).hp
	gb.slot_health(a).apply_damage(DamageInfo.new(10000.0, DamageInfo.Type.BULLET, Team.Faction.RED))
	_run(gb, 0.1)
	assert_float(gb._reload[a]).is_equal(0.0)
	assert_float(gb.slot_health(b).hp).is_equal(before)


func test_offset_and_tangent_points_can_be_captured() -> void:
	for offset: float in [39.0, 40.0]:
		var gb: GroundBattle = _battle(_symmetric_def(), 7, false)
		var lane: int = gb.add_lane(PackedVector3Array([Vector3.ZERO, Vector3(200, 0, 0)]))
		var point: int = gb.add_capture_point(Vector3(100, 0, offset), 40.0, 1.0, Team.Faction.NEUTRAL, lane)
		gb.start(false)
		var start: float = 81.0 if offset < 40.0 else 99.95
		gb.spawn_unit(load(BLUE_TANK) as GroundUnitDef, Team.Faction.BLUE, lane, start)
		_run(gb, 5.0)
		assert_int(gb.owner_of(point)).is_equal(Team.Faction.BLUE)


## Guns aim at the ground a lane unit stands on, not at height 0 (M8-36). Below 0 rounds would fall short.
func test_lane_units_stand_at_the_height_of_their_lane() -> void:
	var gb: GroundBattle = auto_free(GroundBattle.new())
	add_child(gb)
	gb.setup(load(BATTLE) as GroundBattleDef, 7)
	var hill: int = gb.add_lane(PackedVector3Array([Vector3(0, 30, 500), Vector3(0, 30, -500)]))
	var shore: int = gb.add_lane(PackedVector3Array([Vector3(200, -3, 500), Vector3(200, -3, -500)]))
	var tank: GroundUnitDef = load(BLUE_TANK) as GroundUnitDef
	var high: int = gb.spawn_unit(tank, Team.Faction.BLUE, hill, 100.0)
	var low: int = gb.spawn_unit(tank, Team.Faction.BLUE, shore, 100.0)
	assert_float(gb.slot_combat_target(high).aim_height()).is_equal(30.0)
	assert_float(gb.slot_combat_target(low).aim_height()).is_equal(0.0)
	gb.step(DT)
	assert_float(gb.slot_combat_target(high).aim_height()).is_equal(30.0)


func _view_of(gb: GroundBattle) -> GroundBattleView:
	var view: GroundBattleView = auto_free(GroundBattleView.new())
	add_child(view)
	view.set_process(false)
	view.bind(gb)
	return view


func test_a_knocked_out_vehicle_leaves_a_wreck_beside_its_lane() -> void:
	# M8-69: the wreck stays for the rest of the battle, off the road, and the oldest makes room.
	var gb: GroundBattle = _battle(_symmetric_def(), 5, false)
	gb.start(false)
	var view: GroundBattleView = _view_of(gb)
	var tank: GroundUnitDef = load(RED_TANK) as GroundUnitDef
	var removed: Array[int] = [0]
	view.wreck_removed.connect(func() -> void: removed[0] += 1)
	for i: int in GroundBattleView.WRECKS_MAX + 2:
		var slot: int = gb.spawn_unit(tank, Team.Faction.RED, 0, 1000.0)
		var road: Vector3 = gb.slot_position(slot)
		var wreck: Transform3D = view.wreck_pose(gb.slot_pose(slot), i)
		assert_float(wreck.origin.distance_to(road)).is_equal_approx(GroundBattleView.WRECK_ASIDE_M, 0.1)
		gb.slot_health(slot).apply_damage(DamageInfo.new(1.0e6, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE))
		gb.step(0.1)
	view.refresh(1.0, Vector3.INF)
	assert_int(view.wreck_count()).is_equal(GroundBattleView.WRECKS_MAX)
	assert_int(removed[0]).is_equal(2)
	assert_int(view.drawn_of(Team.Faction.RED, tank)).is_equal(0)


func test_shots_and_wrecks_are_seen_and_change_nothing() -> void:
	var states: Array[String] = []
	for shown: bool in [false, true]:
		var gb: GroundBattle = _battle(_symmetric_def(), 21, false)
		var fx: CombatFx = null
		var battle_fx: BattleFx = null
		if shown:
			fx = auto_free(CombatFx.new())
			add_child(fx)
			battle_fx = auto_free(BattleFx.new())
			add_child(battle_fx)
			battle_fx.set_process(false)
			battle_fx.bind(gb, _view_of(gb), fx)
		gb.start(false)
		for unit: int in 5:
			for team: Team.Faction in [Team.Faction.BLUE, Team.Faction.RED]:
				gb.spawn_unit(load(RED_TANK) as GroundUnitDef, team, 0, 1080.0 + 15.0 * unit)
		for _i: int in 3600:
			gb.step(DT)
			if shown:
				battle_fx.advance(DT)
		var state: String = ""
		for slot: int in gb.active_slots():
			state += "|%d:%.2f" % [slot, gb.slot_health(slot).hp]
		states.append(state)
		if shown:
			assert_int(battle_fx.shots).is_greater(10)
			assert_int(battle_fx.impacts).is_greater(10)
			assert_int(fx.fires.burning()).is_greater(0)
	assert_str(states[0]).is_equal(states[1])
