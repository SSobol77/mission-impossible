# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Static ground site (AA gun, SAM site, radar station; docs/04-aircraft-units.md §3): shared life
## cycle of the pooled, static ground units the Spawner places on markers.
##
## - Health from the GroundUnitDef, a LOW-band ground CombatTarget (registered by the owner).
## - Optional yaw pivot `Turret` inside `Model` (heading in degrees, FlightModel convention).
## - Death swaps the model for pre-built rubble + scorch decal (no instantiation in combat).
## - Pooling: `deactivate()` parks the site hidden and unprocessed, `activate()` revives it at a site.
## Subclasses add behaviour through `_configure()`, `_on_activated()`, `_on_destroyed()` and their own
## `_physics_process`; they run after aircraft (which refresh their CombatTarget) and before the pools.
class_name GroundSite
extends Node3D

signal destroyed(killer: Node)
## Pooled units (Spawner, M3-04): false while parked in the pool (hidden, not processed).
signal activation_changed(active: bool)

const PHYSICS_PRIORITY: int = 50
## Height of the barrel or seeker above the ground, for lines of sight (M8-32).
const SIGHT_HEIGHT: float = 4.0
const WEAPON_PATH: String = "res://content/weapons/%s.tres"

@export var definition: GroundUnitDef
@export var difficulty: Difficulty.Level = Difficulty.Level.PILOT

## Which of the definition's models this site shows (`GroundUnitDef.model_of`); set before it enters the tree.
var look: int = 0
## Set by the owning scene when it knows the ground of the map: models then stand on it (M8-65).
var surface: GroundSurface
## Set by the owning scene (mission, sandbox): target registry and round pool.
var projectile_pool: ProjectilePool
## Set by the owning scene when the site launches missiles (SAM).
var missile_pool: MissilePool
var combat_target: CombatTarget
## Turret heading in degrees (FlightModel convention: 0 = -Z, clockwise from above).
var yaw: float = 0.0
## False while the instance is parked in a Spawner pool.
var active: bool = true

var _muzzle: MuzzleState = MuzzleState.new()
var _turret: Node3D
## Direction of the hull (degrees, FlightModel convention); the turret turns on it.
var _hull_yaw: float = 0.0

@onready var health: Health = $Health
@onready var _model: Node3D = $Model
@onready var _rubble: Node3D = $Rubble
@onready var _scorch: Decal = $Scorch


func _init() -> void:
	process_physics_priority = PHYSICS_PRIORITY


func _ready() -> void:
	assert(definition != null, "GroundSite needs a GroundUnitDef")
	var errors: PackedStringArray = definition.validate()
	if not errors.is_empty():
		push_error("%s %s: invalid definition: %s" % [get_class(), definition.id, ", ".join(errors)])
	health.configure(
		float(definition.max_hp),
		float(definition.armor),
		definition.team,
		definition.bullet_factor,
		float(definition.bullet_armor())
	)
	health.bomb_factor = definition.bomb_factor
	health.died.connect(_on_died)
	var ground_pos: Vector2 = Vector2(global_position.x, global_position.z)
	combat_target = CombatTarget.new(health, definition.collision_radius, AltitudeBand.Band.LOW, ground_pos)
	combat_target.is_ground = true
	_muzzle.origin = ground_pos
	_muzzle.team = definition.team
	_muzzle.shooter = self
	yaw = wrapf(-rad_to_deg(rotation.y), 0.0, 360.0)
	rotation.y = 0.0
	_rubble.visible = false
	_scorch.visible = false
	_dress()
	_turret = _model.find_child("Turret", true, false)
	_settle()
	_configure()
	_apply_turret()


## Parks the site in a pool: hidden, not processed, no target.
func deactivate() -> void:
	if not active:
		return
	active = false
	_on_deactivated()
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	activation_changed.emit(false)


## Takes the site out of a pool as a fresh unit at `site` (world position on the ground) with the
## turret facing `heading` (degrees, FlightModel convention). The caller registers `combat_target`.
func activate(site: Vector3, heading: float) -> void:
	global_position = site
	var ground_pos: Vector2 = Vector2(site.x, site.z)
	combat_target.reset(ground_pos, AltitudeBand.Band.LOW)
	_stand_at(site.y)
	_muzzle.origin = ground_pos
	yaw = wrapf(heading, 0.0, 360.0)
	_settle()
	health.revive()
	_model.visible = true
	_rubble.visible = false
	_scorch.visible = false
	_on_activated()
	_apply_turret()
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true
	active = true
	reset_physics_interpolation()
	activation_changed.emit(true)


## Turns the turret towards `desired` (degrees) at most `traverse_speed`; returns the remaining error.
func slew_towards(desired: float, delta: float) -> float:
	var error: float = wrapf(desired - yaw, -180.0, 180.0)
	var step: float = definition.traverse_speed * delta
	yaw = wrapf(yaw + clampf(error, -step, step), 0.0, 360.0)
	_apply_turret()
	return wrapf(desired - yaw, -180.0, 180.0)


## Nearest alive hostile aircraft within `range_m` whose band `weapon` may hit (any band when null).
func nearest_hostile_aircraft(range_m: float, weapon: WeaponDef) -> CombatTarget:
	if projectile_pool == null:
		return null
	var best: CombatTarget = null
	var best_dist: float = range_m * range_m
	for t: CombatTarget in projectile_pool.targets():
		if not is_hostile_aircraft(t, weapon):
			continue
		var dist: float = t.ground_pos.distance_squared_to(_muzzle.origin)
		if dist <= best_dist and sees(t):
			best_dist = dist
			best = t
	return best


## Nearest flying hostile decoy (M4-08) within `range_m` whose band `weapon` may hit, else null.
## Sites switch to it from a real aircraft: decoys draw AA fire.
func nearest_decoy(range_m: float, weapon: WeaponDef) -> CombatTarget:
	if projectile_pool == null:
		return null
	var best: CombatTarget = null
	var best_dist: float = range_m * range_m
	for t: CombatTarget in projectile_pool.targets():
		if not t.is_decoy or not is_hostile_aircraft(t, weapon):
			continue
		var dist: float = t.ground_pos.distance_squared_to(_muzzle.origin)
		if dist <= best_dist and sees(t):
			best_dist = dist
			best = t
	return best


## True where rounds meet the hills: heights count for the aim.
func _is_among_hills() -> bool:
	var hills: TerrainFloorDef = projectile_pool.relief
	return hills != null and hills.applies_at(global_position.x, global_position.z)


## False when a hill stands between this site and an aircraft (M8-32).
func sees(t: CombatTarget) -> bool:
	if projectile_pool == null or projectile_pool.relief == null or is_nan(t.height):
		return true
	return not projectile_pool.relief.hides(global_position + Vector3.UP * SIGHT_HEIGHT, t.aim_point())


func is_hostile_aircraft(t: CombatTarget, weapon: WeaponDef) -> bool:
	if t == combat_target or t.is_ground or not t.is_alive():
		return false
	if not Team.is_hostile(definition.team, t.team()):
		return false
	return weapon == null or weapon.can_hit_band(t.band, t.band) and weapon.reaches_up(t.height - global_position.y)


func _stand_at(height: float) -> void:
	combat_target.stand_at(height, projectile_pool)


## True while the intact model stands on the map.
func is_standing() -> bool:
	return active and _model.visible


## Boxes of the model's parts that reach at least `min_height` above the ground, relative to the unit (M8-36).
## The turret counts in its present direction; units with one are small.
func solid_boxes(min_height: float) -> Array[AABB]:
	var boxes: Array[AABB] = []
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		if part.mesh == null:
			continue
		var box: AABB = global_transform.affine_inverse() * part.global_transform * part.get_aabb()
		if box.end.y >= min_height:
			boxes.append(box)
	return boxes


## Where the model or its wreck stands on the ground, in the world.
func wreck_position() -> Vector3:
	return _rubble.global_position


func ground_origin() -> Vector2:
	return _muzzle.origin


## Builds the intact and the destroyed state from the definition, once (before pooling, never in combat). Scenes with
## models of their own keep them.
func _dress() -> void:
	var scene: PackedScene = definition.model_of(look)
	if scene == null or _model.get_child_count() > 0:
		return
	_model.add_child(VehiclePaint.build(scene, definition.team))
	if definition.rubble_model != null:
		_rubble.add_child(definition.rubble_model.instantiate())
	elif VehiclePaint.is_vehicle(scene):
		_rubble.add_child(VehiclePaint.build_wreck(scene))


## Puts the model on the ground: a vehicle with its hull in the direction of `yaw`, tilted with the slope; a building
## upright. Units that stand on something else (`floats`) keep the height of their marker.
func _settle() -> void:
	var stand: Transform3D = Transform3D(Basis.IDENTITY, global_position)
	if VehiclePaint.is_vehicle(definition.model):
		_hull_yaw = yaw
		var forward: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(yaw))
		stand.basis = Basis.looking_at(forward)
		if surface != null:
			stand = surface.pose(global_position, forward, LaneBed.HALF)
	elif surface != null and not definition.floats:
		var height: float = surface.height_at(global_position.x, global_position.z)
		if not is_nan(height):
			stand.origin.y = height
	_stand_model(stand)


## Moves the model and the rubble, not the node: the target, the muzzle and the scorch mark keep their place.
func _stand_model(stand: Transform3D) -> void:
	stand.origin -= global_position
	_model.transform = stand
	_rubble.transform = stand


## Subclass hooks.
func _configure() -> void:
	pass


func _on_activated() -> void:
	pass


func _on_deactivated() -> void:
	pass


func _on_destroyed() -> void:
	pass


func _apply_turret() -> void:
	if _turret != null:
		_turret.rotation.y = -deg_to_rad(yaw - _hull_yaw)


func _on_died(killer: Node) -> void:
	_on_destroyed()
	_model.visible = false
	_rubble.visible = true
	_scorch.visible = true
	destroyed.emit(killer)
