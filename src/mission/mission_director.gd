# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Runs one mission (docs/03-architecture.md §4.4): objective state machines, triggers and the
## outcome, once per physics tick.
##
## Tick order inside the global order (inputs → AI → flight → combat → objectives → triggers → UI):
## the director is the last physics node of the mission scene, so `tick()` sees this tick's combat
## results; it evaluates objectives (definition order), then triggers (definition order), then the
## end conditions, and only emits signals (UI reacts in `_process`).
##
## Determinism: `start()` seeds `Rng` with `MissionDef.mission_seed`; the director keeps its own
## mission time (sum of fixed deltas). It mutates nothing in the world except through
## `MissionWorld.spawn_group()`.
##
## End conditions (checked after objectives and triggers): player out of lives → failure; primary
## or a stage objective FAILED → failure; time limit reached without the primary → failure; primary COMPLETED → success.
## At the end, ACTIVE objectives take `ObjectiveRuntime.final_state()`; INACTIVE ones fail.
class_name MissionDirector
extends Node

signal objective_state_changed(objective_id: StringName, old_state: ObjectiveDef.State, new_state: ObjectiveDef.State)
signal objective_progress_changed(objective_id: StringName, progress: int, goal: int)
signal trigger_fired(trigger_id: StringName, fire_count: int)
signal spawn_requested(group: SpawnGroupDef)
signal message_requested(message: ShowMessageActionDef)
signal weather_requested(weather: SetWeatherActionDef)
signal mission_finished(result: MissionResult)

enum Phase { IDLE = 0, RUNNING = 1, FINISHED = 2 }

var mission: MissionDef
var world: MissionWorld
var phase: Phase = Phase.IDLE
var time_s: float = 0.0
var ticks: int = 0
var result: MissionResult

var _objectives: Array[ObjectiveRuntime] = []
var _objectives_by_id: Dictionary[StringName, ObjectiveRuntime] = {}
var _triggers: Array[TriggerRuntime] = []


## Prepares the runtime state and seeds `Rng`; spawns `spawn_at_start` groups and activates
## `active_at_start` objectives. Asserts on an invalid mission (validated content only).
func start(p_mission: MissionDef, p_world: MissionWorld) -> void:
	var errors: PackedStringArray = p_mission.validate()
	assert(errors.is_empty(), "MissionDirector: invalid mission %s: %s" % [p_mission.id, errors])
	mission = p_mission
	world = p_world
	phase = Phase.RUNNING
	time_s = 0.0
	ticks = 0
	result = null
	_objectives.clear()
	_objectives_by_id.clear()
	_triggers.clear()
	Rng.seed_mission(mission.mission_seed)
	EventLog.record(&"mission", {"event": "start", "id": String(mission.id), "seed": mission.mission_seed})
	for def: ObjectiveDef in mission.objectives:
		var runtime: ObjectiveRuntime = ObjectiveRuntime.new(def)
		_objectives.append(runtime)
		_objectives_by_id[def.id] = runtime
	for def: TriggerDef in mission.triggers:
		_triggers.append(TriggerRuntime.new(def))
	for group: SpawnGroupDef in mission.spawn_groups:
		if group.spawn_at_start:
			_spawn(group)
	for runtime: ObjectiveRuntime in _objectives:
		if runtime.def.active_at_start:
			_activate(runtime)


func _physics_process(delta: float) -> void:
	if phase == Phase.RUNNING and not GameClock.is_paused():
		tick(delta)


## One fixed step: objectives → triggers → end conditions.
func tick(delta: float) -> void:
	if phase != Phase.RUNNING:
		return
	time_s += delta
	ticks += 1
	_evaluate_objectives(delta)
	_evaluate_triggers()
	_check_end()


func objective_state(objective_id: StringName) -> ObjectiveDef.State:
	var runtime: ObjectiveRuntime = _objectives_by_id.get(objective_id)
	return runtime.state if runtime != null else ObjectiveDef.State.INACTIVE


func objective_runtime(objective_id: StringName) -> ObjectiveRuntime:
	return _objectives_by_id.get(objective_id)


func objectives() -> Array[ObjectiveRuntime]:
	return _objectives


func trigger_fires(trigger_id: StringName) -> int:
	for runtime: TriggerRuntime in _triggers:
		if runtime.def.id == trigger_id:
			return runtime.fires
	return 0


## Remaining time of the mission limit (INF without one).
func time_left() -> float:
	if mission == null or mission.time_limit_s <= 0.0:
		return INF
	return maxf(mission.time_limit_s - time_s, 0.0)


## Ends the mission now as a failure (quit from the pause menu).
func abort() -> void:
	if phase == Phase.RUNNING:
		_finish(MissionResult.Outcome.FAILURE, MissionResult.Reason.ABORTED)


## Requests a one-way transition; false when it is not allowed (e.g. COMPLETED → ACTIVE).
func set_objective_state(objective_id: StringName, to: ObjectiveDef.State) -> bool:
	var runtime: ObjectiveRuntime = _objectives_by_id.get(objective_id)
	if runtime == null:
		return false
	return _transition(runtime, to)


func _evaluate_objectives(delta: float) -> void:
	for runtime: ObjectiveRuntime in _objectives:
		if not runtime.is_active():
			continue
		var before: int = runtime.progress
		var before_goal: int = runtime.goal
		var next: ObjectiveDef.State = runtime.evaluate(world, mission, time_s, delta)
		_spawn_pending(runtime)
		if runtime.progress != before or runtime.goal != before_goal:
			objective_progress_changed.emit(runtime.def.id, runtime.progress, runtime.goal)
		if next != ObjectiveDef.State.ACTIVE:
			_transition(runtime, next)


func _evaluate_triggers() -> void:
	for runtime: TriggerRuntime in _triggers:
		if runtime.exhausted() or not runtime.enabled:
			continue
		if runtime.update(_conditions_hold(runtime.def)):
			EventLog.record(&"mission", {"event": "trigger", "id": String(runtime.def.id), "fire": runtime.fires})
			trigger_fired.emit(runtime.def.id, runtime.fires)
			for action: TriggerActionDef in runtime.def.actions:
				_run_action(action)


func _conditions_hold(def: TriggerDef) -> bool:
	if def.require_all:
		for condition: TriggerConditionDef in def.conditions:
			if not _condition_holds(condition):
				return false
		return true
	for condition: TriggerConditionDef in def.conditions:
		if _condition_holds(condition):
			return true
	return false


func _condition_holds(condition: TriggerConditionDef) -> bool:
	if condition is TimeConditionDef:
		return time_s >= (condition as TimeConditionDef).after_s
	if condition is AreaEnterConditionDef:
		var area: AreaEnterConditionDef = condition as AreaEnterConditionDef
		return world.any_in_area(area.area_marker, area.who)
	if condition is ObjectiveStateConditionDef:
		var objective: ObjectiveStateConditionDef = condition as ObjectiveStateConditionDef
		return objective_state(objective.objective_id) == objective.state
	if condition is UnitCountConditionDef:
		var count: UnitCountConditionDef = condition as UnitCountConditionDef
		return count.holds(world.team_alive(count.team, count.group_id))
	return false


func _run_action(action: TriggerActionDef) -> void:
	if action is SpawnGroupActionDef:
		var group: SpawnGroupDef = mission.spawn_group((action as SpawnGroupActionDef).group_id)
		if group != null:
			_spawn(group)
	elif action is ActivateObjectiveActionDef:
		var runtime: ObjectiveRuntime = _objectives_by_id.get((action as ActivateObjectiveActionDef).objective_id)
		if runtime != null and runtime.state == ObjectiveDef.State.INACTIVE:
			_activate(runtime)
	elif action is ShowMessageActionDef:
		message_requested.emit(action as ShowMessageActionDef)
	elif action is SetWeatherActionDef:
		weather_requested.emit(action as SetWeatherActionDef)


## Spawns the groups an objective asked for during its evaluation (tutorial step targets).
func _spawn_pending(runtime: ObjectiveRuntime) -> void:
	for group_id: StringName in runtime.pending_spawns:
		var group: SpawnGroupDef = mission.spawn_group(group_id)
		if group != null:
			_spawn(group)
	runtime.pending_spawns.clear()


func _spawn(group: SpawnGroupDef) -> void:
	world.spawn_group(group)
	spawn_requested.emit(group)


func _activate(runtime: ObjectiveRuntime) -> void:
	runtime.losses_at_activation = world.player_losses()
	_transition(runtime, ObjectiveDef.State.ACTIVE)


func _transition(runtime: ObjectiveRuntime, to: ObjectiveDef.State) -> bool:
	var old: ObjectiveDef.State = runtime.state
	if not runtime.transition(to, time_s):
		return false
	EventLog.record(
		&"mission",
		{"event": "objective", "id": String(runtime.def.id), "state": ObjectiveDef.state_name(to), "t": time_s}
	)
	objective_state_changed.emit(runtime.def.id, old, to)
	return true


func _check_end() -> void:
	var primary: ObjectiveRuntime = _objectives_by_id.get(mission.primary_objective().id)
	if world.player_out_of_lives():
		_finish(MissionResult.Outcome.FAILURE, MissionResult.Reason.OUT_OF_LIVES)
	elif primary.state == ObjectiveDef.State.FAILED or _stage_failed():
		_finish(MissionResult.Outcome.FAILURE, MissionResult.Reason.PRIMARY_FAILED)
	elif primary.state == ObjectiveDef.State.COMPLETED:
		_finish(MissionResult.Outcome.SUCCESS, MissionResult.Reason.PRIMARY_COMPLETED)
	elif mission.time_limit_s > 0.0 and time_s >= mission.time_limit_s:
		_finish(MissionResult.Outcome.FAILURE, MissionResult.Reason.TIME_LIMIT)


## A failed stage objective (M7-05) fails the mission like a failed primary.
func _stage_failed() -> bool:
	for runtime: ObjectiveRuntime in _objectives:
		if runtime.def.role == ObjectiveDef.Role.STAGE and runtime.state == ObjectiveDef.State.FAILED:
			return true
	return false


func _finish(outcome: MissionResult.Outcome, reason: MissionResult.Reason) -> void:
	for runtime: ObjectiveRuntime in _objectives:
		if runtime.is_active():
			_transition(runtime, runtime.final_state())
		elif runtime.state == ObjectiveDef.State.INACTIVE:
			_transition(runtime, ObjectiveDef.State.FAILED)
	phase = Phase.FINISHED
	result = _build_result(outcome, reason)
	EventLog.record(&"mission", {"event": "finish"}.merged(result.to_dict()))
	mission_finished.emit(result)


func _build_result(outcome: MissionResult.Outcome, reason: MissionResult.Reason) -> MissionResult:
	var r: MissionResult = MissionResult.new()
	r.mission_id = mission.id
	r.outcome = outcome
	r.reason = reason
	r.time_s = time_s
	r.kills = world.kills()
	var secondaries: int = 0
	var secondaries_done: int = 0
	var bonus_done: bool = false
	for runtime: ObjectiveRuntime in _objectives:
		r.objective_states[runtime.def.id] = runtime.state
		var done: bool = runtime.state == ObjectiveDef.State.COMPLETED
		match runtime.def.role:
			ObjectiveDef.Role.SECONDARY:
				secondaries += 1
				secondaries_done += 1 if done else 0
			ObjectiveDef.Role.BONUS:
				bonus_done = bonus_done or done
	var success: bool = outcome == MissionResult.Outcome.SUCCESS
	r.stars = MissionResult.compute_stars(success, secondaries, secondaries_done, bonus_done)
	if success:
		r.star_reasons.append("primary objective completed")
		if secondaries_done >= secondaries:
			r.star_reasons.append("all secondary objectives completed")
		if bonus_done:
			r.star_reasons.append("bonus objective completed")
		r.credits = mission.rewards.credits_for(r.stars, r.kills)
	else:
		r.credits = mission.rewards.per_kill_credits * r.kills
	return r
