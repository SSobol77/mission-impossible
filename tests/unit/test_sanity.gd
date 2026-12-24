# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Smoke test that the test runner itself works and project settings match docs/02.
extends GdUnitTestSuite


func test_physics_tick_is_60_hz() -> void:
	var ticks: int = ProjectSettings.get_setting("physics/common/physics_ticks_per_second")
	assert_int(ticks).is_equal(60)


func test_renderer_is_mobile_with_fallback() -> void:
	var method: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method"))
	var fallback: bool = ProjectSettings.get_setting("rendering/rendering_device/fallback_to_opengl3")
	assert_str(method).is_equal("mobile")
	assert_bool(fallback).is_true()
