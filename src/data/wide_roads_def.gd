# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Roads, railways, bridges and stations of the generated land of one biome (M8-97, docs/18-wide-land.md §3). Finding a
## way around the hills takes minutes, so tools/gen_wide_roads.gd does it once and writes content/terrain/roads/.
class_name WideRoadsDef
extends Resource

## x, height of the deck, z, direction, heights of the two feet, length from the middle to a foot.
const BRIDGE_FLOATS: int = 7

## Heights and places of the land for which these roads were planned (`fingerprint_of`).
@export var fingerprint: int = 0
## Middle lines; where two of them meet, both have a point there.
@export var lines: Array[PackedVector2Array] = []
## `WidePlaces.RoadKind` of each line.
@export var kinds: PackedInt32Array = PackedInt32Array()
@export var bridges: PackedFloat32Array = PackedFloat32Array()
## Middle of the platform (x, z), direction of the rails, number of the settlement in `WidePlaces.places`.
@export var stations: PackedVector4Array = PackedVector4Array()
## x, z, direction of the road, direction of the rails.
@export var crossings: PackedVector4Array = PackedVector4Array()
## The way of the column of each camp to another settlement; the first point is the camp.
@export var patrols: Array[PackedVector2Array] = []


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if lines.is_empty() or lines.size() != kinds.size():
		errors.append("every line needs a kind")
	for line: PackedVector2Array in lines + patrols:
		if line.size() < 2:
			errors.append("a line needs two points")
	if bridges.size() % BRIDGE_FLOATS != 0:
		errors.append("bridges need %d numbers each" % BRIDGE_FLOATS)
	return errors


## Tells whether the land has changed since its roads were planned.
static func fingerprint_of(land: WideGround) -> int:
	var data: PackedInt32Array = PackedInt32Array()
	for place: WidePlaces.Place in land.places.places.slice(0, land.places.planned):
		data.append_array([place.kind, roundi(place.at.x), roundi(place.at.y), roundi(place.radius)])
	for i: int in 900:
		var at: Vector2 = Vector2.from_angle(i * 2.4) * (3100.0 + i * 28.0)
		data.append(roundi(land.plain_height(at.x, at.y) * 2.0))
	for end: Vector2 in land.def.road_ends + land.def.rail_ends:
		data.append_array([roundi(end.x), roundi(end.y)])
	return hash(data)
