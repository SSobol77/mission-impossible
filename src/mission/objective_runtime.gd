# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Runtime state of one objective: the one-way state machine INACTIVE → ACTIVE → COMPLETED | FAILED
## (docs/03-architecture.md §4.4) and its progress. Evaluation per kind lives in `evaluate()`.
class_name ObjectiveRuntime
extends RefCounted

var def: ObjectiveDef
var state: ObjectiveDef.State = ObjectiveDef.State.INACTIVE
var activated_at: float = -1.0
var finished_at: float = -1.0
## Progress for the HUD: `progress` of `goal` (e.g. targets destroyed, photos taken).
var progress: int = 0
var goal: int = 1

## ReconTargets: seconds spent in range per marker, and photographed markers.
var photo_timers: Dictionary[StringName, float] = {}
var photographed: Dictionary[StringName, bool] = {}
## SurviveFor: player losses when the objective became active.
var losses_at_activation: int = 0
## Tutorial: index of the current step (== steps done), its accumulated hold time, kills credited
## to it, destroyed count already seen for its target group, remaining pause before it starts
## (> 0 between steps), whether its start actions ran, and whether the last kill came from the
## wrong band (HUD feedback; the target is spawned again).
var step_index: int = 0
var step_held_s: float = 0.0
var step_credited: int = 0
var step_destroyed_seen: int = 0
var step_gap_left: float = 0.0
var step_started: bool = false
var step_wrong_band: bool = false
## Loops and rolls flown before the current step began.
var step_figures_seen: Vector2i = Vector2i.ZERO
## HoldPoint: seconds the point has been owned by the objective's team without interruption.
var held_s: float = 0.0
## DestroyTargets with a fail area: targets that reached it so far (HUD).
var breached: int = 0
## Spawn group ids the director must spawn after this evaluation (drained by the director).
var pending_spawns: Array[StringName] = []


func _init(p_def: ObjectiveDef) -> void:
	def = p_def


func is_active() -> bool:
	return state == ObjectiveDef.State.ACTIVE


func is_done() -> bool:
	return state == ObjectiveDef.State.COMPLETED or state == ObjectiveDef.State.FAILED


## Allowed transitions only: INACTIVE→ACTIVE, ACTIVE→COMPLETED, ACTIVE→FAILED, INACTIVE→FAILED
## (never achieved by mission end). Returns false (and changes nothing) for any other request.
static func can_transition(from: ObjectiveDef.State, to: ObjectiveDef.State) -> bool:
	match from:
		ObjectiveDef.State.INACTIVE:
			return to == ObjectiveDef.State.ACTIVE or to == ObjectiveDef.State.FAILED
		ObjectiveDef.State.ACTIVE:
			return to == ObjectiveDef.State.COMPLETED or to == ObjectiveDef.State.FAILED
		_:
			return false


func transition(to: ObjectiveDef.State, now: float) -> bool:
	if not can_transition(state, to):
		return false
	state = to
	if to == ObjectiveDef.State.ACTIVE:
		activated_at = now
	else:
		finished_at = now
	return true


## Evaluates an ACTIVE objective; returns the state it should move to (or ACTIVE to stay).
func evaluate(world: MissionWorld, mission: MissionDef, now: float, delta: float) -> ObjectiveDef.State:
	if def.time_limit_s > 0.0 and now - activated_at >= def.time_limit_s:
		return ObjectiveDef.State.FAILED
	var next: ObjectiveDef.State = ObjectiveDef.State.ACTIVE
	if def is DestroyTargetsDef:
		next = _destroy(world, mission, def as DestroyTargetsDef)
	elif def is ReconTargetsDef:
		next = _recon(world, def as ReconTargetsDef, delta)
	elif def is ProtectAssetDef:
		next = _protect(world, mission, def as ProtectAssetDef, now)
	elif def is SurviveForDef:
		next = _survive(world, def as SurviveForDef, now)
	elif def is ReachAreaDef:
		next = _reach(world, def as ReachAreaDef)
	elif def is EscortUnitDef:
		next = _escort(world, mission, def as EscortUnitDef)
	elif def is TutorialDef:
		next = _tutorial(world, def as TutorialDef, delta)
	elif def is HoldPointDef:
		next = _hold(world, def as HoldPointDef, delta)
	return next


## Tutorial step shown now; null between steps (pause), when done, or for other objective kinds.
func current_step() -> TutorialStepDef:
	if not (def is TutorialDef) or step_gap_left > 0.0:
		return null
	var steps: Array[TutorialStepDef] = (def as TutorialDef).steps
	return steps[step_index] if step_index < steps.size() else null


## State at mission end for an objective still ACTIVE: "hold until the end" objectives complete
## (ProtectAsset without duration, SurviveFor with no_losses as a mission-long bonus); others fail.
func final_state() -> ObjectiveDef.State:
	if def is ProtectAssetDef and (def as ProtectAssetDef).duration_s <= 0.0:
		return ObjectiveDef.State.COMPLETED
	return ObjectiveDef.State.FAILED


static func _group_destroyed(world: MissionWorld, group_id: StringName) -> int:
	return maxi(world.group_spawned(group_id) - world.group_alive(group_id), 0)


static func _group_count(mission: MissionDef, group_id: StringName) -> int:
	var group: SpawnGroupDef = mission.spawn_group(group_id)
	return group.count if group != null else 0


func _destroy(world: MissionWorld, mission: MissionDef, d: DestroyTargetsDef) -> ObjectiveDef.State:
	if d.fail_area_marker != &"" and d.fail_count > 0:
		breached = 0
		for group_id: StringName in d.target_groups():
			breached += world.group_entered_area(group_id, d.fail_area_marker)
		if breached >= d.fail_count:
			return ObjectiveDef.State.FAILED
	var total: int = 0
	var destroyed: int = 0
	for marker: StringName in d.target_markers:
		var placed: int = world.marker_units_total(marker)
		total += placed
		destroyed += placed - world.marker_units_alive(marker)
	for group_id: StringName in d.target_groups():
		total += _group_count(mission, group_id)
		destroyed += _group_destroyed(world, group_id)
	goal = d.required if d.required > 0 else total
	progress = mini(destroyed, goal)
	return ObjectiveDef.State.COMPLETED if goal > 0 and destroyed >= goal else ObjectiveDef.State.ACTIVE


func _recon(world: MissionWorld, d: ReconTargetsDef, delta: float) -> ObjectiveDef.State:
	var alive: bool = world.player_alive()
	var at: Vector2 = world.player_ground_position()
	var rate: float = 1.0
	if d.requires_camera and not world.player_has_recon_camera():
		rate = d.pod_rate
	elif d.requires_camera and not world.player_camera_active():
		rate = 0.0
	for marker: StringName in d.target_markers:
		if photographed.has(marker):
			continue
		var in_range: bool = alive and at.distance_to(world.marker_position(marker)) <= d.photo_range_m
		in_range = in_range and rate > 0.0
		# Leaving the range (or dying) restarts that photo.
		photo_timers[marker] = photo_timers.get(marker, 0.0) + delta * rate if in_range else 0.0
		if photo_timers[marker] >= d.photo_time_s:
			photographed[marker] = true
	goal = d.required if d.required > 0 else d.target_markers.size()
	progress = mini(photographed.size(), goal)
	return ObjectiveDef.State.COMPLETED if photographed.size() >= goal else ObjectiveDef.State.ACTIVE


func _protect(world: MissionWorld, mission: MissionDef, d: ProtectAssetDef, now: float) -> ObjectiveDef.State:
	var survivors: int = 0
	for marker: StringName in d.asset_markers:
		survivors += world.marker_units_alive(marker)
	if d.asset_group != &"":
		survivors += _group_count(mission, d.asset_group) - _group_destroyed(world, d.asset_group)
	goal = d.min_survivors
	progress = survivors
	if survivors < d.min_survivors:
		return ObjectiveDef.State.FAILED
	if d.duration_s > 0.0 and now - activated_at >= d.duration_s:
		return ObjectiveDef.State.COMPLETED
	return ObjectiveDef.State.ACTIVE


func _survive(world: MissionWorld, d: SurviveForDef, now: float) -> ObjectiveDef.State:
	if world.player_out_of_lives():
		return ObjectiveDef.State.FAILED
	if d.no_losses and world.player_losses() > losses_at_activation:
		return ObjectiveDef.State.FAILED
	goal = ceili(d.duration_s)
	progress = mini(floori(now - activated_at), goal)
	return ObjectiveDef.State.COMPLETED if now - activated_at >= d.duration_s else ObjectiveDef.State.ACTIVE


func _reach(world: MissionWorld, d: ReachAreaDef) -> ObjectiveDef.State:
	goal = 1
	progress = 0
	if not world.player_alive():
		return ObjectiveDef.State.ACTIVE
	if not world.area_contains(d.area_marker, world.player_ground_position()):
		return ObjectiveDef.State.ACTIVE
	if not d.any_band and world.player_band() != d.band:
		return ObjectiveDef.State.ACTIVE
	progress = 1
	return ObjectiveDef.State.COMPLETED


func _escort(world: MissionWorld, mission: MissionDef, d: EscortUnitDef) -> ObjectiveDef.State:
	var survivors: int = _group_count(mission, d.escort_group) - _group_destroyed(world, d.escort_group)
	var arrived: int = world.group_alive_in_area(d.escort_group, d.destination_marker)
	goal = d.min_survivors
	progress = mini(arrived, goal)
	if survivors < d.min_survivors:
		return ObjectiveDef.State.FAILED
	return ObjectiveDef.State.COMPLETED if arrived >= d.min_survivors else ObjectiveDef.State.ACTIVE


func _hold(world: MissionWorld, d: HoldPointDef, delta: float) -> ObjectiveDef.State:
	held_s = held_s + delta if world.capture_owner(d.capture_marker) == d.team else 0.0
	goal = ceili(d.hold_s)
	progress = mini(floori(held_s), goal)
	return ObjectiveDef.State.COMPLETED if held_s >= d.hold_s else ObjectiveDef.State.ACTIVE


func _tutorial(world: MissionWorld, d: TutorialDef, delta: float) -> ObjectiveDef.State:
	goal = d.steps.size()
	progress = step_index
	if step_index >= d.steps.size():
		return ObjectiveDef.State.COMPLETED
	if step_gap_left > 0.0:
		step_gap_left -= delta
		if step_gap_left > 0.0:
			return ObjectiveDef.State.ACTIVE
		step_gap_left = 0.0
	var step: TutorialStepDef = d.steps[step_index]
	if not step_started:
		step_started = true
		step_held_s = 0.0
		step_credited = 0
		step_wrong_band = false
		step_figures_seen = world.player_figures()
		step_destroyed_seen = _group_destroyed(world, step.target_group) if step.target_group != &"" else 0
		if step.spawn_group != &"":
			pending_spawns.append(step.spawn_group)
	if not _step_done(world, step, delta):
		return ObjectiveDef.State.ACTIVE
	step_index += 1
	progress = step_index
	step_started = false
	step_gap_left = d.step_gap_s
	return ObjectiveDef.State.COMPLETED if step_index >= d.steps.size() else ObjectiveDef.State.ACTIVE


func _step_done(world: MissionWorld, step: TutorialStepDef, delta: float) -> bool:
	var alive: bool = world.player_alive()
	match step.check:
		TutorialStepDef.Check.REACH_BAND:
			if not (alive and world.player_band() == step.band):
				return false
			step_held_s += delta
			return step_held_s >= step.hold_s
		TutorialStepDef.Check.DESTROY_GROUP:
			var destroyed: int = _group_destroyed(world, step.target_group)
			var fresh: int = destroyed - step_destroyed_seen
			if fresh < 0:
				step_destroyed_seen = destroyed
			if fresh > 0:
				step_destroyed_seen = destroyed
				if step.any_band or (alive and world.player_band() == step.band):
					step_credited += fresh
					step_wrong_band = false
				else:
					# Destroyed from the wrong band: put the target back and say why.
					step_wrong_band = true
					pending_spawns.append(step.target_group)
			return step_credited >= step.required
		TutorialStepDef.Check.LOOP:
			return alive and world.player_figures().x > step_figures_seen.x
		TutorialStepDef.Check.BARREL_ROLL:
			return alive and world.player_figures().y > step_figures_seen.y
		_:
			if alive and step.input_held(world.player_intent()):
				step_held_s += delta
			return step_held_s >= step.hold_s
