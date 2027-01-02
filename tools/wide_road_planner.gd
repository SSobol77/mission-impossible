# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Finds the roads and railways of one generated land (M8-97, docs/18-wide-land.md §3): the cheapest ways on a bent
## lattice of 100 m, where climbing, tight turns and high ground cost and a road that is already there is cheap. So a
## road stays in the valley, goes around a hill at its foot, climbs in serpentines where it has to and joins the others.
extends "res://tools/wide_road_graph.gd"


func plan(p_land: WideGround) -> void:
	land = p_land
	_measure()
	_find_bridges()
	_plan_roads()
	_plan_rails()
	_collect_anchors()
	_lay(_roads, WidePlaces.RoadKind.ROAD)
	_lay(_rails, WidePlaces.RoadKind.RAIL)
	_add_streets()
	_add_station_roads()
	_find_crossings()
	_plan_patrols()


# --- The land as a graph -------------------------------------------------------------------------------------------

# --- Which places are joined ---------------------------------------------------------------------------------------


## Moves the nearest lattice point into the middle of a settlement.
func _enter(place: WidePlaces.Place) -> int:
	var id: int = _nearest(place.at)
	for j: int in range(-2, 3):
		for i: int in range(-2, 3):
			if _at[_nearest(place.at) + j * SIDE + i].distance_to(place.at) < _at[id].distance_to(place.at):
				id = _nearest(place.at) + j * SIDE + i
	_at[id] = place.at
	_height[id] = land.height_at(place.at.x, place.at.y)
	_dry[id] = 1
	_road_price[id] = 1.0
	_pinned[id] = true
	return id


func _plan_roads() -> void:
	var settled: Array[WidePlaces.Place] = land.places.places.filter(
		func(place: WidePlaces.Place) -> bool:
			return place.is_settled() and maxf(absf(place.at.x), absf(place.at.y)) < (HALF - 6) * STEP
	)
	var doors: PackedInt32Array = PackedInt32Array()
	for place: WidePlaces.Place in settled:
		doors.append(_enter(place))
	# The roads of the authored map first: they have the least choice.
	for end: Vector2 in land.def.road_ends:
		if not _lead_out(end, doors, _roads, false):
			failures.append("road end %s" % end)
	var pairs: Array[Vector3] = []
	for a: int in settled.size():
		for b: int in range(a + 1, settled.size()):
			var apart: float = settled[a].at.distance_to(settled[b].at)
			if apart < LONGEST_ROAD:
				pairs.append(Vector3(apart, a, b))
	pairs.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.x < q.x)
	# Length of the way between any two settlements over the roads so far.
	var reach: Dictionary[int, Dictionary] = {}
	for a: int in settled.size():
		reach[a] = {}
	for pair: Vector3 in pairs:
		var a: int = int(pair.y)
		var b: int = int(pair.z)
		if _travel(reach, a, b) < DETOUR * pair.x:
			continue
		var way: PackedInt32Array = _way(doors[a], doors[b], false, 5.0 * pair.x + 2500.0)
		if way.is_empty():
			continue
		var length: float = _keep(way, _roads, false)
		reach[a][b] = length
		reach[b][a] = length
		_routes.append(way)
	_plan_passes(settled, doors, reach)
	for a: int in settled.size():
		if not _roads.has(doors[a]):
			_reach_somehow(a, settled, doors)
		if not _roads.has(doors[a]):
			failures.append("no road to %s at %s" % [WidePlaces.Kind.keys()[settled[a].kind], settled[a].at.round()])


## Roads over the mountains, in serpentines on both sides: there the height itself costs little, only the climb.
func _plan_passes(
	settled: Array[WidePlaces.Place], doors: PackedInt32Array, reach: Dictionary[int, Dictionary]
) -> void:
	var pairs: Array[Vector3] = []
	for a: int in settled.size():
		for b: int in range(a + 1, settled.size()):
			var apart: float = settled[a].at.distance_to(settled[b].at)
			var top: float = 0.0
			for k: int in range(1, 20):
				top = maxf(top, _height[_nearest(settled[a].at.lerp(settled[b].at, k / 20.0))])
			if apart < LONGEST_PASS and top > maxf(settled[a].level, settled[b].level) + 90.0:
				pairs.append(Vector3(apart, a, b))
	pairs.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.x < q.x)
	var valley_price: PackedFloat32Array = _road_price
	_road_price = _road_price.duplicate()
	for id: int in COUNT:
		if _road_price[id] < BLOCKED:
			_road_price[id] = 1.0 + (_road_price[id] - 1.0) * 0.2
	for pair: Vector3 in pairs:
		var a: int = int(pair.y)
		var b: int = int(pair.z)
		if _travel(reach, a, b) < PASS_DETOUR * pair.x:
			continue
		var way: PackedInt32Array = _way(doors[a], doors[b], false, 5.0 * pair.x)
		if way.is_empty():
			continue
		var length: float = _keep(way, _roads, false)
		reach[a][b] = length
		reach[b][a] = length
		_routes.append(way)
	_road_price = valley_price


## A place in the mountains gets a steep road to one of its neighbours.
func _reach_somehow(number: int, settled: Array[WidePlaces.Place], doors: PackedInt32Array) -> void:
	var others: Array[int] = []
	for b: int in settled.size():
		if b != number and _roads.has(doors[b]):
			others.append(b)
	var at: Vector2 = settled[number].at
	others.sort_custom(
		func(a: int, b: int) -> bool:
			return settled[a].at.distance_squared_to(at) < settled[b].at.distance_squared_to(at)
	)
	for steepest: float in [2.5, 3.2]:
		for b: int in others.slice(0, 5):
			var way: PackedInt32Array = _way(doors[number], doors[b], false, 90000.0, steepest)
			if not way.is_empty():
				_keep(way, _roads, false)
				_routes.append(way)
				return


static func _travel(reach: Dictionary[int, Dictionary], from: int, to: int) -> float:
	var best: Dictionary[int, float] = {from: 0.0}
	var done: Dictionary[int, bool] = {}
	while true:
		var here: int = -1
		for id: int in best:
			if not done.has(id) and (here < 0 or best[id] < best[here]):
				here = id
		if here < 0:
			return INF
		if here == to:
			return best[here]
		done[here] = true
		for next: int in reach[here]:
			var length: float = best[here] + reach[here][next]
			if length < best.get(next, INF):
				best[next] = length
	return INF


## A road or railway of the authored map goes on to the nearest place that it can reach.
func _lead_out(end: Vector2, goals: PackedInt32Array, net: Dictionary[int, PackedInt32Array], is_rail: bool) -> bool:
	var out: Vector2 = Vector2(signf(end.x), 0.0) if absf(end.x) > absf(end.y) else Vector2(0.0, signf(end.y))
	var start: int = _add_gate(end, out, 60.0)
	var gate: int = _add_gate(end + out * 230.0, out, 330.0)
	_pinned[start] = true
	_pinned[gate] = true
	var near_by: Array[int] = []
	near_by.assign(Array(goals))
	near_by.sort_custom(
		func(a: int, b: int) -> bool: return _at[a].distance_squared_to(end) < _at[b].distance_squared_to(end)
	)
	for goal: int in near_by.slice(0, 14):
		if goal in _rails and _rails[goal].size() > 0 and is_rail:
			continue
		var way: PackedInt32Array = _way(gate, goal, is_rail, 6.0 * _at[goal].distance_to(end) + 4000.0)
		if way.is_empty():
			continue
		way.insert(0, start)
		_keep(way, net, is_rail)
		if not is_rail:
			_routes.append(way)
		return true
	return false


## Which way the road runs on the lattice points on it and beside it.
func _mark_road_directions() -> void:
	_road_heading.resize(_at.size())
	_road_heading.fill(255)
	for id: int in _roads:
		if id >= COUNT:
			continue
		var heading: int = _direction(_at[_roads[id][0]] - _at[id])
		for j: int in range(-2, 3):
			for i: int in range(-2, 3):
				var next: int = clampi(id + j * SIDE + i, 0, COUNT - 1)
				if absi(i) + absi(j) < 4 and _road_heading[next] == 255:
					_road_heading[next] = heading
	for id: int in _roads:
		_road_heading[id] = _direction(_at[_roads[id][0]] - _at[id])


## Stations beside villages and towns, joined to long lines: every station has at most one line on each side.
func _plan_rails() -> void:
	_mark_road_directions()
	var gates: Array[Vector2i] = []
	var homes: PackedInt32Array = PackedInt32Array()
	for number: int in land.places.places.size():
		var place: WidePlaces.Place = land.places.places[number]
		if place.kind not in [WidePlaces.Kind.VILLAGE, WidePlaces.Kind.TOWN]:
			continue
		if maxf(absf(place.at.x), absf(place.at.y)) > 24000.0 or not _roads.has(_door_of(place)):
			continue
		var spot: Vector3 = _station_beside(place)
		if spot == Vector3.ZERO:
			continue
		var axis: Vector2 = Vector2.from_angle(spot.z)
		var middle: Vector2 = Vector2(spot.x, spot.y)
		var first: int = _add_gate(middle - axis * PLATFORM_HALF, -axis, 270.0, 0.9)
		var last: int = _add_gate(middle + axis * PLATFORM_HALF, axis, 270.0, 0.9)
		_pinned[first] = true
		_pinned[last] = true
		gates.append(Vector2i(first, last))
		homes.append(number)
		stations.append(Vector4(spot.x, spot.y, spot.z, number))
	# Which end of a station is taken, and which stations hang together.
	var taken: Dictionary[int, bool] = {}
	var group: PackedInt32Array = PackedInt32Array()
	for i: int in gates.size():
		group.append(i)
	for end: Vector2 in land.def.rail_ends:
		var goals: PackedInt32Array = PackedInt32Array()
		for pair: Vector2i in gates:
			for gate: int in [pair.x, pair.y]:
				if not taken.has(gate) and _faces(gate, pair, end):
					goals.append(gate)
		if not _lead_out(end, goals, _rails, true):
			failures.append("rail end %s" % end)
		for gate: int in goals:
			if _rails.has(gate):
				taken[gate] = true
	var pairs: Array[Vector3] = []
	for a: int in gates.size():
		for b: int in range(a + 1, gates.size()):
			var apart: float = _middle_of(gates[a]).distance_to(_middle_of(gates[b]))
			if apart < LONGEST_RAIL:
				pairs.append(Vector3(apart, a, b))
	pairs.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.x < q.x)
	# First the easy ways, then steeper ones to the stations that are still alone.
	for steepest: float in [1.6, 2.6]:
		for pair: Vector3 in pairs:
			var a: int = int(pair.y)
			var b: int = int(pair.z)
			if group[a] == group[b]:
				continue
			var from: int = _end_towards(gates[a], _middle_of(gates[b]))
			var to: int = _end_towards(gates[b], _middle_of(gates[a]))
			if taken.has(from) or taken.has(to):
				continue
			var way: PackedInt32Array = _way(from, to, true, 4.0 * pair.x + 2000.0, steepest)
			if way.is_empty():
				continue
			_keep(way, _rails, true)
			for id: int in way:
				_rail_price[id] = BLOCKED
			taken[from] = true
			taken[to] = true
			var old: int = group[b]
			for i: int in group.size():
				if group[i] == old:
					group[i] = group[a]
	var kept: PackedVector4Array = PackedVector4Array()
	for i: int in gates.size():
		if taken.has(gates[i].x) or taken.has(gates[i].y):
			kept.append(stations[i])
			_keep(PackedInt32Array([gates[i].x, gates[i].y]), _rails, true)
	stations = kept


func _middle_of(pair: Vector2i) -> Vector2:
	return (_at[pair.x] + _at[pair.y]) * 0.5


func _end_towards(pair: Vector2i, goal: Vector2) -> int:
	return pair.x if _at[pair.x].distance_to(goal) < _at[pair.y].distance_to(goal) else pair.y


func _faces(gate: int, pair: Vector2i, goal: Vector2) -> bool:
	return _end_towards(pair, goal) == gate


func _door_of(place: WidePlaces.Place) -> int:
	for id: int in _pinned:
		if _at[id].distance_squared_to(place.at) < 1.0:
			return id
	return -1


## The most level strip beside a settlement, dry and clear of its roads; x, z, direction of the rails.
func _station_beside(place: WidePlaces.Place) -> Vector3:
	var best: Vector3 = Vector3.ZERO
	var least: float = 10.0
	var roads: PackedFloat32Array = PackedFloat32Array()
	for id: int in _roads:
		if _at[id].distance_to(place.at) < place.radius + 350.0:
			for next: int in _roads[id]:
				roads.append_array([_at[id].x, _at[id].y, _at[next].x, _at[next].y])
	for i: int in 24:
		var side: Vector2 = Vector2.from_angle(TAU * i / 24.0)
		var middle: Vector2 = place.at + side * (place.radius + 62.0)
		var axis: Vector2 = side.orthogonal().rotated(0.12 * sin(i * 2.6))
		var low: float = INF
		var high: float = -INF
		var is_free: bool = true
		for k: int in range(-4, 5):
			var spot: Vector2 = middle + axis * k * 35.0
			var near: Array[WidePlaces.Place] = land.places.near(Rect2(spot, Vector2.ZERO))
			var room: float = 105.0 if absi(k) < 3 else (60.0 if absi(k) < 4 else 0.0)
			if land.water(spot.x, spot.y, near) > -40.0 or WidePlaces.distance_to(roads, spot) < room:
				is_free = false
				break
			var height: float = land.height_at(spot.x, spot.y)
			low = minf(low, height)
			high = maxf(high, height)
		if is_free and high - low < least:
			least = high - low
			best = Vector3(middle.x, middle.y, axis.angle())
	return best


# --- From the graph to smooth lines --------------------------------------------------------------------------------


## Cuts a network into lines that run on as straight as they can through its junctions.
func _lay(net: Dictionary[int, PackedInt32Array], kind: WidePlaces.RoadKind) -> void:
	var onward: Dictionary[Vector2i, int] = {}
	var nodes: Dictionary[int, bool] = _pinned.duplicate()
	for id: int in net:
		var free: PackedInt32Array = net[id].duplicate()
		while free.size() > 1:
			var best: Vector2i = Vector2i(-1, -1)
			var straight: float = 0.35
			for a: int in free.size():
				for b: int in range(a + 1, free.size()):
					var bend: float = -(_at[free[a]] - _at[id]).normalized().dot((_at[free[b]] - _at[id]).normalized())
					if bend > straight or free.size() == 2 and net[id].size() == 2:
						straight = bend
						best = Vector2i(a, b)
			if best.x < 0:
				break
			onward[Vector2i(free[best.x], id)] = free[best.y]
			onward[Vector2i(free[best.y], id)] = free[best.x]
			free.remove_at(best.y)
			free.remove_at(best.x)
		if net[id].size() != 2:
			nodes[id] = true
	var done: Dictionary[Vector2i, bool] = {}
	var starts: Array[Vector2i] = []
	for id: int in net:
		for next: int in net[id]:
			if not onward.has(Vector2i(next, id)):
				starts.append(Vector2i(id, next))
	# Roads that leave the authored map start there.
	starts.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			return int(WideTracks._is_inside(_at[a.x])) > int(WideTracks._is_inside(_at[b.x]))
	)
	# What is left are rings without a beginning.
	for id: int in net:
		for next: int in net[id]:
			starts.append(Vector2i(id, next))
	for start: Vector2i in starts:
		if done.has(_edge(start.x, start.y)):
			continue
		var line: PackedInt32Array = PackedInt32Array([start.x, start.y])
		done[_edge(start.x, start.y)] = true
		while onward.has(Vector2i(line[-2], line[-1])):
			var next: int = onward[Vector2i(line[-2], line[-1])]
			if done.has(_edge(line[-1], next)):
				break
			done[_edge(line[-1], next)] = true
			line.append(next)
		_draw(line, kind, nodes)


func _draw(line: PackedInt32Array, kind: WidePlaces.RoadKind, nodes: Dictionary[int, bool]) -> void:
	# A bridge is a straight piece: its ramps and its deck are points of the line.
	var points: PackedVector2Array = PackedVector2Array()
	var numbers: PackedInt32Array = PackedInt32Array()
	var fixed: PackedByteArray = PackedByteArray()
	for i: int in line.size():
		var site: Site = _site_of(line[i], line[i + 1]) if i + 1 < line.size() else null
		var is_end: bool = i == 0 or i == line.size() - 1 or nodes.has(line[i])
		points.append(_at[line[i]])
		numbers.append(line[i])
		fixed.append(1 if is_end or line[i] >= COUNT else 0)
		if site != null:
			var middle: Vector2 = Vector2(site.bridge.at.x, site.bridge.at.z)
			var axis: Vector2 = (middle - _at[line[i]]).normalized()
			for along: float in [
				-site.bridge.ramp_end, -WidePlaces.BRIDGE_HALF, WidePlaces.BRIDGE_HALF, site.bridge.ramp_end
			]:
				points.append(middle + axis * along)
				numbers.append(-1)
				fixed.append(1)
		elif kind == WidePlaces.RoadKind.RAIL and i + 1 < line.size() and _is_station(line[i], line[i + 1]):
			# Straight along the platform, up to both ends.
			for share: float in [0.1, 0.5, 0.9]:
				points.append(_at[line[i]].lerp(_at[line[i + 1]], share))
				numbers.append(-1)
				fixed.append(1)
	points = _relaxed(points, fixed, 40 if kind == WidePlaces.RoadKind.RAIL else 3)
	var start: Vector2 = _wandered(points[0]) if kind == WidePlaces.RoadKind.ROAD else points[0]
	var whole: PackedVector2Array = PackedVector2Array([start])
	var piece: PackedVector2Array = PackedVector2Array([start])
	var from: int = numbers[0]
	for i: int in points.size() - 1:
		var a: Vector2 = points[maxi(i - 1, 0)]
		var d: Vector2 = points[mini(i + 2, points.size() - 1)]
		var span: float = points[i].distance_to(points[i + 1])
		var into: Vector2 = _tangent(a, points[i], points[i + 1]) * span
		var onwards: Vector2 = _tangent(points[i], points[i + 1], d) * span
		var steps: int = maxi(1, ceili(span / 12.0))
		for k: int in range(1, steps + 1):
			var t: float = float(k) / steps
			var spot: Vector2 = points[i + 1] if k == steps else _hermite(points[i], into, points[i + 1], onwards, t)
			if kind == WidePlaces.RoadKind.ROAD:
				spot = _wandered(spot)
			whole.append(spot)
			piece.append(spot)
		if numbers[i + 1] >= 0:
			_pieces[Vector2i(from, numbers[i + 1])] = piece
			from = numbers[i + 1]
			piece = PackedVector2Array([whole[-1]])
	var kept: PackedVector2Array = PackedVector2Array()
	for i: int in points.size():
		if fixed[i] == 1:
			kept.append(_wandered(points[i]) if kind == WidePlaces.RoadKind.ROAD else points[i])
	lines.append(simplified(whole, kept))
	kinds.append(kind)


## Moves a point of a road aside. The shift depends on the place alone, so roads that share a stretch or meet in a
## junction stay together.
func _wandered(spot: Vector2) -> Vector2:
	var free: float = 1.0
	for anchor: Vector3 in _anchors.get(Vector2i((spot / 1000.0).floor()), []):
		free = minf(free, smoothstep(anchor.z, anchor.z + 260.0, spot.distance_to(Vector2(anchor.x, anchor.y))))
		if free <= 0.0:
			return spot
	free *= smoothstep(-55.0, -190.0, land.water(spot.x, spot.y, land.places.near(Rect2(spot, Vector2.ZERO))))
	# On a mountain the way itself bends enough.
	var slope: Vector2 = Vector2(
		land.height_at(spot.x + 50.0, spot.y) - land.height_at(spot.x - 50.0, spot.y),
		land.height_at(spot.x, spot.y + 50.0) - land.height_at(spot.x, spot.y - 50.0)
	)
	free *= smoothstep(0.22, 0.08, slope.length() / 100.0)
	var shift: Vector2 = Vector2(
		_wander.get_noise_2d(spot.x + 7000.0, spot.y), _wander.get_noise_2d(spot.y, spot.x - 7000.0)
	)
	return spot + shift * free * WANDER


## Around these points (x, z, radius) a road keeps its line; by squares of 1 km.
func _collect_anchors() -> void:
	var found: PackedVector3Array = PackedVector3Array()
	for place: WidePlaces.Place in land.places.places:
		if place.is_settled():
			found.append(Vector3(place.at.x, place.at.y, 5.0))
	for bridge: WidePlaces.Bridge in bridges:
		found.append(Vector3(bridge.at.x, bridge.at.z, bridge.ramp_end + BRIDGE_LEAD + 5.0))
	for end: Vector2 in land.def.road_ends:
		found.append(Vector3(end.x, end.y, 240.0))
	for anchor: Vector3 in found:
		var low: Vector2i = Vector2i(
			((Vector2(anchor.x, anchor.y) - Vector2.ONE * (anchor.z + 260.0)) / 1000.0).floor()
		)
		var high: Vector2i = Vector2i(
			((Vector2(anchor.x, anchor.y) + Vector2.ONE * (anchor.z + 260.0)) / 1000.0).floor()
		)
		for j: int in range(low.y, high.y + 1):
			for i: int in range(low.x, high.x + 1):
				var known: PackedVector3Array = _anchors.get(Vector2i(i, j), PackedVector3Array())
				known.append(anchor)
				_anchors[Vector2i(i, j)] = known


func _is_station(from: int, to: int) -> bool:
	var middle: Vector2 = (_at[from] + _at[to]) * 0.5
	for station: Vector4 in stations:
		if Vector2(station.x, station.y).distance_to(middle) < 1.0:
			return true
	return false


static func _tangent(before: Vector2, at: Vector2, after: Vector2) -> Vector2:
	var first: float = maxf(before.distance_to(at), 0.01)
	var second: float = maxf(at.distance_to(after), 0.01)
	if before == at:
		return (after - at) / second
	if after == at:
		return (at - before) / first
	# The nearer neighbour counts more, so that a straight piece stays straight up to its end.
	return ((at - before) / first * second + (after - at) / second * first).normalized()


static func _hermite(a: Vector2, into: Vector2, b: Vector2, onwards: Vector2, t: float) -> Vector2:
	var s: float = t * t * (3.0 - 2.0 * t)
	return a * (1.0 - s) + b * s + into * (t * (1.0 - t) * (1.0 - t)) - onwards * (t * t * (1.0 - t))


## Pulls the corners of the lattice straight; a point that would get wet or climb too much stays.
func _relaxed(points: PackedVector2Array, fixed: PackedByteArray, rounds: int) -> PackedVector2Array:
	var out: PackedVector2Array = points.duplicate()
	for round_number: int in rounds:
		var before: PackedVector2Array = out.duplicate()
		for i: int in range(1, out.size() - 1):
			if fixed[i] == 1:
				continue
			var spot: Vector2 = before[i] * 0.5 + (before[i - 1] + before[i + 1]) * 0.25
			if land.water(spot.x, spot.y, land.places.near(Rect2(spot, Vector2.ZERO))) > -25.0:
				continue
			if _climb(before[i - 1], spot, before[i + 1]) < maxf(0.1, _climb(before[i - 1], before[i], before[i + 1])):
				out[i] = spot
	return out


func _climb(from: Vector2, at: Vector2, to: Vector2) -> float:
	var height: float = land.height_at(at.x, at.y)
	return maxf(
		absf(height - land.height_at(from.x, from.y)) / maxf(from.distance_to(at), 1.0),
		absf(height - land.height_at(to.x, to.y)) / maxf(to.distance_to(at), 1.0)
	)


## Leaves out points that lie within 0.5 m of the line without them; `kept` stay.
static func simplified(line: PackedVector2Array, kept: PackedVector2Array = PackedVector2Array()) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([line[0]])
	var from: int = 0
	for i: int in range(1, line.size()):
		var ends: bool = i == line.size() - 1 or kept.has(line[i]) or line[from].distance_to(line[i + 1]) > 140.0
		if not ends:
			for k: int in range(from + 1, i + 1):
				if Geometry2D.get_closest_point_to_segment(line[k], line[from], line[i + 1]).distance_to(line[k]) > 0.5:
					ends = true
					break
		if ends:
			out.append(line[i])
			from = i
	return out


# --- Streets, stations, crossings ----------------------------------------------------------------------------------


## Rings of houses around the middle: one in a village or castle, two in a town.
func _add_streets() -> void:
	for place: WidePlaces.Place in land.places.places:
		var shares: PackedFloat32Array = PackedFloat32Array()
		match place.kind:
			WidePlaces.Kind.VILLAGE:
				shares = [0.5]
			WidePlaces.Kind.CASTLE:
				shares = [0.74]
			WidePlaces.Kind.TOWN:
				shares = [0.34, 0.7]
		for share: float in shares:
			var ring: PackedVector2Array = PackedVector2Array()
			var is_dry: bool = true
			for i: int in 41:
				var angle: float = TAU * (i % 40) / 40.0
				var wave: float = (
					1.0 + 0.13 * sin(2.0 * angle + place.phases.x) + 0.07 * sin(3.0 * angle + place.phases.y)
				)
				var spot: Vector2 = place.at + Vector2.from_angle(angle) * place.radius * share * wave
				ring.append(spot)
				is_dry = is_dry and land.water(spot.x, spot.y, land.places.near(Rect2(spot, Vector2.ZERO))) < -12.0
			if is_dry:
				lines.append(ring)
				kinds.append(WidePlaces.RoadKind.STREET)


## From the platform into the settlement.
func _add_station_roads() -> void:
	for station: Vector4 in stations:
		var place: WidePlaces.Place = land.places.places[int(station.w)]
		var middle: Vector2 = Vector2(station.x, station.y)
		var axis: Vector2 = Vector2.from_angle(station.z)
		var inwards: Vector2 = axis.orthogonal()
		if inwards.dot(place.at - middle) < 0.0:
			inwards = -inwards
		var start: Vector2 = middle + inwards * 17.0 + axis * 34.0
		var goal: Vector2 = place.at
		var line: PackedVector2Array = PackedVector2Array()
		for i: int in 21:
			line.append(
				start.bezier_interpolate(
					start - axis * 55.0 + inwards * 12.0, goal - inwards * 90.0 + axis * 45.0, goal, i / 20.0
				)
			)
		lines.append(simplified(line))
		kinds.append(WidePlaces.RoadKind.STREET)


func _find_crossings() -> void:
	for a: int in lines.size():
		if kinds[a] != WidePlaces.RoadKind.RAIL:
			continue
		for b: int in lines.size():
			if kinds[b] == WidePlaces.RoadKind.RAIL:
				continue
			for i: int in lines[a].size() - 1:
				for k: int in lines[b].size() - 1:
					if lines[a][i].distance_squared_to(lines[b][k]) > 90000.0:
						continue
					var hit: Variant = Geometry2D.segment_intersects_segment(
						lines[a][i], lines[a][i + 1], lines[b][k], lines[b][k + 1]
					)
					if hit == null:
						continue
					var spot: Vector2 = hit
					var road: float = (lines[b][k + 1] - lines[b][k]).angle()
					crossings.append(Vector4(spot.x, spot.y, road, (lines[a][i + 1] - lines[a][i]).angle()))


## The shortest road of each camp to another settlement.
func _plan_patrols() -> void:
	for place: WidePlaces.Place in land.places.places:
		if place.kind != WidePlaces.Kind.CAMP:
			continue
		var door: int = _door_of(place)
		var best: PackedVector2Array = PackedVector2Array()
		var least: float = INF
		for route: PackedInt32Array in _routes:
			var way: PackedInt32Array = route.duplicate()
			if way[-1] == door:
				way.reverse()
			if way[0] != door or WideTracks._is_inside(_at[way[-1]]):
				continue
			var line: PackedVector2Array = _line_of(way)
			var length: float = 0.0
			for i: int in line.size() - 1:
				length += line[i].distance_to(line[i + 1])
			if length < least:
				least = length
				best = line
		if not best.is_empty():
			patrols.append(simplified(best))


func _line_of(way: PackedInt32Array) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array([_at[way[0]]])
	for i: int in way.size() - 1:
		var piece: PackedVector2Array = _pieces.get(Vector2i(way[i], way[i + 1]), PackedVector2Array())
		if piece.is_empty():
			piece = _pieces[Vector2i(way[i + 1], way[i])].duplicate()
			piece.reverse()
		out.append_array(piece.slice(1))
	return out
