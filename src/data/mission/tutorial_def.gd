# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Step-by-step training objective (M3-08 tutorial): steps run in order, each shown as a prompt and
## completed by its check (TutorialStepDef). Progress is steps done of `steps.size()`; the objective
## completes after the last step. A step may start a spawn group (its target) when it begins.
class_name TutorialDef
extends ObjectiveDef

@export var steps: Array[TutorialStepDef] = []
## Pause after a completed step before the next prompt (feedback time).
@export_range(0.0, 10.0, 0.1, "suffix:s") var step_gap_s: float = 1.0


func kind_name() -> String:
	return "Tutorial"


func referenced_groups() -> Array[StringName]:
	var out: Array[StringName] = []
	for step: TutorialStepDef in steps:
		if step == null:
			continue
		for group: StringName in step.referenced_groups():
			if not out.has(group):
				out.append(group)
	return out


func _validate_fields(errors: PackedStringArray) -> void:
	if steps.is_empty():
		errors.append(_error("needs at least one step"))
	var ids: Dictionary[StringName, bool] = {}
	for i: int in steps.size():
		var step: TutorialStepDef = steps[i]
		if step == null:
			errors.append(_error("step %d is null" % i))
			continue
		if ids.has(step.id):
			errors.append(_error("duplicate step id '%s'" % step.id))
		ids[step.id] = true
		errors.append_array(step.validate("%s '%s'" % [kind_name(), id]))
	if step_gap_s < 0.0:
		errors.append(_error("step_gap_s must be >= 0"))
