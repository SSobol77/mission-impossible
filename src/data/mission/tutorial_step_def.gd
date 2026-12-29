# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One step of a TutorialDef: a prompt and the check that completes it (docs/05-campaign-missions.md,
## M3-08). Input checks read the player's ControlIntent (device independent); the prompt text
## adapts to the active device (`InputDevice.prompt`: `<prompt_key>_TOUCH|_PAD|_KEY` when present).
class_name TutorialStepDef
extends Resource

enum Check {
	## Hold the turn input left / right for `hold_s` seconds in total.
	STEER_LEFT = 0,
	STEER_RIGHT = 1,
	## Hold throttle up / down for `hold_s` seconds in total.
	THROTTLE_UP = 2,
	THROTTLE_DOWN = 3,
	## Be in `band` (after the transition) for `hold_s` seconds in total.
	REACH_BAND = 4,
	## Hold the primary fire input for `hold_s` seconds in total.
	FIRE_PRIMARY = 5,
	## Destroy `required` units of `target_group`; unless `any_band`, only kills made while the
	## player is in `band` count, and a target destroyed from another band is spawned again.
	DESTROY_GROUP = 6,
	## Fly a loop / a roll (either side) without the flight assistant; `hold_s` is not used.
	LOOP = 7,
	BARREL_ROLL = 8,
}

## Input magnitude that counts as "held" for the steer / throttle checks.
const INPUT_THRESHOLD: float = 0.5

@export var id: StringName = &""
@export var prompt_key: StringName = &""
@export var check: Check = Check.STEER_LEFT
@export_range(0.0, 60.0, 0.1, "suffix:s") var hold_s: float = 1.0
@export var any_band: bool = true
@export var band: AltitudeBand.Band = AltitudeBand.Band.MID
@export var target_group: StringName = &""
@export_range(1, 50) var required: int = 1
## Spawn group started when the step begins (e.g. the target drone); empty = none.
@export var spawn_group: StringName = &""


## True when `intent` holds the input this step asks for (input checks only).
func input_held(intent: ControlIntent) -> bool:
	var held: bool = false
	match check:
		Check.STEER_LEFT:
			held = intent.steer.x <= -INPUT_THRESHOLD
		Check.STEER_RIGHT:
			held = intent.steer.x >= INPUT_THRESHOLD
		Check.THROTTLE_UP:
			held = intent.steer.y >= INPUT_THRESHOLD
		Check.THROTTLE_DOWN:
			held = intent.steer.y <= -INPUT_THRESHOLD
		Check.FIRE_PRIMARY:
			held = intent.fire_primary
	return held


## Figures are flown by the pilot alone, everything else in the training with the assistant.
func is_figure() -> bool:
	return check == Check.LOOP or check == Check.BARREL_ROLL


func referenced_groups() -> Array[StringName]:
	var out: Array[StringName] = []
	for group: StringName in [target_group, spawn_group]:
		if group != &"" and not out.has(group):
			out.append(group)
	return out


## Field checks; `label` prefixes every message.
func validate(label: String) -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var me: String = "%s step '%s'" % [label, id]
	if id == &"":
		errors.append("%s: id must not be empty" % me)
	if prompt_key == &"":
		errors.append("%s: prompt_key must not be empty" % me)
	if hold_s < 0.0:
		errors.append("%s: hold_s must be >= 0" % me)
	if check == Check.DESTROY_GROUP and target_group == &"":
		errors.append("%s: DESTROY_GROUP needs target_group" % me)
	var is_held: bool = check <= Check.THROTTLE_DOWN or check == Check.FIRE_PRIMARY
	if is_held and hold_s <= 0.0:
		errors.append("%s: input checks need hold_s > 0" % me)
	return errors
