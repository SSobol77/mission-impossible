# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One music track (M7-06; docs/assets/13-audio.md §3).
##
## An adaptive mission track has up to `MAX_STEMS` stems in the fixed order base, perc_low,
## perc_high, lead; all stems share tempo and length, so `AudioStreamSynchronized` plays them in
## lockstep and the music director only changes stem gains. Menu, briefing and stingers are a single
## full-mix stem. `bars` and `beats_per_bar` give the bar grid that intensity changes snap to.
class_name MusicTrackDef
extends Resource

const MAX_STEMS: int = 4
## Stem names in stem order (docs/assets/13-audio.md §3).
const STEM_NAMES: PackedStringArray = ["base", "perc_low", "perc_high", "lead"]
## Allowed difference between stem lengths and the bar grid (one Vorbis block is ~5 ms).
const LENGTH_TOLERANCE_S: float = 0.05

@export var id: StringName = &""
@export var stems: Array[AudioStream] = []
@export_range(30.0, 240.0, 0.1, "suffix:BPM") var bpm: float = 100.0
@export_range(1, 12) var beats_per_bar: int = 4
@export_range(1, 256) var bars: int = 16
## Loops forever (mission, menu and briefing tracks); false = one-shot stinger.
@export var loop: bool = true


func bar_seconds() -> float:
	return 60.0 / bpm * float(beats_per_bar)


## Length of the bar grid; stems of a looping track have exactly this length.
func loop_seconds() -> float:
	return bar_seconds() * float(bars)


func is_adaptive() -> bool:
	return stems.size() > 1


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"":
		errors.append("music track needs an id")
	if stems.is_empty() or stems.size() > MAX_STEMS:
		errors.append("music track '%s' needs 1..%d stems, has %d" % [id, MAX_STEMS, stems.size()])
		return errors
	for i: int in stems.size():
		var stream: AudioStream = stems[i]
		if stream == null:
			errors.append("music track '%s': stem %d is empty" % [id, i])
			continue
		if loop and absf(stream.get_length() - loop_seconds()) > LENGTH_TOLERANCE_S:
			errors.append(
				(
					"music track '%s': stem %d is %.3f s, the bar grid is %.3f s"
					% [id, i, stream.get_length(), loop_seconds()]
				)
			)
	return errors
