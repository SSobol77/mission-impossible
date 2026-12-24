# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name CinematicSchedule
extends RefCounted
## When the campaign cinematics play (M7-11, docs/assets/12-vfx-animation-video.md §6):
## - a new campaign (no mission completed) opens with VID-INTRO, then VID-ACT1;
## - the campaign map plays the intro of the current act once (VID-ACT2..4 after an act outro);
## - closing the act-complete screen plays the act outro (VID-ACT-END-n), and after the last act
##   also VID-FINALE before the credits.
## Each plays once per save slot (`CampaignState.cinematics`) and can be replayed from the map.
## VID-TRAILER is not part of the campaign: it is captured for the stores (tools/capture_trailer.sh).

const DIR: String = "res://content/cinematics"
const INTRO: StringName = &"intro"
const FINALE: StringName = &"finale"
const TRAILER: StringName = &"trailer"
const ACTS: int = 4


static func path(id: StringName) -> String:
	return "%s/%s.tres" % [DIR, id]


static func act_intro(act: int) -> StringName:
	return StringName("act_%d" % act)


static func act_outro(act: int) -> StringName:
	return StringName("act_end_%d" % act)


## Campaign cinematics in story order (the replay list follows it).
static func story_order() -> Array[StringName]:
	var out: Array[StringName] = [INTRO]
	for act: int in range(1, ACTS + 1):
		out.append(act_intro(act))
		out.append(act_outro(act))
	out.append(FINALE)
	return out


static func seen(state: CampaignState, id: StringName) -> bool:
	return state.cinematics.has(String(id))


## Cinematics to play when the campaign map opens (not yet seen, in order); empty when none.
static func on_map(campaign: CampaignDef, state: CampaignState) -> Array[StringName]:
	var out: Array[StringName] = []
	if state.stars.is_empty() and not seen(state, INTRO):
		out.append(INTRO)
	var act: int = campaign.current_act(state)
	var intro: StringName = act_intro(act)
	# When an act was just finished the map shows the act-complete screen first and its outro then
	# returns here, so the next act's intro follows the outro.
	if not seen(state, intro):
		out.append(intro)
	return out


## Cinematics after the act-complete screen of `act` (outro, plus the finale after the last act).
static func after_act(campaign: CampaignDef, act: int) -> Array[StringName]:
	var out: Array[StringName] = [act_outro(act)]
	if campaign.act(act + 1) == null:
		out.append(FINALE)
	return out


## Seen cinematics in story order (the replay list on the campaign map).
static func replayable(state: CampaignState) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in story_order():
		if seen(state, id):
			out.append(id)
	return out
