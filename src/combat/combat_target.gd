# SPDX-License-Identifier: GPL-2.0-only
## Hit-test record of one unit, owned and refreshed by the unit every physics tick (flight runs
## before combat in the tick order, docs/03-architecture.md §4.4). ProjectilePool reads it.
## Ground positions are XZ (Vector2(x, z)); hit tests are 2D plus band rules.
class_name CombatTarget
extends RefCounted

var health: Health
var radius: float
var band: AltitudeBand.Band = AltitudeBand.Band.MID
## Position at the start and end of the current tick. Projectiles test against the relative
## motion so a fast target cannot be skipped between ticks.
var previous_ground_pos: Vector2 = Vector2.ZERO
var ground_pos: Vector2 = Vector2.ZERO
## XZ velocity in m/s reported by the owner (lead computation).
var velocity: Vector2 = Vector2.ZERO
## True for ground units (hit by bombs and ground-attack weapons, not by air-to-air rules).
var is_ground: bool = false


func _init(p_health: Health, p_radius: float, p_band: AltitudeBand.Band, p_ground_pos: Vector2) -> void:
	assert(p_health != null, "CombatTarget needs a Health")
	assert(p_radius > 0.0, "CombatTarget radius must be > 0")
	health = p_health
	radius = p_radius
	band = p_band
	previous_ground_pos = p_ground_pos
	ground_pos = p_ground_pos


## Call once per physics tick after the unit moved.
func update(p_ground_pos: Vector2, p_band: AltitudeBand.Band, p_velocity: Vector2 = Vector2.ZERO) -> void:
	previous_ground_pos = ground_pos
	ground_pos = p_ground_pos
	band = p_band
	velocity = p_velocity


## Teleport (spawn, respawn): no swept motion from the old position.
func reset(p_ground_pos: Vector2, p_band: AltitudeBand.Band) -> void:
	previous_ground_pos = p_ground_pos
	ground_pos = p_ground_pos
	band = p_band


## Instance id of the unit node that owns the Health (0 if none); lets a projectile skip its shooter.
func owner_id() -> int:
	var unit: Node = health.get_parent() if is_instance_valid(health) else null
	return unit.get_instance_id() if unit != null else 0


func team() -> Team.Faction:
	return health.team


func is_alive() -> bool:
	return is_instance_valid(health) and not health.is_dead()
