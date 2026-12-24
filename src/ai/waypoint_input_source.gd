# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Scripted pilot: flies an Aircraft through ground waypoints in order at a fixed band, optionally
## holding the special input (recon camera) and the guns. Used by route probes to show a mission is
## completable without player skill (M3-09) and for attract-mode style demos. Deterministic: no
## randomness, decisions depend only on the aircraft state.
class_name WaypointInputSource
extends InputSource

## Heading error (deg) that maps to full stick.
const FULL_STICK_ERROR_DEG: float = 25.0

var aircraft: Aircraft
var waypoints: PackedVector2Array = PackedVector2Array()
var band: AltitudeBand.Band = AltitudeBand.Band.MID
var hold_special: bool = false
var hold_fire: bool = false
## A waypoint counts as reached within this distance, or once the aircraft got within
## `pass_m` of it and is moving away again (overshoot on a wide turn).
var arrive_m: float = 60.0
var pass_m: float = 180.0
## Index of the waypoint flown to now; == waypoints.size() when the route is done.
var index: int = 0

var _closest: float = INF


func _init(p_aircraft: Aircraft, p_waypoints: PackedVector2Array, p_band: AltitudeBand.Band) -> void:
	aircraft = p_aircraft
	waypoints = p_waypoints
	band = p_band


func is_done() -> bool:
	return index >= waypoints.size()


func poll(_tick: int) -> ControlIntent:
	var intent: ControlIntent = ControlIntent.neutral()
	intent.special = hold_special
	intent.fire_primary = hold_fire
	var flight: FlightModel = aircraft.flight
	if not flight.is_transitioning() and flight.effective_band() != band:
		intent.altitude_request = signi(int(band) - int(flight.effective_band()))
	if is_done():
		return intent
	var at: Vector2 = Vector2(flight.position.x, flight.position.z)
	var rel: Vector2 = waypoints[index] - at
	var dist: float = rel.length()
	if dist <= arrive_m or (_closest <= pass_m and dist > _closest + 1.0):
		index += 1
		_closest = INF
		return intent
	_closest = minf(_closest, dist)
	var err: float = wrapf(FlightModel.heading_of(rel) - flight.heading, -180.0, 180.0)
	intent.steer.x = clampf(err / FULL_STICK_ERROR_DEG, -1.0, 1.0)
	return intent


func reset() -> void:
	_closest = INF
