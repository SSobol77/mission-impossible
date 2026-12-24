# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Base of trigger conditions (docs/03-architecture.md §4.4): time, area enter, objective state,
## unit count. Data only; the MissionDirector evaluates them once per tick (M3-03).
@abstract class_name TriggerConditionDef
extends Resource

@abstract func kind_name() -> String


func referenced_markers() -> Array[StringName]:
	return []


func referenced_groups() -> Array[StringName]:
	return []


func referenced_objectives() -> Array[StringName]:
	return []


func validate() -> PackedStringArray:
	return PackedStringArray()
