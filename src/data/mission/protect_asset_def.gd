# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Keep units alive: map-placed assets (markers) and/or a spawn group. Fails as soon as fewer than
## `min_survivors` remain; completes after `duration_s` (0 = when the mission ends otherwise).
class_name ProtectAssetDef
extends ObjectiveDef

@export var asset_markers: Array[StringName] = []
@export var asset_group: StringName = &""
@export_range(1, 200) var min_survivors: int = 1
@export_range(0.0, 3600.0, 1.0, "suffix:s") var duration_s: float = 0.0


func kind_name() -> String:
	return "ProtectAsset"


func referenced_markers() -> Array[StringName]:
	return asset_markers.duplicate()


func referenced_groups() -> Array[StringName]:
	var out: Array[StringName] = []
	if asset_group != &"":
		out.append(asset_group)
	return out


func _validate_fields(errors: PackedStringArray) -> void:
	if asset_markers.is_empty() and asset_group == &"":
		errors.append(_error("needs asset_markers or asset_group"))
	if min_survivors < 1:
		errors.append(_error("min_survivors must be >= 1"))
	if asset_group == &"" and min_survivors > asset_markers.size():
		errors.append(_error("min_survivors %d exceeds %d assets" % [min_survivors, asset_markers.size()]))
	if duration_s < 0.0:
		errors.append(_error("duration_s must be >= 0"))
