# SPDX-License-Identifier: GPL-2.0-only
## Engine loop and gun sound of one aircraft (child `Audio` of the aircraft scene).
##
## Presentation only: reads the parent's flight speed and gun counter in `_process`. Engine pitch
## follows speed 0.8 → 1.3 between the definition's min and max speed (docs/assets/13 §2). The gun
## plays one short shot per fired round on a 3-voice player (loop-based bursts arrive in M2-11).
class_name AircraftAudio
extends Node3D

const PITCH_MIN: float = 0.8
const PITCH_MAX: float = 1.3
const MAX_DISTANCE: float = 1200.0
const UNIT_SIZE: float = 40.0
const ENGINE_STREAM: AudioStream = preload("res://assets/audio/sfx/combat/sfx_eng_prop_m_loop.wav")
const GUN_STREAM: AudioStream = preload("res://assets/audio/sfx/combat/sfx_gun_twin_shot.wav")

var gun_shots_played: int = 0

var _aircraft: Aircraft
var _engine: AudioStreamPlayer3D
var _gun: AudioStreamPlayer3D
var _last_rounds: int = 0


func _ready() -> void:
	_aircraft = get_parent() as Aircraft
	_engine = _player("Engine", ENGINE_STREAM, -8.0, 1)
	_gun = _player("Gun", GUN_STREAM, -4.0, 3)
	if _aircraft == null:
		return
	# Children are ready before their parent: bind once the aircraft has built its components.
	if _aircraft.is_node_ready():
		_bind()
	else:
		_aircraft.ready.connect(_bind, CONNECT_ONE_SHOT)


func _bind() -> void:
	_aircraft.destroyed.connect(_on_destroyed)
	_aircraft.health.revived.connect(_on_revived)
	_engine.play()


func _process(_delta: float) -> void:
	if _aircraft == null or not _aircraft.is_node_ready() or _aircraft.is_destroyed():
		return
	var def: AircraftDef = _aircraft.definition
	_engine.pitch_scale = engine_pitch(_aircraft.flight.speed, def.min_speed, def.max_speed)
	if _aircraft.primary_gun != null:
		var rounds: int = _aircraft.primary_gun.rounds_fired_total
		if rounds > _last_rounds:
			_gun.play()
			gun_shots_played += 1
		_last_rounds = rounds


func engine_pitch_scale() -> float:
	return _engine.pitch_scale


func is_engine_playing() -> bool:
	return _engine.playing


static func engine_pitch(speed: float, min_speed: float, max_speed: float) -> float:
	var span: float = maxf(max_speed - min_speed, 0.001)
	return lerpf(PITCH_MIN, PITCH_MAX, clampf((speed - min_speed) / span, 0.0, 1.0))


func _player(player_name: String, stream: AudioStream, volume_db: float, polyphony: int) -> AudioStreamPlayer3D:
	var player: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	player.name = player_name
	player.stream = stream
	player.volume_db = volume_db
	player.max_polyphony = polyphony
	player.max_distance = MAX_DISTANCE
	player.unit_size = UNIT_SIZE
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
	add_child(player)
	return player


func _on_destroyed(_killer: Node) -> void:
	_engine.stop()


func _on_revived() -> void:
	_last_rounds = _aircraft.primary_gun.rounds_fired_total if _aircraft.primary_gun != null else 0
	_engine.play()
