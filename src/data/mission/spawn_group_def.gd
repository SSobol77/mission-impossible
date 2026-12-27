# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## A group of identical units spawned at a map marker (docs/05-campaign-missions.md §4): unit def,
## count, marker, team, AI profile, delay and interval. Spawned at mission start
## (`spawn_at_start`) or by a SpawnGroup trigger action; the Spawner pools instances (M3-04).
class_name SpawnGroupDef
extends Resource

@export var id: StringName = &""
## AircraftDef or GroundUnitDef.
@export var unit: Resource
@export_range(1, 64) var count: int = 1
@export var spawn_marker: StringName = &""
@export var team: Team.Faction = Team.Faction.RED
## AI pilot profile for aircraft; ignored by ground units (their GroundUnitDef holds their tuning).
@export var ai_profile: AiProfileDef
## AI aircraft fly to and circle this marker (bomber target zone, escort rendezvous) instead of the
## mission's default patrol centre; empty = default.
@export var patrol_marker: StringName = &""
## AI aircraft go for the living units of this group first (interceptors for the bombers under escort) and fight
## others only when none of it is within reach; empty = the nearest enemy.
@export var hunts_group: StringName = &""
@export var spawn_at_start: bool = false
## Delay after the spawn request before the first unit appears.
@export_range(0.0, 600.0, 0.5, "suffix:s") var delay_s: float = 0.0
## Time between consecutive units of the group; 0 = all at once (spread around the marker).
@export_range(0.0, 60.0, 0.1, "suffix:s") var interval_s: float = 0.0


func is_aircraft() -> bool:
	return unit is AircraftDef


func is_ground_unit() -> bool:
	return unit is GroundUnitDef


## Team of the unit definition (kills and hit tests use it); group and unit team must agree.
func unit_team() -> Team.Faction:
	if unit is AircraftDef:
		return (unit as AircraftDef).team
	if unit is GroundUnitDef:
		return (unit as GroundUnitDef).team
	return team


func referenced_markers() -> Array[StringName]:
	var out: Array[StringName] = []
	if spawn_marker != &"":
		out.append(spawn_marker)
	if patrol_marker != &"" and not out.has(patrol_marker):
		out.append(patrol_marker)
	return out


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var label: String = "spawn group '%s'" % id
	if id == &"":
		errors.append("spawn group: id must not be empty")
	if unit == null:
		errors.append("%s: unit must be set" % label)
	elif not is_aircraft() and not is_ground_unit():
		errors.append("%s: unit must be an AircraftDef or GroundUnitDef" % label)
	elif unit_team() != team:
		errors.append("%s: team must match the unit's team (%s)" % [label, Team.Faction.keys()[unit_team()]])
	if count < 1:
		errors.append("%s: count must be >= 1" % label)
	if spawn_marker == &"":
		errors.append("%s: spawn_marker must not be empty" % label)
	if is_aircraft() and ai_profile == null:
		errors.append("%s: aircraft groups need an ai_profile" % label)
	if hunts_group != &"" and (hunts_group == id or not is_aircraft()):
		errors.append("%s: hunts_group is for aircraft and must name another group" % label)
	if delay_s < 0.0 or interval_s < 0.0:
		errors.append("%s: delay_s and interval_s must be >= 0" % label)
	return errors
