# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission radio chatter (M7-07; docs/assets/13-audio.md §4).
##
## Listens to mission events (objectives, mission end, player kills and hits, incoming missiles, player
## and wingman losses, ground battle captures, Red aircraft taking off) and turns them into radio
## lines from the `RadioChatterDef` catalogue. Rules:
## - each cue has a cooldown; a cue picks one of its lines, never the same line twice in a row;
## - a non-urgent line is dropped while another line is on air (or within `min_gap_s` after it);
##   urgent lines (missile, losses, mission end) always queue;
## - scripted mission messages (ShowMessage actions) count as radio traffic too;
## - wingman lines are spoken by Command when the player flies without wingmen;
## - every Red aircraft group is announced once (intercepted radio).
## Output: `line_requested` with a `ShowMessageActionDef` (the HUD radio box queues, subtitles and plays
## the squelch / voice). Time advances in `_physics_process` (mission time; deterministic, `radio` Rng
## stream), so chatter does not depend on the frame rate.
class_name RadioChatter
extends Node

signal line_requested(message: ShowMessageActionDef)

var chatter: RadioChatterDef
var player: Aircraft
var has_wingmen: bool = false
## Mission time seen by the chatter.
var now: float = 0.0
## Lines sent (diagnostics, tests).
var sent: Array[StringName] = []

var _on_air_until: float = -INF
var _next_allowed: Dictionary[int, float] = {}
var _last_line: Dictionary[int, int] = {}
var _announced_groups: Dictionary[StringName, bool] = {}
var _incoming: int = 0
var _rng: RandomNumberGenerator


func _init(p_chatter: RadioChatterDef) -> void:
	chatter = p_chatter
	_rng = Rng.stream(&"radio")


func _physics_process(delta: float) -> void:
	now += delta


## Connects every event source the mission has (null arguments are skipped).
func bind(
	director: MissionDirector,
	session: CombatSession,
	p_player: Aircraft,
	spawner: Spawner,
	wingmen: WingmanSquad,
	ground_battle: GroundBattle
) -> void:
	player = p_player
	has_wingmen = wingmen != null
	if director != null:
		director.objective_state_changed.connect(_on_objective_state_changed.bind(director))
		director.mission_finished.connect(_on_mission_finished)
		director.message_requested.connect(_on_scripted_message)
	if session != null:
		session.kill_recorded.connect(_on_kill_recorded)
		session.player_died.connect(_on_player_died)
	if player != null:
		player.health.damaged.connect(_on_player_damaged)
		player.combat_target.threat_changed.connect(_on_threat_changed)
	if spawner != null:
		spawner.unit_spawned.connect(_on_unit_spawned)
	if wingmen != null:
		wingmen.wingman_lost.connect(func(_wingman: Aircraft) -> void: say(RadioCueDef.Event.WINGMAN_LOST))
	if ground_battle != null:
		ground_battle.point_owner_changed.connect(_on_point_owner_changed)


## Plays the cue of `event` if its rules allow it; returns true when a line was sent.
func say(event: RadioCueDef.Event) -> bool:
	var cue: RadioCueDef = chatter.cue(event) if chatter != null else null
	if cue == null or cue.line_keys.is_empty():
		return false
	var allowed_at: float = _next_allowed.get(event, -INF)
	if now < allowed_at:
		return false
	if not cue.urgent and now < _on_air_until + chatter.min_gap_s:
		return false
	var index: int = _pick(event, cue.line_keys.size())
	var message: ShowMessageActionDef = ShowMessageActionDef.new()
	message.text_key = cue.line_keys[index]
	message.speaker = cue.speaker
	if cue.speaker == ShowMessageActionDef.Speaker.WINGMAN and not has_wingmen:
		message.speaker = ShowMessageActionDef.Speaker.COMMAND
	message.duration_s = cue.duration_s
	_next_allowed[event] = now + cue.cooldown_s
	_on_air_until = maxf(_on_air_until, now) + cue.duration_s
	sent.append(message.text_key)
	line_requested.emit(message)
	return true


func _pick(event: int, count: int) -> int:
	if count <= 1:
		return 0
	var last: int = _last_line.get(event, -1)
	var index: int = _rng.randi_range(0, count - 2 if last >= 0 else count - 1)
	if last >= 0 and index >= last:
		index += 1
	_last_line[event] = index
	return index


func _on_objective_state_changed(
	objective_id: StringName, _old: ObjectiveDef.State, new_state: ObjectiveDef.State, director: MissionDirector
) -> void:
	var runtime: ObjectiveRuntime = director.objective_runtime(objective_id)
	if runtime != null and runtime.def.role == ObjectiveDef.Role.BONUS:
		return
	if new_state == ObjectiveDef.State.COMPLETED:
		say(RadioCueDef.Event.OBJECTIVE_COMPLETED)
	elif new_state == ObjectiveDef.State.FAILED:
		say(RadioCueDef.Event.OBJECTIVE_FAILED)


func _on_mission_finished(result: MissionResult) -> void:
	if result.reason == MissionResult.Reason.ABORTED:
		return
	var success: bool = result.outcome == MissionResult.Outcome.SUCCESS
	say(RadioCueDef.Event.MISSION_SUCCESS if success else RadioCueDef.Event.MISSION_FAILURE)


func _on_scripted_message(message: ShowMessageActionDef) -> void:
	_on_air_until = maxf(_on_air_until, now) + message.duration_s


func _on_kill_recorded(_killer_id: StringName, _victim_id: StringName, by_player: bool) -> void:
	if by_player:
		say(RadioCueDef.Event.PLAYER_KILL)


func _on_player_damaged(_applied: float, _info: DamageInfo) -> void:
	if player != null and not player.health.is_dead() and player.health.ratio() < chatter.hit_hp_fraction:
		say(RadioCueDef.Event.PLAYER_HIT)


func _on_threat_changed(_locks: int, incoming_missiles: int) -> void:
	if incoming_missiles > _incoming:
		say(RadioCueDef.Event.MISSILE_INCOMING)
	_incoming = incoming_missiles


func _on_player_died(lives_left: int) -> void:
	if lives_left > 0:
		say(RadioCueDef.Event.PLAYER_DOWN)


func _on_point_owner_changed(_index: int, team: Team.Faction) -> void:
	if team == Team.Faction.BLUE:
		say(RadioCueDef.Event.POINT_CAPTURED)
	elif team == Team.Faction.RED:
		say(RadioCueDef.Event.POINT_LOST)


func _on_unit_spawned(unit: Node3D, group_id: StringName) -> void:
	var aircraft: Aircraft = unit as Aircraft
	if aircraft == null or _announced_groups.has(group_id):
		return
	if aircraft.combat_target.team() != Team.Faction.RED:
		return
	_announced_groups[group_id] = true
	say(RadioCueDef.Event.ENEMY_AIR_CONTACT)
