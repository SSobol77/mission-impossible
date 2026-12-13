# SPDX-License-Identifier: GPL-2.0-only
## Route probe (M3-09): flies the player of a recon mission through its primary objective's photo
## targets with WaypointInputSource (camera held, fixed band) and reports whether the mission
## succeeds at the mission's AI difficulty, how long it took and the HP left. Shows that the mission
## is completable with a plain, skill-free flight path.
## Run: PROBE_MISSION=res://content/missions/m01/mission.tres \
##      godot --headless --fixed-fps 60 --path . res://tools/probe_mission_route.tscn
## Env: PROBE_MISSION (required), PROBE_BAND (0 LOW, 1 MID, 2 HIGH; default 2), PROBE_TIMEOUT_S (600).
## Prints one JSON line; exit 0 only when the mission ended in success.
extends Node

const SCENE: String = "res://src/mission/mission_sandbox.tscn"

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
	SceneRouter.current_params = {MissionController.PARAMS_KEY: mission_path}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	var results: Node = _sandbox.get_node(^"ResultsScreen")
	_sandbox.remove_child(results)
	results.free()
	add_child(_sandbox)
	_controller = _sandbox.get_node(^"MissionController")
	_controller.mission_finished.connect(func(r: MissionResult) -> void: _result = r)
	var waypoints: PackedVector2Array = PackedVector2Array()
	for objective: ObjectiveDef in _controller.mission.objectives_with_role(ObjectiveDef.Role.PRIMARY):
		if objective is ReconTargetsDef:
			for marker: StringName in (objective as ReconTargetsDef).target_markers:
				var node: Node3D = _controller.spawner.marker(marker) as Node3D
				waypoints.append(Vector2(node.global_position.x, node.global_position.z))
	_pilot = WaypointInputSource.new(_sandbox.aircraft, waypoints, band as AltitudeBand.Band)
	_pilot.hold_special = true
	_sandbox.set_input_source(_pilot)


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
		"player_hp": snappedf(_sandbox.aircraft.health.hp, 0.1),
		"player_losses": _controller.world.player_losses(),
	}
	print(JSON.stringify(report))
	get_tree().quit(0 if ok else 1)
