# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M6-07: app switch / incoming call during a mission, audio focus, battery saver, keep-screen-on.
extends GdUnitTestSuite

const TEMPLATE: String = "res://content/missions/_template/mission.tres"
const MISSION_SCENE: String = "res://src/mission/mission_sandbox.tscn"


func before_test() -> void:
	SceneRouter.current_params = {}
	InputActions.install()


func after_test() -> void:
	GameClock.set_paused(false)
	SceneRouter.current_params = {}
	AudioDirector.set_backgrounded(false)


func _mission() -> FlightSandbox:
	SceneRouter.current_params = {MissionController.PARAMS_KEY: TEMPLATE}
	var sandbox: FlightSandbox = (load(MISSION_SCENE) as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)
	auto_free(sandbox)
	var pause: PauseMenu = sandbox.get_node(^"PauseMenu")
	pause.navigate = false
	var controller: MissionController = sandbox.get_node(^"MissionController")
	controller.director.set_physics_process(false)
	controller.spawner.set_physics_process(false)
	return sandbox


func test_app_switch_pauses_and_keeps_mission_progress() -> void:
	var sandbox: FlightSandbox = _mission()
	var pause: PauseMenu = sandbox.get_node(^"PauseMenu")
	var controller: MissionController = sandbox.get_node(^"MissionController")
	GameClock.advance(1.0)
	var time_before: float = GameClock.mission_time_s
	var position_before: Vector3 = sandbox.aircraft.global_position
	var phase_before: MissionDirector.Phase = controller.director.phase
	pause.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_bool(pause.is_open()).is_true()
	assert_bool(GameClock.is_paused()).is_true()
	# Time passes in the background: nothing in the mission moves.
	for _i: int in 30:
		GameClock.advance(1.0 / 60.0)
	assert_float(GameClock.mission_time_s).is_equal(time_before)
	assert_vector(sandbox.aircraft.global_position).is_equal(position_before)
	assert_int(controller.director.phase).is_equal(phase_before)
	# Back in the foreground the player lands in the pause menu, not in combat.
	pause.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	assert_bool(pause.is_open()).is_true()
	pause.resume()
	assert_bool(GameClock.is_paused()).is_false()
	assert_int(controller.director.phase).is_equal(phase_before)


func test_focus_loss_pauses_once_and_respects_disabled_menu() -> void:
	var sandbox: FlightSandbox = _mission()
	var pause: PauseMenu = sandbox.get_node(^"PauseMenu")
	var opened: Array[int] = []
	pause.opened.connect(func() -> void: opened.append(1))
	pause.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	pause.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_int(opened.size()).is_equal(1)
	pause.resume()
	# After the results screen took over the menu is disabled: no auto-pause on top of it.
	pause.enabled = false
	pause.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_bool(pause.is_open()).is_false()


func test_background_mutes_master_and_restores_volume() -> void:
	var master: int = AudioServer.get_bus_index(&"Master")
	assert_bool(AudioServer.is_bus_mute(master)).is_false()
	AudioDirector.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_bool(AudioServer.is_bus_mute(master)).is_true()
	# Settings applied while in the background must not unmute.
	AudioDirector.apply_volume_settings()
	assert_bool(AudioServer.is_bus_mute(master)).is_true()
	AudioDirector.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	assert_bool(AudioServer.is_bus_mute(master)).is_false()


func test_battery_saver_caps_frames_at_30() -> void:
	const QualityScript := preload("res://src/core/quality.gd")
	assert_int(QualityScript.effective_frame_cap(60, 60, true)).is_equal(30)
	assert_int(QualityScript.effective_frame_cap(120, 120, true)).is_equal(30)
	assert_int(QualityScript.effective_frame_cap(30, 30, true)).is_equal(30)
	assert_int(QualityScript.effective_frame_cap(120, 120, false)).is_equal(120)
	assert_int(QualityScript.effective_frame_cap(0, 60, true)).is_equal(30)


func test_keep_screen_on_only_during_missions() -> void:
	assert_bool(ProjectSettings.get_setting("display/window/energy_saving/keep_screen_on")).is_false()
	var sandbox: FlightSandbox = _mission()
	assert_bool(MissionController.keep_screen_on).is_true()
	sandbox.get_parent().remove_child(sandbox)
	assert_bool(MissionController.keep_screen_on).is_false()
