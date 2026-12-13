# SPDX-License-Identifier: GPL-2.0-only
## Static definition of one ground unit type (docs/04-aircraft-units.md §3). Lives in
## `content/units/*.tres`. Units: metres, seconds, degrees.
class_name GroundUnitDef
extends Resource

enum Kind { AA_GUN = 0, SAM = 1, RADAR = 2, TANK = 3, TRUCK = 4, STRUCTURE = 5 }

@export_group("Identity")
@export var id: StringName = &""
@export var name_key: StringName = &""
@export var kind: Kind = Kind.AA_GUN
@export var team: Team.Faction = Team.Faction.RED

@export_group("Durability")
@export_range(1, 100000) var max_hp: int = 80
@export_range(0, 100) var armor: int = 0
@export_range(0.5, 200.0, 0.1, "suffix:m") var collision_radius: float = 3.0

@export_group("Weapon")
## Content id of the WeaponDef in `content/weapons/`; empty for unarmed units.
@export var weapon_id: StringName = &""
## Turret yaw speed.
@export_range(0.0, 720.0, 1.0, "suffix:deg/s") var traverse_speed: float = 60.0
## The turret fires only while its yaw is within this angle of the aim solution.
@export_range(0.1, 45.0, 0.1, "suffix:deg") var fire_tolerance_deg: float = 4.0
## Random aim error half-angle per round, indexed by Difficulty.Level (Recruit, Pilot, Ace).
@export var aim_error_deg: PackedFloat32Array = PackedFloat32Array([6.0, 3.5, 1.5])
## Seconds before a newly acquired target is engaged.
@export_range(0.0, 10.0, 0.05, "suffix:s") var reaction_time: float = 0.6


func aim_error_for(level: Difficulty.Level) -> float:
	return aim_error_deg[level] if level < aim_error_deg.size() else aim_error_deg[aim_error_deg.size() - 1]


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"":
		errors.append("id must not be empty")
	if max_hp <= 0:
		errors.append("max_hp must be > 0 (got %d)" % max_hp)
	if armor < 0:
		errors.append("armor must be >= 0 (got %d)" % armor)
	if not (collision_radius > 0.0):
		errors.append("collision_radius must be > 0 (got %s)" % collision_radius)
	if weapon_id != &"":
		if not (traverse_speed > 0.0):
			errors.append("armed unit needs traverse_speed > 0")
		if aim_error_deg.size() != Difficulty.COUNT:
			errors.append("aim_error_deg needs %d entries (got %d)" % [Difficulty.COUNT, aim_error_deg.size()])
		for value: float in aim_error_deg:
			if value < 0.0 or value > 45.0:
				errors.append("aim_error_deg values must be within [0, 45] (got %s)" % value)
	if reaction_time < 0.0:
		errors.append("reaction_time must be >= 0")
	return errors
