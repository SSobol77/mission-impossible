# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Starts the performance benchmark (M6-05) instead of the main menu when the user argument
## `--benchmark` is given (desktop: `godot --path . -- --benchmark`; exported build:
## `SkyClans.x86_64 -- --benchmark`), or when `user://perf/benchmark.flag` exists (Android:
## `adb shell run-as <package> touch files/perf/benchmark.flag`, then start the app; the flag is
## removed so the next start is normal). The worst-case mission runs on autopilot, PerfCapture
## writes the CSV after 120 s and the app quits.
class_name BenchmarkLauncher
extends RefCounted

const MISSION: String = "res://content/missions/benchmark/mission.tres"
const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const FLAG_FILE: String = "user://perf/benchmark.flag"


static func requested(args: PackedStringArray = OS.get_cmdline_user_args()) -> bool:
	return "--benchmark" in args or FileAccess.file_exists(FLAG_FILE)


## Scene parameters for the benchmark run.
static func params() -> Dictionary:
	return {
		MissionController.PARAMS_KEY: MISSION,
		MissionController.AUTOPILOT_KEY: true,
		MissionController.PERF_KEY: PerfCapture.Mode.BENCHMARK,
	}


static func launch() -> Error:
	if FileAccess.file_exists(FLAG_FILE):
		# One-shot on mobile: the next start is a normal one.
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FLAG_FILE))
	return SceneRouter.goto(SCENE, params())
