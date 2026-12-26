# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Mission HUD (M3-06) on the template mission: tracker, timer/stars, status, radio, lock warning,
## radar, end banner, safe area. The mission is stepped manually (spawner + director).
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const DT: float = 1.0 / 60.0

var _sandbox: FlightSandbox
var _controller: MissionController
var _hud: MissionHud


func before_test() -> void:
	TranslationServer.set_locale("en")
	SceneRouter.current_params = {}
	# The layout around the flight controls; the view from behind has its own suite (test_pilot_hud.gd).
	Settings.set_value(&"controls", &"flight_view", FlightView.ABOVE)
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	_controller = _sandbox.get_node(^"MissionController")
	_hud = _sandbox.get_node(^"MissionHud")
	_controller.director.set_physics_process(false)
	_controller.spawner.set_physics_process(false)


func after_test() -> void:
	Settings.set_value(&"controls", &"flight_view", FlightView.BEHIND)
	Accessibility.set_text_scale(1.0)
	TranslationServer.set_locale("en")


func _tick(seconds: float) -> void:
	for i: int in roundi(seconds / DT):
		_controller.spawner.advance(DT)
		_controller.director.tick(DT)
	_hud._process(0.2)


func _kill_group(group_id: StringName) -> void:
	for node: Node3D in _controller.spawner.active_units():
		if _controller.spawner.group_of(node) == group_id:
			var health: Health = node.get(&"health")
			health.apply_damage(DamageInfo.new(1.0e6, DamageInfo.Type.BULLET, Team.Faction.BLUE, _sandbox.aircraft))


func test_mission_scene_places_player_and_binds_hud() -> void:
	assert_object(_hud.director).is_same(_controller.director)
	var spawn: Node3D = _controller.spawner.marker(MissionController.PLAYER_SPAWN_MARKER) as Node3D
	var player: Aircraft = _sandbox.aircraft
	assert_float(player.flight.position.x).is_equal_approx(spawn.global_position.x, 0.01)
	assert_float(player.flight.position.z).is_equal_approx(spawn.global_position.z, 0.01)
	assert_int(_sandbox.combat_session.reserve_lives).is_equal(_controller.mission.player_lives)
	assert_int(_controller.spawner.pool_misses).is_equal(0)


func test_objective_tracker_hides_hidden_objectives_and_shows_progress() -> void:
	_tick(0.1)
	assert_array(_hud.objective_lines.keys()).contains_exactly_in_any_order([&"destroy_wave", &"no_losses"])
	assert_str(_hud.objective_lines[&"destroy_wave"]).contains("Destroy the first wave and the AA site")
	assert_str(_hud.objective_lines[&"no_losses"]).starts_with("▸ ★ ")
	# SurviveFor shows the time still to hold (180 s).
	assert_str(_hud.objective_lines[&"no_losses"]).ends_with("03:00")
	_tick(2.0)
	_kill_group(&"red_wave_1")
	_tick(0.1)
	assert_str(_hud.objective_lines[&"destroy_wave"]).ends_with("2/4")
	# Wave one down: the hidden secondary appears.
	_tick(1.0)
	assert_str(_hud.objective_lines[&"reach_waypoint"]).contains("(2) Reach the western waypoint")
	# Active objective markers feed radar and indicators.
	assert_bool(_hud.contacts.objective_points.has(&"aa_site_north")).is_true()
	assert_bool(_hud.contacts.objective_points.has(&"area_waypoint")).is_true()


func test_clock_stars_and_status() -> void:
	_tick(1.0)
	# 600 s limit: remaining time; one star while nothing optional is done.
	assert_str(_hud.clock_text()).is_equal("⏱ 09:59   ★☆☆")
	assert_str(_hud.band_text()).is_equal("MID")
	assert_str(_hud.hp_text()).is_equal("HP 100%")
	var player: Aircraft = _sandbox.aircraft
	player.health.apply_damage(DamageInfo.new(30.0 + player.health.armor, DamageInfo.Type.BULLET, Team.Faction.RED))
	assert_str(_hud.hp_text()).is_equal("HP 70%")
	assert_str(_hud.status_ammo_text()).contains("Ammo")


func test_radio_messages_queue_and_expire() -> void:
	var first: ShowMessageActionDef = ShowMessageActionDef.new()
	first.text_key = &"MSG_TEMPLATE_SECOND_WAVE"
	first.duration_s = 1.0
	var second: ShowMessageActionDef = ShowMessageActionDef.new()
	second.text_key = &"MSG_TEMPLATE_WELL_DONE"
	second.speaker = ShowMessageActionDef.Speaker.WINGMAN
	second.duration_s = 1.0
	_hud.show_message(first)
	_hud.show_message(second)
	assert_str(_hud.radio_text()).is_equal("Command: Second wave inbound from the east!")
	# The radio box (UI-HUD-RADIO component) counts its messages down itself.
	_hud.radio_box()._process(1.1)
	assert_str(_hud.radio_text()).is_equal("Wingman: Target destroyed. Well done, pilot.")
	_hud.radio_box()._process(1.1)
	assert_str(_hud.radio_text()).is_empty()


func test_lock_warning_follows_threats_with_text_not_only_colour() -> void:
	var warning: LockWarning = _hud.lock_warning()
	assert_bool(warning.visible).is_false()
	var target: CombatTarget = _sandbox.aircraft.combat_target
	target.change_threat(1, 0)
	assert_bool(warning.visible).is_true()
	assert_str(warning.label_text()).is_equal("LOCK")
	target.change_threat(0, 1)
	assert_str(warning.label_text()).is_equal("MISSILE")
	target.change_threat(-1, -1)
	assert_bool(warning.visible).is_false()


func test_end_banner() -> void:
	_tick(0.5)
	assert_str(_hud.banner_text()).is_empty()
	_controller.director.abort()
	assert_str(_hud.banner_text()).starts_with("MISSION FAILED")


func test_safe_margins_scale_screen_pixels_to_viewport() -> void:
	var m: Vector4 = MissionHud.safe_margins(Vector2i(2340, 1080), Rect2i(90, 0, 2160, 1040), Vector2(1950, 900))
	assert_float(m.x).is_equal_approx(75.0, 0.01)
	assert_float(m.y).is_equal(0.0)
	assert_float(m.z).is_equal_approx(75.0, 0.01)
	assert_float(m.w).is_equal_approx(33.333, 0.01)
	assert_that(MissionHud.safe_margins(Vector2i.ZERO, Rect2i(), Vector2(10, 10))).is_equal(Vector4.ZERO)
	_hud.set_safe_margins(m)
	assert_float(_hud.safe_area_margins().x).is_equal(float(roundi(75.0 + MissionHud.EDGE_PAD)))


func test_radar_is_heading_up_and_clamped() -> void:
	var origin: Vector2 = Vector2(100, 100)
	var north: Vector2 = RadarView.to_radar(origin, 0.0, origin + Vector2(0, -750), 1500.0, 100.0)
	assert_vector(north).is_equal_approx(Vector2(0, -50), Vector2(0.01, 0.01))
	var east_heading_east: Vector2 = RadarView.to_radar(origin, 90.0, origin + Vector2(750, 0), 1500.0, 100.0)
	assert_vector(east_heading_east).is_equal_approx(Vector2(0, -50), Vector2(0.01, 0.01))
	var far: Vector2 = RadarView.to_radar(origin, 0.0, origin + Vector2(0, 9000), 1500.0, 100.0)
	assert_float(far.length()).is_equal_approx(100.0, 0.01)


func test_radar_direction_arrows_follow_aircraft_heading() -> void:
	var center: Vector2 = Vector2(32.0, 48.0)
	var north: PackedVector2Array = RadarView.direction_arrow(center, 0.0, 12.0)
	var east: PackedVector2Array = RadarView.direction_arrow(center, 90.0, 12.0)
	assert_vector(north[0]).is_equal_approx(center + Vector2.UP * 12.0, Vector2(0.01, 0.01))
	assert_vector(east[0]).is_equal_approx(center + Vector2.RIGHT * 12.0, Vector2(0.01, 0.01))


func test_lock_warning_covers_the_screen_and_stays_below_the_texts() -> void:
	var warning: LockWarning = _hud.lock_warning()
	warning.set_threat(1, 0)
	assert_vector(warning.size).is_equal(_hud.get_viewport().get_visible_rect().size)
	var box: Rect2 = warning.label_rect()
	assert_float(box.position.x).is_greater(0.0)
	assert_float(box.position.y).is_greater(0.0)
	assert_float(box.end.x).is_less(warning.size.x * 0.5 - _hud.gunsight.area().size.x * 0.5)
	# Below the texts at the top, whatever stands at the bottom of the screen.
	var low: float = warning.size.y * 0.5
	warning.keep_below([Rect2(0.0, 100.0, 50.0, low - 100.0), Rect2(0.0, warning.size.y - 50.0, 50.0, 40.0)])
	assert_float(warning.label_rect().position.y).is_between(low, low + 20.0)
	warning.set_threat(0, 0)
	assert_bool(warning.label_rect().has_area()).is_false()


func test_touch_radar_is_concentric_and_refreshes() -> void:
	var menu: SandboxMenu = _sandbox.get_node(^"SandboxMenu")
	menu.enable_touch(true)
	menu.touch_controls.update_visibility_for(InputDevice.Kind.TOUCH)
	_hud.set_safe_margins(Vector4(24.0, 18.0, 32.0, 12.0))
	await get_tree().process_frame
	var touch: TouchControls = menu.touch_controls
	var layout: TouchLayout = touch.layout
	var radar: RadarView = _hud.radar()
	assert_bool(radar.compact_mode).is_true()
	var radar_center: Vector2 = radar.get_global_transform_with_canvas() * (radar.size * 0.5)
	var stick_center: Vector2 = touch.get_global_transform_with_canvas() * layout.stick_center
	assert_vector(radar_center).is_equal_approx(stick_center, Vector2(0.01, 0.01))
	assert_vector(radar.size).is_equal_approx(Vector2.ONE * layout.radar_radius * 2.0, Vector2(0.01, 0.01))
	assert_float(layout.radar_radius).is_greater(layout.stick_radius)
	assert_int(touch.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
	assert_int(radar.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
	var before: int = radar.redraws
	radar._process(1.0 / RadarView.REFRESH_HZ)
	await get_tree().process_frame
	assert_int(radar.redraws).is_equal(before + 1)
	var origin: Vector2 = _hud.contacts.player_ground()
	var contact: Vector2 = origin + Vector2(0.0, -750.0)
	var heading_north: Vector2 = RadarView.to_radar(origin, 0.0, contact, radar.range_m, layout.radar_radius)
	var heading_east: Vector2 = RadarView.to_radar(origin, 90.0, contact, radar.range_m, layout.radar_radius)
	assert_float(heading_north.distance_to(heading_east)).is_greater(1.0)


func test_gamepad_gives_the_radar_its_own_glass() -> void:
	var menu: SandboxMenu = _sandbox.get_node(^"SandboxMenu")
	menu.enable_touch(true)
	menu.touch_controls.update_visibility_for(InputDevice.Kind.TOUCH)
	assert_bool(_hud.radar().compact_mode).is_true()
	menu.touch_controls.update_visibility_for(InputDevice.Kind.GAMEPAD)
	assert_bool(_hud.radar().compact_mode).is_false()


func test_touch_buttons_stay_clear_of_status_and_objectives() -> void:
	var menu: SandboxMenu = _sandbox.get_node(^"SandboxMenu")
	menu.enable_touch(true)
	await get_tree().process_frame
	var touch: TouchControls = menu.touch_controls
	var layout: TouchLayout = touch.layout
	var to_canvas: Transform2D = touch.get_global_transform_with_canvas()
	var status: Control = _hud.get_node(^"SafeArea/Frame/Status")
	var status_rect: Rect2 = status.get_global_rect()
	for button: TouchLayout.TouchButton in layout.centers:
		var button_rect: Rect2 = to_canvas * HudTouchGeometry.button_rect(layout, button)
		(
			assert_bool(status_rect.intersects(button_rect))
			. override_failure_message("status panel covers touch button %d" % button)
			. is_false()
		)
	assert_bool(status_rect.intersects(to_canvas * layout.lever_rect)).is_false()
	var pause_rect: Rect2 = to_canvas * HudTouchGeometry.button_rect(layout, TouchLayout.TouchButton.PAUSE)
	assert_bool(_hud._objectives.get_global_rect().intersects(pause_rect)).is_false()


func test_wingman_buttons_stay_clear_of_the_touch_controls() -> void:
	var menu: SandboxMenu = _sandbox.get_node(^"SandboxMenu")
	menu.enable_touch(true)
	await get_tree().process_frame
	var touch: TouchControls = menu.touch_controls
	var to_canvas: Transform2D = touch.get_global_transform_with_canvas()
	var radial: HudWingmanRadial = _hud.wingman_radial
	var buttons: Array[Button] = radial.option_buttons.duplicate()
	buttons.append(radial.toggle_button)
	for mirror: bool in [false, true]:
		# 320 dp high phone: the least room between the controls.
		touch.layout = TouchLayout.new(touch.size, Rect2(), touch.size.y / 320.0, 1.0, mirror)
		touch.layout_changed.emit()
		for button: Button in buttons:
			var rect: Rect2 = button.get_global_rect()
			assert_bool(touch.get_viewport_rect().encloses(rect)).is_true()
			for control: Rect2 in HudTouchGeometry.action_rects(touch.layout):
				(
					assert_bool(rect.intersects(to_canvas * control))
					. override_failure_message("%s covers %s, mirror %s" % [button.name, control, mirror])
					. is_false()
				)


func test_status_panel_fits_between_stick_and_buttons() -> void:
	# 20:9 phone, tablet and a phone with an enlarged display (320 dp), right- and left-handed.
	var content: Control = Control.new()
	content.custom_minimum_size = Vector2(420.0, 150.0)
	var panel: HudStatusPanel = HudStatusPanel.new()
	panel.add_child(content)
	var frame: Control = auto_free(Control.new())
	add_child(frame)
	frame.add_child(panel)
	for screen: Vector3 in [Vector3(1456, 672, 411), Vector3(1440, 1080, 768), Vector3(960, 540, 320)]:
		frame.size = Vector2(screen.x, screen.y)
		for mirror: bool in [false, true]:
			var layout: TouchLayout = TouchLayout.new(frame.size, Rect2(), screen.y / screen.z, 1.0, mirror)
			var cluster: Rect2 = HudTouchGeometry.action_cluster_rect(layout)
			var reach: Vector2 = Vector2.ONE * layout.radar_radius
			var radar: Rect2 = Rect2(layout.radar_center - reach, reach * 2.0)
			panel.place_between(radar, cluster)
			await get_tree().process_frame
			var rect: Rect2 = panel.get_global_rect()
			var about: String = "%s mirror %s: %s" % [screen, mirror, rect]
			assert_bool(rect.intersects(cluster)).override_failure_message(about).is_false()
			assert_bool(rect.intersects(radar)).override_failure_message(about).is_false()
			assert_float(rect.end.y).is_equal_approx(frame.size.y, 0.1)
			assert_float(panel.scale.x).is_greater_equal(HudStatusPanel.SMALLEST_SCALE)


func test_radio_box_covers_neither_status_radar_nor_buttons() -> void:
	# QA F4. A long line on the desktop layout first, then with touch controls.
	var message: ShowMessageActionDef = ShowMessageActionDef.new()
	message.text_key = &"MSG_M17_RECON"
	message.duration_s = 60.0
	_hud.radio_box().sounds_enabled = false
	_hud.show_message(message)
	var status: Control = _hud.get_node(^"SafeArea/Frame/Status")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(_hud.radio_box().get_global_rect().intersects(status.get_global_rect())).is_false()
	var menu: SandboxMenu = _sandbox.get_node(^"SandboxMenu")
	menu.enable_touch(true)
	_hud.apply_safe_area()
	await get_tree().process_frame
	await get_tree().process_frame
	var box: Rect2 = _hud.radio_box().get_global_rect()
	assert_bool(box.intersects(status.get_global_rect())).is_false()
	assert_bool(box.intersects(_hud.radar().get_global_rect())).is_false()
	var touch: TouchControls = menu.touch_controls
	assert_bool(box.intersects(touch.get_global_transform_with_canvas() * touch.layout.lever_rect)).is_false()
	for button: TouchLayout.TouchButton in touch.layout.centers:
		var rect: Rect2 = HudTouchGeometry.button_rect(touch.layout, button)
		var on_screen: Rect2 = touch.get_global_transform_with_canvas() * rect
		(
			assert_bool(box.intersects(on_screen))
			. override_failure_message("radio box %s covers touch button %d %s" % [box, button, on_screen])
			. is_false()
		)


func test_tall_radio_box_moves_up_from_the_aircraft() -> void:
	# QA F4 on the smallest phones: normal top 190, objectives end at 130, aircraft limit at 280.
	assert_float(HudTouchGeometry.radio_top_above(190.0, 130.0, 280.0, 80.0)).is_equal(190.0)
	assert_float(HudTouchGeometry.radio_top_above(190.0, 130.0, 280.0, 120.0)).is_equal(160.0)
	# Too tall for the gap: it stops below the objectives.
	assert_float(HudTouchGeometry.radio_top_above(190.0, 130.0, 280.0, 300.0)).is_equal(130.0)
	# Objectives or prompt reach below the normal place: the box is never pushed down.
	assert_float(HudTouchGeometry.radio_top_above(190.0, 240.0, 280.0, 120.0)).is_equal(190.0)


func test_radio_rect_uses_the_width_above_the_radar() -> void:
	var size: Vector2 = Vector2(960, 80)
	var obstacles: Array[Rect2] = [Rect2(0, 340, 300, 300), Rect2(1100, 150, 360, 490)]
	# The radar starts below the strip 150..320: only the buttons on the right narrow the box.
	var span: Vector2 = HudTouchGeometry.free_span(obstacles, 1460.0, 150.0, 320.0, 16.0)
	assert_vector(span).is_equal(Vector2(0, 1084))
	assert_that(HudTouchGeometry.radio_rect_in(span, 1460.0, 190.0, size, 280.0)).is_equal(Rect2(124, 190, 960, 80))
	# A strip that reaches the radar loses that side too.
	span = HudTouchGeometry.free_span(obstacles, 1460.0, 150.0, 400.0, 16.0)
	assert_vector(span).is_equal(Vector2(316, 1084))
	assert_that(HudTouchGeometry.radio_rect_in(span, 1460.0, 190.0, size, 280.0)).is_equal(Rect2(316, 190, 768, 80))
	# Left-handed: the buttons are on the left.
	var mirrored: Array[Rect2] = [Rect2(1160, 340, 300, 300), Rect2(0, 150, 360, 490)]
	span = HudTouchGeometry.free_span(mirrored, 1460.0, 150.0, 320.0, 16.0)
	assert_vector(span).is_equal(Vector2(376, 1460))
	# Plenty of room: in the middle of the frame.
	assert_that(HudTouchGeometry.radio_rect_in(Vector2(0, 2100), 2100.0, 190.0, size, 280.0)).is_equal(
		Rect2(570, 190, 960, 80)
	)


func test_enlarged_text_keeps_the_status_panel_on_screen() -> void:
	Accessibility.set_text_scale(1.5)
	(_sandbox.get_node(^"SandboxMenu") as SandboxMenu).enable_touch(true)
	_hud.apply_safe_area()
	await get_tree().process_frame
	await get_tree().process_frame
	var status: Control = _hud.get_node(^"SafeArea/Frame/Status")
	var frame: Control = _hud.get_node(^"SafeArea/Frame")
	assert_float(status.get_global_rect().end.y).is_less_equal(frame.get_global_rect().end.y + 0.5)
	assert_float(_hud.health_bar().size.y).is_less(60.0)
	Accessibility.set_text_scale(1.0)


func test_wrong_band_hint_uses_the_translated_band_name() -> void:
	assert_str(HudBandGauge.band_name(AltitudeBand.Band.MID)).is_equal("MID")
	TranslationServer.set_locale("pl")
	assert_str(HudBandGauge.band_name(AltitudeBand.Band.LOW)).is_equal("NISKI")
	assert_str(HudBandGauge.band_name(AltitudeBand.Band.MID)).is_equal("ŚREDNI")
	assert_str(HudBandGauge.band_name(AltitudeBand.Band.HIGH)).is_equal("WYSOKI")
	TranslationServer.set_locale("en")


func test_edge_arrows_keep_clear_of_text() -> void:
	var center: Vector2 = Vector2(650, 290)
	var label: Vector2 = Vector2(90, 24)
	var at: Vector2 = Vector2(640, 48)
	var none: Array[Rect2] = []
	assert_vector(OffscreenIndicators.clear_of(at, center, label, none)).is_equal(at)
	# Objective text along the top: the arrow moves inwards on its way to the centre.
	var text: Array[Rect2] = [Rect2(120, 10, 800, 90)]
	var moved: Vector2 = OffscreenIndicators.clear_of(at, center, label, text)
	assert_float(moved.y).is_greater(at.y)
	assert_bool(_arrow_overlaps(moved, (at - center).normalized(), label, text)).is_false()
	# Text down to the middle (enlarged text and a radio message): it goes beside the text.
	text.append(Rect2(100, 100, 850, 210))
	moved = OffscreenIndicators.clear_of(at, center, label, text)
	assert_bool(_arrow_overlaps(moved, (at - center).normalized(), label, text)).is_false()
	assert_vector(moved).is_not_equal(at)
	# No free place at all: it stays at the edge.
	var full: Array[Rect2] = [Rect2(0, 0, 1300, 580)]
	assert_vector(OffscreenIndicators.clear_of(at, center, label, full)).is_equal(at)


func test_edge_arrows_cover_neither_controls_nor_the_aircraft() -> void:
	var label: Vector2 = Vector2(90, 30)
	for view: Vector2 in [Vector2(1456, 672), Vector2(1920, 1080), Vector2(1440, 1080)]:
		var layout: TouchLayout = TouchLayout.new(view, Rect2(), view.y / (411.0 if view.y < 700.0 else 640.0))
		var taken: Array[Rect2] = HudTouchGeometry.control_rects(layout, Transform2D.IDENTITY)
		taken.append(OffscreenIndicators.aircraft_rect(view * Vector2(0.5, 0.6), view))
		for i: int in 32:
			var dir: Vector2 = Vector2.from_angle(TAU * i / 32.0)
			var reach: Vector2 = view * 0.5 - Vector2.ONE * 40.0
			var edge: Vector2 = (
				view * 0.5 + dir * minf(reach.x / maxf(absf(dir.x), 0.001), reach.y / maxf(absf(dir.y), 0.001))
			)
			var at: Vector2 = OffscreenIndicators.clear_of(edge, view * 0.5, label, taken)
			var about: String = "%s direction %d: %s" % [view, i, at]
			assert_bool(_arrow_overlaps(at, dir, label, taken)).override_failure_message(about).is_false()


func _arrow_overlaps(at: Vector2, dir: Vector2, label: Vector2, text: Array[Rect2]) -> bool:
	var rect: Rect2 = OffscreenIndicators.arrow_rect(at, dir, label)
	return text.any(func(area: Rect2) -> bool: return area.intersects(rect))


func test_formatting_helpers() -> void:
	assert_str(MissionHud.format_time(252.9)).is_equal("04:12")
	assert_str(MissionHud.format_time(INF)).is_equal("--:--")
	assert_str(MissionHud.stars_text(2)).is_equal("★★☆")
	assert_str(OffscreenIndicators.distance_text(184.0)).is_equal("180m")
	assert_str(OffscreenIndicators.distance_text(734.0)).is_equal("750m")
	assert_str(OffscreenIndicators.distance_text(980.0)).is_equal("1.0km")
	assert_str(OffscreenIndicators.distance_text(1260.0)).is_equal("1.3km")
	var runtimes: Array[ObjectiveRuntime] = _controller.director.objectives()
	assert_int(MissionHud.preview_stars(runtimes)).is_equal(1)
	_controller.director.set_objective_state(&"no_losses", ObjectiveDef.State.COMPLETED)
	assert_int(MissionHud.preview_stars(runtimes)).is_equal(2)
	_controller.director.set_objective_state(&"destroy_wave", ObjectiveDef.State.FAILED)
	assert_int(MissionHud.preview_stars(runtimes)).is_equal(0)


func test_computer_shows_the_controls_as_instruments() -> void:
	if TouchControls.touch_mode_requested():
		return
	var menu: SandboxMenu = _sandbox.get_node(^"SandboxMenu")
	var panel: TouchControls = menu.controls()
	assert_object(menu.touch_controls).is_null()
	assert_object(panel.pilot).is_same(_sandbox.aircraft)
	# They show the real inputs and stay on the screen with a gamepad.
	panel.pilot.last_intent.fire_primary = true
	assert_array(panel.pressed_buttons()).contains([TouchLayout.TouchButton.FIRE])
	panel.pilot.last_intent.fire_primary = false
	assert_bool(panel.update_visibility_for(InputDevice.Kind.GAMEPAD)).is_false()
	assert_bool(panel.visible).is_true()
	var radar: RadarView = _hud.radar()
	assert_bool(radar.compact_mode).is_true()
	assert_vector(radar.size).is_equal_approx(Vector2.ONE * panel.layout.radar_radius * 2.0, Vector2.ONE * 0.01)
	assert_float(radar.range_m).is_equal(_sandbox.aircraft.definition.radar_range)
