# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const BLUE: String = "res://content/aircraft/blue_fighter_t1.tres"
const RED: String = "res://content/aircraft/red_fighter_t1.tres"
const AI: String = "res://content/ai/fighter_pilot.tres"
const MAP: String = "res://content/missions/test_flight/map.tscn"
const DT: float = 1.0 / 60.0
const STATES: Array[ObjectiveDef.State] = [
	ObjectiveDef.State.INACTIVE, ObjectiveDef.State.ACTIVE, ObjectiveDef.State.COMPLETED, ObjectiveDef.State.FAILED
]

var _director: MissionDirector
var _world: FakeMissionWorld


func before_test() -> void:
	_director = auto_free(MissionDirector.new())
	add_child(_director)
	_director.set_physics_process(false)
	_world = FakeMissionWorld.new()


func _objective(kind: GDScript, objective_id: StringName, role: ObjectiveDef.Role) -> ObjectiveDef:
	var o: ObjectiveDef = kind.new()
	o.id = objective_id
	o.role = role
	o.title_key = &"K"
	return o


func _group(group_id: StringName, count: int) -> SpawnGroupDef:
	var g: SpawnGroupDef = SpawnGroupDef.new()
	g.id = group_id
	g.unit = load(RED)
	g.ai_profile = load(AI)
	g.count = count
	g.spawn_marker = &"spawn"
	return g


## Mission with the given primary and a bonus that never completes on its own (long SurviveFor).
func _mission(primary: ObjectiveDef, extra: Array[ObjectiveDef] = []) -> MissionDef:
	var m: MissionDef = MissionDef.new()
	m.id = &"unit"
	m.title_key = &"T"
	m.briefing_key = &"B"
	m.map_scene = load(MAP)
	m.mission_seed = 4242
	var blue: AircraftDef = load(BLUE)
	m.allowed_aircraft = [blue]
	var bonus: SurviveForDef = _objective(SurviveForDef, &"bonus", ObjectiveDef.Role.BONUS)
	bonus.duration_s = 3000.0
	m.objectives = [primary, bonus]
	m.objectives.append_array(extra)
	m.spawn_groups = [_group(&"reds", 3)]
	m.rewards = RewardDef.new()
	return m


func _trigger(
	trigger_id: StringName, condition: TriggerConditionDef, action: TriggerActionDef, fires: int
) -> TriggerDef:
	var t: TriggerDef = TriggerDef.new()
	t.id = trigger_id
	t.conditions = [condition]
	t.actions = [action]
	t.max_fires = fires
	return t


func _run(seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		_director.tick(DT)


func test_transitions_are_one_way() -> void:
	var allowed: Dictionary[String, bool] = {"0>1": true, "0>3": true, "1>2": true, "1>3": true}
	for from: ObjectiveDef.State in STATES:
		for to: ObjectiveDef.State in STATES:
			var key: String = "%d>%d" % [from, to]
			assert_bool(ObjectiveRuntime.can_transition(from, to)).override_failure_message(key).is_equal(
				allowed.has(key)
			)
	var survive: SurviveForDef = _objective(SurviveForDef, &"p", ObjectiveDef.Role.PRIMARY)
	survive.duration_s = 1.0
	_director.start(_mission(survive), _world)
	_run(1.1)
	assert_int(_director.objective_state(&"p")).is_equal(ObjectiveDef.State.COMPLETED)
	assert_bool(_director.set_objective_state(&"p", ObjectiveDef.State.ACTIVE)).is_false()
	assert_bool(_director.set_objective_state(&"p", ObjectiveDef.State.FAILED)).is_false()
	assert_int(_director.objective_state(&"p")).is_equal(ObjectiveDef.State.COMPLETED)


func test_trigger_runtime_edges_and_max_fires() -> void:
	var t: TriggerDef = TriggerDef.new()
	t.max_fires = 2
	var runtime: TriggerRuntime = TriggerRuntime.new(t)
	# Held condition fires once; re-arms after a false tick; never more than max_fires.
	var pattern: Array[bool] = [true, true, true, false, true, true, false, true, false, true]
	var fired: Array[bool] = []
	for value: bool in pattern:
		fired.append(runtime.update(value))
	assert_array(fired).is_equal([true, false, false, false, true, false, false, false, false, false])
	assert_int(runtime.fires).is_equal(2)
	t.enabled_at_start = false
	assert_bool(TriggerRuntime.new(t).update(true)).is_false()


func test_director_trigger_fires_at_most_max_fires() -> void:
	var survive: SurviveForDef = _objective(SurviveForDef, &"p", ObjectiveDef.Role.PRIMARY)
	survive.duration_s = 100.0
	var m: MissionDef = _mission(survive)
	var count: UnitCountConditionDef = UnitCountConditionDef.new()
	count.team = Team.Faction.RED
	count.group_id = &"reds"
	count.compare = UnitCountConditionDef.Compare.AT_MOST
	count.count = 0
	var spawn: SpawnGroupActionDef = SpawnGroupActionDef.new()
	spawn.group_id = &"reds"
	m.triggers = [_trigger(&"respawn", count, spawn, 3)]
	var w: FakeMissionWorld = _world
	_director.start(m, _world)
	var fired: Array[StringName] = []
	_director.trigger_fired.connect(func(id: StringName, _n: int) -> void: fired.append(id))
	# Group empty at start: fires and spawns 3; a tick with them alive re-arms it; killing them all
	# fires it again. 5 waves are offered, max_fires stops it after 3.
	for wave: int in 5:
		_director.tick(DT)
		_director.tick(DT)
		w.kill_group(&"reds", 3)
	assert_int(fired.size()).is_equal(3)
	assert_int(_director.trigger_fires(&"respawn")).is_equal(3)
	assert_int(w.spawn_log.size()).is_equal(3)


func test_stars_for_all_combinations() -> void:
	for success: bool in [false, true]:
		for total: int in 3:
			for done: int in total + 1:
				for bonus: bool in [false, true]:
					var expected: int = 0
					if success:
						expected = 1 + (1 if done == total else 0) + (1 if bonus else 0)
					var label: String = "s=%s total=%d done=%d bonus=%s" % [success, total, done, bonus]
					(
						assert_int(MissionResult.compute_stars(success, total, done, bonus))
						. override_failure_message(label)
						. is_equal(expected)
					)


func test_destroy_targets_counts_markers_and_group() -> void:
	var destroy: DestroyTargetsDef = _objective(DestroyTargetsDef, &"p", ObjectiveDef.Role.PRIMARY)
	destroy.target_markers = [&"aa"]
	destroy.target_group = &"reds"
	var m: MissionDef = _mission(destroy)
	m.spawn_groups[0].spawn_at_start = true
	var w: FakeMissionWorld = _world
	w.marker_total[&"aa"] = 2
	_director.start(m, _world)
	_director.tick(DT)
	var runtime: ObjectiveRuntime = _director.objective_runtime(&"p")
	assert_int(runtime.goal).is_equal(5)
	w.kill_group(&"reds", 3)
	w.marker_alive[&"aa"] = 1
	_director.tick(DT)
	assert_int(runtime.progress).is_equal(4)
	assert_int(_director.phase).is_equal(MissionDirector.Phase.RUNNING)
	w.marker_alive[&"aa"] = 0
	_director.tick(DT)
	assert_int(_director.phase).is_equal(MissionDirector.Phase.FINISHED)
	assert_bool(_director.result.succeeded()).is_true()
	assert_int(_director.result.kills).is_equal(3)


func test_destroy_targets_fails_when_enough_targets_reach_the_fail_area() -> void:
	var destroy: DestroyTargetsDef = _objective(DestroyTargetsDef, &"p", ObjectiveDef.Role.PRIMARY)
	destroy.target_group = &"reds"
	destroy.fail_area_marker = &"town"
	destroy.fail_count = 2
	var m: MissionDef = _mission(destroy)
	m.spawn_groups[0].spawn_at_start = true
	_director.start(m, _world)
	_director.tick(DT)
	var runtime: ObjectiveRuntime = _director.objective_runtime(&"p")
	_world.group_entered[&"reds"] = 1
	_director.tick(DT)
	assert_int(runtime.breached).is_equal(1)
	assert_int(_director.phase).is_equal(MissionDirector.Phase.RUNNING)
	# A unit that reached the area counts even if it is shot down afterwards.
	_world.kill_group(&"reds", 1)
	_world.group_entered[&"reds"] = 2
	_director.tick(DT)
	assert_int(runtime.state).is_equal(ObjectiveDef.State.FAILED)
	assert_int(_director.phase).is_equal(MissionDirector.Phase.FINISHED)
	assert_bool(_director.result.succeeded()).is_false()


func test_destroy_targets_fail_area_needs_group_and_count() -> void:
	var destroy: DestroyTargetsDef = _objective(DestroyTargetsDef, &"p", ObjectiveDef.Role.PRIMARY)
	destroy.target_markers = [&"aa"]
	destroy.fail_area_marker = &"town"
	assert_bool(destroy.validate().is_empty()).is_false()
	destroy.target_group = &"reds"
	destroy.fail_count = 3
	assert_bool(destroy.validate().is_empty()).is_true()
	assert_bool(destroy.referenced_markers().has(&"town")).is_true()


func test_destroy_targets_counts_extra_groups_together() -> void:
	var destroy: DestroyTargetsDef = _objective(DestroyTargetsDef, &"p", ObjectiveDef.Role.PRIMARY)
	destroy.target_group = &"reds"
	destroy.extra_groups = [&"wave_2"]
	destroy.required = 4
	destroy.fail_area_marker = &"exit"
	destroy.fail_count = 3
	assert_array(Array(destroy.validate())).is_empty()
	assert_array(destroy.referenced_groups()).contains_exactly([&"reds", &"wave_2"])
	var m: MissionDef = _mission(destroy)
	m.spawn_groups.append(_group(&"wave_2", 2))
	for g: SpawnGroupDef in m.spawn_groups:
		g.spawn_at_start = true
	_director.start(m, _world)
	_director.tick(DT)
	var runtime: ObjectiveRuntime = _director.objective_runtime(&"p")
	assert_int(runtime.goal).is_equal(4)
	_world.kill_group(&"reds", 2)
	_world.kill_group(&"wave_2", 1)
	_world.group_entered[&"reds"] = 1
	_world.group_entered[&"wave_2"] = 1
	_director.tick(DT)
	assert_int(runtime.progress).is_equal(3)
	assert_int(runtime.breached).is_equal(2)
	assert_int(runtime.state).is_equal(ObjectiveDef.State.ACTIVE)
	_world.kill_group(&"wave_2", 1)
	_director.tick(DT)
	assert_int(runtime.state).is_equal(ObjectiveDef.State.COMPLETED)


func test_destroy_targets_extra_groups_need_a_distinct_target_group() -> void:
	var destroy: DestroyTargetsDef = _objective(DestroyTargetsDef, &"p", ObjectiveDef.Role.PRIMARY)
	destroy.target_markers = [&"aa"]
	destroy.extra_groups = [&"wave_2"]
	assert_bool(destroy.validate().is_empty()).is_false()
	destroy.target_group = &"wave_2"
	assert_bool(destroy.validate().is_empty()).is_false()
	destroy.target_group = &"reds"
	assert_array(Array(destroy.validate())).is_empty()


func test_recon_needs_continuous_time_in_range() -> void:
	var recon: ReconTargetsDef = _objective(ReconTargetsDef, &"p", ObjectiveDef.Role.PRIMARY)
	recon.target_markers = [&"t1", &"t2"]
	recon.photo_range_m = 100.0
	recon.photo_time_s = 1.0
	var w: FakeMissionWorld = _world
	w.markers[&"t1"] = Vector2(0, 0)
	w.markers[&"t2"] = Vector2(1000, 0)
	_director.start(_mission(recon), _world)
	_run(0.5)
	w.position = Vector2(5000, 0)
	_director.tick(DT)
	w.position = Vector2(0, 0)
	_run(0.9)
	assert_int(_director.objective_runtime(&"p").progress).is_equal(0)
	_run(0.2)
	assert_int(_director.objective_runtime(&"p").progress).is_equal(1)
	w.position = Vector2(1000, 50)
	_run(1.05)
	assert_int(_director.objective_state(&"p")).is_equal(ObjectiveDef.State.COMPLETED)


func test_recon_camera_must_be_held_unless_not_required() -> void:
	var recon: ReconTargetsDef = _objective(ReconTargetsDef, &"p", ObjectiveDef.Role.PRIMARY)
	recon.target_markers = [&"t1"]
	recon.photo_range_m = 100.0
	recon.photo_time_s = 1.0
	_world.markers[&"t1"] = Vector2.ZERO
	_world.camera = false
	_director.start(_mission(recon), _world)
	_run(2.0)
	assert_int(_director.objective_runtime(&"p").progress).is_equal(0)
	# Releasing the camera restarts the photo.
	_world.camera = true
	_run(0.6)
	_world.camera = false
	_director.tick(DT)
	_world.camera = true
	_run(0.6)
	assert_int(_director.objective_runtime(&"p").progress).is_equal(0)
	assert_str(MissionHud.camera_status(_director.objectives())).contains("60%")
	_run(0.5)
	assert_int(_director.objective_state(&"p")).is_equal(ObjectiveDef.State.COMPLETED)
	assert_str(MissionHud.camera_status(_director.objectives())).is_empty()


func test_recon_without_camera_requirement_counts_presence() -> void:
	var recon: ReconTargetsDef = _objective(ReconTargetsDef, &"p", ObjectiveDef.Role.PRIMARY)
	recon.target_markers = [&"t1"]
	recon.requires_camera = false
	recon.photo_time_s = 1.0
	_world.markers[&"t1"] = Vector2.ZERO
	_world.camera = false
	_director.start(_mission(recon), _world)
	_run(1.1)
	assert_int(_director.objective_state(&"p")).is_equal(ObjectiveDef.State.COMPLETED)


func test_protect_asset_fails_below_minimum_and_completes_after_duration() -> void:
	var protect: ProtectAssetDef = _objective(ProtectAssetDef, &"p", ObjectiveDef.Role.PRIMARY)
	protect.asset_markers = [&"hq", &"radar"]
	protect.min_survivors = 2
	protect.duration_s = 2.0
	var w: FakeMissionWorld = _world
	w.marker_total[&"hq"] = 1
	w.marker_total[&"radar"] = 1
	_director.start(_mission(protect), _world)
	_run(2.05)
	assert_int(_director.objective_state(&"p")).is_equal(ObjectiveDef.State.COMPLETED)
	_director = auto_free(MissionDirector.new())
	add_child(_director)
	_world = FakeMissionWorld.new()
	w = _world
	w.marker_total[&"hq"] = 1
	w.marker_total[&"radar"] = 1
	_director.start(_mission(protect), _world)
	_run(1.0)
	w.marker_alive[&"radar"] = 0
	_director.tick(DT)
	assert_int(_director.objective_state(&"p")).is_equal(ObjectiveDef.State.FAILED)
	assert_int(_director.result.reason).is_equal(MissionResult.Reason.PRIMARY_FAILED)
	assert_int(_director.result.stars).is_equal(0)


func test_survive_no_losses_and_reach_area_band() -> void:
	var reach: ReachAreaDef = _objective(ReachAreaDef, &"p", ObjectiveDef.Role.PRIMARY)
	reach.area_marker = &"goal"
	reach.any_band = false
	reach.band = AltitudeBand.Band.LOW
	var careful: SurviveForDef = _objective(SurviveForDef, &"careful", ObjectiveDef.Role.SECONDARY)
	careful.duration_s = 500.0
	careful.no_losses = true
	var w: FakeMissionWorld = _world
	w.markers[&"goal"] = Vector2(0, -500)
	_director.start(_mission(reach, [careful]), _world)
	w.losses = 1
	_director.tick(DT)
	assert_int(_director.objective_state(&"careful")).is_equal(ObjectiveDef.State.FAILED)
	w.position = Vector2(0, -480)
	_director.tick(DT)
	assert_int(_director.objective_state(&"p")).is_equal(ObjectiveDef.State.ACTIVE)
	w.band = AltitudeBand.Band.LOW
	_director.tick(DT)
	assert_bool(_director.result.succeeded()).is_true()
	# Secondary failed, bonus not reached: 1 star.
	assert_int(_director.result.stars).is_equal(1)


func test_escort_completes_on_arrival_and_fails_on_losses() -> void:
	var escort: EscortUnitDef = _objective(EscortUnitDef, &"p", ObjectiveDef.Role.PRIMARY)
	escort.escort_group = &"reds"
	escort.destination_marker = &"target"
	escort.min_survivors = 2
	var m: MissionDef = _mission(escort)
	m.spawn_groups[0].spawn_at_start = true
	var w: FakeMissionWorld = _world
	_director.start(m, _world)
	w.kill_group(&"reds", 1)
	_director.tick(DT)
	assert_int(_director.objective_state(&"p")).is_equal(ObjectiveDef.State.ACTIVE)
	w.group_in_area[&"reds"] = 2
	_director.tick(DT)
	assert_int(_director.objective_state(&"p")).is_equal(ObjectiveDef.State.COMPLETED)


func test_objective_time_limit_mission_limit_lives_and_abort() -> void:
	var survive: SurviveForDef = _objective(SurviveForDef, &"p", ObjectiveDef.Role.PRIMARY)
	survive.duration_s = 50.0
	survive.time_limit_s = 10.0
	_director.start(_mission(survive), _world)
	_run(10.05)
	assert_int(_director.result.reason).is_equal(MissionResult.Reason.PRIMARY_FAILED)
	var m: MissionDef = _mission(_objective(SurviveForDef, &"p", ObjectiveDef.Role.PRIMARY))
	m.time_limit_s = 5.0
	_director.start(m, _world)
	_run(5.05)
	assert_int(_director.result.reason).is_equal(MissionResult.Reason.TIME_LIMIT)
	_director.start(m, _world)
	var w: FakeMissionWorld = _world
	w.out_of_lives = true
	_director.tick(DT)
	assert_int(_director.result.reason).is_equal(MissionResult.Reason.OUT_OF_LIVES)
	w.out_of_lives = false
	_director.start(m, _world)
	_director.abort()
	assert_int(_director.result.reason).is_equal(MissionResult.Reason.ABORTED)
	assert_int(_director.result.objective_states[&"p"]).is_equal(ObjectiveDef.State.FAILED)


func test_start_seeds_rng_with_mission_seed() -> void:
	var m: MissionDef = _mission(_objective(SurviveForDef, &"p", ObjectiveDef.Role.PRIMARY))
	Rng.seed_mission(m.mission_seed)
	var expected: int = Rng.stream(&"director_test").randi()
	Rng.seed_mission(1)
	_director.start(m, _world)
	assert_int(Rng.stream(&"director_test").randi()).is_equal(expected)


func test_inactive_objective_activated_by_trigger_and_message_signal() -> void:
	var survive: SurviveForDef = _objective(SurviveForDef, &"p", ObjectiveDef.Role.PRIMARY)
	survive.duration_s = 100.0
	var later: SurviveForDef = _objective(SurviveForDef, &"later", ObjectiveDef.Role.SECONDARY)
	later.active_at_start = false
	later.duration_s = 1.0
	var m: MissionDef = _mission(survive, [later])
	var time: TimeConditionDef = TimeConditionDef.new()
	time.after_s = 2.0
	var activate: ActivateObjectiveActionDef = ActivateObjectiveActionDef.new()
	activate.objective_id = &"later"
	var t: TriggerDef = _trigger(&"go", time, activate, 1)
	var message: ShowMessageActionDef = ShowMessageActionDef.new()
	message.text_key = &"MSG"
	t.actions.append(message)
	m.triggers = [t]
	var messages: Array[StringName] = []
	_director.message_requested.connect(func(msg: ShowMessageActionDef) -> void: messages.append(msg.text_key))
	_director.start(m, _world)
	_run(1.9)
	assert_int(_director.objective_state(&"later")).is_equal(ObjectiveDef.State.INACTIVE)
	_run(0.2)
	assert_int(_director.objective_state(&"later")).is_equal(ObjectiveDef.State.ACTIVE)
	assert_array(messages).contains_exactly([&"MSG"])
	_run(1.1)
	assert_int(_director.objective_state(&"later")).is_equal(ObjectiveDef.State.COMPLETED)
