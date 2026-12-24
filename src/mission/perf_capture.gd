# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## In-game performance recorder (M6-05, docs/07-performance-budgets.md §7). Child of
## MissionController when recording is requested (`mode_for`):
##   * user argument `--perf-record` (after `--` on desktop): every mission records;
##   * the file `user://perf/record.flag` (Android/iOS, where starting with arguments is awkward:
##     `adb shell run-as <package> touch files/perf/record.flag`): every mission records;
##   * the benchmark scene parameter (BenchmarkLauncher): record, then quit the app.
## Samples every rendered frame in `_process` (presentation only) and writes one CSV row to
## `user://perf/<mission>_<yyyymmdd-hhmmss>.csv` when `seconds` of unpaused play have been
## recorded, the mission ends or the scene exits. `--perf-seconds=N` changes the length (default
## 120 s).
class_name PerfCapture
extends Node

signal written(path: String)

enum Mode { OFF = 0, RECORD = 1, BENCHMARK = 2 }

const DIR: String = "user://perf"
const FLAG_FILE: String = "user://perf/record.flag"
const DEFAULT_SECONDS: float = 120.0

var label: String = "mission"
var seconds: float = DEFAULT_SECONDS
var quit_when_done: bool = false
var recorder: PerfRecorder = PerfRecorder.new()
## Counter sources; null ones are skipped.
var spawner: Spawner
var wingmen: WingmanSquad
var ground_battle: GroundBattle
var projectile_pool: ProjectilePool
var player: Aircraft
var _done: bool = false
var _warmup_frames: int = 30


## Recording mode for a mission: the scene parameter (benchmark) wins, then the user argument or
## the flag file.
static func mode_for(
	param: Variant, args: PackedStringArray = OS.get_cmdline_user_args(), flag_file: String = FLAG_FILE
) -> Mode:
	if param is int and param == Mode.BENCHMARK:
		return Mode.BENCHMARK
	if "--perf-record" in args or FileAccess.file_exists(flag_file):
		return Mode.RECORD
	return Mode.OFF


static func seconds_from(args: PackedStringArray, fallback: float = DEFAULT_SECONDS) -> float:
	for arg: String in args:
		if arg.begins_with("--perf-seconds="):
			var value: float = arg.trim_prefix("--perf-seconds=").to_float()
			if value > 0.0:
				return value
	return fallback


func _ready() -> void:
	seconds = seconds_from(OS.get_cmdline_user_args(), seconds)


func _process(delta: float) -> void:
	if _done or GameClock.is_paused():
		return
	# Skip the first frames: scene instancing and shader compilation are not steady state.
	if _warmup_frames > 0:
		_warmup_frames -= 1
		return
	recorder.add_frame(
		delta * 1000.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	)
	_note_counters()
	if recorder.duration_s() >= seconds:
		finish()


## Writes the CSV once. Returns its path ("" when nothing was recorded or writing failed).
func finish() -> String:
	if _done:
		return ""
	_done = true
	var path: String = ""
	if recorder.frame_count() > 0:
		path = write_csv()
	if quit_when_done:
		get_tree().quit(0 if path != "" else 1)
	return path


func write_csv() -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	var stamp: String = Time.get_datetime_string_from_system(false, false).replace("-", "").replace(":", "")
	var path: String = "%s/%s_%s.csv" % [DIR, label, stamp.replace("T", "-")]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("PerfCapture: cannot write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return ""
	file.store_string(recorder.to_csv(metadata(get_viewport())))
	file.close()
	print("PerfCapture: wrote %s %s" % [ProjectSettings.globalize_path(path), JSON.stringify(recorder.summary())])
	written.emit(path)
	return path


func metadata(viewport: Viewport) -> Dictionary:
	return {
		"label": label,
		"device": OS.get_model_name(),
		"os": "%s %s" % [OS.get_name(), OS.get_version()],
		"adapter": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"tier": QualityProfile.Tier.keys()[Quality.current_tier()],
		"viewport": "%dx%d" % [viewport.get_visible_rect().size.x, viewport.get_visible_rect().size.y],
		"engine": Engine.get_version_info().string,
	}


func _note_counters() -> void:
	var aircraft: int = 1 if is_instance_valid(player) and player.is_inside_tree() else 0
	if wingmen != null:
		aircraft += wingmen.alive_count()
	if spawner != null:
		for unit: Node3D in spawner.active_units():
			if unit is Aircraft:
				aircraft += 1
	recorder.note_peak("aircraft", aircraft)
	if ground_battle != null:
		recorder.note_peak(
			"ground_units", ground_battle.unit_count(Team.Faction.BLUE) + ground_battle.unit_count(Team.Faction.RED)
		)
	if projectile_pool != null:
		recorder.note_peak("projectiles", projectile_pool.active_count())


func _exit_tree() -> void:
	if not _done and recorder.frame_count() > 0:
		_done = true
		write_csv()
