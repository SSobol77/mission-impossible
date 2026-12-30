# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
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
const MOTION_EPSILON: float = 0.01
const BLEND_TICKS: int = 6
## Larger corrections of the own aircraft are shown at once.
const OWN_SNAP_DISTANCE: float = 3.0
## The opponent's next move cannot be predicted, so its corrections may be larger.
const REMOTE_SNAP_DISTANCE: float = 30.0
const MAX_REMOTE_TICKS: int = 30

var aircraft: Aircraft
## Distance of the last and of the largest correction in this match (telemetry, tests).
var last_correction: float = 0.0
var largest_correction: float = 0.0
var corrections: int = 0

var _shadow: FlightModel
var _intents: Array[ControlIntent] = []
## Motion after each tick, kept to compare it with the host's later answer.
var _motions: Array[FlightMotion] = []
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
	_motions[tick % HISTORY_TICKS] = FlightMotion.of(aircraft.flight)


## Applies the host's `state` after guest tick `acked`; `now` is the last tick already simulated.
func correct_own(state: AircraftNetState, acked: int, now: int, is_new_life: bool) -> void:
	var first: int = maxi(acked + 1, now - HISTORY_TICKS + 2)
	var predicted: FlightMotion = _motions[acked % HISTORY_TICKS] if first == acked + 1 else null
	if not is_new_life and predicted != null and predicted.matches(state.motion, MOTION_EPSILON):
		return
	_load(state)
	for tick: int in range(first, now + 1):
		_shadow.step(_intents[tick % HISTORY_TICKS], _delta())
		_motions[tick % HISTORY_TICKS] = FlightMotion.of(_shadow)
	_show_shadow(OWN_SNAP_DISTANCE, is_new_life)


## Continues the host's `state` for `ticks` ticks with the controls it contains.
func correct_remote(state: AircraftNetState, ticks: int, is_new_life: bool) -> void:
	_load(state)
	var intent: ControlIntent = ControlIntent.new()
	intent.steer = state.steer
	intent.pitch = state.stick
	intent.yaw = state.rudder
	intent.assist = state.has_assist
	intent.by_hand = state.is_by_hand
	intent.trim = state.trim
	intent.autopilot = state.motion.has_autopilot
	for i: int in mini(ticks, MAX_REMOTE_TICKS):
		_shadow.step(intent, _delta())
	_show_shadow(REMOTE_SNAP_DISTANCE, is_new_life)


## New life: the aircraft appears where the host put it. The following correction of the same
## snapshot moves it on to the present and is not blended or counted.
func respawn(state: AircraftNetState) -> void:
	aircraft.respawn(state.motion.ground_pos, state.motion.heading, state.motion.band)
	aircraft.flight.set_motion(state.motion)
	_clear_blend()


## Fades the visual offset; once per tick, before the aircraft moves.
func fade() -> void:
	if _blend_left <= 0:
		return
	_blend_left -= 1
	aircraft.view_offset = _blend_step * _blend_left


func _load(state: AircraftNetState) -> void:
	_shadow.take_map(aircraft.flight)
	_shadow.wind = aircraft.flight.wind
	_shadow.set_motion(state.motion)


func _show_shadow(snap_distance: float, is_new_life: bool) -> void:
	var flight: FlightModel = aircraft.flight
	var drawn: Vector3 = flight.position + aircraft.view_offset
	var distance: float = flight.position.distance_to(_shadow.position)
	flight.set_motion(FlightMotion.of(_shadow))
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
