# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Hangar stop at a friendly airfield (M7-05, the multi-stage finale; docs/05-campaign-missions.md §6).
##
## The player "lands" by staying alive in the LOW band inside `MissionDef.swap_area_marker` for
## `MissionDef.swap_land_s`; then a swap is available until the player leaves the area or climbs.
## `swap()` replaces the player's aircraft type in flight (`Aircraft.swap_definition`: full HP and
## loadout, same position and heading) with another allowed aircraft; after a swap the player has to
## leave the area before the next one. Gameplay state, ticked in `_physics_process` after the
## director; the hangar overlay (src/ui/mission/hangar_overlay.gd) only reads it and calls `swap()`.
class_name AircraftSwap
extends Node

## True when a swap can be chosen now (landed on the airfield), false again on take-off.
signal available_changed(available: bool)
## The player now flies `definition`.
signal swapped(definition: AircraftDef)

var mission: MissionDef
var world: MissionWorld
var player: Aircraft
## Optional: applies campaign upgrades to the chosen aircraft (same as the hangar before the mission).
var modifier: Callable = Callable()
## Which aircraft the player owns (same param as the hangar); null = every recommended aircraft.
var unlocks: AircraftUnlocks
## Seconds landed so far in the current stop.
var landed_s: float = 0.0
var available: bool = false
var swaps: int = 0

## True after a swap until the player has left the area.
var _used_stop: bool = false


func setup(p_mission: MissionDef, p_world: MissionWorld, p_player: Aircraft) -> void:
	mission = p_mission
	world = p_world
	player = p_player


func enabled() -> bool:
	return mission != null and mission.swap_area_marker != &""


## Aircraft the player owns other than the one flown now, recommended ones first (the overlay lists these).
func choices() -> Array[AircraftDef]:
	var out: Array[AircraftDef] = []
	if mission == null or player == null:
		return out
	for def: AircraftDef in mission.allowed_aircraft if unlocks == null else unlocks.selectable(mission):
		if def.id != player.definition.id:
			out.append(def)
	return out


func _physics_process(delta: float) -> void:
	tick(delta)


## One gameplay step (tests drive it directly).
func tick(delta: float) -> void:
	if not enabled() or world == null:
		return
	var inside: bool = world.area_contains(mission.swap_area_marker, world.player_ground_position())
	var landed: bool = inside and world.player_alive() and world.player_band() == AltitudeBand.Band.LOW
	if not inside:
		_used_stop = false
	if landed and not _used_stop:
		landed_s += delta
	else:
		landed_s = 0.0
	_set_available(landed and not _used_stop and landed_s >= mission.swap_land_s)


## Swaps to `definition` (one of `choices()`); false when no swap is available or it is not allowed.
func swap(definition: AircraftDef) -> bool:
	if not available or definition == null:
		return false
	var chosen: AircraftDef = null
	for def: AircraftDef in choices():
		if def.id == definition.id:
			chosen = def
	if chosen == null:
		return false
	if modifier.is_valid():
		chosen = modifier.call(chosen)
	player.swap_definition(chosen)
	player.raise_gear()
	swaps += 1
	_used_stop = true
	landed_s = 0.0
	_set_available(false)
	EventLog.record(&"mission", {"event": "aircraft_swap", "aircraft": String(chosen.id)})
	swapped.emit(chosen)
	return true


func _set_available(value: bool) -> void:
	if value == available:
		return
	available = value
	available_changed.emit(value)
