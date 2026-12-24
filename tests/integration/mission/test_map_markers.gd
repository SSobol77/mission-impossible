# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const MAP: String = "res://content/missions/test_flight/map.tscn"
const TEMPLATE: String = "res://content/missions/_template/mission.tres"
const MAP_IDS: Array[StringName] = [
	&"aa_site_north",
	&"area_red_base",
	&"area_waypoint",
	&"capture_bridge",
	&"lane_red_road",
	&"spawn_blue_player",
	&"spawn_red_east",
	&"spawn_red_north",
]


func _scene() -> Node3D:
	var root: Node3D = auto_free(Node3D.new())
	add_child(root)
	return root


func _add(root: Node, marker: Node, marker_id: StringName) -> Node:
	marker.set(&"marker_id", marker_id)
	root.add_child(marker)
	marker.owner = root
	return marker


func test_duplicate_marker_id_produces_configuration_warning() -> void:
	var root: Node3D = _scene()
	var a: SpawnMarker3D = _add(root, SpawnMarker3D.new(), &"spawn_a")
	var b: AreaMarker3D = _add(root, AreaMarker3D.new(), &"spawn_a")
	var c: SpawnMarker3D = _add(root, SpawnMarker3D.new(), &"spawn_c")
	for marker: Node in [a, b]:
		var warnings: PackedStringArray = marker._get_configuration_warnings()
		assert_int(warnings.size()).is_equal(1)
		assert_str(warnings[0]).contains("Duplicate marker_id 'spawn_a'")
	assert_array(Array(c._get_configuration_warnings())).is_empty()
	assert_array(MapMarkers.duplicates(root)).contains_exactly([&"spawn_a"])
	# Renaming resolves it.
	b.marker_id = &"area_b"
	assert_array(Array(a._get_configuration_warnings())).is_empty()


func test_duplicates_across_marker_kinds_including_lanes() -> void:
	var root: Node3D = _scene()
	var lane: LanePath3D = LanePath3D.new()
	lane.curve = Curve3D.new()
	lane.curve.add_point(Vector3.ZERO)
	lane.curve.add_point(Vector3(0, 0, -100))
	_add(root, lane, &"route")
	var group: Node3D = Node3D.new()
	root.add_child(group)
	group.owner = root
	var point: CapturePoint3D = CapturePoint3D.new()
	point.marker_id = &"route"
	group.add_child(point)
	point.owner = root
	assert_str(lane._get_configuration_warnings()[0]).contains("Duplicate marker_id 'route'")
	assert_str(point._get_configuration_warnings()[0]).contains("2 markers")


func test_empty_id_and_short_lane_warn() -> void:
	var root: Node3D = _scene()
	var marker: SpawnMarker3D = _add(root, SpawnMarker3D.new(), &"")
	assert_str(marker._get_configuration_warnings()[0]).contains("marker_id is empty")
	var lane: LanePath3D = _add(root, LanePath3D.new(), &"lane")
	(
		assert_bool(
			Array(lane._get_configuration_warnings()).any(func(w: String) -> bool: return w.contains("2 points"))
		)
		. is_true()
	)


func test_test_map_markers_satisfy_template_mission() -> void:
	var scene: PackedScene = load(MAP)
	var ids: Array[StringName] = MapMarkers.ids_in_packed_scene(scene)
	assert_array(ids).contains_exactly(MAP_IDS)
	var map: Node = auto_free(scene.instantiate())
	assert_array(MapMarkers.ids(map)).contains_exactly(MAP_IDS)
	assert_array(MapMarkers.duplicates(map)).is_empty()
	var mission: MissionDef = load(TEMPLATE)
	assert_array(Array(mission.validate_markers(ids))).is_empty()


func test_spawn_marker_heading_and_slots() -> void:
	var root: Node3D = _scene()
	var marker: SpawnMarker3D = _add(root, SpawnMarker3D.new(), &"s")
	marker.position = Vector3(100, 0, 50)
	assert_float(marker.heading()).is_equal_approx(0.0, 0.001)
	marker.rotation.y = PI * 0.5
	# Forward -Z rotated 90° about Y points to -X: heading 270 (west).
	assert_float(marker.heading()).is_equal_approx(270.0, 0.001)
	marker.spread_radius = 40.0
	assert_vector(marker.slot_position(0, 1)).is_equal(Vector2(100, 50))
	assert_vector(marker.slot_position(0, 4)).is_equal_approx(Vector2(140, 50), Vector2(0.001, 0.001))
	assert_vector(marker.slot_position(1, 4)).is_equal_approx(Vector2(100, 90), Vector2(0.001, 0.001))


func test_area_shapes_ignore_height_and_follow_yaw() -> void:
	var root: Node3D = _scene()
	var circle: AreaMarker3D = _add(root, AreaMarker3D.new(), &"c")
	circle.position = Vector3(0, 5, 0)
	circle.radius = 100.0
	assert_bool(circle.contains(Vector3(60, 900, 60))).is_true()
	assert_bool(circle.contains(Vector3(80, 0, 80))).is_false()
	var box: AreaMarker3D = _add(root, AreaMarker3D.new(), &"b")
	box.shape = AreaMarker3D.Shape.BOX
	box.size = Vector2(200, 20)
	assert_bool(box.contains_ground(Vector2(90, 0))).is_true()
	assert_bool(box.contains_ground(Vector2(0, 90))).is_false()
	box.rotation.y = PI * 0.5
	assert_bool(box.contains_ground(Vector2(90, 0))).is_false()
	assert_bool(box.contains_ground(Vector2(0, 90))).is_true()


func test_capture_point_and_lane_sampling() -> void:
	var root: Node3D = _scene()
	var point: CapturePoint3D = _add(root, CapturePoint3D.new(), &"p")
	point.radius = 50.0
	assert_bool(point.contains_ground(Vector2(30, 30))).is_true()
	assert_bool(point.contains_ground(Vector2(40, 40))).is_false()
	var lane: LanePath3D = LanePath3D.new()
	lane.curve = Curve3D.new()
	lane.curve.add_point(Vector3.ZERO)
	lane.curve.add_point(Vector3(0, 0, -100))
	_add(root, lane, &"l")
	lane.position = Vector3(10, 0, 0)
	assert_float(lane.length()).is_equal_approx(100.0, 0.5)
	assert_vector(lane.position_at(50.0)).is_equal_approx(Vector3(10, 0, -50), Vector3(0.5, 0.5, 0.5))
	assert_vector(lane.position_at(500.0)).is_equal_approx(Vector3(10, 0, -100), Vector3(0.5, 0.5, 0.5))
	lane.looped = true
	assert_vector(lane.position_at(130.0)).is_equal_approx(Vector3(10, 0, -30), Vector3(0.5, 0.5, 0.5))
	assert_int(lane.world_points().size()).is_greater(1)


func test_team_colors() -> void:
	assert_object(MapMarkers.team_color(Team.Faction.BLUE)).is_equal(MapMarkers.TEAM_COLORS[0])
	assert_object(MapMarkers.team_color(Team.Faction.RED)).is_equal(MapMarkers.TEAM_COLORS[1])
