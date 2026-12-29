# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Leaves a software Vulkan driver for OpenGL (M8-81, docs/02-tech-stack.md ADR-005).
##
## The engine falls back to OpenGL only when the computer has no Vulkan device at all. Linux distributions install
## Mesa's software driver (lavapipe, a device of type CPU) next to the real ones, so a graphics card without Vulkan
## ends up on it: very slow, and with LLVM 15 (Debian 12) on a CPU without AVX the game crashes while the menu loads.
## The renderer cannot change in a running process, so the boot scene starts the game again with the Compatibility
## renderer and quits. The desktop entry and the Flatpak launcher hide the driver beforehand
## (VK_LOADER_DRIVERS_DISABLE), so this second start is only needed when the binary is run directly.
class_name RendererFallback
extends RefCounted

const RENDERER_ARGS: PackedStringArray = ["--rendering-method", "gl_compatibility"]
## Options with which the player chose a renderer; that choice stays.
const RENDERER_OPTIONS: PackedStringArray = ["--rendering-method", "--rendering-driver"]
## The whole command line; the engine removes the options it understood from OS.get_cmdline_args().
const COMMAND_LINE_FILE: String = "/proc/self/cmdline"
const COMMAND_LINE_LIMIT: int = 65536


## True when this process draws with Vulkan on the CPU and may start again with OpenGL.
static func requested() -> bool:
	if not OS.has_feature("linux") or DisplayServer.get_name() == "headless":
		return false
	# The sandbox of a Flatpak ends with its first process, a second one would be killed.
	if OS.has_environment("FLATPAK_ID"):
		return false
	return needed(
		RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_type(), command_line()
	)


static func needed(method: String, adapter_type: RenderingDevice.DeviceType, args: PackedStringArray) -> bool:
	if method == QualityDetector.COMPATIBILITY_METHOD or adapter_type != RenderingDevice.DEVICE_TYPE_CPU:
		return false
	for option: String in RENDERER_OPTIONS:
		if option in args:
			return false
	return true


## Arguments of this process without the program name.
static func command_line() -> PackedStringArray:
	var file: FileAccess = FileAccess.open(COMMAND_LINE_FILE, FileAccess.READ)
	if file == null:
		return OS.get_cmdline_args()
	return parse_command_line(file.get_buffer(COMMAND_LINE_LIMIT))


## Splits the NUL-terminated arguments of /proc/<pid>/cmdline and drops the program name.
static func parse_command_line(raw: PackedByteArray) -> PackedStringArray:
	var args: PackedStringArray = []
	var start: int = 0
	while start < raw.size():
		var end: int = raw.find(0, start)
		if end < 0:
			end = raw.size()
		args.append(raw.slice(start, end).get_string_from_utf8())
		start = end + 1
	return args.slice(1)


## Starts the game again with OpenGL and the same arguments. The new process does not depend on how this one ends.
static func restart() -> Error:
	var adapter: String = RenderingServer.get_video_adapter_name()
	if OS.create_instance(RENDERER_ARGS + command_line()) < 0:
		return ERR_CANT_FORK
	print("RendererFallback: '%s' is a software Vulkan driver, starting again with OpenGL" % adapter)
	return OK
