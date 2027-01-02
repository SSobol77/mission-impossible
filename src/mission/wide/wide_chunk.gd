# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One square of 2 km of the generated land (M8-96), worked out in a worker thread: `build` only reads the land and
## fills plain arrays, `WideLand` turns them into a mesh, a texture and trees on the main thread.
##
## A chunk far away has fewer triangles and a coarser picture (`Detail`). Skirts below its edges hide the small gaps to
## a neighbour of another detail.
class_name WideChunk
extends RefCounted

enum Detail { NEAR, MIDDLE, FAR, HORIZON }

## Squares along a side of the mesh, and texels of the control picture, by detail.
const SQUARES: PackedInt32Array = [40, 20, 10, 5]
const TEXELS: PackedInt32Array = [129, 65, 33, 17]
## Distances in the control picture end here, metres.
const RANGE: float = 127.0
## Tiles of trees along a side: the camera leaves out the tiles it does not see.
const TREE_TILES: int = 4
const TILE_M: float = WideGround.CHUNK / TREE_TILES
## Trees along both sides of the country roads: distance between them and from the middle of the road.
const AVENUE_STEP: float = 17.0
const AVENUE_ASIDE: float = 8.8
const AVENUE_M: float = 900.0
const TREE_FLOATS: int = 16
## First of the two spruces in `TreeLook.Kind`; the kinds before it have broad leaves.
const SPRUCE: int = 4
## Squares along a side of the hills that hide things. Lower hills than this hide nothing worth the work, metres.
const OCCLUDER_SQUARES: int = 10
const OCCLUDER_RELIEF: float = 70.0

var at: Vector2i
var detail: Detail
## Output of `build`.
var arrays: Array = []
var control: Image
## Lattice heights with one more row around, only of near chunks.
var nodes: PackedFloat32Array = PackedFloat32Array()
## MultiMesh data of the trees of each tile, counted from `tree_middles`.
var trees: Array[PackedFloat32Array] = []
var tree_middles: PackedVector3Array = PackedVector3Array()
## Hills of this chunk as `OccluderInstance3D` takes them; empty where the land is flat and at the horizon.
var hidden_by: PackedVector3Array = PackedVector3Array()
var hidden_by_indices: PackedInt32Array = PackedInt32Array()

var _land: WideGround
## Distance between the trees of a wood.
var _tree_step: float
var _corner: Vector2
var _near: Array[WidePlaces.Place] = []


func _init(land: WideGround, p_at: Vector2i, p_detail: Detail, tree_step: float = 10.5) -> void:
	_land = land
	_tree_step = tree_step
	at = p_at
	detail = p_detail
	_corner = (Vector2(at) - Vector2.ONE * 0.5) * WideGround.CHUNK


func build() -> void:
	_near = _land.places.near(Rect2(_corner, Vector2.ONE * WideGround.CHUNK))
	_build_mesh()
	if detail != Detail.HORIZON:
		_build_occluder()
	_build_control()
	if detail == Detail.NEAR:
		_plant()


## Heights, slopes and colours; COLOR = rock, snow, slow change of the light and
## dark of the land, meadow.
func _build_mesh() -> void:
	var squares: int = SQUARES[detail]
	var step: float = WideGround.CHUNK / squares
	var row: int = squares + 3
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(row * row)
	for j: int in row:
		var z: float = _corner.y + (j - 1) * step
		for i: int in row:
			heights[j * row + i] = _land.node_height(_corner.x + (i - 1) * step, z, _near)
	if detail == Detail.NEAR:
		nodes = heights
	var side: int = squares + 1
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	vertices.resize(side * side)
	normals.resize(side * side)
	colors.resize(side * side)
	for j: int in side:
		for i: int in side:
			var from: int = (j + 1) * row + i + 1
			var height: float = heights[from]
			var normal: Vector3 = (
				Vector3(heights[from - 1] - heights[from + 1], 2.0 * step, heights[from - row] - heights[from + row])
				. normalized()
			)
			var place: int = j * side + i
			vertices[place] = Vector3(i * step, height, j * step)
			normals[place] = normal
			colors[place] = look_of(_land, _corner.x + i * step, _corner.y + j * step, height, normal.y)
	_add_skirts(vertices, normals, colors, side, step * 0.35 + 6.0)
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = _indices(squares)


## The hills once more with squares of 200 m, nowhere above the drawn ground: each corner is lowered by the most that
## the coarse squares around it would stand out.
func _build_occluder() -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var fine: int = SQUARES[detail]
	var ratio: int = fine / OCCLUDER_SQUARES
	var side: int = OCCLUDER_SQUARES + 1
	var lowest: float = INF
	var highest: float = -INF
	var sink: PackedFloat32Array = PackedFloat32Array()
	sink.resize(side * side)
	for j: int in side:
		for i: int in side:
			var corner: Vector3 = vertices[j * ratio * (fine + 1) + i * ratio]
			hidden_by.append(corner)
			lowest = minf(lowest, corner.y)
			highest = maxf(highest, corner.y)
	if highest - lowest < OCCLUDER_RELIEF:
		hidden_by.clear()
		return
	for j: int in fine:
		for i: int in fine:
			var a: int = (j / ratio) * side + i / ratio
			var u: float = float(i % ratio) / ratio
			var v: float = float(j % ratio) / ratio
			var coarse: float = 0.0
			if u + v <= 1.0:
				coarse = hidden_by[a].y * (1.0 - u - v) + hidden_by[a + 1].y * u + hidden_by[a + side].y * v
			else:
				coarse = (
					hidden_by[a + side + 1].y * (u + v - 1.0)
					+ hidden_by[a + side].y * (1.0 - u)
					+ hidden_by[a + 1].y * (1.0 - v)
				)
			var over: float = coarse - vertices[j * (fine + 1) + i].y
			for corner: int in [a, a + 1, a + side, a + side + 1]:
				sink[corner] = maxf(sink[corner], over)
	for i: int in hidden_by.size():
		hidden_by[i].y -= sink[i] + 2.0
	for j: int in OCCLUDER_SQUARES:
		for i: int in OCCLUDER_SQUARES:
			var a: int = j * side + i
			hidden_by_indices.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])


## Rock, snow, slow change of light and dark, meadow; `up` = the upward part of the normal.
static func look_of(land: WideGround, x: float, z: float, height: float, up: float) -> Color:
	var rock: float = smoothstep(0.93, 0.80, up)
	var broad: float = land._hills.get_noise_2d(z * 0.23 + 900.0, x * 0.23)
	rock = maxf(rock, 0.75 * smoothstep(0.72, 1.0, height / land.def.snow_height + 0.25 * broad))
	var snow: float = smoothstep(0.94, 1.1, height / land.def.snow_height + 0.18 * broad) * smoothstep(0.5, 0.75, up)
	var meadow: float = maxf(smoothstep(0.988, 0.955, up), smoothstep(110.0, 190.0, height + 60.0 * broad))
	return Color(rock, snow, clampf(0.5 + 0.6 * broad, 0.0, 1.0), meadow)


static func _add_skirts(
	vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, side: int, depth: float
) -> void:
	for edge: int in 4:
		for i: int in side:
			var from: int = _edge_vertex(edge, i, side)
			vertices.append(vertices[from] + Vector3.DOWN * depth)
			normals.append(normals[from])
			colors.append(colors[from])


## North, east, south and west edge, each walked so that the skirt faces outwards.
static func _edge_vertex(edge: int, i: int, side: int) -> int:
	match edge:
		0:
			return side - 1 - i
		1:
			return (side - 1 - i) * side + side - 1
		2:
			return (side - 1) * side + i
	return i * side


static func _indices(squares: int) -> PackedInt32Array:
	var side: int = squares + 1
	var out: PackedInt32Array = PackedInt32Array()
	for j: int in squares:
		for i: int in squares:
			var first: int = j * side + i
			out.append_array([first, first + 1, first + side, first + 1, first + side + 1, first + side])
	for edge: int in 4:
		for i: int in squares:
			var top: int = _edge_vertex(edge, i, side)
			var next: int = _edge_vertex(edge, i + 1, side)
			var low: int = side * side + edge * side + i
			out.append_array([top, next, low, next, low + 1, low])
	return out


## The picture that tells the shader what covers the ground: R = distance to the shore, G = distance to the middle of a
## road with its side as the sign, B = distance to the road, A = wood; a railway only clears the wood. Distances
## instead of colours keep the edges sharp between the texels.
func _build_control() -> void:
	var side: int = TEXELS[detail]
	var step: float = WideGround.CHUNK / (side - 1)
	var data: PackedByteArray = PackedByteArray()
	data.resize(side * side * 4)
	for j: int in side:
		var z: float = _corner.y + j * step
		for i: int in side:
			var x: float = _corner.x + i * step
			var wet: float = _land.water(x, z, _near)
			var to: int = (j * side + i) * 4
			data[to] = 128 + int(clampf(wet, -RANGE, RANGE))
			data[to + 1] = 255
			data[to + 2] = 255
			data[to + 3] = int(255.0 * _land.wood(x, z, _height_of(x, z), wet, _near))
	for road: WidePlaces.Road in _land.places.roads:
		if road.box.grow(RANGE).intersects(Rect2(_corner, Vector2.ONE * WideGround.CHUNK)):
			_draw_road(road, data, side, step)
	control = Image.create_from_data(side, side, false, Image.FORMAT_RGBA8, data)


## Height from the finished mesh; good enough for the choice of what grows there.
func _height_of(x: float, z: float) -> float:
	var squares: int = SQUARES[detail]
	var step: float = WideGround.CHUNK / squares
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var i: int = clampi(roundi((x - _corner.x) / step), 0, squares)
	var j: int = clampi(roundi((z - _corner.y) / step), 0, squares)
	return vertices[j * (squares + 1) + i].y


func _draw_road(road: WidePlaces.Road, data: PackedByteArray, side: int, step: float) -> void:
	var area: Rect2 = Rect2(_corner, Vector2.ONE * WideGround.CHUNK).grow(RANGE)
	for part: int in road.boxes.size():
		if road.boxes[part].intersects(area, true):
			for k: int in range(part * road.PART, mini((part + 1) * road.PART, road.points.size() - 1)):
				_draw_piece(road, k, data, side, step)


func _draw_piece(road: WidePlaces.Road, k: int, data: PackedByteArray, side: int, step: float) -> void:
	var from: Vector2 = road.points[k] - _corner
	var along: Vector2 = road.points[k + 1] - _corner - from
	var box: Rect2 = Rect2(from, Vector2.ZERO).expand(from + along).grow(RANGE)
	var low: Vector2i = Vector2i((box.position / step).ceil()).clampi(0, side)
	var high: Vector2i = Vector2i((box.end / step).floor()).clampi(-1, side - 1)
	for j: int in range(low.y, high.y + 1):
		for i: int in range(low.x, high.x + 1):
			var offset: Vector2 = Vector2(i, j) * step - from
			var share: float = clampf(offset.dot(along) / along.length_squared(), 0.0, 1.0)
			var distance: float = offset.distance_to(along * share)
			var to: int = (j * side + i) * 4
			if distance < data[to + 2] and road.kind != WidePlaces.RoadKind.RAIL:
				var sense: float = signf(along.cross(offset))
				data[to + 1] = 128 + int(clampf(distance * sense, -RANGE, RANGE))
				data[to + 2] = int(distance)
			if distance < 14.0:
				data[to + 3] = 0


## Single trees where the picture shows a wood, a few more scattered over the open land, and the avenues.
func _plant() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = hash([_land.def.land_seed, at.x, at.y, 7])
	var kinds: PackedInt32Array = _land.def.trees
	var count: int = int(WideGround.CHUNK / _tree_step)
	var cover: PackedByteArray = control.get_data()
	var side: int = control.get_width()
	var texel: float = WideGround.CHUNK / (side - 1)
	var tiles: Array[PackedFloat32Array] = []
	for tile: int in TREE_TILES * TREE_TILES:
		var middle: Vector2 = (Vector2(tile % TREE_TILES, tile / TREE_TILES) + Vector2.ONE * 0.5) * TILE_M
		tree_middles.append(Vector3(middle.x, _node_height(middle.x, middle.y), middle.y))
		tiles.append(PackedFloat32Array())
	var avenues: Array[PackedFloat32Array] = tiles.duplicate(true)
	for number: int in _land.places.roads.size():
		var road: WidePlaces.Road = _land.places.roads[number]
		if road.kind == WidePlaces.RoadKind.ROAD:
			_plant_avenue(road, number, avenues, random)
	# The few trees outside the woods are as many at every quality.
	var lonely: float = 0.012 * _tree_step * _tree_step / 441.0
	for j: int in count:
		for i: int in count:
			var x: float = minf((i + random.randf()) * _tree_step, WideGround.CHUNK - 0.1)
			var z: float = minf((j + random.randf()) * _tree_step, WideGround.CHUNK - 0.1)
			var chance: float = random.randf()
			var from: int = (roundi(z / texel) * side + roundi(x / texel)) * 4
			var share: float = cover[from + 3] / 255.0
			# In the wood, more than 8 m from the water and 18 m from a road.
			if chance > maxf(share * 1.3 - 0.12, lonely) or cover[from] > 120 or cover[from + 2] < 18:
				continue
			if _in_settlement(x + _corner.x, z + _corner.y):
				continue
			# Low growth at the edge of a wood, high trees inside.
			var height: float = random.randf_range(12.0, 20.0) * lerpf(0.5, 1.0, smoothstep(0.1, 0.8, share))
			if share < 0.1:
				height = random.randf_range(9.0, 16.0)
			_add_tree(tiles, x, z, kinds[random.randi_range(0, kinds.size() - 1)], height, random)
	for tile: PackedFloat32Array in tiles:
		# In a mixed order any first part of the list is a thinner wood: `WideLand` draws less of it far away. The
		# avenues stand at the front and stay whole.
		var order: PackedInt32Array = PackedInt32Array(range(0, tile.size(), TREE_FLOATS))
		var data: PackedFloat32Array = avenues[trees.size()]
		for i: int in range(order.size() - 1, -1, -1):
			var other: int = random.randi_range(0, i)
			data.append_array(tile.slice(order[other], order[other] + TREE_FLOATS))
			order[other] = order[i]
		trees.append(data)


func _add_tree(
	tiles: Array[PackedFloat32Array], x: float, z: float, kind: int, height: float, random: RandomNumberGenerator
) -> void:
	var ground: float = _node_height(x, z) - 0.05 * height
	var mirror: float = -1.0 if random.randf() < 0.5 else 1.0
	var altitude: float = ground / _land.def.snow_height
	# Broad leaves give way to spruces towards the snow, and only trees at the snow are white.
	if kind < SPRUCE and random.randf() < smoothstep(0.35, 0.65, altitude):
		kind = SPRUCE + random.randi_range(0, 1)
	var frost: float = 0.6 * smoothstep(0.92, 1.1, altitude)
	var tile: int = int(z / TILE_M) * TREE_TILES + int(x / TILE_M)
	x -= tree_middles[tile].x
	z -= tree_middles[tile].z
	ground -= tree_middles[tile].y
	tiles[tile].append_array(
		[height, 0.0, 0.0, x, 0.0, height, 0.0, ground, 0.0, 0.0, height, z, kind, random.randf(), frost, mirror]
	)


## Trees on both sides of a road, one kind for each stretch. None in a settlement, at a bridge, on another road or on
## rails, and none above the woods.
func _plant_avenue(
	road: WidePlaces.Road, number: int, tiles: Array[PackedFloat32Array], random: RandomNumberGenerator
) -> void:
	var area: Rect2 = Rect2(_corner, Vector2.ONE * WideGround.CHUNK)
	if not road.box.grow(AVENUE_ASIDE * 2.0).intersects(area):
		return
	var kinds: PackedInt32Array = _land.def.trees
	for part: int in road.boxes.size():
		if not road.boxes[part].grow(AVENUE_ASIDE * 2.0).intersects(area):
			continue
		var others: PackedFloat32Array = _land.places.segments(
			road.boxes[part].grow(20.0),
			[WidePlaces.RoadKind.ROAD, WidePlaces.RoadKind.STREET, WidePlaces.RoadKind.RAIL]
		)
		var way: float = road.starts[part]
		for i: int in range(part * road.PART, mini((part + 1) * road.PART, road.points.size() - 1)):
			var along: Vector2 = road.points[i + 1] - road.points[i]
			var length: float = along.length()
			var next: float = ceilf(way / AVENUE_STEP) * AVENUE_STEP
			while next < way + length:
				var kind: int = kinds[hash([number, int(next / AVENUE_M)]) % kinds.size()]
				for side: float in [-1.0, 1.0]:
					var aside: Vector2 = (
						along.orthogonal() / length * side * (AVENUE_ASIDE + random.randf_range(-0.7, 0.7))
					)
					var spot: Vector2 = road.points[i] + along * ((next - way) / length) + aside
					if random.randf() > 0.06 and _is_avenue(spot, area, others):
						var local: Vector2 = spot - _corner
						_add_tree(tiles, local.x, local.y, kind, random.randf_range(9.5, 13.0), random)
				next += AVENUE_STEP
			way += length


func _is_avenue(spot: Vector2, area: Rect2, others: PackedFloat32Array) -> bool:
	if not area.has_point(spot) or maxf(absf(spot.x), absf(spot.y)) < WideGround.MAP_HALF + 10.0:
		return false
	if _in_settlement(spot.x, spot.y) or _land.water(spot.x, spot.y, _near) > -4.0:
		return false
	if _node_height(spot.x - _corner.x, spot.y - _corner.y) > _land.def.snow_height:
		return false
	for bridge: WidePlaces.Bridge in _land.places.bridges:
		if Vector2(bridge.at.x, bridge.at.z).distance_squared_to(spot) < pow(bridge.ramp_end + 6.0, 2.0):
			return false
	return WidePlaces.distance_to(others, spot) > AVENUE_ASIDE - 1.2


func _in_settlement(x: float, z: float) -> bool:
	for place: WidePlaces.Place in _near:
		if place.is_settled() and place.at.distance_squared_to(Vector2(x, z)) < place.radius * place.radius:
			return true
	return false


## Channel of the control picture at a local point: water -1..1, the others 0..1.
func control_at(x: float, z: float, channel: int) -> float:
	var step: float = WideGround.CHUNK / (control.get_width() - 1)
	var value: float = control.get_pixel(roundi(x / step), roundi(z / step))[channel]
	return value * 2.0 - 1.0 if channel == 0 else value


func _node_height(x: float, z: float) -> float:
	var u: float = minf(x / WideGround.NODE, WideGround.NODES - 0.001)
	var v: float = minf(z / WideGround.NODE, WideGround.NODES - 0.001)
	var row: int = WideGround.NODES + 3
	var from: int = (int(v) + 1) * row + int(u) + 1
	return WideGround._on_triangle(
		u - int(u), v - int(v), nodes[from], nodes[from + 1], nodes[from + row], nodes[from + row + 1]
	)
