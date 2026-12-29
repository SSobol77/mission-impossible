# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Flight physics of a pilot's aircraft as a rigid body with six degrees of freedom (M8-83, docs/17-flight-physics.md).
## Pure logic, no scene tree. The slim version flies it (`AirframeDynamics.create`).
##
## Nothing here turns the aircraft by itself. The stick moves ailerons, elevator and rudder; every part of the airframe
## makes the force of its own flow (own speed, own angle, from the movement and the rotation of the body), and forces
## and moments (r x F) move the body:
##   wing        three segments per side. Beyond the critical angle the flow separates, segment by segment: the lift
##               falls, the drag grows, a wing drops, and with yaw the difference keeps itself going: a spin.
##   tail        tailplane with elevator, fin with rudder, in the downwash of the wing and the slipstream of the
##               propeller.
##   engine      power follows the lever with a lag; thrust falls with the speed. A propeller also makes torque, a
##               twisted slipstream, P-factor and gyroscopic moments.
##   air         density by height, wind (over the ground), gusts near the ground, ground effect.
##
## Three levels of help, all on the same physics and through the same control surfaces:
##   Arcade      `intent.assist`: the autopilot of the base class flies the turns and climbs that the stick asks for and
##               keeps the wing below the critical angle.
##   Assisted    neither flag: the stick asks for an angle of attack and the trim follows the speed; the tabs cancel the
##               torque of the engine a few seconds after a change of power; the feet keep a turn free of slip until the
##               pilot uses the rudder. The wing can stall.
##   Simulation  `intent.by_hand`: the stick moves the elevator, the trim wheel is `intent.trim`, fixed tabs suit
##               cruising power, and the rudder belongs to the pilot.
##
## Axes of the body: +X right, +Y up, -Z ahead; rates in rad/s around them (+X = nose up, -Y = to the right, -Z = roll
## to the right). The complete state is `pack()` plus heading, pitch and bank of the `FlightModel`, which here are those
## of the nose, not of the flight path.
class_name SegmentDynamics
extends AirframeDynamics

const STATE_SIZE: int = 13
const SUBSTEPS: int = 2
## No control surface of any aircraft moves further (rad).
const ELEVATOR_MOST: float = 0.8
## Full power is reached with the stick at this share of its way; beyond it the wing goes over the critical angle.
const BUFFET_STICK: float = 0.9
## Elevator of the full stick, as a multiple of the elevator that trims the critical angle.
const STOP_LOAD: float = 1.5
## Angle of attack at BUFFET_STICK and at full push as shares of the critical angle.
const EDGE_ANGLE: float = 0.9
const PUSH_ANGLE: float = -0.5
## The airframe begins to shake at this share of the critical angle, at first with this strength.
const BUFFET_BEGIN: float = 0.82
const BUFFET_WARNING: float = 0.4
## Highest angle that the autopilot asks for, and the one with which it ends a stall.
const SAFE_ANGLE: float = 0.88
const RECOVERY_ANGLE: float = 0.35
## Slack and stretch of the control cables, s; the travel per second is limited by the airframe.
const CONTROL_LAG_S: float = 0.04
## Room above the ceiling for a zoom climb from the highest speed, m.
const ZOOM_ROOM: float = 700.0
## By hand the stick moves the elevator itself: full stick reaches this share of the critical angle at cruising speed,
## and the trim wheel this much elevator (rad).
const HAND_ANGLE: float = 1.15
const TRIM_TRAVEL: float = 0.09
const TRIM_LAG_S: float = 2.5
## Flow that has separated from a wing half stays away until the angle is this much smaller (share of the critical one).
const HYSTERESIS: float = 0.18
const SEPARATION_LAG_S: float = 0.12
## Coefficients of the separated flow: lift ~ sin 2a, drag ~ sin² a.
const PLATE_LIFT: float = 0.95
const PLATE_DRAG: float = 1.7
const TAIL_LIFT_MOST: float = 1.1
## Drag of the air brake at throttle -1 in multiples of the normal one.
const AIR_BRAKE: float = 3.0
## Extra drag beyond the top speed: compressibility, so that a dive has an end.
const COMPRESSIBILITY: float = 6.0
## Scale height of the density (m).
const DENSITY_HEIGHT: float = 9600.0
## Swirl of the slipstream at the fin and P-factor, per share of the disc loading.
const SWIRL: float = 0.10
const P_FACTOR: float = 0.25
## Moment of inertia of a propeller: share of the aircraft mass x radius².
const PROPELLER_MASS: float = 0.012
## Gusts: speed per m/s of wind, height at which they are half as strong, most.
const GUST_SHARE: float = 0.09
const GUST_HEIGHT: float = 90.0
const GUST_MOST: float = 2.5
const FASTEST_FALL: float = 1.6
const SLOWEST_AIR: float = 0.08
## Feet of the assisted stick against slip.
const SLIP_GAIN: float = 2.5
## Rudder of the autopilot against slip, and against the yaw rate that the turn does not need (s).
const PILOT_SLIP_GAIN: float = 5.0
const YAW_GAIN: float = 0.25
## Share of the angle of attack that the autopilot keeps back while it rolls as fast as it can.
const ROLL_RESERVE: float = 0.15
## Rudder that goes with the aileron against adverse yaw, and elevator that damps angle and pitch rate.
const AILERON_TO_RUDDER: float = 0.45
const ANGLE_GAIN: float = 0.6
const RATE_GAIN: float = 0.25
## Correction of the climb angle as a share of the natural frequency of the pitch: a heavy aircraft answers later.
const CLIMB_SHARE: float = 0.45
## Climb of the autopilot at real scale: speed between the slowest (0) and the cruising one (1), share of the spare
## power it uses, and climb rate for every m/s above that speed.
const CLIMB_SPEED: float = 0.6
const CLIMB_RESERVE: float = 0.9
const CLIMB_PER_SPEED: float = 0.4
const STEEPEST_SINK: float = 0.2


## One set of figures that this aircraft can fly with.
class Fit:
	extends RefCounted
	var def: AircraftDef
	var shape: AirframeDef
	var sizing: AirframeSizing

	func _init(p_def: AircraftDef, p_shape: AirframeDef, p_sizing: AirframeSizing) -> void:
		def = p_def
		shape = p_shape
		sizing = p_sizing


var sizing: AirframeSizing
## The real scale flies now (level "Simulation").
var is_real_scale: bool = false
## For test flights: the real scale in every level, a uniform atmosphere, and an engine that obeys the lever alone.
var always_real_scale: bool = false
var has_uniform_air: bool = false
var has_plain_lever: bool = false
var substeps: int = SUBSTEPS
## Force of the air on the body in the last step, N (right, up, back), without the engine.
var air_force: Vector3 = Vector3.ZERO
## Share of the flow that has separated from the left and the right wing half, 0 .. 1.
var stall_left: float = 0.0
var stall_right: float = 0.0
## Power the engine gives now, share of full power.
var power: float = -1.0
## Angle of attack and slip of the fuselage, rad; for instruments, tests and telemetry.
var attack: float = 0.0
var slip: float = 0.0

## The scale of the game and, with a flight profile, the real one.
var _fits: Array[Fit] = []
## Nothing has been flown since the aircraft was put into the air.
var _is_fresh: bool = true
var _shape: AirframeDef
## Velocity through the air, world axes.
var _air: Vector3 = Vector3.ZERO
## Rates around the axes of the body.
var _rates: Vector3 = Vector3.ZERO
## Aileron (share), elevator (rad, + = nose down) and rudder (share, + = to the right).
var _controls: Vector3 = Vector3.ZERO
var _trimmed_power: float = 0.0
## Heading, pitch, bank and speed as they were written last: a change from outside starts the aircraft anew.
var _written: Vector4 = Vector4(INF, INF, INF, INF)
var _path_turn: Vector3 = Vector3.ZERO
## Fastest change of `_controls`, 1/s, rad/s and 1/s.
var _control_rate: Vector3 = Vector3.ONE
## Travel of the elevator, rad: `x` nose up (negative), `y` nose down.
var _elevator_range: Vector2 = Vector2(-0.5, 0.35)
## Power and elevator of level flight at cruising speed: the fixed trim of `by_hand`.
var _cruise_power: float = 0.0
var _cruise_elevator: float = 0.0
var _hand_travel: float = 0.0
# Values that stay the same within a tick.
var _density: float = AirframeSizing.SEA_LEVEL_DENSITY
var _gust: Vector3 = Vector3.ZERO
var _gust_roll: float = 0.0
var _ground_share: float = 1.0
var _thin: float = 0.0
var _brake: float = 0.0
## Thrust, N.
var _pull: float = 0.0
# Sums of the wing halves within a substep.
var _force_up: float = 0.0
var _force_ahead: float = 0.0
var _roll_moment: float = 0.0
var _yaw_moment: float = 0.0


func _init(def: AircraftDef) -> void:
	_fits.append(Fit.new(def, def.airframe, AirframeSizing.new(def, def.airframe)))
	if def.flight_profile != null:
		var shape: AirframeDef = def.flight_profile.airframe(def.airframe)
		_fits.append(Fit.new(def, shape, AirframeSizing.new(def, shape, def.flight_profile)))
	_choose_fit(false)


## Takes the scale of the game or the real one (docs/17 §8). The motion goes on; only mass, surfaces and engine change.
func _choose_fit(is_real: bool) -> void:
	is_real_scale = is_real and _fits.size() > 1
	var fit: Fit = _fits[int(is_real_scale)]
	sizing = fit.sizing
	_shape = fit.shape
	_measure_travel(fit.def)


func _measure_travel(def: AircraftDef) -> void:
	var rate: float = _shape.control_rate_deg_s
	_control_rate = Vector3(rate / _shape.aileron_deg, deg_to_rad(rate), rate / _shape.rudder_deg)
	_elevator_range = Vector2(-deg_to_rad(_shape.elevator_up_deg), deg_to_rad(_shape.elevator_down_deg))
	var cruise: float = def.cruise_speed
	var stiffness: float = 0.5 * AirframeSizing.SEA_LEVEL_DENSITY * cruise * cruise * sizing.area * sizing.slope
	stiffness *= _shape.static_margin * sizing.chord / sizing.inertia.x
	climb_gain = minf(CLIMB_GAIN, CLIMB_SHARE * sqrt(stiffness))
	var before: float = power
	_cruise_power = sizing.level_drag(cruise) / (sizing.top_thrust * sizing.thrust_shape(_shape, cruise, def.max_speed))
	power = _cruise_power
	_density = AirframeSizing.SEA_LEVEL_DENSITY
	_thin = 0.0
	_pull = sizing.level_drag(cruise)
	if is_real_scale:
		sizing.tail_set = 0.0
		sizing.tail_set = _elevator_for(_angle_for(GRAVITY, cruise), 1.0, cruise, false) * sizing.elevator
		var nose: float = _angle_for(GRAVITY, cruise) - sizing.incidence
		sizing.rudder_tab = _pull * _shape.propeller_radius * P_FACTOR * nose * _shape.propeller_turn
		sizing.rudder_tab /= 0.5 * AirframeSizing.SEA_LEVEL_DENSITY * cruise * cruise
	_cruise_elevator = _elevator_for(_angle_for(GRAVITY, cruise), 1.0, cruise)
	_hand_travel = _cruise_elevator - _elevator_for(sizing.critical * HAND_ANGLE, 1.0, cruise)
	power = before


func reset() -> void:
	super()
	# A new life does not know how the last one was flown.
	if is_real_scale:
		_choose_fit(false)
	_rates = Vector3.ZERO
	_controls = Vector3.ZERO
	stall_left = 0.0
	stall_right = 0.0
	power = -1.0


## Starts in trimmed flight along the present climb of `flight`.
func take_attitude(flight: FlightModel) -> void:
	flight.pitch = rad_to_deg(asin(clampf(flight.vertical_speed / maxf(flight.speed, 1.0), -1.0, 1.0)))
	_basis = basis_of(flight)
	_begin(flight)


func set_motion(flight: FlightModel, motion: FlightMotion) -> void:
	if not can_restore(motion):
		flight.pitch = clampf(motion.pitch, -90.0, 90.0)
		flight.bank = wrapf(motion.bank, -180.0, 180.0)
		_basis = basis_of(flight)
		_begin(flight)
		return
	flight.pitch = clampf(motion.pitch, -90.0, 90.0)
	flight.bank = wrapf(motion.bank, -180.0, 180.0)
	_basis = basis_of(flight)
	var s: PackedFloat32Array = motion.segments
	_air = Vector3(s[0], s[1], s[2])
	_rates = Vector3(s[3], s[4], s[5]).limit_length(TAU * 2.0)
	_controls = Vector3(clampf(s[6], -1.0, 1.0), clampf(s[7], -ELEVATOR_MOST, ELEVATOR_MOST), clampf(s[8], -1.0, 1.0))
	power = clampf(s[9], 0.0, 1.0)
	_trimmed_power = clampf(s[10], 0.0, 1.0)
	stall_left = clampf(s[11], 0.0, 1.0)
	stall_right = clampf(s[12], 0.0, 1.0)
	_limit_air(flight)
	_write(flight)
	_remember(flight)


## True when `motion` has the complete, finite state that this physics needs to go on. Without it `set_motion` begins a
## trimmed flight along the given path.
static func can_restore(motion: FlightMotion) -> bool:
	if motion.segments.size() != STATE_SIZE:
		return false
	for value: float in motion.segments:
		if not is_finite(value):
			return false
	return true


func save_motion(motion: FlightMotion) -> void:
	super(motion)
	motion.segments = pack()


## Everything beside place and attitude that decides how the flight goes on.
func pack() -> PackedFloat32Array:
	return PackedFloat32Array(
		[
			_air.x,
			_air.y,
			_air.z,
			_rates.x,
			_rates.y,
			_rates.z,
			_controls.x,
			_controls.y,
			_controls.z,
			power,
			_trimmed_power,
			stall_left,
			stall_right,
		]
	)


func is_stalled(_flight: FlightModel) -> bool:
	return maxf(stall_left, stall_right) > 0.45


func buffet() -> float:
	var warning: float = smoothstep(BUFFET_BEGIN, 1.0, absf(attack) / sizing.critical) * BUFFET_WARNING
	return clampf(maxf(maxf(stall_left, stall_right) * 2.5, warning), 0.0, 1.0)


func air_over_ground(_flight: FlightModel) -> Vector3:
	return Vector3(_air.x, 0.0, _air.z)


func nose_over_ground(flight: FlightModel) -> Vector3:
	return flight.forward() * cos(deg_to_rad(flight.pitch))


## With nobody but the pilot at the controls no invisible lid may push the nose down: the engine fades out above the
## ceiling, and the aircraft falls back by its weight long before this height (M8-85).
func room_over_ceiling() -> float:
	return super() if SlimBuild.has_flight_aids() else ZOOM_ROOM


func gun_elevation(flight: FlightModel) -> float:
	return deg_to_rad(flight.pitch)


func path_pitch(flight: FlightModel) -> float:
	return rad_to_deg(asin(clampf(flight.vertical_speed / maxf(flight.speed, 1.0), -1.0, 1.0)))


func speed_limits(def: AircraftDef) -> Vector2:
	return Vector2(def.min_speed * SLOWEST_AIR, def.max_speed * FASTEST_FALL)


## Turn of the flight path that the wing can give at this speed.
func pull_limit(flight: FlightModel) -> float:
	return maxf(_most_load(flight.speed) - 1.0, 0.3) * GRAVITY / maxf(flight.speed, 1.0)


func path_turn(_flight: FlightModel) -> Vector3:
	return _path_turn


## Power that holds the cruising speed in level flight, 0 .. 1.
func cruise_power() -> float:
	return _cruise_power


## Propeller or turbine revolutions as a share of the highest, for sound and instruments.
func revolutions() -> float:
	return 0.35 + 0.65 * sqrt(clampf(power, 0.0, 1.0))


## Chooses the scale of the next step. An aircraft that has not flown yet is trimmed again for it.
func prepare(flight: FlightModel, is_by_hand: bool = false) -> void:
	var is_real: bool = always_real_scale or is_by_hand
	if is_real == is_real_scale or _fits.size() < 2:
		return
	_choose_fit(is_real)
	if _is_fresh:
		power = -1.0
		take_attitude(flight)


func step(flight: FlightModel, intent: ControlIntent, delta: float) -> void:
	if _written != Vector4(flight.heading, flight.pitch, flight.bank, flight.speed):
		_basis = basis_of(flight)
		_begin(flight)
	# Without the helpers the hands fly the turns of the game (M8-85); with them the level Simulation has the real scale.
	prepare(flight, intent.by_hand and not intent.assist and SlimBuild.has_flight_aids())
	_is_fresh = false
	_choose_band(flight, intent)
	_feel_air(flight)
	# From the state, not from the last tick: a restored flight has to steer the same way.
	_measure((_air - _gust) * _basis)
	var wanted: Vector3 = _controls_for(flight, intent, delta)
	var lever: float = _power_for(flight, intent.assist)
	_brake = 0.0 if is_real_scale else AIR_BRAKE * maxf(-flight.throttle, 0.0)
	var tabs: float = _cruise_power if intent.by_hand and not intent.assist else INF
	var h: float = delta / substeps
	var follow: float = 1.0 - exp(-h / CONTROL_LAG_S)
	var spool: float = 1.0 - exp(-h / _shape.spool_time)
	var trim: float = 1.0 - exp(-h / TRIM_LAG_S)
	for i: int in substeps:
		var most: Vector3 = _control_rate * h
		_controls += ((wanted - _controls) * follow).clamp(-most, most)
		power = lerpf(power, lever, spool)
		_trimmed_power = lerpf(_trimmed_power, tabs if is_finite(tabs) else power, trim)
		_move_body(flight, h)
	_limit_air(flight)
	roll_rate = rad_to_deg(-_rates.z)
	pull_rate = _rates.x
	_count_figures(_rates.x * delta, delta)
	_write(flight)
	_move(flight, delta)
	_remember(flight)


## Trimmed flight along the nose with the present speed.
func _begin(flight: FlightModel) -> void:
	_is_fresh = true
	_air = -_basis.z * flight.speed
	_rates = Vector3.ZERO
	stall_left = 0.0
	stall_right = 0.0
	if power < 0.0 or is_inf(_written.x):
		power = _lever_power(flight, 0.0)
	_feel_air(flight)
	# The nose stands above the path by the angle that carries the aircraft.
	var level: float = sqrt(maxf(1.0 - _basis.z.y * _basis.z.y, 0.0))
	var angle: float = _angle_for(level * GRAVITY, flight.speed) - sizing.incidence
	_basis = (Basis(_basis.x.normalized(), angle) * _basis).orthonormalized()
	_trimmed_power = power
	_controls = Vector3(0.0, _elevator_for(angle + sizing.incidence, level, flight.speed), 0.0)
	_write(flight)
	_remember(flight)


func _remember(flight: FlightModel) -> void:
	_written = Vector4(flight.heading, flight.pitch, flight.bank, flight.speed)


# ---- Air ----------------------------------------------------------------------------------------------------------


## Density, ground effect and gusts at the place of the aircraft. The gusts are a frozen field that the wind carries:
## they depend on the place only, so replays and both sides of a duel feel the same ones.
func _feel_air(flight: FlightModel) -> void:
	var place: Vector3 = flight.position
	_density = AirframeSizing.SEA_LEVEL_DENSITY
	if not has_uniform_air:
		_density *= exp(-maxf(place.y, 0.0) / DENSITY_HEIGHT)
	_thin = clampf((place.y - flight.ceiling_height()) / OVER_CEILING, 0.0, 1.0)
	_pull = _full_thrust(flight, flight.speed) * power * (1.0 - _thin)
	var above: float = maxf(place.y - flight.surface_at(place.x, place.z) + FlightModel.BELLY, 0.5)
	var near: float = 16.0 * above / _shape.span
	_ground_share = near * near / (1.0 + near * near)
	var strength: float = minf(flight.wind.length() * GUST_SHARE, GUST_MOST) * GUST_HEIGHT / (GUST_HEIGHT + above)
	_gust = Vector3.ZERO
	_gust_roll = 0.0
	if strength < 0.01 or has_uniform_air:
		return
	var a: float = place.x * 0.021 + place.z * 0.013
	var b: float = place.z * 0.019 - place.x * 0.011 + place.y * 0.017
	_gust = (
		Vector3(
			sin(a) + 0.6 * sin(b * 2.7 + 1.0), sin(b + 2.0) + 0.7 * sin(a * 3.1), sin(a * 1.3 + b) + 0.6 * sin(b * 2.3)
		)
		* strength
	)
	_gust_roll = (sin(a * 2.9 + 0.7) + 0.7 * sin(b * 3.7)) * strength / _shape.span


# ---- Pilot ---------------------------------------------------------------------------------------------------------


## Aileron, elevator and rudder that pilot or autopilot want now.
func _controls_for(flight: FlightModel, intent: ControlIntent, delta: float) -> Vector3:
	var stick: Vector2 = Vector2(clampf(intent.steer.x, -1.0, 1.0), clampf(intent.pitch, -1.0, 1.0))
	var feet: float = clampf(intent.yaw, -1.0, 1.0)
	var is_alone: bool = intent.by_hand and not intent.assist
	var is_rescue: bool = not is_alone and _must_pull_up(flight)
	var limit: float = pull_limit(flight)
	var is_idle: bool = stick.is_zero_approx() and is_zero_approx(feet)
	# Also gives the warning, which a pilot who flies by hand gets without being turned back.
	var turn_back: float = _turn_at_edge(flight, limit, is_idle)
	if is_alone:
		turn_back = INF
	is_automatic = intent.assist or is_rescue or is_finite(turn_back)
	if is_automatic:
		var climb: float = 1.0 if is_rescue else (stick.y if intent.assist else 0.0)
		var turn: float = turn_back if is_finite(turn_back) else 0.0
		if intent.assist:
			var most: float = deg_to_rad(flight.def.turn_rate_limit(flight.speed))
			if is_real_scale:
				# The steepest level turn that keeps the wing below the critical angle.
				var load_now: float = maxf(_most_load(flight.speed) / EDGE_ANGLE * SAFE_ANGLE, 1.05)
				most = sqrt(load_now * load_now - 1.0) * GRAVITY / maxf(flight.speed, 1.0)
			turn = deg_to_rad(flight.blend_push_back(stick.x * rad_to_deg(most), rad_to_deg(most)))
		return _fly_automatically(flight, turn, climb, feet, delta)
	if not flight.is_transitioning():
		flight.anchor_height = flight.position.y
	if not is_alone:
		stick.y = _above_floor(flight, stick.y, limit, delta)
	var hand: float = _hand(flight.speed)
	var aileron: float = stick.x * hand
	if intent.by_hand:
		if is_real_scale:
			var stop: float = _elevator_range.x if stick.y > 0.0 else _elevator_range.y
			var way: float = lerpf(1.0, absf(stick.y), sizing.elevator_gearing) * absf(stick.y)
			var along: float = lerpf(_cruise_elevator, stop, way) - intent.trim * TRIM_TRAVEL
			return Vector3(stick.x, clampf(along, _elevator_range.x, _elevator_range.y), feet)
		var travel: float = stick.y * _hand_travel * hand * hand + intent.trim * TRIM_TRAVEL
		var elevator: float = clampf(_cruise_elevator - travel, _elevator_range.x, _elevator_range.y)
		return Vector3(aileron, elevator, feet * hand)
	var level: float = cos(deg_to_rad(path_pitch(flight)))
	var rest: float = _angle_for(level * GRAVITY, flight.speed)
	var angle: float = _angle_of_stick(stick.y, rest, flight.speed)
	var follow: float = clampf(slip * SLIP_GAIN + stick.x * AILERON_TO_RUDDER, -1.0, 1.0) * (1.0 - absf(feet))
	if is_stalled(flight):
		follow = 0.0
	var elevator: float = _elevator_for(angle, level, flight.speed)
	# The last tenth of the stick moves the elevator to its stop: that holds a stall and a spin.
	var stop: float = _elevator_for(sizing.critical, level, maxf(flight.speed, sizing.corner_speed))
	elevator = lerpf(elevator, minf(stop * STOP_LOAD * hand * hand, elevator), _over(stick.y))
	return Vector3(aileron, elevator, (feet + follow) * hand)


## Travel of the controls that the hand can hold against the pressure of the air: full up to the corner speed.
func _hand(speed: float) -> float:
	if is_real_scale:
		return 1.0
	return minf(sizing.corner_speed * _shape.hand_speed_share / maxf(speed, 1.0), 1.0)


## Angle of attack (rad, from zero lift) that the stick asks for; 0 = trimmed flight.
func _angle_of_stick(stick: float, rest: float, speed: float) -> float:
	var hand: float = _hand(speed)
	var critical: float = sizing.critical * hand * hand
	var edge: float = maxf(critical * EDGE_ANGLE, rest)
	if stick < 0.0:
		return lerpf(rest, critical * PUSH_ANGLE, -stick)
	return lerpf(rest, edge, minf(stick / BUFFET_STICK, 1.0))


## Way of the stick behind the edge of the buffet, 0 .. 1.
static func _over(stick: float) -> float:
	return clampf((stick - BUFFET_STICK) / (1.0 - BUFFET_STICK), 0.0, 1.0)


## Angle that gives this lift (m/s²) at `speed`, never beyond the critical one. The raised nose lets the engine carry
## a part: small, but without it a slow aircraft climbs away with the hands off.
func _angle_for(lift: float, speed: float) -> float:
	var q: float = 0.5 * _density * maxf(speed * speed, 1.0) * sizing.area * (1.0 - 0.6 * _thin)
	# The tail carries the share that balances the wing.
	q *= 1.0 + sizing.wing_ahead / _shape.tail_arm
	var angle: float = (lift * sizing.mass + _pull * sizing.incidence) / (q * sizing.slope + _pull)
	return clampf(angle, -sizing.critical * 0.6, sizing.critical * 0.9)


func _most_load(speed: float) -> float:
	var hand: float = _hand(speed)
	var share: float = speed / sizing.corner_speed * hand
	return sizing.load_limit * share * share * EDGE_ANGLE


## Elevator that balances wing and tail at this angle of attack, with the damping of the pitch rate that goes with the
## lift. `level` = share of the weight that acts against the lift.
func _elevator_for(angle: float, level: float, speed: float, has_stops: bool = true) -> float:
	var v: float = maxf(speed, 5.0)
	var tail_speed: float = v + _slipstream(v) * _shape.slipstream_share
	var turn: float = _turn_of_lift(angle, level, speed)
	var needed: float = (
		sizing.area
		* sizing.slope
		* angle
		* sizing.wing_ahead
		* v
		* v
		/ (sizing.tail_lift * _shape.tail_arm * tail_speed * tail_speed)
	)
	var found: float = ((angle - sizing.incidence) * v + turn * _shape.tail_arm) / tail_speed
	found += sizing.incidence + sizing.tail_set - angle * AirframeSizing.DOWNWASH
	var wanted: float = (needed - found) / sizing.elevator
	return clampf(wanted, _elevator_range.x, _elevator_range.y) if has_stops else wanted


## The autopilot on the real controls. It keeps the wing below the critical angle; when the flow has separated it lets
## the nose fall, keeps the ailerons still and stops the rotation with the rudder.
func _fly_automatically(flight: FlightModel, turn: float, climb: float, feet: float, delta: float) -> Vector3:
	var speed: float = flight.speed
	var level: float = cos(deg_to_rad(path_pitch(flight)))
	var guide: PackedFloat64Array = _guide(flight, turn, climb, delta)
	if is_stalled(flight):
		var stop: float = clampf(_rates.y * 2.0, -1.0, 1.0)
		return Vector3(0.0, _elevator_for(sizing.critical * RECOVERY_ANGLE, level, speed), stop)
	var error: float = wrapf(guide[0] - deg_to_rad(flight.bank), -PI, PI)
	# Rolling at the critical angle stalls the wing with the lowered aileron: the harder it pulls, the gentler it rolls.
	var strain: float = clampf(attack / sizing.critical, 0.0, 1.0)
	var most: float = lerpf(1.0, 0.45, smoothstep(0.75, 1.0, strain))
	var aileron: float = clampf(rad_to_deg(error) * BANK_GAIN / flight.def.roll_rate, -most, most) * _hand(speed)
	var hand: float = _hand(speed)
	# A fast roll adds to the angle of the wing that goes down.
	var rolling: float = clampf(absf(_rates.z) / deg_to_rad(flight.def.roll_rate), 0.0, 1.0)
	var highest: float = SAFE_ANGLE - ROLL_RESERVE * rolling
	var angle: float = clampf(
		_angle_for(guide[1], speed), sizing.critical * PUSH_ANGLE * hand * hand, sizing.critical * highest * hand * hand
	)
	# In a bank the weight holds less against the lift, so the nose turns faster and the tail has more to do.
	var upright: float = _upright(level)
	var turn_up: float = _turn_of_lift(angle, upright, speed)
	var elevator: float = _elevator_for(angle, upright, speed)
	elevator += (attack - angle) * ANGLE_GAIN + (_rates.x - turn_up) * RATE_GAIN
	var astray: float = _rates.y + turn * _basis.y.y
	var rudder: float = clampf(
		slip * PILOT_SLIP_GAIN + astray * YAW_GAIN + aileron * AILERON_TO_RUDDER + feet, -1.0, 1.0
	)
	return Vector3(aileron, clampf(elevator, _elevator_range.x, _elevator_range.y), rudder * hand)


## At real scale a climb costs what the engine has left over: the autopilot takes no more, and gives height for speed
## when the aircraft gets slower than its climbing speed. It dives gently, because the pull-out needs much height.
func _wanted_climb(flight: FlightModel, stick: float, delta: float) -> float:
	var climb: float = super(flight, stick, delta)
	if not is_real_scale:
		return climb
	if climb <= 0.0:
		return maxf(climb, -flight.speed * STEEPEST_SINK)
	var speed: float = maxf(flight.speed, 1.0)
	var spare: float = _full_thrust(flight, speed) - sizing.level_drag(speed)
	var best: float = lerpf(flight.def.min_speed, flight.def.cruise_speed, CLIMB_SPEED)
	var most: float = spare * speed / (sizing.mass * GRAVITY) * CLIMB_RESERVE + (speed - best) * CLIMB_PER_SPEED
	return minf(climb, maxf(most, 0.0))


## Share of the weight that acts against the lift: 1 in level flight, 0 on edge, negative upside down. `level` = cosine
## of the climb angle. The nose stands higher than the path in slow flight, so the bank is measured without the pitch.
func _upright(level: float) -> float:
	var across: float = Vector2(_basis.x.y, _basis.y.y).length()
	return level * _basis.y.y / across if across > 0.05 else 0.0


## Pitch rate (rad/s) that goes with the lift at this angle of attack.
func _turn_of_lift(angle: float, level: float, speed: float) -> float:
	var v: float = maxf(speed, 5.0)
	var lift: float = 0.5 * _density * v * v * sizing.area * sizing.slope * angle / sizing.mass
	lift *= 1.0 + sizing.wing_ahead / _shape.tail_arm
	lift += _pull * (angle - sizing.incidence) / sizing.mass
	return clampf((lift - level * GRAVITY) / v, -2.0, 2.0)


# ---- Engine --------------------------------------------------------------------------------------------------------


## Power (0 .. 1) that holds the speed of this lever position in level flight.
func _lever_power(flight: FlightModel, lever: float) -> float:
	var def: AircraftDef = flight.def
	if is_real_scale:
		# Idle, the power of cruising flight, full power; the speed follows from the flight.
		return lerpf(_cruise_power, 1.0 if lever > 0.0 else 0.0, absf(lever))
	var target: float = lerpf(def.cruise_speed, def.max_speed if lever > 0.0 else def.min_speed, absf(lever))
	var drag: float = sizing.level_drag(target)
	if lever < 0.0:
		drag += (
			0.5
			* AirframeSizing.SEA_LEVEL_DENSITY
			* target
			* target
			* sizing.area
			* sizing.parasite
			* AIR_BRAKE
			* -lever
		)
	return clampf(drag / _full_thrust(flight, target), 0.0, 1.0)


func _full_thrust(flight: FlightModel, speed: float) -> float:
	var thrust: float = sizing.top_thrust * sizing.thrust_shape(_shape, speed, flight.def.max_speed)
	return thrust * _density / AirframeSizing.SEA_LEVEL_DENSITY if is_real_scale else thrust


func _power_for(flight: FlightModel, automatic: bool) -> float:
	var lever: float = flight.throttle
	var set_power: float = _lever_power(flight, lever)
	if not automatic or has_plain_lever:
		return set_power
	# The assistant holds the chosen speed in turns and climbs as long as the engine has power left.
	var def: AircraftDef = flight.def
	var target: float = lerpf(def.cruise_speed, def.max_speed if lever > 0.0 else def.min_speed, absf(lever))
	var missing: float = GRAVITY * flight.vertical_speed / maxf(flight.speed, 1.0) + (target - flight.speed) * 1.5
	var pressure: float = 0.5 * _density * flight.speed * flight.speed * sizing.area
	var lift: float = sizing.slope * attack
	var drag: float = pressure * (sizing.parasite * (1.0 + _brake) + sizing.induced * lift * lift)
	return clampf((drag + missing * sizing.mass) / _full_thrust(flight, flight.speed), 0.0, 1.0)


## Speed that the propeller adds to the flow at the tail (momentum theory, fully developed), m/s.
func _slipstream(speed: float) -> float:
	if _shape.engine == AirframeDef.EngineKind.JET:
		return 0.0
	var disc: float = PI * _shape.propeller_radius * _shape.propeller_radius
	var loading: float = sizing.top_thrust * power / (0.5 * _density * disc)
	return sqrt(speed * speed + maxf(loading, 0.0)) - speed


# ---- Forces and moments ---------------------------------------------------------------------------------------------


func _move_body(flight: FlightModel, h: float) -> void:
	var flow: Vector3 = (_air - _gust) * _basis
	var ahead: float = -flow.z
	var speed: float = maxf(flow.length(), 0.5)
	_measure(flow)
	var lifting: float = 1.0 - 0.6 * _thin
	var pressure: float = 0.5 * _density * lifting
	var full: float = _full_thrust(flight, speed)
	var thrust: float = full * power * (1.0 - _thin)
	var wash: float = _slipstream(speed)

	# Wing.
	_force_up = 0.0
	_force_ahead = 0.0
	_roll_moment = 0.0
	_yaw_moment = 0.0
	stall_left = _wing_half(-1.0, flow, pressure, stall_left, h)
	stall_right = _wing_half(1.0, flow, pressure, stall_right, h)
	var force: Vector3 = Vector3(0.0, _force_up, -_force_ahead)
	var moment: Vector3 = Vector3(_force_up * sizing.wing_ahead, _yaw_moment, _roll_moment)

	# Tail in the slipstream. The dead air behind a separated wing takes away part of the fin.
	var tail_ahead: float = ahead + wash * _shape.slipstream_share
	var arm: float = _shape.tail_arm
	var separated: float = maxf(stall_left, stall_right)
	var tail_up: float = flow.y - _rates.x * arm
	var tail_angle: float = atan2(-tail_up, maxf(tail_ahead, 0.5)) - AirframeSizing.DOWNWASH * _attached(attack)
	var tail_flow: float = tail_ahead * tail_ahead + tail_up * tail_up
	tail_angle += sizing.incidence + sizing.tail_set + _controls.y * sizing.elevator
	var tail_lift: float = clampf(AirframeSizing.TAIL_SLOPE * tail_angle, -TAIL_LIFT_MOST, TAIL_LIFT_MOST)
	tail_lift *= pressure * tail_flow * sizing.tail_lift / AirframeSizing.TAIL_SLOPE
	force.y += tail_lift
	moment.x -= tail_lift * arm

	var disc_share: float = thrust / maxf(sizing.top_thrust, 1.0)
	var trimmed: float = full * _trimmed_power * (1.0 - _thin) / maxf(sizing.top_thrust, 1.0)
	var twist: float = _shape.propeller_turn * SWIRL * (disc_share - trimmed) * wash / maxf(speed + wash, 1.0)
	var fin_side: float = flow.x + _rates.y * arm
	var fin_angle: float = atan2(fin_side, maxf(tail_ahead, 0.5)) + _controls.z * sizing.rudder - twist
	var fin_lift: float = clampf(AirframeSizing.FIN_SLOPE * fin_angle, -TAIL_LIFT_MOST, TAIL_LIFT_MOST)
	fin_lift *= (
		pressure * (tail_ahead * tail_ahead + fin_side * fin_side) * sizing.fin_lift / AirframeSizing.FIN_SLOPE
	)
	fin_lift *= 1.0 - 0.45 * separated
	force.x -= fin_lift
	moment.y -= fin_lift * arm
	moment.z += fin_lift * arm * 0.12

	# Fuselage: drag along the flow, side force and a moment that would turn it across.
	var over: float = maxf(speed / flight.def.max_speed - 1.1, 0.0)
	var drag: float = pressure * sizing.area * sizing.parasite * (1.0 + _brake + COMPRESSIBILITY * over) * speed
	force -= flow * drag
	var side: float = pressure * speed * flow.x * sizing.body_side
	force.x -= side
	moment.y += side * sizing.body_turn

	# Engine.
	air_force = force
	force.z -= thrust
	if _shape.propeller_turn != 0:
		var turns: float = _shape.propeller_rpm / 60.0 * TAU * revolutions()
		var torque: float = (thrust - full * _trimmed_power * (1.0 - _thin)) * sizing.propeller_shape(speed) / turns
		moment.z += torque * _shape.propeller_turn
		moment.y += (thrust * _shape.propeller_radius * P_FACTOR * (attack - sizing.incidence) * _shape.propeller_turn)
		var spin: float = (
			sizing.mass
			* PROPELLER_MASS
			* _shape.propeller_radius
			* _shape.propeller_radius
			* turns
			* _shape.propeller_turn
		)
		moment.y -= sizing.rudder_tab * pressure * speed * speed
		# -(rates x spin axis): a nose going up is pushed sideways and the other way round.
		moment.x += _rates.y * spin
		moment.y -= _rates.x * spin

	# Rigid body: semi-implicit Euler, Euler's equations with a diagonal tensor of inertia.
	var inertia: Vector3 = sizing.inertia
	var momentum: Vector3 = inertia * _rates
	_rates += (moment - _rates.cross(momentum)) / inertia * h
	var pull: Vector3 = _basis * force / sizing.mass
	load_factor = force.y / (sizing.mass * GRAVITY)
	pull.y -= GRAVITY
	_path_turn = _air.cross(pull) / maxf(_air.length_squared(), 25.0)
	_air += pull * h
	var angle: float = _rates.length() * h
	if angle > 1e-9:
		_basis = (_basis * Basis(_rates.normalized(), angle)).orthonormalized()


## Angle of attack and slip in this flow (axes of the body).
func _measure(flow: Vector3) -> void:
	attack = atan2(-flow.y, -flow.z) + sizing.incidence
	slip = atan2(flow.x, maxf(absf(flow.z), 0.5))


## Adds the forces of the wing on `side` (-1 left, +1 right) and returns the share of its flow that has separated.
func _wing_half(side: float, flow: Vector3, pressure: float, separated: float, h: float) -> float:
	var reach: float = _shape.span * 0.5 * side
	var half_area: float = sizing.area * 0.5
	var ahead: float = -flow.z
	var bent: float = sizing.incidence + deg_to_rad(_shape.dihedral_deg) * side * flow.x / maxf(absf(ahead), 5.0)
	var washout: float = deg_to_rad(_shape.washout_deg)
	var shift: float = sizing.critical * HYSTERESIS * separated
	var began: float = sizing.begin - shift
	var ended: float = sizing.end - shift
	var induced: float = sizing.induced * _ground_share
	var sum: float = 0.0
	for i: int in AirframeSizing.STATIONS.size():
		var width: float = AirframeSizing.WIDTHS[i]
		var y: float = AirframeSizing.STATIONS[i] * reach
		# Velocity of this segment: that of the body plus rates x r.
		var u: float = ahead + _rates.y * y
		var w: float = flow.y + (_rates.z + _gust_roll) * y
		var angle: float = atan2(-w, u) + bent - washout * (AirframeSizing.STATIONS[i] - AirframeSizing.MEAN_STATION)
		if i >= AirframeSizing.FIRST_AILERON:
			angle -= _controls.x * sizing.aileron * side
		angle = wrapf(angle, -PI, PI)
		var loose: float = smoothstep(began, ended, absf(angle))
		sum += width * loose
		var sine: float = sin(angle)
		var lift: float = lerpf(sizing.slope * clampf(angle, -0.6, 0.6), PLATE_LIFT * 2.0 * sine * cos(angle), loose)
		var drag: float = lerpf(induced * lift * lift, PLATE_DRAG * sine * sine, loose)
		var fast: float = sqrt(u * u + w * w)
		var share: float = pressure * half_area * width * fast
		var up: float = share * (lift * u - drag * w)
		var forth: float = share * (-lift * w - drag * u)
		_force_up += up
		_force_ahead += forth
		_roll_moment += up * y
		_yaw_moment += forth * y
	return lerpf(separated, sum, 1.0 - exp(-h / SEPARATION_LAG_S))


## Angle of the wing that still makes downwash.
func _attached(angle: float) -> float:
	return clampf(angle, -sizing.critical, sizing.critical) * (1.0 - maxf(stall_left, stall_right))


# ---- State ---------------------------------------------------------------------------------------------------------


func _limit_air(flight: FlightModel) -> void:
	if not _air.is_finite() or not _rates.is_finite():
		push_error("SegmentDynamics: state is not finite, restarted")
		_air = -_basis.z * flight.def.cruise_speed
		_rates = Vector3.ZERO
	var limits: Vector2 = speed_limits(flight.def)
	var speed: float = _air.length()
	if speed < limits.x:
		_air = (_air / speed if speed > 0.01 else Vector3.DOWN) * limits.x
	elif speed > limits.y:
		_air *= limits.y / speed
	_rates = _rates.limit_length(TAU * 2.0)


func _write(flight: FlightModel) -> void:
	var nose: Vector3 = -_basis.z
	var up: Vector3 = _basis.y
	var flat: Vector2 = Vector2(nose.x, nose.z)
	flight.pitch = rad_to_deg(asin(clampf(nose.y, -1.0, 1.0)))
	if flat.length_squared() > 1e-8:
		flight.heading = FlightModel.heading_of(flat)
		flight.bank = rad_to_deg(atan2(-_basis.x.y, up.y))
	else:
		flight.heading = FlightModel.heading_of(Vector2(up.x, up.z) * -signf(nose.y))
		flight.bank = 0.0
	var limits: Vector2 = speed_limits(flight.def)
	flight.speed = clampf(_air.length(), limits.x, limits.y)
	flight.vertical_speed = _air.y
	var most: float = flight.def.turn_rate_limit(flight.speed)
	flight.turn_rate = clampf(rad_to_deg(-_path_turn.y), -most, most)


## The ground or the ceiling stopped the climb or the descent: the path is bent and the nose goes with it.
func _bend(flight: FlightModel, climb: float) -> void:
	var before: Vector3 = _air.normalized()
	var flat: Vector2 = Vector2(_air.x, _air.z)
	var speed: float = maxf(_air.length(), 1.0)
	climb = clampf(climb, -speed, speed)
	var along: float = sqrt(maxf(speed * speed - climb * climb, 0.0))
	flat = (
		flat.normalized() * along
		if flat.length_squared() > 1e-6
		else Vector2(flight.forward().x, flight.forward().z) * along
	)
	_air = Vector3(flat.x, climb, flat.y)
	var after: Vector3 = _air.normalized()
	if before.dot(after) > -0.99:
		_basis = (Basis(Quaternion(before, after)) * _basis).orthonormalized()
	_rates.x = 0.0
	_write(flight)
