# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The generated land around the maps of the slim version (M8-96, docs/18-wide-land.md): the same everywhere and
## always and without a step at the border of the map. Its roads and railways: test_wide_roads.gd.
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


## Seen from high up the horizon moves away; a low flight keeps its picture (M8-100).
func test_the_view_opens_with_the_height() -> void:
	assert_vector(WideAir.haze(WideAir.LOW)).is_equal(Vector2.ONE)
	assert_float(WideAir.chunks(11500.0, 300.0)).is_equal(11500.0)
	assert_float(WideAir.way(3000.0, 300.0)).is_equal(3000.0)
	assert_float(WideAir.haze(12000.0).y).is_greater(6.0)
	assert_float(WideAir.chunks(11500.0, 12000.0)).is_between(23000.0, 27000.0)
	# Straight below the ceiling the ground is as far away as a village at the horizon of a low flight.
	assert_float(WideAir.way(0.0, 12000.0)).is_greater(11000.0)


func test_the_land_behind_the_chunks_is_the_same_land() -> void:
	var land: WideGround = _land("ash_coast")
	var backdrop: WideBackdrop = auto_free(
		(
			WideBackdrop
			. new(
				land,
				0,
				{
					"land_picture": null,
					"picture_width": 3200.0,
					"rock_color": Color.GRAY,
					"meadow_color": Color.GREEN,
					"canopy_color": Color.DARK_GREEN,
					"water_color": Color.BLUE,
				}
			)
		)
	)
	add_child(backdrop)
	backdrop.update(Vector3(0.0, 300.0, 0.0), 11500.0, true)
	assert_bool(backdrop.visible).is_false()
	assert_object(backdrop.mesh).is_null()
	backdrop.update(Vector3(0.0, 9000.0, 0.0), 20000.0, true)
	assert_bool(backdrop.visible).is_true()
	var vertices: PackedVector3Array = backdrop.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_int(vertices.size()).is_equal(81 * 81)
	for i: int in range(0, vertices.size(), 97):
		assert_float(vertices[i].y).is_equal_approx(land.plain_height(vertices[i].x, vertices[i].z), 0.05)
	# Far out there is a new one around the aircraft (M8-102).
	backdrop.update(Vector3(15000.0, 9000.0, 0.0), 20000.0, true)
	assert_vector(backdrop.position).is_equal(Vector3.ZERO)
	backdrop.update(Vector3(55000.0, 9000.0, -58000.0), 20000.0, true)
	assert_vector(backdrop.position).is_equal(Vector3(56000.0, 0.0, -60000.0))
	vertices = backdrop.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i: int in range(0, vertices.size(), 97):
		var at: Vector3 = vertices[i] + backdrop.position
		assert_float(at.y).is_equal_approx(land.plain_height(at.x, at.z), 0.05)


func test_the_open_country_has_water_and_no_settlement_without_a_road() -> void:
	for biome: String in ["border_skies", "iron_valley"]:
		var land: WideGround = _land(biome)
		var lakes: int = 0
		for i: int in range(land.places.planned, land.places.places.size()):
			var place: WidePlaces.Place = land.places.places[i]
			assert_bool(place.is_settled()).is_false()
			assert_float(maxf(absf(place.at.x), absf(place.at.y))).is_less(WideLand.HALF_SIZE + 12000.0)
			lakes += 1
		assert_int(lakes).is_greater(100)
