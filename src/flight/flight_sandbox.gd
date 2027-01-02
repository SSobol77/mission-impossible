# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Free-flight sandbox: a map, one player aircraft and the chase camera, no mission logic.
##
## Used for flight/camera tuning, performance probes and device tests (M1). The map scene may
## carry its `MissionBoundsDef` in the `bounds` metadata of its root node and, if it has hills in the flying
## area, their two `TerrainFloorDef` grids in `flight_floor` and `relief`; `CollisionMapDef` beside the map tells
## what is solid (M8-36). With `use_device_input`
## the player flies with keyboard/gamepad (`DeviceInputSource`); otherwise (probes, attract mode)
## the aircraft flies a scripted weave. Leaving the sandbox (pause action) is handled by the UI
## child `SandboxMenu`, because gameplay modules must not read input devices.
class_name FlightSandbox
extends Node3D

const DEMO_SECONDS: int = 600

@export var map_scene: PackedScene
## Taken instead of `map_scene` where the land goes on around the map (slim version, M8-98).
@export_file("*.tscn") var wide_map_path: String = ""
@export var start_position: Vector2 = Vector2(0.0, 1200.0)
@export_range(0.0, 360.0) var start_heading: float = 0.0
## Height of every life, m; 0 = the start band of the aircraft (M8-101).
@export var start_height: float = 0.0
@export var use_device_input: bool = true

var map: Node3D
## What stands on the map; the Spawner adds the ground units.
var obstacles: ObstacleField = ObstacleField.new()

## The generated land around the map (M8-96); null in the full version and on phones.
var wide_land: WideLand

## Source handed over before `_ready` (child UI nodes become ready before their parent).
var _requested_source: InputSource

@onready var aircraft: Aircraft = $Aircraft
@onready var camera_rig: CameraRig = $CameraRig
@onready var projectile_pool: ProjectilePool = $ProjectilePool
@onready var missile_pool: MissilePool = $MissilePool
@onready var bomb_pool: BombPool = $BombPool
@onready var combat_session: CombatSession = $CombatSession
@onready var combat_fx: CombatFx = $CombatFx
@onready var threat_audio: ThreatAudio = $ThreatAudio


func _ready() -> void:
	if wide_map_path != "" and SlimBuild.has_wide_land():
		map_scene = load(wide_map_path)
	if map_scene != null:
		map = map_scene.instantiate()
		add_child(map)
		move_child(map, 0)
		MapWoods.add_to(map)
		var bounds: Variant = map.get_meta(&"bounds", null)
		if bounds is MissionBoundsDef:
			aircraft.flight.bounds = bounds
		var solid: CollisionMapDef = CollisionMapDef.of_map(map)
		aircraft.flight.use_map(solid)
		obstacles = ObstacleField.new(solid, WoodsDef.of_map(map))
		var relief: TerrainFloorDef = TerrainFloorDef.of_map(map, &"relief")
		wide_land = WideLand.create(map)
		if wide_land != null:
			relief = _open_the_land(solid, relief)
		projectile_pool.relief = relief
		missile_pool.relief = relief
		combat_fx.relief = relief
	aircraft.add_to_group(&"player_aircraft")
	projectile_pool.band_heights = aircraft.band_heights
	aircraft.combat_target.is_player = true
	projectile_pool.register_target(aircraft.combat_target)
	aircraft.projectile_pool = projectile_pool
	missile_pool.band_heights = aircraft.band_heights
	aircraft.missile_pool = missile_pool
	bomb_pool.projectile_pool = projectile_pool
	aircraft.bomb_pool = bomb_pool
	if aircraft.primary_gun != null:
		aircraft.primary_gun.follows_path = true
		aircraft.primary_gun.aim_assist_enabled = Settings.get_value(&"controls", &"aim_assist")
		aircraft.primary_gun.auto_fire_enabled = Settings.get_value(&"controls", &"auto_fire")
	aircraft.set_piloted()
	aircraft.place(start_position, start_heading)
	aircraft.lift_to(start_height)
	if _requested_source != null:
		aircraft.input_source = _requested_source
	else:
		aircraft.input_source = DeviceInputSource.new() if use_device_input else demo_input()
	update_collisions()
	combat_session.start(aircraft, start_position, start_heading)
	combat_session.spawn_height = start_height
	combat_fx.band_heights = aircraft.band_heights
	combat_fx.bind_pools(projectile_pool, missile_pool)
	combat_fx.bind_bombs(bomb_pool)
	combat_fx.watch_aircraft(aircraft)
	combat_fx.set_listener(aircraft, camera_rig)
	threat_audio.bind(aircraft)
	combat_session.player_respawned.connect(_on_player_respawned)
	camera_rig.target = aircraft
	camera_rig.snap()
	var recorder: FlightRecorder = FlightRecorder.create(aircraft, camera_rig)
	if SlimBuild.has_new_flight():
		var keys: HeldKeys = HeldKeys.new()
		add_child(keys)
		if recorder != null:
			keys.noticed.connect(recorder.note_key)
	if recorder != null:
		add_child(recorder)
	if wide_land != null:
		wide_land.prepare(aircraft.flight.position)
		var forces: WideForces = WideForces.new()
		forces.name = "WideForces"
		add_child(forces)
		forces.setup(wide_land.ground, self)


## The slim version flies on over 120 x 120 km around the map (M8-96): its edge, ground and obstacles for everybody in
## this sandbox. Returns the ground for rounds and bombs.
func _open_the_land(solid: CollisionMapDef, relief: TerrainFloorDef) -> TerrainFloorDef:
	add_child(wide_land)
	aircraft.flight.bounds = WideLand.bounds()
	aircraft.flight.ground = wide_land.ground
	aircraft.flight.terrain = WideFloor.new(wide_land.ground, solid.flight_floor)
	obstacles = WideObstacles.new(wide_land.ground, solid, WoodsDef.of_map(map))
	camera_rig.set_view_distance(wide_land.view_distance())
	return WideRelief.new(wide_land.ground, relief)


func set_input_source(source: InputSource) -> void:
	if is_node_ready():
		aircraft.input_source = source
		update_collisions()
	else:
		_requested_source = source


## A person can crash, unless the automatic pull-up is on. Called again when that setting changes.
func update_collisions() -> void:
	var assisted: bool = FlightAssist.pulls_up()
	var crashes: bool = aircraft.input_source.is_human() and not assisted
	aircraft.flight.keeps_band = not aircraft.input_source.is_human()
	if crashes != (aircraft.crash != null):
		aircraft.set_collisions(obstacles if crashes else null)


## Deterministic weaving flight used when no device input is attached.
static func demo_input() -> ReplayInputSource:
	var intents: Array[ControlIntent] = []
	for i: int in DEMO_SECONDS * 60:
		var t: float = i / 60.0
		var c: ControlIntent = ControlIntent.new()
		c.steer = Vector2(0.55 * sin(t * 0.35), 0.0)
		if i % 1200 == 400:
			c.altitude_request = -1
		elif i % 1200 == 1000:
			c.altitude_request = 1
		intents.append(c)
	return ReplayInputSource.new(intents)


func _on_player_respawned(_lives_left: int) -> void:
	camera_rig.snap()
