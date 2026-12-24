# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Validates all game content headless (M3-05): rules 1-5 of docs/05-campaign-missions.md §4 and
## every definition's `validate()` (see ContentValidator).
## Usage: godot --headless --path . -s tools/validate_content.gd [-- --dir res://content --i18n res://i18n]
## Prints one line per error and a summary; exit 1 on any error.
extends SceneTree

const DEFAULT_DIR: String = "res://content"


func _initialize() -> void:
	var dir: String = DEFAULT_DIR
	var i18n: String = ContentValidator.DEFAULT_I18N_DIR
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for i: int in args.size() - 1:
		if args[i] == "--dir":
			dir = args[i + 1]
		elif args[i] == "--i18n":
			i18n = args[i + 1]
	var validator: ContentValidator = ContentValidator.new()
	validator.load_translations(i18n)
	validator.validate_dir(dir)
	for error: String in validator.errors:
		printerr("content error: %s" % error)
	print(
		(
			"validate_content: %d files in %s, locales %s, %d error(s)"
			% [validator.files_checked, dir, ",".join(validator.locales), validator.errors.size()]
		)
	)
	quit(0 if validator.errors.is_empty() else 1)
