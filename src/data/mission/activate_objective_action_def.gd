# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Moves objective `objective_id` from INACTIVE to ACTIVE (no effect in any other state).
class_name ActivateObjectiveActionDef
extends TriggerActionDef

@export var objective_id: StringName = &""


func kind_name() -> String:
	return "ActivateObjective"


func referenced_objectives() -> Array[StringName]:
	var out: Array[StringName] = []
	if objective_id != &"":
		out.append(objective_id)
	return out


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if objective_id == &"":
		errors.append("ActivateObjective: objective_id must not be empty")
	return errors
