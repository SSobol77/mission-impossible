# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## What stands where on the generated land (M8-96, M8-97): houses along the roads and streets of a settlement, the
## yard of a camp, railway stations, level crossings and bridges. Everything follows from the land alone, so
## `WideBuildings` draws and `WideObstacles` hits the same buildings.
##
## A layout is a plain list, `FLOATS` numbers for each building: model, x, y, z, yaw (radians), scale.
class_name WideLayout
extends RefCounted

enum Rail {
	STATION, PLATFORM, CANOPY, CROSSING, KEEPER, BUFFER, SIGNAL, BOX_WAGON, HOPPER_WAGON, WATER_TOWER, COAL, BRIDGE
}

const FLOATS: int = 6
## Houses are drawn larger than life, or a village would be a few dots from the usual height.
const HOUSE_SCALE: float = 1.45
## Room along a street for one house, and the least distance between the middles of two houses.
const HOUSE_M: float = 38.0
const HOUSE_GAP: float = 31.0
const ROAD_GAP: float = 16.5
const RAIL_GAP: float = 21.0
## Railway models in the order of `Rail`.
const RAILWAY: Array[PackedScene] = [
	preload("res://assets/env/wide/railway/env_neu_rail_station_house.glb"),
	preload("res://assets/env/wide/railway/env_neu_rail_platform.glb"),
	preload("res://assets/env/wide/railway/env_neu_rail_canopy.glb"),
	preload("res://assets/env/wide/railway/env_neu_rail_crossing.glb"),
	preload("res://assets/env/wide/railway/env_neu_rail_keeper_house.glb"),
	preload("res://assets/env/wide/railway/env_neu_rail_buffer_stop.glb"),
	preload("res://assets/env/wide/railway/env_neu_rail_signal.glb"),
	preload("res://assets/env/wide/railway/env_neu_rail_box_wagon.glb"),
	preload("res://assets/env/iron_valley/props/env_neu_iron_hopper_wagon.glb"),
	preload("res://assets/env/iron_valley/props/env_neu_iron_water_tower.glb"),
	preload("res://assets/env/iron_valley/props/env_neu_iron_coal_heap.glb"),
	preload("res://assets/env/iron_valley/landmarks/env_neu_iron_rail_bridge.glb"),
]

static var _lock: Mutex = Mutex.new()


## All models of a biome in the order of the numbers in a layout.
static func scenes_of(def: WideLandDef) -> Array[PackedScene]:
	var out: Array[PackedScene] = []
	for list: Array[PackedScene] in [def.houses, def.yards, def.landmarks, def.camp]:
		out.append_array(list)
	if def.bridge != null:
		out.append(def.bridge)
	out.append_array(RAILWAY)
	return out


static func _first_rail(def: WideLandDef) -> int:
	var others: int = def.houses.size() + def.yards.size() + def.landmarks.size() + def.camp.size()
	return others + (1 if def.bridge != null else 0)


static func bridge_item(def: WideLandDef, bridge: WidePlaces.Bridge) -> PackedFloat32Array:
	if bridge.is_rail:
		var top: float = bridge.at.y + WideRailway.RAIL_TOP
		return PackedFloat32Array(
			[_first_rail(def) + Rail.BRIDGE, bridge.at.x, top, bridge.at.z, PI * 0.5 - bridge.turn, 1.0]
		)
	var model: int = _first_rail(def) - 1
	var yaw: float = -bridge.turn + deg_to_rad(def.bridge_turn)
	return PackedFloat32Array([model, bridge.at.x, bridge.at.y - def.bridge_deck, bridge.at.z, yaw, 1.0])


# --- Settlements ---------------------------------------------------------------------------------------------------


## Buildings of a settlement. Worked out once; a worker thread and the main thread get the same.
static func layout_of(ground: WideGround, place: WidePlaces.Place) -> PackedFloat32Array:
	_lock.lock()
	if place.layout.is_empty():
		place.layout = _lay_out(ground, place)
	var out: PackedFloat32Array = place.layout
	_lock.unlock()
	return out


static func _lay_out(ground: WideGround, place: WidePlaces.Place) -> PackedFloat32Array:
	var def: WideLandDef = ground.def
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = place.place_seed
	var town: Town = Town.new(ground, place, random)
	var landmarks: int = def.houses.size() + def.yards.size()
	match place.kind:
		WidePlaces.Kind.CAMP:
			_lay_camp(town)
		WidePlaces.Kind.CASTLE:
			# The road ends at the gate of the castle.
			town.put(landmarks + def.landmarks.size() - 1, place.at, place.turn, 1.0, 105.0)
			_lay_houses(town, 16)
		WidePlaces.Kind.TOWN:
			var centre: int = landmarks + random.randi_range(0, maxi(def.landmarks.size() - 2, 0))
			_put_beside_road(town, centre, place.at, 26.0)
			_lay_houses(town, 84)
		_:
			if def.landmarks.size() > 1 and random.randf() < 0.6:
				_put_beside_road(town, landmarks, place.at, 24.0)
			_lay_houses(town, 24 + random.randi_range(0, 6))
	return town.items


## One settlement while it is laid out.
class Town:
	extends RefCounted
	var ground: WideGround
	var place: WidePlaces.Place
	var random: RandomNumberGenerator
	var near: Array[WidePlaces.Place]
	var roads: PackedFloat32Array
	var rails: PackedFloat32Array
	var items: PackedFloat32Array = PackedFloat32Array()
	## Middle and radius of what stands already.
	var taken: PackedVector3Array = PackedVector3Array()

	func _init(p_ground: WideGround, p_place: WidePlaces.Place, p_random: RandomNumberGenerator) -> void:
		ground = p_ground
		place = p_place
		random = p_random
		var area: Rect2 = Rect2(place.at, Vector2.ZERO).grow(place.radius + 60.0)
		near = ground.places.near(area)
		roads = ground.places.segments(area, [WidePlaces.RoadKind.ROAD, WidePlaces.RoadKind.STREET])
		rails = ground.places.segments(area, [WidePlaces.RoadKind.RAIL])
		if ground.places.stations.has(place):
			var station: Vector3 = ground.places.stations[place]
			for k: int in range(-3, 4):
				var spot: Vector2 = Vector2(station.x, station.y) + Vector2.from_angle(station.z) * k * 30.0
				taken.append(Vector3(spot.x, spot.y, 24.0))

	## Whether something with this radius has room at a spot, off the roads by `road_gap` metres.
	func is_free(at: Vector2, radius: float, road_gap: float) -> bool:
		if ground.water(at.x, at.y, near) > -14.0:
			return false
		for other: Vector3 in taken:
			if Vector2(other.x, other.y).distance_to(at) < other.z + radius:
				return false
		return WidePlaces.distance_to(roads, at) >= road_gap and WidePlaces.distance_to(rails, at) >= RAIL_GAP

	func put(model: int, at: Vector2, turn: float, scale: float, radius: float) -> void:
		items.append_array([model, at.x, ground.drawn_height(at.x, at.y, near), at.y, -turn, scale])
		taken.append(Vector3(at.x, at.y, radius))


## Houses on both sides of every road and street through a settlement, from its middle outwards, with yards behind.
static func _lay_houses(town: Town, most: int) -> void:
	var def: WideLandDef = town.ground.def
	var random: RandomNumberGenerator = town.random
	var spots: Array[Vector4] = _spots_along(town)
	spots.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.w < b.w)
	var count: int = 0
	for spot: Vector4 in spots:
		var at: Vector2 = Vector2(spot.x, spot.y)
		if count >= most or not town.is_free(at, HOUSE_GAP * 0.5, ROAD_GAP):
			continue
		count += 1
		var turn: float = spot.z + random.randf_range(-0.09, 0.09)
		town.put(random.randi_range(0, def.houses.size() - 1), at, turn, HOUSE_SCALE, HOUSE_GAP * 0.5)
		if def.yards.is_empty() or random.randf() > 0.55:
			continue
		var back: Vector2 = Vector2(random.randf_range(-9.0, 9.0), random.randf_range(20.0, 30.0)).rotated(spot.z)
		if town.is_free(at + back, 5.0, 12.0):
			var model: int = def.houses.size() + random.randi_range(0, def.yards.size() - 1)
			town.put(model, at + back, random.randf() * TAU, HOUSE_SCALE, 5.0)


## Places for houses: x, z, direction of the street seen with the house on its left, order.
static func _spots_along(town: Town) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var place: WidePlaces.Place = town.place
	for road: WidePlaces.Road in town.ground.places.roads:
		if road.kind == WidePlaces.RoadKind.RAIL or not road.box.grow(place.radius).has_point(place.at):
			continue
		var left: float = HOUSE_M * 0.5
		for i: int in road.points.size() - 1:
			var way: Vector2 = road.points[i + 1] - road.points[i]
			var length: float = way.length()
			while left < length:
				var at: Vector2 = road.points[i] + way * (left / length)
				left += HOUSE_M
				var away: float = at.distance_to(place.at)
				if away > place.radius * 0.95:
					continue
				for side: float in [-1.0, 1.0]:
					var aside: Vector2 = way.orthogonal() / length * -side * town.random.randf_range(18.0, 24.0)
					var turn: float = way.angle() + (0.0 if side > 0.0 else PI)
					out.append(Vector4(at.x + aside.x, at.y + aside.y, turn, away + town.random.randf() * 70.0))
			left -= length
	return out


## The first free place next to a road, going around `at`.
static func _put_beside_road(town: Town, model: int, at: Vector2, gap: float) -> void:
	for reach: float in [30.0, 42.0, 56.0, 72.0]:
		for i: int in 12:
			var spot: Vector2 = at + Vector2.from_angle(town.place.turn + 0.8 + TAU * i / 12.0) * reach
			if town.is_free(spot, 20.0, gap):
				town.put(model, spot, town.place.turn, 1.0, 24.0)
				return


## Two rows of buildings around an open yard; `WideForces` puts the vehicles and guns there.
static func _lay_camp(town: Town) -> void:
	var def: WideLandDef = town.ground.def
	var place: WidePlaces.Place = town.place
	var first: int = def.houses.size() + def.yards.size() + def.landmarks.size()
	for i: int in 12:
		var bank: float = 1.0 if i % 2 == 0 else -1.0
		var spot: Vector2 = Vector2((i / 2 - 2.5) * 31.0 + town.random.randf_range(-3.0, 3.0), bank * 46.0)
		var at: Vector2 = place.at + spot.rotated(place.turn)
		if town.is_free(at, 8.0, 14.0):
			town.put(first + i % def.camp.size(), at, place.turn + (0.0 if bank > 0.0 else PI), 1.0, 8.0)


# --- Railway -------------------------------------------------------------------------------------------------------


## Platform with a roof, station house, water tower and coal on the side of the settlement; wagons wait on the siding
## on the other side.
static func station_items(ground: WideGround, place: WidePlaces.Place) -> PackedFloat32Array:
	var station: Vector3 = ground.places.stations[place]
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = place.place_seed + 1
	var out: PackedFloat32Array = PackedFloat32Array()
	var middle: Vector2 = Vector2(station.x, station.y)
	var axis: Vector2 = Vector2.from_angle(station.z)
	var inwards: Vector2 = axis.orthogonal()
	if inwards.dot(place.at - middle) < 0.0:
		inwards = -inwards
	var yaw: float = atan2(inwards.x, inwards.y)
	for k: int in range(-3, 4):
		_put_rail(ground, out, Rail.PLATFORM, middle + axis * k * 20.0 + inwards * 5.2, yaw)
		if absi(k) < 2:
			_put_rail(ground, out, Rail.CANOPY, middle + axis * k * 20.0 + inwards * 5.2, yaw)
	_put_rail(ground, out, Rail.STATION, middle + inwards * 15.2, yaw)
	_put_rail(ground, out, Rail.WATER_TOWER, middle - axis * 82.0 + inwards * 8.0, yaw)
	_put_rail(ground, out, Rail.COAL, middle - axis * 80.0 + inwards * 19.0, yaw)
	for side: float in [-1.0, 1.0]:
		_put_rail(ground, out, Rail.SIGNAL, middle + axis * side * 100.0 + inwards * 3.6, yaw)
	var along: float = -WideRailway.SIDING_HALF + 32.0
	for i: int in random.randi_range(4, 8):
		var kind: Rail = Rail.BOX_WAGON if random.randf() < 0.5 else Rail.HOPPER_WAGON
		var at: Vector2 = middle + axis * along - inwards * WideRailway.SIDING_M
		_put_rail(ground, out, kind, at, PI * 0.5 - station.z, WideRailway.RAIL_TOP)
		along += 11.3
	for road: WidePlaces.Road in ground.places.roads:
		if road.kind != WidePlaces.RoadKind.RAIL:
			continue
		# A line that ends here has a buffer stop.
		var count: int = road.points.size()
		for end: Vector2i in [Vector2i(0, 1), Vector2i(count - 1, count - 2)]:
			if road.points[end.x].distance_to(middle) < 125.0:
				var back: Vector2 = road.points[end.y] - road.points[end.x]
				_put_rail(ground, out, Rail.BUFFER, road.points[end.x], -back.angle(), 0.4)
	return out


## `crossing` = x, z, direction of the road, direction of the rails.
static func crossing_items(ground: WideGround, crossing: Vector4) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var at: Vector2 = Vector2(crossing.x, crossing.y)
	_put_rail(ground, out, Rail.CROSSING, at, -crossing.z, WideRailway.RAIL_TOP - 0.62)
	var area: Rect2 = Rect2(at, Vector2.ZERO).grow(60.0)
	var ways: PackedFloat32Array = ground.places.segments(
		area, [WidePlaces.RoadKind.ROAD, WidePlaces.RoadKind.STREET, WidePlaces.RoadKind.RAIL]
	)
	for i: int in 16:
		var spot: Vector2 = at + Vector2.from_angle(crossing.z + 0.6 + TAU * i / 16.0) * 24.0
		if WidePlaces.distance_to(ways, spot) > 9.0:
			_put_rail(ground, out, Rail.KEEPER, spot, -crossing.z)
			break
	return out


static func _put_rail(
	ground: WideGround, out: PackedFloat32Array, model: Rail, at: Vector2, yaw: float, above: float = 0.0
) -> void:
	var near: Array[WidePlaces.Place] = ground.places.near(Rect2(at, Vector2.ZERO))
	var height: float = ground.drawn_height(at.x, at.y, near) + above
	out.append_array([_first_rail(ground.def) + model, at.x, height, at.y, yaw, 1.0])
