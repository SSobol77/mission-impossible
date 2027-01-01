# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The simulated part of one match: both aircraft, pools and combat effects, built from a DuelDef.
## Rebuilt for every match, so nothing of the last one (missiles in flight, ammunition) survives.
## The hills of `map` stop aircraft, rounds and missiles, and its buildings and trees aircraft, on both devices alike.
class_name DuelWorld
extends Node3D

const AIRCRAFT_SCENE: PackedScene = preload("res://src/flight/aircraft.tscn")

var def: DuelDef
## The side flown by the host of the session; the guest has the other one.
var host_team: Team.Faction = Team.Faction.BLUE
## Map scene of the duel; null = flat ground (tests).
var map: Node3D
## The land that goes on around the map in the slim version (M8-100); null = the duel ends at `DuelDef.bounds`. Both
## devices work out the same land, and `NetCodec.version()` keeps other versions away.
var land: WideGround
## Height of every life, m; 0 = the start band of the aircraft (M8-101). Set before the world enters the tree.
var start_height: float = 0.0
var blue: Aircraft
var red: Aircraft
var projectiles: ProjectilePool = ProjectilePool.new()
var missiles: MissilePool = MissilePool.new()
var combat_fx: CombatFx = CombatFx.new()
var obstacles: ObstacleField

var _solid: CollisionMapDef


func _init(p_def: DuelDef, p_host_team: Team.Faction, p_map: Node3D = null, p_land: WideGround = null) -> void:
	def = p_def
	host_team = p_host_team
	map = p_map
	land = p_land


func _ready() -> void:
	projectiles.band_heights = def.band_heights
	missiles.band_heights = def.band_heights
	combat_fx.band_heights = def.band_heights
	_solid = CollisionMapDef.of_map(map)
	var relief: TerrainFloorDef = TerrainFloorDef.of_map(map, &"relief")
	if land == null:
		obstacles = ObstacleField.new(_solid, WoodsDef.of_map(map))
	else:
		obstacles = WideObstacles.new(land, _solid, WoodsDef.of_map(map))
		relief = WideRelief.new(land, relief)
	projectiles.relief = relief
	missiles.relief = relief
	combat_fx.relief = relief
	add_child(projectiles)
	add_child(missiles)
	add_child(combat_fx)
	combat_fx.bind_pools(projectiles, missiles)
	blue = _add_aircraft(def.blue_aircraft, "Blue")
	red = _add_aircraft(def.red_aircraft, "Red")
	respawn(Team.Faction.BLUE)
	respawn(Team.Faction.RED)


func aircraft_of(team: Team.Faction) -> Aircraft:
	return blue if team == Team.Faction.BLUE else red


func host_aircraft() -> Aircraft:
	return aircraft_of(host_team)


func guest_aircraft() -> Aircraft:
	return opponent_of(host_aircraft())


func opponent_of(aircraft: Aircraft) -> Aircraft:
	return red if aircraft == blue else blue


func respawn(team: Team.Faction) -> void:
	if team == Team.Faction.BLUE:
		blue.respawn(def.blue_spawn, def.blue_heading)
	else:
		red.respawn(def.red_spawn, def.red_heading)
	aircraft_of(team).lift_to(start_height)


## With `assisted` the aircraft of this pilot pulls up by itself, else it can crash.
func set_ground_assist(aircraft: Aircraft, assisted: bool) -> void:
	aircraft.set_collisions(null if assisted else obstacles)


func _add_aircraft(definition: AircraftDef, node_name: String) -> Aircraft:
	var aircraft: Aircraft = AIRCRAFT_SCENE.instantiate()
	aircraft.name = node_name
	aircraft.definition = definition
	aircraft.band_heights = def.band_heights
	aircraft.mission_bounds = def.bounds if land == null else WideLand.bounds()
	add_child(aircraft)
	aircraft.flight.use_map(_solid)
	if land != null:
		aircraft.flight.ground = land
		aircraft.flight.terrain = WideFloor.new(land, _solid.flight_floor)
	aircraft.flight.keeps_band = false
	aircraft.set_piloted()
	aircraft.set_collisions(obstacles)
	aircraft.projectile_pool = projectiles
	aircraft.missile_pool = missiles
	if aircraft.primary_gun != null:
		aircraft.primary_gun.follows_path = true
	projectiles.register_target(aircraft.combat_target)
	combat_fx.watch_aircraft(aircraft)
	return aircraft
