# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Fly the player aircraft into an area marker, optionally in a given altitude band.
class_name ReachAreaDef
extends ObjectiveDef

@export var area_marker: StringName = &""
## Required band; `any_band` ignores it.
@export var any_band: bool = true
@export var band: AltitudeBand.Band = AltitudeBand.Band.MID


func kind_name() -> String:
	return "ReachArea"


func referenced_markers() -> Array[StringName]:
	var out: Array[StringName] = []
	if area_marker != &"":
		out.append(area_marker)
	return out


func _validate_fields(errors: PackedStringArray) -> void:
	if area_marker == &"":
		errors.append(_error("area_marker must not be empty"))
