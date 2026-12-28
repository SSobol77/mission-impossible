# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite
## M8-65: vehicles stand on the ground of every map: not in the air, not in a slope, not below the water.

const MISSIONS: String = "res://content/missions"
const FORD_MAP: String = "res://content/missions/m03/map.tscn"
## Steepest tilt of a vehicle and largest gap under or over its tracks.
const MAX_TILT_DEG: float = 25.0
const MAX_GAP_M: float = 0.6
const STEP_M: float = 7.0


func _map(path: String) -> Node3D:
	var map: Node3D = auto_free((load(path) as PackedScene).instantiate())
	add_child(map)
	return map


## Lanes that boats use, by map marker id.
func _boat_lanes(mission: MissionDef) -> Array[StringName]:
	var lanes: Array[StringName] = []
	for group: SpawnGroupDef in mission.spawn_groups:
		var unit: GroundUnitDef = group.unit as GroundUnitDef
		if unit != null and unit.floats:
			lanes.append(group.patrol_marker)
	return lanes


func _check(surface: GroundSurface, pose: Transform3D, where: String) -> void:
	var gaps: PackedFloat32Array = PackedFloat32Array()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2.ZERO]:
		var foot: Vector3 = pose * Vector3(corner.x * LaneBed.HALF.x, 0.0, corner.y * LaneBed.HALF.y)
		gaps.append(foot.y - surface.height_at(foot.x, foot.z))
	for gap: float in gaps:
		assert_float(absf(gap)).override_failure_message("%s: gaps %s" % [where, gaps]).is_less(MAX_GAP_M)
	assert_float(rad_to_deg(pose.basis.y.angle_to(Vector3.UP))).override_failure_message(where).is_less(MAX_TILT_DEG)
	(
		assert_bool(surface.is_under_water(pose.origin.x, pose.origin.z))
		. override_failure_message("%s: below the water" % where)
		. is_false()
	)


func test_vehicles_stand_on_the_ground_along_every_lane() -> void:
	var lanes: int = 0
	for key: String in DirAccess.get_directories_at(MISSIONS):
		var folder: String = MISSIONS.path_join(key)
		if not ResourceLoader.exists(folder.path_join("mission.tres")):
			continue
		var mission: MissionDef = load(folder.path_join("mission.tres"))
		var boats: Array[StringName] = _boat_lanes(mission)
		var map: Node3D = mission.map_scene.instantiate()
		add_child(map)
		var surface: GroundSurface = GroundSurface.of(map)
		for node: Node in map.find_children("*", "LanePath3D", true, false):
			var lane: LanePath3D = node as LanePath3D
			if boats.has(lane.marker_id):
				continue
			lanes += 1
			var bed: LaneBed = LaneBed.along(lane.world_points(), surface)
			var distance: float = 2.0
			while distance < lane.length() - 2.0:
				var at: Vector3 = lane.position_at(distance)
				var forward: Vector3 = lane.position_at(distance + 1.0) - lane.position_at(distance - 1.0)
				forward.y = 0.0
				var pose: Transform3D = bed.pose(at, distance, forward.normalized())
				_check(surface, pose, "%s %s @%d m" % [key, lane.marker_id, int(distance)])
				distance += STEP_M
		map.free()
	assert_int(lanes).is_greater(4)


func test_ground_sites_stand_on_dry_land() -> void:
	# M8-65: one anti-aircraft gun of M03 stood on the bed of the river.
	var checked: int = 0
	for key: String in DirAccess.get_directories_at(MISSIONS):
		var path: String = MISSIONS.path_join(key).path_join("mission.tres")
		if not ResourceLoader.exists(path):
			continue
		var mission: MissionDef = load(path)
		var map: Node3D = mission.map_scene.instantiate()
		add_child(map)
		var surface: GroundSurface = GroundSurface.of(map)
		var markers: Dictionary[StringName, Node] = MapMarkers.by_id(map)
		for group: SpawnGroupDef in mission.spawn_groups:
			var unit: GroundUnitDef = group.unit as GroundUnitDef
			if unit == null or unit.floats:
				continue
			var marker: SpawnMarker3D = markers[group.spawn_marker] as SpawnMarker3D
			if marker == null:
				continue
			for i: int in group.count:
				var at: Vector2 = marker.slot_position(i, group.count)
				var where: String = "%s %s %d" % [key, group.spawn_marker, i]
				assert_bool(is_nan(surface.height_at(at.x, at.y))).override_failure_message(where).is_false()
				assert_bool(surface.is_under_water(at.x, at.y)).override_failure_message(where).is_false()
				checked += 1
		map.free()
	assert_int(checked).is_greater(40)


func test_the_ford_is_crossed_on_the_pontoon_bridge() -> void:
	var map: Node3D = _map(FORD_MAP)
	var surface: GroundSurface = GroundSurface.of(map)
	var lane: LanePath3D = MapMarkers.by_id(map)[&"lane_ford"] as LanePath3D
	var river: Vector3 = (MapMarkers.by_id(map)[&"capture_ford"] as Node3D).global_position
	# Upstream there is only water and the bed of the river, on the bridge a deck 1 m above the water.
	assert_bool(surface.is_under_water(river.x, river.z + 40.0, 2.0)).is_true()
	assert_float(surface.height_at(river.x, river.z)).is_equal_approx(0.0, 0.1)
	var closest: float = INF
	for point: Vector3 in lane.world_points():
		closest = minf(closest, Vector2(point.x - river.x, point.z - river.z).length())
	assert_float(closest).is_less(5.0)


func test_pose_follows_the_slope_in_both_directions() -> void:
	var map: Node3D = auto_free(Node3D.new())
	var terrain: Node3D = Node3D.new()
	terrain.name = "Terrain"
	map.add_child(terrain)
	var ground: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(200, 200)
	ground.mesh = plane
	ground.name = "Slope"
	ground.rotation.x = deg_to_rad(10.0)
	terrain.add_child(ground)
	var surface: GroundSurface = GroundSurface.of(map)
	for forward: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.RIGHT]:
		var pose: Transform3D = surface.pose(Vector3(5, 99, 20), forward, LaneBed.HALF)
		assert_float(rad_to_deg(pose.basis.y.angle_to(Vector3.UP))).is_equal_approx(10.0, 0.1)
		assert_float(pose.basis.determinant()).is_equal_approx(1.0, 0.001)
		assert_float(pose.origin.y).is_equal_approx(surface.height_at(5, 20), 0.01)
		assert_float((-pose.basis.z).dot(forward)).is_greater(0.98)
	assert_bool(is_nan(surface.height_at(500, 0))).is_true()
	# Off the ground a vehicle keeps the height it was given.
	assert_float(surface.pose(Vector3(500, 7, 0), Vector3.FORWARD, LaneBed.HALF).origin.y).is_equal(7.0)
	assert_object(LaneBed.along(PackedVector3Array([Vector3.ZERO, Vector3.RIGHT]), GroundSurface.of(null))).is_null()
