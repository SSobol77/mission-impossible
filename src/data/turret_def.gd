# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One automatic gun turret of an aircraft (M8-53): which gun, where it looks and how far it turns.
## Its place on the airframe is `ArmsLayoutDef.turret_points` with the same index.
class_name TurretDef
extends Resource

@export var id: StringName = &""
@export var weapon_id: StringName = &"turret_mg"
## Middle of the arc, clockwise from the nose: 0 = ahead, 180 = behind.
@export_range(0.0, 360.0, 1.0, "suffix:deg") var facing_deg: float = 180.0
## Full arc around `facing_deg`; 360 = all directions.
@export_range(1.0, 360.0, 1.0, "suffix:deg") var arc_deg: float = 120.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"" or weapon_id == &"":
		errors.append("id and weapon_id must not be empty")
	if not (arc_deg > 0.0 and arc_deg <= 360.0):
		errors.append("arc_deg must be within (0, 360] (got %s)" % arc_deg)
	return errors
