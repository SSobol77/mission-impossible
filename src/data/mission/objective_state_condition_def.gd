# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## True when the objective `objective_id` is in `state`.
class_name ObjectiveStateConditionDef
extends TriggerConditionDef

@export var objective_id: StringName = &""
@export var state: ObjectiveDef.State = ObjectiveDef.State.COMPLETED


func kind_name() -> String:
	return "ObjectiveState"


func referenced_objectives() -> Array[StringName]:
	var out: Array[StringName] = []
	if objective_id != &"":
		out.append(objective_id)
	return out


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if objective_id == &"":
		errors.append("ObjectiveState: objective_id must not be empty")
	return errors
