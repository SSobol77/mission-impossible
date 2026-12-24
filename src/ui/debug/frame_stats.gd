# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Rolling window of frame times with percentile queries (debug overlay, perf probes).
class_name FrameStats
extends RefCounted

var capacity: int
var _samples: PackedFloat32Array = PackedFloat32Array()
var _next: int = 0
var _count: int = 0


func _init(window: int = 300) -> void:
	capacity = maxi(window, 1)
	_samples.resize(capacity)


func push(frame_ms: float) -> void:
	_samples[_next] = frame_ms
	_next = (_next + 1) % capacity
	_count = mini(_count + 1, capacity)


func count() -> int:
	return _count


## Nearest-rank percentile (p in 0..100) of the samples in the window; 0 when empty.
func percentile(p: float) -> float:
	if _count == 0:
		return 0.0
	var window: PackedFloat32Array = _samples.slice(0, _count)
	window.sort()
	var rank: int = clampi(ceili(clampf(p, 0.0, 100.0) / 100.0 * _count), 1, _count)
	return window[rank - 1]


func clear() -> void:
	_next = 0
	_count = 0
