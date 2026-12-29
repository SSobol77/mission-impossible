# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Choice between software Vulkan and OpenGL at the start (M8-81).
extends GdUnitTestSuite

const CPU: RenderingDevice.DeviceType = RenderingDevice.DEVICE_TYPE_CPU
const NO_ARGS: PackedStringArray = []


func test_software_vulkan_is_left() -> void:
	assert_bool(RendererFallback.needed("mobile", CPU, NO_ARGS)).is_true()
	assert_bool(RendererFallback.needed("mobile", CPU, ["--verbose", "--", "--benchmark"])).is_true()


func test_real_devices_keep_vulkan() -> void:
	for type: RenderingDevice.DeviceType in [
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU,
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU,
		RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU,
		RenderingDevice.DEVICE_TYPE_OTHER,
	]:
		assert_bool(RendererFallback.needed("mobile", type, NO_ARGS)).is_false()


func test_opengl_never_starts_again() -> void:
	assert_bool(RendererFallback.needed("gl_compatibility", CPU, NO_ARGS)).is_false()


func test_renderer_of_the_command_line_is_kept() -> void:
	assert_bool(RendererFallback.needed("mobile", CPU, ["--rendering-method", "mobile"])).is_false()
	assert_bool(RendererFallback.needed("mobile", CPU, ["--rendering-driver", "vulkan"])).is_false()


func test_headless_runs_stay() -> void:
	assert_bool(RendererFallback.requested()).is_false()


func test_command_line_is_split_without_the_program() -> void:
	var raw: PackedByteArray = "/opt/sky clans/game".to_utf8_buffer()
	raw.append(0)
	raw.append_array("--path".to_utf8_buffer())
	raw.append(0)
	raw.append(0)
	raw.append_array("zażółć gęślą".to_utf8_buffer())
	raw.append(0)
	assert_array(RendererFallback.parse_command_line(raw)).is_equal(["--path", "", "zażółć gęślą"])
	assert_array(RendererFallback.parse_command_line(PackedByteArray())).is_empty()
