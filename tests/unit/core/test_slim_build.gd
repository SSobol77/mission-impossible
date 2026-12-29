# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Slim version for old computers and phones (M8-82).
extends GdUnitTestSuite


func test_only_the_feature_or_the_argument_turns_it_on() -> void:
	assert_bool(SlimBuild.is_active(PackedStringArray())).is_false()
	assert_bool(SlimBuild.is_active(PackedStringArray(["--touch"]))).is_false()
	assert_bool(SlimBuild.is_active(PackedStringArray(["--slim"]))).is_true()
	assert_float(SlimBuild.model_range()).is_equal(1.0)


func test_every_replacement_shader_keeps_the_uniforms_it_shares() -> void:
	for path: String in SlimBuild.SHADERS:
		var full: Shader = load(path) as Shader
		var slim: Shader = load(SlimBuild.SHADERS[path]) as Shader
		assert_object(slim).is_not_null()
		assert_int(slim.get_mode()).is_equal(full.get_mode())
		var known: Dictionary[String, int] = {}
		for uniform: Dictionary in full.get_shader_uniform_list():
			known[uniform["name"]] = uniform["type"]
		for uniform: Dictionary in slim.get_shader_uniform_list():
			var id: String = uniform["name"]
			assert_bool(known.has(id)).override_failure_message("%s: new uniform %s" % [path, id]).is_true()
			assert_int(uniform["type"]).is_equal(known.get(id, -1))


func test_slim_tiers_are_valid_and_lighter() -> void:
	var full: QualityTable = load("res://content/platform/quality_tiers.tres") as QualityTable
	var slim: QualityTable = load("res://content/platform/quality_slim.tres") as QualityTable
	assert_array(Array(slim.validate())).is_empty()
	for tier: QualityProfile.Tier in QualityProfile.Tier.values():
		var before: QualityProfile = full.profile(tier)
		var after: QualityProfile = slim.profile(tier)
		assert_float(after.render_scale).is_less_equal(before.render_scale)
		assert_int(after.max_fx_emitters).is_less(before.max_fx_emitters)
		assert_int(after.max_missile_trails).is_less(before.max_missile_trails)
		assert_bool(after.shadows).is_false()


func test_every_mission_map_has_a_ground_picture_or_its_own() -> void:
	for folder: String in DirAccess.get_directories_at("res://content/missions"):
		var path: String = "res://content/missions/%s/map.tscn" % folder
		if not ResourceLoader.exists(path):
			continue
		var map: Node = auto_free((load(path) as PackedScene).instantiate())
		var terrain: String = SlimGround.terrain_of(map)
		if terrain == "":
			# The maps made from terrain models bring a picture with their material.
			var text: String = FileAccess.get_file_as_string(path)
			assert_bool(text.contains("green_plateau") or text.contains("death_valley")).is_true()
		else:
			assert_bool(ResourceLoader.exists(SlimGround.PICTURE % terrain)).is_true()
