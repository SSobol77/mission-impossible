# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## First-run quality detection (M6-03, docs/07-performance-budgets.md §6).
##
## Inputs are gathered once by `probe()` (renderer in use, GPU adapter name, physical memory and a
## short CPU benchmark) and judged by the pure function `classify()`, so the rules are unit-tested
## with synthetic devices. Rules, in order:
##   1. a GPU name matching `low_gpu_patterns`, memory below `low_memory_mb` or a benchmark slower
##      than `bench_low_ms` -> LOW;
##   2. a GPU name matching `high_gpu_patterns` with enough memory and a fast benchmark -> HIGH;
##   3. otherwise MEDIUM;
##   4. the Compatibility renderer (OpenGL fallback) caps the result at MEDIUM.
class_name QualityDetector
extends RefCounted

const COMPATIBILITY_METHOD: String = "gl_compatibility"
## Benchmark workload size; about 5 ms on a desktop CPU, 15-40 ms on phones.
const BENCH_ITERATIONS: int = 60000


## Facts about the device that the rules look at.
class DeviceInfo:
	extends RefCounted
	var rendering_method: String = ""
	var adapter_name: String = ""
	var memory_mb: int = 0
	var bench_ms: float = 0.0

	func _init(p_method: String = "", p_adapter: String = "", p_memory_mb: int = 0, p_bench_ms: float = 0.0) -> void:
		rendering_method = p_method
		adapter_name = p_adapter
		memory_mb = p_memory_mb
		bench_ms = p_bench_ms

	func describe() -> String:
		return (
			"renderer=%s adapter='%s' memory=%d MB bench=%.1f ms"
			% [rendering_method, adapter_name, memory_mb, bench_ms]
		)


## Gathers the facts about the running device. Takes one benchmark (a few ms to ~40 ms).
static func probe() -> DeviceInfo:
	var memory: Dictionary = OS.get_memory_info()
	var physical: int = memory.get("physical", -1)
	var memory_mb: int = physical / (1024 * 1024) if physical > 0 else 0
	return DeviceInfo.new(
		RenderingServer.get_current_rendering_method(),
		RenderingServer.get_video_adapter_name(),
		memory_mb,
		run_benchmark()
	)


## The tier for a device under the thresholds of `table`.
static func classify(info: DeviceInfo, table: QualityTable) -> QualityProfile.Tier:
	var adapter: String = info.adapter_name.to_lower()
	var tier: QualityProfile.Tier = QualityProfile.Tier.MEDIUM
	var memory_known: bool = info.memory_mb > 0
	if (
		_matches(adapter, table.low_gpu_patterns)
		or (memory_known and info.memory_mb < table.low_memory_mb)
		or info.bench_ms > table.bench_low_ms
	):
		tier = QualityProfile.Tier.LOW
	elif (
		_matches(adapter, table.high_gpu_patterns)
		and memory_known
		and info.memory_mb >= table.high_memory_mb
		and info.bench_ms <= table.bench_high_ms
	):
		tier = QualityProfile.Tier.HIGH
	if info.rendering_method == COMPATIBILITY_METHOD:
		tier = mini(tier, QualityProfile.Tier.MEDIUM) as QualityProfile.Tier
	return tier


## Milliseconds for a fixed float, array and dictionary workload shaped like the game's script hot
## paths (flight integration, pooled lookups). Deterministic input, no allocation in the loop body
## apart from the dictionary keys it reuses.
static func run_benchmark(iterations: int = BENCH_ITERATIONS) -> float:
	var values: PackedFloat32Array = PackedFloat32Array()
	values.resize(256)
	var lookup: Dictionary[int, float] = {}
	for i: int in 64:
		lookup[i] = float(i) * 0.5
	var position: Vector3 = Vector3.ZERO
	var velocity: Vector3 = Vector3(1.0, 0.25, -0.5)
	var start: int = Time.get_ticks_usec()
	for i: int in iterations:
		var slot: int = i & 255
		var t: float = float(i) * 0.001
		velocity = velocity.rotated(Vector3.UP, 0.01) * 0.9999 + Vector3(0.0, sin(t) * 0.01, 0.0)
		position += velocity * 0.016
		values[slot] = values[slot] * 0.5 + position.length() + lookup[i & 63]
	var elapsed_ms: float = float(Time.get_ticks_usec() - start) / 1000.0
	# Keep the result alive so the loop cannot be skipped.
	if values[0] < -1.0e30:
		push_warning("QualityDetector: benchmark overflow")
	return elapsed_ms


static func _matches(adapter: String, patterns: PackedStringArray) -> bool:
	if adapter.is_empty():
		return false
	for pattern: String in patterns:
		if adapter.contains(pattern):
			return true
	return false
