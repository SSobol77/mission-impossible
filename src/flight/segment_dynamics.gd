# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Flight physics of a pilot's aircraft as a rigid body with six degrees of freedom (M8-83, docs/17-flight-physics.md).
## Pure logic, no scene tree. The slim version flies it (`AirframeDynamics.create`).
##
## Nothing here turns the aircraft by itself. The stick moves ailerons, elevator and rudder; every part of the airframe
## makes the force of its own flow (own speed, own angle, from the movement and the rotation of the body), and forces
## and moments (r x F) move the body:
##   wing        three segments per side; behind the critical angle the flow separates segment by segment (stall, spin)
##   tail        tailplane with elevator, fin with rudder, in downwash and slipstream
##   engine      `PowerPlant`: revolutions, thrust, torque, slipstream, P-factor, gyroscopic moments, on and off
##   air         density by height (`HighAir`), wind, gusts near the ground, ground effect
##
## The aircraft has the scale of a real one of its size (docs/17 §8): mass, inertia and coefficients of its
## `FlightProfileDef`. The fast turns of the arcade flight do not exist here (owner's decision of 2026-12-29, M8-86).
##
## Levels of help (docs/17 §4): `intent.by_hand` = the stick moves the surfaces themselves, the only level while
## `SlimBuild.has_flight_aids()` is false; neither flag = the stick asks for an angle of attack; `intent.assist` = the
## base class flies turns and climbs. The `Autopilot` (M8-89) is none of them and flies alone.
##
## Axes of the body: +X right, +Y up, -Z ahead; rates in rad/s around them (+X = nose up, -Y = to the right, -Z = roll
## to the right). The complete state is `pack()` plus heading, pitch and bank of the `FlightModel`, which here are those
## of the nose, not of the flight path.
class_name SegmentDynamics
extends AirframeDynamics

const STATE_SIZE: int = 17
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
## Elevator that the whole way of the trim wheel moves, rad.
const TRIM_TRAVEL: float = 0.09
## Way of the lift to the back in a separated flow, as a share of the chord.
const STALL_SHIFT: float = 0.1
## Drag of the fuselage and the fin against a yawing motion with the air from below.
const FLAT_DAMPING: float = 0.7
## Largest flow across the propeller that still changes the forces of its blades, as a share of the flow through it.
const CROSS_FLOW: float = 0.36
## Share of the half span behind the propeller disc whose lift the slipstream raises: the fuselage hides the rest.
const BLOWN_WING: float = 0.7
## Speed of the glide with the engine off and the hands off, as a share of the cruising speed. The thrust line of the
## engine is set so (down thrust): without it the loss of the slipstream lets the nose fall and the aircraft gets faster
## than under power.
const GLIDE_SPEED: float = 0.89
## Highest thrust line above the centre of gravity that an airframe can have, m.
const HIGHEST_LINE: float = 0.8
## The same for a jet, whose engine lies in the fuselage.
const HIGHEST_LINE_JET: float = 0.2
## Multiple of the cruising thrust at which the propeller bends the flow so much that its lift takes away LINE_LOSS of
## the down thrust: full power raises the nose.
const LINE_FADE: float = 2.5
const LINE_LOSS: float = 0.5
## Lift in that glide as a share of the weight.
const GLIDE_LOAD: float = 0.98
## Share of torque, P-factor, swirl and gyroscopic moment of the propeller that reaches the airframe. With all of it an
## aircraft leaves the axis of a loop by more than 90 degrees unless the pilot corrects with the rudder all the time;
## simulators have a switch for it. Owner's wish of 2026-12-30: a loop flown with the stick alone stays on its axis.
const SIDE_EFFECTS: float = 0.04
const TAIL_LIFT_MOST: float = 1.1
## Extra drag beyond the top speed: compressibility, so that a dive has an end.
const COMPRESSIBILITY: float = 6.0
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
## Lowest lever of the autopilot, 0 .. 1.
const IDLE_LEVER: float = 0.03
## Way of its lever ahead of the engine: with the lag of the throttle about 0.4 of the whole way per second.
const LEVER_WAY: float = 0.05
const CLIMB_PER_SPEED: float = 0.4
const STEEPEST_SINK: float = 0.2
## Aileron with which its effect at this moment is measured.
const AILERON_STEP: float = 0.05

var sizing: AirframeSizing
## Engines and propellers.
var plant: PowerPlant
var autopilot: Autopilot = Autopilot.new()
## For test flights: a uniform atmosphere, and an engine that obeys the lever alone.
var has_uniform_air: bool = false
var has_plain_lever: bool = false
## For test flights: the bare airframe, whose tailplane stays trimmed for cruising flight.
var has_fixed_trim: bool = false
var substeps: int = SUBSTEPS
## Force of the air on the body in the last step, N (right, up, back), without the engine.
var air_force: Vector3 = Vector3.ZERO
## Share of the flow that has separated from the left and the right wing half, 0 .. 1.
var stall_left: float = 0.0
var stall_right: float = 0.0
## Lever of the engine with its lag, 0 .. 1.
var power: float:
	get:
		return plant.power
## Angle of attack and slip of the fuselage, rad; for instruments, tests and telemetry.
var attack: float = 0.0
var slip: float = 0.0

var _shape: AirframeDef
## Velocity through the air, world axes.
var _air: Vector3 = Vector3.ZERO
## Rates around the axes of the body.
var _rates: Vector3 = Vector3.ZERO
## Aileron (share), elevator (rad, + = nose down) and rudder (share, + = to the right).
var _controls: Vector3 = Vector3.ZERO
## Heading, pitch, bank and speed as they were written last: a change from outside starts the aircraft anew.
var _written: Vector4 = Vector4(INF, INF, INF, INF)
var _path_turn: Vector3 = Vector3.ZERO
## Way of a roll with the ailerons alone (M8-93).
var _roll: RollPath = RollPath.new()
## Attitude that stays when the stick is let go (M8-103).
var _hold: AttitudeHold = AttitudeHold.new()
## Fastest change of `_controls`, 1/s, rad/s and 1/s.
var _control_rate: Vector3 = Vector3.ONE
## Travel of the elevator, rad: `x` nose up (negative), `y` nose down.
var _elevator_range: Vector2 = Vector2(-0.5, 0.35)
## Lever and elevator of level flight at cruising speed: where the lever and the stick rest.
var _cruise_power: float = 0.0
## Share of the wing in the slipstream, height of the thrust line above the centre of gravity (m) and the thrust (N) up
## to which it counts in full (LINE_FADE).
var _blown: float = 0.0
var _thrust_line: float = 0.0
var _line_thrust: float = 0.0
## Slipstream (m/s) in cruising flight.
var _cruise_wash: float = 0.0
var _cruise_elevator: float = 0.0
# Values that stay the same within a tick.
var _density: float = AirframeSizing.SEA_LEVEL_DENSITY
var _gust: Vector3 = Vector3.ZERO
var _gust_roll: float = 0.0
var _ground_share: float = 1.0
## `HighAir`: how much faster the same pressure is here, and how far the climb has come to its end (0 .. 1).
var _stretch: float = 1.0
var _fade: float = 0.0
## Speeds, power and ceiling by height of this type.
var _high: HighAir
var _over_speed: float = 0.0
var _aid: ClimbAid = ClimbAid.new()  # unseen help in a climb (M8-102)
## Speed up to which the hand holds full travel, m/s.
var _firm_speed: float = 100.0
## The engine has been trimmed for a flight.
var _has_flown: bool = false
# Force and moment on the body within a substep.
var _wing: WingForces
var _force: Vector3 = Vector3.ZERO
var _moment: Vector3 = Vector3.ZERO


func _init(def: AircraftDef) -> void:
	_shape = def.flight_profile.airframe(def.airframe)
	sizing = AirframeSizing.new(def, _shape, def.flight_profile)
	_wing = WingForces.new(sizing, _shape)
	plant = PowerPlant.new(_shape, sizing, def.cruise_speed, def.max_speed)
	_firm_speed = def.max_speed * 1.1
	_high = HighAir.of(def)
	var rate: float = _shape.control_rate_deg_s
	_control_rate = Vector3(rate / _shape.aileron_deg, deg_to_rad(rate), rate / _shape.rudder_deg)
	_elevator_range = Vector2(-deg_to_rad(_shape.elevator_up_deg), deg_to_rad(_shape.elevator_down_deg))
	var cruise: float = def.cruise_speed
	var pressure: float = 0.5 * AirframeSizing.SEA_LEVEL_DENSITY * cruise * cruise
	climb_gain = minf(CLIMB_GAIN, CLIMB_SHARE * sqrt(pressure * sizing.pitch_stiffness / sizing.inertia.x))
	_rig(cruise)


## Rigs the aircraft as its builder would: with the stick, the pedals and the trim wheel in the middle and the lever at
## cruising power it flies straight and level.
func _rig(cruise: float) -> void:
	var density: float = AirframeSizing.SEA_LEVEL_DENSITY
	_blown = minf(_shape.propellers * 2.0 * plant.radius / _shape.span, 0.8) * BLOWN_WING
	_cruise_power = plant.lever_for(sizing.level_drag(cruise), cruise, density)
	plant.settle(_cruise_power, cruise, density)
	_line_thrust = plant.thrust
	_cruise_wash = plant.slipstream()
	# The moment left in the glide grows evenly with the arm of the thrust line.
	var glide: float = cruise * GLIDE_SPEED
	var at_zero: float = _moment_in_glide(0.0, cruise, glide)
	var at_one: float = _moment_in_glide(1.0, cruise, glide)
	var highest: float = HIGHEST_LINE_JET if plant.is_jet else HIGHEST_LINE
	_thrust_line = clampf(at_zero / (at_zero - at_one), 0.0, highest) if absf(at_zero - at_one) > 1.0 else 0.0
	var angle: float = _trim_for_cruise(cruise)
	if plant.turn == 0:
		return
	var nose: float = angle - sizing.incidence
	_controls = Vector3(0.0, _cruise_elevator, 0.0)
	_sum_forces(Vector3(0.0, -sin(nose), -cos(nose)) * cruise, INF)
	var pressure: float = 0.5 * density * cruise * cruise
	sizing.rudder_tab = -_moment.y / pressure
	sizing.aileron_tab = -_moment.z / pressure
	_controls = Vector3.ZERO


## Sets the tailplane for hands-off cruising flight and returns the angle of attack there.
func _trim_for_cruise(cruise: float) -> float:
	plant.settle(_cruise_power, cruise, _density)
	sizing.tail_set = 0.0
	var angle: float = _angle_for(GRAVITY, cruise)
	sizing.tail_set = _elevator_for(angle, 1.0, cruise, false) * sizing.elevator
	_cruise_elevator = _elevator_for(angle, 1.0, cruise)
	return angle


## Pitching moment (N m) that is left in a glide at `speed` without power and with the hands off, when the thrust line
## passes `line` metres above the centre of gravity.
func _moment_in_glide(line: float, cruise: float, speed: float) -> float:
	_thrust_line = line
	_trim_for_cruise(cruise)
	plant.stand_still(speed, _density)
	var angle: float = _angle_for(GRAVITY * GLIDE_LOAD, speed) - sizing.incidence
	_controls = Vector3(0.0, _cruise_elevator, 0.0)
	var flow: Vector3 = Vector3(0.0, -sin(angle), -cos(angle)) * speed
	_measure(flow)
	_sum_forces(flow, INF)
	_controls = Vector3.ZERO
	attack = 0.0
	stall_left = 0.0
	stall_right = 0.0
	return _moment.x


func reset() -> void:
	super()
	_rates = Vector3.ZERO
	_controls = Vector3.ZERO
	_roll.reset()
	_hold.release()
	_aid.lift = 0.0
	stall_left = 0.0
	stall_right = 0.0
	_has_flown = false
	autopilot.release()


## Starts in trimmed flight along the present climb of `flight`.
func take_attitude(flight: FlightModel) -> void:
	flight.pitch = rad_to_deg(asin(clampf(flight.vertical_speed / maxf(flight.speed, 1.0), -1.0, 1.0)))
	_basis = basis_of(flight)
	_begin(flight)


func set_motion(flight: FlightModel, motion: FlightMotion) -> void:
	autopilot.is_on = motion.has_autopilot
	autopilot.course = motion.held_course
	autopilot.speed = motion.held_speed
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
	_hold.release()
	plant.restore(s.slice(9, 9 + PowerPlant.STATE_SIZE))
	stall_left = clampf(s[14], 0.0, 1.0)
	stall_right = clampf(s[15], 0.0, 1.0)
	_aid.lift = clampf(s[16], 0.0, ClimbAid.MOST)
	_has_flown = true
	_feel_air(flight)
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
	motion.has_autopilot = autopilot.is_on
	if autopilot.is_on:
		motion.held_course = autopilot.course
		motion.held_speed = autopilot.speed


## Everything beside place and attitude that decides how the flight goes on.
func pack() -> PackedFloat32Array:
	var body: Array[float] = [_air.x, _air.y, _air.z, _rates.x, _rates.y, _rates.z]
	var surfaces: Array[float] = [_controls.x, _controls.y, _controls.z]
	var engine: Array[float] = [plant.power, plant.spin, plant.blade, plant.inflow, plant.ignition]
	return PackedFloat32Array(body + surfaces + engine + [stall_left, stall_right, _aid.lift])


func is_stalled(_flight: FlightModel) -> bool:
	return maxf(stall_left, stall_right) > 0.45


func buffet() -> float:
	var warning: float = smoothstep(BUFFET_BEGIN, 1.0, absf(attack) / sizing.critical) * BUFFET_WARNING
	return clampf(maxf(maxf(stall_left, stall_right) * 2.5, maxf(warning, HighAir.buffet(_fade))), 0.0, 1.0)


func air_over_ground(_flight: FlightModel) -> Vector3:
	return Vector3(_air.x, 0.0, _air.z)


func nose_over_ground(flight: FlightModel) -> Vector3:
	return flight.forward() * cos(deg_to_rad(flight.pitch))


## The height bands of a mission end at a few hundred metres; a pilot has the whole sky.
func highest_point(_flight: FlightModel) -> float:
	return _high.top


func speed_share(height: float) -> float:
	return _high.stretch(height)


func gun_elevation(flight: FlightModel) -> float:
	return deg_to_rad(flight.pitch)


func path_pitch(flight: FlightModel) -> float:
	return rad_to_deg(asin(clampf(flight.vertical_speed / maxf(flight.speed, 1.0), -1.0, 1.0)))


func speed_limits(def: AircraftDef) -> Vector2:
	return Vector2(def.min_speed * SLOWEST_AIR, def.max_speed * FASTEST_FALL * _high.most_stretch)


## Turn of the flight path that the wing can give at this speed.
func pull_limit(flight: FlightModel) -> float:
	return maxf(_most_load(flight.speed) - 1.0, 0.3) * GRAVITY / maxf(flight.speed, 1.0)


func path_turn(_flight: FlightModel) -> Vector3:
	return _path_turn


## Power that holds the cruising speed in level flight, 0 .. 1.
func cruise_power() -> float:
	return _cruise_power


func power_plant() -> PowerPlant:
	return plant


func held_flight() -> Autopilot:
	return autopilot


func autopilot_lever() -> float:
	return lever_of(plant.power) if autopilot.is_on and plant.is_running() else NAN


## Direction of the right wing in the world, for tests and telemetry.
func wing() -> Vector3:
	return _basis.x


func step(flight: FlightModel, intent: ControlIntent, delta: float) -> void:
	if _written != Vector4(flight.heading, flight.pitch, flight.bank, flight.speed):
		_basis = basis_of(flight)
		_begin(flight)
	if intent.engine_switch:
		plant.toggle()
	if intent.autopilot != autopilot.is_on:
		if intent.autopilot:
			autopilot.engage(flight, _stretch, _high.fade_from)
		else:
			autopilot.release()
	_choose_band(flight, intent)
	_feel_air(flight)
	# From the state, not from the last tick: a restored flight has to steer the same way.
	var flow: Vector3 = (_air - _gust) * _basis
	_measure(flow)
	plant.measure(-flow.z, _density)
	var wanted: Vector3 = _controls_for(flight, intent, delta)
	var lever: float = _lever_for(flight, intent.assist)
	if (autopilot.is_on or intent.by_hand and not intent.assist) and not has_plain_lever:
		plant.follow_lever(lever)
	var h: float = delta / substeps
	var follow: float = 1.0 - exp(-h / CONTROL_LAG_S)
	for i: int in substeps:
		var most: Vector3 = _control_rate * h
		_controls += ((wanted - _controls) * follow).clamp(-most, most)
		_move_body(flight, lever, h)
	_limit_air(flight)
	roll_rate = rad_to_deg(-_rates.z)
	pull_rate = _rates.x
	_count_figures(_rates.x * delta, delta)
	_write(flight)
	flight.position.y += _aid.raise(_air, _basis.y.y, flight.position.y, plant.power, delta)
	_move(flight, delta)
	_remember(flight)


## Trimmed flight along the nose with the present speed.
func _begin(flight: FlightModel) -> void:
	_hold.release()
	_air = -_basis.z * flight.speed
	_rates = Vector3.ZERO
	stall_left = 0.0
	stall_right = 0.0
	_feel_air(flight)
	if not _has_flown or is_inf(_written.x):
		plant.settle(_cruise_power, flight.speed, _density)
	_has_flown = true
	plant.measure(flight.speed, _density)
	# The nose stands above the path by the angle that carries the aircraft.
	var level: float = sqrt(maxf(1.0 - _basis.z.y * _basis.z.y, 0.0))
	var angle: float = _angle_for(level * GRAVITY, flight.speed) - sizing.incidence
	_basis = (Basis(_basis.x.normalized(), angle) * _basis).orthonormalized()
	_controls = Vector3(0.0, _elevator_for(angle + sizing.incidence, level, flight.speed), 0.0)
	_write(flight)
	_remember(flight)


func _remember(flight: FlightModel) -> void:
	_written = Vector4(flight.heading, flight.pitch, flight.bank, flight.speed)


# ---- Air ----------------------------------------------------------------------------------------------------------


## Density, ground effect and gusts at the place of the aircraft.
func _feel_air(flight: FlightModel) -> void:
	var place: Vector3 = flight.position
	_density = AirframeSizing.SEA_LEVEL_DENSITY if has_uniform_air else _high.density(place.y)
	_stretch = 1.0 if has_uniform_air else _high.stretch(place.y)
	_fade = _high.fade(place.y)
	plant.stretch = _stretch
	plant.charge = 1.0 if has_uniform_air else _high.power(place.y)
	var above: float = maxf(place.y - flight.surface_at(place.x, place.z) + FlightModel.BELLY, 0.5)
	var near: float = 16.0 * above / _shape.span
	_ground_share = near * near / (1.0 + near * near)
	var strength: float = Gusts.strength(flight.wind.length(), above)
	var is_calm: bool = strength < 0.01 or has_uniform_air
	_gust = Vector3.ZERO if is_calm else Gusts.at(place, strength)
	_gust_roll = 0.0 if is_calm else Gusts.roll(place, strength, _shape.span)


## Above the height bands the assistant stays where it is (M8-101).
func _assisted_ceiling(flight: FlightModel) -> float:
	return maxf(flight.ceiling_height(), _high.fade_from)


# ---- Pilot ---------------------------------------------------------------------------------------------------------


## Aileron, elevator and rudder that pilot or autopilot want now.
func _controls_for(flight: FlightModel, intent: ControlIntent, delta: float) -> Vector3:
	var room: float = _high.fade_from - flight.position.y
	var lasting: Vector4 = _aid.measure(flight, plant, sizing, _density, _stretch, _fade, _level_trim_share(), room)
	if autopilot.is_on:
		_roll.reset()
		_hold.release()
		return _hold_flight(flight, delta)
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
			# The steepest level turn that keeps the wing below the critical angle.
			var load_now: float = maxf(_most_load(flight.speed) / EDGE_ANGLE * SAFE_ANGLE, 1.05)
			var most: float = sqrt(load_now * load_now - 1.0) * GRAVITY / maxf(flight.speed, 1.0)
			turn = deg_to_rad(flight.blend_push_back(stick.x * rad_to_deg(most), rad_to_deg(most)))
		return _fly_automatically(flight, turn, climb, feet, delta)
	if not flight.is_transitioning():
		flight.anchor_height = flight.position.y
	if not is_alone:
		stick.y = _above_floor(flight, stick.y, limit, delta)
	var trimmed: float = _level_trim_share()
	if _hold.is_let_go(stick, feet) and intent.by_hand and trimmed > 0.0:
		_aid.share = trimmed
		_hold.trim = intent.trim
		return _hold_attitude(flight, lasting, trimmed, delta)
	_hold.release()
	# Ailerons that keep a steep climb or a loop straight while free.
	var wings: float = 0.0
	if intent.by_hand and stick.x == 0.0 and feet == 0.0:
		wings = LevelTrim.straight(_basis) * trimmed * (1.0 - maxf(stall_left, stall_right))
	var rolling: float = _rates.z / deg_to_rad(flight.def.roll_rate) if wings == 0.0 else 0.0
	var climb: float = deg_to_rad(path_pitch(flight))
	_roll.follow(-_basis.z, climb, rolling, stick.y)
	var still: Vector2 = _hold_nose() if intent.by_hand and _roll.share > 0.0 else Vector2.ZERO
	var hand: float = _hand(flight.speed)
	# High up the same ailerons would roll the faster aircraft faster.
	var aileron: float = stick.x * hand / _stretch
	if intent.by_hand:
		var stop: float = _elevator_range.x if stick.y > 0.0 else _elevator_range.y
		if stick.y > 0.0 and stick.x == 0.0 and feet == 0.0:
			# A pull that would only cost the speed becomes the steepest climb that lasts.
			var slowest: float = flight.def.min_speed * _stretch
			stick.y *= lerpf(1.0, LevelTrim.pull(flight.speed / slowest, climb, _basis.y.y, plant.is_jet), trimmed)
			stick.y *= LevelTrim.eased(wings)
		_aid.share = trimmed * (1.0 - smoothstep(0.0, LevelTrim.STICK, absf(stick.y)))
		var way: float = lerpf(1.0, absf(stick.y), sizing.elevator_gearing) * absf(stick.y) * hand
		var along: float = lerpf(_cruise_elevator, stop, way)
		var held: float = trimmed * (1.0 - smoothstep(0.0, LevelTrim.STICK, stick.y))
		if held > 0.0:
			along = lerpf(along, lerpf(lerpf(_level_trim(flight, lasting), still.x, _roll.share), stop, way), held)
		along -= intent.trim * TRIM_TRAVEL
		if stick.x == 0.0 and feet == 0.0:
			aileron = wings
		if feet == 0.0:
			feet = lerpf(LevelTrim.feet(_rates, slip, attack, _basis.x.y, flight.speed), still.y, _roll.share)
			feet *= trimmed
			feet *= 1.0 - smoothstep(0.0, LevelTrim.STICK, absf(stick.y))
		return Vector3(aileron, clampf(along, _elevator_range.x, _elevator_range.y), feet * hand)
	var level: float = cos(deg_to_rad(path_pitch(flight)))
	var rest: float = _angle_for(level * GRAVITY, flight.speed)
	var angle: float = _angle_of_stick(stick.y, rest, flight.speed)
	var follow: float = clampf(slip * SLIP_GAIN + stick.x * AILERON_TO_RUDDER, -1.0, 1.0) * (1.0 - absf(feet))
	if is_stalled(flight):
		follow = 0.0
	var elevator: float = _elevator_for(angle, level, flight.speed)
	# The last tenth of the stick moves the elevator to its stop: that holds a stall and a spin.
	var stop: float = _elevator_for(sizing.critical, level, maxf(flight.speed, sizing.corner_speed * _stretch))
	elevator = lerpf(elevator, minf(stop * STOP_LOAD * hand * hand, elevator), _over(stick.y))
	return Vector3(aileron, elevator, (feet + follow) * hand)


## Share of the trim that follows the speed (M8-92): with a running engine the pilot keeps the aircraft trimmed for the
## flight it is in. In a glide the tailplane stays where the builder has set it.
func _level_trim_share() -> float:
	return 0.0 if has_fixed_trim or not plant.is_running() else smoothstep(0.0, LevelTrim.POWER, plant.power)


## Elevator of the aircraft that nobody pulls or pushes: it flies straight on whatever its speed and power are, and
## level when its path is nearly level. It never asks for more than LevelTrim.ANGLE: too slow for level flight, the nose
## falls. In a steep bank it carries the weight only, so a turn still needs the pull of the pilot.
func _level_trim(flight: FlightModel, lasting: Vector4) -> float:
	var speed: float = maxf(flight.speed, 1.0)
	var path: float = deg_to_rad(path_pitch(flight))
	var upright: float = _upright(cos(path))
	var high: float = LevelTrim.high(flight.position.y)
	var lift: float = LevelTrim.lift(path, upright, speed, lasting, high)
	var most: float = sizing.critical * LevelTrim.ANGLE
	return _elevator_for(clampf(_angle_for(lift, speed), -most, most), upright, speed)


## Elevator (x) and rudder (y) that keep the nose where it was while the aircraft rolls (M8-95).
func _hold_nose() -> Vector2:
	_sum_forces((_air - _gust) * _basis, 0.0)
	var wash: float = maxf(-(_air * _basis).z, 5.0) + plant.slipstream() * _shape.slipstream_share
	var tail: float = 0.5 * _density * wash * wash * _shape.tail_arm
	return _roll.hold(_basis, _air, _rates, attack, _moment, _controls, tail, sizing)


## The controls while the pilot leaves them alone: `AttitudeHold` says how the body has to turn, the moments of air and
## engine at this moment say what is missing for that.
func _hold_attitude(flight: FlightModel, lasting: Vector4, trimmed: float, delta: float) -> Vector3:
	var flow: Vector3 = (_air - _gust) * _basis
	_sum_forces(flow, 0.0)
	var moment: Vector3 = _moment
	var turn: float = _air.cross(_basis.y * _force.y).y / (sizing.mass * maxf(_air.length_squared(), 25.0))
	var speed: float = maxf(flight.speed, 1.0)
	var path: float = deg_to_rad(path_pitch(flight))
	var upright: float = _upright(cos(path))
	var load: float = cos(path) / maxf(absf(upright), 0.01)
	var lift: float = minf(load, AttitudeHold.MOST_LOAD) * signf(upright) * GRAVITY
	var critical: float = sizing.critical * AttitudeHold.MOST_ANGLE
	var most: float = minf(_angle_for(AttitudeHold.MOST_LOAD * GRAVITY, speed), critical)
	var rest: float = (clampf(_angle_for(lift, speed), -most, most) - sizing.incidence) * upright
	if not is_nan(_roll.before):
		_hold.before = _roll.before
		_roll.reset()
	most = lerpf(most, sizing.critical * AttitudeHold.PULLED_ANGLE, _hold.pulled(delta))
	# What a little more aileron does now.
	_controls.x += AILERON_STEP
	_sum_forces(flow, 0.0)
	_controls.x -= AILERON_STEP
	var wash: float = maxf(-flow.z, 5.0) + plant.slipstream() * _shape.slipstream_share
	var tail: float = 0.5 * _density * wash * wash * _shape.tail_arm
	# Moments of the whole way of rudder and ailerons and of 1 rad of elevator.
	var power_of: Vector3 = Vector3(
		tail * sizing.tail_lift * sizing.elevator, tail * sizing.fin_lift * sizing.rudder, 0.0
	)
	power_of.z = maxf((moment.z - _moment.z) / AILERON_STEP, 1.0)
	var travel: Vector3 = Vector3(_control_rate.y, _control_rate.z, _control_rate.x)
	var gain: Vector3 = AttitudeHold.gain_for(power_of / sizing.inertia * travel)
	var wanted: Vector3 = _hold.rates_for(
		_basis, _rates, turn, slip, Vector2(attack, most), rest, Vector2(path, lasting.x), gain, delta
	)
	var missing: Vector3 = (wanted - _rates) * gain * sizing.inertia
	missing = (missing + _rates.cross(sizing.inertia * _rates) - moment) / power_of
	var hand: float = _hand(flight.speed)
	var flying: float = trimmed * (1.0 - maxf(stall_left, stall_right))
	var elevator: float = _controls.y - missing.x
	elevator = lerpf(_cruise_elevator, clampf(elevator, _elevator_range.x, _elevator_range.y), flying)
	var rudder: float = clampf(_controls.z - missing.y, -1.0, 1.0)
	var wide: float = hand * AttitudeHold.ailerons(absf(attack) / sizing.critical)
	return Vector3(clampf(_controls.x - missing.z, -wide, wide) * flying, elevator, rudder * hand * flying)


## The autopilot holds its course, height and speed. At the edge of the area it turns back and goes on with the course
## that leads away from it.
func _hold_flight(flight: FlightModel, delta: float) -> Vector3:
	is_automatic = true
	var turn_back: float = _turn_at_edge(flight, Autopilot.turn_with(Autopilot.EDGE_BANK_DEG, flight.speed), true)
	var turn: float = autopilot.wanted_turn(flight)
	if is_finite(turn_back):
		turn = turn_back
		autopilot.hold_course(flight.heading)
	return _fly_automatically(flight, turn, 0.0, 0.0, delta)


## Travel of the controls that the hand can hold against the pressure of the air: beyond the top speed, in a dive, the
## stick gets as heavy as the pressure grows.
func _hand(speed: float) -> float:
	var share: float = _firm_speed * _stretch / maxf(speed, 1.0)
	return minf(share * share, 1.0)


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
func _angle_for(lift: float, speed: float, back: float = 0.6) -> float:
	var q: float = 0.5 * _density * maxf(speed * speed, 1.0) * sizing.area
	# The tail carries the share that balances the wing.
	q *= (1.0 + sizing.wing_ahead / _shape.tail_arm) * _blown_lift(speed, _blown)
	var angle: float = (lift * sizing.mass + plant.thrust * sizing.incidence) / (q * sizing.slope + plant.thrust)
	return clampf(angle, -sizing.critical * back, sizing.critical * 0.9)


func _most_load(speed: float) -> float:
	var hand: float = _hand(speed)
	var share: float = speed / (sizing.corner_speed * _stretch) * hand
	return sizing.load_limit * share * share * EDGE_ANGLE


## Elevator that balances wing and tail at this angle of attack, with the damping of the pitch rate that goes with the
## lift. `level` = share of the weight that acts against the lift.
func _elevator_for(angle: float, level: float, speed: float, has_stops: bool = true) -> float:
	var v: float = maxf(speed, 5.0)
	var tail_speed: float = v + plant.slipstream() * _shape.slipstream_share
	var turn: float = _turn_of_lift(angle, level, speed)
	var needed: float = (
		sizing.area
		* sizing.slope
		* angle
		* sizing.wing_ahead
		* v
		* v
		* _blown_lift(v, _blown)
		/ (sizing.tail_lift * _shape.tail_arm * tail_speed * tail_speed)
	)
	needed -= (_thrust_moment() / (0.5 * _density * sizing.tail_lift * _shape.tail_arm * tail_speed * tail_speed))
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
	if autopilot.is_on:
		return _climb_of_autopilot(flight)
	var climb: float = super(flight, stick, delta)
	if climb <= 0.0:
		return maxf(climb, -flight.speed * STEEPEST_SINK)
	var speed: float = maxf(flight.speed, 1.0)
	var spare: float = plant.full_thrust(speed, _density) - sizing.level_drag(speed / _stretch)
	var best: float = lerpf(flight.def.min_speed, flight.def.cruise_speed, CLIMB_SPEED) * _stretch
	var most: float = spare * speed / (sizing.mass * GRAVITY) * CLIMB_RESERVE + (speed - best) * CLIMB_PER_SPEED
	return minf(climb, maxf(most, 0.0))


## Speed goes before height: without the power for the climb, or with the engine off, the aircraft sinks as fast as it
## has to and keeps its flying speed.
func _climb_of_autopilot(flight: FlightModel) -> float:
	var speed: float = maxf(flight.speed, 1.0)
	var is_driven: bool = plant.is_running()
	var push: float = plant.full_thrust(speed, _density) if is_driven else plant.thrust
	var best: float = lerpf(flight.def.min_speed, flight.def.cruise_speed, CLIMB_SPEED) * _stretch
	if is_driven:
		best = minf(best, autopilot.speed * _stretch)
	var most: float = (push - sizing.level_drag(speed / _stretch)) * speed / (sizing.mass * GRAVITY) * CLIMB_RESERVE
	most += (speed - best) * CLIMB_PER_SPEED
	return maxf(minf(autopilot.wanted_climb(flight), most), -speed * STEEPEST_SINK)


## Share of the weight that acts against the lift: 1 in level flight, 0 on edge, negative upside down. `level` = cosine
## of the climb angle. The nose stands higher than the path in slow flight, so the bank is measured without the pitch.
func _upright(level: float) -> float:
	var across: float = Vector2(_basis.x.y, _basis.y.y).length()
	return level * _basis.y.y / across if across > 0.05 else 0.0


## Pitch rate (rad/s) that goes with the lift at this angle of attack.
func _turn_of_lift(angle: float, level: float, speed: float) -> float:
	var v: float = maxf(speed, 5.0)
	var lift: float = 0.5 * _density * v * v * sizing.area * sizing.slope * angle / sizing.mass
	lift *= (1.0 + sizing.wing_ahead / _shape.tail_arm) * _blown_lift(v, _blown)
	lift += plant.thrust * (angle - sizing.incidence) / sizing.mass
	return clampf((lift - level * GRAVITY) / v, -2.0, 2.0)


# ---- Engine --------------------------------------------------------------------------------------------------------


## Lever of the engine, 0 .. 1: idle, the power of cruising flight in the middle of the way, full power. The assistant
## holds the chosen speed instead, in turns and climbs too, as long as the engine has power left.
func _lever_for(flight: FlightModel, automatic: bool) -> float:
	var lever: float = flight.throttle
	if has_plain_lever or not (automatic or autopilot.is_on):
		return lever_power(lever)
	var def: AircraftDef = flight.def
	var target: float = lerpf(def.cruise_speed, def.max_speed if lever > 0.0 else def.min_speed, absf(lever))
	if autopilot.is_on:
		target = autopilot.speed
	target *= _stretch
	var missing: float = GRAVITY * flight.vertical_speed / maxf(flight.speed, 1.0) + (target - flight.speed) * 1.5
	var pressure: float = 0.5 * _density * flight.speed * flight.speed * sizing.area
	var lift: float = sizing.slope * attack
	var drag: float = pressure * (sizing.parasite + sizing.induced * lift * lift)
	var found: float = plant.lever_for(drag + missing * sizing.mass, maxf(flight.speed, 1.0), _density)
	if not autopilot.is_on:
		return found
	# The idle stop would cut the engine, and nobody throws the lever about.
	return maxf(clampf(found, plant.power - LEVER_WAY, plant.power + LEVER_WAY), IDLE_LEVER)


## Share of full power (0 .. 1) that belongs to a lever position (-1 .. 1).
func lever_power(lever: float) -> float:
	return lerpf(_cruise_power, 1.0 if lever > 0.0 else 0.0, clampf(absf(lever), 0.0, 1.0))


## Lever position (-1 .. 1) that belongs to a share of full power: the inverse of `lever_power()`.
func lever_of(share: float) -> float:
	if share >= _cruise_power:
		return clampf((share - _cruise_power) / maxf(1.0 - _cruise_power, 0.01), 0.0, 1.0)
	return clampf(share / _cruise_power - 1.0, -1.0, 0.0)


# ---- Forces and moments ---------------------------------------------------------------------------------------------


func _move_body(flight: FlightModel, lever: float, h: float) -> void:
	var flow: Vector3 = (_air - _gust) * _basis
	_measure(flow)
	plant.measure(-flow.z, _density)
	_over_speed = maxf(flow.length() / (flight.def.max_speed * _stretch) - 1.1, 0.0)
	_sum_forces(flow, h)
	plant.step(lever, -flow.z, _density, h)

	# Rigid body: semi-implicit Euler, Euler's equations with a diagonal tensor of inertia.
	var inertia: Vector3 = sizing.inertia
	_rates += (_moment - _rates.cross(inertia * _rates)) / inertia * h
	var pull: Vector3 = _basis * _force / sizing.mass
	load_factor = _force.y / (sizing.mass * GRAVITY)
	pull.y -= GRAVITY + _high.hold_down(flight.position.y, _air.y)
	_path_turn = _air.cross(pull) / maxf(_air.length_squared(), 25.0)
	_air += (pull + _air.normalized() * _aid.along(_air, _basis.y.y)) * h
	var angle: float = _rates.length() * h
	if angle > 1e-9:
		_basis = (_basis * Basis(_rates.normalized(), angle)).orthonormalized()


## Force and moment of air and engine on the body in this flow (axes of the body).
func _sum_forces(flow: Vector3, h: float) -> void:
	var ahead: float = -flow.z
	var speed: float = maxf(flow.length(), 0.5)
	var pressure: float = 0.5 * _density
	var wash: float = plant.slipstream()

	# Wing.
	var inner: float = _blown_lift(ahead, minf(_blown / AirframeSizing.INNER_WIDTH, 1.0))
	_wing.begin(_rates.y, _rates.z + _gust_roll, _controls.x, inner, _ground_share)
	stall_left = _wing.add(-1.0, flow, pressure, stall_left, h)
	stall_right = _wing.add(1.0, flow, pressure, stall_right, h)
	var force: Vector3 = Vector3(0.0, _wing.up, -_wing.ahead)
	# The lift of a separated flow acts near the middle of the chord: the nose falls when the wing stalls.
	var lever: float = sizing.wing_ahead - STALL_SHIFT * sizing.chord * (stall_left + stall_right) * 0.5
	var moment: Vector3 = Vector3(_wing.up * lever, _wing.yaw, _wing.roll)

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

	var twist: float = plant.swirl(ahead, _density) * plant.turn * SIDE_EFFECTS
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
	var drag: float = pressure * sizing.area * sizing.parasite * (1.0 + COMPRESSIBILITY * _over_speed) * speed
	force -= flow * drag
	var side: float = pressure * speed * flow.x * sizing.body_side
	force.x -= side
	# Strongest at 45 degrees of slip; a fuselage that lies across the flow is not turned any more.
	moment.y += pressure * ahead * flow.x * sizing.body_side * sizing.body_turn
	# In a flat spin the air comes from below and brakes the turning fuselage along its whole length.
	var below: float = flow.y * flow.y / speed
	moment.y -= pressure * below * _rates.y * sizing.body_side * arm * arm * FLAT_DAMPING

	# Engine: thrust, the torque that the wing does not take out of the slipstream, P-factor, and the gyroscopic moment
	# -(rates x spin axis): a nose going up is pushed sideways and the other way round.
	air_force = force
	force.z -= plant.thrust * HighAir.thrust_left(_fade)
	moment.x -= _thrust_moment()
	if plant.turn != 0:
		var spin: float = plant.momentum() * SIDE_EFFECTS
		var cross: float = plant.cross_moment * plant.turn * SIDE_EFFECTS
		# The difference between the blades grows with the flow across the disc only as long as they do not stall.
		var most: float = CROSS_FLOW * maxf(ahead + 0.5 * wash, 0.0)
		moment.x += _rates.y * spin - cross * clampf(flow.x, -most, most)
		moment.y += -_rates.x * spin - cross * clampf(flow.y, -most, most)
		moment.z += plant.body_torque(separated) * plant.turn * SIDE_EFFECTS
		moment.y += sizing.rudder_tab * pressure * speed * speed
		moment.z += sizing.aileron_tab * pressure * speed * speed
	_force = force
	_moment = moment


## Moment that lowers the nose because the engine pulls above the centre of gravity, N m.
func _thrust_moment() -> float:
	var lifted: float = smoothstep(_line_thrust, _line_thrust * LINE_FADE, plant.thrust)
	return _thrust_line * minf(plant.thrust, _line_thrust) * (1.0 - LINE_LOSS * lifted)


## Lift of a part of the wing as a multiple of that at cruising power, when `share` of it lies in the slipstream. The
## coefficients of the profile belong to cruising power and below, so only more slipstream than that counts. The
## faster air meets it at a smaller angle, so the lift grows with the speed and not with its square.
func _blown_lift(speed: float, share: float) -> float:
	return 1.0 + share * clampf((plant.slipstream() - _cruise_wash * _stretch) / maxf(speed, 8.0), 0.0, 2.0)


## Angle of attack and slip in this flow (axes of the body).
func _measure(flow: Vector3) -> void:
	attack = atan2(-flow.y, -flow.z) + sizing.incidence
	slip = atan2(flow.x, maxf(absf(flow.z), 0.5))


## Angle of the wing that still makes downwash.
func _attached(angle: float) -> float:
	return clampf(angle, -sizing.critical, sizing.critical) * (1.0 - maxf(stall_left, stall_right))


# ---- State ---------------------------------------------------------------------------------------------------------


func _limits_here(flight: FlightModel) -> Vector2:
	return Vector2(flight.def.min_speed * SLOWEST_AIR, flight.def.max_speed * FASTEST_FALL * _stretch)


func _limit_air(flight: FlightModel) -> void:
	if not _air.is_finite() or not _rates.is_finite():
		push_error("SegmentDynamics: state is not finite, restarted")
		_air = -_basis.z * flight.def.cruise_speed * _stretch
		_rates = Vector3.ZERO
	var limits: Vector2 = _limits_here(flight)
	var speed: float = _air.length()
	if speed < limits.x:
		_air = (_air / speed if speed > 0.01 else Vector3.DOWN) * limits.x
	elif speed > limits.y:
		_air *= limits.y / speed
	_rates = _rates.limit_length(TAU * 2.0)


func _write(flight: FlightModel) -> void:
	var nose: Vector3 = -_basis.z
	var flat: Vector2 = Vector2(nose.x, nose.z)
	flight.pitch = rad_to_deg(asin(clampf(nose.y, -1.0, 1.0)))
	if flat.length_squared() > 1e-8:
		flight.heading = FlightModel.heading_of(flat)
		flight.bank = rad_to_deg(atan2(-_basis.x.y, _basis.y.y))
	else:
		flight.heading = FlightModel.heading_of(Vector2(_basis.y.x, _basis.y.z) * -signf(nose.y))
		flight.bank = 0.0
	var limits: Vector2 = _limits_here(flight)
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
	var ahead: Vector3 = flight.forward()
	flat = (flat.normalized() if flat.length_squared() > 1e-6 else Vector2(ahead.x, ahead.z)) * along
	_air = Vector3(flat.x, climb, flat.y)
	var after: Vector3 = _air.normalized()
	if before.dot(after) > -0.99:
		_basis = (Basis(Quaternion(before, after)) * _basis).orthonormalized()
	_rates.x = 0.0
	_write(flight)
