# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Renders the flight sandbox and reports draw calls, primitives and frame rate (M1-07 budget:
## draw calls <= 80 on the test map). Needs a real renderer, not --headless, e.g. on CI or a
## server: xvfb-run godot --rendering-driver opengl3 --path . res://tools/probe_render_stats.tscn
## Set PROBE_SCREENSHOT=/path.png to save the last frame. Exit 1 if the draw-call budget is exceeded.
extends Node

const WARMUP_FRAMES: int = 90
const SAMPLE_FRAMES: int = 240
const DRAW_CALL_BUDGET: int = 80

var _frame: int = 0
var _max_draw_calls: int = 0
var _max_primitives: int = 0
var _sum_frame_ms: float = 0.0


func _ready() -> void:
	var sandbox: FlightSandbox = (load("res://src/flight/flight_sandbox.tscn") as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)


func _process(delta: float) -> void:
	_frame += 1
	if _frame <= WARMUP_FRAMES:
		return
	_max_draw_calls = maxi(_max_draw_calls, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	_max_primitives = maxi(_max_primitives, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	_sum_frame_ms += delta * 1000.0
	if _frame < WARMUP_FRAMES + SAMPLE_FRAMES:
		return
	var shot: String = OS.get_environment("PROBE_SCREENSHOT")
	if shot != "":
		get_viewport().get_texture().get_image().save_png(shot)
	print(
		(
			"render stats: renderer %s, max draw calls %d (budget %d), max primitives %d, mean frame %.1f ms"
			% [
				RenderingServer.get_current_rendering_method(),
				_max_draw_calls,
				DRAW_CALL_BUDGET,
				_max_primitives,
				_sum_frame_ms / SAMPLE_FRAMES
			]
		)
	)
	get_tree().quit(0 if _max_draw_calls <= DRAW_CALL_BUDGET else 1)
