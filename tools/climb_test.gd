# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One climb to the service ceiling (M8-100, M8-101), flown the way a person with a keyboard does it: full power, and
## one of the `Pilot`s. The flight goes on for `STAY_S` after the arrival. For `tools/climb_report.gd` and the tests.
class_name ClimbTest
extends RefCounted

## GENTLE = short taps until the nose is up, then hands off to the end. STEEP = the nose is pulled up by STEEP_DEG and
## left alone. RESTLESS = a pull of RESTLESS_S all the way, as far as a pull of a second turned the nose before `Vigor`
## (M8-108; longer ones end in a loop, as they should). ASTRAY = as STEEP, but the ailerons are touched during the pull.
enum Pilot { GENTLE = 0, STEEP = 1, RESTLESS = 2, ASTRAY = 3 }

const DT: float = 1.0 / 60.0
const STEEP_DEG: float = 50.0
const TOUCH_S: float = 0.25 / Vigor.ROLL
## Time that the steep pull may last: an aircraft that cannot raise its nose so far lets go then.
const LONGEST_PULL_S: float = 6.0
const RESTLESS_S: Vector2 = Vector2(1.0 / Vigor.TIMES, 6.0)
## Most bank of a pilot who has not touched the ailerons, as long as the nose points up by less than STEEPEST_DEG, and
## the most change of a bank, which has to stay as it was let go (M8-103), from CALM_S to ASTRAY_S, degrees.
const MOST_BANK: float = 30.0
const STEEPEST_DEG: float = 65.0
const ASTRAY_BANK: float = 4.0
const CALM_S: float = 9.0
const ASTRAY_S: float = 15.0
## Least speed after a steep pull against the stalling speed.
const LEAST_STEEP_SPEED: float = 1.0
## Longest climbs from 500 m, s.
const LONGEST_LIGHT_S: float = 420.0
const LONGEST_HEAVY_S: float = 720.0
## A pilot who goes on pulling needs longer: this multiple.
const RESTLESS_TIME: float = 2.0
const HEADER: String = (
	"aircraft             pilot     time  speed at the top  slowest   jerk   push  shake  highest" + "  at the end"
)
const LONGEST_S: float = 900.0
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

var pilot: Pilot = Pilot.GENTLE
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
## Largest bank, and how far it has moved by itself between CALM_S and ASTRAY_S, degrees.
var most_bank: float = 0.0
var late_bank: float = 0.0
var _calm_bank: float = 0.0
## Stick of a key or a stick held to its stop.
var _full_pull: float = ControlIntent.pull_by_hand(1.0, 0.0)
var _air: HighAir
var _is_heavy: bool = false

var _flights: FlightValidation
## Loads of the last `JERK_S`, a ring.
var _loads: PackedFloat32Array = PackedFloat32Array()
var _place: int = 0
var _flown: float = 0.0
var _is_climbing: bool = false
var _tap: float = 0.0
var _tap_left: float = 0.0
var _rest: float = 0.0


func _init(def: AircraftDef, p_pilot: Pilot = Pilot.GENTLE) -> void:
	_flights = FlightValidation.new(def)
	_air = HighAir.of(def)
	_is_heavy = def.role == AircraftDef.Role.BOMBER
	pilot = p_pilot


func run(from: float) -> void:
	_flights.start("climb", 0.0, from)
	_flights.physics.has_fixed_trim = false
	while seconds < LONGEST_S and _flights.flight.position.y < _air.fade_from:
		_tick()
		seconds += DT
		_watch_climb()
	has_arrived = _flights.flight.position.y >= _air.fade_from
	arrival_speed = _flights.flight.speed
	arrival_thrust = _flights.physics.plant.thrust
	var stay: int = roundi(STAY_S / DT) if has_arrived else 0
	for i: int in stay:
		_tick()
		# The shaking ends when the aircraft flies level (M8-106).
		if i > stay / 2:
			end_shake = maxf(end_shake, _flights.physics.buffet())
	end_speed = _flights.flight.speed
	end_height = _flights.flight.position.y


func line() -> String:
	return (
		"%s %5.1f min %6.0f km/h %8.2f %6.3f %6.3f %6.2f %8.0f m  %5.0f km/h %6.0f m shake %.2f bank %3.0f"
		% [
			str(Pilot.keys()[pilot]).rpad(8),
			seconds / 60.0,
			arrival_speed * 3.6,
			slowest,
			jerk,
			push,
			shake,
			highest,
			end_speed * 3.6,
			end_height,
			end_shake,
			most_bank,
		]
	)


func errors() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if not has_arrived:
		out.append("does not reach %d m, only %d m" % [_air.fade_from, highest])
	if (
		seconds
		> (LONGEST_HEAVY_S if _is_heavy else LONGEST_LIGHT_S) * (RESTLESS_TIME if pilot == Pilot.RESTLESS else 1.0)
	):
		out.append("needs %.1f minutes" % (seconds / 60.0))
	if most_bank > MOST_BANK and pilot != Pilot.ASTRAY:
		out.append("banks by %.0f degrees" % most_bank)
	if late_bank > ASTRAY_BANK and pilot != Pilot.RESTLESS:
		out.append("the bank moves by %.0f degrees with the stick free" % late_bank)
	if slowest < (LEAST_SPEED if pilot == Pilot.GENTLE else LEAST_STEEP_SPEED):
		out.append("gets as slow as %.2f times the stalling speed" % slowest)
	if pilot == Pilot.GENTLE and jerk > MOST_JERK_G:
		out.append("jerks by %.2f g with the hands off" % jerk)
	if pilot == Pilot.GENTLE and push > MOST_PUSH_G:
		out.append("is pushed by %.2f g with the hands off" % push)
	if pilot == Pilot.GENTLE and shake > 0.01:
		out.append("shakes below %d m" % _air.fade_from)
	if highest > _air.top + 0.01:
		out.append("passes %d m" % _air.top)
	if pilot != Pilot.RESTLESS and has_arrived and end_shake > 0.05:
		out.append("the shaking in level flight below the ceiling is %.2f" % end_shake)
	return out


func _tick() -> void:
	var flight: FlightModel = _flights.flight
	_flights.fly(_steer(flight), DT)
	_flown += DT
	highest = maxf(highest, flight.position.y)
	if absf(flight.pitch) < STEEPEST_DEG:
		most_bank = maxf(most_bank, absf(flight.bank))
	if _flown < CALM_S:
		_calm_bank = flight.bank
	elif _flown < ASTRAY_S:
		late_bank = maxf(late_bank, absf(wrapf(flight.bank - _calm_bank, -180.0, 180.0)))
	var every: int = 1800 if flight.position.y < _air.fade_from - 60.0 else 180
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


func _steer(flight: FlightModel) -> ControlIntent:
	if pilot == Pilot.GENTLE:
		_tap_gently(flight)
		return FlightValidation.intent(0.0, _tap, 1.0)
	if pilot == Pilot.RESTLESS and not has_arrived:
		return FlightValidation.intent(0.0, _full_pull if fmod(_flown, RESTLESS_S.y) < RESTLESS_S.x else 0.0, 1.0)
	_is_climbing = _is_climbing or flight.pitch > STEEP_DEG or _flown > LONGEST_PULL_S
	var roll: float = 1.0 if pilot == Pilot.ASTRAY and absf(_flown - 1.0) < TOUCH_S * 0.5 else 0.0
	return FlightValidation.intent(roll, 0.0 if _is_climbing else _full_pull, 1.0)


func _tap_gently(flight: FlightModel) -> void:
	_rest -= DT
	_tap_left -= DT
	if _tap_left <= 0.0:
		_tap = 0.0
	if _rest > 0.0:
		return
	if not _is_climbing and _flights.physics.path_pitch(flight) < CLIMB_DEG:
		_tap = TAP
		_tap_left = TAP_S
		_rest = PAUSE_S
	else:
		_is_climbing = true


func _watch_climb() -> void:
	var flight: FlightModel = _flights.flight
	# The air is thinner here than at sea level, for which the stalling speed is given.
	var thinner: float = sqrt(AirframeSizing.SEA_LEVEL_DENSITY / _air.density(flight.position.y))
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
