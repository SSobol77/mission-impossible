# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Calibration of one kind of control device for the segment physics (M8-83, docs/17-flight-physics.md §5). Lives in
## `content/input/*.tres`. `x` = pitch, `y` = roll, `z` = yaw.
##
##   z = sgn(u) max(0, (|u| - d) / (1 - d)),  out = (1 - e) z + e z³
class_name StickCurveDef
extends Resource

## Share of the way around the middle that counts as rest.
@export var dead_zone: Vector3 = Vector3(0.02, 0.02, 0.04)
## 0 = straight, 1 = cubic: soft around the middle, full travel at the end.
@export var expo: Vector3 = Vector3(0.4, 0.25, 0.5)
## Response time of the filter against jitter, s.
@export var filter_s: Vector3 = Vector3(0.025, 0.02, 0.035)


static func shape(raw: float, zone: float, soft: float) -> float:
	var z: float = signf(raw) * maxf((minf(absf(raw), 1.0) - zone) / (1.0 - zone), 0.0)
	return (1.0 - soft) * z + soft * z * z * z


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	for axis: int in 3:
		if not (dead_zone[axis] >= 0.0 and dead_zone[axis] < 0.9):
			errors.append("dead_zone must be within [0, 0.9) (got %s)" % dead_zone)
		if not (expo[axis] >= 0.0 and expo[axis] <= 1.0):
			errors.append("expo must be within [0, 1] (got %s)" % expo)
		if not (filter_s[axis] >= 0.0 and filter_s[axis] <= 1.0):
			errors.append("filter_s must be within [0, 1] (got %s)" % filter_s)
	return errors
