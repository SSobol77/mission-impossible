# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission HUD cost probe (M3-06 budget: HUD ≤ 1 ms/frame on the Android reference device).
##
## Plays the template mission (`src/mission/mission_sandbox.tscn`) with the player on autopilot
## (Pilot AI) for PROBE_SECONDS of real frames and reports the HUD's self-measured CPU time per
## frame (its `_process` plus radar and off-screen indicator `_draw`). Needs a renderer for real
## draw calls:
##   xvfb-run -a godot --rendering-driver opengl3 --resolution 2340x1080 --path . res://tools/probe_hud.tscn
## Env: PROBE_SECONDS (20), PROBE_BUDGET_MS (1.0, applies to the mean), PROBE_SCREENSHOT (PNG path,
## taken at the end), PROBE_COLORBLIND=1 (M7-09 colour-blind palette and shape markers),
## PROBE_TEXT_SCALE (M7-09 text scale, e.g. 1.5). Prints one JSON line; exit 1 over budget or when the HUD did not bind.
extends Node

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const PROFILE: String = "res://content/ai/fighter_pilot.tres"

var _sandbox: FlightSandbox
var _hud: MissionHud
var _seconds: float = 20.0
var _elapsed: float = 0.0
var _samples: PackedFloat64Array = PackedFloat64Array()
var _last_total: int = 0


func _ready() -> void:
	if OS.has_environment("PROBE_SECONDS"):
		_seconds = OS.get_environment("PROBE_SECONDS").to_float()
	TranslationServer.set_locale(OS.get_environment("PROBE_LOCALE") if OS.has_environment("PROBE_LOCALE") else "en")
	if OS.get_environment("PROBE_COLORBLIND") == "1":
		Accessibility.colorblind = true
	if OS.get_environment("PROBE_TEXT_SCALE").is_valid_float():
		Accessibility.set_text_scale(OS.get_environment("PROBE_TEXT_SCALE").to_float())
	if OS.has_environment("PROBE_MISSION"):
		SceneRouter.current_params = {MissionController.PARAMS_KEY: OS.get_environment("PROBE_MISSION")}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	_hud = _sandbox.get_node(^"MissionHud")
	var player: Aircraft = _sandbox.aircraft
	var profile: AiProfileDef = load(PROFILE)
	var pilot: AiInputSource = AiInputSource.new(player, profile, Rng.stream(&"ai_player"))
	pilot.set_patrol_area(Vector2(0, -700))
	_sandbox.set_input_source(pilot)


func _process(delta: float) -> void:
	_elapsed += delta
	# The HUD processes before this node (tree order); sample its per-frame cost.
	if _hud.frames_measured > 1:
		_samples.append((_hud.cost_usec_total - _last_total) / 1000.0)
	_last_total = _hud.cost_usec_total
	if _elapsed < _seconds:
		return
	set_process(false)
	var budget: float = 1.0
	if OS.has_environment("PROBE_BUDGET_MS"):
		budget = OS.get_environment("PROBE_BUDGET_MS").to_float()
	var shot: String = OS.get_environment("PROBE_SCREENSHOT")
	if shot != "":
		get_viewport().get_texture().get_image().save_png(shot)
	var mean: float = _mean(_samples)
	var report: Dictionary = {
		"hud_frames": _samples.size(),
		"hud_mean_ms": snappedf(mean, 0.001),
		"hud_p95_ms": snappedf(_percentile(_samples, 0.95), 0.001),
		"hud_max_ms": snappedf(_percentile(_samples, 1.0), 0.001),
		"process_ms_mean": snappedf(_hud.process_usec_total / 1000.0 / maxf(_hud.frames_measured, 1), 0.001),
		"radar_ms_mean": snappedf(_hud.radar_usec_total / 1000.0 / maxf(_hud.frames_measured, 1), 0.001),
		"indicators_ms_mean": snappedf(_hud.indicators_usec_total / 1000.0 / maxf(_hud.frames_measured, 1), 0.001),
		"radar_redraws": _hud.radar().redraws,
		"objectives": _hud.objective_lines.size(),
		"mission_time_s": snappedf(_hud.director.time_s if _hud.director != null else 0.0, 0.1),
		"budget_ms": budget,
		"renderer": RenderingServer.get_current_rendering_driver_name(),
		"viewport": str(get_viewport().get_visible_rect().size),
		"cpu": OS.get_processor_name(),
	}
	print(JSON.stringify(report))
	get_tree().quit(0 if _hud.director != null and mean <= budget else 1)


static func _mean(values: PackedFloat64Array) -> float:
	var total: float = 0.0
	for v: float in values:
		total += v
	return total / maxf(values.size(), 1.0)


static func _percentile(values: PackedFloat64Array, q: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: PackedFloat64Array = values.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(q * sorted.size()) - 1, 0, sorted.size() - 1)]
