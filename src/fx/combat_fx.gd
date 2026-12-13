# SPDX-License-Identifier: GPL-2.0-only
## Presentation listener for combat events: pooled particle bursts and one-shot positional sounds.
##
## Subscribes to `ProjectilePool`, `MissilePool` and watched `Aircraft` signals (emitted during the
## physics tick) and only spawns presentation: it never changes gameplay state. Every burst passes
## the shared `FxBudget` (<= `max_particles` alive, sparks dropped first). All emitters and audio
## players are created in `_ready`; nothing is instantiated during combat.
class_name CombatFx
extends Node3D

const HIT_SOUND_INTERVAL: float = 0.06
const GROUND_HIT_HEIGHT: float = 1.5
const VOICES: int = 8
const SOUND_MAX_DISTANCE: float = 1200.0
const SOUND_UNIT_SIZE: float = 60.0
const SFX_HIT: AudioStream = preload("res://assets/audio/sfx/combat/sfx_hit_metal_01.wav")
const SFX_EXP_S: AudioStream = preload("res://assets/audio/sfx/combat/sfx_exp_air_s_01.wav")
const SFX_EXP_M: AudioStream = preload("res://assets/audio/sfx/combat/sfx_exp_air_m_01.wav")
const SFX_LAUNCH: AudioStream = preload("res://assets/audio/sfx/combat/sfx_msl_launch_01.wav")
const SFX_FLARE: AudioStream = preload("res://assets/audio/sfx/combat/sfx_flare_pop_01.wav")

@export_range(100, 10000) var max_particles: int = 2000
@export var band_heights: AltitudeBandsDef
@export var audio_enabled: bool = true

var budget: FxBudget
## Presentation clock (seconds), advanced in `_process` or by `advance`.
var now: float = 0.0
## One-shot sounds started (telemetry for tests and the debug overlay).
var sounds_played: int = 0

var _pools: Dictionary[StringName, BurstPool] = {}
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice: int = 0
var _last_hit_sound: float = -1.0


func _ready() -> void:
	budget = FxBudget.new(max_particles)
	_add_pool(FxLibrary.HIT_METAL, FxLibrary.hit_metal(), 24, false)
	_add_pool(FxLibrary.EXP_AIR_S, FxLibrary.exp_air_s(), 8, true)
	_add_pool(FxLibrary.EXP_AIR_M, FxLibrary.exp_air_m(), 6, true)
	_add_pool(FxLibrary.SMOKE_AIR_M, FxLibrary.smoke_air_m(), 6, false)
	_add_pool(FxLibrary.MSL_LAUNCH, FxLibrary.msl_launch(), 6, false)
	_add_pool(FxLibrary.FLARE, FxLibrary.flare(), 6, true)
	for i: int in VOICES:
		var voice: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		voice.name = "Voice%d" % i
		voice.top_level = true
		voice.max_distance = SOUND_MAX_DISTANCE
		voice.unit_size = SOUND_UNIT_SIZE
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		add_child(voice)
		_voices.append(voice)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	now += delta


func bind_pools(projectiles: ProjectilePool, missiles: MissilePool) -> void:
	if projectiles != null and not projectiles.projectile_hit.is_connected(_on_projectile_hit):
		projectiles.projectile_hit.connect(_on_projectile_hit)
	if missiles != null and not missiles.missile_hit.is_connected(_on_missile_hit):
		missiles.missile_hit.connect(_on_missile_hit)


## Explosion on death, launch flash and flares for `aircraft`.
func watch_aircraft(aircraft: Aircraft) -> void:
	aircraft.destroyed.connect(_on_aircraft_destroyed.bind(aircraft))
	aircraft.flares_released.connect(_on_flares_released.bind(aircraft))
	if aircraft.missile_launcher != null:
		aircraft.missile_launcher.launched.connect(_on_missile_launched.bind(aircraft))


## Plays effect `id` at `at`; false when the budget refused it.
func play(id: StringName, at: Vector3, scale: float = 1.0) -> bool:
	var pool: BurstPool = _pools.get(id)
	if pool == null:
		push_warning("CombatFx: unknown effect %s" % id)
		return false
	return pool.play(at, scale, now)


func pool(id: StringName) -> BurstPool:
	return _pools.get(id)


func live_particles() -> int:
	return budget.live(now)


func world_point(target: CombatTarget, at: Vector2) -> Vector3:
	var height: float = GROUND_HIT_HEIGHT
	if not target.is_ground and band_heights != null:
		height = band_heights.height_of(target.band)
	return Vector3(at.x, height, at.y)


func _add_pool(id: StringName, template: GPUParticles3D, size: int, essential: bool) -> void:
	var burst_pool: BurstPool = BurstPool.new()
	burst_pool.setup(id, template, size, budget, essential)
	add_child(burst_pool)
	_pools[id] = burst_pool


func _sound(stream: AudioStream, at: Vector3, volume_db: float = 0.0) -> void:
	if not audio_enabled:
		return
	var voice: AudioStreamPlayer3D = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = stream
	voice.volume_db = volume_db
	voice.global_position = at
	if voice.is_inside_tree():
		voice.play()
	sounds_played += 1


func _on_projectile_hit(target: CombatTarget, _applied: float, _weapon: WeaponDef, at: Vector2) -> void:
	var point: Vector3 = world_point(target, at)
	play(FxLibrary.HIT_METAL, point)
	if now - _last_hit_sound >= HIT_SOUND_INTERVAL or _last_hit_sound < 0.0:
		_last_hit_sound = now
		_sound(SFX_HIT, point, -6.0)


func _on_missile_hit(target: CombatTarget, _applied: float, _weapon: WeaponDef, at: Vector2) -> void:
	var point: Vector3 = world_point(target, at)
	play(FxLibrary.EXP_AIR_S, point)
	_sound(SFX_EXP_S, point)


func _on_aircraft_destroyed(_killer: Node, aircraft: Aircraft) -> void:
	var point: Vector3 = aircraft.flight.position
	play(FxLibrary.EXP_AIR_M, point)
	play(FxLibrary.SMOKE_AIR_M, point)
	_sound(SFX_EXP_M, point)


func _on_missile_launched(_target: CombatTarget, aircraft: Aircraft) -> void:
	var point: Vector3 = aircraft.flight.position
	play(FxLibrary.MSL_LAUNCH, point)
	_sound(SFX_LAUNCH, point, -3.0)


func _on_flares_released(_charges_left: int, _decoyed: int, aircraft: Aircraft) -> void:
	var point: Vector3 = aircraft.flight.position
	play(FxLibrary.FLARE, point)
	_sound(SFX_FLARE, point, -4.0)
