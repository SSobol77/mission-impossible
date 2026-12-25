# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## HUD components (M3-12, docs/assets/14-ui.md §4) as reusable scenes, and UI sounds.
extends GdUnitTestSuite

const DIR: String = "res://src/ui/hud/components/"


func _make(file: String) -> Node:
	var scene: PackedScene = load(DIR + file + ".tscn")
	var node: Node = scene.instantiate()
	add_child(node)
	auto_free(node)
	return node


func _objective(id: StringName, role: ObjectiveDef.Role) -> ObjectiveDef:
	var o: DestroyTargetsDef = DestroyTargetsDef.new()
	o.id = id
	o.role = role
	return o


func test_every_component_scene_instantiates_and_ignores_the_mouse() -> void:
	for file: String in [
		"hud_objective_tracker",
		"hud_timer",
		"hud_health_bar",
		"hud_band_gauge",
		"hud_ammo_panel",
		"hud_radio_box",
		"hud_warning_banner",
		"hud_radar",
		"hud_offscreen_indicators",
		"hud_lock_warning",
	]:
		var node: Control = _make(file) as Control
		assert_object(node).override_failure_message(file).is_not_null()
		assert_int(node.mouse_filter).override_failure_message(file).is_equal(Control.MOUSE_FILTER_IGNORE)


func test_tracker_shows_at_most_three_lines_active_first() -> void:
	var tracker: HudObjectiveTracker = _make("hud_objective_tracker")
	var entries: Array[HudObjectiveTracker.Entry] = [
		HudObjectiveTracker.Entry.new(
			_objective(&"done", ObjectiveDef.Role.PRIMARY), ObjectiveDef.State.COMPLETED, "a"
		),
		HudObjectiveTracker.Entry.new(_objective(&"bonus", ObjectiveDef.Role.BONUS), ObjectiveDef.State.ACTIVE, "b"),
		HudObjectiveTracker.Entry.new(_objective(&"main", ObjectiveDef.Role.PRIMARY), ObjectiveDef.State.ACTIVE, "c"),
		HudObjectiveTracker.Entry.new(_objective(&"side", ObjectiveDef.Role.SECONDARY), ObjectiveDef.State.ACTIVE, "d"),
	]
	var shown: Array[StringName] = tracker.show_entries(entries)
	assert_array(shown).contains_exactly([&"main", &"side", &"bonus"])
	# Fewer entries: unused rows hide; a completed objective is tinted Objective yellow.
	shown = tracker.show_entries([entries[0]])
	assert_array(shown).contains_exactly([&"done"])
	var row: HBoxContainer = tracker.get_child(0)
	assert_that(row.modulate).is_equal(UiTheme.OBJECTIVE)
	assert_bool((tracker.get_child(1) as Control).visible).is_false()


func test_health_bar_segments_and_low_flash() -> void:
	var bar: HudHealthBar = _make("hud_health_bar")
	assert_int(HudHealthBar.lit_segments(1.0)).is_equal(10)
	assert_int(HudHealthBar.lit_segments(0.71)).is_equal(8)
	assert_int(HudHealthBar.lit_segments(0.0)).is_equal(0)
	bar.set_ratio(0.7)
	assert_str(bar.caption()).is_equal("HP 70%")
	assert_bool(bar.is_low()).is_false()
	# The lost part stays lit for a moment and then runs out; a resting bar costs nothing.
	assert_float(bar.trail).is_equal(1.0)
	assert_bool(bar.is_processing()).is_true()
	bar._process(1.0)
	assert_float(bar.trail).is_equal_approx(0.7, 0.0001)
	assert_bool(bar.is_processing()).is_false()
	bar.set_ratio(0.2)
	assert_bool(bar.is_low()).is_true()
	assert_bool(bar.is_processing()).is_true()
	bar.set_ratio(0.0)
	assert_bool(bar.is_low()).is_false()


func test_band_gauge_slides_to_the_new_band() -> void:
	var gauge: HudBandGauge = _make("hud_band_gauge")
	gauge.set_band(AltitudeBand.Band.MID, false)
	assert_str(gauge.caption()).is_equal("MID")
	assert_float(gauge.highlight).is_equal(1.0)
	gauge.set_band(AltitudeBand.Band.HIGH)
	assert_str(gauge.caption()).is_equal("HIGH")
	await get_tree().create_timer(HudBandGauge.TRANSITION_S + 0.15).timeout
	assert_float(gauge.highlight).is_equal_approx(2.0, 0.001)


func test_timer_shows_clock_and_star_icons() -> void:
	var timer: HudTimer = _make("hud_timer")
	timer.set_state("04:20", 2)
	assert_str(timer.display_text()).is_equal("⏱ 04:20   ★★☆")
	var stars: Array[TextureRect] = []
	for child: Node in timer.get_children():
		if child is TextureRect:
			stars.append(child)
	assert_int(stars.size()).is_equal(4)
	assert_object(stars[1].texture).is_equal(UiFlightTheme.picture("star"))
	assert_object(stars[3].texture).is_equal(UiFlightTheme.picture("star_empty"))


func test_warning_banner_shows_the_most_urgent_with_text() -> void:
	var banner: HudWarningBanner = _make("hud_warning_banner")
	assert_int(HudWarningBanner.most_urgent(true, true, true, true)).is_equal(HudWarningBanner.Warning.PULL_UP)
	assert_int(HudWarningBanner.most_urgent(false, true, true, true)).is_equal(HudWarningBanner.Warning.MISSILE)
	assert_int(HudWarningBanner.most_urgent(false, false, true, true)).is_equal(HudWarningBanner.Warning.LOW_HP)
	assert_int(HudWarningBanner.most_urgent(false, false, false, true)).is_equal(HudWarningBanner.Warning.BOUNDS)
	assert_int(HudWarningBanner.most_urgent(false, false, false, false)).is_equal(HudWarningBanner.Warning.NONE)
	banner.set_warning(HudWarningBanner.Warning.LOW_HP)
	assert_str(banner.current_text()).is_equal(tr("HUD_WARN_LOW_HP"))
	banner.set_warning(HudWarningBanner.Warning.NONE)
	assert_str(banner.current_text()).is_empty()


func test_ammo_panel_hides_entries_not_carried() -> void:
	var panel: HudAmmoPanel = _make("hud_ammo_panel")
	panel.set_counts("∞", "", "4")
	assert_bool((panel.get_child(0) as Control).visible).is_true()
	assert_bool((panel.get_child(1) as Control).visible).is_false()
	assert_bool((panel.get_child(2) as Control).visible).is_true()


func test_ui_sounds_exist_short_and_play_on_the_ui_bus() -> void:
	for sound: StringName in UiSounds.ALL:
		var stream: AudioStream = UiSounds.stream(sound)
		assert_object(stream).override_failure_message(String(sound)).is_not_null()
		var limit: float = 1.5 if sound == UiSounds.UNLOCK else 0.3
		assert_float(stream.get_length()).override_failure_message(String(sound)).is_less_equal(limit)
	var before: int = AudioDirector.one_shots_played
	assert_bool(UiSounds.play(UiSounds.TAP)).is_true()
	assert_int(AudioDirector.one_shots_played).is_equal(before + 1)
	assert_str(String(UiSounds.star(3))).is_equal("star_03")


func test_kit_buttons_use_the_theme_and_play_a_sound() -> void:
	var pressed: Array[int] = [0]
	var b: Button = UiKit.button("Go", func() -> void: pressed[0] += 1)
	auto_free(b)
	assert_bool(b.has_theme_font_size_override(&"font_size")).is_false()
	var before: int = AudioDirector.one_shots_played
	b.pressed.emit()
	assert_int(pressed[0]).is_equal(1)
	assert_int(AudioDirector.one_shots_played).is_equal(before + 1)
	var label: Label = auto_free(UiKit.label("x", UiTheme.HEADING))
	assert_str(String(label.theme_type_variation)).is_equal("HeadingLabel")


func test_enlarged_radio_text_shrinks_to_its_height_limit() -> void:
	Accessibility.set_text_scale(1.5)
	var box: HudRadioBox = _make("hud_radio_box")
	box.sounds_enabled = false
	box.size = Vector2(760, 80)
	var message: ShowMessageActionDef = ShowMessageActionDef.new()
	message.text_key = &"MSG_M17_RECON"
	message.duration_s = 60.0
	box.enqueue(message)
	await get_tree().process_frame
	await get_tree().process_frame
	var enlarged: int = box.text_size()
	var tall: float = box.size.y
	box.max_height = tall - 10.0
	box.size.y = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(box.text_size()).is_less(enlarged)
	assert_float(box.size.y).is_less_equal(tall - 10.0)
	# Never smaller than a fixed share of the normal size.
	box.max_height = 1.0
	assert_int(box.text_size()).is_equal(roundi(enlarged * HudRadioBox.SMALLEST_SHARE / 1.5))
	Accessibility.set_text_scale(1.0)
