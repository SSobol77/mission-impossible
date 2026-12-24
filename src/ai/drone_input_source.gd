# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Hornet pilot (M4-11, docs/04-aircraft-units.md §5): a cheap InputSource for kamikaze drones.
## No states, no weapons, no randomness: every RETARGET_INTERVAL it picks the nearest hostile
## aircraft within `pursuit_range_m`, else the nearest hostile ground unit within
## `ground_search_radius_m` (diving to LOW), else it circles its patrol centre. Each tick it steers
## at the target's lead point at full throttle and asks for the target's band (LOW for ground).
## Contact damage is DroneBrain's job; this only flies.
class_name DroneInputSource
extends InputSource

const RETARGET_INTERVAL: float = 0.5
## Heading error (deg) that maps to full stick.
const FULL_STICK_ERROR_DEG: float = 20.0
## Patrol orbit radius around the centre (m).
const ORBIT_RADIUS_M: float = 400.0

var aircraft: Aircraft
var definition: DroneDef
var patrol_center: Vector2
var target: CombatTarget

var _retarget_timer: float = 0.0


func _init(p_aircraft: Aircraft, p_patrol_center: Vector2) -> void:
	assert(p_aircraft != null and p_aircraft.definition.drone != null, "DroneInputSource needs a drone aircraft")
	aircraft = p_aircraft
	definition = p_aircraft.definition.drone
	patrol_center = p_patrol_center


func reset() -> void:
	target = null
	_retarget_timer = 0.0


func poll(_tick: int) -> ControlIntent:
	var intent: ControlIntent = ControlIntent.new()
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	_retarget_timer -= dt
	if target != null and not target.is_alive():
		target = null
		_retarget_timer = 0.0
	if _retarget_timer <= 0.0:
		_retarget_timer = RETARGET_INTERVAL
		target = _pick_target()
	var me: CombatTarget = aircraft.combat_target
	intent.steer.y = 1.0
	if target == null:
		_steer_to(intent, _orbit_point(me.ground_pos))
		return intent.sanitize()
	var speed: float = maxf(aircraft.flight.speed, 1.0)
	_steer_to(intent, AimSolver.lead_point(me.ground_pos, me.velocity, target.ground_pos, target.velocity, speed))
	var band: AltitudeBand.Band = AltitudeBand.Band.LOW if target.is_ground else target.band
	if not aircraft.flight.is_transitioning() and band != aircraft.flight.effective_band():
		intent.altitude_request = signi(int(band) - aircraft.flight.effective_band())
	return intent.sanitize()


func _pick_target() -> CombatTarget:
	var pool: ProjectilePool = aircraft.projectile_pool
	if pool == null:
		return null
	var targets: Array[CombatTarget] = pool.targets()
	var me: CombatTarget = aircraft.combat_target
	var air: CombatTarget = DroneBrain.nearest_hostile_air(me, targets, definition.pursuit_range_m)
	if air != null:
		return air
	return DroneBrain.nearest_hostile_ground(me, targets, definition.ground_search_radius_m)


## A point a quarter turn ahead on the orbit around the patrol centre.
func _orbit_point(at: Vector2) -> Vector2:
	var rel: Vector2 = at - patrol_center
	if rel.length_squared() < 1.0:
		rel = Vector2(ORBIT_RADIUS_M, 0.0)
	return patrol_center + rel.normalized().rotated(PI * 0.25) * ORBIT_RADIUS_M


func _steer_to(intent: ControlIntent, point: Vector2) -> void:
	var rel: Vector2 = point - aircraft.combat_target.ground_pos
	if rel.length_squared() < 1.0:
		return
	var err: float = wrapf(FlightModel.heading_of(rel) - aircraft.flight.heading, -180.0, 180.0)
	intent.steer.x = clampf(err / FULL_STICK_ERROR_DEG, -1.0, 1.0)
