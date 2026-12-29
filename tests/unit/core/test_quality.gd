# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M6-03: quality tiers, first-run detection rules and how the active profile is applied.
extends GdUnitTestSuite

const TABLE_PATH: String = "res://content/platform/quality_tiers.tres"
const QualityScript := preload("res://src/core/quality.gd")
const LOW: QualityProfile.Tier = QualityProfile.Tier.LOW
const MEDIUM: QualityProfile.Tier = QualityProfile.Tier.MEDIUM
const HIGH: QualityProfile.Tier = QualityProfile.Tier.HIGH
const VULKAN: String = "mobile"
const COMPAT: String = "gl_compatibility"

var _table: QualityTable


func before_test() -> void:
	_table = load(TABLE_PATH) as QualityTable


func _device(method: String, adapter: String, memory_mb: int, bench_ms: float) -> QualityDetector.DeviceInfo:
	return QualityDetector.DeviceInfo.new(method, adapter, memory_mb, bench_ms)


func test_table_is_valid_and_matches_the_budget_document() -> void:
	assert_array(Array(_table.validate())).is_empty()
	var low: QualityProfile = _table.profile(LOW)
	var medium: QualityProfile = _table.profile(MEDIUM)
	var high: QualityProfile = _table.profile(HIGH)
	# docs/07-performance-budgets.md §6.
	assert_float(low.render_scale).is_equal_approx(0.7, 0.001)
	assert_float(medium.render_scale).is_equal_approx(0.85, 0.001)
	assert_float(high.render_scale).is_equal_approx(1.0, 0.001)
	assert_int(low.msaa).is_equal(QualityProfile.Msaa.OFF)
	assert_int(medium.msaa).is_equal(QualityProfile.Msaa.X2)
	assert_int(high.msaa).is_equal(QualityProfile.Msaa.X4)
	assert_bool(low.shadows).is_false()
	assert_int(medium.shadow_cascades).is_equal(1)
	assert_int(medium.shadow_atlas_size).is_equal(1024)
	assert_int(high.shadow_cascades).is_equal(2)
	assert_int(high.shadow_atlas_size).is_equal(2048)
	assert_int(low.max_fps).is_equal(30)
	assert_int(medium.max_fps).is_equal(60)
	assert_int(high.max_fps).is_equal(120)


func test_validate_reports_broken_tables() -> void:
	var broken: QualityTable = _table.duplicate(true) as QualityTable
	broken.profiles.remove_at(2)
	broken.bench_high_ms = 50.0
	broken.low_gpu_patterns.append("Mali-T")
	var errors: String = "\n".join(broken.validate())
	assert_str(errors).contains("missing profile for tier HIGH")
	assert_str(errors).contains("bench_high_ms")
	assert_str(errors).contains("lower case")


func test_classify_flagship_phone_is_high() -> void:
	var info: QualityDetector.DeviceInfo = _device(VULKAN, "Adreno (TM) 750", 12000, 8.0)
	assert_int(QualityDetector.classify(info, _table)).is_equal(HIGH)


func test_classify_mid_range_phone_is_medium() -> void:
	var info: QualityDetector.DeviceInfo = _device(VULKAN, "Adreno (TM) 642L", 8000, 20.0)
	assert_int(QualityDetector.classify(info, _table)).is_equal(MEDIUM)


func test_classify_low_gpu_patterns_memory_and_benchmark_mean_low() -> void:
	assert_int(QualityDetector.classify(_device(VULKAN, "Mali-G52 MC2", 8000, 10.0), _table)).is_equal(LOW)
	assert_int(QualityDetector.classify(_device(VULKAN, "Adreno (TM) 642L", 2048, 10.0), _table)).is_equal(LOW)
	assert_int(QualityDetector.classify(_device(VULKAN, "Adreno (TM) 750", 12000, 55.0), _table)).is_equal(LOW)
	(
		assert_int(QualityDetector.classify(_device(COMPAT, "llvmpipe (LLVM 19.1.7, 256 bits)", 16000, 9.0), _table))
		. is_equal(LOW)
	)


func test_geforce_cards_without_vulkan_are_low() -> void:
	for adapter: String in ["NVA8", "NV92", "GeForce G210M/PCIe/SSE2", "GeForce 9600 GT/PCIe/SSE2", "GeForce GT 220"]:
		var old: QualityDetector.DeviceInfo = _device(COMPAT, adapter, 8000, 20.0)
		assert_int(QualityDetector.classify(old, _table)).override_failure_message(adapter).is_equal(LOW)
	for adapter: String in ["NVIDIA GeForce GT 1030/PCIe/SSE2", "NVIDIA GeForce GTX 1060", "NV136"]:
		var newer: QualityDetector.DeviceInfo = _device(COMPAT, adapter, 8000, 20.0)
		assert_int(QualityDetector.classify(newer, _table)).override_failure_message(adapter).is_equal(MEDIUM)


func test_high_needs_fast_benchmark_and_memory() -> void:
	assert_int(QualityDetector.classify(_device(VULKAN, "Adreno (TM) 750", 4096, 8.0), _table)).is_equal(MEDIUM)
	assert_int(QualityDetector.classify(_device(VULKAN, "Adreno (TM) 750", 12000, 25.0), _table)).is_equal(MEDIUM)
	assert_int(QualityDetector.classify(_device(VULKAN, "Adreno (TM) 750", 0, 8.0), _table)).is_equal(MEDIUM)


func test_compatibility_renderer_never_detects_above_medium() -> void:
	var desktop: QualityDetector.DeviceInfo = _device(COMPAT, "NVIDIA GeForce RTX 4070", 32000, 4.0)
	assert_int(QualityDetector.classify(desktop, _table)).is_equal(MEDIUM)
	desktop.rendering_method = "forward_plus"
	assert_int(QualityDetector.classify(desktop, _table)).is_equal(HIGH)


func test_resolve_tier_explicit_setting_wins_over_detection() -> void:
	assert_int(QualityScript.resolve_tier(&"low", &"high", VULKAN)).is_equal(LOW)
	assert_int(QualityScript.resolve_tier(&"high", &"low", VULKAN)).is_equal(HIGH)
	assert_int(QualityScript.resolve_tier(&"auto", &"high", VULKAN)).is_equal(HIGH)
	assert_int(QualityScript.resolve_tier(&"auto", &"low", VULKAN)).is_equal(LOW)


func test_resolve_tier_auto_without_detection_is_medium() -> void:
	assert_int(QualityScript.resolve_tier(&"auto", &"", VULKAN)).is_equal(MEDIUM)
	assert_int(QualityScript.resolve_tier(&"bogus", &"bogus", VULKAN)).is_equal(MEDIUM)


func test_compatibility_renderer_always_starts_at_most_medium() -> void:
	assert_int(QualityScript.resolve_tier(&"high", &"high", COMPAT)).is_equal(MEDIUM)
	assert_int(QualityScript.resolve_tier(&"auto", &"high", COMPAT)).is_equal(MEDIUM)
	assert_int(QualityScript.resolve_tier(&"low", &"high", COMPAT)).is_equal(LOW)


func test_effective_frame_cap_is_bounded_by_the_profile() -> void:
	assert_int(QualityScript.effective_frame_cap(60, 30)).is_equal(30)
	assert_int(QualityScript.effective_frame_cap(30, 60)).is_equal(30)
	assert_int(QualityScript.effective_frame_cap(120, 120)).is_equal(120)
	assert_int(QualityScript.effective_frame_cap(0, 60)).is_equal(60)


func test_profiles_apply_to_viewport_and_light() -> void:
	var viewport: SubViewport = auto_free(SubViewport.new())
	var light: DirectionalLight3D = auto_free(DirectionalLight3D.new())
	QualityScript.apply_to_viewport(viewport, _table.profile(LOW))
	QualityScript.apply_to_light(light, _table.profile(LOW))
	assert_float(viewport.scaling_3d_scale).is_equal_approx(0.7, 0.001)
	assert_int(viewport.msaa_3d).is_equal(Viewport.MSAA_DISABLED)
	assert_int(viewport.anisotropic_filtering_level).is_equal(Viewport.ANISOTROPY_DISABLED)
	assert_bool(light.shadow_enabled).is_false()
	QualityScript.apply_to_viewport(viewport, _table.profile(HIGH))
	QualityScript.apply_to_light(light, _table.profile(HIGH))
	assert_int(viewport.msaa_3d).is_equal(Viewport.MSAA_4X)
	assert_int(viewport.anisotropic_filtering_level).is_equal(Viewport.ANISOTROPY_8X)
	assert_bool(light.shadow_enabled).is_true()
	assert_int(light.directional_shadow_mode).is_equal(DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	QualityScript.apply_to_light(light, _table.profile(MEDIUM))
	assert_int(light.directional_shadow_mode).is_equal(DirectionalLight3D.SHADOW_ORTHOGONAL)


func test_benchmark_returns_a_positive_time() -> void:
	assert_float(QualityDetector.run_benchmark(2000)).is_greater(0.0)


func test_autoload_steps_down_for_the_mission_only() -> void:
	# The running autoload: headless, so detection is skipped and the session starts from settings.
	Quality.set_session_tier(HIGH)
	assert_int(Quality.current_tier()).is_equal(HIGH)
	assert_bool(Quality.step_down()).is_true()
	assert_int(Quality.current_tier()).is_equal(MEDIUM)
	assert_bool(Quality.step_down()).is_true()
	assert_bool(Quality.step_down()).is_false()
	assert_int(Quality.current_tier()).is_equal(LOW)
	Quality.reset_runtime()
	assert_int(Quality.current_tier()).is_equal(HIGH)
	Quality.set_session_tier(-1)


func test_new_directional_lights_follow_the_active_tier() -> void:
	Quality.set_session_tier(LOW)
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.shadow_enabled = true
	add_child(light)
	assert_bool(light.shadow_enabled).is_false()
	light.free()
	Quality.set_session_tier(-1)
