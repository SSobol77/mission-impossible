# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The ground of the generated land (M8-96, docs/18-wide-land.md): a height for every point of the world, worked out
## from the seed of the biome, so nothing has to be stored and every machine finds the same land.
##
## In the middle lies the authored map, whose heights stay as they are. From its border on the land changes over
## `BLEND` metres into the hills, mountains, rivers, lakes and waterfalls of `WideLandDef`. `height_at` gives exactly
## the triangles that `WideChunk` draws close by: heights on a lattice of 50 m, water level.
class_name WideGround
extends TerrainFloorDef

const NODE: float = 50.0
## Side of a chunk, and its squares; the authored terrain is 3 x 3 chunks.
const CHUNK: float = 2000.0
const NODES: int = 40
## Half width of the authored terrain.
const MAP_HALF: float = 3000.0
const BLEND: float = 1600.0
## Two neighbouring rivers do not bend at the same places.
const RIVER_SHIFT: float = 1731.0
const MAP_RIVER_HALF_WIDTH: float = 50.0
const CANAL_HALF_WIDTH: float = 42.0
const SEA: float = -2.5
## Signed distances to water end here; farther away only the sign counts.
const FAR: float = 100000.0

var def: WideLandDef
var places: WidePlaces

## Finer heights of the mission area.
var _known: Dictionary[Vector2i, PackedFloat32Array] = {}
var _core: TerrainFloorDef
var _core_box: Rect2
var _hills: FastNoiseLite
var _ranges: FastNoiseLite
var _ridges: FastNoiseLite
var _woods: FastNoiseLite
var _threshold: float = 0.0
var _wood_threshold: float = 0.0


## `core` = the heights of the authored mission area (CollisionMapDef.ground).
func _init(p_def: WideLandDef, core: TerrainFloorDef) -> void:
	def = p_def
	_core = core
	var rows: int = core.heights.size() / core.columns
	_core_box = Rect2(core.origin, Vector2(core.columns - 1, rows - 1) * core.cell_size)
	_hills = _noise(1, def.hill_width, 4)
	_ranges = _noise(2, 15000.0, 2)
	_ridges = _noise(3, def.mountain_width, 5)
	_ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_woods = _noise(4, 1500.0, 3)
	_threshold = lerpf(0.5, -0.5, def.mountain_share)
	_wood_threshold = lerpf(0.5, -0.5, def.wood_share)
	# `hides` and the resource checks ask for a grid; the lattice itself has no end.
	origin = Vector2.ONE * -MAP_HALF
	cell_size = NODE
	columns = def.rim.columns
	heights = def.rim.heights
	_summit = 2000.0
	places = WidePlaces.new(self)
	places.lay_roads(self)


func _noise(offset: int, width: float, octaves: int) -> FastNoiseLite:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = def.land_seed * 16 + offset
	noise.frequency = 1.0 / width
	noise.fractal_octaves = octaves
	return noise


func height_at(x: float, z: float) -> float:
	if _core_box.has_point(Vector2(x, z)):
		return _core.height_at(x, z)
	if absf(x) <= MAP_HALF and absf(z) <= MAP_HALF:
		return def.rim.height_at(x, z)
	var chunk: Vector2i = Vector2i(roundi(x / CHUNK), roundi(z / CHUNK))
	if not _known.has(chunk):
		return drawn_height(x, z, places.near(Rect2(x, z, 0.0, 0.0)))
	var nodes: PackedFloat32Array = _known[chunk]
	var i: float = floorf(x / NODE)
	var j: float = floorf(z / NODE)
	var column: int = int(i) - chunk.x * NODES + NODES / 2 + 1
	var at: int = (int(j) - chunk.y * NODES + NODES / 2 + 1) * (NODES + 3) + column
	return _on_triangle(
		x / NODE - i, z / NODE - j, nodes[at], nodes[at + 1], nodes[at + NODES + 3], nodes[at + NODES + 4]
	)


## Hands over the heights of a chunk that is drawn (`WideChunk`), so that `height_at` need not work them out again.
## Only for the main thread, like `height_at`. The values are the same to the last bit with and without: which chunks
## are ready depends on the speed of the computer, and a replay must not.
func remember(chunk: Vector2i, nodes: PackedFloat32Array) -> void:
	_known[chunk] = nodes


func forget(chunk: Vector2i) -> void:
	_known.erase(chunk)


## Height of the drawn triangles, worked out from the seed; also for worker threads. `near` = the places around.
func drawn_height(x: float, z: float, near: Array[WidePlaces.Place]) -> float:
	var i: float = floorf(x / NODE)
	var j: float = floorf(z / NODE)
	# A Vector4 rounds to 32 bits, like the arrays of a chunk.
	var corners: Vector4 = Vector4(
		node_height(i * NODE, j * NODE, near),
		node_height((i + 1.0) * NODE, j * NODE, near),
		node_height(i * NODE, (j + 1.0) * NODE, near),
		node_height((i + 1.0) * NODE, (j + 1.0) * NODE, near)
	)
	return _on_triangle(x / NODE - i, z / NODE - j, corners.x, corners.y, corners.z, corners.w)


## `u`, `v` = place in the square; the edge between its two triangles runs from (1, 0) to (0, 1).
static func _on_triangle(u: float, v: float, first: float, corner: float, other: float, last: float) -> float:
	if u + v <= 1.0:
		return first + (corner - first) * u + (other - first) * v
	return last + (other - last) * (1.0 - u) + (corner - last) * (1.0 - v)


## Height of the land at one point, with the surface of the water where there is any.
func node_height(x: float, z: float, near: Array[WidePlaces.Place]) -> float:
	var height: float = plain_height(x, z)
	for place: WidePlaces.Place in near:
		height = _shaped(place, x, z, height)
	return height


## The border of the authored map carried on outwards. It is averaged over a growing width, else every bump of the
## border would become a long straight ridge.
func _rim_height(x: float, z: float, width: float) -> float:
	if width <= 0.0:
		return def.rim.height_at(x, z)
	var sum: float = 0.0
	for step: float in [1.0, 0.5]:
		var w: float = width * step
		sum += def.rim.height_at(x - w, z - w) + def.rim.height_at(x + w, z - w)
		sum += def.rim.height_at(x - w, z + w) + def.rim.height_at(x + w, z + w)
	return sum / 8.0


## The land without its places: border of the map, hills, mountains, rivers and the sea.
func plain_height(x: float, z: float) -> float:
	var out: float = maxf(maxf(absf(x), absf(z)) - MAP_HALF, 0.0)
	var share: float = smoothstep(0.0, BLEND, out)
	var height: float = 0.0
	if share > 0.0:
		height = _wild_height(x, z)
	if share < 1.0:
		height = lerpf(_rim_height(x, z, out * 0.5), height, share)
	if def.river_spacing > 0.0:
		var bank: float = -river_distance(x, z)
		if bank < 1000.0:
			var level: float = def.river_level
			if def.canal_end != Vector2.ZERO and _canal(x, z) > _river(x, z):
				level = lerpf(def.canal_level, level, share)
			if bank <= 0.0:
				return level
			var valley: float = lerpf(3.0, 950.0, smoothstep(0.0, 1200.0, out))
			var floor_height: float = level + minf(bank * 0.06, 5.0)
			height = lerpf(minf(height, floor_height), maxf(height, floor_height), smoothstep(0.0, valley, bank))
	if def.has_sea:
		var shore: float = -sea_distance(x, z)
		if shore < 600.0:
			var beach: float = maxf(SEA, 1.6 + 0.05 * shore)
			var coast: float = lerpf(beach, maxf(height, beach), smoothstep(30.0, 600.0, shore))
			height = lerpf(height, coast, smoothstep(0.0, 350.0, out))
		if shore < -1500.0 and out > 0.0:
			# Islands far from the coast.
			var island: float = (_hills.get_noise_2d(x * 0.6, z * 0.6) - 0.28) * 260.0
			height = maxf(SEA, island * smoothstep(-1500.0, -2600.0, shore))
	return height


func _wild_height(x: float, z: float) -> float:
	var rolling: float = 0.5 + 0.62 * _hills.get_noise_2d(x, z)
	var height: float = def.base_height + def.hill_height * maxf(rolling, 0.0)
	var share: float = smoothstep(_threshold - 0.14, _threshold + 0.2, _ranges.get_noise_2d(x, z))
	if share > 0.0:
		var ridge: float = clampf(0.5 + 0.5 * _ridges.get_noise_2d(x, z), 0.0, 1.0)
		height += def.mountain_height * share * (0.12 + ridge * ridge)
	for basin: Vector3 in def.basins:
		var away: float = Vector2(x, z).distance_to(Vector2(basin.x, basin.y))
		if away < basin.z:
			height = lerpf(
				minf(height, def.base_height + 0.35 * def.hill_height * rolling),
				height,
				smoothstep(basin.z * 0.45, basin.z, away)
			)
	return height


## How much a place changes the ground around it.
func _shaped(place: WidePlaces.Place, x: float, z: float, height: float) -> float:
	var offset: Vector2 = Vector2(x, z) - place.at
	var distance: float = offset.length()
	if distance > WidePlaces.REACH:
		return height
	if place.kind == WidePlaces.Kind.LAKE:
		var dry: float = distance - place.shore(offset.angle())
		if dry <= 0.0:
			return place.level
		var beach: float = place.level + minf(0.05 * dry, 6.0)
		var share: float = smoothstep(10.0, place.radius * 0.8, dry)
		return lerpf(beach, maxf(height, lerpf(beach, height, share)), share)
	if place.kind == WidePlaces.Kind.FALLS:
		return _falls_height(place, offset.rotated(-place.turn), distance, height)
	var edge: float = smoothstep(place.radius * 0.75, place.radius * 1.9, distance)
	return lerpf(place.level + 0.12 * clampf(height - place.level, -25.0, 25.0), height, edge)


## A step in the land: a small lake above, a cliff, and the lake into which the water falls. `at` points downstream.
func _falls_height(place: WidePlaces.Place, at: Vector2, distance: float, height: float) -> float:
	var wet: float = falls_distance(at)
	var upper: float = place.level + place.drop
	if wet > 0.0:
		return upper if at.x < 0.0 else place.level
	var rise: float = minf(-wet * 0.12, 14.0)
	# The cliff bends back beside the water, like a horseshoe.
	var brink: float = at.x + minf(absf(at.y) * 0.22, 110.0)
	var step: float = lerpf(upper + rise, place.level + rise, smoothstep(-10.0, 55.0, brink))
	return lerpf(step, height, smoothstep(480.0, 1150.0, distance))


## Distance to the water of a waterfall, > 0 inside: upper lake, stream over the brink, lower lake.
static func falls_distance(at: Vector2) -> float:
	var stream: float = minf(30.0 - absf(at.y), minf(at.x + 420.0, 260.0 - at.x))
	var above: float = 150.0 - Vector2(at.x + 400.0, at.y * 0.8).length()
	var below: float = 235.0 - Vector2((at.x - 280.0) * 1.05, at.y * 0.85).length()
	return maxf(stream, maxf(above, below))


# --- Water ---------------------------------------------------------------------------------------------------------


## Signed distance to the nearest shore, metres: > 0 in rivers, lakes and the sea.
func water(x: float, z: float, near: Array[WidePlaces.Place]) -> float:
	var best: float = maxf(river_distance(x, z), sea_distance(x, z))
	for place: WidePlaces.Place in near:
		var offset: Vector2 = Vector2(x, z) - place.at
		if place.kind == WidePlaces.Kind.LAKE:
			best = maxf(best, place.shore(offset.angle()) - offset.length())
		elif place.kind == WidePlaces.Kind.FALLS:
			best = maxf(best, falls_distance(offset.rotated(-place.turn)))
	return best


## > 0 in a river. The rivers wind like the one of the first map, each at its own place.
func river_distance(x: float, z: float) -> float:
	if def.river_spacing <= 0.0:
		return -FAR
	return maxf(_river(x, z), _canal(x, z))


## The canal of the authored map runs on into the first river.
func _canal(x: float, z: float) -> float:
	if def.canal_end == Vector2.ZERO:
		return -FAR
	var mouth: float = def.river_spacing + _bend(def.canal_end.y + RIVER_SHIFT)
	var at: float = clampf(x, def.canal_end.x, mouth)
	var out: float = at - def.canal_end.x
	# Inside the map its bed is dry: the water rises behind the border.
	return CANAL_HALF_WIDTH * smoothstep(40.0, 600.0, out) - Vector2(x, z).distance_to(Vector2(at, canal_middle(at)))


func canal_middle(x: float) -> float:
	var out: float = x - def.canal_end.x
	return def.canal_end.y + 90.0 * smoothstep(0.0, 900.0, out) * sin(out / 700.0)


## Middle of river `number` where it has come `along` its way, metres.
func river_middle(number: int, along: float) -> Vector2:
	var across: float = number * def.river_spacing + _bend(along + number * RIVER_SHIFT)
	return Vector2(along, across) if def.river_along_x else Vector2(across, along)


static func _bend(at: float) -> float:
	return 350.0 * sin(at / 800.0) + 150.0 * sin(at / 310.0 + 1.3)


func _river(x: float, z: float) -> float:
	var along: float = x if def.river_along_x else z
	var across: float = z if def.river_along_x else x
	var number: int = roundi(across / def.river_spacing)
	if number == 0 and not def.has_map_river:
		return -FAR
	var at: float = along + number * RIVER_SHIFT
	var middle: float = number * def.river_spacing + _bend(at)
	var slope: float = 0.4375 * cos(at / 800.0) + 0.4839 * cos(at / 310.0 + 1.3)
	var stretch: float = sqrt(1.0 + slope * slope)
	var half: float = def.river_half_width
	if number == 0:
		# The map draws its river as wide along X, whatever way it runs.
		half = lerpf(MAP_RIVER_HALF_WIDTH / stretch, half, smoothstep(0.0, BLEND, absf(along) - MAP_HALF))
	return half - absf(across - middle) / stretch


func away_from_rivers(at: Vector2, clearance: float) -> Vector2:
	if def.river_spacing <= 0.0:
		return at
	var side: Vector2 = Vector2(0.0, 1.0) if def.river_along_x else Vector2(1.0, 0.0)
	var number: float = roundf(at.dot(side) / def.river_spacing) * def.river_spacing
	var sense: float = 1.0 if at.dot(side) >= number else -1.0
	for i: int in 30:
		if -river_distance(at.x, at.y) >= clearance:
			break
		at += side * sense * 60.0
	var level: float = 1.0 if at.y >= def.canal_end.y else -1.0
	for i: int in 30:
		if -_canal(at.x, at.y) >= clearance:
			break
		at.y += level * 60.0
	return at


## > 0 in the sea: the coast line of the Ash Coast maps, without its harbour and cape.
func sea_distance(x: float, z: float) -> float:
	if not def.has_sea:
		return -FAR
	return coast_x(z) - 32.0 - x


static func coast_x(z: float) -> float:
	return -950.0 + 110.0 * sin(z / 650.0 + 0.7) + 45.0 * sin(z / 230.0) + _far_coast(z)


## Bays and capes that begin behind the authored part of the coast.
static func _far_coast(z: float) -> float:
	var out: float = smoothstep(MAP_HALF, 8000.0, absf(z))
	return out * (1500.0 * sin(z / 4300.0) + 420.0 * sin(z / 1500.0 + 0.5))


# --- Roads ---------------------------------------------------------------------------------------------------------


## Height of what wheels stand on: the deck or the ramp of a bridge, else the ground.
func road_height(x: float, z: float) -> float:
	for bridge: WidePlaces.Bridge in places.bridges:
		if absf(bridge.at.x - x) < bridge.ramp_end and absf(bridge.at.z - z) < bridge.ramp_end:
			var deck: float = bridge.height_at(Vector2(x, z))
			if deck > -INF:
				return deck
	return height_at(x, z)


# --- Woods ---------------------------------------------------------------------------------------------------------


## 0 = open land, 1 = a closed wood. `height`, `wet` = node_height and water there.
func wood(x: float, z: float, height: float, wet: float, near: Array[WidePlaces.Place]) -> float:
	var out: float = maxf(absf(x), absf(z)) - MAP_HALF
	if wet > -35.0 or out < 60.0 or height > def.snow_height * 0.85:
		return 0.0
	# More wood on high ground, where nobody ploughs; none that would end at the straight border of the map.
	var bias: float = 0.35 * smoothstep(60.0, 180.0, height) - 0.75 * smoothstep(650.0, 60.0, out)
	var share: float = smoothstep(_wood_threshold - 0.04, _wood_threshold + 0.06, _woods.get_noise_2d(x, z) + bias)
	if share <= 0.0:
		return 0.0
	for place: WidePlaces.Place in near:
		if place.is_settled():
			share *= smoothstep(place.radius, place.radius + 120.0, place.at.distance_to(Vector2(x, z)))
	return share
