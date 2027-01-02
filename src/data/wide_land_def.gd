# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## How the land around a map is generated in the slim version (M8-96, docs/18-wide-land.md): one file per biome in
## `content/terrain/<biome>.tres`. The same definition always gives the same land.
class_name WideLandDef
extends Resource

const PATH: String = "res://content/terrain/%s.tres"

@export var id: StringName = &""
@export var land_seed: int = 1
## Heights of the outer part of the authored terrain, 50 m apart (tools/gen_wide_rim.gd). The new land starts at its
## border, so both meet without a step.
@export var rim: TerrainFloorDef

@export_group("Relief")
@export_range(-50.0, 300.0, 1.0, "suffix:m") var base_height: float = 12.0
@export_range(0.0, 300.0, 1.0, "suffix:m") var hill_height: float = 50.0
@export_range(200.0, 10000.0, 10.0, "suffix:m") var hill_width: float = 1900.0
@export_range(0.0, 1500.0, 5.0, "suffix:m") var mountain_height: float = 420.0
@export_range(500.0, 20000.0, 50.0, "suffix:m") var mountain_width: float = 5200.0
## Share of the land that is mountains, about.
@export_range(0.0, 1.0, 0.01) var mountain_share: float = 0.35

@export_group("Water")
## Rivers run side by side, this far apart; 0 = none.
@export_range(0.0, 40000.0, 100.0, "suffix:m") var river_spacing: float = 9500.0
## True: the rivers run along X, false: along Z.
@export var river_along_x: bool = false
## River number 0 is the one of the authored map (the river valley of Border Skies).
@export var has_map_river: bool = false
## Where a canal leaves the authored map eastwards, and its water level there; it runs on to the first river.
## Zero = none.
@export var canal_end: Vector2 = Vector2.ZERO
@export_range(-20.0, 100.0, 0.5, "suffix:m") var canal_level: float = 0.0
@export_range(-20.0, 100.0, 0.5, "suffix:m") var river_level: float = -1.0
@export_range(10.0, 200.0, 1.0, "suffix:m") var river_half_width: float = 52.0
## The sea lies west of the coast line of the Ash Coast.
@export var has_sea: bool = false
## Open basins in the mountains, each with a camp in the middle: x, z, radius. They let a road out of the authored map.
@export var basins: PackedVector3Array = PackedVector3Array()

@export_group("Places")
## Shares of the kinds of `WidePlaces.Kind`, in that order; what is missing to 1 stays empty land.
@export var place_shares: PackedFloat32Array = PackedFloat32Array([0.34, 0.1, 0.16, 0.12, 0.18, 0.05])
@export var houses: Array[PackedScene] = []
@export var yards: Array[PackedScene] = []
@export var landmarks: Array[PackedScene] = []
@export var camp: Array[PackedScene] = []
@export var bridge: PackedScene
## Height of the road deck of `bridge` above its origin, and how far it is turned to run along X.
@export_range(-20.0, 60.0, 0.1, "suffix:m") var bridge_deck: float = 0.0
@export_range(-180.0, 180.0, 1.0, "suffix:deg") var bridge_turn: float = 0.0
## Where roads of the authored map leave it.
@export var road_ends: PackedVector2Array = PackedVector2Array()
@export var rail_ends: PackedVector2Array = PackedVector2Array()
## Roads, railways and bridges of the land, planned by tools/gen_wide_roads.gd.
@export var roads: WideRoadsDef

@export_group("Look")
@export var picture: Texture2D
@export_range(100.0, 20000.0, 10.0, "suffix:m") var picture_width: float = 3200.0
@export_range(0.0, 1.0, 0.01) var wood_share: float = 0.3
## Kinds of trees (`TreeLook.Kind`); a kind that stands twice is twice as common.
@export var trees: PackedInt32Array = PackedInt32Array([0, 0, 1, 2])
## Grass on slopes and high ground, where the picture with its fields would look wrong.
@export var meadow_color: Color = Color(0.29, 0.38, 0.17)
@export var canopy_color: Color = Color(0.15, 0.225, 0.1)
@export var rock_color: Color = Color(0.36, 0.34, 0.31)
@export var water_color: Color = Color(0.10, 0.24, 0.31)
## Colour of the water where it leaves the authored map.
@export var map_water_color: Color = Color(0.01, 0.05, 0.06)
@export var road_color: Color = Color(0.47, 0.41, 0.31)
@export_range(0.0, 3000.0, 5.0, "suffix:m") var snow_height: float = 380.0


static func of_biome(biome: String) -> WideLandDef:
	var path: String = PATH % biome
	return load(path) as WideLandDef if ResourceLoader.exists(path) else null


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"":
		errors.append("id must not be empty")
	if rim == null:
		errors.append("rim is required")
	else:
		errors.append_array(rim.validate())
	if picture == null or houses.is_empty() or camp.is_empty() or trees.is_empty():
		errors.append("picture, houses, camp and trees are required")
	if roads == null:
		errors.append("roads are required (tools/gen_wide_roads.gd)")
	else:
		errors.append_array(roads.validate())
	var total: float = 0.0
	for share: float in place_shares:
		total += share
	if place_shares.size() != 6 or total > 1.001:
		errors.append("place_shares needs 6 shares with a sum of at most 1")
	if river_spacing > 0.0 and river_spacing < 6000.0:
		errors.append("river_spacing must be 0 or at least 6000")
	if river_spacing > 0.0 and bridge == null:
		errors.append("rivers need a bridge")
	return errors
