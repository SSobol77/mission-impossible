# SPDX-License-Identifier: GPL-2.0-only
## Destroy units: map-placed targets (by marker id) and/or every unit of a spawn group.
class_name DestroyTargetsDef
extends ObjectiveDef

## Markers of map-placed target units (structures, AA sites, bridge).
@export var target_markers: Array[StringName] = []
## Spawn group whose units are targets (e.g. bombers to intercept); empty = none.
@export var target_group: StringName = &""
## How many targets must die; 0 = all of them.
@export_range(0, 200) var required: int = 0
## Interception: the objective fails once `fail_count` units of `target_group` have reached this
## area (e.g. bombers over the town), whether shot down later or not. Empty / 0 = never fails.
@export var fail_area_marker: StringName = &""
@export_range(0, 200) var fail_count: int = 0


func kind_name() -> String:
	return "DestroyTargets"


func referenced_markers() -> Array[StringName]:
	var out: Array[StringName] = target_markers.duplicate()
	if fail_area_marker != &"":
		out.append(fail_area_marker)
	return out


func referenced_groups() -> Array[StringName]:
	var out: Array[StringName] = []
	if target_group != &"":
		out.append(target_group)
	return out


func _validate_fields(errors: PackedStringArray) -> void:
	if target_markers.is_empty() and target_group == &"":
		errors.append(_error("needs target_markers or target_group"))
	if required < 0:
		errors.append(_error("required must be >= 0"))
	if target_group == &"" and required > target_markers.size():
		errors.append(_error("required %d exceeds %d target markers" % [required, target_markers.size()]))
	if fail_area_marker != &"" and (target_group == &"" or fail_count <= 0):
		errors.append(_error("fail_area_marker needs target_group and fail_count > 0"))
