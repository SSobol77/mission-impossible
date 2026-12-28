# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## MissionWorld of a real mission scene (M3-04): answers the MissionDirector's queries from the
## player aircraft, the CombatSession, the map markers and the Spawner, and forwards spawn
## commands to the Spawner.
##
## Counting rules (docs/03-architecture.md §4.4): units count for the marker they were spawned at;
## the player counts for `team_alive` (empty group) and for area checks of its team; player losses
## are deaths reported by the CombatSession, out of lives = its game over.
class_name SceneMissionWorld
extends MissionWorld

var spawner: Spawner
var player: Aircraft
var session: CombatSession
## The mission's ground battle (null without one): capture point ownership for HoldPoint.
var ground_battle: GroundBattle

var _losses: int = 0


func _init(p_spawner: Spawner, p_player: Aircraft, p_session: CombatSession) -> void:
	spawner = p_spawner
	player = p_player
	session = p_session
	session.player_died.connect(_on_player_died)


func player_alive() -> bool:
	return not player.is_destroyed()


func player_ground_position() -> Vector2:
	return Vector2(player.flight.position.x, player.flight.position.z)


func player_band() -> AltitudeBand.Band:
	return player.flight.effective_band()


func player_intent() -> ControlIntent:
	return player.last_intent


func player_figures() -> Vector2i:
	var airframe: AirframeDynamics = player.flight.airframe
	return Vector2i(airframe.loops_flown, airframe.rolls_flown) if airframe != null else Vector2i.ZERO


func player_camera_active() -> bool:
	return player.camera_active()


func player_has_recon_camera() -> bool:
	return player.definition.special_ability_id == Aircraft.RECON_CAMERA_ABILITY


func capture_owner(marker_id: StringName) -> Team.Faction:
	if ground_battle == null:
		return Team.Faction.NEUTRAL
	var index: int = ground_battle.point_index(marker_id)
	return ground_battle.owner_of(index) if index >= 0 else Team.Faction.NEUTRAL


func player_losses() -> int:
	return _losses


func player_out_of_lives() -> bool:
	return session.is_game_over


func kills() -> int:
	return session.player_kills


func marker_position(marker_id: StringName) -> Vector2:
	var node: Node3D = spawner.marker(marker_id) as Node3D
	return Vector2(node.global_position.x, node.global_position.z) if node != null else Vector2.INF


func area_contains(marker_id: StringName, point: Vector2) -> bool:
	return MapMarkers.area_contains(spawner.marker(marker_id), point)


func marker_units_total(marker_id: StringName) -> int:
	return spawner.marker_units_total(marker_id)


func marker_units_alive(marker_id: StringName) -> int:
	return spawner.marker_units_alive(marker_id)


func group_spawned(group_id: StringName) -> int:
	return spawner.group_spawned(group_id)


func group_alive(group_id: StringName) -> int:
	return spawner.group_alive(group_id)


func group_alive_in_area(group_id: StringName, marker_id: StringName) -> int:
	return spawner.group_alive_in_area(group_id, marker_id)


func group_entered_area(group_id: StringName, marker_id: StringName) -> int:
	return spawner.group_entered_area(group_id, marker_id)


func team_alive(team: Team.Faction, group_id: StringName) -> int:
	var count: int = spawner.team_alive(team, group_id)
	if group_id == &"" and player.definition.team == team and player_alive():
		count += 1
	return count


func any_in_area(marker_id: StringName, who: AreaEnterConditionDef.Who) -> bool:
	var player_in: bool = player_alive() and area_contains(marker_id, player_ground_position())
	match who:
		AreaEnterConditionDef.Who.PLAYER:
			return player_in
		AreaEnterConditionDef.Who.BLUE:
			return _team_in_area(marker_id, Team.Faction.BLUE, player_in)
		AreaEnterConditionDef.Who.RED:
			return _team_in_area(marker_id, Team.Faction.RED, player_in)
	return player_in or spawner.units_in_area(marker_id) > 0


func spawn_group(group: SpawnGroupDef) -> void:
	spawner.request(group)


func _team_in_area(marker_id: StringName, team: Team.Faction, player_in: bool) -> bool:
	if player_in and player.definition.team == team:
		return true
	return spawner.units_in_area(marker_id, team) > 0


func _on_player_died(_lives_left: int) -> void:
	_losses += 1
