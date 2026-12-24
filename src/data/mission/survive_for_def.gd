# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Stay alive (with reserve lives) for `duration_s` after activation.
class_name SurviveForDef
extends ObjectiveDef

@export_range(1.0, 3600.0, 1.0, "suffix:s") var duration_s: float = 120.0
## true: losing any aircraft fails it; false: only running out of lives does.
@export var no_losses: bool = false


func kind_name() -> String:
	return "SurviveFor"


func _validate_fields(errors: PackedStringArray) -> void:
	if not (duration_s > 0.0):
		errors.append(_error("duration_s must be > 0"))
