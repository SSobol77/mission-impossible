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

## Gain of the automatic turn toward the area centre inside the soft zone (1/s, of heading error).
const PUSH_BACK_GAIN: float = 4.0
const INVARIANT_EPSILON: float = 1e-3
## Tolerance for accumulated transition progress (sums of fixed deltas are not exact in floats).
const PROGRESS_EPSILON: float = 1e-6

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
## Visual pitch in degrees (positive = nose up), derived from vertical vs. forward speed.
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
func set_motion(
	ground_pos: Vector2,
	new_heading: float,
	new_speed: float,
	new_band: AltitudeBand.Band,
	new_target_band: AltitudeBand.Band,
	new_transition: float
) -> void:
	band = clampi(new_band, def.min_band, def.max_band) as AltitudeBand.Band
	target_band = clampi(new_target_band, def.min_band, def.max_band) as AltitudeBand.Band
	band_transition = clampf(new_transition, 0.0, 1.0 - PROGRESS_EPSILON) if is_transitioning() else 0.0
	speed = clampf(new_speed, def.min_speed, def.max_speed)
	heading = wrapf(new_heading, 0.0, 360.0)
	var p: Vector2 = bounds.clamp_point(ground_pos) if bounds != null else ground_pos
	position = Vector3(p.x, _current_height(), p.y)


## Advances the model by one fixed tick. `delta` must be the physics step (> 0).
func step(intent: ControlIntent, delta: float) -> void:
	if delta <= 0.0:
		return
	_handle_altitude_request(intent.altitude_request)
	throttle = clampf(intent.steer.y, -1.0, 1.0)
	_integrate_speed(throttle, delta)
	var limit: float = def.turn_rate_limit(speed)
	var rate: float = clampf(intent.steer.x, -1.0, 1.0) * limit
	rate = _apply_push_back(rate, limit)
	turn_rate = clampf(rate, -limit, limit)
	heading = wrapf(heading + turn_rate * delta, 0.0, 360.0)
	_advance_band_transition(delta)
	_integrate_position(delta)
	_update_bank(delta)
	ticks += 1
	if OS.is_debug_build():
		var violations: PackedStringArray = check_invariants()
		assert(violations.is_empty(), "FlightModel invariant violated: %s" % [violations])


## Unit vector of the current heading on the ground plane, as a 3D direction (y = 0).
func forward() -> Vector3:
	var h: float = deg_to_rad(heading)
	return Vector3(sin(h), 0.0, -cos(h))


## Ground velocity: airspeed along the heading plus the wind.
func velocity() -> Vector3:
	return forward() * speed + Vector3(wind.x, 0.0, wind.y)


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


func _integrate_position(delta: float) -> void:
	var ground: Vector2 = Vector2(forward().x, forward().z) * speed + wind
	var p: Vector2 = Vector2(position.x, position.z) + ground * delta
	if bounds != null:
		p = bounds.clamp_point(p)
	position = Vector3(p.x, _current_height(), p.y)


## True between an accepted altitude request and the end of its transition.
func is_transitioning() -> bool:
	return target_band != band


## Band used by hit tests: the source band until 50 % of the transition, then the target band.
func effective_band() -> AltitudeBand.Band:
	if is_transitioning() and band_transition >= 0.5 - PROGRESS_EPSILON:
		return target_band
	return band


## Eased height profile: smoothstep between the source and target band heights.
func _current_height() -> float:
	if not is_transitioning():
		return bands.height_of(band)
	var t: float = band_transition
	var eased: float = t * t * (3.0 - 2.0 * t)
	return lerpf(bands.height_of(band), bands.height_of(target_band), eased)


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
	band_change_started.emit(band, target_band)


func _advance_band_transition(delta: float) -> void:
	if not is_transitioning():
		pitch = 0.0
		return
	var duration: float = maxf(def.band_change_time, delta)
	band_transition += delta / duration
	if band_transition >= 1.0 - PROGRESS_EPSILON:
		var old: AltitudeBand.Band = band
		band = target_band
		band_transition = 0.0
		pitch = 0.0
		band_changed.emit(old, band)
		return
	# Vertical speed = d(height)/dt of the smoothstep profile; pitch = its angle to forward speed.
	var t: float = band_transition
	var dh: float = bands.height_of(target_band) - bands.height_of(band)
	var vertical_speed: float = dh * 6.0 * t * (1.0 - t) / duration
	pitch = rad_to_deg(atan2(vertical_speed, maxf(speed, 1.0)))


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
