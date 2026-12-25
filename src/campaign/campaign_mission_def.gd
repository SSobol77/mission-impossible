# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## A mission node on the campaign map (M5-04): which mission it opens, where it sits, which act it
## belongs to and which missions must be completed first.
class_name CampaignMissionDef
extends Resource

## Must equal the `MissionDef.id` of `mission_path` (the key of `CampaignState.stars`).
@export var id: StringName = &""
## res:// path of the mission resource; loaded only when the mission is opened.
@export_file("*.tres") var mission_path: String = ""
@export var title_key: StringName = &""
@export_range(1, 4) var act: int = 1
## Node position in map space (0..1, north up).
@export var position: Vector2 = Vector2(0.5, 0.5)
## Missions (ids) that must be completed (at least one star) before this one is available.
@export var requires: Array[StringName] = []
## Side mission (M8-34): the story, the acts and the next recommended mission do not wait for it.
@export var optional: bool = false
