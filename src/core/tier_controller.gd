# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Runtime quality step-down decision (M6-04, docs/07-performance-budgets.md §6).
##
## Frame times are collected in consecutive windows of `window_s` seconds. When a full window's
## p95 frame time exceeds the active tier's budget it counts as over; `windows` such windows in a
## row make `feed()` return true once, and every further step needs as many again. A single burst of
## slow frames (first use of an effect, loading) therefore changes nothing. The first `warmup_s`
## seconds after `restart()` (mission start, shader compilation) are ignored. The controller has
## no way to step up: a mission only ever gets cheaper, which avoids oscillation.
class_name TierController
extends RefCounted

## Upper bound of stored samples per window (3 s at 240 fps); later samples in the window are
## dropped, which only happens at frame rates far above every budget.
const MAX_SAMPLES: int = 720

var window_s: float
var warmup_s: float
## Consecutive windows over budget needed for one step.
var windows: int
## p95 of the last completed window (ms); 0 before the first one.
var last_window_p95: float = 0.0
var _samples: PackedFloat32Array = PackedFloat32Array()
var _count: int = 0
var _window_elapsed_s: float = 0.0
var _warmup_left_s: float = 0.0
var _windows_over: int = 0


func _init(p_window_s: float = 3.0, p_warmup_s: float = 2.0, p_windows: int = 1) -> void:
	assert(p_window_s > 0.0 and p_warmup_s >= 0.0 and p_windows >= 1)
	windows = p_windows
	window_s = p_window_s
	warmup_s = p_warmup_s
	_samples.resize(MAX_SAMPLES)
	restart()


## Starts over: empty window and a fresh warm-up (mission start, resume from pause).
func restart() -> void:
	_windows_over = 0
	_count = 0
	_window_elapsed_s = 0.0
	_warmup_left_s = warmup_s


## Adds one frame. Returns true when this frame completes the last of `windows` consecutive windows
## with p95 > budget_ms.
func feed(frame_ms: float, budget_ms: float) -> bool:
	var frame_s: float = maxf(frame_ms, 0.0) / 1000.0
	if _warmup_left_s > 0.0:
		_warmup_left_s -= frame_s
		return false
	if _count < MAX_SAMPLES:
		_samples[_count] = frame_ms
		_count += 1
	_window_elapsed_s += frame_s
	if _window_elapsed_s < window_s:
		return false
	last_window_p95 = p95()
	_windows_over = _windows_over + 1 if last_window_p95 > budget_ms else 0
	_count = 0
	_window_elapsed_s = 0.0
	if _windows_over < windows:
		return false
	_windows_over = 0
	return true


## 95th percentile (nearest rank) of the current window; 0 when empty.
func p95() -> float:
	if _count == 0:
		return 0.0
	var window: PackedFloat32Array = _samples.slice(0, _count)
	window.sort()
	var rank: int = ceili(0.95 * _count) - 1
	return window[clampi(rank, 0, _count - 1)]
