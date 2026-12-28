# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Which drawn trees stand for the plants of a map (M8-77). Maps and woods name simple models; `MapWoods` shows a card
## of `assets/env/trees` for each of them, and a patch of forest becomes many single trees.
class_name TreeLook
extends RefCounted

## Order of the drawings in the atlas (tools/gen_trees.py).
enum Kind { OAK_A, OAK_B, BIRCH, POPLAR, SPRUCE_A, SPRUCE_B, PINE, DEAD, BUSH_A, BUSH_B, SCRUB, SAPLING }

const WOOD_LEAF: StringName = &"env_neu_wood_leaf"
const WOOD_CONIFER: StringName = &"env_neu_wood_conifer"
## Width of a patch of forest per metre of height, and how deep its foot was sunk (tools/gen_woods.gd).
const PATCH_WIDTH: float = 6.4
const PATCH_SINK: float = 0.12

## Model -> its height in metres and the kinds that take its place, one of them by chance.
const MODELS: Dictionary[StringName, Array] = {
	&"env_neu_border_oak": [8.2, Kind.OAK_A, Kind.OAK_B],
	&"env_neu_border_poplar": [13.0, Kind.POPLAR],
	&"env_neu_tree_poplar": [13.0, Kind.POPLAR],
	&"env_neu_border_orchard_tree": [4.4, Kind.SAPLING],
	&"env_neu_border_bush": [2.2, Kind.BUSH_A, Kind.BUSH_B],
	&"env_neu_iron_birch": [10.4, Kind.BIRCH],
	&"env_neu_iron_dead_tree": [7.6, Kind.DEAD],
	&"env_neu_ash_coastal_pine": [10.4, Kind.PINE],
	&"env_neu_ash_dune_grass": [1.5, Kind.SCRUB],
	&"env_neu_citadel_pine": [11.4, Kind.SPRUCE_A, Kind.SPRUCE_B],
	&"env_neu_citadel_snow_pine": [11.4, Kind.SPRUCE_A, Kind.SPRUCE_B],
	&"env_neu_tree_pack_tree_a": [1.0, Kind.OAK_A, Kind.OAK_B, Kind.BIRCH],
	&"env_neu_tree_pack_tree_b": [1.0, Kind.OAK_B, Kind.BIRCH, Kind.OAK_A],
	&"env_neu_tree_pack_pine_a": [1.0, Kind.PINE, Kind.SPRUCE_A],
	&"env_neu_tree_pack_pine_b": [1.0, Kind.SPRUCE_A, Kind.SPRUCE_B, Kind.PINE],
	&"env_neu_tree_pack_bush_a": [1.0, Kind.BUSH_A],
	&"env_neu_tree_pack_bush_b": [1.0, Kind.BUSH_B, Kind.SCRUB],
	&"env_neu_tree_pack_bush_flower": [1.0, Kind.BUSH_A, Kind.BUSH_B],
}
## What grows in a patch of forest; a kind that stands twice is twice as common.
const PATCHES: Dictionary[StringName, Array] = {
	WOOD_LEAF: [Kind.OAK_A, Kind.OAK_A, Kind.OAK_B, Kind.OAK_B, Kind.BIRCH, Kind.OAK_A, Kind.SAPLING],
	WOOD_CONIFER: [Kind.SPRUCE_A, Kind.SPRUCE_A, Kind.SPRUCE_B, Kind.SPRUCE_B, Kind.PINE, Kind.BIRCH, Kind.SPRUCE_A],
}
## Snow on the crowns (above 0) or dry leaves (below 0).
const FROST: Dictionary[StringName, float] = {
	&"env_neu_citadel_snow_pine": 0.95,
	&"env_neu_ash_dune_grass": -0.2,
}


## Name of a plant model without folder and extension; empty for a scene that is no plant.
static func plant_of(scene: PackedScene) -> StringName:
	if scene == null:
		return &""
	var stem: StringName = StringName(scene.resource_path.get_file().get_basename())
	return stem if MODELS.has(stem) else &""


static func is_low(kind: int) -> bool:
	return kind >= Kind.BUSH_A
