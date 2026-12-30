# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One climb to the service ceiling (M8-100), flown the way a person with a keyboard does it: full power, short taps on
## the stick until the nose is up, then hands off to the end. The flight goes on for `STAY_S` after the arrival. Used
## by `tools/climb_report.gd` and the unit tests.
class_name ClimbTest
extends RefCounted

const DT: float = 1.0 / 60.0
const HEADER: String = "aircraft              time  speed at the top  slowest   jerk   push  shake  highest  at the end"
const LONGEST_S: float = 1800.0
const STAY_S: float = 150.0
## A tap: length, strength, and the pause after it, s.
const TAP_S: float = 0.15
const TAP: float = 0.5
const PAUSE_S: float = 0.6
## The pilot lets go for good when the path is this steep.
const CLIMB_DEG: float = 12.0
## The aircraft still answers to the last tap for this long, s.
const AFTER_TAP_S: float = 2.5
## Limits of a smooth and certain climb with the hands off: change of the load within `JERK_S` (g), distance of the load
## from the one of a steady climb (g), speed against the stalling speed.
const JERK_S: float = 0.5
const MOST_JERK_G: float = 0.12
const MOST_PUSH_G: float = 0.25
const LEAST_SPEED: float = 1.05

var traces: bool = false
var seconds: float = 0.0
var has_arrived: bool = false
## Lowest speed below the ceiling against the stalling speed at that height.
var slowest: float = INF
var jerk: float = 0.0
var push: float = 0.0
var shake: float = 0.0
var highest: float = 0.0
## Speed (m/s) and thrust (N) on arrival at FADE, and speed, height and the hardest shaking of the time after it.
var arrival_speed: float = 0.0
var arrival_thrust: float = 0.0
var end_speed: float = 0.0
var end_height: float = 0.0
var end_thrust: float = 0.0
var end_shake: float = 0.0

var _flights: FlightValidation
## Loads of the last `JERK_S`, a ring.
var _loads: PackedFloat32Array = PackedFloat32Array()
var _place: int = 0
var _flown: float = 0.0
var _is_climbing: bool = false
var _tap: float = 0.0
var _tap_left: float = 0.0
var _rest: float = 0.0


func _init(def: AircraftDef) -> void:
	_flights = FlightValidation.new(def)


func run(from: float) -> void:
	_flights.start("climb", 0.0, from)
	_flights.physics.has_fixed_trim = false
	while seconds < LONGEST_S and _flights.flight.position.y < HighAir.FADE:
		_tick()
		seconds += DT
		_watch_climb()
	has_arrived = _flights.flight.position.y >= HighAir.FADE
	arrival_speed = _flights.flight.speed
	arrival_thrust = _flights.physics.plant.thrust
	var stay: int = roundi(STAY_S / DT) if has_arrived else 0
	for i: int in stay:
		_tick()
		end_shake = maxf(end_shake, _flights.physics.buffet())
	end_speed = _flights.flight.speed
	end_height = _flights.flight.position.y


func line() -> String:
	return (
		"%5.1f min %6.0f km/h %8.2f %6.3f %6.3f %6.2f %8.0f m  %5.0f km/h %6.0f m shake %.2f"
		% [
			seconds / 60.0,
			arrival_speed * 3.6,
			slowest,
			jerk,
			push,
			shake,
			highest,
			end_speed * 3.6,
			end_height,
			end_shake
		]
	)


func errors() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if not has_arrived:
		out.append("does not reach %d m, only %d m" % [HighAir.FADE, highest])
	if slowest < LEAST_SPEED:
		out.append("gets as slow as %.2f times the stalling speed" % slowest)
	if jerk > MOST_JERK_G:
		out.append("jerks by %.2f g with the hands off" % jerk)
	if push > MOST_PUSH_G:
		out.append("is pushed by %.2f g with the hands off" % push)
	if shake > 0.01:
		out.append("shakes below %d m" % HighAir.FADE)
	if highest > HighAir.TOP + 0.01:
		out.append("passes %d m" % HighAir.TOP)
	if has_arrived and (end_shake < 0.05 or end_shake > HighAir.BUFFET + 0.05):
		out.append("the shaking below the ceiling is %.2f" % end_shake)
	return out


func _tick() -> void:
	var flight: FlightModel = _flights.flight
	_rest -= DT
	_tap_left -= DT
	if _tap_left <= 0.0:
		_tap = 0.0
	if _rest <= 0.0:
		if not _is_climbing and _flights.physics.path_pitch(flight) < CLIMB_DEG:
			_tap = TAP
			_tap_left = TAP_S
			_rest = PAUSE_S
		else:
			_is_climbing = true
	_flights.fly(FlightValidation.intent(0.0, _tap, 1.0), DT)
	_flown += DT
	highest = maxf(highest, flight.position.y)
	var every: int = 1800 if flight.position.y < HighAir.FADE - 60.0 else 180
	if traces and roundi(_flown / DT) % every == 0:
		print(
			(
				"  %5.0f s %6.0f m %5.0f km/h climb %5.1f m/s path %5.1f attack %4.1f thrust %6.0f N power %.2f rpm %.0f bank %.1f"
				% [
					_flown,
					flight.position.y,
					flight.speed * 3.6,
					flight.vertical_speed,
					_flights.physics.path_pitch(flight),
					rad_to_deg(_flights.physics.attack),
					_flights.physics.plant.thrust,
					_flights.physics.power,
					_flights.physics.plant.rpm(),
					flight.bank
				]
			)
		)


func _watch_climb() -> void:
	var flight: FlightModel = _flights.flight
	# The air is thinner here than at sea level, for which the stalling speed is given.
	var thinner: float = sqrt(AirframeSizing.SEA_LEVEL_DENSITY / HighAir.density(flight.position.y))
	slowest = minf(slowest, flight.speed / (flight.def.min_speed * thinner))
	shake = maxf(shake, _flights.physics.buffet())
	if _tap_left >= -AFTER_TAP_S:
		_loads.clear()
		_place = 0
		return
	var straight: float = cos(deg_to_rad(_flights.physics.path_pitch(flight)))
	var now: float = _flights.physics.load_factor - straight
	push = maxf(push, absf(now))
	if _loads.size() < roundi(JERK_S / DT):
		_loads.append(now)
		return
	var change: float = absf(now - _loads[_place])
	_loads[_place] = now
	_place = (_place + 1) % _loads.size()
	if traces and change > maxf(jerk, 0.08):
		print("  jerk %.2f g at %.1f s, %.0f m" % [change, seconds, flight.position.y])
	jerk = maxf(jerk, change)
