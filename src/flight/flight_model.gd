# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Kinematic arcade flight model (docs/03-architecture.md §4.2). Pure logic, no scene tree.
##
## Advanced once per physics tick with `step(intent, delta)`; the owning node (Aircraft scene)
## copies `position`/`heading`/`bank` to its transform, and physics interpolation smooths it.
## Conventions: heading in degrees [0, 360), 0 = towards -Z ("north"), positive = clockwise seen
## from above (a right turn increases heading). Speed in m/s, rates in deg/s.
##
## Invariants (checked by `check_invariants()`, asserted in debug builds after every step):
##   def.min_speed <= speed <= def.max_speed
##   |turn_rate| <= def.turn_rate_limit(speed) (+ epsilon)
##   position stays inside the mission bounds (hard clamp)
##   a band change starts only when no transition is running (band_transition == 0)
##   the height stays between the heights of def.min_band and def.max_band, except during a manoeuvre
## Altitude is continuous. Two ways to change it:
##   intent.pitch (pilots): stick back climbs, stick forward dives, centred holds the height. `band`
##     is then derived from the height (AltitudeBandsDef.band_at).
##   intent.altitude_request (AI): eased transition from the current height to the next band's height.
## Manoeuvres lock the controls until they end; the climb rate at their start fades out meanwhile, so they
## begin without a jolt and end in level flight on the old heading:
##   loop: a full vertical circle; airspeed falls by def.loop_speed_kept over the whole circle.
##   barrel roll: one turn of a corkscrew around the flight direction that ends def.roll_shift to the side.
## Wind (M7-02): `wind` (m/s on the ground plane, set by the owner each tick from WeatherState)
## moves the aircraft over the ground on top of its airspeed: ground velocity = forward·speed + wind.
## Heading, airspeed and turn limits are unaffected, so the pilot crabs to hold a track.
## Hills (M8-27): with a `terrain` the lowest height follows the relief. The aircraft is lifted early enough to
## clear a ridge and stays at that height until the pilot descends. Without one the floor is flat.
## Collisions (M8-36): `guard` = true is this automatic pull-up, used by AI and by pilots who switch it on. Without it
## only the ground itself stops the aircraft: `impact` tells how hard it touched in the last step (CrashDetector).
class_name FlightModel
extends RefCounted

## Emitted when the aircraft enters (`true`) or leaves (`false`) the soft out-of-bounds zone.
signal out_of_bounds_warning(active: bool)
## Emitted when an accepted altitude request starts a transition.
signal band_change_started(from_band: AltitudeBand.Band, to_band: AltitudeBand.Band)
## Emitted at the end of a transition (docs/backlog M1-04), after `band` was updated.
signal band_changed(old_band: AltitudeBand.Band, new_band: AltitudeBand.Band)
## Emitted when a request is ignored: already transitioning, or already at the band limit.
signal band_request_rejected(direction: int)
signal loop_started
signal roll_started

## Gain of the automatic turn toward the area centre inside the soft zone (1/s, of heading error).
const PUSH_BACK_GAIN: float = 4.0
const INVARIANT_EPSILON: float = 1e-3
## Tolerance for accumulated transition progress (sums of fixed deltas are not exact in floats).
const PROGRESS_EPSILON: float = 1e-6
## Vertical and turn rates below this are rest (m/s, deg/s); ends the exponential tails.
const RATE_EPSILON: float = 0.05
## Sanity limit for restored states; the fastest band transition stays far below.
const MAX_VERTICAL_SPEED: float = 2000.0
## Height of the aircraft's centre when its belly touches the ground.
const BELLY: float = 1.5
## Climb rate away from the ground after touching it, m/s.
const BOUNCE: float = 7.0
## Share of the climb rate used to come down again behind a hill.
const RETURN_SHARE: float = 0.35

var def: AircraftDef
var bands: AltitudeBandsDef
## Optional; null means unbounded (tests, menus).
var bounds: MissionBoundsDef
## Optional; null means flat ground (missions, duels, tests).
var terrain: TerrainFloorDef
## The ground itself; null means flat ground at height 0.
var ground: TerrainFloorDef
## True: the aircraft keeps clear of the ground by itself. False: the pilot can fly into it.
var guard: bool = true
## True for AI: behind a hill that lifted it the aircraft comes back to the height of its band. Pilots hold any height.
var keeps_band: bool = true
## Speed towards the ground at which the aircraft touched it in the last step, m/s; 0 = no contact.
var impact: float = 0.0

var position: Vector3 = Vector3.ZERO
var heading: float = 0.0
var speed: float = 0.0
## Visual bank angle in degrees, positive = right wing down. Presentation-only, derived from turn rate.
var bank: float = 0.0
## Turn rate applied in the last step (deg/s), positive = right.
var turn_rate: float = 0.0
## Band the aircraft is in; during a transition this is the *source* band until the end.
var band: AltitudeBand.Band = AltitudeBand.Band.MID
## Destination band; equals `band` when not transitioning.
var target_band: AltitudeBand.Band = AltitudeBand.Band.MID
## Progress of an altitude band transition in [0, 1); 0 = not transitioning.
var band_transition: float = 0.0
## Height above the ground at which the running transition began, or on which a manoeuvre is based.
var anchor_height: float = 0.0
## Climb (+) or dive (-) rate in m/s, also during transitions and manoeuvres.
var vertical_speed: float = 0.0
## Part of the climb rate that a manoeuvre took over from the flight before it.
var carried_climb: float = 0.0
## Angle flown in the running loop, degrees [0, 360); 0 = not looping.
var loop_angle: float = 0.0
## Share flown of the running barrel roll, (0, 1) to the right, (-1, 0) to the left; 0 = not rolling.
var roll_progress: float = 0.0
## Speed to the side in a barrel roll, m/s, positive = right.
var side_speed: float = 0.0
## Pitch in degrees, positive = nose up: angle of the flight path, beyond 90 in a loop.
var pitch: float = 0.0
var in_warning_zone: bool = false
var ticks: int = 0
## Throttle input of the last step (-1 = slowing down, 0 = hold/cruise, +1 = full); read by audio.
var throttle: float = 0.0
## Air-mass velocity over the ground (x, z), m/s.
var wind: Vector2 = Vector2.ZERO


func _init(aircraft: AircraftDef, band_heights: AltitudeBandsDef, mission_bounds: MissionBoundsDef = null) -> void:
	def = aircraft
	bands = band_heights
	bounds = mission_bounds
	reset(Vector2.ZERO, 0.0)


## Same map and collision rule as `other` (another aircraft type for the same pilot, prediction).
func take_map(other: FlightModel) -> void:
	bounds = other.bounds
	terrain = other.terrain
	ground = other.ground
	guard = other.guard
	keeps_band = other.keeps_band


## Uses the grids of `map` (null = flat).
func use_map(map: CollisionMapDef) -> void:
	terrain = map.flight_floor if map != null else null
	ground = map.ground if map != null else null


## Places the aircraft at ground-plane point `ground_pos` (x, z) with `start_heading`, cruise
## speed and the definition's start band.
## `start_band` < 0 uses the definition's start band; otherwise it is clamped to [min_band, max_band].
func reset(ground_pos: Vector2, start_heading: float, start_band: int = -1) -> void:
	band = def.start_band
	if start_band >= 0:
		band = clampi(start_band, def.min_band, def.max_band) as AltitudeBand.Band
	target_band = band
	band_transition = 0.0
	pitch = 0.0
	vertical_speed = 0.0
	carried_climb = 0.0
	loop_angle = 0.0
	roll_progress = 0.0
	side_speed = 0.0
	anchor_height = bands.height_of(band)
	speed = def.cruise_speed
	heading = wrapf(start_heading, 0.0, 360.0)
	bank = 0.0
	turn_rate = 0.0
	ticks = 0
	in_warning_zone = false
	impact = 0.0
	var p: Vector2 = bounds.clamp_point(ground_pos) if bounds != null else ground_pos
	position = Vector3(p.x, bands.height_of(band), p.y)
	if terrain != null:
		position.y = maxf(position.y, terrain.height_at(p.x, p.y))
	_clear_terrain()
	impact = 0.0


## Replaces the motion state without emitting signals (network reconciliation, docs/12 §3.1).
## Values outside the aircraft's limits are clamped, so the invariants hold afterwards.
func set_motion(motion: FlightMotion) -> void:
	band = clampi(motion.band, def.min_band, def.max_band) as AltitudeBand.Band
	target_band = clampi(motion.target_band, def.min_band, def.max_band) as AltitudeBand.Band
	band_transition = clampf(motion.band_transition, 0.0, 1.0 - PROGRESS_EPSILON) if is_transitioning() else 0.0
	speed = clampf(motion.speed, def.min_speed, def.max_speed)
	heading = wrapf(motion.heading, 0.0, 360.0)
	var limit: float = def.turn_rate_limit(speed)
	turn_rate = clampf(motion.turn_rate, -limit, limit)
	vertical_speed = clampf(motion.vertical_speed, -MAX_VERTICAL_SPEED, MAX_VERTICAL_SPEED)
	loop_angle = clampf(motion.loop_angle, 0.0, 360.0 - PROGRESS_EPSILON) if def.loop_radius > 0.0 else 0.0
	roll_progress = 0.0
	if def.roll_time > 0.0 and not is_looping():
		roll_progress = clampf(motion.roll_progress, PROGRESS_EPSILON - 1.0, 1.0 - PROGRESS_EPSILON)
	carried_climb = clampf(motion.carried_climb, -def.climb_rate, def.climb_rate) if is_manoeuvring() else 0.0
	side_speed = _roll_velocity(roll_progress).x if is_rolling() else 0.0
	var p: Vector2 = bounds.clamp_point(motion.ground_pos) if bounds != null else motion.ground_pos
	position = Vector3(p.x, position.y, p.y)
	anchor_height = maxf(motion.anchor_height, bands.height_of(def.min_band) if guard else 0.0)
	if terrain == null:
		# Over hills the manoeuvre may have begun above or below the ground that is here now.
		anchor_height = minf(anchor_height, ceiling_height())
	var height: float = clampf(motion.height, floor_height(), ceiling_height())
	if is_looping():
		height = _loop_height()
	elif is_rolling():
		height = anchor_height + _roll_offset(roll_progress).y
	position.y = height
	_update_pitch()


## Advances the model by one fixed tick. `delta` must be the physics step (> 0).
func step(intent: ControlIntent, delta: float) -> void:
	if delta <= 0.0:
		return
	impact = 0.0
	throttle = clampf(intent.steer.y, -1.0, 1.0)
	if not is_manoeuvring():
		_start_manoeuvre(intent)
	if is_looping():
		_step_loop(delta)
	elif is_rolling():
		_step_roll(delta)
	else:
		_step_flight(intent, delta)
	_update_pitch()
	_update_bank(delta)
	ticks += 1
	if OS.is_debug_build():
		var violations: PackedStringArray = check_invariants()
		assert(violations.is_empty(), "FlightModel invariant violated: %s" % [violations])


func _step_flight(intent: ControlIntent, delta: float) -> void:
	var stick: float = clampf(intent.pitch, -1.0, 1.0)
	if stick != 0.0:
		_cancel_transition()
	else:
		_handle_altitude_request(intent.altitude_request)
	_integrate_speed(throttle, delta)
	var limit: float = def.turn_rate_limit(speed)
	var rate: float = clampf(intent.steer.x, -1.0, 1.0) * limit
	rate = _apply_push_back(rate, limit)
	turn_rate = clampf(_approach(turn_rate, rate, def.turn_response_time, delta), -limit, limit)
	heading = wrapf(heading + turn_rate * delta, 0.0, 360.0)
	if is_transitioning():
		_advance_band_transition(delta)
	else:
		_fly_stick(stick, delta)
	_integrate_position(speed, delta)


## Unit vector of the current heading on the ground plane, as a 3D direction (y = 0).
func forward() -> Vector3:
	var h: float = deg_to_rad(heading)
	return Vector3(sin(h), 0.0, -cos(h))


## Unit vector to the right of the heading.
func rightward() -> Vector3:
	var h: float = deg_to_rad(heading)
	return Vector3(cos(h), 0.0, sin(h))


## Movement through the air (m/s) without the climb: along the heading and, in a barrel roll, sideways.
func air_velocity() -> Vector3:
	return forward() * (speed * cos(deg_to_rad(loop_angle))) + rightward() * side_speed


## Ground velocity: movement through the air plus the wind; the climb is in `vertical_speed`.
func velocity() -> Vector3:
	return air_velocity() + Vector3(wind.x, 0.0, wind.y)


## Where the nose points on the ground plane: along the flight path, which is the opposite of the heading
## in the upper half of a loop.
func nose() -> Vector2:
	var air: Vector3 = air_velocity()
	var flat: Vector2 = Vector2(air.x, air.z)
	if flat.length_squared() > 1e-4:
		return flat.normalized()
	return Vector2(forward().x, forward().z)


## Angle of the flight path above the horizon in radians; the nose and the fixed guns point along it.
func path_elevation() -> float:
	return atan2(vertical_speed, air_velocity().length())


## Angle of the nose to the right of the heading, degrees (barrel roll).
func yaw_offset() -> float:
	return rad_to_deg(atan2(side_speed, speed)) if is_rolling() else 0.0


## Roll attitude flown in a barrel roll, degrees, positive = right wing down.
func roll_angle() -> float:
	return signf(roll_progress) * _roll_turn(absf(roll_progress)) * 360.0


## True when the nose is close enough to the horizon for seekers and the gunsight.
func can_aim() -> bool:
	return absf(sin(deg_to_rad(loop_angle))) <= sin(deg_to_rad(def.loop_aim_limit_deg))


## Heading (degrees, same convention as `heading`) of the ground-plane direction `dir` (x, z).
static func heading_of(dir: Vector2) -> float:
	return wrapf(rad_to_deg(atan2(dir.x, -dir.y)), 0.0, 360.0)


## Empty when all invariants hold; otherwise one message per violation.
func check_invariants() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if speed < def.min_speed - INVARIANT_EPSILON or speed > def.max_speed + INVARIANT_EPSILON:
		errors.append("speed %s outside [%s, %s]" % [speed, def.min_speed, def.max_speed])
	if absf(turn_rate) > def.turn_rate_limit(speed) + INVARIANT_EPSILON:
		errors.append("turn rate %s exceeds limit %s" % [turn_rate, def.turn_rate_limit(speed)])
	if band < def.min_band or band > def.max_band or target_band < def.min_band or target_band > def.max_band:
		errors.append("band %s/%s outside aircraft limits" % [band, target_band])
	if band_transition < 0.0 or band_transition >= 1.0:
		errors.append("band_transition %s outside [0, 1)" % band_transition)
	if loop_angle < 0.0 or loop_angle >= 360.0:
		errors.append("loop_angle %s outside [0, 360)" % loop_angle)
	if absf(roll_progress) >= 1.0:
		errors.append("roll_progress %s outside (-1, 1)" % roll_progress)
	var low: float = floor_height() - INVARIANT_EPSILON
	if position.y < low or (not is_manoeuvring() and position.y > ceiling_height() + INVARIANT_EPSILON):
		errors.append("height %s outside [%s, %s]" % [position.y, floor_height(), ceiling_height()])
	if bounds != null and bounds.edge_distance(Vector2(position.x, position.z)) < -INVARIANT_EPSILON:
		errors.append("position %s outside mission bounds" % position)
	return errors


func _integrate_speed(throttle: float, delta: float) -> void:
	var t: float = clampf(throttle, -1.0, 1.0)
	if t > 0.0:
		speed += t * def.acceleration * delta
	elif t < 0.0:
		speed += t * def.deceleration * delta
	else:
		speed = move_toward(speed, def.cruise_speed, def.speed_return_rate * delta)
	speed = clampf(speed, def.min_speed, def.max_speed)


## Inside the soft zone, blends the pilot's turn rate toward a turn that faces the area centre.
func _apply_push_back(pilot_rate: float, limit: float) -> float:
	if bounds == null:
		return pilot_rate
	var p: Vector2 = Vector2(position.x, position.z)
	var factor: float = bounds.push_back_factor(p)
	_set_warning(factor > 0.0)
	if factor <= 0.0:
		return pilot_rate
	var to_center: Vector2 = bounds.center - p
	if to_center.length_squared() < 1e-6:
		return pilot_rate
	var error: float = wrapf(heading_of(to_center) - heading, -180.0, 180.0)
	var center_rate: float = clampf(error * PUSH_BACK_GAIN, -limit, limit)
	return lerpf(pilot_rate, center_rate, factor)


## Moves over the ground with `ground_speed` along the heading, `aside` metres to the right, plus the
## wind; the height is kept.
func _integrate_position(ground_speed: float, delta: float, aside: float = 0.0) -> void:
	var ground: Vector2 = Vector2(forward().x, forward().z) * ground_speed + wind
	ground += Vector2(rightward().x, rightward().z) * aside / delta
	var p: Vector2 = Vector2(position.x, position.z) + ground * delta
	if bounds != null:
		p = bounds.clamp_point(p)
	position = Vector3(p.x, position.y, p.y)
	_clear_terrain()


## Climb or dive with the stick; without stick the height is held. Near the lowest and highest
## allowed height the rate shrinks with the distance left, so the aircraft levels off softly.
func _fly_stick(stick: float, delta: float) -> void:
	if stick == 0.0 and vertical_speed == 0.0 and (terrain == null or not guard):
		return
	var wanted: float = stick * def.climb_rate
	if stick == 0.0 and terrain != null and guard and keeps_band:
		wanted = clampf(bands.height_of(band) - position.y, -def.climb_rate * RETURN_SHARE, 0.0)
	vertical_speed = _approach(vertical_speed, wanted, def.climb_response_time, delta)
	var soft: float = maxf(def.climb_response_time, delta)
	var up_limit: float = (ceiling_height() - position.y) / soft
	var down_limit: float = (_floor_ahead(soft) - position.y) / soft if guard else -INF
	if terrain == null:
		down_limit = minf(down_limit, 0.0)
	vertical_speed = clampf(vertical_speed, down_limit, maxf(maxf(up_limit, 0.0), down_limit))
	if absf(vertical_speed) < RATE_EPSILON:
		vertical_speed = 0.0
	position.y = minf(position.y + vertical_speed * delta, ceiling_height())
	if guard:
		position.y = maxf(position.y, floor_height())
	_follow_height()


## Sets `band` to the band of the current height.
func _follow_height() -> void:
	var now: AltitudeBand.Band = _band_here()
	if now == band:
		return
	var old: AltitudeBand.Band = band
	band = now
	target_band = now
	band_changed.emit(old, now)


func _band_here() -> AltitudeBand.Band:
	return clampi(bands.band_at(position.y, band), def.min_band, def.max_band) as AltitudeBand.Band


## The stick takes over from a running transition at the current height and climb rate.
func _cancel_transition() -> void:
	if not is_transitioning():
		return
	target_band = band
	band_transition = 0.0
	_follow_height()


## Lowest and highest height this aircraft may hold here.
func floor_height() -> float:
	if not guard:
		return surface_at(position.x, position.z)
	var lowest: float = bands.height_of(def.min_band)
	return lowest if terrain == null else maxf(lowest, terrain.height_at(position.x, position.z))


func ceiling_height() -> float:
	var highest: float = bands.height_of(def.max_band)
	if ground != null:
		highest = maxf(highest, surface_at(position.x, position.z))
	return highest if terrain == null else maxf(highest, terrain.height_at(position.x, position.z))


## Height of the aircraft's centre when it touches the ground at this place.
func surface_at(x: float, z: float) -> float:
	return BELLY if ground == null else ground.height_at(x, z) + BELLY


## Floor where the aircraft will be in `seconds`, so it is lifted before it reaches the slope.
func _floor_ahead(seconds: float) -> float:
	if terrain == null:
		return floor_height()
	var ahead: Vector3 = position + velocity() * seconds
	return maxf(floor_height(), terrain.height_at(ahead.x, ahead.z))


## An aircraft that a hill lifted over its highest band comes down with the hill behind it.
func _clear_terrain() -> void:
	if terrain == null and guard:
		return
	var highest: float = position.y if is_manoeuvring() else minf(position.y, ceiling_height())
	var lowest: float = floor_height()
	position.y = maxf(highest, lowest)
	if not guard and highest < lowest:
		_touch_ground()


## The aircraft slides over the ground and jumps off again. How hard it touched is the part of its speed that
## points into the slope; in a loop or roll there is no soft touch.
func _touch_ground() -> void:
	var along: Vector3 = velocity()
	var ahead: Vector3 = position + along.normalized()
	var rise: float = (surface_at(ahead.x, ahead.z) - position.y) * along.length()
	if is_manoeuvring():
		impact = maxf(speed, PROGRESS_EPSILON)
		anchor_height = maxf(anchor_height, position.y)
		return
	var slope: float = rise / maxf(along.length(), 1.0)
	impact = maxf((rise - vertical_speed) / sqrt(1.0 + slope * slope), PROGRESS_EPSILON)
	vertical_speed = clampf(rise + BOUNCE, 0.0, def.climb_rate)


func is_looping() -> bool:
	return loop_angle > 0.0


func is_rolling() -> bool:
	return roll_progress != 0.0


## True during a loop or barrel roll.
func is_manoeuvring() -> bool:
	return is_looping() or is_rolling()


func _start_manoeuvre(intent: ControlIntent) -> void:
	var loop: bool = intent.loop and def.loop_radius > 0.0
	var roll: bool = intent.roll != 0 and def.roll_time > 0.0
	if not loop and not roll:
		return
	_cancel_transition()
	carried_climb = clampf(vertical_speed, -def.climb_rate, def.climb_rate)
	anchor_height = position.y
	if loop:
		loop_angle = PROGRESS_EPSILON
		loop_started.emit()
	else:
		roll_progress = PROGRESS_EPSILON * signf(intent.roll)
		roll_started.emit()


## Turn rate and the climb before the manoeuvre fade out; the base height follows the rest of the climb.
func _step_manoeuvre_base(delta: float) -> void:
	var limit: float = def.turn_rate_limit(speed)
	turn_rate = clampf(_approach(turn_rate, 0.0, def.turn_response_time, delta), -limit, limit)
	carried_climb = _approach(carried_climb, 0.0, def.climb_response_time, delta)
	var lowest: float = floor_height() if guard else 0.0
	var base: float = clampf(anchor_height + carried_climb * delta, lowest, ceiling_height())
	carried_climb = (base - anchor_height) / delta
	anchor_height = base


## Level flight at the base height; the pilot has the controls again.
func _end_manoeuvre() -> void:
	loop_angle = 0.0
	roll_progress = 0.0
	side_speed = 0.0
	vertical_speed = 0.0
	carried_climb = 0.0
	position.y = anchor_height
	_follow_height()


## One tick of the circle: the angle advances by path length / radius.
func _step_loop(delta: float) -> void:
	_step_manoeuvre_base(delta)
	var step_deg: float = rad_to_deg(speed / def.loop_radius * delta)
	speed = maxf(speed * pow(def.loop_speed_kept, step_deg / 360.0), def.min_speed)
	loop_angle += step_deg
	if loop_angle >= 360.0:
		_end_manoeuvre()
		_integrate_position(speed, delta)
		return
	var angle: float = deg_to_rad(loop_angle)
	vertical_speed = speed * sin(angle) + carried_climb
	position.y = _loop_height()
	_integrate_position(speed * cos(angle), delta)


## One tick of the corkscrew.
func _step_roll(delta: float) -> void:
	_step_manoeuvre_base(delta)
	_integrate_speed(throttle, delta)
	var before: float = _roll_offset(roll_progress).x
	var direction: float = signf(roll_progress)
	var share: float = absf(roll_progress) + delta / def.roll_time
	if share >= 1.0 - PROGRESS_EPSILON:
		_end_manoeuvre()
		_integrate_position(speed, delta, direction * def.roll_shift - before)
		return
	roll_progress = direction * share
	var offset: Vector2 = _roll_offset(roll_progress)
	var rate: Vector2 = _roll_velocity(roll_progress)
	side_speed = rate.x
	vertical_speed = rate.y + carried_climb
	position.y = anchor_height + offset.y
	_integrate_position(speed, delta, offset.x - before)


## Turned part of the roll at the time share `t`: smoothstep, so it starts and ends without a jolt.
static func _roll_turn(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


## Place in the corkscrew (metres to the right, metres up) relative to its start.
func _roll_offset(progress: float) -> Vector2:
	var turn: float = _roll_turn(absf(progress))
	var aside: float = def.roll_radius * sin(turn * TAU) + def.roll_shift * turn
	return Vector2(signf(progress) * aside, def.roll_radius * (1.0 - cos(turn * TAU)))


## Time derivative of `_roll_offset`, m/s.
func _roll_velocity(progress: float) -> Vector2:
	var t: float = absf(progress)
	var turn: float = _roll_turn(t)
	var rate: float = 6.0 * t * (1.0 - t) / def.roll_time
	var aside: float = (def.roll_radius * TAU * cos(turn * TAU) + def.roll_shift) * rate
	return Vector2(signf(progress) * aside, def.roll_radius * TAU * sin(turn * TAU) * rate)


func _loop_height() -> float:
	return anchor_height + def.loop_radius * (1.0 - cos(deg_to_rad(loop_angle)))


## True between an accepted altitude request and the end of its transition.
func is_transitioning() -> bool:
	return target_band != band


## Band used by hit tests: the source band until 50 % of the transition, then the target band.
func effective_band() -> AltitudeBand.Band:
	if is_manoeuvring():
		return _band_here()
	if is_transitioning() and band_transition >= 0.5 - PROGRESS_EPSILON:
		return target_band
	return band


## Eased height profile of a transition: smoothstep from `anchor_height` to the target band.
func _transition_height() -> float:
	var t: float = band_transition
	var eased: float = t * t * (3.0 - 2.0 * t)
	return lerpf(anchor_height, bands.height_of(target_band), eased)


## Edge-triggered: a non-zero request starts a transition only when none is running and the
## adjacent band exists within the aircraft's [min_band, max_band].
func _handle_altitude_request(request: int) -> void:
	var direction: int = signi(request)
	if direction == 0:
		return
	if is_transitioning():
		band_request_rejected.emit(direction)
		return
	var next: AltitudeBand.Band = AltitudeBand.step(band, direction)
	if next == band or next < def.min_band or next > def.max_band:
		band_request_rejected.emit(direction)
		return
	target_band = next
	band_transition = 0.0
	anchor_height = position.y
	band_change_started.emit(band, target_band)


func _advance_band_transition(delta: float) -> void:
	var duration: float = maxf(def.band_change_time, delta)
	band_transition += delta / duration
	if band_transition >= 1.0 - PROGRESS_EPSILON:
		var old: AltitudeBand.Band = band
		band = target_band
		band_transition = 0.0
		vertical_speed = 0.0
		position.y = bands.height_of(band)
		band_changed.emit(old, band)
		return
	# Vertical speed = d(height)/dt of the smoothstep profile.
	var t: float = band_transition
	vertical_speed = (bands.height_of(target_band) - anchor_height) * 6.0 * t * (1.0 - t) / duration
	position.y = _transition_height()


func _update_pitch() -> void:
	pitch = rad_to_deg(path_elevation())
	if loop_angle > 90.0 and loop_angle < 270.0:
		pitch = 180.0 - pitch
	pitch = wrapf(pitch, 0.0, 360.0) if is_looping() else pitch


## First-order lag of `current` toward `wanted`, frame-rate independent for a fixed tick; a time
## constant of 0 responds at once.
static func _approach(current: float, wanted: float, time_constant: float, delta: float) -> float:
	if time_constant <= 0.0 or absf(wanted - current) < RATE_EPSILON:
		return wanted
	return lerpf(current, wanted, 1.0 - exp(-delta / time_constant))


func _update_bank(delta: float) -> void:
	var target: float = 0.0
	if def.max_turn_rate > 0.0:
		target = clampf(turn_rate / def.max_turn_rate, -1.0, 1.0) * def.max_bank_angle
	if def.bank_response_time <= 0.0:
		bank = target
	else:
		# Exponential smoothing, frame-rate independent for a fixed tick.
		bank = lerpf(bank, target, 1.0 - exp(-delta / def.bank_response_time))


func _set_warning(active: bool) -> void:
	if active == in_warning_zone:
		return
	in_warning_zone = active
	out_of_bounds_warning.emit(active)
