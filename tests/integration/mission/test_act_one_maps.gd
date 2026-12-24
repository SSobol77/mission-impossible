# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Act I maps (M5-11): Border Skies kit on every map, one landmark, lighting preset from
## docs/assets/15-mission-maps.md §3, and the GU-*-DEPOT / FACTORY / AIRFIELD structures.
extends GdUnitTestSuite

const LIGHTING: Dictionary[String, String] = {
	"m00": "day_clear",
	"m01": "day_clear",
	"m02": "day_clear",
	"m03": "day_clear",
	"m04": "day_overcast",
	"m05": "dusk",
}
const PROP_KINDS: int = 16
const STRUCTURES: PackedStringArray = [
	"blue_depot", "red_depot", "blue_factory", "red_factory", "blue_airfield", "red_airfield"
]


func _map(mission: String) -> Node3D:
	var path: String = "res://content/missions/%s/map.tscn" % mission
	var map: Node3D = (load(path) as PackedScene).instantiate()
	add_child(map)
	auto_free(map)
	return map


func test_every_act_one_map_uses_the_border_kit() -> void:
	for mission: String in LIGHTING:
		var map: Node3D = _map(mission)
		assert_str(str(map.get_meta(&"biome"))).override_failure_message(mission).is_equal("border_skies")
		var props: Array[Node] = map.get_node("Props").get_children()
		assert_int(props.size()).override_failure_message(mission).is_equal(PROP_KINDS)
		for scatter: Node in props:
			var count: int = (scatter as PropScatter).multimesh.instance_count
			assert_int(count).override_failure_message("%s %s" % [mission, scatter.name]).is_greater(0)
		assert_object(map.get_node("Terrain/Roads")).is_not_null()


func test_every_map_has_one_landmark_and_its_lighting_preset() -> void:
	# Maps are authored for HIGH; `Quality` rewrites the sun for the active tier when it enters the tree.
	Quality.set_session_tier(QualityProfile.Tier.HIGH)
	for mission: String in LIGHTING:
		var map: Node3D = _map(mission)
		assert_str(str(map.get_meta(&"lighting"))).override_failure_message(mission).is_equal(LIGHTING[mission])
		var landmark: Node3D = map.get_node("Scenery/Landmark") as Node3D
		assert_object(landmark).override_failure_message(mission).is_not_null()
		var meshes: Array[Node] = landmark.find_children("*", "MeshInstance3D", true, false)
		assert_bool(meshes.is_empty()).override_failure_message(mission).is_false()
		var landmark_height: float = map.get_meta(&"landmark_height_m")
		assert_float(landmark_height).is_greater_equal(25.0)  # pixel check: tests/tools
		var sun: DirectionalLight3D = map.get_node("Sun") as DirectionalLight3D
		assert_bool(sun.shadow_enabled).is_true()
		assert_int(sun.directional_shadow_mode).is_equal(DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	Quality.set_session_tier(-1)


func test_map_sun_follows_the_active_quality_tier() -> void:
	Quality.set_session_tier(QualityProfile.Tier.LOW)
	var low_sun: DirectionalLight3D = _map("m01").get_node("Sun") as DirectionalLight3D
	assert_bool(low_sun.shadow_enabled).is_false()
	Quality.set_session_tier(QualityProfile.Tier.MEDIUM)
	var medium_sun: DirectionalLight3D = _map("m02").get_node("Sun") as DirectionalLight3D
	assert_bool(medium_sun.shadow_enabled).is_true()
	assert_int(medium_sun.directional_shadow_mode).is_equal(DirectionalLight3D.SHADOW_ORTHOGONAL)
	Quality.set_session_tier(-1)


func test_terrain_only_receives_shadows_on_act_one_maps() -> void:
	var map: Node3D = _map("m04")
	await get_tree().process_frame
	for chunk: Node in map.get_node("Terrain").get_children():
		for mesh: Node in chunk.find_children("*", "MeshInstance3D", true, false):
			assert_int((mesh as MeshInstance3D).cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


func test_dusk_and_overcast_differ_from_day_clear() -> void:
	var clear: Environment = (_map("m00").get_node("WorldEnvironment") as WorldEnvironment).environment
	var overcast: Environment = (_map("m04").get_node("WorldEnvironment") as WorldEnvironment).environment
	var dusk: Environment = (_map("m05").get_node("WorldEnvironment") as WorldEnvironment).environment
	assert_bool(clear.fog_light_color != overcast.fog_light_color).is_true()
	assert_bool(clear.fog_light_color != dusk.fog_light_color).is_true()
	assert_float(dusk.fog_depth_end).is_greater(4000.0)


func test_structures_validate_and_have_rubble() -> void:
	for id: String in STRUCTURES:
		var def: GroundUnitDef = load("res://content/units/%s.tres" % id) as GroundUnitDef
		assert_object(def).override_failure_message(id).is_not_null()
		assert_str(str(def.id)).is_equal(id)
		assert_int(def.kind).is_equal(GroundUnitDef.Kind.STRUCTURE)
		assert_array(Array(def.validate())).override_failure_message(id).is_empty()
		assert_object(def.model).is_not_null()
		assert_object(def.rubble_model).is_not_null()
		var expected_team: Team.Faction = Team.Faction.BLUE if id.begins_with("blue") else Team.Faction.RED
		assert_int(def.team).is_equal(expected_team)
