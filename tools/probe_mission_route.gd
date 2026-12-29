# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Route probe (M3-09, M3-10): flies the player of a recon mission through its primary objective's
## photo targets with WaypointInputSource (camera held, fixed band); for an interception mission
## (DestroyTargets primary with a fail area) the standard AI fighter pilot (Pilot difficulty)
## waits between that area and the attackers' spawn instead. Reports whether the mission succeeds
## at the mission's AI difficulty, how long it took, HP left, kills and fail-area breaches. For recon
## it shows that the mission is completable with a plain, skill-free flight path; for interception
## it is informational only (an AI pilot does not prioritise the objective like a player does).
## Run: PROBE_MISSION=res://content/missions/m01/mission.tres \
##      godot --headless --fixed-fps 60 --path . res://tools/probe_mission_route.tscn
## Env: PROBE_MISSION (required), PROBE_BAND (0 LOW, 1 MID, 2 HIGH; default 2), PROBE_TIMEOUT_S (600),
## PROBE_AIRCRAFT (e.g. blue_bomber_t1; default the recommended aircraft),
## PROBE_SEED (replaces the mission seed), PROBE_JITTER, PROBE_HANDICAP and PROBE_UPGRADES (see ProbeSetup),
## PROBE_PILOT ("auto" default; "none" = the player holds neutral input, to check the fail path).
## Prints one JSON line; exit 0 only when the mission ended in success.
extends Node

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const DEFENDER_PROFILE: String = "res://content/ai/scripted_pilot.tres"
## Fraction of the way from the protected area towards the attackers' spawn where the defender waits.
const INTERCEPT_FRACTION: float = 0.5

## Keeps the cached mission (and its PROBE_SEED) alive.
var _mission: MissionDef
var _sandbox: FlightSandbox
var _controller: MissionController
var _pilot: WaypointInputSource
var _timeout_s: float = 600.0
var _elapsed: float = 0.0
var _result: MissionResult


func _ready() -> void:
	var mission_path: String = OS.get_environment("PROBE_MISSION")
	if OS.has_environment("PROBE_TIMEOUT_S"):
		_timeout_s = OS.get_environment("PROBE_TIMEOUT_S").to_float()
	var band: int = OS.get_environment("PROBE_BAND").to_int() if OS.has_environment("PROBE_BAND") else 2
	_mission = load(mission_path) as MissionDef
	if OS.get_environment("PROBE_SEED") != "":
		_mission.mission_seed = OS.get_environment("PROBE_SEED").to_int()
	var flown: AircraftDef = _mission.allowed_aircraft[0]
	if OS.has_environment("PROBE_AIRCRAFT"):
		flown = load("res://content/aircraft/%s.tres" % OS.get_environment("PROBE_AIRCRAFT")) as AircraftDef
	SceneRouter.current_params = {
		MissionController.PARAMS_KEY: mission_path,
		MissionController.AIRCRAFT_KEY: flown,
	}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	var results: Node = _sandbox.get_node(^"ResultsScreen")
	_sandbox.remove_child(results)
	results.free()
	ProbeSetup.attach(_sandbox)
	add_child(_sandbox)
	_controller = _sandbox.get_node(^"MissionController")
	ProbeSetup.jitter(_sandbox.aircraft, _mission.mission_seed)
	_controller.mission_finished.connect(func(r: MissionResult) -> void: _result = r)
	var waypoints: PackedVector2Array = PackedVector2Array()
	for objective: ObjectiveDef in _controller.mission.objectives_with_role(ObjectiveDef.Role.PRIMARY):
		if objective is ReconTargetsDef:
			for marker: StringName in (objective as ReconTargetsDef).target_markers:
				var node: Node3D = _controller.spawner.marker(marker) as Node3D
				waypoints.append(Vector2(node.global_position.x, node.global_position.z))
	_pilot = WaypointInputSource.new(_sandbox.aircraft, waypoints, band as AltitudeBand.Band)
	_pilot.hold_special = true
	var defend: Node3D = _defence_marker()
	if OS.get_environment("PROBE_PILOT") == "none":
		_pilot = WaypointInputSource.new(_sandbox.aircraft, PackedVector2Array(), band as AltitudeBand.Band)
		_sandbox.set_input_source(_pilot)
	elif waypoints.is_empty() and defend != null:
		# Interception: the standard AI fighter pilot defends the protected area.
		var profile: AiProfileDef = load(DEFENDER_PROFILE)
		var ai: AiInputSource = AiInputSource.new(_sandbox.aircraft, profile, Rng.stream(&"probe_defender"))
		ai.set_patrol_area(_intercept_point(defend))
		_sandbox.set_input_source(ai)
	else:
		_sandbox.set_input_source(_pilot)


## Fail area of a DestroyTargets primary (interception missions), or null.
func _defence_marker() -> Node3D:
	for objective: ObjectiveDef in _controller.mission.objectives_with_role(ObjectiveDef.Role.PRIMARY):
		var destroy: DestroyTargetsDef = objective as DestroyTargetsDef
		if destroy != null and destroy.fail_area_marker != &"":
			return _controller.spawner.marker(destroy.fail_area_marker) as Node3D
	return null


## Where the defender waits: halfway between the protected area and the attackers' spawn marker,
## so it meets each wave before the area (a player who reads the briefing flies north).
func _intercept_point(defend: Node3D) -> Vector2:
	var area: Vector2 = Vector2(defend.global_position.x, defend.global_position.z)
	for objective: ObjectiveDef in _controller.mission.objectives_with_role(ObjectiveDef.Role.PRIMARY):
		var destroy: DestroyTargetsDef = objective as DestroyTargetsDef
		if destroy == null or destroy.target_group == &"":
			continue
		for group: SpawnGroupDef in _controller.mission.spawn_groups:
			if group.id == destroy.target_group:
				var spawn: Node3D = _controller.spawner.marker(group.spawn_marker) as Node3D
				return area.lerp(Vector2(spawn.global_position.x, spawn.global_position.z), INTERCEPT_FRACTION)
	return area


## Targets that reached the fail area of the primary (interception missions), else 0.
func _breached() -> int:
	var total: int = 0
	for objective: ObjectiveDef in _controller.mission.objectives_with_role(ObjectiveDef.Role.PRIMARY):
		total += _controller.director.objective_runtime(objective.id).breached
	return total


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if _result == null and _elapsed < _timeout_s:
		return
	set_physics_process(false)
	var ok: bool = _result != null and _result.succeeded()
	var report: Dictionary = {
		"mission": String(_controller.mission.id),
		"success": ok,
		"reason": MissionResult.Reason.keys()[_result.reason] if _result != null else "TIMEOUT",
		"mission_time_s": snappedf(_controller.director.time_s, 0.1),
		"stars": _result.stars if _result != null else 0,
		"waypoints_reached": _pilot.index,
		"player_max_hp": _sandbox.aircraft.health.max_hp,
		"player_hp": snappedf(_sandbox.aircraft.health.hp, 0.1),
		"player_losses": _controller.world.player_losses(),
		"kills": _result.kills if _result != null else 0,
		"breached": _breached(),
	}
	print(JSON.stringify(report))
	get_tree().quit(0 if ok else 1)
