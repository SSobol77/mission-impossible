# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mass, drag, power and control travel of an aircraft, solved from its shape (`AirframeDef`) and its performance sheet
## (`AircraftDef`) for `SegmentDynamics` (M8-83, docs/17-flight-physics.md §3). Pure arithmetic, once per flight.
##
## Solved so that the equations of flight give the sheet back:
##   mass        the wing at its critical angle carries `turn_rate_limit(cruise)` at cruising speed (corner speed)
##   drag, power full power holds `max_speed` in level flight and accelerates at cruising speed as the sheet says
##   ailerons    full travel rolls at `roll_rate` at cruising speed
##   inertia     radii of gyration that are usual for the layout
class_name AirframeSizing
extends RefCounted

const GRAVITY: float = 9.81
const SEA_LEVEL_DENSITY: float = 1.225
## Segments per wing half: middle (share of the half span) and width (share of the wing half). The last two carry
## the ailerons.
const STATIONS: Array[float] = [0.18, 0.52, 0.84]
const WIDTHS: Array[float] = [0.4, 0.33, 0.27]
const FIRST_AILERON: int = 1
## Mean of STATIONS weighted with WIDTHS: washout turns the wing around it.
const MEAN_STATION: float = 0.4704
## Share of the critical angle at which the separation begins; the rounded peak then reaches lift_max.
const SEPARATION_BEGIN: float = 0.92
## Downwash at the tail as a share of the angle of the wing.
const DOWNWASH: float = 0.38
const TAIL_SLOPE: float = 3.8
const FIN_SLOPE: float = 3.0
## Radii of gyration: roll as a share of the half span, pitch of the half length, yaw of the mean of both.
const GYRATION: Vector3 = Vector3(0.27, 0.36, 0.38)
const THRUST_SHARE: float = 0.7
## Below this share of the cruising speed the propeller no longer turns all its power into thrust.
const PROPELLER_FULL: float = 0.6
## Thrust of a jet falls with the speed to this power.
const JET_FALL: float = 0.35
## Slip angle that full rudder holds, rad.
const RUDDER_SLIP: float = 0.21
## The same shares for the real scale, whose lift curve has to peak at the given lift.
const REAL_SEPARATION_BEGIN: float = 0.97
const REAL_PROPELLER_FULL: float = 0.7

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
## Centre of pressure of the wing ahead of the centre of gravity (m).
var wing_ahead: float
var aileron: float
var rudder: float
## Effect of the elevator as a share of turning the whole tailplane.
var elevator: float = 1.0
var elevator_gearing: float = 0.0
## Setting of the tailplane (rad). The real scale is trimmed for cruising flight with the elevator in the middle.
var tail_set: float = 0.0
## Yaw moment coefficient (moment by dynamic pressure) of the fixed rudder tab against the propeller in cruising flight.
var rudder_tab: float = 0.0
## Side force and yawing moment of the fuselage.
var body_side: float
var body_turn: float
## Moments of inertia around right, up and back.
var inertia: Vector3
## Full power as a thrust (N) at the top speed.
var top_thrust: float
## Speed at which the propeller stops gaining thrust.
var static_speed: float
var _is_real_scale: bool = false


func _init(def: AircraftDef, shape: AirframeDef, profile: FlightProfileDef = null) -> void:
	if profile != null:
		_take_profile(def, shape, profile)
		return
	area = shape.wing_area
	chord = shape.mean_chord()
	corner_speed = def.cruise_speed
	load_limit = 1.0 + deg_to_rad(def.max_turn_rate) * corner_speed / GRAVITY
	var stall: float = corner_speed / sqrt(load_limit)
	mass = 0.5 * SEA_LEVEL_DENSITY * stall * stall * area * shape.lift_max / GRAVITY
	var ratio: float = shape.aspect_ratio()
	slope = TAU * ratio / (ratio + 2.0)
	critical = shape.lift_max / slope
	begin = critical * SEPARATION_BEGIN
	end = begin + deg_to_rad(shape.stall_width_deg)
	induced = 1.0 / (PI * ratio * shape.span_efficiency)
	incidence = critical / load_limit
	_solve_drag(def, shape)
	_solve_controls(def, shape)
	var half: Vector2 = Vector2(shape.span, shape.length) * 0.5
	var radii: Vector3 = Vector3(GYRATION.x * half.x, GYRATION.y * half.y, GYRATION.z * (half.x + half.y) * 0.5)
	inertia = Vector3(radii.y * radii.y, radii.z * radii.z, radii.x * radii.x) * mass


## Real scale (docs/17 §8): mass and coefficients are given; the surfaces are sized so that they have the derivatives
## of the profile. `shape` = `profile.airframe(...)`.
func _take_profile(def: AircraftDef, shape: AirframeDef, profile: FlightProfileDef) -> void:
	_is_real_scale = true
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
	static_speed = def.cruise_speed * REAL_PROPELLER_FULL
	top_thrust = level_drag(def.max_speed)
	var arm: float = shape.tail_arm
	tail_lift = -profile.pitch_damping * area * chord * chord / (2.0 * arm * arm)
	wing_ahead = (tail_lift * arm * (1.0 - DOWNWASH) + profile.pitch_by_attack * area * chord) / (area * slope)
	# `lift_max` belongs to the whole trimmed aircraft: the tail carries the share that balances the wing.
	critical = profile.lift_max / (slope * (1.0 + wing_ahead / arm))
	begin = critical * REAL_SEPARATION_BEGIN
	end = begin + deg_to_rad(shape.stall_width_deg)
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


## Drag of steady level flight at sea level, N.
func level_drag(speed: float) -> float:
	var q: float = 0.5 * SEA_LEVEL_DENSITY * speed * speed * area
	var lift: float = mass * GRAVITY / q
	return q * (parasite + induced * lift * lift)


## Thrust at full power and `speed`, as a share of that at the top speed.
func thrust_shape(shape: AirframeDef, speed: float, top_speed: float) -> float:
	if _is_real_scale and shape.engine == AirframeDef.EngineKind.JET:
		return maxf(0.6, 1.0 - 0.08 * speed / top_speed) / 0.92
	if shape.engine == AirframeDef.EngineKind.JET:
		return pow(top_speed / maxf(speed, 10.0), JET_FALL)
	return propeller_shape(top_speed) / propeller_shape(speed)


## A propeller turns power into thrust like 1 / speed; near standstill the blades stall and the thrust levels off.
func propeller_shape(speed: float) -> float:
	if _is_real_scale:
		return sqrt(speed * speed + static_speed * static_speed)
	return pow(speed * speed * speed * speed + static_speed * static_speed * static_speed * static_speed, 0.25)


func _solve_drag(def: AircraftDef, shape: AirframeDef) -> void:
	static_speed = def.cruise_speed * PROPELLER_FULL
	var top: float = def.max_speed
	var cruise: float = def.cruise_speed
	var pressure: float = 0.5 * SEA_LEVEL_DENSITY * area / mass
	var sink: float = induced * GRAVITY * GRAVITY / pressure
	var gain: float = thrust_shape(shape, cruise, top)
	# Speed that full power gains at cruising speed, as in the point mass model.
	var spare: float = def.acceleration * THRUST_SHARE * (1.0 - cruise * cruise / (top * top))
	var needed: float = spare - gain * sink / (top * top) + sink / (cruise * cruise)
	parasite = maxf(needed / (gain * top * top - cruise * cruise) / pressure, 0.012)
	top_thrust = level_drag(top)


func _solve_controls(def: AircraftDef, shape: AirframeDef) -> void:
	tail_lift = shape.tailplane_share * area * TAIL_SLOPE
	fin_lift = shape.fin_share * area * FIN_SLOPE
	# The neutral point of wing and tail lies `static_margin` behind the centre of gravity.
	var steady: float = tail_lift * shape.tail_arm * (1.0 - DOWNWASH) / (area * slope)
	wing_ahead = steady - shape.static_margin * chord
	var damping: float = 0.0
	var power: float = 0.0
	for i: int in STATIONS.size():
		var arm: float = STATIONS[i] * shape.span * 0.5
		damping += WIDTHS[i] * arm * arm
		if i >= FIRST_AILERON:
			power += WIDTHS[i] * arm
	aileron = deg_to_rad(def.roll_rate) / def.cruise_speed * damping / power
	body_side = area * 0.35
	body_turn = shape.length * 0.03
	var destabilising: float = body_side * body_turn
	rudder = RUDDER_SLIP * (1.0 - destabilising / (fin_lift * shape.tail_arm))
