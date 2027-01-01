# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Lifts the simple flight of an AI aircraft from the height bands of a mission to every height up to its ceiling
## (M8-101, docs/17-flight-physics.md §10). The bands reach 300 m; air combat in the slim version happens at thousands
## of metres. `FlightModel` goes on flying in its bands, this adds `rise` metres below them and the speed that belongs
## there (`HighAir`). Pure logic. At `rise` = 0 nothing changes.
class_name HighFlight
extends RefCounted

## Way back to the wanted height (1/s), and time in which the climb rate follows, s.
const GAIN: float = 0.4
const RESPONSE_S: float = 1.0
## Share of the spare power that a climb takes; the rest makes the aircraft faster.
const CLIMB_SHARE: float = 0.75
const LEAST_CLIMB: float = 3.0
## Steepest climb and dive as a share of the speed.
const STEEPEST_CLIMB: float = 0.6
const STEEPEST_DIVE: float = 0.5
const GRAVITY: float = AirframeSizing.GRAVITY

## Metres that the bands are lifted, and how fast that grows now, m/s.
var rise: float = 0.0
var rate: float = 0.0
## Wanted `rise`, and climb rate of whom the aircraft follows.
var goal: float = 0.0
var goal_rate: float = 0.0
## Speed through the air as a multiple of `FlightModel.speed`, and thrust as a multiple of the one near the ground.
var pace: float = 1.0
var pull: float = 1.0

var _air: HighAir
var _bands_top: float


func _init(def: AircraftDef, bands: AltitudeBandsDef) -> void:
	_air = HighAir.of(def)
	_bands_top = bands.height_of(AltitudeBand.Band.HIGH)


func reset() -> void:
	rise = 0.0
	rate = 0.0
	goal = 0.0
	goal_rate = 0.0
	_measure(0.0)


## Puts the aircraft at once at `height`, which `band_height` metres of its band are a part of. Returns the new height.
func start_at(height: float, band_height: float) -> float:
	reset()
	rise = clampf(height - band_height, 0.0, _most())
	goal = rise
	_measure(rise + band_height)
	return rise + band_height


## The aircraft wants to be as high as someone at `height` who climbs with `climb` m/s. Up to the highest band it needs
## no lift for that.
func follow(height: float, climb: float) -> void:
	if is_nan(height):
		return
	goal = clampf(height - _bands_top, 0.0, _most())
	goal_rate = climb if goal > 0.0 else 0.0


## Before the flight in the bands: takes the lift away.
func lower(flight: FlightModel) -> void:
	flight.position.y -= rise
	flight.vertical_speed -= rate


## After it: goes on climbing or diving towards the goal and gives the lift back.
func raise(flight: FlightModel, delta: float) -> void:
	if rise > 0.0 or goal > 0.0 or rate != 0.0:
		var fast: float = flight.speed * pace
		var spare: float = flight.envelope.acceleration(flight.speed, flight.turn_rate * pace, 0.0, pull)
		var up: float = clampf(spare * CLIMB_SHARE / GRAVITY * fast, LEAST_CLIMB, fast * STEEPEST_CLIMB)
		var wanted: float = clampf((goal - rise) * GAIN + goal_rate, -fast * STEEPEST_DIVE, up)
		rate = lerpf(rate, wanted, 1.0 - exp(-delta / RESPONSE_S))
		rise = clampf(rise + rate * delta, 0.0, _most())
		if goal <= 0.0 and rise < 0.01:
			rise = 0.0
			rate = 0.0
	flight.position.y += rise
	flight.vertical_speed += rate
	_measure(flight.position.y)


func _measure(height: float) -> void:
	pace = _air.stretch(height) if rise > 0.0 else 1.0
	pull = _air.pull(height) if rise > 0.0 else 1.0


func _most() -> float:
	return _air.fade_from - _bands_top
