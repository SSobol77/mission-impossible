# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Rules and layout of the network duel (docs/12-multiplayer.md §1), `content/multiplayer/duel.tres`.
class_name DuelDef
extends Resource

@export_range(1, 99) var score_limit: int = 5
@export_range(10.0, 1800.0, 1.0, "suffix:s") var time_limit: float = 300.0
@export_range(0.5, 10.0, 0.1, "suffix:s") var respawn_delay: float = 2.0
@export var blue_aircraft: AircraftDef
@export var red_aircraft: AircraftDef
@export var band_heights: AltitudeBandsDef
@export var map_scene: PackedScene
@export var bounds: MissionBoundsDef
## Spawn points (XZ); each side always starts and respawns at its own.
@export var blue_spawn: Vector2 = Vector2.ZERO
@export_range(0.0, 360.0, 1.0, "suffix:deg") var blue_heading: float = 0.0
@export var red_spawn: Vector2 = Vector2.ZERO
@export_range(0.0, 360.0, 1.0, "suffix:deg") var red_heading: float = 180.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if band_heights == null or map_scene == null or bounds == null:
		errors.append("band_heights, map_scene and bounds are required")
	elif bounds.push_back_factor(blue_spawn) > 0.0 or bounds.push_back_factor(red_spawn) > 0.0:
		errors.append("spawns must lie inside the soft margin of the bounds")
	if blue_aircraft == null or red_aircraft == null:
		errors.append("blue_aircraft and red_aircraft are required")
		return errors
	if blue_aircraft.team != Team.Faction.BLUE or red_aircraft.team != Team.Faction.RED:
		errors.append("aircraft teams must be BLUE and RED")
	if blue_aircraft.tier != red_aircraft.tier or blue_aircraft.role != red_aircraft.role:
		errors.append("both aircraft need the same role and tier")
	for aircraft: AircraftDef in [blue_aircraft, red_aircraft]:
		if not _is_replicated(aircraft):
			errors.append("%s has equipment that the duel does not replicate" % aircraft.id)
	return errors


## The protocol carries guns, missiles and flares; bombs, turrets, marks, decoys and drones are not.
static func _is_replicated(aircraft: AircraftDef) -> bool:
	return (
		aircraft.turret_weapon_id == &""
		and aircraft.mark == null
		and aircraft.decoy == null
		and aircraft.drone == null
		and aircraft.role == AircraftDef.Role.FIGHTER
	)
