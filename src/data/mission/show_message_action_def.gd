# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Radio message box line with subtitles (docs/assets/13-audio.md §4); voice line optional later.
class_name ShowMessageActionDef
extends TriggerActionDef

enum Speaker { COMMAND = 0, WINGMAN = 1, GROUND = 2, RED_INTERCEPT = 3 }

@export var text_key: StringName = &""
@export var speaker: Speaker = Speaker.COMMAND
@export_range(1.0, 30.0, 0.5, "suffix:s") var duration_s: float = 4.0


func kind_name() -> String:
	return "ShowMessage"


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if text_key == &"":
		errors.append("ShowMessage: text_key must not be empty")
	if not (duration_s > 0.0):
		errors.append("ShowMessage: duration_s must be > 0")
	return errors
