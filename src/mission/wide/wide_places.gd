# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## What stands on the generated land (M8-96): one place for each square of 4 km, worked out from the seed at load time,
## and the roads, railways and bridges between them, which `tools/gen_wide_roads.gd` has planned (M8-97). Nothing
## changes afterwards, so worker threads may read it.
class_name WidePlaces
extends RefCounted

enum Kind { VILLAGE, TOWN, LAKE, FALLS, CAMP, CASTLE }
## A street is a ring of houses inside a settlement.
enum RoadKind { ROAD, RAIL, STREET }

const CELL: float = 4000.0
## Squares on each side of the middle one in which settlements, roads and railways lie.
const CELLS: int = 7
## Farther out, up to this square, there is open country without roads (M8-102): lakes and waterfalls only.
const WILD_CELLS: int = 17
## Shore of a lake of the open country to the nearest road, at least.
const WILD_CLEARANCE: float = 500.0
const JITTER: float = 650.0
## Distance of the first places from the middle of the map, clear of the authored terrain.
const FIRST_RING: float = 5300.0
## Farthest effect of a place on the ground, metres.
const REACH: float = 1700.0
const ROAD_HALF_WIDTH: float = 3.8
## From the middle of a bridge to the end of its deck and to the foot of its ramps, for a road and for a railway.
const BRIDGE_HALF: float = 75.0
const RAMP_END: float = 155.0
const RAIL_RAMP_END: float = 275.0
const DECK_ABOVE_WATER: float = 8.0
const RIVER_CLEARANCE: float = 620.0


class Place:
	extends RefCounted
	var kind: Kind
	var at: Vector2
	var radius: float
	## Height of the water of a lake (the lower one of a waterfall) or of the ground of a settlement.
	var level: float
	## Height of a waterfall.
	var drop: float = 0.0
	## Direction of the main street or of the falling water (radians).
	var turn: float = 0.0
	var place_seed: int = 0
	var phases: Vector3 = Vector3.ZERO

	## Buildings of the settlement once `WideLayout.layout_of` has worked them out.
	var layout: PackedFloat32Array = PackedFloat32Array()

	func is_settled() -> bool:
		return kind == Kind.VILLAGE or kind == Kind.TOWN or kind == Kind.CAMP or kind == Kind.CASTLE

	## Distance from the middle to the shore of a lake towards `angle`.
	func shore(angle: float) -> float:
		return (
			radius
			* (1.0 + 0.16 * sin(angle * 2.0 + phases.x) + 0.1 * sin(angle * 3.0 + phases.y))
			* (1.0 + 0.05 * sin(angle * 5.0 + phases.z))
		)


class Bridge:
	extends RefCounted
	var at: Vector3
	## Direction of the road (radians, 0 = along X).
	var turn: float
	## Height of the ground at the lower ends of the two ramps, against and along `turn`.
	var feet: Vector2
	## From the middle to the lower end of a ramp: a railway needs a gentler one.
	var ramp_end: float = RAMP_END
	var is_rail: bool = false

	static func of_plan(data: PackedFloat32Array) -> Bridge:
		var bridge: Bridge = Bridge.new()
		bridge.at = Vector3(data[0], data[1], data[2])
		bridge.turn = data[3]
		bridge.feet = Vector2(data[4], data[5])
		bridge.ramp_end = data[6]
		bridge.is_rail = data[6] > RAMP_END + 1.0
		return bridge

	## Height of the deck and the ramps; -INF beside them.
	func height_at(point: Vector2) -> float:
		var local: Vector2 = (point - Vector2(at.x, at.z)).rotated(-turn)
		if absf(local.y) > ROAD_HALF_WIDTH + 1.0 or absf(local.x) > ramp_end:
			return -INF
		var foot: float = feet.x if local.x < 0.0 else feet.y
		return lerpf(at.y, foot, clampf((absf(local.x) - BRIDGE_HALF) / (ramp_end - BRIDGE_HALF), 0.0, 1.0))


class Road:
	extends RefCounted
	## Segments that share one of `boxes`.
	const PART: int = 24
	var points: PackedVector2Array
	var kind: RoadKind
	var box: Rect2
	var boxes: Array[Rect2] = []
	## Way from the beginning to the first point of each part, metres.
	var starts: PackedFloat32Array = PackedFloat32Array()

	func _init(p_points: PackedVector2Array, p_kind: RoadKind) -> void:
		points = p_points
		kind = p_kind
		box = Rect2(points[0], Vector2.ZERO)
		var way: float = 0.0
		for from: int in range(0, points.size() - 1, PART):
			var part: Rect2 = Rect2(points[from], Vector2.ZERO)
			starts.append(way)
			for i: int in range(from + 1, mini(from + PART, points.size() - 1) + 1):
				part = part.expand(points[i])
				way += points[i - 1].distance_to(points[i])
			boxes.append(part)
			box = box.merge(part)


var places: Array[Place] = []
## The first ones of `places` lie among the roads and were known when those were planned.
var planned: int = 0
var roads: Array[Road] = []
var bridges: Array[Bridge] = []
## Middle of the platform (x, z) and direction of the rails of the settlements that have a station.
var stations: Dictionary[Place, Vector3] = {}

var _land: WideGround
var _by_cell: Dictionary[Vector2i, Place] = {}


func _init(land: WideGround) -> void:
	_land = land
	for j: int in range(-CELLS, CELLS + 1):
		for i: int in range(-CELLS, CELLS + 1):
			_found(Vector2i(i, j))
	_land = null
	planned = places.size()


## Takes the roads, railways and bridges that `tools/gen_wide_roads.gd` has planned for this land.
func lay_roads(land: WideGround) -> void:
	var plan: WideRoadsDef = land.def.roads
	if plan == null:
		return
	for i: int in plan.lines.size():
		roads.append(Road.new(plan.lines[i], plan.kinds[i] as RoadKind))
	for i: int in plan.bridges.size() / WideRoadsDef.BRIDGE_FLOATS:
		bridges.append(Bridge.of_plan(plan.bridges.slice(i * WideRoadsDef.BRIDGE_FLOATS)))
	for station: Vector4 in plan.stations:
		stations[places[int(station.w)]] = Vector3(station.x, station.y, station.z)
	for place: Place in places:
		if place.is_settled():
			_face_the_road(place)
	_land = land
	for j: int in range(-WILD_CELLS, WILD_CELLS + 1):
		for i: int in range(-WILD_CELLS, WILD_CELLS + 1):
			if maxi(absi(i), absi(j)) > CELLS:
				_found(Vector2i(i, j))
	_land = null


## The yard of a camp and the church of a village stand along the road that comes in.
func _face_the_road(place: Place) -> void:
	for road: Road in roads:
		if road.kind != RoadKind.ROAD or not road.box.grow(1.0).has_point(place.at):
			continue
		for i: int in road.points.size():
			if road.points[i].distance_squared_to(place.at) < 1.0:
				var next: int = i + 1 if i + 1 < road.points.size() else i - 1
				place.turn = (road.points[next] - road.points[i]).angle()
				return


## Pieces of roads and railways that come into `area`: four numbers for each, x and z of both ends.
func segments(area: Rect2, kinds: Array[RoadKind]) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	for road: Road in roads:
		if road.kind not in kinds or not road.box.intersects(area):
			continue
		for part: int in road.boxes.size():
			if not road.boxes[part].intersects(area):
				continue
			for i: int in range(part * Road.PART, mini((part + 1) * Road.PART, road.points.size() - 1)):
				var a: Vector2 = road.points[i]
				var b: Vector2 = road.points[i + 1]
				if Rect2(a, Vector2.ZERO).expand(b).intersects(area, true):
					out.append_array([a.x, a.y, b.x, b.y])
	return out


## Distance from a point to the nearest of `pieces` (`segments`), INF without any.
static func distance_to(pieces: PackedFloat32Array, at: Vector2) -> float:
	var best: float = INF
	for i: int in range(0, pieces.size(), 4):
		var a: Vector2 = Vector2(pieces[i], pieces[i + 1])
		var spot: Vector2 = Geometry2D.get_closest_point_to_segment(at, a, Vector2(pieces[i + 2], pieces[i + 3]))
		best = minf(best, spot.distance_squared_to(at))
	return sqrt(best)


func near(area: Rect2) -> Array[Place]:
	var found: Array[Place] = []
	var wide: Rect2 = area.grow(REACH)
	for place: Place in places:
		if wide.has_point(place.at):
			found.append(place)
	return found


func _found(cell: Vector2i) -> void:
	var ring: int = maxi(absi(cell.x), absi(cell.y))
	if ring == 0:
		return
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash([_land.def.land_seed, cell.x, cell.y])
	var at: Vector2 = Vector2(cell) * CELL
	at += Vector2(random.randf_range(-JITTER, JITTER), random.randf_range(-JITTER, JITTER))
	if ring == 1:
		var out: Vector2 = Vector2(cell).normalized()
		at = Vector2(cell) * FIRST_RING + out.orthogonal() * random.randf_range(-JITTER, JITTER)
	var basin: Vector3 = _basin_in(cell)
	var pick: float = random.randf()
	var kind: int = -1
	for share: float in _land.def.place_shares:
		kind += 1
		pick -= share
		if pick < 0.0:
			break
	if basin.z > 0.0:
		kind = Kind.CAMP
	elif pick >= 0.0:
		return
	var place: Place = Place.new()
	place.kind = kind as Kind
	place.place_seed = random.randi()
	place.turn = random.randf() * TAU
	place.phases = Vector3(random.randf(), random.randf(), random.randf()) * TAU
	place.at = _land.away_from_rivers(at, RIVER_CLEARANCE + (500.0 if place.kind == Kind.LAKE else 0.0))
	if basin.z > 0.0:
		place.at = Vector2(basin.x, basin.y)
	if _land.sea_distance(place.at.x, place.at.y) > -900.0:
		return
	# Water falls where there is height for it; high up there are neither towns nor camps.
	if ring > CELLS and (place.is_settled() or _has_road(place.at)):
		return
	var height: float = _land.plain_height(place.at.x, place.at.y)
	var rough: float = _roughness(place.at, 350.0)
	if rough > 90.0 and place.kind != Kind.LAKE:
		if random.randf() > 0.4:
			return
		place.kind = Kind.FALLS
	elif place.kind == Kind.FALLS and rough < 22.0:
		place.kind = Kind.LAKE
	place.level = height
	match place.kind:
		Kind.VILLAGE:
			place.radius = random.randf_range(190.0, 260.0)
		Kind.TOWN:
			place.radius = random.randf_range(330.0, 420.0)
		Kind.CAMP:
			place.radius = 230.0
		Kind.CASTLE:
			place.radius = 330.0
		Kind.LAKE:
			place.radius = random.randf_range(330.0, 480.0 if ring == 1 else 800.0)
			place.level = _lowest(place.at, place.radius * 1.3) + 1.0
		Kind.FALLS:
			place.radius = 230.0
			place.drop = random.randf_range(85.0, 140.0)
			place.level = maxf(height - place.drop * 0.55, _land.def.river_level + 4.0)
			place.turn = _downhill(place.at)
	if place.is_settled():
		place.level = maxf(place.level, _land.def.river_level + 5.0)
	places.append(place)
	_by_cell[cell] = place


## True where a road or railway leads past closer than a lake of the open country may come.
func _has_road(at: Vector2) -> bool:
	var area: Rect2 = Rect2(at, Vector2.ZERO).grow(800.0 * 1.35 + WILD_CLEARANCE)
	return not segments(area, [RoadKind.ROAD, RoadKind.RAIL]).is_empty()


## The basin of the land (`WideLandDef.basins`) whose middle lies in this square; zero without one.
func _basin_in(cell: Vector2i) -> Vector3:
	for basin: Vector3 in _land.def.basins:
		if Vector2i((Vector2(basin.x, basin.y) / CELL).round()) == cell:
			return basin
	return Vector3.ZERO


func _lowest(at: Vector2, radius: float) -> float:
	var low: float = INF
	for i: int in 12:
		var spot: Vector2 = at + Vector2.from_angle(TAU * i / 12.0) * radius
		low = minf(low, _land.plain_height(spot.x, spot.y))
	return low


func _roughness(at: Vector2, radius: float) -> float:
	var low: float = INF
	var high: float = -INF
	for i: int in 8:
		var spot: Vector2 = at + Vector2.from_angle(TAU * i / 8.0) * radius
		var height: float = _land.plain_height(spot.x, spot.y)
		low = minf(low, height)
		high = maxf(high, height)
	return high - low


func _downhill(at: Vector2) -> float:
	var span: float = 450.0
	var fall: Vector2 = Vector2(
		_land.plain_height(at.x - span, at.y) - _land.plain_height(at.x + span, at.y),
		_land.plain_height(at.x, at.y - span) - _land.plain_height(at.x, at.y + span)
	)
	return fall.angle()
