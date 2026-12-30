# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## What an aircraft can hit on the generated land (M8-96): the houses, stations, towers and bridges of `WideLayout`, and
## the woods, which are solid up to the crowns wherever `WideGround.wood` says that trees stand close together. On the
## authored map the obstacles of the map count as before. Follows from the seed alone, not from what is drawn.
class_name WideObstacles
extends ObstacleField

const CROWN: float = 9.0
const WOOD_SHARE: float = 0.75
## Low things (carts, crates, haystacks) do not stop an aircraft.
const LOWEST: float = 5.0
## Models wider than this are landmarks whose ends are lower than their middle: only that part of the width counts.
const WIDE_M: float = 60.0
const WIDE_SHARE: float = 0.34

var _ground: WideGround
var _boxes: Array[AABB] = []
## Railway stations: middle and buildings.
var _stations: Dictionary[Vector2, PackedFloat32Array] = {}


func _init(ground: WideGround, def: CollisionMapDef, woods: WoodsDef) -> void:
	super(def, woods)
	_ground = ground
	for scene: PackedScene in WideLayout.scenes_of(ground.def):
		_boxes.append(_box_of(scene))
	for place: WidePlaces.Place in ground.places.stations:
		var station: Vector3 = ground.places.stations[place]
		_stations[Vector2(station.x, station.y)] = WideLayout.station_items(ground, place)


func hits(point: Vector3, margin: float) -> bool:
	if super(point, margin):
		return true
	var at: Vector2 = Vector2(point.x, point.z)
	if absf(at.x) <= WideGround.MAP_HALF and absf(at.y) <= WideGround.MAP_HALF:
		return false
	for place: WidePlaces.Place in _ground.places.places:
		if place.is_settled() and place.at.distance_squared_to(at) < 640000.0:
			if _hits_items(WideLayout.layout_of(_ground, place), point, margin):
				return true
	for middle: Vector2 in _stations:
		if middle.distance_squared_to(at) < 40000.0 and _hits_items(_stations[middle], point, margin):
			return true
	for bridge: WidePlaces.Bridge in _ground.places.bridges:
		if absf(bridge.at.x - at.x) < 100.0 and absf(bridge.at.z - at.y) < 100.0:
			if _hits_bridge(bridge, point, margin):
				return true
	return _hits_wood(point, margin)


func _hits_wood(point: Vector3, margin: float) -> bool:
	var height: float = _ground.height_at(point.x, point.z)
	if point.y - margin > height + CROWN:
		return false
	var near: Array[WidePlaces.Place] = _ground.places.near(Rect2(point.x, point.z, 0.0, 0.0))
	return _ground.wood(point.x, point.z, height, _ground.water(point.x, point.z, near), near) > WOOD_SHARE


func _hits_items(items: PackedFloat32Array, point: Vector3, margin: float) -> bool:
	for from: int in range(0, items.size(), WideLayout.FLOATS):
		var offset: Vector3 = point - Vector3(items[from + 1], items[from + 2], items[from + 3])
		if absf(offset.x) > 60.0 or absf(offset.z) > 60.0:
			continue
		var local: Vector3 = offset.rotated(Vector3.UP, -items[from + 4]) / items[from + 5]
		var box: AABB = _boxes[int(items[from])]
		if box.size.y >= LOWEST and box.grow(margin / items[from + 5]).has_point(local):
			return true
	return false


## The deck and the two gate towers, or the trusses of a railway bridge; there is room to fly below and between them.
func _hits_bridge(bridge: WidePlaces.Bridge, point: Vector3, margin: float) -> bool:
	var local: Vector3 = (point - bridge.at).rotated(Vector3.UP, bridge.turn)
	if AABB(Vector3(-75.0, -1.5, -5.0), Vector3(150.0, 2.7, 10.0)).grow(margin).has_point(local):
		return true
	if bridge.is_rail:
		# The trusses on both sides and above the track.
		return AABB(Vector3(-75.0, -1.5, -3.8), Vector3(150.0, 11.4, 7.6)).grow(margin).has_point(local)
	local.x = absf(local.x)
	return AABB(Vector3(69.0, -18.0, -7.0), Vector3(12.0, 52.0, 14.0)).grow(margin).has_point(local)


static func _box_of(scene: PackedScene) -> AABB:
	var root: Node = scene.instantiate()
	var box: AABB = AABB()
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		var piece: AABB = GroundSurface._world_transform(part) * part.get_aabb()
		box = piece if box.size == Vector3.ZERO else box.merge(piece)
	root.free()
	if maxf(box.size.x, box.size.z) > WIDE_M:
		var middle: Vector3 = box.get_center()
		box.size *= Vector3(WIDE_SHARE, 1.0, WIDE_SHARE)
		box.position.x = middle.x - box.size.x * 0.5
		box.position.z = middle.z - box.size.z * 0.5
	return box
