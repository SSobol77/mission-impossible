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


func kind_name() -> String:
	return "DestroyTargets"


func referenced_markers() -> Array[StringName]:
	return target_markers.duplicate()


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
