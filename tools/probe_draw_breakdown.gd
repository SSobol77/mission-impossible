# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Draw-call breakdown of the benchmark mission (M6-06): which part of the scene costs draw calls.
## Runs the benchmark with the autopilot and, every PROBE_EVERY_S seconds, hides one category at a
## time for two frames and records how many draw calls disappear. Categories: map, aircraft,
## ground (AA sites, ground battle view), missiles (pool + trails), projectiles (bullets, bombs),
## fx (CombatFx: pooled effects, wrecks), ui (CanvasLayers). Needs a renderer:
##   PROBE_TIER=low xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 --path . \
##     res://tools/probe_draw_breakdown.tscn
## Env: PROBE_TIER (low|medium|high, default low), PROBE_SECONDS (default 90), PROBE_EVERY_S (5), PROBE_VIEW
## (behind|above, default: the player's setting). `-- --touch` measures the HUD of a phone.
## Prints one JSON line per sample and a summary line (mean / max per category).
extends Node

const MISSION_SCENE: String = "res://src/mission/mission_sandbox.tscn"
const MISSION: String = "res://content/missions/benchmark/mission.tres"
const WARMUP_S: float = 8.0
const CATEGORIES: PackedStringArray = ["map", "aircraft", "ground", "missiles", "projectiles", "fx", "ui"]

var _seconds: float = 90.0
var _every: float = 5.0
var _elapsed: float = 0.0
var _next_sample: float = WARMUP_S
var _sampling: bool = false
var _samples: Array[Dictionary] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("PROBE_SECONDS").is_valid_float():
		_seconds = OS.get_environment("PROBE_SECONDS").to_float()
	if OS.get_environment("PROBE_EVERY_S").is_valid_float():
		_every = OS.get_environment("PROBE_EVERY_S").to_float()
	var tier_name: String = OS.get_environment("PROBE_TIER")
	var tier: int = Quality.SETTING_NAMES.find(StringName(tier_name if tier_name != "" else "low"))
	Quality.set_session_tier(tier if tier >= 0 else QualityProfile.Tier.LOW)
	var view: String = OS.get_environment("PROBE_VIEW")
	if view != "":
		Settings.set_value(&"controls", &"flight_view", StringName(view))
	_start.call_deferred()


func _start() -> void:
	var placeholder: Node = Node.new()
	get_tree().root.add_child(placeholder)
	get_tree().current_scene = placeholder
	SceneRouter.goto(MISSION_SCENE, {MissionController.PARAMS_KEY: MISSION, MissionController.AUTOPILOT_KEY: true})


func _process(delta: float) -> void:
	var scene: Node = get_tree().current_scene
	if SceneRouter.is_loading() or scene == null or scene.scene_file_path != MISSION_SCENE:
		return
	if _sampling:
		return
	if _elapsed == 0.0:
		# Measure the requested tier: llvmpipe would make the runtime governor step down to LOW.
		for governor: Node in scene.find_children("*", "QualityGovernor", true, false):
			(governor as QualityGovernor).enabled = false
	_elapsed += delta
	if _elapsed >= _seconds:
		_finish()
	elif _elapsed >= _next_sample:
		_next_sample += _every
		_sample(scene)


func _sample(scene: Node) -> void:
	_sampling = true
	# Freeze the mission while categories are toggled, so the differences are not polluted by
	# effects that start or end between the measured frames.
	get_tree().paused = true
	await _frames(2)
	var row: Dictionary = {"t": snappedf(_elapsed, 0.1), "total": _draw_calls()}
	for category: String in CATEGORIES:
		var hidden: Array[Node] = []
		for node: Node in nodes_of(scene, category):
			if _set_visible(node, false):
				hidden.append(node)
		await _frames(2)
		var without: int = _draw_calls()
		for node: Node in hidden:
			_set_visible(node, true)
		await _frames(2)
		row[category] = maxi(_draw_calls() - without, 0)
	get_tree().paused = false
	print(JSON.stringify(row))
	_samples.append(row)
	_sampling = false


## Top-level nodes of `scene` in `category`.
static func nodes_of(scene: Node, category: String) -> Array[Node]:
	var out: Array[Node] = []
	for child: Node in scene.get_children():
		if category_of(child) == category:
			out.append(child)
	return out


## Category of a top-level node of the mission scene, or "" when it draws nothing of interest.
static func category_of(node: Node) -> String:
	var n: String = String(node.name).to_lower()
	var category: String = ""
	if node is CanvasLayer:
		category = "ui"
	elif n.ends_with("map"):
		category = "map"
	elif n == "missilepool":
		category = "missiles"
	elif n == "projectilepool" or n == "bombpool":
		category = "projectiles"
	elif n == "combatfx":
		category = "fx"
	elif n == "groundbattleview" or n.contains("_aa_") or n.contains("_sam") or n.contains("_radar"):
		category = "ground"
	elif node is Aircraft or n.begins_with("wingman") or n == "aircraft" or _is_airframe_name(n):
		category = "aircraft"
	return category


static func _is_airframe_name(n: String) -> bool:
	return n.contains("fighter") or n.contains("bomber") or n.contains("scout")


func _set_visible(node: Node, value: bool) -> bool:
	if node is Node3D:
		var spatial: Node3D = node as Node3D
		var was: bool = spatial.visible
		spatial.visible = value
		return was != value
	if node is CanvasLayer:
		var layer: CanvasLayer = node as CanvasLayer
		var was_layer: bool = layer.visible
		layer.visible = value
		return was_layer != value
	return false


static func _max_of(values: Array[int]) -> int:
	var best: int = 0
	for v: int in values:
		best = maxi(best, v)
	return best


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _draw_calls() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)


func _finish() -> void:
	set_process(false)
	var summary: Dictionary = {"samples": _samples.size(), "tier": Quality.SETTING_NAMES[Quality.current_tier()]}
	for key: String in ["total"] + Array(CATEGORIES):
		var values: Array[int] = []
		for row: Dictionary in _samples:
			var value: int = row[key]
			values.append(value)
		var total: int = 0
		for v: int in values:
			total += v
		summary[key] = {"mean": snappedf(float(total) / maxf(values.size(), 1.0), 0.1), "max": _max_of(values)}
	print("draw breakdown: " + JSON.stringify(summary))
	Quality.set_session_tier(-1)
	get_tree().quit(0)
