# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name EconomyCurve
extends RefCounted
## Campaign credit curve (M7-10, docs/05-campaign-missions.md §7). Models the credits a player has
## earned by the end of Act IV from first completions only (replays pay `replay_percent` and are a
## catch-up, not part of the curve) and compares them with the price of every upgrade:
## every track of every Blue airframe the campaign gives the player (tier 1 plus reward unlocks).
## Balance target (EconomyDef): all upgrades are affordable at `target_star_fraction` of the stars,
## and not affordable below it. Kills use `expected_kill_fraction` of each mission's Red units.


## Blue airframes with upgrades of their own: every tier-1 Blue aircraft plus every reward unlock. An aircraft
## that shares the upgrades of another one (AircraftDef.upgrade_family) costs nothing extra.
static func airframes(campaign: CampaignDef) -> PackedStringArray:
	var out: PackedStringArray = []
	for file: String in DirAccess.get_files_at("res://content/aircraft"):
		if not file.ends_with(".tres"):
			continue
		var def: AircraftDef = load("res://content/aircraft/" + file) as AircraftDef
		if def != null and def.team == Team.Faction.BLUE and def.tier <= 1 and not out.has(String(def.upgrade_id())):
			out.append(String(def.upgrade_id()))
	for node: CampaignMissionDef in campaign.missions:
		var mission: MissionDef = load(node.mission_path) as MissionDef
		if mission != null and mission.rewards != null:
			for id: StringName in mission.rewards.unlocks:
				if not out.has(String(id)):
					out.append(String(id))
	out.sort()
	return out


## Price of every level of every track of every airframe.
static func total_upgrade_cost(economy: EconomyDef, airframe_count: int) -> int:
	var per_airframe: int = 0
	for track: String in EconomyDef.TRACKS:
		for cost: int in economy.track_costs(track):
			per_airframe += cost
	return per_airframe * airframe_count


## Red units a mission spawns (kill opportunities).
static func red_units(mission: MissionDef) -> int:
	var count: int = 0
	for group: SpawnGroupDef in mission.spawn_groups:
		if group.team == Team.Faction.RED:
			count += group.count
	return count


## Per story mission up to `last_act`; side missions (M8-34) are extra money outside the curve:
## [base credits, credits for three stars, credits per kill × Red units].
static func mission_terms(campaign: CampaignDef, last_act: int = 4) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for node: CampaignMissionDef in campaign.missions:
		if node.act > last_act or node.optional:
			continue
		var mission: MissionDef = load(node.mission_path) as MissionDef
		if mission == null or mission.rewards == null:
			continue
		var r: RewardDef = mission.rewards
		out.append(Vector3(r.base_credits, r.per_star_credits * 3.0, r.per_kill_credits * red_units(mission)))
	return out


## Credits from first completions of every campaign mission up to and including `last_act`, with
## `star_fraction` of each mission's stars (fractional stars spread the same share over all missions)
## and `kill_fraction` of its Red units killed.
static func income(campaign: CampaignDef, star_fraction: float, kill_fraction: float, last_act: int = 4) -> float:
	return income_of(mission_terms(campaign, last_act), star_fraction, kill_fraction)


static func income_of(terms: Array[Vector3], star_fraction: float, kill_fraction: float) -> float:
	var total: float = 0.0
	for t: Vector3 in terms:
		total += t.x + t.y * clampf(star_fraction, 0.0, 1.0) + t.z * clampf(kill_fraction, 0.0, 1.0)
	return total


## Lowest star share (in steps of `step`) at which every upgrade is affordable by the end of Act IV;
## 2.0 when not even three stars everywhere pays for it.
static func break_even_star_fraction(campaign: CampaignDef, economy: EconomyDef, step: float = 0.01) -> float:
	var cost: float = total_upgrade_cost(economy, airframes(campaign).size())
	var terms: Array[Vector3] = mission_terms(campaign)
	var fraction: float = 0.0
	while fraction <= 1.0 + step * 0.5:
		if income_of(terms, fraction, economy.expected_kill_fraction) >= cost:
			return snappedf(fraction, step)
		fraction += step
	return 2.0
