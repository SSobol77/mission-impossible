# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Complete motion state of a FlightModel: two models with equal definitions, wind, motion and intents
## stay equal. Used by the network duel to restore and compare states (docs/12-multiplayer.md §3.1).
class_name FlightMotion
extends RefCounted

var ground_pos: Vector2 = Vector2.ZERO
var height: float = 0.0
var heading: float = 0.0
var speed: float = 0.0
var turn_rate: float = 0.0
var vertical_speed: float = 0.0
var band: AltitudeBand.Band = AltitudeBand.Band.MID
var target_band: AltitudeBand.Band = AltitudeBand.Band.MID
var band_transition: float = 0.0
## Height at which the running band transition began, or on which a loop or barrel roll is based.
var anchor_height: float = 0.0
## Angle flown in a loop, degrees [0, 360); 0 = no loop.
var loop_angle: float = 0.0
## Share flown of a barrel roll, positive = right; 0 = no roll.
var roll_progress: float = 0.0
## Climb rate that a loop or barrel roll took over, m/s.
var carried_climb: float = 0.0


static func of(flight: FlightModel) -> FlightMotion:
	var motion: FlightMotion = FlightMotion.new()
	motion.ground_pos = Vector2(flight.position.x, flight.position.z)
	motion.height = flight.position.y
	motion.heading = flight.heading
	motion.speed = flight.speed
	motion.turn_rate = flight.turn_rate
	motion.vertical_speed = flight.vertical_speed
	motion.band = flight.band
	motion.target_band = flight.target_band
	motion.band_transition = flight.band_transition
	motion.anchor_height = flight.anchor_height
	motion.loop_angle = flight.loop_angle
	motion.roll_progress = flight.roll_progress
	motion.carried_climb = flight.carried_climb
	return motion


## True when both states agree within `tolerance` (metres, degrees and their rates).
func matches(other: FlightMotion, tolerance: float) -> bool:
	return (
		ground_pos.distance_to(other.ground_pos) <= tolerance
		and absf(height - other.height) <= tolerance
		and absf(wrapf(heading - other.heading, -180.0, 180.0)) <= tolerance
		and absf(speed - other.speed) <= tolerance
		and absf(turn_rate - other.turn_rate) <= tolerance
		and absf(vertical_speed - other.vertical_speed) <= tolerance
		and band == other.band
		and target_band == other.target_band
		and absf(band_transition - other.band_transition) <= tolerance
		and absf(anchor_height - other.anchor_height) <= tolerance
		and absf(loop_angle - other.loop_angle) <= tolerance
		and absf(roll_progress - other.roll_progress) <= tolerance
		and absf(carried_climb - other.carried_climb) <= tolerance
	)
