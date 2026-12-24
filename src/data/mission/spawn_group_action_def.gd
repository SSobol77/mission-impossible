# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Starts spawning the spawn group `group_id` (its own delay/interval apply).
class_name SpawnGroupActionDef
extends TriggerActionDef

@export var group_id: StringName = &""


func kind_name() -> String:
	return "SpawnGroup"


func referenced_groups() -> Array[StringName]:
	var out: Array[StringName] = []
	if group_id != &"":
		out.append(group_id)
	return out


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if group_id == &"":
		errors.append("SpawnGroup: group_id must not be empty")
	return errors
