# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The lattice, the prices and the search for the cheapest way that `wide_road_planner.gd` plans with (M8-97).
extends RefCounted

const STEP: float = 100.0
## Lattice points on each side of the middle: 29 km, as far as somebody at the edge of the flying area can see.
const HALF: int = 290
const SIDE: int = 2 * HALF + 1
const COUNT: int = SIDE * SIDE
const BLOCKED: float = 1.0e9
## The sixteen directions in the order of their angles.
const DIRS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(2, 1),
	Vector2i(1, 1),
	Vector2i(1, 2),
	Vector2i(0, 1),
	Vector2i(-1, 2),
	Vector2i(-1, 1),
	Vector2i(-2, 1),
	Vector2i(-1, 0),
	Vector2i(-2, -1),
	Vector2i(-1, -1),
	Vector2i(-1, -2),
	Vector2i(0, -1),
	Vector2i(1, -2),
	Vector2i(1, -1),
	Vector2i(2, -1)
]
## Metres that a turn costs, by eighths of a half circle.
const ROAD_TURNS: PackedFloat32Array = [0.0, 6.0, 30.0, 80.0, 150.0, 230.0, 330.0, BLOCKED, BLOCKED]
const RAIL_TURNS: PackedFloat32Array = [0.0, 25.0, 160.0, BLOCKED, BLOCKED, BLOCKED, BLOCKED, BLOCKED, BLOCKED]
## Climb that is easy, metres per metre; up to twice as much is allowed and dear.
const ROAD_GRADE: float = 0.10
const RAIL_GRADE: float = 0.045
const BUCKET: float = 25.0
const BRIDGE_COST: float = 700.0
const BRIDGE_LEAD: float = 90.0
const REUSE: float = 0.5
## A second road between two settlements is built only where the way over the others is this much longer.
const DETOUR: float = 1.9
const LONGEST_ROAD: float = 7600.0
## Settlements on two sides of a mountain get a pass road when the way around is this much longer.
const LONGEST_PASS: float = 12500.0
const PASS_DETOUR: float = 2.2
const LONGEST_RAIL: float = 13000.0
## Roads wander this far to both sides, in bends of about half a kilometre; not beside water and fixed pieces.
const WANDER: float = 62.0
const PLATFORM_HALF: float = 110.0


class Site:
	extends RefCounted
	var bridge: WidePlaces.Bridge
	var is_rail: bool
	## Numbers of its two ends in the graph.
	var ends: Vector2i


var land: WideGround
var lines: Array[PackedVector2Array] = []
var kinds: PackedInt32Array = PackedInt32Array()
var bridges: Array[WidePlaces.Bridge] = []
var stations: PackedVector4Array = PackedVector4Array()
var crossings: PackedVector4Array = PackedVector4Array()
var patrols: Array[PackedVector2Array] = []
var failures: PackedStringArray = PackedStringArray()

var _bend: FastNoiseLite = FastNoiseLite.new()
var _wander: FastNoiseLite = FastNoiseLite.new()
var _at: PackedVector2Array = PackedVector2Array()
var _height: PackedFloat32Array = PackedFloat32Array()
## 0 = water or the authored map, 1 = dry with water not far away, 2 = nothing but land around.
var _dry: PackedByteArray = PackedByteArray()
## Whether the straight way between two points close to the water stays dry.
var _dry_ways: Dictionary[Vector2i, bool] = {}
var _road_price: PackedFloat32Array = PackedFloat32Array()
var _rail_price: PackedFloat32Array = PackedFloat32Array()
var _sites: Array[Site] = []
## Lattice points beside the end of a bridge or of another fixed piece, and the other way round.
var _gates: Dictionary[int, PackedInt32Array] = {}
var _used: PackedByteArray = PackedByteArray()
var _used_edges: Dictionary[Vector2i, bool] = {}
## Neighbours in the finished network, by kind.
var _roads: Dictionary[int, PackedInt32Array] = {}
var _rails: Dictionary[int, PackedInt32Array] = {}
## Points that smoothing leaves alone.
var _pinned: Dictionary[int, bool] = {}
## Smooth line of every edge of the network.
var _pieces: Dictionary[Vector2i, PackedVector2Array] = {}
var _cost: PackedFloat32Array = PackedFloat32Array()
var _from: PackedInt32Array = PackedInt32Array()
var _heading: PackedByteArray = PackedByteArray()
## Direction of the road on a lattice point, 255 without one.
var _road_heading: PackedByteArray = PackedByteArray()
var _routes: Array[PackedInt32Array] = []
var _anchors: Dictionary[Vector2i, PackedVector3Array] = {}


func _measure() -> void:
	_bend.seed = land.def.land_seed * 16 + 9
	_bend.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_bend.frequency = 1.0 / 1100.0
	_bend.fractal_octaves = 2
	_wander.seed = _bend.seed + 1
	_wander.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_wander.fractal_type = FastNoiseLite.FRACTAL_NONE
	_wander.frequency = 1.0 / 620.0
	_at.resize(COUNT)
	_height.resize(COUNT)
	_dry.resize(COUNT)
	_road_price.resize(COUNT)
	_rail_price.resize(COUNT)
	_used.resize(COUNT)
	var rows: Array[Array] = []
	rows.resize(SIDE)
	var task: int = WorkerThreadPool.add_group_task(func(j: int) -> void: rows[j] = _measure_row(j), SIDE)
	WorkerThreadPool.wait_for_group_task_completion(task)
	for j: int in SIDE:
		for i: int in SIDE:
			_at[j * SIDE + i] = rows[j][0][i]
			_height[j * SIDE + i] = rows[j][1][i]
			_dry[j * SIDE + i] = rows[j][2][i]
	# Low ground around each point: whatever stands above it is a hill, and a road goes around it.
	var low: PackedFloat32Array = _lowest(_lowest(_height, 1), SIDE)
	for id: int in COUNT:
		if _dry[id] == 0:
			_road_price[id] = BLOCKED
			_rail_price[id] = BLOCKED
			continue
		var hill: float = clampf((_height[id] - low[id] - 6.0) / 40.0, 0.0, 4.0)
		var wild: float = 0.9 * absf(_bend.get_noise_2d(_at[id].x * 1.7 + 5000.0, _at[id].y * 1.7))
		_road_price[id] = 1.0 + 0.9 * hill + wild
		_rail_price[id] = 1.0 + 1.3 * hill + 0.5 * wild
	for place: WidePlaces.Place in land.places.places:
		if place.is_settled():
			_price_place(place)


func _measure_row(j: int) -> Array:
	var spots: PackedVector2Array = PackedVector2Array()
	var heights: PackedFloat32Array = PackedFloat32Array()
	var dry: PackedByteArray = PackedByteArray()
	var row: float = (j - HALF) * STEP
	var near: Array[WidePlaces.Place] = []
	for i: int in SIDE:
		var raw: Vector2 = Vector2((i - HALF) * STEP, row)
		if i % 10 == 0:
			near = land.places.near(Rect2(raw, Vector2(STEP * 10.0, 0.0)).grow(120.0))
		var away: Vector2 = Vector2(_bend.get_noise_2d(raw.x, raw.y), _bend.get_noise_2d(raw.y + 9000.0, raw.x))
		var spot: Vector2 = raw + away * 110.0
		spots.append(spot)
		heights.append(land.node_height(spot.x, spot.y, near))
		var is_open: bool = maxf(absf(spot.x), absf(spot.y)) > WideGround.MAP_HALF + 130.0
		var wet: float = land.water(spot.x, spot.y, near)
		dry.append(0 if not is_open or wet > -45.0 else (1 if wet > -240.0 else 2))
	return [spots, heights, dry]


## The lowest value within 1200 m along rows (`stride` 1) or columns.
static func _lowest(values: PackedFloat32Array, stride: int) -> PackedFloat32Array:
	var out: PackedFloat32Array = values.duplicate()
	# Doubling the window: 1, 2, 4, 8 and 12 points to each side.
	for reach: int in [1, 2, 4, 5]:
		var before: PackedFloat32Array = out.duplicate()
		var shift: int = reach * stride
		for id: int in range(shift, COUNT - shift):
			out[id] = minf(before[id], minf(before[id - shift], before[id + shift]))
	return out


## Roads keep out of camps and castles, railways out of every settlement; the ends of the ways are open (`_way`).
func _price_place(place: WidePlaces.Place) -> void:
	var reach: int = ceili(place.radius * 1.4 / STEP) + 2
	var middle: int = _nearest(place.at)
	for j: int in range(-reach, reach + 1):
		for i: int in range(-reach, reach + 1):
			var id: int = middle + j * SIDE + i
			if id < 0 or id >= COUNT:
				continue
			var distance: float = _at[id].distance_to(place.at)
			if distance < place.radius * 0.9 and place.kind in [WidePlaces.Kind.CAMP, WidePlaces.Kind.CASTLE]:
				_road_price[id] *= 2.5
			if distance < place.radius + 25.0:
				_rail_price[id] = BLOCKED


static func _nearest(spot: Vector2) -> int:
	var cell: Vector2i = Vector2i((spot / STEP).round())
	return (clampi(cell.y, -HALF + 2, HALF - 2) + HALF) * SIDE + clampi(cell.x, -HALF + 2, HALF - 2) + HALF


## A new point outside the lattice, joined to the lattice points in front of it.
func _add_gate(spot: Vector2, out: Vector2, reach: float = 190.0, least: float = 0.75) -> int:
	var id: int = _at.size()
	_at.append(spot)
	_height.append(land.road_height(spot.x, spot.y))
	_road_price.append(1.0)
	_rail_price.append(1.0)
	_used.append(0)
	var found: PackedInt32Array = PackedInt32Array()
	var middle: int = _nearest(spot + out * reach * 0.6)
	for j: int in range(-3, 4):
		for i: int in range(-3, 4):
			var other: int = middle + j * SIDE + i
			var way: Vector2 = _at[other] - spot
			if _dry[other] > 0 and way.length() < reach and way.length() > 40.0 and way.normalized().dot(out) > least:
				found.append(other)
				_link(other, id)
	_gates[id] = found
	return id


func _link(from: int, to: int) -> void:
	var known: PackedInt32Array = _gates.get(from, PackedInt32Array())
	if not known.has(to):
		known.append(to)
	_gates[from] = known


## Every place where a bridge would stand well, along all rivers and the canal.
func _find_bridges() -> void:
	if land.def.river_spacing <= 0.0:
		return
	var rivers: int = ceili(HALF * STEP / land.def.river_spacing)
	for number: int in range(-rivers, rivers + 1):
		if number == 0 and not land.def.has_map_river:
			continue
		for k: int in range(-140, 141):
			_try_site(land.river_middle(number, k * 200.0))
	if land.def.canal_end != Vector2.ZERO:
		for k: int in range(5, 60):
			var x: float = land.def.canal_end.x + k * 200.0
			_try_site(Vector2(x, land.canal_middle(x)))


func _try_site(middle: Vector2) -> void:
	if maxf(absf(middle.x), absf(middle.y)) > (HALF - 8) * STEP:
		return
	if (
		maxf(absf(middle.x), absf(middle.y)) < WideGround.MAP_HALF + 500.0
		or land.river_distance(middle.x, middle.y) < 8.0
	):
		return
	var flow: Vector2 = Vector2.ZERO
	for i: int in 16:
		# The river runs where the water goes on.
		var way: Vector2 = Vector2.from_angle(PI * i / 16.0)
		var ahead: Vector2 = middle + way * 110.0
		var back: Vector2 = middle - way * 110.0
		var wet: float = land.river_distance(ahead.x, ahead.y) + land.river_distance(back.x, back.y)
		if flow == Vector2.ZERO or wet > flow.length():
			flow = way * maxf(wet, 0.01)
	var axis: Vector2 = flow.normalized().orthogonal()
	for is_rail: bool in [false, true]:
		var bridge: WidePlaces.Bridge = _bridge_at(middle, axis, is_rail)
		if bridge == null:
			continue
		var site: Site = Site.new()
		site.bridge = bridge
		site.is_rail = is_rail
		var lead: float = bridge.ramp_end + BRIDGE_LEAD
		var reach: float = 270.0 if is_rail else 190.0
		var least: float = 0.9 if is_rail else 0.75
		var first: int = _add_gate(middle - axis * lead, -axis, reach, least)
		var last: int = _add_gate(middle + axis * lead, axis, reach, least)
		site.ends = Vector2i(first, last)
		_link(first, last)
		_link(last, first)
		_sites.append(site)


func _bridge_at(middle: Vector2, axis: Vector2, is_rail: bool) -> WidePlaces.Bridge:
	var bridge: WidePlaces.Bridge = WidePlaces.Bridge.new()
	bridge.turn = axis.angle()
	bridge.ramp_end = WidePlaces.RAIL_RAMP_END if is_rail else WidePlaces.RAMP_END
	bridge.at = Vector3(
		middle.x, snappedf(land.height_at(middle.x, middle.y) + WidePlaces.DECK_ABOVE_WATER, 0.01), middle.y
	)
	var feet: PackedFloat32Array = PackedFloat32Array()
	for side: float in [-1.0, 1.0]:
		var before: float = bridge.at.y
		for along: float in range(WidePlaces.BRIDGE_HALF, bridge.ramp_end + BRIDGE_LEAD + 1.0, 10.0):
			var spot: Vector2 = middle + axis * side * along
			if land.water(spot.x, spot.y, land.places.near(Rect2(spot, Vector2.ZERO))) > -4.0:
				return null
		var foot: Vector2 = middle + axis * side * bridge.ramp_end
		var height: float = land.height_at(foot.x, foot.y)
		if absf(height - before) > (0.055 if is_rail else 0.13) * (bridge.ramp_end - WidePlaces.BRIDGE_HALF):
			return null
		# The ground must not stand above the ramp.
		for k: int in 5:
			var spot: Vector2 = middle + axis * side * lerpf(WidePlaces.BRIDGE_HALF, bridge.ramp_end, k / 5.0)
			if land.height_at(spot.x, spot.y) > lerpf(before, height, k / 5.0) + 0.6:
				return null
		var lead: Vector2 = foot + axis * side * BRIDGE_LEAD
		if absf(land.height_at(lead.x, lead.y) - height) > (0.07 if is_rail else 0.2) * BRIDGE_LEAD:
			return null
		feet.append(height)
	bridge.feet = Vector2(feet[0], feet[1])
	return bridge


# --- The cheapest way ----------------------------------------------------------------------------------------------


## Numbers of the points of the cheapest way; empty when there is none that costs less than `most` metres.
## `steepest` = the greatest climb as a multiple of the easy one.
func _way(from: int, to: int, is_rail: bool, most: float, steepest: float = 2.0) -> PackedInt32Array:
	var prices: PackedFloat32Array = _rail_price if is_rail else _road_price
	var turns: PackedFloat32Array = RAIL_TURNS if is_rail else ROAD_TURNS
	var easy: float = RAIL_GRADE if is_rail else ROAD_GRADE
	var goal: Vector2 = _at[to]
	_cost.resize(_at.size())
	_cost.fill(INF)
	_from.resize(_at.size())
	_from.fill(-1)
	_heading.resize(_at.size())
	_heading.fill(255)
	var buckets: Dictionary[int, PackedInt32Array] = {}
	var least: float = 0.95 if is_rail else 0.62
	var now: int = int(_at[from].distance_to(goal) * least / BUCKET)
	var last: int = now
	_cost[from] = 0.0
	buckets[now] = PackedInt32Array([from])
	var closed: PackedByteArray = PackedByteArray()
	closed.resize(_at.size())
	while now <= last:
		if not buckets.has(now) or buckets[now].is_empty():
			buckets.erase(now)
			now += 1
			continue
		var open: PackedInt32Array = buckets[now]
		var id: int = open[-1]
		open.resize(open.size() - 1)
		buckets[now] = open
		if closed[id] == 1:
			continue
		closed[id] = 1
		if id == to:
			return _trace(from, to)
		var spent: float = _cost[id]
		if spent > most:
			return PackedInt32Array()
		var next: PackedInt32Array = PackedInt32Array()
		var heading: int = _heading[id]
		if id < COUNT:
			for d: int in 16:
				next.append(id + DIRS[d].y * SIDE + DIRS[d].x)
		var gates: PackedInt32Array = _gates.get(id, PackedInt32Array())
		var own: int = next.size()
		next.append_array(gates)
		var here: Vector2 = _at[id]
		for k: int in next.size():
			var other: int = next[k]
			if other < 0 or (k < own and other >= COUNT) or closed[other] == 1 or prices[other] >= BLOCKED:
				if other != to:
					continue
			var length: float = here.distance_to(_at[other])
			if k < own and length > 400.0:
				continue
			var price: float = 0.0
			var d: int = k if k < own else 255
			if k >= own and id >= COUNT and other >= COUNT:
				price = _over_bridge(id, other, is_rail)
				if price >= BLOCKED:
					continue
			else:
				var steep: float = absf(_height[other] - _height[id]) / (length * easy)
				if d % 2 == 1 and d < 16:
					# A long step passes between two lattice points: the ground there counts as well.
					var before: Vector2i = DIRS[d - 1] if d % 4 == 1 else DIRS[(d + 1) % 16]
					var beside: Vector2i = DIRS[d] - before
					var halfway: float = (
						(_height[id + before.y * SIDE + before.x] + _height[id + beside.y * SIDE + beside.x]) * 0.5
					)
					var most_climb: float = maxf(absf(halfway - _height[id]), absf(halfway - _height[other]))
					steep = maxf(steep, 2.0 * most_climb / (length * easy))
				if steep > steepest or not _is_dry_way(id, other):
					continue
				var each: float = 0.5 * (minf(prices[id], 12.0) + minf(prices[other], 12.0))
				price = length * each * (1.0 + 0.8 * steep * steep + (6.0 * (steep - 1.0) if steep > 1.0 else 0.0))
				if d < 16:
					if heading < 16:
						var turn: int = absi(heading - d)
						price += turns[mini(turn, 16 - turn)]
					if is_rail and _road_heading[other] < 16:
						# Across a road, but not along it: crossings with narrow angles look and are bad.
						var narrow: int = absi(d - _road_heading[other]) % 8
						price += length * [7.0, 5.0, 1.5, 0.0, 0.0][mini(narrow, 8 - narrow)]
				elif is_rail and heading < 16:
					var bend: float = absf(
						angle_difference(Vector2(DIRS[heading]).angle(), (_at[other] - here).angle())
					)
					if bend > 0.5:
						continue
				elif is_rail and _from[id] >= 0:
					if absf(angle_difference((here - _at[_from[id]]).angle(), (_at[other] - here).angle())) > 0.5:
						continue
			if not is_rail and _used[id] == 1 and _used[other] == 1 and _used_edges.has(_edge(id, other)):
				price *= REUSE
			var total: float = spent + price
			if total >= _cost[other]:
				continue
			_cost[other] = total
			_from[other] = id
			_heading[other] = d if d < 16 else _direction(_at[other] - here)
			var bucket: int = maxi(now, int((total + _at[other].distance_to(goal) * least) / BUCKET))
			var list: PackedInt32Array = buckets.get(bucket, PackedInt32Array())
			list.append(other)
			buckets[bucket] = list
			last = maxi(last, bucket)
	return PackedInt32Array()


func _is_dry_way(from: int, to: int) -> bool:
	if from < COUNT and to < COUNT and (_dry[from] == 2 or _dry[to] == 2):
		return true
	var key: Vector2i = _edge(from, to)
	if not _dry_ways.has(key):
		var is_dry: bool = true
		for share: float in [0.2, 0.35, 0.5, 0.65, 0.8]:
			var spot: Vector2 = _at[from].lerp(_at[to], share)
			is_dry = is_dry and land.water(spot.x, spot.y, land.places.near(Rect2(spot, Vector2.ZERO))) < -30.0
		_dry_ways[key] = is_dry
	return _dry_ways[key]


static func _direction(way: Vector2) -> int:
	return posmod(roundi(way.angle() / (TAU / 16.0)), 16)


func _over_bridge(from: int, to: int, is_rail: bool) -> float:
	var site: Site = _site_of(from, to)
	if site == null or site.is_rail != is_rail:
		return BLOCKED
	var middle: Vector2 = Vector2(site.bridge.at.x, site.bridge.at.z)
	for bridge: WidePlaces.Bridge in bridges:
		var apart: float = middle.distance_to(Vector2(bridge.at.x, bridge.at.z))
		if apart > 1.0 and apart < 700.0 or apart < 1.0 and is_rail:
			return BLOCKED
	return 2.0 * site.bridge.ramp_end + BRIDGE_COST


func _site_of(from: int, to: int) -> Site:
	var number: int = (mini(from, to) - COUNT) / 2
	if number < 0 or number >= _sites.size() or _sites[number].ends != Vector2i(mini(from, to), maxi(from, to)):
		return null
	return _sites[number]


func _trace(from: int, to: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array([to])
	while out[-1] != from:
		out.append(_from[out[-1]])
	out.reverse()
	return out


static func _edge(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


func _keep(way: PackedInt32Array, net: Dictionary[int, PackedInt32Array], is_rail: bool) -> float:
	var length: float = 0.0
	for i: int in way.size() - 1:
		length += _at[way[i]].distance_to(_at[way[i + 1]])
		for pair: Vector2i in [Vector2i(way[i], way[i + 1]), Vector2i(way[i + 1], way[i])]:
			var known: PackedInt32Array = net.get(pair.x, PackedInt32Array())
			if not known.has(pair.y):
				known.append(pair.y)
				net[pair.x] = known
		var site: Site = _site_of(way[i], way[i + 1])
		if site != null and not bridges.has(site.bridge):
			bridges.append(site.bridge)
			_close_around(Vector2(site.bridge.at.x, site.bridge.at.z), site.bridge.ramp_end + 40.0)
		if not is_rail:
			_used_edges[_edge(way[i], way[i + 1])] = true
	for id: int in way:
		_used[id] = 1
	return length


## Nothing else runs over the ramps of a bridge.
func _close_around(middle: Vector2, radius: float) -> void:
	var centre: int = _nearest(middle)
	for j: int in range(-4, 5):
		for i: int in range(-4, 5):
			var id: int = centre + j * SIDE + i
			if id >= 0 and id < COUNT and _at[id].distance_to(middle) < radius:
				_rail_price[id] = BLOCKED
				if _used[id] == 0:
					_road_price[id] = BLOCKED
