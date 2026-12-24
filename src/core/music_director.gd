# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Adaptive music (M7-06; docs/assets/13-audio.md §3). Autoload `Music`.
##
## - A track plays on a "deck": one `AudioStreamPlayer` on the Music bus. An adaptive track (several
##   stems) plays through one `AudioStreamSynchronized`, so all stems run in lockstep for the whole
##   session and an intensity change only moves stem gains: there is never a restart, seek or gap.
## - `set_intensity()` (0..1) picks a level (`MusicLibraryDef.level_of`). The new level waits for the
##   next bar line of the playing track, then each stem gain ramps linearly (in amplitude) to its
##   target over `stem_crossfade_s`; stems above the level's stem count fade to silence.
## - `play()` with another track crossfades the decks over `track_fade_s` (equal duration fade out /
##   fade in); the same track keeps playing untouched (menu -> campaign map -> menu).
## - `play_stinger()` fades the current deck out and plays the win/lose stinger once.
## Presentation only: driven from `_process`, also while the tree is paused (pause menu).
class_name MusicDirector
extends Node

signal track_changed(track_id: StringName)
signal level_changed(level: MusicLibraryDef.Level)

const LIBRARY_PATH: String = "res://content/audio/music_library.tres"
const BUS: StringName = &"Music"
## Gain treated as silence (stems keep running underneath).
const SILENT_DB: float = -60.0
const SILENT_LINEAR: float = 0.001
## Longer than two mix buffers of the slowest audio driver (dummy driver: about 93 ms each).
const RELEASE_WAIT_MS: int = 200


## One playing track.
class Deck:
	extends RefCounted
	var player: AudioStreamPlayer
	var track: MusicTrackDef
	## Null for single-stem tracks.
	var sync: AudioStreamSynchronized
	## Current linear gain per stem.
	var gains: PackedFloat32Array = PackedFloat32Array()
	## Deck volume (linear) and where it fades to.
	var fade: float = 0.0
	var fade_target: float = 1.0
	## Seconds since the deck started, wrapped to the loop length.
	var clock: float = 0.0
	var bar: int = 0

	func apply_gains() -> void:
		if sync != null:
			for i: int in gains.size():
				sync.set_sync_stream_volume(i, MusicDirector.gain_db(gains[i]))
		player.volume_db = MusicDirector.gain_db(fade)


var library: MusicLibraryDef
## False: the owner calls `advance()` itself (tests); true: `_process` drives the mix.
var auto_advance: bool = true
var intensity: float = 0.0
## Level the stems are at (or crossfading to) and the level waiting for the next bar line.
var level: MusicLibraryDef.Level = MusicLibraryDef.Level.EXPLORE
var pending_level: MusicLibraryDef.Level = MusicLibraryDef.Level.EXPLORE
## Bar lines crossed since the last track start (diagnostics, tests).
var bars_played: int = 0

var _decks: Array[Deck] = []
var _stinger: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if library == null and ResourceLoader.exists(LIBRARY_PATH):
		library = load(LIBRARY_PATH) as MusicLibraryDef
	_stinger = AudioStreamPlayer.new()
	_stinger.name = "Stinger"
	_stinger.bus = BUS
	add_child(_stinger)


## Releases the streams at quit, so no music resource outlives the tree. The audio thread drops a
## stopped playback only after mixing its fade-out, so the engine must not shut down before that:
## otherwise it reports the stream as leaked and `SkyClans.py --check` fails (QA F5).
func _exit_tree() -> void:
	# The players left the tree first, so `playing` is already false here.
	var had_stream: bool = not _decks.is_empty() or (_stinger != null and _stinger.stream != null)
	for deck: Deck in _decks:
		deck.player.stop()
		deck.player.stream = null
		deck.sync = null
	_decks.clear()
	if _stinger != null:
		_stinger.stop()
		_stinger.stream = null
	library = null
	if had_stream:
		OS.delay_msec(RELEASE_WAIT_MS)


func _process(delta: float) -> void:
	if auto_advance:
		advance(delta)


static func gain_db(linear: float) -> float:
	return SILENT_DB if linear <= SILENT_LINEAR else linear_to_db(linear)


## Starts `track` (crossfade from the current one). No-op for the track that is already playing.
func play(track: MusicTrackDef, fade_s: float = -1.0) -> void:
	if track == null or library == null:
		return
	var current: Deck = _current()
	if current != null and current.track == track and current.fade_target > 0.0:
		return
	var fade_time: float = fade_s if fade_s >= 0.0 else library.track_fade_s
	for deck: Deck in _decks:
		deck.fade_target = 0.0
	var deck: Deck = _make_deck(track)
	deck.fade = 0.0 if fade_time > 0.0 and current != null else 1.0
	pending_level = level
	_set_stem_targets(deck, level, true)
	deck.apply_gains()
	_decks.append(deck)
	deck.player.play()
	bars_played = 0
	track_changed.emit(track.id)


func play_menu() -> void:
	if library != null:
		play(library.menu)


func play_briefing() -> void:
	if library != null:
		play(library.briefing)


## Mission track (null = the library's default mission track), starting at explore level.
func play_mission(track: MusicTrackDef) -> void:
	if library == null:
		return
	level = MusicLibraryDef.Level.EXPLORE
	intensity = library.explore_intensity
	play(track if track != null else library.default_mission)


## Fades the playing track out and plays the win or lose stinger once.
func play_stinger(win: bool) -> void:
	if library == null:
		return
	var stinger: MusicTrackDef = library.win if win else library.lose
	stop()
	if stinger == null or stinger.stems.is_empty():
		return
	_stinger.stream = stinger.stems[0]
	_stinger.volume_db = 0.0
	_stinger.play()


func stop(fade_s: float = -1.0) -> void:
	for deck: Deck in _decks:
		deck.fade_target = 0.0
		if fade_s == 0.0:
			deck.fade = 0.0
	if fade_s == 0.0:
		_drop_silent_decks()


## Sets the adaptive intensity 0..1; the matching level starts at the next bar line.
func set_intensity(value: float) -> void:
	intensity = clampf(value, 0.0, 1.0)
	if library != null:
		pending_level = library.level_of(intensity)


func current_track() -> MusicTrackDef:
	var deck: Deck = _current()
	return deck.track if deck != null else null


func current_track_id() -> StringName:
	var track: MusicTrackDef = current_track()
	return track.id if track != null else &""


func is_stinger_playing() -> bool:
	return _stinger != null and _stinger.playing


## Linear gain of stem `index` of the current track (1.0 for single-stem tracks).
func stem_gain(index: int) -> float:
	var deck: Deck = _current()
	if deck == null or index < 0 or index >= deck.gains.size():
		return 0.0
	return deck.gains[index]


## Stems of the current track that are audible (gain above silence).
func audible_stems() -> int:
	var deck: Deck = _current()
	if deck == null:
		return 0
	var count: int = 0
	for g: float in deck.gains:
		if g > SILENT_LINEAR:
			count += 1
	return count


func deck_count() -> int:
	return _decks.size()


## Player of the current deck (tests: the stream object never changes during level changes).
func current_player() -> AudioStreamPlayer:
	var deck: Deck = _current()
	return deck.player if deck != null else null


## Advances fades, bar clock and stem crossfades by `delta` seconds.
func advance(delta: float) -> void:
	if library == null:
		return
	var current: Deck = _current()
	for deck: Deck in _decks:
		var fade_step: float = delta / maxf(library.track_fade_s, 0.001)
		deck.fade = move_toward(deck.fade, deck.fade_target, fade_step)
		var bar_s: float = deck.track.bar_seconds()
		deck.clock += delta
		var bar_now: int = floori(deck.clock / bar_s)
		if bar_now != deck.bar:
			deck.bar = bar_now
			if deck == current:
				bars_played += 1
				if pending_level != level:
					level = pending_level
					level_changed.emit(level)
		var loop_s: float = deck.track.loop_seconds()
		if deck.track.loop and deck.clock >= loop_s:
			deck.clock -= loop_s
			deck.bar = floori(deck.clock / bar_s)
		if deck == current:
			_set_stem_targets(deck, level, false, delta)
		deck.apply_gains()
	_drop_silent_decks()


func _current() -> Deck:
	for i: int in range(_decks.size() - 1, -1, -1):
		if _decks[i].fade_target > 0.0:
			return _decks[i]
	return null


func _make_deck(track: MusicTrackDef) -> Deck:
	var deck: Deck = Deck.new()
	deck.track = track
	deck.player = AudioStreamPlayer.new()
	deck.player.name = "Deck_%s" % track.id
	deck.player.bus = BUS
	for stream: AudioStream in track.stems:
		_set_loop(stream, track.loop)
	if track.is_adaptive():
		deck.sync = AudioStreamSynchronized.new()
		deck.sync.stream_count = track.stems.size()
		for i: int in track.stems.size():
			deck.sync.set_sync_stream(i, track.stems[i])
		deck.player.stream = deck.sync
	elif not track.stems.is_empty():
		deck.player.stream = track.stems[0]
	deck.gains.resize(track.stems.size())
	add_child(deck.player)
	return deck


static func _set_loop(stream: AudioStream, loop: bool) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = loop
	elif stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = (AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED)


## Moves stem gains toward the level's targets (`instant` = jump, for a new deck).
func _set_stem_targets(deck: Deck, for_level: MusicLibraryDef.Level, instant: bool, delta: float = 0.0) -> void:
	var count: int = deck.gains.size()
	var audible: int = count
	if deck.track.is_adaptive():
		audible = mini(count, library.level_stems[int(for_level)])
	var step: float = delta / maxf(library.stem_crossfade_s, 0.001)
	for i: int in count:
		var target: float = 1.0 if i < audible else 0.0
		deck.gains[i] = target if instant else move_toward(deck.gains[i], target, step)


func _drop_silent_decks() -> void:
	var kept: Array[Deck] = []
	for deck: Deck in _decks:
		if deck.fade_target <= 0.0 and deck.fade <= 0.0:
			deck.player.stop()
			deck.player.queue_free()
		else:
			kept.append(deck)
	_decks = kept
