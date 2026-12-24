# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Runs the runtime tier controller during a mission (M6-04). Child of MissionController: measures
## real frame times in `_process` (presentation only, no gameplay state), skips paused frames and
## asks `Quality` to step down when a TierController window says so. Leaving the mission scene
## clears the step-down, so the next mission starts at the user's tier again.
## Shader pipelines compiled during play (first use of an effect with an empty shader cache) make
## single frames slow without saying anything about the device: a compilation restarts the window
## and its warm-up. Pipelines are finite, so a device that is really too slow still steps down.
class_name QualityGovernor
extends Node

signal stepped_down(tier: QualityProfile.Tier, p95_ms: float)

## Compilations while drawing; the other monitors count work done while loading.
const COMPILATION_MONITORS: Array[Performance.Monitor] = [
	Performance.PIPELINE_COMPILATIONS_SURFACE,
	Performance.PIPELINE_COMPILATIONS_DRAW,
	Performance.PIPELINE_COMPILATIONS_SPECIALIZATION,
]

## Disabled in headless runs, where frame times say nothing about the device.
var enabled: bool = DisplayServer.get_name() != "headless"
var controller: TierController
var _was_paused: bool = false
var _compilations: int = 0


func _ready() -> void:
	controller = TierController.new(
		Quality.table.step_down_window_s, Quality.table.step_down_warmup_s, Quality.table.step_down_windows
	)


func _process(delta: float) -> void:
	if not enabled:
		return
	sample(delta * 1000.0, GameClock.is_paused(), pipeline_compilations())


## Shader pipelines compiled for drawing since the game started.
static func pipeline_compilations() -> int:
	var total: int = 0
	for monitor: Performance.Monitor in COMPILATION_MONITORS:
		total += int(Performance.get_monitor(monitor))
	return total


## One frame of `frame_ms`; `compilations` is the running total of `pipeline_compilations()`.
## Public so tests can drive it with synthetic frame times.
func sample(frame_ms: float, paused: bool, compilations: int = 0) -> void:
	if paused:
		_was_paused = true
		return
	if _was_paused:
		# The first frames after the pause menu closes are not representative.
		_was_paused = false
		controller.restart()
	if compilations != _compilations:
		_compilations = compilations
		controller.restart()
		return
	var budget: float = Quality.current_profile().p95_budget_ms
	if controller.feed(frame_ms, budget) and Quality.step_down():
		var p95: float = controller.last_window_p95
		var tier: QualityProfile.Tier = Quality.current_tier()
		EventLog.record(&"quality", {"step_down": QualityProfile.Tier.keys()[tier], "p95_ms": p95})
		stepped_down.emit(tier, p95)
		controller.restart()


func _exit_tree() -> void:
	Quality.reset_runtime()
