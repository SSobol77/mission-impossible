# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Quality tiers plus the first-run detection thresholds (M6-03). Pure data: detection rules are in
## QualityDetector, application in the `Quality` autoload.
class_name QualityTable
extends Resource

## One profile per tier, in Tier order (LOW, MEDIUM, HIGH).
@export var profiles: Array[QualityProfile] = []
## Lower-case substrings of the GPU adapter name that always mean LOW (old or software GPUs).
@export var low_gpu_patterns: PackedStringArray = []
## Lower-case substrings that allow HIGH when the CPU benchmark and memory agree.
@export var high_gpu_patterns: PackedStringArray = []
## CPU benchmark time above which the device is LOW, and at or below which HIGH is allowed.
@export var bench_low_ms: float = 40.0
@export var bench_high_ms: float = 15.0
## Physical memory below which the device is LOW, and from which HIGH is allowed.
@export var low_memory_mb: int = 3072
@export var high_memory_mb: int = 6144
## Runtime tier controller (M6-04): length of one p95 window and the ignored start of a mission.
@export var step_down_window_s: float = 3.0
@export var step_down_warmup_s: float = 2.0
## Consecutive windows over budget before the tier drops.
@export var step_down_windows: int = 2


func profile(tier: QualityProfile.Tier) -> QualityProfile:
	for candidate: QualityProfile in profiles:
		if candidate.tier == tier:
			return candidate
	return null


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	for tier: int in QualityProfile.Tier.values():
		var found: QualityProfile = profile(tier as QualityProfile.Tier)
		if found == null:
			errors.append("missing profile for tier %s" % QualityProfile.Tier.keys()[tier])
			continue
		for error: String in found.validate():
			errors.append("%s: %s" % [QualityProfile.Tier.keys()[tier], error])
	if profiles.size() != QualityProfile.Tier.size():
		errors.append("expected %d profiles, got %d" % [QualityProfile.Tier.size(), profiles.size()])
	if bench_high_ms <= 0.0 or bench_high_ms >= bench_low_ms:
		errors.append("bench_high_ms must be > 0 and < bench_low_ms")
	if low_memory_mb <= 0 or low_memory_mb >= high_memory_mb:
		errors.append("low_memory_mb must be > 0 and < high_memory_mb")
	if step_down_window_s < 1.0 or step_down_warmup_s < 0.0:
		errors.append("step_down_window_s must be >= 1 s and step_down_warmup_s >= 0")
	if step_down_windows < 1:
		errors.append("step_down_windows must be >= 1")
	for pattern: String in low_gpu_patterns + high_gpu_patterns:
		if pattern != pattern.to_lower() or pattern.strip_edges().is_empty():
			errors.append("GPU pattern '%s' must be non-empty lower case" % pattern)
	return errors
