# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Military units of the generated land (M8-96): each camp has anti-aircraft guns, a depot, parked vehicles and a column
## that drives on the road to the next settlement and back; no vehicle leaves the road or the camp.
## They are the units of the campaign, so they shoot, burn and count as kills, but they
## belong to no mission: the mission's own Spawner and its objectives never see them.
##
## A camp comes to life when the player is within `WAKE_M` and goes to sleep behind `SLEEP_M`; what was destroyed stays
## destroyed. Runs in the fixed tick and depends only on the seed and the place of the player.
class_name WideForces
extends Node

const WAKE_M: float = 4300.0
const SLEEP_M: float = 5300.0
const MAX_AWAKE: int = 2
## Ticks between two looks at the camps.
const PERIOD: int = 30
const RED_SHARE: float = 0.7
## Distance of a vehicle from the middle of the road.
const KEEP_RIGHT: float = 1.8
const COLUMN: int = 5
const COLUMN_INTERVAL_S: float = 4.0
const UNIT: String = "res://content/units/%s.tres"
## AA gun, depot, parked tank, column vehicles of each clan.
const RED_UNITS: PackedStringArray = ["red_aa_gun", "red_depot", "red_heavy_tank", "red_truck", "red_apc"]
const BLUE_UNITS: PackedStringArray = ["blue_aa_gun", "blue_depot", "blue_light_tank", "blue_truck", "blue_light_tank"]


class Camp:
	extends RefCounted
	var place: WidePlaces.Place
	var team: Team.Faction
	var awake: bool = false
	## Units that are left, by group; a missing group was never seen.
	var left: Dictionary[StringName, int] = {}
	var stage: Node3D


var camps: Array[Camp] = []
var spawner: Spawner

var _ground: WideGround
var _player: Aircraft
var _tick: int = 0


func setup(ground: WideGround, sandbox: FlightSandbox) -> void:
	_ground = ground
	_player = sandbox.aircraft
	for place: WidePlaces.Place in ground.places.places:
		if place.kind != WidePlaces.Kind.CAMP or maxf(absf(place.at.x), absf(place.at.y)) > WideLand.HALF_SIZE:
			continue
		var camp: Camp = Camp.new()
		camp.place = place
		camp.team = Team.Faction.RED if (place.place_seed % 100) < RED_SHARE * 100.0 else Team.Faction.BLUE
		camps.append(camp)
	spawner = Spawner.new()
	spawner.name = "WideSpawner"
	# Beside the units of the mission their names would clash.
	var units: Node3D = Node3D.new()
	units.name = "Units"
	add_child(units)
	spawner.unit_parent = units
	spawner.projectile_pool = sandbox.projectile_pool
	spawner.missile_pool = sandbox.missile_pool
	spawner.bomb_pool = sandbox.bomb_pool
	spawner.combat_session = sandbox.combat_session
	spawner.combat_fx = sandbox.combat_fx
	spawner.obstacles = sandbox.obstacles
	spawner.surface = WideSurface.new(ground)
	add_child(spawner)
	# Everything two camps need is made now, so that nothing is created in flight.
	var stock: Array[SpawnGroupDef] = []
	for camp: Camp in camps.slice(0, 1):
		for team: Team.Faction in [Team.Faction.RED, Team.Faction.BLUE]:
			var sample: Camp = Camp.new()
			sample.place = camp.place
			sample.team = team
			stock.append_array(_groups(sample))
			if team == Team.Faction.RED:
				stock.append_array(_groups(sample))
	spawner.prewarm(stock)


func _physics_process(_delta: float) -> void:
	_tick += 1
	if _tick % PERIOD != 1:
		return
	var at: Vector2 = Vector2(_player.flight.position.x, _player.flight.position.z)
	var awake: int = 0
	for camp: Camp in camps:
		if camp.awake and camp.place.at.distance_to(at) > SLEEP_M:
			_put_to_sleep(camp)
		awake += 1 if camp.awake else 0
	for camp: Camp in camps:
		if awake < MAX_AWAKE and not camp.awake and camp.place.at.distance_to(at) < WAKE_M:
			_wake(camp)
			awake += 1


func _wake(camp: Camp) -> void:
	camp.awake = true
	camp.stage = Node3D.new()
	add_child(camp.stage)
	var markers: Dictionary[StringName, Node] = spawner.markers()
	for group: SpawnGroupDef in _groups(camp):
		if group.count > 0:
			_add_markers(camp, group, markers)
			spawner.request(group)


func _put_to_sleep(camp: Camp) -> void:
	camp.awake = false
	spawner.cancel(_prefix(camp))
	for unit: Node3D in spawner.active_units():
		var group: StringName = spawner.group_of(unit)
		if String(group).begins_with(_prefix(camp)):
			camp.left[group] = spawner.group_alive(group)
	for unit: Node3D in spawner.active_units():
		if String(spawner.group_of(unit)).begins_with(_prefix(camp)):
			spawner.despawn(unit)
	camp.stage.queue_free()
	camp.stage = null


static func _prefix(camp: Camp) -> String:
	return "wide_%d_" % camp.place.place_seed


func _groups(camp: Camp) -> Array[SpawnGroupDef]:
	var units: PackedStringArray = RED_UNITS if camp.team == Team.Faction.RED else BLUE_UNITS
	var out: Array[SpawnGroupDef] = []
	for i: int in 3:
		out.append(_group(camp, "gun%d" % i, units[0], 1, false))
	out.append(_group(camp, "depot", units[1], 1, false))
	for i: int in 3:
		out.append(_group(camp, "tank%d" % i, units[2], 1, true))
	if not _patrol_of(camp.place).is_empty():
		out.append(_group(camp, "lead", units[4], 1, true))
		var column: SpawnGroupDef = _group(camp, "column", units[3], COLUMN - 1, true)
		column.delay_s = COLUMN_INTERVAL_S
		column.interval_s = COLUMN_INTERVAL_S
		out.append(column)
	return out


func _group(camp: Camp, part: String, unit: String, count: int, drives: bool) -> SpawnGroupDef:
	var group: SpawnGroupDef = SpawnGroupDef.new()
	group.id = StringName(_prefix(camp) + part)
	group.unit = load(UNIT % unit)
	group.team = camp.team
	var left: int = camp.left.get(group.id, count)
	group.count = mini(count, left)
	group.spawn_marker = StringName(String(group.id) + "_at")
	if drives:
		group.patrol_marker = StringName(String(group.id) + "_lane")
	return group


## Markers of a group around the yard of the camp.
func _add_markers(camp: Camp, group: SpawnGroupDef, markers: Dictionary[StringName, Node]) -> void:
	var part: String = String(group.id).trim_prefix(_prefix(camp))
	var number: int = int(part.right(1))
	var spot: Vector2 = Vector2.ZERO
	if part.begins_with("gun"):
		spot = Vector2.from_angle(0.6 + number * TAU / 3.0) * 135.0
	elif part == "depot":
		spot = Vector2(-125.0, 0.0)
	elif part.begins_with("tank"):
		spot = Vector2(20.0 + number * 14.0, 8.0)
	var at: Vector3 = _on_ground(camp.place.at + spot.rotated(camp.place.turn))
	var marker: SpawnMarker3D = SpawnMarker3D.new()
	marker.marker_id = group.spawn_marker
	marker.spread_radius = 0.0
	camp.stage.add_child(marker)
	marker.global_position = at
	marker.rotation.y = -camp.place.turn
	markers[group.spawn_marker] = marker
	if group.patrol_marker == &"":
		return
	var lane: LanePath3D = LanePath3D.new()
	lane.marker_id = group.patrol_marker
	lane.curve = Curve3D.new()
	if part == "lead" or part == "column":
		for point: Vector2 in _patrol_of(camp.place):
			lane.curve.add_point(_on_ground(point))
	else:
		# Parked: a lane of one vehicle length.
		lane.curve.add_point(at)
		lane.curve.add_point(at + Vector3(4.0, 0.0, 0.0).rotated(Vector3.UP, -camp.place.turn - PI * 0.5))
	camp.stage.add_child(lane)
	markers[group.patrol_marker] = lane


func _on_ground(at: Vector2) -> Vector3:
	return Vector3(at.x, _ground.road_height(at.x, at.y), at.y)


## The way of the column of a camp: along the shortest of its roads to the next settlement, a turn there, and back into
## the camp, always on the right-hand side. Empty for a camp without a road.
func _patrol_of(place: WidePlaces.Place) -> PackedVector2Array:
	var best: PackedVector2Array = PackedVector2Array()
	for road: WidePlaces.Road in _ground.places.roads:
		var points: PackedVector2Array = road.points.duplicate()
		if points[points.size() - 1].distance_to(place.at) < 1.0:
			points.reverse()
		if points[0].distance_to(place.at) < 1.0 and not road.is_rail and not WideTracks._is_inside(points[-1]):
			if best.is_empty() or points.size() < best.size():
				best = points
	var out: PackedVector2Array = PackedVector2Array()
	for way: int in 2 if not best.is_empty() else 0:
		for i: int in best.size():
			var along: Vector2 = best[mini(i + 1, best.size() - 1)] - best[maxi(i - 1, 0)]
			out.append(best[i] + along.normalized().orthogonal() * -KEEP_RIGHT)
		best.reverse()
	return out
