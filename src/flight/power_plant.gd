# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Engines of an aircraft with segment physics (M8-86, docs/17-flight-physics.md §6). Pure logic, no scene tree.
##
## Propeller: the revolutions are a state of their own. Engine torque and the torque of the air on the blades speed the
## shaft up or slow it down, so the propeller answers to the power and to the airspeed:
##   blades      one blade element at 3/4 of the radius with its own angle of attack; it stalls, gives negative thrust
##               and drives the engine when the airspeed is high for its pitch (windmilling).
##   inflow      the air that the disc accelerates (momentum theory); fully developed it doubles at the tail.
##   governor    turns the blades to hold the revolutions that belong to the lever, between a fine and a coarse stop.
##   engine      torque by the lever and the density of the air, less friction. With the ignition off only friction and
##               compression are left: a single propeller goes to its coarsest stop, those of several engines feather.
## Turbine: thrust follows the lever with the lag of the rotor; switched off it windmills slowly and costs some drag.
##
## The power of the engines comes from the profile. Towards the top speed the blades reach their coarsest angle, the
## propeller cannot take the power any more, the revolutions reach their limit and the thrust falls to the drag of the
## airframe. Below it the thrust is that of the power: large when slow; it carries an aircraft over the top of a loop.
##
## A single propeller whose engine is off is stopped by the compression of the cylinders and stands across the wind: it
## brakes. In a dive the wind is strong enough to turn it again. All engines of an aircraft share one
## lever and one switch. The state is `pack()`; everything else follows from it.
class_name PowerPlant
extends RefCounted

## power, spin, blade, inflow, ignition.
const STATE_SIZE: int = 5
const SWITCHED_OFF: float = -1.0
## Place of the blade element as a share of the radius.
const STATION: float = 0.75
const BLADE_SLOPE: float = 5.6
const BLADE_DRAG: float = 0.011
const BLADE_DRAG_BY_LIFT: float = 0.018
## Angles between which the flow leaves the blades, rad, and the forces of the separated flow.
const BLADE_STALL: Vector2 = Vector2(0.21, 0.42)
const PLATE_LIFT: float = 1.0
const PLATE_DRAG: float = 1.5
## Lift coefficient of the blades with full power at cruising speed: chooses their area.
const DESIGN_LIFT: float = 0.65
## The limiter takes the power away between the highest revolutions and this share above them.
const OVERSPEED: float = 0.06
## The tips stay below the speed of sound, m/s.
const FASTEST_TIP: float = 285.0
## Guess of the efficiency that sizes the blades.
const CLIMB_EFFICIENCY: float = 0.78
## Revolutions that the governor holds with the lever at idle, as a share of the highest.
const LOWEST_GOVERNED: float = 0.62
const GOVERNOR_GAIN: float = 10.0
## Fastest change of the blade angle, rad/s.
const PITCH_RATE: float = 1.2
const FEATHER_RATE: float = 0.45
const FEATHERED: float = 1.5
## Coarse angle at which the compression brings a single propeller to a stand. Without oil pressure the standing blades
## fall back to STANDING_BLADE, nearly across the wind: a big brake with hardly any torque.
const STOPPED_BLADE: float = 1.0
const STANDING_BLADE: float = 0.2
## While the engine is driving, the governor keeps the blades at least this much ahead of the flow, rad: one that
## speeds up pulls from the first turn instead of braking at its fine stop.
const DRIVING_ANGLE: float = 0.05
## A piston engine answers its throttle as fast as the manifold fills.
const THROTTLE_LAG_S: float = 0.12
const START_PITCH_RATE: float = 2.5
## Friction and compression as a share of the highest torque, opening of the throttle at idle.
const FRICTION: float = 0.05
## Compression of an engine without fuel and with a closed throttle, as a share of the highest torque.
const COMPRESSION: float = 0.6
const IDLE_OPENING: float = 0.06
const STARTER_TORQUE: float = 0.5
## Share of the revolutions that lights the engine, and the time the start takes at least.
const LIGHT_SPIN: float = 0.09
const START_S: float = 0.3
## Way of the lever that still counts as its idle stop.
const LEVER_STOP: float = 0.01
## Moment of inertia of a propeller with light blades: share of the mass of the aircraft x radius².
const SHAFT_MASS: float = 0.0022
const INFLOW_LAG_S: float = 0.06
## Share of the swirl behind the propeller that the wing takes out again: it turns against the torque of the engine.
const WING_RECOVERY: float = 0.85
## Turbine: thrust and revolutions at idle, revolutions and drag when it windmills at top speed, time of the rotor.
const IDLE_THRUST: float = 0.03
const TURBINE_IDLE: float = 0.4
const TURBINE_WINDMILL: float = 0.16
const TURBINE_DRAG: float = 0.035
const ROTOR_LAG_S: float = 2.5
const TURBINE_START_S: float = 1.0
const TURBINE_RPM: float = 11000.0
const SEA_LEVEL_DENSITY: float = 1.225

## Lever with its lag, 0 .. 1.
var power: float = 0.0
## Revolutions as a share of `rated` (propeller) or of the highest (turbine).
var spin: float = 0.0
## Angle of the blades at STATION, rad.
var blade: float = 0.0
## Speed that the disc adds to the air passing through it, m/s.
var inflow: float = 0.0
## 1 = running, between 0 and 1 = the starter turns, 0 = off until the lever leaves idle, SWITCHED_OFF = off until the
## pilot uses the switch.
var ignition: float = 1.0

# Results of the last `measure()`.
## Thrust along the nose, N; negative while the propeller brakes.
var thrust: float = 0.0
## Torque of the engine and of the air on the blades, N m, all propellers together.
var engine_torque: float = 0.0
var air_torque: float = 0.0
## Yawing moment per m/s of flow across the disc, N m (P-factor).
var cross_moment: float = 0.0

## Speed of the aircraft as a multiple of the one that gives the same pressure where the supercharger begins to work
## (`HighAir.stretch`). Inside, blades and turbine are worked out at that height; the same power then gives a thrust
## that is smaller by this factor.
var stretch: float = 1.0
## Power as a multiple of the one at that height (`HighAir.power`).
var charge: float = 1.0

## Multiple of the friction of a running engine: it grows with the density that `Vigor` adds.
var load: float = 1.0
var is_jet: bool = false
## Highest revolutions, rad/s; radius (m), disc area (m²) and blade area (m²) of all propellers.
var rated: float = 1.0
var radius: float = 0.0
var disc: float = 0.0
var blade_area: float = 0.0
## Torque and power of the engines at full lever at sea level, N m and W.
var full_torque: float = 0.0
var full_power: float = 0.0
## Moment of inertia of all shafts, kg m².
var shaft_inertia: float = 0.0
## +1 clockwise seen by the pilot, -1 the other way, 0 = propellers that balance each other.
var turn: int = 0

var _sizing: AirframeSizing
var _shape: AirframeDef
var _top_speed: float = 100.0
var _pitch_range: Vector2 = Vector2.ZERO
var _feathers: bool = false
var _linkage: float = 1.0
## Thrust before `stretch`, N.
var _pull: float = 0.0


func _init(shape: AirframeDef, sizing: AirframeSizing, cruise_speed: float, top_speed: float) -> void:
	_shape = shape
	_sizing = sizing
	_top_speed = top_speed
	is_jet = shape.engine == AirframeDef.EngineKind.JET
	if is_jet:
		# Little happens in the lower half of the lever of a turbine: the thrust grows with a power of the
		# revolutions. The specification counts the lever of a jet as the share of its thrust at top speed.
		var share: float = sizing.level_drag(cruise_speed) / sizing.turbine_thrust(cruise_speed, top_speed)
		var needed_share: float = clampf((share - IDLE_THRUST) / (1.0 - IDLE_THRUST), 0.01, 0.99)
		_linkage = log(needed_share) / log(sizing.level_drag(cruise_speed) / sizing.top_thrust)
		return
	radius = shape.propeller_radius
	turn = shape.propeller_turn if shape.propellers == 1 else 0
	disc = PI * radius * radius * shape.propellers
	rated = minf(shape.propeller_rpm * TAU / 60.0, FASTEST_TIP / radius)
	_feathers = shape.propellers > 1
	shaft_inertia = SHAFT_MASS * sizing.mass * radius * radius
	full_power = sizing.engine_power
	full_torque = full_power / rated
	# Blades that give the thrust of full power in cruising flight at DESIGN_LIFT.
	var needed: float = maxf(full_power * CLIMB_EFFICIENCY / cruise_speed, sizing.top_thrust)
	var through: float = cruise_speed + _steady_inflow(needed, cruise_speed, SEA_LEVEL_DENSITY)
	var along: float = rated * radius * STATION
	var flow: float = atan2(through, along)
	var pressure: float = 0.5 * SEA_LEVEL_DENSITY * (through * through + along * along)
	var push: float = DESIGN_LIFT * cos(flow) - _blade_drag(DESIGN_LIFT) * sin(flow)
	blade_area = needed / (pressure * push)
	# At the coarse stop and with the limiter at work the propeller just holds the top speed.
	var coarse: float = _solve(sizing.top_thrust, top_speed, SEA_LEVEL_DENSITY, 1.0 + OVERSPEED * 0.6).x
	_pitch_range = Vector2(minf(atan2(top_speed * 0.3, along) + 0.03, coarse - 0.05), coarse)
	# The linkage between lever and throttle: cruising flight needs the lever position of the specification.
	var cruise: float = sizing.specified_lever(cruise_speed, top_speed)
	var turns: float = _governed(cruise)
	var torque: float = _solve(sizing.level_drag(cruise_speed), cruise_speed, SEA_LEVEL_DENSITY, turns).y / full_torque
	var opening: float = ((torque + _friction(turns)) / (1.0 + FRICTION) - IDLE_OPENING) / (1.0 - IDLE_OPENING)
	_linkage = log(opening) / log(cruise)


func pack() -> PackedFloat32Array:
	return PackedFloat32Array([power, spin, blade, inflow, ignition])


func restore(state: PackedFloat32Array) -> void:
	power = clampf(state[0], 0.0, 1.0)
	spin = clampf(state[1], 0.0, 2.0)
	blade = clampf(state[2], 0.0, FEATHERED)
	inflow = clampf(state[3], -_top_speed, _top_speed)
	ignition = SWITCHED_OFF if state[4] < 0.0 else minf(state[4], 1.0)


func is_running() -> bool:
	return ignition >= 1.0


func is_starting() -> bool:
	return ignition > 0.0 and ignition < 1.0


## Turns the switch: a running or starting engine stops, a stopped one is started.
func toggle() -> void:
	ignition = SWITCHED_OFF if ignition > 0.0 else 0.001


## The lever at its idle stop cuts the fuel; as soon as it leaves the stop the starter turns the engine again. The
## switch of the pilot goes before the lever.
func follow_lever(lever: float) -> void:
	if lever <= LEVER_STOP and ignition > 0.0:
		ignition = 0.0
	elif lever > LEVER_STOP and ignition == 0.0:
		ignition = 0.001


## Revolutions per minute of propeller or turbine shaft.
func rpm() -> float:
	return spin * (rated * 60.0 / TAU if not is_jet else TURBINE_RPM)


## Steady state of this lever position at `speed`: the start of a flight.
func settle(lever: float, true_speed: float, true_density: float) -> void:
	var speed: float = true_speed / stretch
	var density: float = true_density * stretch * stretch
	power = clampf(lever, 0.0, 1.0)
	ignition = 1.0
	if is_jet:
		spin = _turbine_target(speed)
		_measure(speed, density)
		return
	spin = _governed(power)
	inflow = 0.0
	blade = _pitch_range.x
	var torque: float = _torque_of_engine(density)
	# The thrust that takes this torque; it grows evenly with it.
	var low: float = -_sizing.top_thrust * 0.3
	var high: float = _sizing.top_thrust * 4.0
	for i: int in 24:
		var middle: float = (low + high) * 0.5
		if _solve(middle, speed, density, spin).y < torque:
			low = middle
		else:
			high = middle
	var found: Vector3 = _solve(low, speed, density, spin)
	blade = clampf(found.x, _pitch_range.x, _pitch_range.y)
	inflow = found.z
	_measure(speed, density)


## The state long after the engine was switched off in flight at `speed`.
func stand_still(speed: float, density: float) -> void:
	power = 0.0
	ignition = SWITCHED_OFF
	spin = 0.0 if not is_jet else _turbine_target(speed)
	inflow = 0.0
	blade = FEATHERED if _feathers else STANDING_BLADE
	measure(speed, density)
	ignition = 1.0


## Lever that gives this thrust in steady flight, 0 .. 1.
func lever_for(true_wanted: float, true_speed: float, true_density: float) -> float:
	var wanted: float = true_wanted * stretch / charge if true_wanted > 0.0 else true_wanted
	var speed: float = true_speed / stretch
	var density: float = true_density * stretch * stretch
	if is_jet:
		var share: float = wanted / maxf(_turbine_thrust(speed, density), 1.0)
		return pow(clampf((share - IDLE_THRUST) / (1.0 - IDLE_THRUST), 0.0, 1.0), 1.0 / _linkage)
	var lever: float = 0.5
	for i: int in 10:
		var turns: float = _governed(lever)
		var torque: float = _solve(wanted, speed, density, turns).y / full_torque
		var opening: float = (torque + _friction(turns) * load) / (1.0 + FRICTION) / (density / SEA_LEVEL_DENSITY)
		lever = pow(clampf((opening - IDLE_OPENING) / (1.0 - IDLE_OPENING), 0.0, 1.0), 1.0 / _linkage)
	return lever


## Thrust at full lever in steady flight, N.
func full_thrust(true_speed: float, true_density: float) -> float:
	var speed: float = true_speed / stretch
	var density: float = true_density * stretch * stretch
	if is_jet:
		return _thrust_here(_turbine_thrust(speed, density))
	var torque: float = full_torque * density / SEA_LEVEL_DENSITY
	# Power by speed, with the losses of the blades: one step of Newton's method per round.
	var found: float = _sizing.top_thrust
	for i: int in 8:
		found *= clampf(torque / maxf(_solve(found, speed, density, 1.0).y, 1.0), 0.4, 2.5)
	return _thrust_here(minf(found, _coarse_thrust(speed, density)))


## Thrust at the true speed. The brake of a windmilling propeller depends on the pressure alone.
func _thrust_here(pull: float) -> float:
	return pull * charge / stretch if pull > 0.0 else pull


## Thrust with the blades at their coarse stop and the engine at its highest revolutions, N.
func _coarse_thrust(speed: float, density: float) -> float:
	var along: float = (1.0 + OVERSPEED * 0.6) * rated * radius * STATION
	var out: float = _sizing.top_thrust
	for i: int in 12:
		var through: float = speed + _steady_inflow(out, speed, density)
		var flow: float = atan2(through, along)
		var lift: float = BLADE_SLOPE * minf(_pitch_range.y - flow, BLADE_STALL.x)
		var force: float = 0.5 * density * (through * through + along * along) * blade_area
		out = lerpf(out, force * (lift * cos(flow) - _blade_drag(lift) * sin(flow)), 0.6)
	return out


## Forces of the present state at airspeed `ahead` along the nose.
func measure(ahead: float, density: float) -> void:
	_measure(ahead / stretch, density * stretch * stretch)


func _measure(ahead: float, density: float) -> void:
	if is_jet:
		var full: float = _turbine_thrust(ahead, density)
		var share: float = ahead / _top_speed
		if is_running():
			_pull = full * lerpf(IDLE_THRUST, 1.0, pow(power, _linkage))
		else:
			var drag: float = TURBINE_DRAG * _sizing.top_thrust * share * absf(share) * density / SEA_LEVEL_DENSITY
			_pull = full * pow(power, _linkage) - drag
		thrust = _thrust_here(_pull)
		return
	var through: float = ahead + inflow
	var along: float = spin * rated * radius * STATION
	var fast: float = through * through + along * along
	var flow: float = atan2(through, maxf(along, 0.01))
	var angle: float = blade - flow
	var loose: float = smoothstep(BLADE_STALL.x, BLADE_STALL.y, absf(angle))
	var attached: float = BLADE_SLOPE * clampf(angle, -BLADE_STALL.y, BLADE_STALL.y)
	var lift: float = lerpf(attached, PLATE_LIFT * sin(2.0 * angle), loose)
	var drag: float = lerpf(_blade_drag(attached), PLATE_DRAG * sin(angle) * sin(angle), loose)
	var force: float = 0.5 * density * fast * blade_area
	_pull = force * (lift * cos(flow) - drag * sin(flow))
	thrust = _thrust_here(_pull)
	air_torque = force * (lift * sin(flow) + drag * cos(flow)) * radius * STATION
	engine_torque = _torque_of_engine(density)
	# The blade that goes down meets the air faster and at a larger angle than the one that goes up.
	cross_moment = 0.5 * radius * STATION * density * blade_area
	cross_moment *= along * lift + 0.5 * BLADE_SLOPE * maxf(through, 0.0) * (1.0 - loose)
	cross_moment /= stretch


## Goes on by `h` seconds with the lever at `lever` (0 .. 1); `ahead` as in `measure()`, which has to come before.
func step(lever: float, true_ahead: float, true_density: float, h: float) -> void:
	var ahead: float = true_ahead / stretch
	var density: float = true_density * stretch * stretch
	var wanted: float = lever if is_running() else 0.0
	power = lerpf(power, wanted, 1.0 - exp(-h / (_shape.spool_time if is_jet else THROTTLE_LAG_S)))
	if is_jet:
		_step_turbine(ahead, h)
		return
	inflow = lerpf(inflow, _steady_inflow(_pull, ahead, density), 1.0 - exp(-h / INFLOW_LAG_S))
	_turn_blades(ahead, h)
	var drive: float = engine_torque - air_torque
	if is_starting():
		drive += STARTER_TORQUE * full_torque * clampf(2.0 - spin / LIGHT_SPIN, 0.0, 1.0)
		if spin >= LIGHT_SPIN:
			ignition = minf(ignition + h / START_S, 1.0)
	# Compression holds a stopped engine until the air is strong enough to turn it.
	if spin <= 0.004 and not is_starting() and absf(air_torque) <= full_torque * COMPRESSION:
		spin = 0.0
		return
	spin = clampf(spin + drive / shaft_inertia / rated * h, 0.0, 1.6)


func _turn_blades(ahead: float, h: float) -> void:
	var rate: float = PITCH_RATE
	var goal: float = blade
	if is_running():
		var error: float = spin - _governed(power)
		blade += clampf(error * GOVERNOR_GAIN, -rate, rate) * h
		blade = clampf(blade, _pitch_range.x, maxf(_pitch_range.y, blade - rate * h))
		if power > IDLE_OPENING:
			blade = maxf(blade, minf(_flow_angle(ahead) + DRIVING_ANGLE, _pitch_range.y))
		return
	if is_starting():
		goal = clampf(_flow_angle(ahead) + DRIVING_ANGLE, _pitch_range.x, _pitch_range.y)
		rate = START_PITCH_RATE
	else:
		goal = FEATHERED if _feathers else (STOPPED_BLADE if spin > 0.0 else STANDING_BLADE)
		rate = FEATHER_RATE
	blade = move_toward(blade, goal, rate * h)


## Angle of the air that meets the blades against their plane, rad.
func _flow_angle(ahead: float) -> float:
	return atan2(maxf(ahead + inflow, 0.0), maxf(spin * rated * radius * STATION, 1.0))


func _step_turbine(ahead: float, h: float) -> void:
	var goal: float = _turbine_target(ahead)
	if is_starting():
		goal = maxf(goal, LIGHT_SPIN * 3.0)
		if spin >= LIGHT_SPIN:
			ignition = minf(ignition + h / TURBINE_START_S, 1.0)
	var lag: float = _shape.spool_time if is_running() and spin > TURBINE_IDLE * 0.9 else ROTOR_LAG_S
	spin = lerpf(spin, goal, 1.0 - exp(-h / lag))


func _turbine_target(ahead: float) -> float:
	if is_running():
		return lerpf(TURBINE_IDLE, 1.0, power)
	return TURBINE_WINDMILL * clampf(ahead / _top_speed, 0.0, 1.5)


func _turbine_thrust(speed: float, density: float) -> float:
	return _sizing.turbine_thrust(speed, _top_speed) * density / SEA_LEVEL_DENSITY


## Revolutions that the governor holds at this lever position.
static func _governed(lever: float) -> float:
	return lerpf(LOWEST_GOVERNED, 1.0, lever)


static func _friction(turns: float) -> float:
	return FRICTION * (0.5 + 0.5 * turns)


func _torque_of_engine(density: float) -> float:
	if not is_running():
		return -full_torque * (FRICTION if is_starting() else COMPRESSION) if spin > 0.0 else 0.0
	var gas: float = (1.0 + FRICTION) * lerpf(IDLE_OPENING, 1.0, pow(power, _linkage)) * density / SEA_LEVEL_DENSITY
	gas *= clampf((1.0 + OVERSPEED - spin) / OVERSPEED, 0.0, 1.0)
	return (gas - _friction(spin) * load) * full_torque


static func _blade_drag(lift: float) -> float:
	return BLADE_DRAG + BLADE_DRAG_BY_LIFT * lift * lift


func _steady_inflow(push: float, ahead: float, density: float) -> float:
	var speed: float = maxf(ahead, 0.0)
	var inside: float = speed * speed + 2.0 * push / (density * disc)
	return (sqrt(maxf(inside, speed * speed * 0.25)) - speed) * 0.5


## Blade angle, torque and inflow of steady flight with this thrust, by the attached flow of the blades.
func _solve(wanted: float, speed: float, density: float, turns: float) -> Vector3:
	var pushed: float = _steady_inflow(wanted, speed, density)
	var through: float = speed + pushed
	var along: float = maxf(turns * rated * radius * STATION, 1.0)
	var flow: float = atan2(through, along)
	var force: float = 0.5 * density * (through * through + along * along) * blade_area
	var lift: float = 0.0
	for i: int in 4:
		lift = (wanted / force + _blade_drag(lift) * sin(flow)) / cos(flow)
	var torque: float = force * (lift * sin(flow) + _blade_drag(lift) * cos(flow)) * radius * STATION
	return Vector3(flow + lift / BLADE_SLOPE, torque, pushed)


## Weight of the aircraft that the engines have to move, N.
func weight() -> float:
	return _sizing.mass * AirframeSizing.GRAVITY


## Speed that the propeller adds to the flow at the tail, m/s.
func slipstream() -> float:
	return 2.0 * inflow * stretch


## Angle by which the slipstream still turns behind the wing, rad, positive in the sense of `turn`.
func swirl(true_ahead: float, true_density: float) -> float:
	if is_jet or turn == 0:
		return 0.0
	var ahead: float = true_ahead / stretch
	var density: float = true_density * stretch * stretch
	var through: float = maxf(ahead + inflow, 5.0)
	var around: float = air_torque / (density * disc * through * radius * 0.7)
	return (1.0 - WING_RECOVERY) * around / maxf(ahead + 2.0 * inflow, 5.0)


## Moment of the engine around the long axis of the airframe that is left after the wing has straightened the
## slipstream, N m; positive in the sense of `turn` = against the rotation of the propeller.
func body_torque(separated: float) -> float:
	return engine_torque - air_torque * WING_RECOVERY * (1.0 - separated)


## Angular momentum of the shafts, kg m²/s, with the sign of `turn`.
func momentum() -> float:
	return shaft_inertia * spin * rated * turn
