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
## Height at which the running band transition began.
var anchor_height: float = 0.0
## Attitude of an aircraft with a pilot, degrees; the simple flight of AI derives both.
var pitch: float = 0.0
var bank: float = 0.0
## State of its controls (AirframeDynamics): deg/s and rad/s.
var roll_rate: float = 0.0
var pull_rate: float = 0.0
## Complete state of the segment physics (`SegmentDynamics.pack`), empty for every other flight.
var segments: PackedFloat32Array = PackedFloat32Array()
## Course (degrees) and speed (m/s) that the autopilot holds; its height is `anchor_height`.
var has_autopilot: bool = false
var held_course: float = 0.0
var held_speed: float = 0.0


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
	if flight.airframe != null:
		motion.pitch = flight.pitch
		motion.bank = flight.bank
		flight.airframe.save_motion(motion)
	return motion


## True when both states agree within `tolerance` (metres, degrees and their rates).
func matches(other: FlightMotion, tolerance: float) -> bool:
	return (
		ground_pos.distance_to(other.ground_pos) <= tolerance
		and absf(height - other.height) <= tolerance
		and absf(wrapf(heading - other.heading, -180.0, 180.0)) <= tolerance
		and absf(speed - other.speed) <= tolerance
		and absf(vertical_speed - other.vertical_speed) <= tolerance
		and band == other.band
		and target_band == other.target_band
		and absf(band_transition - other.band_transition) <= tolerance
		and absf(anchor_height - other.anchor_height) <= tolerance
		and absf(pitch - other.pitch) <= tolerance
		and absf(wrapf(bank - other.bank, -180.0, 180.0)) <= tolerance
		and _rates_match(other, tolerance)
		and has_autopilot == other.has_autopilot
		and absf(wrapf(held_course - other.held_course, -180.0, 180.0)) <= tolerance
		and absf(held_speed - other.held_speed) <= tolerance
	)


## The segment state contains the rates.
func _rates_match(other: FlightMotion, tolerance: float) -> bool:
	if segments.size() != other.segments.size():
		return false
	if segments.is_empty():
		return (
			absf(turn_rate - other.turn_rate) <= tolerance
			and absf(roll_rate - other.roll_rate) <= tolerance
			and absf(pull_rate - other.pull_rate) <= tolerance
		)
	for i: int in segments.size():
		if absf(segments[i] - other.segments[i]) > tolerance:
			return false
	return true
