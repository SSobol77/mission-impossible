# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One loadout variant of an aircraft (M4-03 hangar): what the secondary hardpoints and the
## countermeasure dispenser carry. Applied with `AircraftDef.with_loadout(id)`; the primary weapon
## and the airframe never change. Values are balance and live in `content/loadouts/*.tres`.
class_name LoadoutDef
extends Resource

## Stable id, unique per aircraft (saves remember the last choice by id).
@export var id: StringName = &""
@export var name_key: StringName = &""
## WeaponDef id of the secondary weapon; empty = none.
@export var secondary_weapon_id: StringName = &""
@export_range(0, 64) var secondary_ammo: int = 0
## Flare charges for aircraft whose special ability is flares; -1 = keep the aircraft's value.
@export_range(-1, 64) var special_charges: int = -1


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"":
		errors.append("id must not be empty")
	if name_key == &"":
		errors.append("name_key must not be empty")
	if secondary_ammo < 0:
		errors.append("secondary_ammo must be >= 0 (got %d)" % secondary_ammo)
	if secondary_weapon_id == &"" and secondary_ammo > 0:
		errors.append("secondary_ammo > 0 without secondary_weapon_id")
	if special_charges < -1:
		errors.append("special_charges must be >= -1 (got %d)" % special_charges)
	return errors
