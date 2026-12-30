# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## What stands on the generated land (M8-96): one place for each square of 4 km, the roads between the settlements and
## the bridges where a road crosses a river. Everything is worked out once at load time from the seed and never changes
## afterwards, so worker threads may read it.
class_name WidePlaces
extends RefCounted

enum Kind { VILLAGE, TOWN, LAKE, FALLS, CAMP, CASTLE }

const CELL: float = 4000.0
## Squares on each side of the middle one: places as far as somebody at the edge of the flying area can see.
const CELLS: int = 7
const JITTER: float = 650.0
## Distance of the first places from the middle of the map, clear of the authored terrain.
const FIRST_RING: float = 5300.0
## Farthest effect of a place on the ground, metres.
const REACH: float = 1700.0
const ROAD_STEP: float = 40.0
const MAX_ROAD: float = 7600.0
const MAX_SLOPE: float = 0.3
## Other ways to try when the straight one is blocked: how far the middle of a road is moved aside, by its length.
const DETOURS: PackedFloat32Array = [0.0, 0.17, -0.17, 0.32, -0.32]
const ROAD_HALF_WIDTH: float = 3.8
## From the middle of a bridge to the end of its deck, to the foot of its ramps, and to where the road turns towards it.
const BRIDGE_HALF: float = 75.0
const RAMP_END: float = 155.0
const BRIDGE_APPROACH: float = 330.0
const DECK_ABOVE_WATER: float = 8.0
## Squares of the lattice on which `_find_way` looks for a road through mountains.
const LATTICE: float = 200.0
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

	## Height of the deck and the ramps; -INF beside them.
	func height_at(point: Vector2) -> float:
		var local: Vector2 = (point - Vector2(at.x, at.z)).rotated(-turn)
		if absf(local.y) > ROAD_HALF_WIDTH + 1.0 or absf(local.x) > RAMP_END:
			return -INF
		var foot: float = feet.x if local.x < 0.0 else feet.y
		return lerpf(at.y, foot, clampf((absf(local.x) - BRIDGE_HALF) / (RAMP_END - BRIDGE_HALF), 0.0, 1.0))


class Road:
	extends RefCounted
	var points: PackedVector2Array = PackedVector2Array()
	var box: Rect2
	var is_rail: bool = false


var places: Array[Place] = []
var roads: Array[Road] = []
var bridges: Array[Bridge] = []

var _land: WideGround
var _by_cell: Dictionary[Vector2i, Place] = {}


func _init(land: WideGround) -> void:
	_land = land
	for j: int in range(-CELLS, CELLS + 1):
		for i: int in range(-CELLS, CELLS + 1):
			_found(Vector2i(i, j))
	_land = null


## Roads need the finished ground, so they come after the places have been handed to it. The ground owns this object,
## which therefore keeps no reference to it.
func connect_places(land: WideGround) -> void:
	_land = land
	for cell: Vector2i in _by_cell:
		for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var next: Place = _by_cell.get(cell + step)
			if next != null and next.is_settled() and _by_cell[cell].is_settled():
				_connect(_by_cell[cell].at, next.at, _by_cell[cell].place_seed)
	for place: Place in places:
		if place.is_settled() and not _has_road(place.at):
			_connect_to_nearest(place.at, Vector2.ZERO, 3, false)
	# Every road and railway of the authored map goes on to a settlement.
	for end: Vector2 in _land.def.road_ends:
		_connect_to_nearest(end, _way_out(end), 12, false)
	for end: Vector2 in _land.def.rail_ends:
		_connect_to_nearest(end, _way_out(end), 12, true)
	_land = null


func _has_road(at: Vector2) -> bool:
	for road: Road in roads:
		if road.points[0].distance_to(at) < 1.0 or road.points[road.points.size() - 1].distance_to(at) < 1.0:
			return true
	return false


## Tries the nearest settlements in turn, at most `tries`. `lead` = direction in which the road has to start.
func _connect_to_nearest(from: Vector2, lead: Vector2, tries: int, is_rail: bool) -> void:
	var near_by: Array[Place] = places.filter(
		func(place: Place) -> bool:
			var way: Vector2 = place.at - from
			return (
				place.is_settled()
				and way.length() > 1.0
				and way.normalized().dot(lead) > (-1.5 if lead == Vector2.ZERO else 0.1)
			)
	)
	near_by.sort_custom(
		func(a: Place, b: Place) -> bool: return a.at.distance_squared_to(from) < b.at.distance_squared_to(from)
	)
	for place: Place in near_by.slice(0, tries):
		if _connect(from, place.at, 100, lead, is_rail):
			return
	if lead != Vector2.ZERO:
		_find_way(from, lead, near_by, is_rail)


## A winding road through the mountains, for the few ends without a simple way: the shortest one on a lattice
## that is nowhere steep.
func _find_way(from: Vector2, lead: Vector2, goals: Array[Place], is_rail: bool) -> void:
	var half: int = int(MAX_ROAD / LATTICE)
	var side: int = 2 * half + 1
	var start: Vector2 = from + lead * 2.0 * LATTICE
	var grid: AStar2D = AStar2D.new()
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(side * side)
	for j: int in side:
		for i: int in side:
			var at: Vector2 = start + Vector2(i - half, j - half) * LATTICE
			if (at - from).dot(lead) < LATTICE or _land.water(at.x, at.y, near(Rect2(at, Vector2.ZERO))) > -120.0:
				continue
			var id: int = j * side + i
			heights[id] = _land.height_at(at.x, at.y)
			grid.add_point(id, at)
			for step: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1)]:
				var other: int = (j + step.y) * side + i + step.x
				if i + step.x < 0 or i + step.x >= side or not grid.has_point(other):
					continue
				if absf(heights[id] - heights[other]) < 0.22 * LATTICE * Vector2(step).length():
					grid.connect_points(id, other)
	var middle: int = half * side + half
	if not grid.has_point(middle):
		return
	for goal: Place in goals:
		var last: int = grid.get_closest_point(goal.at)
		var way: PackedVector2Array = grid.get_point_path(middle, last)
		if way.is_empty() or grid.get_point_position(last).distance_to(goal.at) > LATTICE:
			continue
		way.insert(0, from)
		way[-1] = goal.at
		var road: Road = Road.new()
		road.is_rail = is_rail
		road.points = _rounded(_rounded(_rounded(way)))
		road.box = Rect2(from, Vector2.ZERO)
		for at: Vector2 in road.points:
			road.box = road.box.expand(at)
		roads.append(road)
		return


## Cuts the corners of a line; its two ends stay.
static func _rounded(line: PackedVector2Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([line[0]])
	for i: int in line.size() - 1:
		out.append(line[i].lerp(line[i + 1], 0.25))
		out.append(line[i].lerp(line[i + 1], 0.75))
	out.append(line[-1])
	return out


static func _way_out(end: Vector2) -> Vector2:
	return Vector2(signf(end.x), 0.0) if absf(end.x) > absf(end.y) else Vector2(0.0, signf(end.y))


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


## Builds a road with a gentle bend, or with a wider one where that would have to climb a mountain or swim through a
## lake or the sea. False when there is no way.
func _connect(from: Vector2, to: Vector2, road_seed: int, lead: Vector2 = Vector2.ZERO, is_rail: bool = false) -> bool:
	if from.distance_to(to) > MAX_ROAD:
		return false
	var bend: float = (float(road_seed % 200) / 100.0 - 1.0) * 0.1
	for detour: float in DETOURS:
		if _lay(from, to, bend + detour, lead, is_rail):
			return true
	return false


func _lay(from: Vector2, to: Vector2, bend: float, lead: Vector2, is_rail: bool) -> bool:
	var length: float = from.distance_to(to)
	var middle: Vector2 = (from + to) * 0.5 + (to - from).orthogonal() * bend
	var first: Vector2 = from.lerp(middle, 0.667) if lead == Vector2.ZERO else from + lead * minf(length * 0.3, 1500.0)
	var second: Vector2 = to.lerp(middle, 0.667)
	var road: Road = Road.new()
	road.is_rail = is_rail
	var steps: int = ceili(length * (1.0 + absf(bend)) / ROAD_STEP)
	var entries: PackedVector2Array = PackedVector2Array()
	var is_wet: bool = false
	var before: float = _land.height_at(from.x, from.y)
	for i: int in steps + 1:
		var at: Vector2 = from.bezier_interpolate(first, second, to, float(i) / steps)
		var height: float = _land.height_at(at.x, at.y)
		if absf(height - before) > MAX_SLOPE * ROAD_STEP * 1.2:
			return false
		before = height
		if _land.river_distance(at.x, at.y) > 0.0:
			if i == 0 or i == steps:
				return false
			if not is_wet:
				entries.append(road.points[i - 1])
			is_wet = true
		elif _land.water(at.x, at.y, near(Rect2(at, Vector2.ZERO))) > 0.0:
			return false
		else:
			is_wet = false
		road.points.append(at)
	var crossings: Array[Bridge] = []
	for entry: Vector2 in entries:
		var bridge: Bridge = _bridge_over(entry, to - from)
		if bridge == null or not _lead_over(road, bridge):
			return false
		crossings.append(bridge)
	road.box = Rect2(from, Vector2.ZERO)
	for at: Vector2 in road.points:
		road.box = road.box.expand(at)
	roads.append(road)
	bridges.append_array(crossings)
	return true


## A bridge straight across the river near `bank`, a dry point just before the water; null where the river bends too
## much for it or runs along the road.
func _bridge_over(bank: Vector2, way: Vector2) -> Bridge:
	var here: float = _land.river_distance(bank.x, bank.y)
	var across: Vector2 = (
		Vector2(
			_land.river_distance(bank.x + 4.0, bank.y) - _land.river_distance(bank.x - 4.0, bank.y),
			_land.river_distance(bank.x, bank.y + 4.0) - _land.river_distance(bank.x, bank.y - 4.0)
		)
		. normalized()
	)
	if across.dot(way.normalized()) < 0.45:
		return null
	var width: float = 0.0
	while width < 2.0 * BRIDGE_HALF:
		var spot: Vector2 = bank + across * (width - here)
		if width > 10.0 and _land.river_distance(spot.x, spot.y) <= 0.0:
			break
		width += 2.0
	var middle: Vector2 = bank + across * (width * 0.5 - here)
	for side: float in [-BRIDGE_HALF, BRIDGE_HALF]:
		var end: Vector2 = middle + across * side
		if _land.river_distance(end.x, end.y) > -4.0:
			return null
	var bridge: Bridge = Bridge.new()
	bridge.at = Vector3(middle.x, _land.height_at(middle.x, middle.y) + DECK_ABOVE_WATER, middle.y)
	bridge.turn = across.angle()
	var foot: Vector2 = middle - across * RAMP_END
	var other: Vector2 = middle + across * RAMP_END
	bridge.feet = Vector2(_land.height_at(foot.x, foot.y), _land.height_at(other.x, other.y))
	return bridge


## Bends the road so that it comes to the bridge along its axis, runs up the ramp, over the deck and down again.
func _lead_over(road: Road, bridge: Bridge) -> bool:
	var middle: Vector2 = Vector2(bridge.at.x, bridge.at.z)
	var axis: Vector2 = Vector2.from_angle(bridge.turn)
	var first: int = -1
	var last: int = -1
	for i: int in road.points.size():
		if road.points[i].distance_to(middle) < BRIDGE_APPROACH:
			first = i if first < 0 else first
			last = i
	if first < 2 or last > road.points.size() - 3:
		return false
	var points: PackedVector2Array = road.points.slice(0, first)
	var into: Vector2 = (road.points[first - 1] - road.points[first - 2]).normalized()
	var onwards: Vector2 = (road.points[last + 2] - road.points[last + 1]).normalized()
	_bend_to(points, road.points[first - 1], into, middle - axis * RAMP_END, axis)
	points.append_array([middle - axis * BRIDGE_HALF, middle + axis * BRIDGE_HALF, middle + axis * RAMP_END])
	_bend_to(points, middle + axis * RAMP_END, axis, road.points[last + 1], onwards)
	points.append_array(road.points.slice(last + 2))
	for i: int in range(first, points.size() - (road.points.size() - last - 2)):
		if points[i].distance_to(middle) > BRIDGE_HALF - 1.0 and _land.river_distance(points[i].x, points[i].y) > -4.0:
			return false
	road.points = points
	return true


static func _bend_to(points: PackedVector2Array, from: Vector2, into: Vector2, to: Vector2, onwards: Vector2) -> void:
	var reach: float = from.distance_to(to) * 0.36
	for i: int in range(1, 9):
		points.append(from.bezier_interpolate(from + into * reach, to - onwards * reach, to, i / 8.0))
