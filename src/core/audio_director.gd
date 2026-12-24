# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mixer front-end (autoload `AudioDirector`): bus layout, volume settings and a fixed pool of
## `MAX_VOICES` (24) voices shared by every game sound (docs/assets/13-audio.md §1, §5).
##
## Contract:
## - Callers never create players: one-shots go through `play_3d()` / `play_2d()`, loops through
##   `create_loop()` → `AudioLoop` handle. The voice count can never exceed `MAX_VOICES`.
## - Priority (higher wins): PLAYER > THREAT > EXPLOSION > WORLD > AMBIENCE. When every voice is
##   busy, a new one-shot steals the least important voice of strictly lower priority (ties: the
##   farthest, then the oldest); otherwise it is dropped (`dropped` counter).
## - Loops are virtualised: each `update()` ranks wanted loops by priority and estimated loudness at
##   the listener and gives voices to the best ones, at most `MAX_LOOP_VOICES`, so one-shots always
##   find room. A loop that loses its voice keeps its state and resumes when it ranks again.
## - One-shot lifetime is computed from the stream length and pitch (deterministic; does not depend
##   on the audio driver), so the counters are valid in headless tests and probes.
## - Bus volumes follow `Settings` audio/master|music|sfx|voice (linear 0..1).
## No gameplay knowledge: callers pass streams and positions.
extends Node

enum Priority { AMBIENCE, WORLD, EXPLOSION, THREAT, PLAYER }

const MAX_VOICES: int = 24
const MAX_LOOP_VOICES: int = 10
const MAX_DISTANCE: float = 1200.0
const UNIT_SIZE: float = 50.0
## Cap of the inverse-square gain close to the source (AudioStreamPlayer3D.max_db); 0 = no boost.
const MAX_DB: float = 0.0
## One-shots estimated quieter than this at the listener are not started (`culled`).
const CULL_DB: float = -48.0
## A one-shot may replace a same-priority voice that is at least this much quieter.
const STEAL_MARGIN_DB: float = 9.0
## Sample peak assumed for streams that cannot be scanned (non-16-bit WAV, other formats).
const STREAM_PEAK_DBFS: float = 0.0
## Loudness weight of one priority step when ranking loops (dB); priority dominates distance.
const PRIORITY_STEP_DB: float = 100.0

const BUS_MASTER: StringName = &"Master"
const BUS_MUSIC: StringName = &"Music"
const BUS_SFX: StringName = &"SFX"
const BUS_SFX_WORLD: StringName = &"SFX_World"
const BUS_SFX_UI: StringName = &"SFX_UI"
const BUS_VOICE: StringName = &"Voice"
const BUS_AMBIENCE: StringName = &"Ambience"
## Bus -> parent bus (docs/assets/13 §5). Order matters: parents first.
const BUS_SENDS: Dictionary[StringName, StringName] = {
	&"Music": &"Master",
	&"SFX": &"Master",
	&"SFX_World": &"SFX",
	&"SFX_UI": &"SFX",
	&"Voice": &"Master",
	&"Ambience": &"Master",
}
## Settings key (section `audio`) -> bus.
const SETTING_BUSES: Dictionary[StringName, StringName] = {
	&"master": &"Master",
	&"music": &"Music",
	&"sfx": &"SFX",
	&"voice": &"Voice",
}
## Master limiter ceiling: true peak <= -1 dBTP (docs/assets/13 §5).
const LIMITER_CEILING_DB: float = -1.0
## Static trim of the world SFX bus: headroom for dense fights (many simultaneous close sources).
const SFX_WORLD_TRIM_DB: float = -6.0
## Voice ducking: sidechain compressors keyed by the Voice bus.
const DUCK_MUSIC_DB: float = -6.0
const DUCK_SFX_WORLD_DB: float = -3.0
## Radio band of the Voice bus (docs/assets/13 §4).
const RADIO_LOW_HZ: float = 300.0
const RADIO_HIGH_HZ: float = 3400.0
const RADIO_DRIVE: float = 0.15


class Voice:
	extends RefCounted
	var player_3d: AudioStreamPlayer3D
	var player_2d: AudioStreamPlayer
	var priority: int = -1
	var started: float = 0.0
	var ends: float = 0.0
	var position: Vector3 = Vector3.ZERO
	var positional: bool = true
	var volume_db: float = 0.0
	var bus: StringName = &"SFX_World"
	var stream: AudioStream
	var loop: AudioLoop

	func busy(now: float) -> bool:
		return loop != null or (priority >= 0 and now < ends)

	func stop() -> void:
		player_3d.stop()
		player_2d.stop()
		priority = -1
		loop = null


## Listener for distance ranking; defaults to the active 3D camera.
var listener: Node3D
var enabled: bool = true
## Telemetry (debug overlay, probes, tests).
var peak_voices: int = 0
var dropped: int = 0
var stolen: int = 0
var culled: int = 0
var one_shots_played: int = 0
var now: float = 0.0
## Audio focus (M6-07): the app going to the background (incoming call, app switch) silences the
## Master bus; coming back restores the user's volume settings.
var backgrounded: bool = false

var _voices: Array[Voice] = []
var _loops: Array[AudioLoop] = []
var _stream_peaks: Dictionary[AudioStream, float] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_buses()
	for i: int in MAX_VOICES:
		var voice: Voice = Voice.new()
		voice.player_3d = AudioStreamPlayer3D.new()
		voice.player_3d.name = "Voice3D_%02d" % i
		voice.player_3d.top_level = true
		voice.player_3d.max_distance = MAX_DISTANCE
		voice.player_3d.unit_size = UNIT_SIZE
		voice.player_3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_SQUARE_DISTANCE
		voice.player_3d.max_db = MAX_DB
		add_child(voice.player_3d)
		voice.player_2d = AudioStreamPlayer.new()
		voice.player_2d.name = "Voice2D_%02d" % i
		add_child(voice.player_2d)
		_voices.append(voice)
	apply_volume_settings()
	Settings.settings_changed.connect(_on_settings_changed)


func _process(delta: float) -> void:
	update(delta)


## Creates the bus layout of docs/assets/13 §5 when it is missing (idempotent). The committed
## `default_bus_layout.tres` is generated from this by `tools/gen_bus_layout.gd`.
static func ensure_buses() -> void:
	for bus: StringName in BUS_SENDS:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
		AudioServer.set_bus_send(AudioServer.get_bus_index(bus), BUS_SENDS[bus])
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(BUS_SFX_WORLD), SFX_WORLD_TRIM_DB)
	_ensure_effect(BUS_MASTER, _limiter())
	_ensure_effect(BUS_MUSIC, _ducker(DUCK_MUSIC_DB))
	_ensure_effect(BUS_SFX_WORLD, _ducker(DUCK_SFX_WORLD_DB))
	for effect: AudioEffect in radio_chain():
		_ensure_effect(BUS_VOICE, effect)


static func _ensure_effect(bus: StringName, effect: AudioEffect) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	for i: int in AudioServer.get_bus_effect_count(index):
		if AudioServer.get_bus_effect(index, i).get_class() == effect.get_class():
			return
	AudioServer.add_bus_effect(index, effect)


## Radio processing of the Voice bus (docs/assets/13 §4, M7-07): band-pass 300 Hz-3.4 kHz and a light
## overdrive, so recordings and the squelch sound like a radio channel.
static func radio_chain() -> Array[AudioEffect]:
	var high_pass: AudioEffectHighPassFilter = AudioEffectHighPassFilter.new()
	high_pass.resource_name = "RadioHighPass"
	high_pass.cutoff_hz = RADIO_LOW_HZ
	var low_pass: AudioEffectLowPassFilter = AudioEffectLowPassFilter.new()
	low_pass.resource_name = "RadioLowPass"
	low_pass.cutoff_hz = RADIO_HIGH_HZ
	var drive: AudioEffectDistortion = AudioEffectDistortion.new()
	drive.resource_name = "RadioDrive"
	drive.mode = AudioEffectDistortion.MODE_OVERDRIVE
	drive.drive = RADIO_DRIVE
	drive.post_gain = -2.0
	return [high_pass, low_pass, drive]


static func _limiter() -> AudioEffectHardLimiter:
	var limiter: AudioEffectHardLimiter = AudioEffectHardLimiter.new()
	limiter.resource_name = "MasterLimiter"
	limiter.ceiling_db = LIMITER_CEILING_DB
	return limiter


## Compressor keyed by the Voice bus. A voice line around -12 dBFS sits ~18 dB over the threshold;
## the ratio sets the gain reduction: reduction = over * (1 - 1 / ratio).
static func _ducker(duck_db: float) -> AudioEffectCompressor:
	var compressor: AudioEffectCompressor = AudioEffectCompressor.new()
	compressor.resource_name = "VoiceDuck"
	compressor.threshold = -30.0
	compressor.ratio = 1.0 / (1.0 - absf(duck_db) / 18.0)
	compressor.attack_us = 20000.0
	compressor.release_ms = 400.0
	compressor.sidechain = BUS_VOICE
	return compressor


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		set_backgrounded(true)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		set_backgrounded(false)


func set_backgrounded(value: bool) -> void:
	if value == backgrounded:
		return
	backgrounded = value
	if value:
		var master: int = AudioServer.get_bus_index(&"Master")
		if master >= 0:
			AudioServer.set_bus_mute(master, true)
	else:
		apply_volume_settings()


func apply_volume_settings() -> void:
	for key: StringName in SETTING_BUSES:
		var value: Variant = Settings.get_value(&"audio", key)
		var linear: float = value if value is float else 1.0
		set_bus_linear(SETTING_BUSES[key], linear)
	if backgrounded:
		var master: int = AudioServer.get_bus_index(&"Master")
		if master >= 0:
			AudioServer.set_bus_mute(master, true)


static func set_bus_linear(bus: StringName, linear: float) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	if index < 0:
		return
	var clamped: float = clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_mute(index, clamped <= 0.0)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(clamped, 0.0001)))


## Positional one-shot. Returns true when it got a voice.
func play_3d(
	stream: AudioStream,
	at: Vector3,
	priority: int,
	bus: StringName = BUS_SFX_WORLD,
	volume_db: float = 0.0,
	pitch: float = 1.0
) -> bool:
	return _play(stream, at, true, priority, bus, volume_db, pitch)


## Non-positional one-shot (cockpit tones, UI).
func play_2d(
	stream: AudioStream, priority: int, bus: StringName = BUS_SFX, volume_db: float = 0.0, pitch: float = 1.0
) -> bool:
	return _play(stream, Vector3.ZERO, false, priority, bus, volume_db, pitch)


func create_loop(
	stream: AudioStream, priority: int, bus: StringName = BUS_SFX_WORLD, positional: bool = true
) -> AudioLoop:
	var loop: AudioLoop = AudioLoop.new(stream, priority, bus, positional)
	_loops.append(loop)
	return loop


## Stops the loop and forgets it; the handle must not be reused.
func release_loop(loop: AudioLoop) -> void:
	if loop == null:
		return
	loop.wanted = false
	loop.released = true
	_free_loop_voice(loop)
	_loops.erase(loop)


## Advances one-shot lifetimes and reassigns loop voices. Called from `_process`; tests call it.
func update(delta: float) -> void:
	now += delta
	for voice: Voice in _voices:
		if voice.loop == null and voice.priority >= 0 and now >= voice.ends:
			voice.priority = -1
	_assign_loops()
	_track_peak()


func active_voices() -> int:
	var count: int = 0
	for voice: Voice in _voices:
		if voice.busy(now):
			count += 1
	return count


func loop_count() -> int:
	return _loops.size()


func audible_loops() -> int:
	var count: int = 0
	for loop: AudioLoop in _loops:
		if loop.is_audible():
			count += 1
	return count


## Stops every voice and forgets loops and counters (scene change, tests).
func reset() -> void:
	for voice: Voice in _voices:
		voice.stop()
	for loop: AudioLoop in _loops:
		loop.slot = -1
		loop.released = true
	_loops.clear()
	peak_voices = 0
	dropped = 0
	stolen = 0
	culled = 0
	one_shots_played = 0


## One overlay line: voices in use, loops audible/total, peak and drops.
func report() -> String:
	return (
		"audio voices %d/%d  loops %d/%d  peak %d  dropped %d  stolen %d  culled %d"
		% [active_voices(), MAX_VOICES, audible_loops(), loop_count(), peak_voices, dropped, stolen, culled]
	)


## Estimated level at the listener (dB), mirroring AudioStreamPlayer3D inverse-square attenuation
## (-40 log10(distance / unit_size), capped at MAX_DB) and the MAX_DISTANCE cut-off.
func loudness_at_listener(volume_db: float, at: Vector3, positional: bool) -> float:
	if not positional:
		return volume_db
	var distance: float = _listener_position().distance_to(at)
	if distance >= MAX_DISTANCE:
		return -INF
	return volume_db + attenuation_db(distance)


static func attenuation_db(distance: float) -> float:
	var ratio: float = maxf(distance, 0.001) / UNIT_SIZE
	return minf(MAX_DB, -40.0 * log(ratio) / log(10.0))


func _play(
	stream: AudioStream, at: Vector3, positional: bool, priority: int, bus: StringName, volume_db: float, pitch: float
) -> bool:
	if not enabled or stream == null:
		return false
	var level: float = loudness_at_listener(volume_db, at, positional)
	if level < CULL_DB:
		culled += 1
		return false
	var voice: Voice = _free_voice()
	if voice == null:
		voice = _victim(priority, level)
		if voice == null:
			dropped += 1
			return false
		stolen += 1
		if voice.loop != null:
			_free_loop_voice(voice.loop)
		else:
			voice.stop()
	var safe_pitch: float = maxf(pitch, 0.01)
	voice.priority = priority
	voice.started = now
	voice.ends = now + stream.get_length() / safe_pitch
	voice.position = at
	voice.positional = positional
	voice.volume_db = volume_db
	voice.bus = bus
	voice.stream = stream
	voice.loop = null
	_start(voice, stream, at, positional, bus, volume_db, safe_pitch)
	one_shots_played += 1
	_track_peak()
	return true


func _start(
	voice: Voice, stream: AudioStream, at: Vector3, positional: bool, bus: StringName, volume_db: float, pitch: float
) -> void:
	if positional:
		var p: AudioStreamPlayer3D = voice.player_3d
		p.stream = stream
		p.bus = bus
		p.volume_db = volume_db
		p.pitch_scale = pitch
		if p.is_inside_tree():
			p.global_position = at
			p.play()
	else:
		var p2: AudioStreamPlayer = voice.player_2d
		p2.stream = stream
		p2.bus = bus
		p2.volume_db = volume_db
		p2.pitch_scale = pitch
		if p2.is_inside_tree():
			p2.play()


func _free_voice() -> Voice:
	for voice: Voice in _voices:
		if not voice.busy(now):
			return voice
	return null


## Voice to replace for a new sound of `priority` at `level` dB: the least important busy voice of
## strictly lower priority, else a same-priority one-shot at least STEAL_MARGIN_DB quieter.
func _victim(priority: int, level: float) -> Voice:
	var best: Voice = null
	var best_score: float = INF
	for voice: Voice in _voices:
		var voice_priority: int = voice.loop.priority if voice.loop != null else voice.priority
		var voice_level: float = _voice_level(voice)
		var lower: bool = voice_priority < priority
		var much_quieter: bool = (
			voice_priority == priority and voice.loop == null and voice_level + STEAL_MARGIN_DB <= level
		)
		if not lower and not much_quieter:
			continue
		# Lower priority first, then quieter (farther), then older.
		var score: float = voice_priority * PRIORITY_STEP_DB + voice_level + voice.started * 0.001
		if score < best_score:
			best_score = score
			best = voice
	return best


func _voice_level(voice: Voice) -> float:
	if voice.loop != null:
		return loudness_at_listener(voice.loop.volume_db, voice.loop.world_position(), voice.loop.positional)
	return loudness_at_listener(voice.volume_db, voice.position, voice.positional)


## Estimated pre-limiter peak at the listener (dBFS): busy voices at their streams' sample peak,
## attenuated like the players, summed as uncorrelated sources (power sum) plus bus gains of the
## SFX path. A headroom figure for probes; the Master limiter caps the real output at
## LIMITER_CEILING_DB regardless.
func estimated_peak_db() -> float:
	var power: float = 0.0
	for voice: Voice in _voices:
		if voice.busy(now):
			var level: float = _voice_level(voice) + stream_peak_db(voice.stream) + bus_chain_db(voice.bus)
			power += pow(10.0, level / 10.0)
	return 10.0 * log(power) / log(10.0) if power > 0.0 else -INF


## Sample peak of a 16-bit WAV stream in dBFS (scanned once, cached); STREAM_PEAK_DBFS otherwise.
func stream_peak_db(stream: AudioStream) -> float:
	if stream == null:
		return -INF
	if _stream_peaks.has(stream):
		return _stream_peaks[stream]
	var peak_db: float = STREAM_PEAK_DBFS
	var wav: AudioStreamWAV = stream as AudioStreamWAV
	if wav != null and wav.format == AudioStreamWAV.FORMAT_16_BITS:
		var data: PackedByteArray = wav.data
		var peak: int = 1
		for offset: int in range(0, data.size() - 1, 2):
			peak = maxi(peak, absi(data.decode_s16(offset)))
		peak_db = linear_to_db(peak / 32768.0)
	_stream_peaks[stream] = peak_db
	return peak_db


## Sum of bus volumes from `bus` through its sends up to Master.
static func bus_chain_db(bus: StringName) -> float:
	var total: float = 0.0
	var current: StringName = bus
	for i: int in AudioServer.bus_count:
		var index: int = AudioServer.get_bus_index(current)
		if index < 0:
			break
		total += AudioServer.get_bus_volume_db(index)
		if index == 0:
			break
		current = AudioServer.get_bus_send(index)
	return total


func _assign_loops() -> void:
	var ranked: Array[AudioLoop] = []
	var scores: Dictionary[AudioLoop, float] = {}
	for loop: AudioLoop in _loops:
		if not loop.wanted or not enabled:
			_free_loop_voice(loop)
			continue
		var level: float = loudness_at_listener(loop.volume_db, loop.world_position(), loop.positional)
		if level == -INF:
			_free_loop_voice(loop)
			continue
		scores[loop] = loop.priority * PRIORITY_STEP_DB + level
		ranked.append(loop)
	ranked.sort_custom(func(a: AudioLoop, b: AudioLoop) -> bool: return scores[a] > scores[b])
	# Losers release first, so their voices can go to winners in the same frame.
	for i: int in range(MAX_LOOP_VOICES, ranked.size()):
		_free_loop_voice(ranked[i])
	for i: int in mini(MAX_LOOP_VOICES, ranked.size()):
		var loop: AudioLoop = ranked[i]
		if loop.slot < 0:
			var voice: Voice = _free_voice()
			if voice == null:
				voice = _victim(loop.priority, -INF)
				if voice == null or voice.loop != null:
					continue
				stolen += 1
				voice.stop()
			_bind_loop(loop, voice)
		_refresh_loop(loop)


func _bind_loop(loop: AudioLoop, voice: Voice) -> void:
	loop.slot = _voices.find(voice)
	voice.loop = loop
	voice.priority = loop.priority
	voice.started = now
	voice.positional = loop.positional
	voice.bus = loop.bus
	voice.stream = loop.stream
	_start(voice, loop.stream, loop.world_position(), loop.positional, loop.bus, loop.volume_db, loop.pitch_scale)


func _refresh_loop(loop: AudioLoop) -> void:
	var voice: Voice = _voices[loop.slot]
	if loop.positional:
		voice.player_3d.volume_db = loop.volume_db
		voice.player_3d.pitch_scale = maxf(loop.pitch_scale, 0.01)
		if voice.player_3d.is_inside_tree():
			voice.player_3d.global_position = loop.world_position()
	else:
		voice.player_2d.volume_db = loop.volume_db
		voice.player_2d.pitch_scale = maxf(loop.pitch_scale, 0.01)


func _free_loop_voice(loop: AudioLoop) -> void:
	if loop.slot < 0:
		return
	var voice: Voice = _voices[loop.slot]
	loop.slot = -1
	if voice.loop == loop:
		voice.stop()


func _listener_position() -> Vector3:
	if listener != null and is_instance_valid(listener) and listener.is_inside_tree():
		return listener.global_position
	var viewport: Viewport = get_viewport()
	var camera: Camera3D = viewport.get_camera_3d() if viewport != null else null
	if camera != null:
		return camera.global_position
	return Vector3.ZERO


func _track_peak() -> void:
	peak_voices = maxi(peak_voices, active_voices())


func _on_settings_changed(section: StringName, _key: StringName, _value: Variant) -> void:
	if section == &"audio":
		apply_volume_settings()
