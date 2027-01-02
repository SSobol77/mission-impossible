# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Answers what an aircraft would hit at a point of the map (M8-36): props and buildings of the map
## (`CollisionMapDef`) and the ground units that stand on it. The ground itself is in FlightModel.
## Obstacles lie in the buckets of a coarse grid, so a query looks at the few that are near.
class_name ObstacleField
extends RefCounted

const BUCKET: float = 64.0
## Buckets per row of the key; covers 32 km around the origin.
const ROW: int = 512
## Obstacles count this much wider in the buckets, for wings and margins.
const REACH: float = 10.0
## Lower parts of ground units do not stop an aircraft.
const MIN_SITE_HEIGHT: float = 3.0
const MAX_KINDS: int = 16

var _shapes: Array[ObstacleShapeDef] = []
var _data: PackedFloat32Array = PackedFloat32Array()
## sin and cos of the yaw of each obstacle.
var _turns: PackedVector2Array = PackedVector2Array()
var _buckets: Dictionary[int, PackedInt32Array] = {}
var _sites: Array[Site] = []
## Trees of the woods: foot of the tree and its height, by bucket and kind.
var _trees: Dictionary[int, PackedVector4Array] = {}
## Solid radius per metre of height of each kind of tree.
var _crowns: PackedFloat32Array = PackedFloat32Array()


## Solid boxes of a ground unit, relative to its place.
class Site:
	extends RefCounted
	var unit: GroundSite
	var boxes: Array[AABB] = []
	var reach: float = 0.0


## Both may be null: a map without obstacles, to which ground units can still be added.
func _init(def: CollisionMapDef = null, woods: WoodsDef = null) -> void:
	if woods != null:
		_add_woods(woods)
	if def == null:
		return
	_shapes = def.shapes
	_data = def.obstacles
	for i: int in def.obstacle_count():
		var at: int = i * CollisionMapDef.FLOATS_PER_OBSTACLE
		var yaw: float = deg_to_rad(_data[at + 3])
		_turns.append(Vector2(sin(yaw), cos(yaw)))
		var reach: float = _shapes[int(_data[at + 5])].reach * _data[at + 4] + REACH
		for column: int in range(_bucket(_data[at] - reach), _bucket(_data[at] + reach) + 1):
			for row: int in range(_bucket(_data[at + 2] - reach), _bucket(_data[at + 2] + reach) + 1):
				var key: int = row * ROW + column
				var members: PackedInt32Array = _buckets.get(key, PackedInt32Array())
				members.append(at)
				_buckets[key] = members


func _add_woods(woods: WoodsDef) -> void:
	for kind: int in woods.kinds.size():
		if woods.crowns[kind] <= 0.0:
			continue
		var list: int = _crowns.size()
		_crowns.append(woods.crowns[kind])
		for i: int in woods.count_of(kind):
			var tree: Vector4 = woods.place(kind, i)
			var reach: float = tree.w * woods.crowns[kind] + REACH
			for column: int in range(_bucket(tree.x - reach), _bucket(tree.x + reach) + 1):
				for row: int in range(_bucket(tree.z - reach), _bucket(tree.z + reach) + 1):
					var key: int = (row * ROW + column) * MAX_KINDS + list
					if not _trees.has(key):
						_trees[key] = PackedVector4Array()
					_trees[key].append(tree)


## A single tree is solid like a cone; a patch of forest is wide and flat, so only its edge is slanted.
func _hits_tree(tree: Vector4, crown: float, point: Vector3, margin: float) -> bool:
	var up: float = point.y - tree.y
	if up > tree.w + margin:
		return false
	var reach: float = tree.w * (crown - 0.25 * clampf(up / tree.w, 0.0, 1.0)) + margin
	var dx: float = point.x - tree.x
	var dz: float = point.z - tree.z
	return dx * dx + dz * dz <= reach * reach


## Adds a unit that stands still; it stops being an obstacle while it is destroyed or parked in the pool.
func add_site(unit: GroundSite) -> void:
	var site: Site = Site.new()
	site.unit = unit
	site.boxes = unit.solid_boxes(MIN_SITE_HEIGHT)
	for box: AABB in site.boxes:
		site.reach = maxf(site.reach, maxf(absf(box.position.x), absf(box.end.x)))
		site.reach = maxf(site.reach, maxf(absf(box.position.z), absf(box.end.z)))
	if not site.boxes.is_empty():
		_sites.append(site)


## True when something solid is at `point` or at most `margin` (< REACH) above, below or beside it.
func hits(point: Vector3, margin: float) -> bool:
	if maxf(absf(point.x), absf(point.z)) < BUCKET * (ROW / 2 - 1) and _hits_map(point, margin):
		return true
	return _hits_site(point, margin)


func _hits_map(point: Vector3, margin: float) -> bool:
	var key: int = _bucket(point.z) * ROW + _bucket(point.x)
	if _buckets.has(key):
		for at: int in _buckets[key]:
			if _hits_obstacle(at, point, margin):
				return true
	for kind: int in _crowns.size():
		if _trees.has(key * MAX_KINDS + kind):
			for tree: Vector4 in _trees[key * MAX_KINDS + kind]:
				if _hits_tree(tree, _crowns[kind], point, margin):
					return true
	return false


func _hits_site(point: Vector3, margin: float) -> bool:
	for site: Site in _sites:
		var offset: Vector3 = point - site.unit.global_position
		if absf(offset.x) > site.reach + margin or absf(offset.z) > site.reach + margin or not site.unit.is_standing():
			continue
		for box: AABB in site.boxes:
			if box.grow(margin).has_point(offset):
				return true
	return false


func _hits_obstacle(at: int, point: Vector3, margin: float) -> bool:
	var shape: ObstacleShapeDef = _shapes[int(_data[at + 5])]
	var scale: float = _data[at + 4]
	var up: float = point.y - _data[at + 1]
	if up > shape.top * scale + margin:
		return false
	var dx: float = point.x - _data[at]
	var dz: float = point.z - _data[at + 2]
	var reach: float = shape.reach * scale + margin
	if dx * dx + dz * dz > reach * reach:
		return false
	var turn: Vector2 = _turns[at / CollisionMapDef.FLOATS_PER_OBSTACLE]
	var x: float = (dx * turn.y - dz * turn.x) / scale
	var z: float = (dx * turn.x + dz * turn.y) / scale
	return shape.is_solid(x, up / scale, z, margin / scale)


static func _bucket(value: float) -> int:
	return floori(value / BUCKET) + ROW / 2
