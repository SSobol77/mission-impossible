# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name SaveData
extends RefCounted
## Only the persistence envelope belongs here. Campaign rules belong to CampaignService.

const VERSION: int = 2

var campaign: Dictionary


func _init(state: Dictionary = {}) -> void:
	campaign = state.duplicate(true)


func encode() -> String:
	return JSON.stringify({"schema_version": VERSION, "campaign": campaign}, "", true, true)


static func migrate_v1_to_v2(document: Dictionary) -> Dictionary:
	# Version 1 stored campaign fields directly beside the version number.
	var state: Dictionary = document.duplicate(true)
	state.erase("schema_version")
	return {"schema_version": 2, "campaign": state}
