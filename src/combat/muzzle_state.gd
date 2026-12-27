# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Snapshot of a shooter for one tick: where it is, how it moves and who it is. Filled by the
## owner (Aircraft, AA unit, AI) before calling a weapon controller; reused between ticks.
class_name MuzzleState
extends RefCounted

var origin: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
## Climb rate of the shooter (m/s), inherited by rounds like `velocity`.
var climb: float = 0.0
## Unit XZ direction the weapon points at without assist (aircraft nose / turret barrel).
var forward: Vector2 = Vector2(0.0, -1.0)
## Angle of the barrel above the horizon in radians: that of the flight path for fixed aircraft guns.
var elevation: float = 0.0
var band: AltitudeBand.Band = AltitudeBand.Band.MID
## Height in metres; NAN = unknown, then rounds fly at the height of `band`.
var height: float = NAN
var team: Team.Faction = Team.Faction.NEUTRAL
## Node that owns the weapon (kill credit, self-hit exclusion); may be null in tests.
var shooter: Node
## Where the firing barrel is, from the middle of the shooter in world axes. Tracers start there and join the path of
## the round, which leaves the middle (M8-53): it never changes a hit.
var mount: Vector3 = Vector3.ZERO
## Hills of the map (M8-32); null on flat maps.
var relief: TerrainFloorDef


func shooter_id() -> int:
	return shooter.get_instance_id() if shooter != null else 0


## False when a hill stands between the shooter and `target`. Unknown heights count as free.
func sees(target: CombatTarget) -> bool:
	if relief == null or is_nan(height + target.aim_height()):
		return true
	return not relief.hides(Vector3(origin.x, height, origin.y), target.aim_point())
