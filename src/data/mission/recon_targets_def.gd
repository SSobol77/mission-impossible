# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Photograph map points: stay within `photo_range_m` of a target for `photo_time_s` (Scout camera).
class_name ReconTargetsDef
extends ObjectiveDef

@export var target_markers: Array[StringName] = []
@export_range(10.0, 2000.0, 5.0, "suffix:m") var photo_range_m: float = 250.0
@export_range(0.1, 30.0, 0.1, "suffix:s") var photo_time_s: float = 2.0
## The photo timer runs only while the player holds the recon camera (Scout special ability,
## `Aircraft.camera_active()`); false: being in range is enough (no camera needed).
@export var requires_camera: bool = true
## Aircraft without the recon camera carry a camera pod (M8-30): it records by itself in range, at this part
## of the scout's speed.
@export_range(0.05, 1.0, 0.05) var pod_rate: float = 0.75
## How many photos are needed; 0 = all targets.
@export_range(0, 50) var required: int = 0


func kind_name() -> String:
	return "ReconTargets"


func referenced_markers() -> Array[StringName]:
	return target_markers.duplicate()


func _validate_fields(errors: PackedStringArray) -> void:
	if target_markers.is_empty():
		errors.append(_error("needs at least one target marker"))
	if pod_rate <= 0.0:
		errors.append(_error("pod_rate must be > 0"))
	if required < 0 or required > target_markers.size():
		errors.append(_error("required must be within [0, %d]" % target_markers.size()))
	if not (photo_range_m > 0.0) or not (photo_time_s > 0.0):
		errors.append(_error("photo_range_m and photo_time_s must be > 0"))
