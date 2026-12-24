# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name Diagnostics
extends RefCounted
## Local-only error reporting (M8-06, ADR-011 in docs/02-tech-stack.md). The game sends nothing over the
## network: Godot writes its log (errors, warnings and the crash backtrace) to `LOG_PATH` on every
## platform, and the player can copy a diagnostic report from Settings to paste into a bug report.
##
## The report holds the build, the device and renderer, the quality tier, the language and the last
## `TAIL_LINES` lines of the current log. Paths are made relative to the user data folder and the home
## folder, so the report carries no user name, and IP addresses are blanked.

const LOG_PATH: String = "user://logs/godot.log"
const TAIL_LINES: int = 40
## A log line longer than this is cut, so one runaway message cannot fill the clipboard.
const MAX_LINE_CHARS: int = 300
## IPv4, then IPv6 addresses.
const IP_PATTERN: String = (
	"\\b\\d{1,3}(\\.\\d{1,3}){3}\\b"
	+ "|(?<![\\w:])(?=[0-9a-fA-F:]*::|([0-9a-fA-F]+:){7})[0-9a-fA-F:]*[0-9a-fA-F](?![\\w:])"
)
const HEADER: String = "Skies of Clans diagnostic report"


## Engine and device facts as "key" -> text, in report order. `tier` is the effective quality tier
## name (the Quality autoload knows it; callers pass it so this class stays free of autoloads).
static func collect(tier: String) -> Dictionary[String, String]:
	var info: Dictionary[String, String] = {}
	info["version"] = str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	info["engine"] = str(Engine.get_version_info().get("string", ""))
	info["build"] = "debug" if OS.is_debug_build() else "release"
	info["os"] = "%s %s" % [OS.get_name(), OS.get_version()]
	info["device"] = OS.get_model_name()
	info["cpu"] = "%s (%d threads)" % [OS.get_processor_name(), OS.get_processor_count()]
	info["renderer"] = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", ""))
	if DisplayServer.get_name() != "headless":
		info["gpu"] = "%s / %s" % [RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name()]
		info["graphics_api"] = RenderingServer.get_video_adapter_api_version()
		info["screen"] = str(DisplayServer.screen_get_size())
	info["display"] = DisplayServer.get_name()
	info["quality_tier"] = tier
	info["locale"] = TranslationServer.get_locale()
	return info


## The report text: header, one "key: value" line per fact, then the log tail.
static func report(info: Dictionary[String, String], log_text: String) -> String:
	var lines: PackedStringArray = [HEADER]
	for key: String in info:
		lines.append("%s: %s" % [key, info[key]])
	lines.append("")
	lines.append("--- last %d log lines ---" % TAIL_LINES)
	lines.append_array(tail(log_text, TAIL_LINES))
	return scrub("\n".join(lines))


## The last `count` non-empty lines of `text`, each cut to `MAX_LINE_CHARS`.
static func tail(text: String, count: int) -> PackedStringArray:
	var kept: PackedStringArray = []
	for line: String in text.split("\n", false):
		var trimmed: String = line.strip_edges(false, true)
		if trimmed.is_empty():
			continue
		kept.append(trimmed.left(MAX_LINE_CHARS))
	if kept.size() > count:
		kept = kept.slice(kept.size() - count)
	return kept


## Replaces the absolute user data folder by "user://" and the home folder by "~".
static func scrub(text: String, user_dir: String = OS.get_user_data_dir(), home: String = _home()) -> String:
	var out: String = text
	if not user_dir.is_empty():
		out = out.replace(user_dir + "/", "user://").replace(user_dir, "user://")
	if home.length() > 1:
		out = out.replace(home, "~")
	# The network library names addresses in its warnings, also those of the other player (M9-09).
	return RegEx.create_from_string(IP_PATTERN).sub(out, "<address>", true)


## The current log file's text ("" when file logging is off or the file is missing).
static func read_log(path: String = LOG_PATH) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)


## Builds the report for this device and puts it on the clipboard. Returns the report.
static func copy_report(tier: String) -> String:
	var text: String = report(collect(tier), read_log())
	DisplayServer.clipboard_set(text)
	return text


static func _home() -> String:
	var home: String = OS.get_environment("HOME")
	if home.is_empty():
		home = OS.get_environment("USERPROFILE")
	return home
