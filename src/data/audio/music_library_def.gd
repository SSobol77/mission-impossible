# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Music tracks of the game screens and the adaptive-music tuning (M7-06; docs/assets/13-audio.md §3).
##
## Intensity 0..1 picks a level: below `engage_threshold` = explore (base stem only), below
## `combat_threshold` = engage (base + perc_low), else combat (all stems). Level changes wait for the
## next bar line and crossfade the stem gains over `stem_crossfade_s`; tracks crossfade over
## `track_fade_s`. The `*_intensity`, radius and hold values tune `MusicIntensity` in missions.
class_name MusicLibraryDef
extends Resource

enum Level { EXPLORE, ENGAGE, COMBAT }

@export var menu: MusicTrackDef
@export var briefing: MusicTrackDef
## Mission track when `MissionDef.music` is not set (also Dogfight).
@export var default_mission: MusicTrackDef
@export var win: MusicTrackDef
@export var lose: MusicTrackDef

@export_group("Adaptive mix")
@export_range(0.0, 1.0, 0.01) var engage_threshold: float = 0.3
@export_range(0.0, 1.0, 0.01) var combat_threshold: float = 0.7
## Stems audible per level (explore, engage, combat).
@export var level_stems: PackedInt32Array = PackedInt32Array([1, 2, 4])
@export_range(0.1, 8.0, 0.1, "suffix:s") var stem_crossfade_s: float = 1.5
@export_range(0.1, 8.0, 0.1, "suffix:s") var track_fade_s: float = 1.2
## Music bus attenuation while a stinger plays over a fading track.
@export_range(-40.0, 0.0, 0.5, "suffix:dB") var stinger_duck_db: float = -14.0

@export_group("Mission intensity")
@export_range(0.0, 1.0, 0.01) var explore_intensity: float = 0.15
@export_range(0.0, 1.0, 0.01) var engage_intensity: float = 0.5
@export_range(0.0, 1.0, 0.01) var combat_intensity: float = 0.9
## Engage when a living enemy is within this distance of the player.
@export_range(100.0, 5000.0, 10.0, "suffix:m") var engage_radius_m: float = 800.0
## Combat when a living enemy is within this distance (dogfight range).
@export_range(50.0, 3000.0, 10.0, "suffix:m") var combat_radius_m: float = 350.0
## Combat for this long after the player took damage.
@export_range(0.0, 30.0, 0.5, "suffix:s") var under_fire_hold_s: float = 6.0
## Engage at least while the mission clock has less than this left.
@export_range(0.0, 600.0, 5.0, "suffix:s") var urgency_time_s: float = 60.0
## A lower level must persist this long before the music drops to it.
@export_range(0.0, 30.0, 0.5, "suffix:s") var release_hold_s: float = 5.0


func level_of(intensity: float) -> Level:
	if intensity >= combat_threshold:
		return Level.COMBAT
	if intensity >= engage_threshold:
		return Level.ENGAGE
	return Level.EXPLORE


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	for pair: Array in [["menu", menu], ["briefing", briefing], ["default_mission", default_mission]]:
		var track: MusicTrackDef = pair[1]
		if track == null:
			errors.append("music library: %s track missing" % pair[0])
		else:
			errors.append_array(track.validate())
	for pair: Array in [["win", win], ["lose", lose]]:
		var stinger: MusicTrackDef = pair[1]
		if stinger == null or stinger.loop:
			errors.append("music library: %s must be a one-shot stinger" % pair[0])
	if not (0.0 < engage_threshold and engage_threshold < combat_threshold and combat_threshold <= 1.0):
		errors.append("music library: need 0 < engage_threshold < combat_threshold <= 1")
	if level_stems.size() != 3:
		errors.append("music library: level_stems needs 3 entries (explore, engage, combat)")
	else:
		for i: int in range(1, 3):
			if level_stems[i] < level_stems[i - 1]:
				errors.append("music library: level_stems must not decrease")
	if level_of(explore_intensity) != Level.EXPLORE or level_of(engage_intensity) != Level.ENGAGE:
		errors.append("music library: explore/engage intensities do not map to their levels")
	if level_of(combat_intensity) != Level.COMBAT:
		errors.append("music library: combat_intensity does not map to combat")
	if combat_radius_m > engage_radius_m:
		errors.append("music library: combat_radius_m must not exceed engage_radius_m")
	return errors
