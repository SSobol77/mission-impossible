# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One side of the two-process duel probe (M9-08, started by tools/duel_probe.py): plays MATCHES short
## matches on 127.0.0.1 with an AI pilot and prints one JSON report with what this side saw.
## Env: DUEL_ROLE = host | guest, DUEL_SEED (pilot randomness), DUEL_LIMIT_S (time limit of a match),
## DUEL_INTERNET = 1 for a room of the signalling service (SKY_CLANS_SIGNAL_URL) and WebRTC instead of
## ENet: the host prints "duel_room <code>", the guest gets the code in DUEL_ROOM.
## Exit 0 after all matches, 1 when the session ended early or the time ran out.
extends Node

const DUEL: DuelDef = preload("res://content/multiplayer/duel.tres")
const PILOT: AiProfileDef = preload("res://content/ai/fighter_pilot.tres")
const LOOPBACK: String = "127.0.0.1"
const MATCHES: int = 2

var _is_host: bool = false
var _is_internet: bool = false
var _def: DuelDef
var _link: DuelLink
var _game: DuelGame
var _controls: DuelControls
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _results: Array[Dictionary] = []
var _deadline_ms: int = 0
var _started_ms: int = 0
var _connected_once: bool = false
var _finish_ticks: int = -1


func _ready() -> void:
	_is_host = OS.get_environment("DUEL_ROLE") == "host"
	_is_internet = OS.get_environment("DUEL_INTERNET") == "1"
	_rng.seed = OS.get_environment("DUEL_SEED").to_int() * 2 + (1 if _is_host else 0)
	_def = DUEL.duplicate()
	_def.time_limit = maxf(OS.get_environment("DUEL_LIMIT_S").to_float(), 10.0)
	# Closer than in the real duel, so that a short match has shots, hits and losses.
	_def.blue_spawn = Vector2(-60.0, 350.0)
	_def.red_spawn = Vector2(60.0, -350.0)
	_deadline_ms = Time.get_ticks_msec() + roundi((_def.time_limit * MATCHES + 40.0) * 1000.0)
	_link = DuelLink.new(DuelIdentity.hello(_def, 1 if _is_host else 2, 0))
	_link.own_addresses = [LOOPBACK]
	# Not the defaults, so that the probe shows that the guest follows the host's choice.
	_link.guest_team = Team.Faction.BLUE
	_link.map_index = 1
	_link.accepted.connect(_on_accepted)
	_link.ended.connect(_on_ended)
	_link.room_opened.connect(func(code: String) -> void: print("duel_room " + code))
	var problem: StringName = _open()
	if problem != &"":
		_fail("cannot open the link: %s" % problem)


func _open() -> StringName:
	if _is_internet:
		return _link.host_online() if _is_host else _link.join_online(OS.get_environment("DUEL_ROOM"))
	return _link.host() if _is_host else _link.join(LOOPBACK, EnetTransport.GAME_PORT)


func _physics_process(_delta: float) -> void:
	_link.poll()
	if Time.get_ticks_msec() > _deadline_ms:
		_fail("timeout")
	if _finish_ticks > 0:
		_finish_ticks -= 1
		if _finish_ticks == 0:
			_report("")


func _on_accepted() -> void:
	_connected_once = true
	_link.is_session_driven = true
	_controls = DuelControls.new(NullInputSource.new())
	_game = DuelGame.new(_link.session, _def, _controls)
	_game.match_started.connect(_on_match_started)
	_game.match_ended.connect(_on_match_ended)
	add_child(_game)
	_game.set_ready()


func _on_match_started() -> void:
	if _started_ms == 0:
		_started_ms = Time.get_ticks_msec()
	# As in the synchronisation test: a pilot who fights on when damaged and leaves an endless turning fight.
	var profile: AiProfileDef = PILOT.duplicate() as AiProfileDef
	profile.break_off_hp_ratio = 0.0
	var pilot: InterceptInputSource = InterceptInputSource.new(_game.local_aircraft(), profile, _rng)
	pilot.set_patrol_area(Vector2.ZERO)
	_controls.replace(pilot)


func _on_match_ended(winner: Team.Faction) -> void:
	var score: Vector2i = _game.score()
	var result: Dictionary = {"winner": winner, "blue": score.x, "red": score.y, "own_side": _game.local_team()}
	result["map"] = _game.map.scene_file_path
	if _game.guest != null:
		result["largest_correction_m"] = snappedf(_game.guest.own.largest_correction, 0.01)
	_results.append(result)
	if _results.size() < MATCHES:
		_game.set_ready()
	else:
		# The guest leaves last: the host's closing packets must have arrived.
		_finish_ticks = 60 if _is_host else 30


func _on_ended(reason: StringName) -> void:
	if _finish_ticks >= 0:
		return
	if not _is_host and not _connected_once and reason == EnetTransport.REASON_UNREACHABLE:
		# The host process may still be loading.
		_link.join(LOOPBACK, EnetTransport.GAME_PORT)
		return
	_fail("session ended: %s" % reason)


func _fail(error: String) -> void:
	_report(error)


func _report(error: String) -> void:
	set_physics_process(false)
	var report: Dictionary = {"role": "host" if _is_host else "guest", "error": error, "matches": _results}
	if _game != null:
		var session: NetSession = _game.session
		var seconds: float = maxf((Time.get_ticks_msec() - _started_ms) / 1000.0, 1.0)
		report["seconds"] = snappedf(seconds, 0.1)
		report["bytes_per_second"] = roundi(session.sent_bytes / seconds)
		report["largest_packet"] = session.largest_packet
		report["bad_packets"] = session.bad_packets
	print("duel_peer " + JSON.stringify(report))
	_link.stop()
	get_tree().quit(0 if error == "" else 1)
