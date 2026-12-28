# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Scriptable MissionWorld for director tests: every query reads a plain field or dictionary that the
## test sets; spawn requests are recorded and make the whole group alive at once.
class_name FakeMissionWorld
extends MissionWorld

var alive: bool = true
var position: Vector2 = Vector2.ZERO
var band: AltitudeBand.Band = AltitudeBand.Band.MID
var intent: ControlIntent = ControlIntent.neutral()
var figures: Vector2i = Vector2i.ZERO
var camera: bool = true
var has_camera: bool = true
## group id -> units that entered an area (any area; set by tests).
var group_entered: Dictionary[StringName, int] = {}
var losses: int = 0
var out_of_lives: bool = false
var kill_count: int = 0
## marker_id -> Vector2 position; areas are circles of `area_radius` around it.
var markers: Dictionary[StringName, Vector2] = {}
var area_radius: float = 100.0
var marker_total: Dictionary[StringName, int] = {}
var marker_alive: Dictionary[StringName, int] = {}
var spawned: Dictionary[StringName, int] = {}
var group_alive_count: Dictionary[StringName, int] = {}
var group_in_area: Dictionary[StringName, int] = {}
## "<team>/<group>" -> living units; "<team>/" for the whole team (computed when absent).
var team_counts: Dictionary[String, int] = {}
var units_in_area: Dictionary[StringName, bool] = {}
var spawn_log: Array[StringName] = []
## marker_id -> owner of that capture point (HoldPoint); absent = NEUTRAL.
var capture_owners: Dictionary[StringName, Team.Faction] = {}


func player_alive() -> bool:
	return alive


func player_ground_position() -> Vector2:
	return position


func player_band() -> AltitudeBand.Band:
	return band


func player_losses() -> int:
	return losses


func player_out_of_lives() -> bool:
	return out_of_lives


func kills() -> int:
	return kill_count


func marker_position(marker_id: StringName) -> Vector2:
	return markers.get(marker_id, Vector2.INF)


func area_contains(marker_id: StringName, point: Vector2) -> bool:
	return markers.has(marker_id) and markers[marker_id].distance_to(point) <= area_radius


func marker_units_total(marker_id: StringName) -> int:
	return marker_total.get(marker_id, 0)


func marker_units_alive(marker_id: StringName) -> int:
	return marker_alive.get(marker_id, marker_units_total(marker_id))


func group_spawned(group_id: StringName) -> int:
	return spawned.get(group_id, 0)


func group_alive(group_id: StringName) -> int:
	return group_alive_count.get(group_id, 0)


func group_alive_in_area(group_id: StringName, _marker_id: StringName) -> int:
	return group_in_area.get(group_id, 0)


func team_alive(team: Team.Faction, group_id: StringName) -> int:
	var key: String = "%d/%s" % [team, group_id]
	if team_counts.has(key):
		return team_counts[key]
	if group_id != &"":
		return group_alive(group_id)
	return 0


func any_in_area(marker_id: StringName, _who: AreaEnterConditionDef.Who) -> bool:
	return units_in_area.get(marker_id, false) or (alive and area_contains(marker_id, position))


func spawn_group(group: SpawnGroupDef) -> void:
	spawn_log.append(group.id)
	# Cumulative like the Spawner: a group spawned again adds its units.
	spawned[group.id] = spawned.get(group.id, 0) + group.count
	group_alive_count[group.id] = group_alive_count.get(group.id, 0) + group.count


func kill_group(group_id: StringName, how_many: int) -> void:
	group_alive_count[group_id] = maxi(group_alive(group_id) - how_many, 0)
	kill_count += how_many


func player_intent() -> ControlIntent:
	return intent


func player_figures() -> Vector2i:
	return figures


func player_camera_active() -> bool:
	return camera


func player_has_recon_camera() -> bool:
	return has_camera


func group_entered_area(group_id: StringName, _marker_id: StringName) -> int:
	var count: int = group_entered.get(group_id, 0)
	return count


func capture_owner(marker_id: StringName) -> Team.Faction:
	return capture_owners.get(marker_id, Team.Faction.NEUTRAL)
