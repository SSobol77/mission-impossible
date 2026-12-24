# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## True while (or once) a unit of `who` is inside the area marker.
class_name AreaEnterConditionDef
extends TriggerConditionDef

enum Who { PLAYER = 0, BLUE = 1, RED = 2, ANY = 3 }

@export var area_marker: StringName = &""
@export var who: Who = Who.PLAYER


func kind_name() -> String:
	return "AreaEnter"


func referenced_markers() -> Array[StringName]:
	var out: Array[StringName] = []
	if area_marker != &"":
		out.append(area_marker)
	return out


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if area_marker == &"":
		errors.append("AreaEnter: area_marker must not be empty")
	return errors
