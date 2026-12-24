# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Escort a spawn group to an area: completes when `min_survivors` of it reach `destination_marker`,
## fails when fewer than `min_survivors` remain.
class_name EscortUnitDef
extends ObjectiveDef

@export var escort_group: StringName = &""
@export var destination_marker: StringName = &""
@export_range(1, 50) var min_survivors: int = 1


func kind_name() -> String:
	return "EscortUnit"


func referenced_markers() -> Array[StringName]:
	var out: Array[StringName] = []
	if destination_marker != &"":
		out.append(destination_marker)
	return out


func referenced_groups() -> Array[StringName]:
	var out: Array[StringName] = []
	if escort_group != &"":
		out.append(escort_group)
	return out


func _validate_fields(errors: PackedStringArray) -> void:
	if escort_group == &"":
		errors.append(_error("escort_group must not be empty"))
	if destination_marker == &"":
		errors.append(_error("destination_marker must not be empty"))
	if min_survivors < 1:
		errors.append(_error("min_survivors must be >= 1"))
