# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI sounds SFX-UI-* (M3-12, docs/assets/13-audio.md): procedural WAVs from `tools/gen_sfx.py`,
## played non-positionally on the `SFX_UI` bus through `AudioDirector` (shared voice pool).
## UI sounds keep playing while the tree is paused (pause menu, results): the director's voices
## process always.
class_name UiSounds
extends RefCounted

const TAP: StringName = &"tap"
const BACK: StringName = &"back"
const CONFIRM: StringName = &"confirm"
const ERROR: StringName = &"error"
const PURCHASE: StringName = &"purchase"
const UNLOCK: StringName = &"unlock"
const TOGGLE: StringName = &"toggle"
const TICK: StringName = &"tick"
const OPEN: StringName = &"open"
const STAR_1: StringName = &"star_01"
const STAR_2: StringName = &"star_02"
const STAR_3: StringName = &"star_03"
const ALL: Array[StringName] = [TAP, BACK, CONFIRM, ERROR, PURCHASE, UNLOCK, TOGGLE, TICK, OPEN, STAR_1, STAR_2, STAR_3]
const DIR: String = "res://assets/audio/sfx/ui"

static var _streams: Dictionary[StringName, AudioStream] = {}


static func stream(sound: StringName) -> AudioStream:
	if not _streams.has(sound):
		var path: String = "%s/sfx_neu_ui_%s.wav" % [DIR, sound]
		var loaded: AudioStream = load(path) if ResourceLoader.exists(path) else null
		_streams[sound] = loaded
	return _streams[sound]


## Plays a UI sound; false when it is unknown or the voice pool dropped it.
static func play(sound: StringName) -> bool:
	var s: AudioStream = stream(sound)
	if s == null:
		push_warning("UiSounds: unknown sound %s" % sound)
		return false
	return AudioDirector.play_2d(s, AudioDirector.Priority.PLAYER, AudioDirector.BUS_SFX_UI)


## Star sound for the n-th star (1..3) of the results screen.
static func star(n: int) -> StringName:
	return [STAR_1, STAR_2, STAR_3][clampi(n, 1, 3) - 1]
