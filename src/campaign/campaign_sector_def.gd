# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One of the campaign map's sectors (docs/05-campaign-missions.md §1, M5-04): a polygon in the map's
## normalised space (x and y in 0..1, north up) with its owner at the start of the campaign.
## Missions flip sectors to Blue through `RewardDef.sectors_flipped` (`CampaignState.sectors`).
class_name CampaignSectorDef
extends Resource

@export var id: StringName = &""
@export var name_key: StringName = &""
## Corners in map space (0..1), in drawing order. Neighbours share corner points exactly.
@export var polygon: PackedVector2Array = PackedVector2Array()
@export var initial_owner: Team.Faction = Team.Faction.RED


func centre() -> Vector2:
	var sum: Vector2 = Vector2.ZERO
	for point: Vector2 in polygon:
		sum += point
	return sum / maxf(float(polygon.size()), 1.0)


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"":
		errors.append("sector: id must not be empty")
	if polygon.size() < 3:
		errors.append("sector %s: polygon needs at least 3 points" % id)
	for point: Vector2 in polygon:
		if point.x < 0.0 or point.x > 1.0 or point.y < 0.0 or point.y > 1.0:
			errors.append("sector %s: point %s outside the map (0..1)" % [id, point])
			break
	if initial_owner != Team.Faction.BLUE and initial_owner != Team.Faction.RED:
		errors.append("sector %s: initial owner must be BLUE or RED" % id)
	return errors
