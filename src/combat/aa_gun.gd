# SPDX-License-Identifier: GPL-2.0-only
## Light AA gun (docs/04-aircraft-units.md §3): static turret that tracks the nearest hostile
## aircraft it can hit, leads it and fires flak rounds into the ProjectilePool.
##
## Rules:
## - Only aircraft in bands allowed by the weapon's `target_band_mask` are engaged (flak: LOW, MID);
##   the pool enforces the same mask on every round, so HIGH is never hit.
## - The turret yaws at most `traverse_speed`; it fires only when within `fire_tolerance_deg` of
##   the lead solution and `reaction_time` after acquiring the target.
## - Each round gets a random aim error (half-angle by difficulty, seeded `Rng.stream(&"aa")`).
## - On death the model is swapped for rubble and a scorch decal (pre-built hidden children, no
##   instantiation in combat) and the gun stops.
## Runs after aircraft (which refresh their CombatTarget) and before the pools.
class_name AaGun
extends Node3D

signal destroyed(killer: Node)
## Pooled units (Spawner, M3-04): false while parked in the pool (hidden, not processed).
signal activation_changed(active: bool)

const PHYSICS_PRIORITY: int = 50
const WEAPON_PATH: String = "res://content/weapons/%s.tres"

@export var definition: GroundUnitDef
@export var difficulty: Difficulty.Level = Difficulty.Level.PILOT

## Set by the owning scene (mission, sandbox); without it the gun only tracks.
var projectile_pool: ProjectilePool
var combat_target: CombatTarget
var gun: GunController
## Turret heading in degrees (FlightModel convention: 0 = -Z, clockwise from above).
var yaw: float = 0.0
var current_target: CombatTarget
## False while the instance is parked in a Spawner pool.
var active: bool = true

var _engage_time: float = 0.0
var _muzzle: MuzzleState = MuzzleState.new()
var _no_assist_targets: Array[CombatTarget] = []

@onready var health: Health = $Health
@onready var _model: Node3D = $Model
@onready var _rubble: Node3D = $Rubble
@onready var _scorch: Decal = $Scorch
@onready var _turret: Node3D = $Model.find_child("Turret", true, false)


func _init() -> void:
	process_physics_priority = PHYSICS_PRIORITY


func _ready() -> void:
	assert(definition != null, "AaGun needs a GroundUnitDef")
	var errors: PackedStringArray = definition.validate()
	if not errors.is_empty():
		push_error("AaGun %s: invalid definition: %s" % [definition.id, ", ".join(errors)])
	health.configure(float(definition.max_hp), float(definition.armor), definition.team)
	health.died.connect(_on_died)
	var ground_pos: Vector2 = Vector2(global_position.x, global_position.z)
	combat_target = CombatTarget.new(health, definition.collision_radius, AltitudeBand.Band.LOW, ground_pos)
	combat_target.is_ground = true
	var weapon: WeaponDef = load(WEAPON_PATH % definition.weapon_id)
	gun = GunController.new(weapon)
	_muzzle.origin = ground_pos
	_muzzle.team = definition.team
	_muzzle.shooter = self
	yaw = wrapf(-rad_to_deg(rotation.y), 0.0, 360.0)
	rotation.y = 0.0
	_rubble.visible = false
	_scorch.visible = false
	_apply_turret()


## Parks the gun in a pool: hidden, not processed, no target.
func deactivate() -> void:
	if not active:
		return
	active = false
	current_target = null
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	activation_changed.emit(false)


## Takes the gun out of a pool as a fresh unit at `site` (world position on the ground) with the
## turret facing `heading` (degrees, FlightModel convention). The caller registers `combat_target`.
func activate(site: Vector3, heading: float) -> void:
	global_position = site
	var ground_pos: Vector2 = Vector2(site.x, site.z)
	combat_target.reset(ground_pos, AltitudeBand.Band.LOW)
	_muzzle.origin = ground_pos
	yaw = wrapf(heading, 0.0, 360.0)
	health.revive()
	gun.refill()
	current_target = null
	_engage_time = 0.0
	_model.visible = true
	_rubble.visible = false
	_scorch.visible = false
	_apply_turret()
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true
	active = true
	reset_physics_interpolation()
	activation_changed.emit(true)


func _physics_process(delta: float) -> void:
	if health.is_dead() or projectile_pool == null:
		return
	var targets: Array[CombatTarget] = projectile_pool.targets()
	var target: CombatTarget = _select_target(targets)
	if target != current_target:
		current_target = target
		_engage_time = 0.0
	if target == null:
		return
	_engage_time += delta
	var weapon: WeaponDef = gun.weapon
	var dir: Vector2 = AimSolver.intercept_direction(
		target.ground_pos - _muzzle.origin, target.velocity, weapon.projectile_speed
	)
	if dir == Vector2.ZERO:
		return
	var desired: float = FlightModel.heading_of(dir)
	var error: float = wrapf(desired - yaw, -180.0, 180.0)
	var step: float = definition.traverse_speed * delta
	yaw = wrapf(yaw + clampf(error, -step, step), 0.0, 360.0)
	_apply_turret()
	var aligned: bool = (
		absf(wrapf(desired - yaw, -180.0, 180.0)) <= definition.fire_tolerance_deg
		and _engage_time >= definition.reaction_time
	)
	var rng: RandomNumberGenerator = Rng.stream(&"aa")
	var max_error: float = definition.aim_error_for(difficulty)
	var aim_error: float = rng.randf_range(-max_error, max_error) if max_error > 0.0 else 0.0
	var aim_heading: float = deg_to_rad(yaw + aim_error)
	_muzzle.forward = Vector2(sin(aim_heading), -cos(aim_heading))
	# Rounds fly at the target's band; the weapon's band mask still applies on every hit test.
	_muzzle.band = target.band
	gun.update(delta, aligned, _muzzle, _no_assist_targets, projectile_pool, Rng.stream(&"weapons"))


## Nearest alive hostile aircraft in range whose band the weapon may hit; keeps the current target
## while it stays valid to avoid flicking between equidistant targets.
func _select_target(targets: Array[CombatTarget]) -> CombatTarget:
	if current_target != null and _is_valid_target(current_target):
		return current_target
	var best: CombatTarget = null
	var best_dist: float = INF
	for t: CombatTarget in targets:
		if not _is_valid_target(t):
			continue
		var dist: float = t.ground_pos.distance_squared_to(_muzzle.origin)
		if dist < best_dist:
			best_dist = dist
			best = t
	return best


func _is_valid_target(t: CombatTarget) -> bool:
	if t == combat_target or t.is_ground or not t.is_alive():
		return false
	if not Team.is_hostile(definition.team, t.team()):
		return false
	if not gun.weapon.can_hit_band(t.band, t.band):
		return false
	return t.ground_pos.distance_to(_muzzle.origin) <= gun.weapon.range_m


func _apply_turret() -> void:
	if _turret != null:
		_turret.rotation.y = -deg_to_rad(yaw)


func _on_died(killer: Node) -> void:
	current_target = null
	_model.visible = false
	_rubble.visible = true
	_scorch.visible = true
	destroyed.emit(killer)
