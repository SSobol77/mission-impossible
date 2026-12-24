# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Outcome of one mission run (docs/03-architecture.md §4.4) → results screen and CampaignState.
##
## Stars (docs/01-game-design.md): 0 on failure; on success 1★ for the primary, +1★ when every
## secondary objective is completed (also when the mission has none), +1★ for the bonus.
## Credits: `RewardDef.credits_for(stars, kills)` on success; on failure only the kill credits.
class_name MissionResult
extends RefCounted

enum Outcome { SUCCESS = 0, FAILURE = 1 }
enum Reason { PRIMARY_COMPLETED = 0, PRIMARY_FAILED = 1, OUT_OF_LIVES = 2, TIME_LIMIT = 3, ABORTED = 4 }

var mission_id: StringName = &""
var outcome: Outcome = Outcome.FAILURE
var reason: Reason = Reason.ABORTED
var stars: int = 0
var kills: int = 0
var time_s: float = 0.0
var credits: int = 0
## Gross rewards stay in replay logs. A negative value means no campaign transaction.
var campaign_credits: int = -1
var campaign_error: Error = OK
## Objective id -> final ObjectiveDef.State.
var objective_states: Dictionary[StringName, ObjectiveDef.State] = {}
## Human-readable star reasons for the results screen (translation keys come with M3-07).
var star_reasons: PackedStringArray = PackedStringArray()


func succeeded() -> bool:
	return outcome == Outcome.SUCCESS


static func compute_stars(success: bool, secondaries_total: int, secondaries_done: int, bonus_done: bool) -> int:
	if not success:
		return 0
	var stars_earned: int = 1
	if secondaries_done >= secondaries_total:
		stars_earned += 1
	if bonus_done:
		stars_earned += 1
	return stars_earned


static func reason_name(value: Reason) -> String:
	return ["primary_completed", "primary_failed", "out_of_lives", "time_limit", "aborted"][value]


func to_dict() -> Dictionary:
	var states: Dictionary = {}
	for objective_id: StringName in objective_states:
		states[String(objective_id)] = ObjectiveDef.state_name(objective_states[objective_id])
	return {
		"mission": String(mission_id),
		"outcome": "success" if succeeded() else "failure",
		"reason": reason_name(reason),
		"stars": stars,
		"kills": kills,
		"time_s": snappedf(time_s, 0.01),
		"credits": credits,
		"objectives": states,
	}
