# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## AI pilot: an InputSource that flies an Aircraft through the same FlightModel and weapons as the
## player (docs/03-architecture.md §4.1, docs/04-aircraft-units.md §2).
##
## Behaviour states: PATROL, INTERCEPT, ATTACK, EVADE, RTB. A utility scorer re-evaluates them
## every DECISION_INTERVAL (0.25 s); a state switch takes effect after the profile's reaction
## time. Each tick the current state is turned into a ControlIntent by steering helpers:
## - PATROL: circle the patrol centre at the preferred band.
## - INTERCEPT: pursue the target's lead point at full throttle, match its band.
## - ATTACK: point the nose at the gun intercept solution (+ per-decision aim error), fire the gun
##   when the solution is inside the fire cone and in range, fire a missile when locked.
## - EVADE: hard break turn at full throttle and a band change; optional flares (seeded roll per
##   missile warning).
## - RTB: fly back to the home point at the preferred band; no attacks.
## Wingman mode (M4-06, `follow()`): PATROL is replaced by FORMATION (hold a slot beside the leader,
## matching its band and speed) and targets are chosen by the leader's `Command`:
## - COVER: hostile aircraft within `cover_radius_m` of the leader (else FORMATION),
## - ATTACK_TARGET: the ordered target (air → INTERCEPT/ATTACK, ground → GROUND_ATTACK); the command
##   falls back to COVER when the target dies,
## - ENGAGE_GROUND: GROUND_ATTACK on the nearest hostile ground unit within `ground_search_radius_m`
##   of the leader: strafing run at LOW, guns fire inside the fire cone and range.
## The player gets a warning (M8-43): this pilot fires at the player only after `radar_warning_s` on the player's radar
## and from inside `CombatTarget.FAIR_RADAR_SHARE` of its range.
## Randomness comes only from the injected seeded generator, so a mission replays identically.
class_name AiInputSource
extends InputSource

signal state_changed(old_state: State, new_state: State)
## Wingman command changed (orders, or ATTACK_TARGET falling back to COVER).
signal command_changed(command: Command)

enum State { PATROL = 0, INTERCEPT = 1, ATTACK = 2, EVADE = 3, RTB = 4, FORMATION = 5, GROUND_ATTACK = 6 }
enum Command { COVER = 0, ATTACK_TARGET = 1, ENGAGE_GROUND = 2 }

const DECISION_INTERVAL: float = 0.25
## Heading error (deg) that maps to full stick.
const FULL_STICK_ERROR_DEG: float = 25.0
## Score bonus of the current state (hysteresis against flip-flopping).
const HYSTERESIS: float = 0.05
## ATTACK is preferred within this multiple of the gun range.
const ATTACK_RANGE_FACTOR: float = 1.6
## Keeps the current target while it stays within this multiple of the detection range.
const TARGET_MEMORY_FACTOR: float = 1.25
## Desired gun distance band while attacking (throttle control).
const ATTACK_TOO_CLOSE_M: float = 120.0
const ATTACK_TOO_FAR_M: float = 300.0
const RTB_ARRIVAL_M: float = 250.0
## Formation: the steering aim point lies this many seconds of leader travel ahead of the slot.
const FORMATION_LOOKAHEAD_S: float = 1.2
## Formation: throttle saturates at this speed error (m/s).
const FORMATION_THROTTLE_RANGE: float = 8.0
## Formation: the along-track speed correction is clamped to ± this (m/s).
const FORMATION_MAX_CORRECTION: float = 40.0
## Ground attack: pull out (climb back) when closer than this to the target.
const STRAFE_BREAK_M: float = 90.0

var profile: AiProfileDef
var aircraft: Aircraft
var home: Vector2
var patrol_center: Vector2
## Height of the patrol, m. Up to the highest band the band alone decides (`HighFlight`).
var home_height: float = 0.0
var state: State = State.PATROL
var target: CombatTarget
## Wingman mode: the aircraft to follow (null = independent pilot).
var leader: Aircraft
## Formation slot relative to the leader: x = metres to the right, y = metres behind.
var formation_offset: Vector2 = Vector2.ZERO
var command: Command = Command.COVER
## Returns the units (`Array[CombatTarget]`) this pilot was sent against (`SpawnGroupDef.hunts_group`); they come before
## every nearer enemy. Not set = no preference.
var prey_provider: Callable
## Target of the ATTACK_TARGET command (air or ground).
var ordered_target: CombatTarget

var _rng: RandomNumberGenerator
var _pending_state: State = State.PATROL
var _pending_timer: float = 0.0
var _decision_timer: float = 0.0
var _aim_error_deg: float = 0.0
var _evade_timer: float = 0.0
var _evade_turn: float = 1.0
var _evade_band_dir: int = 1
var _last_incoming: int = 0
var _flare_timer: float = -1.0
var _secondary_was_pressed: bool = false
var _patrol_angle: float = 0.0
## Seconds spent on the radar of `target` without a break; counted only for the player.
var _on_radar_s: float = 0.0
var _on_radar_of: CombatTarget


func _init(p_aircraft: Aircraft, p_profile: AiProfileDef, rng: RandomNumberGenerator) -> void:
	assert(p_aircraft != null and p_profile != null and rng != null, "AiInputSource needs aircraft, profile, rng")
	aircraft = p_aircraft
	profile = p_profile
	_rng = rng
	var pos: Vector3 = aircraft.flight.position
	home = Vector2(pos.x, pos.z)
	home_height = pos.y
	patrol_center = home
	# Spread decisions of many AIs over different ticks.
	_decision_timer = _rng.randf_range(0.0, DECISION_INTERVAL)


## Area the pilot patrols until it detects a target (mission spawn groups set this).
func set_patrol_area(center: Vector2) -> void:
	patrol_center = center
	var rel: Vector2 = aircraft.combat_target.ground_pos - center
	_patrol_angle = rel.angle() if rel != Vector2.ZERO else 0.0


## Wingman mode: hold `offset` (x right, y behind, metres) next to `p_leader` and obey `order()`.
func follow(p_leader: Aircraft, offset: Vector2) -> void:
	leader = p_leader
	formation_offset = offset
	command = Command.COVER
	ordered_target = null
	_decision_timer = 0.0


## Wingman command; `p_target` is used by ATTACK_TARGET only.
func order(p_command: Command, p_target: CombatTarget = null) -> void:
	if p_command == Command.ATTACK_TARGET and (p_target == null or not p_target.is_alive()):
		p_command = Command.COVER
	ordered_target = p_target if p_command == Command.ATTACK_TARGET else null
	command = p_command
	command_changed.emit(command)
	# Decide on the next tick so the order is visible within the reaction time.
	_decision_timer = 0.0


## World XZ position of the formation slot now (wingman mode), or the own position without a leader.
func formation_slot() -> Vector2:
	if leader == null:
		return aircraft.combat_target.ground_pos
	var l: FlightModel = leader.flight
	var h: float = deg_to_rad(l.heading)
	var fwd: Vector2 = Vector2(sin(h), -cos(h))
	var right: Vector2 = Vector2(cos(h), sin(h))
	return Vector2(l.position.x, l.position.z) + right * formation_offset.x - fwd * formation_offset.y


func reset() -> void:
	target = null
	_set_state(State.PATROL)
	_pending_state = State.PATROL
	_pending_timer = 0.0
	_evade_timer = 0.0
	_flare_timer = -1.0
	_last_incoming = 0


func poll(_tick: int) -> ControlIntent:
	var intent: ControlIntent = ControlIntent.new()
	if aircraft.health.is_dead():
		return intent
	var dt: float = 1.0 / float(Engine.physics_ticks_per_second)
	_watch_threats(dt)
	_decision_timer -= dt
	if _decision_timer <= 0.0:
		_decision_timer += DECISION_INTERVAL
		_decide()
	_count_radar_time(dt)
	if _pending_state != state:
		_pending_timer -= dt
		if _pending_timer <= 0.0:
			_set_state(_pending_state)
	match state:
		State.PATROL:
			_fly_patrol(intent, dt)
		State.INTERCEPT:
			_fly_intercept(intent)
		State.ATTACK:
			_fly_attack(intent)
		State.EVADE:
			_fly_evade(intent, dt)
		State.RTB:
			_fly_rtb(intent, dt)
		State.FORMATION:
			_fly_formation(intent)
		State.GROUND_ATTACK:
			_fly_ground_attack(intent)
	_choose_height()
	_secondary_was_pressed = intent.fire_secondary
	return intent


## Above the bands (M8-101) the pilot stays as high as its enemy or leader, and patrols at `home_height`.
func _choose_height() -> void:
	var high: HighFlight = aircraft.flight.high
	if high == null:
		return
	match state:
		State.INTERCEPT, State.ATTACK, State.EVADE:
			if target != null and profile.aggression > 0.0:
				high.follow(target.aim_height(), target.vertical_speed)
		State.FORMATION:
			if _is_wingman():
				high.follow(leader.flight.position.y, leader.flight.vertical_speed)
		State.GROUND_ATTACK:
			high.follow(0.0, 0.0)
		_:
			high.follow(home_height, 0.0)


## False when the guns cannot reach the height of the target: only possible above the bands.
func _is_near_height(weapon: WeaponDef, dist: float) -> bool:
	if aircraft.flight.high == null or aircraft.flight.high.rise <= 0.0:
		return true
	var reach: float = tan(deg_to_rad(maxf(weapon.max_elevation_deg, 1.0))) * dist + target.radius
	return absf(target.aim_height() - aircraft.flight.position.y) <= reach


func _count_radar_time(dt: float) -> void:
	if target != _on_radar_of:
		_on_radar_of = target
		_on_radar_s = 0.0
	if target == null or not target.is_player:
		return
	var dist: float = target.ground_pos.distance_to(aircraft.combat_target.ground_pos)
	_on_radar_s = _on_radar_s + dt if dist <= target.radar_range * WeatherState.radar_factor() else 0.0


## True when the target is not the player, or the player had the time to see this aircraft on the radar.
func _may_fire(dist: float) -> bool:
	return not target.is_player or (_on_radar_s >= profile.radar_warning_s and target.is_fair_from(dist))


## Utility of each state for the current situation (exposed for tests and the debug overlay).
func score(candidate: State) -> float:
	var me: CombatTarget = aircraft.combat_target
	var value: float = 0.0
	match candidate:
		State.EVADE:
			value = 1.0 if me.incoming_missiles > 0 or _evade_timer > 0.0 else 0.0
		State.RTB:
			value = 0.95 if aircraft.health.ratio() < profile.break_off_hp_ratio else 0.0
		State.ATTACK:
			value = _attack_score()
		State.INTERCEPT:
			value = 0.35 + 0.3 * profile.aggression if target != null and not target.is_ground else 0.0
		State.PATROL:
			value = 0.2 if not _is_wingman() else 0.0
		State.FORMATION:
			value = 0.3 if _is_wingman() else 0.0
		State.GROUND_ATTACK:
			value = 0.8 if _is_wingman() and target != null and target.is_ground else 0.0
	if _is_wingman() and command == Command.ATTACK_TARGET and target != null and target == ordered_target:
		# An order outranks the pilot's own judgement, but not evasion or a damaged retreat.
		if candidate == State.ATTACK or candidate == State.INTERCEPT:
			value += 0.25 if value > 0.0 else 0.0
	return value


func _attack_score() -> float:
	if target == null or target.is_ground or aircraft.primary_gun == null:
		return 0.0
	# Bombers under escort carry front guns too, but hold their course.
	if profile.aggression <= 0.0:
		return 0.0
	var dist: float = target.ground_pos.distance_to(aircraft.combat_target.ground_pos)
	if dist > aircraft.primary_gun.weapon.range_m * ATTACK_RANGE_FACTOR:
		return 0.0
	return 0.5 + 0.4 * profile.aggression


func _decide() -> void:
	if _is_wingman() and command == Command.ATTACK_TARGET and (ordered_target == null or not ordered_target.is_alive()):
		order(Command.COVER)
	target = _select_wingman_target() if _is_wingman() else _select_target()
	var best: State = state
	var best_score: float = -INF
	for candidate: State in State.values():
		var value: float = score(candidate) + (HYSTERESIS if candidate == state else 0.0)
		if value > best_score:
			best_score = value
			best = candidate
	if best != _pending_state:
		_pending_state = best
		_pending_timer = profile.reaction_time
	_aim_error_deg = _rng.randf_range(-profile.aim_error_deg, profile.aim_error_deg)
	if aircraft.projectile_pool != null:
		# An alerted watcher drone of this team (M4-11) sharpens the aim.
		_aim_error_deg /= DroneEffects.accuracy_factor(
			aircraft.combat_target.ground_pos, aircraft.definition.team, aircraft.projectile_pool.targets()
		)


func _select_target() -> CombatTarget:
	var pool: ProjectilePool = aircraft.projectile_pool
	if pool == null:
		return null
	var me: CombatTarget = aircraft.combat_target
	var origin: Vector2 = me.ground_pos
	var detection: float = aircraft.definition.radar_range * profile.detection_factor * WeatherState.radar_factor()
	if aircraft.flight.high != null:
		# High up everybody flies faster and the same circles are wider.
		detection *= aircraft.flight.high.pace * aircraft.flight.high.pace
	var hunted: CombatTarget = _nearest_prey(origin, detection)
	if hunted != null:
		return hunted
	if (
		target != null
		and _is_candidate(target)
		and target.ground_pos.distance_to(origin) <= _reach(target, detection) * TARGET_MEMORY_FACTOR
	):
		return target
	var best: CombatTarget = null
	var best_dist: float = INF
	for t: CombatTarget in pool.targets():
		if t == me or not _is_candidate(t):
			continue
		var dist: float = t.ground_pos.distance_to(origin)
		if dist <= _reach(t, detection) and dist <= best_dist:
			best_dist = dist
			best = t
	return best


## The current prey while it stays within reach times `TARGET_MEMORY_FACTOR`, else the nearest one inside the plain
## detection range: a preference decides between visible targets, it does not make the radar better.
func _nearest_prey(origin: Vector2, detection: float) -> CombatTarget:
	if not prey_provider.is_valid():
		return null
	var prey: Array[CombatTarget] = prey_provider.call()
	var best: CombatTarget = null
	var best_dist: float = INF
	for t: CombatTarget in prey:
		if not _is_candidate(t):
			continue
		var dist: float = t.ground_pos.distance_to(origin)
		var reach: float = _reach(t, detection)
		if t == target and dist <= reach * TARGET_MEMORY_FACTOR:
			return t
		if dist <= reach and dist < best_dist:
			best_dist = dist
			best = t
	return best


func _is_wingman() -> bool:
	return leader != null and is_instance_valid(leader) and not leader.health.is_dead()


## Wingman target by command (see the class description).
func _select_wingman_target() -> CombatTarget:
	var pool: ProjectilePool = aircraft.projectile_pool
	if pool == null:
		return null
	match command:
		Command.ATTACK_TARGET:
			return ordered_target
		Command.ENGAGE_GROUND:
			return _nearest_to_leader(pool, true, profile.ground_search_radius_m)
	return _nearest_to_leader(pool, false, profile.cover_radius_m)


func _nearest_to_leader(pool: ProjectilePool, ground: bool, radius: float) -> CombatTarget:
	var centre: Vector2 = leader.combat_target.ground_pos
	var best: CombatTarget = null
	var best_dist: float = radius
	for t: CombatTarget in pool.targets():
		if t.is_ground != ground or not t.is_alive() or not Team.is_hostile(aircraft.definition.team, t.team()):
			continue
		var dist: float = t.ground_pos.distance_to(centre)
		if dist <= best_dist:
			best_dist = dist
			best = t
	return best


## Detection range against `t`: radar stations of our team reveal targets beyond it (M4-05).
func _reach(t: CombatTarget, detection: float) -> float:
	return detection * profile.radar_reveal_factor if t.is_revealed_to(aircraft.definition.team) else detection


func _is_candidate(t: CombatTarget) -> bool:
	return not t.is_ground and t.is_alive() and Team.is_hostile(aircraft.definition.team, t.team())


func _watch_threats(dt: float) -> void:
	var incoming: int = aircraft.combat_target.incoming_missiles
	if incoming > _last_incoming:
		# New missile warning: break turn away and maybe flares, both after the reaction time.
		_evade_timer = profile.evade_duration + profile.reaction_time
		_evade_turn = 1.0 if _rng.randf() < 0.5 else -1.0
		_evade_band_dir = 1 if aircraft.flight.effective_band() == AltitudeBand.Band.LOW else -1
		if aircraft.flare_charges > 0 and _rng.randf() < profile.flare_chance:
			_flare_timer = profile.reaction_time
		# Re-decide now so the EVADE switch is scheduled without waiting for the next decision.
		_decision_timer = 0.0
	_last_incoming = incoming
	if _evade_timer > 0.0:
		_evade_timer = maxf(_evade_timer - dt, 0.0)


func _set_state(new_state: State) -> void:
	_pending_state = new_state
	if new_state == state:
		return
	var old: State = state
	state = new_state
	state_changed.emit(old, new_state)


func _fly_patrol(intent: ControlIntent, dt: float) -> void:
	var speed: float = maxf(aircraft.flight.true_speed, 1.0)
	_patrol_angle = wrapf(_patrol_angle + speed / profile.patrol_radius * dt, 0.0, TAU)
	var waypoint: Vector2 = patrol_center + Vector2(cos(_patrol_angle), sin(_patrol_angle)) * profile.patrol_radius
	_steer_towards(intent, waypoint)
	_request_band(intent, profile.preferred_band)


func _fly_intercept(intent: ControlIntent) -> void:
	if target == null:
		return
	var me: Vector2 = aircraft.combat_target.ground_pos
	var speed: float = maxf(aircraft.flight.true_speed, 1.0)
	var lead: Vector2 = AimSolver.lead_point(
		me, aircraft.combat_target.velocity, target.ground_pos, target.velocity, speed
	)
	_steer_towards(intent, lead)
	intent.steer.y = 1.0
	_request_band(intent, target.band)


func _fly_attack(intent: ControlIntent) -> void:
	if target == null or aircraft.primary_gun == null:
		return
	var me: CombatTarget = aircraft.combat_target
	var weapon: WeaponDef = aircraft.primary_gun.weapon
	var rel: Vector2 = target.ground_pos - me.ground_pos
	var solution: Vector2 = AimSolver.intercept_direction(rel, target.velocity - me.velocity, weapon.projectile_speed)
	if solution == Vector2.ZERO:
		solution = rel.normalized()
	var aim: Vector2 = solution.rotated(deg_to_rad(_aim_error_deg))
	_steer_to_heading(intent, FlightModel.heading_of(aim))
	var dist: float = rel.length()
	if dist > ATTACK_TOO_FAR_M:
		intent.steer.y = 1.0
	elif dist < ATTACK_TOO_CLOSE_M:
		intent.steer.y = -1.0
	_request_band(intent, target.band)
	var nose: Vector2 = Vector2(aircraft.flight.forward().x, aircraft.flight.forward().z)
	var off_angle: float = AimSolver.angle_between_deg(nose, aim)
	var same_band: bool = weapon.can_hit_band(aircraft.flight.effective_band(), target.band)
	intent.fire_primary = (
		same_band
		and _is_near_height(weapon, dist)
		and _may_fire(dist)
		and dist <= weapon.range_m
		and off_angle <= profile.gun_fire_cone_deg
		and (aircraft.relief() == null or aircraft.muzzle_now().sees(target))
	)
	var launcher: MissileLauncher = aircraft.missile_launcher
	if (
		profile.uses_missiles
		and _may_fire(dist)
		and launcher != null
		and launcher.tracker.is_locked
		and launcher.tracker.candidate == target
	):
		# Press (edge) every other tick while locked; the launcher's cadence limits launches.
		intent.fire_secondary = not _secondary_was_pressed


func _fly_evade(intent: ControlIntent, dt: float) -> void:
	intent.steer = Vector2(_evade_turn, 1.0)
	var band: AltitudeBand.Band = AltitudeBand.step(aircraft.flight.effective_band(), _evade_band_dir)
	_request_band(intent, band)
	if _flare_timer >= 0.0:
		_flare_timer -= dt
		if _flare_timer < 0.0:
			intent.special = true


func _fly_rtb(intent: ControlIntent, dt: float) -> void:
	var me: Vector2 = aircraft.combat_target.ground_pos
	if me.distance_to(home) <= RTB_ARRIVAL_M:
		patrol_center = home
		_fly_patrol(intent, dt)
		return
	_steer_towards(intent, home)
	_request_band(intent, profile.preferred_band)


## Holds the formation slot: steer at a point ahead of the slot along the leader's track, correct the
## along-track error with throttle around the leader's speed, match the leader's band.
func _fly_formation(intent: ControlIntent) -> void:
	if not _is_wingman():
		return
	var l: FlightModel = leader.flight
	var h: float = deg_to_rad(l.heading)
	var fwd: Vector2 = Vector2(sin(h), -cos(h))
	var slot: Vector2 = formation_slot()
	var me: Vector2 = aircraft.combat_target.ground_pos
	var aim: Vector2 = slot + fwd * maxf(l.true_speed * FORMATION_LOOKAHEAD_S, 30.0)
	_steer_towards(intent, aim)
	var along: float = (slot - me).dot(fwd)
	var correction: float = clampf(
		along * profile.formation_speed_gain, -FORMATION_MAX_CORRECTION, FORMATION_MAX_CORRECTION
	)
	var desired_speed: float = l.true_speed + correction
	intent.steer.y = clampf((desired_speed - aircraft.flight.true_speed) / FORMATION_THROTTLE_RANGE, -1.0, 1.0)
	_request_band(intent, l.effective_band())


## Strafing run on a ground target: approach at LOW, guns when the target is inside the fire cone
## and range, pull through and come around when too close.
func _fly_ground_attack(intent: ControlIntent) -> void:
	if target == null or aircraft.primary_gun == null:
		return
	var me: CombatTarget = aircraft.combat_target
	var weapon: WeaponDef = aircraft.primary_gun.weapon
	var rel: Vector2 = target.ground_pos - me.ground_pos
	var dist: float = rel.length()
	_request_band(intent, AltitudeBand.Band.LOW)
	if dist < STRAFE_BREAK_M:
		# Overshoot: keep going straight and come around for the next pass.
		intent.steer.y = 1.0
		return
	var aim: Vector2 = rel.normalized().rotated(deg_to_rad(_aim_error_deg))
	_steer_to_heading(intent, FlightModel.heading_of(aim))
	var nose: Vector2 = Vector2(aircraft.flight.forward().x, aircraft.flight.forward().z)
	var off_angle: float = AimSolver.angle_between_deg(nose, aim)
	var band_ok: bool = weapon.hits_ground and weapon.can_hit_band(aircraft.flight.effective_band(), target.band)
	intent.fire_primary = band_ok and dist <= weapon.range_m and off_angle <= profile.gun_fire_cone_deg


func _steer_towards(intent: ControlIntent, point: Vector2) -> void:
	var rel: Vector2 = point - aircraft.combat_target.ground_pos
	if rel.length_squared() < 1.0:
		return
	_steer_to_heading(intent, FlightModel.heading_of(rel))


func _steer_to_heading(intent: ControlIntent, desired_heading: float) -> void:
	var err: float = wrapf(desired_heading - aircraft.flight.heading, -180.0, 180.0)
	intent.steer.x = clampf(err / FULL_STICK_ERROR_DEG, -1.0, 1.0) * profile.turn_effort


## Edge-friendly band request: asks for one step toward `band` only when no transition runs. Far above the bands
## changing between them makes no sense.
func _request_band(intent: ControlIntent, band: AltitudeBand.Band) -> void:
	var flight: FlightModel = aircraft.flight
	var top: float = flight.bands.height_of(AltitudeBand.Band.HIGH)
	if flight.is_transitioning() or flight.airframe != null and flight.position.y > top * 2.0:
		return
	var current: int = flight.effective_band()
	if band != current:
		intent.altitude_request = signi(int(band) - current)
