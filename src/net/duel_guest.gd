# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Guest side of a running duel: own aircraft predicted, everything else shown as the host decided
## (docs/12-multiplayer.md §3).
##
## Per physics tick: `session.poll()`, `before_tick()`; when it returns true the world moves (aircraft, then pools);
## then `after_tick()`. HP, lives, ammunition and score come only from the host. Guns are drawn at
## once; missiles and flares appear when the host's event arrives.
class_name DuelGuest
extends RefCounted

signal score_changed(blue: int, red: int)
signal match_ended(winner: Team.Faction)

var session: NetSession
var world: DuelWorld
## The player's real controls; polled here once per tick, also while the aircraft is destroyed.
var controls: InputSource
var own: AircraftPredictor
var remote: AircraftPredictor
var tick: int = 0
var last_host_tick: int = 0
var blue_score: int = 0
var red_score: int = 0

## Life numbers of the last snapshot; a change means a respawn.
var _own_life: int = 1
var _remote_life: int = 1
var _own_input: HeldInputSource = HeldInputSource.new()
var _remote_input: HeldInputSource = HeldInputSource.new()
var _recent: Array[ControlIntent] = []
var _last_event: int = 0


func _init(p_session: NetSession, p_world: DuelWorld, p_controls: InputSource) -> void:
	session = p_session
	world = p_world
	controls = p_controls
	own = AircraftPredictor.new(world.guest_aircraft())
	remote = AircraftPredictor.new(world.host_aircraft())
	own.aircraft.input_source = _own_input
	remote.aircraft.input_source = _remote_input
	own.aircraft.health.is_replica = true
	remote.aircraft.health.is_replica = true
	session.message_received.connect(_on_message)


func before_tick() -> bool:
	own.fade()
	remote.fade()
	if session.state != NetSession.State.RUNNING:
		return false
	tick += 1
	var intent: ControlIntent = NetMessage.InputFrame.quantize(controls.poll(tick - 1))
	own.remember_intent(tick, intent)
	if intent.autopilot and own.aircraft.flight.airframe != null:
		var lever: float = own.aircraft.flight.airframe.autopilot_lever()
		if is_finite(lever):
			controls.follow_lever(lever)
	_recent.append(intent)
	if _recent.size() > NetMessage.InputFrame.MAX_INTENTS:
		_recent.remove_at(0)
	_own_input.intent = intent.copy()
	_own_input.intent.fire_secondary = false
	_own_input.intent.special = false
	return true


func life_of(team: Team.Faction) -> int:
	return _own_life if world.aircraft_of(team) == own.aircraft else _remote_life


func after_tick() -> void:
	if not own.aircraft.is_destroyed():
		own.remember_motion(tick)
	var frame: NetMessage.InputFrame = NetMessage.InputFrame.new()
	frame.newest_tick = tick
	frame.intents = _recent
	session.send(frame, NetTransport.Channel.UNRELIABLE)


func _on_message(message: NetMessage) -> void:
	if message is NetMessage.Snapshot:
		_apply_snapshot(message as NetMessage.Snapshot)
	elif message is NetMessage.Event:
		_apply_event(message as NetMessage.Event)


func _apply_snapshot(snapshot: NetMessage.Snapshot) -> void:
	if snapshot.host_tick <= last_host_tick or snapshot.acked_guest_tick > tick:
		return
	last_host_tick = snapshot.host_tick
	var acked: int = snapshot.acked_guest_tick
	var is_blue_remote: bool = remote.aircraft == world.blue
	var own_state: AircraftNetState = snapshot.red if is_blue_remote else snapshot.blue
	var remote_state: AircraftNetState = snapshot.blue if is_blue_remote else snapshot.red
	if _apply_life(own, own_state, _own_life):
		own.correct_own(own_state, acked, tick, own_state.life != _own_life)
	if _apply_life(remote, remote_state, _remote_life):
		remote.correct_remote(remote_state, tick - acked, remote_state.life != _remote_life)
	_own_life = own_state.life
	_remote_life = remote_state.life
	_remote_input.intent.steer = remote_state.steer
	_remote_input.intent.pitch = remote_state.stick
	_remote_input.intent.yaw = remote_state.rudder
	_remote_input.intent.assist = remote_state.has_assist
	_remote_input.intent.by_hand = remote_state.is_by_hand
	_remote_input.intent.trim = remote_state.trim
	_remote_input.intent.fire_primary = remote_state.is_firing


## HP, ammunition and life number; returns true when the aircraft is flying.
func _apply_life(predictor: AircraftPredictor, state: AircraftNetState, known_life: int) -> bool:
	var aircraft: Aircraft = predictor.aircraft
	if state.life != known_life:
		predictor.respawn(state)
	var opponent: Aircraft = world.opponent_of(aircraft)
	aircraft.health.sync_hp(state.hp, opponent, opponent.definition.team)
	aircraft.sync_ammo(state.gun_ammo, state.secondary_ammo, state.flares)
	return not aircraft.is_destroyed()


func _apply_event(event: NetMessage.Event) -> void:
	if not NetCodec.is_newer_sequence(event.sequence, _last_event):
		return
	_last_event = event.sequence
	var aircraft: Aircraft = world.aircraft_of(event.team)
	match event.kind:
		NetMessage.Event.Kind.MISSILE_LAUNCH:
			aircraft.show_missile_launch(world.opponent_of(aircraft).combat_target)
		NetMessage.Event.Kind.FLARES:
			aircraft.show_flares(event.value)
	if event.blue_score != blue_score or event.red_score != red_score:
		blue_score = event.blue_score
		red_score = event.red_score
		score_changed.emit(blue_score, red_score)
	if event.kind == NetMessage.Event.Kind.MATCH_END:
		session.finish_match()
		match_ended.emit(event.team)
