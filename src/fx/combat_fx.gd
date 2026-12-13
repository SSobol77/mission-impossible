# SPDX-License-Identifier: GPL-2.0-only
## Presentation listener for combat events: pooled effects (`FxPool`) and one-shot positional sounds.
##
## Subscribes to `ProjectilePool`, `MissilePool`, watched `Aircraft` and `AaGun` signals (emitted
## during the physics tick) and only spawns presentation: it never changes gameplay state. All
## emitters, damage-state emitters and audio players are created at load / when a unit is watched
## (spawn time); nothing is instantiated in combat. Quality follows the `graphics/quality_tier`
## and `accessibility/reduce_flashes` settings.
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
## Read the quality tier and flash option from Settings (off in tests/probes that set them).
@export var follow_settings: bool = true

var pool: FxPool
## One-shot sounds started (telemetry for tests and the debug overlay).
var sounds_played: int = 0
## Camera that receives distance-scaled shake (optional).
var camera_rig: CameraRig
var budget: FxBudget:
	get:
		return pool.budget
var now: float:
	get:
		return pool.now

var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice: int = 0
var _last_hit_sound: float = -1.0
var _damage_fx: Array[DamageFx] = []


func _init() -> void:
	pool = FxPool.new()
	pool.name = "FxPool"


func _ready() -> void:
	pool.max_particles = max_particles
	if follow_settings:
		pool.tier = _setting_tier()
		pool.reduce_flashes = _setting_reduce_flashes()
		Settings.settings_changed.connect(_on_settings_changed)
	add_child(pool)
	pool.shake_requested.connect(_on_shake_requested)
	for i: int in VOICES:
		var voice: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		voice.name = "Voice%d" % i
		voice.top_level = true
		voice.max_distance = SOUND_MAX_DISTANCE
		voice.unit_size = SOUND_UNIT_SIZE
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		add_child(voice)
		_voices.append(voice)


func advance(delta: float) -> void:
	pool.advance(delta)
	for damage: DamageFx in _damage_fx:
		damage.update_state()


func bind_pools(projectiles: ProjectilePool, missiles: MissilePool) -> void:
	if projectiles != null and not projectiles.projectile_hit.is_connected(_on_projectile_hit):
		projectiles.projectile_hit.connect(_on_projectile_hit)
		projectiles.flak_burst.connect(_on_flak_burst)
	if missiles != null and not missiles.missile_hit.is_connected(_on_missile_hit):
		missiles.missile_hit.connect(_on_missile_hit)


## Explosion on death, launch flash, flares and damage smoke/fire for `aircraft`.
func watch_aircraft(aircraft: Aircraft) -> void:
	aircraft.destroyed.connect(_on_aircraft_destroyed.bind(aircraft))
	aircraft.flares_released.connect(_on_flares_released.bind(aircraft))
	if aircraft.missile_launcher != null:
		aircraft.missile_launcher.launched.connect(_on_missile_launched.bind(aircraft))
	var damage: DamageFx = DamageFx.new()
	damage.setup(aircraft, pool)
	damage.set_process(false)
	_damage_fx.append(damage)


## Ground explosion and scorch when an AA gun (or other ground unit) is destroyed.
func watch_ground_unit(unit: AaGun) -> void:
	unit.destroyed.connect(_on_ground_unit_destroyed.bind(unit))


## Shake from effects near `listener` goes to `rig`.
func set_listener(listener: Node3D, rig: CameraRig) -> void:
	pool.listener = listener
	camera_rig = rig


## Plays effect `id` at `at`; false when the budget refused it.
func play(id: StringName, at: Vector3, scale: float = 1.0) -> bool:
	return pool.play_at(id, at, scale)


func live_particles() -> int:
	return pool.live_particles()


func world_point(target: CombatTarget, at: Vector2) -> Vector3:
	var height: float = GROUND_HIT_HEIGHT
	if not target.is_ground and band_heights != null:
		height = band_heights.height_of(target.band)
	return Vector3(at.x, height, at.y)


func _process(delta: float) -> void:
	advance(delta)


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
	play(FxCatalog.HIT_METAL, point)
	if now - _last_hit_sound >= HIT_SOUND_INTERVAL or _last_hit_sound < 0.0:
		_last_hit_sound = now
		_sound(SFX_HIT, point, -6.0)


func _on_flak_burst(at: Vector3) -> void:
	play(FxCatalog.FLAK_BURST, at)


func _on_missile_hit(target: CombatTarget, _applied: float, _weapon: WeaponDef, at: Vector2) -> void:
	var point: Vector3 = world_point(target, at)
	play(FxCatalog.EXP_AIR_S, point)
	_sound(SFX_EXP_S, point)


func _on_aircraft_destroyed(_killer: Node, aircraft: Aircraft) -> void:
	var point: Vector3 = aircraft.flight.position
	var big: bool = aircraft.definition.role == AircraftDef.Role.BOMBER
	play(FxCatalog.EXP_AIR_L if big else FxCatalog.EXP_AIR_M, point)
	_sound(SFX_EXP_M, point)


func _on_ground_unit_destroyed(_killer: Node, unit: AaGun) -> void:
	var point: Vector3 = unit.global_position
	play(FxCatalog.EXP_GND_S, point)
	_sound(SFX_EXP_S, point)


func _on_missile_launched(_target: CombatTarget, aircraft: Aircraft) -> void:
	var point: Vector3 = aircraft.flight.position
	play(FxCatalog.MSL_LAUNCH, point)
	_sound(SFX_LAUNCH, point, -3.0)


func _on_flares_released(_charges_left: int, _decoyed: int, aircraft: Aircraft) -> void:
	var point: Vector3 = aircraft.flight.position
	play(FxCatalog.FLARE, point)
	_sound(SFX_FLARE, point, -4.0)


func _on_shake_requested(amount: float) -> void:
	if camera_rig != null:
		camera_rig.add_shake(amount)


func _on_settings_changed(section: StringName, key: StringName, _value: Variant) -> void:
	if section == &"graphics" and key == &"quality_tier" or section == &"accessibility" and key == &"reduce_flashes":
		pool.set_quality(_setting_tier(), _setting_reduce_flashes())


static func _setting_tier() -> FxTier.Tier:
	var value: Variant = Settings.get_value(&"graphics", &"quality_tier")
	return FxTier.from_setting(StringName(str(value)))


static func _setting_reduce_flashes() -> bool:
	var value: Variant = Settings.get_value(&"accessibility", &"reduce_flashes")
	return value is bool and value
