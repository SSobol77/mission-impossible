# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Ground battle objective (M4-09, CAS missions): `team` must own a capture point of the mission's
## `GroundBattle` for `hold_s` seconds without interruption. Losing the point (any other owner)
## restarts the count. Needs `MissionDef.ground_battle` and a CapturePoint3D marker on one of the
## mission's `ground_lanes`.
class_name HoldPointDef
extends ObjectiveDef

## `marker_id` of the CapturePoint3D in the map.
@export var capture_marker: StringName = &""
@export var team: Team.Faction = Team.Faction.BLUE
@export_range(1.0, 3600.0, 1.0, "suffix:s") var hold_s: float = 30.0


func kind_name() -> String:
	return "HoldPoint"


func referenced_markers() -> Array[StringName]:
	var out: Array[StringName] = []
	if capture_marker != &"":
		out.append(capture_marker)
	return out


func _validate_fields(errors: PackedStringArray) -> void:
	if capture_marker == &"":
		errors.append(_error("capture_marker must not be empty"))
	if team == Team.Faction.NEUTRAL:
		errors.append(_error("team must be Blue or Red"))
	if not (hold_s > 0.0):
		errors.append(_error("hold_s must be > 0"))
