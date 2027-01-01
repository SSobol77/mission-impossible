# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Aircraft node: owns a FlightModel, feeds it one ControlIntent per physics tick from its
## InputSource and maps the kinematic state onto the node transform.
##
## Gameplay (FlightModel.step) runs only in `_physics_process`; `_process` animates presentation
## (propeller speed). The transform written each tick is smoothed by Godot's physics
## interpolation, which is enabled project-wide.
## Contract for the Model child: an AnimationPlayer with `prop_spin` or `exhaust_pulse`
## (docs/assets/12-vfx-animation-video.md §5); LOD1 comes from `AircraftVisual`.
class_name Aircraft
extends Node3D

## Forwarded from FlightModel so scene-level consumers (HUD, audio, camera) need no model access.
signal out_of_bounds_warning(active: bool)
signal band_changed(old_band: AltitudeBand.Band, new_band: AltitudeBand.Band)
signal band_change_started(from_band: AltitudeBand.Band, to_band: AltitudeBand.Band)
signal band_request_rejected(direction: int)
## The pilot touched the ground or an obstacle and survived.
signal grazed
signal flares_released(charges_left: int, missiles_decoyed: int)
## A bomb release was refused (`BombBay.REASON_*`), e.g. pressed in the HIGH band.
signal bomb_rejected(reason: StringName)
signal bomb_released(ammo_left: int)
## Emitted once per life when HP reaches 0; the aircraft stops and hides (CombatFx plays the explosion).
signal destroyed(killer: Node)
## Pooled units (Spawner, M3-04): false while parked in the pool (hidden, not processed, silent).
signal activation_changed(active: bool)
## The aircraft type changed in flight (`swap_definition`, M7-05); HUD rebinds type-specific parts.
signal definition_changed(new_definition: AircraftDef)

const MUZZLE_ROLL_STEP: float = 2.39996
const WEAPON_PATH: String = "res://content/weapons/%s.tres"
const FLARES_ABILITY: StringName = &"flares"
## Scout special ability: hold to photograph (M3-09 minimal camera; full scout kit in M4-01).
const RECON_CAMERA_ABILITY: StringName = &"recon_camera"

@export var definition: AircraftDef
@export var band_heights: AltitudeBandsDef
## Optional; null = unbounded.
@export var mission_bounds: MissionBoundsDef

var flight: FlightModel
## Hit-test record refreshed every tick; missions register it with the ProjectilePool.
var combat_target: CombatTarget
## Set by the scene that owns the pool (sandbox, mission); without it the guns stay silent.
var projectile_pool: ProjectilePool
## Set by the scene that owns the missile pool; without it missiles cannot launch.
var missile_pool: MissilePool
## Null when the definition has no primary weapon or its content file is missing.
var primary_gun: GunController
## Set by the scene that owns the bomb pool; without it bombs cannot be released.
var bomb_pool: BombPool
## Null unless the secondary weapon is a missile with ammo.
var missile_launcher: MissileLauncher
## Null unless the secondary weapon is a bomb with ammo.
var bomb_bay: BombBay
## Null unless the definition carries decoy drones (Scout T3).
var decoy_launcher: DecoyLauncher
## Drone gameplay (M4-11); null unless the definition carries a DroneDef.
var drone: DroneBrain
## Automatic gun turrets, in the order of `AircraftDef.turrets`.
var turrets: Array[TurretController] = []
## Null unless the definition carries a Mark ability (scouts).
var mark_ability: MarkAbility
## Remaining flare charges (0 when the special ability is not flares).
var flare_charges: int = 0
var input_source: InputSource = NullInputSource.new()
var tick: int = 0
## The target of the pilot (M8-79); null for aircraft without one, whose weapons choose for themselves.
var targeting: TargetSelector
## Collisions with the ground and obstacles; null for aircraft that keep clear by themselves (AI).
var crash: CrashDetector
## Intent consumed in the last physics tick (read by missions, e.g. tutorial input checks).
var last_intent: ControlIntent = ControlIntent.neutral()
## False while the instance is parked in a Spawner pool.
var active: bool = true

## Added to the drawn position only: hides small network corrections (docs/12 §3.1).
var view_offset: Vector3 = Vector3.ZERO
## Presentation of the model: LOD1, engine loop speed, charred material (M4-10).
var visual: AircraftVisual = AircraftVisual.new()
## Pylons, stores, gun barrels, turrets and bomb bay on the model (M4-12, M8-53).
var mounts: WeaponMounts = WeaponMounts.new()
var _muzzle: MuzzleState = MuzzleState.new()
var _secondary_was_down: bool = false
var _special_was_down: bool = false
var _flash_rounds: int = 0
var _model_rest: Basis = Basis.IDENTITY

@onready var health: Health = $Health
@onready var _model: Node3D = $Model
@onready var _collision_shape: CollisionShape3D = $Hitbox/CollisionShape3D
@onready var _muzzle_flash: MeshInstance3D = $MuzzleFlash
@onready var _flash_rest: Vector3 = _muzzle_flash.position
@onready var _flash_size: Vector2 = (_muzzle_flash.mesh as QuadMesh).size


func _ready() -> void:
	assert(definition != null and band_heights != null, "Aircraft needs definition and band_heights")
	health.died.connect(_on_died)
	combat_target = CombatTarget.new(health, definition.collision_radius, AltitudeBand.Band.MID, Vector2.ZERO)
	_muzzle.shooter = self
	_build_from_definition()
	place(Vector2(global_position.x, global_position.z), 0.0)


## Swaps the aircraft type in flight (M7-05: hangar stop at a friendly airfield during the finale):
## new flight model, weapons, countermeasures, model and hitbox from `new_definition`, full HP and
## loadout, same ground position and heading, start band of the new type. Never called by pooled
## AI units; the CombatTarget object is kept, so pools and HUD bindings stay valid.
func swap_definition(new_definition: AircraftDef) -> void:
	assert(new_definition != null, "Aircraft.swap_definition: definition required")
	var at: Vector2 = Vector2(flight.position.x, flight.position.z)
	var heading: float = flight.heading
	if mark_ability != null:
		mark_ability.cancel(true)
	if decoy_launcher != null:
		for decoy: Decoy in decoy_launcher.decoys:
			decoy.queue_free()
	# A new model scene replaces `_model` and frees the old LOD1 with it; without one, drop it here.
	if new_definition.model_scene == null and visual.lod1 != null and is_instance_valid(visual.lod1):
		visual.lod1.free()
	definition = new_definition
	_secondary_was_down = false
	_special_was_down = false
	_build_from_definition()
	_model.visible = true
	input_source.reset()
	place(at, heading)
	definition_changed.emit(definition)


## Everything derived from `definition` (ready, swap_definition).
func _build_from_definition() -> void:
	var errors: PackedStringArray = definition.validate()
	if not errors.is_empty():
		push_error("Aircraft %s: invalid definition: %s" % [definition.id, ", ".join(errors)])
	var before: FlightModel = flight
	flight = FlightModel.new(definition, band_heights, mission_bounds)
	if before != null:
		flight.take_map(before)
	health.configure(float(definition.max_hp), float(definition.armor), definition.team)
	combat_target.radius = definition.collision_radius
	combat_target.radar_range = definition.radar_range
	var old_gun: GunController = primary_gun
	primary_gun = _make_gun(definition.primary_weapon_id)
	if old_gun != null and primary_gun != null:
		# A new aircraft for the same pilot (hangar stop) keeps the pilot's assists.
		primary_gun.follows_path = old_gun.follows_path
		primary_gun.aim_assist_enabled = old_gun.aim_assist_enabled
		primary_gun.auto_fire_enabled = old_gun.auto_fire_enabled
	missile_launcher = _make_launcher(definition.secondary_weapon_id, definition.secondary_ammo)
	bomb_bay = _make_bomb_bay(definition.secondary_weapon_id, definition.secondary_ammo)
	if bomb_bay != null:
		bomb_bay.rejected.connect(bomb_rejected.emit)
		bomb_bay.released.connect(_on_bomb_released)
	turrets.clear()
	for def: TurretDef in definition.turrets:
		var turret_weapon: WeaponDef = _load_weapon(def.weapon_id, definition.turret_power_scale)
		if turret_weapon != null:
			turrets.append(TurretController.new(turret_weapon, def.arc_deg, def.facing_deg))
	flare_charges = definition.special_charges if definition.special_ability_id == FLARES_ABILITY else 0
	mark_ability = MarkAbility.new(definition.mark) if definition.mark != null else null
	decoy_launcher = null
	if definition.decoy != null:
		decoy_launcher = DecoyLauncher.new(definition.decoy)
		decoy_launcher.build(self)
	combat_target.drone = null
	drone = DroneBrain.new(definition.drone, combat_target) if definition.drone != null else null
	_muzzle.team = definition.team
	flight.out_of_bounds_warning.connect(out_of_bounds_warning.emit)
	flight.band_changed.connect(band_changed.emit)
	flight.band_change_started.connect(band_change_started.emit)
	flight.band_request_rejected.connect(band_request_rejected.emit)
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = definition.collision_radius
	_collision_shape.shape = sphere
	var look: AircraftDef = HomeSide.look(definition)
	_apply_model(look.model_scene)
	_model_rest = _model.basis
	visual = AircraftVisual.new()
	var near: float = look.lod1_distance * SlimBuild.model_range()
	visual.setup(_model, look.model_lod1, near)
	HomeSide.paint(_model, look.team)
	mounts = WeaponMounts.new()
	mounts.build(_model, definition, look.arms, near if look.model_lod1 != null else 0.0)


## Teleports the aircraft (mission start, respawn) without interpolating from the old pose.
## `start_band` < 0 = the definition's start band.
func place(ground_pos: Vector2, heading: float, start_band: int = -1) -> void:
	flight.reset(ground_pos, heading, start_band)
	tick = 0
	if crash != null:
		crash.reset()
	combat_target.reset(ground_pos, flight.shown_band, flight.position.y)
	if targeting != null:
		targeting.reset()
	_apply_state()
	reset_physics_interpolation()


## Right after `place()` or `respawn()`: puts the aircraft at `height` with the speed that belongs there (M8-101);
## 0 = leaves it in its band.
func lift_to(height: float) -> void:
	if height <= 0.0:
		return
	flight.start_at(height)
	combat_target.reset(combat_target.ground_pos, flight.shown_band, flight.position.y)
	_apply_state()
	reset_physics_interpolation()


## Brings a destroyed (or damaged) aircraft back: full HP, full loadout, visible, at the spawn.
func respawn(ground_pos: Vector2, heading: float, start_band: int = -1) -> void:
	health.revive()
	rearm()
	_model.visible = true
	_secondary_was_down = false
	_special_was_down = false
	if drone != null:
		drone.reset()
	input_source.reset()
	place(ground_pos, heading, start_band)


## Parks the instance in a pool: hidden, no processing (children inherit), no input, silent.
func deactivate() -> void:
	if not active:
		return
	active = false
	if decoy_launcher != null:
		decoy_launcher.refill()
	input_source = NullInputSource.new()
	visible = false
	_muzzle_flash.visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	activation_changed.emit(false)


## Takes the instance out of a pool as a fresh unit (full HP and loadout) at the given pose.
## The caller assigns `input_source` afterwards (an AI built for this life).
func activate(ground_pos: Vector2, heading: float, start_band: int = -1) -> void:
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true
	active = true
	respawn(ground_pos, heading, start_band)
	activation_changed.emit(true)


## Switches collisions with the ground and with `obstacles` on (a pilot) or off (null: keeps clear by itself).
func set_collisions(obstacles: ObstacleField) -> void:
	crash = CrashDetector.new(obstacles) if obstacles != null else null
	flight.guard = obstacles == null
	if crash != null:
		crash.grazed.connect(grazed.emit)


## True when the pilot has to pull up now (HUD, cockpit tone).
func must_pull_up() -> bool:
	return crash != null and crash.pull_up and not is_destroyed()


## True when a pilot's aircraft is too slow to fly (HUD).
func is_stalled() -> bool:
	return not is_destroyed() and flight.airframe != null and flight.airframe.is_stalled(flight)


## True while the special input is held on an aircraft whose ability is the recon camera.
func camera_active() -> bool:
	return definition.special_ability_id == RECON_CAMERA_ABILITY and last_intent.special and not is_destroyed()


func is_destroyed() -> bool:
	return health.is_dead()


func _physics_process(delta: float) -> void:
	if health.is_dead():
		# Wreck: no flight, no weapons; the explosion plays at the last position.
		return
	var intent: ControlIntent = input_source.poll(tick)
	last_intent = intent
	flight.wind = WeatherState.wind_now()
	flight.step(intent, delta)
	if intent.autopilot and flight.airframe != null and is_finite(flight.airframe.autopilot_lever()):
		input_source.follow_lever(flight.airframe.autopilot_lever())
	tick += 1
	var ground_pos: Vector2 = Vector2(flight.position.x, flight.position.z)
	var velocity: Vector3 = flight.velocity()
	combat_target.update(ground_pos, flight.shown_band, Vector2(velocity.x, velocity.z))
	combat_target.update_height(flight.position.y, ClimbAid.shown(flight))
	if crash != null:
		crash.update(self, delta)
	if drone != null and projectile_pool != null:
		drone.update(delta, self, projectile_pool.targets())
	if not health.is_dead():
		_update_weapons(intent, delta, ground_pos)
	_secondary_was_down = intent.fire_secondary
	_special_was_down = intent.special
	_apply_state()


func _process(delta: float) -> void:
	var plant: PowerPlant = flight.airframe.power_plant() if flight.airframe != null else null
	if plant != null:
		visual.show_engine(plant)
	elif definition.cruise_speed > 0.0:
		visual.set_speed_ratio(flight.felt_speed / definition.cruise_speed)
	mounts.set_remaining(secondary_ammo_left())
	mounts.update(delta)
	for i: int in turrets.size():
		mounts.aim_turret(i, _turret_yaw(turrets[i]), delta)
	_update_muzzle_flash()


## Yaw of a turret on the model (radians, 0 = ahead) while it has a target, else `INF`.
func _turret_yaw(turret: TurretController) -> float:
	if turret.target == null or turret.direction == Vector2.ZERO:
		return INF
	return -flight.nose().angle_to(turret.direction)


func _on_bomb_released(_slot: int, left: int) -> void:
	mounts.open_bay()
	bomb_released.emit(left)


## The missile or bomb weapon fired by the secondary input; null without one.
func secondary_weapon() -> WeaponDef:
	if missile_launcher != null:
		return missile_launcher.weapon
	if bomb_bay != null:
		return bomb_bay.weapon
	return null


## Missiles or bombs left (0 without a secondary weapon).
func secondary_ammo_left() -> int:
	if missile_launcher != null:
		return missile_launcher.ammo_left
	if bomb_bay != null:
		return bomb_bay.ammo_left
	return 0


## FX-MUZZLE-MG: the flash shows for one rendered frame after each fired round, rolled by the
## golden angle per shot (deterministic, no RNG in presentation).
func _update_muzzle_flash() -> void:
	if primary_gun == null or health.is_dead():
		return
	var rounds: int = primary_gun.rounds_fired_total
	_muzzle_flash.visible = rounds != _flash_rounds
	if rounds != _flash_rounds:
		if mounts.barrel_count() > 0:
			_muzzle_flash.position = _model.basis * mounts.muzzle_of(rounds)
		_muzzle_flash.rotation.z = fmod(rounds * MUZZLE_ROLL_STEP, TAU)
	_flash_rounds = rounds


## Shows the muzzle flash at `share` of its size: seen from the cockpit the full one would hide the target (M8-90).
## The billboard ignores the scale of its node, so the aircraft takes a picture of its own.
func set_flash_share(share: float) -> void:
	var size: Vector2 = _flash_size * share
	var picture: QuadMesh = _muzzle_flash.mesh as QuadMesh
	if picture.size.is_equal_approx(size):
		return
	picture = picture.duplicate() as QuadMesh
	picture.size = size
	_muzzle_flash.mesh = picture


## Restores weapons and countermeasures to the definition's loadout (respawn, rearm).
func rearm() -> void:
	if primary_gun != null:
		primary_gun.refill()
	if missile_launcher != null:
		missile_launcher.refill()
	if bomb_bay != null:
		bomb_bay.refill()
	for turret: TurretController in turrets:
		turret.refill()
	if decoy_launcher != null:
		decoy_launcher.refill()
	flare_charges = definition.special_charges if definition.special_ability_id == FLARES_ABILITY else 0
	if mark_ability != null:
		mark_ability.cancel(true)


## Network duel, guest side: takes over the ammunition counted by the host.
func sync_ammo(gun: int, secondary: int, flares: int) -> void:
	if primary_gun != null:
		primary_gun.ammo_left = gun
	if missile_launcher != null:
		missile_launcher.ammo_left = secondary
	flare_charges = flares


## Network duel, guest side: shows a missile launch decided by the host. Returns the pool slot or -1.
func show_missile_launch(target: CombatTarget) -> int:
	if missile_launcher == null or missile_pool == null:
		return -1
	var slot: int = missile_pool.fire(missile_launcher.weapon, muzzle_now(), target)
	if slot >= 0:
		missile_launcher.launched.emit(target)
	return slot


## Network duel, guest side: shows flares released on the host, which decoyed `decoyed` missiles.
func show_flares(decoyed: int) -> void:
	if missile_pool != null:
		missile_pool.drop_missiles_on(combat_target, decoyed)
	flares_released.emit(flare_charges, decoyed)


func _on_died(killer: Node) -> void:
	if mark_ability != null:
		mark_ability.cancel()
	_model.visible = false
	_muzzle_flash.visible = false
	destroyed.emit(killer)


func _update_weapons(intent: ControlIntent, delta: float, ground_pos: Vector2) -> void:
	_muzzle.origin = ground_pos
	_muzzle.relief = relief()
	_muzzle.velocity = combat_target.velocity
	_point_muzzle(_muzzle)
	# In a steep climb or dive the seekers look at the sky or the ground.
	var can_aim: bool = flight.can_aim()
	if targeting != null and projectile_pool != null:
		targeting.update(delta, intent.next_target, _muzzle, weapon_reach(), projectile_pool.targets())
	if primary_gun != null and projectile_pool != null:
		if mounts.barrel_count() > 0:
			_muzzle.mount = _model.global_basis * mounts.muzzle_of(primary_gun.rounds_fired_total + 1)
		primary_gun.update(delta, intent.fire_primary, _muzzle, aim_targets(), projectile_pool, Rng.stream(&"weapons"))
	var secondary_pressed: bool = intent.fire_secondary and not _secondary_was_down
	if missile_launcher != null and not can_aim:
		missile_launcher.tracker.reset()
	elif missile_launcher != null and projectile_pool != null:
		missile_launcher.tracker.wanted = _missile_target()
		missile_launcher.update(delta, secondary_pressed, _muzzle, projectile_pool.targets(), missile_pool)
	if bomb_bay != null:
		bomb_bay.update(delta, secondary_pressed and not flight.is_overturned(), _muzzle, flight.position.y, bomb_pool)
		if bomb_bay.weapon.guided and bomb_pool != null:
			bomb_pool.steer_guided(self, intent.steer.x)
	if decoy_launcher != null:
		var decoy: Decoy = decoy_launcher.update(delta, secondary_pressed, _muzzle, flight.position.y, projectile_pool)
		if decoy != null and missile_pool != null:
			missile_pool.lure_missiles(
				combat_target, decoy.combat_target, definition.decoy.missile_lure_chance, Rng.stream(&"decoy_lure")
			)
	if projectile_pool != null:
		for i: int in turrets.size():
			turrets[i].mount = _model.global_basis * mounts.turret_muzzle(i)
			turrets[i].update(delta, _muzzle, projectile_pool.targets(), projectile_pool, Rng.stream(&"weapons"))
	if mark_ability != null:
		var mark_targets: Array[CombatTarget] = []
		if projectile_pool != null:
			mark_targets = projectile_pool.targets()
		mark_ability.update(delta, intent.special and not _special_was_down, _muzzle, mark_targets)
	if intent.special and not _special_was_down and flare_charges > 0:
		flare_charges -= 1
		var decoyed: int = 0
		if missile_pool != null:
			decoyed = missile_pool.deploy_flares(combat_target, Rng.stream(&"flares"))
		flares_released.emit(flare_charges, decoyed)


## Gives the aircraft to a pilot: real flight physics (M8-78) and one target for all weapons (M8-79).
func set_piloted() -> void:
	flight.set_piloted(true)
	targeting = TargetSelector.new()


## Targets the guns and the gunsight look at: the chosen one, or all without a pilot.
func aim_targets() -> Array[CombatTarget]:
	return targeting.as_list() if targeting != null else projectile_pool.targets()


## Range (m) of the farthest weapon that still has ammunition, with the lead of the gunsight.
func weapon_reach() -> float:
	var reach: float = 0.0
	if primary_gun != null:
		reach = primary_gun.weapon.range_m * GunController.LEAD_RANGE_FACTOR
	if missile_launcher != null and missile_launcher.ammo_left > 0:
		reach = maxf(reach, missile_launcher.weapon.range_m)
	return reach


## Missiles go for the chosen target. While that is one they cannot hit they keep the aircraft their seeker has found.
func _missile_target() -> CombatTarget:
	if targeting == null:
		return null
	var chosen: CombatTarget = targeting.target
	var weapon: WeaponDef = missile_launcher.weapon
	if chosen != null and (weapon.hits_ground if chosen.is_ground else weapon.hits_air):
		return chosen
	var found: CombatTarget = missile_launcher.tracker.candidate
	return found if found != null and found.is_alive() else null


func _load_weapon(weapon_id: StringName, share: float = 1.0) -> WeaponDef:
	if weapon_id == &"":
		return null
	var path: String = WEAPON_PATH % weapon_id
	if not ResourceLoader.exists(path):
		push_warning("Aircraft %s: weapon '%s' has no content file (%s)" % [definition.id, weapon_id, path])
		return null
	var base: WeaponDef = load(path)
	var power: float = definition.power_scale * share
	if power == 1.0:
		return base
	var runtime: WeaponDef = base.duplicate()
	runtime.damage *= power
	return runtime


func _make_gun(weapon_id: StringName) -> GunController:
	var weapon: WeaponDef = _load_weapon(weapon_id)
	return GunController.new(weapon) if weapon != null else null


func _make_bomb_bay(weapon_id: StringName, ammo: int) -> BombBay:
	var weapon: WeaponDef = _load_weapon(weapon_id)
	if weapon == null or weapon.kind != WeaponDef.Kind.BOMB or ammo <= 0:
		return null
	return BombBay.new(weapon, ammo)


## Ground point a bomb released now would hit (HUD bomb sight); Vector2.INF without bombs.
func bomb_impact_preview() -> Vector2:
	if bomb_bay == null:
		return Vector2.INF
	return bomb_bay.impact_preview(muzzle_now(), flight.position.y)


## Hills of the map (M8-32); null on flat maps.
func relief() -> TerrainFloorDef:
	var hills: TerrainFloorDef = projectile_pool.relief if projectile_pool != null else null
	return hills if hills != null and hills.applies_at(flight.position.x, flight.position.z) else null


## Direction, height and climb of the fixed guns: they fire along the flight path.
func _point_muzzle(m: MuzzleState) -> void:
	m.forward = flight.nose()
	m.elevation = flight.airframe.gun_elevation(flight) if flight.airframe != null else flight.path_elevation()
	m.climb = flight.vertical_speed
	m.band = flight.shown_band
	m.height = flight.position.y


## Muzzle snapshot of the current state (outside the weapon step, e.g. HUD queries).
func muzzle_now() -> MuzzleState:
	var m: MuzzleState = MuzzleState.new()
	m.origin = Vector2(flight.position.x, flight.position.z)
	var v: Vector3 = flight.velocity()
	m.velocity = Vector2(v.x, v.z)
	_point_muzzle(m)
	m.team = definition.team
	m.shooter = self
	m.relief = relief()
	return m


func _make_launcher(weapon_id: StringName, ammo: int) -> MissileLauncher:
	var weapon: WeaponDef = _load_weapon(weapon_id)
	if weapon == null or weapon.kind != WeaponDef.Kind.MISSILE or ammo <= 0:
		return null
	return MissileLauncher.new(weapon, ammo)


## Basis from heading/pitch/bank: yaw = -heading (heading is clockwise from above, forward = -Z),
## pitch positive = nose up, bank positive = right wing down (roll about -Z).
static func basis_for(heading: float, pitch: float, bank: float) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(-heading), deg_to_rad(-bank)))


func _apply_state() -> void:
	var drawn: Vector3 = flight.position + view_offset
	var body: Basis = basis_for(flight.heading, flight.pitch, flight.bank)
	global_transform = Transform3D(body, drawn)
	_model.basis = _model_rest
	if mounts.barrel_count() == 0:
		_muzzle_flash.position = _flash_rest


## Presentation of a start: the wheels are still out and fold into the airframe.
func raise_gear() -> void:
	var look: AircraftDef = HomeSide.look(definition)
	visual.raise_gear(look.gear_scene, look.team)


## Unit vector along the drawn nose, for the gunsight.
func shown_nose() -> Vector3:
	return -_model.get_global_transform_interpolated().basis.z.normalized()


## Replaces the default `Model` child by `scene` (spawn time, never in combat).
func _apply_model(scene: PackedScene) -> void:
	if scene == null:
		return
	var replacement: Node3D = scene.instantiate() as Node3D
	if replacement == null:
		push_error("Aircraft %s: model_scene root is not a Node3D" % definition.id)
		return
	var index: int = _model.get_index()
	remove_child(_model)
	_model.free()
	replacement.name = "Model"
	add_child(replacement)
	move_child(replacement, index)
	_model = replacement
