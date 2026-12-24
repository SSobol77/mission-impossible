# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Frame statistics for the performance benchmark (M6-05, docs/07-performance-budgets.md §7).
##
## Collects one sample per rendered frame (frame time, draw calls, primitives, memory) plus peak
## gameplay counters, and turns them into one CSV row: p50/p95/p99/max frame time, peak memory and
## draw calls. Pure data, no scene access, so the statistics are unit-tested with synthetic frames.
class_name PerfRecorder
extends RefCounted

## Columns of the CSV, in order. Metadata first (who/what was measured), then the statistics.
const COLUMNS: PackedStringArray = [
	"label",
	"device",
	"os",
	"adapter",
	"renderer",
	"tier",
	"viewport",
	"engine",
	"frames",
	"duration_s",
	"p50_ms",
	"p95_ms",
	"p99_ms",
	"max_ms",
	"mean_fps",
	"peak_static_mb",
	"peak_video_mb",
	"max_draw_calls",
	"mean_draw_calls",
	"max_primitives",
	"peak_aircraft",
	"peak_ground_units",
	"peak_projectiles",
]

var _frame_ms: PackedFloat32Array = PackedFloat32Array()
var _draw_calls: PackedInt32Array = PackedInt32Array()
var _max_primitives: int = 0
var _peak_static: int = 0
var _peak_video: int = 0
var _duration_s: float = 0.0
## Counter name -> peak value (aircraft, ground units, projectiles).
var _peaks: Dictionary[String, int] = {}


func add_frame(frame_ms: float, draw_calls: int, primitives: int, static_bytes: int, video_bytes: int) -> void:
	_frame_ms.append(frame_ms)
	_draw_calls.append(draw_calls)
	_max_primitives = maxi(_max_primitives, primitives)
	_peak_static = maxi(_peak_static, static_bytes)
	_peak_video = maxi(_peak_video, video_bytes)
	_duration_s += frame_ms / 1000.0


func note_peak(counter: String, value: int) -> void:
	var previous: int = _peaks.get(counter, 0)
	_peaks[counter] = maxi(previous, value)


func frame_count() -> int:
	return _frame_ms.size()


func duration_s() -> float:
	return _duration_s


## Nearest-rank percentile of the frame times (0 when empty).
func percentile(fraction: float) -> float:
	var count: int = _frame_ms.size()
	if count == 0:
		return 0.0
	var sorted: PackedFloat32Array = _frame_ms.duplicate()
	sorted.sort()
	var rank: int = clampi(ceili(fraction * count) - 1, 0, count - 1)
	return sorted[rank]


## Statistics by column name (metadata columns excluded).
func summary() -> Dictionary[String, Variant]:
	var count: int = _frame_ms.size()
	var max_ms: float = 0.0
	for value: float in _frame_ms:
		max_ms = maxf(max_ms, value)
	var draw_total: int = 0
	var draw_max: int = 0
	for value: int in _draw_calls:
		draw_total += value
		draw_max = maxi(draw_max, value)
	return {
		"frames": count,
		"duration_s": snappedf(_duration_s, 0.01),
		"p50_ms": snappedf(percentile(0.50), 0.01),
		"p95_ms": snappedf(percentile(0.95), 0.01),
		"p99_ms": snappedf(percentile(0.99), 0.01),
		"max_ms": snappedf(max_ms, 0.01),
		"mean_fps": snappedf(count / _duration_s, 0.1) if _duration_s > 0.0 else 0.0,
		"peak_static_mb": snappedf(_peak_static / 1048576.0, 0.1),
		"peak_video_mb": snappedf(_peak_video / 1048576.0, 0.1),
		"max_draw_calls": draw_max,
		"mean_draw_calls": snappedf(float(draw_total) / count, 0.1) if count > 0 else 0.0,
		"max_primitives": _max_primitives,
		"peak_aircraft": _peaks.get("aircraft", 0),
		"peak_ground_units": _peaks.get("ground_units", 0),
		"peak_projectiles": _peaks.get("projectiles", 0),
	}


## Header plus one data row; `meta` fills the metadata columns (missing ones stay empty).
func to_csv(meta: Dictionary) -> String:
	var values: Dictionary = summary()
	values.merge(meta, true)
	var cells: PackedStringArray = []
	for column: String in COLUMNS:
		cells.append(_cell(str(values.get(column, ""))))
	return ",".join(COLUMNS) + "\n" + ",".join(cells) + "\n"


static func _cell(text: String) -> String:
	if text.contains(",") or text.contains('"') or text.contains("\n"):
		return '"' + text.replace('"', '""') + '"'
	return text
