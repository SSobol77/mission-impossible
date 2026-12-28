# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Scripted ground-attack pilot (M4-09): attacks ground targets in passes with the guns (scout,
## fighter) or the bomb bay (bomber), the way a player flies close air support. Used by the role probe
## (`tools/probe_mission_roles.tscn`) to show that a CAS mission is completable with every role
## without player skill. Deterministic: decisions depend only on the aircraft and target state.
##
## Behaviour per tick:
## - Target: the first living entry of `target_provider.call()` (an `Array[CombatTarget]` in priority
##   order). The provider is asked again when the target dies, every `RETARGET_TICKS`, and when the
##   current target is no longer in its list (pooled targets are reused for new units).
## - Attack run: steer at the target in `attack_band`. GUNS leads the target by the round's flight
##   time and fires while the aim point is inside the target's angular size (at least
##   `min_fire_cone_deg`) and within `gun_range_m`. BOMBS releases (rising edge of the secondary
##   input) when the bomb sight's impact point is within `release_radius_m` of where the target will
##   be when the bomb lands.
## - Break off: closer than `break_off_m` (or right after a release), fly towards `egress_point`
##   (straight on when it is Vector2.INF) until `extend_m` away from the target, then turn in for
##   the next pass. While its glide bombs fall (Bomber T3) it holds wings level instead, since the
##   bombs follow its turn input.
## - `mark`: taps the special input (Mark ability) on the attack run, at most every `MARK_TICKS`.
## - Transit: with `transit_band` set (>= 0), flies in that band except on the attack run within
##   `run_in_m` of the target (e.g. a bomber crosses flak cover high and descends only to bomb).
## - Without targets: circles over `loiter_point`.
## - Flares: with flare charges left, taps the special input when a missile is inbound (a new
##   incoming missile since the last tap).
## - Air threat: while `threat_check.call()` is true and a `defender` is set (e.g. an AiInputSource
##   with a fighter profile), the defender flies instead (a player turns to fight attacking fighters).
##   Without `defender_patrols` a defender that has not found anyone to fight leaves the aircraft to the attack run.
##   The defender thinks in bands, but a pilot's guns fire along the flight path (M8-12), so the nose
##   is also held on the attacker in height while it is ahead and within `gun_range_m`.
class_name StrikeInputSource
extends InputSource

enum Attack { GUNS = 0, BOMBS = 1 }

## Heading error (deg) that maps to full stick.
const FULL_STICK_ERROR_DEG: float = 25.0
## The defender's target counts as ahead within this angle of the nose (deg).
const AIM_AHEAD_DEG: float = 45.0
const RETARGET_TICKS: int = 30
const MARK_TICKS: int = 120
## Height above the attack band from which the pilot points the nose down at a ground target (M8-36).
const LIFTED_M: float = 5.0

var aircraft: Aircraft
var attack: Attack = Attack.GUNS
var target_provider: Callable
var attack_band: AltitudeBand.Band = AltitudeBand.Band.LOW
var loiter_point: Vector2 = Vector2.ZERO
var min_fire_cone_deg: float = 2.5
var gun_range_m: float = 550.0
var projectile_speed: float = 600.0
var release_radius_m: float = 12.0
var break_off_m: float = 150.0
## Band flown outside the attack run (-1 = always `attack_band`).
var transit_band: int = -1
## Distance to the target at which the attack run (descent to `attack_band`) starts.
var run_in_m: float = 1000.0
var extend_m: float = 650.0
## Where to turn after a pass (e.g. the own rear, away from the target's air defence).
var egress_point: Vector2 = Vector2.INF
var mark: bool = false
var defender: InputSource
var threat_check: Callable
## True: the defender also flies while it only searches (keeps a pilot near the units it escorts).
var defender_patrols: bool = true
## Ticks flown by the defender (probe report).
var defend_ticks: int = 0
## Current target (null when none); read by probes and tests.
var target: CombatTarget
var passes: int = 0
var releases: int = 0
var fire_ticks: int = 0
var flares_used: int = 0

var _extending: bool = false
var _secondary_down: bool = false
var _special_down: bool = false
var _last_mark_tick: int = -MARK_TICKS
var _incoming_seen: int = 0


func _init(p_aircraft: Aircraft, p_attack: Attack, p_provider: Callable) -> void:
	aircraft = p_aircraft
	attack = p_attack
	target_provider = p_provider
	attack_band = AltitudeBand.Band.LOW if p_attack == Attack.GUNS else AltitudeBand.Band.MID


func poll(tick: int) -> ControlIntent:
	var flare: bool = _flare_needed()
	if defender != null and threat_check.is_valid() and threat_check.call():
		var defend: ControlIntent = defender.poll(tick)
		var ai: AiInputSource = defender as AiInputSource
		if defender_patrols or ai == null or ai.state != AiInputSource.State.PATROL:
			defend_ticks += 1
			_extending = false
			defend.special = defend.special or flare
			_aim_in_height(defend)
			return _finish(defend)
	var intent: ControlIntent = ControlIntent.neutral()
	intent.special = flare
	var flight: FlightModel = aircraft.flight
	_update_target(tick)
	var at: Vector2 = Vector2(flight.position.x, flight.position.z)
	var band: int = int(attack_band)
	if transit_band >= 0 and (target == null or _extending or target.ground_pos.distance_to(at) > run_in_m):
		band = transit_band
	if not flight.is_transitioning() and int(flight.effective_band()) != band:
		intent.altitude_request = signi(band - int(flight.effective_band()))
	if target == null:
		_extending = false
		_steer_to(intent, loiter_point - at, flight)
		return _finish(intent)
	var rel: Vector2 = target.ground_pos - at
	var dist: float = rel.length()
	if _extending:
		if dist >= extend_m:
			_extending = false
			passes += 1
		elif guided_bombs_falling():
			pass  # Wings level: the turn input would steer the glide bombs off the target (M7-05).
		elif egress_point != Vector2.INF:
			_steer_to(intent, egress_point - at, flight)
		return _finish(intent)
	var aim: Vector2 = rel
	var steer: Vector2 = rel
	if attack == Attack.GUNS and projectile_speed > 0.0:
		aim = rel + target.velocity * (dist / projectile_speed)
		steer = aim
	elif attack == Attack.BOMBS and aircraft.bomb_bay != null:
		var weapon: WeaponDef = aircraft.bomb_bay.weapon
		var fall: float = BombPool.fall_time(flight.position.y, weapon.fall_gravity)
		aim = rel + target.velocity * fall
		steer = wind_corrected_heading(aim, WeatherState.wind_now(), weapon.wind_drift, fall, flight.speed)
	var err: float = _steer_to(intent, steer, flight)
	var mark_def: MarkDef = aircraft.definition.mark
	if mark and mark_def != null and dist <= mark_def.range_m and tick - _last_mark_tick >= MARK_TICKS:
		if absf(err) <= mark_def.cone_deg * 0.5 and not _special_down:
			intent.special = true
			_last_mark_tick = tick
	if attack == Attack.GUNS:
		var cone: float = maxf(rad_to_deg(atan2(target.radius + 2.0, maxf(aim.length(), 1.0))), min_fire_cone_deg)
		intent.fire_primary = absf(err) <= cone and dist <= gun_range_m
		fire_ticks += int(intent.fire_primary)
		if dist <= gun_range_m and _is_lifted():
			_point_at_height(intent, target.ground_height, aim.length())
		if dist <= break_off_m:
			_extending = true
	else:
		var impact: Vector2 = aircraft.bomb_impact_preview()
		if impact != Vector2.INF and impact.distance_to(at + aim) <= release_radius_m:
			intent.fire_secondary = not _secondary_down
			if intent.fire_secondary:
				releases += 1
				_extending = true
		elif dist <= _bomb_break_off(impact.distance_to(at)):
			_extending = true
	return _finish(intent)


## True when a hill or a building holds the aircraft above the height of the attack run: level rounds pass over the
## target there. On flat ground the aim assist lowers the barrel far enough.
func _is_lifted() -> bool:
	var flight: FlightModel = aircraft.flight
	return aircraft.relief() != null or flight.position.y > flight.bands.height_of(attack_band) + LIFTED_M


## Low over a hill (M8-34) and from a slow bomber (M8-39) a bomb falls short of `break_off_m`: then the run goes on to
## half the bomb's throw.
func _bomb_break_off(throw_m: float) -> float:
	return minf(break_off_m, throw_m * 0.5)


## True while glide bombs (`WeaponDef.guided`) released by this aircraft are still falling: they
## follow the carrier's turn input, so the pilot holds its course until they land.
func guided_bombs_falling() -> bool:
	var bay: BombBay = aircraft.bomb_bay
	return (
		bay != null
		and bay.weapon.guided
		and aircraft.bomb_pool != null
		and aircraft.bomb_pool.guided_in_flight(aircraft) > 0
	)


## Direction to point the nose for a bomb run in wind (M7-03): the ground track must pass upwind of
## the drop point by the bomb's own drift (`wind * wind_drift * fall_s`), and the aircraft crabs into
## the wind so that its ground velocity (nose * speed + wind) runs along that track. Returns `aim`
## unchanged in calm air or when the wind is too strong to hold the track.
static func wind_corrected_heading(
	aim: Vector2, wind: Vector2, wind_drift: float, fall_s: float, speed: float
) -> Vector2:
	if wind == Vector2.ZERO or speed <= 0.0:
		return aim
	var track: Vector2 = aim - wind * wind_drift * fall_s
	if track.length_squared() < 1.0:
		return aim
	var d: Vector2 = track.normalized()
	var along: float = d.dot(wind)
	var root: float = along * along - wind.length_squared() + speed * speed
	if root < 0.0:
		return track
	var ground_speed: float = along + sqrt(root)
	return d * ground_speed - wind


## True when a round of `gun` takes clearly more than the minimum damage off a unit: a pilot with guns shoots at the
## vehicles that can be stopped and leaves siege tanks to the bombers.
static func guns_hurt(gun: WeaponDef, power_scale: float, unit: GroundUnitDef) -> bool:
	if gun == null:
		return false
	return (gun.damage * power_scale - unit.bullet_armor()) * unit.bullet_factor >= 2.0 * Health.MIN_DAMAGE


func reset() -> void:
	_secondary_down = false
	_special_down = false


## Climbs or dives so that the flight path meets the aircraft that the defender attacks.
func _aim_in_height(intent: ControlIntent) -> void:
	var ai: AiInputSource = defender as AiInputSource
	if attack != Attack.GUNS or ai == null or ai.target == null or ai.target.is_ground:
		return
	if ai.state != AiInputSource.State.ATTACK or not ai.target.is_alive():
		return
	var flight: FlightModel = aircraft.flight
	var rel: Vector2 = ai.target.ground_pos - Vector2(flight.position.x, flight.position.z)
	var dist: float = rel.length()
	if dist < 1.0 or dist > gun_range_m:
		return
	if absf(wrapf(FlightModel.heading_of(rel) - flight.heading, -180.0, 180.0)) > AIM_AHEAD_DEG:
		return
	var arrival: float = dist / maxf(projectile_speed, 1.0)
	_point_at_height(intent, ai.target.height + ai.target.vertical_speed * arrival, dist)


## Climbs or dives so that the flight path, and the rounds with it, reaches `height` after `dist` metres. Ground
## targets need it only among hills, where the lowest flight height can be far above a valley (M8-34).
func _point_at_height(intent: ControlIntent, height: float, dist: float) -> void:
	var flight: FlightModel = aircraft.flight
	var climb: float = (height - flight.position.y) / maxf(dist, 1.0) * flight.speed
	intent.pitch = clampf(climb / flight.def.climb_rate, -1.0, 1.0)


## True on the tick a flare should be tapped: charges left, a missile inbound that was not answered.
func _flare_needed() -> bool:
	var incoming: int = aircraft.combat_target.incoming_missiles
	if incoming <= _incoming_seen or aircraft.flare_charges <= 0 or _special_down:
		_incoming_seen = mini(_incoming_seen, incoming)
		return false
	_incoming_seen = incoming
	flares_used += 1
	return true


func _update_target(tick: int) -> void:
	var dead: bool = target == null or not target.is_alive()
	if not dead and tick % RETARGET_TICKS != 0:
		return
	var provided: Array = target_provider.call()
	var candidates: Array[CombatTarget] = []
	candidates.assign(provided)
	if not dead and candidates.has(target):
		return
	var previous: CombatTarget = target
	target = null
	for candidate: CombatTarget in candidates:
		if candidate != null and candidate.is_alive():
			target = candidate
			break
	if target != previous:
		_extending = false


## Steers towards `rel` (ground offset); returns the heading error in degrees.
func _steer_to(intent: ControlIntent, rel: Vector2, flight: FlightModel) -> float:
	if rel.length_squared() < 1.0:
		return 0.0
	var err: float = wrapf(FlightModel.heading_of(rel) - flight.heading, -180.0, 180.0)
	intent.steer.x = clampf(err / FULL_STICK_ERROR_DEG, -1.0, 1.0)
	return err


func _finish(intent: ControlIntent) -> ControlIntent:
	_secondary_down = intent.fire_secondary
	_special_down = intent.special
	return intent.sanitize()
