# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Hit-test record of one unit, owned and refreshed by the unit every physics tick (flight runs
## before combat in the tick order, docs/03-architecture.md §4.4). ProjectilePool reads it.
## Ground positions are XZ (Vector2(x, z)); hit tests are 2D plus band rules.
class_name CombatTarget
extends RefCounted

## Emitted when the number of seekers locked on this unit or missiles guiding on it changes
## (lock / missile warnings for HUD and audio, evasion for AI).
signal threat_changed(locks: int, incoming_missiles: int)

## Share of the player's radar range from which an enemy aircraft may fire: it has been a dot on the radar for a while.
const FAIR_RADAR_SHARE: float = 0.8

var health: Health
var radius: float
var band: AltitudeBand.Band = AltitudeBand.Band.MID
## Position at the start and end of the current tick. Projectiles test against the relative
## motion so a fast target cannot be skipped between ticks.
var previous_ground_pos: Vector2 = Vector2.ZERO
var ground_pos: Vector2 = Vector2.ZERO
## Height in metres at the start and end of the current tick; NAN = unknown, then band rules apply.
var previous_height: float = NAN
var height: float = NAN
## Climb rate in m/s (gun elevation leads with it).
var vertical_speed: float = 0.0
## XZ velocity in m/s reported by the owner (lead computation).
var velocity: Vector2 = Vector2.ZERO
## Seekers currently locked on this unit and missiles currently guiding on it (never negative).
var locks: int = 0
var incoming_missiles: int = 0
## True for ground units (hit by bombs and ground-attack weapons, not by air-to-air rules).
var is_ground: bool = false
## Height of the ground under a ground unit on a map with hills (M8-32); 0 on flat maps.
var ground_height: float = 0.0
## SAM sites currently locked on this unit; a subset of `locks` (HUD says "SAM LOCK", M4-05).
var sam_locks: int = 0
## Radar stations of each team (index = Team.Faction) currently tracking this unit (M4-05).
var radar_tracks: PackedInt32Array = PackedInt32Array([0, 0, 0])
## Decoy drone (M4-08): an air target that AA guns and SAM sites prefer over real aircraft.
var is_decoy: bool = false
## Drone behaviour of the owning unit (M4-11); null for every other unit. DroneEffects reads it.
var drone: DroneDef
## Watcher drone (M4-11): true once its alert is raised (cleared on respawn).
var alert_active: bool = false
## Radar range of the aircraft in clear weather, m (`AircraftDef.radar_range`); 0 for other units.
var radar_range: float = 0.0
## The aircraft of the person at this device: enemy pilots and turrets fire at it only from inside its radar (M8-43).
var is_player: bool = false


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


## Height of an aircraft; call once per tick next to `update`.
func update_height(p_height: float, p_vertical_speed: float) -> void:
	previous_height = height if not is_nan(height) else p_height
	height = p_height
	vertical_speed = p_vertical_speed


## Teleport (spawn, respawn): no swept motion from the old position.
func reset(p_ground_pos: Vector2, p_band: AltitudeBand.Band, p_height: float = NAN) -> void:
	previous_ground_pos = p_ground_pos
	ground_pos = p_ground_pos
	band = p_band
	previous_height = p_height
	height = p_height
	vertical_speed = 0.0


## Height at which rounds must arrive: the ground for ground units, NAN = unknown.
func aim_height() -> float:
	return ground_height if is_ground else height


## Position in space at which rounds must arrive.
func aim_point() -> Vector3:
	return Vector3(ground_pos.x, aim_height(), ground_pos.y)


func change_threat(lock_delta: int, incoming_delta: int) -> void:
	var new_locks: int = maxi(locks + lock_delta, 0)
	var new_incoming: int = maxi(incoming_missiles + incoming_delta, 0)
	if new_locks == locks and new_incoming == incoming_missiles:
		return
	locks = new_locks
	incoming_missiles = new_incoming
	threat_changed.emit(locks, incoming_missiles)


## A SAM lock starts (+1) or ends (-1); also counts as a seeker lock (`threat_changed`).
func change_sam_lock(delta: int) -> void:
	sam_locks = maxi(sam_locks + delta, 0)
	change_threat(delta, 0)


## A radar station of `team` starts (+1) or stops (-1) tracking this unit.
func change_radar_track(team: Team.Faction, delta: int) -> void:
	radar_tracks[team] = maxi(radar_tracks[team] + delta, 0)


## True while at least one radar station of `team` tracks this unit.
func is_revealed_to(team: Team.Faction) -> bool:
	return radar_tracks[team] > 0


## False for a shooter `distance` metres away from the player that is outside the player's radar or at its rim.
func is_fair_from(distance: float) -> bool:
	return not is_player or distance <= radar_range * WeatherState.radar_factor() * FAIR_RADAR_SHARE


## Instance id of the unit node that owns the Health (0 if none); lets a projectile skip its shooter.
func owner_id() -> int:
	var unit: Node = health.get_parent() if is_instance_valid(health) else null
	return unit.get_instance_id() if unit != null else 0


func team() -> Team.Faction:
	return health.team


func is_alive() -> bool:
	return is_instance_valid(health) and not health.is_dead()


## Height of the ground under a unit (M8-32, on every map since M8-36). Without `ProjectilePool.relief` rounds land at
## height 0, so a unit on a shore or river bank below that counts as standing at 0: rounds would fall short of it.
func stand_at(height_m: float, pool: ProjectilePool) -> void:
	var hills: bool = pool != null and pool.relief != null and pool.relief.applies_at(ground_pos.x, ground_pos.y)
	ground_height = height_m if hills else maxf(height_m, 0.0)
