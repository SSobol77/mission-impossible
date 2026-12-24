# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission music intensity (M7-06; docs/assets/13-audio.md §3 table).
##
## - combat: the player is locked by an aircraft or SAM, a missile is incoming, the player took damage
##   within `under_fire_hold_s`, or a living enemy is within `combat_radius_m`;
## - engage: a living enemy within `engage_radius_m`, or less than `urgency_time_s` mission time left;
## - explore: otherwise.
## Rising levels apply at once; a lower level must persist for `release_hold_s` (no flapping when a
## fighter weaves in and out of range). The music director snaps the result to the next bar line.
## Reads gameplay state only; owned and updated by the MissionController from `_process`.
class_name MusicIntensity
extends RefCounted


## Snapshot of what the rules look at (static evaluation, unit-testable).
class Inputs:
	extends RefCounted
	var nearest_enemy_m: float = INF
	var locks: int = 0
	var sam_locks: int = 0
	var incoming_missiles: int = 0
	var since_damage_s: float = INF
	var time_left_s: float = INF
	var player_alive: bool = true


var library: MusicLibraryDef
var level: MusicLibraryDef.Level = MusicLibraryDef.Level.EXPLORE
var _lower_for: float = 0.0
var _since_damage: float = INF


func _init(p_library: MusicLibraryDef) -> void:
	library = p_library


## Level the rules give for `inputs`, without hysteresis.
static func raw_level(lib: MusicLibraryDef, inputs: Inputs) -> MusicLibraryDef.Level:
	if not inputs.player_alive:
		return MusicLibraryDef.Level.EXPLORE
	if inputs.locks > 0 or inputs.sam_locks > 0 or inputs.incoming_missiles > 0:
		return MusicLibraryDef.Level.COMBAT
	if inputs.since_damage_s <= lib.under_fire_hold_s or inputs.nearest_enemy_m <= lib.combat_radius_m:
		return MusicLibraryDef.Level.COMBAT
	if inputs.nearest_enemy_m <= lib.engage_radius_m or inputs.time_left_s <= lib.urgency_time_s:
		return MusicLibraryDef.Level.ENGAGE
	return MusicLibraryDef.Level.EXPLORE


## Call when the player takes damage.
func notify_damage() -> void:
	_since_damage = 0.0


## Advances by `delta` and returns the intensity (0..1) for `MusicDirector.set_intensity`.
func update(delta: float, inputs: Inputs) -> float:
	_since_damage += delta
	inputs.since_damage_s = minf(inputs.since_damage_s, _since_damage)
	var wanted: MusicLibraryDef.Level = raw_level(library, inputs)
	if wanted >= level:
		level = wanted
		_lower_for = 0.0
	else:
		_lower_for += delta
		if _lower_for >= library.release_hold_s:
			level = wanted
			_lower_for = 0.0
	return intensity_of(level)


func intensity_of(for_level: MusicLibraryDef.Level) -> float:
	match for_level:
		MusicLibraryDef.Level.COMBAT:
			return library.combat_intensity
		MusicLibraryDef.Level.ENGAGE:
			return library.engage_intensity
	return library.explore_intensity
