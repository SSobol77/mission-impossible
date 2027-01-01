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
## On the generated land (M8-98) the fight follows a player who flies farther than this from the middle of the map.
const ARENA_RADIUS_M: float = 3000.0
## Ticks between two looks at where the player is.
const FOLLOW_PERIOD: int = 60
const PARAMS_KEY: String = "dogfight"

@export var config: DogfightConfig

var sandbox: FlightSandbox
var enemies: Array[Aircraft] = []
var aa_guns: Array[AaGun] = []
var enemy_respawns: int = 0

## Drivable ground of the map (M8-65).
var _surface: GroundSurface
## Where the enemies patrol and return, moved with the player beyond the map.
var _arena: Vector2 = Vector2.ZERO
var _tick: int = 0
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
		sandbox.map_scene = load(config.map().scene_path())
		sandbox.start_position = config.map().player_spawn
		sandbox.start_heading = config.map().player_heading
		sandbox.start_height = config.map().start_height()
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
	_arena = config.map().arena_center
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
	_tick += 1
	if _tick % FOLLOW_PERIOD == 0:
		_follow_height()
	if sandbox.wide_land != null and _tick % FOLLOW_PERIOD == 0:
		_follow_player()
	for i: int in enemies.size():
		if not enemies[i].is_destroyed():
			continue
		_dead_time[i] += delta
		if config.enemy_respawn_delay > 0.0 and _dead_time[i] >= config.enemy_respawn_delay:
			_dead_time[i] = 0.0
			var place: Vector3 = return_place(i)
			enemies[i].respawn(Vector2(place.x, place.y), place.z)
			enemies[i].lift_to(_enemy_height())
			enemy_respawns += 1


## The fight is where the player is: enemies that see nobody patrol there, and destroyed ones come back there.
func _follow_player() -> void:
	var at: Vector2 = sandbox.aircraft.combat_target.ground_pos
	var home: Vector2 = config.map().arena_center
	var next: Vector2 = home if at.distance_to(home) < ARENA_RADIUS_M else at
	if next == _arena:
		return
	_arena = next
	for i: int in enemies.size():
		var pilot: AiInputSource = enemies[i].input_source as AiInputSource
		if pilot != null:
			pilot.patrol_center = _arena
			pilot.home = config.enemy_spawn_point(i) + _arena - home


## Enemies that see nobody patrol as high as the player flies (M8-101).
func _follow_height() -> void:
	for enemy: Aircraft in enemies:
		var pilot: AiInputSource = enemy.input_source as AiInputSource
		if pilot != null:
			pilot.home_height = sandbox.aircraft.flight.position.y


## Height at which an enemy comes into the fight: that of the player, once the fight is above the height bands.
func _enemy_height() -> float:
	var height: float = sandbox.aircraft.flight.position.y
	return height if height > sandbox.aircraft.band_heights.high_height else 0.0


## Where a destroyed enemy comes back (x, z, heading): at its spawn, or, when the fight has left the map, as far ahead
## of the player as the two sides stand apart at the start, nose to nose.
func return_place(index: int) -> Vector3:
	var map: SkirmishMapDef = config.map()
	var spawn: Vector2 = config.enemy_spawn_point(index)
	if _arena == map.arena_center:
		return Vector3(spawn.x, spawn.y, map.enemy_heading)
	var heading: float = sandbox.aircraft.flight.heading
	var aside: Vector2 = Vector2(spawn.x - map.enemy_spawn.x, -map.enemy_spawn.distance_to(map.player_spawn))
	var at: Vector2 = sandbox.aircraft.combat_target.ground_pos + aside.rotated(deg_to_rad(heading))
	return Vector3(at.x, at.y, wrapf(heading + 180.0, 0.0, 360.0))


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
	enemy.lift_to(config.map().start_height())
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
