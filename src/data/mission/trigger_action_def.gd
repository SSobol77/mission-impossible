# SPDX-License-Identifier: GPL-2.0-only
## Base of trigger actions: spawn group, activate objective, show message, set weather.
@abstract class_name TriggerActionDef
extends Resource

@abstract func kind_name() -> String


func referenced_groups() -> Array[StringName]:
	return []


func referenced_objectives() -> Array[StringName]:
	return []


func validate() -> PackedStringArray:
	return PackedStringArray()
