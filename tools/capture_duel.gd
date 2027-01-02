# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## A duel between two AI pilots in one process, seen from the side of the host (M8-100): the real DuelGame of both sides
## over the loopback transport, the guest without a picture. For films and pictures of the duel:
##   xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 30 --resolution 1280x720 --write-movie /tmp/duel.avi \
##     --path . res://tools/capture_duel.tscn -- --slim
## Env: DUEL_MAP=0..2, DUEL_SECONDS=20, DUEL_SHOT=/tmp/duel.png (picture of the last frame).
extends Node

const DUEL: DuelDef = preload("res://content/multiplayer/duel.tres")
const PILOT: AiProfileDef = preload("res://content/ai/fighter_pilot.tres")

var _games: Array[DuelGame] = []
var _controls: Array[DuelControls] = []
var _left: float = 20.0


func _ready() -> void:
	var seconds: String = OS.get_environment("DUEL_SECONDS")
	_left = seconds.to_float() if seconds != "" else _left
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4
	var pair: Array[LoopbackTransport] = LoopbackTransport.create_pair(rng)
	var sessions: Array[NetSession] = []
	for i: int in 2:
		pair[i].set_conditions(2, 1, 0.02, 0.0)
		sessions.append(NetSession.new(pair[i], i == 0, NetMessage.Hello.new()))
	sessions[0].map_index = OS.get_environment("DUEL_MAP").to_int()
	for i: int in 20:
		for session: NetSession in sessions:
			session.poll()
	var hidden: SubViewport = SubViewport.new()
	hidden.own_world_3d = true
	hidden.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(hidden)
	for i: int in 2:
		_controls.append(DuelControls.new(NullInputSource.new()))
		_games.append(DuelGame.new(sessions[i], DUEL, _controls[i]))
		_games[i].match_started.connect(_take_off.bind(i))
		(self as Node if i == 0 else hidden as Node).add_child(_games[i])
	_games[0].camera_rig.set_view(CameraRig.View.BEHIND, true)
	for game: DuelGame in _games:
		game.set_ready()


func _take_off(side: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11 + side
	var profile: AiProfileDef = PILOT.duplicate() as AiProfileDef
	profile.break_off_hp_ratio = 0.0
	var pilot: InterceptInputSource = InterceptInputSource.new(_games[side].local_aircraft(), profile, rng)
	pilot.set_patrol_area(Vector2.ZERO)
	_controls[side].replace(pilot)


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	set_process(false)
	var land: WideLand = _games[0].wide_land
	print(
		(
			"duel: map %s, playing %s, land %s, clouds %s, chunks %d"
			% [
				_games[0].map.scene_file_path,
				_games[0].is_playing(),
				land != null,
				land != null and land.clouds != null,
				land.chunk_count() if land != null else 0
			]
		)
	)
	if OS.get_environment("DUEL_SHOT") != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("DUEL_SHOT"))
	get_tree().quit()
