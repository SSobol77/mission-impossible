# SPDX-License-Identifier: GPL-2.0-only
## Runs the runtime tier controller during a mission (M6-04). Child of MissionController: measures
## real frame times in `_process` (presentation only, no gameplay state), skips paused frames and
## asks `Quality` to step down when a TierController window says so. Leaving the mission scene
## clears the step-down, so the next mission starts at the user's tier again.
class_name QualityGovernor
extends Node

signal stepped_down(tier: QualityProfile.Tier, p95_ms: float)

## Disabled in headless runs, where frame times say nothing about the device.
var enabled: bool = DisplayServer.get_name() != "headless"
var controller: TierController
var _was_paused: bool = false


func _ready() -> void:
	controller = TierController.new(Quality.table.step_down_window_s, Quality.table.step_down_warmup_s)


func _process(delta: float) -> void:
	if not enabled:
		return
	sample(delta * 1000.0, GameClock.is_paused())


## One frame of `frame_ms`. Public so tests can drive it with synthetic frame times.
func sample(frame_ms: float, paused: bool) -> void:
	if paused:
		_was_paused = true
		return
	if _was_paused:
		# The first frames after the pause menu closes are not representative.
		_was_paused = false
		controller.restart()
	var budget: float = Quality.current_profile().p95_budget_ms
	if controller.feed(frame_ms, budget) and Quality.step_down():
		var p95: float = controller.last_window_p95
		var tier: QualityProfile.Tier = Quality.current_tier()
		EventLog.record(&"quality", {"step_down": QualityProfile.Tier.keys()[tier], "p95_ms": p95})
		stepped_down.emit(tier, p95)
		controller.restart()


func _exit_tree() -> void:
	Quality.reset_runtime()
