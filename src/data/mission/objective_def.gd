# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Base of the polymorphic mission objectives (docs/05-campaign-missions.md §4,
## docs/03-architecture.md §4.4). Data only: the runtime state machine
## INACTIVE → ACTIVE → COMPLETED | FAILED lives in the MissionDirector (M3-03).
## Subclasses: DestroyTargetsDef, ReconTargetsDef, ProtectAssetDef, SurviveForDef, ReachAreaDef,
## EscortUnitDef, HoldPointDef. Map references are marker ids (`marker_id` of the map's markers, M3-02) and spawn
## group ids of the same MissionDef.
@abstract class_name ObjectiveDef
extends Resource

## Primary decides success (1★); all secondaries give 2★; the bonus gives 3★. STAGE (M7-05): a
## required step of a multi-stage mission before the primary (finale): it gives no star, and the
## mission fails when a stage fails. Triggers chain the stages (ObjectiveStateCondition →
## ActivateObjectiveAction).
enum Role { PRIMARY = 0, SECONDARY = 1, BONUS = 2, STAGE = 3 }
## Runtime states, shared by the director and trigger conditions. Transitions are one-way.
enum State { INACTIVE = 0, ACTIVE = 1, COMPLETED = 2, FAILED = 3 }

@export var id: StringName = &""
@export var role: Role = Role.PRIMARY
@export var title_key: StringName = &""
## Active from mission start; otherwise a trigger action activates it.
@export var active_at_start: bool = true
## Hidden in the HUD tracker until active (surprise secondaries).
@export var hidden_until_active: bool = false
## Fails when not completed within this time after activation; 0 = no limit.
@export_range(0.0, 3600.0, 1.0, "suffix:s") var time_limit_s: float = 0.0

## Short type name for logs, HUD debug and validation messages.
@abstract func kind_name() -> String


## Marker ids this objective needs in the map scene (rule 2).
func referenced_markers() -> Array[StringName]:
	return []


## Spawn group ids this objective needs in the MissionDef (rule 3).
func referenced_groups() -> Array[StringName]:
	return []


## Field checks of this objective alone; MissionDef adds cross-reference checks.
func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"":
		errors.append("%s: id must not be empty" % kind_name())
	if title_key == &"":
		errors.append("%s '%s': title_key must not be empty" % [kind_name(), id])
	if time_limit_s < 0.0:
		errors.append("%s '%s': time_limit_s must be >= 0" % [kind_name(), id])
	_validate_fields(errors)
	return errors


## Subclass hook: append "<kind> '<id>': message" entries.
func _validate_fields(_errors: PackedStringArray) -> void:
	pass


func _error(message: String) -> String:
	return "%s '%s': %s" % [kind_name(), id, message]


static func role_name(value: Role) -> String:
	return ["primary", "secondary", "bonus", "stage"][value]


static func state_name(value: State) -> String:
	return ["inactive", "active", "completed", "failed"][value]
