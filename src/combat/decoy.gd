# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One decoy drone (Scout T3, M4-08; rules in DecoyDef). Pre-built by DecoyLauncher when its
## aircraft spawns and reused for every launch: no nodes are created in combat.
## While flying it is a hostile-air CombatTarget flagged `is_decoy` in the ProjectilePool registry,
## which AA guns and SAM sites prefer over real aircraft (GroundSite.nearest_decoy).
## Flight: straight line at the launch band and height, `lifetime_s`, then it expires harmlessly.
class_name Decoy
extends Node3D

signal expired(decoy: Decoy)

## After aircraft (priority 0) so a decoy launched this tick moves from the launch point next tick.
const PHYSICS_PRIORITY: int = 10

var definition: DecoyDef
var health: Health
var combat_target: CombatTarget
## True while flying (registered as a target).
var flying: bool = false
var age: float = 0.0

var _pool: ProjectilePool
var _ground_pos: Vector2 = Vector2.ZERO
var _velocity: Vector2 = Vector2.ZERO
var _height: float = 0.0


func _init(p_definition: DecoyDef) -> void:
	assert(p_definition != null, "Decoy needs a DecoyDef")
	definition = p_definition
	name = "Decoy"
	top_level = true
	visible = false
	process_physics_priority = PHYSICS_PRIORITY
	health = Health.new()
	health.name = "Health"
	add_child(health)
	health.configure(float(definition.max_hp), 0.0, Team.Faction.NEUTRAL)
	health.died.connect(_on_died)
	combat_target = CombatTarget.new(health, definition.radius_m, AltitudeBand.Band.MID, Vector2.ZERO)
	combat_target.is_decoy = true
	if definition.model != null:
		var model: Node3D = definition.model.instantiate() as Node3D
		if model != null:
			model.name = "Model"
			add_child(model)


## Starts a flight from `origin` (XZ) at `height` m in `band` with XZ `velocity`, registered in
## `pool` (may be null: then nothing can see or shoot the decoy).
func launch(
	team: Team.Faction, origin: Vector2, height: float, band: AltitudeBand.Band, velocity: Vector2, pool: ProjectilePool
) -> void:
	if flying:
		expire()
	health.configure(float(definition.max_hp), 0.0, team)
	_ground_pos = origin
	_velocity = velocity
	_height = height
	age = 0.0
	combat_target.reset(origin, band, height)
	_pool = pool
	if _pool != null:
		_pool.register_target(combat_target)
	flying = true
	visible = true
	_apply_transform()
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	if not flying:
		return
	age += delta
	_ground_pos += _velocity * delta
	combat_target.update(_ground_pos, combat_target.band, _velocity)
	_apply_transform()
	if age >= definition.lifetime_s:
		expire()


## Ends the flight (lifetime over, shot down, launcher removed).
func expire() -> void:
	if not flying:
		return
	flying = false
	visible = false
	if _pool != null:
		_pool.unregister_target(combat_target)
	_pool = null
	expired.emit(self)


func ground_position() -> Vector2:
	return _ground_pos


func _on_died(_killer: Node) -> void:
	expire()


func _apply_transform() -> void:
	var at: Vector3 = Vector3(_ground_pos.x, _height, _ground_pos.y)
	var basis: Basis = Basis.IDENTITY
	if _velocity.length_squared() > 1e-6:
		basis = Basis.looking_at(Vector3(_velocity.x, 0.0, _velocity.y), Vector3.UP)
	global_transform = Transform3D(basis, at)
