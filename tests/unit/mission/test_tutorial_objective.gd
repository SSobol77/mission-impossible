# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## TutorialDef / TutorialStepDef (M3-08): step order, input holds, band steps, step targets spawned
## by the director, kills from the wrong band, validation. Driven by FakeMissionWorld.
extends GdUnitTestSuite

const BLUE: String = "res://content/aircraft/blue_fighter_t1.tres"
const DRONE: String = "res://content/units/drones/target_drone.tres"
const DRONE_AI: String = "res://content/ai/target_drone.tres"
const MAP: String = "res://content/missions/test_flight/map.tscn"
const DT: float = 1.0 / 60.0

var _director: MissionDirector
var _world: FakeMissionWorld


func before_test() -> void:
	_director = auto_free(MissionDirector.new())
	add_child(_director)
	_director.set_physics_process(false)
	_world = FakeMissionWorld.new()


func _step(step_id: StringName, check: TutorialStepDef.Check, hold_s: float = 1.0) -> TutorialStepDef:
	var s: TutorialStepDef = TutorialStepDef.new()
	s.id = step_id
	s.prompt_key = &"P"
	s.check = check
	s.hold_s = hold_s
	return s


func _destroy_step(group_id: StringName, band_only: bool) -> TutorialStepDef:
	var s: TutorialStepDef = _step(&"destroy", TutorialStepDef.Check.DESTROY_GROUP, 0.0)
	s.target_group = group_id
	s.spawn_group = group_id
	s.any_band = not band_only
	s.band = AltitudeBand.Band.MID
	return s


func _mission(steps: Array[TutorialStepDef]) -> MissionDef:
	var tutorial: TutorialDef = TutorialDef.new()
	tutorial.id = &"training"
	tutorial.title_key = &"T"
	tutorial.steps = steps
	tutorial.step_gap_s = 0.5
	var bonus: SurviveForDef = SurviveForDef.new()
	bonus.id = &"bonus"
	bonus.role = ObjectiveDef.Role.BONUS
	bonus.title_key = &"B"
	bonus.duration_s = 3000.0
	var group: SpawnGroupDef = SpawnGroupDef.new()
	group.id = &"drone"
	group.unit = load(DRONE)
	group.team = Team.Faction.NEUTRAL
	group.ai_profile = load(DRONE_AI)
	group.spawn_marker = &"spawn"
	var m: MissionDef = MissionDef.new()
	m.id = &"unit"
	m.title_key = &"T"
	m.briefing_key = &"B"
	m.map_scene = load(MAP)
	m.mission_seed = 77
	var blue: AircraftDef = load(BLUE)
	m.allowed_aircraft = [blue]
	m.objectives = [tutorial, bonus]
	m.spawn_groups = [group]
	m.rewards = RewardDef.new()
	return m


func _run(seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		_director.tick(DT)


func _training() -> ObjectiveRuntime:
	return _director.objective_runtime(&"training")


func _hold_steer(x: float, y: float = 0.0) -> void:
	var intent: ControlIntent = ControlIntent.neutral()
	intent.steer = Vector2(x, y)
	_world.intent = intent


func test_steps_complete_in_order_with_held_input_and_gap() -> void:
	var steps: Array[TutorialStepDef] = [
		_step(&"left", TutorialStepDef.Check.STEER_LEFT), _step(&"right", TutorialStepDef.Check.STEER_RIGHT)
	]
	_director.start(_mission(steps), _world)
	var training: ObjectiveRuntime = _training()
	assert_str(String(training.current_step().id)).is_equal("left")
	# The wrong input does nothing.
	_hold_steer(1.0)
	_run(2.0)
	assert_int(training.step_index).is_equal(0)
	# Held input accumulates (interruptions keep the time already held).
	_hold_steer(-1.0)
	_run(0.5)
	_hold_steer(0.0)
	_run(0.5)
	_hold_steer(-0.8)
	_run(0.55)
	assert_int(training.step_index).is_equal(1)
	assert_int(training.progress).is_equal(1)
	assert_int(training.goal).is_equal(2)
	# Pause between steps: no prompt, input does not count yet.
	assert_object(training.current_step()).is_null()
	_hold_steer(1.0)
	_run(0.5)
	assert_str(String(training.current_step().id)).is_equal("right")
	_run(1.05)
	assert_int(_director.objective_state(&"training")).is_equal(ObjectiveDef.State.COMPLETED)
	assert_int(_director.phase).is_equal(MissionDirector.Phase.FINISHED)


func test_throttle_and_fire_checks_read_the_intent() -> void:
	var up: TutorialStepDef = _step(&"up", TutorialStepDef.Check.THROTTLE_UP)
	var down: TutorialStepDef = _step(&"down", TutorialStepDef.Check.THROTTLE_DOWN)
	var fire: TutorialStepDef = _step(&"fire", TutorialStepDef.Check.FIRE_PRIMARY)
	var intent: ControlIntent = ControlIntent.neutral()
	intent.steer = Vector2(0.0, 1.0)
	assert_bool(up.input_held(intent)).is_true()
	assert_bool(down.input_held(intent)).is_false()
	intent.steer = Vector2(0.0, -0.6)
	assert_bool(down.input_held(intent)).is_true()
	intent.steer = Vector2(0.0, -0.3)
	assert_bool(down.input_held(intent)).is_false()
	assert_bool(fire.input_held(intent)).is_false()
	intent.fire_primary = true
	assert_bool(fire.input_held(intent)).is_true()


func test_band_step_needs_the_band_and_a_living_player() -> void:
	var climb: TutorialStepDef = _step(&"climb", TutorialStepDef.Check.REACH_BAND, 1.0)
	climb.band = AltitudeBand.Band.HIGH
	var steps: Array[TutorialStepDef] = [climb]
	_director.start(_mission(steps), _world)
	_run(2.0)
	assert_int(_training().step_index).is_equal(0)
	_world.band = AltitudeBand.Band.HIGH
	_world.alive = false
	_run(2.0)
	assert_int(_training().step_index).is_equal(0)
	_world.alive = true
	_run(1.05)
	assert_int(_training().step_index).is_equal(1)


func test_destroy_step_spawns_its_target_and_counts_the_kill() -> void:
	var steps: Array[TutorialStepDef] = [_destroy_step(&"drone", false)]
	_director.start(_mission(steps), _world)
	_run(DT)
	assert_array(_world.spawn_log).contains_exactly([&"drone"])
	_world.band = AltitudeBand.Band.LOW
	_world.kill_group(&"drone", 1)
	_run(DT)
	assert_int(_director.objective_state(&"training")).is_equal(ObjectiveDef.State.COMPLETED)


func test_kill_from_the_wrong_band_respawns_the_target() -> void:
	var steps: Array[TutorialStepDef] = [_destroy_step(&"drone", true)]
	_director.start(_mission(steps), _world)
	_run(DT)
	_world.band = AltitudeBand.Band.HIGH
	_world.kill_group(&"drone", 1)
	_run(DT)
	var training: ObjectiveRuntime = _training()
	assert_bool(training.step_wrong_band).is_true()
	assert_int(training.step_credited).is_equal(0)
	assert_array(_world.spawn_log).contains_exactly([&"drone", &"drone"])
	assert_int(_world.group_alive(&"drone")).is_equal(1)
	_world.band = AltitudeBand.Band.MID
	_world.kill_group(&"drone", 1)
	_run(DT)
	assert_bool(training.step_wrong_band).is_false()
	assert_int(_director.objective_state(&"training")).is_equal(ObjectiveDef.State.COMPLETED)


func test_validation_reports_bad_steps_and_unknown_groups() -> void:
	var no_group: TutorialStepDef = _step(&"kill", TutorialStepDef.Check.DESTROY_GROUP, 0.0)
	var no_hold: TutorialStepDef = _step(&"left", TutorialStepDef.Check.STEER_LEFT, 0.0)
	var twin: TutorialStepDef = _step(&"left", TutorialStepDef.Check.STEER_RIGHT)
	var unknown: TutorialStepDef = _destroy_step(&"ghosts", false)
	var steps: Array[TutorialStepDef] = [no_group, no_hold, twin, unknown]
	var mission: MissionDef = _mission(steps)
	var errors: String = "\n".join(mission.validate())
	assert_str(errors).contains("DESTROY_GROUP needs target_group")
	assert_str(errors).contains("input checks need hold_s > 0")
	assert_str(errors).contains("duplicate step id 'left'")
	assert_str(errors).contains("ghosts")
	var empty: TutorialDef = TutorialDef.new()
	empty.id = &"t"
	empty.title_key = &"T"
	assert_str("\n".join(empty.validate())).contains("needs at least one step")


func test_m00_content_is_valid_and_teaches_every_control() -> void:
	var m00: MissionDef = load("res://content/missions/m00/mission.tres")
	assert_array(Array(m00.validate())).is_empty()
	var training: TutorialDef = m00.objectives[0]
	var checks: Array[int] = []
	for step: TutorialStepDef in training.steps:
		checks.append(step.check)
	for check: int in TutorialStepDef.Check.values():
		assert_array(checks).contains([check])
	var last: TutorialStepDef = training.steps[training.steps.size() - 1]
	# Guns hit the ground from any height in a dive, so the last lesson leaves the band to the pilot.
	assert_bool(last.any_band).is_true()
