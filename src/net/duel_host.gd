# SPDX-License-Identifier: GPL-2.0-only
## Host side of a running duel: the real simulation (docs/12-multiplayer.md §3).
##
## Per physics tick: `before_tick()`; when it returns true the arena moves (aircraft, then pools);
## then `after_tick()`. Only this class changes score and lives; HP changes through the host's pools.
class_name DuelHost
extends RefCounted

signal score_changed(blue: int, red: int)

const SNAPSHOT_INTERVAL: int = 3
## The guest keeps drawing the opponent's gunfire this long after the last round.
const FIRING_HOLD_TICKS: int = 12
const MAX_SCORE: int = 255

var session: NetSession
var arena: DuelArena
var guest_input: NetInputSource = NetInputSource.new()
var tick: int = 0
var blue_score: int = 0
var red_score: int = 0
var blue_life: int = 1
var red_life: int = 1

var _event_sequence: int = 0
## Tick of the pending respawn per aircraft, 0 = none.
var _blue_respawn: int = 0
var _red_respawn: int = 0
var _blue_gun: GunActivity = GunActivity.new()
var _red_gun: GunActivity = GunActivity.new()


## Tells whether a gun fired recently, including shots of the auto-fire assist.
class GunActivity:
	extends RefCounted
	var _rounds: int = 0
	var _hold: int = 0

	func update(gun: GunController) -> bool:
		_hold = maxi(_hold - 1, 0)
		if gun != null and gun.rounds_fired_total != _rounds:
			_rounds = gun.rounds_fired_total
			_hold = FIRING_HOLD_TICKS
		return _hold > 0


func _init(p_session: NetSession, p_arena: DuelArena) -> void:
	session = p_session
	arena = p_arena
	arena.red.input_source = guest_input
	if arena.red.primary_gun != null:
		var options: int = session.peer_options
		arena.red.primary_gun.aim_assist_enabled = (options & NetMessage.Hello.OPTION_AIM_ASSIST) != 0
		arena.red.primary_gun.auto_fire_enabled = (options & NetMessage.Hello.OPTION_AUTO_FIRE) != 0
	session.message_received.connect(_on_message)
	for aircraft: Aircraft in [arena.blue, arena.red]:
		var team: Team.Faction = aircraft.definition.team
		aircraft.destroyed.connect(_on_destroyed.bind(team))
		aircraft.flares_released.connect(_on_flares.bind(team))
		if aircraft.missile_launcher != null:
			aircraft.missile_launcher.launched.connect(_on_missile.bind(team))


## True when the arena has to be simulated in this tick. The match starts to move when the first
## guest input is buffered, so that host tick 1 already uses guest tick 1.
func before_tick() -> bool:
	session.poll()
	if session.state != NetSession.State.RUNNING or (tick == 0 and not guest_input.is_primed()):
		return false
	tick += 1
	guest_input.advance()
	if _blue_respawn == tick:
		blue_life += 1
		arena.blue.respawn(arena.blue_spawn, arena.blue_heading)
	if _red_respawn == tick:
		red_life += 1
		arena.red.respawn(arena.red_spawn, arena.red_heading)
	return true


func after_tick() -> void:
	var blue_firing: bool = _blue_gun.update(arena.blue.primary_gun)
	var red_firing: bool = _red_gun.update(arena.red.primary_gun)
	if tick % SNAPSHOT_INTERVAL == 0:
		send_snapshot(blue_firing, red_firing)


func send_snapshot(blue_firing: bool = false, red_firing: bool = false) -> void:
	var snapshot: NetMessage.Snapshot = NetMessage.Snapshot.new()
	snapshot.host_tick = tick
	snapshot.acked_guest_tick = guest_input.acked_tick
	snapshot.blue = AircraftNetState.capture(arena.blue, blue_life, blue_firing)
	snapshot.red = AircraftNetState.capture(arena.red, red_life, red_firing)
	session.send(snapshot, NetTransport.Channel.UNRELIABLE)


func send_event(kind: NetMessage.Event.Kind, team: Team.Faction, value: int = 0) -> void:
	_event_sequence = (_event_sequence + 1) & 0xFFFF
	var event: NetMessage.Event = NetMessage.Event.new()
	event.sequence = _event_sequence
	event.host_tick = tick
	event.kind = kind
	event.team = team
	event.blue_score = blue_score
	event.red_score = red_score
	event.value = clampi(value, 0, 255)
	session.send(event, NetTransport.Channel.RELIABLE)


func _on_message(message: NetMessage) -> void:
	if message is NetMessage.InputFrame:
		guest_input.receive(message as NetMessage.InputFrame)


func _on_destroyed(_killer: Node, team: Team.Faction) -> void:
	# A duel has only two aircraft, so every loss is a point for the other side.
	if team == Team.Faction.BLUE:
		red_score = mini(red_score + 1, MAX_SCORE)
		_blue_respawn = tick + arena.respawn_ticks
	else:
		blue_score = mini(blue_score + 1, MAX_SCORE)
		_red_respawn = tick + arena.respawn_ticks
	send_event(NetMessage.Event.Kind.DEATH, team)
	score_changed.emit(blue_score, red_score)


func _on_flares(_charges_left: int, decoyed: int, team: Team.Faction) -> void:
	send_event(NetMessage.Event.Kind.FLARES, team, decoyed)


func _on_missile(_target: CombatTarget, team: Team.Faction) -> void:
	send_event(NetMessage.Event.Kind.MISSILE_LAUNCH, team)
