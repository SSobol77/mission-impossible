# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The generated land around the maps of the slim version (M8-96, docs/18-wide-land.md): the same everywhere and
## always, without a step at the border of the map, and with roads and bridges that lead somewhere.
extends GdUnitTestSuite

const BIOMES: Array[String] = [
	"border_skies", "iron_valley", "ash_coast", "red_citadel", "green_plateau", "death_valley"
]

static var _lands: Dictionary[String, WideGround] = {}


func after() -> void:
	_lands.clear()


func _land(biome: String) -> WideGround:
	if not _lands.has(biome):
		var def: WideLandDef = WideLandDef.of_biome(biome)
		_lands[biome] = WideGround.new(def, def.rim)
	return _lands[biome]


func test_every_biome_has_a_valid_land() -> void:
	for biome: String in BIOMES:
		assert_array(Array(WideLandDef.of_biome(biome).validate())).is_empty()
		assert_str(str(WideLandDef.of_biome(biome).id)).is_equal(biome)


func test_the_land_follows_from_its_seed() -> void:
	var def: WideLandDef = WideLandDef.of_biome("border_skies")
	var first: WideGround = _land("border_skies")
	var second: WideGround = WideGround.new(def, def.rim)
	assert_int(second.places.places.size()).is_equal(first.places.places.size())
	assert_int(second.places.roads.size()).is_equal(first.places.roads.size())
	for i: int in 200:
		var at: Vector2 = Vector2.from_angle(i * 0.7) * (3200.0 + i * 90.0)
		assert_float(second.height_at(at.x, at.y)).is_equal(first.height_at(at.x, at.y))


func test_there_is_no_step_at_the_border_of_the_map() -> void:
	for biome: String in BIOMES:
		var land: WideGround = _land(biome)
		for i: int in 240:
			var along: float = -2990.0 + i * 25.0
			for side: float in [-1.0, 1.0]:
				_compare(land, Vector2(side * 2999.9, along), Vector2(side * 3000.1, along))
				_compare(land, Vector2(along, side * 2999.9), Vector2(along, side * 3000.1))


## In a river the ground of the map is its bed and the one outside the surface of the water.
func _compare(land: WideGround, inside: Vector2, outside: Vector2) -> void:
	if land.river_distance(outside.x, outside.y) < -20.0:
		var expected: float = land.height_at(inside.x, inside.y)
		assert_float(land.height_at(outside.x, outside.y)).is_equal_approx(expected, 1.5)


func test_a_drawn_chunk_has_the_heights_that_aircraft_meet() -> void:
	var def: WideLandDef = WideLandDef.of_biome("green_plateau")
	var land: WideGround = WideGround.new(def, def.rim)
	var chunk: WideChunk = WideChunk.new(land, Vector2i(3, -2), WideChunk.Detail.NEAR)
	chunk.build()
	var spots: Array[Vector2] = []
	var before: PackedFloat64Array = PackedFloat64Array()
	for i: int in 1200:
		spots.append(Vector2(5001.0 + fmod(i * 33.3, 1998.0), -4999.0 + fmod(i * 71.9, 1998.0)))
		before.append(land.height_at(spots[i].x, spots[i].y))
	land.remember(chunk.at, chunk.nodes)
	for i: int in spots.size():
		assert_float(land.height_at(spots[i].x, spots[i].y)).is_equal(before[i])


func test_hidden_hills_never_stand_above_the_drawn_ground() -> void:
	var land: WideGround = _land("red_citadel")
	var seen: int = 0
	for at: Vector2i in [Vector2i(-4, -4), Vector2i(4, 1), Vector2i(-3, 5), Vector2i(5, -5)]:
		for detail: WideChunk.Detail in [WideChunk.Detail.NEAR, WideChunk.Detail.FAR]:
			var chunk: WideChunk = WideChunk.new(land, at, detail)
			chunk.build()
			var vertices: PackedVector3Array = chunk.arrays[Mesh.ARRAY_VERTEX]
			var squares: int = WideChunk.SQUARES[detail]
			for i: int in chunk.hidden_by.size():
				var side: int = WideChunk.OCCLUDER_SQUARES + 1
				var ratio: int = squares / WideChunk.OCCLUDER_SQUARES
				var top: Vector3 = vertices[(i / side) * ratio * (squares + 1) + (i % side) * ratio]
				assert_float(chunk.hidden_by[i].y).is_less(top.y)
				seen += 1
	assert_int(seen).is_greater(0)


func test_every_road_leads_from_a_settlement_to_another_place() -> void:
	for biome: String in BIOMES:
		var land: WideGround = _land(biome)
		var ends: PackedVector2Array = land.def.road_ends + land.def.rail_ends
		assert_int(land.places.roads.size()).is_greater(20)
		for road: WidePlaces.Road in land.places.roads:
			for point: Vector2 in [road.points[0], road.points[-1]]:
				var leads: bool = Array(ends).any(func(end: Vector2) -> bool: return end.distance_to(point) < 1.0)
				for place: WidePlaces.Place in land.places.places:
					leads = leads or place.is_settled() and place.at.distance_to(point) < 1.0
				assert_bool(leads).is_true()
			for i: int in road.points.size() - 1:
				assert_float(road.points[i].distance_to(road.points[i + 1])).is_less(155.0)


func test_every_road_of_the_map_goes_on_outside() -> void:
	for biome: String in BIOMES:
		var land: WideGround = _land(biome)
		for end: Vector2 in land.def.road_ends + land.def.rail_ends:
			assert_bool(land.places._has_road(end)).override_failure_message("%s: %s" % [biome, end]).is_true()


func test_roads_cross_water_only_on_bridges_with_ramps_on_both_sides() -> void:
	for biome: String in BIOMES:
		var land: WideGround = _land(biome)
		for road: WidePlaces.Road in land.places.roads:
			for i: int in road.points.size() - 1:
				for k: int in 10:
					var at: Vector2 = road.points[i].lerp(road.points[i + 1], k / 10.0)
					if maxf(absf(at.x), absf(at.y)) > WideGround.MAP_HALF and land.river_distance(at.x, at.y) > 0.0:
						assert_float(land.road_height(at.x, at.y)).is_greater(land.height_at(at.x, at.y) + 5.0)
		for bridge: WidePlaces.Bridge in land.places.bridges:
			var axis: Vector2 = Vector2.from_angle(bridge.turn)
			var middle: Vector2 = Vector2(bridge.at.x, bridge.at.z)
			for side: float in [-1.0, 1.0]:
				var foot: Vector2 = middle + axis * side * (WidePlaces.RAMP_END - 0.1)
				var top: Vector2 = middle + axis * side * WidePlaces.BRIDGE_HALF
				assert_float(land.road_height(foot.x, foot.y)).is_equal_approx(land.height_at(foot.x, foot.y), 0.3)
				assert_float(land.road_height(top.x, top.y)).is_equal_approx(bridge.at.y, 0.01)
				var joined: bool = land.places.roads.any(
					func(road: WidePlaces.Road) -> bool:
						return Array(road.points).any(func(at: Vector2) -> bool: return at.distance_to(foot) < 1.0)
				)
				assert_bool(joined).is_true()


func test_rounds_keep_landing_at_zero_on_the_maps_of_the_campaign() -> void:
	var relief: WideRelief = WideRelief.new(_land("border_skies"), null)
	assert_bool(relief.applies_at(1200.0, -2900.0)).is_false()
	assert_float(relief.height_at(1200.0, -2900.0)).is_equal(0.0)
	assert_bool(relief.hides(Vector3(0.0, 5.0, 0.0), Vector3(2500.0, 5.0, 0.0))).is_false()
	assert_bool(relief.applies_at(3100.0, 0.0)).is_true()
	assert_float(relief.height_at(5000.0, 900.0)).is_equal(_land("border_skies").height_at(5000.0, 900.0))


func test_the_lowest_height_of_the_autopilot_stays_above_the_mountains() -> void:
	var land: WideGround = _land("red_citadel")
	var floor_def: WideFloor = WideFloor.new(land, land.def.rim)
	for i: int in 400:
		var at: Vector2 = Vector2.from_angle(i * 0.37) * (4500.0 + i * 40.0)
		assert_float(floor_def.height_at(at.x, at.y)).is_greater_equal(land.height_at(at.x, at.y) + 15.0)


func test_the_full_version_ends_at_the_border_of_its_map() -> void:
	assert_bool(SlimBuild.has_wide_land()).is_false()
	var map: Node3D = auto_free((load("res://content/missions/m00/map.tscn") as PackedScene).instantiate())
	assert_object(WideLand.create(map)).is_null()
