# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Roads and railways of the generated land (M8-97, docs/18-wide-land.md §3): they wind, keep out of the hills, end
## somewhere, cross water on bridges, and nothing stands on them.
extends GdUnitTestSuite

const BIOMES: Array[String] = [
	"border_skies", "iron_valley", "ash_coast", "red_citadel", "green_plateau", "death_valley"
]
## As far out as somebody at the edge of the flying area sees houses.
const SEEN_M: float = 26500.0

static var _lands: Dictionary[String, WideGround] = {}


func after() -> void:
	_lands.clear()


func _land(biome: String) -> WideGround:
	if not _lands.has(biome):
		var def: WideLandDef = WideLandDef.of_biome(biome)
		_lands[biome] = WideGround.new(def, def.rim)
	return _lands[biome]


## Points every `step` metres.
static func _walk(road: WidePlaces.Road, step: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var left: float = 0.0
	for i: int in road.points.size() - 1:
		var length: float = road.points[i].distance_to(road.points[i + 1])
		while left < length:
			out.append(road.points[i].lerp(road.points[i + 1], left / length))
			left += step
		left -= length
	return out


static func _is_outside(at: Vector2) -> bool:
	return maxf(absf(at.x), absf(at.y)) > WideGround.MAP_HALF


func test_the_roads_were_planned_for_this_land() -> void:
	for biome: String in BIOMES:
		var land: WideGround = _land(biome)
		assert_array(Array(land.def.roads.validate())).is_empty()
		(
			assert_int(land.def.roads.fingerprint)
			. override_failure_message("%s: run tools/gen_wide_roads.gd" % biome)
			. is_equal(WideRoadsDef.fingerprint_of(land))
		)


func test_no_road_and_no_railway_ends_in_the_open() -> void:
	for biome: String in BIOMES:
		var land: WideGround = _land(biome)
		var ends: PackedVector2Array = land.def.road_ends + land.def.rail_ends
		for road: WidePlaces.Road in land.places.roads:
			for is_last: bool in [false, true]:
				var point: Vector2 = road.points[-1 if is_last else 0]
				var message: String = "%s: %s %s" % [biome, WidePlaces.RoadKind.keys()[road.kind], point]
				assert_bool(_leads_somewhere(land, road, is_last, ends)).override_failure_message(message).is_true()


func _leads_somewhere(land: WideGround, road: WidePlaces.Road, is_last: bool, ends: PackedVector2Array) -> bool:
	var point: Vector2 = road.points[-1 if is_last else 0]
	for end: Vector2 in ends:
		if end.distance_to(point) < 1.0:
			return true
	if road.kind != WidePlaces.RoadKind.RAIL:
		for place: WidePlaces.Place in land.places.places:
			if place.is_settled() and place.at.distance_to(point) < 1.0:
				return true
	for station: Vector3 in land.places.stations.values():
		if (
			Vector2(station.x, station.y).distance_to(point)
			< (125.0 if road.kind == WidePlaces.RoadKind.RAIL else 60.0)
		):
			return true
	if road.kind == WidePlaces.RoadKind.STREET and road.points[0].distance_to(road.points[-1]) < 0.2:
		return true
	# A junction: the point lies on another line of the same kind, or farther along on its own one.
	for other: WidePlaces.Road in land.places.roads:
		if other.kind != road.kind or not other.box.grow(1.0).has_point(point):
			continue
		for i: int in other.points.size() - 1:
			if other == road and (i > other.points.size() - 4 if is_last else i < 2):
				continue
			var spot: Vector2 = Geometry2D.get_closest_point_to_segment(point, other.points[i], other.points[i + 1])
			if spot.distance_to(point) < 0.6:
				return true
	return false


func test_every_settlement_and_every_road_of_the_map_has_a_road() -> void:
	for biome: String in BIOMES:
		var land: WideGround = _land(biome)
		var spots: PackedVector2Array = land.def.road_ends.duplicate()
		for place: WidePlaces.Place in land.places.places:
			if place.is_settled() and maxf(absf(place.at.x), absf(place.at.y)) < SEEN_M:
				spots.append(place.at)
		for spot: Vector2 in spots:
			var pieces: PackedFloat32Array = land.places.segments(
				Rect2(spot, Vector2.ZERO).grow(3.0), [WidePlaces.RoadKind.ROAD]
			)
			var message: String = "%s: no road at %s" % [biome, spot]
			assert_float(WidePlaces.distance_to(pieces, spot)).override_failure_message(message).is_less(1.0)
		for spot: Vector2 in land.def.rail_ends:
			var pieces: PackedFloat32Array = land.places.segments(
				Rect2(spot, Vector2.ZERO).grow(3.0), [WidePlaces.RoadKind.RAIL]
			)
			assert_float(WidePlaces.distance_to(pieces, spot)).is_less(1.0)


func test_no_road_runs_straight_for_a_kilometre() -> void:
	for biome: String in BIOMES:
		for road: WidePlaces.Road in _land(biome).places.roads:
			if road.kind != WidePlaces.RoadKind.ROAD:
				continue
			var points: PackedVector2Array = _walk(road, 50.0)
			for from: int in range(0, points.size() - 20, 2):
				var bend: float = 0.0
				for k: int in range(1, 20):
					var spot: Vector2 = Geometry2D.get_closest_point_to_segment(
						points[from + k], points[from], points[from + 20]
					)
					bend = maxf(bend, spot.distance_to(points[from + k]))
				assert_float(bend).override_failure_message("%s: straight at %s" % [biome, points[from]]).is_greater(
					5.0
				)


## Over 100 m a road climbs at most 1 : 3 in the mountains (up to three stretches of a land are steeper: the only way to
## a lonely place), a railway 1 : 5 before its bed evens it out; on the whole both keep to easy ground.
func test_roads_go_around_the_hills() -> void:
	for biome: String in BIOMES:
		var land: WideGround = _land(biome)
		for kind: WidePlaces.RoadKind in [WidePlaces.RoadKind.ROAD, WidePlaces.RoadKind.RAIL]:
			var steep: int = 0
			var sheer: int = 0
			var all: int = 0
			for road: WidePlaces.Road in land.places.roads:
				if road.kind != kind:
					continue
				var last: float = NAN
				for at: Vector2 in _walk(road, 100.0):
					var height: float = land.road_height(at.x, at.y)
					if not is_nan(last):
						var climb: float = absf(height - last) / 100.0
						var message: String = "%s: %.2f at %s" % [biome, climb, at]
						assert_float(climb).override_failure_message(message).is_less(
							0.45 if kind == WidePlaces.RoadKind.ROAD else 0.2
						)
						steep += 1 if climb > (0.15 if kind == WidePlaces.RoadKind.ROAD else 0.08) else 0
						sheer += 1 if climb > 0.36 else 0
						all += 1
					last = height
			assert_float(float(steep) / maxi(all, 1)).is_less(0.17)
			assert_int(sheer).is_less(4)


func test_water_is_crossed_on_bridges_with_ramps_on_both_sides() -> void:
	for biome: String in BIOMES:
		var land: WideGround = _land(biome)
		for road: WidePlaces.Road in land.places.roads:
			for at: Vector2 in _walk(road, 15.0):
				var near: Array[WidePlaces.Place] = land.places.near(Rect2(at, Vector2.ZERO))
				if _is_outside(at) and land.water(at.x, at.y, near) > -2.0:
					var message: String = "%s: road in the water at %s" % [biome, at]
					assert_float(land.road_height(at.x, at.y)).override_failure_message(message).is_greater(
						land.height_at(at.x, at.y) + 5.0
					)
		for bridge: WidePlaces.Bridge in land.places.bridges:
			var axis: Vector2 = Vector2.from_angle(bridge.turn)
			var middle: Vector2 = Vector2(bridge.at.x, bridge.at.z)
			var kinds: Array[WidePlaces.RoadKind] = [
				WidePlaces.RoadKind.RAIL if bridge.is_rail else WidePlaces.RoadKind.ROAD
			]
			for side: float in [-1.0, 1.0]:
				var foot: Vector2 = middle + axis * side * (bridge.ramp_end - 0.1)
				var top: Vector2 = middle + axis * side * WidePlaces.BRIDGE_HALF
				assert_float(land.road_height(foot.x, foot.y)).is_equal_approx(land.height_at(foot.x, foot.y), 0.3)
				assert_float(land.road_height(top.x, top.y)).is_equal_approx(bridge.at.y, 0.01)
				for spot: Vector2 in [foot, top, middle]:
					var pieces: PackedFloat32Array = land.places.segments(Rect2(spot, Vector2.ZERO).grow(3.0), kinds)
					assert_float(WidePlaces.distance_to(pieces, spot)).is_less(0.6)


func test_railways_have_stations_and_level_crossings() -> void:
	for biome: String in BIOMES:
		var land: WideGround = _land(biome)
		assert_int(land.places.stations.size()).is_greater(5)
		assert_int(land.def.roads.crossings.size()).is_greater(4)
		for place: WidePlaces.Place in land.places.stations:
			var station: Vector3 = land.places.stations[place]
			var middle: Vector2 = Vector2(station.x, station.y)
			assert_float(middle.distance_to(place.at)).is_less(place.radius + 100.0)
			var axis: Vector2 = Vector2.from_angle(station.z)
			for spot: Vector2 in [middle - axis * 100.0, middle, middle + axis * 100.0]:
				var rails: PackedFloat32Array = land.places.segments(
					Rect2(spot, Vector2.ZERO).grow(5.0), [WidePlaces.RoadKind.RAIL]
				)
				var message: String = "%s: rails at %s" % [biome, spot]
				assert_float(WidePlaces.distance_to(rails, spot)).override_failure_message(message).is_less(0.6)
		for crossing: Vector4 in land.def.roads.crossings:
			var at: Vector2 = Vector2(crossing.x, crossing.y)
			for kinds: Array in [[WidePlaces.RoadKind.RAIL], [WidePlaces.RoadKind.ROAD, WidePlaces.RoadKind.STREET]]:
				var wanted: Array[WidePlaces.RoadKind] = []
				wanted.assign(kinds)
				var ways: PackedFloat32Array = land.places.segments(Rect2(at, Vector2.ZERO).grow(5.0), wanted)
				assert_float(WidePlaces.distance_to(ways, at)).is_less(0.5)


func test_no_house_stands_on_a_road_or_on_rails() -> void:
	var land: WideGround = _land("border_skies")
	var houses: int = 0
	for place: WidePlaces.Place in land.places.places:
		if not place.is_settled() or place.kind == WidePlaces.Kind.CASTLE or place.at.length() > 15000.0:
			continue
		var ways: PackedFloat32Array = land.places.segments(
			Rect2(place.at, Vector2.ZERO).grow(place.radius + 60.0),
			[WidePlaces.RoadKind.ROAD, WidePlaces.RoadKind.STREET, WidePlaces.RoadKind.RAIL]
		)
		var items: PackedFloat32Array = WideLayout.layout_of(land, place)
		assert_int(items.size()).is_greater(6 * WideLayout.FLOATS)
		for from: int in range(0, items.size(), WideLayout.FLOATS):
			assert_float(WidePlaces.distance_to(ways, Vector2(items[from + 1], items[from + 3]))).is_greater(11.0)
			houses += 1
	assert_int(houses).is_greater(300)


func test_trees_stand_on_both_sides_of_a_country_road() -> void:
	var land: WideGround = _land("border_skies")
	var chunk: WideChunk = WideChunk.new(land, Vector2i(2, 0), WideChunk.Detail.NEAR)
	chunk.build()
	var corner: Vector2 = (Vector2(chunk.at) - Vector2.ONE * 0.5) * WideGround.CHUNK
	var ways: PackedFloat32Array = land.places.segments(
		Rect2(corner, Vector2.ONE * WideGround.CHUNK), [WidePlaces.RoadKind.ROAD]
	)
	assert_int(ways.size()).is_greater(0)
	var left: int = 0
	var right: int = 0
	for tile: int in chunk.trees.size():
		var data: PackedFloat32Array = chunk.trees[tile]
		for from: int in range(0, data.size(), WideChunk.TREE_FLOATS):
			var tree: Vector2 = corner + Vector2(data[from + 3], data[from + 11])
			tree += Vector2(chunk.tree_middles[tile].x, chunk.tree_middles[tile].z)
			var distance: float = WidePlaces.distance_to(ways, tree)
			assert_float(distance).is_greater(7.0)
			if distance > 10.5:
				continue
			for i: int in range(0, ways.size(), 4):
				var a: Vector2 = Vector2(ways[i], ways[i + 1])
				var b: Vector2 = Vector2(ways[i + 2], ways[i + 3])
				if Geometry2D.get_closest_point_to_segment(tree, a, b).distance_to(tree) < distance + 0.01:
					left += 1 if (b - a).cross(tree - a) > 0.0 else 0
					right += 1 if (b - a).cross(tree - a) < 0.0 else 0
					break
	assert_int(left).is_greater(60)
	assert_int(right).is_greater(60)
