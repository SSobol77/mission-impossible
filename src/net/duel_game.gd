# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Runs duels over one NetSession: builds the match, drives host or guest once per physics tick, and
## handles match end and rematch (docs/12-multiplayer.md §3, §4). No UI and no campaign access.
##
## The session must have finished its handshake (state LOADING) or do so later. A match starts only
## after `set_ready()` on both sides. The node owns the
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
## The host's choice, known on both sides after the handshake.
var map: Node3D
## The land around the map in the slim version (M8-100); null elsewhere. It serves all matches.
var wide_land: WideLand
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
	map = (load(def.map(session.map_index).scene_path()) as PackedScene).instantiate()
	add_child(map)
	MapWoods.add_to(map)
	camera_rig = CAMERA_SCENE.instantiate()
	camera_rig.band_heights = def.band_heights
	add_child(camera_rig)
	wide_land = WideLand.create(map)
	if wide_land != null:
		# Its chunks appear while the lobby waits: working them out here would hold up the link.
		add_child(wide_land)
		camera_rig.set_view_distance(wide_land.view_distance())
	var tick_end: TickEnd = TickEnd.new()
	tick_end.reached.connect(_after_tick)
	add_child(tick_end)
	session.started.connect(_start_match)
	session.ended.connect(_on_session_ended)
	# The first world exists before the match, so that the lobby has a background and START costs little.
	_build_world(host_team())


func _exit_tree() -> void:
	session.close(NetSession.REASON_QUIT)


func is_playing() -> bool:
	return host != null or guest != null


func host_team() -> Team.Faction:
	return Team.opponent(session.guest_team)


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


## This side wants to play, before the first match and after every `match_ended`. The match starts
## when both sides asked.
func set_ready() -> void:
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
	host = null
	guest = null
	if matches_played > 0:
		_build_world(host_team())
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


func _build_world(side: Team.Faction) -> void:
	if world != null:
		remove_child(world)
		world.queue_free()
	if _threat_audio != null:
		_threat_audio.queue_free()
	world = DuelWorld.new(def, side, map, wide_land.ground if wide_land != null else null)
	world.start_height = def.map(session.map_index).start_height()
	world.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(world)
	var aircraft: Aircraft = local_aircraft()
	if aircraft.primary_gun != null:
		aircraft.primary_gun.aim_assist_enabled = Settings.get_value(&"controls", &"aim_assist")
		aircraft.primary_gun.auto_fire_enabled = Settings.get_value(&"controls", &"auto_fire")
	var assisted: bool = FlightAssist.pulls_up()
	world.set_ground_assist(aircraft, assisted)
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
