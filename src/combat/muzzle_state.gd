# SPDX-License-Identifier: GPL-2.0-only
## Snapshot of a shooter for one tick: where it is, how it moves and who it is. Filled by the
## owner (Aircraft, AA unit, AI) before calling a weapon controller; reused between ticks.
class_name MuzzleState
extends RefCounted

var origin: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
## Unit XZ direction the weapon points at without assist (aircraft nose / turret barrel).
var forward: Vector2 = Vector2(0.0, -1.0)
var band: AltitudeBand.Band = AltitudeBand.Band.MID
## Height in metres; NAN = unknown, then rounds fly at the height of `band`.
var height: float = NAN
var team: Team.Faction = Team.Faction.NEUTRAL
## Node that owns the weapon (kill credit, self-hit exclusion); may be null in tests.
var shooter: Node


func shooter_id() -> int:
	return shooter.get_instance_id() if shooter != null else 0
