# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Static, unarmed structure (fuel tank, depot building, bridge section; docs/04-aircraft-units.md §3):
## a ground site that only takes damage. Its scene is shared by every structure type: `GroundSite`
## builds the intact and the destroyed state from the definition into the `Model` and `Rubble` pivots.
class_name StructureSite
extends GroundSite

const GROUP: StringName = &"structures"


func _configure() -> void:
	add_to_group(GROUP)
