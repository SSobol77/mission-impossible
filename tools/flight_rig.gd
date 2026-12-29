# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Test stand of the real scale flight (M8-84, docs/17-flight-physics.md §9): one aircraft over an endless plain, in air
## of constant density, without wind and guards. Used by the qualification cases and the calibration of the profiles.
class_name FlightRig
extends RefCounted

const DT: float = 1.0 / 60.0
const HEIGHT: float = 1000.0
const COLUMNS: PackedStringArray = [
	"time_s",
	"x",
	"height",
	"z",
	"heading",
	"pitch",
	"bank",
	"airspeed",
	"climb",
	"attack_deg",
	"slip_deg",
	"roll_rate",
	"pitch_rate",
	"yaw_rate",
	"stick_roll",
	"stick_pitch",
	"pedals",
	"lever",
	"assist",
	"aileron",
	"elevator_rad",
	"rudder",
	"power",
	"load_factor",
	"lift_coefficient",
	"drag_coefficient",
	"stall_left",
	"stall_right",
	"mass_kg",
]

var def: AircraftDef
var flight: FlightModel
var physics: SegmentDynamics
var delta: float = DT
## Steps of the solver in one tick: 2 = 120 Hz, 4 = 240 Hz.
var substeps: int = SegmentDynamics.SUBSTEPS
var telemetry: Array[PackedStringArray] = []
var records: bool = false

var _bank_sum: float = 0.0
var _pitch_sum: float = 0.0
var _slip_sum: float = 0.0
var _power_sum: float = 0.0


func _init(p_def: AircraftDef) -> void:
	def = p_def
	reset()


## Trimmed level flight at the cruising speed of the sheet.
func reset(height: float = HEIGHT) -> void:
	flight = FlightModel.new(def, _high_bands())
	physics = SegmentDynamics.new(def)
	physics.always_real_scale = true
	physics.has_uniform_air = true
	physics.substeps = substeps
	flight.airframe = physics
	flight.reset(Vector2.ZERO, 0.0)
	flight.position.y = height
	flight.anchor_height = height
	settle()


## Takes the present path and speed as the start of a trimmed flight.
func settle() -> void:
	_bank_sum = 0.0
	_pitch_sum = 0.0
	_slip_sum = 0.0
	_power_sum = 0.0
	physics.reset()
	physics.take_attitude(flight)
	# The first step chooses the scale; take it now, so that the start can be read and disturbed.
	physics.prepare(flight)


static func _high_bands() -> AltitudeBandsDef:
	var bands: AltitudeBandsDef = AltitudeBandsDef.new()
	bands.low_height = 30.0
	bands.mid_height = 8000.0
	bands.high_height = 8200.0
	return bands


static func manual(roll: float, pitch: float, yaw: float = 0.0, lever: float = 0.0) -> ControlIntent:
	var out: ControlIntent = ControlIntent.new()
	out.assist = false
	out.by_hand = true
	out.steer = Vector2(roll, lever)
	out.pitch = pitch
	out.yaw = yaw
	return out


static func assisted(roll: float, lever: float = 0.0) -> ControlIntent:
	var out: ControlIntent = ControlIntent.new()
	out.assist = true
	out.steer = Vector2(roll, lever)
	return out


## Flies `seconds` with the intent, or with the one that `pilot` returns before every tick; `watch` runs after it.
func fly(controls: ControlIntent, seconds: float, watch: Callable = Callable(), pilot: Callable = Callable()) -> void:
	for i: int in roundi(seconds / delta):
		var intent: ControlIntent = controls
		if pilot.is_valid():
			intent = pilot.call()
		flight.step(intent, delta)
		if records:
			telemetry.append(_row(intent))
		if watch.is_valid():
			watch.call()


## Body rates in deg/s: roll to the right, nose up, nose to the right.
func rates() -> Vector3:
	var s: PackedFloat32Array = physics.pack()
	return Vector3(-rad_to_deg(s[5]), rad_to_deg(s[3]), -rad_to_deg(s[4]))


## A careful test pilot: holds bank (deg), climb rate and, with `wanted_speed` > 0, the airspeed. It only moves stick,
## pedals and lever, within their travel; the integrals stop at the stops.
func hold(bank: float, climb: float, wanted_speed: float, lever: float = 0.0) -> ControlIntent:
	var turning: Vector3 = rates()
	var stiff: float = physics.sizing.corner_speed / maxf(flight.speed, 1.0)
	var bank_error: float = wrapf(bank - flight.bank, -180.0, 180.0)
	var roll: float = clampf((clampf(bank_error * 1.5, -20.0, 20.0) - turning.x) * 3.0 / def.roll_rate, -1.0, 1.0)
	_bank_sum = clampf(_bank_sum + bank_error * delta * 0.02, -0.3, 0.3)
	var climb_error: float = climb - flight.vertical_speed
	# Pitch rate of a level turn at this bank.
	var turn: float = rad_to_deg(AirframeSizing.GRAVITY / maxf(flight.speed, 1.0))
	turn *= sin(deg_to_rad(flight.bank)) * tan(deg_to_rad(clampf(flight.bank, -70.0, 70.0)))
	var wanted_rate: float = turn + clampf(climb_error * 40.0 / maxf(flight.speed, 1.0), -4.0, 4.0)
	_pitch_sum = clampf(_pitch_sum + (wanted_rate - turning.y) * delta * 0.12 * stiff, -1.0, 1.0)
	var pull: float = clampf(_pitch_sum + (wanted_rate - turning.y) * 0.05 * stiff, -1.0, 1.0)
	_slip_sum = clampf(_slip_sum + physics.slip * delta * 0.5, -0.6, 0.6)
	var feet: float = clampf(physics.slip * 1.5 + _slip_sum, -1.0, 1.0)
	if wanted_speed > 0.0:
		var error: float = wanted_speed - flight.speed
		_power_sum = clampf(_power_sum + error * delta * 0.05, -1.0, 1.0)
		lever = clampf(_power_sum + error * 0.25, -1.0, 1.0)
	return manual(clampf(roll + _bank_sum, -1.0, 1.0), pull, feet, lever)


## Largest rate around `axis` (0 roll, 1 pitch, 2 yaw) in the direction of the command, from trimmed flight.
func step_response(axis: int, command: float, seconds: float) -> float:
	reset()
	var controls: ControlIntent = manual(
		command if axis == 0 else 0.0, command if axis == 1 else 0.0, command if axis == 2 else 0.0
	)
	var most: Array[float] = [-INF]
	fly(controls, seconds, func() -> void: most[0] = maxf(most[0], rates()[axis] * signf(command)))
	return most[0]


## Lift and drag coefficient of the whole aircraft in the last step.
func coefficients() -> Vector2:
	var angle: float = physics.attack - physics.sizing.incidence
	var force: Vector3 = physics.air_force
	var lift: float = force.y * cos(angle) - force.z * sin(angle)
	var drag: float = force.z * cos(angle) + force.y * sin(angle)
	var pressure: float = 0.5 * AirframeSizing.SEA_LEVEL_DENSITY * flight.speed * flight.speed * physics.sizing.area
	return Vector2(lift, drag) / maxf(pressure, 1.0)


func full_thrust() -> float:
	var sizing: AirframeSizing = physics.sizing
	return (
		sizing.top_thrust * sizing.thrust_shape(def.flight_profile.airframe(def.airframe), flight.speed, def.max_speed)
	)


## Lever position (-1 .. 1) that gives this share of the full power.
func lever_of(share: float) -> float:
	var cruise: float = physics.cruise_power()
	var wanted: float = clampf(share, 0.0, 1.0)
	return (wanted - cruise) / (1.0 - cruise) if wanted > cruise else wanted / cruise - 1.0


func energy() -> float:
	var s: PackedFloat32Array = physics.pack()
	var speed: Vector3 = Vector3(s[0], s[1], s[2])
	var spin: Vector3 = Vector3(s[3], s[4], s[5])
	var mass: float = physics.sizing.mass
	return (
		0.5 * mass * speed.length_squared()
		+ mass * AirframeSizing.GRAVITY * flight.position.y
		+ 0.5 * spin.dot(physics.sizing.inertia * spin)
	)


func _row(intent: ControlIntent) -> PackedStringArray:
	var s: PackedFloat32Array = physics.pack()
	var turning: Vector3 = rates()
	var air: Vector2 = coefficients()
	var row: PackedStringArray = PackedStringArray()
	for value: float in [
		telemetry.size() * delta,
		flight.position.x,
		flight.position.y,
		flight.position.z,
		flight.heading,
		flight.pitch,
		flight.bank,
		flight.speed,
		flight.vertical_speed,
		rad_to_deg(physics.attack - physics.sizing.incidence),
		rad_to_deg(physics.slip),
		turning.x,
		turning.y,
		turning.z,
		intent.steer.x,
		intent.pitch,
		intent.yaw,
		intent.steer.y,
		float(intent.assist),
		s[6],
		s[7],
		s[8],
		s[9],
		physics.load_factor,
		air.x,
		air.y,
		s[11],
		s[12],
		physics.sizing.mass,
	]:
		row.append("%.5f" % value)
	return row
