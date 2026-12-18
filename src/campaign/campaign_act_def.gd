# SPDX-License-Identifier: GPL-2.0-only
## One act of the campaign (docs/05-campaign-missions.md §1): number, title and biome line shown
## in the campaign map header.
class_name CampaignActDef
extends Resource

@export_range(1, 4) var number: int = 1
@export var title_key: StringName = &""
@export var subtitle_key: StringName = &""
