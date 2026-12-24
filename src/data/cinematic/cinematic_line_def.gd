# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name CinematicLineDef
extends Resource
## One subtitle or title card of a cinematic (M7-11). Text comes from the language files
## (`text_key`, `speaker_key`), so every cinematic line is localised like the rest of the game.

enum Style { SUBTITLE, TITLE }

@export_range(0.0, 180.0, 0.1, "suffix:s") var start_s: float = 0.0
@export_range(0.5, 30.0, 0.1, "suffix:s") var duration_s: float = 4.0
@export var text_key: StringName = &""
## Empty: narration without a speaker name.
@export var speaker_key: StringName = &""
@export var style: Style = Style.SUBTITLE


func end_s() -> float:
	return start_s + duration_s
