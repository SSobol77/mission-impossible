# SPDX-License-Identifier: GPL-2.0-only
## Cockpit tones of the player aircraft: own lock progress and threat warnings.
##
## Distinguishable without visuals (accessibility, docs/assets/13 §2):
## - own lock in progress: soft 1 kHz beep every 0.30 s; locked: the same beep every 0.10 s;
## - being locked: lower 650 Hz pulse every 0.45 s;
## - missile incoming: continuous 1600/1150 Hz warble (loop), overrides the lock warning.
## Own-lock and threat cues use separate players, so both can be heard together.
class_name ThreatAudio
extends Node

enum OwnCue { NONE, LOCKING, LOCKED }
enum ThreatCue { NONE, BEING_LOCKED, MISSILE }

const LOCKING_INTERVAL: float = 0.30
const LOCKED_INTERVAL: float = 0.10
const BEING_LOCKED_INTERVAL: float = 0.45
const LOCK_TONE: AudioStream = preload("res://assets/audio/sfx/combat/sfx_lock_tone.wav")
const LOCK_WARN: AudioStream = preload("res://assets/audio/sfx/combat/sfx_lock_warn.wav")
const MISSILE_WARN: AudioStream = preload("res://assets/audio/sfx/combat/sfx_msl_warn_loop.wav")

var aircraft: Aircraft
var own_cue: OwnCue = OwnCue.NONE
var threat_cue: ThreatCue = ThreatCue.NONE
var own_beeps: int = 0
var warn_pulses: int = 0

var _own: AudioStreamPlayer
var _warn: AudioStreamPlayer
var _missile: AudioStreamPlayer
var _own_timer: float = 0.0
var _warn_timer: float = 0.0


func _ready() -> void:
	_own = _player("Own", LOCK_TONE)
	_warn = _player("Warn", LOCK_WARN)
	_missile = _player("Missile", MISSILE_WARN)


func bind(p_aircraft: Aircraft) -> void:
	aircraft = p_aircraft


func _process(delta: float) -> void:
	update(delta)


func update(delta: float) -> void:
	var new_own: OwnCue = own_cue_of(aircraft)
	var new_threat: ThreatCue = threat_cue_of(aircraft)
	if new_own != own_cue:
		_own_timer = 0.0
	if new_threat != threat_cue:
		_warn_timer = 0.0
	own_cue = new_own
	threat_cue = new_threat
	_update_own(delta)
	_update_threat(delta)


static func own_cue_of(unit: Aircraft) -> OwnCue:
	if unit == null or unit.is_destroyed() or unit.missile_launcher == null:
		return OwnCue.NONE
	var tracker: LockOnTracker = unit.missile_launcher.tracker
	if tracker.is_locked:
		return OwnCue.LOCKED
	if tracker.candidate != null and tracker.progress > 0.0:
		return OwnCue.LOCKING
	return OwnCue.NONE


static func threat_cue_of(unit: Aircraft) -> ThreatCue:
	if unit == null or unit.is_destroyed():
		return ThreatCue.NONE
	if unit.combat_target.incoming_missiles > 0:
		return ThreatCue.MISSILE
	if unit.combat_target.locks > 0:
		return ThreatCue.BEING_LOCKED
	return ThreatCue.NONE


func _update_own(delta: float) -> void:
	if own_cue == OwnCue.NONE:
		return
	_own_timer -= delta
	if _own_timer <= 0.0:
		_own_timer += LOCKED_INTERVAL if own_cue == OwnCue.LOCKED else LOCKING_INTERVAL
		_own_timer = maxf(_own_timer, 0.0)
		_play(_own)
		own_beeps += 1


func _update_threat(delta: float) -> void:
	if threat_cue == ThreatCue.MISSILE:
		if not _missile.playing:
			_play(_missile)
		return
	if _missile.playing:
		_missile.stop()
	if threat_cue != ThreatCue.BEING_LOCKED:
		return
	_warn_timer -= delta
	if _warn_timer <= 0.0:
		_warn_timer = maxf(_warn_timer + BEING_LOCKED_INTERVAL, 0.0)
		_play(_warn)
		warn_pulses += 1


func is_missile_warning_playing() -> bool:
	return _missile.playing


func _play(player: AudioStreamPlayer) -> void:
	if player.is_inside_tree():
		player.play()


func _player(player_name: String, stream: AudioStream) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.name = player_name
	player.stream = stream
	add_child(player)
	return player
