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
##   |turn_rate| <= _turn_limit(speed) (+ epsilon)
##   position stays inside the mission bounds (hard clamp)
##   a band change starts only when no transition is running (band_transition == 0)
##   the height stays between the heights of def.min_band and def.max_band
## Altitude is continuous. Two ways to change it:
##   intent.pitch (pilots): stick back climbs, stick forward dives, centred holds the height. `band`
##     is then derived from the height (AltitudeBandsDef.band_at).
##   intent.altitude_request (AI): eased transition from the current height to the next band's height.
## This is the flight of AI aircraft. An aircraft with a pilot has an `airframe` (`AirframeDynamics`, M8-78), which
## flies it by lift, thrust, drag and gravity and writes the result into the same variables.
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
## Seekers and the gunsight work up to this climb or dive.
const STEEPEST_AIM_DEG: float = 68.0
const OVERTURNED_DEG: float = 100.0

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
## The physics of an aircraft flown by a pilot; null = the simple flight above.
var airframe: AirframeDynamics
## Turns and climbs that wing and engine can really give: the limit of an AI aircraft where pilots fly the segment
## physics (M8-86, slim version on computers). null = the turn rates of the performance sheet.
var envelope: FlightEnvelope
## Lifts an AI aircraft above the height bands; goes with `envelope`.
var high: HighFlight

var position: Vector3 = Vector3.ZERO
var heading: float = 0.0
var speed: float = 0.0
## Speed through the air, m/s.
var true_speed: float:
	get:
		return speed if airframe != null or high == null else speed * high.pace
## Speed as the wing feels it: that of the same flight near the ground, m/s.
var felt_speed: float:
	get:
		return speed if airframe == null else speed / airframe.speed_share(position.y)
## Bank angle in degrees, positive = right wing down. Without an `airframe` only for show, derived from the turn rate.
var bank: float = 0.0
## Turn rate applied in the last step (deg/s), positive = right.
var turn_rate: float = 0.0
## Band the aircraft is in; during a transition this is the *source* band until the end.
var band: AltitudeBand.Band = AltitudeBand.Band.MID
## Destination band; equals `band` when not transitioning.
var target_band: AltitudeBand.Band = AltitudeBand.Band.MID
## Band for others who aim at this aircraft: the highest one while `high` lifts it above all bands (M8-101).
var shown_band: AltitudeBand.Band:
	get:
		return AltitudeBand.Band.HIGH if high != null and high.rise > 0.0 else effective_band()
## Progress of an altitude band transition in [0, 1); 0 = not transitioning.
var band_transition: float = 0.0
## Height above the ground at which the running transition began.
var anchor_height: float = 0.0
## Climb (+) or dive (-) rate in m/s, also during transitions.
var vertical_speed: float = 0.0
## Height that the aircraft never exceeds: a pilot can pull a figure above the ceiling, where the engine has no power.
var highest_point: float:
	get:
		if airframe != null:
			return airframe.highest_point(self)
		return ceiling_height() + (high.rise if high != null else 0.0)
## Pitch in degrees, positive = nose up: angle of the flight path, -90 to 90.
var pitch: float = 0.0
## The edge of the mission area is near.
var in_warning_zone: bool = false:
	set(value):
		if value != in_warning_zone:
			in_warning_zone = value
			out_of_bounds_warning.emit(value)
var ticks: int = 0
## Throttle input of the last step (-1 = slowing down, 0 = hold/cruise, +1 = full); read by audio.
var throttle: float = 0.0
## Air-mass velocity over the ground (x, z), m/s.
var wind: Vector2 = Vector2.ZERO


func _init(aircraft: AircraftDef, band_heights: AltitudeBandsDef, mission_bounds: MissionBoundsDef = null) -> void:
	def = aircraft
	bands = band_heights
	bounds = mission_bounds
	if SlimBuild.has_new_flight():
		envelope = FlightEnvelope.of(def)
	if envelope != null:
		high = HighFlight.new(def, bands)
	reset(Vector2.ZERO, 0.0)


## Same map and collision rule as `other` (another aircraft type for the same pilot, prediction).
func take_map(other: FlightModel) -> void:
	bounds = other.bounds
	terrain = other.terrain
	ground = other.ground
	guard = other.guard
	keeps_band = other.keeps_band
	set_piloted(other.airframe != null)


## Gives the aircraft the physics of a piloted flight, or takes them away.
func set_piloted(piloted: bool) -> void:
	if piloted == (airframe != null):
		return
	airframe = AirframeDynamics.create(def) if piloted else null
	if airframe != null:
		airframe.take_attitude(self)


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
	if high != null:
		high.reset()
	if airframe != null:
		airframe.reset()
		airframe.take_attitude(self)


## Puts the aircraft at `height` with the speed that belongs there; before that it was placed with `reset()`. High up
## the segment physics flies faster (M8-101).
func start_at(height: float) -> void:
	if airframe == null:
		position.y = high.start_at(height, bands.height_of(band)) if high != null else position.y
		return
	position.y = clampf(height, floor_height(), highest_point)
	anchor_height = position.y
	_follow_height()
	speed = def.cruise_speed * airframe.speed_share(position.y)
	airframe.reset()
	airframe.take_attitude(self)


## Replaces the motion state without emitting signals (network reconciliation, docs/12 §3.1).
## Values outside the aircraft's limits are clamped, so the invariants hold afterwards.
func set_motion(motion: FlightMotion) -> void:
	band = clampi(motion.band, def.min_band, def.max_band) as AltitudeBand.Band
	target_band = clampi(motion.target_band, def.min_band, def.max_band) as AltitudeBand.Band
	band_transition = clampf(motion.band_transition, 0.0, 1.0 - PROGRESS_EPSILON) if is_transitioning() else 0.0
	var limits: Vector2 = speed_limits()
	speed = clampf(motion.speed, limits.x, limits.y)
	heading = wrapf(motion.heading, 0.0, 360.0)
	var limit: float = _turn_limit(speed)
	turn_rate = clampf(motion.turn_rate, -limit, limit)
	vertical_speed = clampf(motion.vertical_speed, -MAX_VERTICAL_SPEED, MAX_VERTICAL_SPEED)
	var p: Vector2 = bounds.clamp_point(motion.ground_pos) if bounds != null else motion.ground_pos
	position = Vector3(p.x, position.y, p.y)
	anchor_height = maxf(motion.anchor_height, bands.height_of(def.min_band) if guard else 0.0)
	if terrain == null and not motion.has_autopilot:
		# Over hills the transition may have begun above or below the ground that is here now.
		anchor_height = minf(anchor_height, ceiling_height())
	position.y = clampf(motion.height, floor_height(), highest_point)
	if airframe != null:
		airframe.set_motion(self, motion)
		return
	pitch = rad_to_deg(path_elevation())


## Advances the model by one fixed tick. `delta` must be the physics step (> 0).
func step(intent: ControlIntent, delta: float) -> void:
	if delta <= 0.0:
		return
	impact = 0.0
	throttle = clampf(intent.steer.y, -1.0, 1.0)
	if airframe != null:
		airframe.step(self, intent, delta)
	else:
		if high != null:
			high.lower(self)
		_step_flight(intent, delta)
		if high != null:
			high.raise(self, delta)
		pitch = rad_to_deg(path_elevation())
		_update_bank(delta)
	ticks += 1
	if OS.is_debug_build():
		var violations: PackedStringArray = check_invariants()
		assert(violations.is_empty(), "FlightModel invariant violated: %s" % [violations])


## Fastest turn at `at_speed`, deg/s.
func _turn_limit(at_speed: float) -> float:
	var sheet: float = def.turn_rate_limit(at_speed)
	if envelope == null or airframe != null:
		return sheet
	return minf(sheet, envelope.turn_limit(at_speed)) / high.pace


func _step_flight(intent: ControlIntent, delta: float) -> void:
	var stick: float = clampf(intent.pitch, -1.0, 1.0)
	if stick != 0.0:
		end_transition(false)
	else:
		request_band(intent.altitude_request)
	_integrate_speed(throttle, delta)
	var limit: float = _turn_limit(speed)
	var rate: float = clampf(intent.steer.x, -1.0, 1.0) * limit
	rate = blend_push_back(rate, limit)
	turn_rate = clampf(_approach(turn_rate, rate, def.turn_response_time, delta), -limit, limit)
	heading = wrapf(heading + turn_rate * delta, 0.0, 360.0)
	if is_transitioning():
		_advance_band_transition(delta)
	else:
		_fly_stick(stick, delta)
	integrate_air(forward() * true_speed, delta)


## Unit vector of the current heading on the ground plane, as a 3D direction (y = 0).
func forward() -> Vector3:
	var h: float = deg_to_rad(heading)
	return Vector3(sin(h), 0.0, -cos(h))


## Unit vector to the right of the heading.
func rightward() -> Vector3:
	var h: float = deg_to_rad(heading)
	return Vector3(cos(h), 0.0, sin(h))


## Movement through the air (m/s) without the climb.
func air_velocity() -> Vector3:
	return forward() * true_speed if airframe == null else airframe.air_over_ground(self)


## Lowest and highest airspeed: with physics the aircraft can stall below its slowest flying speed and dive beyond its
## top speed.
func speed_limits() -> Vector2:
	if airframe == null:
		return Vector2(def.min_speed, def.max_speed)
	return airframe.speed_limits(def)


## Ground velocity: movement through the air plus the wind; the climb is in `vertical_speed`.
func velocity() -> Vector3:
	return air_velocity() + Vector3(wind.x, 0.0, wind.y)


## Where the nose points on the ground plane.
func nose() -> Vector2:
	var air: Vector3 = air_velocity() if airframe == null else airframe.nose_over_ground(self)
	var flat: Vector2 = Vector2(air.x, air.z)
	if flat.length_squared() > 1e-4:
		return flat.normalized()
	return Vector2(forward().x, forward().z)


## Angle of the flight path above the horizon in radians; the nose and the fixed guns point along it.
func path_elevation() -> float:
	return atan2(vertical_speed, air_velocity().length())


## True when the nose is far enough from the vertical for seekers and the gunsight.
func can_aim() -> bool:
	return absf(pitch) <= STEEPEST_AIM_DEG


## True when the aircraft flies on its back, where no bomb leaves the bay.
func is_overturned() -> bool:
	return absf(bank) > OVERTURNED_DEG


## Heading (degrees, same convention as `heading`) of the ground-plane direction `dir` (x, z).
static func heading_of(dir: Vector2) -> float:
	return wrapf(rad_to_deg(atan2(dir.x, -dir.y)), 0.0, 360.0)


## Empty when all invariants hold; otherwise one message per violation.
func check_invariants() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var limits: Vector2 = speed_limits()
	if speed < limits.x - INVARIANT_EPSILON or speed > limits.y + INVARIANT_EPSILON:
		errors.append("speed %s outside [%s, %s]" % [speed, limits.x, limits.y])
	if airframe == null and absf(turn_rate) > _turn_limit(speed) + INVARIANT_EPSILON:
		errors.append("turn rate %s exceeds limit %s" % [turn_rate, _turn_limit(speed)])
	if band < def.min_band or band > def.max_band or target_band < def.min_band or target_band > def.max_band:
		errors.append("band %s/%s outside aircraft limits" % [band, target_band])
	if band_transition < 0.0 or band_transition >= 1.0:
		errors.append("band_transition %s outside [0, 1)" % band_transition)
	var low: float = floor_height() - INVARIANT_EPSILON
	if position.y < low or position.y > highest_point + INVARIANT_EPSILON:
		errors.append("height %s outside [%s, %s]" % [position.y, floor_height(), highest_point])
	if bounds != null and bounds.edge_distance(Vector2(position.x, position.z)) < -INVARIANT_EPSILON:
		errors.append("position %s outside mission bounds" % position)
	return errors


func _integrate_speed(throttle: float, delta: float) -> void:
	var before: float = speed
	var t: float = clampf(throttle, -1.0, 1.0)
	if t > 0.0:
		speed += t * def.acceleration * delta
	elif t < 0.0:
		speed += t * def.deceleration * delta
	else:
		speed = move_toward(speed, def.cruise_speed, def.speed_return_rate * delta)
	if envelope != null:
		var pace: float = high.pace
		var gain: float = envelope.acceleration(
			before, turn_rate * pace, (vertical_speed + high.rate) / pace, high.pull
		)
		speed = minf(speed, before + gain / pace * delta)
	speed = clampf(speed, def.min_speed, def.max_speed)


## Share (0 .. 1) of the automatic turn back at this place near the edge of the mission area.
func push_back_share() -> float:
	return 0.0 if bounds == null else bounds.push_back_factor(Vector2(position.x, position.z))


## Inside the soft zone, blends the pilot's turn rate toward a turn that faces the area centre.
func blend_push_back(pilot_rate: float, limit: float) -> float:
	if bounds == null:
		return pilot_rate
	var p: Vector2 = Vector2(position.x, position.z)
	var factor: float = bounds.push_back_factor(p)
	if airframe == null:
		in_warning_zone = factor > 0.0
	if factor <= 0.0:
		return pilot_rate
	var to_center: Vector2 = bounds.center - p
	if to_center.length_squared() < 1e-6:
		return pilot_rate
	var error: float = wrapf(heading_of(to_center) - heading, -180.0, 180.0)
	var center_rate: float = clampf(error * PUSH_BACK_GAIN, -limit, limit)
	return lerpf(pilot_rate, center_rate, factor)


## Moves over the ground with `air` (movement through the air on the ground plane) and the wind; the height is kept.
func integrate_air(air: Vector3, delta: float) -> void:
	var over_ground: Vector2 = Vector2(air.x, air.z) + wind
	var p: Vector2 = Vector2(position.x, position.z) + over_ground * delta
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
	var down_limit: float = (floor_ahead(soft) - position.y) / soft if guard else -INF
	if terrain == null:
		down_limit = minf(down_limit, 0.0)
	vertical_speed = clampf(vertical_speed, down_limit, maxf(maxf(up_limit, 0.0), down_limit))
	if absf(vertical_speed) < RATE_EPSILON:
		vertical_speed = 0.0
	position.y = minf(position.y + vertical_speed * delta, ceiling_height())
	if guard:
		position.y = maxf(position.y, floor_height())
	_follow_height()


## Keeps `band` right for an aircraft that is not changing it on request.
func follow_band() -> void:
	if not is_transitioning():
		_follow_height()


## Ends a requested band change: at the new height, or because the stick takes over at the current one.
func end_transition(is_reached: bool) -> void:
	if not is_transitioning():
		return
	if not is_reached:
		target_band = band
		band_transition = 0.0
		_follow_height()
		return
	var old: AltitudeBand.Band = band
	band = target_band
	band_transition = 0.0
	band_changed.emit(old, band)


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
func floor_ahead(seconds: float) -> float:
	if terrain == null:
		return floor_height()
	var ahead: Vector3 = position + velocity() * seconds
	return maxf(floor_height(), terrain.height_at(ahead.x, ahead.z))


## An aircraft that a hill lifted over its highest band comes down with the hill behind it.
func _clear_terrain() -> void:
	if terrain == null and guard:
		return
	var highest: float = minf(position.y, highest_point)
	var lowest: float = floor_height()
	position.y = maxf(highest, lowest)
	if not guard and highest < lowest:
		_touch_ground()


## The aircraft slides over the ground and jumps off again. How hard it touched is the part of its speed that
## points into the slope; on its back there is no soft touch.
func _touch_ground() -> void:
	var along: Vector3 = velocity()
	var ahead: Vector3 = position + along.normalized()
	var rise: float = (surface_at(ahead.x, ahead.z) - position.y) * along.length()
	if airframe != null and is_overturned():
		impact = maxf(speed, PROGRESS_EPSILON)
		return
	var slope: float = rise / maxf(along.length(), 1.0)
	impact = maxf((rise - vertical_speed) / sqrt(1.0 + slope * slope), PROGRESS_EPSILON)
	vertical_speed = clampf(rise + BOUNCE, 0.0, def.climb_rate)


## True between an accepted altitude request and the end of its transition.
func is_transitioning() -> bool:
	return target_band != band


## Band used by hit tests: the source band until 50 % of the transition, then the target band.
func effective_band() -> AltitudeBand.Band:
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
func request_band(request: int) -> void:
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


## First-order lag of `current` toward `wanted`, frame-rate independent for a fixed tick; a time
## constant of 0 responds at once.
static func _approach(current: float, wanted: float, time_constant: float, delta: float) -> float:
	if time_constant <= 0.0 or absf(wanted - current) < RATE_EPSILON:
		return wanted
	return lerpf(current, wanted, 1.0 - exp(-delta / time_constant))


func _update_bank(delta: float) -> void:
	var target: float = 0.0
	if envelope != null:
		target = FlightEnvelope.bank(turn_rate, true_speed)
	elif def.max_turn_rate > 0.0:
		target = clampf(turn_rate / def.max_turn_rate, -1.0, 1.0) * def.max_bank_angle
	if def.bank_response_time <= 0.0:
		bank = target
	else:
		# Exponential smoothing, frame-rate independent for a fixed tick.
		bank = lerpf(bank, target, 1.0 - exp(-delta / def.bank_response_time))
