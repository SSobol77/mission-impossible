# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Dogfight sandbox (M2-09): spawns the configured enemy fighters and AA guns into the parent
## `FlightSandbox` and keeps the fight going by respawning destroyed enemy fighters.
##
## Configuration: `config` (default `content/missions/test_flight/dogfight.tres`) with scene
## parameters from the menu applied (`SceneRouter.current_params["dogfight"]`). All units are
## instantiated during setup (scene load), never in combat. Respawn timers run in
## `_physics_process` (gameplay time).
class_name DogfightDirector
extends Node

signal setup_done

const AIRCRAFT_SCENE: PackedScene = preload("res://src/flight/aircraft.tscn")
const RED_AA_SCENE: PackedScene = preload("res://src/combat/aa_gun.tscn")
const BLUE_AA_SCENE: PackedScene = preload("res://src/combat/aa_gun_blue.tscn")
const PARAMS_KEY: String = "dogfight"

@export var config: DogfightConfig

var sandbox: FlightSandbox
var enemies: Array[Aircraft] = []
var aa_guns: Array[AaGun] = []
var enemy_respawns: int = 0

## Drivable ground of the map (M8-65).
var _surface: GroundSurface
var _dead_time: PackedFloat32Array = PackedFloat32Array()


## Runs before the sibling Aircraft's `_ready`, so the player's side can still be chosen here.
func _enter_tree() -> void:
	var params: Variant = SceneRouter.current_params.get(PARAMS_KEY, {})
	if params is Dictionary:
		var overrides: Dictionary = params
		config = config.with_params(overrides)
	var player: Aircraft = get_parent().get_node_or_null(^"Aircraft") as Aircraft
	if player != null and not player.is_node_ready() and config.validate().is_empty():
		player.definition = config.player_aircraft()


func _ready() -> void:
	sandbox = get_parent() as FlightSandbox
	if sandbox == null:
		push_error("DogfightDirector must be a child of a FlightSandbox")
		return
	# The sandbox (parent) becomes ready after its children, so it still loads the map chosen here.
	if not sandbox.is_node_ready() and config.validate().is_empty():
		sandbox.map_scene = load(config.map().map_path)
		sandbox.start_position = config.map().player_spawn
		sandbox.start_heading = config.map().player_heading
	if sandbox.is_node_ready():
		setup()
	else:
		sandbox.ready.connect(setup, CONNECT_ONE_SHOT)


func setup() -> void:
	var errors: PackedStringArray = config.validate()
	if not errors.is_empty():
		push_error("DogfightDirector: invalid config: %s" % ", ".join(errors))
		return
	var profile: AiProfileDef = config.profile()
	for i: int in config.enemy_fighters:
		_spawn_enemy(i, profile)
	for i: int in config.aa_guns:
		_spawn_aa(i)
	if config.player_autopilot:
		var pilot: AiInputSource = AiInputSource.new(sandbox.aircraft, profile, Rng.stream(&"ai_player"))
		pilot.set_patrol_area(config.map().arena_center)
		sandbox.set_input_source(pilot)
	# Dogfight is a constant fight: the default mission track at combat level (M7-06).
	Music.play_mission(null)
	if Music.library != null:
		Music.set_intensity(Music.library.combat_intensity)
	(
		EventLog
		. record(
			&"mission",
			{
				"event": "dogfight_start",
				"map": String(config.map().id),
				"side": Team.name_of(config.player_team),
				"fighters": config.enemy_fighters,
				"aa_guns": config.aa_guns,
				"difficulty": Difficulty.name_of(config.difficulty),
			}
		)
	)
	RenderWarmup.start_for(sandbox)
	setup_done.emit()


func _physics_process(delta: float) -> void:
	for i: int in enemies.size():
		if not enemies[i].is_destroyed():
			continue
		_dead_time[i] += delta
		if config.enemy_respawn_delay > 0.0 and _dead_time[i] >= config.enemy_respawn_delay:
			_dead_time[i] = 0.0
			enemies[i].respawn(config.enemy_spawn_point(i), config.map().enemy_heading)
			enemy_respawns += 1


func enemies_alive() -> int:
	var count: int = 0
	for enemy: Aircraft in enemies:
		if not enemy.is_destroyed():
			count += 1
	return count


func aa_alive() -> int:
	var count: int = 0
	for gun: AaGun in aa_guns:
		if not gun.health.is_dead():
			count += 1
	return count


func _spawn_enemy(index: int, profile: AiProfileDef) -> void:
	var enemy: Aircraft = AIRCRAFT_SCENE.instantiate()
	enemy.definition = AiTuningDef.enemy(config.enemy_aircraft())
	enemy.name = "Enemy%d" % index
	sandbox.add_child(enemy)
	enemy.flight.bounds = sandbox.aircraft.flight.bounds
	enemy.flight.terrain = sandbox.aircraft.flight.terrain
	enemy.place(config.enemy_spawn_point(index), config.map().enemy_heading)
	enemy.projectile_pool = sandbox.projectile_pool
	enemy.missile_pool = sandbox.missile_pool
	enemy.bomb_pool = sandbox.bomb_pool
	sandbox.projectile_pool.register_target(enemy.combat_target)
	var ai: AiInputSource = AiInputSource.new(enemy, profile, Rng.stream(StringName("ai_%d" % index)))
	ai.set_patrol_area(config.map().arena_center)
	enemy.input_source = ai
	sandbox.combat_session.register_unit(enemy, enemy.health)
	sandbox.combat_fx.watch_aircraft(enemy)
	enemies.append(enemy)
	_dead_time.append(0.0)


func _spawn_aa(index: int) -> void:
	var scene: PackedScene = BLUE_AA_SCENE if config.player_team == Team.Faction.RED else RED_AA_SCENE
	var gun: AaGun = scene.instantiate()
	gun.definition = config.enemy_aa_unit()
	gun.difficulty = config.difficulty
	gun.name = "AaGun%d" % index
	var site: Vector3 = config.map().aa_positions[index]
	# Face the arena centre (FlightModel yaw convention, read by AaGun._ready).
	var to_center: Vector2 = config.map().arena_center - Vector2(site.x, site.z)
	gun.position = site
	gun.rotation.y = -atan2(to_center.x, -to_center.y)
	if _surface == null:
		_surface = GroundSurface.of(sandbox.map)
	gun.surface = _surface
	sandbox.add_child(gun)
	gun.projectile_pool = sandbox.projectile_pool
	gun.combat_target.ground_height = site.y
	sandbox.projectile_pool.register_target(gun.combat_target)
	sandbox.combat_session.register_unit(gun, gun.health)
	sandbox.combat_fx.watch_ground_unit(gun)
	sandbox.obstacles.add_site(gun)
	aa_guns.append(gun)
