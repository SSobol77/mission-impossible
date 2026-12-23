# SPDX-License-Identifier: GPL-2.0-only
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
##   the height stays between the heights of def.min_band and def.max_band, except during a loop
## Altitude is continuous. Two ways to change it:
##   intent.pitch (pilots): stick back climbs, stick forward dives, centred holds the height. `band`
##     is then derived from the height (AltitudeBandsDef.band_at).
##   intent.altitude_request (AI): eased transition from the current height to the next band's height.
## Loop: a full vertical circle that ends at the height and heading where it began. The controls are
## locked until it ends; airspeed falls by def.loop_speed_kept over the whole circle.
## Wind (M7-02): `wind` (m/s on the ground plane, set by the owner each tick from WeatherState)
## moves the aircraft over the ground on top of its airspeed: ground velocity = forward·speed + wind.
## Heading, airspeed and turn limits are unaffected, so the pilot crabs to hold a track.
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
## A loop was asked for without enough speed (`FlightModel.can_loop`).
signal loop_rejected

## Gain of the automatic turn toward the area centre inside the soft zone (1/s, of heading error).
const PUSH_BACK_GAIN: float = 4.0
const INVARIANT_EPSILON: float = 1e-3
## Tolerance for accumulated transition progress (sums of fixed deltas are not exact in floats).
const PROGRESS_EPSILON: float = 1e-6
## Vertical and turn rates below this are rest (m/s, deg/s); ends the exponential tails.
const RATE_EPSILON: float = 0.05
## Sanity limit for restored states; the fastest band transition stays far below.
const MAX_VERTICAL_SPEED: float = 2000.0

var def: AircraftDef
var bands: AltitudeBandsDef
## Optional; null means unbounded (tests, menus).
var bounds: MissionBoundsDef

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
## Height above the ground at which the running transition or loop began.
var anchor_height: float = 0.0
## Climb (+) or dive (-) rate in m/s, also during transitions and loops.
var vertical_speed: float = 0.0
## Angle flown in the running loop, degrees [0, 360); 0 = not looping.
var loop_angle: float = 0.0
## Pitch in degrees, positive = nose up: angle of the flight path, or `loop_angle` in a loop.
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
	loop_angle = 0.0
	anchor_height = bands.height_of(band)
	speed = def.cruise_speed
	heading = wrapf(start_heading, 0.0, 360.0)
	bank = 0.0
	turn_rate = 0.0
	ticks = 0
	in_warning_zone = false
	var p: Vector2 = bounds.clamp_point(ground_pos) if bounds != null else ground_pos
	position = Vector3(p.x, bands.height_of(band), p.y)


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
	anchor_height = clampf(motion.anchor_height, floor_height(), ceiling_height())
	var height: float = clampf(motion.height, floor_height(), ceiling_height())
	if is_looping():
		height = _loop_height()
	var p: Vector2 = bounds.clamp_point(motion.ground_pos) if bounds != null else motion.ground_pos
	position = Vector3(p.x, height, p.y)
	_update_pitch()


## Advances the model by one fixed tick. `delta` must be the physics step (> 0).
func step(intent: ControlIntent, delta: float) -> void:
	if delta <= 0.0:
		return
	throttle = clampf(intent.steer.y, -1.0, 1.0)
	if intent.loop and not is_looping():
		_start_loop()
	if is_looping():
		_step_loop(delta)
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


## Ground velocity: airspeed along the heading plus the wind.
func velocity() -> Vector3:
	var along: float = speed * cos(deg_to_rad(loop_angle))
	return forward() * along + Vector3(wind.x, 0.0, wind.y)


## Where the nose points on the ground plane: the heading, or its opposite in the upper half of a loop.
func nose() -> Vector2:
	var f: Vector3 = forward()
	var ahead: Vector2 = Vector2(f.x, f.z)
	return -ahead if loop_angle > 90.0 and loop_angle < 270.0 else ahead


## True when the nose is close enough to the horizon to aim fixed guns and seekers.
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
	var low: float = floor_height() - INVARIANT_EPSILON
	if position.y < low or (not is_looping() and position.y > ceiling_height() + INVARIANT_EPSILON):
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


## Moves over the ground with `ground_speed` along the heading plus the wind; the height is kept.
func _integrate_position(ground_speed: float, delta: float) -> void:
	var ground: Vector2 = Vector2(forward().x, forward().z) * ground_speed + wind
	var p: Vector2 = Vector2(position.x, position.z) + ground * delta
	if bounds != null:
		p = bounds.clamp_point(p)
	position = Vector3(p.x, position.y, p.y)


## Climb or dive with the stick; without stick the height is held. Near the lowest and highest
## allowed height the rate shrinks with the distance left, so the aircraft levels off softly.
func _fly_stick(stick: float, delta: float) -> void:
	if stick == 0.0 and vertical_speed == 0.0:
		return
	var wanted: float = stick * def.climb_rate
	vertical_speed = _approach(vertical_speed, wanted, def.climb_response_time, delta)
	var soft: float = maxf(def.climb_response_time, delta)
	var up_limit: float = (ceiling_height() - position.y) / soft
	var down_limit: float = (floor_height() - position.y) / soft
	vertical_speed = clampf(vertical_speed, minf(down_limit, 0.0), maxf(up_limit, 0.0))
	if absf(vertical_speed) < RATE_EPSILON:
		vertical_speed = 0.0
	position.y = clampf(position.y + vertical_speed * delta, floor_height(), ceiling_height())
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


## Lowest and highest height this aircraft may hold.
func floor_height() -> float:
	return bands.height_of(def.min_band)


func ceiling_height() -> float:
	return bands.height_of(def.max_band)


func is_looping() -> bool:
	return loop_angle > 0.0


## True when the aircraft type can loop and is fast enough now.
func can_loop() -> bool:
	return def.loop_radius > 0.0 and speed >= def.cruise_speed * def.loop_min_speed_ratio - RATE_EPSILON


func _start_loop() -> void:
	if not can_loop():
		loop_rejected.emit()
		return
	_cancel_transition()
	vertical_speed = 0.0
	anchor_height = position.y
	loop_angle = PROGRESS_EPSILON
	loop_started.emit()


## One tick of the circle: the angle advances by path length / radius.
func _step_loop(delta: float) -> void:
	var step_deg: float = rad_to_deg(speed / def.loop_radius * delta)
	speed = maxf(speed * pow(def.loop_speed_kept, step_deg / 360.0), def.min_speed)
	var limit: float = def.turn_rate_limit(speed)
	turn_rate = clampf(_approach(turn_rate, 0.0, def.turn_response_time, delta), -limit, limit)
	loop_angle += step_deg
	if loop_angle >= 360.0:
		loop_angle = 0.0
		vertical_speed = 0.0
		position.y = anchor_height
		_integrate_position(speed, delta)
		return
	var angle: float = deg_to_rad(loop_angle)
	vertical_speed = speed * sin(angle)
	position.y = _loop_height()
	_integrate_position(speed * cos(angle), delta)


func _loop_height() -> float:
	return anchor_height + def.loop_radius * (1.0 - cos(deg_to_rad(loop_angle)))


## True between an accepted altitude request and the end of its transition.
func is_transitioning() -> bool:
	return target_band != band


## Band used by hit tests: the source band until 50 % of the transition, then the target band.
func effective_band() -> AltitudeBand.Band:
	if is_looping():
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
	pitch = loop_angle if is_looping() else rad_to_deg(atan2(vertical_speed, maxf(speed, 1.0)))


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
