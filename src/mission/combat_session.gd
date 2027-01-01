# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Death, respawn and kill accounting for one play session (sandbox now, MissionDirector later).
##
## Rules (M2-07):
## - The player has `reserve_lives` extra lives. On death with lives left: one life is spent and
##   the player respawns at the spawn point after `respawn_delay` with full HP and loadout.
##   On death with no lives left: `game_over` (no respawn).
## - Every registered unit's death is reported as a kill (`kill_recorded`, EventLog, kill feed);
##   kills by the player are counted in `player_kills`.
## The respawn timer runs in `_physics_process` (gameplay time, pauses with the tree).
class_name CombatSession
extends Node

signal player_died(lives_left: int)
signal player_respawned(lives_left: int)
signal game_over
signal kill_recorded(killer_id: StringName, victim_id: StringName, by_player: bool)

const KILL_FEED_SIZE: int = 5

@export_range(0, 99) var reserve_lives: int = 2
@export_range(0.0, 10.0, 0.1, "suffix:s") var respawn_delay: float = 2.0

var player: Aircraft
var spawn_position: Vector2 = Vector2.ZERO
var spawn_heading: float = 0.0
## Height of every life, m; 0 = the start band of the aircraft (M8-101).
var spawn_height: float = 0.0
var lives_left: int = 0
var player_kills: int = 0
var is_game_over: bool = false
## Newest last; entries are "killer_id>victim_id" (localised by the HUD).
var kill_feed: PackedStringArray = PackedStringArray()

var _respawn_timer: float = -1.0


func start(p_player: Aircraft, p_spawn_position: Vector2, p_spawn_heading: float) -> void:
	player = p_player
	spawn_position = p_spawn_position
	spawn_heading = p_spawn_heading
	lives_left = reserve_lives
	player_kills = 0
	is_game_over = false
	kill_feed = PackedStringArray()
	_respawn_timer = -1.0
	register_unit(player, player.health)
	player.raise_gear()


## Reports this unit's deaths to the session (call for every spawned unit, player included).
func register_unit(unit: Node, health: Health) -> void:
	var handler: Callable = _on_unit_died.bind(unit)
	if not health.died.is_connected(handler):
		health.died.connect(handler)


func is_respawn_pending() -> bool:
	return _respawn_timer >= 0.0


func _physics_process(delta: float) -> void:
	if _respawn_timer < 0.0:
		return
	_respawn_timer -= delta
	if _respawn_timer <= 0.0:
		_respawn_timer = -1.0
		player.respawn(spawn_position, spawn_heading)
		player.lift_to(spawn_height)
		player_respawned.emit(lives_left)


static func unit_id(unit: Node) -> StringName:
	if unit == null:
		return &"environment"
	var def: Variant = unit.get(&"definition")
	if def is Resource:
		var res: Resource = def
		var id: Variant = res.get(&"id")
		if id is StringName and id != &"":
			return id
	return StringName(unit.name)


func _on_unit_died(killer: Node, victim: Node) -> void:
	var by_player: bool = killer != null and killer == player and victim != player
	if by_player:
		player_kills += 1
	var killer_id: StringName = unit_id(killer)
	var victim_id: StringName = unit_id(victim)
	kill_feed.append("%s>%s" % [killer_id, victim_id])
	if kill_feed.size() > KILL_FEED_SIZE:
		kill_feed.remove_at(0)
	EventLog.record(&"combat", {"event": "kill", "killer": killer_id, "victim": victim_id, "by_player": by_player})
	kill_recorded.emit(killer_id, victim_id, by_player)
	if victim == player:
		_on_player_died()


func _on_player_died() -> void:
	if lives_left > 0:
		lives_left -= 1
		_respawn_timer = respawn_delay
		player_died.emit(lives_left)
		return
	is_game_over = true
	player_died.emit(0)
	game_over.emit()
