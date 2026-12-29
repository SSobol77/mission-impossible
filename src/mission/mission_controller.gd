# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Runs one `MissionDef` inside the parent `FlightSandbox` (M3-06; docs/03-architecture.md §5).
##
## Setup (scene load, before any gameplay tick):
## - the mission's `map_scene` replaces the sandbox map (set before the sandbox becomes ready),
## - a `Spawner` is created and prewarmed for every spawn group of the mission,
## - the player is placed on the `spawn_blue_player` marker (heading and band of the marker), the
##   CombatSession starts with `player_lives` reserve lives,
## - `MissionDef.wingmen` allied AI wingmen are placed in formation next to the player (M4-06),
## - with `MissionDef.ground_battle`, a `GroundBattle` (+ view) runs on the mission's lanes (M4-04),
## - a `MissionDirector` runs against a `SceneMissionWorld`, after units and pools each tick,
## - a `MissionWeather` (M7-02) starts with `MissionDef.weather` and follows SetWeather actions,
## - with `MissionDef.swap_area_marker`, an `AircraftSwap` offers the hangar stop (M7-05),
## - the mission's music track starts and `MusicIntensity` drives the adaptive stems (M7-06),
## - `RadioChatter` turns mission events into radio lines for the HUD (M7-07).
## Mission selection: `SceneRouter.current_params["mission"]` (a `res://` path or a MissionDef),
## else the exported `mission`.
class_name MissionController
extends Node

signal mission_ready
signal mission_finished(result: MissionResult)

const PARAMS_KEY: String = "mission"
## SceneRouter param with the chosen aircraft (hangar, M4); default: first allowed aircraft.
const AIRCRAFT_KEY: String = "aircraft"
## SceneRouter param with the chosen loadout id (hangar, M4-03); default: the base loadout.
const LOADOUT_KEY: String = "loadout"
## SceneRouter param: true = the AI flies the player's aircraft (benchmark, M6-05).
const AUTOPILOT_KEY: String = "autopilot"
## SceneRouter param: PerfCapture.Mode (benchmark = record, then quit the app).
const PERF_KEY: String = "perf"
## AI profile of the autopilot.
const AUTOPILOT_PROFILE: String = "res://content/ai/fighter_pilot.tres"
const PLAYER_SPAWN_MARKER: StringName = &"spawn_blue_player"
## After aircraft (0), AA guns (50) and the pools (100): objectives see this tick's combat.
const DIRECTOR_PRIORITY: int = 200
## Radio chatter catalogue (M7-07).
const RADIO_CHATTER: String = "res://content/audio/radio_chatter.tres"
## Music intensity re-evaluation period (presentation, `_process`).
const MUSIC_PERIOD_S: float = 0.25

## Last keep-screen-on request (the headless display server does not report it back).
static var keep_screen_on: bool = false

@export var mission: MissionDef

var sandbox: FlightSandbox
var spawner: Spawner
var director: MissionDirector
var world: SceneMissionWorld
## Null when the mission has no ground battle.
var ground_battle: GroundBattle
var ground_view: GroundBattleView
## Null when the mission has no wingmen.
var wingmen: WingmanSquad
## Runtime quality step-down while the mission runs (M6-04).
var quality_governor: QualityGovernor
## Frame statistics recorder (M6-05); null unless requested (`PerfCapture.mode_for()`).
var perf_capture: PerfCapture
## Wind, visibility, radar range and light (M7-02).
var weather: MissionWeather
## Hangar stop at a friendly airfield (M7-05); null unless `MissionDef.swap_area_marker` is set.
var aircraft_swap: AircraftSwap
## Adaptive music rules (M7-06); null when the music library is missing.
var music_intensity: MusicIntensity
## Radio chatter (M7-07); null when the catalogue is missing.
var radio: RadioChatter
var _music_timer: float = 0.0
var _lesson_step: TutorialStepDef = null
var _is_training: bool = false


## Runs before the sibling Aircraft's `_ready` (the whole subtree enters the tree before any node is
## ready), so the player's aircraft type can still be chosen here.
func _enter_tree() -> void:
	set_keep_screen_on(true)
	var selected: Variant = SceneRouter.current_params.get(PARAMS_KEY, null)
	if selected is String and ResourceLoader.exists(str(selected)):
		mission = load(str(selected))
	elif selected is MissionDef:
		mission = selected
	var player: Aircraft = get_parent().get_node_or_null(^"Aircraft") as Aircraft
	var aircraft_def: AircraftDef = player_aircraft(mission, SceneRouter.current_params.get(AIRCRAFT_KEY, null))
	if aircraft_def != null:
		aircraft_def = aircraft_def.with_loadout(StringName(str(SceneRouter.current_params.get(LOADOUT_KEY, ""))))
	if player != null and aircraft_def != null and not player.is_node_ready():
		var active: Variant = SceneRouter.current_params.get(CampaignService.PARAM)
		if active is CampaignService:
			var session: CampaignService = active
			aircraft_def = session.modified_aircraft(aircraft_def)
		player.definition = aircraft_def


## Aircraft the player flies: the requested one (`AIRCRAFT_KEY` param: AircraftDef or its path) when
## it is a recommended aircraft of the mission or one of the player's roster (M8-30: free choice), else the
## mission's first recommended aircraft; null without a mission.
static func player_aircraft(def: MissionDef, requested: Variant) -> AircraftDef:
	if def == null or def.allowed_aircraft.is_empty():
		return null
	var wanted: AircraftDef = null
	if requested is AircraftDef:
		wanted = requested
	elif requested is String and ResourceLoader.exists(str(requested)):
		wanted = load(str(requested)) as AircraftDef
	if wanted != null:
		var found: AircraftDef = AircraftUnlocks.find(def.allowed_aircraft, wanted.id)
		if found == null:
			found = AircraftUnlocks.find(AircraftUnlocks.roster().aircraft, wanted.id)
		if found != null:
			return found
	return def.allowed_aircraft[0]


func _ready() -> void:
	sandbox = get_parent() as FlightSandbox
	if sandbox == null:
		push_error("MissionController must be a child of a FlightSandbox")
		return
	if mission == null:
		push_error("MissionController: no mission selected")
		return
	if mission.map_scene != null and not sandbox.is_node_ready():
		sandbox.map_scene = mission.map_scene
	if sandbox.is_node_ready():
		setup()
	else:
		sandbox.ready.connect(setup, CONNECT_ONE_SHOT)


func setup() -> void:
	var errors: PackedStringArray = mission.validate()
	if not errors.is_empty():
		push_error("MissionController: invalid mission %s: %s" % [mission.id, ", ".join(errors)])
		return
	var player: Aircraft = sandbox.aircraft
	weather = MissionWeather.new()
	weather.name = "MissionWeather"
	add_child(weather)
	weather.setup(mission.weather, sandbox.map)
	spawner = Spawner.new()
	spawner.name = "Spawner"
	spawner.unit_parent = sandbox
	spawner.projectile_pool = sandbox.projectile_pool
	spawner.missile_pool = sandbox.missile_pool
	spawner.bomb_pool = sandbox.bomb_pool
	spawner.combat_session = sandbox.combat_session
	spawner.combat_fx = sandbox.combat_fx
	spawner.bounds = player.flight.bounds
	spawner.terrain = player.flight.terrain
	spawner.obstacles = sandbox.obstacles
	add_child(spawner)
	spawner.setup_markers(sandbox.map if sandbox.map != null else sandbox)
	_place_player(player)
	spawner.prewarm_mission(mission)
	_setup_ground_battle()
	world = SceneMissionWorld.new(spawner, player, sandbox.combat_session)
	world.ground_battle = ground_battle
	director = MissionDirector.new()
	director.name = "MissionDirector"
	director.process_physics_priority = DIRECTOR_PRIORITY
	add_child(director)
	director.mission_finished.connect(_on_mission_finished)
	director.weather_requested.connect(weather.on_weather_requested)
	quality_governor = QualityGovernor.new()
	quality_governor.name = "QualityGovernor"
	add_child(quality_governor)
	GameClock.start_mission()
	director.start(mission, world)
	# The director resets all mission streams before pilots retain their RNG.
	_setup_wingmen(player)
	_setup_aircraft_swap(player)
	_setup_music(player)
	_setup_radio(player)
	if SceneRouter.current_params.get(AUTOPILOT_KEY, false) == true:
		_engage_autopilot(player)
	var perf_mode: PerfCapture.Mode = PerfCapture.mode_for(SceneRouter.current_params.get(PERF_KEY, 0))
	if perf_mode != PerfCapture.Mode.OFF:
		_setup_perf_capture(player, perf_mode)
	RenderWarmup.start_for(sandbox, spawner.parked_samples())
	mission_ready.emit()


## Keep-screen-on only while a mission scene is open (M6-07); menus let the device sleep.
## `display/window/energy_saving/keep_screen_on` is off in project.godot.
func _exit_tree() -> void:
	FlightAssist.lesson = FlightAssist.Lesson.NONE
	set_keep_screen_on(false)


static func set_keep_screen_on(value: bool) -> void:
	keep_screen_on = value
	DisplayServer.screen_set_keep_on(value)


func _setup_music(player: Aircraft) -> void:
	Music.play_mission(mission.music)
	if Music.library == null:
		return
	music_intensity = MusicIntensity.new(Music.library)
	player.health.damaged.connect(func(_applied: float, _info: DamageInfo) -> void: music_intensity.notify_damage())


func _setup_radio(player: Aircraft) -> void:
	if not ResourceLoader.exists(RADIO_CHATTER):
		return
	radio = RadioChatter.new(load(RADIO_CHATTER) as RadioChatterDef)
	radio.name = "RadioChatter"
	add_child(radio)
	radio.bind(director, sandbox.combat_session, player, spawner, wingmen, ground_battle)


func _process(delta: float) -> void:
	_choose_lesson()
	if music_intensity == null or not is_running():
		return
	_music_timer += delta
	if _music_timer < MUSIC_PERIOD_S:
		return
	Music.set_intensity(music_intensity.update(_music_timer, music_inputs()))
	_music_timer = 0.0


## The training is flown with the flight assistant, except the figures, which the pilot flies alone (M8-78).
func _choose_lesson() -> void:
	if director == null:
		return
	var step: TutorialStepDef = null
	var is_training: bool = false
	for runtime: ObjectiveRuntime in director.objectives():
		if runtime.def is TutorialDef and runtime.is_active():
			is_training = true
			step = runtime.current_step()
	if step != _lesson_step or is_training != _is_training:
		_lesson_step = step
		_is_training = is_training
		var is_figure: bool = step != null and step.is_figure()
		FlightAssist.lesson = FlightAssist.Lesson.NONE
		if is_training:
			FlightAssist.lesson = FlightAssist.Lesson.OFF if is_figure else FlightAssist.Lesson.ON


## What the music rules see this frame.
func music_inputs() -> MusicIntensity.Inputs:
	var inputs: MusicIntensity.Inputs = MusicIntensity.Inputs.new()
	var player: Aircraft = sandbox.aircraft
	inputs.player_alive = not player.is_destroyed()
	var target: CombatTarget = player.combat_target
	inputs.locks = target.locks
	inputs.sam_locks = target.sam_locks
	inputs.incoming_missiles = target.incoming_missiles
	inputs.nearest_enemy_m = spawner.nearest_enemy_distance(target.team(), target.ground_pos)
	inputs.time_left_s = director.time_left()
	return inputs


func _setup_wingmen(player: Aircraft) -> void:
	if mission.wingmen <= 0:
		return
	wingmen = WingmanSquad.new()
	wingmen.name = "Wingmen"
	add_child(wingmen)
	wingmen.setup(
		player,
		_wingman_definition(player),
		mission.wingman_profile,
		mission.wingmen,
		sandbox,
		Rng.stream(&"wingmen"),
		sandbox
	)


## Wingmen fly the player's type, or the mission's recommended one when the player chose another aircraft (M8-30):
## a bomber leading an interception still has fighters beside it.
func _wingman_definition(player: Aircraft) -> AircraftDef:
	if AircraftUnlocks.has_id(mission.allowed_aircraft, player.definition.id):
		return player.definition
	var owned: AircraftUnlocks = AircraftUnlocks.from_param(
		SceneRouter.current_params.get(AircraftUnlocks.UNLOCKS_KEY, null)
	)
	var def: AircraftDef = owned.recommended(mission)
	if def == null:
		return player.definition
	var active: Variant = SceneRouter.current_params.get(CampaignService.PARAM)
	if active is CampaignService:
		var session: CampaignService = active
		return session.modified_aircraft(def)
	return def


func _setup_aircraft_swap(player: Aircraft) -> void:
	if mission.swap_area_marker == &"":
		return
	aircraft_swap = AircraftSwap.new()
	aircraft_swap.name = "AircraftSwap"
	aircraft_swap.process_physics_priority = DIRECTOR_PRIORITY + 1
	add_child(aircraft_swap)
	aircraft_swap.setup(mission, world, player)
	var owned: Variant = SceneRouter.current_params.get(AircraftUnlocks.UNLOCKS_KEY, null)
	if owned != null:
		aircraft_swap.unlocks = AircraftUnlocks.from_param(owned)
	var active: Variant = SceneRouter.current_params.get(CampaignService.PARAM)
	if active is CampaignService:
		var session: CampaignService = active
		aircraft_swap.modifier = session.modified_aircraft


func _setup_ground_battle() -> void:
	if mission.ground_battle == null:
		return
	ground_battle = GroundBattle.new()
	ground_battle.name = "GroundBattle"
	ground_battle.projectile_pool = sandbox.projectile_pool
	add_child(ground_battle)
	ground_battle.setup(mission.ground_battle, mission.mission_seed)
	if ground_battle.bind_markers(sandbox.map if sandbox.map != null else sandbox, mission.ground_lanes) == 0:
		push_error("MissionController: ground battle lanes %s not found in the map" % [mission.ground_lanes])
		return
	ground_battle.lay_beds(spawner.surface)
	ground_view = GroundBattleView.new()
	ground_view.name = "GroundBattleView"
	sandbox.add_child(ground_view)
	ground_view.surface = spawner.surface
	ground_view.bind(ground_battle)
	if spawner.combat_fx != null:
		var battle_fx: BattleFx = BattleFx.new()
		sandbox.add_child(battle_fx)
		battle_fx.bind(ground_battle, ground_view, spawner.combat_fx)
	ground_battle.autostep = true
	ground_battle.start()


## The AI flies the player's aircraft, patrolling the first hostile area (else the map centre).
func _engage_autopilot(player: Aircraft) -> void:
	var profile: AiProfileDef = load(AUTOPILOT_PROFILE) as AiProfileDef
	var pilot: AiInputSource = AiInputSource.new(player, profile, Rng.stream(&"autopilot"))
	var patrol: Vector2 = Vector2.ZERO
	for marker_id: StringName in [&"area_ford", &"area_red_base"]:
		var marker: Node3D = spawner.marker(marker_id) as Node3D
		if marker != null:
			patrol = Vector2(marker.global_position.x, marker.global_position.z)
			break
	pilot.set_patrol_area(patrol)
	sandbox.set_input_source(pilot)


func _setup_perf_capture(player: Aircraft, mode: PerfCapture.Mode) -> void:
	perf_capture = PerfCapture.new()
	perf_capture.name = "PerfCapture"
	perf_capture.label = String(mission.id)
	perf_capture.quit_when_done = mode == PerfCapture.Mode.BENCHMARK
	perf_capture.player = player
	perf_capture.spawner = spawner
	perf_capture.wingmen = wingmen
	perf_capture.ground_battle = ground_battle
	perf_capture.projectile_pool = sandbox.projectile_pool
	add_child(perf_capture)


func is_running() -> bool:
	return director != null and director.phase == MissionDirector.Phase.RUNNING


func _place_player(player: Aircraft) -> void:
	var at: Node3D = spawner.marker(PLAYER_SPAWN_MARKER) as Node3D
	var pos: Vector2 = sandbox.start_position
	var heading: float = sandbox.start_heading
	var band: int = -1
	if at != null:
		pos = Vector2(at.global_position.x, at.global_position.z)
		heading = MapMarkers.heading_of(at)
		var spawn: SpawnMarker3D = at as SpawnMarker3D
		if spawn != null:
			band = spawn.band
	else:
		push_warning("MissionController: map has no '%s' marker" % PLAYER_SPAWN_MARKER)
	player.place(pos, heading, band)
	spawner.ai_patrol_center = pos
	sandbox.combat_session.reserve_lives = mission.player_lives
	sandbox.combat_session.start(player, pos, heading)
	sandbox.camera_rig.snap()


func _on_mission_finished(result: MissionResult) -> void:
	# Results screen frames are not gameplay frames; the step-down stays until the scene exits.
	if quality_governor != null:
		quality_governor.enabled = false
	if perf_capture != null:
		perf_capture.finish()
	Music.play_stinger(result.outcome == MissionResult.Outcome.SUCCESS)
	var active: Variant = SceneRouter.current_params.get(CampaignService.PARAM)
	if active is CampaignService:
		var campaign: CampaignService = active
		result.campaign_error = campaign.apply_mission_result(
			result, mission.rewards.sectors_flipped, mission.rewards.unlocks
		)
	mission_finished.emit(result)
