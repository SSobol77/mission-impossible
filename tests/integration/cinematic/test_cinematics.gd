# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Real-time cinematics (M7-11): every shipped cinematic is valid and localised, the player bakes the
## camera, actors, subtitles and effects into one AnimationPlayer animation, and skip ends it.
extends GdUnitTestSuite

const LOCALES: PackedStringArray = ["en", "pl", "ru", "zh-Hans"]


func _all_ids() -> Array[StringName]:
	var ids: Array[StringName] = CinematicSchedule.story_order()
	ids.append(CinematicSchedule.TRAILER)
	return ids


func _player(id: StringName) -> CinematicPlayer:
	var player: CinematicPlayer = CinematicPlayer.new()
	add_child(player)
	auto_free(player)
	var def: CinematicDef = load(CinematicSchedule.path(id))
	player.setup(def)
	return player


func test_every_cinematic_exists_is_valid_and_fits_the_spec_lengths() -> void:
	for id: StringName in _all_ids():
		var def: CinematicDef = load(CinematicSchedule.path(id))
		assert_object(def).override_failure_message("missing %s" % id).is_not_null()
		assert_str(String(def.id)).is_equal(String(id))
		assert_array(def.validate()).override_failure_message(str(def.validate())).is_empty()
		var limits: Vector2 = Vector2(15, 15)
		if id == CinematicSchedule.INTRO or id == CinematicSchedule.FINALE:
			limits = Vector2(60, 60)
		elif String(id).begins_with("act_") and not String(id).begins_with("act_end"):
			limits = Vector2(20, 30)
		elif id == CinematicSchedule.TRAILER:
			limits = Vector2(30, 60)
		assert_float(def.length_s).is_between(limits.x, limits.y)
		assert_array(def.lines).is_not_empty()


func test_all_cinematic_text_is_translated_in_every_language() -> void:
	Localization.ensure_loaded(Localization.DEFAULT_DIR)
	for id: StringName in _all_ids():
		var def: CinematicDef = load(CinematicSchedule.path(id))
		var keys: Array[StringName] = [def.title_key]
		for line: CinematicLineDef in def.lines:
			keys.append(line.text_key)
			if line.speaker_key != &"":
				keys.append(line.speaker_key)
		for locale: String in LOCALES:
			var strings: Dictionary = Localization.strings_of(locale, Localization.DEFAULT_DIR)
			for key: StringName in keys:
				assert_bool(strings.has(String(key))).override_failure_message("%s: %s" % [locale, key]).is_true()
	for locale: String in LOCALES:
		var strings: Dictionary = Localization.strings_of(locale, Localization.DEFAULT_DIR)
		assert_bool(strings.has("CINEMATIC_HOLD_TO_SKIP")).is_true()
		assert_bool(strings.has("CAMPAIGN_CINEMATICS")).is_true()


func test_animation_drives_the_camera_along_each_shot() -> void:
	var player: CinematicPlayer = _player(&"intro")
	var anim: Animation = player.animation_player.get_animation(CinematicPlayer.ANIMATION)
	assert_float(anim.length).is_equal(player.def.length_s)
	for shot: CinematicShotDef in player.def.shots:
		var mid: float = shot.start_s + shot.duration_s * 0.5
		player.seek(mid)
		var want: Transform3D = player.shot_transform(shot, 0.5)
		assert_float(player.camera.global_position.distance_to(want.origin)).is_less(1.0)
		assert_float(player.camera.fov).is_equal_approx(shot.fov, 0.01)


func test_actors_appear_only_while_they_move() -> void:
	var player: CinematicPlayer = _player(&"intro")
	var first_fighter: int = player.def.actors[0].count
	var fighters: CinematicActorDef = player.def.actors[1]
	var node: Node3D = player.actor_nodes[first_fighter]
	player.seek(fighters.start_s - 1.0)
	assert_bool(node.visible).is_false()
	player.seek(fighters.start_s + fighters.duration_s * 0.5)
	assert_bool(node.visible).is_true()
	var path: PackedVector3Array = player.actor_path(fighters)
	assert_float(node.global_position.y).is_greater(path[0].y)


func test_subtitles_and_effects_fire_and_skip_finishes() -> void:
	var player: CinematicPlayer = _player(&"act_end_1")
	var lines: Array[StringName] = []
	player.line_changed.connect(
		func(key: StringName, _speaker: StringName, _style: CinematicLineDef.Style) -> void: lines.append(key)
	)
	var finished: Array[bool] = []
	player.finished.connect(func() -> void: finished.append(true))
	player.play()
	var first_line: CinematicLineDef = player.def.lines[0]
	player.animation_player.advance(first_line.start_s + 0.2)
	assert_array(lines).contains([first_line.text_key])
	var plays_before: int = player.fx.plays(&"fx_exp_gnd_l")
	player.animation_player.advance(player.def.events[-1].time_s - first_line.start_s)
	assert_int(player.fx.plays(&"fx_exp_gnd_l")).is_greater(plays_before)
	player.skip()
	assert_array(finished).has_size(1)
	assert_str(String(lines[-1])).is_empty()
	player.skip()
	assert_array(finished).has_size(1)
