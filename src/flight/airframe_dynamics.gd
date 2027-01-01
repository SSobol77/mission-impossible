# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Physics of an aircraft with a pilot (M8-78, docs/03-architecture.md §4.2). Pure logic, no scene tree.
##
## A point mass with a direction of flight and a roll attitude, moved by four forces:
##   lift    along the aircraft's own "up". Trimmed for straight flight; the elevator adds to it. It fades below the
##           slowest flying speed (stall: the nose drops) and in the thin air above the ceiling.
##   weight  always down, so a banked aircraft sinks unless the pilot pulls, and a dive gains speed.
##   thrust  set by the throttle; in level flight it holds def.min_speed / cruise_speed / max_speed at -1 / 0 / +1.
##   drag    grows with the square of the speed and with the lift that is asked for: a hard turn costs speed.
## Turns are flown by banking and pulling. Rolls, loops and everything made of them are flown by the pilot.
##
## With `intent.assist` an autopilot moves the same ailerons and elevator: the stick sideways asks for a turn, back and
## forth for a climb rate, and a released stick levels the wings and holds the height. It never leaves the physics.
## Without it the controls belong to the pilot (M8-80). The autopilot takes them only to turn back at the last moment
## at the edge of the mission area and, with `FlightModel.guard`, to end a dive into the ground.
##
## The attitude is stored in `FlightModel.heading / pitch / bank` (degrees) after every step, so a restored
## `FlightMotion` continues exactly like the original. The nose points along the flight path.
class_name AirframeDynamics
extends RefCounted

const GRAVITY: float = 9.81
## Limits of the airspeed as shares of def.min_speed and def.max_speed.
const SLOWEST: float = 0.35
const FASTEST: float = 1.35
## Metres above the ceiling at which the air carries no aircraft any more.
const OVER_CEILING: float = 150.0
## Share of def.turn_rate_limit that full elevator reaches as a pitch rate; pushing reaches PUSH_SHARE of that.
const PULL_SHARE: float = 1.0
const PUSH_SHARE: float = 0.5
## Full thrust as a share of def.acceleration, and drag of full elevator in the same measure.
const THRUST_SHARE: float = 0.7
const LIFT_DRAG_SHARE: float = 0.3
## Extra drag of the air brake at throttle -1, in multiples of the normal drag.
const BRAKE: float = 2.0
## Rate at which the nose of a fully stalled aircraft falls, deg/s.
const STALL_DROP_DEG: float = 45.0
const RUDDER_DEG: float = 12.0
const ROLL_LAG_S: float = 0.12
const PULL_LAG_S: float = 0.16
## Autopilot: steepest climb and bank (degrees), gains (1/s), and seconds ahead at which it levels off.
const STEEPEST_CLIMB_DEG: float = 55.0
const STEEPEST_BANK_DEG: float = 86.0
const CLIMB_GAIN: float = 3.0
## Share of the steepest climb that is left at CLIMB_SLOWEST x cruising speed and below.
const SHALLOW_CLIMB: float = 0.2
const CLIMB_SLOWEST: float = 0.75
const BANK_GAIN: float = 5.0
const LEVEL_OFF_S: float = 1.0
## Return to the height at which the stick was released: gain (1/s) and fastest climb or descent (m/s).
const HOLD_GAIN: float = 0.6
const HOLD_CLIMB: float = 6.0
## Farther away than this (m) the aircraft holds the height it has now, for example after a hill lifted it.
const HOLD_LOST: float = 12.0
## A band change is complete within this height (m).
const BAND_REACHED: float = 4.0
## Edge of the area: time the autopilot needs to bank (s, on top of the roll itself), reserve of the turning radius,
## and how long before it takes over the warning comes (s).
const EDGE_LAG_S: float = 0.4
const EDGE_RESERVE: float = 1.2
const EDGE_WARNING_S: float = 3.0
## With the stick released it goes on until the aircraft flies this far (degrees) away from the edge with level wings.
const EDGE_AWAY_DEG: float = 20.0
const LEVEL_BANK_DEG: float = 3.0
const GROUND_MARGIN: float = 8.0
## The ground guard ends only a dive that sinks faster than this (m/s); near the floor it helps with the elevator.
const RESCUE_SINK: float = 5.0
## Share of a full turn that counts as a finished loop or roll, rad.
const FIGURE_COMPLETE: float = 5.6

## Roll rate (deg/s, positive = to the right) and pitch rate asked by the elevator (rad/s, positive = pull).
var roll_rate: float = 0.0
var pull_rate: float = 0.0
## Lift in multiples of the weight, for instruments and sounds.
var load_factor: float = 1.0
## Climb beyond the one of the physics, m/s (`ClimbAid`).
var extra_climb: float = 0.0
## The autopilot flew in the last step, by choice of the pilot or as a rescue.
var is_automatic: bool = false
## Loops and rolls completed since the aircraft appeared (tutorial).
var loops_flown: int = 0
var rolls_flown: int = 0

## How fast the autopilot corrects the climb angle, 1/s.
var climb_gain: float = CLIMB_GAIN

var _basis: Basis = Basis.IDENTITY
## Angles flown so far in the present pull and in the present roll (rad), and whether the pull went over the back.
var _pulled: float = 0.0
var _rolled: float = 0.0
var _was_on_back: bool = false


## Physics for a pilot of `def`: the segment model in the slim version (M8-83, tried out there first), else this one.
static func create(def: AircraftDef) -> AirframeDynamics:
	if def.airframe != null and def.flight_profile != null and SlimBuild.has_new_flight():
		return SegmentDynamics.new(def)
	return AirframeDynamics.new()


func reset() -> void:
	roll_rate = 0.0
	pull_rate = 0.0
	load_factor = 1.0


## Continues from the attitude and the climb of `flight`.
func take_attitude(flight: FlightModel) -> void:
	flight.pitch = rad_to_deg(asin(clampf(flight.vertical_speed / maxf(flight.speed, 1.0), -1.0, 1.0)))
	_basis = basis_of(flight)
	_write(flight)


func set_motion(flight: FlightModel, motion: FlightMotion) -> void:
	flight.pitch = clampf(motion.pitch, -90.0, 90.0)
	flight.bank = wrapf(motion.bank, -180.0, 180.0)
	roll_rate = clampf(motion.roll_rate, -flight.def.roll_rate, flight.def.roll_rate)
	pull_rate = clampf(motion.pull_rate, -TAU, TAU)
	_basis = basis_of(flight)
	flight.vertical_speed = flight.speed * sin(deg_to_rad(flight.pitch))


## Attitude: -Z along the flight path, +Y the lift.
static func basis_of(flight: FlightModel) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(flight.pitch), -deg_to_rad(flight.heading), -deg_to_rad(flight.bank)))


## Share of the lift that the wings give at this speed and height: 1 in normal flight, less in a stall.
static func lift_share(flight: FlightModel) -> float:
	var share: float = flight.speed / flight.def.min_speed
	var thin: float = clampf((flight.position.y - flight.ceiling_height()) / OVER_CEILING, 0.0, 1.0)
	return minf(share * share, 1.0) * (1.0 - 0.6 * thin)


func is_stalled(flight: FlightModel) -> bool:
	return flight.speed < flight.def.min_speed * 0.97


## How much the airframe shakes because the flow separates, 0 .. 1.
func buffet() -> float:
	return 0.0


## Movement through the air on the ground plane, m/s.
func air_over_ground(flight: FlightModel) -> Vector3:
	return flight.forward() * (flight.speed * cos(deg_to_rad(flight.pitch)))


## Movement or direction whose part on the ground plane is where the nose points: here along the flight path.
func nose_over_ground(flight: FlightModel) -> Vector3:
	return air_over_ground(flight)


## Angle (rad) of the fixed guns above the horizon.
func gun_elevation(flight: FlightModel) -> float:
	return flight.path_elevation()


## Climb angle of the flight path, degrees.
func path_pitch(flight: FlightModel) -> float:
	return flight.pitch


## Lowest and highest airspeed, m/s.
func speed_limits(def: AircraftDef) -> Vector2:
	return Vector2(def.min_speed * SLOWEST, def.max_speed * FASTEST)


## Engines with a switch and revolutions of their own; null when the thrust simply follows the throttle.
func power_plant() -> PowerPlant:
	return null


## What the autopilot holds; null without one.
func held_flight() -> Autopilot:
	return null


## Engine lever (-1 .. 1) that belongs to the power the autopilot uses now; NAN while the lever is the pilot's.
func autopilot_lever() -> float:
	return NAN


## Speed at `height` as a multiple of the one that the same handling needs near the ground.
func speed_share(_height: float) -> float:
	return 1.0


## Height at which the climb ends for good.
func highest_point(flight: FlightModel) -> float:
	return flight.ceiling_height() + OVER_CEILING


## Writes the state that only this physics has into a snapshot of the motion.
func save_motion(motion: FlightMotion) -> void:
	motion.roll_rate = roll_rate
	motion.pull_rate = pull_rate


## Largest pitch rate of full elevator, rad/s.
func pull_limit(flight: FlightModel) -> float:
	return deg_to_rad(flight.def.turn_rate_limit(flight.speed)) * PULL_SHARE


func step(flight: FlightModel, intent: ControlIntent, delta: float) -> void:
	_basis = basis_of(flight)
	_choose_band(flight, intent)
	var stick: Vector2 = Vector2(clampf(intent.steer.x, -1.0, 1.0), clampf(intent.pitch, -1.0, 1.0))
	var is_rescue: bool = _must_pull_up(flight)
	var limit: float = pull_limit(flight)
	var is_idle: bool = stick.is_zero_approx() and is_zero_approx(intent.yaw)
	var turn_back: float = _turn_at_edge(flight, limit, is_idle)
	is_automatic = intent.assist or is_rescue or is_finite(turn_back)
	if is_automatic:
		var climb: float = 1.0 if is_rescue else (stick.y if intent.assist else 0.0)
		var turn: float = turn_back if is_finite(turn_back) else 0.0
		if intent.assist:
			turn = deg_to_rad(flight.blend_push_back(stick.x * rad_to_deg(limit), rad_to_deg(limit)))
		stick = _autopilot(flight, turn, climb, delta)
	else:
		if not flight.is_transitioning():
			flight.anchor_height = flight.position.y
		stick.y = _above_floor(flight, stick.y, limit, delta)
	var wanted_pull: float = stick.y * limit * (1.0 if stick.y >= 0.0 else PUSH_SHARE)
	pull_rate = lerpf(pull_rate, wanted_pull, 1.0 - exp(-delta / PULL_LAG_S))
	var grip: float = clampf(flight.speed / flight.def.min_speed, 0.3, 1.0)
	roll_rate = lerpf(roll_rate, stick.x * flight.def.roll_rate * grip, 1.0 - exp(-delta / ROLL_LAG_S))
	_turn(flight, clampf(intent.yaw, -1.0, 1.0), delta)
	_change_speed(flight, limit, intent.assist, delta)
	_write(flight)
	_move(flight, delta)


## Angular velocity of the flight path (rad/s, world axes) as long as the pilot keeps the controls where they are.
func path_turn(flight: FlightModel) -> Vector3:
	var body: Basis = basis_of(flight)
	var force: Vector3 = body.y * load_factor * GRAVITY + Vector3.DOWN * GRAVITY
	return (-body.z).cross(force) / maxf(flight.speed, 1.0)


## Turns the flight path by lift and weight, then rolls around it.
func _turn(flight: FlightModel, rudder: float, delta: float) -> void:
	var ahead: Vector3 = -_basis.z
	var up: Vector3 = _basis.y
	var share: float = lift_share(flight)
	var level: float = sqrt(maxf(1.0 - ahead.y * ahead.y, 0.0))
	var lift: float = (GRAVITY * level + pull_rate * flight.speed) * share
	load_factor = lift / GRAVITY
	var weight: Vector3 = Vector3.DOWN * GRAVITY
	weight -= ahead * weight.dot(ahead)
	var turn: Vector3 = (up * lift + weight) / maxf(flight.speed, 1.0)
	turn += _basis.x * rudder * deg_to_rad(RUDDER_DEG) * share
	if share < 1.0:
		var fall: Vector3 = weight.normalized() if weight.length_squared() > 1e-4 else -up
		turn += fall * deg_to_rad(STALL_DROP_DEG) * (1.0 - share) * float(ahead.y > -0.9)
	var next: Vector3 = (ahead + turn * delta).normalized()
	up = Quaternion(ahead, next) * up
	up = up.rotated(next, deg_to_rad(roll_rate) * delta)
	_count_figures(lift * delta / maxf(flight.speed, 1.0), delta)
	_basis = Basis(next.cross(up).normalized(), up, -next).orthonormalized()


## Counts a loop when the lift has carried the flight path once around over the back, and a roll after a full turn.
func _count_figures(bent: float, delta: float) -> void:
	_pulled = _pulled + bent if pull_rate > 0.1 else 0.0
	_was_on_back = _pulled > 0.0 and (_was_on_back or _basis.y.y < -0.6)
	if _was_on_back and _pulled >= FIGURE_COMPLETE and _basis.y.y > 0.3:
		loops_flown += 1
		_pulled = 0.0
	var turned: float = deg_to_rad(roll_rate) * delta
	_rolled = _rolled + turned if absf(roll_rate) > 20.0 and turned * _rolled >= 0.0 else 0.0
	if absf(_rolled) >= FIGURE_COMPLETE:
		rolls_flown += 1
		_rolled = 0.0


func _change_speed(flight: FlightModel, limit: float, automatic: bool, delta: float) -> void:
	var def: AircraftDef = flight.def
	var lever: float = flight.throttle
	var target: float = lerpf(def.cruise_speed, def.max_speed if lever > 0.0 else def.min_speed, absf(lever))
	var full: float = def.acceleration * THRUST_SHARE
	var top: float = def.max_speed * def.max_speed
	var drag: float = full * flight.speed * flight.speed / top
	var thrust: float = full * target * target / top
	if lever < 0.0:
		drag *= 1.0 - BRAKE * lever
		thrust *= 1.0 - BRAKE * lever
	var effort: float = pull_rate / maxf(limit, 0.01)
	drag += def.acceleration * LIFT_DRAG_SHARE * effort * effort
	var weight: float = GRAVITY * -_basis.z.y
	if automatic:
		# The engine holds the chosen speed in turns and climbs as long as it has power left.
		thrust = clampf(drag + weight + (target - flight.speed) * 1.5, 0.0, maxf(full, thrust))
	var over: float = clampf((flight.position.y - flight.ceiling_height()) / OVER_CEILING, 0.0, 1.0)
	flight.speed += (thrust * (1.0 - over) - drag - weight) * delta
	var limits: Vector2 = flight.speed_limits()
	flight.speed = clampf(flight.speed, limits.x, limits.y)


func _move(flight: FlightModel, delta: float) -> void:
	flight.position.y += flight.vertical_speed * delta
	var top: float = flight.highest_point
	if flight.position.y >= top:
		flight.position.y = top
		_bend(flight, minf(flight.vertical_speed, 0.0))
	if flight.guard and flight.position.y < flight.floor_height():
		flight.position.y = flight.floor_height()
		_bend(flight, maxf(flight.vertical_speed, 0.0))
	var before: float = flight.position.y
	flight.integrate_air(air_over_ground(flight), delta)
	if flight.impact > 0.0:
		_bend(flight, flight.vertical_speed)
	elif flight.position.y > before + 1e-4:
		_bend(flight, maxf(flight.vertical_speed, 0.0))
	flight.follow_band()


## Bends the flight path to this climb rate after the ground or the ceiling stopped the aircraft.
func _bend(flight: FlightModel, climb: float) -> void:
	flight.pitch = rad_to_deg(asin(clampf(climb / maxf(flight.speed, 1.0), -1.0, 1.0)))
	flight.vertical_speed = flight.speed * sin(deg_to_rad(flight.pitch))
	_basis = basis_of(flight)


func _write(flight: FlightModel) -> void:
	var ahead: Vector3 = -_basis.z
	var up: Vector3 = _basis.y
	var flat: Vector2 = Vector2(ahead.x, ahead.z)
	flight.pitch = rad_to_deg(asin(clampf(ahead.y, -1.0, 1.0)))
	if flat.length_squared() > 1e-8:
		flight.heading = FlightModel.heading_of(flat)
		flight.bank = rad_to_deg(atan2(-_basis.x.y, up.y))
	else:
		# Straight up or down heading and bank are the same rotation.
		flight.heading = FlightModel.heading_of(Vector2(up.x, up.z) * -signf(ahead.y))
		flight.bank = 0.0
	flight.vertical_speed = flight.speed * ahead.y
	# Turn of the flight path as seen by the pilot: the part of the lift that points sideways.
	var limit: float = flight.def.turn_rate_limit(flight.speed)
	var side: float = rad_to_deg(load_factor * GRAVITY / maxf(flight.speed, 1.0)) * sin(deg_to_rad(flight.bank))
	flight.turn_rate = clampf(side, -limit, limit)


## Metres the aircraft still flies towards an edge when the autopilot turns it back now; `outward` = speed to the edge.
static func _way_out(flight: FlightModel, outward: float, limit: float) -> float:
	if outward <= 0.0:
		return 0.0
	var ground_speed: float = maxf(flight.velocity().length(), 1.0)
	var steep: float = minf(outward / ground_speed, 1.0)
	var radius: float = ground_speed / maxf(limit, 0.01) * EDGE_RESERVE
	var banking: float = EDGE_LAG_S + STEEPEST_BANK_DEG / flight.def.roll_rate
	return radius * (1.0 - sqrt(1.0 - steep * steep)) + outward * banking


## Turn rate (rad/s) of the way back from the edge of the area, or INF as long as the pilot can still turn alone.
## Also switches the warning, early enough to act on it.
func _turn_at_edge(flight: FlightModel, limit: float, is_idle: bool) -> float:
	if flight.bounds == null:
		return INF
	var area: Rect2 = flight.bounds.rect()
	var place: Vector2 = Vector2(flight.position.x, flight.position.z)
	var over_ground: Vector2 = Vector2(flight.velocity().x, flight.velocity().z)
	var is_near: bool = flight.push_back_share() > 0.0
	var levels_out: bool = is_idle and is_near and absf(flight.bank) > LEVEL_BANK_DEG
	var warns: bool = is_near
	var is_late: bool = false
	var inward: Vector2 = Vector2.ZERO
	for side: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var corner: Vector2 = area.end if side.x + side.y > 0.0 else area.position
		var distance: float = (corner - place).dot(side)
		var outward: float = over_ground.dot(side)
		var way: float = _way_out(flight, outward, limit)
		warns = warns or distance < way + maxf(outward, 0.0) * EDGE_WARNING_S
		if distance < way:
			is_late = true
			inward -= side
		elif levels_out and distance < flight.bounds.soft_margin:
			inward -= side
	flight.in_warning_zone = warns
	if not is_late and not levels_out:
		return INF
	var error: float = angle_difference(deg_to_rad(flight.heading), deg_to_rad(FlightModel.heading_of(inward)))
	if not is_late and absf(error) < deg_to_rad(90.0 - EDGE_AWAY_DEG):
		return 0.0
	return clampf(error * FlightModel.PUSH_BACK_GAIN, -limit, limit)


## Elevator of a pilot with the ground guard: at least what levels the aircraft off above the floor. The ailerons stay
## free, and on its side or back the aircraft is not pulled anywhere.
func _above_floor(flight: FlightModel, stick: float, limit: float, delta: float) -> float:
	if not flight.guard or _basis.y.y < 0.2:
		return stick
	var climb: float = (flight.floor_ahead(LEVEL_OFF_S + delta) - flight.position.y) / LEVEL_OFF_S
	var missing: float = (climb - flight.vertical_speed) / maxf(flight.speed, 1.0)
	return clampf(maxf(stick, missing * CLIMB_GAIN / maxf(limit, 0.01)), -1.0, 1.0)


## [bank (rad), lift (m/s² along the aircraft's present "up")] for a turn (rad/s) and a climb (share of the climb rate).
## Not a Vector2: its 32 bits would round the flight of the full version differently and change recorded flights.
func _guide(flight: FlightModel, wanted_turn: float, wanted_climb: float, delta: float) -> PackedFloat64Array:
	var limit: float = pull_limit(flight)
	var speed: float = maxf(flight.speed, 1.0)
	var spare: float = clampf((speed / flight.def.min_speed - 0.9) / 0.25, 0.0, 1.0)
	var turn: float = wanted_turn * spare
	var path: float = deg_to_rad(path_pitch(flight))
	var level: float = cos(path)
	var steepest: float = sin(deg_to_rad(STEEPEST_CLIMB_DEG))
	var climb: float = _wanted_climb(flight, wanted_climb, delta)
	# A climb takes speed: below the cruising speed the assistant lowers the nose instead of hanging on the propeller.
	var brisk: float = clampf((speed / flight.def.cruise_speed - CLIMB_SLOWEST) / (1.0 - CLIMB_SLOWEST), 0.0, 1.0)
	var highest: float = minf(lerpf(-0.2, 1.0, spare), lerpf(SHALLOW_CLIMB, 1.0, brisk))
	var slope: float = clampf(climb / speed, -steepest, steepest * highest)
	var bend: float = clampf((asin(slope) - path) * climb_gain, -limit, limit)
	# Lift that turns the path sideways and up; the wings are banked so that it points there.
	var sideways: float = turn * speed * level
	var upwards: float = GRAVITY * level + bend * speed
	var steep: float = deg_to_rad(STEEPEST_BANK_DEG)
	var bank: float = clampf(atan2(sideways, maxf(upwards, GRAVITY * 0.35)), -steep, steep)
	var now: float = deg_to_rad(flight.bank)
	return PackedFloat64Array([bank, sideways * sin(now) + upwards * cos(now)])


## Aileron and elevator (-1 .. 1) for a turn (rad/s) and a climb (share of the climb rate).
func _autopilot(flight: FlightModel, wanted_turn: float, wanted_climb: float, delta: float) -> Vector2:
	var guide: PackedFloat64Array = _guide(flight, wanted_turn, wanted_climb, delta)
	var limit: float = pull_limit(flight)
	var speed: float = maxf(flight.speed, 1.0)
	var level: float = cos(deg_to_rad(path_pitch(flight)))
	var bank: float = guide[0]
	var now: float = deg_to_rad(flight.bank)
	var aileron: float = rad_to_deg(wrapf(bank - now, -PI, PI)) * BANK_GAIN / flight.def.roll_rate
	var pull: float = (guide[1] / maxf(lift_share(flight), 0.3) - GRAVITY * level) / (speed * maxf(limit, 0.01))
	return Vector2(clampf(aileron, -1.0, 1.0), clampf(pull if pull >= 0.0 else pull / PUSH_SHARE, -1.0, 1.0))


## Greatest height that the assistant keeps by itself.
func _assisted_ceiling(flight: FlightModel) -> float:
	return flight.ceiling_height()


## Climb rate the autopilot flies: the stick, a change of the band, or back to the held height; softly limited near the
## lowest and the highest height.
func _wanted_climb(flight: FlightModel, stick: float, delta: float) -> float:
	var climb: float = stick * flight.def.climb_rate
	if flight.is_transitioning():
		climb = clampf(
			(flight.bands.height_of(flight.target_band) - flight.position.y) / LEVEL_OFF_S * 1.5,
			-flight.def.climb_rate,
			flight.def.climb_rate
		)
	elif stick == 0.0:
		if absf(flight.anchor_height - flight.position.y) > HOLD_LOST:
			flight.anchor_height = flight.position.y
		climb = clampf((flight.anchor_height - flight.position.y) * HOLD_GAIN, -HOLD_CLIMB, HOLD_CLIMB)
	else:
		# Where the climb or dive will have ended; never below the sea, which a snapshot could not carry.
		flight.anchor_height = maxf(flight.position.y + flight.vertical_speed * LEVEL_OFF_S * 0.6, 0.0)
	climb = minf(climb, (_assisted_ceiling(flight) - flight.position.y) / LEVEL_OFF_S)
	if flight.guard:
		climb = maxf(climb, (flight.floor_ahead(LEVEL_OFF_S + delta) - flight.position.y) / LEVEL_OFF_S)
	return climb


## With the ground guard the autopilot pulls a diving aircraft out in time, whatever the pilot does. Level flight close
## to the ground is no dive: the pilot keeps the controls there.
func _must_pull_up(flight: FlightModel) -> bool:
	if not flight.guard or flight.vertical_speed >= -RESCUE_SINK:
		return false
	var dive: float = minf(deg_to_rad(path_pitch(flight)), 0.0)
	var radius: float = flight.speed / maxf(pull_limit(flight), 0.01)
	var upright: float = absf(flight.bank) / flight.def.roll_rate
	var needed: float = radius * (1.0 - cos(dive)) - flight.vertical_speed * minf(upright, 1.0) + GROUND_MARGIN
	return flight.position.y - maxf(needed, 0.0) < flight.floor_ahead(LEVEL_OFF_S)


func _choose_band(flight: FlightModel, intent: ControlIntent) -> void:
	if not intent.assist or intent.pitch != 0.0:
		flight.end_transition(false)
		return
	flight.request_band(intent.altitude_request)
	if not flight.is_transitioning():
		return
	var goal: float = flight.bands.height_of(flight.target_band)
	var left: float = absf(goal - flight.position.y)
	var way: float = maxf(absf(goal - flight.anchor_height), 1.0)
	if (
		left <= BAND_REACHED
		or (
			flight.guard and goal <= flight.floor_height() and flight.position.y - flight.floor_height() <= BAND_REACHED
		)
	):
		flight.end_transition(true)
	else:
		flight.band_transition = clampf(1.0 - left / way, flight.band_transition, 0.999)
