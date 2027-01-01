# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## What wing and engine of an aircraft can really give (M8-86, docs/17-flight-physics.md §6). An AI aircraft flies the
## simple flight of `FlightModel`; this keeps it from turning, climbing and accelerating beyond its own physics, so that
## it meets a pilot of `SegmentDynamics` on equal terms. Pure logic, solved once per aircraft.
##
##   turn        g sqrt(n^2 - 1) / v with the load factor of the wing n = q S cl_max SAFE / (m g), at most MOST_LOAD
##   energy      m dv/dt <= full thrust(v) - q S (cd0 + k cl^2) - m g sin(climb)
## A hard turn costs speed until thrust and drag are equal: that is the best sustained turn.
class_name FlightEnvelope
extends RefCounted

const POINTS: int = 17
## Share of the highest lift that a careful pilot uses.
const SAFE: float = 0.9
## Load factor that a pilot bears for long.
const MOST_LOAD: float = 5.5
## Not even at the lowest speed does an aircraft lose the ability to turn: a shallow turn that costs a little height.
const LEAST_LOAD: float = 1.06
const GRAVITY: float = AirframeSizing.GRAVITY

static var _known: Dictionary[String, FlightEnvelope] = {}

var _slowest: float
var _fastest: float
var _mass: float
var _parasite: float
var _induced: float
var _lift_max: float
## Dynamic pressure times wing area at 1 m/s, N.
var _pressure: float
var _thrust: PackedFloat32Array = PackedFloat32Array()


## Envelope of `def`; null without an airframe and a flight profile (drones).
static func of(def: AircraftDef) -> FlightEnvelope:
	if def.airframe == null or def.flight_profile == null:
		return null
	# Upgrades and difficulty make copies of a definition with other speeds.
	var key: String = "%s %.3f %.3f %.3f" % [def.id, def.min_speed, def.cruise_speed, def.max_speed]
	if not _known.has(key):
		_known[key] = FlightEnvelope.new(def)
	return _known[key]


func _init(def: AircraftDef) -> void:
	_slowest = def.min_speed
	_fastest = def.max_speed
	var shape: AirframeDef = def.flight_profile.airframe(def.airframe)
	var sizing: AirframeSizing = AirframeSizing.new(def, shape, def.flight_profile)
	var plant: PowerPlant = PowerPlant.new(shape, sizing, def.cruise_speed, def.max_speed)
	var density: float = AirframeSizing.SEA_LEVEL_DENSITY
	_mass = sizing.mass
	_parasite = sizing.parasite
	_induced = sizing.induced
	_lift_max = def.flight_profile.lift_max * SAFE
	_pressure = 0.5 * density * sizing.area
	for i: int in POINTS:
		_thrust.append(plant.full_thrust(lerpf(_slowest, _fastest, i / float(POINTS - 1)), density))


## Fastest turn that the wing gives at `speed`, deg/s.
func turn_limit(speed: float) -> float:
	var load_factor: float = clampf(_pressure * speed * speed * _lift_max / (_mass * GRAVITY), LEAST_LOAD, MOST_LOAD)
	return rad_to_deg(GRAVITY * sqrt(load_factor * load_factor - 1.0) / speed)


## Fastest change of `speed` (m/s²) with full power in this turn (deg/s) and climb (m/s); negative = it gets slower.
## High up (`HighFlight`) `speed` is the one that gives the same pressure near the ground, and the thrust is `pull`
## times as large; `turn_rate` and `climb` are given for that speed too.
func acceleration(speed: float, turn_rate: float, climb: float, pull: float = 1.0) -> float:
	var sideways: float = deg_to_rad(turn_rate) * speed / GRAVITY
	var pressure: float = _pressure * speed * speed
	var coefficient: float = minf(sqrt(1.0 + sideways * sideways) * _mass * GRAVITY / pressure, _lift_max)
	var drag: float = pressure * (_parasite + _induced * coefficient * coefficient)
	return (_full_thrust(speed) * pull - drag) / _mass - GRAVITY * climb / sqrt(speed * speed + climb * climb)


## Bank angle of a clean level turn, deg.
static func bank(turn_rate: float, speed: float) -> float:
	return rad_to_deg(atan(deg_to_rad(turn_rate) * speed / GRAVITY))


func _full_thrust(speed: float) -> float:
	var place: float = clampf((speed - _slowest) / maxf(_fastest - _slowest, 0.001), 0.0, 1.0) * (POINTS - 1)
	var before: int = mini(int(place), POINTS - 2)
	return lerpf(_thrust[before], _thrust[before + 1], place - before)
