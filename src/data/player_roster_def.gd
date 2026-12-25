# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Every aircraft the player can own, in hangar order (M8-30). A mission recommends some of them
## (`MissionDef.allowed_aircraft`); the player may fly any aircraft of the roster that is unlocked.
class_name PlayerRosterDef
extends Resource

@export var aircraft: Array[AircraftDef] = []


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if aircraft.is_empty():
		errors.append("aircraft must not be empty")
	var ids: Dictionary[StringName, bool] = {}
	for def: AircraftDef in aircraft:
		if def == null:
			errors.append("aircraft has an empty slot")
			continue
		if def.team != Team.Faction.BLUE:
			errors.append("aircraft '%s' is not Blue" % def.id)
		if ids.has(def.id):
			errors.append("aircraft '%s' is listed twice" % def.id)
		ids[def.id] = true
	return errors
