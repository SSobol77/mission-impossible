# SPDX-License-Identifier: GPL-2.0-only
## Runs duels over one NetSession: builds the match, drives host or guest once per physics tick, and
## handles match end and rematch (docs/12-multiplayer.md §3, §4). No UI and no campaign access.
##
## The session must have finished its handshake (state LOADING) or do so later. The node owns the
## session from then on: it polls it, and closes it when it leaves the tree.
class_name DuelGame
extends Node3D

## A match begins; `world` is new.
signal match_started
signal score_changed(blue: int, red: int)
## NEUTRAL = draw. The session stays open for a rematch.
signal match_ended(winner: Team.Faction)
## The link or the peer is gone (`NetSession.REASON_*`); nothing follows.
signal session_ended(reason: StringName)

const CAMERA_SCENE: PackedScene = preload("res://src/flight/camera_rig.tscn")
## Before all units, so that input and corrections apply to this tick.
const PRIORITY: int = -1000
const AFTER_PRIORITY: int = 1000


## Second half of the tick, after units and pools.
class TickEnd:
	extends Node
	signal reached

	func _init() -> void:
		process_physics_priority = AFTER_PRIORITY

	func _physics_process(_delta: float) -> void:
		reached.emit()


var session: NetSession
var def: DuelDef
var controls: InputSource
var world: DuelWorld
var camera_rig: CameraRig
var host: DuelHost
var guest: DuelGuest
var matches_played: int = 0

var _threat_audio: ThreatAudio
var _moving: bool = false


func _init(p_session: NetSession, p_def: DuelDef, p_controls: InputSource) -> void:
	session = p_session
	def = p_def
	controls = p_controls
	process_physics_priority = PRIORITY


func _ready() -> void:
	add_child(def.map_scene.instantiate())
	camera_rig = CAMERA_SCENE.instantiate()
	camera_rig.band_heights = def.band_heights
	add_child(camera_rig)
	var tick_end: TickEnd = TickEnd.new()
	tick_end.reached.connect(_after_tick)
	add_child(tick_end)
	session.started.connect(_start_match)
	session.ended.connect(_on_session_ended)
	# The first world exists before the match, so that the lobby has a background and START costs little.
	_build_world(Team.Faction.BLUE)
	if session.state == NetSession.State.LOADING:
		session.set_ready()
	else:
		session.accepted.connect(session.set_ready, CONNECT_ONE_SHOT)


func _exit_tree() -> void:
	session.close(NetSession.REASON_QUIT)


func is_playing() -> bool:
	return host != null or guest != null


func local_team() -> Team.Faction:
	return local_aircraft().definition.team


func local_aircraft() -> Aircraft:
	return world.host_aircraft() if session.is_host else world.guest_aircraft()


func score() -> Vector2i:
	if host != null:
		return Vector2i(host.blue_score, host.red_score)
	return Vector2i(guest.blue_score, guest.red_score) if guest != null else Vector2i.ZERO


func seconds_left() -> float:
	var tick: int = host.tick if host != null else (guest.last_host_tick if guest != null else 0)
	return maxf(def.time_limit - float(tick) / Engine.physics_ticks_per_second, 0.0)


## After `match_ended`: this side wants to play again. The match starts when both sides asked.
func request_rematch() -> void:
	session.set_ready()


func _physics_process(_delta: float) -> void:
	# May start a match, which replaces `host` or `guest`.
	session.poll()
	_moving = false
	if host != null:
		_moving = host.before_tick()
	elif guest != null:
		_moving = guest.before_tick()
	world.process_mode = Node.PROCESS_MODE_INHERIT if _moving else Node.PROCESS_MODE_DISABLED


func _after_tick() -> void:
	if not _moving:
		return
	if host != null:
		host.after_tick()
	elif guest != null:
		guest.after_tick()


## The world built for the lobby serves the first match; later matches get a new one.
func _start_match() -> void:
	var host_team: Team.Faction = Team.Faction.BLUE
	if session.guest_team == Team.Faction.BLUE:
		host_team = Team.Faction.RED
	host = null
	guest = null
	if matches_played > 0 or world.host_team != host_team:
		_build_world(host_team)
	matches_played += 1
	controls.reset()
	if session.is_host:
		world.host_aircraft().input_source = controls
		host = DuelHost.new(session, world)
		host.score_changed.connect(score_changed.emit)
		host.match_ended.connect(match_ended.emit)
	else:
		guest = DuelGuest.new(session, world, controls)
		guest.score_changed.connect(score_changed.emit)
		guest.match_ended.connect(match_ended.emit)
	match_started.emit()


func _build_world(host_team: Team.Faction) -> void:
	if world != null:
		remove_child(world)
		world.queue_free()
	if _threat_audio != null:
		_threat_audio.queue_free()
	world = DuelWorld.new(def, host_team)
	world.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(world)
	var aircraft: Aircraft = local_aircraft()
	if aircraft.primary_gun != null:
		aircraft.primary_gun.aim_assist_enabled = Settings.get_value(&"controls", &"aim_assist")
		aircraft.primary_gun.auto_fire_enabled = Settings.get_value(&"controls", &"auto_fire")
	_threat_audio = ThreatAudio.new()
	_threat_audio.bind(aircraft)
	add_child(_threat_audio)
	world.combat_fx.set_listener(aircraft, camera_rig)
	camera_rig.target = aircraft
	camera_rig.snap()
	aircraft.health.revived.connect(camera_rig.snap, CONNECT_DEFERRED)


func _on_session_ended(reason: StringName) -> void:
	world.process_mode = Node.PROCESS_MODE_DISABLED
	_moving = false
	session_ended.emit(reason)
