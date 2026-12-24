# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Multi-stage missions (M7-05): STAGE objectives lead to an inactive primary through triggers, a
## failed stage fails the mission, and the validator only accepts an inactive primary behind stages.
extends GdUnitTestSuite

const BLUE: String = "res://content/aircraft/blue_fighter_t1.tres"
const MAP: String = "res://content/missions/test_flight/map.tscn"
const DT: float = 1.0 / 60.0

var _director: MissionDirector
var _world: FakeMissionWorld
var _finished: Array[MissionResult] = []


func before_test() -> void:
	_director = auto_free(MissionDirector.new())
	add_child(_director)
	_director.set_physics_process(false)
	_world = FakeMissionWorld.new()
	_finished.clear()
	_director.mission_finished.connect(func(r: MissionResult) -> void: _finished.append(r))


func _survive(objective_id: StringName, role: ObjectiveDef.Role, seconds: float) -> SurviveForDef:
	var o: SurviveForDef = SurviveForDef.new()
	o.id = objective_id
	o.role = role
	o.title_key = &"K"
	o.duration_s = seconds
	return o


func _chain(trigger_id: StringName, done: StringName, activate: StringName) -> TriggerDef:
	var condition: ObjectiveStateConditionDef = ObjectiveStateConditionDef.new()
	condition.objective_id = done
	condition.state = ObjectiveDef.State.COMPLETED
	var action: ActivateObjectiveActionDef = ActivateObjectiveActionDef.new()
	action.objective_id = activate
	var t: TriggerDef = TriggerDef.new()
	t.id = trigger_id
	t.conditions = [condition]
	t.actions = [action]
	t.max_fires = 1
	return t


## Stage 1 (2 s) → stage 2 (2 s) → primary (2 s); bonus never completes.
func _staged_mission() -> MissionDef:
	var m: MissionDef = MissionDef.new()
	m.id = &"staged"
	m.title_key = &"T"
	m.briefing_key = &"B"
	m.map_scene = load(MAP)
	m.mission_seed = 77
	m.allowed_aircraft = [load(BLUE)]
	var stage_1: SurviveForDef = _survive(&"stage_1", ObjectiveDef.Role.STAGE, 2.0)
	var stage_2: SurviveForDef = _survive(&"stage_2", ObjectiveDef.Role.STAGE, 2.0)
	stage_2.active_at_start = false
	var primary: SurviveForDef = _survive(&"final", ObjectiveDef.Role.PRIMARY, 2.0)
	primary.active_at_start = false
	var bonus: SurviveForDef = _survive(&"bonus", ObjectiveDef.Role.BONUS, 3000.0)
	m.objectives = [stage_1, stage_2, primary, bonus]
	m.triggers = [_chain(&"to_2", &"stage_1", &"stage_2"), _chain(&"to_final", &"stage_2", &"final")]
	m.rewards = RewardDef.new()
	return m


func _run(seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		_director.tick(DT)


func _state(objective_id: StringName) -> ObjectiveDef.State:
	for runtime: ObjectiveRuntime in _director.objectives():
		if runtime.def.id == objective_id:
			return runtime.state
	return ObjectiveDef.State.INACTIVE


func test_staged_mission_validates() -> void:
	assert_array(Array(_staged_mission().validate())).is_empty()


func test_inactive_primary_needs_stages_and_the_first_stage_starts_active() -> void:
	var m: MissionDef = _staged_mission()
	m.objectives[0].active_at_start = false
	assert_str(" | ".join(m.validate())).contains("first stage objective must be active")
	var no_stages: MissionDef = _staged_mission()
	no_stages.objectives = [no_stages.objectives[2], no_stages.objectives[3]]
	no_stages.triggers = []
	assert_str(" | ".join(no_stages.validate())).contains("primary objective must be active at start")
	var crowded: MissionDef = _staged_mission()
	for i: int in MissionDef.MAX_STAGES:
		var extra: SurviveForDef = _survive(StringName("extra_%d" % i), ObjectiveDef.Role.STAGE, 1.0)
		extra.active_at_start = false
		crowded.objectives.append(extra)
	assert_str(" | ".join(crowded.validate())).contains("at most %d stage objectives" % MissionDef.MAX_STAGES)


func test_stages_lead_to_the_primary_in_order() -> void:
	_director.start(_staged_mission(), _world)
	_run(1.0)
	assert_int(_state(&"stage_1")).is_equal(ObjectiveDef.State.ACTIVE)
	assert_int(_state(&"stage_2")).is_equal(ObjectiveDef.State.INACTIVE)
	assert_int(_state(&"final")).is_equal(ObjectiveDef.State.INACTIVE)
	_run(1.5)
	assert_int(_state(&"stage_1")).is_equal(ObjectiveDef.State.COMPLETED)
	assert_int(_state(&"stage_2")).is_equal(ObjectiveDef.State.ACTIVE)
	assert_int(_state(&"final")).is_equal(ObjectiveDef.State.INACTIVE)
	_run(2.2)
	assert_int(_state(&"final")).is_equal(ObjectiveDef.State.ACTIVE)
	assert_int(_finished.size()).is_equal(0)
	_run(2.5)
	assert_int(_finished.size()).is_equal(1)
	assert_bool(_finished[0].succeeded()).is_true()
	# Stages give no star: primary only (no secondaries, bonus open) is 2 stars by the star rule.
	assert_int(_finished[0].stars).is_equal(MissionResult.compute_stars(true, 0, 0, false))


func test_a_failed_stage_fails_the_mission() -> void:
	var m: MissionDef = _staged_mission()
	var stage_2: SurviveForDef = m.objectives[1]
	stage_2.no_losses = true
	_director.start(m, _world)
	_run(2.5)
	assert_int(_state(&"stage_2")).is_equal(ObjectiveDef.State.ACTIVE)
	_world.losses = 1
	_run(0.2)
	assert_int(_state(&"stage_2")).is_equal(ObjectiveDef.State.FAILED)
	assert_int(_finished.size()).is_equal(1)
	assert_bool(_finished[0].succeeded()).is_false()
	assert_int(_finished[0].reason).is_equal(MissionResult.Reason.PRIMARY_FAILED)
