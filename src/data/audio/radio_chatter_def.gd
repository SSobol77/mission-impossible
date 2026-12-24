# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Radio chatter catalogue and tuning (M7-07; docs/assets/13-audio.md §4); content/audio/radio_chatter.tres.
class_name RadioChatterDef
extends Resource

const VOICE_ROOT: String = "res://assets/audio/voice/"

@export var cues: Array[RadioCueDef] = []
## Silence between two non-urgent lines.
@export_range(0.0, 30.0, 0.5, "suffix:s") var min_gap_s: float = 2.5
## PLAYER_HIT only when a hit leaves the player below this fraction of max HP.
@export_range(0.05, 1.0, 0.05) var hit_hp_fraction: float = 0.6


func cue(event: RadioCueDef.Event) -> RadioCueDef:
	for c: RadioCueDef in cues:
		if c != null and c.event == event:
			return c
	return null


## Every line key of the catalogue (subtitle keys), in cue order.
func line_keys() -> Array[StringName]:
	var out: Array[StringName] = []
	for c: RadioCueDef in cues:
		if c != null:
			out.append_array(c.line_keys)
	return out


## Voice recording path of `key` for `locale` (the file may not exist).
static func voice_path(locale: String, key: StringName) -> String:
	return "%s%s/vo_%s_%s.ogg" % [VOICE_ROOT, locale, locale, String(key).to_lower()]


## Line key of a voice file name (`vo_<locale>_<key>.ogg`), "" when the name does not follow the rule.
static func key_of_voice_file(locale: String, file_name: String) -> StringName:
	var prefix: String = "vo_%s_" % locale
	if not file_name.begins_with(prefix) or not file_name.ends_with(".ogg"):
		return &""
	return StringName(file_name.trim_prefix(prefix).trim_suffix(".ogg").to_upper())


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var seen: Dictionary[int, bool] = {}
	var keys: Dictionary[StringName, bool] = {}
	for c: RadioCueDef in cues:
		if c == null:
			errors.append("radio chatter: empty cue")
			continue
		if seen.has(c.event):
			errors.append("radio chatter: event %s has two cues" % RadioCueDef.Event.keys()[c.event])
		seen[c.event] = true
		errors.append_array(c.validate())
		for key: StringName in c.line_keys:
			if keys.has(key):
				errors.append("radio chatter: line key %s used twice" % key)
			keys[key] = true
	for event: int in RadioCueDef.Event.values():
		if not seen.has(event):
			errors.append("radio chatter: no cue for %s" % RadioCueDef.Event.keys()[event])
	return errors
