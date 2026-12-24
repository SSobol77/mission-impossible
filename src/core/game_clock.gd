# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission time, pause and time scale (autoload `GameClock`).
##
## Mission time advances only in `_physics_process` (fixed 60 Hz tick) and only while not paused.
## Time scale is applied through Engine.time_scale so physics, timers and animation stay in sync.
extends Node

signal paused_changed(is_paused: bool)
signal time_scale_changed(scale: float)

const MIN_TIME_SCALE: float = 0.05
const MAX_TIME_SCALE: float = 8.0

## Seconds of simulated mission time since `start_mission()`.
var mission_time_s: float = 0.0
## Fixed physics ticks since `start_mission()`.
var mission_tick: int = 0

var _paused: bool = false
var _time_scale: float = 1.0


func _ready() -> void:
	# The clock itself must keep running while the tree is paused (to report state),
	# but it does not advance mission time then.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _physics_process(delta: float) -> void:
	advance(delta)


## Resets mission time; call when a mission starts.
func start_mission() -> void:
	mission_time_s = 0.0
	mission_tick = 0
	set_paused(false)


## Advances mission time by one physics step unless paused. Called by `_physics_process`;
## public so tests can drive the clock without running the engine loop.
func advance(delta: float) -> void:
	if _paused:
		return
	mission_time_s += delta
	mission_tick += 1


func is_paused() -> bool:
	return _paused


func set_paused(value: bool) -> void:
	if value == _paused:
		return
	_paused = value
	if is_inside_tree():
		get_tree().paused = value
	paused_changed.emit(value)


func get_time_scale() -> float:
	return _time_scale


## Sets the global time scale, clamped to [MIN_TIME_SCALE, MAX_TIME_SCALE].
func set_time_scale(value: float) -> void:
	var clamped: float = clampf(value, MIN_TIME_SCALE, MAX_TIME_SCALE)
	if is_equal_approx(clamped, _time_scale):
		return
	_time_scale = clamped
	Engine.time_scale = clamped
	time_scale_changed.emit(clamped)
