# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Engine, gun and wind sound of one aircraft (child `Audio` of the aircraft scene).
##
## Presentation only: reads flight state and the gun counter in `_process`; all voices come from
## `AudioDirector` (loops are virtualised when far or outranked, so 16 aircraft never exceed the
## 24-voice limit). Engine pitch 0.8–1.3 follows engine load = 70 % speed within min..max speed +
## 30 % smoothed throttle (docs/assets/13 §2); the engine is 4 dB louder at full throttle than
## when slowing. Guns are loop based (start transient → loop → tail) to avoid one voice per round.
## The player's aircraft (group `player_aircraft`) plays at PLAYER priority and adds the wind layer.
class_name AircraftAudio
extends Node3D

const PITCH_MIN: float = 0.8
const PITCH_MAX: float = 1.3
const SPEED_WEIGHT: float = 0.7
## Throttle level smoothing rate (1/s): spool-up/down of the engine sound.
const THROTTLE_RATE: float = 3.0
const ENGINE_THROTTLE_DB: float = 4.0
## A burst ends when no round was fired for this long; then the tail plays.
const GUN_STOP_DELAY: float = 0.12
## Rounds per second baked into each gun loop (tools/gen_sfx.py GUNS).
const GUN_LOOP_RATE: Dictionary[StringName, float] = {
	&"SFX-GUN-LIGHT": 18.0,
	&"SFX-GUN-TWIN": 14.0,
	&"SFX-GUN-TURRET": 10.0,
}
const WIND_MIN_DB: float = -30.0
const WIND_MAX_DB: float = -12.0
## Engines with a `PowerPlant` (M8-86): the pitch belongs to the revolutions, the loudness to the power. An engine that
## is switched off only whispers with the wind in its propeller, and is silent when that stands still.
const PITCH_STANDING: float = 0.45
const WINDMILL_DB: float = -17.0
const POWER_DB: float = 7.0
## Loudness that a new push of one weight adds, and the bang with which an engine catches.
const SURGE_DB: float = 14.0
const CATCH_DB: float = 5.0
const CATCH_S: float = 0.5
const SILENT_SPIN: float = 0.03
## The separated flow drums on the airframe (M8-83).
const BUFFET_DB: float = 12.0
const PLAYER_GROUP: StringName = &"player_aircraft"

var gun_bursts: int = 0
var gun_tails: int = 0
## Smoothed throttle level 0..1 (0.5 = hold).
var throttle_level: float = 0.5

var _aircraft: Aircraft
var _engine: AudioLoop
var _gun_loop: AudioLoop
var _wind: AudioLoop
var _gun_family: StringName = &""
var _last_rounds: int = 0
var _since_round: float = 0.0
var _firing: bool = false
var _feel: EngineFeel = EngineFeel.new()
var _catch_left: float = 0.0


func _ready() -> void:
	_aircraft = get_parent() as Aircraft
	if _aircraft == null:
		return
	# Children are ready before their parent: bind once the aircraft has built its components.
	if _aircraft.is_node_ready():
		_bind()
	else:
		_aircraft.ready.connect(_bind, CONNECT_ONE_SHOT)


func _exit_tree() -> void:
	for handle: AudioLoop in [_engine, _gun_loop, _wind]:
		AudioDirector.release_loop(handle)
	_engine = null
	_gun_loop = null
	_wind = null


func _bind() -> void:
	if not is_inside_tree():
		return
	_aircraft.destroyed.connect(_on_destroyed)
	_aircraft.health.revived.connect(_on_revived)
	_aircraft.activation_changed.connect(_on_activation_changed)
	_engine = SfxBank.loop(SfxBank.engine_id(_aircraft.definition))
	_engine.follow = self
	_engine.wanted = true
	if _aircraft.primary_gun != null:
		_gun_family = SfxBank.gun_family(_aircraft.primary_gun.weapon.id)
		_gun_loop = SfxBank.loop(StringName(String(_gun_family) + "-LOOP"))
		_gun_loop.follow = self
		_gun_loop.pitch_scale = gun_loop_pitch(_gun_family, _aircraft.primary_gun.weapon.fire_rate)
		_last_rounds = _aircraft.primary_gun.rounds_fired_total
	_wind = SfxBank.loop(SfxBank.WIND_SPEED, false)


func _process(delta: float) -> void:
	update(delta)


func update(delta: float) -> void:
	if _aircraft == null or _engine == null or not _aircraft.is_node_ready():
		return
	if _aircraft.is_destroyed() or not _aircraft.active:
		return
	var player: bool = _aircraft.is_in_group(PLAYER_GROUP)
	var priority: int = AudioDirector.Priority.PLAYER if player else AudioDirector.Priority.WORLD
	var def: AircraftDef = _aircraft.definition
	var target: float = (_aircraft.flight.throttle + 1.0) * 0.5
	throttle_level = move_toward(throttle_level, target, THROTTLE_RATE * delta)
	_engine.priority = priority
	_engine.pitch_scale = engine_pitch(_aircraft.flight.felt_speed, def.min_speed, def.max_speed, throttle_level)
	_engine.volume_db = SfxBank.sound(SfxBank.engine_id(def)).volume_db + (throttle_level - 0.5) * ENGINE_THROTTLE_DB
	if _aircraft.flight.airframe != null and _aircraft.flight.airframe.power_plant() != null:
		_follow_engine(_aircraft.flight.airframe.power_plant(), SfxBank.sound(SfxBank.engine_id(def)).volume_db, delta)
	var speed_frac: float = clampf(
		(_aircraft.flight.felt_speed - def.min_speed) / maxf(def.max_speed - def.min_speed, 0.001), 0.0, 1.0
	)
	_wind.wanted = player
	_wind.volume_db = lerpf(WIND_MIN_DB, WIND_MAX_DB, speed_frac)
	if player and _aircraft.flight.airframe != null:
		_wind.volume_db += BUFFET_DB * _aircraft.flight.airframe.buffet()
	_update_gun(delta, priority)


func _follow_engine(plant: PowerPlant, usual_db: float, delta: float) -> void:
	_feel.update(plant, plant.weight(), delta)
	_catch_left = CATCH_S if _feel.has_caught else maxf(_catch_left - delta, 0.0)
	_engine.wanted = plant.spin > SILENT_SPIN
	_engine.pitch_scale = lerpf(PITCH_STANDING, PITCH_MAX, clampf(plant.spin, 0.0, 1.1))
	if plant.is_running():
		_engine.volume_db = usual_db + (plant.power - 0.6) * POWER_DB
		_engine.volume_db += maxf(_feel.surge, 0.0) * SURGE_DB + CATCH_DB * _catch_left / CATCH_S
	else:
		_engine.volume_db = usual_db + WINDMILL_DB * (1.0 - plant.ignition * 0.6)


func _update_gun(delta: float, priority: int) -> void:
	if _gun_loop == null:
		return
	_gun_loop.priority = priority
	var rounds: int = _aircraft.primary_gun.rounds_fired_total
	if rounds > _last_rounds:
		_since_round = 0.0
		if not _firing:
			_firing = true
			gun_bursts += 1
			SfxBank.play_at(StringName(String(_gun_family) + "-START"), global_position, 0.0, priority)
			_gun_loop.wanted = true
	elif _firing:
		_since_round += delta
		if _since_round >= GUN_STOP_DELAY:
			_stop_gun(priority)
	_last_rounds = rounds


func _stop_gun(priority: int) -> void:
	_firing = false
	_gun_loop.wanted = false
	gun_tails += 1
	SfxBank.play_at(StringName(String(_gun_family) + "-TAIL"), global_position, 0.0, priority)


func is_gun_firing() -> bool:
	return _firing


func engine_pitch_scale() -> float:
	return _engine.pitch_scale if _engine != null else 1.0


func is_engine_playing() -> bool:
	return _engine != null and _engine.wanted


func engine_loop() -> AudioLoop:
	return _engine


func gun_loop() -> AudioLoop:
	return _gun_loop


func wind_loop() -> AudioLoop:
	return _wind


## Pitch from engine load: 70 % speed within [min_speed, max_speed], 30 % throttle level (0..1).
static func engine_pitch(speed: float, min_speed: float, max_speed: float, p_throttle_level: float = 0.0) -> float:
	var span: float = maxf(max_speed - min_speed, 0.001)
	var speed_frac: float = clampf((speed - min_speed) / span, 0.0, 1.0)
	var engine_load: float = clampf(SPEED_WEIGHT * speed_frac + (1.0 - SPEED_WEIGHT) * p_throttle_level, 0.0, 1.0)
	return lerpf(PITCH_MIN, PITCH_MAX, engine_load)


## Plays the loop faster/slower so its baked rate matches the weapon's rate of fire.
static func gun_loop_pitch(family: StringName, fire_rate: float) -> float:
	var baked: float = GUN_LOOP_RATE.get(family, 14.0)
	return clampf(fire_rate / baked, 0.7, 1.4)


func _on_destroyed(_killer: Node) -> void:
	_engine.wanted = false
	_wind.wanted = false
	if _gun_loop != null:
		_gun_loop.wanted = false
	_firing = false


## Pooled aircraft are silent while parked (Spawner, M3-04).
func _on_activation_changed(is_active: bool) -> void:
	if not is_active:
		_on_destroyed(null)
	elif not _aircraft.is_destroyed():
		_on_revived()


func _on_revived() -> void:
	_last_rounds = _aircraft.primary_gun.rounds_fired_total if _aircraft.primary_gun != null else 0
	_engine.wanted = true
