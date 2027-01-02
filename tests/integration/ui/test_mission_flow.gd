# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Briefing, pause menu and results screen (M3-07). Scene changes are not performed: every screen
## runs with `navigate = false` and reports its target through `navigation_requested`.
## The end-to-end flow over real scene changes is covered by tools/probe_mission_flow.tscn.
extends GdUnitTestSuite

const TEMPLATE: String = "res://content/missions/_template/mission.tres"
const BRIEFING: String = "res://src/ui/mission/briefing.tscn"
const MISSION_SCENE: String = "res://src/mission/mission_sandbox.tscn"
const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"
const HANGAR: String = "res://src/ui/mission/hangar.tscn"

var _navigated: Array[String] = []


func before_test() -> void:
	TranslationServer.set_locale("en")
	SceneRouter.current_params = {}
	InputActions.install()
	_navigated = []


func after_test() -> void:
	GameClock.set_paused(false)
	SceneRouter.current_params = {}


func _record(path: String) -> void:
	_navigated.append(path)


func _briefing() -> BriefingScreen:
	SceneRouter.current_params = {BriefingScreen.PARAMS_KEY: TEMPLATE}
	var screen: BriefingScreen = (load(BRIEFING) as PackedScene).instantiate()
	add_child(screen)
	auto_free(screen)
	screen.navigate = false
	screen.navigation_requested.connect(_record)
	return screen


func _mission() -> FlightSandbox:
	SceneRouter.current_params = {MissionController.PARAMS_KEY: TEMPLATE}
	var sandbox: FlightSandbox = (load(MISSION_SCENE) as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)
	auto_free(sandbox)
	var pause: PauseMenu = sandbox.get_node(^"PauseMenu")
	pause.navigate = false
	pause.navigation_requested.connect(_record)
	var results: ResultsScreen = sandbox.get_node(^"ResultsScreen")
	results.navigate = false
	results.navigation_requested.connect(_record)
	var controller: MissionController = sandbox.get_node(^"MissionController")
	controller.director.set_physics_process(false)
	controller.spawner.set_physics_process(false)
	return sandbox


func _press(action_event: InputEvent) -> void:
	for pressed: bool in [true, false]:
		var ev: InputEvent = action_event.duplicate()
		ev.set(&"pressed", pressed)
		Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _key(code: Key) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	return ev


func _joy(button: JoyButton) -> InputEventJoypadButton:
	var ev: InputEventJoypadButton = InputEventJoypadButton.new()
	ev.button_index = button
	return ev


func _tap(control: Control) -> InputEventScreenTouch:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.position = control.get_tree().root.get_final_transform() * control.get_global_rect().get_center()
	return ev


func _result(outcome: MissionResult.Outcome, reason: MissionResult.Reason, stars: int) -> MissionResult:
	var r: MissionResult = MissionResult.new()
	r.outcome = outcome
	r.reason = reason
	r.stars = stars
	r.kills = 7
	r.time_s = 125.0
	r.credits = 340
	return r


func test_briefing_lists_visible_objectives_and_aircraft() -> void:
	var def: MissionDef = load(TEMPLATE)
	var lines: PackedStringArray = BriefingScreen.objective_lines(def)
	assert_int(lines.size()).is_equal(2)
	assert_str(lines[0]).contains("Destroy the first wave and the AA site")
	assert_str(lines[1]).starts_with("★ ")
	assert_str(BriefingScreen.aircraft_line(def)).starts_with("Recommended: ")


func test_briefing_map_preview_shows_markers_with_radii() -> void:
	var def: MissionDef = load(TEMPLATE)
	var points: Array[Dictionary] = MapMarkers.points_in_packed_scene(def.map_scene)
	var by_id: Dictionary[StringName, Dictionary] = {}
	for point: Dictionary in points:
		var point_id: StringName = point["id"]
		by_id[point_id] = point
	assert_bool(by_id.has(&"spawn_blue_player")).is_true()
	var spawn_at: Vector2 = by_id[&"spawn_blue_player"]["position"]
	assert_vector(spawn_at).is_equal_approx(Vector2(0, 1200), Vector2(0.01, 0.01))
	var waypoint_radius: float = by_id[&"area_waypoint"]["radius"]
	var base_radius: float = by_id[&"area_red_base"]["radius"]
	var aa_radius: float = by_id[&"aa_site_north"]["radius"]
	assert_float(waypoint_radius).is_equal_approx(200.0, 0.01)
	assert_float(base_radius).is_equal_approx(300.0, 0.01)
	assert_float(aa_radius).is_equal_approx(60.0, 0.01)
	var ground: Rect2 = MapPreview.bounds_of(points)
	for point: Dictionary in points:
		var at: Vector2 = point["position"]
		var view: Vector2 = MapPreview.to_view(at, ground, Vector2(560, 560))
		assert_bool(Rect2(Vector2.ZERO, Vector2(560, 560)).has_point(view)).is_true()


func test_briefing_start_and_back_navigate() -> void:
	var screen: BriefingScreen = _briefing()
	await await_idle_frame()
	assert_bool(screen.start_button.has_focus()).is_true()
	_press(_key(KEY_ENTER))
	assert_array(_navigated).contains_exactly([HANGAR])
	_press(_joy(JOY_BUTTON_B))
	screen.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_array(_navigated).contains_exactly([HANGAR, MAIN_MENU, MAIN_MENU])


func test_briefing_start_by_gamepad_and_touch() -> void:
	var screen: BriefingScreen = _briefing()
	await await_idle_frame()
	_press(_joy(JOY_BUTTON_A))
	_press(_tap(screen.start_button))
	assert_array(_navigated).contains_exactly([HANGAR, HANGAR])


func test_pause_opens_resumes_and_freezes_clock() -> void:
	var sandbox: FlightSandbox = _mission()
	var pause: PauseMenu = sandbox.get_node(^"PauseMenu")
	assert_bool(pause.is_open()).is_false()
	_press(_key(KEY_ESCAPE))
	assert_bool(pause.is_open()).is_true()
	assert_bool(GameClock.is_paused()).is_true()
	assert_bool(pause.resume_button.has_focus()).is_true()
	_press(_joy(JOY_BUTTON_START))
	assert_bool(pause.is_open()).is_false()
	assert_bool(GameClock.is_paused()).is_false()
	sandbox.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_bool(pause.is_open()).is_true()
	pause.resume_button.pressed.emit()
	assert_bool(pause.is_open()).is_false()


func test_pause_settings_and_quit_confirmation() -> void:
	var sandbox: FlightSandbox = _mission()
	var pause: PauseMenu = sandbox.get_node(^"PauseMenu")
	var controller: MissionController = sandbox.get_node(^"MissionController")
	pause.open()
	pause.open_settings()
	assert_bool(pause.settings_back.has_focus()).is_true()
	pause.back()
	assert_bool(pause.resume_button.has_focus()).is_true()
	pause.ask_quit()
	assert_bool(pause.confirm_no.has_focus()).is_true()
	# Cancel goes back to the main panel; nothing navigates.
	_press(_key(KEY_ESCAPE))
	assert_bool(pause.is_open()).is_true()
	assert_array(_navigated).is_empty()
	pause.ask_quit()
	pause.confirm_yes.pressed.emit()
	assert_array(_navigated).contains_exactly([MAIN_MENU])
	assert_bool(controller.is_running()).is_false()
	assert_bool(GameClock.is_paused()).is_false()


func test_the_mouse_is_switched_in_the_pause_of_the_slim_version() -> void:
	assert_bool(_pause_switch(false).visible).is_false()
	var toggle: SwitchButton = _pause_switch(true)
	assert_bool(toggle.visible).is_true()
	assert_bool(toggle.button_pressed).is_true()
	toggle.button_pressed = false
	assert_bool(Settings.get_value(&"controls", &"mouse_flight")).is_false()
	var source: DeviceInputSource = DeviceInputSource.new()
	assert_bool(source.mouse.enabled).is_false()
	toggle.button_pressed = true
	assert_bool(source.mouse.enabled).is_true()


func _pause_switch(is_slim: bool) -> SwitchButton:
	var before: bool = SlimBuild.forces_new_flight
	SlimBuild.forces_new_flight = is_slim
	var menu: PauseMenu = auto_free(PauseMenu.new())
	add_child(menu)
	SlimBuild.forces_new_flight = before
	return menu.find_child("mouse_flight", true, false) as SwitchButton


func test_pause_restart_reloads_mission_scene() -> void:
	var sandbox: FlightSandbox = _mission()
	var pause: PauseMenu = sandbox.get_node(^"PauseMenu")
	pause.open()
	pause.restart()
	assert_array(_navigated).contains_exactly([MISSION_SCENE])
	assert_bool(GameClock.is_paused()).is_false()


func test_result_lines_for_success_and_failure() -> void:
	var win: MissionResult = _result(MissionResult.Outcome.SUCCESS, MissionResult.Reason.PRIMARY_COMPLETED, 2)
	win.star_reasons = PackedStringArray(["primary objective completed", "all secondaries completed"])
	var lines: PackedStringArray = ResultsScreen.result_lines(win)
	assert_str(lines[0]).is_equal("MISSION COMPLETE")
	assert_str(lines[1]).is_equal("Primary objective completed")
	assert_str(lines[2]).is_equal(MissionHud.stars_text(2))
	assert_str(lines[3]).starts_with("★ ")
	assert_str(lines[5]).is_equal("Kills 7")
	assert_str(lines[6]).is_equal("Time 02:05")
	assert_str(lines[7]).is_equal("Credits +340")
	var loss: MissionResult = _result(MissionResult.Outcome.FAILURE, MissionResult.Reason.OUT_OF_LIVES, 0)
	var loss_lines: PackedStringArray = ResultsScreen.result_lines(loss)
	assert_str(loss_lines[0]).is_equal("MISSION FAILED")
	assert_str(loss_lines[1]).is_equal("All aircraft lost")


func test_results_screen_blocks_pause_and_continues_to_menu() -> void:
	var sandbox: FlightSandbox = _mission()
	var pause: PauseMenu = sandbox.get_node(^"PauseMenu")
	var results: ResultsScreen = sandbox.get_node(^"ResultsScreen")
	results.show_result(_result(MissionResult.Outcome.SUCCESS, MissionResult.Reason.PRIMARY_COMPLETED, 1))
	await await_idle_frame()
	assert_bool(results.is_showing()).is_true()
	assert_bool(GameClock.is_paused()).is_true()
	assert_bool(results.continue_button.has_focus()).is_true()
	# Back on the results screen continues instead of opening the pause menu.
	sandbox.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_bool(pause.is_open()).is_false()
	assert_array(_navigated).contains_exactly([MAIN_MENU])
	_press(_joy(JOY_BUTTON_A))
	results.retry_button.pressed.emit()
	assert_array(_navigated).contains_exactly([MAIN_MENU, MAIN_MENU, MISSION_SCENE])
	assert_bool(GameClock.is_paused()).is_false()


func test_results_appear_after_delay_when_mission_finishes() -> void:
	var sandbox: FlightSandbox = _mission()
	var controller: MissionController = sandbox.get_node(^"MissionController")
	var results: ResultsScreen = sandbox.get_node(^"ResultsScreen")
	controller.director.set_objective_state(&"destroy_wave", ObjectiveDef.State.COMPLETED)
	# The director settles the outcome on its next tick (stepped manually here).
	controller.director.tick(1.0 / 60.0)
	assert_bool(controller.is_running()).is_false()
	assert_bool(results.is_showing()).is_false()
	# The results screen pauses the tree, so wait on a timer that keeps running while paused.
	await get_tree().create_timer(ResultsScreen.RESULTS_DELAY_S + 0.3, true).timeout
	assert_bool(results.is_showing()).is_true()
	assert_str(results.lines[0]).is_equal("MISSION COMPLETE")
