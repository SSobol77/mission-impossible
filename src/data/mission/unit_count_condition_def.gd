# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Compares the number of living units of a team (optionally of one spawn group) with `count`.
class_name UnitCountConditionDef
extends TriggerConditionDef

enum Compare { AT_MOST = 0, AT_LEAST = 1, EXACTLY = 2 }

@export var team: Team.Faction = Team.Faction.RED
## Spawn group to count; empty = every unit of `team`.
@export var group_id: StringName = &""
@export var compare: Compare = Compare.AT_MOST
@export_range(0, 500) var count: int = 0


func kind_name() -> String:
	return "UnitCount"


func referenced_groups() -> Array[StringName]:
	var out: Array[StringName] = []
	if group_id != &"":
		out.append(group_id)
	return out


## Pure comparison, shared by the director and tests.
func holds(living: int) -> bool:
	match compare:
		Compare.AT_MOST:
			return living <= count
		Compare.AT_LEAST:
			return living >= count
		_:
			return living == count


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if count < 0:
		errors.append("UnitCount: count must be >= 0")
	return errors
