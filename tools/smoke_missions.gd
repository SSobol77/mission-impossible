# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission smoke-test harness (M3-11). Loads every mission headless in the real mission scene,
## flies the player with the AI autopilot (an InputSource like any other) and simulates
## SMOKE_SECONDS of mission time as fast as the CPU allows. A mission fails the smoke test on:
## - any engine/script error or failed assert logged while it runs (captured by a Logger),
## - non-finite player state, or a mission that never started,
## - a determinism mismatch: the run is recorded (player intents, one per poll) and replayed from
##   the same mission seed; the state hash after the same number of physics ticks must match. The replay
##   shows the war from the Red side (`HomeSide`, M8-35), so the match also proves that both sides play alike.
## Missions: every res://content/missions/*/mission.tres, or SMOKE_MISSIONS (comma list of paths).
## Run: godot --headless --fixed-fps 60 --path . res://tools/smoke_missions.tscn
## `--fixed-fps 60` decouples the frame loop from wall time (one 1/60 s physics tick per frame, no
## sleeping), which is the fastest exact simulation. `Engine.time_scale` is deliberately left at 1:
## Godot scales the physics step by it, so a scaled run would test different, coarser physics.
## Env: SMOKE_SECONDS (default 60), SMOKE_MISSIONS, SMOKE_BUDGET_S (wall-clock budget, 180),
## SMOKE_PART ("1/2": every second mission from the first, "2/2" the others: parts can run side by side),
## SMOKE_PERTURB_POLL (invert one replayed input: the run must then report deterministic=false).
## Prints one JSON line per mission and a summary; exit 1 on any failure.
class_name MissionSmokeHarness
extends Node

enum Pass { RECORD, REPLAY }

const MISSIONS_DIR: String = "res://content/missions"
const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const PROFILE: String = "res://content/ai/scripted_pilot.tres"
## Runs after every gameplay node (director: 200), so the hash sees a completed tick.
const HARNESS_PRIORITY: int = 10000
## Hash quantisation (docs/09-testing-qa.md §2).
const POSITION_STEP: float = 0.01
const VALUE_STEP: float = 0.001


## Delegates to an inner source and keeps a copy of every intent, in poll order.
class RecordingSource:
	extends InputSource

	var inner: InputSource
	var intents: Array[ControlIntent] = []

	func _init(p_inner: InputSource) -> void:
		inner = p_inner

	func poll(tick: int) -> ControlIntent:
		var intent: ControlIntent = inner.poll(tick)
		intents.append(intent.copy())
		return intent


## Returns recorded intents in poll order, ignoring the aircraft's tick (which restarts at 0 on
## respawn); neutral input once the recording is exhausted.
class SequentialReplaySource:
	extends InputSource

	var intents: Array[ControlIntent] = []
	var polls: int = 0
	## Poll index whose steering is inverted (negative test of the hash check); -1 = none.
	var perturb_poll: int = -1

	func _init(p_intents: Array[ControlIntent], p_perturb_poll: int = -1) -> void:
		intents = p_intents
		perturb_poll = p_perturb_poll

	func poll(_tick: int) -> ControlIntent:
		var index: int = polls
		polls += 1
		if index >= intents.size():
			return ControlIntent.neutral()
		var intent: ControlIntent = intents[index].copy()
		if index == perturb_poll:
			intent.steer = Vector2(-1.0 if intent.steer.x >= 0.0 else 1.0, intent.steer.y)
		return intent


## Counts errors and warnings logged by the engine and scripts (may be called from any thread).
class ErrorCounter:
	extends Logger

	var errors: PackedStringArray = PackedStringArray()
	var _mutex: Mutex = Mutex.new()

	func _log_error(
		function: String,
		file: String,
		line: int,
		code: String,
		rationale: String,
		_editor_notify: bool,
		error_type: int,
		_script_backtraces: Array[ScriptBacktrace]
	) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		var text: String = rationale if rationale != "" else code
		_mutex.lock()
		errors.append("%s (%s:%d %s)" % [text, file, line, function])
		_mutex.unlock()

	func take() -> PackedStringArray:
		_mutex.lock()
		var out: PackedStringArray = errors
		errors = PackedStringArray()
		_mutex.unlock()
		return out


var _missions: PackedStringArray = PackedStringArray()
var _seconds: float = 60.0
var _budget_s: float = 180.0
var _perturb_poll: int = -1
var _target_ticks: int = 0
var _index: int = 0
var _pass: Pass = Pass.RECORD
var _sandbox: FlightSandbox
var _controller: MissionController
var _recorder: RecordingSource
var _ticks: int = 0
var _record_hash: String = ""
var _record_result: Dictionary = {}
var _errors: ErrorCounter = ErrorCounter.new()
var _reports: Array[Dictionary] = []
var _started_usec: int = 0
var _mission_usec: int = 0


func _ready() -> void:
	if OS.has_environment("SMOKE_SECONDS"):
		_seconds = OS.get_environment("SMOKE_SECONDS").to_float()
	if OS.has_environment("SMOKE_PERTURB_POLL"):
		_perturb_poll = OS.get_environment("SMOKE_PERTURB_POLL").to_int()
	if OS.has_environment("SMOKE_BUDGET_S"):
		_budget_s = OS.get_environment("SMOKE_BUDGET_S").to_float()
	_missions = (
		OS.get_environment("SMOKE_MISSIONS").split(",", false)
		if OS.has_environment("SMOKE_MISSIONS")
		else discover_missions(MISSIONS_DIR)
	)
	_target_ticks = ceili(_seconds * Engine.physics_ticks_per_second)
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = HARNESS_PRIORITY
	TranslationServer.set_locale("en")
	OS.add_logger(_errors)
	_started_usec = Time.get_ticks_usec()
	if OS.has_environment("SMOKE_PART"):
		_missions = part_of(_missions, OS.get_environment("SMOKE_PART"))
	if _missions.is_empty():
		push_error("smoke: no missions found")
		get_tree().quit(1)
		return
	_start_pass.call_deferred()


## Part "number/count" of the missions, dealt out in turn so that heavy neighbours share the load.
static func part_of(missions: PackedStringArray, part: String) -> PackedStringArray:
	var numbers: PackedStringArray = part.split("/")
	var count: int = numbers[1].to_int() if numbers.size() == 2 else 0
	var number: int = numbers[0].to_int()
	var chosen: PackedStringArray = PackedStringArray()
	if number < 1 or number > count:
		push_error("smoke_missions: SMOKE_PART '%s' is not <number>/<count>" % part)
		return chosen
	for i: int in range(number - 1, missions.size(), count):
		chosen.append(missions[i])
	return chosen


## Every `<dir>/<mission>/mission.tres`, sorted, so new missions are picked up automatically.
static func discover_missions(dir: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for sub: String in DirAccess.get_directories_at(dir):
		var path: String = "%s/%s/mission.tres" % [dir, sub]
		if ResourceLoader.exists(path):
			out.append(path)
	out.sort()
	return out


## SHA-256 over the gameplay state (docs/09-testing-qa.md §2): player flight + health, every
## active unit and queued simulation work. Never serialize Nodes, instance IDs or render data.
static func state_hash(sandbox: FlightSandbox, controller: MissionController) -> String:
	var state: Array = []
	var player: Aircraft = sandbox.aircraft
	var flight: FlightModel = player.flight
	(
		state
		. append(
			[
				flight.position.snappedf(POSITION_STEP),
				snappedf(flight.heading, VALUE_STEP),
				snappedf(flight.speed, VALUE_STEP),
				flight.band,
				flight.ticks,
				snappedf(player.health.hp, VALUE_STEP),
			]
		)
	)
	state.append(
		[
			flight.bank,
			flight.turn_rate,
			flight.target_band,
			flight.band_transition,
			flight.pitch,
			flight.throttle,
			flight.vertical_speed,
			flight.anchor_height,
			flight.airframe.roll_rate if flight.airframe != null else 0.0,
			flight.airframe.pull_rate if flight.airframe != null else 0.0
		]
	)
	var targets: Array[CombatTarget] = sandbox.projectile_pool.targets()
	if controller.wingmen != null:
		state.append(controller.wingmen.command)
		for ally: Aircraft in controller.wingmen.wingmen:
			_append_aircraft(state, ally, targets)
	for unit: Node3D in controller.spawner.active_units():
		if unit is Aircraft:
			_append_aircraft(state, unit as Aircraft, targets)
		var health: Health = unit.get(&"health")
		var hp: float = health.hp if health != null else -1.0
		state.append([String(unit.name), unit.global_position.snappedf(POSITION_STEP), snappedf(hp, VALUE_STEP)])
	var director: MissionDirector = controller.director
	state.append([director.phase, director.ticks, snappedf(director.time_s, VALUE_STEP)])
	for runtime: ObjectiveRuntime in director.objectives():
		state.append(
			[runtime.def.id, runtime.state, runtime.activated_at, runtime.finished_at, runtime.progress, runtime.goal]
		)
		state.append(
			[
				runtime.photo_timers,
				runtime.photographed,
				runtime.losses_at_activation,
				runtime.held_s,
				runtime.breached,
				runtime.pending_spawns
			]
		)
		state.append(
			[
				runtime.step_index,
				runtime.step_held_s,
				runtime.step_credited,
				runtime.step_destroyed_seen,
				runtime.step_gap_left,
				runtime.step_started,
				runtime.step_wrong_band
			]
		)
	for trigger: TriggerRuntime in director._triggers:
		state.append([trigger.def.id, trigger.fires, trigger.armed, trigger.enabled])
	var spawner: Spawner = controller.spawner
	state.append([spawner.time_s, spawner._group_spawned, spawner._entered_count])
	for request: Spawner.SpawnRequest in spawner._requests:
		state.append([request.group.id, request.next_index, request.next_time])
	state.append(Rng.get_mission_seed())
	var streams: Array[StringName] = Rng._streams.keys()
	streams.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for stream_name: StringName in streams:
		# The recording pilot is replaced by stored intents on replay.
		if stream_name != &"smoke_autopilot":
			state.append([stream_name, Rng._streams[stream_name].state])
	if controller.ground_battle != null:
		_append_ground(state, controller.ground_battle)
	_append_pools(state, sandbox, targets)
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(state))
	return ctx.finish().hex_encode()


static func _append_aircraft(state: Array, unit: Aircraft, targets: Array[CombatTarget]) -> void:
	var model: FlightModel = unit.flight
	state.append(
		[
			unit.health.hp,
			model.position,
			model.heading,
			model.speed,
			model.band,
			model.target_band,
			model.band_transition,
			model.ticks,
			model.bank,
			model.turn_rate,
			model.throttle,
			model.vertical_speed,
			model.anchor_height,
			model.pitch
		]
	)
	var pilot: AiInputSource = unit.input_source as AiInputSource
	if pilot == null:
		return
	state.append([pilot.state, pilot.command, targets.find(pilot.target), targets.find(pilot.ordered_target)])
	state.append(
		[pilot._rng.state, pilot._pending_state, pilot._pending_timer, pilot._decision_timer, pilot._aim_error_deg]
	)
	state.append(
		[
			pilot._evade_timer,
			pilot._evade_turn,
			pilot._evade_band_dir,
			pilot._last_incoming,
			pilot._flare_timer,
			pilot._secondary_was_pressed,
			pilot._patrol_angle
		]
	)


static func _append_ground(state: Array, battle: GroundBattle) -> void:
	state.append(
		[
			battle._rng.state,
			battle.elapsed_s,
			battle.ticks,
			battle._accum,
			battle._started,
			battle._waves,
			battle._next_wave_s
		]
	)
	state.append([battle._cp_control, battle._cp_owner, battle._active, battle._free])
	for slot: int in battle._active:
		state.append(
			[
				battle._def[slot].id,
				battle._health[slot].hp,
				battle._team[slot],
				battle._lane[slot],
				battle._dist[slot],
				battle._pos[slot],
				battle._reload[slot],
				battle._retarget[slot],
				battle._enemy[slot]
			]
		)


static func _append_pools(state: Array, sandbox: FlightSandbox, targets: Array[CombatTarget]) -> void:
	var projectile: ProjectilePool = sandbox.projectile_pool
	state.append([projectile._active, projectile._free])
	for slot: int in projectile._active:
		state.append(
			[
				projectile._weapon[slot].id,
				projectile._team[slot],
				projectile._pos[slot],
				projectile._vel[slot],
				projectile._life[slot],
				projectile._band[slot]
			]
		)
	var missile: MissilePool = sandbox.missile_pool
	state.append([missile._active, missile._free])
	for slot: int in missile._active:
		state.append(
			[
				missile._weapon[slot].id,
				missile._team[slot],
				missile._pos[slot],
				missile._dir[slot],
				missile._height[slot],
				missile._life[slot],
				missile._band[slot],
				missile._prev_los[slot],
				missile._has_prev_los[slot],
				targets.find(missile._target[slot])
			]
		)
	var bomb: BombPool = sandbox.bomb_pool
	state.append([bomb._active, bomb._free])
	for slot: int in bomb._active:
		state.append(
			[
				bomb._weapon[slot].id,
				bomb._team[slot],
				bomb._origin[slot],
				bomb._vel[slot],
				bomb._height0[slot],
				bomb._time[slot],
				bomb._fall[slot],
				bomb._steer_offset[slot],
				bomb._steer_vel[slot],
				bomb._steer_input[slot]
			]
		)


func _start_pass() -> void:
	_errors.take()
	_mission_usec = Time.get_ticks_usec() if _pass == Pass.RECORD else _mission_usec
	var path: String = _missions[_index]
	SceneRouter.current_params = {MissionController.PARAMS_KEY: path}
	HomeSide.apply(Team.Faction.RED if _pass == Pass.REPLAY else Team.Faction.BLUE)
	GameClock.set_paused(false)
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	# No results screen: it pauses the tree after the mission ends, and the run keeps ticking.
	var results: Node = _sandbox.get_node(^"ResultsScreen")
	_sandbox.remove_child(results)
	results.free()
	add_child(_sandbox)
	_controller = _sandbox.get_node(^"MissionController")
	var player: Aircraft = _sandbox.aircraft
	if _pass == Pass.RECORD:
		var profile: AiProfileDef = load(PROFILE)
		var pilot: AiInputSource = AiInputSource.new(player, profile, Rng.stream(&"smoke_autopilot"))
		pilot.set_patrol_area(_patrol_point())
		_recorder = RecordingSource.new(pilot)
		_sandbox.set_input_source(_recorder)
	else:
		_sandbox.set_input_source(SequentialReplaySource.new(_recorder.intents, _perturb_poll))
		_hide_instruments()
	_ticks = 0


## The replay only has to end in the same state, so it does not draw the HUD that the recorded pass has just drawn.
func _hide_instruments() -> void:
	for node: Node in _sandbox.find_children("*", "CanvasLayer", true, false):
		(node as CanvasLayer).visible = false


## Patrols over the first hostile area marker, else the map centre: the autopilot meets the enemy.
func _patrol_point() -> Vector2:
	var red_base: Node3D = _controller.spawner.marker(&"area_red_base") as Node3D
	if red_base != null:
		return Vector2(red_base.global_position.x, red_base.global_position.z)
	return Vector2.ZERO


func _physics_process(_delta: float) -> void:
	if _sandbox == null or GameClock.is_paused():
		return
	_ticks += 1
	if _ticks < _target_ticks:
		return
	var digest: String = state_hash(_sandbox, _controller)
	var errors: PackedStringArray = _errors.take()
	var player: Aircraft = _sandbox.aircraft
	var finite: bool = player.flight.position.is_finite() and is_finite(player.flight.heading)
	var started: bool = _controller.director.phase != MissionDirector.Phase.IDLE
	if _pass == Pass.RECORD:
		_record_hash = digest
		_record_result = {
			"mission": _missions[_index],
			"ticks": _ticks,
			"mission_time_s": snappedf(_controller.director.time_s, 0.01),
			"phase": MissionDirector.Phase.keys()[_controller.director.phase],
			"kills": _sandbox.combat_session.player_kills,
			"recorded_intents": _recorder.intents.size(),
			"hash": digest.substr(0, 16),
			"errors": errors,
			"finite": finite,
			"started": started,
		}
		_end_sandbox()
		_pass = Pass.REPLAY
		_start_pass.call_deferred()
		return
	var report: Dictionary = _record_result
	var replay_errors: PackedStringArray = errors
	report["replay_errors"] = replay_errors
	report["deterministic"] = digest == _record_hash
	report["wall_s"] = snappedf((Time.get_ticks_usec() - _mission_usec) / 1.0e6, 0.01)
	var record_errors: PackedStringArray = report["errors"]
	var record_ok: bool = report["started"] and report["finite"]
	report["ok"] = (
		record_ok
		and started
		and finite
		and digest == _record_hash
		and record_errors.is_empty()
		and replay_errors.is_empty()
	)
	print(JSON.stringify(report))
	_reports.append(report)
	_end_sandbox()
	_index += 1
	_pass = Pass.RECORD
	if _index < _missions.size():
		_start_pass.call_deferred()
	else:
		_finish.call_deferred()


func _end_sandbox() -> void:
	GameClock.set_paused(false)
	remove_child(_sandbox)
	_sandbox.queue_free()
	_sandbox = null


func _finish() -> void:
	var ok: int = 0
	for report: Dictionary in _reports:
		if report["ok"]:
			ok += 1
	var wall_s: float = (Time.get_ticks_usec() - _started_usec) / 1.0e6
	var in_budget: bool = wall_s <= _budget_s
	print(
		(
			"mission smoke: %d/%d ok, %.0f s simulated each, %.1f s wall (budget %.0f s)"
			% [ok, _reports.size(), _seconds, wall_s, _budget_s]
		)
	)
	OS.remove_logger(_errors)
	HomeSide.apply(Team.Faction.BLUE)
	# Let the audio mixer release loop playbacks from the final sandbox before shutdown.
	var deadline: int = Time.get_ticks_msec() + 100
	while Time.get_ticks_msec() < deadline:
		OS.delay_msec(5)
		await get_tree().process_frame
	get_tree().quit(0 if ok == _reports.size() and in_budget else 1)
