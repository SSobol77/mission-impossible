# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## What the autopilot of the segment physics holds (M8-89, docs/17-flight-physics.md §4): course, height and speed.
## Pure logic. It decides only which turn, climb and speed are wanted; `SegmentDynamics` flies them with the control
## surfaces and the engine that the pilot has too, so nothing is easier for it than for a person.
##
## It is no assistant: it flies alone or not at all. The pilot switches it on with a key and gets the controls back with
## the first movement of stick, pedals or lever (`AutopilotSwitch`), or with the key.
##
## The held height is `FlightModel.anchor_height`. Course and speed are rounded to the steps of a snapshot, so that both
## sides of a duel hold exactly the same.
class_name Autopilot
extends RefCounted

const COURSE_STEPS: int = 65536
## m/s; 255 steps reach beyond the fastest aircraft.
const SPEED_STEP: float = 0.6
## Bank of a turn to the held course and of the way back from the edge of the area.
const BANK_DEG: float = 25.0
const EDGE_BANK_DEG: float = 50.0
## Turn rate per angle off the course, 1/s.
const COURSE_GAIN: float = 0.25
## Climb per metre off the height, 1/s, and the most that this may ask for, m/s.
const HEIGHT_GAIN: float = 0.4
const MOST_CLIMB: float = 5.0
## Slowest speed it holds, as a multiple of the stalling speed.
const SLOWEST: float = 1.2
## Look ahead for the ground, s: a climb over a hill has to begin early.
const LOOK_AHEAD: Array[float] = [1.0, 2.0, 4.0, 7.0, 11.0, 16.0, 24.0, 36.0]
## Part of the way in which the present climb goes on while the aircraft levels off, s.
const LEVEL_S: float = 1.0
## Time until the ailerons have begun to level the wings.
const ROLL_LAG_S: float = 0.4
const GRAVITY: float = 9.81

var is_on: bool = false
## Degrees, 0 = north, clockwise.
var course: float = 0.0
## m/s at the height where the air begins to stretch the speeds (`HighAir.stretch`), as an airspeed indicator shows it.
var speed: float = 0.0


## Takes over the present course, height and speed. In the last air below the ceiling it holds the height where that
## air begins, because the engine cannot hold a higher one.
func engage(flight: FlightModel, stretch: float = 1.0, highest: float = INF) -> void:
	is_on = true
	# The aircraft goes on turning until the wings are level.
	var level_s: float = absf(flight.bank) / flight.def.roll_rate * 0.5 + ROLL_LAG_S
	var turning: float = 0.0 if absf(flight.bank) > 90.0 else flight.turn_rate * level_s
	hold_course(flight.heading + turning)
	var slowest: float = flight.def.min_speed * SLOWEST
	speed = roundf(clampf(flight.speed / stretch, slowest, flight.def.max_speed) / SPEED_STEP) * SPEED_STEP
	flight.anchor_height = clampf(flight.position.y + flight.vertical_speed * LEVEL_S, 0.0, highest)


func release() -> void:
	is_on = false


func hold_course(degrees: float) -> void:
	course = course_of(course_step(degrees))


static func course_step(degrees: float) -> int:
	return roundi(wrapf(degrees, 0.0, 360.0) * COURSE_STEPS / 360.0) % COURSE_STEPS


static func course_of(step: int) -> float:
	return step * 360.0 / COURSE_STEPS


static func speed_step(metres_per_second: float) -> int:
	return clampi(roundi(metres_per_second / SPEED_STEP), 0, 255)


static func speed_of(step: int) -> float:
	return step * SPEED_STEP


## Turn (rad/s) of a level turn with this bank.
static func turn_with(bank_deg: float, at_speed: float) -> float:
	return GRAVITY * tan(deg_to_rad(bank_deg)) / maxf(at_speed, 1.0)


## Turn (rad/s, + = right) back to the course.
func wanted_turn(flight: FlightModel) -> float:
	var most: float = turn_with(BANK_DEG, flight.speed)
	return clampf(deg_to_rad(wrapf(course - flight.heading, -180.0, 180.0)) * COURSE_GAIN, -most, most)


## Climb (m/s) back to the height, more when the ground ahead rises above it.
func wanted_climb(flight: FlightModel) -> float:
	var climb: float = clampf((flight.anchor_height - flight.position.y) * HEIGHT_GAIN, -MOST_CLIMB, MOST_CLIMB)
	for seconds: float in LOOK_AHEAD:
		climb = maxf(climb, (lowest_ahead(flight, seconds) - flight.position.y) / seconds)
	return climb


## Lowest height that keeps clear of the ground at the place reached after `seconds`.
static func lowest_ahead(flight: FlightModel, seconds: float) -> float:
	var lowest: float = flight.bands.height_of(AltitudeBand.Band.LOW) * 0.5
	return maxf(lowest, flight.floor_ahead(seconds)) if flight.terrain != null else lowest


## Speed goes before height: without the power for the climb, or with the engine off, the aircraft sinks as fast as it
## has to and keeps its flying speed. Climb rate (m/s) in air of this `density`; `stretch` = `HighAir.stretch`,
## `vigor` = `Vigor.forces`.
func lasting_climb(
	flight: FlightModel, plant: PowerPlant, sizing: AirframeSizing, density: float, stretch: float, vigor: float = 1.0
) -> float:
	var at: float = maxf(flight.speed, 1.0)
	var is_driven: bool = plant.is_running()
	var push: float = plant.full_thrust(at, density) if is_driven else plant.thrust
	var best: float = lerpf(flight.def.min_speed, flight.def.cruise_speed, SegmentDynamics.CLIMB_SPEED) * stretch
	if is_driven:
		best = minf(best, speed * stretch)
	var most: float = (push - sizing.level_drag(at / stretch) * vigor) * at / (sizing.mass * AirframeSizing.GRAVITY)
	most = most * SegmentDynamics.CLIMB_RESERVE + (at - best) * SegmentDynamics.CLIMB_PER_SPEED
	return maxf(minf(wanted_climb(flight), most), -at * SegmentDynamics.STEEPEST_SINK)
