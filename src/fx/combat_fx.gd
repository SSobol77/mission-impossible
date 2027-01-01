# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Presentation listener for combat events: pooled effects (`FxPool`) and positional one-shot
## sounds from `SfxBank` through `AudioDirector` (shared 24-voice pool, priorities).
##
## Subscribes to `ProjectilePool`, `MissilePool`, watched `Aircraft` and `GroundSite` (AA gun, SAM) signals (emitted
## during the physics tick) and only spawns presentation: it never changes gameplay state. All
## emitters and damage-state emitters are created at load / when a unit is watched
## (spawn time); nothing is instantiated in combat. Quality follows the `graphics/quality_tier`
## and `accessibility/reduce_flashes` settings.
class_name CombatFx
extends Node3D

const HIT_SOUND_INTERVAL: float = 0.06
const GROUND_HIT_HEIGHT: float = 1.5
## At most one AA shot sound per gun in this interval (s).
const AA_SHOT_INTERVAL: float = 0.15
const PLAYER_GROUP: StringName = &"player_aircraft"

@export_range(100, 10000) var max_particles: int = 2000
@export var band_heights: AltitudeBandsDef
@export var audio_enabled: bool = true
## Read the quality tier and flash option from Settings (off in tests/probes that set them).
@export var follow_settings: bool = true

## Hills of the map (M8-32); null = effects on the ground sit at height 0.
var relief: TerrainFloorDef
var pool: FxPool
## Charred break-up chunks of destroyed aircraft (M4-10).
var wrecks: WreckPool
## Smoke and flames over knocked-out ground units (M8-69).
var fires: WreckFires
## One-shot sounds requested (telemetry for tests); the director may drop some (`AudioDirector.dropped`).
var sounds_played: int = 0
## Sound IDs in request order (last 32; tests).
var recent_sounds: Array[StringName] = []
## Camera that receives distance-scaled shake (optional).
var camera_rig: CameraRig
var budget: FxBudget:
	get:
		return pool.budget
var now: float:
	get:
		return pool.now

var _last_hit_sound: float = -1.0
var _damage_fx: Array[DamageFx] = []
var _starts: Array[EngineStartFx] = []
## Watched AA guns: [gun, last rounds counter, last shot sound time].
var _aa_guns: Array[AaGun] = []
var _aa_rounds: Dictionary[AaGun, int] = {}
var _aa_last_sound: Dictionary[AaGun, float] = {}
var _missiles: MissilePool
var _unit_fires: Dictionary[GroundSite, int] = {}


func _init() -> void:
	pool = FxPool.new()
	pool.name = "FxPool"
	wrecks = WreckPool.new()
	wrecks.name = "Wrecks"
	fires = WreckFires.new()


func _ready() -> void:
	pool.max_particles = max_particles
	if follow_settings:
		pool.tier = _setting_tier()
		pool.reduce_flashes = _setting_reduce_flashes()
		pool.max_emitters = Quality.current_profile().max_fx_emitters
		Settings.settings_changed.connect(_on_settings_changed)
		Quality.tier_changed.connect(_on_quality_tier_changed)
	add_child(pool)
	add_child(wrecks)
	add_child(fires)
	fires.set_steady(pool.reduce_flashes)
	pool.shake_requested.connect(_on_shake_requested)


func advance(delta: float) -> void:
	pool.advance(delta)
	wrecks.advance(delta)
	fires.advance(delta)
	for damage: DamageFx in _damage_fx:
		damage.update_state()
	for start: EngineStartFx in _starts:
		start.advance(pool, delta)
	_update_aa_sounds()


func bind_pools(projectiles: ProjectilePool, missiles: MissilePool) -> void:
	if projectiles != null and not projectiles.projectile_hit.is_connected(_on_projectile_hit):
		projectiles.projectile_hit.connect(_on_projectile_hit)
		projectiles.flak_burst.connect(_on_flak_burst)
		projectiles.ground_struck.connect(_on_ground_struck)
	if missiles != null and follow_settings:
		_missiles = missiles
		missiles.max_trails = Quality.current_profile().max_missile_trails
	if missiles != null and not missiles.missile_hit.is_connected(_on_missile_hit):
		missiles.missile_hit.connect(_on_missile_hit)
		missiles.missile_expired.connect(_on_missile_missed)
		missiles.ground_struck.connect(_on_missile_in_ground)
		missiles.missile_decoyed.connect(_on_missile_missed)


## Ground explosion (FX-EXP-GND-M) and sound at every bomb impact.
func bind_bombs(bombs: BombPool) -> void:
	if bombs != null and not bombs.bomb_impact.is_connected(_on_bomb_impact):
		bombs.bomb_impact.connect(_on_bomb_impact)


## Explosion and wreck chunks on death, launch flash, flares and damage smoke/fire for `aircraft`.
func watch_aircraft(aircraft: Aircraft) -> void:
	var look: AircraftDef = HomeSide.look(aircraft.definition)
	wrecks.prewarm(look.wreck_scene, 1, look.team)
	aircraft.destroyed.connect(_on_aircraft_destroyed.bind(aircraft))
	aircraft.flares_released.connect(_on_flares_released.bind(aircraft))
	aircraft.bomb_released.connect(_on_bomb_released.bind(aircraft))
	if aircraft.missile_launcher != null:
		aircraft.missile_launcher.launched.connect(_on_missile_launched.bind(aircraft))
	var damage: DamageFx = DamageFx.new()
	damage.setup(aircraft, pool)
	damage.set_process(false)
	_damage_fx.append(damage)
	if SlimBuild.has_new_flight():
		_starts.append(EngineStartFx.new(aircraft))


## Ground explosion and scorch when an AA gun (or other ground unit) is destroyed.
func watch_ground_unit(unit: GroundSite) -> void:
	unit.destroyed.connect(_on_ground_unit_destroyed.bind(unit))
	unit.activation_changed.connect(_on_ground_unit_moved.bind(unit))
	var sam: SamSite = unit as SamSite
	if sam != null:
		sam.launched.connect(_on_sam_launched.bind(sam))
	var gun: AaGun = unit as AaGun
	if gun == null:
		return
	_aa_guns.append(gun)
	_aa_rounds[gun] = gun.gun.rounds_fired_total if gun.gun != null else 0
	_aa_last_sound[gun] = -INF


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
	var height: float = target.ground_height + GROUND_HIT_HEIGHT
	if not target.is_ground and not is_nan(target.height):
		height = target.height
	elif not target.is_ground and band_heights != null:
		height = band_heights.height_of(target.band)
	return Vector3(at.x, height, at.y)


func _process(delta: float) -> void:
	advance(delta)


## Plays a one-shot sound of the bank at a point of the world.
func sound(id: StringName, at: Vector3, volume_offset_db: float = 0.0) -> void:
	if not audio_enabled:
		return
	sounds_played += 1
	recent_sounds.append(id)
	if recent_sounds.size() > 32:
		recent_sounds.remove_at(0)
	SfxBank.play_at(id, at, volume_offset_db)


func _on_projectile_hit(target: CombatTarget, _applied: float, _weapon: WeaponDef, at: Vector2) -> void:
	var point: Vector3 = world_point(target, at)
	play(FxCatalog.HIT_METAL, point)
	if _is_player(target):
		# Hits on the player are never rate limited: they are the main damage feedback.
		sound(SfxBank.HIT_PLAYER, point)
	elif now - _last_hit_sound >= HIT_SOUND_INTERVAL or _last_hit_sound < 0.0:
		_last_hit_sound = now
		sound(SfxBank.HIT_METAL, point)


func _update_aa_sounds() -> void:
	for gun: AaGun in _aa_guns:
		if not is_instance_valid(gun) or gun.gun == null:
			continue
		var rounds: int = gun.gun.rounds_fired_total
		if rounds > _aa_rounds[gun] and now - _aa_last_sound[gun] >= AA_SHOT_INTERVAL:
			_aa_last_sound[gun] = now
			sound(SfxBank.AA_FLAK_SHOT, gun.global_position + Vector3.UP * 3.0)
		_aa_rounds[gun] = rounds


func _on_flak_burst(at: Vector3) -> void:
	play(FxCatalog.FLAK_BURST, at)
	sound(SfxBank.AA_FLAK_BURST, at)


func _on_ground_struck(at: Vector2) -> void:
	play(FxCatalog.HIT_GROUND, _on_ground(at, GROUND_HIT_HEIGHT))


func _on_missile_hit(target: CombatTarget, _applied: float, _weapon: WeaponDef, at: Vector2) -> void:
	var point: Vector3 = world_point(target, at)
	play(FxCatalog.EXP_AIR_S, point)
	sound(SfxBank.EXP_AIR_S, point)


func _on_missile_in_ground(at: Vector2) -> void:
	var point: Vector3 = _on_ground(at)
	play(FxCatalog.EXP_GND_S, point)
	sound(SfxBank.EXP_GND_S, point)


## Point `above` metres over the ground, on a slope of the map if it has hills.
func _on_ground(at: Vector2, above: float = 0.0) -> Vector3:
	var ground: float = relief.height_at(at.x, at.y) if relief != null else 0.0
	return Vector3(at.x, ground + above, at.y)


## Missile that ran out of fuel or chased a flare: flyby whoosh where it ended.
func _on_missile_missed(at: Vector2) -> void:
	var height: float = (
		pool.listener.global_position.y if pool.listener != null and pool.listener.is_inside_tree() else 0.0
	)
	sound(SfxBank.MSL_FLY, Vector3(at.x, height, at.y))


func _on_aircraft_destroyed(_killer: Node, aircraft: Aircraft) -> void:
	var point: Vector3 = aircraft.flight.position
	var big: bool = aircraft.definition.role == AircraftDef.Role.BOMBER
	play(FxCatalog.EXP_AIR_L if big else FxCatalog.EXP_AIR_M, point)
	sound(SfxBank.EXP_AIR_L if big else SfxBank.EXP_AIR_M, point)
	var pose: Transform3D = Transform3D(aircraft.global_basis, point)
	var look: AircraftDef = HomeSide.look(aircraft.definition)
	wrecks.spawn(look.wreck_scene, pose, aircraft.flight.forward() * aircraft.flight.true_speed, look.team)


func _on_ground_unit_destroyed(_killer: Node, unit: GroundSite) -> void:
	var point: Vector3 = unit.global_position
	play(FxCatalog.EXP_GND_S, point)
	sound(SfxBank.EXP_GND_S, point)
	_unit_fires[unit] = fires.light(unit.wreck_position(), fire_size(unit.definition.collision_radius))


## A unit that enters or leaves its pool is not a wreck any more.
func _on_ground_unit_moved(_active: bool, unit: GroundSite) -> void:
	if _unit_fires.has(unit):
		fires.put_out(_unit_fires[unit])
		_unit_fires.erase(unit)


## Size of the fire of a unit of this radius (m): 1 for a tank, 2.4 for a factory.
static func fire_size(radius: float) -> float:
	return clampf(remap(radius, 4.0, 25.0, 1.0, 2.4), 0.9, 2.4)


func _on_bomb_impact(at: Vector2, _weapon: WeaponDef, _hits: int) -> void:
	var point: Vector3 = _on_ground(at)
	play(FxCatalog.EXP_GND_M, point)
	sound(SfxBank.EXP_GND_M, point)


func _on_bomb_released(_ammo_left: int, aircraft: Aircraft) -> void:
	sound(SfxBank.BOMB_DROP, aircraft.flight.position)


func _on_missile_launched(_target: CombatTarget, aircraft: Aircraft) -> void:
	var point: Vector3 = aircraft.flight.position
	play(FxCatalog.MSL_LAUNCH, point)
	sound(SfxBank.MSL_LAUNCH, point)


func _on_sam_launched(_target: CombatTarget, site: SamSite) -> void:
	var point: Vector3 = site.global_position + Vector3.UP * 3.0
	play(FxCatalog.MSL_LAUNCH, point)
	sound(SfxBank.MSL_LAUNCH, point)


func _on_flares_released(_charges_left: int, _decoyed: int, aircraft: Aircraft) -> void:
	var point: Vector3 = aircraft.flight.position
	play(FxCatalog.FLARE, point)
	sound(SfxBank.FLARE, point)


func _on_shake_requested(amount: float) -> void:
	if camera_rig != null:
		camera_rig.add_shake(amount)


func _on_settings_changed(section: StringName, key: StringName, _value: Variant) -> void:
	if section == &"accessibility" and key == &"reduce_flashes":
		pool.set_quality(_setting_tier(), _setting_reduce_flashes())
		fires.set_steady(pool.reduce_flashes)


func _on_quality_tier_changed(_tier: QualityProfile.Tier) -> void:
	var profile: QualityProfile = Quality.current_profile()
	pool.set_emitter_cap(profile.max_fx_emitters)
	if is_instance_valid(_missiles):
		_missiles.max_trails = profile.max_missile_trails
	pool.set_quality(_setting_tier(), _setting_reduce_flashes())


static func _is_player(target: CombatTarget) -> bool:
	var unit: Node = target.health.get_parent() if is_instance_valid(target.health) else null
	return unit != null and unit.is_in_group(PLAYER_GROUP)


## Effect tier of the active graphics tier (`Quality` resolves auto-detection and step-downs).
static func _setting_tier() -> FxTier.Tier:
	return FxTier.from_quality(Quality.current_tier())


static func _setting_reduce_flashes() -> bool:
	var value: Variant = Settings.get_value(&"accessibility", &"reduce_flashes")
	return value is bool and value
