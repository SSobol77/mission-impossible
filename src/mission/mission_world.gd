# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Read/command interface between the MissionDirector and the mission scene (M3-03).
##
## The director never touches nodes: everything it needs about the world goes through these queries,
## and its only world command is `spawn_group()`. The scene implementation (units, markers, Spawner)
## arrives with M3-04; tests use scripted fakes. All queries are evaluated in the physics tick.
## Counting rules: units placed at a marker (map or spawned there) count for that marker; a group's
## destroyed count is `group_spawned - group_alive`.
@abstract class_name MissionWorld
extends RefCounted

@abstract func player_alive() -> bool

@abstract func player_ground_position() -> Vector2

@abstract func player_band() -> AltitudeBand.Band

## Player aircraft lost since mission start.
@abstract func player_losses() -> int

@abstract func player_out_of_lives() -> bool

## Enemy units destroyed by the player.
@abstract func kills() -> int

@abstract func marker_position(marker_id: StringName) -> Vector2

@abstract func area_contains(marker_id: StringName, point: Vector2) -> bool

## Units placed at a marker: total ever placed and still alive.
@abstract func marker_units_total(marker_id: StringName) -> int

@abstract func marker_units_alive(marker_id: StringName) -> int

## Units of a spawn group spawned so far and still alive.
@abstract func group_spawned(group_id: StringName) -> int

@abstract func group_alive(group_id: StringName) -> int

## Living units of a group inside an area marker.
@abstract func group_alive_in_area(group_id: StringName, marker_id: StringName) -> int

## Living units of `team` (only of `group_id` when not empty).
@abstract func team_alive(team: Team.Faction, group_id: StringName) -> int

## True when any unit matching `who` is inside the area.
@abstract func any_in_area(marker_id: StringName, who: AreaEnterConditionDef.Who) -> bool

## Starts spawning `group` (its delay and interval apply).
@abstract func spawn_group(group: SpawnGroupDef) -> void


## The player's ControlIntent of the last physics tick (tutorial input checks). Not abstract, so
## worlds without a player input (scripted fakes) report neutral input.
func player_intent() -> ControlIntent:
	return ControlIntent.neutral()


## Loops (x) and rolls (y) the player has flown (tutorial).
func player_figures() -> Vector2i:
	return Vector2i.ZERO


## True while the player's recon camera records (held special of a recon-camera aircraft).
func player_camera_active() -> bool:
	return false


## True when the player's aircraft has the recon camera of the scouts; others photograph with a slower pod.
func player_has_recon_camera() -> bool:
	return true


## Distinct units of a group that have ever entered an area (they keep counting after death).
## Default for worlds that do not track it: the living units inside now.
func group_entered_area(group_id: StringName, marker_id: StringName) -> int:
	return group_alive_in_area(group_id, marker_id)


## Owner of the ground battle capture point bound from `marker_id` (HoldPoint objectives, M4-09).
## Worlds without a ground battle (or an unknown marker) report NEUTRAL.
func capture_owner(_marker_id: StringName) -> Team.Faction:
	return Team.Faction.NEUTRAL
