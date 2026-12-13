# SPDX-License-Identifier: GPL-2.0-only
## Mission smoke-test harness (M3-11). Loads every mission headless in the real mission scene,
## flies the player with the AI autopilot (an InputSource like any other) and simulates
## SMOKE_SECONDS of mission time as fast as the CPU allows. A mission fails the smoke test on:
## - any engine/script error or failed assert logged while it runs (captured by a Logger),
## - non-finite player state, or a mission that never started,
## - a determinism mismatch: the run is recorded (player intents, one per poll) and replayed from
##   the same mission seed; the state hash after the same number of physics ticks must match.
## Missions: every res://content/missions/*/mission.tres, or SMOKE_MISSIONS (comma list of paths).
## Run: godot --headless --fixed-fps 60 --path . res://tools/smoke_missions.tscn
## `--fixed-fps 60` decouples the frame loop from wall time (one 1/60 s physics tick per frame, no
## sleeping), which is the fastest exact simulation. `Engine.time_scale` is deliberately left at 1:
## Godot scales the physics step by it, so a scaled run would test different, coarser physics.
## Env: SMOKE_SECONDS (default 60), SMOKE_MISSIONS, SMOKE_BUDGET_S (wall-clock budget, 180),
## SMOKE_PERTURB_POLL (invert one replayed input: the run must then report deterministic=false).
## Prints one JSON line per mission and a summary; exit 1 on any failure.
class_name MissionSmokeHarness
extends Node

enum Pass { RECORD, REPLAY }

const MISSIONS_DIR: String = "res://content/missions"
const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const PROFILE: String = "res://content/ai/fighter_pilot.tres"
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
	if _missions.is_empty():
		push_error("smoke: no missions found")
		get_tree().quit(1)
		return
	_start_pass.call_deferred()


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
## active unit, director progress. Positions are rounded to 1 cm, angles and HP to 1e-3.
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
	for unit: Node3D in controller.spawner.active_units():
		var health: Health = unit.get(&"health")
		var hp: float = health.hp if health != null else -1.0
		state.append([String(unit.name), unit.global_position.snappedf(POSITION_STEP), snappedf(hp, VALUE_STEP)])
	var director: MissionDirector = controller.director
	state.append([director.phase, director.ticks, snappedf(director.time_s, VALUE_STEP)])
	for runtime: ObjectiveRuntime in director.objectives():
		state.append([runtime.def.id, runtime.state])
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(state))
	return ctx.finish().hex_encode()


func _start_pass() -> void:
	_errors.take()
	_mission_usec = Time.get_ticks_usec() if _pass == Pass.RECORD else _mission_usec
	var path: String = _missions[_index]
	SceneRouter.current_params = {MissionController.PARAMS_KEY: path}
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
	_ticks = 0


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
	get_tree().quit(0 if ok == _reports.size() and in_budget else 1)
