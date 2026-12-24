# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## True once mission time reaches `after_s`.
class_name TimeConditionDef
extends TriggerConditionDef

@export_range(0.0, 3600.0, 0.5, "suffix:s") var after_s: float = 0.0


func kind_name() -> String:
	return "Time"


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if after_s < 0.0:
		errors.append("Time: after_s must be >= 0")
	return errors
