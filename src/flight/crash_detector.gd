# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Collisions of one piloted aircraft with the ground, hills, trees and buildings (M8-36, docs/03 §4.2).
##
## Runs once per physics tick after the flight step. A hard impact destroys the aircraft, a graze costs HP:
## - ground: `FlightModel.impact`, the speed towards the surface;
## - obstacles: the body inside something solid is fatal, only a wing tip is a graze.
## Looks ahead for the warning: `pull_up` is true while the present flight path ends in something solid within
## WARNING_SECONDS. AI aircraft have no detector, their flight floor keeps them clear.
class_name CrashDetector
extends RefCounted

signal grazed

## Speed towards the ground (m/s) that destroys the aircraft.
const FATAL_IMPACT: float = 16.0
## Share of the full HP lost by touching the ground at almost the fatal speed, and at least.
const GROUND_DAMAGE: float = 0.45
const MIN_GROUND_DAMAGE: float = 0.08
const WING_DAMAGE: float = 0.3
## One accident costs HP once.
const GRAZE_PAUSE: float = 0.6
## Wing tips, as a share of the hit radius.
const WING_SHARE: float = 0.7
const BODY_MARGIN: float = 1.2
const WING_MARGIN: float = 0.4
const WARNING_SECONDS: float = 2.4
const WARNING_STEP: float = 12.0
const WARNING_MARGIN: float = 3.0
## The path is searched every few ticks.
const WARNING_TICKS: int = 5

var field: ObstacleField
var pull_up: bool = false

var _pause: float = 0.0
var _ticks: int = 0


func _init(p_field: ObstacleField) -> void:
	field = p_field


func reset() -> void:
	pull_up = false
	_pause = 0.0
	_ticks = 0


func update(aircraft: Aircraft, delta: float) -> void:
	_pause = maxf(_pause - delta, 0.0)
	var flight: FlightModel = aircraft.flight
	if flight.impact >= FATAL_IMPACT or field.hits(flight.position, BODY_MARGIN):
		_damage(aircraft, aircraft.health.max_hp + aircraft.health.armor + 1.0)
		pull_up = false
		return
	if flight.impact > 0.0:
		_graze(aircraft, maxf(GROUND_DAMAGE * flight.impact / FATAL_IMPACT, MIN_GROUND_DAMAGE))
	elif _pause == 0.0 and _wing_hits(flight, aircraft.definition.collision_radius * WING_SHARE):
		_graze(aircraft, WING_DAMAGE)
	if _ticks % WARNING_TICKS == 0:
		pull_up = _path_ends(flight)
	_ticks += 1


func _wing_hits(flight: FlightModel, span: float) -> bool:
	var bank: float = deg_to_rad(flight.bank)
	var wing: Vector3 = flight.rightward() * (span * cos(bank)) + Vector3.DOWN * (span * sin(bank))
	return field.hits(flight.position + wing, WING_MARGIN) or field.hits(flight.position - wing, WING_MARGIN)


func _graze(aircraft: Aircraft, share: float) -> void:
	if _pause > 0.0:
		return
	_pause = GRAZE_PAUSE
	_damage(aircraft, aircraft.health.max_hp * share + aircraft.health.armor)
	grazed.emit()


func _damage(aircraft: Aircraft, amount: float) -> void:
	aircraft.health.apply_damage(DamageInfo.new(amount, DamageInfo.Type.COLLISION))


## Follows the present flight path; that of an aircraft with a pilot bends with its lift.
func _path_ends(flight: FlightModel) -> bool:
	var velocity: Vector3 = flight.velocity() + Vector3.UP * flight.vertical_speed
	var steps: int = ceili(velocity.length() * WARNING_SECONDS / WARNING_STEP)
	var bend: Vector3 = flight.airframe.path_turn(flight) if flight.airframe != null else Vector3.ZERO
	var turn: Basis = Basis.IDENTITY
	if bend.length_squared() > 1e-8:
		turn = Basis(bend.normalized(), bend.length() * WARNING_SECONDS / steps)
	var point: Vector3 = flight.position
	for i: int in steps:
		velocity = turn * velocity
		point += velocity * (WARNING_SECONDS / steps)
		if point.y < flight.surface_at(point.x, point.z) or field.hits(point, WARNING_MARGIN):
			return true
	return false
