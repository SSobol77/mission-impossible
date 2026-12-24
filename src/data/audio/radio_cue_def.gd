# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One radio chatter cue (M7-07; docs/assets/13-audio.md §4): the event that triggers it, the speaker
## and the lines to pick from. Each line key is both the subtitle key in i18n and the voice file name:
## `assets/audio/voice/<locale>/vo_<locale>_<key lowercase>.ogg` (optional; without a recording the
## line is subtitle-only, framed by the radio squelch).
class_name RadioCueDef
extends Resource

enum Event {
	OBJECTIVE_COMPLETED = 0,
	OBJECTIVE_FAILED = 1,
	MISSION_SUCCESS = 2,
	MISSION_FAILURE = 3,
	PLAYER_KILL = 4,
	PLAYER_HIT = 5,
	MISSILE_INCOMING = 6,
	PLAYER_DOWN = 7,
	WINGMAN_LOST = 8,
	POINT_CAPTURED = 9,
	POINT_LOST = 10,
	ENEMY_AIR_CONTACT = 11,
}

@export var event: Event = Event.OBJECTIVE_COMPLETED
@export var speaker: ShowMessageActionDef.Speaker = ShowMessageActionDef.Speaker.COMMAND
## Subtitle keys (= voice line ids); one is picked per cue, never the same twice in a row.
@export var line_keys: Array[StringName] = []
## The cue stays silent this long after it played.
@export_range(0.0, 120.0, 0.5, "suffix:s") var cooldown_s: float = 8.0
@export_range(1.0, 10.0, 0.5, "suffix:s") var duration_s: float = 3.0
## Urgent cues queue even while another line is on air; others are dropped then.
@export var urgent: bool = false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if line_keys.is_empty():
		errors.append("radio cue %s has no lines" % Event.keys()[event])
	for key: StringName in line_keys:
		if key == &"" or String(key) != String(key).to_upper():
			errors.append("radio cue %s: line key '%s' must be an UPPER_CASE i18n key" % [Event.keys()[event], key])
	return errors
