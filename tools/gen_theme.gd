# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Writes the main UI theme (`UiTheme.build()`) to `assets/ui/ui_neu_theme_main.tres` (M3-12).
## Sub-resources carry stable ids; external-resource ids get a random suffix on every save, so files
## are compared with those suffixes removed and an equivalent committed file is left untouched.
## With `-- --check` it only compares (exit 1 when the committed file is stale).
## Run: godot --headless --path . -s tools/gen_theme.gd [-- --check]
extends SceneTree

const TMP: String = "user://ui_theme_check.tres"


func _initialize() -> void:
	var check: bool = OS.get_cmdline_user_args().has("--check")
	var err: Error = ResourceSaver.save(UiTheme.build(), TMP)
	if err != OK:
		printerr("gen_theme: cannot save %s (%s)" % [TMP, error_string(err)])
		quit(2)
		return
	var fresh: String = FileAccess.get_file_as_string(TMP)
	var committed: String = FileAccess.get_file_as_string(UiTheme.PATH)
	if normalized(fresh) == normalized(committed):
		print("gen_theme: %s up to date" % UiTheme.PATH)
		quit(0)
		return
	if check:
		printerr("gen_theme: %s is out of date, run godot --headless --path . -s tools/gen_theme.gd" % UiTheme.PATH)
		quit(1)
		return
	var out: FileAccess = FileAccess.open(UiTheme.PATH, FileAccess.WRITE)
	out.store_string(fresh)
	out.close()
	print("gen_theme: wrote %s" % UiTheme.PATH)
	quit(0)


## Text with the random suffix of external-resource ids removed ("1_o6jfs" -> "1").
static func normalized(text: String) -> String:
	var re: RegEx = RegEx.create_from_string('"(\\d+)_[a-z0-9]+"')
	return re.sub(text, '"$1"', true)
