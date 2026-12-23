# SPDX-License-Identifier: GPL-2.0-only
## Guest-side prediction and correction of one aircraft (docs/12-multiplayer.md §3.1).
##
## The host's state is always older than what the guest shows. `correct_own` replays the guest's
## unacknowledged intents on top of it, `correct_remote` continues the opponent's last known
## controls. Replays run on a separate FlightModel, so they emit no gameplay signals. The remaining
## difference is hidden by `Aircraft.view_offset`, which fades within BLEND_TICKS.
class_name AircraftPredictor
extends RefCounted

const HISTORY_TICKS: int = 128
## Difference that is only rounding of the packet format.
const POSITION_EPSILON: float = 0.01
const ANGLE_EPSILON: float = 0.01
const BLEND_TICKS: int = 6
## Larger corrections of the own aircraft are shown at once.
const OWN_SNAP_DISTANCE: float = 3.0
## The opponent's next move cannot be predicted, so its corrections may be larger.
const REMOTE_SNAP_DISTANCE: float = 30.0
const MAX_REMOTE_TICKS: int = 30


## Motion after one tick, kept to compare it with the host's later answer.
class Motion:
	extends RefCounted
	var ground_pos: Vector2 = Vector2.ZERO
	var heading: float = 0.0
	var speed: float = 0.0
	var band: AltitudeBand.Band = AltitudeBand.Band.MID
	var target_band: AltitudeBand.Band = AltitudeBand.Band.MID
	var band_transition: float = 0.0

	static func of(flight: FlightModel) -> Motion:
		var motion: Motion = Motion.new()
		motion.ground_pos = Vector2(flight.position.x, flight.position.z)
		motion.heading = flight.heading
		motion.speed = flight.speed
		motion.band = flight.band
		motion.target_band = flight.target_band
		motion.band_transition = flight.band_transition
		return motion

	func matches(state: AircraftNetState) -> bool:
		return (
			ground_pos.distance_to(state.ground_pos) <= POSITION_EPSILON
			and absf(wrapf(heading - state.heading, -180.0, 180.0)) <= ANGLE_EPSILON
			and absf(speed - state.speed) <= ANGLE_EPSILON
			and band == state.band
			and target_band == state.target_band
			and absf(band_transition - state.band_transition) <= ANGLE_EPSILON
		)


var aircraft: Aircraft
## Distance of the last and of the largest correction in this match (telemetry, tests).
var last_correction: float = 0.0
var largest_correction: float = 0.0
var corrections: int = 0

var _shadow: FlightModel
var _intents: Array[ControlIntent] = []
var _motions: Array[Motion] = []
var _blend_step: Vector3 = Vector3.ZERO
var _blend_left: int = 0


func _init(p_aircraft: Aircraft) -> void:
	aircraft = p_aircraft
	_shadow = FlightModel.new(aircraft.definition, aircraft.band_heights, aircraft.flight.bounds)
	_intents.resize(HISTORY_TICKS)
	_motions.resize(HISTORY_TICKS)


func remember_intent(tick: int, intent: ControlIntent) -> void:
	_intents[tick % HISTORY_TICKS] = intent
	_motions[tick % HISTORY_TICKS] = null


func remember_motion(tick: int) -> void:
	_motions[tick % HISTORY_TICKS] = Motion.of(aircraft.flight)


## Applies the host's `state` after guest tick `acked`; `now` is the last tick already simulated.
func correct_own(state: AircraftNetState, acked: int, now: int, is_new_life: bool) -> void:
	var first: int = maxi(acked + 1, now - HISTORY_TICKS + 2)
	var predicted: Motion = _motions[acked % HISTORY_TICKS] if first == acked + 1 else null
	if not is_new_life and predicted != null and predicted.matches(state):
		return
	_load(state)
	for tick: int in range(first, now + 1):
		_shadow.step(_intents[tick % HISTORY_TICKS], _delta())
		_motions[tick % HISTORY_TICKS] = Motion.of(_shadow)
	_show_shadow(OWN_SNAP_DISTANCE, is_new_life)


## Continues the host's `state` for `ticks` ticks with the controls it contains.
func correct_remote(state: AircraftNetState, ticks: int, is_new_life: bool) -> void:
	_load(state)
	var intent: ControlIntent = ControlIntent.new()
	intent.steer = state.steer
	for i: int in mini(ticks, MAX_REMOTE_TICKS):
		_shadow.step(intent, _delta())
	_show_shadow(REMOTE_SNAP_DISTANCE, is_new_life)


## New life: the aircraft appears where the host put it. The following correction of the same
## snapshot moves it on to the present and is not blended or counted.
func respawn(state: AircraftNetState) -> void:
	aircraft.respawn(state.ground_pos, state.heading, state.band)
	state.apply_motion(aircraft.flight)
	_clear_blend()


## Fades the visual offset; once per tick, before the aircraft moves.
func fade() -> void:
	if _blend_left <= 0:
		return
	_blend_left -= 1
	aircraft.view_offset = _blend_step * _blend_left


func _load(state: AircraftNetState) -> void:
	_shadow.wind = aircraft.flight.wind
	state.apply_motion(_shadow)


func _show_shadow(snap_distance: float, is_new_life: bool) -> void:
	var flight: FlightModel = aircraft.flight
	var drawn: Vector3 = flight.position + aircraft.view_offset
	var distance: float = flight.position.distance_to(_shadow.position)
	var ground: Vector2 = Vector2(_shadow.position.x, _shadow.position.z)
	flight.set_motion(
		ground, _shadow.heading, _shadow.speed, _shadow.band, _shadow.target_band, _shadow.band_transition
	)
	if is_new_life:
		aircraft.reset_physics_interpolation()
		return
	last_correction = distance
	largest_correction = maxf(largest_correction, distance)
	corrections += 1
	if distance >= snap_distance:
		_clear_blend()
		aircraft.reset_physics_interpolation()
		return
	aircraft.view_offset = drawn - flight.position
	_blend_step = aircraft.view_offset / BLEND_TICKS
	_blend_left = BLEND_TICKS


func _clear_blend() -> void:
	_blend_left = 0
	aircraft.view_offset = Vector3.ZERO


static func _delta() -> float:
	return 1.0 / Engine.physics_ticks_per_second
