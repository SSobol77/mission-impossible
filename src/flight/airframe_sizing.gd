# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Forces of an aircraft per angle and speed, solved from its profile (`FlightProfileDef`), its shape (`AirframeDef`)
## and the speeds of its performance sheet (`AircraftDef`) for `SegmentDynamics` (docs/17-flight-physics.md §3). Pure
## arithmetic, once per flight. Mass, inertia and coefficients are given; the surfaces are sized so that they have the
## derivatives of the profile, and the thrust so that full power holds the top speed in level flight.
class_name AirframeSizing
extends RefCounted

const GRAVITY: float = 9.81
const SEA_LEVEL_DENSITY: float = 1.225
## Segments per wing half: middle (share of the half span) and width (share of the wing half). The last two carry
## the ailerons.
const STATIONS: Array[float] = [0.18, 0.52, 0.84]
const WIDTHS: Array[float] = [0.4, 0.33, 0.27]
const FIRST_AILERON: int = 1
## Width of the segments inside the ailerons, the ones a propeller in the middle blows at.
const INNER_WIDTH: float = 0.4
## Mean of STATIONS weighted with WIDTHS: washout turns the wing around it.
const MEAN_STATION: float = 0.4704
## Coefficients of the separated flow: lift ~ sin 2a, drag ~ sin² a.
const PLATE_LIFT: float = 0.95
const PLATE_DRAG: float = 1.7
## Downwash at the tail as a share of the angle of the wing.
const DOWNWASH: float = 0.38
const TAIL_SLOPE: float = 3.8
## Share of the top speed at which the regulator of a turbine begins to take fuel away.
const REGULATOR: float = 0.72
const FIN_SLOPE: float = 3.0

var mass: float
var area: float
var chord: float
## Lift per rad of the whole wing, critical angle and the angle at which the lift has separated completely (rad).
var slope: float
var critical: float
var begin: float
var end: float
## Setting of the wing against the fuselage: the nose is level at cruising speed.
var incidence: float
## Load factor at the critical angle and cruising speed: the most a pilot can pull.
var load_limit: float
var corner_speed: float
var parasite: float
var induced: float
## Tail surfaces: area x lift slope.
var tail_lift: float
var fin_lift: float
## Moment by dynamic pressure and angle of attack that turns the nose back into the flow.
var pitch_stiffness: float
## Centre of pressure of the wing ahead of the centre of gravity (m).
var wing_ahead: float
var aileron: float
var rudder: float
## Effect of the elevator as a share of turning the whole tailplane.
var elevator: float = 1.0
var elevator_gearing: float = 0.0
## Setting of the tailplane (rad). The real scale is trimmed for cruising flight with the elevator in the middle.
var tail_set: float = 0.0
## Moments by dynamic pressure of the fixed tabs on rudder and ailerons: they balance the engine in cruising flight.
var rudder_tab: float = 0.0
var aileron_tab: float = 0.0
## Side force and yawing moment of the fuselage.
var body_side: float
var body_turn: float
## Moments of inertia around right, up and back.
var inertia: Vector3
## Full power as a thrust (N) at the top speed.
var top_thrust: float
## Power of all piston engines, W, and thrust of all turbines at low speed, N.
var engine_power: float
var static_thrust: float


## `shape` = `profile.airframe(...)`.
func _init(def: AircraftDef, shape: AirframeDef, profile: FlightProfileDef) -> void:
	area = profile.wing_area()
	chord = profile.mean_chord()
	mass = profile.mass
	# Around right, up and back.
	inertia = Vector3(profile.inertia.y, profile.inertia.z, profile.inertia.x)
	slope = profile.lift_slope
	incidence = profile.lift_zero / slope
	parasite = profile.drag_zero
	induced = profile.drag_induced
	corner_speed = def.cruise_speed
	load_limit = 0.5 * SEA_LEVEL_DENSITY * corner_speed * corner_speed * area * profile.lift_max / (mass * GRAVITY)
	top_thrust = level_drag(def.max_speed)
	engine_power = profile.power_loading * mass
	static_thrust = maxf(profile.thrust_loading * mass * GRAVITY, top_thrust)
	pitch_stiffness = -profile.pitch_by_attack * area * chord
	var arm: float = shape.tail_arm
	tail_lift = -profile.pitch_damping * area * chord * chord / (2.0 * arm * arm)
	wing_ahead = (tail_lift * arm * (1.0 - DOWNWASH) + profile.pitch_by_attack * area * chord) / (area * slope)
	# `lift_max` belongs to the whole trimmed aircraft: the tail carries the share that balances the wing.
	critical = profile.lift_max / (slope * (1.0 + wing_ahead / arm))
	_round_peak(deg_to_rad(shape.stall_width_deg))
	elevator_gearing = profile.elevator_gearing
	elevator = profile.pitch_by_elevator * area * chord / (tail_lift * arm)
	fin_lift = -profile.yaw_damping * area * shape.span * shape.span / (2.0 * arm * arm)
	body_side = maxf(-profile.side_by_slip * area - fin_lift, 0.05 * area)
	body_turn = (fin_lift * arm - profile.yaw_by_slip * area * shape.span) / body_side
	rudder = profile.yaw_by_rudder * deg_to_rad(profile.rudder_deg) * area * shape.span / (fin_lift * arm)
	var power: float = 0.0
	for i: int in range(FIRST_AILERON, STATIONS.size()):
		power += WIDTHS[i] * STATIONS[i] * shape.span * 0.5
	aileron = profile.roll_by_aileron * deg_to_rad(profile.aileron_deg) * shape.span / (slope * power)


## Places the begin of the separation so that the rounded peak of the lift is exactly the lift at the critical angle.
func _round_peak(width: float) -> void:
	var low: float = critical * 0.4
	var high: float = critical
	for i: int in 16:
		begin = (low + high) * 0.5
		end = begin + width
		var peak: float = 0.0
		for k: int in 40:
			peak = maxf(peak, lift_at(begin + width * k / 40.0))
		if peak > slope * critical:
			high = begin
		else:
			low = begin


## Lift coefficient of the wing at this angle of attack (rad) with a flow that has settled.
func lift_at(angle: float) -> float:
	var loose: float = smoothstep(begin, end, angle)
	return lerpf(slope * clampf(angle, -0.6, 0.6), PLATE_LIFT * sin(2.0 * angle), loose)


## Lever of cruising flight as the owner's specification defines it: drag by the thrust that a simple propeller of
## constant power gives at this speed.
func specified_lever(cruise: float, top: float) -> float:
	var still: float = cruise * 0.7
	var gain: float = sqrt((top * top + still * still) / (cruise * cruise + still * still))
	return level_drag(cruise) / (top_thrust * gain)


## Drag of steady level flight at sea level, N.
func level_drag(speed: float) -> float:
	var q: float = 0.5 * SEA_LEVEL_DENSITY * speed * speed * area
	var lift: float = mass * GRAVITY / q
	return q * (parasite + induced * lift * lift)


## Full thrust of the turbines at `speed`, N. Near the top speed of the airframe the regulator takes fuel away, so that
## the thrust there is what holds the top speed; beyond it only the ram drag is left.
func turbine_thrust(speed: float, top_speed: float) -> float:
	var share: float = speed / top_speed
	return lerpf(static_thrust, top_thrust, smoothstep(REGULATOR, 1.0, share)) * clampf(2.0 - share, 0.3, 1.0)
