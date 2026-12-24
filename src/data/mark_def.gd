# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Scout "Mark" ability (docs/04-aircraft-units.md §1, M4-01): pressing the special input paints
## the hostile closest to the nose inside `cone_deg` and `range_m`. A marked unit takes
## `damage_multiplier` × damage from the marking team for `duration_s`; the ability then needs
## `cooldown_s` (counted from the press) before it can mark again.
## Values are balance and live in `content/abilities/*.tres`.
class_name MarkDef
extends Resource

## Stable content id, e.g. `mark_scout`.
@export var id: StringName = &""
@export_range(10.0, 5000.0, 10.0, "suffix:m") var range_m: float = 700.0
## Full cone angle around the nose (a target is eligible within ±cone_deg/2).
@export_range(1.0, 180.0, 0.5, "suffix:deg") var cone_deg: float = 30.0
@export_range(0.1, 120.0, 0.1, "suffix:s") var cooldown_s: float = 12.0
@export_range(0.1, 120.0, 0.1, "suffix:s") var duration_s: float = 10.0
## Multiplier on raw damage (before armour) from the marking team; 1.25 = +25 %.
@export_range(1.0, 5.0, 0.01) var damage_multiplier: float = 1.25
## Marks ground units too (scouts spot for CAS).
@export var marks_ground: bool = true


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"":
		errors.append("id must not be empty")
	if not (range_m > 0.0):
		errors.append("range_m must be > 0 (got %s)" % range_m)
	if not (cone_deg > 0.0 and cone_deg <= 360.0):
		errors.append("cone_deg must be within (0, 360] (got %s)" % cone_deg)
	if not (cooldown_s > 0.0) or not (duration_s > 0.0):
		errors.append("cooldown_s and duration_s must be > 0")
	if not (damage_multiplier >= 1.0):
		errors.append("damage_multiplier must be >= 1 (got %s)" % damage_multiplier)
	return errors
