# SPDX-License-Identifier: GPL-2.0-only
## Guest side of a running duel: own aircraft predicted, everything else shown as the host decided
## (docs/12-multiplayer.md §3).
##
## Per physics tick: `before_tick()`; when it returns true the arena moves (aircraft, then pools);
## then `after_tick()`. HP, lives, ammunition and score come only from the host. Guns are drawn at
## once; missiles and flares appear when the host's event arrives.
class_name DuelGuest
extends RefCounted

signal score_changed(blue: int, red: int)
signal match_ended(winner: Team.Faction)

var session: NetSession
var arena: DuelArena
## The player's real controls; polled here once per tick, also while the aircraft is destroyed.
var controls: InputSource
var own: AircraftPredictor
var remote: AircraftPredictor
var tick: int = 0
var last_host_tick: int = 0
var blue_score: int = 0
var red_score: int = 0
var blue_life: int = 1
var red_life: int = 1

var _own_input: HeldInputSource = HeldInputSource.new()
var _remote_input: HeldInputSource = HeldInputSource.new()
var _recent: Array[ControlIntent] = []
var _last_event: int = 0


func _init(p_session: NetSession, p_arena: DuelArena, p_controls: InputSource) -> void:
	session = p_session
	arena = p_arena
	controls = p_controls
	own = AircraftPredictor.new(arena.red)
	remote = AircraftPredictor.new(arena.blue)
	arena.red.input_source = _own_input
	arena.blue.input_source = _remote_input
	arena.red.health.is_replica = true
	arena.blue.health.is_replica = true
	if arena.blue.primary_gun != null:
		# The host tells when its guns fire.
		arena.blue.primary_gun.auto_fire_enabled = false
	session.message_received.connect(_on_message)


func before_tick() -> bool:
	own.fade()
	remote.fade()
	session.poll()
	if session.state != NetSession.State.RUNNING:
		return false
	tick += 1
	var intent: ControlIntent = NetMessage.InputFrame.quantize(controls.poll(tick - 1))
	own.remember_intent(tick, intent)
	_recent.append(intent)
	if _recent.size() > NetMessage.InputFrame.MAX_INTENTS:
		_recent.remove_at(0)
	_own_input.intent = intent.copy()
	_own_input.intent.fire_secondary = false
	_own_input.intent.special = false
	return true


func after_tick() -> void:
	if not arena.red.is_destroyed():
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
	if _apply_life(own, snapshot.red, red_life):
		own.correct_own(snapshot.red, acked, tick, snapshot.red.life != red_life)
	if _apply_life(remote, snapshot.blue, blue_life):
		remote.correct_remote(snapshot.blue, tick - acked, snapshot.blue.life != blue_life)
	red_life = snapshot.red.life
	blue_life = snapshot.blue.life
	_remote_input.intent.steer = snapshot.blue.steer
	_remote_input.intent.fire_primary = snapshot.blue.is_firing


## HP, ammunition and life number; returns true when the aircraft is flying.
func _apply_life(predictor: AircraftPredictor, state: AircraftNetState, known_life: int) -> bool:
	var aircraft: Aircraft = predictor.aircraft
	if state.life != known_life:
		predictor.respawn(state)
	var opponent: Aircraft = arena.opponent_of(aircraft)
	aircraft.health.sync_hp(state.hp, opponent, opponent.definition.team)
	aircraft.sync_ammo(state.gun_ammo, state.secondary_ammo, state.flares)
	return not aircraft.is_destroyed()


func _apply_event(event: NetMessage.Event) -> void:
	if not NetCodec.is_newer_sequence(event.sequence, _last_event):
		return
	_last_event = event.sequence
	var aircraft: Aircraft = arena.aircraft_of(event.team)
	match event.kind:
		NetMessage.Event.Kind.MISSILE_LAUNCH:
			aircraft.show_missile_launch(arena.opponent_of(aircraft).combat_target)
		NetMessage.Event.Kind.FLARES:
			aircraft.show_flares(event.value)
	if event.blue_score != blue_score or event.red_score != red_score:
		blue_score = event.blue_score
		red_score = event.red_score
		score_changed.emit(blue_score, red_score)
	if event.kind == NetMessage.Event.Kind.MATCH_END:
		match_ended.emit(event.team)
