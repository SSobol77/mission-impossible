# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Condition(s) → actions (docs/03-architecture.md §4.4). Fires when its conditions hold (all, or any
## with `require_all = false`), at most `max_fires` times; after firing it re-arms only once the
## conditions have been false for a tick (edge-triggered), so a held condition fires once.
class_name TriggerDef
extends Resource

@export var id: StringName = &""
@export var enabled_at_start: bool = true
@export var conditions: Array[TriggerConditionDef] = []
@export var require_all: bool = true
@export var actions: Array[TriggerActionDef] = []
@export_range(1, 100) var max_fires: int = 1


func referenced_markers() -> Array[StringName]:
	var out: Array[StringName] = []
	for condition: TriggerConditionDef in conditions:
		if condition != null:
			out.append_array(condition.referenced_markers())
	return out


func referenced_groups() -> Array[StringName]:
	var out: Array[StringName] = []
	for condition: TriggerConditionDef in conditions:
		if condition != null:
			out.append_array(condition.referenced_groups())
	for action: TriggerActionDef in actions:
		if action != null:
			out.append_array(action.referenced_groups())
	return out


func referenced_objectives() -> Array[StringName]:
	var out: Array[StringName] = []
	for condition: TriggerConditionDef in conditions:
		if condition != null:
			out.append_array(condition.referenced_objectives())
	for action: TriggerActionDef in actions:
		if action != null:
			out.append_array(action.referenced_objectives())
	return out


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var label: String = "trigger '%s'" % id
	if id == &"":
		errors.append("trigger: id must not be empty")
	if conditions.is_empty():
		errors.append("%s: needs at least one condition" % label)
	if actions.is_empty():
		errors.append("%s: needs at least one action" % label)
	if max_fires < 1:
		errors.append("%s: max_fires must be >= 1" % label)
	for condition: TriggerConditionDef in conditions:
		if condition == null:
			errors.append("%s: empty condition slot" % label)
			continue
		for e: String in condition.validate():
			errors.append("%s: %s" % [label, e])
	for action: TriggerActionDef in actions:
		if action == null:
			errors.append("%s: empty action slot" % label)
			continue
		for e: String in action.validate():
			errors.append("%s: %s" % [label, e])
	return errors
