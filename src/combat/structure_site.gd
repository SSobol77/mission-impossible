# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Static, unarmed structure (fuel tank, depot building, bridge section; docs/04-aircraft-units.md §3):
## a ground site that only takes damage. Its scene is shared by every structure type: the intact
## `GroundUnitDef.model` and the destroyed `GroundUnitDef.rubble_model` are instantiated once into the
## `Model` and `Rubble` pivots when the site is created (before pooling, never during combat).
class_name StructureSite
extends GroundSite

const GROUP: StringName = &"structures"


func _configure() -> void:
	add_to_group(GROUP)
	if definition.model != null and _model.get_child_count() == 0:
		_model.add_child(definition.model.instantiate())
	if definition.rubble_model != null and _rubble.get_child_count() == 0:
		_rubble.add_child(definition.rubble_model.instantiate())
