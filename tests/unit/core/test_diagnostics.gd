# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Local diagnostic report (M8-06, ADR-011): facts in order, bounded log tail, no user paths, and
## file logging switched on for every platform in project.godot.
extends GdUnitTestSuite


func test_report_lists_facts_then_the_log_tail() -> void:
	var info: Dictionary[String, String] = {"version": "1.2.3", "os": "Linux 6.1"}
	var text: String = Diagnostics.report(info, "first\nsecond\n")
	var lines: PackedStringArray = text.split("\n")
	assert_str(lines[0]).is_equal(Diagnostics.HEADER)
	assert_str(lines[1]).is_equal("version: 1.2.3")
	assert_str(lines[2]).is_equal("os: Linux 6.1")
	assert_str(lines[lines.size() - 2]).is_equal("first")
	assert_str(lines[lines.size() - 1]).is_equal("second")


func test_tail_keeps_the_last_lines_cut_to_length() -> void:
	var source: PackedStringArray = []
	for i: int in 100:
		source.append("line %d" % i)
	source.append("")
	source.append("x".repeat(Diagnostics.MAX_LINE_CHARS + 50))
	var kept: PackedStringArray = Diagnostics.tail("\n".join(source), 3)
	assert_int(kept.size()).is_equal(3)
	assert_str(kept[0]).is_equal("line 98")
	assert_str(kept[1]).is_equal("line 99")
	assert_int(kept[2].length()).is_equal(Diagnostics.MAX_LINE_CHARS)


func test_scrub_hides_the_user_folder_and_home() -> void:
	var text: String = "ERROR at /home/alice/.local/share/godot/app_userdata/Sky Clans/save/slot_1.json\n/home/alice/x"
	var out: String = Diagnostics.scrub(text, "/home/alice/.local/share/godot/app_userdata/Sky Clans", "/home/alice")
	assert_str(out).is_equal("ERROR at user://save/slot_1.json\n~/x")
	assert_str(out).not_contains("alice")


func test_scrub_hides_ip_addresses_but_no_versions_or_times() -> void:
	var text: String = "sent to 203.0.113.7:3478, 2001:db8::8a2e:370:7334, fe80::1 and ::1"
	assert_str(Diagnostics.scrub(text)).is_equal("sent to <address>:3478, <address>, <address> and <address>")
	for harmless: String in ["Mesa 24.2.8", "engine 4.8.stable", "12:34:56", "Foo::bar", "res://a/b.gd:12"]:
		assert_str(Diagnostics.scrub(harmless)).is_equal(harmless)


func test_collect_names_build_and_tier_and_report_has_no_home_path() -> void:
	var info: Dictionary[String, String] = Diagnostics.collect("medium")
	assert_str(info["version"]).is_equal(str(ProjectSettings.get_setting("application/config/version")))
	assert_str(info["quality_tier"]).is_equal("medium")
	assert_bool(info.has("os")).is_true()
	var home: String = OS.get_environment("HOME")
	var text: String = Diagnostics.report(info, Diagnostics.read_log())
	if home.length() > 1:
		assert_str(text).not_contains(home + "/")


func test_file_logging_is_on_for_every_platform() -> void:
	assert_bool(ProjectSettings.get_setting("debug/file_logging/enable_file_logging")).is_true()
	assert_str(str(ProjectSettings.get_setting("debug/file_logging/log_path"))).is_equal(Diagnostics.LOG_PATH)
	var max_files: int = ProjectSettings.get_setting("debug/file_logging/max_log_files")
	assert_int(max_files).is_equal(5)
