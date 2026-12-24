# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One act of the campaign (docs/05-campaign-missions.md §1): number, title and biome line shown
## in the campaign map header, and the finale mission whose first completion completes the act
## (act-complete screen on the campaign map, M5-08).
class_name CampaignActDef
extends Resource

@export_range(1, 4) var number: int = 1
@export var title_key: StringName = &""
@export var subtitle_key: StringName = &""
## Mission id (a node of this act) that completes the act; empty while the act has no finale yet.
@export var finale: StringName = &""
