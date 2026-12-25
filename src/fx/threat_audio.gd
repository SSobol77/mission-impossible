# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Cockpit tones of the player aircraft: own lock progress and threat warnings.
##
## Distinguishable without visuals (accessibility, docs/assets/13 §2):
## - own lock in progress: soft 1 kHz beep every 0.30 s; locked: the same beep every 0.10 s;
## - being locked: lower 650 Hz pulse every 0.45 s;
## - missile incoming: continuous 1600/1150 Hz warble (loop), overrides the lock warning;
## - ground or obstacle ahead (M8-36): two rising sweeps every 0.55 s, overrides both.
## Own-lock and threat cues are separate voices (THREAT priority, non-positional, `SFX` bus so voice
## ducking never lowers them), so both can be heard together.
class_name ThreatAudio
extends Node

enum OwnCue { NONE, LOCKING, LOCKED }
enum ThreatCue { NONE, BEING_LOCKED, MISSILE, PULL_UP }

const LOCKING_INTERVAL: float = 0.30
const LOCKED_INTERVAL: float = 0.10
const BEING_LOCKED_INTERVAL: float = 0.45
const PULL_UP_INTERVAL: float = 0.55

var aircraft: Aircraft
var own_cue: OwnCue = OwnCue.NONE
var threat_cue: ThreatCue = ThreatCue.NONE
var own_beeps: int = 0
var warn_pulses: int = 0

var _missile: AudioLoop
var _own_timer: float = 0.0
var _warn_timer: float = 0.0


func _ready() -> void:
	_missile = SfxBank.loop(SfxBank.MSL_WARN, false)


func _exit_tree() -> void:
	AudioDirector.release_loop(_missile)
	_missile = null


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
	if unit.must_pull_up():
		return ThreatCue.PULL_UP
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
		SfxBank.play_flat(SfxBank.LOCK_TONE)
		own_beeps += 1


func _update_threat(delta: float) -> void:
	if _missile != null:
		_missile.wanted = threat_cue == ThreatCue.MISSILE
	var pull_up: bool = threat_cue == ThreatCue.PULL_UP
	if threat_cue != ThreatCue.BEING_LOCKED and not pull_up:
		return
	_warn_timer -= delta
	if _warn_timer <= 0.0:
		_warn_timer = maxf(_warn_timer + (PULL_UP_INTERVAL if pull_up else BEING_LOCKED_INTERVAL), 0.0)
		SfxBank.play_flat(SfxBank.PULL_UP if pull_up else SfxBank.LOCK_WARN)
		warn_pulses += 1


func is_missile_warning_playing() -> bool:
	return _missile != null and _missile.wanted
