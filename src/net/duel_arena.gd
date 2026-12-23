# SPDX-License-Identifier: GPL-2.0-only
## The two aircraft of a duel and what they share, handed to DuelHost or DuelGuest.
## BLUE belongs to the host, RED to the guest.
class_name DuelArena
extends RefCounted

var blue: Aircraft
var red: Aircraft
var blue_spawn: Vector2 = Vector2.ZERO
var red_spawn: Vector2 = Vector2.ZERO
var blue_heading: float = 0.0
var red_heading: float = 180.0
var respawn_ticks: int = 120


func aircraft_of(team: Team.Faction) -> Aircraft:
	return blue if team == Team.Faction.BLUE else red


func opponent_of(aircraft: Aircraft) -> Aircraft:
	return red if aircraft == blue else blue


## Both aircraft at their spawn points with full HP and loadout.
func reset() -> void:
	blue.respawn(blue_spawn, blue_heading)
	red.respawn(red_spawn, red_heading)
